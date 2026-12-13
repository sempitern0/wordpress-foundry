"""Comprueba el índice sin imprimir valores de configuración."""
import hashlib
import re
import subprocess


def git(*args):
    return subprocess.check_output(["git", *args])


def fingerprint(entries):
    # Fija los ejemplos sensibles sin copiar sus valores al código.
    selected = sorted(line for line in entries if re.search(
        r"SECRET|TOKEN|PASSWORD|PASSWD|KEY|SALT|URL|DSN|AUTH", line.split("=")[0]
    ))
    return hashlib.sha256("\n".join(selected).encode()).hexdigest()


allowed = {
    ".env.example": (
        """DB_NAME DB_USER DB_PASSWORD DB_HOST
        WP_ENV WP_HOME WP_SITEURL AUTH_KEY
        SECURE_AUTH_KEY LOGGED_IN_KEY NONCE_KEY AUTH_SALT
        SECURE_AUTH_SALT LOGGED_IN_SALT NONCE_SALT""".split(),
        "114b272b77105aa87e51ccd56af0b64d98a49531c368db170d895a1918dc6555",
    ),
    "deploy/server/backup/site.env.example": (
        """SITE_PATH RESTIC_PASSWORD_FILE BACKUP_BACKEND S3_ENDPOINT
        S3_BUCKET S3_PREFIX S3_ACCESS_KEY_ID S3_SECRET_ACCESS_KEY
        DB_DRIVER DB_FROM_WP_ENV KEEP_DAILY KEEP_WEEKLY
        KEEP_MONTHLY CHECK_READ_DATA_SUBSET NOTIFY_DRIVER""".split(),
        "3db4b7d18ef2a5bfdec9c5b730d77d6873bb6372aad28baa986371a0d55f9c0b",
    ),
}

for path in git("ls-files", "-z").decode().split("\0"):
    if not re.search(r"(\.env|\.dev\.vars)(\.|$)", path.rsplit("/", 1)[-1], re.I):
        continue
    if path not in allowed:
        raise SystemExit("Archivo de entorno no autorizado en Git")
    names, expected = allowed[path]
    entries = [line.strip() for line in git("show", ":" + path).decode().splitlines()
               if line.strip() and not line.strip().startswith("#")]
    keys = [line.partition("=")[0] for line in entries]
    if (any("=" not in line for line in entries) or len(keys) != len(set(keys))
            or set(keys) - set(names) or fingerprint(entries) != expected):
        raise SystemExit("Revisa las variables y valores autorizados en " + path)
