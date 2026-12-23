# Produits, étape 1 : une appli et sa base dans Kubernetes

> **Archive de l'étape 1.** Le code correspondant est sur la branche `etape-1` : `git switch etape-1` pour le retrouver, `git switch -` pour revenir. L'étape en cours est dans [README.md](README.md).

Une petite appli Symfony (connexion, ajout et liste de produits) et sa base MySQL, déployées sur MicroK8s avec des manifests écrits à la main. Chaque manifest est commenté : lis-les dans l'ordre de leur numéro, c'est le cœur de cette étape.

```
app/                     L'appli Symfony et son Dockerfile
k8s/00-namespace.yaml    L'espace réservé au projet
k8s/10-configmap.yaml    La configuration non secrète
k8s/20-mysql.yaml        La base : Service et StatefulSet, avec son disque
k8s/30-app-deployment.yaml   L'appli : deux pods, sondes, limites, sécurité
k8s/31-app-service.yaml      L'adresse stable devant les deux pods
k8s/32-app-ingress.yaml      L'entrée depuis le navigateur
k8s/migration/job.yaml   La mise à jour du schéma de la base
scripts/creer-secrets.sh Les mots de passe, jamais versionnés
Makefile                 Les raccourcis
```

## Préparer le PC (une seule fois)

Il faut Docker, `make` et MicroK8s.

```bash
sudo snap install microk8s --classic
sudo usermod -aG microk8s $USER && newgrp microk8s
microk8s status --wait-ready
microk8s enable dns hostpath-storage ingress
echo "127.0.0.1 produits.test" | sudo tee -a /etc/hosts
echo "alias kubectl='microk8s kubectl'" >> ~/.bashrc && source ~/.bashrc
```

- `dns` permet aux pods de se trouver par leur nom : l'appli joint sa base à l'adresse `mysql`.
- `hostpath-storage` crée les disques demandés par les pods, dans un dossier de ton PC.
- `ingress` installe la porte d'entrée HTTP du cluster, sur le port 80. Si Apache occupe déjà ce port, libère-le avec `sudo systemctl disable --now apache2`.

## Déployer

La première fois, lance les commandes une à une pour voir ce que chacune crée. Ensuite, `make up` enchaîne le tout.

| Commande | Ce qui se passe |
|---|---|
| `make image` | Docker construit l'image `produits:0.1.0`. |
| `make import` | L'image est copiée dans MicroK8s, qui ne voit pas les images de Docker. |
| `make namespace` | Le namespace `produits` est créé. |
| `make secrets` | Les mots de passe sont générés. Tu choisis celui des comptes de démonstration. |
| `make mysql` | MySQL démarre et crée sa base. |
| `make migrate` | Un Job crée les tables, puis s'arrête. |
| `make app` | Les deux pods de l'appli démarrent, avec leur Service et leur Ingress. |

Ouvre <http://produits.test> et connecte-toi avec `alice` ou `bob`. `make status` montre tout ce qui tourne.

## Exercices

Garde `kubectl -n produits get pods -w` ouvert dans un second terminal pour voir les pods bouger en direct.

**1. Plusieurs pods, une seule session.** Passe à trois pods avec `kubectl -n produits scale deployment/produits --replicas=3`, recharge la liste plusieurs fois et regarde le bas de page : le nom du pod change, mais tu restes connecté. Avec deux pods, le nom peut ne jamais changer : Traefik les sert à tour de rôle, et chaque chargement fait deux requêtes (la page et `style.css`). `make app` te ramène à deux pods. Les sessions sont dans MySQL. Avec des sessions sur le disque de chaque conteneur, tu serais déconnecté au hasard.

**2. Tuer un pod.**

```bash
kubectl -n produits delete pod <nom-d-un-pod-produits>
```

Un remplaçant arrive tout de suite et le site continue de répondre. Tu n'as pas demandé de redémarrage : tu as déclaré `replicas: 2`, et Kubernetes ramène la réalité à ce que tu as déclaré.

**3. Couper la base.**

```bash
kubectl -n produits scale statefulset/mysql --replicas=0
```

Les pods de l'appli passent à `0/1`, sans redémarrer, et le site renvoie une erreur 503 : la sonde *readiness* échoue, la sonde *liveness* non. Remets `--replicas=1` : tout revient, et tes produits sont toujours là grâce au volume.

**4. Déployer une version cassée.**

```bash
kubectl -n produits set image deployment/produits php=produits:9.9.9
kubectl -n produits get pods
kubectl -n produits rollout undo deployment/produits
```

Le nouveau pod reste bloqué (`ErrImageNeverPull`), mais les deux anciens servent toujours le site. C'est l'effet de `maxUnavailable: 0`. La dernière commande revient en arrière ; son avertissement est normal, car tu as modifié le cluster sans passer par les fichiers. L'étape 2 (GitOps) règle justement ce problème.

**5. Livrer une nouvelle version.** Modifie un texte dans `app/templates/`, puis :

```bash
make version V=0.2.0
make image import migrate app
```

Recharge la page pendant la mise à jour : le numéro de version change en bas de page, sans coupure.

## Quand ça coince

Trois commandes répondent à presque tout :

```bash
kubectl -n produits get pods                # Quel pod a un problème ?
kubectl -n produits describe pod <nom>      # Pourquoi ? Lis « Events », à la fin.
kubectl -n produits logs <nom>              # Que dit l'appli ?
```

| Symptôme | Cause probable |
|---|---|
| `ErrImageNeverPull` | L'image n'est pas dans MicroK8s : `make import`. |
| `CreateContainerConfigError` | Un Secret ou le ConfigMap manque : `make secrets`, puis `make mysql`. |
| `mysql-0` reste `Pending` | L'addon `hostpath-storage` n'est pas activé. |
| `produits.test` ne répond pas | Cherche un programme qui occupe déjà le port 80 avec `ss -ltn 'sport = :80'` : c'est souvent Apache. Kubernetes ne le signale pas, car il ne voit que les ports pris par d'autres pods. Vérifie aussi `kubectl -n ingress get pods`. Sinon, remplace `127.0.0.1` par l'adresse IP du PC dans `/etc/hosts`. |
| `Access denied` ou `Host is not allowed` dans la migration | MySQL a été interrompu pendant son tout premier démarrage, ou le Secret a changé depuis. Repars de zéro : `make clean`, puis `make up`. |

`make clean` supprime tout le projet, **y compris les données de MySQL**.

## Ce qui manque volontairement

- **HTTPS** : le site est en HTTP, uniquement sur ton PC. Il arrivera avec Keycloak, à l'étape 3.
- **De vrais comptes** : `alice` et `bob` partagent un mot de passe et disparaissent aussi à l'étape 3.
- **Des tests automatisés et un registre d'images** : étape 2, avec GitHub Actions, GHCR et ArgoCD.
- **Des sauvegardes** : étape 4. D'ici là, n'y mets rien d'important.

Un Secret Kubernetes est encodé, pas chiffré : quiconque a accès au namespace peut le lire. C'est pourquoi ils ne vont jamais dans Git.
