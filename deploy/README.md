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
4. **Publicación.** Cambia `current` de forma atómica (`mv -T`), sin ningún momento sin web, y pasa el health check. Si la web queda caída, **vuelve sola** a la release anterior.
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

9. **Copias de seguridad.** Ver [Copias de seguridad](#copias-de-seguridad).

## Copias de seguridad

Las copias se hacen con restic **en el VPS**, una vez al día por sitio. Cada copia guarda:

- la base de datos, volcada directamente a restic sin pasar por un fichero temporal (si el volcado falla, no se guarda nada);
- `shared/`, es decir, `uploads` y `.env`.

Las dos partes son independientes: si falla la base de datos, los ficheros se copian igualmente, pero el servicio termina con error, avisa indicando qué parte ha fallado y no aplica la retención.

El código no se copia: está en git y `bin/deploy` lo reconstruye. Todo va cifrado y se guarda fuera del VPS.

Cada pieza es un **adaptador** que se elige con una variable en `/etc/foundry-backup/<sitio>.env` (plantilla: [site.env.example](server/backup/site.env.example)):

| Variable | Opciones | Adaptadores en |
| --- | --- | --- |
| `BACKUP_BACKEND` | `s3` (B2, Wasabi, R2, Scaleway, AWS, MinIO…), `sftp` (Storage Box…), `rest` (rest-server), `b2` (API nativa), `local` | `server/backup/lib/backends/` |
| `DB_DRIVER` | `mariadb`, `mysql` | `server/backup/lib/databases/` |
| `NOTIFY_DRIVER` | `none`, `healthchecks`, `webhook` | `server/backup/lib/notifiers/` |

Para añadir otro, crea un fichero en la carpeta correspondiente que defina la misma función que los demás: `backend_configure`, las `db_*` o `notifier_configure` y `notify`. Ya se puede usar por su nombre.

Por defecto la base de datos se lee de `shared/.env` (`DB_FROM_WP_ENV=true`), así que no hay que repetir credenciales.

### Instalar (una vez por servidor y por sitio, como root)

```bash
apt install -y restic
cp -r deploy/server/backup /opt/foundry-backup     # desde la copia del repo en el servidor
ln -sf /opt/foundry-backup/foundry-backup /usr/local/bin/foundry-backup
cp /opt/foundry-backup/systemd/* /etc/systemd/system/ && systemctl daemon-reload
install -d -m 700 /etc/foundry-backup
```

Por cada sitio:

```bash
SITIO=cliente
openssl rand -base64 32 > /etc/foundry-backup/$SITIO.password
chmod 600 /etc/foundry-backup/$SITIO.password
cp /opt/foundry-backup/site.env.example /etc/foundry-backup/$SITIO.env
chmod 600 /etc/foundry-backup/$SITIO.env      # y rellénalo
foundry-backup init $SITIO
foundry-backup run $SITIO && foundry-backup restore-test $SITIO
systemctl enable --now foundry-backup@$SITIO.timer foundry-backup-check@$SITIO.timer
```

> ⚠️ **Guarda la contraseña de `/etc/foundry-backup/<sitio>.password` en tu gestor de contraseñas.** Sin ella las copias no se pueden leer, y si se pierde el VPS, se pierde con él.

Para el destino SFTP, la clave y el `known_hosts` van en `/etc/foundry-backup/` (`ssh-keygen -t ed25519 -f /etc/foundry-backup/id_ed25519` y `ssh-keyscan -p <puerto> <host> > /etc/foundry-backup/known_hosts`).

### Qué se ejecuta solo

| Timer | Cuándo | Qué hace |
| --- | --- | --- |
| `foundry-backup@<sitio>.timer` | todos los días a las 03:30 (con un margen aleatorio de 30 min) | copia y retención (por defecto 7 diarias, 4 semanales y 6 mensuales) |
| `foundry-backup-check@<sitio>.timer` | domingos a las 05:00 | `restic check` leyendo un 5 % de los datos y **restore test**: restaura en una carpeta y una base de datos temporales, comprueba tablas y `siteurl` y lo borra todo |

Ver resultados: `journalctl -u foundry-backup@cliente` y `systemctl list-timers 'foundry-backup*'`.

Avisos: cualquier fallo de `run`, `check` o `restore-test` avisa con las últimas líneas del log. Los avisos de inicio y de éxito solo los manda `run`, así que el check de healthchecks mide la copia diaria y avisa también si **deja de ejecutarse**. Si falta la URL del notificador, el script falla al arrancar, antes de copiar nada.

Los valores de `DB_NAME`, `DB_PREFIX` y `DB_HOST` que llegan de `shared/.env` se validan antes de usarlos: solo letras, números y `_` (el nombre admite también `-` y `$`, y el host `.` y `:puerto`).

### Restaurar

Lo primero no toca producción: extrae la copia a una carpeta.

```bash
foundry-backup snapshots cliente                     # copias disponibles
foundry-backup restore cliente /root/restore         # la última (o: … /root/restore <snapshot-id>)
```

Lo que queda en `/root/restore`:

- `cliente.sql`: el volcado de la base de datos (el nombre es el de `DB_NAME`);
- `srv/www/cliente/shared/`: los uploads y el `.env`.

Aplicarla en producción **es destructivo**: sustituye la base de datos y los uploads actuales.

```bash
# 1. Modo mantenimiento (como deploy)
sudo -u deploy bash -c 'cd /srv/www/cliente/current && wp maintenance-mode activate'
# 2. Base de datos: sustituye las tablas que contiene la copia
mariadb cliente < /root/restore/cliente.sql
# 3. Uploads: deja la carpeta exactamente como en la copia
rsync -a --delete /root/restore/srv/www/cliente/shared/uploads/ /srv/www/cliente/shared/uploads/
# 4. .env: solo si se ha perdido o dañado (compáralo antes con diff)
# 5. Fin del mantenimiento y comprobación
sudo -u deploy bash -c 'cd /srv/www/cliente/current && wp maintenance-mode deactivate && wp cache flush'
rm -rf /root/restore
```

El volcado sustituye las tablas que contiene la copia, pero no borra las que se crearon después. Para dejar la base de datos idéntica a la copia, haz `DROP DATABASE` y `CREATE DATABASE` antes del paso 2.

### Más protección (opcional)

Con esta configuración, quien se haga con el control de root del VPS puede borrar también las copias. Para evitarlo:

- usa una clave sin permiso de borrado (B2/S3 con *Object Lock* o una application key sin `deleteFiles`), o un `rest-server --append-only`;
- quita la retención del timer y ejecuta `restic forget --prune` desde tu máquina con otra clave que sí pueda borrar.

## Probar en local sin VPS

`tests/vps/run.sh` levanta un VPS falso (Debian 13 en Docker) y prueba de punta a punta todo lo de este documento. Prepara el servidor siguiendo los pasos de arriba con las plantillas del repo (nginx, php-fpm, `env.production`, `foundry-backup`), así que si una se rompe, la prueba falla.

```bash
tests/vps/run.sh
```

En unos 2 minutos (la primera vez algo más, por la imagen) comprueba:

1. `bin/server-init`, también que repetirlo no cambia `shared/.env`;
2. el primer despliegue, la instalación de WordPress y el smoke test del hardening contra el VPS;
3. un segundo despliegue con health check, y que lo que no cambia se comparte por hardlink;
4. un despliegue con un error fatal de PHP: se detiene antes de publicar;
5. `bin/rollback`;
6. `foundry-backup init`, `run`, `check` y `restore-test` contra un rest-server, con avisos por webhook;
7. una copia con la base de datos parada: los ficheros se copian, termina con error y avisa;
8. la limpieza: no quedan contenedores y la copia de trabajo de git no cambia.

Con `--keep` el VPS sigue en marcha en `https://localhost:8443` para inspeccionarlo. Para quitarlo después:

```bash
FAKE_VPS_KEY=x docker compose -f tests/vps/compose.yml down -v
```

Necesita Docker, DDEV, `rsync`, `ssh` y los puertos locales 2222 y 8443 libres (se cambian con `FAKE_VPS_SSH_PORT` y `FAKE_VPS_HTTPS_PORT`). Despliega `HEAD`, es decir, lo que hay **commiteado**. Las releases de prueba son commits sueltos que no tocan ninguna rama.

Lo que no cubre: los timers de systemd y el cron (en el contenedor no hay systemd), certbot y los destinos de copia distintos de rest-server.

## Notas

- **Cabeceras.** nginx añade HSTS y una CSP en modo *report-only*. Revisa la consola del navegador y, cuando no haya avisos, cambia `Content-Security-Policy-Report-Only` por `Content-Security-Policy`.
- **OPcache.** nginx pasa a PHP `$realpath_root`, así que php-fpm y OPcache ven la release nueva en cuanto cambia `current`. No hace falta recargar php-fpm.
- **Health check** (`bin/lib/health.sh`): comprueba que `current/REVISION` es el commit desplegado y que la portada y `/wp/wp-login.php` responden, siguiendo redirecciones, sin timeout y sin 500, 502 ni 504. Mide si la web está caída, no si está configurada como en CI: un 503 de mantenimiento, una redirección entre www y sin www, o un login oculto (404) no revierten el despliegue. Nunca intenta hacer login, así que no suma intentos a Limit Login. El smoke test completo del hardening es solo del CI.
- **XML-RPC.** nginx lo corta antes de PHP. Para reactivarlo (Jetpack…) quita las dos líneas `location … xmlrpc.php` del vhost **y** activa el filtro `foundry_xmlrpc` del mu-plugin; con solo uno de los dos sigue bloqueado.
- **Cabeceras básicas.** Las cuatro (`nosniff`, `X-Frame-Options`, `Referrer-Policy`, `Permissions-Policy`) las envía nginx en todas las respuestas, también las estáticas. Las que manda PHP se ocultan con `fastcgi_hide_header`, así que no se duplican. El mu-plugin las envía para DDEV y CI: si cambias una política, cámbiala en los dos sitios.
- **Versión de PHP.** `composer.json` fija `config.platform.php` en `8.4.1`, así que el lock siempre se resuelve para el PHP mínimo de producción (Debian 13 trae una versión superior) y no para el de tu máquina. Si el servidor tuviera un PHP más antiguo que el que exigen las dependencias, la comprobación previa fallaría (por el `platform_check.php` de Composer) y la release no se publicaría.
- **`WP_CLI`** en `production.conf` debe ser una sola ruta, sin espacios. Para un `.phar`, dale permisos de ejecución y pon su ruta.
