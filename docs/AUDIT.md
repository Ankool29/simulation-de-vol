# Audit du code (21/12/2026)

## Corrigé tout de suite
- Carnet de route : les repères étaient recalculés à chaque image pendant le défilement (saccades) ; calculés une fois à l'ouverture.
- `avion.gd` : fonctions mortes (`_piece`, `_boite`, `_roue`, reste de l'ancien modèle) supprimées.

## À faire (par ordre d'intérêt)
1. **Pas de vrai « floating origin »** : l'origine du monde est le centre de la grille, pas l'avion. Sans gêne en Bretagne (≤ 170 km du centre), mais au-delà de ~300 km (France), tremblement visible de l'avion et des caméras (flottants 32 bits). À faire avant toute extension.
2. **Données incomplètes silencieuses** : `preparer_zone.py` publie un bloc même si une couche WFS a échoué (« couche indisponible ») → bloc sans bâtiments ou sans haies possible. Il faudrait réessayer puis faire échouer le bloc.
3. **Aperçu chargé en entier** : image et relief de tous les blocs en mémoire (OK pour 347 blocs, pas pour 6 000).
4. **Couplages fragiles** : `Missions` détecte un crash au texte du message (« Crash… ») ; `Route`, `Missions`, `Mer`, `main` lisent les champs privés de `CarteNav` (`_villes`, `_reperes`, `_ads`, `_axes`). Fonctionne, mais casse facilement.
5. **`main.gd` (660 lignes)** fait tout : chargement, sauvegardes, menus, alertes. Découper en `chargement.gd` et `sauvegardes.gd` le rendrait plus sûr à modifier.
6. **Aucun son** : moteur, vent, avertisseur de décrochage, roues (voir étape 25).
7. Nom historique « finistere » (release, dossiers, workflow) alors que la grille couvre la Bretagne : sans effet, mais trompeur.

## Pilotage (constat, voir ETAPE25.md)
- L'aide au pilotage est très forte : le manche commande une vitesse de tangage avec **tenue d'assiette automatique**, l'inclinaison revient à plat seule, le dérapage est annulé, et une **protection anti-décrochage** baisse le nez. L'avion vole presque seul : la vitesse et le compensateur (trim) ne demandent aucune correction.
- Air parfaitement calme (seule la force du vent varie, pas de turbulence ni de rafales verticales).
- Atterrissage jugé seulement sur le vario (crash sous -1 100 ft/min) : pas d'atterrissage dur, de rebond, de toucher de queue, de toucher hors axe ou en crabe, ni de survitesse volets / train.

## France entière, monde entier : faisabilité
- **France métropolitaine : faisable.** Toutes les sources (BD TOPO, RGE ALTI, RPG, BD Haie, ADMIN EXPRESS, OurAirports, METAR) couvrent la France, en Lambert 93 comme aujourd'hui. Ordre de grandeur : ~6 000 blocs × 7 Mo ≈ 40 Go sur GitHub (fichiers < 2 Go : accepté), ~4 à 6 h de calcul GitHub Actions en plusieurs lancements. Le téléphone ne garde que les blocs proches (cache de 2 Go). Préalables : vrai floating origin (point 1), aperçu par régions chargé autour de l'avion (point 3), carte de navigation par tuiles, phares et ferries hors Bretagne. Environ 2 à 3 étapes.
- **Monde entier : pas raisonnable avec ce moteur de données.** Hors de France, plus d'IGN : il faudrait tout refaire avec OpenStreetMap (bâtiments, routes, occupation du sol très inégaux selon les pays) et un relief mondial (Copernicus 30 m), une autre projection (Lambert 93 ne vaut que pour la France), et des téraoctets de données. Possible seulement région par région, avec une qualité bien moindre que la Bretagne actuelle.

# Audit de performance (22/12/2026, étape 28)
Mesures au départ de Quimper (4 blocs) : ~3 000 MultiMesh d'arbres (6 000 la nuit avec les feux des voitures), 550 appels de dessin, ~3 millions de triangles dessinés ; en triangles chargés : arbres et bâtiments ≈ 15 M, relief de l'aperçu ≈ 4,8 M (toute la Bretagne en 65² par bloc), relief détaillé ≈ 2,2 M.
Fait : aperçu en 3 niveaux (65²/33²/17²) et masqué au-delà de 2,5 × la visibilité ; arbres proches allégés (sphères 6×3, troncs 5 faces) et limités à 900 m (au lieu de 1 400) ; arbres lointains regroupés par tuile (16 fois moins de nœuds) ; voitures au-delà de 1,5 km et bateaux au-delà de 8 km animés une image sur 3 / 6 ; mini-carte à 10 Hz ; ligne d'info mise en page seulement si visible ; affichage « Images/s » enrichi (triangles, appels, objets) pour mesurer sur le téléphone.
Restant possible : regrouper les feux des voitures par bloc (un nœud par morceau de route aujourd'hui), réduire le nombre de bâtiments lointains (glb par tuile déjà regroupés).

# Audit du 26/12/2026 (avant l'étape 32)
Tout le code du vol, du chargement, de la carte et des missions relu ; mesures faites sur PC, sans écran (compter plus sur téléphone).
| Constat | Mesure |
|---|---|
| 172 plein gaz, mélange plein riche (3 000 / 9 000 / 12 500 ft) | 950 / −176 / −745 ft/min |
| 172, meilleur mélange essayé (0,85 ou 0,7) à 9 000 / 12 500 ft | 663 / 515 ft/min |
| 310, plein riche (3 000 / 9 000 / 12 500 ft) | 1 688 / 1 127 / 746 ft/min |
| Décompression d'un bloc du centre de Paris (320 fichiers, 30 Mo) | 560 ms sur le fil principal |
| Tuile ajoutée à la carte de navigation (86 tuiles) | 68 ms en moyenne, 449 ms au pire |
| Maille d'aperçu | 4,2 ms chacune |
| Son généré | 10 ms par seconde de son : négligeable |
| Avions : triangles / pièces | 172 : 4 816 / 53 ; 310 : 5 600 / 63 ; DR400 (Blender) : 6 206 / 22 |

Défauts trouvés et plan de correction : `ETAPE32.md`. Toujours valables de l'audit précédent : couplages entre `CarteNav`, `Route` et `Missions`, crash détecté par le texte du message, `main.gd` trop long (807 lignes).
Rendu de contrôle : si Godot plante avec « Illegal instruction », lancer avec `MESA_SHADER_CACHE_DISABLE=true` (cache de shaders d'une autre machine).
