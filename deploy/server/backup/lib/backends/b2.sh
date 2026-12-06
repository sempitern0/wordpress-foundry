# shellcheck shell=bash
# shellcheck disable=SC2034 # variables que lee foundry-backup tras cargar el adaptador
# Backblaze B2 con su API nativa. Backblaze recomienda ahora su API S3:
# si puedes, usa BACKUP_BACKEND=s3 con el endpoint de B2.
#   B2_BUCKET=mis-copias
#   B2_PREFIX=cliente                    (por defecto, el nombre del sitio)
#   B2_ACCOUNT_ID=…                      (keyID de la application key)
#   B2_ACCOUNT_KEY=…
backend_configure() {
  require B2_BUCKET B2_ACCOUNT_ID B2_ACCOUNT_KEY
  RESTIC_REPOSITORY="b2:${B2_BUCKET}:${B2_PREFIX:-${SITE}}"
  export B2_ACCOUNT_ID B2_ACCOUNT_KEY
}
