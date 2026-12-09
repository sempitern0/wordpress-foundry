#!/usr/bin/env bash
#
# Configura la tienda con los ajustes SHOP_* de foundry.conf. Lo ejecuta
# bin/foundry (provision / module enable) con el comando de WP-CLI en $WP.
# Idempotente: cada pasada deja la tienda como dice el manifiesto.

set -euo pipefail

read -ra wp <<<"${WP:?}"
here="$(cd "$(dirname "$0")" && pwd)"

"${wp[@]}" plugin activate woocommerce --quiet
# El PHP va por stdin: funciona igual con ddev wp, wp local o wp por SSH.
"${wp[@]}" eval-file - \
  "country=${SHOP_COUNTRY:-ES:M}" \
  "currency=${SHOP_CURRENCY:-EUR}" \
  "payments=${SHOP_PAYMENTS-bacs cod}" \
  "flat_rate=${SHOP_FLAT_RATE-4.95}" \
  "free_from=${SHOP_FREE_FROM-50}" \
  <"${here}/provision.php"
