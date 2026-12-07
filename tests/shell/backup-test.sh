#!/usr/bin/env bash
#
# Pruebas de foundry-backup con restic, mariadb y curl simulados (sin red ni BD).
#   tests/shell/backup-test.sh
#
# Cubren los caminos de error: avisos ante cualquier fallo, BD y ficheros
# independientes, validación de lo que llega de shared/.env y limpieza.

set -uo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
BACKUP="${ROOT}/deploy/server/backup/foundry-backup"
WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT

failures=0
pass() { printf '  \033[32m✓\033[0m %s\n' "$1"; }
fail() {
  printf '  \033[31m✗\033[0m %s\n' "$1"
  failures=$((failures + 1))
}
# expect <descripción> <comando de test…>
expect() {
  local desc="$1"
  shift
  if "$@"; then pass "${desc}"; else fail "${desc}"; fi
}
called() { grep -q -- "$1" "${CALLS}"; }
not_called() { ! called "$1"; }

# --- Stubs ------------------------------------------------------------------
mkdir -p "${WORK}/bin" "${WORK}/etc" "${WORK}/site/shared/uploads" "${WORK}/tmp"
cat >"${WORK}/bin/restic" <<'EOF'
#!/usr/bin/env bash
echo "restic $*" >>"${CALLS}"
case "$1" in
  backup)
    if [[ "$*" == *--stdin-from-command* ]]; then [[ -z "${STUB_FAIL_DB:-}" ]] || exit 1
    else [[ -z "${STUB_FAIL_FILES:-}" ]] || exit 1; fi ;;
  check) [[ -z "${STUB_FAIL_CHECK:-}" ]] || exit 1 ;;
  restore)
    tgt="${*: -1}"
    if [[ "$*" == *",db"* && "${STUB_DUMP:-ok}" != missing ]]; then
      mkdir -p "${tgt}"; echo "-- ${STUB_DUMP:-ok}" >"${tgt}/wordpress.sql"
    fi
    if [[ "$*" == *",files"* ]]; then
      mkdir -p "${tgt}${STUB_SITE}/shared/uploads"; echo x >"${tgt}${STUB_SITE}/shared/.env"
    fi ;;
esac
exit 0
EOF
cat >"${WORK}/bin/mariadb" <<'EOF'
#!/usr/bin/env bash
echo "mariadb $*" >>"${CALLS}"
if [[ "$*" != *" -e "* && "$*" != "-e "* ]]; then
  grep -q corrupt && { echo "ERROR 1064 (42000): syntax error" >&2; exit 1; }
  exit 0
fi
[[ "$*" == *"COUNT(*)"* ]] && echo 13
[[ "$*" == *siteurl* ]] && echo "https://example.com/wp"
exit 0
EOF
cat >"${WORK}/bin/curl" <<'EOF'
#!/usr/bin/env bash
echo "curl $*" >>"${CALLS}"
EOF
chmod +x "${WORK}/bin/"*

export PATH="${WORK}/bin:${PATH}" TMPDIR="${WORK}/tmp" CALLS="${WORK}/calls"
export FOUNDRY_BACKUP_CONFIG_DIR="${WORK}/etc" RESTIC_CACHE_DIR="${WORK}/cache" STUB_SITE="${WORK}/site"

write_env() { # contenido de shared/.env
  printf '%s\n' "DB_NAME='wordpress'" "DB_USER='wp'" "DB_PASSWORD='p\"w'" "$@" >"${WORK}/site/shared/.env"
}
write_conf() { # configuración del sitio
  printf '%s\n' "SITE_PATH=${WORK}/site" "RESTIC_PASSWORD=x" "BACKUP_BACKEND=local" \
    "LOCAL_PATH=${WORK}/repo" "NOTIFY_DRIVER=webhook" "WEBHOOK_URL=http://hook.test" \
    'WEBHOOK_EVENTS="start success fail"' >"${WORK}/etc/demo.env"
}
# run_case <subcomando> [VAR=valor…]: ejecuta con stubs; deja OUT y RC
run_case() {
  local cmd="$1"
  shift
  : >"${CALLS}"
  OUT="$(env "$@" "${BACKUP}" "${cmd}" demo 2>&1)"
  RC=$?
}
event() { grep -q "^curl .*\"event\":\"$1\"" "${CALLS}"; }

write_env
write_conf

echo "run"
run_case run
expect "termina bien" test "${RC}" -eq 0
expect "copia BD, ficheros y aplica retención" bash -c "grep -q stdin-from-command '${CALLS}' && grep -q 'backup --tag site:demo --tag files' '${CALLS}' && grep -q '^restic forget' '${CALLS}'"
expect "avisa de inicio y de éxito" bash -c "$(declare -f event); CALLS='${CALLS}'; event start && event success"
expect "no deja ficheros temporales" test -z "$(ls -A "${WORK}/tmp")"

echo "run con la BD caída"
run_case run STUB_FAIL_DB=1
expect "termina con error" test "${RC}" -ne 0
expect "copia los ficheros igualmente" called 'backup --tag site:demo --tag files'
expect "no aplica la retención" not_called '^restic forget'
expect "avisa del fallo indicando la parte" bash -c "grep -q '\"event\":\"fail\".*base de datos' '${CALLS}'"
expect "no avisa de éxito" bash -c "! grep -q '\"event\":\"success\"' '${CALLS}'"
expect "no deja ficheros temporales" test -z "$(ls -A "${WORK}/tmp")"

echo "check"
run_case check STUB_FAIL_CHECK=1
expect "un check fallido termina con error" test "${RC}" -ne 0
expect "avisa solo del fallo (sin inicio ni éxito)" bash -c "$(declare -f event); CALLS='${CALLS}'; event fail && ! event start && ! event success"

echo "restore-test"
run_case restore-test
expect "con una copia válida pasa sin avisos" bash -c "test ${RC} -eq 0 && ! grep -q '^curl' '${CALLS}'"
run_case restore-test STUB_DUMP=corrupt
expect "con un volcado corrupto falla y avisa" bash -c "test ${RC} -ne 0 && grep -q '\"event\":\"fail\"' '${CALLS}'"
expect "y borra la BD temporal" called 'DROP DATABASE IF EXISTS'
run_case restore-test STUB_DUMP=missing
expect "sin volcado falla y avisa" bash -c "test ${RC} -ne 0 && grep -q '\"event\":\"fail\".*no contiene wordpress.sql' '${CALLS}'"
expect "no deja ficheros temporales" test -z "$(ls -A "${WORK}/tmp")"

echo "validación de shared/.env"
write_env "DB_PREFIX='wp_options\` WHERE 1; DROP DATABASE otro; -- '"
run_case restore-test
expect "rechaza un DB_PREFIX con SQL" bash -c "test ${RC} -ne 0 && grep -q 'Valor no permitido en DB_PREFIX' <<<\"\$1\"" _ "${OUT}"
expect "antes de ejecutar nada" bash -c "! grep -qE '^(restic|mariadb)' '${CALLS}'"
write_env "DB_HOST='localhost;rm -rf /'"
run_case run
expect "rechaza un DB_HOST no válido" bash -c "test ${RC} -ne 0 && grep -q 'Valor no permitido en DB_HOST' <<<\"\$1\"" _ "${OUT}"
write_env "DB_HOST='db.internal:3307'" "DB_PREFIX='wp2_'"
run_case run
expect "acepta host:puerto y prefijos válidos" test "${RC}" -eq 0

echo "configuración del notificador"
write_env
write_conf
sed -i '/^WEBHOOK_URL=/d' "${WORK}/etc/demo.env"
run_case run
expect "sin WEBHOOK_URL falla al cargar, antes de copiar" bash -c "test ${RC} -ne 0 && grep -q 'Falta WEBHOOK_URL' <<<\"\$1\" && ! grep -q '^restic' '${CALLS}'" _ "${OUT}"

echo
if ((failures > 0)); then
  echo "${failures} prueba(s) fallida(s)"
  exit 1
fi
echo "Todas las pruebas pasan"
