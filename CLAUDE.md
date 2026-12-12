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
- `reglages.json` : zone, adresse des données, brouillard, niveaux de détail, caméras, avion (départ, aides).
- `scripts/main.gd` : scène (ciel, soleil, brouillard, texte d'info), enchaîne données → relief → décor → caméra. Scène : `scenes/main.tscn`.
- `scripts/donnees.gd` (`Donnees`) : télécharge l'archive de la zone (release `donnees-<zone>`), l'extrait dans `user://zones/<zone>/`, la retélécharge si `version` d'index.json < `version_donnees` des réglages.
- `scripts/terrain.gd` (`Terrain`) : relief ; de près sous-tuiles de 640 m (photo 2 m, remplacée par la photo 50 cm chargée en tâche de fond dans `rayon_hd`), de loin une maille allégée par tuile ; `hauteur(p)`. Repère : x est, z sud, zone centrée sur l'origine.
- `scripts/decor.gd` (`Decor`) : bâtiments (glb par tuile ; toits à deux pans faits dans les données ; fenêtres, teintes et fondu lointain dans `shaders/batiment.gdshader`), arbres par sous-tuile en deux niveaux de détail (même tampon MultiMesh, modèle détaillé à moins de `distance_arbres_detail`), repères VFR ; tous les modèles générés en code.
- `scripts/camera_libre.gd` (`CameraLibre`) : survol au doigt (1 doigt vue, pincer avancer, 2 doigts altitude).
- `scripts/avion.gd` (`Avion`) : pilote JSBSim (`JSBSimFDM`) ; `commandes` -> propriétés JSBSim, état -> position/attitude (origine = centre de gravité), sol transmis à JSBSim, crash, aides (roulage, stabilisateur de roulis). Modèle de Cessna généré en code. Dans ce modèle, gouvernail positif = nez à gauche (signe inversé à l'écriture).
- `scripts/geo.gd` (`Geo`) : lat/lon -> Lambert 93 -> coordonnées du jeu (double précision), convergence des méridiens.
- `scripts/commandes.gd` (`Commandes`), `scripts/instruments.gd` (`Instruments`), `scripts/camera_avion.gd` (`CameraAvion`, poursuite/cockpit).
- `extension/` (sources C++, ignoré par Godot via `.gdignore`) -> `bin/libvol.*.so` (compilés par la CI, enregistrés dans le dépôt), déclarés dans `vol.gdextension`. `jsbsim/` : fichiers XML de l'avion (copiés vers `user://jsbsim` au lancement ; sorties CSV/réseau retirées de `c172x.xml`).
- Test de vol sans écran : `godot --headless --fixed-fps 60 -s <script>` qui instancie `scenes/main.tscn` et pilote `_avion.commandes`.
- `tools/preparer_zone.py` + `tools/zone_<nom>.json` : WMS (photos, relief) et WFS BD TOPO (bâtiments, végétation, repères) de l'IGN → `data/<nom>.zip` (format décrit en tête du script) ; lancé par `.github/workflows/donnees.yml`, qui publie la release. Changer le format = augmenter `version` dans la zone et `version_donnees` dans les réglages.
- Rendu testable ici sans téléphone : Xvfb + lavapipe (`VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run godot --rendering-driver vulkan -s <script de capture>`), données extraites dans `~/.local/share/godot/app_userdata/Simulation de vol/zones/`.

## Ailleurs
- `docs/CONCEPTION.md` : décisions. `docs/ETAPEx.md` : cahiers d'étape (lis seulement celui en cours). `docs/A_CORRIGER.md` : défauts connus.

## Vérification (avant chaque push)
`godot --headless --import --path .` puis `godot --headless --path . -s res://tools/verif.gd` (charge chaque script, compte les erreurs). Godot 4.5 : release GitHub `Godot_v4.5-stable_linux.x86_64.zip`. Ne jamais pousser un script qui ne compile pas.
Le joueur teste sur téléphone : `git pull` puis éditeur Godot Android.
