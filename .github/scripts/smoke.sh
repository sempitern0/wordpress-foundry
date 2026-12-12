#!/usr/bin/env bash
#
# Comprobaciones de humo del sitio y del hardening (foundry-hardening.php).
#
#   Uso: .github/scripts/smoke.sh <url-base>
#   Local (DDEV): .github/scripts/smoke.sh "$(ddev exec printenv DDEV_PRIMARY_URL | tr -d '\r')"
#
#   Solo para CI y local: hace un intento de login fallido (cuenta para Limit
#   Login Attempts). El despliegue usa su propio health check (bin/lib/health.sh).

set -uo pipefail

BASE="${1:?Uso: smoke.sh <url-base>}"
BASE="${BASE%/}"
CURL=(curl -sk -4 --max-time 30)

failures=0
pass() { printf '  \033[32m✓\033[0m %s\n' "$1"; }
fail() { printf '  \033[31m✗\033[0m %s\n' "$1"; failures=$((failures + 1)); }

# check <descripción> <valor-obtenido> <valor-esperado>
check() {
  if [[ "$2" == "$3" ]]; then pass "$1"; else fail "$1 (esperado: $3, obtenido: $2)"; fi
}

code() { "${CURL[@]}" -o /dev/null -w '%{http_code}' "$@"; }

echo "Smoke test contra ${BASE}"

check "Portada responde 200" "$(code "${BASE}/")" "200"
check "Login responde 200" "$(code "${BASE}/wp/wp-login.php")" "200"

check "xmlrpc.php bloqueado (403)" \
  "$(code -X POST -d '<?xml version="1.0"?><methodCall><methodName>system.listMethods</methodName></methodCall>' "${BASE}/wp/xmlrpc.php")" "403"

check "REST /wp/v2/users exige sesión (401)" "$(code "${BASE}/?rest_route=/wp/v2/users")" "401"
check "REST /wp/v2/users/1 exige sesión (401)" "$(code "${BASE}/?rest_route=/wp/v2/users/1")" "401"

author="$("${CURL[@]}" -o /dev/null -w '%{http_code} %{redirect_url}' "${BASE}/?author=1")"
check "?author=1 redirige a la portada" "${author}" "301 ${BASE}/"

home_html="$("${CURL[@]}" "${BASE}/")"
if grep -qi 'name="generator"' <<<"${home_html}"; then fail "Portada sin meta generator"; else pass "Portada sin meta generator"; fi

headers="$("${CURL[@]}" -D - -o /dev/null "${BASE}/" | tr -d '\r' | tr '[:upper:]' '[:lower:]')"
for h in 'x-content-type-options: nosniff' 'x-frame-options: sameorigin' 'referrer-policy:' 'permissions-policy:'; do
  if grep -q "^${h}" <<<"${headers}"; then pass "Cabecera ${h%%:*}"; else fail "Cabecera ${h%%:*}"; fi
done
# WordPress solo envía X-Pingback en entradas individuales: se mira la entrada 1.
post_headers="$("${CURL[@]}" -L -D - -o /dev/null "${BASE}/?p=1" | tr -d '\r' | tr '[:upper:]' '[:lower:]')"
if grep -q '^x-pingback:' <<<"${post_headers}"; then fail "Sin cabecera x-pingback"; else pass "Sin cabecera x-pingback"; fi

login_html="$("${CURL[@]}" -b 'wordpress_test_cookie=WP%20Cookie%20check' \
  -d 'log=smoke-no-existe&pwd=x&wp-submit=Log+In&testcookie=1' "${BASE}/wp/wp-login.php")"
# El mensaje original de WordPress repite el usuario dentro del aviso de error. Así
# la comprobación vale en cualquier idioma.
login_error="$(tr -d '\n' <<<"${login_html}" | grep -o '<div id="login_error".*' | sed 's|</div>.*||')"
if [[ -n "${login_error}" ]] && ! grep -q 'smoke-no-existe' <<<"${login_error}"; then
  pass "Error de login genérico"
else
  fail "Error de login genérico"
fi

# Privacidad: es lo que dice la política, y lo que evita el aviso de cookies.
cookies="$(grep -c '^set-cookie:' <<<"${headers}" || true)"
check "Portada sin cookies para los visitantes" "${cookies}" "0"
if grep -q 'koko_analytics' <<<"${home_html}" && grep -qE '"?method"?:"?cookie' <<<"${home_html}"; then
  fail "Estadísticas sin cookies"
else
  pass "Estadísticas sin cookies"
fi
# En producción nginx responde 403; DDEV y CI sirven el index.html vacío del plugin.
stats="$("${CURL[@]}" -w '\n%{http_code}' "${BASE}/app/uploads/koko-analytics/")"
case "${stats}" in
  *$'\n'403 | *$'\n'404 | $'\n'200) pass "Los datos de las estadísticas no se listan" ;;
  *) fail "Los datos de las estadísticas no se listan" ;;
esac

# La página de contacto la crea base/provision.sh; puede no existir.
for page in contacto contact; do
  contact_html="$("${CURL[@]}" -L "${BASE}/?pagename=${page}")"
  grep -q 'wpcf7-form' <<<"${contact_html}" || continue
  if grep -q 'name="foundry-trap"' <<<"${contact_html}"; then pass "Formulario con trampa antispam"; else fail "Formulario con trampa antispam"; fi
  if grep -q 'contact-form-7/includes' <<<"${contact_html}"; then pass "Contacto carga el formulario"; else fail "Contacto carga el formulario"; fi
  if grep -q 'contact-form-7/includes' <<<"${home_html}"; then fail "La portada no carga el formulario"; else pass "La portada no carga el formulario"; fi
  break
done

# Comprobaciones de los módulos activos: modules/<m>/smoke.sh se carga aquí y
# usa BASE, CURL, code, check, pass y fail (ver modules/README.md).
# shellcheck source=bin/lib/foundry.sh
source "$(dirname "$0")/../../bin/lib/foundry.sh"
load_foundry
for m in ${MODULES}; do
  [[ -f "${FOUNDRY_MODULES_DIR}/${m}/smoke.sh" ]] || continue
  echo "Módulo ${m}"
  # shellcheck source=/dev/null
  source "${FOUNDRY_MODULES_DIR}/${m}/smoke.sh"
done

echo
if ((failures > 0)); then
  echo "${failures} comprobación(es) fallida(s)"
  exit 1
fi
echo "Todo correcto"
