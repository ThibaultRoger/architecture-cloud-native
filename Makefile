# Raccourcis de l'étape 2. Le README explique ce que fait chaque commande.
# On ne déploie plus d'ici : c'est « git push » qui livre, et ArgoCD qui applique.
KUBECTL ?= microk8s kubectl
IMAGE := produits:locale
TEST := docker compose -f compose.test.yaml
# Doit suivre la version de Kubernetes du cluster.
KUBECONFORM := ghcr.io/yannh/kubeconform:v0.8.0 -strict -summary -kubernetes-version 1.35.0

export KUBECTL IMAGE

# Dans « a | b », une erreur de a doit aussi arrêter make.
SHELL := bash
.SHELLFLAGS := -o pipefail -c

.PHONY: help test image manifests verifier namespace secrets argocd sync status logs argocd-ui clean

help: ## Affiche cette aide
	@grep -hE '^[a-z-]+:.*##' $(MAKEFILE_LIST) | awk -F ':.*## ' '{printf "  make %-11s %s\n", $$1, $$2}'

test: ## Lance les tests, avec une vraie base MySQL
	$(TEST) run --build --rm tests; code=$$?; $(TEST) down --volumes; exit $$code

image: ## Construit l'image et vérifie qu'elle démarre
	docker build -t $(IMAGE) app
	./scripts/tester-image.sh $(IMAGE)

manifests: ## Affiche ce qu'ArgoCD va appliquer
	@$(KUBECTL) kustomize k8s

verifier: ## Vérifie les manifests
	$(KUBECTL) kustomize k8s | docker run --rm -i $(KUBECONFORM)

namespace: ## Crée le namespace (une seule fois)
	$(KUBECTL) apply -f k8s/00-namespace.yaml

secrets: image ## Crée les mots de passe (une seule fois)
	./scripts/creer-secrets.sh

argocd: ## Confie le projet à ArgoCD (une seule fois)
	$(KUBECTL) apply -f argocd/application.yaml

sync: ## Demande à ArgoCD de relire Git tout de suite
	$(KUBECTL) -n argocd annotate application produits argocd.argoproj.io/refresh=normal --overwrite

status: ## Montre l'état vu par ArgoCD, puis celui du projet
	$(KUBECTL) -n argocd get application produits
	$(KUBECTL) -n produits get pods,services,ingress,jobs,pvc

logs: ## Suit les logs des pods de l'appli
	$(KUBECTL) -n produits logs -l app=produits -f --prefix --tail=20

argocd-ui: ## Ouvre l'accès à l'interface d'ArgoCD, sur https://localhost:8443
	$(KUBECTL) -n argocd port-forward service/argocd-server 8443:443

# L'Application d'abord : sinon ArgoCD recrée aussitôt ce qu'on supprime.
# Puis le verrou qu'ArgoCD a pu laisser sur la migration, s'il a été interrompu :
# avec lui, le namespace resterait bloqué en « Terminating ».
clean: ## Supprime tout, données MySQL comprises
	$(KUBECTL) -n argocd delete application produits --ignore-not-found
	@$(KUBECTL) -n produits patch job produits-migration --type=merge -p '{"metadata":{"finalizers":null}}' 2>/dev/null || true
	$(KUBECTL) delete namespace produits
