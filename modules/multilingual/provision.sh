#!/usr/bin/env bash
#
# Da de alta en Polylang el idioma principal (LOCALE) y los de MULTILINGUAL_LOCALES.
# Lo ejecuta bin/foundry (provision / module enable) con el comando de WP-CLI en $WP.
# Idempotente: solo añade los idiomas que faltan; no borra ninguno.

set -euo pipefail

read -ra wp <<<"${WP:?}"
here="$(cd "$(dirname "$0")" && pwd)"
warn() { printf '\033[1;33m!! %s\033[0m\n' "$*" >&2; }
die() { printf '\033[1;31mxx %s\033[0m\n' "$*" >&2; exit 1; }

primary="${LOCALE:-en_US}"
read -ra extra <<<"${MULTILINGUAL_LOCALES-en_US}"
[[ ${#extra[@]} -gt 0 ]] || die "MULTILINGUAL_LOCALES está vacío: pon al menos un idioma extra (p. ej. en_US)"
for locale in "${extra[@]}"; do
  [[ "${locale}" =~ ^[a-z]{2,3}(_[A-Z]{2})?(_[a-z]+)?$ ]] ||
    die "MULTILINGUAL_LOCALES: '${locale}' no válido (p. ej. en_US)"
  [[ "${locale}" != "${primary}" ]] || die "MULTILINGUAL_LOCALES repite el idioma principal (${primary})"
done
[[ $(printf '%s\n' "${extra[@]}" | sort -u | wc -l) -eq ${#extra[@]} ]] ||
  die "MULTILINGUAL_LOCALES tiene idiomas repetidos"

if [[ " ${MODULES:-} " == *" shop "* ]]; then
  warn "Con la tienda, los productos y el carrito quedan en el idioma principal: traducirlos requiere Polylang for WooCommerce (de pago)"
fi

"${wp[@]}" plugin activate polylang --quiet
# Traducciones de cada idioma extra (en_US viene con WordPress). Sin conexión avisa y sigue.
for locale in "${extra[@]}"; do
  [[ "${locale}" == en_US ]] && continue
  "${wp[@]}" language core install "${locale}" --quiet >/dev/null || warn "No se ha podido instalar el idioma ${locale}"
  "${wp[@]}" language plugin install --all "${locale}" --quiet >/dev/null || warn "Faltan traducciones de algún plugin en ${locale}"
  "${wp[@]}" language theme install --all "${locale}" --quiet >/dev/null || warn "Faltan traducciones de algún tema en ${locale}"
done
# El PHP va por stdin: funciona igual con ddev wp, wp local o wp por SSH.
"${wp[@]}" eval-file - "${primary}" "${extra[@]}" <"${here}/provision.php"
