#!/usr/bin/env bash
# Télécharge la table de prix de secours d'Umbral Market (EU, royaumes PvE par défaut) dans l'addon.
# Usage : tools/fetch_umbral_prices.sh [eu-pve|eu-pvp|eu-rp|eu-rppvp]
# Conditions : usage gratuit, afficher « Data by Umbral Market » (l'addon le fait), une requête par heure au plus.
set -euo pipefail
set_name="${1:-eu-pve}"
out="$(dirname "$0")/../FarmRouteFinder/Prices_Umbral.lua"
tmp="$(mktemp)"
curl -fsS -A "FarmRouteFinder (addon WoW Forever personnel)" \
  "https://umbralmarket.com/forever/data/fallback/${set_name}.lua" -o "$tmp"
# garde-fou : le fichier doit seulement remplir la table UmbralMarketFallback
grep -q "UmbralMarketFallback" "$tmp" || { echo "fichier inattendu, rien n'est remplacé" >&2; exit 1; }
mv "$tmp" "$out"
echo "prix Umbral Market (${set_name}) écrits dans $out"
