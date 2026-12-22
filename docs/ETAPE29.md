# Étape 29 — Préparer la France entière (terminée)

But : rendre le jeu capable d'afficher toute la France sans perte de fluidité, en testant d'abord avec deux régions voisines (Normandie, Pays de la Loire). La génération de toute la France sera l'étape 30.

## Contenu
- **Origine du monde au départ** : les coordonnées du jeu sont comptées depuis l'aérodrome de départ (et non plus depuis le centre de la Bretagne) ; précision gardée jusqu'à plus de 300 km de vol. Toutes les positions (blocs, aérodromes, routes, missions, mer, carte) passent par ce même centre.
- **Données par région** : une release GitHub par région (`donnees-finistere` gardée pour la Bretagne, `donnees-normandie`…), car une release est limitée à 1 000 fichiers et la France fera environ 6 000 blocs ; un index national dit dans quelle release se trouve chaque bloc ; le jeu télécharge depuis la bonne.
- **Grille nationale** : la même grille de 10 240 m étendue à la France métropolitaine (Corse comprise), blocs terrestres repérés par région (ADMIN EXPRESS).
- **Aperçu en tuiles** : au lieu d'un aperçu unique toujours chargé, des tuiles d'aperçu (4 × 4 blocs) téléchargées et affichées autour de l'avion jusqu'à la distance de visibilité.
- **Carte de navigation** : un fond national léger (1 pixel = 500 m) pour voir toute la France, et le détail actuel autour de l'avion ; villes, repères et routes principales chargés par tuile.
- **Aérodromes** : tous ceux de France (OurAirports), avec pistes et voies de circulation (OpenStreetMap), chargés par région.
- **Départ** : liste des aérodromes groupée par région.
- **Test** : Normandie et Pays de la Loire générées et jouables à la suite de la Bretagne (vol Quimper → Caen ou Nantes sans coupure).

## Hors étape
- Génération de toute la France (étape 30), phares et ferries hors Bretagne, missions spécifiques aux nouvelles régions.

## Critères de réussite
- Même fluidité qu'aujourd'hui en Bretagne ; pas de tremblement de l'avion loin du départ.
- Passage d'une région à l'autre en vol sans écran de chargement ni trou dans le décor.
- Stockage sur le téléphone toujours limité par le cache (2 Go).
