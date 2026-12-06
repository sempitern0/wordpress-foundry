# wordpress-foundry

Plantilla base para webs WordPress de clientes, con [Bedrock](https://roots.io/bedrock/) (Roots) y [DDEV](https://ddev.com/) sobre WSL2.

- **Un repo por cliente**, derivado de esta base.
- WordPress, plugins y temas se gestionan **con Composer**. El cliente edita contenido desde el panel, pero no instala ni actualiza código (`DISALLOW_FILE_MODS`).
- Toda la configuración por entorno vive en `.env`, que nunca se versiona.

## Requisitos

- Windows con WSL2 (Ubuntu/Debian) y el repo clonado **dentro** del sistema de ficheros de Linux (`~/…`, no `/mnt/c/…`).
- Docker Engine en WSL2 (o Docker Desktop con la integración WSL activa).
- DDEV ≥ 1.25.

> Si `ddev start` falla con `Could not resolve host` al construir imágenes, los contenedores no llegan al DNS de WSL. Fíjalo en `/etc/docker/daemon.json` con `{ "dns": ["1.1.1.1", "8.8.8.8"] }` y reinicia Docker con `sudo systemctl restart docker`.

## Arranque

```bash
git clone <repo> mi-cliente && cd mi-cliente
cp .env.example .env          # y sustituye las salts "generateme"
ddev start
ddev composer install
ddev launch                   # abre la web y el instalador de WordPress
```

Instalación sin navegador:

```bash
ddev wp core install --url="$(ddev describe -j | jq -r .raw.primary_url)" --title='Mi web' \
  --admin_user=admin --admin_email=admin@example.com --prompt=admin_password
```

Panel de administración: `ddev launch /wp/wp-admin/`.

## Comandos habituales

| Acción | Comando |
| --- | --- |
| Arrancar / parar | `ddev start` / `ddev stop` |
| Añadir un plugin | `ddev composer require wp-plugin/<slug>` |
| Actualizar dependencias | `ddev composer update` |
| WP-CLI | `ddev wp <comando>` |
| Base de datos (export / import) | `ddev export-db -f db.sql.gz` / `ddev import-db -f db.sql.gz` |
| Lint / tests | `ddev composer lint` / `ddev composer test` |

## Estructura

```
config/
  application.php          # configuración base (producción por defecto)
  environments/            # overrides por WP_ENV (development, staging)
web/                       # docroot
  app/                     # equivalente a wp-content
    mu-plugins/  plugins/  themes/  uploads/
  wp/                      # núcleo de WordPress (Composer, no versionado)
  wp-config.php            # solo carga config/application.php
vendor/                    # dependencias de Composer (no versionado)
.ddev/                     # configuración de DDEV
```

No se versionan `.env`, `vendor/`, `web/wp/`, `web/app/uploads/*` ni los plugins o temas instalados por Composer (ver `.gitignore`).

## Hoja de ruta

1. ✅ Esqueleto Bedrock + DDEV.
2. mu-plugin de hardening y plugins base por Composer.
3. CI con GitHub Actions (build y `composer audit`).
4. Despliegue atómico por rsync a VPS (`releases/` + `current`).
5. Copias de seguridad con restic.

## Licencia

[MIT](LICENSE) © sempitern0. Incluye código de Bedrock, © Roots Software LLC, también bajo MIT (ver [LICENSE.bedrock.md](LICENSE.bedrock.md)).
