#!/usr/bin/env bash
# Attend que l'application en ligne annonce la version attendue sur /api/info.
# Usage : attendre-version.sh <url de la Web App> <commit attendu>
# Échoue au bout de 5 minutes : le déploiement est alors signalé en rouge.
set -euo pipefail

URL=$1
ATTENDU=$2

for essai in $(seq 1 30); do
  EN_LIGNE=$(curl -fsS -m 10 "$URL/api/info" | jq -r .version || true)
  if [[ "$EN_LIGNE" == "$ATTENDU" ]]; then
    echo "Version $ATTENDU en ligne sur $URL."
    curl -fsS -m 10 "$URL/health" && echo
    exit 0
  fi
  echo "Essai $essai/30 : version en ligne « ${EN_LIGNE:-aucune réponse} », on attend…"
  sleep 10
done

echo "La version $ATTENDU n'est pas en ligne après 5 minutes." >&2
exit 1
