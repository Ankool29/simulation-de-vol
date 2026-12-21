# Étape 25 — Pilotage plus vivant (à valider)

## Contenu
- **Niveaux d'aide** (menu « Pilotage : Facile / Normal / Réaliste », gardé d'une partie à l'autre) :
  - Facile : comportement actuel (assiette tenue, ailes remises à plat, dérapage annulé, protection anti-décrochage).
  - Normal (nouveau défaut) : le manche agit directement sur les gouvernes ; l'avion garde sa trajectoire seulement s'il est **compensé** (boutons Trim) ; une perte de vitesse fait baisser le nez, une prise de vitesse le fait monter ; plus de protection anti-décrochage, seulement l'alarme ; dérapage encore annulé en vol, mais plus au sol.
  - Réaliste : comme Normal, sans annulation du dérapage (palonnier nécessaire en virage et au décollage, effet du moteur et vent de travers).
- **Air vivant** : turbulence du modèle de vol (JSBSim) selon le vent et les rafales du METAR, plus forte près du sol et l'après-midi au soleil (thermiques), quasi nulle la nuit et par vent calme ; rafales verticales qui obligent à corriger l'assiette et l'inclinaison.
- **Décrochage** : alarme (bandeau rouge « DÉCROCHAGE » + son + vibration du téléphone), tremblement de la caméra, chute d'une aile possible si on insiste.
- **Sons** générés en code (pas de fichiers) : moteur selon le régime (deux moteurs sur le 310), souffle du vent selon la vitesse, avertisseur de décrochage, roues au sol, toucher.
- **Atterrissages notés et plus exigeants** :
  - note du toucher : vario, vitesse par rapport à la vitesse d'approche de l'avion, écart à l'axe, assiette, dérapage, position sur la piste (avant ou après les marques), rebond ;
  - « atterrissage dur » au-delà de -400 ft/min (perte de points en mission), crash au-delà de -700 ft/min, toucher de queue (assiette trop forte), sortie de piste, atterrissage train rentré sur le 310 (crash) ;
  - survitesse : volets sortis trop vite (Vfe) → volets bloqués jusqu'au prochain départ ; vitesse maximale dépassée (Vne) → avertissement.
- **Décollages** : la roue avant ne se soulève qu'en tirant franchement à la bonne vitesse (Vr), plus d'assiette automatique ; tenue d'axe au sol seulement en Facile.
- **Vibration du téléphone** (réglable) : toucher des roues, atterrissage dur, décrochage.
- **Repères de vitesse** sur la bande d'instruments : arc vert, arc blanc (volets), trait rouge, vitesse d'approche, pour chaque avion (valeurs dans reglages.json).

## Hors étape
- Pannes, carburant, gestion moteur (mélange, pas d'hélice), givrage.
- Effet de sol fin, dommages progressifs de la cellule.

## Critères de réussite
- En Normal, un vol en palier demande de compenser et de corriger l'assiette quand la vitesse change.
- Par vent de 15 kt avec rafales, la finale demande des corrections continues ; un atterrissage « parfait » n'est pas automatique.
- Le jeu reste pilotable au doigt (pas de réglage frustrant) et Facile garde le confort actuel.
