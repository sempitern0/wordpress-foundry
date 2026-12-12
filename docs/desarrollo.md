# Desarrollar la web

Todo lo que necesitas para trabajar en WordPress, una vez hecho `ddev setup`. Para publicar, ver [deploy/README.md](../deploy/README.md).

## Dónde vive cada cosa

Es lo más importante: de esto depende qué viaja en un despliegue.

| Qué | Dónde | Cómo llega al servidor |
| --- | --- | --- |
| Tu tema y tus plugins | git, en `web/app/` | `bin/deploy` |
| WordPress y plugins de terceros | `composer.json` y `composer.lock` | `bin/deploy` |
| Traducciones | git, en `web/app/languages/` | `bin/deploy` |
| Páginas, menús, ajustes, usuarios, plugins activos | base de datos | `bin/push-content`, **solo antes de lanzar** |
| Cambios hechos en el editor del sitio (plantillas, estilos) | base de datos | igual, o exportándolos al tema |
| Imágenes y documentos | `web/app/uploads/` | `bin/push-content`, **solo antes de lanzar** |

**Antes de lanzar** manda tu web local: construye todo en local y súbelo con `bin/push-content`. **Después de lanzar** manda la base de datos de producción: el contenido y los ajustes se cambian allí, y tú solo despliegas código.

## Un día normal

```bash
make up          # arranca
make admin       # abre el panel
make down        # al terminar (los datos se conservan)
```

Edita los ficheros de `web/app/` y recarga el navegador. Los errores de PHP salen en pantalla y en `web/app/debug.log`, Query Monitor está en la barra de administración, y los correos que envía la web se quedan en Mailpit (`make mail`).

Antes de commitear:

```bash
make fix         # corrige el estilo PHP
make check       # estilo, tests y scripts
```

## Tema

Lo más rápido es un tema hijo del que trae WordPress. Crea `web/app/themes/mi-tema/style.css`:

```css
/*
Theme Name: Mi tema
Template: twentytwentyfive
Version: 1.0.0
*/
```

```bash
ddev wp theme activate mi-tema
```

Añade a esa carpeta `theme.json` (colores, tipografías, espaciados), `templates/`, `parts/`, `patterns/` y `functions.php`, según lo necesites. Git la versiona sin hacer nada más.

**Cuidado con el editor del sitio.** Lo que cambias en *Apariencia → Editor* se guarda en la base de datos y tiene prioridad sobre los ficheros del tema: si editas una plantilla en el tema y no ves el cambio, suele ser por eso. Para pasarlo a código, usa *Opciones (⋮) → Exportar* en el editor, copia los ficheros del zip a tu tema y borra la versión personalizada en el propio editor.

Para usar un tema de wordpress.org como base:

```bash
ddev composer require wp-theme/<slug>
```

y añade `web/app/themes/<slug>/` a `.gitignore`. Los temas, al contrario que los plugins, no se ignoran solos.

**Fuentes.** Sírvelas desde el tema (`.woff2` en `assets/fonts/`), no desde Google Fonts: así la IP del visitante no sale de la web y no hay que declararlo en la política de privacidad.

## Plugins

### De wordpress.org

Desde el panel no se pueden instalar, a propósito. Se hace con Composer, y después se activan:

```bash
ddev composer require wp-plugin/<slug>
ddev wp plugin activate <slug>
```

Para quitar uno, al revés:

```bash
ddev wp plugin deactivate <slug>
ddev composer remove wp-plugin/<slug>
```

### Propios

Para código pequeño del cliente (tipos de contenido, filtros…), un solo fichero en `web/app/mu-plugins/cliente.php`. Está siempre activo y git lo versiona.

Para un plugin con carpeta propia, `web/app/plugins/mi-plugin/`. **Git ignora `web/app/plugins/*`**: si no lo indicas en `.gitignore`, tu plugin ni se commitea ni se despliega, y nada te avisa. Añade debajo de `!web/app/plugins/.gitkeep`:

```
!web/app/plugins/mi-plugin/
```

### De pago

No están en Composer. Descomprime el plugin en `web/app/plugins/<plugin>/` y añádelo a `.gitignore` como si fuera propio. Para actualizarlo, sustituye la carpeta por la versión nueva. Hazlo solo si el repo es privado.

`make lint` no revisa nada de `web/app/plugins/`, tampoco tus plugins.

## Idioma

`ddev setup` instala el idioma de `LOCALE` (`foundry.conf`). Al añadir plugins o temas, trae sus traducciones:

```bash
bin/foundry language
```

Commitea `web/app/languages/` (unos 6 MB): así las traducciones llegan al servidor. Si el idioma ya está puesto, cambiar `LOCALE` no lo cambia: hazlo en *Ajustes → Generales*.

## Actualizar

Ver qué hay pendiente:

```bash
ddev composer outdated --direct
```

Plugins y temas:

```bash
ddev composer update "wp-plugin/*" "wp-theme/*"
```

WordPress tiene la versión fijada, así que `composer update` **no lo actualiza**. Pide la versión nueva (el `-W` es necesario):

```bash
ddev composer require roots/wordpress:<versión> -W
ddev wp core update-db
```

Prueba la web, commitea `composer.json` y `composer.lock`, y despliega.

## Base de datos

```bash
make snapshot                  # antes de algo arriesgado
ddev snapshot restore          # para volver
```

```bash
make db-export                 # db-<fecha>.sql.gz; git lo ignora
make db-import f=db-x.sql.gz   # SUSTITUYE la base de datos local
```

### Traer producción a local

Útil después de lanzar, para trabajar con el contenido real. Sustituye tu base de datos local. Cambia `deploy@vps`, las rutas y las URLs por las tuyas:

```bash
ssh deploy@vps 'cd /srv/www/mi_cliente/current && wp db export - | gzip' > db-produccion.sql.gz
```

```bash
make db-import f=db-produccion.sql.gz
```

```bash
ddev wp search-replace 'https://micliente.com' 'https://mi-cliente.ddev.site' --all-tables-with-prefix
```

```bash
rsync -rltz deploy@vps:/srv/www/mi_cliente/shared/uploads/ web/app/uploads/
```

Si producción envía el correo con FluentSMTP, desactívalo en local: si no, tu copia podría mandar correos reales a los clientes.

```bash
ddev wp plugin deactivate fluent-smtp
```

El volcado tiene datos personales: bórralo cuando termines.

## Seguir en otro ordenador

Clona el repo del cliente y ejecuta `ddev setup`. El código queda igual, pero WordPress sale vacío: importa una base de datos (`make db-export` en el otro equipo, o la de producción) y copia `web/app/uploads/`.
