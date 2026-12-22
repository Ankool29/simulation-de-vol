# Étape 28 — Interface en icônes et optimisation (à valider)

## Interface
- **Caméra orbite par défaut** au lancement, après un changement de départ et à la reprise (double toucher = poursuite, inchangé).
- **Icônes** dessinées en code, style pixel, à la place des textes des boutons de vol : Menu, Vue (caméra), Carte, Libre (caméra libre), Masquer (œil barré), Trim ▲/▼, palonnier ◀/▶, Freins, Train (roue + flèche, état par la couleur), Volets (aile + angle, « 20° » sous l'icône). Pour rester explicite : un **appui long** sur une icône affiche son nom dans une bulle ; la première partie affiche les noms sous les icônes pendant 1 minute. Les menus (listes) gardent leurs textes.
- **Consignes de navigation** : affichées 12 s au lieu de 6, puis la dernière consigne reste écrite en petit sous la ligne de route du bandeau jusqu'à l'étape suivante ; toucher la bulle de message la referme.

## Optimisation (audit du 22/12, mesures sur le départ de Quimper)
Constat : ~3 000 nœuds MultiMesh pour les arbres de 4 blocs (6 000 la nuit avec les lampadaires et les feux), et en triangles envoyés : arbres et bâtiments ≫ relief de l'aperçu (toute la Bretagne en 65² par bloc, ~3 millions de triangles toujours dessinés) > relief détaillé.
- **Aperçu** : relief en 3 niveaux selon la distance (65², 33², 17² par bloc), blocs au-delà de la visibilité météo masqués.
- **Arbres** : modèles allégés d'environ moitié (même silhouette en style pixel), niveau lointain regroupé par tuile (16 fois moins de nœuds), distance du niveau proche dans reglages.json.
- **Lumières de nuit** (lampadaires, taches de lumière) regroupées par tuile.
- **Scripts par image** : mini-carte redessinée 10 fois par seconde, ligne d'info mise à jour seulement si visible, bateaux et voitures lointains animés moins souvent, rien d'animé hors de vue.
- **Mesure** : l'affichage « img/s » du menu donne aussi triangles, appels de dessin et nœuds, pour comparer avant/après sur le téléphone.
- Qualité : même rendu de près ; de loin, différences invisibles avec la pixellisation et le brouillard.

## Hors étape
- Nouvelles fonctions de jeu, refonte des menus en listes.

## Critères de réussite
- Les boutons sont reconnaissables sans texte, et l'appui long donne toujours leur nom.
- Le temps CPU affiché baisse nettement (objectif : moins de 25 ms au-dessus d'une ville la nuit), sans perte visible de qualité.
- On a le temps de lire chaque consigne.
