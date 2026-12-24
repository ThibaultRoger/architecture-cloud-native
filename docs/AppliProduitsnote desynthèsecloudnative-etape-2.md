# Appli Produits : note de synthèse cloud native

23 déc. 2026 · @Thibault

> **Archive de l’étape 2.** Son code est sur la branche Git `etape-2`. La note de l’étape 1 porte le suffixe `-etape-1`, celle de l’étape en cours n’a pas de suffixe.

## L’essentiel

L’étape 1 sur 5 est terminée : l’appli Symfony et sa base MySQL tournent sur MicroK8s, sur le PC de Thibault. L’étape 2 fonctionne : un `git push` suffit pour livrer, grâce à GitHub Actions et ArgoCD.

- **But** : apprendre l’architecture cloud native et Kubernetes, en commençant avec MicroK8s sur un PC Ubuntu.
- **Appli** : des utilisateurs se connectent, saisissent des produits dans un formulaire et consultent la liste.
- **Demandé par Thibault** : PHP, MySQL, un dump quotidien vers un bucket S3, le code sur GitHub, Keycloak pour les identités et Dagster pour les jobs. Les autres choix de cette note sont des recommandations de Claude.
- **Prochaine action** : l’étape 3, Keycloak et HTTPS.

## Cloud native : la définition à retenir

Une application cloud native est conçue pour exploiter l’élasticité, l’automatisation et les ressources jetables du cloud. Ce n’est pas une application pensée pour un serveur fixe, puis déplacée telle quelle.

| Pilier | Principe | Dans ce projet |
| --- | --- | --- |
| Conteneurs | Le même paquet, du poste de dev à la prod | Une image FrankenPHP pour l’appli |
| Orchestration | Kubernetes place, redémarre et multiplie les pods | MicroK8s, deux pods pour l’appli |
| Services découplés | Des composants reliés par le réseau, remplaçables | Appli, base, identités et jobs séparés |
| Infrastructure déclarative | On décrit l’état voulu, sans rien patcher à la main | Manifests YAML dans Git, appliqués par ArgoCD |
| CI/CD | Des livraisons petites, fréquentes et réversibles | GitHub Actions pour livrer, `git revert` pour revenir en arrière |
| Observabilité | Logs, métriques et traces prévus dès le départ | Logs JSON et sondes de santé |
| Conception pour la panne | Sans état, contrôles de santé, arrêt propre | Sessions dans MySQL, arrêt progressif des pods |

Trois idées fausses à écarter :

- **« Hébergé dans le cloud » suffit.** Un monolithe posé sur une VM n’est pas cloud native, alors qu’une appli sur un MicroK8s local peut l’être.
- **Il faut des microservices.** Un monolithe modulaire, sans état et déployé automatiquement remplit déjà presque tous les critères.
- **C’est toujours mieux.** Le gain en souplesse se paie en complexité, souvent excessive pour une petite appli à charge stable.

Le bon test : si une instance disparaît en pleine journée, le système se répare-t-il seul, sans que les utilisateurs le remarquent ?

## L’architecture cible sur MicroK8s

Tout tourne dans un seul cluster, sur le PC. L’appli ne garde rien sur son disque : les données vivent dans les bases et dans le bucket.

*Diagram: L’étape 2 relie GitHub au cluster par ArgoCD (Architecture cible sur MicroK8s, par étape)*

+ Cluster MicroK8s
  + Ingress Traefik · Porte d’entrée HTTP du cluster · Étape 1 (Livré à l’étape 1)
  + ArgoCD · Applique le dépôt · Étape 2 (Livré à l’étape 2)
  + Keycloak · Comptes, connexion · Étape 3 (À venir, ou extérieur au cluster)
  + Appli PHP · Symfony, deux pods · Étape 1 (Livré à l’étape 1)
  + Dagster · Planifie les jobs · Étape 4 (À venir, ou extérieur au cluster)
  + PostgreSQL · Base de Dagster · Étape 4 (À venir, ou extérieur au cluster)
  + PostgreSQL · Base de Keycloak · Étape 3 (À venir, ou extérieur au cluster)
  + MySQL · Produits, sessions · Étape 1 (Livré à l’étape 1)
  + Job de dump · Un pod par dump · Étape 4 (À venir, ou extérieur au cluster)
  + SeaweedFS · Bucket S3 local · Étape 4 (À venir, ou extérieur au cluster)
+ Navigateur · Les utilisateurs sur produits.test (À venir, ou extérieur au cluster)
+ GitHub · Code et images · Étape 2 (Livré à l’étape 2, extérieur au cluster)
+ Navigateur → Ingress Traefik
+ ArgoCD → GitHub (ArgoCD vient lire le dépôt)
+ ArgoCD → Appli PHP et MySQL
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

Une livraison suit un autre chemin. Un `git push` déclenche GitHub Actions, qui teste, publie l’image et écrit sa version dans Git. ArgoCD lit ce changement et met le cluster à jour. GitHub n’a donc jamais accès au cluster.

## Les choix et leurs raisons

Le fil conducteur : rester simple partout où la complexité n’apprend rien. Keycloak et Dagster sont surdimensionnés pour cette appli, mais ils font partie de ce que Thibault veut apprendre.

| Sujet | Choix | Raison |
| --- | --- | --- |
| Découpage | Une seule appli Symfony | Des microservices n’apporteraient ici que de la complexité |
| Serveur PHP | FrankenPHP | Le serveur web et PHP dans un seul conteneur, sans duo Nginx et PHP-FPM |
| Framework | Symfony 8.2 | Version récente, mais [maintenue seulement jusqu’en juillet 2027](https://symfony.com/releases/8.2) : prévoir la 8.3 |
| Sessions | Dans MySQL | Deux pods les partagent, et un redéploiement ne déconnecte personne |
| Schéma de la base | Un Job de migration séparé | Au démarrage de l’appli, les migrations se lanceraient une fois par pod |
| Dépôt | Un seul, pour le code et les manifests | Plus simple à suivre seul ; deux dépôts servent surtout à séparer les droits de deux équipes |
| Branches | Une par étape, et `main` pour la dernière étape terminée | Chaque étape reste consultable et comparable ; ArgoCD suit la branche en cours |
| Version de l’image | Le numéro du commit | Depuis le bas de page, on retrouve le code exact |
| Manifests | Kustomize | Intégré à kubectl et à ArgoCD ; la version s’écrit à un seul endroit |
| Ordre du déploiement | Les vagues d’ArgoCD : MySQL, migration, appli | Une migration ratée bloque la nouvelle version, l’ancienne continue de servir |
| Tests | Dans des conteneurs, avec une vraie base MySQL | Le même résultat sur le PC et dans GitHub Actions |
| Images | GHCR, en public | Le code est déjà public, et le cluster n’a besoin d’aucun mot de passe |
| Bases de données | MySQL pour l’appli, PostgreSQL pour Keycloak et Dagster | Chaque service possède sa base |
| Entrée du cluster | Traefik | C’est [l’ingress de MicroK8s depuis la version 1.35](https://canonical.com/microk8s/docs/addon-ingress) |
| S3 local | SeaweedFS | Le dépôt communautaire de MinIO est [archivé depuis avril 2026](https://contabo.com/blog/minio-alternatives/) |
| Dump quotidien | Un Job planifié, hors de l’appli | Un cron dans le conteneur PHP se lancerait une fois par pod |

Pour une mise en production plus tard, garder MySQL en service managé, hors du cluster. Sans cluster existant sur AWS, viser ECS Express Mode plutôt qu’App Runner, [fermé aux nouveaux clients](https://docs.aws.amazon.com/apprunner/latest/dg/apprunner-availability-change.html).

## Étape 1 : terminée

L’appli et MySQL ont été déployées à la main sur MicroK8s 1.35.6, avec les images officielles, puis une version 0.2.0 a été livrée. Le détail est dans la note archivée, et le code sur la branche Git `etape-1`.

## Étape 2 : terminée

Le dépôt contient maintenant des tests, deux workflows GitHub Actions, une `Application` ArgoCD et un README avec cinq exercices.

**Vérifié avant la mise en service**, sur le PC puis sur un cluster k3s jetable avec ArgoCD 3.4.5, la même version que dans MicroK8s :

- Cinq tests, qui échouent bien quand on casse la sonde ou le contrôle des doublons.
- La reprise par ArgoCD d’une étape 1 déjà déployée : même pod MySQL, données intactes.
- Une livraison complète : la migration d’abord, puis l’appli.
- Une modification à la main annulée en 6 secondes.
- Une migration cassée bloquée pendant que l’ancienne version sert toujours, puis un correctif déployé en 30 secondes.
- Une installation à partir de rien en 20 secondes, images déjà téléchargées.

**Vérifié ensuite en vrai**, avec GitHub, GHCR et MicroK8s :

- Les deux workflows réussissent, et l’image est publique sur GHCR.
- ArgoCD a repris l’étape 1 sur MicroK8s, sans toucher au pod MySQL.
- Deux modifications ont été livrées par un simple `git push`, et ArgoCD a déployé la seconde sans aucun clic.
- Les `Application` et les namespaces d’anciens projets ont été supprimés du cluster.

## La feuille de route en cinq étapes

Chaque étape ajoute une brique à un système qui marche déjà. Les deux premières sont terminées. Chaque étape a sa branche `etape-X`, et le README comme cette note sont archivés avec le suffixe `-etape-X`.

1. **Les bases (terminée).** L’appli et MySQL, avec des manifests écrits à la main : c’est là qu’on apprend le plus sur Kubernetes.
2. **GitOps (terminée).** GitHub Actions teste, construit l’image, la pousse sur GHCR et met à jour la version dans Git. ArgoCD vient chercher le changement, donc le PC n’est pas exposé sur Internet.
3. **Keycloak.** Installation par son opérateur, avec sa base PostgreSQL et HTTPS. Le formulaire de connexion et les deux comptes provisoires disparaissent.
4. **Le dump quotidien.** D’abord un `CronJob` Kubernetes, puis Dagster, pour voir ce que l’orchestrateur apporte : historique, relances et alertes.
5. **La casse volontaire.** Supprimer des pods, déployer une version défectueuse, restaurer un dump.

## Les pièges à garder en tête

Les premiers viennent de l’étape 2, les suivants attendent aux étapes 3 et 4.

**GitOps et ArgoCD**

- ArgoCD ne lit que les dépôts Git au format SHA-1. Un dépôt GitHub créé en SHA-256 reste `Unknown`, et il faut le [recréer](https://github.com/argoproj/argo-cd/issues/19462).
- La synchronisation est automatique, mais pas immédiate : ArgoCD relit Git toutes les 3 à 4 minutes.
- Un Job créé à la main sous le même nom que la migration est pris pour un intrus : ArgoCD le supprime et saute la première migration. Il faut donc le supprimer avant.
- Pendant une migration, l’ancienne version de l’appli tourne encore. Une migration doit donc rester compatible avec elle : ajouter une colonne d’abord, supprimer l’ancienne à la livraison suivante.
- Revenir en arrière avec `git revert` ramène l’ancienne appli, pas l’ancien schéma de la base.
- Sans adresse IP publique, un ingress reste `Progressing` pour ArgoCD. Une annotation lui dit de l’ignorer.
- Un pod tout neuf peut être refusé par une `NetworkPolicy` pendant une seconde. La migration attend donc que MySQL réponde.

**MicroK8s**

- Il redémarre dès que les adresses IP du PC changent, donc à chaque sortie de veille, et à chaque réseau Docker créé ou supprimé, même par un autre projet. Les pods reviennent seuls en une minute environ.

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
