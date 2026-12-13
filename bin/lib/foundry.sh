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

# foundry_literal <fichero>: solo líneas CLAVE=valor con valores literales. El
# manifiesto puede llegar de fuera (WordPress Factory) y se carga con `source`: sin
# esto, un $(…) se ejecutaría antes de validar nada.
foundry_literal() {
  local sq="'" line n=0 value
  value="((${sq}[^${sq}]*${sq}|\\\\${sq})+|\"[^\"\$\`\\\\]*\"|[A-Za-z0-9._/%:@+,-]*)"
  local key seen=" "
  while IFS= read -r line || [[ -n "${line}" ]]; do
    n=$((n + 1))
    [[ "${line}" =~ ^[[:space:]]*(#.*)?$ || "${line}" =~ ^[A-Z][A-Z0-9_]*=${value}([[:space:]]+#.*|[[:space:]]*)$ ]] ||
      foundry_die "foundry.conf: línea ${n} no válida: solo se admite CLAVE='valor', sin código"
    [[ "${line}" =~ ^[A-Z] ]] || continue
    key=${line%%=*}
    [[ "${seen}" != *" ${key} "* ]] || foundry_die "foundry.conf: campo repetido no válido: ${key}"
    seen+="${key} "
    case "${key}" in
      CONTRACT|STACK|SITE_NAME|SITE_TITLE|DOMAIN|ADMIN_USER|ADMIN_EMAIL|LOCALE|BRAND_COLOR|BRAND_ACCENT|TIMEZONE|LANGUAGES|PERMALINKS|MODULES) ;;
      *) grep -qs "^${key}=" "${FOUNDRY_MODULES_DIR}"/*/settings.conf || foundry_die "foundry.conf: campo no válido: ${key}" ;;
    esac
  done <"$1"
}

# load_foundry: carga y valida foundry.conf. Deja SITE_NAME, SITE_SLUG (para
# usuario de sistema y BD), SITE_TITLE, DOMAIN, ADMIN_USER, ADMIN_EMAIL, LOCALE,
# BRAND_COLOR, BRAND_ACCENT, TIMEZONE, PERMALINKS y MODULES.
load_foundry() {
  [[ -f "${FOUNDRY_CONF}" ]] || foundry_die "No existe ${FOUNDRY_CONF}"
  CONTRACT="" STACK="" SITE_NAME="" SITE_TITLE="" DOMAIN="" TIMEZONE="Europe/Madrid" PERMALINKS="/%postname%/" MODULES=""
  ADMIN_USER="" ADMIN_EMAIL="" LOCALE="es_ES" BRAND_COLOR="#1d2327" BRAND_ACCENT="#2271b1"
  foundry_literal "${FOUNDRY_CONF}"
  # shellcheck source=/dev/null
  source "${FOUNDRY_CONF}"

  # Contrato con WordPress Factory (contract.json). Las mismas reglas que aquí.
  [[ -z "${CONTRACT}" || "${CONTRACT}" == 1 ]] ||
    foundry_die "foundry.conf: CONTRACT '${CONTRACT}' no válido: esta plantilla entiende la versión 1"
  [[ -z "${STACK}" || "${STACK}" == wordpress ]] ||
    foundry_die "foundry.conf: STACK '${STACK}' no válido: este repositorio es la plantilla WordPress"

  [[ -n "${SITE_NAME}" ]] || SITE_NAME="$(foundry_slug "$(basename "${FOUNDRY_ROOT}")")"
  [[ "${SITE_NAME}" =~ ^[a-z][a-z0-9-]{0,30}[a-z0-9]$ ]] ||
    foundry_die "foundry.conf: SITE_NAME '${SITE_NAME}' no válido (minúsculas, números y guiones, empezando por letra, máx. 32)"
  SITE_SLUG="${SITE_NAME//-/_}"
  [[ -n "${SITE_TITLE}" ]] || SITE_TITLE="${SITE_NAME}"
  [[ -z "${DOMAIN}" || "${DOMAIN}" =~ ^[a-z0-9]([a-z0-9.-]*[a-z0-9])?\.[a-z]{2,}$ ]] ||
    foundry_die "foundry.conf: DOMAIN '${DOMAIN}' no válido (p. ej. cliente.com, sin https://)"
  [[ -n "${ADMIN_USER}" ]] || ADMIN_USER="admin"
  [[ "${ADMIN_USER}" =~ ^[a-z0-9][a-z0-9._-]{0,59}$ ]] || foundry_die "foundry.conf: ADMIN_USER '${ADMIN_USER}' no válido"
  [[ -n "${ADMIN_EMAIL}" ]] || ADMIN_EMAIL="admin@${SITE_NAME}.ddev.site"
  [[ "${ADMIN_EMAIL}" =~ ^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$ ]] ||
    foundry_die "foundry.conf: ADMIN_EMAIL '${ADMIN_EMAIL}' no válido"
  [[ -z "${LOCALE}" || "${LOCALE}" =~ ^[a-z]{2,3}(_[A-Z]{2})?(_[a-z]+)?$ ]] ||
    foundry_die "foundry.conf: LOCALE '${LOCALE}' no válido (p. ej. es_ES; vacío = inglés)"
  : "${BRAND_COLOR:=#1d2327}" "${BRAND_ACCENT:=#2271b1}" "${TIMEZONE:=Europe/Madrid}" "${PERMALINKS:=/%postname%/}"
  local color
  for color in BRAND_COLOR BRAND_ACCENT; do
    [[ "${!color}" =~ ^#[0-9A-Fa-f]{6}$ ]] || foundry_die "foundry.conf: ${color} '${!color}' no válido (#rrggbb)"
  done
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
