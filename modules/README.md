# Módulos

Un módulo es una funcionalidad opcional (por ejemplo, una tienda) que se elige **al crear el proyecto** del cliente. Con `DISALLOW_FILE_MODS` el cliente no instala plugins, así que activar un módulo cambia el repo y el resultado se commitea.

```bash
bin/foundry module list            # disponibles (* = activo)
bin/foundry module enable <nombre> # lo activa en este repo
```

## Contrato con WordPress Factory

`contract.json` declara qué datos (`foundry.conf`) y qué módulos acepta esta plantilla. La factory guarda una copia y valida con ella antes de generar un manifiesto. Al añadir un módulo o cambiar una regla de `bin/lib/foundry.sh`, actualízalo: `make check` falla si no coinciden. Si un cambio rompe manifiestos anteriores, sube `contract`.

Un manifiesto puede llegar con módulos ya elegidos en `MODULES`: `ddev setup` los instala (`bin/foundry module sync`).

## Contrato de un módulo

```
modules/<nombre>/
  module.conf     obligatorio
  settings.conf   opcional: ajustes del módulo, se añaden a foundry.conf
  files/          opcional: se copia al repo con las mismas rutas
  provision.sh    opcional: configuración con WP-CLI
  smoke.sh        opcional: comprobaciones para .github/scripts/smoke.sh
```

**`module.conf`**

```bash
DESCRIPTION="Una línea para bin/foundry module list"
PACKAGES="wp-plugin/ejemplo:^1.0"   # composer require (separados por espacios)
DEV_PACKAGES=""                     # composer require --dev
```

**`settings.conf`**: variables con el prefijo del módulo (`SHOP_*`…) y su valor por defecto, comentadas. `enable` las añade una vez al final de `foundry.conf`, bajo `# --- Módulo <nombre> ---`, para que se ajusten por cliente. Las que ya trae el manifiesto (por ejemplo, de Wivero) no se repiten: manda su valor.

**`files/`**: `files/web/app/mu-plugins/foundry-ejemplo.php` acaba en `web/app/mu-plugins/foundry-ejemplo.php`. Si el destino ya existe, no se pisa: se avisa cuando es distinto.

**`provision.sh`**: configura WordPress (opciones, páginas, ajustes de plugins). Debe ser **idempotente**, porque `ddev setup` lo vuelve a ejecutar en cada pasada. Recibe:

- `WP`: el comando de WP-CLI, por ejemplo `ddev wp`. Úsalo así, sin dar por hecho que es local:

  ```bash
  read -ra wp <<<"${WP:?}"
  "${wp[@]}" option update ejemplo_activo yes
  ```

- todo el manifiesto: `SITE_NAME`, `SITE_TITLE`, `DOMAIN`… y los ajustes de los módulos.

Activa aquí los plugins del módulo (`"${wp[@]}" plugin activate …`): `ddev setup` solo activa todos los plugins en la instalación inicial, y un módulo puede llegar después. Las traducciones ya están instaladas en ese momento.

**`smoke.sh`**: lo carga `.github/scripts/smoke.sh` (con `source`) cuando el módulo está activo. Usa sus funciones: `check <descripción> <obtenido> <esperado>`, `code <url>` (código HTTP), `pass`, `fail`, y las variables `BASE` y `CURL`. Solo lecturas: el smoke también se lanza contra sitios reales.

## Qué hace `enable`

1. `composer require` de `PACKAGES` y `DEV_PACKAGES`.
2. Copia `files/` y añade `settings.conf` a `foundry.conf`.
3. Añade el módulo a `MODULES` en `foundry.conf`. Esto va al final: si un paso anterior falla, el módulo no queda activo y se puede repetir.
4. Si WordPress ya está instalado, ejecuta su `provision.sh`; si no, lo hará `ddev setup`.

Activarlo dos veces no cambia nada. No hay `disable`: quitar un módulo implica decidir qué pasa con sus datos.

## Sin DDEV

En el CI o en un servidor, cambia los comandos:

```bash
FOUNDRY_COMPOSER="composer" FOUNDRY_WP="wp" bin/foundry module enable <nombre>
```

```bash
FOUNDRY_WP="wp" bin/foundry provision
```

```bash
FOUNDRY_WP="wp" bin/foundry language
```

El CI prueba cada módulo en su propia variante del job `smoke` (matriz `modules`).

## Módulos disponibles

### `elementor`: editor visual

Instala Elementor (gratuito) y Hello Elementor, y el mu-plugin `foundry-elementor.php`: sin telemetría, sin IA, sin Google Fonts, con `<main>` para lectores de pantalla y precarga de la foto de cabecera. La primera vez pone `BRAND_COLOR` y `BRAND_ACCENT` en los colores globales; después mandan los del editor.

- **Tema.** Si ya usas uno propio, no lo cambia. Para uno nuevo, haz un tema hijo de `hello-elementor`.
- **Páginas por código.** `builder.php` crea páginas con funciones cortas (`foundry_el_section`, `foundry_el_heading`…), editables después en Elementor. No pisa las que alguien haya editado. El ejemplo está en la cabecera del fichero.

### `bookings`: reservas de citas

Instala Simply Schedule Appointments (gratuito). La primera vez crea un servicio y la página `/reservar/` (`/book/` si `LOCALE` no es español) con los ajustes de `foundry.conf`: `BOOKINGS_SERVICE`, `BOOKINGS_DURATION` (minutos), `BOOKINGS_DAYS` (1 lunes … 7 domingo) y `BOOKINGS_HOURS` (`09:00-14:00 16:00-19:00`). Usa la zona horaria del sitio y `BRAND_ACCENT`.

- **Repetible.** Solo configura la primera vez. Después, cambiar `BOOKINGS_*` no tiene efecto: servicios, horarios, avisos y la página se llevan desde el panel, y lo que se renombre o borre no se vuelve a crear.
- **Límites.** La versión gratuita es para una sola persona y no cobra al reservar. Equipos, señales y pagos requieren una licencia.
- **Datos personales.** Las citas guardan nombre y correo en la base de datos del sitio. Inclúyelo en la política de privacidad.
- **Pruebas.** `tests/booking.sh <url>` hace una reserva real con la API del formulario. Crea citas: nunca contra producción.

### `members`: área privada

Instala Members (gratuito) y el mu-plugin `foundry-members.php`. La primera vez crea los niveles de `MEMBERS_ROLES` (`foundry.conf`, separados por comas: `Socio, Junta directiva`) y la página `/area-privada/` (`/members-area/` si `LOCALE` no es español), visible para todos ellos.

- **Proteger una página.** Elige en el editor qué niveles la ven. Las páginas hijas heredan los permisos, salvo que tengan los suyos.
- **Quién entra.** El visitante va al login y vuelve a la página; una cuenta sin ese nivel recibe un 403. Los socios no ven el panel, solo su perfil.
- **Altas.** Las hace el equipo en *Usuarios*. El registro público sigue cerrado.
- **Sin fugas.** Lo protegido no sale en la API REST, el buscador, los feeds, el sitemap ni la meta descripción. El **título** sí puede verse en menús y listados de páginas.
- **Los archivos no se protegen.** Un PDF de la biblioteca de medios se abre sin sesión si se conoce su enlace: no subas ahí documentos confidenciales.
- **Repetible.** Solo configura la primera vez. Después, niveles, permisos y página se llevan desde el panel, y lo que se renombre o borre no se vuelve a crear.
- **Límites.** Sin cuotas, caducidad ni registro abierto.
- **Pruebas.** `WP="ddev wp" tests/access.sh <url>` entra con varias cuentas y busca fugas. Crea usuarios: nunca contra producción.

### `multilingual`: varios idiomas

Instala Polylang. El idioma principal es `LOCALE` y los extra van en `MULTILINGUAL_LOCALES` (`foundry.conf`, por defecto `en_US`), separados por espacios. Es el único ajuste de módulo que está en `contract.json`: Wivero puede enviarlo en el manifiesto. `provision.sh` instala sus traducciones, da de alta los idiomas que falten y asigna el principal al contenido que aún no tiene idioma. Cada página se traduce aparte desde el editor; los idiomas extra van en `/en/…` y el principal, sin prefijo.

- **Repetible.** Nunca borra un idioma ni cambia el principal si ya hay idiomas: eso se decide en *Idiomas* del panel. Quitar un idioma de `MULTILINGUAL_LOCALES` no lo quita de la web.
- **Con `shop`.** Avisa: productos, carrito y checkout quedan en el idioma principal. Traducirlos requiere Polylang for WooCommerce, que es de pago.
- **Sin redirecciones** por el idioma del navegador: cada URL muestra siempre el mismo idioma.

### `payments`: pagos, cuotas y donaciones

Sin plugin: cada botón lleva a un enlace de pago ([Payment Links](https://docs.stripe.com/payment-links)) que el cliente crea en su cuenta de Stripe. La web no guarda claves ni recibe datos de tarjetas. Los enlaces van en `foundry.conf` y son públicos: `PAYMENTS_ONE_OFF_URL` (pago suelto), `PAYMENTS_RECURRING_URL` (cuota), `PAYMENTS_DONATION_URL` (importe libre) y `PAYMENTS_PORTAL_URL` (gestionar la cuota). Rellena solo los que use.

- **Sin enlaces aún.** `/pagos/` (`/payments/` si `LOCALE` no es español) y `/gracias/` quedan en borrador. Al ponerlos, `bin/foundry provision` las publica, salvo que alguien haya editado el borrador. Después se llevan desde el panel.
- **Volver a la web.** En Stripe, en *Después del pago* de cada enlace, indica la dirección de `/gracias/`. No se indexa.
- **Enlaces de prueba** (`test_`). Valen en local y staging; en producción sus botones no se muestran.
- **La web no se entera del pago.** Los cobros, recibos y bajas se consultan en Stripe. Pagar una cuota no da acceso al área privada de `members`.
- **Donaciones mensuales.** Stripe no admite importe libre periódico: crea una cuota por importe.
- **Textos legales.** Añade Stripe a la política de privacidad, y las condiciones de pago, cancelación y desistimiento: las redacta la asesoría del cliente.

### `shop`: tienda WooCommerce para España

Instala WooCommerce y el mu-plugin `foundry-shop.php`, que quita el asistente, el marketplace, las sugerencias, las promociones y el seguimiento de uso. `provision.sh` aplica en cada `ddev setup`:

- las páginas de tienda, carrito y checkout por bloques y mi cuenta;
- país y provincia, moneda y formato español (`1.234,56 €`), con precios IVA incluido;
- IVA al 21 % (estándar), 10 % (clase *Tasa reducida*, o *Reduced rate* en inglés) y 4 % (clase *Superreducido*), sobre la dirección de envío;
- la zona de envío «España», con tarifa plana y envío gratis desde un importe;
- las pasarelas de `SHOP_PAYMENTS`.

Ajustes en `foundry.conf`: `SHOP_COUNTRY`, `SHOP_CURRENCY`, `SHOP_PAYMENTS`, `SHOP_FLAT_RATE` (IVA incluido) y `SHOP_FREE_FROM`.

Tenlo en cuenta:

- **Modo «próximamente».** Se quita en desarrollo y staging. En producción la tienda queda oculta hasta que la lances en *WooCommerce → Ajustes → Visibilidad del sitio*.
- **Transferencia.** Los datos de la cuenta bancaria los rellena el cliente en *Pagos → Transferencia bancaria*.
- **Productos.** No crea productos de ejemplo.
- **Textos legales.** Los borradores de la política incluyen huecos `[Tienda: …]`, y faltan las condiciones de venta: las redacta la asesoría del cliente.
- **Pruebas.** `tests/order.sh <url> <id-producto>` hace un pedido real por la Store API y comprueba IVA, envío y pasarela. Crea pedidos: nunca contra producción.
