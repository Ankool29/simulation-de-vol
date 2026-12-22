"""Robin DR400/180 - construction sous Blender (python3 dr400.py). Sorties : dr400.blend, dr400.glb.
Repère de travail : x vers l'arrière, y vers le haut, s vers la droite (m), origine du fichier JSBSim.
Repère du jeu (Godot) : X droite, Y haut, -Z avant, origine au centre de gravité à vide (x = -1,45 ; y = -0,18)."""
import bpy, bmesh, math, sys, os
from mathutils import Vector, Matrix
from math import sin, cos, pi, radians, copysign
CG = (-1.45, -0.18)
def P(x, y, s): return Vector((s, -(x - CG[0]), y - CG[1]))   # -> Blender ; l'export glTF donne le repère du jeu
bpy.ops.wm.read_factory_settings(use_empty=True)
COL = bpy.context.scene.collection
MATS = {}
for n, c, r, m in (("base", (.94, .94, .91), .45, 0), ("bande", (.72, .12, .10), .45, 0), ("bande2", (.20, .20, .22), .5, 0),
        ("vitre", (.10, .14, .20), .12, 0), ("sombre", (.12, .12, .13), .7, 0), ("metal", (.60, .62, .64), .35, .6),
        ("pale", (.85, .70, .15), .5, 0), ("feu_rouge", (.9, .1, .08), .3, 0), ("feu_vert", (.1, .85, .2), .3, 0), ("feu_blanc", (.95, .95, .9), .2, 0)):
    k = bpy.data.materials.new(n); k.use_nodes = True; b = k.node_tree.nodes["Principled BSDF"]
    lin = [((v + .055) / 1.055) ** 2.4 if v > .04 else v / 12.92 for v in c]
    b.inputs["Base Color"].default_value = (*lin, 1); b.inputs["Roughness"].default_value = r; b.inputs["Metallic"].default_value = m
    k.diffuse_color = (*lin, 1); MATS[n] = k

class M:
    """Petit constructeur de maille : sommets en repère de travail, faces avec matière."""
    def __init__(s): s.v = []; s.f = []; s.m = []; s.names = []
    def mat(s, n):
        if n not in s.names: s.names.append(n)
        return s.names.index(n)
    def add(s, pts): i = len(s.v); s.v += [P(*p) for p in pts]; return list(range(i, i + len(pts)))
    def face(s, idx, mat): s.f.append(idx); s.m.append(s.mat(mat))
    def loft(s, rings, mat, caps=(True, True), closed=True, matf=None):
        R = [s.add(r) for r in rings]
        for i in range(len(R) - 1):
            n = len(R[i])
            for j in range(n if closed else n - 1):
                k = (j + 1) % n
                s.face([R[i][j], R[i][k], R[i + 1][k], R[i + 1][j]], matf(i, j) if matf else mat)
        if caps[0]: s.face(R[0][::-1], mat)
        if caps[1]: s.face(R[-1], mat)
        return R
    def obj(s, name, pivot=None, parent=None, angle=35, recalc=True, basis=None, dehors=None):
        me = bpy.data.meshes.new(name)
        T = Matrix.Translation(P(*pivot)) if pivot else Matrix.Identity(4)
        if basis: T = T @ basis.to_4x4()
        inv = T.inverted(); me.from_pydata([inv @ v for v in s.v], [], s.f)
        for n in s.names: me.materials.append(MATS[n])
        for p, m in zip(me.polygons, s.m): p.material_index = m
        b = bmesh.new(); b.from_mesh(me)
        bmesh.ops.remove_doubles(b, verts=b.verts, dist=1e-4)
        if recalc: bmesh.ops.recalc_face_normals(b, faces=b.faces)
        if dehors:
            for f in b.faces:
                if f.normal.dot(f.calc_center_median() - inv @ P(*dehors(f.calc_center_median()))) < 0: f.normal_flip()
        b.to_mesh(me); b.free()
        me.shade_smooth(); me.set_sharp_from_angle(angle=radians(angle))
        o = bpy.data.objects.new(name, me); COL.objects.link(o); o.matrix_world = T
        if parent: o.parent = parent; o.matrix_parent_inverse = parent.matrix_world.inverted()
        return o

# ---------- fuselage : x, haut, bas, demi-largeur, ligne de ceinture, exposants haut/bas ----------
ST = [(-3.07, .17, -.33, .30, -.07, 2.2, 2.4), (-2.98, .22, -.42, .385, -.06, 2.3, 2.6), (-2.80, .26, -.48, .435, -.05, 2.5, 2.8), (-2.50, .30, -.53, .475, -.03, 2.6, 3.0),
      (-2.20, .335, -.55, .515, 0, 2.6, 3.2), (-2.05, .36, -.55, .53, .02, 2.5, 3.3), (-1.90, .47, -.545, .545, .03, 2.35, 3.4), (-1.75, .56, -.54, .555, .03, 2.25, 3.4),
      (-1.55, .645, -.53, .565, .03, 2.2, 3.4), (-1.35, .70, -.52, .57, .03, 2.2, 3.4), (-1.10, .73, -.51, .57, .035, 2.25, 3.4), (-.85, .725, -.505, .565, .04, 2.3, 3.4),
      (-.50, .68, -.495, .555, .045, 2.25, 3.4), (-.15, .62, -.485, .53, .05, 2.15, 3.4), (.20, .565, -.47, .49, .055, 2.05, 3.3), (.70, .50, -.425, .42, .06, 2.0, 3.1),
      (1.30, .43, -.355, .325, .065, 2.0, 2.9), (1.90, .355, -.285, .225, .07, 2.0, 2.7), (2.40, .30, -.235, .145, .07, 2.0, 2.5), (2.82, .25, -.19, .07, .06, 2.0, 2.2)]
def interp(x):
    if x <= ST[0][0]: return ST[0][1:]
    for a, b in zip(ST, ST[1:]):
        if x <= b[0]:
            t = (x - a[0]) / (b[0] - a[0]); return tuple(p + (q - p) * t for p, q in zip(a[1:], b[1:]))
    return ST[-1][1:]
def S(x, a, d=0.0):
    """Peau du fuselage. a : 0 = flanc droit à la ceinture, 90 = dessus, 180 = flanc gauche, 270 = dessous ; d = décalage vers l'extérieur."""
    h, b, w, c, eh, eb = interp(x); r = radians(a); co, si = cos(r), sin(r)
    n, t = (eh, h - c) if si >= 0 else (eb, c - b)
    q = (copysign(abs(co) ** (2 / n), co) * (w + d), c + copysign(abs(si) ** (2 / n), si) * (t + d))
    return (x, q[1], q[0])
ANG = [0, 9, 20, 33, 48, 68, 90, 112, 132, 147, 160, 171, 180, 192, 207, 225, 247, 270, 293, 315, 333, 348]
def patch(m, xf, xr, a0, a1, nx, na, mat, d=.012):
    """Panneau posé sur la peau : bords avant/arrière xf(a), xr(a) ; a0(x)/a1(x) angles ; suit les sections du fuselage."""
    g = []
    for i in range(nx + 1):
        t = i / nx; row = []
        for j in range(na + 1):
            u = j / na; am = a0 + (a1 - a0) * u if not callable(a0) else None
            if callable(a0): x = xf + (xr - xf) * t; a = a0(x) + (a1(x) - a0(x)) * u
            else: a = am; f = xf(a) if callable(xf) else xf; r = xr(a) if callable(xr) else xr; x = f + (r - f) * t
            row.append(S(x, a, d))
        g.append(row)
    m.loft(g, mat, caps=(False, False), closed=False)
fus = M()
fus.loft([[S(s[0], a) for a in ANG] for s in ST], "base", caps=(True, True))
fuselage = fus.obj("fuselage", angle=40)
axe = lambda c: ((-c.y + CG[0]), .05, 0)
# verrière : pare-brise d'une pièce, vitres latérales coulissantes, vitres arrière ; montants laissés à la couleur du fuselage
v = M()
haut = lambda a: sin(radians(a))
patch(v, lambda a: -1.80 - .22 * haut(a) ** 1.5, lambda a: -1.40 + .06 * haut(a), 4, 176, 5, 16, "vitre")
for a0, a1 in ((4, 58), (122, 176)):
    patch(v, lambda a: -1.355 + .06 * haut(a), lambda a: -.90, a0, a1, 3, 6, "vitre")
    patch(v, lambda a: -.82, lambda a: .05 - .42 * haut(a) ** 1.3 + .02, a0, min(a1, 54) if a1 < 90 else a1, 6, 6, "vitre") if a1 < 90 else patch(v, lambda a: -.82, lambda a: .05 - .42 * haut(a) ** 1.3 + .02, 126, a1, 6, 6, "vitre")
verriere = v.obj("verriere", parent=fuselage, recalc=False, dehors=axe)
# livrée : bande large qui s'affine vers le nez, filet dessous
b = M()
def g0(x): return -8 - 3 * (x + 3) / 6
def ep(x): return min(1, (x + 2.72) / .5 + .02) * (11 + 15 * max(0, (x + 3.0) / 5.8) ** 1.2)
for c in (0, 1):
    f = (lambda a: a) if c == 0 else (lambda a: 180 - a)
    patch(b, -2.72, 2.80, lambda x: f(g0(x)), lambda x: f(g0(x) - ep(x)), 32, 4, "bande", .011)
    patch(b, -2.45, 2.80, lambda x: f(g0(x) - ep(x) - 3.5), lambda x: f(g0(x) - ep(x) - 11), 30, 2, "bande2", .011)
patch(b, -2.240, -2.210, 2, 178, 1, 16, "bande2", .010)   # joint du capot moteur
b.obj("livree", parent=fuselage, recalc=False, dehors=axe)

# ---------- voilure ----------
def profil(n=9, e=.12, k=.022, x0=0., x1=1.):
    """Profil creux (approché du 43012 modifié) entre x0 et x1 de la corde, boucle dessus arrière -> avant -> dessous arrière."""
    def y(x): return 5 * e * (.2969 * x ** .5 - .126 * x - .3516 * x * x + .2843 * x ** 3 - .1015 * x ** 4) + .0015
    def c(x): return k * (1 - ((x - .22) / .78) ** 2) if x > .22 else k * (1 - ((.22 - x) / .22) ** 2)
    X = [x0 + (x1 - x0) * (1 - cos(pi / 2 * i / n)) if x0 == 0 else x0 + (x1 - x0) * i / n for i in range(n + 1)]
    return [(x, c(x) + y(x)) for x in X[::-1]] + [(x, c(x) - y(x)) for x in (X[1:] if x0 == 0 else X)]
SA, SB, YB, CR, CT, LER = 2.75, 4.36, -.40, 1.71, 1.18, -1.78     # cassure, saumon, corde d'emplanture et de saumon
D14 = radians(14)
def bord(s):   # bord d'attaque, corde, hauteur, à l'abscisse latérale s
    a = abs(s)
    if a <= SA: return LER, CR, YB
    t = (a - SA) / (SB - SA); return LER + .15 * t, CR + (CT - CR) * t, YB + (a - SA) * math.tan(D14)
def coupe(s, x0, x1, n, e=.12, dl=0.):
    le, c, y = bord(s); return [(le + p[0] * c, y + p[1] * c, s) for p in profil(n, e if abs(s) <= SA else e - .01 * (abs(s) - SA) / (SB - SA), x0=x0, x1=x1)]
CV, CA = 1 - .165 / CR, 1 - .36 / 1.45   # articulation des volets (corde 0,165 m) et des ailerons (~0,36 m)
w = M(); ail = []
for sg in (-1, 1):
    w.loft([coupe(sg * s, 0, 1, 9) for s in (.30, .66)], "base", caps=(False, True))
    w.loft([coupe(sg * s, 0, CV, 9) for s in (.66, 1.4, 2.1, 2.74)], "base")
    w.loft([coupe(sg * s, 0, CA, 9) for s in (2.74, 3.3, 3.85, 4.27)], "base")
    # saumon arrondi
    le, c, y = bord(4.27); R = [coupe(sg * 4.27, 0, 1, 9)]
    for ds, k in ((.05, .93), (.08, .72), (.09, .35)):
        R.append([(le + c * .45 + (q[0] - le - c * .45) * (.97 if k > .9 else .9 if k > .5 else .8), y + .02 * (1 - k) + ds * .25 + (q[1] - y) * k, sg * (4.27 + ds)) for q in R[0]])
    w.loft(R, "bande")
    # emplanture : raccord aile-fuselage
    w.loft([[(LER - .07 * (1 - t) ** 2 + p[0] * (CR + .16 * (1 - t) ** 2), YB + p[1] * CR * (1 + .30 * (1 - t) ** 2), sg * (.52 + .16 * t)) for p in profil(9)] for t in (0, .25, .5, .75, 1)], "base", caps=(False, False))
aile = w.obj("aile", parent=fuselage, angle=38)
def gouverne(nom, sg, s0, s1, frac, mat):
    m = M(); m.loft([coupe(sg * s, frac + .004, 1, 4) for s in (s0, (s0 + s1) / 2, s1)], mat)
    def ch(s): le, c, y = bord(s); return (le + frac * c, y + .012 * c, sg * s)
    a, z = P(*ch(s0)), P(*ch(s1)); ax = (z - a).normalized() * sg          # axe X de la gouverne = charnière (vers la droite)
    up = Vector((0, 0, 1)); fy = up.cross(ax).normalized(); uz = ax.cross(fy)
    piv = bpy.data.objects.new(nom + "_axe", None); COL.objects.link(piv); piv.empty_display_size = .15
    B = Matrix((ax, fy, uz)).transposed(); mid = ch((s0 + s1) / 2)
    piv.matrix_world = Matrix.Translation(P(*mid)) @ B.to_4x4(); piv.parent = aile; piv.matrix_parent_inverse = aile.matrix_world.inverted()
    bpy.context.view_layer.update()
    return m.obj(nom, pivot=mid, parent=piv, basis=B)
for sg, l in ((-1, "g"), (1, "d")):
    gouverne("volet_" + l, sg, .68, 2.72, CV, "base"); gouverne("aileron_" + l, sg, 2.78, 4.26, CA, "base")

# ---------- empennage ----------
def symm(x0, c, y, s, e, n=6, a=0., b=1.):
    yy = lambda x: 5 * e * (.2969 * x ** .5 - .126 * x - .3516 * x * x + .2843 * x ** 3 - .1015 * x ** 4) + .003
    X = [a + (b - a) * (1 - cos(pi / 2 * i / n)) if a == 0 else a + (b - a) * i / n for i in range(n + 1)]
    return [(x0 + x * c, y + yy(x) * c, s) for x in X[::-1]] + [(x0 + x * c, y - yy(x) * c, s) for x in (X[1:] if a == 0 else X)]
h = M(); YH = .155
def bout(s): return [(2.14 + .10 + (p[0] - 2.24) * .92, YH + (p[1] - YH) * .45, s) for p in symm(2.14, .81, YH, 0, .10)]
h.loft([bout(-1.65)] + [symm(2.14, .81, YH, s, .10) for s in (-1.61, -.8, 0, .8, 1.61)] + [bout(1.65)], "base", matf=lambda i, j: "bande" if i in (0, 5) else "base")
prof = h.obj("profondeur", pivot=(2.36, YH, 0), parent=fuselage)
for q, sg in (("g", -1), ("d", 1)):
    t = M(); t.loft([[(2.95, YH + .011, s), (3.09, YH + .003, s), (3.09, YH - .003, s), (2.95, YH - .011, s)] for s in (sg * .10, sg * .91)], "bande")
    t.obj("anti_tab_" + q, pivot=(2.95, YH, 0), parent=prof)
# dérive et gouvernail : contours latéraux (avant, arrière) par hauteur
HB = lambda y: 2.835 + (y + .19) * (3.06 - 2.835) / 1.30     # ligne de charnière
def fin(y, av, ar, e, a=0., b=1., n=6):
    c = ar - av; return [(p[0], y, p[1]) for p in symm(av, c, 0, 0, e, n, a, b)]
d = M(); d.loft([fin(-.17, 2.55, HB(-.17), .10), fin(.05, 2.30, HB(.05), .10), fin(.20, 1.80, HB(.20), .10), fin(.30, 2.02, HB(.30), .13), fin(.42, 2.24, HB(.42), .13), fin(.62, 2.45, HB(.62), .13), fin(.88, 2.70, HB(.88), .13), fin(1.06, 2.875, HB(1.06), .14), fin(1.105, 2.95, HB(1.105), .10)], "base")
d.obj("derive", parent=fuselage, angle=45)
r = M()
def rud(y, ar, e): x = HB(y) + .008; c = ar - x; return [(x, y, e), (x + .06, y, e * 1.02), (x + c * .55, y, e * .55), (ar, y, .004), (ar, y, -.004), (x + c * .55, y, -e * .55), (x + .06, y, -e * 1.02), (x, y, -e)]
AR = lambda y: 3.265 + (y + .19) * (3.48 - 3.265) / 1.30
r.loft([rud(-.17, 3.22, .035), rud(-.12, AR(-.12), .045), rud(.25, AR(.25), .05), rud(.70, AR(.7), .042), rud(1.06, AR(1.06), .034), rud(1.105, 3.45, .022)], "bande")
r.obj("direction", pivot=(HB(.45), .45, 0), parent=fuselage, basis=(P(HB(1), 1, 0) - P(HB(0), 0, 0)).to_track_quat('Z', 'X').to_matrix() @ Matrix.Identity(3) if 0 else None)

# ---------- hélice ----------
YP = .02; XP = -3.15
hel = bpy.data.objects.new("helice", None); COL.objects.link(hel); hel.matrix_world = Matrix.Translation(P(XP, YP, 0)); hel.parent = fuselage; hel.empty_display_size = .2
bpy.context.view_layer.update()
c = M(); N = 14
c.loft([[(x, YP + rr * sin(2 * pi * i / N), rr * cos(2 * pi * i / N)) for i in range(N)] for x, rr in ((-3.48, .012), (-3.45, .045), (-3.37, .088), (-3.26, .125), (-3.15, .148), (-3.075, .155))], "bande")
c.obj("cone", pivot=(XP, YP, 0), parent=hel, angle=50)
p = M()
for sg in (1, -1):
    R = []
    for i in range(9):
        f = i / 8; ra = .10 + (.965 - .10) * f; cd = (.115 + .06 * sin(pi * min(1, f * 1.15))) * (1 if f < .95 else .7); be = radians(48 - 32 * f); e = .024 * (1 - .65 * f)
        prof_ = ((-.5, 0), (-.25, .8), (.1, 1), (.5, .15), (.5, -.15), (.1, -.35), (-.25, -.3))
        R.append([(XP + (u * sin(be)) * cd - vv * e * cos(be), YP + sg * ra, sg * (u * cos(be) * cd + vv * e * sin(be))) for u, vv in prof_])
    p.loft(R, "sombre", matf=lambda i, j: "pale" if i == 7 else "sombre")
p.obj("pales", pivot=(XP, YP, 0), parent=hel)

# ---------- train caréné (roues aux points de contact JSBSim) ----------
SOL = -1.11; RR = .175
def roue(nom, x, s):
    m = M(); L = .075; y = SOL + RR; K = 16
    m.loft([[(x + rr * cos(2 * pi * i / K), y + rr * sin(2 * pi * i / K), s + o) for i in range(K)] for o, rr in ((-L, .10), (-L, .15), (-L * .55, RR), (L * .55, RR), (L, .15), (L, .10))], "sombre", matf=lambda i, j: "sombre")
    m.obj(nom, pivot=(x, y, s), parent=fuselage, angle=50)
def sabot(x, s, y1, xh, ch, cb):
    m = M(); R = []
    for dx, hh, bb, l in ((-.30, .005, .005, .005), (-.285, .045, .05, .045), (-.22, .10, .095, .085), (-.10, .145, .125, .11), (.05, .15, .13, .113), (.22, .125, .095, .095), (.42, .075, .05, .06), (.60, .025, .015, .02), (.66, .004, .004, .004)):
        cy = SOL + .235 + (.03 * max(0, dx) / .66); R.append([(x + dx, cy + (hh if sin(q) > 0 else bb) * copysign(abs(sin(q)) ** .85, sin(q)), s + l * copysign(abs(cos(q)) ** .8, cos(q))) for q in [2 * pi * i / 12 for i in range(12)]])
    m.loft(R, "base")
    sec = lambda x0, c, y: [(x0, y, s), (x0 + c * .25, y, s + .045), (x0 + c * .6, y, s + .035), (x0 + c, y, s), (x0 + c * .6, y, s - .035), (x0 + c * .25, y, s - .045)]
    m.loft([sec(xh, ch, y1), sec(xh - .02, (ch + cb) / 2, (y1 + SOL + .36) / 2), sec(x - .12, cb, SOL + .33)], "base", caps=(False, False))
    return m
for nom, x, s, a in (("train_avant", -2.57, 0, (-.46, -2.62, .36, .30)), ("train_gauche", -1.02, -1.24, (-.42, -1.06, .36, .30)), ("train_droit", -1.02, 1.24, (-.42, -1.06, .36, .30))):
    sabot(x, s, *a).obj(nom, parent=fuselage, angle=45); roue("roue_" + nom[6:], x, s)

# ---------- détails ----------
t = M()
def tube(a, b_, r0, mat, n=8, r1=None):
    A, B_ = Vector(a), Vector(b_); z = (B_ - A).normalized(); u = z.orthogonal().normalized(); vv = z.cross(u); r1 = r0 if r1 is None else r1
    t.loft([[tuple(q + (u * cos(2 * pi * i / n) + vv * sin(2 * pi * i / n)) * rr) for i in range(n)] for q, rr in ((A, r0), (B_, r1))], mat)
tube((-2.62, -.40, .30), (-2.48, -.64, .32), .045, "metal")                                   # échappement
tube((1.08, .42, 0), (1.42, .80, 0), .009, "sombre", 5, .005)                                   # antenne VHF
tube((.86, .45, 0), (.86, .53, 0), .035, "feu_rouge", 8, .022)                                  # feu à éclats
tube((3.22, -.14, 0), (3.40, -.24, 0), .012, "metal", 5)                                       # sabot de queue
tube((-1.70, -.42, -2.60), (-1.55, -.53, -2.60), .012, "metal", 5); tube((-1.55, -.53, -2.60), (-1.98, -.53, -2.60), .011, "metal", 5)  # Pitot
tube((-.35, -.40, -.72), (-.22, -.62, -.72), .012, "metal", 5); tube((-.35, -.40, .72), (-.22, -.62, .72), .012, "metal", 5)   # marchepieds
for sg in (-1, 1):                                                                               # entrées d'air du capot
    t.loft([[(x, -.035 + ry * sin(2 * pi * i / 12), sg * .212 + rx * cos(2 * pi * i / 12)) for i in range(12)] for x, rx, ry in ((-3.078, .068, .072), (-3.05, .06, .064))], "sombre")
    le, cc, yy = bord(4.30); 
    t.loft([[(le + .30 * k, yy + .035 + .03 * r_ * sin(q), sg * (4.33 + .03 * r_ * cos(q))) for q in [2 * pi * i / 8 for i in range(8)]] for k, r_ in ((-.05, .1), (.05, .8), (.3, 1), (.6, .7), (.75, .1))], "feu_rouge" if sg < 0 else "feu_vert")
t.loft([[(x, -.27 + rz * .055 * sin(2 * pi * i / 12), rz * .16 * copysign(abs(cos(2 * pi * i / 12)) ** .7, cos(2 * pi * i / 12))) for i in range(12)] for x, rz in ((-3.078, 1), (-3.05, .9))], "sombre")  # prise d'air basse
le = LER; pr = [q for q in profil(9) if q[0] < .055]                                               # phare dans le bord d'attaque gauche
t.loft([[(le - .006 + q[0] * CR, YB + q[1] * CR * 1.02, s) for q in pr] for s in (-2.30, -1.98)], "feu_blanc", caps=(False, False), closed=False)
t.obj("details", parent=fuselage, angle=45)

bpy.context.view_layer.update()
if __name__ == "__main__":
    ici = os.path.dirname(os.path.abspath(__file__))
    bpy.ops.wm.save_as_mainfile(filepath=ici + "/dr400.blend", compress=True)
    bpy.ops.export_scene.gltf(filepath=ici + "/dr400.glb", export_format="GLB", export_yup=True, export_apply=True)
    tri = 0; lo = Vector((9,) * 3); hi = -lo
    for o in bpy.data.objects:
        if o.type == "MESH":
            o.data.calc_loop_triangles(); n = len(o.data.loop_triangles); tri += n
            for q in o.data.vertices:
                k = o.matrix_world @ q.co; lo = Vector(map(min, lo, k)); hi = Vector(map(max, hi, k))
            print(f"{o.name:16} {n:5}")
    print("triangles", tri, "| envergure %.2f longueur %.2f hauteur %.2f sol %.2f" % (hi.x - lo.x, hi.y - lo.y, hi.z - lo.z, lo.z))
