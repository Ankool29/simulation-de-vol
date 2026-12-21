# Étape 20 — APK et passage à Godot 4.8 (à valider)

## Contenu
- **Godot 4.8** (la version stable de l'éditeur du joueur) : projet, vérification et extension JSBSim (godot-cpp de la même version) mis à jour ; on vérifie que tout se charge sans erreur.
- **APK construit par GitHub Actions** à chaque modification : vérification des scripts, puis export Android (arm64, paysage/portrait, Vulkan mobile), signé avec une clé fixe gardée en secret GitHub (mises à jour sans désinstaller, sauvegardes conservées).
- **Lien stable** : `…/releases/download/latest/simulation-de-vol.apk`, toujours le même ; une commande Termux `apk-vol` le télécharge et l'ouvre pour l'installer.
- **Nom et icône** : « Vol Bretagne » (nom modifiable), icône pixel d'un Cessna.
- Les données (blocs, aperçu) restent téléchargées par le jeu comme aujourd'hui ; l'éditeur Godot reste utilisable pour tester les changements avant l'APK.

## Hors étape
Publication sur le Play Store, version iOS.

## Critères de réussite
- Installer l'APK depuis le lien, lancer, voler : même rendu, 60 images/s (au moins aussi fluide que dans l'éditeur).
- Mise à jour par-dessus l'ancienne version sans perdre l'argent, la livrée ni les sauvegardes.
