# Étape 4 — L'avion (validée)

## Contenu
- Modèle de vol JSBSim 1.3.3 (Cessna 172, `c172x`) dans une extension Godot maison (`extension/`, classe `JSBSimFDM`) : JSBSim et la bibliothèque C++ liés statiquement dans une seule `.so` (l'éditeur Android ne copie que ce fichier). Compilée pour Android arm64 et Linux x86_64 par `.github/workflows/extension.yml`, enregistrée dans `bin/`.
- Départ sur la piste 09 de Quimper-Pluguffan (seuil AIP 47°58'32.39"N 004°11'07.2"W, axe vrai ≈ 093°), moteur tournant.
- Commandes tactiles multi-doigts : manche (rappel au neutre), gaz, palonnier, freins, trim, volets 0/10/20/30°.
- Vues poursuite et cockpit, quatre instruments 2D ; caméra libre par bouton (simulation en pause).
- Sol : altitude interpolée du relief transmise à JSBSim à chaque pas ; crash (choc, inclinaison, enfoncement) -> retour au départ.
- Aides pour l'écran tactile (réglables dans `reglages.json`, `aide_pilotage` etc.) : manche avec zone morte et courbe `expo` ; en vol, le manche commande une inclinaison (jusqu'à `inclinaison_max`, lâché = ailes à plat) et une vitesse de tangage (lâché = assiette tenue, ±`assiette_max`, protection décrochage) ; conjugaison automatique au palonnier ; au sol, tenue d'axe palonnier relâché, roue avant braquant à 30° et freinage différentiel sous `freinage_diff_kt`.

## Hors étape
Météo, vent, radio, navigation, autres avions, cockpit 3D, collisions avec bâtiments et arbres.

## Critères de réussite
Décoller, faire un tour de piste au-dessus de Quimper et se poser, à 60 images/s.
