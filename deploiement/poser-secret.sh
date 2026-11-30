#!/usr/bin/env bash
# Pose NEMETON_MCP_SECRET (cle des liens de telechargement) dans le fichier
# d'environnement du connecteur, sans l'afficher et sans la passer en argument
# d'une commande (elle n'apparait donc pas dans ps) : la cle est lue depuis
# openssl dans une variable du shell, puis ecrite par les commandes internes
# de bash dans un fichier temporaire en mode 600, qui remplace l'original.
#
# Usage (root) : bash deploiement/poser-secret.sh /etc/nemetonmcp.env
# Remplace la ligne NEMETON_MCP_SECRET=... existante, ou l'ajoute. Relancer
# le script change la cle : les liens deja donnes cessent alors de marcher.
set -euo pipefail

FICHIER="${1:?usage : poser-secret.sh <fichier env>}"
[ -f "$FICHIER" ] || { echo "ERREUR : $FICHIER introuvable." >&2; exit 1; }

umask 077
cle="$(openssl rand -hex 32)"
[[ "$cle" =~ ^[0-9a-f]{64}$ ]] || { echo "ERREUR : cle mal tiree." >&2; exit 1; }

tmp="$(mktemp "$FICHIER.XXXXXX")"
trap 'rm -f "$tmp"' EXIT
pose=0
while IFS= read -r ligne || [ -n "$ligne" ]; do
  if [[ "$ligne" == NEMETON_MCP_SECRET=* ]]; then
    printf 'NEMETON_MCP_SECRET=%s\n' "$cle" >> "$tmp"
    pose=1
  else
    printf '%s\n' "$ligne" >> "$tmp"
  fi
done < "$FICHIER"
[ "$pose" -eq 1 ] || printf 'NEMETON_MCP_SECRET=%s\n' "$cle" >> "$tmp"

# Memes proprietaire et droits que l'original (root, 600 attendus).
chown --reference="$FICHIER" "$tmp"
chmod 600 "$tmp"
mv "$tmp" "$FICHIER"
trap - EXIT
echo "NEMETON_MCP_SECRET posee dans $FICHIER (64 caracteres, non affichee)."
