# shellcheck shell=bash
# shellcheck disable=SC2154 # BASE, CURL… los define .github/scripts/smoke.sh, que carga este fichero
# Smoke test de los idiomas. Solo lecturas.

# Polylang declara en el <head> de cada página sus versiones (hreflang): la
# portada tiene que listar el principal y los extra, y cada una responder 200.
home_html="$("${CURL[@]}" "${BASE}/")"
mapfile -t versions < <(grep -oE '<link[^>]+hreflang="[^"]+"[^>]*>' <<<"${home_html}" | grep -v 'x-default' | grep -oE 'href="[^"]+"' | cut -d'"' -f2 | sort -u)
expected=$((1 + $(wc -w <<<"${MULTILINGUAL_LOCALES:-en_US}")))
check "La portada declara ${expected} idiomas (hreflang)" "${#versions[@]}" "${expected}"
for url in "${versions[@]}"; do
  check "Portada ${url#"${BASE}"} responde 200" "$(code "${url}")" "200"
done
