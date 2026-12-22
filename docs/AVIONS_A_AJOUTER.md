# Avions à ajouter — étude (22 décembre 2026)

Étude seulement : aucun code, aucune étape lancée. Complète `AVIONS.md` (cotes des avions déjà en jeu). Autres sources d'avions : `SOURCES_AVIONS.md`.

## En bref
| Rang | Avion | Ce qu'il apporte | Modèle de vol JSBSim | Travail |
|---|---|---|---|---|
| 1 | **Robin DR400/180** | l'avion d'aéroclub français, aile basse | existe, vole bien | faible |
| 2 | **Piper J-3 Cub** | vol très lent, train classique | existe, vole, un peu trop rapide | moyen (roulage) |
| 3 | **Cessna 182S** | plus rapide et plus chargé que le 172 | existe, vole bien | faible |
| 4 | **CAP 10B** | voltige, avion français | existe, moteur et hélice manquants | moyen |
| 5 | **Cessna 208B Grand Caravan** | le vrai avion de la ligne Brest – Ouessant | aucun trouvé | fort |
| 6 | **DHC-6 Twin Otter** | bimoteur à turbines, pistes courtes | existe, trop loin du réel | fort |

Conseil : commencer par le DR400/180. C'est le seul qui réunit un manuel de vol complet, un modèle de vol déjà fait et une présence évidente sur les terrains français.

## Méthode
- **Chiffres réels** : fiches de certification (EASA, CAA, FAA) et manuels de vol d'abord ; sites spécialisés seulement à défaut, et c'est signalé.
- **Modèles de vol** : ceux de JSBSim 1.3.3 (version du jeu) et ceux de FlightGear au format JSBSim (miroir GitHub FGMEMBERS).
- **Essai** : chaque modèle a volé dans JSBSim 1.3.3 sur PC avec un pilote automatique simple, départ à 3 000 ft : palier plein gaz, montée, puis décélération moteur réduit jusqu'à ne plus tenir l'altitude.
- **Limites** : essai à la masse par défaut du modèle, pas à la masse maximale. Rien n'a été essayé dans le jeu : ni roulage, ni décollage, ni atterrissage. Ce sont des ordres de grandeur pour trier.
- **Repère** : par la même méthode, les deux avions du jeu donnent 130 kt et 899 ft/min (C172), 196 kt et 1 515 ft/min (C310).

kt = vitesse en nœuds. « Vraie » = vitesse par rapport à l'air (TAS), celle des colonnes « simulé ».

---

## 1. Robin DR400/180 Régent
| Mesure | Réel | Modèle JSBSim |
|---|---|---|
| Envergure / longueur / hauteur | 8,72 / 6,96 / 2,23 m | envergure 8,72 m |
| Surface alaire | 14,2 m² | 14,2 m² ✔ |
| Corde (partie rectangulaire) | 1,71 m | – |
| Dièdre des bouts d'aile | 14° | – |
| Voie | 2,58 m | 2,48 m ≈ |
| Empattement | 1,65 m | 1,55 m ≈ |
| Roues / centre de gravité à vide | – | 0,93 m dessous ; avant 1,12 m devant ; principales 0,43 m derrière |
| Ailerons (les 2) / volets (les 2) | 1,15 / 0,669 m² | – |
| Empennage horizontal / gouverne de direction | 2,88 / 0,63 m² | – |
| Cabine (longueur, largeur, hauteur) | 1,62 / 1,10 / 1,23 m | – |
| Moteur | Lycoming O-360-A, 180 ch, 2 700 tr/min max | O-360-A3A |
| Hélice | Sensenich 76 EM 8S5, 1,93 m, 2 pales, pas fixe | même hélice |
| Masse max au décollage / atterrissage | 1 100 / 1 045 kg | – |
| Carburant | 110 l + 2 × 40 l (option 50 l) | 3 réservoirs |
| Volets | 0° / 15° / 60° | 3 positions |

| Vitesse | km/h | kt |
|---|---|---|
| Vne | 308 | 166 |
| Vno | 260 | 140 |
| Va | 215 | 116 |
| Vfe | 170 | 92 |
| Décrochage 1 100 kg : lisse / 1er cran / 2e cran | 105 / 99 / 95 | 57 / 53 / 51 |
| Rotation | 100 | 54 |
| Montée initiale / optimale | 130 / 170 | 70 / 92 |
| Approche (1 045 kg) | 125 | 67 |
| Plané (finesse 9,5) | 150 | 81 |

| Performance | Réel (manuel) | Simulé (847 kg, 3 000 ft) |
|---|---|---|
| Montée | 5,8 m/s à 900 kg au niveau de la mer (≈ 1 140 ft/min), –0,24 m/s par 1 000 ft | 1 145 ft/min : un peu optimiste |
| Vitesse | croisière 75 % : 242 km/h (131 kt), 2 450 tr/min | palier plein gaz 144 kt vraie, à 2 957 tr/min |
| Décollage, passage des 15 m | 610 m (1 100 kg, piste dure, 15 °C) | non essayé |
| Atterrissage depuis 15 m | 530 m (1 045 kg) | non essayé |
| Vent de travers démontré | 40 km/h (22 kt) | – |

**À savoir**
- Plein gaz en palier, l'hélice dépasse la limite de 2 700 tr/min : réduire les gaz, comme en vrai.
- Le modèle continue à voler bien en dessous de la vitesse de décrochage réelle. À la vitesse de décrochage du manuel (ramenée à la masse de l'essai), l'incidence simulée est d'environ 12,5° en lisse et 7° pleins volets : `decrochage_alpha` autour de 12-13, contre 15 pour le 172.
- Ses 5 masses (pilote, copilote, 2 passagers, bagages) sont dans l'ordre qu'attend déjà `Avion.charger()` : les missions devraient marcher telles quelles.
- Variante **DR400/160** disponible aussi (« dauphin » dans FlightGear) : mêmes cotes, 160 ch, 1 050 kg, mêmes limites de vitesse ; essai 138 kt, 943 ft/min. Son fichier garde 13,6 m² d'aile au lieu de 14,2.
- Variantes 120 et 140 CDI : le moteur n'a pas tourné dans mon essai, à écarter pour l'instant.

**Valeurs de départ pour `reglages.json`** : hauteur_roues_ft 3,05 · vs0 51 · vs1 57 · vfe 92 · vno 140 · vne 166 · vapp 67 · vr 54 · regime_max 2700 · decrochage_alpha 12,5 · passagers_max 3. À mesurer dans le jeu : calage_l, calage_n, queue_deg.

**Silhouette** : aile basse dont seuls les bouts sont relevés (signe distinctif des Robin et Jodel), grande verrière, train fixe caréné.

Modèle : [FGMEMBERS/DR400-jsbsim](https://github.com/FGMEMBERS/DR400-jsbsim), `dr400-180-jsbsim.xml` et `Engines/180/` ; [FGMEMBERS/DR400-dauphin](https://github.com/FGMEMBERS/DR400-dauphin) pour le 160.
Sources : [manuel de vol DR400/180](https://cockpitseeker.com/wp-content/uploads/goodies/ac/DR400/POH_DR400-180.pdf), [fiche EASA.A.367](https://www.easa.europa.eu/nl/downloads/7170/en).

## 2. Piper J-3 Cub (J3C-65)
| Mesure | Réel | Modèle JSBSim |
|---|---|---|
| Envergure / longueur / hauteur | 10,73 / 6,82 / 2,03 m | envergure 10,74 m ✔ |
| Surface alaire | 16,6 m² (178,5 ft²) | identique ✔ |
| Voie | 1,80 m (71 in) | 1,82 m ✔ |
| Roues / centre de gravité à vide | – | principales 1,38 m dessous, 0,22 m devant ; roulette 4,91 m derrière |
| Moteur | Continental A-65, 65 ch, 2 350 tr/min | A-65-8 |
| Hélice | Sensenich bois 72 in (1,83 m) | McCauley 7445 |
| Masse à vide / max | 308 / 553 kg | – |
| Carburant | 45 l (12 gal) | 75 lb |
| Volets | aucun | – |

| Vitesse ou performance | Réel | Simulé (438 kg) |
|---|---|---|
| Vne (piqué) | 122 mph = 106 kt | – |
| Max en palier ou montée | 90 mph = 78 kt | – |
| Vitesse max | 87 mph = 76 kt à 3 000 ft | 91 kt vraie : trop rapide d'environ 15 kt |
| Croisière | 75 mph = 65 kt | – |
| Décrochage | 38 mph = 33 kt | tient l'altitude jusqu'à 34 kt |
| Montée | 450 ft/min à masse max | 509 ft/min, plus léger ✔ |
| Finesse | 10 | – |

**À savoir**
- Premier avion à **train classique** du jeu : il veut tourner tout seul au roulage. Le palonnier et l'aide au roulage sont à revoir ; c'est le vrai travail.
- Une seule masse (pilote) dans le modèle : ajouter celle du passager. L'hélice est à corriger pour ramener la vitesse.
- Un pilote et un passager seulement : baptêmes et photo, pas de transport.
- Le modèle FlightGear du Cub, plus détaillé, n'a pas chargé tel quel (faute dans le fichier, moteur absent du dépôt) : prendre celui de JSBSim.

Modèle : `aircraft/J3Cub` de JSBSim 1.3.3.
Sources : [note Piper n° 41](https://www.univair.com/content/PIP_SM041.pdf), [fiche FAA A-691](https://dyzz9obi78pm5.cloudfront.net/app/image/id/615b6d80e63f1d6f487b23c7/n/a-691-rev-34.pdf).

## 3. Cessna 182S Skylane
| Mesure | Réel | Modèle JSBSim |
|---|---|---|
| Envergure / longueur / hauteur | 10,97 / 8,84 / 2,83 m | envergure 10,9 m ✔ |
| Surface alaire | 16,3 m² (175,5 ft²) | 174 ft² ✔ |
| Voie | 2,74 m (9 ft) | 2,18 m ✘ |
| Empattement | 1,69 m (66,5 in, notice du T182T) | 1,65 m ✔ |
| Roues / centre de gravité à vide | – | avant 1,21 m devant, 1,44 m dessous ; principales 0,44 m derrière, 1,38 m dessous |
| Moteur | Lycoming IO-540-AB1A5, 230 ch à 2 400 tr/min | identique ✔ |
| Hélice | pas variable, 2 pales 82 in (2,08 m) ou 3 pales 79 in (2,01 m) | 2 pales 81 in |
| Masse max | 1 406 kg (atterrissage 1 338 kg) | – |
| Carburant utilisable | 333 l | 2 × 300 lb |
| Débattements | volets 38°, ailerons +20/–15°, profondeur +28/–21°, direction ±24° | – |

| Vitesse ou performance | Réel | Simulé (1 032 kg) |
|---|---|---|
| Vne / Vno / Va / Vfe | 175 / 140 / 110 / 100 kt | – |
| Décrochage lisse / volets | 54 / 49 kt (1 406 kg) | 51 / 46 kt, soit 58 / 52 ramené à 1 406 kg |
| Vitesse max | 145 kt au niveau de la mer | 141 kt vraie ✔ |
| Croisière 75 % | 140 kt à 6 000 ft | – |
| Montée | 924 ft/min à 1 406 kg | 1 072 ft/min, plus léger ✔ |

**À savoir**
- Le plus simple à dessiner : le 172 allongé, capot plus gros, hélice tripale.
- C'est aussi le moins dépaysant. Son intérêt : missions plus longues et plus chargées, sans passer au bimoteur.
- Une seule masse dans le modèle : ajouter passagers et bagages.
- Le modèle FlightGear 182S, plus récent, n'a pas chargé (tableau mal formé) : prendre celui de JSBSim.

**Valeurs de départ** : hauteur_roues_ft 4,7 · vs0 49 · vs1 54 · vfe 100 · vno 140 · vne 175 · vapp 64 (calcul : 1,3 × vs0) · regime_max 2400 · passagers_max 3.

Modèle : `aircraft/c182` de JSBSim 1.3.3.
Sources : [fiche CAA 182S/T](https://caa.co.uk/Documents/Download/3934/ca692457-336e-4190-840e-cd26cf498935/3291), [manuel 182S](https://www.scribd.com/document/467173377/N756M-POH), [notice T182T](https://manualmachine.com/cessna/skylancetct182t/21762709-information-manual), [Plane & Pilot](https://planeandpilotmag.com/2000-cessna-182s/) (voie, montée).

## 4. Mudry CAP 10B
| Mesure | Réel | Modèle JSBSim |
|---|---|---|
| Envergure / longueur / hauteur | 8,06 / 7,00 / 1,76 m | envergure 8,06 m ✔ |
| Surface alaire | 10,9 m² | 10,85 m² ✔ |
| Voie | non trouvée | 1,96 m |
| Roues / centre de gravité à vide | – | principales 0,90 m dessous, 0,37 m devant ; roulette 3,97 m derrière |
| Moteur | Lycoming AEIO-360-B2F | IO-360-B2F, fichier absent |
| Hélice | 2 pales, 1,80 m (Hoffmann ou EVRA) ou 1,93 m (Sensenich) | Hoffmann, fichier absent |
| Masse max | 830 kg ; 760 kg en voltige | – |
| Carburant | 75 l avant + 79 l arrière (arrière interdit en voltige) | 2 réservoirs |
| Facteurs de charge | +6 / –4,5 (voltige) ; +4,4 / –1,8 (utilitaire) | – |

| Vitesse ou performance | Réel | Simulé (750 kg, moteur remplacé) |
|---|---|---|
| Vne / Vno / Vfe | 340 / 300 / 160 km/h = 184 / 162 / 86 kt | – |
| Va (voltige) | 235 km/h = 127 kt | – |
| Décrochage lisse / volets | 95 / 80 km/h = 51 / 43 kt | 47 / 41 kt ✔ |
| Vitesse max | 270 km/h = 146 kt | 153 kt vraie |
| Montée | 6 m/s = 1 180 ft/min | 1 380 ft/min |

**À savoir**
- Le modèle ne charge pas seul. Je l'ai fait voler avec un moteur IO-360 et une hélice de JSBSim **à la place des siens** : c'est encourageant, pas une validation.
- Train classique : à faire après le Cub, pour profiter du même travail au sol.
- La voltige demande des aides sans limite d'inclinaison et une alerte de facteur de charge. Vrille et vol dos non essayés.

Modèle : [FGMEMBERS/CAP10B](https://github.com/FGMEMBERS/CAP10B).
Sources : [fiche EASA.A.370](https://www.easa.europa.eu/en/downloads/7164/en), [notice du ministère de la Culture](https://pop.culture.gouv.fr/notice/palissy/IM27022149) (vitesse max, décrochage, montée).

## 5. Cessna 208B Grand Caravan
La compagnie Finist'air l'utilise entre Brest et Ouessant (9 places). C'est l'avion le plus parlant pour la Bretagne et pour les missions « îles ».

| Mesure | Réel |
|---|---|
| Envergure / surface alaire | 15,87 m / 25,96 m² |
| Longueur / hauteur | 12,67 / 4,6 m |
| Moteur | turbine PT6A-114A, 675 ch |
| Hélice | McCauley 3 pales, 106 in (2,69 m), pas variable et inversion |
| Masse max au décollage | 3 969 kg (8 750 lb) |
| Vmo | 175 kt |
| Vfe | 175 kt jusqu'à 10°, 150 kt jusqu'à 20°, 125 kt jusqu'à 30° |
| Bas de l'arc blanc (décrochage volets, masse max) | 50 kt |
| Décollage : roulage / passage des 15 m | 915 / 1 740 ft = 279 / 530 m |
| Train | tricycle fixe |

**À savoir**
- Envergure, surface et Vfe viennent des fiches du 208, dont le 208B est la version à fuselage allongé : à confirmer dans la section 208B. La hauteur est celle du Caravan EX.
- **Aucun modèle JSBSim trouvé** : FlightGear n'a qu'une version YASim, incompatible avec le jeu. Il faudrait en construire un, par exemple avec Aeromatic (outil de JSBSim) et la turbine PT6A déjà fournie, puis le régler sur ces chiffres.
- Première turbine du jeu : autre son, autres instruments (couple au lieu des tr/min), puissance qui répond avec retard.

Sources : [fiche EASA.IM.A.226](https://www.easa.europa.eu/en/downloads/7230/en), [fiche FAA A37CE](https://corpora.tika.apache.org/base/docs/govdocs1/884/884043.pdf), [manuel 208B](https://www.scribd.com/document/420757140/POH-pdf), [limites 208B 675 ch](https://www.scribd.com/document/700742154/limitations), [AOPA](https://www.aopa.org/go-fly/aircraft-and-ownership/aircraft-guide/aircraft/cessna-208b-grand-caravan-ex) (longueur, hauteur), [Finist'air](https://finistair.fr/index.php/en/qui-sommes-nous-3/nos-avions).

## 6. DHC-6 Twin Otter
Vitesses de la série 400, la mieux documentée ; cotes communes aux séries 300 et 400.

| Mesure | Réel | Modèle JSBSim |
|---|---|---|
| Envergure / longueur / hauteur | 19,81 / 15,77 / 6,02 m | envergure 19,8 m ✔ |
| Surface alaire | 39,02 m² (420 ft²) | 422,5 ft² ✔ |
| Voie / empattement | non trouvés | 3,92 / 4,33 m |
| Moteurs | 2 × PT6A, 620 ch chacun | 2 × PT6A-27 ✔ |
| Hélices | Hartzell 3 pales, 2,59 m | – |
| Masse max | 5 670 kg | – |
| Vmo / Va | 166 / 132 kt indiqués | – |
| Vfe 0-10° / 11-37° | 103 / 93 kt | – |
| Vmc (un moteur en panne) | 64 kt | – |
| Décrochage lisse / volets 37° | 73 / 56 kt (forum de pilotes) | 85 / 87 kt ramené à la masse max ✘ |
| Croisière max | 170 kt | 148 kt plein gaz ✘ |

**À savoir**
- Le modèle est trop lent, et sortir les volets ne fait pas baisser sa vitesse mini : il perdrait justement ce qui fait l'intérêt de l'avion, les pistes courtes. Le modèle FlightGear, lui, a fait planter JSBSim 1.3.3.
- À garder pour après le Caravan, qui apporterait déjà la turbine.

Modèle : `aircraft/DHC6` de JSBSim 1.3.3.
Sources : [fiche EASA.IM.A.575](https://www.easa.europa.eu/en/downloads/7070/en), [De Havilland](https://dehavilland.com/wp-content/uploads/2025/09/DHC-6-Twin-Otter-Classic-300-G_Brochure_V4_DIGITAL.pdf), [PPRuNe](https://pprune.org/archive/index.php/t-372165.html) (décrochages).

---

## Écartés pour l'instant
| Avion | Raison |
|---|---|
| Piper PA-28-161 Warrior | très bien documenté, mais le modèle réclame au moins 62 valeurs que seul FlightGear fournit, et son moteur ne tourne pas sans elles. Le `pa28` de JSBSim est une version à aile courte, pas un Warrior. Rôle proche du DR400. |
| Cessna 152 | le modèle atteint 149 kt vraie, irréaliste pour 110 ch ; trop proche du 172. |
| Planeurs ASK 21, ASK 13, DG-101G | bien documentés (ASK 21 : 17 m, 600 kg, finesse 34, Vne 280 km/h), mais finesse très faible à l'essai (22 au mieux, pour le DG-101G) et il faudrait remorquage et ascendances. À reprendre comme projet à part. |
| DHC-2 Beaver, SR20, Extra 500, ATR 72, L-410 | le modèle ne charge pas, ou son moteur ne tourne pas, hors de FlightGear. |
| Jodel D140, Rallye, Stampe SV4, Fouga Magister, Alpha Jet, PC-6, DA42 | miroir consulté : modèle YASim seulement, incompatible avec JSBSim. |
| Diamond DA40 NG | le wiki FlightGear annonce un modèle JSBSim récent ; je n'ai pas pu le récupérer (absent du miroir GitHub). À vérifier : bon candidat s'il vole. |

## Ce que le jeu devra prévoir
1. **Train rentrant et bimoteur séparés** : aujourd'hui `bimoteur` commande à la fois les deux moteurs, le bouton Train, les alertes, les missions et les vitesses de croisière.
2. **Vitesses des missions et du carnet par avion**, au lieu de deux valeurs fixes (95 et 150 kt).
3. **Choix de l'avion dans une liste** : le bouton « avion suivant » devient pénible au-delà de trois.
4. **Train classique** (Cub, CAP 10) : roulage, aide au sol, posé trois points, réglage du toucher de queue.
5. **Turbines** (Caravan, Twin Otter) : son, instruments, inertie du moteur.

## Licences
- Fichiers de la bibliothèque JSBSim (Cub, 182, Twin Otter) : LGPL, comme le 172 et le 310 déjà dans le dépôt.
- Fichiers FlightGear (DR400, CAP 10) : **GPL**, plus contraignante. Le dossier du DR400/180 contient à la fois les textes GPL v2 et v3. Il faut garder les auteurs et la licence, et publier les fichiers modifiés ; le dépôt public s'y prête. L'effet sur le reste du jeu se discute : à trancher avant une vente ou une publication sur le Play Store (je ne suis pas juriste).
- Autre voie : écrire notre propre modèle du DR400 à partir du manuel de vol, sans reprendre ces fichiers.

## Ordre proposé
1. **DR400/180**, avec les points 1 à 3 ci-dessus.
2. **J-3 Cub**, avec le train classique.
3. **CAP 10B** (voltige) ou **182S** (missions), au choix.
4. **Caravan**, avec les turbines, pour la ligne d'Ouessant.
