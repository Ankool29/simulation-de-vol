# Documentation des avions (référence pour les modèles 3D)

Origine des modèles du jeu : centre de gravité (CG) du modèle JSBSim ; avant = -Z, haut = +Y, mètres.
Les positions des roues viennent des fichiers JSBSim (`<contact>`), qui font foi pour le vol : le dessin doit les suivre.

## Cessna 172 (JSBSim c172x)
| Mesure | Réel / JSBSim | Modèle actuel |
|---|---|---|
| Envergure | 11,00 m (36 ft 1 in) | 11,0 m ✔ |
| Longueur | 8,28 m (27 ft 2 in) | ~8,2 m ✔ |
| Hauteur (avec feu à éclats) | 2,72 m (8 ft 11 in) | ~3,3 m ✘ (dérive trop haute de ~0,6 m) |
| Empennage horizontal | 3,4 m | 3,5 m ≈ |
| Voie (écart des roues principales) | 2,55 m (JSBSim ±50,25 in) | 2,44 m ✘ |
| Empattement (roue avant → principales) | 1,65 m (65 in) | 2,4 m ✘ (roue avant trop en avant, sous le capot) |
| Roues principales / CG | 0,44 m en arrière, 1,40 m dessous | 0,40 / 1,32 ≈ |
| Roue avant / CG | 1,22 m en avant | 2,0 m ✘ |
| Hélice | 1,90 m, 2 pales | 1,90 m ✔ |
| Largeur de cabine (intérieur) | 1,00 m | fuselage 1,12 m ✔ |
| Surface alaire | 16,2 m² (corde ~1,63 m à l'emplanture, ~1,13 m au bout) | corde 1,57 m, saumon 1,25 m ≈ |
Silhouette : aile haute à haubans, dièdre ~1,7°, partie centrale droite puis panneaux effilés ; deux vitres latérales et lunette arrière arrondie (Omni-Vision) ; dérive en flèche avec raccord dorsal ; train à jambes tubulaires inclinées, carénages de roues.

## Cessna 310 (JSBSim c310 : moteurs IO-470, hélices bipales)
Les IO-470 correspondent aux 310 « nez court » (G à Q, 1962-1974), avec réservoirs de bout d'aile relevés (« Stabila-Tip ») ; les 310R (1975) ont un nez allongé, des moteurs IO-520 et des tripales.
| Mesure | Réel / JSBSim | Modèle actuel |
|---|---|---|
| Envergure (réservoirs compris) | 11,25 m (36 ft 11 in) | ~11,7 m ✘ |
| Longueur | 8,92 m (T310P, nez court) ; 9,74 m (310R) | ~10,0 m ✘ |
| Hauteur | 3,02 m (T310P) à 3,25 m (310R) | ~3,9 m ✘ |
| Voie | 3,60 m (JSBSim ±70,8 in) | 3,90 m ✘ |
| Empattement | 2,82 m | 3,3 m ✘ |
| Roue avant / CG | 2,70 m en avant | 3,0 m ✘ |
| Roues / CG | 1,00 m dessous | 1,58 m ✘ (roues enfoncées d'environ 0,5 m dans le sol) |
| Hélices | 1,98 m (78 in) | 1,90 m ≈ |
| Largeur de cabine (intérieur) | 1,23 m (48,5 in) | fuselage 1,30 m ✔ |
| Surface alaire | 16,6 m² | ≈ |
Silhouette : aile basse, nacelles moteurs longues qui dépassent derrière l'aile, réservoirs de bout d'aile en fuseau relevés vers le haut, dérive en flèche, train rentrant dans les nacelles (principales vers l'intérieur) et dans le nez.

## Robin DR400/180 (modèle Blender, pas encore dans le jeu)
Fichiers : `tools/modeles/dr400/` (`dr400.py` reconstruit `dr400.blend` et `dr400.glb` : `pip install bpy` puis `python3 dr400.py`). Dossier ignoré par Godot (`.gdignore`) : copier le `.glb` ailleurs pour le brancher.
| Mesure | Réel | Modèle |
|---|---|---|
| Envergure / longueur / hauteur | 8,72 / 6,96 / 2,23 m | 8,72 / 6,95 / 2,21 m |
| Voie / empattement | 2,58 / 1,65 m | 2,48 / 1,55 m (contacts JSBSim) |
| Hélice | 1,93 m | 1,93 m |
- 6 206 triangles (172 : 5 926). Origine au CG à vide, sol à y = -0,93, avant = -Z.
- Pièces mobiles, repos à rotation nulle : `volet_g/d`, `aileron_g/d`, `profondeur` (monobloc) en `rotation.x` ; `direction` en `rotation.y` ; `helice` en `rotation.z`. Volets réels : 15° et 60° (30° au plus dans `animer()` aujourd'hui).
- Matières : `base`, `bande`, `bande2` (livrées), `vitre`, `sombre`, `metal`, `pale`, feux.
- À faire : cockpit, disque d'hélice, immatriculation. Corde au saumon (1,18 m) calculée pour retrouver 14,2 m², à confirmer sur un plan.

## Cessna 172 et 310 refaits sous Blender (étape 32, à valider sur images avant d'entrer dans le jeu)
`tools/modeles/c172/c172.py`, `tools/modeles/c310/c310.py` (outils partagés : `commun.py`) : `pip install bpy` puis `python3 c172.py` → `.blend` + `.glb`.
| | Envergure | Longueur | Hauteur | Triangles | Pièces |
|---|---|---|---|---|---|
| 172 | 11,01 m | 8,28 m | 2,77 m | 5 558 | 16 |
| 310 | 11,32 m | 8,92 m | 3,01 m | 6 304 | 24 |
- Mêmes noms de pièces et de matières que le DR400 ; 310 : `helice_g/d`, `volet_int_g/d` (entre fuselage et nacelle), `train_avant/gauche/droit` (pivot en haut de la jambe).
- 310 : envergure du plan fixe (5,16 m) à confirmer sur un plan.

## Sources
- Fiche de certification EASA / CAA du 172 (envergure 10,998 m, longueur 8,205 m, hélice 75 in).
- AOPA, Plane & Pilot, dimensions.com (172 : 8,28 m, 11 m, 2,72 m, empennage 3,4 m, voie 2,54 m) ; Cessna (empattement 65 in).
- RocketRoute, GCC Ports, Plane & Pilot (310R : 11,25 m, 9,74 m, 3,25 m, hélices 78 in ; T310P : 8,92 m, 3,02 m) ; Wikipédia, AvWeb, Pilots of America (Stabila-Tip depuis le 310G, IO-470 en bipale).
- Fichiers JSBSim du dépôt (positions des roues et du CG).
