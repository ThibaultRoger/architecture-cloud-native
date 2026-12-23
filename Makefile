# Raccourcis pour MicroK8s. Le README explique ce que fait chaque commande.
KUBECTL ?= microk8s kubectl
# La version se lit dans le manifest, pour n'avoir qu'une seule vérité.
VERSION := $(shell sed -n 's/^ *image: produits://p' k8s/30-app-deployment.yaml)
IMAGE := produits:$(VERSION)

export KUBECTL IMAGE

.PHONY: help up image import namespace secrets mysql migrate app version status logs clean

help: ## Affiche cette aide
	@grep -hE '^[a-z]+:.*##' $(MAKEFILE_LIST) | awk -F ':.*## ' '{printf "  make %-11s %s\n", $$1, $$2}'

up: image import namespace secrets mysql migrate app ## Construit et déploie tout, dans l'ordre

image: ## Construit l'image Docker
	docker build -t $(IMAGE) app

import: ## Copie l'image dans MicroK8s
	docker save $(IMAGE) | microk8s ctr image import -

namespace: ## Crée le namespace
	$(KUBECTL) apply -f k8s/00-namespace.yaml

secrets: ## Crée les mots de passe (une seule fois)
	./scripts/creer-secrets.sh

mysql: ## Déploie MySQL et attend qu'il soit prêt
	$(KUBECTL) apply -f k8s/10-configmap.yaml -f k8s/20-mysql.yaml
	$(KUBECTL) -n produits rollout status statefulset/mysql --timeout=6m

migrate: ## Met à jour le schéma de la base
	$(KUBECTL) -n produits delete job produits-migration --ignore-not-found
	$(KUBECTL) apply -f k8s/migration/job.yaml
	$(KUBECTL) -n produits wait --for=condition=complete job/produits-migration --timeout=5m

app: ## Déploie l'appli et attend la fin de la mise à jour
	$(KUBECTL) apply -f k8s/
	$(KUBECTL) -n produits rollout status deployment/produits --timeout=3m

version: ## Change la version dans les manifests : make version V=0.2.0
	@test -n "$(V)" || { echo "Indique la version : make version V=0.2.0"; exit 1; }
	sed -i -e 's/produits:$(VERSION)$$/produits:$(V)/' -e 's/value: "$(VERSION)"/value: "$(V)"/' k8s/30-app-deployment.yaml k8s/migration/job.yaml

status: ## Montre l'état du projet
	$(KUBECTL) -n produits get pods,services,ingress,jobs,pvc

logs: ## Suit les logs des deux pods de l'appli
	$(KUBECTL) -n produits logs -l app=produits -f --prefix --tail=20

clean: ## Supprime tout, données MySQL comprises
	$(KUBECTL) delete namespace produits
