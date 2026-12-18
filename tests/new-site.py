#!/usr/bin/env python3
"""Ejecutar desde la raíz de la plantilla, sin red ni credenciales."""
import json
import subprocess
import tempfile
from pathlib import Path


def run(*args, ok=True, text=None):
    result = subprocess.run(["bin/new-site", dest, *args], input=text, capture_output=True, text=True)
    assert (result.returncode == 0) == ok, (args, result.stderr)
    if ok:
        return json.loads(result.stdout)


stack = json.loads(Path("contract.json").read_text())["stack"]
# Las copias de cliente conservan CI, pero no son plantillas de partida.
config = Path("foundry.conf").read_text()
if not config.startswith("# Foundry template\n") or not any(
        line in config.splitlines() for line in ('SITE_NAME=""', "SITE_NAME='mi-sitio'")):
    raise SystemExit(0)

with tempfile.TemporaryDirectory() as work:
    dest = Path(work) / "cafe-sur"
    title = "Café d'Ana $(echo hola)"
    assert not run("--title", title, "--dry-run")["created"]
    assert not dest.exists()
    for setting in ["DOMAIN=a..es", "TIMEZONE=Zona/Inexistente", "PATH=/tmp",
                    "BRAND_COLOR=red", "MODULES=desconocido"]:
        run("--set", setting, ok=False)
    manifest = f"CONTRACT='1'\nSTACK='{stack}'\nSITE_NAME='cafe-sur'\nSITE_TITLE='Café'\n"
    for bad in [manifest + "DOMAIN='a.es'\nDOMAIN='b.es'", manifest + "HOME='/tmp'",
                manifest.replace("'1'", "'4'"), manifest.replace(stack, "otro"),
                manifest + "MULTILINGUAL_LOCALES='francés'"]:
        run("--manifest", "-", text=bad, ok=False)
        assert not dest.exists()
    assert run("--title", title)["created"]
    assert (dest / ".git").is_dir()
    if stack == "wordpress":
        assert "name: cafe-sur" in (dest / ".ddev/config.yaml").read_text().splitlines()
    assert not any((dest / p).exists() for p in (".env", "vendor", "node_modules", "dist"))
    assert subprocess.check_output(["bash", "-ec",
        'source bin/lib/foundry.sh; load_foundry; printf %s "$SITE_TITLE"'],
        cwd=dest, text=True) == title
    run(ok=False)
    dest = Path(work) / "importado"
    manifest += ("MODULES='shop multilingual'\nMULTILINGUAL_LOCALES='fr_FR de_DE'\n" if stack == "wordpress" else
                 "FORM_ENDPOINT='https://forms.example.org/contact'\n")
    assert run("--manifest", "-", text=manifest)["name"] == "cafe-sur"
    assert "SITE_TITLE='Café'" in (dest / "foundry.conf").read_text()
    if stack == "wordpress":
        assert "MULTILINGUAL_LOCALES='fr_FR de_DE'" in (dest / "foundry.conf").read_text()
print(f"{stack}: alta independiente e importación correctas")
