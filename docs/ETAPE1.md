# Étape 1 — Terrain réel d'une petite zone (validée)

## But
Vérifier toute la chaîne de données sur une petite zone : préparation dans GitHub Actions, chargement dans Godot, affichage fluide sur le S25 Ultra.

## Contenu
- Zone d'essai d'environ 10 × 10 km entre l'aérodrome de Quimper-Pluguffan et le centre de Quimper.
- Script `tools/` (Python) lancé par GitHub Actions : télécharge l'altitude et l'orthophoto IGN de la zone, les découpe en tuiles (heightmap + image), écrit un petit index. Les tuiles sont publiées dans une release GitHub (pas dans le dépôt) ; le jeu télécharge l'archive une seule fois puis la garde sur le téléphone.
- Dans Godot : chargement des tuiles, maillage du relief texturé par la photo, deux niveaux de détail.
- Caméra libre au doigt (glisser pour tourner, pincer pour zoomer, deux doigts pour monter/descendre) pour survoler la zone.
- Affichage des images par seconde à l'écran.

## Hors étape
Avion et modèle de vol (JSBSim), routes OSM, forêts, bâtiments, repères, streaming, menus.

## Critères de réussite
- On reconnaît la zone (côte, villages, champs, routes visibles sur la photo).
- Relief correct (vallées, collines au bon endroit).
- Au moins 60 images/s sur le S25 Ultra en survolant toute la zone.
- Le script de préparation tourne en entier dans GitHub Actions sans intervention.
