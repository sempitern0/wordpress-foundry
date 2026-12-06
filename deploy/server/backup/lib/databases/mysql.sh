# shellcheck shell=bash
# shellcheck disable=SC2034 # variables que lee foundry-backup tras cargar el adaptador
# MySQL 8.x (Oracle). --no-tablespaces evita exigir el privilegio PROCESS.
DB_DUMP_BIN="mysqldump"
DB_CLIENT_BIN="mysql"
DB_DUMP_EXTRA=(--no-tablespaces)
# shellcheck source=/dev/null
source "${LIB}/common/mysql-family.sh"
