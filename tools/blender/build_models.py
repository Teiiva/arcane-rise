"""Génère les modèles 3D d'Arcane Rise avec Blender (sans interface).

Lancer (Blender 4.x ou 5.x, ou le module Python bpy) :
    blender --background --python tools/blender/build_models.py -- assets/models
    python tools/blender/build_models.py assets/models            (avec le module bpy)

Chaque modèle est exporté en .glb. Les matériaux ne portent qu'un NOM
(marble, gold, blue_roof, window, bronze, robe, cup_body, cup_inner, shield_field...) :
dans Godot, ces noms sont remplacés par les matériaux peints du jeu (voir model_library.gd).

Chaque modèle reçoit aussi une « carte de peinture » cuite avec Cycles (bake_paint) :
R = coups de pinceau larges, G = creux (occlusion), B = arêtes vives. Ce n'est pas une
couleur : Godot s'en sert pour moduler la couleur du matériau (zone, joueur...), ce qui donne
le modelé peint à la main (creux teintés, arêtes qui accrochent la lumière).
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


# ---------------------------------------------------------------- carte de peinture

def _paint_nodes(mat, scale, ao_dist, edge_r):
    """Remplace le graphe du matériau par : émission = (pinceau, creux, arêtes)."""
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    N = nt.nodes.new
    L = nt.links.new
    out = N("ShaderNodeOutputMaterial")
    emit = N("ShaderNodeEmission")
    L(emit.outputs[0], out.inputs["Surface"])
    comb = N("ShaderNodeCombineColor")
    L(comb.outputs[0], emit.inputs["Color"])
    # R : coups de pinceau, bruit étiré verticalement et tordu.
    tc = N("ShaderNodeTexCoord")
    mp = N("ShaderNodeMapping")
    mp.inputs["Scale"].default_value = (scale, scale, scale * 0.3)
    L(tc.outputs["Object"], mp.inputs["Vector"])
    nz = N("ShaderNodeTexNoise")
    nz.inputs["Scale"].default_value = 1.0
    nz.inputs["Detail"].default_value = 2.0
    nz.inputs["Distortion"].default_value = 0.8
    L(mp.outputs[0], nz.inputs["Vector"])
    nz2 = N("ShaderNodeTexNoise")
    nz2.inputs["Scale"].default_value = 3.0
    nz2.inputs["Detail"].default_value = 1.0
    L(mp.outputs[0], nz2.inputs["Vector"])
    mix = N("ShaderNodeMix")
    mix.data_type = "FLOAT"
    mix.inputs["Factor"].default_value = 0.3
    L(nz.outputs["Fac"], mix.inputs["A"])
    L(nz2.outputs["Fac"], mix.inputs["B"])
    rr = N("ShaderNodeMapRange")
    rr.inputs["From Min"].default_value = 0.3
    rr.inputs["From Max"].default_value = 0.7
    L(mix.outputs["Result"], rr.inputs["Value"])
    L(rr.outputs[0], comb.inputs[0])
    # G : occlusion (1 = à l'air libre, 0 = creux).
    ao = N("ShaderNodeAmbientOcclusion")
    ao.samples = 24
    ao.inputs["Distance"].default_value = ao_dist
    gr = N("ShaderNodeMapRange")
    gr.inputs["From Min"].default_value = 0.25
    gr.inputs["From Max"].default_value = 0.95
    L(ao.outputs["AO"], gr.inputs["Value"])
    L(gr.outputs[0], comb.inputs[1])
    # B : arêtes vives (écart entre la normale arrondie par Bevel et la vraie normale).
    bv = N("ShaderNodeBevel")
    bv.samples = 8
    bv.inputs["Radius"].default_value = edge_r
    geo = N("ShaderNodeNewGeometry")
    dot = N("ShaderNodeVectorMath")
    dot.operation = "DOT_PRODUCT"
    L(bv.outputs[0], dot.inputs[0])
    L(geo.outputs["Normal"], dot.inputs[1])
    br = N("ShaderNodeMapRange")
    br.inputs["From Min"].default_value = 0.995
    br.inputs["From Max"].default_value = 0.85
    L(dot.outputs["Value"], br.inputs["Value"])
    L(br.outputs[0], comb.inputs[2])
    img_node = N("ShaderNodeTexImage")
    return img_node


def bake_paint(obj, name, size=1024, scale=2.0, ao_dist=0.35, edge_r=0.03):
    """Déplie les UV, cuit la carte de peinture et la branche en couleur de base (pour l'export)."""
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.01)
    bpy.ops.object.mode_set(mode="OBJECT")
    img = bpy.data.images.new(name + "_paint", size, size, alpha=False)
    img.colorspace_settings.name = "Non-Color"
    for slot in obj.material_slots:
        node = _paint_nodes(slot.material, scale, ao_dist, edge_r)
        node.image = img
        slot.material.node_tree.nodes.active = node
        node.select = True
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = 48
    sc.render.bake.margin = 6
    bpy.ops.object.bake(type="EMIT")
    img.filepath_raw = "//" + name + "_paint.png"
    img.file_format = "PNG"
    img.pack()
    # Graphe d'export : la carte en couleur de base, le nom du matériau inchangé.
    for slot in obj.material_slots:
        nt = slot.material.node_tree
        nt.nodes.clear()
        out = nt.nodes.new("ShaderNodeOutputMaterial")
        bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = img
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
        nt.links.new(bsdf.outputs[0], out.inputs["Surface"])
    return obj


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


def hexgate():
    """Hexgate : grand anneau doré à gradins, couronne dentée, rayons, moyeu, cœur lumineux,
    et deux consoles de fixation. Dressé face à -Y (vers le joueur dans Godot), centre à l'origine."""
    o = []
    rot = (math.pi / 2, 0, 0)
    # Anneau principal : profil à gradins tourné autour de l'axe Y (via rotation).
    ring = lathe([(1.72, -0.16), (1.72, 0.16), (1.8, 0.2), (2.02, 0.2), (2.1, 0.14), (2.16, 0.0),
                  (2.1, -0.14), (2.02, -0.2), (1.8, -0.2), (1.72, -0.16)], "gold", 72, "ring")
    ring.rotation_euler = rot
    o.append(ring)
    # Couronne dentée.
    for i in range(36):
        a = 2 * math.pi * i / 36
        o.append(box((0.16, 0.22, 0.16), (math.cos(a) * 2.24, 0, math.sin(a) * 2.24), "gold", 0.02,
                     rot=(0, -a, 0)))
    # Anneau intérieur fin.
    t = torus(1.55, 0.05, (0, -0.06, 0), "gold", 64, 8, rot=rot)
    o.append(t)
    # Rayons et moyeu.
    for i in range(8):
        a = math.pi * i / 8
        o.append(box((0.07, 0.08, 3.3), (0, -0.04, 0), "gold", 0.015, rot=(0, a, 0)))
    hub = lathe([(0.0, -0.18), (0.34, -0.18), (0.38, -0.1), (0.38, 0.06), (0.26, 0.14), (0.0, 0.16)], "gold", 32, "hub")
    hub.rotation_euler = (-math.pi / 2, 0, 0)
    o.append(hub)
    o.append(cyl(0.16, 0.06, (0, -0.2, 0), "hex_glow", 6, rot=rot))
    # Cœur lumineux.
    o.append(cyl(1.72, 0.04, (0, 0.04, 0), "hex_glow", 72, rot=rot))
    # Consoles de fixation (pierre) en bas.
    for sx in (-1, 1):
        o.append(box((0.5, 0.5, 1.2), (sx * 1.55, 0.05, -2.0), "marble", 0.04))
        o.append(box((0.62, 0.62, 0.12), (sx * 1.55, 0.05, -1.36), "gold", 0.02))
    return finish(o, "hexgate", 40)


def chem_vat():
    """Cuve de chimie de Zaun : socle de cuivre, verre lumineux, cerclages rivetés,
    couvercle bombé, volant de vanne et tuyau coudé. Base à l'origine."""
    o = []
    o.append(lathe([(0.0, 0.0), (0.62, 0.0), (0.62, 0.08), (0.56, 0.12), (0.56, 0.2), (0.5, 0.24), (0.0, 0.24)],
                   "copper", 24, "socle"))
    o.append(cyl(0.45, 1.3, (0, 0, 0.24 + 0.65), "chem_glass", 24))
    for z in (0.3, 0.88, 1.48):
        o.append(cyl(0.5, 0.08, (0, 0, z), "copper", 24, bev=0.01))
        for i in range(12):
            a = 2 * math.pi * i / 12
            o.append(sphere(0.022, (math.cos(a) * 0.505, math.sin(a) * 0.505, z), "iron", 8, 4))
    # Montants verticaux.
    for i in range(4):
        a = 2 * math.pi * (i + 0.5) / 4
        o.append(box((0.06, 0.06, 1.3), (math.cos(a) * 0.48, math.sin(a) * 0.48, 0.89), "iron", 0.01, rot=(0, 0, a)))
    o.append(lathe([(0.52, 1.52), (0.5, 1.62), (0.42, 1.74), (0.26, 1.82), (0.1, 1.86), (0.1, 1.98), (0.0, 1.98)],
                   "copper", 24, "lid"))
    # Volant de vanne et tuyau.
    o.append(torus(0.13, 0.02, (0, 0, 2.06), "iron", 16, 6))
    o.append(cyl(0.025, 0.12, (0, 0, 2.0), "iron", 6))
    o.append(cyl(0.07, 0.5, (0.46, 0, 1.9), "copper", 12, rot=(0, math.pi / 2, 0)))
    o.append(cyl(0.07, 0.6, (0.7, 0, 1.6), "copper", 12))
    o.append(torus(0.09, 0.03, (0.7, 0, 1.3), "copper", 12, 6))
    # Manomètre.
    o.append(cyl(0.08, 0.03, (0, -0.52, 1.2), "copper", 16, rot=(math.pi / 2, 0, 0)))
    o.append(cyl(0.065, 0.032, (0, -0.525, 1.2), "neon", 16, rot=(math.pi / 2, 0, 0)))
    return finish(o, "chem_vat", 40)


def zaun_shack():
    """Baraque de Zaun : murs de planches, tôle ondulée en pente, cheminée de cuivre,
    fenêtre lumineuse, porte de fer, auvent. Base à l'origine, façade vers -Y."""
    o = []
    w, d, h = 0.9, 0.7, 0.9
    o.append(box((w, d, h), (0, 0, h / 2), "rust_wall", 0.02))
    for i in range(6):  # planches clouées en façade
        x = -w / 2 + 0.08 + i * 0.15
        o.append(box((0.13, 0.02, h * random.uniform(0.85, 1.0)), (x, -d / 2 - 0.01, h * 0.47), "rust_wall", 0.005,
                     rot=(0, random.uniform(-0.03, 0.03), 0)))
    # Toit de tôle ondulée, en pente vers l'avant.
    roof_tilt = 0.32
    for i in range(9):
        x = -w / 2 - 0.06 + i * (w + 0.12) / 8
        c = cyl(0.04, d + 0.3, (x, 0, h + 0.12), "roof_tin", 8, rot=(math.pi / 2 - roof_tilt, 0, 0))
        o.append(c)
    o.append(box((w + 0.16, d + 0.3, 0.03), (0, 0, h + 0.1), "roof_tin", 0.0, rot=(-roof_tilt, 0, 0)))
    # Cheminée.
    o.append(cyl(0.06, 0.55, (w / 2 - 0.15, d / 4, h + 0.35), "copper", 10))
    o.append(cyl(0.09, 0.06, (w / 2 - 0.15, d / 4, h + 0.64), "copper", 10))
    # Fenêtre (cadre de fer + vitre néon) et porte.
    o.append(box((0.3, 0.04, 0.26), (-0.18, -d / 2 - 0.03, h * 0.6), "iron", 0.01))
    o.append(box((0.24, 0.05, 0.2), (-0.18, -d / 2 - 0.035, h * 0.6), "neon", 0.0))
    o.append(box((0.24, 0.04, 0.5), (0.22, -d / 2 - 0.03, 0.25), "iron", 0.01))
    o.append(sphere(0.02, (0.13, -d / 2 - 0.06, 0.26), "copper", 8, 4))
    # Auvent au-dessus de la fenêtre.
    o.append(box((0.42, 0.22, 0.02), (-0.18, -d / 2 - 0.1, h * 0.82), "roof_tin", 0.0, rot=(0.45, 0, 0)))
    # Tuyau qui court le long du mur.
    o.append(cyl(0.035, h, (-w / 2 - 0.04, -0.1, h / 2), "copper", 8))
    return finish(o, "zaun_shack", 40)


def main():
    argv = sys.argv
    out = argv[argv.index("--") + 1] if "--" in argv else (argv[1] if len(argv) > 1 else "assets/models")
    only = argv[argv.index("--") + 2:] if "--" in argv else argv[2:]
    os.makedirs(out, exist_ok=True)
    # nom, fabrique, échelle du pinceau, portée de l'occlusion, rayon des arêtes
    builders = [
        ("piltover_tower_dome", lambda: piltover_tower("dome"), 1.2, 0.5, 0.04),
        ("piltover_tower_spire", lambda: piltover_tower("spire"), 1.2, 0.5, 0.04),
        ("space_cup", space_cup, 3.0, 0.25, 0.02),
        ("agent_figure", agent_figure, 6.0, 0.12, 0.012),
        ("hexgate", hexgate, 1.5, 0.4, 0.03),
        ("chem_vat", chem_vat, 3.0, 0.25, 0.015),
        ("zaun_shack", zaun_shack, 4.0, 0.2, 0.015),
    ]
    for name, fn, sc, ao, er in builders:
        if only and name not in only:
            continue
        reset()
        obj = fn()
        bake_paint(obj, name, 1024, sc, ao, er)
        export(os.path.join(out, name + ".glb"))
        print("Modèle écrit :", os.path.join(out, name + ".glb"))


if __name__ == "__main__":
    main()
