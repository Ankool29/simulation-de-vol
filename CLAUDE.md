# Simulation de vol — notes pour Claude

Simulateur de vol à vue pour Android : relief, routes, forêts, bâtiments et repères réels (données IGN et OpenStreetMap), en commençant par une seule région.
Cœur du projet : un décor exact pour naviguer à vue, pas du photo-réalisme. Modèle de vol prévu : JSBSim (GDExtension).
Godot 4.8, GDScript, rendu mobile, paysage, cible Galaxy S25 Ultra. Le joueur parle français : réponses, commentaires et docs en français.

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
- `reglages.json` : adresse et version des données (`donnees`), chargement des blocs (`carte` : rayons, lod, décor), départ (`depart`, code OACI), brouillard, caméras, avion (aides), météo.
- `scripts/main.gd` : monde 3D dans un SubViewport réduit (`rendu.reduction`, agrandi sans lissage = rendu pixelisé), interface pleine résolution par-dessus (ligne d'info, bulle de messages) ; enchaîne aperçu → carte → départ (attend le bloc) → avion ; aérodrome de départ (bouton Départ), station METAR la plus proche. Scène : `scenes/main.tscn`.
- `scripts/ambiance.gd` (`Ambiance`) : soleil réel (heure du téléphone ou heure choisie), couleurs ciel/brouillard/lumière, paramètre global de shader `nuit` (déclaré dans project.godot) et `Ambiance.nuit_globale`.
- `scripts/meteo.gd` (`Meteo`) : METAR réel (aviationweather.gov, `meteo.oaci`), secours Open-Meteo, temps choisis ; `etat` (vent, visibilité, couches en octas/base ft sol, pluie), `resume()`, signal `changee`.
- `scripts/nuages.gd` (`Nuages`) : cumulus MultiMesh (`shaders/nuage.gdshader`, dérive au vent enroulée sur `champ`) et couches BKN/OVC (`shaders/nuage_couche.gdshader`) ; possède la densité du brouillard (visibilité, intérieur des couches). `scripts/pluie.gd` (`Pluie`) + `shaders/pluie3d.gdshader` : gouttes 3D autour de la caméra, étirées selon la vitesse relative. Vent transmis à JSBSim dans `Avion` (`vent`).
- `scripts/piste.gd` (`Piste`) : piste dessinée (bande sur le relief, marquages `shaders/piste.gdshader`, balisage) ; `Piste.feux()` et `shaders/lumiere.gdshader` : points lumineux de taille fixe à l'écran.
- `scripts/donnees.gd` (`Donnees`) : file de téléchargements (release `donnees-finistere` : `apercu`, `b_<bx>_<by>`), extraits dans `user://finistere/<nom>/`, retéléchargés si `version` d'index.json < `donnees.version`.
- `scripts/carte.gd` (`Carte`) : grille du Finistère ; aperçu global (relief 65², carte 256 px par bloc) toujours affiché ; blocs détaillés (Terrain + Decor + pistes) demandés dans `rayon_charge`, construits en tâche de fond, libérés au-delà de `rayon_libere` ; `hauteur_lisse(p)` (détail ou aperçu), `centre_x/centre_y` (centre de la grille en Lambert 93). Remplace l'ancien terrain unique : `Avion`, `Piste`, `CameraLibre` reçoivent la `Carte`.
- `donnees/aerodromes_finistere.json` : aérodromes et pistes (OurAirports : extrémités a/b, cap vrai, largeur), drapeau `metar`.
- `scripts/terrain.gd` (`Terrain`) : relief d'un bloc (nœud placé au centre du bloc) texturé par la carte du sol en aplats (`sol/s_i_j.png`, filtrage au plus proche) ; de près sous-tuiles de 640 m, de loin une maille allégée par tuile ; (photos 50 cm seulement avec les données ≤ v4) ; `hauteur(p)`. Repère : x est, z sud, zone centrée sur l'origine.
- `scripts/trafic.gd` (`Trafic`, un par bloc) : voitures (morceaux de route ≤ 2 km, animés à moins de `trafic.portee_voitures`, plus serrées près des lampadaires) et TER en allers-retours sur les voies principales, depuis `reseau.json` ; phares, feux et fenêtres en points lumineux la nuit.
- `shaders/sol.gdshader` : sol des tuiles ; sillons orientés dans les cultures (orientation dans l'alpha de la palette de la carte du sol), taches dans les prairies.
- `scripts/carte_nav.gd` (`CarteNav`) : carte de navigation (bouton Carte : plein écran, zoom, destination ; bouton Mini-carte) sur le fond de l'aperçu, avec `carte.json` de l'aperçu (villes, repères) ; `texte_destination()` pour la ligne d'info. L'aperçu a sa propre version (`donnees.version_apercu`, `APERCU_VERSION` dans finistere.py).
- `scripts/missions.gd` (`Missions`) : bouton Missions au sol (passagers, colis, vol photo vers les autres aérodromes), charge écrite dans JSBSim (`Avion.charger`), toucher noté (signal `Avion.touche`), paiement ; argent et aérodrome courant dans `user://partie.json` (départ suivant).
- `scripts/bandeau.gd` (`Bandeau`) : haut de l'écran en vol (carte de mission ou destination, bandeau météo d'une ligne avec vent de face/arrière, étiquette de destination projetée dans le décor). `Commandes` : une rangée Menu · Vue · Carte · Libre · Masquer au-dessus des instruments, menu pour le reste, volets près des gaz.
- `scripts/aerodrome.gd` (`Aerodrome`, un par aérodrome, construit avec le bloc qui le contient) : voies de circulation et aires (`donnees/aerodromes_osm.json`, OpenStreetMap via `tools/aerodromes_osm.py` / workflow `osm.yml`), balisage bleu, avions garés, manche à air (`Aerodrome.vent`). `Piste` : rampe d'approche séquentielle et PAPI sur les pistes ≥ 1 500 m. `CameraAvion` : poursuite / cockpit / orbite (touchers transmis par `Commandes`, double toucher = poursuite).
- `scripts/mer.gd` (`Mer`) : phares de `donnees/mer.json` (éclats, pinceau tournant la nuit, tour si en mer), ferries sur leurs lignes, voiliers et pêche près des côtes (eau lue sur l'image de l'aperçu de `CarteNav`), sillages, feux. Mer animée (vagues, moutons selon `vent_kt`, écume des côtes) dans `shaders/sol.gdshader` (globales `vent_kt`, `couverture`).
- `scripts/routes.gd` (`Routes`, un par bloc) : chaussées en relief depuis `routes.bin` (largeur réelle, teinte par classe, marquages dans `shaders/route.gdshader`), taches de lumière sous les lampadaires (`shaders/flaque_lumiere.gdshader`). Lumière (`reglages.lumiere`) : ombres du soleil de près, halo (glow, points lumineux > 1), heure dorée dans `Ambiance.CLES`, brume de vallée (fog_height) le matin.
- `scripts/modele_avion.gd` (`ModeleAvion`) : Cessna 172 en code (fuselage par sections, aile haute, ailerons/volets/profondeur/gouvernail animés depuis les positions JSBSim, hélice pales puis disque, carénages), 4 livrées (bouton Livrée du menu, `user://livree.txt`). Fuselage lissé (vitres et portes peintes par facette, `PEINTURE_*`), ailes profilées (`PROFIL`), pales vrillées, antennes, Pitot, feux ; vue cockpit (`COCKPITS` : œil, tableau ; `vue_cockpit()`, `tableau()` appelé par `Avion` ; cadrans dessinés par `shaders/instrument.gdshader` avec paramètres d'instance).
- Sauvegardes (`main.gd`) : `user://sauvegardes.json` (emplacements 1-3 et « auto » à la fermeture), `Avion.etat_sauvegarde()/restaurer()`, `Missions.etat()/restaurer()` ; reprise après chargement du bloc (`_reprise` dans `_depart_pret`). `scripts/liste.gd` (`Liste`) : panneau de choix (départs aérodrome puis seuil de piste, sauvegardes).
- Avions : `Avion.TYPES` (c172x, c310), type gardé dans `user://avion.txt`, réglages communs `reglages.avion` complétés par `reglages.avions[type]` ; c310 (JSBSim 1.3.3, `jsbsim/aircraft/c310`) : deux moteurs démarrés au démarreur puis coupé, train `gear/gear-cmd-norm` (bouton Train, alerte train rentré), modèle 3D `ModeleAvion._c310`.
- `scripts/decor.gd` (`Decor`) : bâtiments (glb par tuile ; toits à deux pans faits dans les données ; fenêtres, teintes et fondu lointain dans `shaders/batiment.gdshader`), arbres compacts par sous-tuile en deux niveaux de détail (tampon MultiMesh construit au chargement), lampadaires, repères VFR ; tous les modèles générés en code.
- `scripts/camera_libre.gd` (`CameraLibre`) : survol au doigt (1 doigt vue, pincer avancer, 2 doigts altitude).
- `scripts/avion.gd` (`Avion`) : pilote JSBSim (`JSBSimFDM`) ; `commandes` -> propriétés JSBSim, état -> position/attitude (origine = centre de gravité), sol transmis à JSBSim, crash, aides (commande d'inclinaison et de vitesse de tangage par PID, conjugaison, tenue d'axe et freinage différentiel au sol). Modèle de Cessna généré en code. Dans ce modèle, gouvernail positif = nez à gauche (signe inversé à l'écriture).
- `scripts/geo.gd` (`Geo`) : lat/lon -> Lambert 93 -> coordonnées du jeu (double précision), convergence des méridiens.
- `scripts/commandes.gd` (`Commandes`), `scripts/instruments.gd` (`Instruments`, bande d'instruments style Pocket Pilots, `police_fixe()`), `scripts/camera_avion.gd` (`CameraAvion`, poursuite/cockpit).
- `extension/` (sources C++, ignoré par Godot via `.gdignore`) -> `bin/libvol.*.so` (compilés par la CI, enregistrés dans le dépôt), déclarés dans `vol.gdextension`. `jsbsim/` : fichiers XML de l'avion (copiés vers `user://jsbsim` au lancement ; sorties CSV/réseau retirées de `c172x.xml`).
- Test de vol sans écran : `godot --headless --fixed-fps 60 -s <script>` qui instancie `scenes/main.tscn` et pilote `_avion.commandes`.
- `tools/finistere.py` + `tools/finistere.json` (grille alignée sur 10 240 m) : `plan` (blocs terrestres d'après ADMIN EXPRESS), `blocs <lot>` (appelle `preparer_zone.preparer` par bloc), `apercu` ; workflows `finistere.yml` (tout, lots parallèles ; déclenché en modifiant tools/finistere.json) et `apercu.yml` (relancé en modifiant tools/apercu.txt).
- `tools/preparer_zone.py` + `tools/zone_<nom>.json` (réglages communs des blocs ; mer peinte là où le relief n'a pas de donnée) : WMS (relief ; photo 2 m seulement pour la couleur des toits) et WFS BD TOPO + RPG (bâtiments, carte du sol, routes, végétation, repères, lampadaires) de l'IGN → `data/<nom>.zip` (format décrit en tête du script) ; lancé par `.github/workflows/donnees.yml`, qui publie la release. Changer le format = augmenter `version` dans la zone et `version_donnees` dans les réglages.
- Rendu testable ici sans téléphone : Xvfb + lavapipe (`VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run godot --rendering-driver vulkan -s <script de capture>`), données extraites dans `~/.local/share/godot/app_userdata/Simulation de vol/zones/`.

## Ailleurs
- `docs/CONCEPTION.md` : décisions. `docs/ETAPEx.md` : cahiers d'étape (lis seulement celui en cours). `docs/A_CORRIGER.md` : défauts connus.

## Vérification (avant chaque push)
`godot --headless --import --path .` puis `godot --headless --path . -s res://tools/verif.gd` (charge chaque script, compte les erreurs). Godot 4.8 : release GitHub `Godot_v4.8-stable_linux.x86_64.zip`. Ne jamais pousser un script qui ne compile pas.
Le joueur teste sur téléphone : `jeu simulation-de-vol` puis éditeur Godot Android (4.8), ou l'APK (workflow `apk.yml`, release `latest`, commande Termux `apk-vol`, `export_presets.cfg` ; clé de signature dans le secret ANDROID_KEYSTORE_B64, jamais dans le dépôt).
