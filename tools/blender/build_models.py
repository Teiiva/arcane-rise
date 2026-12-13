"""Génère les modèles 3D d'Arcane Rise avec Blender (sans interface).

Lancer (Blender 4.x ou 5.x, ou le module Python bpy) :
    blender --background --python tools/blender/build_models.py -- assets/models
    python tools/blender/build_models.py assets/models            (avec le module bpy)

Chaque modèle est exporté en .glb. Les matériaux ne portent qu'un NOM
(marble, gold, blue_roof, window, bronze, robe, cup_body, cup_inner, shield_field...) :
dans Godot, ces noms sont remplacés par les matériaux peints du jeu (voir model_library.gd).
Tout est paramétré ici : changer une cote ou un nombre de segments puis relancer.
"""
import math
import os
import random
import sys

import bpy
import bmesh
from mathutils import Matrix, Vector

random.seed(11)


# ---------------------------------------------------------------- outils

def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def material(name):
    m = bpy.data.materials.get(name)
    if m is None:
        m = bpy.data.materials.new(name)
    return m


def assign(obj, mat_name):
    obj.data.materials.clear()
    obj.data.materials.append(material(mat_name))
    return obj


def bevel(obj, width=0.02, segments=2, angle=40.0):
    mod = obj.modifiers.new("bevel", "BEVEL")
    mod.width = width
    mod.segments = segments
    mod.limit_method = "ANGLE"
    mod.angle_limit = math.radians(angle)
    return obj


def box(size, loc, mat, bev=0.02, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    o = bpy.context.active_object
    o.scale = size
    bpy.ops.object.transform_apply(scale=True)
    assign(o, mat)
    if bev > 0:
        bevel(o, bev)
    return o


def cyl(r, h, loc, mat, verts=16, r2=None, bev=0.0, rot=(0, 0, 0)):
    if r2 is None:
        bpy.ops.mesh.primitive_cylinder_add(radius=r, depth=h, vertices=verts, location=loc, rotation=rot)
    else:
        bpy.ops.mesh.primitive_cone_add(radius1=r, radius2=r2, depth=h, vertices=verts, location=loc, rotation=rot)
    o = bpy.context.active_object
    assign(o, mat)
    if bev > 0:
        bevel(o, bev)
    return o


def sphere(r, loc, mat, seg=24, rings=12, scale=(1, 1, 1), half=False):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=r, segments=seg, ring_count=rings, location=loc)
    o = bpy.context.active_object
    o.scale = scale
    bpy.ops.object.transform_apply(scale=True)
    if half:
        bm = bmesh.new()
        bm.from_mesh(o.data)
        cut = [v for v in bm.verts if v.co.z < -1e-4]
        bmesh.ops.delete(bm, geom=cut, context="VERTS")
        bm.to_mesh(o.data)
        bm.free()
    assign(o, mat)
    return o


def torus(r_major, r_minor, loc, mat, seg=32, minor_seg=8, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_torus_add(major_radius=r_major, minor_radius=r_minor, major_segments=seg,
                                     minor_segments=minor_seg, location=loc, rotation=rot)
    o = bpy.context.active_object
    assign(o, mat)
    return o


def lathe(profile, mat, steps=32, name="lathe"):
    """Tour (révolution) d'un profil [(rayon, hauteur), ...] autour de Z."""
    mesh = bpy.data.meshes.new(name)
    bm = bmesh.new()
    rings = []
    for i in range(steps):
        a = 2 * math.pi * i / steps
        ring = [bm.verts.new((r * math.cos(a), r * math.sin(a), z)) for r, z in profile]
        rings.append(ring)
    for i in range(steps):
        a, b = rings[i], rings[(i + 1) % steps]
        for k in range(len(profile) - 1):
            bm.faces.new((a[k], b[k], b[k + 1], a[k + 1]))
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    o = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(o)
    assign(o, mat)
    return o


def arch(width, height, depth, loc, rot_z, mat, segs=10):
    """Plaque en forme d'arc (rectangle + demi-cercle), dressée, tournée de rot_z autour de Z."""
    pts = []
    r = width / 2
    body = height - r
    pts.append((-r, 0))
    pts.append((r, 0))
    pts.append((r, body))
    for i in range(1, segs):
        a = math.pi * i / segs
        pts.append((r * math.cos(a), body + r * math.sin(a)))
    pts.append((-r, body))
    mesh = bpy.data.meshes.new("arch")
    bm = bmesh.new()
    front = [bm.verts.new((x, -depth / 2, z)) for x, z in pts]
    face = bm.faces.new(front)
    ext = bmesh.ops.extrude_face_region(bm, geom=[face])
    moved = [e for e in ext["geom"] if isinstance(e, bmesh.types.BMVert)]
    bmesh.ops.translate(bm, verts=moved, vec=(0, depth, 0))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    o = bpy.data.objects.new("arch", mesh)
    bpy.context.collection.objects.link(o)
    o.matrix_world = Matrix.Translation(loc) @ Matrix.Rotation(rot_z, 4, "Z")
    assign(o, mat)
    return o


def finish(objs, name, smooth_angle=35.0):
    """Applique les modificateurs, réunit les objets en un seul maillage (un matériau par surface)."""
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
        for m in list(o.modifiers):
            bpy.ops.object.modifier_apply(modifier=m.name)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    o = bpy.context.active_object
    o.name = name
    o.data.name = name
    try:
        bpy.ops.object.shade_auto_smooth(angle=math.radians(smooth_angle))
    except Exception:
        bpy.ops.object.shade_smooth_by_angle(angle=math.radians(smooth_angle))
    return o


def export(path):
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_apply=True, export_yup=True,
                              export_materials="EXPORT")


# ---------------------------------------------------------------- modèles

def piltover_tower(roof="dome"):
    """Tour de Piltover : socle à colonnes, bloc à fenêtres en arc, fût octogonal à nervures,
    lanterne à colonnettes, dôme doré à côtes ou flèche bleue."""
    o = []
    o.append(box((1.7, 1.7, 0.35), (0, 0, 0.175), "marble", 0.03))
    o.append(box((1.82, 1.82, 0.08), (0, 0, 0.39), "gold", 0.015))
    o.append(box((1.4, 1.4, 2.2), (0, 0, 0.43 + 1.1), "marble", 0.025))
    for i in range(4):  # colonnes d'angle
        x = 0.68 * (1 if i % 2 else -1)
        y = 0.68 * (1 if i // 2 else -1)
        o.append(cyl(0.09, 2.2, (x, y, 0.43 + 1.1), "marble", 12))
        o.append(cyl(0.12, 0.08, (x, y, 0.43 + 2.2), "gold", 12))
    for f in range(4):  # deux fenêtres en arc par face
        a = f * math.pi / 2
        n = Vector((math.sin(a), -math.cos(a), 0))
        t = Vector((math.cos(a), math.sin(a), 0))
        for s in (-0.3, 0.3):
            p = n * 0.71 + t * s + Vector((0, 0, 0.9))
            o.append(arch(0.36, 0.95, 0.05, p, a, "gold"))
            o.append(arch(0.27, 0.86, 0.06, p + n * 0.012 + Vector((0, 0, 0.03)), a, "window"))
    o.append(box((1.6, 1.6, 0.14), (0, 0, 2.7), "gold", 0.02))
    o.append(box((1.5, 1.5, 0.1), (0, 0, 2.82), "marble", 0.02))
    # Fût octogonal
    base = 2.87
    o.append(cyl(0.6, 2.0, (0, 0, base + 1.0), "marble", 8, bev=0.02))
    for i in range(8):
        a = 2 * math.pi * (i + 0.5) / 8
        o.append(box((0.09, 0.09, 2.0), (math.cos(a) * 0.6, math.sin(a) * 0.6, base + 1.0), "marble", 0.01,
                     rot=(0, 0, a)))
    for i in range(4):
        a = 2 * math.pi * i / 4
        n = Vector((math.cos(a), math.sin(a), 0))
        p = n * 0.56 + Vector((0, 0, base + 0.6))
        rot = a + math.pi / 2
        o.append(arch(0.3, 0.8, 0.05, p, rot, "gold"))
        o.append(arch(0.22, 0.72, 0.06, p + n * 0.01 + Vector((0, 0, 0.03)), rot, "window"))
    o.append(cyl(0.72, 0.12, (0, 0, base + 2.06), "gold", 8, bev=0.015))
    # Lanterne à colonnettes
    lan = base + 2.12
    o.append(cyl(0.5, 0.08, (0, 0, lan + 0.04), "marble", 16))
    for i in range(8):
        a = 2 * math.pi * i / 8
        o.append(cyl(0.045, 0.7, (math.cos(a) * 0.42, math.sin(a) * 0.42, lan + 0.43), "marble", 8))
    o.append(cyl(0.3, 0.66, (0, 0, lan + 0.43), "window", 12))
    o.append(cyl(0.54, 0.1, (0, 0, lan + 0.83), "gold", 16))
    top = lan + 0.88
    if roof == "dome":
        o.append(sphere(0.5, (0, 0, top), "gold", 24, 12, scale=(1, 1, 1.35), half=True))
        for i in range(8):  # côtes du dôme
            a = 2 * math.pi * i / 8
            rib = torus(0.5, 0.025, (0, 0, top), "gold", 24, 6, rot=(math.pi / 2, 0, a))
            rib.scale = (1, 1, 1)
            o.append(rib)
        o.append(cyl(0.07, 0.25, (0, 0, top + 0.72), "gold", 8))
        o.append(sphere(0.09, (0, 0, top + 0.9), "gold", 12, 6))
        o.append(cyl(0.025, 0.7, (0, 0, top + 1.3), "gold", 6, r2=0.0))
    else:
        o.append(cyl(0.6, 1.9, (0, 0, top + 0.95), "blue_roof", 8, r2=0.0, bev=0.0))
        o.append(cyl(0.64, 0.08, (0, 0, top + 0.04), "gold", 8))
        o.append(sphere(0.07, (0, 0, top + 1.95), "gold", 12, 6))
    return finish(o, "piltover_tower_" + roof)


def space_cup():
    """Coupelle d'emplacement : pied mouluré, corps galbé, lèvre dorée, fond sombre,
    et écu (le blason) sur la face avant (+Y côté Godot = -Z ; ici face -Y Blender)."""
    o = []
    o.append(lathe([(0.0, 0.0), (0.58, 0.0), (0.6, 0.04), (0.56, 0.08), (0.5, 0.1)], "gold", 40, "foot"))
    o.append(lathe([(0.5, 0.1), (0.52, 0.16), (0.58, 0.32), (0.63, 0.5), (0.64, 0.55)], "cup_body", 40, "body"))
    o.append(lathe([(0.64, 0.55), (0.7, 0.57), (0.71, 0.61), (0.66, 0.63), (0.58, 0.62), (0.56, 0.58)], "gold", 40, "lip"))
    o.append(lathe([(0.0, 0.5), (0.56, 0.5), (0.56, 0.58)], "cup_inner", 40, "inner"))
    # Écu : cadre doré biseauté + champ de couleur, en forme de blason.
    pts = [(-0.3, 0.2), (0.3, 0.2), (0.3, -0.06), (0.16, -0.22), (0.0, -0.3), (-0.16, -0.22), (-0.3, -0.06)]
    for mat, scale, depth, off in (("gold", 1.0, 0.05, 0.0), ("shield_field", 0.84, 0.06, -0.012)):
        mesh = bpy.data.meshes.new("shield")
        bm = bmesh.new()
        vs = [bm.verts.new((x * scale, 0, z * scale)) for x, z in pts]
        f = bm.faces.new(vs)
        ext = bmesh.ops.extrude_face_region(bm, geom=[f])
        bmesh.ops.translate(bm, verts=[e for e in ext["geom"] if isinstance(e, bmesh.types.BMVert)], vec=(0, depth, 0))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(mesh)
        bm.free()
        s = bpy.data.objects.new("shield", mesh)
        bpy.context.collection.objects.link(s)
        s.location = (0, -0.66 + off, 0.33)
        assign(s, mat)
        if mat == "gold":
            bevel(s, 0.012, 2, 30)
        o.append(s)
    return finish(o, "space_cup", 50)


def agent_figure():
    """Figurine d'Agent en bronze à facettes : socle doré, manteau à plis cassés,
    col haut en pointes, capuche, comme une pièce de jeu fondue en métal."""
    o = []
    o.append(lathe([(0.0, 0.0), (0.26, 0.0), (0.27, 0.03), (0.25, 0.06), (0.22, 0.07), (0.0, 0.07)], "gold", 32, "base"))
    # Manteau : révolution à 7 pans, plis décalés pour un aspect sculpté à facettes.
    prof = [(0.2, 0.07), (0.21, 0.2), (0.18, 0.38), (0.13, 0.55), (0.1, 0.62)]
    steps = 7
    mesh = bpy.data.meshes.new("coat")
    bm = bmesh.new()
    rings = []
    for i in range(steps):
        a = 2 * math.pi * i / steps
        ring = []
        for k, (r, z) in enumerate(prof):
            jitter = 1.0 + (0.12 if (i + k) % 2 == 0 else -0.06)
            ring.append(bm.verts.new((r * jitter * math.cos(a), r * jitter * math.sin(a), z)))
        rings.append(ring)
    for i in range(steps):
        a, b = rings[i], rings[(i + 1) % steps]
        for k in range(len(prof) - 1):
            bm.faces.new((a[k], b[k], b[k + 1], a[k + 1]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    coat = bpy.data.objects.new("coat", mesh)
    bpy.context.collection.objects.link(coat)
    assign(coat, "robe")
    o.append(coat)
    # Buste en bronze et col en pointes.
    o.append(lathe([(0.1, 0.6), (0.12, 0.68), (0.1, 0.76), (0.06, 0.8)], "bronze", 7, "chest"))
    for i in range(5):
        a = math.pi * (0.15 + 0.7 * i / 4) + math.pi
        bpy.ops.mesh.primitive_cone_add(vertices=3, radius1=0.05, radius2=0.0, depth=0.2,
                                        location=(math.cos(a) * 0.1, math.sin(a) * 0.1, 0.8),
                                        rotation=(math.sin(a) * 0.35, -math.cos(a) * 0.35, 0))
        c = bpy.context.active_object
        assign(c, "bronze")
        o.append(c)
    # Tête et capuche facettées.
    o.append(sphere(0.085, (0, 0, 0.9), "bronze", 7, 4))
    bpy.ops.mesh.primitive_cone_add(vertices=6, radius1=0.12, radius2=0.02, depth=0.22, location=(0, 0.02, 0.95))
    hood = bpy.context.active_object
    assign(hood, "bronze")
    o.append(hood)
    # Ceinture dorée
    o.append(cyl(0.165, 0.03, (0, 0, 0.42), "gold", 7))
    return finish(o, "agent_figure", 20)


def main():
    argv = sys.argv
    out = argv[argv.index("--") + 1] if "--" in argv else (argv[1] if len(argv) > 1 else "assets/models")
    os.makedirs(out, exist_ok=True)
    builders = [
        ("piltover_tower_dome.glb", lambda: piltover_tower("dome")),
        ("piltover_tower_spire.glb", lambda: piltover_tower("spire")),
        ("space_cup.glb", space_cup),
        ("agent_figure.glb", agent_figure),
    ]
    for fname, fn in builders:
        reset()
        fn()
        export(os.path.join(out, fname))
        print("Modèle écrit :", os.path.join(out, fname))


if __name__ == "__main__":
    main()
