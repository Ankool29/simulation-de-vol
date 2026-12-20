# Étape 14 — 60 images/s par mauvais temps (à valider)

## Contenu
- **Mesurer d'abord** : dans le menu, « Images/s » affiche aussi le temps de rendu et ce qui est actif (nuages, couche, pluie, nombre de blocs). Le joueur compare avec et sans pluie / nuages via le bouton Météo.
- **Nuages** : moins de recouvrement de transparences (cumulus moins nombreux mais plus gros quand le ciel est couvert, pas de cumulus cachés au-dessus d'une couche OVC), bruit de la couche nuageuse calculé une fois dans une texture plutôt qu'à chaque pixel.
- **Pluie** : nombre de gouttes plafonné, gouttes dessinées en un seul lot.
- **Brouillard/visibilité réduite** : ne plus construire ni afficher ce qui est au-delà de la visibilité (rayon de chargement des blocs, arbres, voitures ramenés à la visibilité).
- **Qualité automatique** : si le jeu reste sous 50 images/s plusieurs secondes, il réduit un cran la résolution du monde 3D (pixels un peu plus gros), et la remonte quand ça va mieux. Désactivable dans le menu.

## Hors étape
Nouveaux effets météo, refonte du rendu.

## Critères de réussite
- Pluie, couche nuageuse et vent : 60 images/s (ou 55 au pire) sur le S25 Ultra.
- Aucune différence visible par beau temps.
