# shellcheck shell=bash
# shellcheck disable=SC2034 # variables que lee foundry-backup tras cargar el adaptador
# Repositorio por SFTP (Hetzner Storage Box, otro servidor…).
#   SFTP_HOST=u123456.your-storagebox.de
#   SFTP_USER=u123456
#   SFTP_PATH=/home/restic/cliente      (en Storage Box: ruta relativa, p. ej. restic/cliente)
#   SFTP_PORT=22                         (Storage Box: 23)
#   SFTP_KEY=/etc/foundry-backup/id_ed25519
#   SFTP_KNOWN_HOSTS=/etc/foundry-backup/known_hosts
backend_configure() {
  require SFTP_HOST SFTP_USER SFTP_PATH
  local ssh_cmd="ssh -p ${SFTP_PORT:-22} -o BatchMode=yes"
  [[ -z "${SFTP_KEY:-}" ]] || ssh_cmd+=" -i ${SFTP_KEY} -o IdentitiesOnly=yes"
  [[ -z "${SFTP_KNOWN_HOSTS:-}" ]] || ssh_cmd+=" -o UserKnownHostsFile=${SFTP_KNOWN_HOSTS}"
  RESTIC_REPOSITORY="sftp:${SFTP_USER}@${SFTP_HOST}:${SFTP_PATH}"
  RESTIC_OPTS+=(-o "sftp.command=${ssh_cmd} ${SFTP_USER}@${SFTP_HOST} -s sftp")
}
