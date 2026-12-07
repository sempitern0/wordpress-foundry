# shellcheck shell=bash
# healthchecks.io (o una instancia propia). Avisa si la copia falla y, desde el
# propio servicio, si deja de llegar (configura el periodo y el margen allí).
#   HEALTHCHECK_URL=https://hc-ping.com/<uuid>
notifier_configure() { require HEALTHCHECK_URL; }

notify() {
  local url="${HEALTHCHECK_URL%/}"
  case "$1" in
    start) url+="/start" ;;
    fail) url+="/fail" ;;
  esac
  curl -fsS -m 10 --retry 3 -o /dev/null --data-raw "$2" "${url}" ||
    log "Aviso: no se pudo notificar a healthchecks ($1)"
}
