# shellcheck shell=bash
# Health check de despliegue: ¿la web está caída?, no ¿está configurada como en CI?
#
# Requiere que common.sh esté cargado (remote, DEPLOY_PATH, SITE_URL).
#
# health_check <sha-esperado>
#   - current/REVISION en el servidor contiene <sha-esperado>.
#   - La portada y /wp/wp-login.php, siguiendo redirecciones, responden sin
#     timeout y sin error de servidor. Cuentan como caída 000 (sin respuesta),
#     500, 502 y 504. Un 503 (modo mantenimiento), un 404 (login oculto) o un
#     403 no revierten el despliegue.
#
# El smoke test completo del hardening (.github/scripts/smoke.sh) es solo del CI.

health_check() {
  local expected="$1" failures=0

  local revision
  # shellcheck disable=SC2016 # se expande en el servidor
  revision="$(remote 'cat "$1/current/REVISION" 2>/dev/null || true' "${DEPLOY_PATH}")"
  if [[ "${revision}" == "${expected}" ]]; then
    printf '  \033[32m✓\033[0m current/REVISION = %s\n' "${expected:0:7}"
  else
    printf '  \033[31m✗\033[0m current/REVISION = %s (esperado %s)\n' "${revision:-vacío}" "${expected:0:7}"
    failures=$((failures + 1))
  fi

  # El parámetro se salta la caché de nginx: hay que probar el PHP nuevo, no una
  # página guardada antes del cambio.
  local path code
  for path in / /wp/wp-login.php; do
    code="$(curl -sk -4 -L --max-redirs 5 --max-time 30 -o /dev/null -w '%{http_code}' "${SITE_URL}${path}?foundry_health=${expected:0:7}" || true)"
    case "${code}" in
      000 | 500 | 502 | 504)
        printf '  \033[31m✗\033[0m %s -> %s\n' "${path}" "${code}"
        failures=$((failures + 1))
        ;;
      *)
        printf '  \033[32m✓\033[0m %s -> %s\n' "${path}" "${code}"
        ;;
    esac
  done

  ((failures == 0))
}
