#!/data/data/com.termux/files/usr/bin/sh
# Télécharge la dernière version de l'APK « Vol Bretagne » et ouvre l'installeur Android.
# Installation dans Termux (une fois) :
#   curl -sL https://raw.githubusercontent.com/Ankool29/simulation-de-vol/main/tools/apk-vol.sh -o $PREFIX/bin/apk-vol && chmod +x $PREFIX/bin/apk-vol
set -e
f="$HOME/storage/downloads/vol-bretagne.apk"
curl -fL --progress-bar https://github.com/Ankool29/simulation-de-vol/releases/download/latest/simulation-de-vol.apk -o "$f"
termux-open "$f"
