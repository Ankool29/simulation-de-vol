# Simulation de vol — notes pour Claude

Simulateur de vol à vue pour Android : relief, routes, forêts, bâtiments et repères réels (données IGN et OpenStreetMap), en commençant par une seule région.
Cœur du projet : un décor exact pour naviguer à vue, pas du photo-réalisme. Modèle de vol prévu : JSBSim (GDExtension).
Godot 4.5, GDScript, rendu mobile, paysage, cible Galaxy S25 Ultra. Le joueur parle français : réponses, commentaires et docs en français.

## Façon de travailler
- Applique la skill `ponytail` sur toute tâche de code : plus petit changement qui règle le problème.
- Aucun code sans cahier d'étape validé par le joueur (`docs/ETAPEx.md`, limité à l'étape).
- Ne lis que les fichiers utiles à la tâche. Commence par le plan ci-dessous, pas par une exploration du dépôt.
- Ne lis jamais les données de décor (tuiles, images, altitudes, OSM) : passe par les scripts de `tools/` et leurs résumés.
- Réponses courtes : ce qui a changé et comment le tester, sans récapitulatif des étapes.
- Mets à jour `docs/A_CORRIGER.md` quand un défaut connu est corrigé ou découvert.

## Architecture
- Simulation (vol, météo) séparée de l'affichage ; valeurs de réglage dans des fichiers de données, pas dans le code.
- Les données de décor sont préparées hors du jeu (scripts Python dans `tools/`, lancés par GitHub Actions), jamais sur le téléphone.
- Décor en tuiles chargées autour de l'avion, avec niveaux de détail ; monde recentré sur l'avion (floating origin).

## Plan du code
- `reglages.json` : zone, adresse des données, brouillard, niveaux de détail, réglages de la caméra.
- `scripts/main.gd` : scène de l'étape 1 (ciel, soleil, brouillard, texte d'info), enchaîne données → relief → caméra. Scène : `scenes/main.tscn`.
- `scripts/donnees.gd` (`Donnees`) : télécharge l'archive de la zone (release `donnees-<zone>`) une fois, l'extrait dans `user://zones/<zone>/`.
- `scripts/terrain.gd` (`Terrain`) : tuiles de relief (maillage depuis les altitudes, texture orthophoto, 2 niveaux de détail par `visibility_range`), `hauteur(p)`. Repère : x est, z sud, zone centrée sur l'origine.
- `scripts/camera_libre.gd` (`CameraLibre`) : survol au doigt (1 doigt vue, pincer avancer, 2 doigts altitude).
- `tools/preparer_zone.py` + `tools/zone_<nom>.json` : WMS IGN (Lambert 93) → `data/<nom>.zip` ; lancé par `.github/workflows/donnees.yml`, qui publie la release.

## Ailleurs
- `docs/CONCEPTION.md` : décisions. `docs/ETAPEx.md` : cahiers d'étape (lis seulement celui en cours). `docs/A_CORRIGER.md` : défauts connus.

## Vérification (avant chaque push)
`godot --headless --import --path .` puis `godot --headless --path . -s res://tools/verif.gd` (charge chaque script, compte les erreurs). Godot 4.5 : release GitHub `Godot_v4.5-stable_linux.x86_64.zip`. Ne jamais pousser un script qui ne compile pas.
Le joueur teste sur téléphone : `git pull` puis éditeur Godot Android.
