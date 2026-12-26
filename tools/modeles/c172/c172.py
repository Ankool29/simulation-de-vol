"""Cessna 172 (python3 c172.py) -> c172.blend, c172.glb. Cotes : docs/AVIONS.md ; roues aux points de contact de jsbsim/aircraft/c172x."""
import sys, os
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
from commun import *
SOL = -1.40
F = Fuselage([(-1.96, .03, -.44, .30, -.20, 2.4, 2.4), (-1.90, .085, -.52, .40, -.20, 2.6, 2.6), (-1.70, .125, -.59, .465, -.19, 2.8, 3.0), (-1.30, .16, -.655, .505, -.16, 2.9, 3.2),
    (-.98, .19, -.70, .52, -.11, 2.9, 3.4), (-.80, .315, -.73, .53, -.07, 2.7, 3.6), (-.60, .455, -.75, .54, -.04, 2.8, 3.8), (-.40, .575, -.765, .548, -.02, 3.2, 4.0), (-.15, .615, -.77, .55, 0, 3.6, 4.0),
    (.60, .615, -.77, .55, 0, 3.6, 4.0), (1.05, .59, -.745, .535, 0, 3.4, 3.8), (1.35, .53, -.70, .50, 0, 3.0, 3.4), (1.80, .425, -.62, .43, .01, 2.6, 3.0), (2.50, .345, -.485, .335, .02, 2.4, 2.8),
    (3.40, .29, -.32, .235, .04, 2.3, 2.6), (4.30, .235, -.17, .15, .06, 2.2, 2.4), (5.10, .185, -.055, .075, .08, 2.1, 2.2), (5.52, .16, .01, .03, .09, 2, 2)])
fus = F.maille().obj("fuselage", angle=40)
axe = lambda c: (-c.y, 0, 0)
H = lambda a: sin(radians(a))

# vitres : pare-brise jusqu'à l'aile, porte, arrière, lunette panoramique
v = M()
F.patch(v, lambda a: -.80 - .16 * H(a), lambda a: -.47 + .09 * H(a) ** .5, 6, 174, 5, 16, "vitre")
F.cotes(v, lambda a: -.40 + .10 * (1 - H(a)), lambda a: .30, 4, 38, 4, 5, "vitre")
F.cotes(v, lambda a: .40, lambda a: 1.12 - .30 * H(a) ** .7, 4, 38, 4, 5, "vitre")
F.patch(v, lambda a: 1.30, lambda a: 1.62 + .22 * H(a) ** 2, 22, 158, 4, 14, "vitre")
v.obj("vitres", parent=fus, recalc=False, dehors=axe)
# livrée : bande qui remonte vers la queue, filet, joints de porte et de capot
b = M()
bas = lambda x: -9 + 5 * max(0, x - 1) / 4.4
ep = lambda x: 9 + 9 * max(0, x + 1.9) / 7.4
F.cotes(b, -1.86, 5.46, lambda x: bas(x), lambda x: bas(x) - ep(x), 26, 3, "bande", .010)
F.cotes(b, -1.80, 5.40, lambda x: bas(x) - ep(x) - 4, lambda x: bas(x) - ep(x) - 9, 22, 2, "bande2", .010)
F.patch(b, -1.035, -1.012, 0, 180, 1, 16, "bande2", .009)
for x in (-.445, .345): F.cotes(b, x, x + .018, 36, -52, 1, 9, "bande2", .013)
b.obj("livree", parent=fus, recalc=False, dehors=axe)

# aile haute : corde 1,63 m jusqu'à 2,9 m, puis effilée ; dièdre 1,7°
def bord(s):
    y = .552 + .03 * s
    if s <= 2.9: return -.38, 1.63, y
    t = (s - 2.9) / 2.6; return -.38 + .14 * t, 1.63 - .50 * t, y
V = Voilure(bord, lambda s: .125 if s < 2.9 else .125 - .015 * (s - 2.9) / 2.6)
CV, CA = .72, .74
w = M()
w.loft([V.coupe(s) for s in (-.60, 0, .60)], "base")
for sg in (-1, 1):
    w.loft([V.coupe(sg * s, 0, CV) for s in (.60, 1.7, 2.88)], "base")
    w.loft([V.coupe(sg * s) for s in (2.88, 2.93)], "base")
    w.loft([V.coupe(sg * s, 0, CA) for s in (2.93, 4.0, 5.12)], "base")
    w.loft([V.coupe(sg * s) for s in (5.12, 5.28)], "base")
    V.saumon(w, sg, 5.28, ((.08, .92), (.15, .68), (.20, .32)), "bande")
    w.lame((-.02, -.60, sg * .53), (.02, .575, sg * 2.62), .15, .05, "base")   # hauban
aile = w.obj("aile", parent=fus, angle=38)
for sg, l in ((-1, "g"), (1, "d")):
    V.gouverne("volet_" + l, sg, .62, 2.86, CV, "base", aile); V.gouverne("aileron_" + l, sg, 2.95, 5.10, CA, "base", aile)

# empennage : plan fixe 3,4 m, profondeur, dérive en flèche avec raccord dorsal, gouvernail
YH, XC = .115, 5.05
le = lambda s: 4.30 + .16 * abs(s) / 1.7
te = lambda s: 5.60 - .10 * abs(s) / 1.7
fr = lambda s: (XC - le(s)) / (te(s) - le(s))
h = M(); h.loft([symm(le(s), te(s) - le(s), YH, s, e, 6, 0, fr(s)) for s, e in ((-1.70, .05), (-1.64, .09), (-.8, .09), (0, .09), (.8, .09), (1.64, .09), (1.70, .05))], "base")
h.obj("plan_fixe", parent=fus)
pr = M()
for sg in (-1, 1): pr.loft([symm(le(s), te(s) - le(s), YH, sg * s, e, 3, fr(s) + .006, 1) for s, e in ((.10, .09), (.9, .09), (1.64, .09), (1.70, .05))], "bande")
pr.obj("profondeur", pivot=(XC, YH, 0), parent=fus)
HB = lambda y: 5.36 + (y - .1) * .20
d = M(); plan_vertical(d, [(y, a, HB(y)) for y, a in ((.10, 2.60), (.30, 2.95), (.37, 3.50), (.45, 4.05), (.56, 4.42), (.75, 4.66), (1.0, 4.91), (1.24, 5.15), (1.30, 5.26))], "base", .07)
d.obj("derive", parent=fus, angle=45)
g = M()
AR = lambda y: 5.80 + (y - .1) * .20
plan_vertical(g, [(.03, HB(.03) + .01, AR(.03) - .10), (.08, HB(.08) + .01, AR(.08)), (.6, HB(.6) + .01, AR(.6)), (1.24, HB(1.24) + .01, AR(1.24)), (1.30, HB(1.3) + .01, AR(1.3) - .05)], "bande", .16, n=5)
g.obj("direction", pivot=(HB(.6), .6, 0), parent=fus)
helice("helice", -2.03, -.20, 0, .95, fus, .22)

# train fixe : jambes principales inclinées, carénages
t = M()
for sg in (-1, 1):
    t.lame((.36, -.70, sg * .40), (.437, SOL + .30, sg * 1.21), .12, .045, "base")
    sabot(t, .437, SOL, sg * 1.276, 1.0); roue(t, .437, SOL + .20, sg * 1.276, .20)
t.lame((-1.22, -.60, 0), (-1.214, SOL + .33, 0), .10, .07, "metal"); sabot(t, -1.214, SOL, 0, .92); roue(t, -1.214, SOL + .18, 0, .18)
t.obj("train", parent=fus, angle=45)
# détails : prises d'air, échappement, antennes, Pitot, feux, phare de capot
e = M()
for sg in (-1, 1):
    e.ellipse(-1.965, -.14, sg * .24, ((0, .085, .055), (.03, .075, .045)), "sombre")
e.ellipse(-1.968, -.36, 0, ((0, .10, .045), (.03, .09, .04)), "feu_blanc")
e.tube((-1.30, -.58, .24), (-1.12, -.80, .26), .035, "metal")
for x, y in ((1.95, .39), (2.75, .32)): e.tube((x, y, 0), (x + .26, y + .30, 0), .010, "sombre", 5, .005)
e.tube((5.60, 1.29, 0), (5.60, 1.37, 0), .030, "feu_rouge", 8, .018)
e.tube((-.30, .52, -3.6), (-.62, .52, -3.6), .012, "metal", 5); e.tube((-.10, .62, -3.6), (-.30, .52, -3.6), .012, "metal", 5)
feux(e, .15, bord(5.48)[2] + .02, 5.47)
e.obj("details", parent=fus, angle=45)
exporter(__file__, "c172")
