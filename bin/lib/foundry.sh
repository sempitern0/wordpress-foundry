# shellcheck shell=bash
# shellcheck disable=SC2034 # SITE_* las usan los scripts que cargan este fichero
# Manifiesto del sitio (foundry.conf). Un solo cargador para `ddev setup`,
# bin/foundry y bin/deploy: valida al cargar y deja SITE_* listos.

FOUNDRY_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
FOUNDRY_CONF="${FOUNDRY_ROOT}/foundry.conf"
FOUNDRY_MODULES_DIR="${FOUNDRY_ROOT}/modules"

foundry_die() {
  printf '\033[1;31mxx %s\033[0m\n' "$*" >&2
  exit 1
}

# Nombre de carpeta -> nombre de sitio (lo que hacía ddev setup).
foundry_slug() { tr '[:upper:]_. ' '[:lower:]---' <<<"$1" | tr -cd 'a-z0-9-'; }

# load_foundry: carga y valida foundry.conf. Deja SITE_NAME, SITE_SLUG (para
# usuario de sistema y BD), SITE_TITLE, DOMAIN, TIMEZONE, PERMALINKS y MODULES.
load_foundry() {
  [[ -f "${FOUNDRY_CONF}" ]] || foundry_die "No existe ${FOUNDRY_CONF}"
  SITE_NAME="" SITE_TITLE="" DOMAIN="" TIMEZONE="Europe/Madrid" PERMALINKS="/%postname%/" MODULES=""
  # shellcheck source=/dev/null
  source "${FOUNDRY_CONF}"

  [[ -n "${SITE_NAME}" ]] || SITE_NAME="$(foundry_slug "$(basename "${FOUNDRY_ROOT}")")"
  [[ "${SITE_NAME}" =~ ^[a-z][a-z0-9-]{0,30}[a-z0-9]$ ]] ||
    foundry_die "foundry.conf: SITE_NAME '${SITE_NAME}' no válido (minúsculas, números y guiones, empezando por letra, máx. 32)"
  SITE_SLUG="${SITE_NAME//-/_}"
  [[ -n "${SITE_TITLE}" ]] || SITE_TITLE="${SITE_NAME}"
  [[ -z "${DOMAIN}" || "${DOMAIN}" =~ ^[a-z0-9]([a-z0-9.-]*[a-z0-9])?\.[a-z]{2,}$ ]] ||
    foundry_die "foundry.conf: DOMAIN '${DOMAIN}' no válido (p. ej. cliente.com, sin https://)"
  [[ "${TIMEZONE}" =~ ^[A-Za-z_]+(/[A-Za-z0-9_+-]+)*$ ]] || foundry_die "foundry.conf: TIMEZONE '${TIMEZONE}' no válida"
  [[ "${PERMALINKS}" =~ ^/[A-Za-z0-9%_/-]*$ ]] || foundry_die "foundry.conf: PERMALINKS '${PERMALINKS}' no válido"

  local m
  for m in ${MODULES}; do
    foundry_module_exists "${m}" || foundry_die "foundry.conf: el módulo '${m}' de MODULES no existe en modules/"
  done
}

foundry_module_exists() {
  [[ "$1" =~ ^[a-z][a-z0-9-]*$ && -f "${FOUNDRY_MODULES_DIR}/$1/module.conf" ]]
}

foundry_module_active() { [[ " ${MODULES} " == *" $1 "* ]]; }
