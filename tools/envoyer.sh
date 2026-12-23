#!/bin/bash
# envoyer.sh <release> <fichiers...> : envoi groupé ; nouvel essai toutes les 10 min si la limite horaire de l'API GitHub est atteinte.
rel=$1; shift
for f in "$@"; do
  for essai in 1 2 3 4 5 6 7 8; do
    gh release upload "$rel" "$f" --clobber && continue 2
    echo "envoi de $f refusé (essai $essai)"; [ $essai -le 2 ] && sleep 15 || sleep 600
  done
  echo "ÉCHEC de l'envoi : $f"; exit 1
done
