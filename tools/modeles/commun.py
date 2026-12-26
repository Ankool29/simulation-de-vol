"""Outils de modélisation des avions sous Blender (pip install bpy ; tirés de dr400/dr400.py).
Repère de travail = repère du jeu : x vers l'arrière, y vers le haut, s vers la droite (m), origine au centre de gravité JSBSim."""
import bpy, bmesh, os
from mathutils import Vector, Matrix
from math import sin, cos, pi, radians, copysign


def P(x, y, s): return Vector((s, -x, y))   # -> Blender ; l'export glTF donne le repère du jeu


bpy.ops.wm.read_factory_settings(use_empty=True)
COL = bpy.context.scene.collection
MATS = {}
for n, c, r, m in (("base", (.94, .94, .91), .45, 0), ("bande", (.72, .12, .10), .45, 0), ("bande2", (.20, .20, .22), .5, 0),
        ("vitre", (.10, .14, .20), .12, 0), ("sombre", (.12, .12, .13), .7, 0), ("metal", (.60, .62, .64), .35, .6),
        ("pale", (.85, .70, .15), .5, 0), ("feu_rouge", (.9, .1, .08), .3, 0), ("feu_vert", (.1, .85, .2), .3, 0), ("feu_blanc", (.95, .95, .9), .2, 0)):
    k = bpy.data.materials.new(n); k.use_nodes = True; b = k.node_tree.nodes["Principled BSDF"]
    lin = [((v + .055) / 1.055) ** 2.4 if v > .04 else v / 12.92 for v in c]
    b.inputs["Base Color"].default_value = (*lin, 1); b.inputs["Roughness"].default_value = r; b.inputs["Metallic"].default_value = m
    k.use_backface_culling = True   # faces simples : intérieur invisible (vue cockpit) et moins de pixels
    MATS[n] = k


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
    def tube(s, a, b_, r0, mat, n=8, r1=None):
        A, B_ = Vector(a), Vector(b_); z = (B_ - A).normalized(); u = z.orthogonal().normalized(); vv = z.cross(u); r1 = r0 if r1 is None else r1
        s.loft([[tuple(q + (u * cos(2 * pi * i / n) + vv * sin(2 * pi * i / n)) * rr) for i in range(n)] for q, rr in ((A, r0), (B_, r1))], mat)
    def lame(s, a, b_, corde, ep, mat):
        """Barre profilée (hauban, jambe) de a à b, corde dans le sens du vol."""
        A, B_ = Vector(a), Vector(b_); av = Vector((1, 0, 0)); t = (B_ - A).normalized().cross(av).normalized()
        s.loft([[tuple(q + av * (u * corde) + t * (v * ep)) for u, v in ((-.5, 0), (-.25, .45), (.1, .5), (.5, 0), (.1, -.5), (-.25, -.45))] for q in (A, B_)], mat)
    def ellipse(s, x, y, z, coupes, mat, n=12, incl=0.):
        """Fuseau d'axe x : coupes [(dx, demi-largeur, demi-hauteur)], incliné de incl (rad) autour de son axe."""
        s.loft([[(x + dx, y + rh * sin(q), z + rl * cos(q)) for q in [2 * pi * i / n + incl for i in range(n)]] for dx, rl, rh in coupes], mat)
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
        if parent: o.parent = parent; bpy.context.view_layer.update(); o.matrix_parent_inverse = parent.matrix_world.inverted()
        return o


def vide(nom, p, parent, base=None):
    o = bpy.data.objects.new(nom, None); COL.objects.link(o); o.empty_display_size = .2
    o.matrix_world = Matrix.Translation(P(*p)) @ (base.to_4x4() if base else Matrix.Identity(4)); o.parent = parent
    bpy.context.view_layer.update(); o.matrix_parent_inverse = parent.matrix_world.inverted(); bpy.context.view_layer.update()
    return o


class Fuselage:
    """Sections (x, haut, bas, demi-largeur, ligne de ceinture, exposants haut/bas), peau S(x, angle) et panneaux posés dessus."""
    ANG = [0, 9, 20, 33, 48, 68, 90, 112, 132, 147, 160, 171, 180, 192, 207, 225, 247, 270, 293, 315, 333, 348]
    def __init__(f, st): f.st = st
    def interp(f, x):
        st = f.st
        if x <= st[0][0]: return st[0][1:]
        for a, b in zip(st, st[1:]):
            if x <= b[0]:
                t = (x - a[0]) / (b[0] - a[0]); return tuple(p + (q - p) * t for p, q in zip(a[1:], b[1:]))
        return st[-1][1:]
    def S(f, x, a, d=0.):
        """a : 0 = flanc droit à la ceinture, 90 = dessus, 180 = flanc gauche, 270 = dessous ; d = décalage vers l'extérieur."""
        h, b, w, c, eh, eb = f.interp(x); r = radians(a); co, si = cos(r), sin(r)
        n, t = (eh, h - c) if si >= 0 else (eb, c - b)
        return (x, c + copysign(abs(si) ** (2 / n), si) * (t + d), copysign(abs(co) ** (2 / n), co) * (w + d))
    def maille(f):
        m = M(); m.loft([[f.S(s[0], a) for a in f.ANG] for s in f.st], "base"); return m
    def patch(f, m, xf, xr, a0, a1, nx, na, mat, d=.012):
        """Panneau posé sur la peau : xf(a), xr(a) bords avant/arrière, a0(x), a1(x) angles (nombres ou fonctions)."""
        g = []
        for i in range(nx + 1):
            t = i / nx; row = []
            for j in range(na + 1):
                u = j / na
                if callable(a0): x = xf + (xr - xf) * t; a = a0(x) + (a1(x) - a0(x)) * u
                else: a = a0 + (a1 - a0) * u; p = xf(a) if callable(xf) else xf; q = xr(a) if callable(xr) else xr; x = p + (q - p) * t
                row.append(f.S(x, a, d))
            g.append(row)
        m.loft(g, mat, caps=(False, False), closed=False)
    def cotes(f, m, xf, xr, a0, a1, nx, na, mat, d=.012):
        """Le même panneau à droite et à gauche (angles donnés pour la droite)."""
        for mir in (lambda a: a, lambda a: 180 - a):
            if callable(a0): f.patch(m, xf, xr, lambda x: mir(a0(x)), lambda x: mir(a1(x)), nx, na, mat, d)
            else:
                g = lambda k: (lambda a: k(mir(a))) if callable(k) else k
                f.patch(m, g(xf), g(xr), mir(a0), mir(a1), nx, na, mat, d)


def profil(n=9, e=.12, k=.02, x0=0., x1=1.):
    """Profil creux entre x0 et x1 de la corde, boucle dessus arrière -> avant -> dessous arrière (k = 0 : symétrique)."""
    def y(x): return 5 * e * (.2969 * x ** .5 - .126 * x - .3516 * x * x + .2843 * x ** 3 - .1015 * x ** 4) + .0015
    def c(x): return k * (1 - ((x - .4) / .6) ** 2) if x > .4 else k * (1 - ((.4 - x) / .4) ** 2)
    X = [x0 + (x1 - x0) * (1 - cos(pi / 2 * i / n)) if x0 == 0 else x0 + (x1 - x0) * i / n for i in range(n + 1)]
    return [(x, c(x) + y(x)) for x in X[::-1]] + [(x, c(x) - y(x)) for x in (X[1:] if x0 == 0 else X)]


class Voilure:
    """bord(s) -> bord d'attaque, corde, hauteur ; ep(s) épaisseur relative."""
    def __init__(v, bord, ep, k=.02): v.bord, v.ep, v.k = bord, ep, k
    def coupe(v, s, x0=0., x1=1., n=8):
        le, c, y = v.bord(abs(s)); return [(le + a * c, y + b * c, s) for a, b in profil(n, v.ep(abs(s)), v.k, x0, x1)]
    def saumon(v, m, sg, s, pas, mat):
        le, c, y = v.bord(s); r0 = v.coupe(sg * s); R = [r0]
        for ds, k in pas: R.append([(le + c * .45 + (q[0] - le - c * .45) * (.97 if k > .9 else .9 if k > .5 else .78), y + (q[1] - y) * k, sg * (s + ds)) for q in r0])
        m.loft(R, mat)
    def gouverne(v, nom, sg, s0, s1, frac, mat, parent):
        """Gouverne articulée sur sa charnière : au repos, rotation nulle ; braquage en rotation.x dans le jeu."""
        m = M(); m.loft([v.coupe(sg * s, frac + .004, 1, 3) for s in (s0, (s0 + s1) / 2, s1)], mat)
        def ch(s): le, c, y = v.bord(s); return (le + frac * c, y + .01 * c, sg * s)
        ax = (P(*ch(s1)) - P(*ch(s0))).normalized() * sg; fy = Vector((0, 0, 1)).cross(ax).normalized(); uz = ax.cross(fy)
        B = Matrix((ax, fy, uz)).transposed(); mid = ch((s0 + s1) / 2)
        return m.obj(nom, pivot=mid, parent=vide(nom + "_axe", mid, parent, B), basis=B)


def symm(x0, c, y, s, e, n=6, a=0., b=1.):
    return [(x0 + p * c, y + q * c, s) for p, q in profil(n, e, 0., a, b)]


def plan_vertical(m, coupes, mat, e=.10, a=0., b=1., n=6, caps=(True, True)):
    """Dérive ou gouvernail : coupes [(y, avant, arrière)]."""
    m.loft([[(p[0], y, p[1]) for p in symm(av, ar - av, 0, 0, e, n, a, b)] for y, av, ar in coupes], mat, caps=caps)


def helice(nom, xp, yp, sp, rayon, parent, nez=.33, r_cone=.155, pas=(48, 16)):
    h = vide(nom, (xp, yp, sp), parent); N = 12
    c = M(); c.loft([[(x, yp + rr * sin(2 * pi * i / N), sp + rr * cos(2 * pi * i / N)) for i in range(N)] for x, rr in
        ((xp - nez, .012), (xp - nez * .91, r_cone * .3), (xp - nez * .66, r_cone * .58), (xp - nez * .33, r_cone * .82), (xp, r_cone * .96), (xp + .07, r_cone))], "bande")
    c.obj(nom + "_cone", pivot=(xp, yp, sp), parent=h, angle=50)
    p = M()
    for sg in (1, -1):
        R = []
        for i in range(8):
            f = i / 7; ra = .10 + (rayon - .10) * f; cd = (.115 + .06 * sin(pi * min(1, f * 1.15))) * (1 if f < .95 else .7); be = radians(pas[0] + (pas[1] - pas[0]) * f); e = .024 * (1 - .65 * f)
            R.append([(xp + (u * sin(be)) * cd - vv * e * cos(be), yp + sg * ra, sp + sg * (u * cos(be) * cd + vv * e * sin(be))) for u, vv in ((-.5, 0), (-.2, .9), (.15, 1), (.5, 0), (.15, -.35), (-.2, -.3))])
        p.loft(R, "sombre", matf=lambda i, j: "pale" if i == 6 else "sombre")
    p.obj(nom + "_pales", pivot=(xp, yp, sp), parent=h)


def roue(m, x, y, s, r, L=.07, K=14):
    m.loft([[(x + rr * cos(2 * pi * i / K), y + rr * sin(2 * pi * i / K), s + o) for i in range(K)] for o, rr in ((-L, r * .55), (-L, r * .87), (-L * .5, r), (L * .5, r), (L, r * .87), (L, r * .55))], "sombre")


def sabot(m, x, sol, s, k=1.):
    """Carénage de roue en goutte d'eau, roue dépassant d'environ 5 cm."""
    R = []
    for dx, hh, bb, l in ((-.31, .004, .004, .004), (-.29, .045, .05, .045), (-.22, .10, .10, .085), (-.08, .15, .135, .11), (.08, .155, .135, .112), (.25, .125, .10, .09), (.45, .07, .05, .055), (.62, .025, .015, .02), (.68, .004, .004, .004)):
        cy = sol + (.24 + .035 * max(0, dx)) * k
        R.append([(x + dx * k, cy + (hh if sin(q) > 0 else bb) * k * copysign(abs(sin(q)) ** .85, sin(q)), s + l * k * copysign(abs(cos(q)) ** .8, cos(q))) for q in [2 * pi * i / 12 for i in range(12)]])
    m.loft(R, "base")


def feux(m, x, y, s, l=.16):
    for sg in (-1, 1): m.ellipse(x, y, sg * s, ((-l / 2, .004, .004), (-l * .3, .025, .03), (0, .035, .038), (l * .3, .025, .03), (l / 2, .004, .004)), "feu_rouge" if sg < 0 else "feu_vert", 8)


def exporter(fichier, nom):
    ici = os.path.dirname(os.path.abspath(fichier)); bpy.context.view_layer.update()
    bpy.ops.wm.save_as_mainfile(filepath=f"{ici}/{nom}.blend", compress=True)
    bpy.ops.export_scene.gltf(filepath=f"{ici}/{nom}.glb", export_format="GLB", export_yup=True, export_apply=True)
    tri = 0; pieces = 0; lo = Vector((9,) * 3); hi = -lo
    for o in bpy.data.objects:
        if o.type == "MESH":
            o.data.calc_loop_triangles(); tri += len(o.data.loop_triangles); pieces += 1
            for q in o.data.vertices:
                k = o.matrix_world @ q.co; lo = Vector(map(min, lo, k)); hi = Vector(map(max, hi, k))
    print("BILAN %s : %d triangles, %d pièces | envergure %.2f longueur %.2f hauteur %.2f sol %.2f" % (nom, tri, pieces, hi.x - lo.x, hi.y - lo.y, hi.z - lo.z, lo.z))
