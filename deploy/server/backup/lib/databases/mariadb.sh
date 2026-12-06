# shellcheck shell=bash
# shellcheck disable=SC2034 # variables que lee foundry-backup tras cargar el adaptador
# MariaDB (por defecto en Debian).
DB_DUMP_BIN="mariadb-dump"
DB_CLIENT_BIN="mariadb"
DB_DUMP_EXTRA=()
# shellcheck source=/dev/null
source "${LIB}/common/mysql-family.sh"
