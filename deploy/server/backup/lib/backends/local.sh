# shellcheck shell=bash
# shellcheck disable=SC2034 # variables que lee foundry-backup tras cargar el adaptador
# Repositorio en un directorio (otro disco, un montaje NFS…). No es una copia
# fuera del servidor: úsalo solo como segunda copia o para pruebas.
#   LOCAL_PATH=/var/backups/restic/cliente
backend_configure() {
  require LOCAL_PATH
  RESTIC_REPOSITORY="${LOCAL_PATH}"
}
