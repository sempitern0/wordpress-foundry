#!/usr/bin/env bash
#
# Provisiona el VPS falso siguiendo deploy/README.md con las plantillas del
# repo (montado en /repo) y deja sshd en primer plano.
#
# Lo único propio de la prueba (marcado con «PRUEBA»): certificado autofirmado,
# puerto HTTPS publicado distinto de 443, receptor de webhooks y que no hay systemd.

set -euo pipefail

SITIO=cliente DOMINIO=localhost DEPLOY_PATH=/srv/www/cliente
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

log "Servicios (PRUEBA: sin systemd, se arrancan a mano)"
install -d -o mysql -g mysql /run/mysqld
mariadbd-safe --user=mysql >/dev/null 2>&1 &
for _ in $(seq 1 30); do mariadb-admin ping >/dev/null 2>&1 && break; sleep 1; done
mariadb-admin ping >/dev/null

# --- Cada sitio -------------------------------------------------------------
log "1. Usuario del sitio"
useradd --system --no-create-home --shell /usr/sbin/nologin "$SITIO"
usermod -aG "$SITIO" deploy
install -d -o deploy -g deploy -m 755 /srv/www "$DEPLOY_PATH"

log "2. Base de datos"
openssl rand -hex 16 >/root/db.password
mariadb -e "CREATE DATABASE $SITIO; CREATE USER '$SITIO'@'localhost' IDENTIFIED BY '$(cat /root/db.password)'; GRANT ALL ON $SITIO.* TO '$SITIO'@'localhost';"

log "3. php-fpm"
sed -e "s|__SITE__|$SITIO|g" -e "s|__SITE_USER__|$SITIO|g" -e "s|__DEPLOY_PATH__|$DEPLOY_PATH|g" \
  "$SRC/php-fpm-pool.conf" >/etc/php/8.4/fpm/pool.d/$SITIO.conf
php-fpm8.4 -t
php-fpm8.4 -D

log "4. Certificado (PRUEBA: autofirmado) y nginx"
install -d /etc/letsencrypt/live/$DOMINIO
openssl req -x509 -newkey rsa:2048 -nodes -days 2 -subj "/CN=$DOMINIO" \
  -keyout /etc/letsencrypt/live/$DOMINIO/privkey.pem \
  -out /etc/letsencrypt/live/$DOMINIO/fullchain.pem 2>/dev/null
sed -e "s|__DOMAIN__|$DOMINIO|g" -e "s|__DEPLOY_PATH__|$DEPLOY_PATH|g" -e "s|__PHP_SOCK__|/run/php/$SITIO.sock|g" \
  "$SRC/nginx-site.conf" >/etc/nginx/sites-available/$SITIO
# PRUEBA: se entra por localhost:8443 (u otro puerto), no por 443. Con HTTP/2, PHP recibe
# HTTP_HOST sin el puerto y WordPress redirige en bucle a su URL (que sí lo lleva).
# shellcheck disable=SC2016 # $http_host es una variable de nginx
sed -i 's|include fastcgi_params;|include fastcgi_params;\n        fastcgi_param HTTP_HOST $http_host;|' \
  /etc/nginx/sites-available/$SITIO
ln -s /etc/nginx/sites-available/$SITIO /etc/nginx/sites-enabled/$SITIO
rm -f /etc/nginx/sites-enabled/default
nginx -t 2>/dev/null
nginx

log "5. wp-cron (PRUEBA: sin cron en marcha, solo se instala)"
sed -e "s|__DEPLOY_PATH__|$DEPLOY_PATH|g" -e "s|__SITE_USER__|$SITIO|g" "$SRC/cron" >/etc/cron.d/$SITIO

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
php -S 127.0.0.1:9000 /opt/fake-vps/hook.php >/dev/null 2>&1 &

log "Listo"
exec /usr/sbin/sshd -D -e
