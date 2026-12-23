# Appli Produits : note de synthèse cloud native

23 déc. 2026 · @Thibault

> **Archive de l'étape 1.** Le code correspondant est sur la branche Git `etape-1`.

## L’essentiel

L’étape 1 sur 5 est terminée : une appli Symfony et sa base MySQL tournent sur MicroK8s, sur le PC de Thibault.

- **But** : apprendre l’architecture cloud native et Kubernetes, en commençant avec MicroK8s sur un PC Ubuntu.
- **Appli** : des utilisateurs se connectent, saisissent des produits dans un formulaire et consultent la liste.
- **Demandé par Thibault** : PHP, MySQL, un dump quotidien vers un bucket S3, le code sur GitHub, Keycloak pour les identités et Dagster pour les jobs. Les autres choix de cette note sont des recommandations de Claude.
- **Prochaine action** : l’étape 2, GitOps, avec GitHub Actions, GHCR et ArgoCD.

## Cloud native : la définition à retenir

Une application cloud native est conçue pour exploiter l’élasticité, l’automatisation et les ressources jetables du cloud. Ce n’est pas une application pensée pour un serveur fixe, puis déplacée telle quelle.

| Pilier | Principe | Dans ce projet |
| --- | --- | --- |
| Conteneurs | Le même paquet, du poste de dev à la prod | Une image FrankenPHP pour l’appli |
| Orchestration | Kubernetes place, redémarre et multiplie les pods | MicroK8s, deux pods pour l’appli |
| Services découplés | Des composants reliés par le réseau, remplaçables | Appli, base, identités et jobs séparés |
| Infrastructure déclarative | On décrit l’état voulu, sans rien patcher à la main | Manifests YAML, puis ArgoCD |
| CI/CD | Des livraisons petites, fréquentes et réversibles | GitHub Actions |
| Observabilité | Logs, métriques et traces prévus dès le départ | Logs JSON et sondes de santé |
| Conception pour la panne | Sans état, contrôles de santé, arrêt propre | Sessions dans MySQL, arrêt progressif des pods |

Trois idées fausses à écarter :

- **« Hébergé dans le cloud » suffit.** Un monolithe posé sur une VM n’est pas cloud native, alors qu’une appli sur un MicroK8s local peut l’être.
- **Il faut des microservices.** Un monolithe modulaire, sans état et déployé automatiquement remplit déjà presque tous les critères.
- **C’est toujours mieux.** Le gain en souplesse se paie en complexité, souvent excessive pour une petite appli à charge stable.

Le bon test : si une instance disparaît en pleine journée, le système se répare-t-il seul, sans que les utilisateurs le remarquent ?

## L’architecture cible sur MicroK8s

Tout tourne dans un seul cluster, sur le PC. L’appli ne garde rien sur son disque : les données vivent dans les bases et dans le bucket.

*Diagram: L’étape 1 pose le cœur : l’ingress, l’appli et MySQL (Architecture cible sur MicroK8s, par étape)*

+ Cluster MicroK8s
  + Ingress Traefik · Porte d’entrée HTTP du cluster · Étape 1 (Livré à l’étape 1)
  + ArgoCD · Applique le dépôt · Étape 2 (À venir, ou extérieur au cluster)
  + Keycloak · Comptes, connexion · Étape 3 (À venir, ou extérieur au cluster)
  + Appli PHP · Symfony, deux pods · Étape 1 (Livré à l’étape 1)
  + Dagster · Planifie les jobs · Étape 4 (À venir, ou extérieur au cluster)
  + PostgreSQL · Base de Dagster · Étape 4 (À venir, ou extérieur au cluster)
  + PostgreSQL · Base de Keycloak · Étape 3 (À venir, ou extérieur au cluster)
  + MySQL · Produits, sessions · Étape 1 (Livré à l’étape 1)
  + Job de dump · Un pod par dump · Étape 4 (À venir, ou extérieur au cluster)
  + SeaweedFS · Bucket S3 local · Étape 4 (À venir, ou extérieur au cluster)
+ Navigateur · Les utilisateurs sur produits.test (À venir, ou extérieur au cluster)
+ GitHub · Code et images · Étape 2 (À venir, ou extérieur au cluster)
+ Navigateur → Ingress Traefik
+ GitHub → ArgoCD
+ Ingress Traefik → Keycloak
+ Ingress Traefik → Appli PHP
+ Ingress Traefik → Dagster
+ Appli PHP → Keycloak
+ Dagster → PostgreSQL · Base de Dagster
+ Keycloak → PostgreSQL · Base de Keycloak
+ Appli PHP → MySQL
+ Dagster → Job de dump
+ MySQL → Job de dump
+ Job de dump → SeaweedFS

Une visite entre par l’ingress et arrive sur l’un des deux pods de l’appli, qui délèguera la connexion à Keycloak. Chaque jour, Dagster lancera un job qui lit MySQL et dépose le dump dans le bucket.

## Les choix et leurs raisons

Le fil conducteur : rester simple partout où la complexité n’apprend rien. Keycloak et Dagster sont surdimensionnés pour cette appli, mais ils font partie de ce que Thibault veut apprendre.

| Sujet | Choix | Raison |
| --- | --- | --- |
| Découpage | Une seule appli Symfony | Des microservices n’apporteraient ici que de la complexité |
| Serveur PHP | FrankenPHP | Le serveur web et PHP dans un seul conteneur, sans duo Nginx et PHP-FPM |
| Framework | Symfony 8.2 | Version récente, mais [maintenue seulement jusqu’en juillet 2027](https://symfony.com/releases/8.2) : prévoir la 8.3 |
| Sessions | Dans MySQL | Deux pods les partagent, et un redéploiement ne déconnecte personne |
| Schéma de la base | Un Job de migration séparé | Au démarrage de l’appli, les migrations se lanceraient une fois par pod |
| Bases de données | MySQL pour l’appli, PostgreSQL pour Keycloak et Dagster | Chaque service possède sa base |
| Entrée du cluster | Traefik | C’est [l’ingress de MicroK8s depuis la version 1.35](https://canonical.com/microk8s/docs/addon-ingress) |
| S3 local | SeaweedFS | Le dépôt communautaire de MinIO est [archivé depuis avril 2026](https://contabo.com/blog/minio-alternatives/) |
| Dump quotidien | Un Job planifié, hors de l’appli | Un cron dans le conteneur PHP se lancerait une fois par pod |

Pour une mise en production plus tard, garder MySQL en service managé, hors du cluster. Sans cluster existant sur AWS, viser ECS Express Mode plutôt qu’App Runner, [fermé aux nouveaux clients](https://docs.aws.amazon.com/apprunner/latest/dg/apprunner-availability-change.html).

## Étape 1 : terminée

Le dépôt contient l’appli Symfony, son Dockerfile, les manifests commentés, un `Makefile` et un README avec cinq exercices. `make up` construit et déploie tout, puis l’appli répond sur `http://produits.test`.

**Vérifié** sur un vrai cluster Kubernetes local (k3s avec Traefik) :

- Connexion, ajout d’un produit, refus des doublons et liste, dans un navigateur.
- Session conservée quand on passe d’un pod à l’autre.
- Aucune erreur sur 1 880 requêtes pendant un redéploiement, ni sur 1 124 pendant la suppression d’un pod.
- Données intactes après l’arrêt et le retour de MySQL.
- Version défectueuse bloquée, pendant que l’ancienne continue de servir.

**Vérifié ensuite sur le PC**, avec MicroK8s 1.35.6 et les images officielles de FrankenPHP, Composer et MySQL :

- Le déploiement complet, sans redémarrage de pod.
- La migration de la base, en 3 secondes.
- La livraison d’une version 0.2.0 (exercice 5).

**Appris en route** :

- Apache occupait le port 80 du PC. Kubernetes ne signale pas ce conflit, car il ne voit que les ports pris par d’autres pods.
- Avec deux pods, le nom affiché en bas de page peut ne jamais changer : Traefik alterne, et chaque chargement fait deux requêtes. Avec trois pods, l’alternance se voit.
- ArgoCD était déjà installé dans le cluster : l’étape 2 peut le réutiliser.

À cette étape, l’appli a deux comptes provisoires, `alice` et `bob`, dont le mot de passe se choisit à l’installation. Elle n’a ni HTTPS, ni tests automatisés, ni sauvegarde.

## La feuille de route en cinq étapes

Chaque étape ajoute une brique à un système qui marche déjà. Seule la première est livrée.

1. **Les bases (livrée).** L’appli et MySQL, avec des manifests écrits à la main : c’est là qu’on apprend le plus sur Kubernetes.
2. **GitOps.** GitHub Actions teste, construit l’image, la pousse sur GHCR et met à jour la version dans Git. ArgoCD vient chercher le changement, donc le PC n’est pas exposé sur Internet.
3. **Keycloak.** Installation par son opérateur, avec sa base PostgreSQL et HTTPS. Le formulaire de connexion et les deux comptes provisoires disparaissent.
4. **Le dump quotidien.** D’abord un `CronJob` Kubernetes, puis Dagster, pour voir ce que l’orchestrateur apporte : historique, relances et alertes.
5. **La casse volontaire.** Supprimer des pods, déployer une version défectueuse, restaurer un dump.

## Les pièges à garder en tête

La plupart concernent les étapes 3 et 4, pas encore commencées.

**Keycloak**

- Son adresse doit être la même pour le navigateur et pour les pods. Éviter `localhost` et prendre un nom comme `keycloak.<ip-du-pc>.nip.io`.
- La ressource `KeycloakRealmImport` [crée un realm, mais ne le met jamais à jour](https://www.keycloak.org/operator/realm-import). Le realm du POC existant peut servir de point de départ.

**Dagster et les sauvegardes**

- [Chaque exécution démarre dans son propre Job Kubernetes](https://dagster.io/docs/integrations/libraries/k8s/dagster-k8s) : l’image utilisée doit contenir `mysqldump`.
- L’interface open source n’a pas de connexion. La placer derrière `oauth2-proxy`, relié à Keycloak.
- Un dump par jour peut faire perdre jusqu’à 24 h de saisie. Sur le même disque que la base, ce n’est pas une vraie sauvegarde.
- Une sauvegarde ne vaut que si la restauration a été testée.

**Kubernetes**

- Un Secret est encodé, pas chiffré : jamais en clair dans Git. Sealed Secrets règle ce point.
- MySQL ne lit son mot de passe qu’au tout premier démarrage. Changer le Secret ensuite ne change rien à la base.
- `make clean` supprime tout le projet, données MySQL comprises.
- Sur un seul PC, les pods se réparent, mais il n’y a pas de haute disponibilité : si la machine tombe, tout tombe.

Pour aller plus loin : [les 12 facteurs](https://12factor.net/fr/), la meilleure porte d’entrée côté développeur.
