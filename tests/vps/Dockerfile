# VPS falso para tests/vps/run.sh: Debian 13 con los paquetes de deploy/README.md.
# Solo paquetes: el provisionado (usuarios, BD, nginx, php-fpm, copias) lo hace
# entrypoint.sh al arrancar, con las plantillas del repo montado en /repo.
FROM debian:trixie-slim

RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
      nginx mariadb-server rsync curl ca-certificates openssl openssh-server restic \
      php8.4-fpm php8.4-cli php8.4-mysql php8.4-curl php8.4-xml php8.4-mbstring \
      php8.4-zip php8.4-gd php8.4-intl \
    && rm -rf /var/lib/apt/lists/* \
    && curl -fsSL -o /usr/local/bin/wp https://raw.githubusercontent.com/wp-cli/builds/gh-pages/phar/wp-cli.phar \
    && chmod +x /usr/local/bin/wp

COPY entrypoint.sh hook.php /opt/fake-vps/
ENTRYPOINT ["/opt/fake-vps/entrypoint.sh"]
