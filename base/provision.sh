#!/usr/bin/env bash
#
# Configuración común a todos los proyectos: idioma, estadísticas, SEO, marca,
# formulario de contacto y textos legales. Lo ejecuta `bin/foundry provision`
# antes que los módulos, con WP-CLI en $WP y el manifiesto en el entorno.
# Idempotente: rellena lo que falta y no pisa lo que se haya cambiado en el panel.

set -euo pipefail

read -ra wp <<<"${WP:?}"
here="$(cd "$(dirname "$0")" && pwd)"

# El idioma va primero: las páginas que se crean después salen ya traducidas.
bash "${here}/language.sh"
"${wp[@]}" plugin activate contact-form-7 koko-analytics simple-history autodescription --quiet

# El PHP va por stdin: funciona igual con ddev wp, wp local o wp por SSH.
"${wp[@]}" eval-file - "title=${SITE_TITLE}" "color=${BRAND_COLOR}" "accent=${BRAND_ACCENT}" "locale=${LOCALE:-}" \
  <"${here}/provision.php"
if [[ "${LOCALE:-}" == es* ]]; then
  "${wp[@]}" eval-file - "title=${SITE_TITLE}" "modules=${MODULES:-}" <"${here}/legal.php"
fi
