# Déploiement (CD) — à arbitrer

Statut au 02/12/2026 : **en attente du point avec Paul Chevalier (03/12)**.

La CI est en place : chaque fusion sur `main` publie l'image
`ghcr.io/socratiz-training/atelier-cicd-demo:<commit>`. Cette image est valable
pour les deux cibles ci-dessous ; seul le dernier maillon change.

## Cible A — Azure App Service (proposition de Paul)

App Service « Web App for Containers », un conteneur par stagiaire, PostgreSQL managé.

À obtenir :

| Élément | Où il va | Remarque |
|---|---|---|
| Identité de déploiement (OIDC fédérée de préférence) | secrets `AZURE_CLIENT_ID`, `AZURE_TENANT_ID`, `AZURE_SUBSCRIPTION_ID` | pas de mot de passe stocké dans GitHub |
| Nom de chaque Web App | variable `AZURE_WEBAPP_NAME` (ou un environnement GitHub par stagiaire) | un App Service par stagiaire |
| Accès de l'App Service à GHCR | réglage côté Azure | dépôt public : image publique, rien à faire |
| Variables d'application | `ENVIRONNEMENT=recette`, `PORT=8000` | réglées dans l'App Service |

Workflow visé : `azure/login` puis `azure/webapps-deploy` avec l'image du commit,
puis appel de `/health` pour vérifier la version en ligne.

## Cible B — VPS de formation (prototype A04)

Architecture du kit A04 : VPS Docker dédié, connecteur de déploiement Claude,
un conteneur par binôme. Rien à changer dans l'image.

## Questions ouvertes

1. Azure ou VPS pour la promo pilote ?
2. Dépôts des stagiaires publics ou privés ? (GitHub Free : pas de règles
   d'environnement ni de branches protégées sur les dépôts privés)
3. Une identité de déploiement par stagiaire ou une identité commune ?
