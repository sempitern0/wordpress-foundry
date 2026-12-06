# shellcheck shell=bash
# Implementación común a MariaDB y MySQL. Cada adaptador fija antes:
#   DB_DUMP_BIN, DB_CLIENT_BIN y, opcionalmente, DB_DUMP_EXTRA (array).
#
# Credenciales: DB_USER/DB_PASSWORD/DB_HOST (por defecto, las de WordPress).
# restore-test necesita además poder crear una BD temporal:
#   DB_ADMIN_USER / DB_ADMIN_PASSWORD   (vacío = root por socket local, lo
#                                        habitual en Debian con MariaDB)

# _cnf_value: escapa un valor para un fichero de opciones [client].
_cnf_value() { printf '"%s"' "$(sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' <<<"$1")"; }

# _write_client_cnf <fichero> <usuario> <contraseña>
_write_client_cnf() {
  local host="${DB_HOST%%:*}" port=""
  [[ "${DB_HOST}" != *:* ]] || port="${DB_HOST##*:}"
  {
    echo "[client]"
    echo "user=$(_cnf_value "$2")"
    [[ -z "$3" ]] || echo "password=$(_cnf_value "$3")"
    echo "host=$(_cnf_value "${host}")"
    [[ -z "${port}" ]] || echo "port=${port}"
    echo "default-character-set=utf8mb4"
  } >"$1"
}

db_write_cnf() { _write_client_cnf "$1" "${DB_USER}" "${DB_PASSWORD:-}"; }

# Imprime el comando de volcado, un argumento por línea.
db_dump_command() {
  printf '%s\n' "${DB_DUMP_BIN}" "--defaults-extra-file=$1" \
    --single-transaction --quick --routines --triggers --hex-blob \
    "${DB_DUMP_EXTRA[@]}" "${DB_NAME}"
}

# --- Operaciones de administración (solo restore-test) -----------------------
_db_admin() {
  if [[ -n "${DB_ADMIN_USER:-}" ]]; then
    local cnf
    cnf="$(mktemp)"
    chmod 600 "${cnf}"
    _write_client_cnf "${cnf}" "${DB_ADMIN_USER}" "${DB_ADMIN_PASSWORD:-}"
    local rc=0
    "${DB_CLIENT_BIN}" --defaults-extra-file="${cnf}" "$@" || rc=$?
    rm -f "${cnf}"
    return "${rc}"
  fi
  "${DB_CLIENT_BIN}" "$@"
}

db_admin_create() { _db_admin -e "CREATE DATABASE \`$1\` CHARACTER SET utf8mb4"; }
db_admin_drop() { _db_admin -e "DROP DATABASE IF EXISTS \`$1\`"; }
db_admin_import() { _db_admin "$1" <"$2"; }
db_admin_query() { _db_admin -N -B "$1" -e "$2"; }
