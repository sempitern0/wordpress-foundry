#!/usr/bin/env bash
#
# Pedido real por la Store API (la misma que usan el carrito y el checkout por
# bloques). Comprueba IVA, envío y pasarela con los ajustes por defecto del
# módulo (IVA 21 %, envío 4,95 € con IVA, gratis desde 50 €, transferencia).
#
#   modules/shop/tests/order.sh <url-base> <id-de-producto>
#
# El producto debe costar 12,10 € IVA incluido (clase estándar). Crea pedidos
# de verdad: solo para CI, DDEV y el VPS falso, nunca contra producción.
# Requiere curl y jq.

set -uo pipefail

BASE="${1:?Uso: order.sh <url-base> <id-de-producto>}"
BASE="${BASE%/}"
PRODUCT="${2:?Uso: order.sh <url-base> <id-de-producto>}"
CURL=(curl -sk -4 --max-time 30)
API="${BASE}/?rest_route=/wc/store/v1"

failures=0
pass() { printf '  \033[32m✓\033[0m %s\n' "$1"; }
fail() {
  printf '  \033[31m✗\033[0m %s\n' "$1"
  failures=$((failures + 1))
}
check() { if [[ "$2" == "$3" ]]; then pass "$1"; else fail "$1 (esperado: $3, obtenido: $2)"; fi; }

TOKEN="" NONCE=""
# new_cart: carrito vacío nuevo (la Store API lo identifica con Cart-Token).
new_cart() {
  local headers
  headers="$("${CURL[@]}" -D - -o /dev/null "${API}/cart" | tr -d '\r')"
  TOKEN="$(sed -n 's/^[Cc]art-[Tt]oken: //p' <<<"${headers}")"
  NONCE="$(sed -n 's/^[Nn]once: //p' <<<"${headers}")"
}
# api <ruta> <json>: POST autenticado con el carrito actual
api() {
  "${CURL[@]}" -X POST -H "Cart-Token: ${TOKEN}" -H "Nonce: ${NONCE}" \
    -H 'Content-Type: application/json' -d "$2" "${API}$1"
}

echo "Pedido de prueba contra ${BASE} (producto ${PRODUCT})"

new_cart
check "La Store API da un carrito (Cart-Token)" "$([[ -n "${TOKEN}" ]] && echo sí)" "sí"

cart="$(api /cart/add-item "{\"id\": ${PRODUCT}, \"quantity\": 1}")"
check "Precio con IVA: 12,10 €" "$(jq -r '(.totals.total_items | tonumber) + (.totals.total_items_tax | tonumber)' <<<"${cart}" 2>/dev/null)" "1210"
check "IVA del producto: 2,10 €" "$(jq -r '.totals.total_items_tax' <<<"${cart}" 2>/dev/null)" "210"
check "Envío con IVA: 4,95 €" \
  "$(jq -r '(.totals.total_shipping | tonumber) + (.totals.total_shipping_tax | tonumber)' <<<"${cart}" 2>/dev/null)" "495"
check "Total: 17,05 €" "$(jq -r '.totals.total_price' <<<"${cart}" 2>/dev/null)" "1705"
check "Sin envío gratis por debajo de 50 €" \
  "$(jq -r '[.shipping_rates[].shipping_rates[].method_id] | index("free_shipping") == null' <<<"${cart}" 2>/dev/null)" "true"

address='{"first_name":"Prueba","last_name":"Foundry","address_1":"Calle Mayor 1","city":"Madrid",
  "state":"M","postcode":"28013","country":"ES","email":"pedido@example.com","phone":"600000000"}'
order="$(api /checkout "{\"billing_address\": ${address}, \"shipping_address\": ${address}, \"payment_method\": \"bacs\"}")"
check "Pedido creado por transferencia" "$(jq -r '.order_id > 0' <<<"${order}" 2>/dev/null)" "true"
check "Queda en espera del pago" "$(jq -r '.status' <<<"${order}" 2>/dev/null)" "on-hold"

new_cart
cart="$(api /cart/add-item "{\"id\": ${PRODUCT}, \"quantity\": 5}")"
check "Envío gratis desde 50 € (5 × 12,10 €)" \
  "$(jq -r '[.shipping_rates[].shipping_rates[].method_id] | index("free_shipping") != null' <<<"${cart}" 2>/dev/null)" "true"

echo
if ((failures > 0)); then
  echo "Respuesta del último paso:"
  head -c 1500 <<<"${order:-${cart:-}}"
  echo
  echo "${failures} comprobación(es) fallida(s)"
  exit 1
fi
echo "Pedido correcto"
