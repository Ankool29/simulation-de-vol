# Étape 21 — Bimoteur Cessna 310 (à valider)

## Contenu
- **Modèle de vol** : Cessna 310 de JSBSim (bimoteur à pistons, train rentrant, ~180 kt en croisière), fichiers de l'avion, des moteurs et des hélices ajoutés au dépôt (licence LGPL de JSBSim).
- **Choix de l'avion** dans le menu (« Avion : Cessna 172 / Cessna 310 »), gardé d'une partie à l'autre ; changement au sol seulement (l'avion repart au seuil de la piste).
- **Modèle 3D** fait en code comme le 172 : aile basse, deux moteurs en nacelles avec hélices, réservoirs en bout d'aile, nez allongé, dérive en flèche ; gouvernes, volets, train et hélices animés ; 4 livrées.
- **Commandes** : une manette de gaz pour les deux moteurs (mélange et pas d'hélice automatiques), nouveau bouton « Train » (sorti/rentré, avec alerte si on approche train rentré), volets par crans.
- **Instruments** : indication du train (vert sorti, rouge en transit) et des deux régimes moteur.
- **Aides au pilotage** réglées pour le 310 (valeurs dans reglages.json, par avion).
- **Missions** : le 310 emporte jusqu'à 5 passagers ; missions plus longues et mieux payées quand on vole en 310.

## Hors étape
Panne moteur, gestion séparée des deux moteurs, carburant (étape suivante possible).

## Critères de réussite
- Décollage, montée train rentré, croisière vers 170-180 kt, approche et atterrissage train sorti à Brest ou Rennes.
- Changement d'avion depuis le menu sans redémarrer le jeu.
- Toujours 60 images/s.
