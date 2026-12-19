<div align="center">
  <img src="web/foundry.svg" width="88" height="88" alt="" />
  <h1>WordPress Foundry</h1>
  <p><strong>Una base reproducible para cada web que el cliente gestiona</strong></p>

<img alt="WordPress" src="https://img.shields.io/badge/WordPress-206581?style=flat-square" />
<img alt="Bedrock" src="https://img.shields.io/badge/Bedrock-104859?style=flat-square" />
<img alt="Composer" src="https://img.shields.io/badge/Composer-694930?style=flat-square" />
<img alt="DDEV" src="https://img.shields.io/badge/DDEV-19558c?style=flat-square" />

[Crear un sitio](#crear-un-sitio-independiente) · [Comandos](#comandos) · [Módulos](modules/README.md) · [Despliegue](deploy/README.md)

</div>

Elige esta plantilla si el cliente editará contenidos desde WordPress o necesita módulos como una tienda. Crea un repositorio por cliente, de forma independiente o desde Wivero mediante `foundry.conf`.

| Responsabilidad | Cómo se gestiona |
| --- | --- |
| Contenido | El cliente publica desde el escritorio. La instalación de código está restringida. |
| Código y entornos | Composer fija WordPress, temas y plugins. Cada entorno conserva su propio `.env` fuera de Git. |
| Identidad | Configura el logotipo del tema y el icono del sitio en WordPress. El icono del cliente sustituye al predeterminado en la web, el acceso y el escritorio. |

Para preparar el entorno consulta la [guía de desarrollo](docs/desarrollo.md). Antes de entregar, revisa la marca, el formulario, las analíticas y los textos legales con el cliente.

## Crear un sitio independiente

Desde un clon de la plantilla, con Git, Bash, tar y Python 3.9+ con zonas horarias.
El directorio padre debe existir. El nombre de la carpeta admite de 2 a 32 letras
minúsculas, dígitos y guiones, debe empezar por letra y terminar en letra o número.

```bash
bin/new-site ../cafe-sur --title "Café del Sur" --set TIMEZONE=Atlantic/Canary --set BRAND_COLOR=#165346
cd ../cafe-sur
bin/foundry config
ddev setup
```

Guarda la contraseña de administrador que muestra el alta y abre https://cafe-sur.ddev.site. Configura `ADMIN_EMAIL` antes de recibir mensajes. Por defecto es una dirección local. Para una tienda añade `--set MODULES=shop` al crear la copia. DDEV instalará los módulos en el primer setup.

La copia sale del último commit local de la plantilla. No arrastra el historial,
los remotos ni archivos locales sin versionar. Usa siempre un clon base sin datos
de clientes. El nuevo repositorio queda en `main` sin commits. Revisa
`foundry.conf` y los cambios antes del primer commit. La creación no instala
dependencias ni publica el sitio. Añade `--dry-run` para validar sin escribir el destino.

### Automatizar con Wivero

El mismo comando acepta el `foundry.conf` de Wivero, sin acceso a su API ni claves.
Elige una de estas alternativas desde el clon base.

```bash
bin/new-site ../otro-sitio --manifest /ruta/al/foundry.conf
bin/new-site ../otro-sitio --manifest - < /ruta/al/foundry.conf
```

La importación conserva `SITE_NAME` aunque la carpeta se llame de otra forma.
Usa el formato de Wivero con valores entrecomillados, `CONTRACT='1'`, `STACK`,
`SITE_NAME` y `SITE_TITLE`. La salida JSON indica pila, nombre, ruta, revisión
y si se creó el proyecto. Un fallo devuelve un código distinto de cero. No se
sobrescriben carpetas existentes. El runner de Wivero puede seguir escribiendo
directamente el manifiesto en su copia como hasta ahora.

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
ADMIN_USER="tu-nombre"         # vacío = admin
ADMIN_EMAIL="tu@correo.com"    # recibe los mensajes del formulario
LOCALE="es_ES"                 # vacío = inglés
BRAND_COLOR="#1d2327"          # login, panel, sitemap y guía del cliente
BRAND_ACCENT="#2271b1"
```

Si el proyecto viene de WordPress Factory, descarga allí su `foundry.conf` y sustituye este fichero: trae los datos y los módulos elegidos.

**3. Arranca:**

```bash
ddev setup
```

Al terminar abre el panel. **Apunta la contraseña del administrador**: se muestra una sola vez. La web queda en `https://mi-cliente.ddev.site`.

**4. Activa módulos**, solo si los necesitas y siempre después de `ddev setup`. `shop` añade una tienda WooCommerce configurada para España; `elementor`, el editor visual Elementor; `multilingual`, varios idiomas con Polylang; `bookings`, reservas de citas; `members`, un área privada, y `payments`, pagos con enlaces de Stripe ([modules/](modules/README.md)):

```bash
bin/foundry module enable shop
```

```bash
bin/foundry module enable elementor
```

```bash
bin/foundry module enable multilingual
```

```bash
bin/foundry module enable bookings
```

```bash
bin/foundry module enable members
```

```bash
bin/foundry module enable payments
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
4. Instala WordPress con los datos del manifiesto, en su idioma, y activa los plugins.
5. Configura la base ([qué incluye](#qué-trae-de-serie)) y los módulos activos. Rellena lo que falta; **no pisa lo que cambies en el panel**.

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
| Documentos para el cliente | `make client-docs u=https://…` | `bin/foundry client-docs https://…` |
| Traducciones de plugins nuevos | | `bin/foundry language` |
| Borrar el entorno local (BD incluida) | (a propósito, sin atajo) | `ddev delete -O` |

Los `<slug>` son los mismos que en wordpress.org; por ejemplo, `wp-plugin/wordpress-seo`.

## Qué trae de serie

**Seguridad (mu-plugin `foundry-hardening.php`, siempre activo)**

- `xmlrpc.php` responde 403 y no hay pingbacks.
- No se pueden sacar los nombres de usuario: `/wp-json/wp/v2/users` exige sesión, `?author=N` no redirige, los archivos de autor están desactivados para visitantes y los usuarios no aparecen en el sitemap.
- No se muestra la versión de WordPress.
- El login da un error genérico, sin decir si el usuario existe.
- Contraseñas de aplicación desactivadas.
- Contraseñas de 12 caracteres o más, sin el nombre de usuario dentro (en local no se exige).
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
| Koko Analytics | visitas sin cookies ni terceros: no necesita aviso de cookies | plugin normal |
| Contact Form 7 | formulario de contacto | plugin normal |
| The SEO Framework | títulos, descripciones, sitemap y datos de la empresa | plugin normal |
| Simple History | quién cambió qué en el panel, durante 90 días | plugin normal |
| Query Monitor | depuración | solo en local (`require-dev`) |

**Configurado desde el primer `ddev setup`** (`base/`)

- **Estadísticas** (`foundry-defaults.php`): sin cookies, sin guardar la IP y sin contar al equipo. Los editores ven el resumen. Necesitan wp-cron.
- **Contacto** (`foundry-contact.php`): página y formulario con los datos mínimos, trampa antispam, casilla de privacidad y texto básico de protección de datos. Los mensajes llegan al correo del sitio y **no se guardan en el panel**. Solo carga CSS y JS donde hay formulario.
- **Textos legales**, si `LOCALE` es español: borradores del aviso legal y de la política de privacidad, acordes con lo que trae la plantilla. Lo que va entre `[corchetes]` lo da el cliente, y **los revisa su asesoría** antes de publicarlos.
- **Marca** (`foundry-branding.php`): login y panel con el logo y los colores del cliente, sin avisos de WordPress.
- **Rendimiento**: fotos JPEG servidas en WebP y `<head>` sin emojis ni enlaces inútiles.
- **Si algo falla**: el formulario avisa cuando no hay conexión o el servidor no contesta, sin perder el texto. Si se cae la base de datos o PHP, nginx sirve la última copia de cada página; si no la tiene, se ve `web/app/unavailable.html`. Cambia ahí el texto o los colores por cliente.

Para cambiar algo en un cliente, añade el filtro en `web/app/mu-plugins/cliente.php`:

| Filtro | Por defecto |
| --- | --- |
| `foundry_password_min_length` | `12` |
| `foundry_history_days` | `90` |
| `foundry_webp_uploads` | `true` |
| `foundry_branding` | `true` |
| `foundry_contact_assets` | solo en páginas con formulario |

**Documentos para el cliente**

`bin/foundry client-docs https://…` crea en `docs/cliente/` el correo de entrega con todo lo que hay que pedirle, una guía del panel de dos páginas con sus colores (adaptada a Elementor o al editor de bloques) y la lista de lanzamiento. Complétalos y commitéalos en el repo del cliente.

Un plugin queda **siempre activo** (el cliente no puede desactivarlo) si lo añades a la lista de `extra.installer-paths."web/app/mu-plugins/{$name}/"` en `composer.json` antes de instalarlo con `composer require`. Si ya estaba instalado, después ejecuta `ddev composer reinstall wp-plugin/<slug>`.

> En local todas las peticiones pasan por el router de DDEV, así que todas llegan con la misma IP. Si te bloquea Limit Login, ejecuta `ddev wp option delete limit_login_lockouts`.

## CI (GitHub Actions)

`.github/workflows/ci.yml` se ejecuta en cada pull request, en cada push a `main`, los lunes a las 06:00 UTC y a mano:

- **build**: valida `composer.json`, instala, pasa lint (Pint) y tests (Pest), ejecuta `composer audit` y hace un build de producción (`--no-dev`).
- **smoke**: monta WordPress con MariaDB en modo `staging` y lanza `.github/scripts/smoke.sh`, que comprueba el hardening (XML-RPC, enumeración de usuarios, cabeceras…), la privacidad y el formulario. También que `bin/foundry provision` se pueda repetir.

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
docs/                      guía de desarrollo y plantillas de documentos para el cliente
base/                      configuración común a todos los proyectos
modules/                   funcionalidades opcionales (tienda, Elementor…)
foundry.conf               manifiesto del sitio
contract.json              datos y módulos que acepta la plantilla (lo lee WordPress Factory)
deploy/                    configuración por entorno y plantillas del servidor
.env                       credenciales y URLs del entorno (no se versiona)
```

Tampoco se versionan `vendor/`, `web/app/uploads/*` ni nada de `web/app/plugins/`. Los temas de `web/app/themes/` sí, salvo `twentytwentyfive` y `hello-elementor`. Para versionar un plugin propio o ignorar un tema de Composer, ver [docs/desarrollo.md](docs/desarrollo.md).

## Hoja de ruta

1. ✅ Esqueleto Bedrock + DDEV
2. ✅ mu-plugin de hardening y plugins base por Composer
3. ✅ CI con GitHub Actions (build, smoke test y `composer audit`)
   - 3b. Escaneo de vulnerabilidades de WordPress y plugins (pendiente de clave de API)
4. ✅ Despliegue atómico por rsync a VPS (`releases/` + `current`)
5. ✅ Copias de seguridad con restic (destino, base de datos y avisos intercambiables por variable)

## Licencia

[MIT](LICENSE) © sempitern0. Incluye código de Bedrock, © Roots Software LLC, también bajo MIT ([LICENSE.bedrock.md](LICENSE.bedrock.md)).
