# Étape 3 — Détail des bâtiments et des arbres (validée)

## Contenu
- **Toits à deux pans** pour les maisons simples (bâtiment indifférencié ou résidentiel, 20 à 250 m², emprise presque rectangulaire, sans cour) : faîtage dans la longueur, pente d'environ 40°, pignons. Les autres bâtiments restent à toit plat.
- **Façades** : fenêtres et étages dessinés par le shader (coordonnées de mur en mètres préparées dans les données), teinte de mur variable par bâtiment, pas de fenêtres sur les bâtiments industriels ; les fenêtres s'estompent au loin (pas de scintillement).
- **Arbres** : modèle détaillé (tronc, feuillage en plusieurs boules ou étages de cônes) à moins de 900 m, modèle simple au-delà ; arbres découpés par sous-tuile de 640 m pour que le niveau de détail suive la caméra ; forêts plus denses.

## Hors étape
Avion (JSBSim, étape 4), textures photo de façade, toits complexes (croupes, mansardes).

## Critères de réussite
- À 150 m : toits en pente et fenêtres dans les quartiers pavillonnaires, forêts crédibles.
- Jamais sous 60 images/s, même à haute altitude.
