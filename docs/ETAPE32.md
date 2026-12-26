# Étape 32 — Code plus solide et avions remodelés (à valider)

But : supprimer les défauts et les à-coups trouvés par l'audit du 26/12/2026, puis refaire les deux avions au niveau du DR400 modélisé sous Blender.

## A. Défauts à corriger
- **Moteur du Cessna 172 en altitude** : mélange air-essence bloqué sur « plein riche ». Mesuré plein gaz : 950 ft/min à 3 000 ft, mais −176 à 9 000 ft et moteur éteint à 12 500 ft. Mélange réglé automatiquement selon l'altitude (attendu : environ +650 à 9 000 ft, +500 à 12 500 ft). Le 310, dont le modèle se règle seul, ne change pas.
- **Téléchargement raté jamais retenté** : un bloc perdu à cause du réseau laisse un trou jusqu'au redémarrage. Nouvel essai automatique, de plus en plus espacé. Sans réseau, l'ancien index déjà sur le téléphone sert quand même.
- **Records de rallye perdus** : la clé dépend de l'origine du jeu, qui change selon l'aérodrome de départ depuis l'étape 29. Clé en coordonnées fixes.
- **Phare en double** : chaque changement d'avion ajoute un phare sans enlever l'ancien (de nuit, il coûte cher).
- **Mémoire** : au rechargement de la scène (départ lointain), les blocs pas encore affichés ne sont pas libérés.
- **Météo de secours** (Open-Meteo) : demandée pour l'aérodrome de départ au lieu de la station proche de l'avion.

## B. À-coups en vol
- **Décompression des blocs** sur le fil principal : 0,56 s de gel mesuré ici pour un bloc du centre de Paris (plus long sur téléphone). En tâche de fond.
- **Tuile de carte** : 68 ms en moyenne, jusqu'à 449 ms, et de plus en plus lent au fil du vol (villes retriées en entier à chaque tuile). Lecture et image en tâche de fond, tri seulement des nouvelles villes.
- **Maille lointaine** : 4 ms par image pendant l'arrivée d'une tuile. En tâche de fond.

## C. Avions
- **Cessna 172 et Cessna 310 refaits sous Blender par script**, comme le DR400 (`tools/modeles/`), exportés en `.glb` : même style simple, pas plus de réalisme.
- Défauts visés sur le 172 : aile qui flotte au-dessus de la cabine, nez tombant, carénages de roues en œuf, pare-brise mal raccordé. Sur le 310 : nacelles en ballon, train en boîtes, nez et pare-brise sans forme, aile mal raccordée au fuselage.
- Formes et cotes d'après `docs/AVIONS.md`, complétées par des plans trois vues ; roues aux points de contact JSBSim.
- Gardés : 4 livrées, immatriculation, gouvernes et train animés, hélice, vue cockpit.
- Budget : 6 500 triangles au plus par avion (4 800 et 5 600 aujourd'hui) et environ 20 pièces au lieu de 53 et 63, donc moins d'appels de dessin.

## Hors étape
- Le DR400 comme avion pilotable (modèle de vol, cockpit, réglages) : bon candidat pour l'étape suivante.
- Découpage de `main.gd`, pays voisins, avion incliné sur piste en pente.

## Critères de réussite
- Le 172 monte encore à 10 000 ft.
- Réseau coupé puis rétabli en vol : le décor se complète tout seul.
- Pas de gel à l'arrivée d'un bloc à Paris ; mêmes images par seconde qu'avant.
- Avions validés sur images avant d'entrer dans le jeu.
