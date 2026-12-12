# wordpress-foundry

Plantilla base para webs WordPress de clientes, con [Bedrock](https://roots.io/bedrock/) y [DDEV](https://ddev.com/) sobre WSL2.

- **Un repo por cliente**, creado a partir de esta plantilla.
- WordPress, plugins y temas se instalan **con Composer**. El cliente edita contenido, pero no instala código (`DISALLOW_FILE_MODS`).
- La configuración de cada entorno vive en `.env`, que nunca se versiona.

## El recorrido completo

| Paso | Cuándo | Guía |
| --- | --- | --- |
| 1. Preparar tu máquina | una vez | [más abajo](#preparar-la-máquina-una-sola-vez) |
| 2. Crear el proyecto | una vez por cliente | [aquí debajo](#empezar-un-proyecto) |
| 3. Desarrollar la web | cada día | [docs/desarrollo.md](docs/desarrollo.md) |
| 4. Preparar el servidor | una vez por cliente | [deploy/README.md](deploy/README.md#preparar-el-vps-una-vez-por-servidor-y-por-sitio) |
| 5. Publicar | en cada cambio | [Despliegue](#despliegue) |

Para empezar a trabajar bastan los pasos 1 a 3. El servidor puede esperar.

## Empezar un proyecto

**1. Clona la plantilla** y deja `origin` libre para el repo del cliente:

```bash
git clone git@github.com:sempitern0/wordpress-foundry.git mi-cliente
```

```bash
cd mi-cliente && git remote rename origin plantilla
```

**2. Rellena [foundry.conf](foundry.conf)**, el **manifiesto del sitio**. Cada dato del cliente se escribe ahí una sola vez y lo usan `ddev setup` y el despliegue:

```bash
SITE_NAME="mi-cliente"         # vacío = nombre de la carpeta
SITE_TITLE="Mi Cliente S.L."
DOMAIN="micliente.com"         # dominio de producción; puede quedar vacío por ahora
```

**3. Arranca:**

```bash
ddev setup
```

Al terminar abre el panel. **Apunta la contraseña de `admin`**: se muestra una sola vez. La web queda en `https://mi-cliente.ddev.site`.

**4. Activa módulos**, solo si los necesitas y siempre después de `ddev setup`. `shop` añade una tienda WooCommerce configurada para España ([modules/](modules/README.md)):

```bash
bin/foundry module enable shop
```

**5. Guarda el punto de partida** en el repo del cliente (créalo antes, vacío y privado):

```bash
git add -A && git commit -m "Proyecto inicial"
```

```bash
git remote add origin git@github.com:<usuario>/mi-cliente.git && git push -u origin main
```

Y ya puedes trabajar: [docs/desarrollo.md](docs/desarrollo.md) explica temas, plugins, idioma y actualizaciones.

### Qué hace `ddev setup`

Se puede repetir sin miedo: no toca el `.env` ni un WordPress ya instalado.

1. Pone al proyecto DDEV el nombre `SITE_NAME` (cambia `.ddev/config.yaml`: commitéalo).
2. Crea `.env` con salts aleatorias.
3. Arranca los contenedores y ejecuta `composer install`.
4. Instala WordPress en inglés, con el título, la zona horaria y los enlaces permanentes del manifiesto, y activa los plugins.
5. Configura los módulos activos.

`bin/foundry config` muestra el manifiesto ya validado.

## Preparar la máquina (una sola vez)

Necesitas WSL2 con Docker Engine, `make`, `jq`, `rsync` y [DDEV](https://ddev.readthedocs.io/en/stable/users/install/ddev-installation/) ≥ 1.25. Clona los repos **dentro** de Linux (`~/…`), nunca en `/mnt/c/…`.

### HTTPS sin avisos (mkcert)

El navegador corre en Windows, así que la autoridad de certificación (CA) se crea allí y se comparte con WSL.

**1. PowerShell en Windows** (normal, no hace falta abrirlo como administrador). Acepta el aviso de seguridad que aparece al ejecutar `mkcert -install`:

```powershell
winget install FiloSottile.mkcert
```

Cierra y vuelve a abrir PowerShell para que encuentre `mkcert`, y sigue:

```powershell
mkcert -install
```

```powershell
$env:CAROOT="$(mkcert -CAROOT)"; setx CAROOT $env:CAROOT; If ($Env:WSLENV -notlike "*CAROOT/up:*") { $env:WSLENV="CAROOT/up:$env:WSLENV"; setx WSLENV $Env:WSLENV }
```

```powershell
wsl --shutdown
```

**2. Terminal de WSL**, al volver a abrirla:

```bash
mkcert -install
```

```bash
ddev poweroff
```

En el siguiente `ddev start` o `ddev setup`, comprueba que `echo $CAROOT` muestra una ruta `/mnt/c/...` y que `ddev describe` lista las URLs `https://`. Si cierras y vuelves a abrir el navegador, debería confiar en ellas.

### Si `ddev start` falla con `Could not resolve host`

Los contenedores no llegan al DNS interno de WSL. Configura uno para Docker:

```bash
echo '{ "dns": ["1.1.1.1", "8.8.8.8"] }' | sudo tee /etc/docker/daemon.json
```

```bash
sudo systemctl restart docker
```

## Comandos

Referencia rápida. El flujo de trabajo está en [docs/desarrollo.md](docs/desarrollo.md).

`make` lista todos los atajos. Son nombres cortos para los comandos de DDEV y del repo, que siguen funcionando igual:

| Acción | Atajo | Comando |
| --- | --- | --- |
| Arrancar / apagar el proyecto | `make up` / `make down` | `ddev start` / `ddev stop` |
| Apagar DDEV entero (todos los proyectos) | `make poweroff` | `ddev poweroff` |
| Estado y URLs | `make status` | `ddev describe` |
| Abrir web / panel / correos | `make open` / `make admin` / `make mail` | `ddev launch` / `ddev launch /wp/wp-admin/` / `ddev mailpit` |
| Terminal en el contenedor / logs | `make shell` / `make logs` | `ddev ssh` / `ddev logs -f` |
| Añadir un plugin (después hay que activarlo) | `make composer c="require wp-plugin/<slug>"` | `ddev composer require wp-plugin/<slug>` |
| Actualizar todo menos WordPress ([cómo](docs/desarrollo.md#actualizar)) | `make composer c=update` | `ddev composer update` |
| WP-CLI | `make wp c="<comando>"` | `ddev wp <comando>` |
| Cambiar la contraseña de admin | `make wp c="user update admin --user_pass=<nueva>"` | `ddev wp user update admin --user_pass=<nueva>` |
| Exportar / importar BD | `make db-export` / `make db-import f=db.sql.gz` | `ddev export-db -f …` / `ddev import-db -f …` |
| Lint / tests / todo lo rápido | `make lint` / `make test` / `make check` | `ddev composer lint` / `ddev composer test` |
| Auditoría de dependencias | `make composer c=audit` | `ddev composer audit` |
| Smoke test del hardening | `make smoke` | `.github/scripts/smoke.sh <url>` |
| Módulos | `make modules` / `make module m=shop` | `bin/foundry module list` / `… enable shop` |
| Borrar el entorno local (BD incluida) | (a propósito, sin atajo) | `ddev delete -O` |

Los `<slug>` son los mismos que en wordpress.org; por ejemplo, `wp-plugin/wordpress-seo`.

## Qué trae de serie

**Seguridad (mu-plugin `foundry-hardening.php`, siempre activo)**

- `xmlrpc.php` responde 403 y no hay pingbacks.
- No se pueden sacar los nombres de usuario: `/wp-json/wp/v2/users` exige sesión, `?author=N` no redirige, los archivos de autor están desactivados para visitantes y los usuarios no aparecen en el sitemap.
- No se muestra la versión de WordPress.
- El login da un error genérico, sin decir si el usuario existe.
- Contraseñas de aplicación desactivadas.
- Cabeceras `X-Content-Type-Options`, `X-Frame-Options`, `Referrer-Policy` y `Permissions-Policy`.
- Nadie puede instalar ni editar plugins o temas desde el panel, tampoco en local (`DISALLOW_FILE_MODS`, `DISALLOW_FILE_EDIT`).
- Admin solo por HTTPS en producción (`FORCE_SSL_ADMIN`) y máximo 10 revisiones por entrada.

Para reactivar algo en un cliente concreto, crea un mu-plugin propio (`web/app/mu-plugins/cliente.php`) con el filtro que toque: `foundry_xmlrpc`, `foundry_author_archives` o `foundry_application_passwords`. Por ejemplo, `add_filter('foundry_xmlrpc', '__return_true');`.

**Plugins**

| Plugin | Para qué | Carga |
| --- | --- | --- |
| Two Factor | 2FA (TOTP, email, códigos de respaldo), en el perfil de cada usuario | siempre activo (mu-plugin) |
| Limit Login Attempts Reloaded | bloquea IPs tras varios logins fallidos | siempre activo (mu-plugin) |
| FluentSMTP | envío de correo por SMTP o API | plugin normal |
| Query Monitor | depuración | solo en local (`require-dev`) |

Un plugin queda **siempre activo** (el cliente no puede desactivarlo) si lo añades a la lista de `extra.installer-paths."web/app/mu-plugins/{$name}/"` en `composer.json` antes de instalarlo con `composer require`. Si ya estaba instalado, después ejecuta `ddev composer reinstall wp-plugin/<slug>`.

> En local todas las peticiones pasan por el router de DDEV, así que todas llegan con la misma IP. Si te bloquea Limit Login, ejecuta `ddev wp option delete limit_login_lockouts`.

## CI (GitHub Actions)

`.github/workflows/ci.yml` se ejecuta en cada pull request, en cada push a `main`, los lunes a las 06:00 UTC y a mano:

- **build**: valida `composer.json`, instala, pasa lint (Pint) y tests (Pest), ejecuta `composer audit` y hace un build de producción (`--no-dev`).
- **smoke**: monta WordPress con MariaDB en modo `staging` y lanza `.github/scripts/smoke.sh`, que comprueba el hardening (XML-RPC, enumeración de usuarios, cabeceras…).

Las acciones van fijadas por SHA y Dependabot las actualiza cada semana.

> ⚠️ `composer audit` **no cubre WordPress ni los plugins**: `repo.wp-packages.org` no publica avisos de seguridad. Solo revisa las librerías PHP. Mientras no haya un escaneo específico, revisa los avisos de los plugins a mano (por ejemplo en wordfence.com/threat-intel).

Ejecutado en local, el smoke test cuenta un intento de login fallido. Si lo lanzas muchas veces seguidas, Limit Login puede bloquearte; se arregla con `ddev wp option delete limit_login_lockouts`.

## Despliegue

Despliegue atómico por rsync a un VPS (`releases/` + `current`), con comprobación previa, health check y vuelta atrás automática:

```bash
bin/deploy production
```

```bash
bin/rollback production
```

`bin/deploy` sube el **código commiteado en `main`**, aunque no hayas hecho `push`. Los cambios sin commit no van.

El contenido (base de datos y uploads) va aparte, y **solo hasta el lanzamiento**, porque sustituye el del servidor:

```bash
bin/push-content production
```

Configuración en `deploy/production.conf`. Preparar el VPS y detalles: [deploy/README.md](deploy/README.md).

Las **copias de seguridad** (restic: base de datos + uploads + `.env`, diarias, con restore test semanal) se instalan en el VPS. Destino (`s3`, `sftp`, `rest`, `b2`, `local`), base de datos (`mariadb`, `mysql`) y avisos (`none`, `healthchecks`, `webhook`) se eligen con una variable. Ver [deploy/README.md#copias-de-seguridad](deploy/README.md#copias-de-seguridad).

## Estructura

```
config/application.php     configuración base (producción por defecto)
config/environments/       ajustes por WP_ENV (development, staging)
web/app/                   equivalente a wp-content: mu-plugins, plugins, themes, uploads
web/wp/                    núcleo de WordPress (lo instala Composer, no se versiona)
.ddev/                     configuración de DDEV y el comando `ddev setup`
.github/                   CI (workflow, smoke test, Dependabot)
bin/                       deploy, push-content, rollback y server-init
docs/                      guía de desarrollo
modules/                   funcionalidades opcionales (tienda…)
foundry.conf               manifiesto del sitio
deploy/                    configuración por entorno y plantillas del servidor
.env                       credenciales y URLs del entorno (no se versiona)
```

Tampoco se versionan `vendor/`, `web/app/uploads/*` ni nada de `web/app/plugins/`. Los temas de `web/app/themes/` sí, salvo `twentytwentyfive`. Para versionar un plugin propio o ignorar un tema de Composer, ver [docs/desarrollo.md](docs/desarrollo.md).

## Hoja de ruta

1. ✅ Esqueleto Bedrock + DDEV
2. ✅ mu-plugin de hardening y plugins base por Composer
3. ✅ CI con GitHub Actions (build, smoke test y `composer audit`)
   - 3b. Escaneo de vulnerabilidades de WordPress y plugins (pendiente de clave de API)
4. ✅ Despliegue atómico por rsync a VPS (`releases/` + `current`)
5. ✅ Copias de seguridad con restic (destino, base de datos y avisos intercambiables por variable)

## Licencia

[MIT](LICENSE) © sempitern0. Incluye código de Bedrock, © Roots Software LLC, también bajo MIT ([LICENSE.bedrock.md](LICENSE.bedrock.md)).
