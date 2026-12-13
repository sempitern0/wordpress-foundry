# Atajos para trabajar con este proyecto. `make` (o `make help`) los lista.
# Todo pasa por DDEV y por los scripts del repo: esto solo evita recordarlos.

.DEFAULT_GOAL := help
SHELL := /bin/bash

# Parámetros: make wp c="plugin list" | make db-import f=dump.sql.gz | make deploy env=production
c ?=
f ?=
m ?=
env ?= production
u ?=
ref ?= main

##@ Contenedores

up: ## Arranca los contenedores del proyecto
	ddev start

down: ## Apaga los contenedores del proyecto (los datos se conservan)
	ddev stop

restart: ## Reinicia los contenedores (p. ej. tras cambiar .ddev/config.yaml)
	ddev restart

poweroff: ## Apaga DDEV entero: todos los proyectos y el router
	ddev poweroff

status: ## Estado, URLs y servicios del proyecto
	ddev describe

logs: ## Sigue los logs del servidor web (Ctrl+C para salir)
	ddev logs -f

shell: ## Abre una terminal dentro del contenedor web
	ddev ssh

##@ Proyecto

setup: ## Deja todo listo: .env, contenedores, Composer, WordPress y módulos (repetible)
	ddev setup

open: ## Abre la web en el navegador
	ddev launch

admin: ## Abre el panel de administración
	ddev launch /wp/wp-admin/

mail: ## Abre Mailpit: los correos que envía WordPress en local
	ddev mailpit

wp: ## WP-CLI: make wp c="plugin list"
	ddev wp $(c)

composer: ## Composer: make composer c="require wp-plugin/ejemplo"
	ddev composer $(c)

config: ## Muestra el manifiesto (foundry.conf) ya validado
	bin/foundry config

modules: ## Lista los módulos disponibles (* = activo)
	bin/foundry module list

module: ## Activa un módulo: make module m=shop
	@test -n "$(m)" || { echo "Uso: make module m=<módulo>  (ver: make modules)"; exit 1; }
	bin/foundry module enable $(m)

client-docs: ## Crea docs/cliente/: correo, guía del panel y lista de lanzamiento [u=https://…]
	bin/foundry client-docs $(u)

##@ Base de datos

db-export: ## Exporta la BD a db-AAAAMMDD-HHMMSS.sql.gz (o f=fichero.sql.gz)
	ddev export-db --file=$(or $(f),db-$(shell date +%Y%m%d-%H%M%S).sql.gz)

db-import: ## Importa una BD y SUSTITUYE la actual: make db-import f=dump.sql.gz
	@test -n "$(f)" || { echo "Uso: make db-import f=<fichero.sql[.gz]>"; exit 1; }
	ddev import-db --file=$(f)

snapshot: ## Instantánea rápida de la BD (para volver: ddev snapshot restore)
	ddev snapshot

##@ Calidad

lint: ## Revisa el estilo PHP (Pint)
	ddev composer lint

fix: ## Corrige el estilo PHP (Pint)
	ddev composer lint:fix

test: ## Tests PHP (Pest)
	ddev composer test

test-shell: ## Pruebas de los scripts (stubs, sin red)
	@for t in tests/shell/*.sh; do echo "== $$t"; $$t || exit 1; done

smoke: ## Smoke test del hardening (y de los módulos activos) contra la web local
	.github/scripts/smoke.sh "$$(ddev exec printenv DDEV_PRIMARY_URL | tr -d '\r')"

check: lint test test-shell ## Todo lo rápido: lint, tests PHP y pruebas de scripts

test-vps: ## Despliegue y copias de punta a punta contra un VPS falso (Docker, 5-10 min)
	tests/vps/run.sh

##@ Despliegue

deploy: ## Despliega: make deploy [env=production] [ref=main]
	bin/deploy $(env) $(ref)

push-content: ## Sube BD y uploads locales y SUSTITUYE los remotos [env=production]
	bin/push-content $(env)

rollback: ## Vuelve a la release anterior: make rollback [env=production]
	bin/rollback $(env)

releases: ## Lista las releases del servidor (* = current)
	bin/rollback $(env) --list

##@ Ayuda

help: ## Esta ayuda
	@awk 'BEGIN { FS = ":.*## " } \
		/^##@/ { printf "\n\033[1m%s\033[0m\n", substr($$0, 5) } \
		/^[a-z-]+:.*## / { printf "  \033[36mmake %-12s\033[0m %s\n", $$1, $$2 }' $(MAKEFILE_LIST)

.PHONY: up down restart poweroff status logs shell setup open admin mail wp composer config modules client-docs \
	module db-export db-import snapshot lint fix test test-shell smoke check test-vps deploy push-content rollback \
	releases help
