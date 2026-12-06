# shellcheck shell=bash
# shellcheck disable=SC2034 # variables que lee foundry-backup tras cargar el adaptador
# Repositorio en un rest-server de restic (admite modo append-only).
#   REST_URL=https://backup.example.com:8000/cliente
#   REST_USER=cliente
#   REST_PASSWORD=…
backend_configure() {
  require REST_URL
  RESTIC_REPOSITORY="rest:${REST_URL}"
  if [[ -n "${REST_USER:-}" ]]; then
    require REST_PASSWORD
    export RESTIC_REST_USERNAME="${REST_USER}" RESTIC_REST_PASSWORD="${REST_PASSWORD}"
  fi
}
