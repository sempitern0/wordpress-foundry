# shellcheck shell=bash
# shellcheck disable=SC2034 # variables que lee foundry-backup tras cargar el adaptador
# Cualquier almacenamiento compatible con S3: Backblaze B2 (API S3), Wasabi,
# Cloudflare R2, Scaleway, AWS S3, MinIO…
#   S3_ENDPOINT=s3.eu-central-003.backblazeb2.com   (o https://… / http://… para MinIO)
#   S3_BUCKET=mis-copias
#   S3_PREFIX=cliente                    (por defecto, el nombre del sitio)
#   S3_ACCESS_KEY_ID=…
#   S3_SECRET_ACCESS_KEY=…
#   S3_REGION=eu-central-003             (opcional)
#   S3_BUCKET_LOOKUP=auto                (auto | dns | path; MinIO suele necesitar path)
backend_configure() {
  require S3_ENDPOINT S3_BUCKET S3_ACCESS_KEY_ID S3_SECRET_ACCESS_KEY
  RESTIC_REPOSITORY="s3:${S3_ENDPOINT%/}/${S3_BUCKET}/${S3_PREFIX:-${SITE}}"
  export AWS_ACCESS_KEY_ID="${S3_ACCESS_KEY_ID}" AWS_SECRET_ACCESS_KEY="${S3_SECRET_ACCESS_KEY}"
  [[ -z "${S3_REGION:-}" ]] || export AWS_DEFAULT_REGION="${S3_REGION}"
  [[ "${S3_BUCKET_LOOKUP:-auto}" == "auto" ]] || RESTIC_OPTS+=(-o "s3.bucket-lookup=${S3_BUCKET_LOOKUP}")
}
