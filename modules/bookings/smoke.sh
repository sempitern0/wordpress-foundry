# shellcheck shell=bash
# shellcheck disable=SC2154 # BASE, CURL… los define .github/scripts/smoke.sh, que carga este fichero
# Smoke test de las reservas. Solo lecturas: no reserva (eso es tests/booking.sh).

booking_page="reservar"
[[ "$(code -L "${BASE}/?pagename=${booking_page}")" == 404 ]] && booking_page="book"
check "Página de reservas (${booking_page}) responde 200" "$(code -L "${BASE}/?pagename=${booking_page}")" "200"

booking_html="$("${CURL[@]}" -L "${BASE}/?pagename=${booking_page}")"
if grep -q 'ssa/v1/embed-inner' <<<"${booking_html}"; then pass "La página carga el formulario de reservas"; else fail "La página carga el formulario de reservas"; fi
check "La lista de citas exige credenciales (401)" "$(code "${BASE}/?rest_route=/ssa/v1/appointments")" "401"
check "Los huecos libres exigen el nonce de la página (401)" "$(code "${BASE}/?rest_route=/ssa/v1/appointment_types/1/availability")" "401"
