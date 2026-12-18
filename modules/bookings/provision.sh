#!/usr/bin/env bash
#
# Configura las reservas con los ajustes BOOKINGS_* de foundry.conf. Lo ejecuta
# bin/foundry (provision / module enable) con el comando de WP-CLI en $WP.
# Idempotente: el servicio y la página se crean una sola vez; después manda el panel.

set -euo pipefail

read -ra wp <<<"${WP:?}"
here="$(cd "$(dirname "$0")" && pwd)"

"${wp[@]}" plugin activate simply-schedule-appointments --quiet
# El PHP va por stdin: funciona igual con ddev wp, wp local o wp por SSH.
"${wp[@]}" eval-file - \
  "service=${BOOKINGS_SERVICE-Cita}" \
  "duration=${BOOKINGS_DURATION-30}" \
  "days=${BOOKINGS_DAYS-1 2 3 4 5}" \
  "hours=${BOOKINGS_HOURS-09:00-14:00}" \
  "accent=${BRAND_ACCENT:-}" \
  "locale=${LOCALE:-}" \
  <"${here}/provision.php"
