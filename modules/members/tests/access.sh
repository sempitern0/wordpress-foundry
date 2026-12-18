#!/usr/bin/env bash
#
# Quién ve qué en el área privada. Crea una página hija con un texto secreto y
# tres cuentas de prueba (socio, suscriptor y editor), entra con cada una por el
# login de WordPress y busca el secreto por todas las vías. Al acabar lo borra.
#
#   WP="ddev wp" modules/members/tests/access.sh <url-base>
#
# Crea usuarios: solo para CI, DDEV y el VPS falso, nunca contra producción.
# Requiere curl, openssl y WP-CLI (WP, por defecto `wp`).

set -uo pipefail

BASE="${1:?Uso: access.sh <url-base>}"
BASE="${BASE%/}"
read -ra wp <<<"${WP:-wp}"
CURL=(curl -sk -4 --max-time 30)
tmp="$(mktemp -d)"
users=() child="" landing=""

failures=0
pass() { printf '  \033[32m✓\033[0m %s\n' "$1"; }
fail() {
  printf '  \033[31m✗\033[0m %s\n' "$1"
  failures=$((failures + 1))
}
check() { if [[ "$2" == "$3" ]]; then pass "$1"; else fail "$1 (esperado: $3, obtenido: $2)"; fi; }
run() { "${wp[@]}" "$@" 2>/dev/null </dev/null | tr -d '\r'; }
# shellcheck disable=SC2329 # la llama el trap
cleanup() {
  [[ -n "${child}" ]] && run post delete "${child}" --force >/dev/null
  for u in "${users[@]}"; do run user delete "${u}" --yes >/dev/null; done
  rm -rf "${tmp}"
}
trap cleanup EXIT

page="$(run option get foundry_members_page)"
role="$(run post meta get "${page}" _members_access_role)"
[[ -n "${page}" && -n "${role}" ]] || {
  echo "No hay área privada: ejecuta antes bin/foundry provision" >&2
  exit 1
}
secret="secreto$(openssl rand -hex 8)"
password="$(openssl rand -hex 16)"
# La hija no lleva permisos propios: los hereda.
child="$(run post create --post_type=page --post_status=publish --post_title='Acta de prueba' \
  --post_parent="${page}" --post_content="${secret}" --porcelain)"
url="$(run post list --post__in="${child}" --post_type=page --field=url)"

# session <rol>: crea una cuenta con ese rol, deja su sesión en $tmp/<rol> y en
# $landing adónde lleva el login. Sin subshell: $users es lo que borra cleanup.
session() {
  local login="prueba-$1-${RANDOM}"
  users+=("$(run user create "${login}" "${login}@example.test" --role="$1" --user_pass="${password}" --porcelain)")
  landing="$("${CURL[@]}" -o /dev/null -w '%{redirect_url}' -c "${tmp}/$1" -b 'wordpress_test_cookie=WP%20Cookie%20check' \
    --data-urlencode "log=${login}" --data-urlencode "pwd=${password}" -d 'testcookie=1' "${BASE}/wp/wp-login.php")"
}
seen() { if grep -q "${secret}"; then echo sí; else echo no; fi; }

echo "Visitante"
out="$("${CURL[@]}" -o "${tmp}/body" -w '%{http_code} %{redirect_url}' "${url}")"
check "La página lleva al login y vuelve a ella" \
  "$([[ "${out}" == 302*wp-login.php*redirect_to=* ]] && echo sí)" "sí"
check "La redirección no lleva el contenido" "$(seen <"${tmp}/body")" "no"
for path in "/?s=${secret}&feed=rss2" "/?rest_route=/wp/v2/pages/${child}" "/?rest_route=/wp/v2/pages&per_page=100" \
  "/?rest_route=/oembed/1.0/embed&url=${url}" "/?page_id=${child}&embed=true" "/?page_id=${child}&feed=rss2"; do
  check "Sin contenido en ${path%%"${secret}"*}" "$("${CURL[@]}" -L "${BASE}${path}" | grep -v '<title>' | grep -v 'rel="self"' | seen)" "no"
done
link="${url#"${BASE}"}"
check "El buscador no delata la página" "$("${CURL[@]}" -L "${BASE}/?s=${secret}" | grep -A3 'wp-block-post-title\|entry-title' | grep -c "${link}")" "0"
check "Ni el sitemap" "$("${CURL[@]}" -L "${BASE}/sitemap.xml" | grep '<loc>' | grep -cF "${link}")" "0"

echo "Socio (${role})"
session "${role}"
check "Al entrar va al área privada" "${landing}" "$(run post list --post__in="${page}" --post_type=page --field=url)"
check "Lee la página" "$("${CURL[@]}" -b "${tmp}/${role}" "${url}" | seen)" "sí"
check "La encuentra en el buscador" "$("${CURL[@]}" -L -b "${tmp}/${role}" "${BASE}/?s=${secret}" | grep -c "${link}" | sed 's/^[1-9].*/sí/')" "sí"
check "No entra en el panel" "$("${CURL[@]}" -o /dev/null -w '%{http_code}' -b "${tmp}/${role}" "${BASE}/wp/wp-admin/index.php")" "302"
check "Ni en el editor" "$("${CURL[@]}" -o /dev/null -w '%{http_code}' -b "${tmp}/${role}" "${BASE}/wp/wp-admin/post-new.php")" "403"
check "Sí en su perfil" "$("${CURL[@]}" -o /dev/null -w '%{http_code}' -b "${tmp}/${role}" "${BASE}/wp/wp-admin/profile.php")" "200"

echo "Cuenta sin ese nivel (subscriber)"
session subscriber
out="$("${CURL[@]}" -b "${tmp}/subscriber" -w '\n%{http_code}' "${url}")"
check "Recibe 403" "$(tail -1 <<<"${out}")" "403"
check "Sin contenido, tampoco en la meta descripción" "$(seen <<<"${out}")" "no"

echo "Equipo (editor)"
session editor
check "Lee la página" "$("${CURL[@]}" -b "${tmp}/editor" "${url}" | seen)" "sí"
check "Entra en el panel" "$("${CURL[@]}" -o /dev/null -w '%{http_code}' -b "${tmp}/editor" "${BASE}/wp/wp-admin/index.php")" "200"

echo
if ((failures > 0)); then
  printf '\033[31m%d comprobación(es) fallida(s)\033[0m\n' "${failures}"
  exit 1
fi
printf '\033[32mAcceso correcto\033[0m\n'
