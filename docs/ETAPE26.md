# Étape 26 — Modèles d'avions fidèles aux cotes (à valider)

Objectif : des silhouettes justes (proportions, emplacements) sans alourdir le rendu : toujours générés en code, sans texture, nombre de triangles comparable (± 20 %).

## Contenu
- **Cotes réelles** (docs/AVIONS.md) appliquées aux deux avions, roues placées exactement aux points de contact JSBSim (plus de roues dans le sol ni en l'air).
- **Cessna 172** :
  - roue avant reculée sous le moteur (empattement 1,65 m), voie 2,55 m, jambes tubulaires inclinées ;
  - dérive abaissée (hauteur totale 2,72 m), en flèche avec raccord dorsal ;
  - aile : corde 1,63 m puis effilée à 1,13 m, dièdre, haubans à la bonne place ;
  - lunette arrière arrondie derrière l'aile, capot plus fidèle (entrées d'air, casserole).
- **Cessna 310** (nez court, réservoirs « Stabila-Tip ») :
  - longueur 8,9 m, envergure 11,25 m, hauteur ~3 m ;
  - réservoirs de bout d'aile en fuseau relevés vers le haut ;
  - nacelles qui dépassent derrière l'aile, train dans les nacelles (voie 3,6 m, empattement 2,8 m) ;
  - hélices de 1,98 m.
- **Vérification** : vues de face, de profil et de dessus comparées aux cotes (image de contrôle dans le dépôt).

## Hors étape
- Nouveaux avions, textures, intérieur détaillé au-delà de la vue cockpit actuelle.

## Critères de réussite
- Les deux avions se reconnaissent du premier coup d'œil, posés correctement sur la piste.
- Aucune baisse d'images par seconde visible.
