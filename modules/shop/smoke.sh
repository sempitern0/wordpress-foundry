# shellcheck shell=bash
# shellcheck disable=SC2154 # BASE, CURL… los define .github/scripts/smoke.sh, que carga este fichero
# Smoke test de la tienda. Solo lecturas: no crea carritos ni pedidos (eso es tests/order.sh).

# Las páginas se piden por su slug: funciona con o sin enlaces permanentes.
# Un 200 descarta también el modo «próximamente» de WooCommerce.
# WooCommerce las crea con el slug en el idioma de la web.
shop_slug() { # shop_slug <slug…>: el primero que existe
  local slug
  for slug in "$@"; do
    [[ "$(code "${BASE}/?pagename=${slug}")" == 404 ]] || break
  done
  echo "${slug}"
}
shop_page="$(shop_slug shop tienda)"
for page in "${shop_page}" "$(shop_slug cart carrito)" "$(shop_slug my-account mi-cuenta)"; do
  check "Página ${page} responde 200" "$(code "${BASE}/?pagename=${page}")" "200"
done
# Con el carrito vacío, WooCommerce redirige del checkout al carrito.
check "Checkout con el carrito vacío redirige (302)" "$(code "${BASE}/?pagename=$(shop_slug checkout finalizar-compra)")" "302"

check "Store API pública: productos (200)" "$(code "${BASE}/?rest_route=/wc/store/v1/products")" "200"
check "Store API pública: carrito (200)" "$(code "${BASE}/?rest_route=/wc/store/v1/cart")" "200"
check "REST /wc/v3 exige credenciales (401)" "$(code "${BASE}/?rest_route=/wc/v3/orders")" "401"

shop_html="$("${CURL[@]}" "${BASE}/?pagename=${shop_page}")"
if grep -q 'woocommerce' <<<"${shop_html}"; then pass "La tienda la sirve WooCommerce"; else fail "La tienda la sirve WooCommerce"; fi
