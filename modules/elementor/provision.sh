#!/usr/bin/env bash
#
# Activa Elementor y, la primera vez, pone Hello Elementor y los colores del
# manifiesto en los ajustes globales. Lo ejecuta bin/foundry con WP-CLI en $WP.

set -euo pipefail

read -ra wp <<<"${WP:?}"
here="$(cd "$(dirname "$0")" && pwd)"

"${wp[@]}" plugin activate elementor --quiet
# Solo si sigue el tema de serie: el tema propio del cliente no se toca.
if [[ "$("${wp[@]}" option get stylesheet 2>/dev/null | tr -d '\r')" == twentytwentyfive ]]; then
  "${wp[@]}" theme activate hello-elementor
fi
"${wp[@]}" eval-file - "color=${BRAND_COLOR}" "accent=${BRAND_ACCENT}" <"${here}/provision.php"
