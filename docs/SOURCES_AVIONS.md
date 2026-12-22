# Où trouver plus d'avions — étude (22 décembre 2026)

Suite de `AVIONS_A_AJOUTER.md`. Étude seulement : aucun code du jeu modifié.

## En bref
| Source | Avions | Utilisable dans le jeu ? |
|---|---|---|
| **FlightGear, format JSBSim** | 240 dossiers, dont **89 volent sans FlightGear** à l'essai | **oui, tout de suite** |
| **FlightGear, format YASim** | 580 dossiers, dont **566 acceptés** par le moteur YASim isolé | oui, si on ajoute ce moteur au jeu |
| **Aeromatic** (outil de JSBSim) | tout avion dont on a la fiche technique | oui, avec réglage à la main |
| X-Plane | très nombreux, gratuits ou payants | non : autre physique, licence de chaque auteur |
| Microsoft Flight Simulator | très nombreux | non : contenu protégé |
| YSFlight | nombreux | peu d'intérêt : physique simplifiée |

**Conseil** : piocher d'abord dans les modèles JSBSim déjà prêts. N'ajouter YASim que si tu veux vraiment des dizaines d'avions, à cause de la licence (voir plus bas).

## Méthode
- Base : catalogue FGMEMBERS de 2018, copie de FlightGear sur GitHub, 840 dossiers. Il contient aussi des voitures, des motos, des hélicoptères, des variantes et des doublons : le nombre d'avions différents est plus petit.
- Le dépôt officiel actuel, FGAddon (environ 500 appareils), n'était pas accessible d'ici ; certains modèles y sont plus récents.
- **JSBSim** : chaque fichier a volé dans JSBSim 1.3.3 avec un pilote automatique simple, départ à 3 000 ft. « Vole » veut dire : charge, tient l'altitude plein gaz et monte. Cela ne garantit pas que l'avion est réaliste.
- **YASim** : son moteur a été compilé seul, sur PC. « Accepté » veut dire qu'il a trouvé une solution de vol pour l'avion, pas que l'avion a volé.
- Rien n'a été essayé dans le jeu ni sur Android.

## 1. FlightGear, format JSBSim : prêts à prendre
Comparés à des chiffres publiés (vitesses vraies, à 3 000 ft pour l'essai) :

| Avion | Vitesse max : réel / simulé | Montée : réel / simulé | Décrochage lisse simulé | Avis |
|---|---|---|---|---|
| **Ikarus C42** (ULM) | 99-103 / 97 kt | 790-980 / 1 012 ft/min | 38 kt (37 kt réel, volets) | **très proche du réel** |
| **Beechcraft 1900D** (19 places) | 283-290 / 287 kt | 2 600 / 2 006 ft/min | 100 kt (101 réel) | **proche**, mais le réel est donné en altitude |
| Fieseler Storch | 94 / 127 kt | 945 / 963 ft/min | 34 kt | trop rapide : traînée à corriger |
| Antonov An-2 | 139 / 182 kt | 690 / 2 125 ft/min | 44 kt | moteur trop fort : à régler |

Le C42 est un ULM école, simple à dessiner (aile haute, train tricycle fixe). Le 1900D est exploité en France par Chalair ; il demande 6 valeurs que FlightGear fournit d'habitude, à remplacer par des constantes.

Autres modèles intéressants qui volent, **chiffres réels non vérifiés** :

| Avion | Simulé : max / décrochage / montée |
|---|---|
| Ercoupe | 104 kt / 37 kt / 492 ft/min |
| Pipistrel Virus SW | 187 kt / 46 kt / 1 153 ft/min |
| MFI-9 | 176 kt / 48 kt / 1 240 ft/min |
| Dragonfly (ULM) | 46 kt / 18 kt / 185 ft/min |
| Cessna 337 (deux moteurs en ligne) | 191 kt / 57 kt / 1 983 ft/min |
| Grumman Ag-Cat (épandage) | 147 kt / 60 kt / 1 119 ft/min |
| PZL Dromader (épandage) | 195 kt / 53 kt / 2 145 ft/min |
| Beech 18 | 255 kt / 74 kt / 2 507 ft/min |
| King Air 350 | 341 kt / 79 kt / 4 226 ft/min |
| Fokker 50 | 244 kt / 88 kt / 3 237 ft/min |

Plusieurs semblent trop puissants : à comparer au manuel de vol avant d'en choisir un.

## 2. FlightGear, format YASim : la grande réserve
YASim calcule le vol à partir de la géométrie de l'avion et de quelques performances. Son moteur se compile sans le reste de FlightGear : on pourrait l'ajouter à l'extension `vol`, à côté de JSBSim.

**Utiles pour la France et la Bretagne** (tous acceptés par le moteur) :
- **Lignes et îles** : Britten-Norman Islander (utilisé sur Ouessant en 1975), Cessna 208 Caravan, Dornier 228, ATR 42 et 72.
- **Aéroclub** : Jodel D140, Rallye MS893, Stampe SV4, Diamond DA40 et DA42, SR22, planeurs ASK 21 et LS8, motoplaneur HK36.
- **ULM** : Skyranger, Tecnam P92, Cri-Cri.
- **Secours** : Canadair 415, hélicoptères EC135 et EC145, Super Frelon.
- **Patrouille maritime et transport** : Breguet Atlantic, Transall, Noratlas (Nord 2502), Pilatus PC-6.
- **Histoire** : Blériot XI, Antoinette, Caudron G3, Fouga Magister, Alpha Jet, Caravelle, DC-3.

**Ce qu'il faudrait faire** (une seule fois) :
1. Ajouter YASim à l'extension et le compiler pour Android.
2. Lui fournir le sol, le vent et la turbulence, comme à JSBSim.
3. Adapter les aides au pilotage, qui lisent aujourd'hui des valeurs propres à JSBSim.
4. Ensuite, chaque avion demande encore un modèle 3D, un cockpit, des vitesses et des essais.

**Limite** : le comportement est plus générique qu'un bon modèle JSBSim, et les hélicoptères demanderaient des commandes à part.

**Convertir YASim vers JSBSim** : l'outil *yaamatic* existe, mais il n'a pas bougé depuis 2015, n'a pas de documentation et je ne l'ai pas essayé.

## 3. Aeromatic : fabriquer un avion depuis sa fiche
Outil fourni avec JSBSim : on entre masse, envergure, surface, moteur et hélice, il écrit un modèle complet.

Essai fait avec le **Cessna 208B Grand Caravan** : le modèle généré charge et vole, mais trop lentement (133 kt vraie plein gaz, alors que sa vitesse limite est de 175 kt) et il monte à 450 ft/min. C'est une base à régler, pas un avion fini. Pour la ligne d'Ouessant, c'est quand même la voie la plus simple, sans ajouter YASim.

## 4. Pourquoi pas X-Plane ou Microsoft Flight Simulator
- **X-Plane** : les fichiers `.acf` sont en texte depuis la version 10, mais ils décrivent une forme que X-Plane découpe pour calculer les forces. Sans son moteur, il ne reste que des cotes. Chaque avion a la licence de son auteur.
- **Microsoft Flight Simulator** : la licence du kit de développement interdit d'utiliser ses exemples ailleurs. Je n'ai trouvé aucun convertisseur vers JSBSim.
- Les deux restent utiles pour **comparer un comportement**, pas pour copier des fichiers.

## Licences
- FlightGear officiel est en **GPL v2 ou plus**. Les dossiers tiers peuvent différer : vérifier chaque avion avant de le prendre.
- **Fichiers d'avion JSBSim** : garder auteurs et licence, publier les fichiers modifiés.
- **Moteur YASim** : c'est du code GPL compilé dans le jeu. Le jeu distribué devrait alors très probablement être lui-même sous GPL, code compris. C'est un vrai choix, surtout si tu penses le vendre un jour (je ne suis pas juriste).

## Ordre proposé
1. **DR400/180**, comme prévu dans `AVIONS_A_AJOUTER.md`.
2. **Ikarus C42** : prêt, réaliste, facile à dessiner.
3. **J-3 Cub**, puis **Beechcraft 1900D** ou **Caravan** (Aeromatic) avec les turbines.
4. Décider pour YASim seulement après, selon l'envie d'avoir plus d'avions.

## Sources
- [Catalogue FGMEMBERS](https://github.com/FGMEMBERS/catalog) ; chaque avion : `https://github.com/FGMEMBERS/<dossier>` (`Ikarus`, `b1900d`, `Storch`, `an2`…)
- [FGAddon](https://wiki.flightgear.org/FGAddon), [licences des hangars](https://wiki.flightgear.org/Hangars), [JSBSim ou YASim](https://wiki.flightgear.org/JSBSim_vs_YASim), [yaamatic](https://github.com/jan-hudec/yaamatic)
- X-Plane : [format .acf](https://developer.x-plane.com/?p=4661) ; Microsoft : [licence du SDK](https://docs.flightsimulator.com/html/Introduction/SDK_EULA.htm) ; [physique de YSFlight](https://ysflightsim.fandom.com/wiki/YSFlight_Physics)
- C42 : [constructeur](https://www.comco-ikarus.de/c42-b-en/?lang=en) ; 1900D : [Chalair](https://en.chalair.fr/beechcraft-1900d), [Airport Technology](https://www.airport-technology.com/?p=114082), [données pilotes](https://discmaster.textfiles.com/file/4393/Cream%20of%20the%20Crop%2021%20(Terry%20Blount)%20(October%201996).iso/doom/b1900_c.zip/B1900D_C.EXE/REAL_D.DOC/REAL_D.pdf)
- Storch : [Warbirds Resource Group](https://warbirdsresourcegroup.org/LRG/luftwaffe_fieseler_fi156_specifications.html) ; An-2 : [fiche](https://scrogginsaviation.com/wp-content/uploads/2016/12/An-2-Biplane.pdf) ; Islander à Ouessant : [Finist'air](https://www.techno-science.net/fr/definitions/finist-air)

## Annexe : les 89 dossiers JSBSim qui volent seuls
Un fichier par dossier. Masse de l'essai, vitesse vraie plein gaz à 3 000 ft, décrochage lisse, montée. « Valeurs » = nombre de valeurs FlightGear mises à zéro pour l'essai. Des chiffres absurdes signalent un modèle à écarter.

| Dossier | Fichier | kg | Max kt | Décr. kt | ft/min | Valeurs |
|---|---|---|---|---|---|---|
| YardStik | YardStik.xml | 6 | 69 | 12 | 1639 | 0 |
| Rascal | Rascal110-JSBSim.xml | 7 | 69 | 12 | 1475 | 0 |
| DaSH | dash-fdm.xml | 111 | 46 | 7 | 461 | 5 |
| Dragonfly | Dragonfly-jsbsim.xml | 335 | 46 | 18 | 185 | 0 |
| ogel | ogel-jsbsim-2.0.xml | 371 | 153 | 43 | 1504 | 0 |
| Ikarus | c42.xml | 446 | 97 | 38 | 1012 | 0 |
| pipistrel-virus-sw | virus-sw-JSBSim.xml | 456 | 187 | 46 | 1153 | 0 |
| fkdr1 | dr1.xml | 460 | 155 | 41 | 2900 | 5 |
| ASK21 | ask21mi-jsb.xml | 529 | 104 | 28 | 198 | 4 |
| ercoupe | ercoupe.xml | 531 | 104 | 37 | 492 | 0 |
| ZivkoEdge | ZivkoEdge540-jsbsim.xml | 540 | 209 | 47 | 4676 | 0 |
| MFI-9 | MFI-9B.xml | 549 | 176 | 48 | 1240 | 0 |
| c152 | c152.xml | 635 | 148 | 46 | 1026 | 0 |
| DR400-jsbSim | dr400-180-jsbsim.xml | 848 | 143 | 41 | 1181 | 0 |
| Turbo-c170 | Turbo-c170.xml | 848 | 216 | 47 | 3334 | 0 |
| c172p | c172p.xml | 852 | 151 | 47 | 839 | 0 |
| DR400-dauphin | dr400-dauphin.xml | 857 | 138 | 44 | 976 | 0 |
| Turbo-c172p | Turbo-c172pBW.xml | 1030 | 215 | 53 | 2763 | 0 |
| c172r | c172r.xml | 1104 | 135 | 53 | 741 | 0 |
| sr20 | SR-20.xml | 1175 | 190 | 62 | 2970 | 0 |
| Storch | Fi-156.xml | 1182 | 127 | 34 | 963 | 0 |
| Cessna337 | Cessna337-JSBSim.xml | 1508 | 191 | 57 | 1983 | 2 |
| c310u3a | c310.xml | 1970 | 206 | 75 | 1541 | 0 |
| c310 | c310.xml | 1970 | 206 | 75 | 1541 | 0 |
| pc7 | PC-7.xml | 2011 | 196 | 64 | 1554 | 0 |
| T-6 | T-6.xml | 2057 | 326 | 77 | 7876 | 1 |
| T37 | T37.xml | 2140 | 316 | 65 | 2541 | 0 |
| F1M2 | F1M2.xml | 2387 | 147 | 58 | 1227 | 0 |
| G-164 | G-164A.xml | 2411 | 147 | 60 | 1119 | 0 |
| A6M2 | A6M2-jsbsim.xml | 2458 | 274 | 69 | 3194 | 0 |
| IAR-80-JSB | IAR80-Jsb.xml | 2778 | 189 | 79 | 2540 | 0 |
| Dromader | Dromader.xml | 3022 | 195 | 53 | 2145 | 0 |
| Wuerger-Jsb | Wuerger-Jsb.xml | 3622 | 434 | 86 | 6372 | 0 |
| an2 | an2.xml | 4196 | 182 | 44 | 2125 | 3 |
| juef128 | juef128_custom.xml | 4499 | 378 | 117 | 799 | 0 |
| C-101 | C-101BB-JSBSim.xml | 4618 | 424 | 104 | 2698 | 5 |
| RafaleB | RafaleB.xml | 4771 | 721 | 184 | 27708 | 0 |
| l410uvpe | l410UVPE.xml | 4800 | 238 | 70 | 2210 | 67 |
| F80C | F80C.xml | 4960 | 216 | 152 | 5009 | 0 |
| P47 | P47dJSBsim.xml | 4999 | 284 | 105 | 2683 | 0 |
| TwinBeech-Jsb | TwinBeech-Jsb.xml | 5053 | 255 | 74 | 2507 | 0 |
| T38 | T38.xml | 5092 | 298 | 155 | 6909 | 0 |
| T-4 | T-4.xml | 5620 | 577 | 152 | 8015 | 0 |
| KingAir-350 | KingAir-350.xml | 6540 | 341 | 79 | 4226 | 5 |
| OV10 | OV10.xml | 6654 | 298 | 95 | 3183 | 1 |
| H6K | H6K.xml | 6807 | 141 | 42 | 2900 | 0 |
| X15 | X15-new.xml | 7058 | 501 | 192 | 27224 | 0 |
| b1900d | b190jsb.xml | 7109 | 287 | 100 | 2006 | 6 |
| b1900d-dev | b190jsb.xml | 7109 | 287 | 100 | 2053 | 6 |
| MC-20 | MC-20-II.xml | 7338 | 155 | 65 | 1221 | 0 |
| Lockheed-Model10 | Electra10amelia-Jsb.xml | 7527 | 250 | 78 | 1663 | 0 |
| Hansajet | Hansajet-jsbsim.xml | 7924 | 418 | 109 | 3142 | 12 |
| f16 | f16-simplified.xml | 8628 | 868 | 105 | 27821 | 3 |
| Lockheed-NF104 | f104.xml | 8709 | 671 | 159 | 13995 | 4 |
| fokker50 | fokker50.xml | 14438 | 244 | 88 | 3237 | 2 |
| f15c | f15.xml | 14791 | 418 | 123 | 15842 | 0 |
| yak-40 | yak-40.xml | 15751 | 294 | 90 | 2937 | 0 |
| Loreley | Loreley-C.xml | 19509 | 335 | 241 | 125123 | 5 |
| F-35B | F-35B-jsbsim.xml | 20242 | 517 | 90 | 8190 | 8 |
| F-117 | F-117.xml | 21424 | 507 | 112 | 4909 | 1 |
| F4E | F4E-2b.xml | 21615 | 700 | 173 | 14076 | 1 |
| QF-4E | F4E-2b.xml | 21615 | 700 | 173 | 14076 | 1 |
| Panavia-Tornado | Panavia-Tornado-GR4.xml | 24535 | 1050 | 217 | 16157 | 1 |
| Nordstern | Nordstern.xml | 26036 | 71 | 32 | 1845 | 0 |
| Tornado-J | Tornado-Jsb.xml | 26847 | 352 | 142 | 4191 | 1 |
| E-jet-family | ERJ175.xml | 34501 | 562 | 241 | 953 | 5 |
| fokker100 | fokker130.xml | 35183 | 272 | 127 | 2555 | 5 |
| Boeing314 | Boeing314A.xml | 38066 | 255 | 83 | 1436 | 0 |
| Tu-134-JSB | tu134a-jsb.xml | 40875 | 454 | 131 | 1483 | 5 |
| tu134a | tu134a-jsb.xml | 40875 | 454 | 131 | 1483 | 5 |
| 737-400 | 737-400.xml | 46353 | 528 | 243 | 7342 | 0 |
| 737-600X | 738.xml | 48252 | 477 | 233 | 5362 | 5 |
| 737NG | 738.xml | 48252 | 477 | 233 | 5362 | 5 |
| Lockheed1049 | Lockheed1049.xml | 55916 | 480 | 185 | 426 | 5 |
| b29 | b29.xml | 62170 | 331 | 203 | 5313 | 0 |
| A319 | A319.xml | 63553 | 657 | 163 | 3178 | 0 |
| 757 | 757.xml | 74301 | 399 | 184 | 7737 | 0 |
| A320-family | A321-211.xml | 75861 | 663 | 152 | 1970 | 5 |
| A300 | A300B2-103.xml | 87202 | 491 | 244 | 8725 | 0 |
| dc8-73 | dc8-73.xml | 103456 | 352 | 138 | 1488 | 0 |
| 707-900 | 707-900.xml | 103868 | 1110 | 243 | 38260 | 0 |
| shuttle | shuttle.xml | 106596 | 4042 | 548 | 238941 | 1 |
| KC135 | KC135-E.xml | 142223 | 536 | 192 | 2503 | 0 |
| StratoFortress-Jsb | StratoFortressH-Jsb.xml | 168968 | 344 | 130 | 1460 | 1 |
| A350XWB | A350XWB-900-jsbsim.xml | 193325 | 568 | 123 | 3579 | 5 |
| L1011 | L1011-1.xml | 233777 | 411 | 180 | 3811 | 5 |
| C-5 | C-5M-JSB.xml | 247441 | 395 | 201 | 1799 | 5 |
| 747 | 747-100.xml | 337859 | 475 | 223 | 2161 | 0 |
| A380 | A380_RJ.xml | 536569 | 572 | 168 | 3534 | 7 |
