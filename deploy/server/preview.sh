#!/usr/bin/env bash
#
# Vistas previas en un servidor solo para ellas. Como root:
#
#   deploy/server/preview.sh install <dominio>   una vez, desde la copia de la plantilla
#
# Instala esta carpeta en /opt/foundry-preview/wordpress y deja al usuario de despliegue
# pedir con sudo solo estas órdenes (las usa bin/preview):
#
#   foundry-preview-wordpress create <nombre>   usuario, base de datos, php-fpm y nginx de
#                                               https://<nombre>.<dominio>
#   foundry-preview-wordpress delete <nombre>   guarda una copia y lo borra todo
#   foundry-preview-wordpress list              fecha de alta y nombre de cada una
#
# <nombre> es <sitio>-<10 caracteres al azar>. En el servidor todo se llama pv_<azar>: cabe
# en un usuario de sistema y no puede coincidir con una cuenta ni con un sitio. root nunca
# ejecuta código del cliente: solo la copia de /opt, que el usuario de despliegue no escribe.

set -euo pipefail

STACK=wordpress
HERE="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
CONF=/etc/foundry-preview.conf
SITES=/etc/foundry-previews
DEPLOY_USER=deploy
COPIES=/var/backups/foundry-previews
log() { printf '\033[1;32m==> %s\033[0m\n' "$*"; }
die() {
  printf '\033[1;31mxx %s\033[0m\n' "$*" >&2
  exit 1
}

# Con systemd recarga el servicio; sin él (contenedores), nginx si está en marcha.
reload_nginx() {
  nginx -t 2>&1 | tail -n 1
  if [[ -d /run/systemd/system ]]; then
    systemctl reload nginx
  elif [[ -s /run/nginx.pid ]]; then
    nginx -s reload
  fi
}

cmd_install() {
  local domain="${1:-}" app="/opt/foundry-preview/${STACK}" bin="/usr/local/sbin/foundry-preview-${STACK}" tmp
  [[ "${domain}" =~ ^[a-z0-9]([a-z0-9.-]*[a-z0-9])?\.[a-z]{2,}$ && ${#domain} -le 100 ]] || die "Uso: $0 install <dominio de las vistas previas>"
  id -u "${DEPLOY_USER}" >/dev/null 2>&1 || die "No existe el usuario ${DEPLOY_USER} (ver deploy/README.md)"
  command -v visudo >/dev/null || die "Falta sudo: apt install sudo"
  [[ -f "/etc/letsencrypt/live/${domain}/fullchain.pem" ]] || die "Falta el certificado comodín de *.${domain} (ver deploy/README.md, «Vistas previas»)"
  if [[ -f "${CONF}" ]] && ! grep -qx "PREVIEW_DOMAIN='${domain}'" "${CONF}"; then
    die "Este servidor ya tiene otro dominio de vistas previas en ${CONF}"
  fi

  install -d -m 755 "${app}" "${SITES}" /srv/www
  if [[ "${HERE}" != "${app}" ]]; then
    cp -R --no-preserve=ownership "${HERE}/." "${app}/"
    chmod -R go-w "${app}"
  fi
  ln -sfn "${app}/preview.sh" "${bin}"
  [[ -f "${CONF}" ]] || printf "PREVIEW_DOMAIN='%s'\nMAX_PREVIEWS=40   # entre todas las plantillas\nCOPY_DAYS=30      # copias de las vistas previas de WordPress borradas\n" "${domain}" >"${CONF}"

  # Sin un sitio por defecto, nginx enseñaría la primera vista previa a quien pidiera
  # cualquier otro subdominio (el comodín los acepta todos).
  rm -f /etc/nginx/sites-enabled/default
  cat >/etc/nginx/conf.d/foundry-preview.conf <<NGINX
# Vistas previas (deploy/server/preview.sh install)
server_names_hash_bucket_size 256;
server {
    listen 80 default_server;
    listen [::]:80 default_server;
    listen 443 ssl default_server;
    listen [::]:443 ssl default_server;
    server_name _;
    server_tokens off;
    ssl_certificate     /etc/letsencrypt/live/${domain}/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/${domain}/privkey.pem;
    return 404;
}
NGINX

  tmp="$(mktemp)"
  echo "${DEPLOY_USER} ALL=(root) NOPASSWD: ${bin} create *, ${bin} delete *, ${bin} list" >"${tmp}"
  visudo -cqf "${tmp}" || die "Regla de sudo no válida"
  install -m 440 "${tmp}" "/etc/sudoers.d/foundry-preview-${STACK}"
  rm -f "${tmp}"
  reload_nginx
  log "Listo: vistas previas en https://<nombre>.${domain}"
}

# check_name <nombre>: deja NAME, ID (pv_<azar>), HOST, SITE_PATH y MARK.
check_name() {
  [[ "${1:-}" =~ ^[a-z][a-z0-9-]{0,30}[a-z0-9]-([a-z0-9]{10})$ ]] || die "Nombre de vista previa no válido"
  NAME="$1" ID="pv_${BASH_REMATCH[1]}"
  HOST="${NAME}.${PREVIEW_DOMAIN}" SITE_PATH="/srv/www/${ID}" MARK="${SITES}/${ID}"
  # El mismo azar con otro nombre, o de otra plantilla: no es esta web.
  [[ ! -f "${MARK}" || "$(<"${MARK}")" == "${STACK} ${NAME}" ]] || die "Ese nombre no corresponde a esta vista previa"
}

cmd_create() {
  check_name "$@"
  if [[ ! -f "${MARK}" ]]; then
    local used
    used="$(find "${SITES}" -maxdepth 1 -type f -name 'pv_*' | wc -l)"
    ((used < MAX_PREVIEWS)) || die "Ya hay ${used} vistas previas: borra alguna o sube MAX_PREVIEWS en ${CONF}"
    echo "${STACK} ${NAME}" >"${MARK}"
  fi
  create_site
  log "https://${HOST}"
}

cmd_delete() {
  check_name "$@"
  [[ -f "${MARK}" ]] || { log "No existe ${NAME}: nada que borrar"; return 0; }
  # La marca se quita al final: si algo falla, repetir la orden termina el borrado.
  delete_site
  rm -f "${MARK}"
  log "Borrada ${NAME}"
}

cmd_list() {
  local mark stack name
  for mark in "${SITES}"/pv_*; do
    [[ -f "${mark}" ]] || continue
    read -r stack name <"${mark}"
    [[ "${stack}" != "${STACK}" ]] || printf '%s %s\n' "$(date -u -r "${mark}" +%F)" "${name}"
  done | sort
}

# --- Lo propio de esta plantilla -------------------------------------------------

create_site() {
  local env="${SITE_PATH}/shared/.env" key
  # La carpeta es de root y solo suya hasta que está completa: así deploy no puede poner
  # un enlace donde root escribe.
  [[ -d "${SITE_PATH}" ]] || install -d -m 700 "${SITE_PATH}"
  site_env site "${ID}" "${HOST}"
  [[ "$(stat -c %U "${SITE_PATH}")" == root ]] || return 0

  install -d -m 755 "${SITE_PATH}/releases" "${SITE_PATH}/shared" "${SITE_PATH}/shared/uploads"
  (umask 077 && sed -e "s|^WP_HOME=.*|WP_HOME='https://${HOST}'|" -e "s|^WP_ENV=.*|WP_ENV='staging'|" "${HERE}/env.production" >"${env}")
  while grep -q "'generateme'" "${env}"; do
    key="$(openssl rand -hex 32)"
    sed -i "0,/'generateme'/s||'${key}'|" "${env}"
  done
  site_env env "${ID}"
  chown "${DEPLOY_USER}:${DEPLOY_USER}" "${SITE_PATH}/releases" "${SITE_PATH}/shared"
  chown "${DEPLOY_USER}" "${env}" "${SITE_PATH}/shared/uploads"
  chmod 2775 "${SITE_PATH}/shared/uploads"
  chown "${DEPLOY_USER}:${DEPLOY_USER}" "${SITE_PATH}"
  chmod 755 "${SITE_PATH}"
}

site_env() { # provision-site.sh con los límites de una vista previa
  PREVIEW=1 CERT_NAME="${PREVIEW_DOMAIN}" DEPLOY_USER="${DEPLOY_USER}" PHP_VERSION="${PHP_VERSION:-8.4}" \
    "${HERE}/provision-site.sh" "$@" >/dev/null
}

delete_site() {
  save_copy
  rm -f "/etc/nginx/sites-enabled/${ID}" "/etc/nginx/sites-available/${ID}" "/etc/cron.d/${ID}"
  reload_nginx
  rm -f /etc/php/*/fpm/pool.d/"${ID}.conf"
  site_env reload-php "${ID}"
  if id -u "${ID}" >/dev/null 2>&1; then
    for _ in {1..20}; do # una petición o un cron a medias
      pkill -KILL -u "${ID}" || break
      sleep 0.5
    done
  fi
  mariadb <<SQL
DROP DATABASE IF EXISTS \`${ID}\`;
DROP USER IF EXISTS '${ID}'@'localhost';
SQL
  gpasswd -d "${DEPLOY_USER}" "${ID}" >/dev/null 2>&1 || true
  ! id -u "${ID}" >/dev/null 2>&1 || userdel "${ID}"
  ! getent group "${ID}" >/dev/null || groupdel "${ID}"
  rm -rf -- "${SITE_PATH:?}" "/var/lib/nginx/cache-${HOST:?}"
  rm -f "/var/log/nginx/${HOST}".{access,error}.log* "/etc/foundry-sites/${ID}".{site,db-password}
}

# save_copy: la base de datos y uploads, por si se borra antes de tiempo. Solo las lee
# root y duran COPY_DAYS días. Si no se puede guardar, no se borra nada.
save_copy() {
  local dir tmp
  install -d -m 700 "${COPIES}"
  find "${COPIES}" -maxdepth 1 -type f -mtime "+${COPY_DAYS:-30}" -delete
  [[ -f "/etc/foundry-sites/${ID}.db-password" && -d "${SITE_PATH}/shared/uploads" ]] || return 0
  [[ -n "$(mariadb -N -e "SHOW TABLES IN \`${ID}\`" 2>/dev/null || true)" ]] || return 0
  dir="$(mktemp -d "${COPIES}/.${ID}.XXXXXX")" tmp="${dir}/copia.tar.gz"
  # shellcheck disable=SC2064 # se expande ahora a propósito
  trap "rm -rf -- '${dir}'" EXIT
  (umask 077 && mariadb-dump --single-transaction "${ID}" >"${dir}/${ID}.sql")
  (umask 077 && tar -czf "${tmp}" -C "${dir}" "${ID}.sql" -C "${SITE_PATH}/shared" uploads)
  mv "${tmp}" "${COPIES}/$(date -u +%Y%m%d%H%M%S)-${NAME}.tar.gz"
}

# ---------------------------------------------------------------------------------

((EUID == 0)) || die "Ejecútalo como root"
cmd="${1:-}"
(($# == 0)) || shift
(($# <= 1)) || die "Sobran datos"
if [[ "${cmd}" != install ]]; then
  [[ -f "${CONF}" ]] || die "Falta ${CONF}: ejecuta antes install"
  # shellcheck source=/dev/null
  source "${CONF}"
  # Una operación cada vez, también entre plantillas: comparten nginx.
  exec 9>/run/foundry-preview.lock
  flock -w 120 9 || die "Hay otra operación en curso"
fi
case "${cmd}" in
  install) cmd_install "$@" ;;
  create) cmd_create "$@" ;;
  delete) cmd_delete "$@" ;;
  list) cmd_list ;;
  *) die "Uso: $0 install <dominio> | create <nombre> | delete <nombre> | list" ;;
esac
