# shellcheck shell=bash
# shellcheck disable=SC2154 # BASE, CURL… los define .github/scripts/smoke.sh, que carga este fichero
# Smoke test del área privada, como visitante. Solo lecturas; el acceso con
# sesión y las fugas de contenido se prueban en tests/access.sh.

members_page="area-privada"
[[ "$(code "${BASE}/?pagename=${members_page}")" == 404 ]] && members_page="members-area"
members_final="$("${CURL[@]}" -L -o /dev/null -w '%{url_effective}' "${BASE}/?pagename=${members_page}")"
if [[ "${members_final}" == *wp-login.php* ]]; then pass "El área privada pide iniciar sesión"; else fail "El área privada pide iniciar sesión (acaba en ${members_final})"; fi
members_sitemap="$("${CURL[@]}" -L "${BASE}/sitemap.xml")"
if [[ "${members_sitemap}" == *"<urlset"* && "${members_sitemap}" != *"/${members_page}/"* ]]; then pass "El sitemap no incluye el área privada"; else fail "El sitemap no incluye el área privada"; fi
