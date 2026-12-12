#!/usr/bin/env bash
#
# Prueba de punta a punta del despliegue y las copias contra un VPS falso
# (Debian 13 en Docker, provisionado como dice deploy/README.md).
#
#   tests/vps/run.sh           levanta, prueba y lo desmonta todo
#   tests/vps/run.sh --keep    deja el VPS en marcha para inspeccionarlo
#                              (https://localhost:8443; para quitarlo:
#                               FAKE_VPS_KEY=/x FAKE_VPS_REPO=/x docker compose -f tests/vps/compose.yml down -v)
#
# Requisitos: Docker, DDEV (el build de bin/deploy usa su PHP), rsync, ssh y curl.
# Puertos locales: FAKE_VPS_SSH_PORT (2222) y FAKE_VPS_HTTPS_PORT (8443).
#
# Se prueba lo commiteado: el VPS se provisiona desde un git archive de HEAD y
# se despliega HEAD. Las releases de prueba se crean con git commit-tree: no
# tocan ninguna rama ni la copia de trabajo (quedan como objetos sueltos que
# git gc limpia).

# shellcheck disable=SC2016 # los comandos entre comillas simples se expanden en el VPS
set -uo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "${HERE}/../.." && pwd)"
CONF="${HERE}/fake-vps.conf"
KEEP=false
[[ "${1:-}" != "--keep" ]] || KEEP=true

export FAKE_VPS_SSH_PORT="${FAKE_VPS_SSH_PORT:-2222}" FAKE_VPS_HTTPS_PORT="${FAKE_VPS_HTTPS_PORT:-8443}"
SITE_URL="https://localhost:${FAKE_VPS_HTTPS_PORT}"
DEPLOY_PATH=/srv/www/cliente

# Para git commit-tree: en CI no hay identidad de git.
export GIT_AUTHOR_NAME="Prueba" GIT_AUTHOR_EMAIL="prueba@example.com"
export GIT_COMMITTER_NAME="${GIT_AUTHOR_NAME}" GIT_COMMITTER_EMAIL="${GIT_AUTHOR_EMAIL}"

WORK="$(mktemp -d)"
export FAKE_VPS_KEY="${WORK}/id_ed25519"
ssh-keygen -q -t ed25519 -N "" -C fake-vps -f "${FAKE_VPS_KEY}"
export FAKE_VPS_REPO="${WORK}/repo"
mkdir "${FAKE_VPS_REPO}"
git -C "${ROOT}" archive HEAD | tar -x -C "${FAKE_VPS_REPO}"

failures=0
pass() { printf '  \033[32m✓\033[0m %s\n' "$1"; }
fail() {
  printf '  \033[31m✗\033[0m %s\n' "$1"
  failures=$((failures + 1))
}
expect() { # expect <descripción> <comando…>
  local desc="$1"
  shift
  if "$@"; then pass "${desc}"; else fail "${desc}"; fi
}
step() { printf '\n\033[1m%s\033[0m\n' "$*"; }
quiet() { # quiet <log> <comando…>: guarda la salida y la muestra solo si falla
  local out="${WORK}/$1.log"
  shift
  "$@" >"${out}" 2>&1
  local rc=$?
  ((rc == 0)) || { sed 's/^/    | /' "${out}" | tail -n 25; }
  return "${rc}"
}

compose() { docker compose -f "${HERE}/compose.yml" "$@"; }
vps() { compose exec -T vps "$@"; }
on_vps() { vps bash -c "$1"; } # comando como root en el VPS
remote() { # remote <comando>: como deploy por SSH, igual que bin/deploy
  ssh -p "${FAKE_VPS_SSH_PORT}" -i "${FAKE_VPS_KEY}" -o BatchMode=yes -o StrictHostKeyChecking=no \
    -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR deploy@127.0.0.1 "$1"
}
current_rev() { remote "cat ${DEPLOY_PATH}/current/REVISION"; }
releases() { remote "ls -1 ${DEPLOY_PATH}/releases | wc -l"; }
http_code() { curl -sk -4 -o /dev/null -w '%{http_code}' "${SITE_URL}$1"; }

# make_commit <ruta> <contenido> <mensaje> [padre]: commit suelto con un fichero más
make_commit() {
  local idx="${WORK}/index" blob tree
  GIT_INDEX_FILE="${idx}" git -C "${ROOT}" read-tree "${4:-HEAD}"
  blob="$(printf '%s\n' "$2" | git -C "${ROOT}" hash-object -w --stdin)"
  GIT_INDEX_FILE="${idx}" git -C "${ROOT}" update-index --add --cacheinfo "100644,${blob},$1"
  tree="$(GIT_INDEX_FILE="${idx}" git -C "${ROOT}" write-tree)"
  git -C "${ROOT}" commit-tree "${tree}" -p "${4:-HEAD}" -m "$3"
}

teardown() {
  compose down -v --remove-orphans >/dev/null 2>&1
  rm -rf "${WORK}"
}
if [[ "${KEEP}" == true ]]; then trap 'rm -rf "${WORK}"' EXIT; else trap teardown EXIT; fi

git_status_before="$(git -C "${ROOT}" status --porcelain)"

# --- Arranque -----------------------------------------------------------------
step "Arrancando el VPS falso"
compose down -v --remove-orphans >/dev/null 2>&1
quiet up compose up -d --build || exit 1
for _ in $(seq 1 120); do
  grep -q '\[fake-vps\] Listo' < <(compose logs vps 2>/dev/null) && break
  [[ -n "$(compose ps -q vps --status running)" ]] || break
  sleep 1
done
if ! grep -q '\[fake-vps\] Listo' < <(compose logs vps); then
  compose logs vps | tail -n 30
  echo "El VPS no ha arrancado"
  exit 1
fi
expect "provisionado con deploy/server/provision-site.sh" remote true
pass_sum="$(vps md5sum /etc/foundry-sites/cliente.db-password)"
provision_again() { # el vhost conserva el ajuste de la prueba: no se ha reescrito
  vps /repo/deploy/server/provision-site.sh site cliente localhost &&
    vps grep -q HTTP_HOST /etc/nginx/sites-available/cliente
}
expect "repetir provision-site.sh no cambia nada" quiet provision-2 provision_again
expect "ni la contraseña de la base de datos" test "$(vps md5sum /etc/foundry-sites/cliente.db-password)" = "${pass_sum}"

# --- 1. server-init -----------------------------------------------------------
step "1. bin/server-init"
expect "termina bien" quiet server-init "${ROOT}/bin/server-init" "${CONF}"
expect "crea releases/, shared/uploads/ y shared/.env" \
  remote "test -d ${DEPLOY_PATH}/releases -a -d ${DEPLOY_PATH}/shared/uploads -a -f ${DEPLOY_PATH}/shared/.env"
expect "con salts nuevas" remote "! grep -q generateme ${DEPLOY_PATH}/shared/.env"
env_sum="$(remote "md5sum ${DEPLOY_PATH}/shared/.env")"
quiet server-init-2 "${ROOT}/bin/server-init" "${CONF}"
expect "repetirlo no cambia shared/.env" test "$(remote "md5sum ${DEPLOY_PATH}/shared/.env")" = "${env_sum}"

expect "provision-site.sh env rellena DB_* y los permisos" quiet provision-env \
  vps /repo/deploy/server/provision-site.sh env cliente
expect "shared/.env sin CHANGE_ME y legible solo por deploy y el sitio" \
  on_vps "! grep -q CHANGE_ME ${DEPLOY_PATH}/shared/.env && test \$(stat -c %a:%G ${DEPLOY_PATH}/shared/.env) = 640:cliente"

# --- 2. Primer despliegue -----------------------------------------------------
step "2. Primer despliegue (HEAD) e instalación de WordPress"
sha1="$(git -C "${ROOT}" rev-parse HEAD)"
expect "bin/deploy termina bien" quiet deploy-1 "${ROOT}/bin/deploy" "${CONF}" HEAD
expect "current apunta a la release de HEAD" test "$(current_rev)" = "${sha1}"
expect "WordPress se instala como deploy" quiet install remote "cd ${DEPLOY_PATH}/current &&
  wp core install --url=${SITE_URL} --title=FakeVPS --admin_user=admin \
    --admin_password=$(openssl rand -hex 12) --admin_email=admin@example.com --skip-email &&
  for plugin in \$(wp plugin list --status=inactive --field=name); do wp plugin activate \$plugin || exit 1; done"
expect "smoke test del hardening contra el VPS" quiet smoke "${ROOT}/.github/scripts/smoke.sh" "${SITE_URL}"

# --- 3. Segundo despliegue ----------------------------------------------------
step "3. Segundo despliegue (commit con un fichero más)"
sha2="$(make_commit web/fake-vps.txt "release-2" "fake-vps: release 2")"
expect "bin/deploy termina bien (con health check)" quiet deploy-2 "${ROOT}/bin/deploy" "${CONF}" "${sha2}"
expect "current apunta a la release nueva" test "$(current_rev)" = "${sha2}"
expect "la web sirve el fichero nuevo" test "$(curl -sk -4 "${SITE_URL}/fake-vps.txt")" = "release-2"
expect "hay dos releases" test "$(releases)" -eq 2
expect "lo que no cambia se comparte por hardlink" \
  test "$(remote "stat -c %i ${DEPLOY_PATH}/releases/*/web/wp/wp-settings.php | sort -u | wc -l")" -eq 1

# --- 4. Despliegue roto -------------------------------------------------------
step "4. Despliegue roto (mu-plugin con error fatal)"
sha3="$(make_commit web/app/mu-plugins/zz-fake-vps-broken.php \
  "<?php throw new Error('release rota a propósito');" "fake-vps: release rota" "${sha2}")"
quiet deploy-3 "${ROOT}/bin/deploy" "${CONF}" "${sha3}"
rc=$?
expect "bin/deploy termina con error" test "${rc}" -ne 0
expect "se detiene antes del cambio: current no se mueve" test "$(current_rev)" = "${sha2}"
expect "no deja la release rota ni el bloqueo" \
  remote "test \$(ls -1 ${DEPLOY_PATH}/releases | wc -l) -eq 2 -a ! -e ${DEPLOY_PATH}/.deploy.lock"
expect "la web sigue respondiendo" test "$(http_code /)" = 200

# --- 4b. Health check fallido ---------------------------------------------------
step "4b. Despliegue que solo falla en la web (vuelta atrás automática)"
sha4="$(make_commit web/app/mu-plugins/zz-fake-vps-web-broken.php \
  "<?php if (!defined('WP_CLI')) { throw new Error('solo falla en la web'); }" \
  "fake-vps: release que pasa WP-CLI pero no la web" "${sha2}")"
quiet deploy-4 "${ROOT}/bin/deploy" "${CONF}" "${sha4}"
rc=$?
expect "bin/deploy termina con error" test "${rc}" -ne 0
expect "llega a publicar y el health check lo detecta" grep -q "Health check fallido: volviendo a" "${WORK}/deploy-4.log"
expect "vuelve sola a la release anterior" test "$(current_rev)" = "${sha2}"
expect "borra la release rota y el bloqueo" \
  remote "test \$(ls -1 ${DEPLOY_PATH}/releases | wc -l) -eq 2 -a ! -e ${DEPLOY_PATH}/.deploy.lock"
expect "la web vuelve a responder" test "$(http_code /)" = 200

# --- 5. Rollback --------------------------------------------------------------
step "5. bin/rollback"
expect "termina bien (con health check)" quiet rollback "${ROOT}/bin/rollback" "${CONF}"
expect "current vuelve a la release anterior" test "$(current_rev)" = "${sha1}"
expect "la web ya no sirve el fichero de la release 2" test "$(curl -sk -4 -L "${SITE_URL}/fake-vps.txt")" != "release-2"

# --- 5b. Contenido local --------------------------------------------------------
step "5b. bin/push-content (solo si hay un WordPress local instalado)"
if (cd "${ROOT}" && ddev wp core is-installed >/dev/null 2>&1); then
  remote_wp() { remote "cd ${DEPLOY_PATH}/current && wp $1"; }
  remote_wp "option update blogname 'Antes del push'" >/dev/null
  expect "sin confirmación no cambia nada" bash -c \
    '! "$1" "$2" </dev/null >/dev/null 2>&1' _ "${ROOT}/bin/push-content" "${CONF}"
  expect "el contenido sigue igual" test "$(remote_wp "option get blogname")" = "Antes del push"
  expect "con --yes termina bien" quiet push "${ROOT}/bin/push-content" "${CONF}" --yes
  expect "el título es el de la web local" \
    test "$(remote_wp "option get blogname")" = "$(cd "${ROOT}" && ddev wp option get blogname | tr -d '\r')"
  local_host="$(cd "${ROOT}" && ddev wp option get home | tr -d '\r')"
  local_host="${local_host#*://}"
  expect "no quedan URLs locales en la base de datos, tampoco escapadas en JSON" \
    remote "cd ${DEPLOY_PATH}/current && ! wp db export - | grep -qF '/${local_host}'"
  expect "guarda la copia previa y borra el volcado subido" remote \
    "gunzip -c ${DEPLOY_PATH}/shared/backups/*-antes.sql.gz | grep -q 'Antes del push' && ! ls ${DEPLOY_PATH}/shared/backups/*-push.sql.gz 2>/dev/null"
  expect "la portada responde" test "$(http_code /)" = 200
  x_cache() { curl -sk -o /dev/null -D - "${SITE_URL}$1" | tr -d '\r' | sed -n 's/^x-cache: //Ip'; }
  x_cache / >/dev/null
  expect "la caché de páginas sirve la portada" test "$(x_cache /)" = HIT
  if (cd "${ROOT}" && ddev wp plugin is-active woocommerce >/dev/null 2>&1); then
    cart="$(remote_wp "eval 'echo wp_make_link_relative(wc_get_cart_url());'")"
    x_cache "${cart}" >/dev/null
    expect "la caché nunca guarda el carrito" test "$(x_cache "${cart}")" != HIT
  fi
else
  echo "  - omitido: ejecuta antes ddev setup"
fi

# --- 6. Copias ----------------------------------------------------------------
step "6. foundry-backup contra rest-server"
expect "init" quiet backup-init vps foundry-backup init cliente
expect "run" quiet backup-run vps foundry-backup run cliente
snapshots() { vps foundry-backup snapshots cliente 2>/dev/null | grep -c "site:cliente,$1 "; }
expect "guarda un snapshot de la BD y otro de los ficheros" \
  bash -c "[[ \$1 -eq 1 && \$2 -eq 1 ]]" _ "$(snapshots db)" "$(snapshots files)"
expect "avisa de inicio y de éxito" \
  on_vps 'grep -q "\"event\":\"start\"" /var/log/hook.log && grep -q "\"event\":\"success\"" /var/log/hook.log'
expect "check" quiet backup-check vps foundry-backup check cliente
expect "restore-test (restaura y comprueba en una BD temporal)" quiet backup-restore-test vps foundry-backup restore-test cliente

# --- 7. Fallo real ------------------------------------------------------------
step "7. Copia con la base de datos parada"
on_vps ': >/var/log/hook.log; mariadb-admin shutdown'
quiet backup-run-fail vps foundry-backup run cliente
rc=$?
expect "termina con error" test "${rc}" -ne 0
expect "los ficheros se copian igualmente" test "$(snapshots files)" -eq 2
expect "avisa del fallo indicando la base de datos" \
  on_vps 'grep -q "\"event\":\"fail\".*base de datos" /var/log/hook.log'
compose exec -d vps mariadbd-safe --user=mysql >/dev/null
mariadb_back() {
  on_vps 'for _ in $(seq 1 30); do mariadb-admin ping >/dev/null 2>&1 && exit 0; sleep 1; done; exit 1' &&
    test "$(http_code /)" = 200
}
expect "MariaDB vuelve a arrancar y la web responde" mariadb_back

# --- 8. Limpieza --------------------------------------------------------------
if [[ "${KEEP}" == true ]]; then
  step "8. VPS en marcha (--keep): ${SITE_URL}"
else
  step "8. Limpieza"
  teardown
  trap - EXIT
  expect "no quedan contenedores ni volúmenes" test -z "$(compose ps -aq 2>/dev/null)"
fi
expect "la copia de trabajo de git no cambia" test "$(git -C "${ROOT}" status --porcelain)" = "${git_status_before}"

echo
if ((failures > 0)); then
  echo "${failures} prueba(s) fallida(s)"
  exit 1
fi
echo "Todas las pruebas pasan"
