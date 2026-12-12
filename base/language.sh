#!/usr/bin/env bash
#
# Instala el idioma del manifiesto (LOCALE) en WordPress, los plugins y los temas.
# Va antes de activar plugins: los que crean páginas, como WooCommerce, las crean
# ya traducidas. Sin conexión avisa y sigue. Lo ejecuta `bin/foundry language`.

set -euo pipefail

[[ -n "${LOCALE:-}" ]] || exit 0
read -ra wp <<<"${WP:?}"
warn() { printf '\033[1;33m!! %s\033[0m\n' "$*" >&2; }

# Si ya se eligió un idioma en el panel, se respeta.
if [[ -z "$("${wp[@]}" option get WPLANG 2>/dev/null | tr -d '\r')" ]]; then
  "${wp[@]}" language core install "${LOCALE}" --activate || warn "No se ha podido instalar el idioma ${LOCALE}"
fi
"${wp[@]}" language plugin install --all "${LOCALE}" --quiet >/dev/null || warn "Faltan traducciones de algún plugin"
"${wp[@]}" language theme install --all "${LOCALE}" --quiet >/dev/null || warn "Faltan traducciones de algún tema"
