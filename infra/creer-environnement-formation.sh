#!/usr/bin/env bash
# Création de l'environnement Azure de formation FDE et de son câblage GitHub Actions.
#
# À lancer UNE FOIS, par un administrateur (Owner de l'abonnement Socratiz), étape
# par étape :   ./infra/creer-environnement-formation.sh <etape>
#
#   socle      groupe de ressources, ACR, Key Vault, plan App Service, identité des Web Apps
#   base       serveur PostgreSQL, bases et comptes par environnement, URL dans le Key Vault
#   schema     (rattrapage) donne le schéma public de chaque base à son compte
#   image      première image construite dans l'ACR (avant le premier déploiement par la CI)
#   webapps    training-staging et training-prod
#   roles      rôles personnalisés training-fde / training-webapp-deployer, groupe Entra
#   oidc       identités GitHub Actions + informations d'identification fédérées (WIF)
#   verrous    verrous anti-suppression sur les ressources partagées
#   github     environnements, secrets et variables GitHub Actions
#
# Aucun secret dans ce fichier : les mots de passe sont générés à l'exécution et
# partent directement dans le Key Vault, sans être affichés.
set -euo pipefail

# --- Cibles : le tenant Socratiz et le GitHub Socratiz-Training, rien d'autre -------
TENANT=5db6a905-f2ee-4a7f-bb79-58eb9625f758
SUB=8166c4e5-f308-4ebe-a6fa-08f893ff777b
DEPOT=Socratiz-Training/atelier-cicd-demo
COMPTE_GH=PaulChvlr
# Sujet OIDC « immuable » (identifiants numériques), actif sur le dépôt.
SUJET_OIDC="repo:Socratiz-Training@362017685/atelier-cicd-demo@1480509859"

# --- Nommage ---------------------------------------------------------------------
LIEU=francecentral
RG=training-rg
PLAN=training-plan
ACR=socratiztrainingacr
KV=socratiz-training-kv
PG=socratiz-training-pg
# Le B1ms n'est pas proposé en francecentral : même repli que socratiz-artifacts.
LIEU_PG=francesouth
PG_ADMIN=atelieradmin
ID_WEBAPPS=training-webapps-id
IMAGE=atelier-cicd-demo
TAGS=(project=training managedBy=az-cli)
DOSSIER=$(cd "$(dirname "$0")" && pwd)

az_() { az "$@" --subscription "$SUB"; }

verifier_cibles() {
  local t
  t=$(az account show --query tenantId -o tsv)
  [[ "$t" == "$TENANT" ]] || { echo "Mauvais tenant Azure ($t) : arrêt." >&2; exit 1; }
}

verifier_github() {
  local u
  u=$(gh api user --jq .login)
  [[ "$u" == "$COMPTE_GH" ]] || { echo "Mauvais compte GitHub ($u) : arrêt." >&2; exit 1; }
}

# Mot de passe sûr dans une URL : majuscule, minuscule, chiffres.
mot_de_passe() { echo "Sz$(openssl rand -hex 20)Q"; }

etape_socle() {
  az_ group create -n "$RG" -l "$LIEU" --tags "${TAGS[@]}" -o none
  az_ acr create -g "$RG" -n "$ACR" --sku Basic --admin-enabled false --tags "${TAGS[@]}" -o none
  az_ keyvault create -g "$RG" -n "$KV" -l "$LIEU" --enable-rbac-authorization true \
    --retention-days 90 --tags "${TAGS[@]}" -o none
  # L'administrateur qui lance le script gère les secrets du coffre.
  az_ role assignment create --role "Key Vault Secrets Officer" \
    --assignee "$(az ad signed-in-user show --query id -o tsv)" \
    --scope "$(az_ keyvault show -n "$KV" --query id -o tsv)" -o none
  az_ appservice plan create -g "$RG" -n "$PLAN" -l "$LIEU" --is-linux --sku B1 \
    --tags "${TAGS[@]}" -o none
  # Identité partagée par toutes les Web Apps : tire les images, lit les secrets.
  az_ identity create -g "$RG" -n "$ID_WEBAPPS" -l "$LIEU" --tags "${TAGS[@]}" -o none
  local principal
  principal=$(az_ identity show -g "$RG" -n "$ID_WEBAPPS" --query principalId -o tsv)
  az_ role assignment create --role AcrPull --assignee-object-id "$principal" \
    --assignee-principal-type ServicePrincipal \
    --scope "$(az_ acr show -n "$ACR" --query id -o tsv)" -o none
  az_ role assignment create --role "Key Vault Secrets User" --assignee-object-id "$principal" \
    --assignee-principal-type ServicePrincipal \
    --scope "$(az_ keyvault show -n "$KV" --query id -o tsv)" -o none
}

etape_base() {
  local mdp_admin ip
  mdp_admin=$(mot_de_passe)
  az_ postgres flexible-server create -g "$RG" -n "$PG" -l "$LIEU_PG" \
    --tier Burstable --sku-name Standard_B1ms --version 16 --storage-size 32 \
    --admin-user "$PG_ADMIN" --admin-password "$mdp_admin" \
    --public-access 0.0.0.0 --tags "${TAGS[@]}" --yes -o none
  az keyvault secret set --vault-name "$KV" -n pg-admin-password --value "$mdp_admin" -o none

  ouvrir_pare_feu_temporaire

  local env mdp
  for env in staging prod; do
    mdp=$(mot_de_passe)
    # Un compte et une base par environnement : la recette ne peut pas toucher la prod.
    PGPASSWORD="$mdp_admin" psql "host=$PG.postgres.database.azure.com port=5432 dbname=postgres user=$PG_ADMIN sslmode=require" \
      -v ON_ERROR_STOP=1 -v compte="atelier_$env" -v mdp="$mdp" <<'SQL'
CREATE ROLE :"compte" LOGIN PASSWORD :'mdp';
GRANT :"compte" TO CURRENT_USER;
CREATE DATABASE :"compte" OWNER :"compte";
SQL
    az keyvault secret set --vault-name "$KV" -n "database-url-$env" -o none \
      --value "postgresql://atelier_$env:$mdp@$PG.postgres.database.azure.com:5432/atelier_$env?sslmode=require"
  done
  donner_schema_public "$mdp_admin"
}

# Ouverture au seul poste de l'administrateur, refermée automatiquement à la fin.
ouvrir_pare_feu_temporaire() {
  local ip
  ip=$(curl -s https://api.ipify.org)
  az_ postgres flexible-server firewall-rule create -g "$RG" -n "$PG" \
    --rule-name poste-admin-temporaire --start-ip-address "$ip" --end-ip-address "$ip" -o none
  trap refermer_pare_feu_temporaire EXIT
}

# Le verrou anti-suppression du serveur bloque aussi la suppression de ses règles
# de pare-feu : on le lève le temps de refermer, puis on le remet.
refermer_pare_feu_temporaire() {
  local verrou=(-n ne-pas-supprimer -g "$RG" --resource "$PG"
    --resource-type Microsoft.DBforPostgreSQL/flexibleServers)
  local verrouille
  verrouille=$(az_ lock list -g "$RG" --resource "$PG" \
    --resource-type Microsoft.DBforPostgreSQL/flexibleServers --query "length(@)" -o tsv)
  [[ "$verrouille" != 0 ]] && az_ lock delete "${verrou[@]}"
  az_ postgres flexible-server firewall-rule delete -g "$RG" -n "$PG" \
    --rule-name poste-admin-temporaire --yes -o none
  [[ "$verrouille" != 0 ]] && az_ lock create "${verrou[@]}" -t CanNotDelete -o none
  return 0
}

# Sur Azure, le schéma « public » d'une base neuve n'appartient pas au propriétaire
# de la base : sans ce transfert, les migrations échouent (permission denied).
donner_schema_public() {
  local mdp_admin=$1 env
  for env in staging prod; do
    PGPASSWORD="$mdp_admin" psql "host=$PG.postgres.database.azure.com port=5432 dbname=atelier_$env user=$PG_ADMIN sslmode=require" \
      -v ON_ERROR_STOP=1 -c "ALTER SCHEMA public OWNER TO atelier_$env"
  done
}

# Rattrapage pour un serveur créé avant l'ajout de donner_schema_public.
etape_schema() {
  ouvrir_pare_feu_temporaire
  donner_schema_public "$(az keyvault secret show --vault-name "$KV" -n pg-admin-password --query value -o tsv)"
}

etape_image() {
  # Première image, pour que les Web Apps démarrent sur l'application dès leur création.
  az_ acr build -r "$ACR" -t "$IMAGE:initiale" \
    --build-arg VERSION_DEPLOYEE="$(git -C "$DOSSIER/.." rev-parse HEAD)" \
    --build-arg DATE_CONSTRUCTION="$(date -u +%Y-%m-%dT%H:%MZ)" \
    "$DOSSIER/.."
}

creer_webapp() {
  local nom=$1 env=$2 libelle=$3 id_res id_client
  id_res=$(az_ identity show -g "$RG" -n "$ID_WEBAPPS" --query id -o tsv)
  id_client=$(az_ identity show -g "$RG" -n "$ID_WEBAPPS" --query clientId -o tsv)
  az_ webapp create -g "$RG" -p "$PLAN" -n "$nom" \
    --container-image-name "$ACR.azurecr.io/$IMAGE:initiale" \
    --assign-identity "$id_res" --https-only true \
    --tags "${TAGS[@]}" "environment=$env" -o none
  az_ webapp config set -g "$RG" -n "$nom" --always-on true --ftps-state Disabled \
    --min-tls-version 1.2 --http20-enabled true \
    --generic-configurations "{\"acrUseManagedIdentityCreds\": true, \"acrUserManagedIdentityID\": \"$id_client\", \"healthCheckPath\": \"/health\"}" -o none
  az_ webapp update -g "$RG" -n "$nom" --set keyVaultReferenceIdentity="$id_res" -o none
  az_ webapp config appsettings set -g "$RG" -n "$nom" -o none --settings \
    WEBSITES_PORT=8000 "ENVIRONNEMENT=$libelle" \
    "DATABASE_URL=@Microsoft.KeyVault(SecretUri=https://$KV.vault.azure.net/secrets/database-url-$env/)"
}

etape_webapps() {
  creer_webapp training-staging staging recette
  creer_webapp training-prod prod production
}

etape_roles() {
  az_ role definition create --role-definition "@$DOSSIER/role-training-fde.json" -o none
  az_ role definition create --role-definition "@$DOSSIER/role-training-webapp-deployer.json" -o none
  az ad group create --display-name training-fde --mail-nickname training-fde \
    --description "Consultants FDE en formation : role training-fde sur training-rg uniquement" -o none
  local groupe portee
  groupe=$(az ad group show -g training-fde --query id -o tsv)
  # Un groupe tout juste créé met un moment à être visible par Azure RBAC.
  sleep 60
  portee=$(az_ group show -n "$RG" --query id -o tsv)
  az_ role assignment create --role training-fde --assignee-object-id "$groupe" \
    --assignee-principal-type Group --scope "$portee" -o none
  az_ role assignment create --role Reader --assignee-object-id "$groupe" \
    --assignee-principal-type Group --scope "$portee" -o none
}

etape_oidc() {
  local env principal
  for env in staging prod; do
    az_ identity create -g "$RG" -n "training-gha-$env" -l "$LIEU" --tags "${TAGS[@]}" -o none
    az_ identity federated-credential create -g "$RG" --identity-name "training-gha-$env" \
      -n "github-$env" --issuer https://token.actions.githubusercontent.com \
      --subject "$SUJET_OIDC:environment:$env" --audiences api://AzureADTokenExchange -o none
    principal=$(az_ identity show -g "$RG" -n "training-gha-$env" --query principalId -o tsv)
    # Déployer sur SA Web App, et seulement elle.
    az_ role assignment create --role training-webapp-deployer --assignee-object-id "$principal" \
      --assignee-principal-type ServicePrincipal \
      --scope "$(az_ webapp show -g "$RG" -n "training-$env" --query id -o tsv)" -o none
  done
  # Seule la recette construit et pousse l'image ; la prod reçoit la même.
  principal=$(az_ identity show -g "$RG" -n training-gha-staging --query principalId -o tsv)
  az_ role assignment create --role AcrPush --assignee-object-id "$principal" \
    --assignee-principal-type ServicePrincipal \
    --scope "$(az_ acr show -n "$ACR" --query id -o tsv)" -o none
}

etape_verrous() {
  az_ lock create -n ne-pas-supprimer -t CanNotDelete -g "$RG" --resource "$PLAN" --resource-type Microsoft.Web/serverfarms -o none
  az_ lock create -n ne-pas-supprimer -t CanNotDelete -g "$RG" --resource "$ACR" --resource-type Microsoft.ContainerRegistry/registries -o none
  az_ lock create -n ne-pas-supprimer -t CanNotDelete -g "$RG" --resource "$KV" --resource-type Microsoft.KeyVault/vaults -o none
  az_ lock create -n ne-pas-supprimer -t CanNotDelete -g "$RG" --resource "$PG" --resource-type Microsoft.DBforPostgreSQL/flexibleServers -o none
}

etape_github() {
  verifier_github
  local env id_relecteur
  id_relecteur=$(gh api "users/$COMPTE_GH" --jq .id)
  gh api -X PUT "repos/$DEPOT/environments/staging" --input - >/dev/null <<JSON
{"deployment_branch_policy": {"protected_branches": false, "custom_branch_policies": true}}
JSON
  # La production attend une approbation humaine.
  gh api -X PUT "repos/$DEPOT/environments/prod" --input - >/dev/null <<JSON
{"reviewers": [{"type": "User", "id": $id_relecteur}],
 "deployment_branch_policy": {"protected_branches": false, "custom_branch_policies": true}}
JSON
  for env in staging prod; do
    gh api -X POST "repos/$DEPOT/environments/$env/deployment-branch-policies" \
      -f name=main -f type=branch >/dev/null
    gh secret set AZURE_CLIENT_ID -R "$DEPOT" --env "$env" \
      --body "$(az_ identity show -g "$RG" -n "training-gha-$env" --query clientId -o tsv)"
    gh secret set AZURE_TENANT_ID -R "$DEPOT" --env "$env" --body "$TENANT"
    gh secret set AZURE_SUBSCRIPTION_ID -R "$DEPOT" --env "$env" --body "$SUB"
    gh variable set AZURE_WEBAPP_NAME -R "$DEPOT" --env "$env" --body "training-$env"
  done
  gh variable set AZURE_ACR_NAME -R "$DEPOT" --body "$ACR"
}

verifier_cibles
case "${1:-}" in
  socle | base | schema | image | webapps | roles | oidc | verrous | github) "etape_$1" ;;
  *) sed -n '2,18p' "$0"; exit 1 ;;
esac
echo "Étape « $1 » terminée."
