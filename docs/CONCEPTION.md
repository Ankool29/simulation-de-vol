# Conception

## Intention
Voler à vue au-dessus de lieux réels et reconnaissables : suivre une route, repérer un clocher, une éolienne, une côte, retrouver la piste. Niveau de détail bien inférieur à Microsoft Flight Simulator, mais décor géographiquement juste.

## Décisions
- **Moteur** : Godot 4.5, rendu mobile, écran en paysage.
- **Modèle de vol** : JSBSim (C++, LGPL) via une GDExtension (base possible : Q-coder/godotjsbsim), compilée pour Android ARM64 par GitHub Actions. Premier avion : Cessna 172.
- **Périmètre de départ** : une seule région d'environ 50 × 50 km autour de Quimper (aérodrome de Quimper-Pluguffan), puis extension.
- **Relief** : altitudes IGN (BD ALTI / RGE ALTI) ou Copernicus, en heightmaps par tuile.
- **Sol** : orthophotos IGN (licence ouverte), 1 à 2 m/pixel en vol, plus fin près des aérodromes.
- **Routes, voies ferrées, rivières** : OpenStreetMap, tracées en vectoriel par-dessus la photo.
- **Forêts** : contours OSM / BD Forêt, arbres instanciés (modèle 3D de près, sprite au loin).
- **Bâtiments** : emprises et hauteurs de la BD TOPO, extrudés avec toits et textures génériques.
- **Repères VFR** : clochers, châteaux d'eau, éoliennes, pylônes, antennes, ponts, phares placés automatiquement (BD TOPO / OSM) avec des modèles génériques.
- **Aérodromes** : pistes aux vraies dimensions et orientations (OurAirports / OSM).
- **Données** : préparées hors du jeu par des scripts Python dans GitHub Actions ; région préchargée en Wi-Fi puis jouable hors ligne (cache local). Pas de streaming obligatoire en données mobiles.
- **Grandes distances** : floating origin plutôt que Godot en double précision.

## Ordre envisagé
1. Terrain réel d'une petite zone affiché sur téléphone.
2. JSBSim dans Godot sur Android, vol du Cessna au-dessus de ce terrain.
3. Routes et repères VFR, puis forêts et bâtiments.
4. Aérodromes, tableau de bord, extension de la région.
