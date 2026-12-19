# Étape 7 — Tout le Finistère (proposition)

## Constat
La zone actuelle (10 × 10 km autour de Quimper) pèse 13,6 Mo. Le Finistère fait environ 110 × 90 km : ~100 zones de cette taille, plusieurs centaines de Mo au total (Brest est dense). Impossible en un seul téléchargement : il faut des **blocs chargés autour de l'avion**.

## Contenu
- **Découpage en blocs** de 10,24 km (format actuel, 16 tuiles chacun) sur tout le Finistère, préparés en parallèle par GitHub Actions (plusieurs tâches simultanées), un fichier par bloc dans la release.
- **Aperçu global** léger (relief et carte du sol basse résolution de tout le département, ~15 Mo) téléchargé au premier lancement : l'horizon et le lointain sont toujours visibles.
- **Chargement autour de l'avion** : les blocs à moins de ~12 km sont téléchargés (une seule fois, gardés sur le téléphone), construits en tâche de fond et libérés quand on s'éloigne ; indication à l'écran pendant un téléchargement. Option « tout télécharger » pour préparer en Wi-Fi.
- **Mer et côtes** : la mer (absente des données de relief) peinte en eau, estrans conservés ; la rade de Brest, la presqu'île de Crozon, les îles (Ouessant, Molène, Sein, Glénan) reconnaissables.
- **Aérodromes** : pistes dessinées automatiquement depuis la BD TOPO (dimensions, orientation, marquages, balisage), départ au choix : Quimper, Brest, Morlaix, Ouessant… ; la météo prend le METAR de l'aérodrome le plus proche qui en publie un (LFRQ, LFRB, LFRJ, LFRL).
- **Repère** : coordonnées centrées sur le Finistère (précision suffisante en simple précision à ±60 km ; recentrage du monde seulement si des tremblements apparaissent).

## Hors étape
Bretagne entière, missions et cargaisons, contrôle aérien, carte de navigation.

## Critères de réussite
- Vol Quimper -> Brest (~55 km) sans arrêt ni trou dans le décor, côte et rade reconnaissables.
- 60 images/s.
- Premier vol Quimper -> Brest : moins de ~100 Mo téléchargés ; aucun re-téléchargement ensuite.

## Risques
- Durée de préparation des données (Géoplateforme) : plusieurs heures réparties sur des tâches parallèles.
- Brest très dense en bâtiments : blocs plus lourds, à surveiller.
