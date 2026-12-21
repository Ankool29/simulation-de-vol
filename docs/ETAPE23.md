# Étape 23 — Campagne bretonne, villages et style pixel (à valider)

## Contenu
- **Bocage** : haies en lignes d'arbres le long des parcelles, d'après la couche des haies de l'IGN (repli : haies de la BD TOPO), avec un talus sous les plus grandes.
- **Arbres variés** : chêne, hêtre, châtaignier, pin maritime, saule près de l'eau ; tailles et teintes variées, toujours générés en code.
- **Champs moins uniformes** : teinte selon la culture déclarée (blé, maïs, colza, prairie…) et légère variation d'une parcelle à l'autre.
- **Villes et villages** :
  - toits en ardoise gris-bleu pour les maisons (sauf si la photo montre des tuiles), murs en granit ou enduit clair ;
  - cheminées sur les pignons, longères plus basses et allongées ;
  - églises et chapelles avec nef et clocher à flèche (plus seulement un repère isolé).
- **Style pixel** façon Pocket Pilots :
  - palette légèrement réduite (couleurs en paliers) ;
  - contour sombre fin autour des bâtiments, arbres et avions ;
  - ciel en dégradé par bandes.
- Les données de toute la Bretagne sont refaites sur GitHub (version 10) : nouveau téléchargement des blocs dans le jeu.
- Images par seconde : pas de baisse visible sur le S25 Ultra (haies et arbres en niveaux de détail).

## Hors étape
- Nouveaux avions, nouvelles livrées, feux anticollision.
- Bâtiments remarquables modélisés un par un (châteaux, phares déjà faits, ponts).

## Critères de réussite
- En vol à 1 000 ft, la campagne ressemble à du bocage breton : parcelles bordées de haies, champs de couleurs différentes.
- Un village se reconnaît à son église et à ses toits d'ardoise.
- Le rendu garde le style pixel sans devenir flou ni bruité.

## Complément (fluidité, validé et fait)
- **30 images par seconde fixes** (réglage `rendu.ips_max`, 0 = sans limite) : rythme constant plutôt que des pointes à 118 et des creux à 40.
- **Écran de chargement** au début d'une partie, après un changement de départ et à la reprise d'une sauvegarde : barre de progression et nom de l'aérodrome ; le vol ne commence que quand tous les blocs autour de l'avion sont construits.
- **Construction des blocs étalée** : en vol, un bloc qui arrive est ajouté à la scène par petits morceaux sur plusieurs images au lieu d'un seul coup (fin des à-coups).
- Bouton « Train rentré / sorti » : texte coupé en paysage, à élargir.

### Critères
- Plus d'à-coup visible en vol au-dessus du bocage et des villes à 30 img/s.
- La partie commence fluide dès la fin de l'écran de chargement.
