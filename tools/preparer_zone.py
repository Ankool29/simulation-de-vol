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
  de la sous-tuile), hauteur en 0,2 m, lacet /256 tour, type (0 chêne, 1 conifère, 2 hêtre, 3 saule, 4 arbuste de haie, 5 pin), nuance (uint8)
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
from shapely.geometry import LineString, Point, Polygon, shape
from shapely.prepared import prep

WMS = "https://data.geopf.fr/wms-r/wms"
WFS = "https://data.geopf.fr/wfs/ows"
ORTHO = "ORTHOIMAGERY.ORTHOPHOTOS"
ALTI = ["ELEVATION.ELEVATIONGRIDCOVERAGE.HIGHRES", "ELEVATION.ELEVATIONGRIDCOVERAGE"]
ALTI_MONDE = "ELEVATION.ELEVATIONGRIDCOVERAGE.SRTM3"  # relief hors de France (blocs à cheval sur une frontière)
NEIGE_M = 2500.0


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


def decoder_bil(brut, n, mini=-80.0, maxi=4900.0):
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

    def lambert(self, u, v):
        return u + self.x0, self.y0 - v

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
    hors_france = 0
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
            if any(mer):  # sans donnée : mer, ou pays voisin (relief mondial de plus de 10 m, la mer y vaut 0)
                try:
                    monde, vide = decoder_bil(wms(ALTI_MONDE, "image/x-bil;bits=32", bb, n, n), n * n)
                    for q in range(n * n):
                        if mer[q] and not vide[q] and monde[q] > 10.0:
                            h[q], mer[q] = monde[q], False
                            hors_france += 1
                except Exception as ex:
                    print(f"  relief mondial refusé : {str(ex)[:200]}")
            zone.alti[(i, j)] = h
            zone.mer[(i, j)] = mer
            z.writestr(f"tuiles/t_{i}_{j}.bin", struct.pack(f"<{n * n}f", *h))
    toutes = [a for h in zone.alti.values() for a in h]
    print(f"relief : {min(toutes):.0f} à {max(toutes):.0f} m, {hors_france} points hors de France")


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

    def mur(self, a, b, bas, haut, sol, couleur, fenetres=True):
        long = math.hypot(b[0] - a[0], b[1] - a[1])
        vb, vh = (bas - sol, haut - sol) if fenetres else (-1.0, -1.0)  # v < 0 : mur plein (cheminée, église)
        k = [self.sommet(a[0], bas, a[1], couleur, 0.0, vb), self.sommet(b[0], bas, b[1], couleur, long, vb),
             self.sommet(b[0], haut, b[1], couleur, long, vh), self.sommet(a[0], haut, a[1], couleur, 0.0, vh)]
        self.idx += [k[0], k[1], k[2], k[0], k[2], k[3]]


def boite(m, cx, cz, cote, bas, haut, sol, couleur):
    """Petit volume plein (cheminée, tour) : quatre murs sans fenêtres et un dessus plat."""
    h = cote / 2
    p = [(cx - h, cz - h), (cx + h, cz - h), (cx + h, cz + h), (cx - h, cz + h)]
    for k in range(4):
        m.mur(p[k], p[(k + 1) % 4], bas, haut, sol, couleur, False)
    toit_plat(m, [p], haut, couleur)
    return p


def maison(m, coins, base, gouttiere, sol, couleur, cheminees=0, fenetres=True):
    """Rectangle (4 coins) : murs, deux pignons, deux pans de toit ; faîtage dans la longueur ; cheminées sur les pignons."""
    a, b, c, d = coins
    if math.dist(a, b) < math.dist(b, c):
        a, b, c, d = b, c, d, a  # a-b = grand côté
    largeur = math.dist(b, c)
    if math.dist(a, b) > 2.0 * largeur:  # longère : basse et allongée
        gouttiere = min(gouttiere, sol + 4.0)
    faite = gouttiere + 0.42 * largeur  # pente d'environ 40°
    r0 = ((a[0] + d[0]) / 2, (a[1] + d[1]) / 2)
    r1 = ((b[0] + c[0]) / 2, (b[1] + c[1]) / 2)
    for p, q in ((a, b), (b, c), (c, d), (d, a)):
        m.mur(p, q, base, gouttiere, sol, couleur, fenetres)
    vg, vf = (gouttiere - sol, faite - sol) if fenetres else (-1.0, -1.0)
    for p, q, r in ((b, c, r1), (d, a, r0)):  # pignons
        k = [m.sommet(p[0], gouttiere, p[1], couleur, 0.0, vg),
             m.sommet(q[0], gouttiere, q[1], couleur, largeur, vg),
             m.sommet(r[0], faite, r[1], couleur, largeur / 2, vf)]
        m.idx += k
    for p, q, s, t in ((a, b, r1, r0), (d, c, r1, r0)):  # pans
        k = [m.sommet(p[0], gouttiere, p[1], couleur), m.sommet(q[0], gouttiere, q[1], couleur),
             m.sommet(s[0], faite, s[1], couleur), m.sommet(t[0], faite, t[1], couleur)]
        m.idx += [k[0], k[1], k[2], k[0], k[2], k[3]]
    r0 = ((a[0] + d[0]) / 2, (a[1] + d[1]) / 2)
    r1 = ((b[0] + c[0]) / 2, (b[1] + c[1]) / 2)
    long = math.dist(r0, r1)
    for k, (p, q) in enumerate(((r0, r1), (r1, r0))[:cheminees]):
        t = 0.5 / long  # un peu en retrait du pignon
        boite(m, p[0] + (q[0] - p[0]) * t, p[1] + (q[1] - p[1]) * t, 0.7, faite - 1.0, faite + 0.9, sol, couleur)
    return a, b, c, d, gouttiere, faite


def eglise(m, coins, sol, h, couleur):
    """Nef à toit pentu et clocher carré à flèche de pierre sur un petit côté."""
    gouttiere = sol + max(6.0, min(h * 0.55, 12.0))
    a, b, c, d, gouttiere, faite = maison(m, coins, sol - 1.0, gouttiere, sol, couleur, 0, False)
    largeur = math.dist(b, c)
    cote = max(3.5, min(largeur * 0.6, 7.0))
    r0 = ((a[0] + d[0]) / 2, (a[1] + d[1]) / 2)
    r1 = ((b[0] + c[0]) / 2, (b[1] + c[1]) / 2)
    t = cote / 2 / max(math.dist(r0, r1), 1.0)
    cx, cz = r0[0] + (r1[0] - r0[0]) * t, r0[1] + (r1[1] - r0[1]) * t
    haut = max(faite + 4.0, sol + min(max(h, 15.0), 35.0) * 0.7)
    p = boite(m, cx, cz, cote, sol - 1.0, haut, sol, couleur)
    pointe = m.sommet(cx, haut + cote * 2.4, cz, couleur)
    for k in range(4):
        q0, q1 = p[k], p[(k + 1) % 4]
        m.idx += [m.sommet(q0[0], haut, q0[1], couleur), m.sommet(q1[0], haut, q1[1], couleur), pointe]
    return haut + cote * 2.4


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
    natures, usages, sans_hauteur, maisons, eglises = Counter(), Counter(), 0, 0, 0
    zone.eglises = []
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
            eglise_ici = "glise" in (nature or "") or "hapelle" in (nature or "")
            if not industriel and not (r > g + 12 and r > b + 25):  # ardoise, sauf toit de tuiles visible sur la photo
                n = rnd.randint(-6, 6)
                r, g, b = 58 + n, 62 + n, 72 + n
            couleur = [r, g, b, (120 + rnd.randrange(8)) if eglise_ici else rnd.randrange(128) + (128 if industriel else 0)]
            locaux = [[(u - ou, v - ov) for u, v in a] for a in uvs]
            m = par_tuile[(i, j)]
            if eglise_ici:
                rect = Polygon(locaux[0]).minimum_rotated_rectangle
                if rect.area > 30:
                    eglise(m, list(rect.exterior.coords)[:4], sol, h, couleur)
                    eglises += 1
                    zone.eglises.append(zone.lambert(cu, cv))
                    continue
            if residentiel and len(locaux) == 1:
                emprise = Polygon(locaux[0])
                rect = emprise.minimum_rotated_rectangle
                if 20 < emprise.area < 250 and rect.area > 0 and emprise.area / rect.area > 0.85:
                    maison(m, list(rect.exterior.coords)[:4], base, haut, sol, couleur, rnd.choice((0, 1, 1, 2)))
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
    print(f"bâtiments : {len(entites)} ({sans_hauteur} sans hauteur, {maisons} toits à deux pans, {eglises} églises), {total} sommets ; "
          f"natures {natures.most_common(5)} ; usages {usages.most_common(6)}")
    return len(entites)


# types d'arbres : (code, hauteur min, max, largeur / hauteur)
ARBRES = {"chene": (0, 10, 18), "conifere": (1, 15, 25), "hetre": (2, 15, 24), "saule": (3, 6, 11), "arbuste": (4, 3, 6), "pin": (5, 12, 20)}


def arbres(zone, z):
    """Bois et forêts (densité arbres_m2), haies du bocage (BD Haie, un arbre tous les 5-9 m), saules le long des cours d'eau."""
    entites = wfs("BDTOPO_V3:zone_de_vegetation", zone.bbox)
    haies = wfs("BDTOPO_V3:haie", zone.bbox)
    natures = Counter((f.get("properties") or {}).get("nature") for f in entites)
    print(f"végétation : {len(entites)} zones ; natures {natures.most_common(12)} ; haies linéaires {len(haies)}")
    rnd = random.Random(1)
    densite = zone.cfg["arbres_m2"]
    ns = zone.nt * zone.cfg["sous_tuiles"]
    cote = zone.T / ns
    par_tuile = defaultdict(lambda: {"bois": [], "lignes": []})
    comptes = Counter()

    def poser(x, y, t, liste):
        u, v = zone.uv(x, y)
        if not (0 <= u < zone.T and 0 <= v < zone.T):
            return
        si, sj = min(int(u / cote), ns - 1), min(int(v / cote), ns - 1)
        ou, ov = (si + 0.5) * cote, (sj + 0.5) * cote
        code, h0, h1 = ARBRES[t]
        sol = zone.altitude(u, v) - 0.5
        par_tuile[(si, sj)][liste].append(
            struct.pack("<hhhBBBB", round((u - ou) * 10), round((v - ov) * 10), max(-32768, min(32767, round(sol * 10))),
                        min(round(rnd.uniform(h0, h1) * 5), 255), rnd.randrange(256), code, rnd.randrange(256)))
        comptes[t] += 1

    def le_long(geom, pas0, pas1, ecart):
        for l in lignes(geom):
            try:
                ligne = LineString([(p[0], p[1]) for p in l])
            except Exception:
                continue
            d = rnd.uniform(0, pas0)
            while d < ligne.length:
                a, b = ligne.interpolate(d), ligne.interpolate(min(d + 1.0, ligne.length))
                dx, dy = b.x - a.x, b.y - a.y
                n = math.hypot(dx, dy) or 1.0
                e = rnd.uniform(-ecart, ecart)
                yield a.x - dy / n * e, a.y + dx / n * e
                d += rnd.uniform(pas0, pas1)

    for f in entites:
        nature = ((f.get("properties") or {}).get("nature") or "").lower()
        if not any(m in nature for m in ("forêt", "foret", "bois", "haie", "peupleraie")) or ("haie" in nature and haies):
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
            if rnd.random() < part_conif:
                t = "pin" if rnd.random() < 0.5 else "conifere"
            else:
                t = "hetre" if rnd.random() < 0.35 else "chene"
            poser(x, y, t, "bois")
    for f in haies:
        for x, y in le_long(f.get("geometry"), 5.0, 9.0, 0.8):
            r = rnd.random()
            poser(x, y, "arbuste" if r < 0.55 else "chene" if r < 0.9 else "hetre", "lignes")
    for f in wfs("BDTOPO_V3:troncon_hydrographique", zone.bbox):
        for x, y in le_long(f.get("geometry"), 20.0, 45.0, 7.0):
            poser(x, y, "saule", "lignes")
    total, plafond = 0, zone.cfg["arbres_max_sous_tuile"]
    for (si, sj), listes in par_tuile.items():
        liste = listes["lignes"][:plafond]  # haies et berges d'abord, bois complétés au hasard
        reste = plafond - len(liste)
        liste += listes["bois"] if len(listes["bois"]) <= reste else rnd.sample(listes["bois"], reste)
        if liste:
            z.writestr(f"arbres/a_{si}_{sj}.bin", b"".join(liste))
            total += len(liste)
    print(f"arbres : {total} ; {dict(comptes)}")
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
        if t == "clocher" and (c := centre(f)) and any(math.dist(c[:2], e) < 40 for e in getattr(zone, "eglises", [])):
            continue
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
    "prairie": (88, 112, 64), "prairie2": (100, 124, 70), "fourrage": (112, 130, 68), "cereales": (150, 140, 92),
    "ble": (162, 146, 88), "orge": (170, 158, 108), "mais": (122, 132, 72),
    "colza": (150, 150, 82), "cultures": (132, 116, 86), "verger": (92, 118, 66), "lande": (104, 102, 72),
    "feuillus": (52, 74, 44), "coniferes": (40, 60, 42), "haie": (50, 70, 42), "eau": (56, 78, 96),
    "mer": (44, 64, 86), "sport": (96, 126, 70), "estran": (104, 98, 82), "parking": (82, 82, 86), "cimetiere": (86, 96, 76),
    "chemin": (122, 112, 88), "bati": (92, 90, 94), "piste": (62, 62, 66), "rail": (72, 66, 62),
    "ballast": (112, 104, 96), "route3": (138, 134, 124), "route2": (156, 151, 138), "route1": (172, 166, 150),
    "neige": (222, 228, 236),
}
RPG_COULEUR = {1: "ble", 2: "mais", 3: "orge", 4: "cereales", 5: "colza", 6: "colza", 7: "colza",
               8: "cultures", 15: "cultures", 16: "fourrage", 17: "lande", 18: "prairie", 19: "prairie2",
               20: "verger", 21: "verger", 22: "verger", 23: "verger", 24: "cultures", 25: "cultures", 28: "cultures"}


SILLONS = ("cereales", "ble", "orge", "mais", "colza", "cultures")


def _palette():
    """3 nuances par classe (patchwork des parcelles) ; pour les cultures, 8 orientations de sillons en plus (alpha)."""
    couleurs, index = [], {}
    for nom, (r, g, b) in PALETTE.items():
        index[nom] = len(couleurs)
        for d in (0, 13, -12):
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

    def poly(geom, classe, nuance=0, sillons=None, trous="prairie"):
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
                        d.polygon(t, fill=idx[trous])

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
    for (i, j), (im, _) in images.items():  # neige en altitude, limite irrégulière (± 60 m)
        h = zone.alti[(i, j)]
        if max(h) > NEIGE_M - 60:
            n = zone.n
            masque = Image.fromarray(np.asarray(h, np.float32).reshape(n, n)).resize((px, px), Image.BILINEAR)
            grain = Image.fromarray(np.random.default_rng(i * 7 + j).uniform(-60, 60, (n, n)).astype(np.float32)).resize((px, px), Image.BILINEAR)
            im.paste(idx["neige"], (0, 0), Image.fromarray(((np.asarray(masque) + np.asarray(grain)) > NEIGE_M).astype(np.uint8) * 255))
    for f in wfs("BDTOPO_V3:haie", zone.bbox):  # bocage : liseré sombre des haies (talus), visible de loin
        ligne(f.get("geometry"), "haie", 2)
    for f in wfs("BDTOPO_V3:surface_hydrographique", zone.bbox):
        glacier = "glacier" in ((f.get("properties") or {}).get("nature") or "").lower()
        poly(f.get("geometry"), "neige" if glacier else "eau", trous="neige" if glacier else "prairie")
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
