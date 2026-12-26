# À corriger

- Étape 1 : petites fissures possibles entre une tuile détaillée et une tuile lointaine voisine (pas de jupe ni de raccord entre niveaux de détail).
- Étape 1 : normales un peu approximatives sur les bords de tuile (léger trait d'éclairage possible).
- Étape 2 : photos fines non compressées en mémoire vidéo (environ 9 Mo chacune, une vingtaine chargées) : à surveiller.
- Étape 3 : les maisons dont l'usage BD TOPO est « Indifférencié » (8 248) restent à toit plat : à inclure au prochain changement de données.
- Étape 3 : toits à deux pans seulement pour les maisons presque rectangulaires (les autres restent plates) ; emprise remplacée par son rectangle.
- Étape 3 : fenêtres aussi sur les pignons, parfois coupées.
- Étape 2 : lignes électriques à 22 m du sol, sans flèche entre pylônes.
- Étape 2 : arbres posés à l'altitude interpolée, peuvent flotter ou s'enfoncer légèrement sur les pentes.
- Étape 4 : l'aide au roulage oscille de quelques degrés pendant l'accélération (gain à régler après essais).
- Étape 4 : pas de collision avec bâtiments ni arbres ; un crash ramène toujours au départ.
- Étape 4 : les fichiers .xml de jsbsim/ devront être ajoutés au filtre d'export pour un APK.
- Étape 4 (corrigé) : virage à droite en tirant le manche et dérive de cap manche lâché (dérapage dû à l'hélice) : conjugaison automatique au palonnier en vol.
- Étape 4 (corrigé) : profondeur inversée sur le manche tactile.
- Étape 5 : pas de numéros peints sur la piste (09/27).
- Étape 5 : heures prédéfinies fixes (9 h, 13 h, 17 h 15, 21 h) quelle que soit la saison.
- Étape 5 : un seul aérodrome dessiné (Quimper) ; les pistes BD TOPO apparaissent seulement en aplat sur la carte.
- Étape 4 : léger à-coup d'inclinaison (environ 5°) au moment où les roues quittent le sol.
- Étape 4 : roue avant du c172x portée de 10° à 30° de braquage (modifié dans jsbsim/aircraft/c172x/c172x.xml).
- Étape 6 : vérifié avec un bulletin d'exemple seulement (le réseau est fermé ici vers aviationweather.gov et Open-Meteo) : à confirmer sur le téléphone.
- Étape 6 : dessus des couches couvertes assez uniforme (pas de relief de nuages).
- Étape 7 : fermer le jeu pendant la construction d'un bloc peut bloquer la fermeture (sans effet avec le bouton Stop de l'éditeur Android).
- Étape 7 : aperçu lointain grossier (40 m/pixel) ; transition visible quand un bloc détaillé apparaît.
- Étape 7 : pistes dessinées seulement quand le bloc de leur seuil est chargé.

## Étape 8
- Corrigé (étape 14) : chute d images/s par mauvais temps (nuages allégés, reconstruits seulement si la météo change, qualité automatique).
- Trains pas encore vus en jeu par le joueur (présents dans les données : 74 voies principales).

## Étape 9
- Légende des symboles ajoutée à la carte plein écran (demande du joueur).

## Étapes 11-12
- Corrigé : au sol, un vent arrière plus fort que la vitesse de l avion soulevait la queue et retournait l avion (tables aéro JSBSim sans écoulement inversé) ; le vent arrière est écrêté au sol.
- Corrigé : jambe de train avant trop souple (piqué de 10° au freinage) : ressort 1800 -> 5400 lbs/ft.
- Crash si vario < -1100 ft/min au toucher (au lieu de -900).

## Étape 19
- Corrigé : plantage à la reprise d un vol sauvegardé avec une mission en cours.
- Le projet est vérifié en Godot 4.8 (comme l'éditeur du joueur).

## Étape 23
- Léger à-coup isolé au décollage (signalé, pas gênant) : probablement un bloc qui arrive à ce moment-là ; à surveiller.

## Étape 25
- En Réaliste, sans palonnier, l'avion dérive d'environ 30° au roulage et s'incline à ~35° à droite après le décollage : à doser au palonnier (couple de l'hélice du modèle JSBSim, qui tire à droite).
- Réglages de turbulence et de stabilité choisis sans essai sur le téléphone : à ajuster.
- Baisses d'images la nuit à l'arrivée des blocs lointains : le trafic (voitures, phares) et les routes (taches de lumière) étaient ajoutés d'un coup ; maintenant par morceaux comme le décor. À confirmer sur le téléphone.
- Corrigé : le doigt qui ouvrait la liste des missions ou des départs choisissait l'élément sous lui en se relevant.

## Étape 29
- Phares, ferries et bateaux : Bretagne seulement (donnees/mer.json).
- Repères du carnet de route : seulement ceux des tuiles déjà chargées (une route longue vers une région pas encore survolée en a moins).
- Corrigé : mer « trouée » loin des côtes (mer plate terne à côté du reflet du soleil des blocs) : même teinte et même reflet ; fond de carte en mer hors des tuiles (au lieu d'un rectangle gris).
- Corrigé : grandes bandes concentriques sur la mer (paliers de couleur sur un dégradé doux) : tramage ordonné (`rendu.tramage`).

## Étape 30
- Corrigé : la piste dessinée n'a jamais été visible (faces tournées vers le bas, éliminées) ; on ne voyait que la piste peinte sur la carte du sol.
- Prolongements à chevrons ajoutés sur toutes les pistes revêtues ≥ 1 500 m, sans vérifier la place réelle au bout.
- Le workflow France sort en échec sur le lot vide quand aucun bloc n'est à préparer (sans conséquence).

## Étape 31
- Paris : blocs très denses (jusqu'à 69 Mo contre ~7 Mo en Bretagne) : fluidité, mémoire et temps de téléchargement à vérifier sur téléphone.
- Pays voisins : relief présent sur une partie seulement des blocs à cheval sur la frontière (falaise à 0 m côté espagnol au bloc 82,64), mer plate au-delà. Pic aberrant de 4 900 m au même endroit (bord sans donnée mal interpolé) : fausse montagne, altitude de route trop haute autour.
- Corrigé : tache sombre dans le ciel au crépuscule (soleil dessiné avec la faible lumière du décor) : lumière à part pour le disque (`Ambiance._disque`), cachée sous l'horizon.
- Corrigé : ligne météo coupée en portrait avec les images/s : mesures sur une seconde ligne, police réduite si besoin.
- Corrigé : crash en roulant vers le bas d'un altiport (vitesse verticale comptée sans la pente) : `Avion._vario_sol()`.
- Altiports : l'avion reste horizontal sur une piste en pente (JSBSim voit un sol plat sous lui) et rebondit un peu en descendant la piste ; messages « Décollage / Toucher » répétés.
- Corrigé : altitude de croisière fixe (2 500 ft) même en montagne : `Route._alt_sure()` (relief maximal à 1 km de chaque côté + 1 000 ft, `relief_max.bin` dans `france`), point « Début de descente ».
- Corrigé : bande sombre à l'horizon vu de haut (bas du ciel trop vite sombre : `ground_curve`).
- À confirmer sur téléphone : pixels noirs isolés sur les forêts lointaines (calcul du reflet des arbres supposé invalide) : reflet retiré, et pixel noir remplacé par son voisin dans `paliers.gdshader`.

## Étape 32
- Corrigé : moteur du 172 étouffé en altitude (mélange plein riche) : mélange réglé sur la densité de l'air (`Avion`).
- Corrigé : téléchargement raté jamais retenté : `Donnees._rate()` (essais espacés de 5 à 120 s, ancienne version gardée s'il y en a une) ; blocage détecté après 20 s sans données.
- Corrigé : records de rallye liés à l'origine du jeu (clé en Lambert 93 ; les anciens records ne sont pas repris).
- Corrigé : un phare de plus à chaque changement d'avion ; blocs non affichés gardés en mémoire au rechargement ; météo de secours demandée au départ et non près de l'avion.
- Corrigé : décompression des archives, image et lieux des tuiles de carte, maillages de l'aperçu : en tâche de fond.
