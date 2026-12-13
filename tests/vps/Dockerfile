# VPS falso para tests/vps/run.sh: Debian 13 con los paquetes de deploy/README.md.
# Solo paquetes: el provisionado lo hace tests/vps/entrypoint.sh al arrancar,
# desde /repo (un git archive de HEAD que monta run.sh).
FROM debian:trixie-slim

RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
      nginx mariadb-server rsync curl ca-certificates openssl openssh-server sudo procps restic \
      php8.4-fpm php8.4-cli php8.4-mysql php8.4-curl php8.4-xml php8.4-mbstring \
      php8.4-zip php8.4-gd php8.4-intl \
    && rm -rf /var/lib/apt/lists/*

# WP-CLI con versión fijada, verificado contra el sha512 que publica su release.
# Para actualizar: cambia WP_CLI_VERSION.
ARG WP_CLI_VERSION=2.12.0
RUN cd /tmp \
    && base="https://github.com/wp-cli/wp-cli/releases/download/v${WP_CLI_VERSION}/wp-cli-${WP_CLI_VERSION}.phar" \
    && curl -fsSL -o wp-cli.phar "${base}" \
    && echo "$(curl -fsSL "${base}.sha512")  wp-cli.phar" | sha512sum -c - \
    && install -m 0755 wp-cli.phar /usr/local/bin/wp \
    && rm -f wp-cli.phar \
    && wp --allow-root --version

ENTRYPOINT ["/repo/tests/vps/entrypoint.sh"]
