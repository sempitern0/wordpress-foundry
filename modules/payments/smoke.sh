# shellcheck shell=bash
# shellcheck disable=SC2154 # BASE, CURL… los define .github/scripts/smoke.sh, que carga este fichero
# Smoke test de los pagos. Solo lecturas: no abre los enlaces de Stripe.

payments_page="pagos"
[[ "$(code -L "${BASE}/?pagename=${payments_page}")" == 404 ]] && payments_page="payments"
if [[ -z "${PAYMENTS_ONE_OFF_URL:-}${PAYMENTS_RECURRING_URL:-}${PAYMENTS_DONATION_URL:-}" ]]; then
  check "Sin enlaces, la página de pagos no es pública" "$(code -L "${BASE}/?pagename=${payments_page}")" "404"
else
  payments_html="$("${CURL[@]}" -L "${BASE}/?pagename=${payments_page}")"
  if grep -qE 'href="https://(buy|donate)\.stripe\.com/' <<<"${payments_html}"; then pass "La página de pagos enlaza a Stripe"; else fail "La página de pagos enlaza a Stripe"; fi
  if grep -qE '(src|srcset|action)="[^"]*stripe|<link[^>]+stripe' <<<"${payments_html}"; then fail "La página no carga nada de Stripe"; else pass "La página no carga nada de Stripe"; fi
  check "Ni pone cookies" "$("${CURL[@]}" -L -D - -o /dev/null "${BASE}/?pagename=${payments_page}" | grep -ci '^set-cookie:')" "0"
fi
