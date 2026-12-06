# Despliegue

Despliegue atómico por rsync a un VPS, sin Composer ni git en el servidor.

```
/srv/www/<sitio>/
  releases/<fecha>-<sha>/   una release completa por despliegue (se conservan 5)
  shared/.env               credenciales de producción (solo existe en el servidor)
  shared/uploads/           enlazado en web/app/uploads de cada release
  current -> releases/…     lo que sirve nginx
```

## Uso

```bash
bin/deploy production            # despliega main
```

```bash
bin/deploy production v1.2.0     # o cualquier rama, tag o commit
```

```bash
bin/rollback production          # vuelve a la release anterior
```

```bash
bin/rollback production --list   # lista las releases (* = current)
```

Qué hace `bin/deploy`:

1. **Build.** Exporta el commit con `git archive` (nunca tu copia de trabajo) y ejecuta `composer install --no-dev` con el PHP de DDEV, el mismo 8.4 que en producción.
2. **Subida.** `rsync` a `releases/<id>/`. Lo que no cambia se enlaza (hardlink) a la release anterior, así que cada despliegue sube y ocupa solo lo nuevo.
3. **Comprobación previa.** Enlaza `.env` y `uploads` y arranca WordPress con WP-CLI usando el código nuevo. Si falla (por ejemplo, por un error fatal de PHP), **no se publica**.
4. **Publicación.** Cambia `current` de forma atómica (`mv -T`), sin ningún momento sin web, y pasa el smoke test contra `SITE_URL`. Si falla, **vuelve sola** a la release anterior.
5. **Limpieza.** Conserva las últimas `KEEP_RELEASES` releases.

Nunca toca la base de datos ni `shared/`. Solo puede haber un despliegue a la vez: si uno se interrumpe a la fuerza y queda colgado `<DEPLOY_PATH>/.deploy.lock`, bórralo.

Requisitos locales: DDEV arrancado (se arranca solo si no lo está), `rsync`, `ssh` con tu clave cargada en el agente, y `curl`.

## Preparar el VPS (una vez por servidor y por sitio)

Referencia: **Debian 13**, que trae PHP 8.4 de serie. Los comandos se ejecutan como root. Sustituye `SITIO` (por ejemplo `cliente`) y `DOMINIO` (por ejemplo `cliente.com`).

### Servidor (una vez)

```bash
apt update && apt install -y nginx mariadb-server rsync curl certbot unattended-upgrades \
  php8.4-fpm php8.4-cli php8.4-mysql php8.4-curl php8.4-xml php8.4-mbstring \
  php8.4-zip php8.4-gd php8.4-intl
```

```bash
curl -sSL -o /usr/local/bin/wp https://raw.githubusercontent.com/wp-cli/builds/gh-pages/phar/wp-cli.phar && chmod +x /usr/local/bin/wp
```

```bash
useradd --create-home --shell /bin/bash deploy
install -d -m 700 -o deploy -g deploy /home/deploy/.ssh
# pega tu clave pública en /home/deploy/.ssh/authorized_keys (chmod 600, chown deploy)
```

Cierra el acceso por contraseña en `/etc/ssh/sshd_config` (`PasswordAuthentication no`) y abre en el cortafuegos solo los puertos 22, 80 y 443.

### Cada sitio

```bash
SITIO=cliente DOMINIO=cliente.com DEPLOY_PATH=/srv/www/cliente
```

1. **Usuario del sitio.** php-fpm corre con él: lee el código y solo escribe en `uploads`.

   ```bash
   useradd --system --no-create-home --shell /usr/sbin/nologin "$SITIO"
   usermod -aG "$SITIO" deploy
   install -d -o deploy -g deploy -m 755 /srv/www "$DEPLOY_PATH"
   ```

2. **Base de datos.**

   ```bash
   mariadb -e "CREATE DATABASE $SITIO; CREATE USER '$SITIO'@'localhost' IDENTIFIED BY '<contraseña>'; GRANT ALL ON $SITIO.* TO '$SITIO'@'localhost';"
   ```

3. **php-fpm.** Copia el repo al servidor, o solo `deploy/server/`, y desde esa carpeta ejecuta:

   ```bash
   sed -e "s|__SITE__|$SITIO|g" -e "s|__SITE_USER__|$SITIO|g" -e "s|__DEPLOY_PATH__|$DEPLOY_PATH|g" \
     deploy/server/php-fpm-pool.conf > /etc/php/8.4/fpm/pool.d/$SITIO.conf
   systemctl reload php8.4-fpm
   ```

4. **Certificado y nginx.**

   ```bash
   certbot certonly --webroot -w /var/www/html -d "$DOMINIO" -d "www.$DOMINIO"
   sed -e "s|__DOMAIN__|$DOMINIO|g" -e "s|__DEPLOY_PATH__|$DEPLOY_PATH|g" -e "s|__PHP_SOCK__|/run/php/$SITIO.sock|g" \
     deploy/server/nginx-site.conf > /etc/nginx/sites-available/$SITIO
   ln -s /etc/nginx/sites-available/$SITIO /etc/nginx/sites-enabled/$SITIO
   nginx -t && systemctl reload nginx
   ```

   Para el primer certificado, nginx tiene que servir `/.well-known/acme-challenge/` desde `/var/www/html`: el sitio `default` de Debian ya lo hace.

5. **wp-cron por cron del sistema.**

   ```bash
   sed -e "s|__DEPLOY_PATH__|$DEPLOY_PATH|g" -e "s|__SITE_USER__|$SITIO|g" deploy/server/cron > /etc/cron.d/$SITIO
   ```

6. **Desde tu máquina.** Rellena `deploy/production.conf` (host, ruta y URL) y ejecuta:

   ```bash
   bin/server-init production
   ```

   Crea `releases/`, `shared/uploads/` y `shared/.env` con salts nuevas.

7. **De nuevo en el servidor, como root.** Rellena `DB_*` en `$DEPLOY_PATH/shared/.env` y ajusta los permisos:

   ```bash
   chgrp "$SITIO" "$DEPLOY_PATH/shared/.env" "$DEPLOY_PATH/shared/uploads"
   chmod 640 "$DEPLOY_PATH/shared/.env"
   chmod 2775 "$DEPLOY_PATH/shared/uploads"
   ```

8. **Primer despliegue.**

   ```bash
   bin/deploy production
   ```

   Después instala WordPress (o importa la base de datos) con el comando que te muestra el script.

## Notas

- **Cabeceras.** nginx añade HSTS y una CSP en modo *report-only*. Revisa la consola del navegador y, cuando no haya avisos, cambia `Content-Security-Policy-Report-Only` por `Content-Security-Policy`.
- **OPcache.** nginx pasa a PHP `$realpath_root`, así que php-fpm y OPcache ven la release nueva en cuanto cambia `current`. No hace falta recargar php-fpm.
- **Limit Login Attempts.** El health check del despliegue omite la prueba de login fallido para no acabar bloqueando tu IP en producción.
