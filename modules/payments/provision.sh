#!/usr/bin/env bash
#
# Crea la página de pagos con los enlaces PAYMENTS_* de foundry.conf. Lo ejecuta
# bin/foundry (provision / module enable) con el comando de WP-CLI en $WP.
# Idempotente: sin enlaces deja un borrador; al ponerlos lo publica, y después
# manda el panel.

set -euo pipefail

read -ra wp <<<"${WP:?}"
here="$(cd "$(dirname "$0")" && pwd)"
warn() { printf '\033[1;33m!! %s\033[0m\n' "$*" >&2; }
die() { printf '\033[1;31mxx %s\033[0m\n' "$*" >&2; exit 1; }

# check_link <variable> <patrón> <ejemplo>: solo enlaces públicos de Stripe. Se mira
# aquí y sin repetir el valor: si alguien pega una clave, DDEV la imprimiría al fallar.
check_link() {
  local url="${!1:-}"
  [[ -n "${url}" ]] || return 0
  [[ "${url}" =~ $2 ]] || die "$1 no es un enlace de Stripe válido: debe ser $3"
  [[ "${url##*/}" != test_* ]] || warn "$1 es un enlace de prueba: no cobra y en producción no se muestra"
}
pay='^https://(buy|donate)\.stripe\.com/[A-Za-z0-9_]+$'
check_link PAYMENTS_ONE_OFF_URL "${pay}" 'https://buy.stripe.com/…'
check_link PAYMENTS_RECURRING_URL "${pay}" 'https://buy.stripe.com/…'
check_link PAYMENTS_DONATION_URL "${pay}" 'https://donate.stripe.com/… o https://buy.stripe.com/…'
check_link PAYMENTS_PORTAL_URL '^https://billing\.stripe\.com/p/login/[A-Za-z0-9_]+$' 'https://billing.stripe.com/p/login/…'
if [[ -n "${PAYMENTS_PORTAL_URL:-}" && -z "${PAYMENTS_RECURRING_URL:-}" ]]; then
  die "PAYMENTS_PORTAL_URL necesita además el enlace de la cuota (PAYMENTS_RECURRING_URL)"
fi

# El PHP va por stdin: funciona igual con ddev wp, wp local o wp por SSH.
"${wp[@]}" eval-file - \
  "one_off=${PAYMENTS_ONE_OFF_URL:-}" \
  "recurring=${PAYMENTS_RECURRING_URL:-}" \
  "donation=${PAYMENTS_DONATION_URL:-}" \
  "portal=${PAYMENTS_PORTAL_URL:-}" \
  "locale=${LOCALE:-}" \
  <"${here}/provision.php"
