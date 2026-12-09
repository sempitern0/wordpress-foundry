# Módulos

Un módulo es una funcionalidad opcional (por ejemplo, una tienda) que se elige **al crear el proyecto** del cliente. Con `DISALLOW_FILE_MODS` el cliente no instala plugins, así que activar un módulo cambia el repo y el resultado se commitea.

```bash
bin/foundry module list            # disponibles (* = activo)
bin/foundry module enable <nombre> # lo activa en este repo
```

## Contrato

```
modules/<nombre>/
  module.conf     obligatorio
  files/          opcional: se copia al repo con las mismas rutas
  provision.sh    opcional: configuración con WP-CLI
```

**`module.conf`**

```bash
DESCRIPTION="Una línea para bin/foundry module list"
PACKAGES="wp-plugin/ejemplo:^1.0"   # composer require (separados por espacios)
DEV_PACKAGES=""                     # composer require --dev
```

**`files/`**: `files/web/app/mu-plugins/foundry-ejemplo.php` acaba en `web/app/mu-plugins/foundry-ejemplo.php`. Si el destino ya existe, no se pisa: se avisa cuando es distinto.

**`provision.sh`**: configura WordPress (opciones, páginas, ajustes de plugins). Debe ser **idempotente**, porque `ddev setup` lo vuelve a ejecutar en cada pasada. Recibe:

- `WP`: el comando de WP-CLI, por ejemplo `ddev wp`. Úsalo así, sin dar por hecho que es local:

  ```bash
  read -ra wp <<<"${WP:?}"
  "${wp[@]}" option update ejemplo_activo yes
  ```

- `SITE_NAME` y `SITE_TITLE`, del manifiesto.

Activa aquí los plugins del módulo (`"${wp[@]}" plugin activate …`): `ddev setup` solo activa todos los plugins en la instalación inicial, y un módulo puede llegar después.

## Qué hace `enable`

1. `composer require` de `PACKAGES` y `DEV_PACKAGES`.
2. Copia `files/`.
3. Añade el módulo a `MODULES` en `foundry.conf`. Esto va al final: si un paso anterior falla, el módulo no queda activo y se puede repetir.
4. Si WordPress ya está instalado, ejecuta su `provision.sh`; si no, lo hará `ddev setup`.

Activarlo dos veces no cambia nada. No hay `disable`: quitar un módulo implica decidir qué pasa con sus datos.
