"""Cessna 310 nez court (python3 c310.py) -> c310.blend, c310.glb. Cotes : docs/AVIONS.md ; roues aux points de contact de jsbsim/aircraft/c310."""
import sys, os
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
from commun import *
SOL = -1.006
F = Fuselage([(-3.57, .34, .14, .07, .24, 2, 2), (-3.52, .41, .06, .17, .23, 2, 2), (-3.35, .505, -.03, .29, .22, 2.1, 2.2), (-3.00, .605, -.10, .405, .23, 2.2, 2.5), (-2.50, .70, -.145, .505, .26, 2.3, 2.8),
    (-2.00, .775, -.17, .575, .30, 2.4, 3.0), (-1.68, .82, -.18, .605, .34, 2.5, 3.2), (-1.45, .93, -.185, .62, .37, 2.4, 3.3), (-1.20, 1.06, -.19, .63, .39, 2.5, 3.4), (-.92, 1.165, -.19, .64, .40, 2.7, 3.4),
    (-.55, 1.205, -.19, .645, .40, 2.8, 3.4), (.30, 1.205, -.185, .64, .40, 2.8, 3.4), (1.00, 1.155, -.155, .605, .41, 2.6, 3.2), (1.70, 1.07, -.08, .53, .43, 2.4, 3.0), (2.40, 1.005, .05, .42, .47, 2.3, 2.7),
    (3.20, .965, .24, .30, .56, 2.2, 2.5), (4.10, .945, .46, .17, .66, 2.1, 2.3), (4.80, .935, .63, .07, .76, 2, 2.1), (5.02, .92, .72, .03, .81, 2, 2)])
fus = F.maille().obj("fuselage", angle=40)
axe = lambda c: (-c.y, .4, 0)
H = lambda a: sin(radians(a))

v = M()
for a0, a1 in ((9, 88.5), (91.5, 171)):   # pare-brise en deux parties
    F.patch(v, lambda a: -1.47 - .16 * H(a), lambda a: -1.10 + .13 * H(a), a0, a1, 4, 8, "vitre")
F.cotes(v, lambda a: -1.02 + .13 * H(a), lambda a: -.30, 9, 44, 4, 5, "vitre")
F.cotes(v, lambda a: -.20, lambda a: .48, 9, 44, 4, 5, "vitre")
F.cotes(v, lambda a: .60, lambda a: 1.30 - .45 * H(a), 11, 42, 4, 4, "vitre")
v.obj("vitres", parent=fus, recalc=False, dehors=axe)
b = M()
bas = lambda x: -4 - 2 * (x + 3.4) / 8
ep = lambda x: min(1, (x + 3.42) / .7 + .05) * (10 + 9 * max(0, x + 3.4) / 8.4)
F.cotes(b, -3.40, 4.95, lambda x: bas(x), lambda x: bas(x) - ep(x), 22, 2, "bande", .010)
F.cotes(b, -3.10, 4.90, lambda x: bas(x) - ep(x) - 4, lambda x: bas(x) - ep(x) - 9, 18, 1, "bande2", .010)
F.patch(b, -2.36, -2.335, 0, 180, 1, 16, "bande2", .009)            # trappe à bagages du nez
for x in (-.255, .53): F.patch(b, x, x + .018, 48, -48, 1, 10, "bande2", .013)   # porte, à droite sur le 310
b.obj("livree", parent=fus, recalc=False, dehors=axe)

# aile basse : corde 1,75 m à l'emplanture, dièdre 5°, bord d'attaque légèrement en flèche
D = .0875
def bord(s):
    t = max(0, s - .6) / 4.7; return -.46 + .20 * t, 1.75 - .52 * t, -.02 + D * max(0, s - .6)
V = Voilure(bord, lambda s: .16 - .05 * s / 5.3, .015)
CV, CA = .76, .73
w = M()
for sg in (-1, 1):
    # raccord d'emplanture : l'aile s'élargit contre le fuselage
    def racc(t):
        le_, c, y = bord(.6); g = (1 - t) ** 2
        return [(le_ - .10 * g + p * (c + .28 * g), y + q * c * (1 + .35 * g), sg * (.50 + .20 * t)) for p, q in profil(8, V.ep(.6), .015)]
    w.loft([racc(t) for t in (0, .35, .7, 1)], "base", caps=(False, False))
    w.loft([V.coupe(sg * s, 0, CV) for s in (.70, 3.38)], "base")
    w.loft([V.coupe(sg * s) for s in (3.38, 3.43)], "base")
    w.loft([V.coupe(sg * s, 0, CA) for s in (3.43, 5.02)], "base")
    w.loft([V.coupe(sg * s) for s in (5.02, 5.30)], "base")
aile = w.obj("aile", parent=fus, angle=38)
for sg, l in ((-1, "g"), (1, "d")):
    V.gouverne("volet_" + l, sg, 2.20, 3.36, CV, "base", aile); V.gouverne("aileron_" + l, sg, 3.45, 5.00, CA, "base", aile)
    V.gouverne("volet_int_" + l, sg, .72, 1.42, CV, "base", aile)

# nacelles : capot rectangulaire arrondi devant, pointe derrière l'aile
n = M()
def anneau(x, l, haut, bas_, s, e=3.0, N=16):
    c, r = (haut + bas_) / 2, (haut - bas_) / 2
    return [(x, c + r * copysign(abs(sin(q)) ** (2 / e), sin(q)), s + l * copysign(abs(cos(q)) ** (2 / e), cos(q))) for q in [2 * pi * i / N for i in range(N)]]
for sg in (-1, 1):
    s = sg * 1.8
    n.loft([anneau(*c[:4], s, c[4]) for c in ((-2.50, .30, .42, .00, 2.6), (-2.44, .365, .49, -.08, 2.8), (-2.20, .405, .545, -.15, 3.0), (-1.60, .415, .565, -.20, 3.2), (-.90, .405, .545, -.225, 3.2),
        (-.30, .375, .49, -.225, 3.0), (.40, .32, .41, -.18, 2.7), (1.00, .235, .335, -.08, 2.4), (1.50, .13, .265, .03, 2.2), (1.85, .03, .19, .11, 2))], "base")
    n.loft([anneau(x, .418 + (.0), .572, -.205, s, 3.2) for x in (-1.52, -1.50)], "bande2", caps=(False, False))
    for sx in (-1, 1): n.ellipse(-2.505, .22, s + sx * .20, ((0, .065, .085), (.03, .055, .075)), "sombre")      # entrées d'air
    n.ellipse(-2.35, -.115, s, ((-.14, .15, .035), (-.05, .15, .05), (.2, .12, .03)), "sombre")                 # prise d'huile
    n.tube((-.55, -.02, s + sg * .37), (-.10, -.10, s + sg * .41), .045, "metal")                                # échappement
n.obj("nacelles", parent=aile, angle=45)
for sg, l in ((-1, "g"), (1, "d")): helice("helice_" + l, -2.57, .22, sg * 1.8, .99, fus, .34, .165, (44, 18))

# réservoirs de bout d'aile « Stabila-Tip » : fuseau relevé vers l'extérieur, petite dérive arrière
k = M()
yt = bord(5.30)[2]
for sg in (-1, 1):
    x0, s0 = .25, sg * 5.36
    prof = ((-1.72, .015), (-1.62, .085), (-1.35, .165), (-.85, .235), (-.2, .262), (.45, .235), (1.05, .165), (1.50, .085), (1.75, .015))
    k.loft([[(x0 + dx, yt + .05 + .03 * dx * 0 + rr * 1.0 * sin(q) + .02 * max(0, dx), s0 + rr * .96 * cos(q)) for q in [2 * pi * i / 14 for i in range(12)]] for dx, rr in prof], "bande")
    k.loft([[(a, yt + .05 + u * .9, s0 + sg * u * .45) for a in (x, x + c * .4, x + c)] + [(x + c * .4, yt + .05 + u * .9, s0 + sg * u * .45 + .012)] for x, c, u in ((1.18, .62, .06), (1.48, .42, .34))], "bande")
feux(k, .05, yt + .07, 5.625)
k.obj("reservoirs", parent=aile, angle=45)

# empennage : plan fixe 5,2 m, dérive en flèche
YH, XC = .84, 4.62
le = lambda s: 3.80 + .34 * abs(s) / 2.58
te = lambda s: 5.03 - .12 * abs(s) / 2.58
fr = lambda s: (XC - le(s)) / (te(s) - le(s))
h = M(); h.loft([symm(le(s), te(s) - le(s), YH, s, e, 6, 0, fr(s)) for s, e in ((-2.58, .05), (-2.50, .09), (0, .09), (2.50, .09), (2.58, .05))], "base")
h.obj("plan_fixe", parent=fus)
pr = M()
for sg in (-1, 1): pr.loft([symm(le(s), te(s) - le(s), YH, sg * s, e, 3, fr(s) + .006, 1) for s, e in ((.10, .09), (1.3, .09), (2.50, .09), (2.58, .05))], "bande")
pr.obj("profondeur", pivot=(XC, YH, 0), parent=fus)
HB = lambda y: 4.66 + (y - .85) * .36
AR = lambda y: 5.14 + (y - .85) * .18
d = M(); plan_vertical(d, [(y, a, HB(y)) for y, a in ((.88, 2.30), (1.00, 2.75), (1.06, 3.30), (1.16, 3.62), (1.40, 3.88), (1.70, 4.20), (1.93, 4.45), (2.00, 4.60))], "base", .075)
d.obj("derive", parent=fus, angle=45)
g = M(); plan_vertical(g, [(.76, HB(.76) + .01, AR(.76) - .10), (.84, HB(.84) + .01, AR(.84)), (1.4, HB(1.4) + .01, AR(1.4)), (1.93, HB(1.93) + .01, AR(1.93)), (2.00, HB(2.0) + .01, AR(2.0) - .05)], "bande", .14, n=5)
g.obj("direction", pivot=(HB(1.4), 1.4, 0), parent=fus)

# train rentrant : pivot en haut de chaque jambe (avant : recule ; principales : vers l'intérieur) ; trappes solidaires
def train(nom, x, s, haut, r, trappes):
    m = M(); y = SOL + r
    m.tube((x, haut, s), (x, y + .14, s), .042, "metal"); m.tube((x, y + .30, s), (x, y, s), .028, "metal")
    e_ = .10 if s <= 0 else -.10
    m.tube((x, y + .16, s), (x, y + .16, s + e_), .022, "metal", 6); m.tube((x, y + .16, s + e_), (x, y, s + e_), .022, "metal", 6); m.tube((x, y, s + e_), (x, y, s), .022, "metal", 6)
    roue(m, x, y, s, r, .065, 12)
    for ds, l, b_ in trappes: m.loft([[(x + a, haut + .02, s + ds), (x + a, haut + .02, s + ds + .015), (x + a, b_, s + ds + .015), (x + a, b_, s + ds)] for a in (-l, l)], "base")
    m.obj(nom, pivot=(x, haut, s), parent=fus, angle=45)
train("train_avant", -2.70, 0, -.10, .18, ((-.16, .26, -.42), (.145, .26, -.42)))
train("train_gauche", .12, -1.8, -.12, .22, ((-.19, .24, -.62),))
train("train_droit", .12, 1.8, -.12, .22, ((.175, .24, -.62),))
# détails
e = M()
e.tube((1.75, 1.05, 0), (2.02, 1.36, 0), .010, "sombre", 5, .005); e.tube((2.75, .97, 0), (3.0, 1.26, 0), .010, "sombre", 5, .005)
e.tube((-.40, 1.19, 0), (-.40, 1.27, 0), .035, "feu_rouge", 8, .020)
e.tube((-3.05, -.08, -.10), (-3.05, -.18, -.10), .012, "metal", 5); e.tube((-3.05, -.18, -.10), (-3.32, -.18, -.10), .011, "metal", 5)
e.ellipse(-3.572, .24, 0, ((-.012, .035, .035), (.03, .05, .05)), "feu_blanc")
e.obj("details", parent=fus, angle=45)
exporter(__file__, "c310")
