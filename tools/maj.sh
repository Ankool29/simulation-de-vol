#!/data/data/com.termux/files/usr/bin/sh
# maj <projet> : clone le dépôt Ankool29/<projet> dans ~/storage/shared/Godot s'il manque, sinon le met à jour.
# maj (sans argument) : met à jour tous les projets du dossier.
cd ~/storage/shared/Godot || { echo "Dossier ~/storage/shared/Godot introuvable (lancer termux-setup-storage)"; exit 1; }
if [ -z "$1" ]; then
  for d in */; do
    [ -d "$d.git" ] && echo "== ${d%/}" && git -C "$d" pull --ff-only
  done
elif [ -d "$1/.git" ]; then
  git -C "$1" pull --ff-only && echo "OK : $1 à jour. Ouvre-le dans Godot puis ▶."
else
  git clone "https://github.com/Ankool29/$1" && echo "OK : $1 cloné. Dans Godot : Importer > $1/project.godot."
fi
