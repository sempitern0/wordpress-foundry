# shellcheck shell=bash
# shellcheck disable=SC2154 # BASE, CURL… los define .github/scripts/smoke.sh, que carga este fichero
# Smoke test de Elementor. Solo lecturas.

elementor_html="$("${CURL[@]}" "${BASE}/")"
if grep -qi 'fonts\.g\(oogleapis\|static\)\.com' <<<"${elementor_html}"; then fail "Sin Google Fonts"; else pass "Sin Google Fonts"; fi
if grep -qi 'content="Elementor' <<<"${elementor_html}"; then fail "Sin la versión de Elementor"; else pass "Sin la versión de Elementor"; fi
