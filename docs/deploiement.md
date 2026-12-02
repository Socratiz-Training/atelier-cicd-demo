# Déploiement (CD) — Azure App Service

Décision du 02/12/2026 : déploiement sur **Azure App Service**, base
**Azure Database for PostgreSQL**. Le VPS de formation reste le plan B.

La CI publie à chaque fusion sur `main` l'image publique
`ghcr.io/socratiz-training/atelier-cicd-demo:<commit>`.

## Principe

Une fois formé, un FDE ne touche ni au code ni au portail Azure : il donne ses
instructions à Claude, relit la pull request et la fusionne. Le déploiement
part tout seul. La configuration Azure ci-dessous est faite **une fois, par un
administrateur**.

## Configuration Azure (administrateur)

| Étape | Où | Ce qu'on fait |
|---|---|---|
| 1 | Azure | Web App Linux « conteneur », image `ghcr.io/socratiz-training/atelier-cicd-demo:latest` (registre public) ; variables `WEBSITES_PORT=8000`, `ENVIRONNEMENT=recette`, `DATABASE_URL` (voir `base-de-donnees.md`) |
| 2 | Azure | Identité managée `id-atelier-cicd` + information d'identification fédérée : GitHub, `Socratiz-Training/atelier-cicd-demo`, branche `main` |
| 3 | Azure | Rôle *Website Contributor* pour cette identité, sur la Web App uniquement |
| 4 | GitHub | Secrets `AZURE_CLIENT_ID`, `AZURE_TENANT_ID`, `AZURE_SUBSCRIPTION_ID` ; variable `AZURE_WEBAPP_NAME` |
| 5 | GitHub | Workflow de déploiement (à venir) : connexion OIDC, passage de la Web App sur l'image du commit, contrôle de `/api/info` |

Aucun mot de passe n'est stocké dans GitHub : la connexion à Azure passe par OIDC.
Le mot de passe de la base ne vit que dans les variables de la Web App.

## Questions ouvertes

1. Dépôts des stagiaires publics ou privés ? (GitHub Free : pas de règles
   d'environnement ni de branches protégées sur les dépôts privés)
2. Une identité de déploiement par stagiaire ou une identité commune ?
