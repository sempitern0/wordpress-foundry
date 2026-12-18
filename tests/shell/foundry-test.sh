#!/usr/bin/env bash
#
# Pruebas del manifiesto (foundry.conf), de bin/foundry y de load_config, con
# ddev simulado y un módulo de prueba (no hay módulos de ejemplo en la plantilla).
#   tests/shell/foundry-test.sh

set -uo pipefail

SRC="$(cd "$(dirname "$0")/../.." && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT

failures=0
pass() { printf '  \033[32m✓\033[0m %s\n' "$1"; }
fail() {
  printf '  \033[31m✗\033[0m %s\n' "$1"
  failures=$((failures + 1))
}
expect() { # expect <descripción> <comando…>
  local desc="$1"
  shift
  if "$@"; then pass "${desc}"; else fail "${desc}"; fi
}
has() { grep -q -- "$2" <<<"$1"; } # has <texto> <patrón>

# --- Copia mínima del repo en una carpeta con nombre de cliente -------------------
REPO="${WORK}/Mi_Cliente"
mkdir -p "${REPO}/bin/lib" "${REPO}/deploy" "${WORK}/bin"
cp "${SRC}/bin/foundry" "${REPO}/bin/"
cp "${SRC}/bin/lib/foundry.sh" "${SRC}/bin/lib/common.sh" "${REPO}/bin/lib/"
cp "${SRC}/foundry.conf" "${REPO}/"
echo '{"require": {}}' >"${REPO}/composer.json"
cp -r "${SRC}/base" "${REPO}/"
mkdir -p "${REPO}/docs" && cp -r "${SRC}/docs/plantillas" "${REPO}/docs/"
# En el repo de un cliente el manifiesto está relleno: se prueba con uno vacío.
sed -i -e '/^# --- Módulo /,$d' -e 's/^\(SITE_NAME\|SITE_TITLE\|DOMAIN\|ADMIN_USER\|ADMIN_EMAIL\|MODULES\)=.*/\1=""/' "${REPO}/foundry.conf"
cp "${SRC}/deploy/production.conf" "${REPO}/deploy/"
sed -i 's/^DEPLOY_HOST=.*/DEPLOY_HOST="CHANGE_ME.example.com"/' "${REPO}/deploy/production.conf"

mkdir -p "${REPO}/modules/demo/files/web/app/mu-plugins" "${REPO}/modules/otro/files/web"
cat >"${REPO}/modules/demo/module.conf" <<'EOF'
DESCRIPTION="Módulo de prueba"
PACKAGES="wp-plugin/demo:^1.0 wp-plugin/extra"
DEV_PACKAGES="vendor/demo-dev"
EOF
echo '<?php // demo' >"${REPO}/modules/demo/files/web/app/mu-plugins/foundry-demo.php"
cat >"${REPO}/modules/demo/provision.sh" <<'EOF'
read -ra wp <<<"${WP:?}"
"${wp[@]}" option update demo_title "${SITE_TITLE}"
"${wp[@]}" option update demo_color "${DEMO_COLOR}"
EOF
printf '%s\n' '# Ajustes del módulo demo' 'DEMO_COLOR="azul"' >"${REPO}/modules/demo/settings.conf"
echo 'DESCRIPTION="Otro"' >"${REPO}/modules/otro/module.conf"
mkdir -p "${REPO}/modules/previo"
echo 'DESCRIPTION="Con ajustes que puede traer el manifiesto"' >"${REPO}/modules/previo/module.conf"
printf '%s\n' '# Ajustes del módulo previo' 'PREVIO_IDIOMAS="en_US"' 'PREVIO_OTRO="si"' >"${REPO}/modules/previo/settings.conf"
echo 'del módulo' >"${REPO}/modules/otro/files/web/existente.txt"
mkdir -p "${REPO}/web" && echo 'del cliente' >"${REPO}/web/existente.txt"

# ddev simulado: registra las llamadas; `wp core is-installed` según STUB_WP_INSTALLED.
cat >"${WORK}/bin/ddev" <<'EOF'
#!/usr/bin/env bash
echo "ddev $*" >>"${CALLS}"
# `composer require` anota los paquetes, como el de verdad.
if [[ "$*" == "composer require "* ]]; then
  for p in "${@:3}"; do [[ "${p}" == -* ]] || echo "\"${p%%:*}\": \"*\"," >>composer.json; done
fi
[[ "$*" == "wp core is-installed" ]] && exit "${STUB_WP_INSTALLED:-1}"
exit 0
EOF
chmod +x "${WORK}/bin/ddev"
export PATH="${WORK}/bin:${PATH}" CALLS="${WORK}/calls"

conf() { sed -i "s|^$1=.*|$1=\"$2\"|" "${REPO}/foundry.conf"; }
# foundry <args…>: ejecuta bin/foundry; deja OUT y RC
foundry() {
  : >"${CALLS}"
  OUT="$(cd "${REPO}" && bin/foundry "$@" 2>&1)"
  RC=$?
}

echo "manifiesto"
foundry config
expect "sin SITE_NAME usa el nombre de la carpeta" has "${OUT}" "SITE_NAME *mi-cliente"
expect "usuario y BD con _ en lugar de -" has "${OUT}" "SITE_SLUG *mi_cliente"
expect "sin SITE_TITLE usa SITE_NAME" has "${OUT}" "SITE_TITLE *mi-cliente"
expect "sin ADMIN_* usa admin y un correo local" has "${OUT}" "ADMIN_EMAIL *admin@mi-cliente.ddev.site"
for bad in "ADMIN_USER|Mal usuario" "ADMIN_EMAIL|sin-arroba" "LOCALE|español" "BRAND_COLOR|rojo" "SITE_NAME|Mal_Nombre" "SITE_NAME|1cliente" "DOMAIN|https://cliente.com" \
  "TIMEZONE|Europe/Madrid; rm -rf /" "PERMALINKS|/%postname%/\$(id)" "MODULES|inexistente"; do
  cp "${REPO}/foundry.conf" "${WORK}/foundry.conf.bak"
  conf "${bad%%|*}" "${bad#*|}"
  foundry config
  expect "rechaza ${bad%%|*}='${bad#*|}'" bash -c "test $RC -ne 0 && grep -q 'no válid\|no existe' <<<\"\$1\"" _ "${OUT}"
  cp "${WORK}/foundry.conf.bak" "${REPO}/foundry.conf"
done
conf SITE_NAME "tienda-pepe"
conf SITE_TITLE "La tienda de Pepe"
conf DOMAIN "tiendapepe.es"
foundry config
expect "acepta un manifiesto válido" bash -c "test $RC -eq 0 && grep -q 'DOMAIN *tiendapepe.es' <<<\"\$1\"" _ "${OUT}"

echo "contrato con WordPress Factory"
cp "${REPO}/foundry.conf" "${WORK}/foundry.conf.bak"
# shellcheck disable=SC2016 # literales a propósito
for bad in "PATH='local'" "SITE_NAME='repetido'" 'SITE_TITLE="$(touch pwned)"' 'SITE_TITLE=`touch pwned`' 'SITE_TITLE=x; touch pwned' 'touch pwned' "SITE_TITLE='a'\$(touch pwned)" \
  'SITE_TITLE="${HOME}"' "SITE_TITLE='sin cerrar" "CONTRACT='2'" "STACK='astro'"; do
  printf '%s\n' "${bad}" >>"${REPO}/foundry.conf"
  foundry config
  expect "rechaza sin ejecutar: ${bad}" bash -c "test $RC -ne 0 && test ! -e '${REPO}/pwned' && grep -q 'no válid' <<<\"\$1\"" _ "${OUT}"
  cp "${WORK}/foundry.conf.bak" "${REPO}/foundry.conf"
done
# Tal y como lo escribe la factory.
cat >"${REPO}/foundry.conf" <<'EOF'
# Manifiesto del sitio generado por WordPress Factory para el proyecto W-ABC123.
CONTRACT='1'
STACK='wordpress'
SITE_NAME='cafe-pepe'
SITE_TITLE='Pepe'\''s $(touch pwned) "Café"'
DOMAIN='pepe.es'
LANGUAGES='3+'
PERMALINKS='/%postname%/'
MODULES='demo'
EOF
foundry config
expect "acepta su manifiesto y respeta el título" bash -c "test $RC -eq 0 && test ! -e '${REPO}/pwned' && grep -qF \"\$2\" <<<\"\$1\"" _ "${OUT}" "Pepe's \$(touch pwned) \"Café\""
expect "sin LOCALE la web es en español" has "${OUT}" "LOCALE *es_ES"
foundry module sync
expect "sync instala los módulos que trae elegidos" bash -c \
  "test $RC -eq 0 && grep -q 'composer require --no-interaction wp-plugin/demo' '${CALLS}' && test -f '${REPO}/web/app/mu-plugins/foundry-demo.php' && grep -q '^DEMO_COLOR' '${REPO}/foundry.conf'"
foundry module sync
expect "y la segunda vez no hace nada" bash -c "test $RC -eq 0 && ! grep -q composer '${CALLS}'"
cp "${WORK}/foundry.conf.bak" "${REPO}/foundry.conf"
echo '{"require": {}}' >"${REPO}/composer.json"
rm "${REPO}/web/app/mu-plugins/foundry-demo.php"

# contract.json es lo que lee la factory: tiene que decir lo mismo que el código.
contract="${SRC}/contract.json"
# shellcheck disable=SC1090
expect "contract.json declara los módulos de modules/ con su descripción" diff \
  <(jq -r '.modules | to_entries[] | "\(.key)=\(.value)"' "${contract}" | sort) \
  <(for d in "${SRC}"/modules/*/module.conf; do (source "${d}" && echo "$(basename "$(dirname "${d}")")=${DESCRIPTION}"); done | sort)
for sample in "SITE_NAME|mi-web|Mi_Web" "DOMAIN|pepe.es|https://pepe.es" "ADMIN_USER|equipo|Mal usuario" "ADMIN_EMAIL|a@b.es|a@b" "LOCALE|es_ES|español" \
  "BRAND_COLOR|#A1b2c3|#abc" "BRAND_ACCENT|#A1b2c3|azul" "TIMEZONE|Atlantic/Canary|a b" "PERMALINKS|/%postname%/|sin-barra" "STACK|wordpress|astro" "CONTRACT|1|2"; do
  IFS='|' read -r key good bad <<<"${sample}"
  same=true
  for value in "${good}" "${bad}"; do
    grep -q "^${key}=" "${REPO}/foundry.conf" || echo "${key}=\"\"" >>"${REPO}/foundry.conf"
    conf "${key}" "${value}"
    foundry config
    json="$(jq -r --arg k "${key}" --arg v "${value}" '.fields[$k].pattern as $p | $v | test($p)' "${contract}")"
    [[ "$([[ ${RC} -eq 0 ]] && echo true || echo false)" == "${json}" ]] || same=false
    cp "${WORK}/foundry.conf.bak" "${REPO}/foundry.conf"
  done
  expect "${key}: misma regla en contract.json y en el código" test "${same}" = true
done

# Los idiomas extra los valida su módulo; `WP=true` hace que WP-CLI no haga nada.
locales() { WP=true LOCALE=es_ES MULTILINGUAL_LOCALES="$1" bash "${SRC}/modules/multilingual/provision.sh" >/dev/null 2>&1; }
same=true
for value in "fr_FR de_DE" "ca" "de_DE_formal pt_PT" "francés" "fr_FR,de_DE" "fr-FR"; do
  json="$(jq -r --arg v "${value}" '.fields.MULTILINGUAL_LOCALES.pattern as $p | $v | test($p)' "${contract}")"
  [[ "$(locales "${value}" && echo true || echo false)" == "${json}" ]] || same=false
done
expect "MULTILINGUAL_LOCALES: misma regla en contract.json y en el módulo" test "${same}" = true
expect "y puede ir vacío" locales ""
expect "pero no repetir un idioma" bash -c '! "$@"' _ env WP=true LOCALE=es_ES MULTILINGUAL_LOCALES="fr_FR fr_FR" bash "${SRC}/modules/multilingual/provision.sh"
expect "ni el principal" bash -c '! "$@"' _ env WP=true LOCALE=es_ES MULTILINGUAL_LOCALES="fr_FR es_ES" bash "${SRC}/modules/multilingual/provision.sh"

for key in DOMAIN ADMIN_USER ADMIN_EMAIL BRAND_COLOR BRAND_ACCENT TIMEZONE PERMALINKS; do conf "${key}" ""; done
foundry config
expect "los datos opcionales pueden ir vacíos" test "${RC}" -eq 0
cp "${WORK}/foundry.conf.bak" "${REPO}/foundry.conf"

echo "módulos"
foundry module list
expect "list muestra los módulos con su descripción" has "${OUT}" "demo *Módulo de prueba"
foundry module enable demo
expect "enable termina bien" test "${RC}" -eq 0
expect "instala los paquetes con Composer" \
  grep -qx "ddev composer require --no-interaction wp-plugin/demo:^1.0 wp-plugin/extra" "${CALLS}"
expect "y los de desarrollo con --dev" grep -qx "ddev composer require --no-interaction --dev vendor/demo-dev" "${CALLS}"
expect "copia files/ al repo" test -f "${REPO}/web/app/mu-plugins/foundry-demo.php"
expect "añade el módulo a MODULES" grep -qx 'MODULES="demo"' "${REPO}/foundry.conf"
expect "añade sus ajustes a foundry.conf" grep -qx 'DEMO_COLOR="azul"' "${REPO}/foundry.conf"
expect "sin WordPress instalado no configura (lo hará ddev setup)" bash -c "! grep -q 'option update' '${CALLS}'"
foundry module enable demo
expect "activarlo otra vez no llama a Composer" bash -c "test $RC -eq 0 && ! grep -q composer '${CALLS}'"
expect "ni duplica MODULES" grep -qx 'MODULES="demo"' "${REPO}/foundry.conf"
expect "ni sus ajustes" test "$(grep -c '^# --- Módulo demo ---$' "${REPO}/foundry.conf")" -eq 1
foundry module list
expect "list marca el activo" has "${OUT}" '^\* demo'

STUB_WP_INSTALLED=0 foundry module enable otro
expect "no pisa un fichero existente distinto y avisa" \
  bash -c "test \"\$(cat '${REPO}/web/existente.txt')\" = 'del cliente' && grep -q 'ya existe y es distinto' <<<\"\$1\"" _ "${OUT}"
expect "un módulo sin paquetes no llama a Composer" bash -c "! grep -q composer '${CALLS}'"
expect "MODULES acumula los módulos" grep -qx 'MODULES="demo otro"' "${REPO}/foundry.conf"
echo "PREVIO_IDIOMAS='fr_FR'" >>"${REPO}/foundry.conf"
foundry module enable previo
expect "un ajuste que ya trae el manifiesto no se repite" test "$(grep -c '^PREVIO_IDIOMAS=' "${REPO}/foundry.conf")" -eq 1
expect "y conserva su valor" grep -qx "PREVIO_IDIOMAS='fr_FR'" "${REPO}/foundry.conf"
expect "los que no trae sí se añaden" grep -qx 'PREVIO_OTRO="si"' "${REPO}/foundry.conf"
foundry config
expect "el manifiesto sigue siendo válido" test "${RC}" -eq 0
foundry module enable nada
expect "rechaza un módulo que no existe" bash -c "test $RC -ne 0 && grep -q 'No existe el módulo' <<<\"\$1\"" _ "${OUT}"
foundry module enable '../bin'
expect "rechaza nombres con rutas" test "${RC}" -ne 0

echo "provision"
STUB_WP_INSTALLED=0 foundry provision
expect "configura la base antes que los módulos" bash -c \
  "test \"\$(grep -n 'plugin activate contact-form-7' '${CALLS}' | cut -d: -f1)\" -lt \"\$(grep -n 'demo_title' '${CALLS}' | cut -d: -f1)\""
expect "la base recibe el título y los colores del manifiesto" \
  grep -q "eval-file - title=La tienda de Pepe color=#[0-9a-f]* accent=#[0-9a-f]* locale=es_ES" "${CALLS}"
expect "ejecuta provision.sh de los activos con WP y el manifiesto" \
  grep -qx "ddev wp option update demo_title La tienda de Pepe" "${CALLS}"
conf DEMO_COLOR "verde"
STUB_WP_INSTALLED=0 foundry provision
expect "provision recibe los ajustes del módulo (también los cambiados)" \
  grep -qx "ddev wp option update demo_color verde" "${CALLS}"

echo "client-docs"
foundry client-docs
guide="${REPO}/docs/cliente/guia-panel.html"
expect "usa el dominio del manifiesto" grep -q 'https://tiendapepe.es/wp/wp-admin/' "${guide}"
expect "no deja marcas sin sustituir" bash -c "! grep -rqE '__[A-Z]+__|<!-- (si|fin)' '${REPO}/docs/cliente'"
expect "sin Elementor explica el editor de bloques" bash -c "grep -q 'Reemplazar' '${guide}' && ! grep -q Elementor '${guide}'"
echo 'editado' >"${guide}"
foundry client-docs https://otra.example.com
expect "no pisa lo que ya existe" grep -qx editado "${guide}"
foundry client-docs 'javascript:alert(1)'
expect "rechaza una URL no válida" test "${RC}" -ne 0

echo "sin DDEV (CI, servidor)"
cat >"${WORK}/bin/composer" <<'STUB'
#!/usr/bin/env bash
echo "composer $*" >>"${CALLS}"
STUB
cat >"${WORK}/bin/wp" <<'STUB'
#!/usr/bin/env bash
echo "wp $*" >>"${CALLS}"
[[ "$*" != "core is-installed" ]]
STUB
chmod +x "${WORK}/bin/composer" "${WORK}/bin/wp"
mkdir -p "${REPO}/modules/tercero"
echo 'PACKAGES="wp-plugin/tercero"' >"${REPO}/modules/tercero/module.conf"
FOUNDRY_COMPOSER=composer FOUNDRY_WP=wp foundry module enable tercero
expect "FOUNDRY_COMPOSER cambia el comando de Composer" \
  bash -c "grep -qx 'composer require --no-interaction wp-plugin/tercero' '${CALLS}' && ! grep -q '^ddev' '${CALLS}'"
FOUNDRY_WP=wp foundry provision
expect "FOUNDRY_WP cambia el comando de WP-CLI de los módulos" grep -qx "wp option update demo_color verde" "${CALLS}"

echo "load_config"
lc() { # lc <líneas de production.conf…>: carga la config en una subshell; deja OUT y RC
  printf '%s\n' "$@" >"${WORK}/env.conf"
  OUT="$(bash -c 'source "$1/bin/lib/common.sh"; load_config "$2" && echo "PATH=${DEPLOY_PATH} URL=${SITE_URL}"' _ "${REPO}" "${WORK}/env.conf" 2>&1)"
  RC=$?
}
lc 'DEPLOY_HOST=vps.test' 'DEPLOY_USER=deploy'
expect "DEPLOY_PATH y SITE_URL salen del manifiesto" has "${OUT}" "PATH=/srv/www/tienda_pepe URL=https://tiendapepe.es"
lc 'DEPLOY_HOST=vps.test' 'DEPLOY_USER=deploy' 'DEPLOY_PATH=/srv/www/otra' 'SITE_URL=https://staging.tiendapepe.es/'
expect "production.conf los puede fijar a mano" has "${OUT}" "PATH=/srv/www/otra URL=https://staging.tiendapepe.es$"
conf DOMAIN ""
lc 'DEPLOY_HOST=vps.test' 'DEPLOY_USER=deploy'
expect "sin DOMAIN ni SITE_URL avisa de qué falta" bash -c "test $RC -ne 0 && grep -q 'pon DOMAIN en foundry.conf' <<<\"\$1\"" _ "${OUT}"
OUT="$(bash -c 'source "$1/bin/lib/common.sh"; load_config production' _ "${REPO}" 2>&1)"
expect "la plantilla de production.conf exige rellenar el host" has "${OUT}" "DEPLOY_HOST sigue con CHANGE_ME\|Falta la URL"

echo
if ((failures > 0)); then
  echo "${failures} prueba(s) fallida(s)"
  exit 1
fi
echo "Todas las pruebas pasan"
