# Étape 2 — Décor de près (validée)

## But
Rendre la zone de Quimper lisible à basse altitude et lui donner du volume : photo fine près de la caméra, bâtiments, forêts, repères de vol à vue.

## Contenu
- **Photo à 50 cm/pixel** autour de la caméra (rayon d'environ 1,2 km), en sous-tuiles de 640 m chargées et libérées en vol (chargement en arrière-plan) ; le 2 m reste partout en dessous.
- **Bâtiments 3D** : emprises et hauteurs BD TOPO (IGN), extrudés à toit plat ; toit à la couleur de la photo, murs dans une teinte claire générique. Maillages préparés dans GitHub Actions (un fichier par tuile).
- **Forêts** : zones de végétation BD TOPO (forêts, bois, haies) remplies d'arbres simples instanciés (feuillus et conifères), visibles de près seulement.
- **Repères VFR** : clochers, châteaux d'eau, antennes, cheminées, éoliennes, phares, pylônes et lignes électriques à leurs vraies positions, modèles génériques, visibles de loin.
- Numéro de version des données : le jeu retélécharge l'archive quand elle change.

## Hors étape
Avion (JSBSim, étape 3), routes OSM en vectoriel, aérodromes détaillés, toits en pente, textures de façade.

## Critères de réussite
- À 150 m d'altitude on distingue rues et maisons.
- Les bâtiments ont du volume, les forêts ont des arbres, les clochers et châteaux d'eau se repèrent de loin.
- Plus de 60 images/s sur le S25 Ultra ; pas d'à-coup visible quand les photos fines se chargent.
