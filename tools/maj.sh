#!/data/data/com.termux/files/usr/bin/sh
# jeu <projet> : met à jour (ou clone la première fois) le dépôt Ankool29/<projet>
# dans ~/projets/<projet>, puis copie les fichiers (sans .git) dans ~/storage/shared/Godot/<projet>,
# le dossier ouvert par l'éditeur Godot. Même commande pour tous les projets, première fois comprise.
P="$1"
[ -z "$P" ] && { echo "Usage : jeu <projet>   (ex. : jeu simulation-de-vol)"; ls ~/projets 2>/dev/null; exit 1; }
SRC="$HOME/projets/$P"
DEST="$HOME/storage/shared/Godot/$P"
[ -d "$HOME/storage/shared" ] || { echo "Stockage non relié : lance termux-setup-storage"; exit 1; }
mkdir -p "$HOME/projets"
if [ -d "$SRC/.git" ]; then
  git -C "$SRC" pull --ff-only || exit 1
else
  git clone --depth 1 "https://github.com/Ankool29/$P" "$SRC" || exit 1
fi
mkdir -p "$DEST"
tar -C "$SRC" --exclude=.git -cf - . | tar -C "$DEST" -xf - || exit 1
echo "OK : $P à jour dans Godot/$P. Dans Godot : ▶ (première fois : Importer > $P/project.godot)."
