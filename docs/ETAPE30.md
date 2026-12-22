# Étape 30 — Générer toute la France (à valider)

But : toute la France métropolitaine (Corse comprise) jouable, avec le système de l'étape 29.

## Contenu
- **Régions** : les 10 régions restantes ajoutées à `tools/france.json`, chacune dans sa release ; Nouvelle-Aquitaine et Occitanie coupées en deux (une release est limitée à 1 000 fichiers). Environ 5 000 blocs de plus (~55 000 km² par heure de génération environ).
- **Génération par vagues** : 2 ou 3 régions par lancement (un travail GitHub est limité à 6 h), dans cet ordre : Hauts-de-France, Île-de-France, Centre-Val de Loire, Grand Est, Bourgogne-Franche-Comté, Nouvelle-Aquitaine, Auvergne-Rhône-Alpes, Occitanie, Provence-Alpes-Côte d'Azur, Corse. Chaque vague est jouable dès qu'elle est publiée (tuiles et index refaits à chaque fois).
- **Montagne** : relief jusqu'à 4 810 m (aujourd'hui borné à 1 500 m) ; neige au-dessus d'environ 2 500 m sur la carte du sol.
- **Aérodromes** : voies de circulation OpenStreetMap pour toute la France ; altiports (Courchevel, Méribel…) gardés même avec une piste de moins de 500 m.
- **Carte** : villes de plus de 5 000 habitants sur toute la France au zoom large.

## Hors étape
- Phares, ferries et bateaux hors Bretagne ; missions propres aux nouvelles régions (montagne, Paris) ; zones aériennes réglementées.

## Critères de réussite
- Chaque région générée sans bloc manquant (journaux de la release `donnees-france`).
- Vol possible d'un bout à l'autre de la France sans trou ; même fluidité qu'en Bretagne.
- Alpes et Pyrénées à la bonne altitude (mont Blanc, pic du Midi).
