# VPS falso para tests/vps/run.sh: Debian 13 con los paquetes de deploy/README.md.
# Solo paquetes: el provisionado lo hace tests/vps/entrypoint.sh al arrancar,
# desde /repo (un git archive de HEAD que monta run.sh).
FROM debian:trixie-slim

RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
      nginx mariadb-server rsync curl ca-certificates openssl openssh-server restic \
      php8.4-fpm php8.4-cli php8.4-mysql php8.4-curl php8.4-xml php8.4-mbstring \
      php8.4-zip php8.4-gd php8.4-intl \
    && rm -rf /var/lib/apt/lists/* \
    && curl -fsSL -o /usr/local/bin/wp https://raw.githubusercontent.com/wp-cli/builds/gh-pages/phar/wp-cli.phar \
    && chmod +x /usr/local/bin/wp

ENTRYPOINT ["/repo/tests/vps/entrypoint.sh"]
