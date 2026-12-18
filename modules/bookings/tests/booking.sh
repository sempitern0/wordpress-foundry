#!/usr/bin/env bash
#
# Reserva real con la API pública de Simply Schedule Appointments, la misma que
# usa el formulario de la página de reservas. Comprueba que el primer servicio
# tiene huecos, que se puede reservar y que el hueco deja de ofrecerse.
#
#   modules/bookings/tests/booking.sh <url-base>
#
# Crea citas de verdad: solo para CI, DDEV y el VPS falso, nunca contra producción.
# Requiere curl y jq.

set -uo pipefail

BASE="${1:?Uso: booking.sh <url-base>}"
BASE="${BASE%/}"
CURL=(curl -sk -4 --max-time 30)

failures=0
pass() { printf '  \033[32m✓\033[0m %s\n' "$1"; }
fail() {
  printf '  \033[31m✗\033[0m %s\n' "$1"
  failures=$((failures + 1))
}
check() { if [[ "$2" == "$3" ]]; then pass "$1"; else fail "$1 (esperado: $3, obtenido: $2)"; fi; }

page="reservar"
[[ "$("${CURL[@]}" -L -o /dev/null -w '%{http_code}' "${BASE}/?pagename=${page}")" == 404 ]] && page="book"

# El formulario va en un iframe que trae el nonce público de la API.
frame="$("${CURL[@]}" -L "${BASE}/?pagename=${page}" | grep -oE "<iframe[^>]+src=['\"][^'\"]+" | head -1 | sed -E "s/.*src=['\"]//; s/&#0?38;/\&/g; s/&amp;/\&/g")"
nonce="$("${CURL[@]}" "${frame}" | grep -oE '"public_nonce":"[^"]+"' | head -1 | cut -d'"' -f4)"
check "La página de reservas da el nonce público" "$([[ -n "${nonce}" ]] && echo sí)" "sí"
API=("${CURL[@]}" -H "X-Public-Nonce: ${nonce}")

slots() { "${API[@]}" "${BASE}/?rest_route=/ssa/v1/appointment_types/1/availability" | jq -r '.data[]?.start_date'; }
first="$(slots | head -1)"
check "El primer servicio tiene huecos libres" "$([[ -n "${first}" ]] && echo sí)" "sí"

booked="$("${API[@]}" -H 'Content-Type: application/json' -X POST "${BASE}/?rest_route=/ssa/v1/appointments" \
  -d "$(jq -n --arg start "${first}" '{appointment_type_id: 1, start_date: $start, customer_timezone: "Europe/Madrid",
        customer_information: {Name: "Cliente de prueba", Email: "cliente@example.test"}}')")"
check "La reserva queda confirmada" "$(jq -r '.data.status // .message' <<<"${booked}")" "booked"
check "A la hora elegida" "$(jq -r '.data.start_date // empty' <<<"${booked}")" "${first}"
check "El hueco deja de ofrecerse" "$(slots | grep -cx "${first}")" "0"

echo
if ((failures > 0)); then
  printf '\033[31m%d comprobación(es) fallida(s)\033[0m\n' "${failures}"
  exit 1
fi
printf '\033[32mReserva correcta\033[0m\n'
