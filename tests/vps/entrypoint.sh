#!/usr/bin/env bash
#
# Provisiona el VPS falso como dice deploy/README.md: cada sitio con
# deploy/server/provision-site.sh. /repo es un git archive de HEAD (lo prepara
# run.sh), así que se prueba lo commiteado. Deja sshd en primer plano.
#
# Lo único propio de la prueba (marcado con «PRUEBA»): certificado autofirmado,
# puerto HTTPS publicado distinto de 443, receptor de webhooks y que no hay systemd.

set -euo pipefail

SITIO=cliente DOMINIO=localhost
SRC=/repo/deploy/server
log() { printf '[fake-vps] %s\n' "$*"; }

# --- Servidor (una vez) -----------------------------------------------------
log "Usuario deploy"
useradd --create-home --shell /bin/bash deploy
install -d -m 700 -o deploy -g deploy /home/deploy/.ssh
install -m 600 -o deploy -g deploy /run/fake-vps/id.pub /home/deploy/.ssh/authorized_keys
ssh-keygen -A >/dev/null
mkdir -p /run/sshd
echo "PasswordAuthentication no" >/etc/ssh/sshd_config.d/foundry.conf

log "MariaDB (PRUEBA: sin systemd, se arranca a mano)"
install -d -o mysql -g mysql /run/mysqld
mariadbd-safe --user=mysql >/dev/null 2>&1 &
for _ in $(seq 1 30); do mariadb-admin ping >/dev/null 2>&1 && break; sleep 1; done
mariadb-admin ping >/dev/null

# --- Cada sitio: deploy/server/provision-site.sh, como en producción ----------
log "Certificado (PRUEBA: autofirmado en lugar de certbot)"
install -d /etc/letsencrypt/live/$DOMINIO
openssl req -x509 -newkey rsa:2048 -nodes -days 2 -subj "/CN=$DOMINIO" \
  -keyout /etc/letsencrypt/live/$DOMINIO/privkey.pem \
  -out /etc/letsencrypt/live/$DOMINIO/fullchain.pem 2>/dev/null

"$SRC/provision-site.sh" site "$SITIO" "$DOMINIO"

# PRUEBA: se entra por localhost:8443 (u otro puerto), no por 443. Con HTTP/2, PHP recibe
# HTTP_HOST sin el puerto y WordPress redirige en bucle a su URL (que sí lo lleva).
# shellcheck disable=SC2016 # $http_host es una variable de nginx
sed -i 's|include fastcgi_params;|include fastcgi_params;\n        fastcgi_param HTTP_HOST $http_host;|' \
  /etc/nginx/sites-available/$SITIO

log "Vistas previas (PRUEBA: el comodín también es autofirmado)"
install -d /etc/letsencrypt/live/vistas.localhost
cp /etc/letsencrypt/live/$DOMINIO/*.pem /etc/letsencrypt/live/vistas.localhost/
"$SRC/preview.sh" install vistas.localhost

log "php-fpm y nginx (PRUEBA: sin systemd, se arrancan a mano)"
php-fpm8.4 -D
nginx

# --- Copias de seguridad ------------------------------------------------------
log "Copias: instalación"
cp -R "$SRC/backup" /opt/foundry-backup
ln -sf /opt/foundry-backup/foundry-backup /usr/local/bin/foundry-backup
install -d -m 700 /etc/foundry-backup
openssl rand -base64 32 >/etc/foundry-backup/$SITIO.password
chmod 600 /etc/foundry-backup/$SITIO.password
{
  sed "s|CHANGE_ME|$SITIO|g" /opt/foundry-backup/site.env.example
  cat <<EOF
# PRUEBA: rest-server del compose y receptor de webhooks local
BACKUP_BACKEND=rest
REST_URL=http://backup:8000/$SITIO
NOTIFY_DRIVER=webhook
WEBHOOK_URL=http://127.0.0.1:9000/
WEBHOOK_EVENTS="start success fail"
EOF
} >/etc/foundry-backup/$SITIO.env
chmod 600 /etc/foundry-backup/$SITIO.env
php -S 127.0.0.1:9000 /repo/tests/vps/hook.php >/dev/null 2>&1 &

log "Listo"
exec /usr/sbin/sshd -D -e
