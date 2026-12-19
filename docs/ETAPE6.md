# Étape 6 — Nuages et météo réelle (validée, terminée le 19/12 : METAR LFRQ reçu sur le téléphone, ciel conforme)

## Contenu
- Source : METAR de LFRQ (aviationweather.gov, JSON, sans clé), relu toutes les 30 min ; secours Open-Meteo à la même position.
- Nuages : couches du METAR à leur hauteur réelle (base AGL + altitude de l'aérodrome). FEW/SCT : cumulus low-poly épars ; BKN/OVC : couche continue (trouée pour BKN) + quelques cumulus ; dans une couche, brouillard dense. Les nuages dérivent avec le vent.
- Visibilité -> densité du brouillard ; couverture -> ciel plus gris, lumière atténuée.
- Pluie (RA, DZ, SH, SN…) : gouttes 3D autour de l'avion, étirées selon la vitesse relative (effet de vitesse).
- Vent réel (direction, force, rafales, un peu plus fort en altitude) transmis à JSBSim.
- Ligne météo en haut (« LFRQ 9°C couvert 200°/14 kt ») ; bouton Météo : réelle, beau, nuageux, couvert, pluie ; bulletin brut affiché en revenant sur « réelle ».

## Hors étape
Prévisions, orages, givrage, météo ailleurs qu'à Quimper.

## Critères de réussite
Le ciel du jeu ressemble au ciel réel de Quimper au moment du vol ; le vent se ressent ; plus de 60 images/s.
