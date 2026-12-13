# shellcheck shell=bash
# shellcheck disable=SC2034,SC2153 # variables usadas por los scripts que cargan este fichero
# Funciones compartidas por bin/deploy, bin/rollback, bin/preview y bin/server-init.

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck source=bin/lib/foundry.sh
source "${ROOT}/bin/lib/foundry.sh"

say()  { printf '\n\033[1;32m==> %s\033[0m\n' "$*"; }
warn() { printf '\033[1;33m!! %s\033[0m\n' "$*" >&2; }
die()  { printf '\033[1;31mxx %s\033[0m\n' "$*" >&2; exit 1; }

# load_config <entorno|ruta.conf>
# Carga foundry.conf y después deploy/<entorno>.conf (o el fichero indicado),
# que puede fijar cualquier valor. Prepara SSH/RSYNC_RSH.
load_config() {
  local target="${1:-}"
  [[ -n "${target}" ]] || die "Indica el entorno, p. ej.: $(basename "$0") production"

  local conf
  if [[ -f "${target}" ]]; then
    conf="${target}"
  else
    conf="${ROOT}/deploy/${target}.conf"
  fi
  [[ -f "${conf}" ]] || die "No existe ${conf}"

  load_foundry
  # Valores por defecto a partir del manifiesto (como provision-site.sh).
  DEPLOY_PATH="/srv/www/${SITE_SLUG}" SITE_URL="${DOMAIN:+https://${DOMAIN}}"
  DEPLOY_PORT="22" KEEP_RELEASES="5" WP_CLI="wp" SSH_OPTS=""
  # shellcheck source=/dev/null
  source "${conf}"

  [[ -n "${SITE_URL}" ]] || die "Falta la URL: pon DOMAIN en foundry.conf (o SITE_URL en ${conf})"
  local var
  for var in DEPLOY_HOST DEPLOY_USER DEPLOY_PATH SITE_URL; do
    [[ -n "${!var:-}" ]] || die "${conf}: falta ${var}"
    [[ "${!var}" != *CHANGE_ME* ]] || die "${conf}: ${var} sigue con CHANGE_ME"
  done
  # El nombre forma parte de la ruta y de la dirección (deploy/preview.conf).
  [[ "$(basename "${conf}")" != preview.conf || "${PREVIEW_NAME:-}" =~ ^[a-z][a-z0-9-]{0,30}[a-z0-9]-[a-z0-9]{10}$ ]] ||
    die "PREVIEW_NAME no válido: créalo con bin/preview name"
  [[ "${DEPLOY_PATH}" =~ ^/[A-Za-z0-9._/-]+$ ]] || die "DEPLOY_PATH inválido: ${DEPLOY_PATH}"
  [[ "${KEEP_RELEASES}" =~ ^[0-9]+$ && "${KEEP_RELEASES}" -ge 2 ]] || die "KEEP_RELEASES debe ser >= 2"
  # Una sola ruta o comando, sin espacios ni argumentos. Para un .phar, dale
  # permisos de ejecución (chmod +x) y pon su ruta.
  [[ "${WP_CLI}" =~ ^[A-Za-z0-9._/-]+$ ]] || die "WP_CLI inválido: '${WP_CLI}' (una sola ruta, sin espacios)"

  SITE_URL="${SITE_URL%/}"
  # shellcheck disable=SC2206 # SSH_OPTS se parte en palabras a propósito
  SSH=(ssh -p "${DEPLOY_PORT}" -o BatchMode=yes ${SSH_OPTS} "${DEPLOY_USER}@${DEPLOY_HOST}")
  RSYNC_RSH="ssh -p ${DEPLOY_PORT} -o BatchMode=yes ${SSH_OPTS}"
  export RSYNC_RSH
}

# remote <script> [args...]: ejecuta un script bash en el servidor.
remote() {
  local script="$1"
  shift
  # ssh une los argumentos en una cadena que el shell remoto vuelve a partir:
  # se escapan uno a uno para que lleguen intactos como $1, $2…
  local args=""
  (($# == 0)) || args="$(printf '%q ' "$@")"
  # El script va en una función: bash la analiza entera antes de ejecutarla, así
  # que ningún comando remoto puede "comerse" el resto del script desde stdin.
  "${SSH[@]}" "bash -s -- ${args}" <<<"set -euo pipefail
__main() {
${script}
}
__main \"\$@\" </dev/null"
}

# Script remoto: apunta current a releases/<id> de forma atómica.
# shellcheck disable=SC2016 # se expande en el servidor
REMOTE_SWITCH='
path="$1"; id="$2"
cd "$path"
[[ -d "releases/$id" ]] || { echo "No existe releases/$id" >&2; exit 1; }
ln -sfn "releases/$id" current.tmp
mv -Tf current.tmp current
'
