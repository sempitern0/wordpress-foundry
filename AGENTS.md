# WordPress Foundry

Plantilla Bedrock para múltiples clientes. Mantén los valores particulares fuera de la lógica común. Usa DDEV y Composer para WordPress, plugins y temas. Conserva `DISALLOW_FILE_MODS`.

## Dónde empezar

- Creación independiente · `bin/new-site` exporta HEAD. Prueba en una copia temporal con la revisión actual y ejecuta `python3 tests/new-site.py`. Mantén la interfaz compatible entre ambas plantillas y con el manifiesto de Wivero.

- Configuración por entorno · `config/application.php` y `config/environments`. Para el flujo local consulta la sección pertinente de `docs/desarrollo.md`.
- Alta de sitios · Sigue `bin/foundry`, `bin/lib/foundry.sh` y `base/provision.sh` hasta `base/provision.php`. Comprueba que repetir la provisión respete el contenido existente.
- Módulos · Consulta `modules/README.md` y compara `modules/shop` con `modules/elementor`. Activarlos modifica el repositorio. Al cambiar módulos o validación sincroniza `contract.json`, sube la versión si rompes compatibilidad y señala la copia afectada en Wivero.
- Comportamiento permanente · Busca en `web/app/mu-plugins/foundry-*.php`. Para despliegues consulta `deploy/README.md` y los scripts de `bin/lib`.

- Vistas previas · `bin/preview` pide a root, con sudo, `deploy/server/preview.sh`. Es opcional: producción no depende de ello. Valida todo dato que llegue de fuera y prueba el caso que debe fallar.

## Verificación

Ejecuta `make test-shell` para scripts y contrato sin red. Para PHP usa `make lint` y `make test` con DDEV. `make check` reúne los tres. Comprueba el sitio local con `make smoke` si cambian módulos o hardening. Para despliegues usa `make test-vps` con Docker. Evita importar bases, activar módulos o publicar como parte de una revisión.

## Contexto mínimo

Desde la raíz, revisa `git status -sb` y `git diff --stat`. Conserva cambios ajenos. Sustituye TÉRMINO por un símbolo o texto concreto y localiza archivos con:

```sh
git grep -IlF -e 'TÉRMINO' -- bin base modules tests web/app/mu-plugins
```

Usa `git grep -nF -e 'TÉRMINO' -- ruta` en los candidatos y lee solo el bloque relevante y su prueba. Para archivos nuevos consulta también el estado de Git. Evita volcar secretos, dependencias, binarios o registros completos. Revisa `git diff --check` y resume en español los cambios, las pruebas ejecutadas y lo pendiente.

## Seguridad

- Nunca muestres secretos, datos personales ni volcados en respuestas, registros, pruebas o commits. Usa datos ficticios. Mantén las credenciales privadas en el servidor y separa desarrollo y producción.
- Revisa las rutas con `git diff --cached --name-only`. Solo se admiten los archivos y variables de entorno autorizados en `.github/check-env.py`. Usa valores de ejemplo o claves expresamente publicables.
- Antes de publicar, ejecuta `python3 .github/check-env.py` y revisa los cambios con Gitleaks en modo `--redact=100`. No desactives controles ni amplíes excepciones para resolver alertas.
- Si detectas un secreto real, detén la publicación, comunica solo la ubicación y solicita su revocación y rotación. No reescribas el historial sin autorización.
