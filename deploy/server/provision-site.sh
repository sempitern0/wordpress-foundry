#!/usr/bin/env bash
#
# Prepara un sitio en el VPS. Como root, desde la copia del repo en el servidor:
#
#   deploy/server/provision-site.sh site <sitio> <dominio>
#       usuario del sitio, base de datos, php-fpm, nginx y wp-cron
#   deploy/server/provision-site.sh env <sitio>
#       después de bin/server-init: DB_* en shared/.env y permisos de shared/
#   deploy/server/provision-site.sh reload-php <sitio>
#       recarga php-fpm (lo usa preview.sh al borrar)
#
# Solo crea: lo que ya existe no se toca, así que se puede repetir.
# Variables opcionales: DEPLOY_PATH (/srv/www/<sitio>), DEPLOY_USER (deploy) y
# PHP_VERSION (8.4). Para las vistas previas (preview.sh), CERT_NAME y PREVIEW=1.
#
# La contraseña de la base de datos se genera aquí y se guarda en
# /etc/foundry-sites/<sitio>.db-password (solo root), de donde la lee `env`.

set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
log() { printf '\033[1;32m==> %s\033[0m\n' "$*"; }
warn() { printf '\033[1;33m!! %s\033[0m\n' "$*" >&2; }
die() {
  printf '\033[1;31mxx %s\033[0m\n' "$*" >&2
  exit 1
}
usage() { die "Uso: $0 site <sitio> <dominio> | $0 env <sitio> | $0 reload-php <sitio>"; }

cmd="${1:-}"
SITIO="${2:-}"
# El nombre del sitio es usuario de sistema y nombre de base de datos.
[[ "${SITIO}" =~ ^[a-z][a-z0-9_]{0,31}$ ]] || usage
DEPLOY_PATH="${DEPLOY_PATH:-/srv/www/${SITIO}}"
DEPLOY_USER="${DEPLOY_USER:-deploy}"
PHP_VERSION="${PHP_VERSION:-8.4}"
[[ "${DEPLOY_PATH}" =~ ^/[A-Za-z0-9._/-]+$ ]] || die "DEPLOY_PATH inválido: ${DEPLOY_PATH}"
[[ "${PHP_VERSION}" =~ ^[0-9]+\.[0-9]+$ ]] || die "PHP_VERSION inválida: ${PHP_VERSION}"
((EUID == 0)) || die "Ejecútalo como root"
CERT_NAME="${CERT_NAME:-}"
[[ -z "${CERT_NAME}" || "${CERT_NAME}" =~ ^[a-z0-9]([a-z0-9.-]*[a-z0-9])?$ ]] || die "CERT_NAME inválido: ${CERT_NAME}"
# Una vista previa comparte servidor con muchas: menos procesos y cerrada a buscadores.
max_children=10 noindex=""
[[ "${PREVIEW:-}" != 1 ]] || max_children=3 noindex='add_header X-Robots-Tag "noindex, nofollow, noarchive" always;'
PASS_FILE="/etc/foundry-sites/${SITIO}.db-password"
# Marca de que la cuenta ${SITIO} la creó este script para un sitio.
SITE_MARK="/etc/foundry-sites/${SITIO}.site"

# El sitio es usuario, grupo (al que se une DEPLOY_USER) y base de datos: nunca
# una cuenta o base del sistema. Con "sudo" o "adm", usermod daría a deploy esos
# privilegios.
case "${SITIO}" in
  adm | admin | audio | backup | bin | cdrom | certbot | daemon | deploy | dialout | dip | disk | docker | floppy | \
    games | gnats | information_schema | input | irc | kmem | list | lp | lxd | mail | man | mariadb | messagebus | \
    mysql | netdev | news | nginx | nobody | nogroup | operator | performance_schema | plugdev | polkitd | postfix | \
    proxy | render | root | sasl | shadow | src | ssh | sshd | staff | sudo | sync | sys | syslog | tape | tty | \
    ubuntu | users | utmp | uucp | video | voice | wheel | www | www_data | systemd_* | debian_* | mysql_* | mariadb_*)
    die "El nombre ${SITIO} es de una cuenta o base de datos del sistema: elige otro SITE_NAME"
    ;;
esac
[[ "${SITIO}" != "${DEPLOY_USER}" ]] || die "El sitio no puede llamarse como DEPLOY_USER (${DEPLOY_USER})"

# reload <servicio>: con systemd o, sin él (contenedores), por señal si está en marcha.
reload() {
  if [[ -d /run/systemd/system ]]; then
    systemctl reload "$1"
  elif [[ "$1" == nginx && -s /run/nginx.pid ]]; then
    nginx -s reload
  elif [[ "$1" == php* && -s "/run/php/$1.pid" ]]; then
    kill -USR2 "$(<"/run/php/$1.pid")"
  else
    warn "Sin systemd: recarga $1 a mano"
  fi
}

# render <plantilla> <destino> [sed…]: crea el destino desde la plantilla si no existe.
render() {
  local tpl="${HERE}/$1" dst="$2"
  shift 2
  if [[ -e "${dst}" ]]; then
    warn "${dst} ya existe: no se toca"
    return 0
  fi
  sed "$@" "${tpl}" >"${dst}"
}

cmd_site() {
  local dominio="${1:-}"
  [[ "${dominio}" =~ ^[a-z0-9]([a-z0-9.-]*[a-z0-9])?$ ]] || usage
  id -u "${DEPLOY_USER}" >/dev/null 2>&1 || die "No existe el usuario ${DEPLOY_USER} (ver «Servidor (una vez)»)"
  local cert_name="${CERT_NAME:-${dominio}}"
  local cert="/etc/letsencrypt/live/${cert_name}/fullchain.pem"
  [[ -f "${cert}" ]] || die "Falta ${cert}. Primero:
  certbot certonly --webroot -w /var/www/html -d ${dominio} -d www.${dominio}"

  log "1. Usuario del sitio (${SITIO}) y ${DEPLOY_PATH}"
  install -d -m 700 /etc/foundry-sites
  if id -u "${SITIO}" >/dev/null 2>&1; then
    # Solo una cuenta creada aquí (marca, o contraseña de BD de versiones anteriores).
    [[ -f "${SITE_MARK}" || -f "${PASS_FILE}" ]] ||
      die "Ya existe la cuenta ${SITIO} y no es de un sitio: elige otro SITE_NAME"
  else
    ! getent group "${SITIO}" >/dev/null || die "Ya existe el grupo ${SITIO} y no es de un sitio: elige otro SITE_NAME"
    useradd --system --no-create-home --shell /usr/sbin/nologin "${SITIO}"
  fi
  touch "${SITE_MARK}"
  usermod -aG "${SITIO}" "${DEPLOY_USER}"
  install -d -m 755 /srv/www
  [[ -d "${DEPLOY_PATH}" ]] || install -d -o "${DEPLOY_USER}" -g "${DEPLOY_USER}" -m 755 "${DEPLOY_PATH}"

  log "2. Base de datos"
  local exists
  exists="$(mariadb -N -e "SELECT COUNT(*) FROM mysql.user WHERE user='${SITIO}' AND host='localhost'")"
  if [[ -f "${PASS_FILE}" ]]; then
    warn "La base de datos ya está preparada (${PASS_FILE})"
  elif [[ "${exists}" != 0 ]]; then
    die "El usuario de MariaDB ${SITIO} ya existe pero no hay ${PASS_FILE}: créalo con su contraseña"
  else
    (umask 077 && openssl rand -hex 24 >"${PASS_FILE}")
    # El SQL va por stdin: con -e la contraseña quedaría en argv, visible en
    # /proc/<pid>/cmdline para cualquier usuario del VPS.
    mariadb <<SQL
CREATE DATABASE IF NOT EXISTS \`${SITIO}\`;
CREATE USER '${SITIO}'@'localhost' IDENTIFIED BY '$(<"${PASS_FILE}")';
GRANT ALL ON \`${SITIO}\`.* TO '${SITIO}'@'localhost';
SQL
  fi

  log "3. php-fpm"
  render php-fpm-pool.conf "/etc/php/${PHP_VERSION}/fpm/pool.d/${SITIO}.conf" \
    -e "s|__SITE__|${SITIO}|g" -e "s|__SITE_USER__|${SITIO}|g" -e "s|__DEPLOY_PATH__|${DEPLOY_PATH}|g" \
    -e "s|__MAX_CHILDREN__|${max_children}|g"
  "php-fpm${PHP_VERSION}" -t 2>&1 | tail -n 1
  reload "php${PHP_VERSION}-fpm"

  log "4. nginx"
  render nginx-site.conf "/etc/nginx/sites-available/${SITIO}" \
    -e "s|__DOMAIN__|${dominio}|g" -e "s|__DEPLOY_PATH__|${DEPLOY_PATH}|g" \
    -e "s|__PHP_SOCK__|/run/php/${SITIO}.sock|g" -e "s|__CERT_NAME__|${cert_name}|g" \
    -e "s|__NOINDEX__|${noindex}|g"
  ln -sfn "/etc/nginx/sites-available/${SITIO}" "/etc/nginx/sites-enabled/${SITIO}"
  nginx -t 2>&1 | tail -n 1
  reload nginx

  log "5. wp-cron por cron del sistema"
  render cron "/etc/cron.d/${SITIO}" -e "s|__DEPLOY_PATH__|${DEPLOY_PATH}|g" -e "s|__SITE_USER__|${SITIO}|g"
  chmod 644 "/etc/cron.d/${SITIO}"

  log "Listo. Ahora, desde tu máquina: bin/server-init <entorno>; después: $0 env ${SITIO}"
}

# write_db_env <.env>: rellena DB_NAME, DB_USER y DB_PASSWORD solo con builtins
# de bash (la contraseña no pasa por argv). Reescribe el fichero en su sitio
# para conservar propietario, grupo y permisos.
write_db_env() {
  local env="$1" pass tmp line
  pass="$(<"${PASS_FILE}")"
  tmp="$(mktemp "${env}.XXXXXX")"
  # shellcheck disable=SC2064 # se expande ahora a propósito
  trap "rm -f '${tmp}'" RETURN
  while IFS= read -r line || [[ -n "${line}" ]]; do
    case "${line}" in
      DB_NAME=*) printf "DB_NAME='%s'\n" "${SITIO}" ;;
      DB_USER=*) printf "DB_USER='%s'\n" "${SITIO}" ;;
      DB_PASSWORD=*) printf "DB_PASSWORD='%s'\n" "${pass}" ;;
      *) printf '%s\n' "${line}" ;;
    esac
  done <"${env}" >"${tmp}"
  cat "${tmp}" >"${env}"
}

cmd_env() {
  local env="${DEPLOY_PATH}/shared/.env"
  [[ -f "${env}" ]] || die "Falta ${env}: ejecuta antes bin/server-init desde tu máquina"
  [[ -r "${PASS_FILE}" ]] || die "Falta ${PASS_FILE}: ejecuta antes $0 site ${SITIO} <dominio>"

  log "DB_* en ${env}"
  if grep -q "^DB_NAME='CHANGE_ME'" "${env}"; then
    write_db_env "${env}"
  else
    warn "DB_NAME ya está rellenado: no se toca"
  fi

  log "Permisos de shared/"
  chgrp "${SITIO}" "${env}" "${DEPLOY_PATH}/shared/uploads"
  chmod 640 "${env}"
  chmod 2775 "${DEPLOY_PATH}/shared/uploads"
}

case "${cmd}" in
  site) cmd_site "${3:-}" ;;
  env) cmd_env ;;
  reload-php) reload "php${PHP_VERSION}-fpm" ;;
  *) usage ;;
esac
