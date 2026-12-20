"""Prépare une zone de décor depuis les services de l'IGN (Géoplateforme : WMS et WFS BD TOPO).

python tools/preparer_zone.py tools/zone_quimper.json  ->  data/<nom>.zip

Repère : u vers l'est depuis le bord ouest, v vers le sud depuis le bord nord (mètres).
Coordonnées du jeu : X = u - T/2, Z = v - T/2, Y = altitude. Tuile (i, j) : i vers l'est, j vers le sud.

Archive :
- index.json
- tuiles/t_i_j.bin : altitudes float32, alti_pts², ligne 0 au nord (la photo 2 m sert seulement à la couleur des toits)
- sol/s_i_j.png : carte du sol en aplats (palette), sol_px², ligne 0 au nord
- lumieres/l_i_j.bin : lampadaires, float32 (x, y, z) relatifs au centre de tuile
- batiments/b_i_j.glb : bâtiments de la tuile, sommets relatifs au centre de la tuile ; COLOR_0 = couleur du toit,
  alpha = teinte de mur (0-127) + 128 si industriel ; TEXCOORD_0 des murs = (m le long du mur, m au-dessus du sol), toits v = -1
- arbres/a_si_sj.bin : arbres compacts par sous-tuile, 10 octets : x, z, y en dm (int16, relatifs au centre
  de la sous-tuile), hauteur en 0,2 m, lacet /256 tour, type (0 feuillu, 1 conifère), nuance (uint8)
- reperes/<type>.bin : tampon MultiMesh (12 floats), coordonnées du jeu
- routes.bin : chaussées en relief (float32 à la suite, par route : n, largeur m, classe 1-5, puis n × (x, y, z) du jeu,
  un point tous les ~10 m ; classe = importance BD TOPO, 1 autoroute/voie rapide ... 5 petite route)
- reseau.json : circulation, coordonnées du jeu en m (x, y, z à la suite, un point tous les ~15 m) :
  {"routes": [{"i": importance 1-3, "s": 0 double sens / 1 sens unique, "p": [...]}], "rails": [[...]]}
- la carte du sol porte l'orientation des sillons des cultures dans l'alpha de la palette :
  255 = sans sillons, 128 + 16 k = sillons à k × 22,5° de l'est (sens trigonométrique, Lambert 93)
Affiche seulement un résumé chiffré.
"""
import io
import json
import math
import os
import random
import struct
import sys
import time
import urllib.parse
import urllib.request
import zipfile
from collections import Counter, defaultdict
from concurrent.futures import ThreadPoolExecutor

import mapbox_earcut as earcut
import numpy as np
from PIL import Image
from pyproj import Transformer
from shapely.geometry import Point, Polygon, shape
from shapely.prepared import prep

WMS = "https://data.geopf.fr/wms-r/wms"
WFS = "https://data.geopf.fr/wfs/ows"
ORTHO = "ORTHOIMAGERY.ORTHOPHOTOS"
ALTI = ["ELEVATION.ELEVATIONGRIDCOVERAGE.HIGHRES", "ELEVATION.ELEVATIONGRIDCOVERAGE"]


def telecharger(url, essais=5):
    for essai in range(essais):
        try:
            with urllib.request.urlopen(url, timeout=180) as r:
                return r.read(), r.headers.get("Content-Type", "")
        except Exception as e:
            if essai == essais - 1:
                raise
            print(f"  réessai ({e})")
            time.sleep(5 * (essai + 1))


def wms(couche, fmt, bbox, w, h):
    params = {
        "SERVICE": "WMS", "VERSION": "1.3.0", "REQUEST": "GetMap", "LAYERS": couche,
        "STYLES": "", "CRS": "EPSG:2154", "BBOX": ",".join(f"{v:.2f}" for v in bbox),
        "WIDTH": w, "HEIGHT": h, "FORMAT": fmt,
    }
    donnees, type_ = telecharger(WMS + "?" + urllib.parse.urlencode(params))
    if "xml" in type_ or "html" in type_:
        raise RuntimeError(donnees[:300].decode("utf-8", "replace"))
    return donnees


_cache_wfs = {}


def wfs(couche, bbox):
    """Toutes les entités d'une couche dans la bbox (Lambert 93), par pages de 5000 (mises en cache)."""
    if couche not in _cache_wfs:
        _cache_wfs[couche] = _wfs(couche, bbox)
    return _cache_wfs[couche]


def _wfs(couche, bbox):
    entites, depart = [], 0
    while True:
        params = {
            "SERVICE": "WFS", "VERSION": "2.0.0", "REQUEST": "GetFeature", "TYPENAMES": couche,
            "OUTPUTFORMAT": "application/json", "SRSNAME": "EPSG:2154",
            "BBOX": ",".join(f"{v:.1f}" for v in bbox) + ",urn:ogc:def:crs:EPSG::2154",
            "COUNT": 5000, "STARTINDEX": depart,
        }
        try:
            donnees, _ = telecharger(WFS + "?" + urllib.parse.urlencode(params))
            page = json.loads(donnees).get("features", [])
        except Exception as e:
            print(f"  couche {couche} indisponible : {str(e)[:200]}")
            return entites
        entites += page
        if len(page) < 5000:
            return entites
        depart += 5000


def decoder_bil(brut, n, mini=-80.0, maxi=1500.0):
    """float32 -> (altitudes, masque mer). Ordre des octets : celui où apparaît exactement la valeur « pas de
    donnée » d'IGN (-99999), sinon celui qui donne un relief régulier (voisins à moins de 30 m) ; des octets lus
    à l'envers donnent des nombres aléatoires. Hors plage = mer, 0 m."""
    candidats = [struct.unpack(f"{o}{n}f", brut[: 4 * n]) for o in "<>"]

    def score(v):
        if -99999.0 in v:
            return n * 10
        ok = [mini < x < maxi and (x == 0.0 or abs(x) > 0.01) for x in v]
        return sum(1 for k in range(n - 1) if ok[k] and ok[k + 1] and abs(v[k] - v[k + 1]) < 30.0)

    choix = max(candidats, key=score)
    valide = [mini < x < maxi for x in choix]
    return [x if ok else 0.0 for x, ok in zip(choix, valide)], [not ok for ok in valide]


def glb(positions, couleurs, uvs, indices):
    """GLB minimal : POSITION float32, COLOR_0 octets normalisés RGBA, TEXCOORD_0 float32, indices uint32."""
    pos = np.asarray(positions, np.float32).reshape(-1, 3)
    col = np.asarray(couleurs, np.uint8).reshape(-1, 4)
    tex = np.asarray(uvs, np.float32).reshape(-1, 2)
    idx = np.asarray(indices, np.uint32)
    vues, binaire = [], b""
    for b in (pos.tobytes(), col.tobytes(), tex.tobytes(), idx.tobytes()):
        vues.append({"buffer": 0, "byteOffset": len(binaire), "byteLength": len(b)})
        binaire += b + b"\0" * (-len(b) % 4)
    doc = {
        "asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"mesh": 0}],
        "meshes": [{"primitives": [{"attributes": {"POSITION": 0, "COLOR_0": 1, "TEXCOORD_0": 2}, "indices": 3}]}],
        "buffers": [{"byteLength": len(binaire)}], "bufferViews": vues,
        "accessors": [
            {"bufferView": 0, "componentType": 5126, "count": len(pos), "type": "VEC3",
             "min": pos.min(0).tolist(), "max": pos.max(0).tolist()},
            {"bufferView": 1, "componentType": 5121, "normalized": True, "count": len(col), "type": "VEC4"},
            {"bufferView": 2, "componentType": 5126, "count": len(tex), "type": "VEC2"},
            {"bufferView": 3, "componentType": 5125, "count": len(idx), "type": "SCALAR"},
        ],
    }
    j = json.dumps(doc).encode()
    j += b" " * (-len(j) % 4)
    total = 12 + 8 + len(j) + 8 + len(binaire)
    return (struct.pack("<4sII", b"glTF", 2, total) + struct.pack("<I4s", len(j), b"JSON") + j
            + struct.pack("<I4s", len(binaire), b"BIN\0") + binaire)


def transformee(sx, sy, sz, lacet, ox, oy, oz):
    """Ligne de tampon MultiMesh (3x4 par lignes) : échelle, rotation autour de Y, position."""
    c, s = math.cos(lacet), math.sin(lacet)
    return [c * sx, 0.0, s * sz, ox, 0.0, sy, 0.0, oy, -s * sx, 0.0, c * sz, oz]


class Zone:
    def __init__(self, cfg):
        self.cfg = cfg
        self.T = cfg["taille_m"]
        self.nt = cfg["tuiles"]
        self.tm = self.T / self.nt
        self.n = cfg["alti_pts"]
        self.ecart = self.tm / (self.n - 1)
        if "x0" in cfg:  # bloc d'une grille : coin nord-ouest donné en Lambert 93
            self.x0, self.y0 = float(cfg["x0"]), float(cfg["y0"])
        else:
            cx, cy = Transformer.from_crs(4326, 2154, always_xy=True).transform(cfg["centre_lon"], cfg["centre_lat"])
            self.x0, self.y0 = cx - self.T / 2, cy + self.T / 2
        self.bbox = (self.x0, self.y0 - self.T, self.x0 + self.T, self.y0)
        self.alti = {}
        self.mer = {}  # (i, j) -> liste de booléens (pas de donnée d'altitude = mer)
        self.photos = {}

    def uv(self, x, y):
        return x - self.x0, self.y0 - y

    def altitude(self, u, v):
        u = min(max(u, 0.0), self.T - 0.01)
        v = min(max(v, 0.0), self.T - 0.01)
        i, j = int(u / self.tm), int(v / self.tm)
        h, n = self.alti[(i, j)], self.n
        fc, fr = (u - i * self.tm) / self.ecart, (v - j * self.tm) / self.ecart
        c, r = min(int(fc), n - 2), min(int(fr), n - 2)
        tc, tr = fc - c, fr - r
        a, b = h[r * n + c], h[r * n + c + 1]
        d, e = h[(r + 1) * n + c], h[(r + 1) * n + c + 1]
        return (a * (1 - tc) + b * tc) * (1 - tr) + (d * (1 - tc) + e * tc) * tr

    def couleur_photo(self, u, v):
        i, j = min(int(u / self.tm), self.nt - 1), min(int(v / self.tm), self.nt - 1)
        img = self.photos[(i, j)]
        k = img.width / self.tm
        px, py = int((u - i * self.tm) * k), int((v - j * self.tm) * k)
        boite = (max(px - 1, 0), max(py - 1, 0), min(px + 2, img.width), min(py + 2, img.height))
        r, g, b = img.crop(boite).resize((1, 1), Image.BOX).getpixel((0, 0))
        return r, g, b

    def tuile(self, u, v):
        return min(max(int(u / self.tm), 0), self.nt - 1), min(max(int(v / self.tm), 0), self.nt - 1)

    def centre_tuile(self, i, j):
        return (i + 0.5) * self.tm, (j + 0.5) * self.tm


def relief_et_photos(zone, z):
    n, px = zone.n, zone.cfg["ortho_px"]
    for j in range(zone.nt):
        for i in range(zone.nt):
            gx, hy = zone.x0 + i * zone.tm, zone.y0 - j * zone.tm
            jpg = wms(ORTHO, "image/jpeg", (gx, hy - zone.tm, gx + zone.tm, hy), px, px)
            zone.photos[(i, j)] = Image.open(io.BytesIO(jpg)).convert("RGB")
            e = zone.ecart  # bbox élargie d'un demi-pas : centres des pixels sur les bords de tuile
            bb = (gx - e / 2, hy - zone.tm - e / 2, gx + zone.tm + e / 2, hy + e / 2)
            brut = None
            for c in ALTI:
                try:
                    brut = wms(c, "image/x-bil;bits=32", bb, n, n)
                    break
                except Exception as ex:
                    print(f"  couche {c} refusée : {ex}")
            h, mer = decoder_bil(brut, n * n)  # pas de donnée (mer) -> 0
            zone.alti[(i, j)] = h
            zone.mer[(i, j)] = mer
            z.writestr(f"tuiles/t_{i}_{j}.bin", struct.pack(f"<{n * n}f", *h))
    toutes = [a for h in zone.alti.values() for a in h]
    print(f"relief : {min(toutes):.0f} à {max(toutes):.0f} m")


def anneaux(geom):
    """Liste de polygones, chacun = [extérieur, trous...], coordonnées (x, y) sans point de fermeture."""
    t = geom["type"]
    polys = [geom["coordinates"]] if t == "Polygon" else geom["coordinates"] if t == "MultiPolygon" else []
    return [[[(p[0], p[1]) for p in a[:-1]] for a in poly] for poly in polys]


class Maillage:
    """Sommets d'une tuile de bâtiments. UV des murs : (distance le long du mur, hauteur au-dessus du sol) en mètres."""

    def __init__(self):
        self.pos, self.col, self.uv, self.idx = [], [], [], []

    def sommet(self, x, y, z, couleur, u=0.0, v=-1.0):
        self.pos += [x, y, z]
        self.col += couleur
        self.uv += [u, v]
        return len(self.pos) // 3 - 1

    def mur(self, a, b, bas, haut, sol, couleur):
        long = math.hypot(b[0] - a[0], b[1] - a[1])
        k = [self.sommet(a[0], bas, a[1], couleur, 0.0, bas - sol), self.sommet(b[0], bas, b[1], couleur, long, bas - sol),
             self.sommet(b[0], haut, b[1], couleur, long, haut - sol), self.sommet(a[0], haut, a[1], couleur, 0.0, haut - sol)]
        self.idx += [k[0], k[1], k[2], k[0], k[2], k[3]]


def maison(m, coins, base, gouttiere, sol, couleur):
    """Rectangle (4 coins) : murs, deux pignons, deux pans de toit ; faîtage dans la longueur."""
    a, b, c, d = coins
    if math.dist(a, b) < math.dist(b, c):
        a, b, c, d = b, c, d, a  # a-b = grand côté
    largeur = math.dist(b, c)
    faite = gouttiere + 0.42 * largeur  # pente d'environ 40°
    r0 = ((a[0] + d[0]) / 2, (a[1] + d[1]) / 2)
    r1 = ((b[0] + c[0]) / 2, (b[1] + c[1]) / 2)
    for p, q in ((a, b), (b, c), (c, d), (d, a)):
        m.mur(p, q, base, gouttiere, sol, couleur)
    for p, q, r in ((b, c, r1), (d, a, r0)):  # pignons
        k = [m.sommet(p[0], gouttiere, p[1], couleur, 0.0, gouttiere - sol),
             m.sommet(q[0], gouttiere, q[1], couleur, largeur, gouttiere - sol),
             m.sommet(r[0], faite, r[1], couleur, largeur / 2, faite - sol)]
        m.idx += k
    for p, q, s, t in ((a, b, r1, r0), (d, c, r1, r0)):  # pans
        k = [m.sommet(p[0], gouttiere, p[1], couleur), m.sommet(q[0], gouttiere, q[1], couleur),
             m.sommet(s[0], faite, s[1], couleur), m.sommet(t[0], faite, t[1], couleur)]
        m.idx += [k[0], k[1], k[2], k[0], k[2], k[3]]


def toit_plat(m, anneaux_locaux, haut, couleur):
    plat, fins, depart = [], [], len(m.pos) // 3
    for a in anneaux_locaux:
        for x, z in a:
            m.sommet(x, haut, z, couleur)
            plat += [x, z]
        fins.append(len(plat) // 2)
    toit = earcut.triangulate_float64(np.array(plat, np.float64).reshape(-1, 2), np.array(fins, np.uint32))
    m.idx += [depart + int(t) for t in toit]


def batiments(zone, z):
    entites = wfs("BDTOPO_V3:batiment", zone.bbox)
    par_tuile = defaultdict(Maillage)
    natures, usages, sans_hauteur, maisons = Counter(), Counter(), 0, 0
    rnd = random.Random(2)
    for f in entites:
        p = f.get("properties") or {}
        nature, usage = p.get("nature"), p.get("usage_1")
        natures[nature] += 1
        usages[usage] += 1
        h = p.get("hauteur") or 0
        if not h or h <= 0:
            sans_hauteur += 1
            etages = p.get("nombre_d_etages") or 0
            h = etages * 3.0 + 2.0 if etages else zone.cfg["hauteur_defaut"]
        industriel = nature in ("Industriel, agricole ou commercial", "Serre", "Silo") or usage in ("Industriel", "Agricole", "Commercial et services")
        residentiel = nature == "Indifférenciée" and usage in ("Résidentiel", None)
        for poly in anneaux(f["geometry"] or {"type": ""}):
            if len(poly[0]) < 3:
                continue
            uvs = [[zone.uv(x, y) for x, y in a] for a in poly]
            cu = sum(u for u, _ in uvs[0]) / len(uvs[0])
            cv = sum(v for _, v in uvs[0]) / len(uvs[0])
            if not (0 <= cu < zone.T and 0 <= cv < zone.T):
                continue
            i, j = zone.tuile(cu, cv)
            ou, ov = zone.centre_tuile(i, j)
            sol = min(zone.altitude(u, v) for u, v in uvs[0])
            base, haut = sol - 1.0, sol + h
            r, g, b = zone.couleur_photo(cu, cv)
            couleur = [r, g, b, rnd.randrange(128) + (128 if industriel else 0)]
            locaux = [[(u - ou, v - ov) for u, v in a] for a in uvs]
            m = par_tuile[(i, j)]
            if residentiel and len(locaux) == 1:
                emprise = Polygon(locaux[0])
                rect = emprise.minimum_rotated_rectangle
                if 20 < emprise.area < 250 and rect.area > 0 and emprise.area / rect.area > 0.85:
                    maison(m, list(rect.exterior.coords)[:4], base, haut, sol, couleur)
                    maisons += 1
                    continue
            for a in locaux:
                for k in range(len(a)):
                    m.mur(a[k], a[(k + 1) % len(a)], base, haut, sol, couleur)
            toit_plat(m, locaux, haut, couleur)
    total = 0
    for (i, j), m in par_tuile.items():
        z.writestr(f"batiments/b_{i}_{j}.glb", glb(m.pos, m.col, m.uv, m.idx))
        total += len(m.pos) // 3
    print(f"bâtiments : {len(entites)} ({sans_hauteur} sans hauteur, {maisons} toits à deux pans), {total} sommets ; "
          f"natures {natures.most_common(5)} ; usages {usages.most_common(6)}")
    return len(entites)


def arbres(zone, z):
    entites = wfs("BDTOPO_V3:zone_de_vegetation", zone.bbox)
    natures = Counter((f.get("properties") or {}).get("nature") for f in entites)
    print(f"végétation : {len(entites)} zones ; natures {natures.most_common(12)}")
    rnd = random.Random(1)
    densite = zone.cfg["arbres_m2"]
    ns = zone.nt * zone.cfg["sous_tuiles"]
    par_tuile = defaultdict(lambda: {"feuillu": [], "conifere": []})
    for f in entites:
        nature = ((f.get("properties") or {}).get("nature") or "").lower()
        if not any(m in nature for m in ("forêt", "foret", "bois", "haie", "peupleraie")):
            continue
        part_conif = 1.0 if "conif" in nature else 0.5 if "mixte" in nature else 0.0
        try:
            g = shape(f["geometry"])
        except Exception:
            continue
        x0, y0, x1, y1 = g.bounds
        nombre = int(g.area / densite)
        if nombre == 0:
            continue
        gp = prep(g)
        essais = 0
        while nombre > 0 and essais < nombre * 6 + 20:
            essais += 1
            x, y = rnd.uniform(x0, x1), rnd.uniform(y0, y1)
            if not gp.contains(Point(x, y)):
                continue
            nombre -= 1
            u, v = zone.uv(x, y)
            if not (0 <= u < zone.T and 0 <= v < zone.T):
                continue
            cote = zone.T / ns
            si, sj = min(int(u / cote), ns - 1), min(int(v / cote), ns - 1)
            ou, ov = (si + 0.5) * cote, (sj + 0.5) * cote
            conif = rnd.random() < part_conif
            h = rnd.uniform(15, 25) if conif else rnd.uniform(10, 20)
            l = h * (0.45 if conif else 0.7)
            sol = zone.altitude(u, v) - 0.5
            if conif:
                c = (rnd.uniform(0.13, 0.18), rnd.uniform(0.22, 0.30), rnd.uniform(0.12, 0.17))
            else:
                c = (rnd.uniform(0.18, 0.30), rnd.uniform(0.28, 0.40), rnd.uniform(0.12, 0.20))
            par_tuile[(si, sj)]["conifere" if conif else "feuillu"].append(
                struct.pack("<hhhBBBB", round((u - ou) * 10), round((v - ov) * 10), max(-32768, min(32767, round(sol * 10))),
                            min(round(h * 5), 255), rnd.randrange(256), 1 if conif else 0, rnd.randrange(256)))
    total, plafond = 0, zone.cfg["arbres_max_sous_tuile"]
    for (si, sj), types in par_tuile.items():
        liste = types["feuillu"] + types["conifere"]
        if len(liste) > plafond:
            liste = rnd.sample(liste, plafond)
        if liste:
            z.writestr(f"arbres/a_{si}_{sj}.bin", b"".join(liste))
            total += len(liste)
    print(f"arbres : {total}")
    return total


def reperes(zone, z):
    sorties = defaultdict(list)
    T2 = zone.T / 2

    def poser(t, u, v, largeur, hauteur):
        if 0 <= u < zone.T and 0 <= v < zone.T:
            sorties[t].append(transformee(largeur, hauteur, largeur, 0.0, u - T2, zone.altitude(u, v) - 0.5, v - T2))

    def centre(f):
        try:
            g = shape(f["geometry"])
            p = g.representative_point() if g.geom_type != "Point" else g
            return p.x, p.y, g
        except Exception:
            return None

    types = {"clocher": "clocher", "antenne": "antenne", "chemin": "cheminee", "olienne": "eolienne", "phare": "phare"}
    hauteurs = {"clocher": 35, "antenne": 40, "cheminee": 30, "eolienne": 85, "phare": 25}
    natures = Counter()
    for f in wfs("BDTOPO_V3:construction_ponctuelle", zone.bbox):
        p = f.get("properties") or {}
        nature = (p.get("nature") or "")
        natures[nature] += 1
        t = next((v for k, v in types.items() if k in nature.lower()), None)
        c = centre(f)
        if not t or not c:
            continue
        h = p.get("hauteur") or hauteurs[t]
        u, v = zone.uv(c[0], c[1])
        largeur = {"clocher": 0.25, "antenne": 0.04, "cheminee": 0.1, "eolienne": 1.4, "phare": 0.2}[t] * h
        poser(t, u, v, max(largeur, 1.0), h * (1.4 if t == "eolienne" else 1.0))
    print(f"constructions ponctuelles : natures {natures.most_common(12)}")

    natures = Counter()
    for f in wfs("BDTOPO_V3:reservoir", zone.bbox):
        p = f.get("properties") or {}
        nature = (p.get("nature") or "")
        natures[nature] += 1
        c = centre(f)
        if nature.strip().lower() not in ("château d'eau", "chateau d'eau") or not c:  # pas les réservoirs au sol
            continue
        diametre = max(2 * math.sqrt(c[2].area / math.pi), 8.0) if c[2].area > 0 else 12.0
        u, v = zone.uv(c[0], c[1])
        poser("chateau_eau", u, v, diametre, p.get("hauteur") or 30)
    print(f"réservoirs : natures {natures.most_common(6)}")

    for f in wfs("BDTOPO_V3:pylone", zone.bbox):
        c = centre(f)
        if c:
            h = (f.get("properties") or {}).get("hauteur") or 30
            u, v = zone.uv(c[0], c[1])
            poser("pylone", u, v, h * 0.15, h)

    for f in wfs("BDTOPO_V3:ligne_electrique", zone.bbox):
        g = f.get("geometry") or {}
        lignes = [g["coordinates"]] if g.get("type") == "LineString" else g.get("coordinates", []) if g.get("type") == "MultiLineString" else []
        for ligne in lignes:
            pts = [zone.uv(p[0], p[1]) for p in ligne]
            for (u0, v0), (u1, v1) in zip(pts, pts[1:]):
                if not (0 <= u0 < zone.T and 0 <= v0 < zone.T and 0 <= u1 < zone.T and 0 <= v1 < zone.T):
                    continue
                y0, y1 = zone.altitude(u0, v0) + 22, zone.altitude(u1, v1) + 22
                dx, dy, dz = u1 - u0, y1 - y0, v1 - v0
                lh = math.hypot(dx, dz)
                if lh < 1:
                    continue
                hx, hz, w = dx / lh, dz / lh, 0.4
                ox, oy, oz = (u0 + u1) / 2 - T2, (y0 + y1) / 2, (v0 + v1) / 2 - T2
                sorties["ligne"].append([hz * w, 0.0, dx, ox, 0.0, w, dy, oy, -hx * w, 0.0, dz, oz])

    comptes = {}
    for t, liste in sorties.items():
        z.writestr(f"reperes/{t}.bin", np.asarray(liste, np.float32).tobytes())
        comptes[t] = len(liste)
    print(f"repères : {comptes}")
    return comptes


# Carte du sol : aplats (palette), une image par tuile. Ordre de dessin = ordre de priorité.
PALETTE = {
    "prairie": (88, 112, 64), "prairie2": (100, 124, 70), "cereales": (150, 140, 92), "mais": (122, 132, 72),
    "colza": (150, 150, 82), "cultures": (132, 116, 86), "verger": (92, 118, 66), "lande": (104, 102, 72),
    "feuillus": (52, 74, 44), "coniferes": (40, 60, 42), "haie": (50, 70, 42), "eau": (56, 78, 96),
    "mer": (44, 64, 86), "sport": (96, 126, 70), "estran": (104, 98, 82), "parking": (82, 82, 86), "cimetiere": (86, 96, 76),
    "chemin": (122, 112, 88), "bati": (92, 90, 94), "piste": (62, 62, 66), "rail": (72, 66, 62),
    "ballast": (112, 104, 96), "route3": (138, 134, 124), "route2": (156, 151, 138), "route1": (172, 166, 150),
}
RPG_COULEUR = {1: "cereales", 2: "mais", 3: "cereales", 4: "cereales", 5: "colza", 6: "colza", 7: "colza",
               8: "cultures", 15: "cultures", 16: "prairie2", 17: "lande", 18: "prairie", 19: "prairie2",
               20: "verger", 21: "verger", 22: "verger", 23: "verger", 24: "cultures", 25: "cultures", 28: "cultures"}


SILLONS = ("cereales", "mais", "colza", "cultures")


def _palette():
    """3 nuances par classe (patchwork des parcelles) ; pour les cultures, 8 orientations de sillons en plus (alpha)."""
    couleurs, index = [], {}
    for nom, (r, g, b) in PALETTE.items():
        index[nom] = len(couleurs)
        for d in (0, 9, -9):
            couleurs.append((max(0, min(255, r + d)), max(0, min(255, g + d)), max(0, min(255, b + d)), 255))
    for nom in SILLONS:
        for k in range(8):
            index[(nom, k)] = len(couleurs)
            couleurs += [c[:3] + (128 + 16 * k,) for c in couleurs[index[nom]:index[nom] + 3]]
    return couleurs, index


def orientation(geom):
    """Axe long de la parcelle, en 8 pas de 22,5° (0 = est)."""
    try:
        r = shape(geom).minimum_rotated_rectangle.exterior.coords
    except Exception:
        return 0
    (x0, y0), (x1, y1), (x2, y2) = r[0], r[1], r[2]
    dx, dy = (x1 - x0, y1 - y0) if math.hypot(x1 - x0, y1 - y0) >= math.hypot(x2 - x1, y2 - y1) else (x2 - x1, y2 - y1)
    return round(math.atan2(dy, dx) % math.pi / (math.pi / 8)) % 8


def lignes(geom):
    t = (geom or {}).get("type")
    return [geom["coordinates"]] if t == "LineString" else geom.get("coordinates", []) if t == "MultiLineString" else []


def sol(zone, z):
    px = zone.cfg["sol_px"]
    k = px / zone.tm
    couleurs, idx = _palette()
    plat = [c for rgba in couleurs for c in rgba[:3]]
    alpha = bytes(c[3] for c in couleurs)
    images = {}
    from PIL import ImageDraw
    for j in range(zone.nt):
        for i in range(zone.nt):
            im = Image.new("P", (px, px), idx["prairie"])
            im.putpalette(plat)
            mer = zone.mer.get((i, j))
            if mer and any(mer):  # mer : masque du relief agrandi et lissé
                masque = Image.frombytes("L", (zone.n, zone.n), bytes(255 if m else 0 for m in mer)).resize((px, px), Image.BILINEAR)
                im.paste(idx["mer"], (0, 0), masque.point(lambda v: 255 if v > 127 else 0))
            images[(i, j)] = (im, ImageDraw.Draw(im))
    rnd = random.Random(3)

    def pts(coords, i, j):
        return [((x - zone.x0 - i * zone.tm) * k, (zone.y0 - y - j * zone.tm) * k) for x, y, *_ in coords]

    def poly(geom, classe, nuance=0, sillons=None):
        base = idx[classe] if sillons is None else idx[(classe, sillons)]
        for p in anneaux(geom or {"type": ""}):
            for (i, j), (im, d) in images.items():
                ext = pts([(x, y) for x, y in p[0]], i, j)
                if max(x for x, _ in ext) < 0 or min(x for x, _ in ext) > px or max(y for _, y in ext) < 0 or min(y for _, y in ext) > px:
                    continue
                if len(ext) >= 3:
                    d.polygon(ext, fill=base + nuance)
                for trou in p[1:]:
                    t = pts([(x, y) for x, y in trou], i, j)
                    if len(t) >= 3:
                        d.polygon(t, fill=idx["prairie"])

    echelle = px / 1024  # largeurs de traits prévues pour 1024 px par tuile

    def ligne(geom, classe, largeur):
        largeur = max(1, round(largeur * echelle))
        for l in lignes(geom):
            for (i, j), (im, d) in images.items():
                q = pts(l, i, j)
                if max(x for x, _ in q) < -5 or min(x for x, _ in q) > px + 5 or max(y for _, y in q) < -5 or min(y for _, y in q) > px + 5:
                    continue
                d.line(q, fill=idx[classe], width=largeur)

    rpg = []
    for nom in zone.cfg["couches_rpg"]:
        rpg = wfs(nom, zone.bbox)
        if rpg:
            print(f"parcelles agricoles ({nom}) : {len(rpg)}")
            break
    groupes = Counter()
    for f in rpg:
        pr = f.get("properties") or {}
        try:
            g = int(pr.get("code_group") or pr.get("CODE_GROUP") or 0)
        except ValueError:
            g = 0
        groupes[g] += 1
        c = RPG_COULEUR.get(g, "prairie2")
        poly(f.get("geometry"), c, rnd.randrange(3), orientation(f.get("geometry")) if c in SILLONS else None)
    print(f"groupes de cultures : {groupes.most_common(8)}")
    for f in wfs("BDTOPO_V3:zone_de_vegetation", zone.bbox):
        n = ((f.get("properties") or {}).get("nature") or "").lower()
        c = "coniferes" if "conif" in n else "haie" if "haie" in n else "lande" if "lande" in n else \
            "verger" if ("verger" in n or "vigne" in n) else "feuillus" if ("forêt" in n or "bois" in n or "peupleraie" in n) else None
        if c:
            poly(f.get("geometry"), c)
    for f in wfs("BDTOPO_V3:surface_hydrographique", zone.bbox):
        poly(f.get("geometry"), "eau")
    for f in wfs("BDTOPO_V3:zone_d_estran", zone.bbox):
        poly(f.get("geometry"), "estran")
    for f in wfs("BDTOPO_V3:cimetiere", zone.bbox):
        poly(f.get("geometry"), "cimetiere")
    for f in wfs("BDTOPO_V3:equipement_de_transport", zone.bbox):
        if "parking" in ((f.get("properties") or {}).get("nature") or "").lower():
            poly(f.get("geometry"), "parking")
    for f in wfs("BDTOPO_V3:terrain_de_sport", zone.bbox):
        poly(f.get("geometry"), "sport")
    for f in wfs("BDTOPO_V3:batiment", zone.bbox):
        poly(f.get("geometry"), "bati")
    for f in wfs("BDTOPO_V3:piste_d_aerodrome", zone.bbox):
        poly(f.get("geometry"), "piste")
    for f in wfs("BDTOPO_V3:troncon_hydrographique", zone.bbox):
        ligne(f.get("geometry"), "eau", 1)
    for f in wfs("BDTOPO_V3:troncon_de_voie_ferree", zone.bbox):  # voies principales : ballast clair, rails sombres
        if "principale" in ((f.get("properties") or {}).get("nature") or "").lower():
            ligne(f.get("geometry"), "ballast", 3)
        ligne(f.get("geometry"), "rail", 1)
    routes = wfs("BDTOPO_V3:troncon_de_route", zone.bbox)
    for f in routes:  # chemins et sentiers (importance 6 ou sans importance)
        if str((f.get("properties") or {}).get("importance")) not in ("1", "2", "3", "4", "5"):
            ligne(f.get("geometry"), "chemin", 0.5)
    for niveau, classe, largeur in (("5", "route3", 1), ("4", "route3", 1), ("3", "route2", 2), ("2", "route1", 3), ("1", "route1", 3)):
        for f in routes:
            if str((f.get("properties") or {}).get("importance")) == niveau:
                ligne(f.get("geometry"), classe, largeur)
    taille = 0
    for (i, j), (im, _) in images.items():
        sortie = io.BytesIO()
        im.save(sortie, "PNG", transparency=alpha)
        z.writestr(f"sol/s_{i}_{j}.png", sortie.getvalue())
        taille += sortie.tell()
    print(f"carte du sol : {len(images)} images de {px} px, {taille / 1e6:.1f} Mo")


def lumieres(zone, z):
    """Lampadaires : un point tous les `pas` mètres le long des routes, seulement près des bâtiments."""
    cellule = 40.0
    occupees = set()
    for f in wfs("BDTOPO_V3:batiment", zone.bbox):
        for p in anneaux(f.get("geometry") or {"type": ""}):
            x, y = p[0][0]
            u, v = zone.uv(x, y)
            occupees.add((int(u // cellule), int(v // cellule)))
    pas = zone.cfg["lampadaires_pas"]
    par_tuile = defaultdict(list)
    for f in wfs("BDTOPO_V3:troncon_de_route", zone.bbox):
        if str((f.get("properties") or {}).get("importance")) not in ("1", "2", "3", "4", "5"):
            continue
        for l in lignes(f.get("geometry")):
            q = [zone.uv(c[0], c[1]) for c in l]
            reste = 0.0
            for (u0, v0), (u1, v1) in zip(q, q[1:]):
                long = math.hypot(u1 - u0, v1 - v0)
                d = reste
                while d < long:
                    u, v = u0 + (u1 - u0) * d / long, v0 + (v1 - v0) * d / long
                    if 0 <= u < zone.T and 0 <= v < zone.T and (int(u // cellule), int(v // cellule)) in occupees:
                        i, j = zone.tuile(u, v)
                        ou, ov = zone.centre_tuile(i, j)
                        par_tuile[(i, j)].append((u - ou, zone.altitude(u, v) + 6.0, v - ov))
                    d += pas
                reste = d - long
    total = 0
    for (i, j), liste in par_tuile.items():
        z.writestr(f"lumieres/l_{i}_{j}.bin", np.asarray(liste, np.float32).tobytes())
        total += len(liste)
    print(f"lampadaires : {total}")
    return total


def chaussees(zone, z):
    """Routes revêtues en bandes 3D : tracé, largeur réelle, classe ; ponts à l'altitude de la BD TOPO, tunnels exclus."""
    from shapely.geometry import LineString, box
    cadre = box(*zone.bbox)
    T2 = zone.T / 2
    sortie = []
    n_routes = 0
    for f in wfs("BDTOPO_V3:troncon_de_route", zone.bbox):
        pr = f.get("properties") or {}
        nature = (pr.get("nature") or "").lower()
        if not any(m in nature for m in ("route", "autoroutier", "bretelle", "rond-point")) or "empierr" in nature:
            continue
        try:
            pos = int(pr.get("position_par_rapport_au_sol") or 0)
        except ValueError:
            pos = 0
        if pos < 0:
            continue
        try:
            largeur = float(pr.get("largeur_de_chaussee") or 0)
        except ValueError:
            largeur = 0.0
        if largeur <= 0:
            try:
                largeur = 3.0 * max(int(pr.get("nombre_de_voies") or 0), 1)
            except ValueError:
                largeur = 3.0
            largeur = max(largeur, 4.0)
        try:
            classe = min(max(int(pr.get("importance") or 5), 1), 5)
        except ValueError:
            classe = 5
        for c in lignes(f.get("geometry")):
            if len(c) < 2:
                continue
            l3 = LineString([(p[0], p[1], p[2] if len(p) > 2 and p[2] is not None else 0.0) for p in c])
            l = l3.intersection(cadre) if not cadre.contains(l3) else l3
            for m in getattr(l, "geoms", [l]):
                if m.geom_type != "LineString" or m.length < 5:
                    continue
                n = max(2, math.ceil(m.length / 10.0) + 1)
                pts = []
                for t in range(n):
                    p = m.interpolate(m.length * t / (n - 1))
                    u, v = zone.uv(p.x, p.y)
                    u, v = min(max(u, 0.0), zone.T - 0.01), min(max(v, 0.0), zone.T - 0.01)
                    alt = zone.altitude(u, v)
                    if pos > 0 and p.has_z and p.z > -100:  # pont : altitude du tracé
                        alt = max(alt, p.z)
                    pts += [u - T2, alt, v - T2]
                sortie += [float(n), largeur, float(classe)] + pts
                n_routes += 1
    z.writestr("routes.bin", np.asarray(sortie, np.float32).tobytes())
    print(f"chaussées : {n_routes} tronçons")
    return n_routes


def reseau(zone, z):
    """Tracés pour la circulation : routes d'importance 1 à 3 et voies ferrées principales, fusionnés et coupés au bloc."""
    from shapely.geometry import LineString, MultiLineString, box
    from shapely.ops import linemerge
    cadre = box(*zone.bbox)
    T2 = zone.T / 2

    def morceaux(geoms, dirige):
        if not geoms:
            return []
        g = linemerge(MultiLineString(geoms), directed=dirige).intersection(cadre)
        return [l for l in getattr(g, "geoms", [g]) if l.geom_type == "LineString" and l.length > 30]

    def coder(l, a, b, pas=15.0):
        n = max(2, math.ceil((b - a) / pas) + 1)
        sortie = []
        for t in range(n):
            p = l.interpolate(a + (b - a) * t / (n - 1))
            u, v = zone.uv(p.x, p.y)
            u, v = min(max(u, 0.0), zone.T - 0.01), min(max(v, 0.0), zone.T - 0.01)
            sortie += [round(u - T2, 1), round(zone.altitude(u, v), 1), round(v - T2, 1)]
        return sortie

    groupes = defaultdict(list)
    for f in wfs("BDTOPO_V3:troncon_de_route", zone.bbox):
        pr = f.get("properties") or {}
        imp = str(pr.get("importance"))
        if imp not in ("1", "2", "3"):
            continue
        sens = (pr.get("sens_de_circulation") or "").lower()
        for c in lignes(f.get("geometry")):
            q = [(x, y) for x, y, *_ in c]
            if "inverse" in sens:
                q.reverse()
            if len(q) >= 2:
                groupes[(int(imp), 0 if "double" in sens or not sens else 1)].append(LineString(q))
    routes = []
    for (imp, sens), geoms in groupes.items():
        for l in morceaux(geoms, sens == 1):
            n = math.ceil(l.length / 2000.0)  # morceaux de 2 km au plus : seuls les proches sont animés
            for k in range(n):
                routes.append({"i": imp, "s": sens, "p": coder(l, l.length * k / n, l.length * (k + 1) / n)})
    rails = []
    for f in wfs("BDTOPO_V3:troncon_de_voie_ferree", zone.bbox):
        if "principale" in ((f.get("properties") or {}).get("nature") or "").lower():
            rails += [LineString([(x, y) for x, y, *_ in c]) for c in lignes(f.get("geometry")) if len(c) >= 2]
    rails = [coder(l, 0.0, l.length) for l in morceaux(rails, False)]
    z.writestr("reseau.json", json.dumps({"routes": routes, "rails": rails}, separators=(",", ":")))
    print(f"réseau : {len(routes)} morceaux de route, {len(rails)} voies ferrées")
    return {"routes": len(routes), "rails": len(rails)}


def main():
    preparer(json.load(open(sys.argv[1])))


def preparer(cfg):
    _cache_wfs.clear()  # une zone à la fois : le cache ne vaut que pour la zone en cours
    zone = Zone(cfg)
    os.makedirs("data", exist_ok=True)
    sortie = f"data/{cfg['nom']}.zip"
    with zipfile.ZipFile(sortie, "w", zipfile.ZIP_DEFLATED) as z:
        relief_et_photos(zone, z)
        nb_bat = batiments(zone, z)
        nb_arbres = arbres(zone, z)
        comptes = reperes(zone, z)
        sol(zone, z)
        nb_lum = lumieres(zone, z)
        nb_reseau = reseau(zone, z)
        nb_chaussees = chaussees(zone, z)
        toutes = [a for h in zone.alti.values() for a in h]
        index = {
            "version": cfg["version"], "nom": cfg["nom"], "taille_m": zone.T, "tuiles": zone.nt, "tuile_m": zone.tm,
            "alti_pts": zone.n, "ortho_px": cfg["ortho_px"], "sous_tuiles": cfg["sous_tuiles"], "sol_px": cfg["sol_px"], "hd": False,
            "origine_l93": [zone.x0, zone.y0], "alt_min": min(toutes), "alt_max": max(toutes),
            "batiments": nb_bat, "arbres": nb_arbres, "lumieres": nb_lum, "reseau": nb_reseau, "chaussees": nb_chaussees, "reperes": comptes,
        }
        z.writestr("index.json", json.dumps(index, indent=1))
    print(f"=== {sortie} : {os.path.getsize(sortie) / 1e6:.1f} Mo, {nb_bat} bâtiments, {nb_arbres} arbres, repères {comptes} ===")


if __name__ == "__main__":
    main()
