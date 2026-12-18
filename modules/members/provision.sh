#!/usr/bin/env bash
#
# Crea los niveles de acceso de MEMBERS_ROLES y la página del área privada. Lo ejecuta
# bin/foundry (provision / module enable) con el comando de WP-CLI en $WP.
# Idempotente: solo configura la primera vez; después manda el panel.

set -euo pipefail

read -ra wp <<<"${WP:?}"
here="$(cd "$(dirname "$0")" && pwd)"

"${wp[@]}" plugin activate members --quiet
# El PHP va por stdin: funciona igual con ddev wp, wp local o wp por SSH.
"${wp[@]}" eval-file - "roles=${MEMBERS_ROLES-Socio}" "locale=${LOCALE:-}" <"${here}/provision.php"
