# shellcheck shell=bash
# POST JSON genérico (Slack/Discord vía puente, n8n, tu propio endpoint…):
#   {"site":"…","host":"…","event":"start|success|fail","message":"…"}
#   WEBHOOK_URL=https://…
#   WEBHOOK_EVENTS="fail"              (eventos a enviar; por defecto solo fail)
_json_escape() {
  local s="$1"
  s="${s//\\/\\\\}" s="${s//\"/\\\"}"
  s="${s//$'\n'/\\n}" s="${s//$'\r'/}" s="${s//$'\t'/\\t}"
  printf '%s' "${s}"
}

notifier_configure() { require WEBHOOK_URL; }

notify() {
  [[ " ${WEBHOOK_EVENTS:-fail} " == *" $1 "* ]] || return 0
  local body
  body="$(printf '{"site":"%s","host":"%s","event":"%s","message":"%s"}' \
    "$(_json_escape "${SITE}")" "$(_json_escape "$(hostname -f 2>/dev/null || hostname)")" \
    "$1" "$(_json_escape "$2")")"
  curl -fsS -m 10 --retry 3 -o /dev/null -H 'Content-Type: application/json' \
    --data-raw "${body}" "${WEBHOOK_URL}" ||
    log "Aviso: no se pudo notificar al webhook ($1)"
}
