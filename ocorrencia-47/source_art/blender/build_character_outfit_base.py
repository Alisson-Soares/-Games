"""
Model-sheet refined unified manifold low-poly generator for Ocorrencia 47 protagonist base outfit.

Key features:
  - Outfit_Shirt: 16-sided torso + welded 10-sided extruded sleeves (~64 deg relaxed A-pose),
    open V-neck folded collar (<= 0.600 m), surface-conformed sleek chest pockets with
    pentagonal flaps (no micro-buttons), low-poly waist harness belt + keeper loops +
    8-sided weathered-steel back D-ring aligned to TetherAttachPoint (Z = 0.420).
  - Outfit_Pants: 16-sided pelvis welded via central crotch saddle to two 10-sided legs,
    wider & thinner thigh-hugging outer cargo pockets + overhanging flaps, subtle flush
    rear pocket accents, softer V-crotch transition.
  - Outfit_Boots: natural longer work-boot silhouette (~0.124 m), single continuous clean
    low-poly sole (flat heel + arch recess + flat forefoot + toe-spring, zero glued boxes),
    clean sculpted leather upper with single faceted instep/tongue ridge (zero micro-bars),
    10-sided boot shaft tucked into pant hem.
  - Directional UV-aligned stylized weathering textures packed in .blend.

Outputs:
  - /home/tarben/ocorrencia-47/source_art/blender/character_outfit_base.blend
  - /home/tarben/ocorrencia-47/player/assets/character_outfit_base.glb

Scale & orientation (aligned to player/player.tscn):
  - Total reference height: 0.72 m (CapsuleShape3D radius=0.16, height=0.72)
  - CameraRig walk_eye_height: 0.62 m (collar peaks cleanly below at <= 0.600 m)
  - TetherAttachPoint height: 0.42 m (centered on back waist D-ring)
  - Origin: (0, 0, 0), boot soles flat on Z = 0.000
  - Blender orientation: Front = -Y, Back = +Y, Left = +X, Right = -X, Up = +Z
"""

import math
import bmesh
import bpy
from mathutils import Matrix, Vector


# ---------------------------------------------------------------------------
# Helpers: safe scene cleanup & collections
# ---------------------------------------------------------------------------

def clear_scene_safe() -> None:
    """Safely reset scene objects/data without calling read_factory_settings()."""
    if bpy.context.active_object is not None and bpy.context.active_object.mode != "OBJECT":
        bpy.ops.object.mode_set(mode="OBJECT")

    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)

    for col in list(bpy.data.collections):
        bpy.data.collections.remove(col, do_unlink=True)

    for block_collection in (
        bpy.data.meshes,
        bpy.data.materials,
        bpy.data.images,
        bpy.data.cameras,
        bpy.data.lights,
        bpy.data.curves,
        bpy.data.armatures,
    ):
        for datablock in list(block_collection):
            if datablock.users == 0:
                block_collection.remove(datablock)

    scene = bpy.context.scene
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 1.0


def ensure_collection(name: str, parent: bpy.types.Collection) -> bpy.types.Collection:
    col = bpy.data.collections.new(name)
    parent.children.link(col)
    return col


def link_object(obj: bpy.types.Object, col: bpy.types.Collection) -> None:
    for existing in list(obj.users_collection):
        existing.objects.unlink(obj)
    col.objects.link(obj)


# ---------------------------------------------------------------------------
# Helpers: compact directional stylized weathering textures & materials
# ---------------------------------------------------------------------------

def _hash2(ix: int, iy: int, seed: int) -> float:
    n = ix * 374761393 + iy * 668265263 + seed * 2147483647
    n = (n ^ (n >> 13)) * 1274126177
    n = n ^ (n >> 16)
    return (n & 0xFFFFFFFF) / 4294967295.0


def _smoothstep(t: float) -> float:
    t = max(0.0, min(1.0, t))
    return t * t * (3.0 - 2.0 * t)


def _value_noise(u: float, v: float, period_x: int, period_y: int, seed: int) -> float:
    x = u * period_x
    y = v * period_y
    ix = int(math.floor(x))
    iy = int(math.floor(y))
    fx = _smoothstep(x - ix)
    fy = _smoothstep(y - iy)
    ix0 = ix % period_x
    ix1 = (ix + 1) % period_x
    iy0 = iy % period_y
    iy1 = (iy + 1) % period_y

    a = _hash2(ix0, iy0, seed)
    b = _hash2(ix1, iy0, seed)
    c = _hash2(ix0, iy1, seed)
    d = _hash2(ix1, iy1, seed)
    return (a * (1.0 - fx) + b * fx) * (1.0 - fy) + (c * (1.0 - fx) + d * fx) * fy


def _fbm_tileable(u: float, v: float, base_px: int, base_py: int, seed: int, octaves: int = 3) -> float:
    total = 0.0
    amp = 0.56
    norm = 0.0
    px, py = base_px, base_py
    for i in range(octaves):
        total += _value_noise(u, v, px, py, seed + i * 37) * amp
        norm += amp
        amp *= 0.44
        px *= 2
        py *= 2
    return total / norm


def _lerp_rgb(c0: tuple, c1: tuple, t: float) -> tuple:
    t = max(0.0, min(1.0, t))
    return (
        c0[0] + (c1[0] - c0[0]) * t,
        c0[1] + (c1[1] - c0[1]) * t,
        c0[2] + (c1[2] - c0[2]) * t,
    )


def _srgb_hex_to_rgb01(hex_str: str) -> tuple:
    h = hex_str.lstrip("#")
    return (int(h[0:2], 16) / 255.0, int(h[2:4], 16) / 255.0, int(h[4:6], 16) / 255.0)


def _srgb_to_linear_channel(c: float) -> float:
    if c <= 0.04045:
        return c / 12.92
    return ((c + 0.055) / 1.055) ** 2.4


def _srgb_hex_to_linear_rgba(hex_str: str, alpha: float = 1.0) -> tuple:
    r, g, b = _srgb_hex_to_rgb01(hex_str)
    return (
        _srgb_to_linear_channel(r),
        _srgb_to_linear_channel(g),
        _srgb_to_linear_channel(b),
        alpha,
    )


def make_directional_weathered_image(
    name: str,
    size: int,
    base_hex: str,
    dark_hex: str,
    scuff_hex: str,
    seed: int,
    mode: str = "generic",
) -> bpy.types.Image:
    """Create compact UV-aligned stylized weathering image (broad blotches + garment wear)."""
    img = bpy.data.images.new(name=name, width=size, height=size, alpha=False, float_buffer=False)
    img.colorspace_settings.name = "sRGB"

    base_c = _srgb_hex_to_rgb01(base_hex)
    dark_c = _srgb_hex_to_rgb01(dark_hex)
    scuff_c = _srgb_hex_to_rgb01(scuff_hex)
    highlight_c = (
        min(1.0, base_c[0] * 1.15 + 0.04),
        min(1.0, base_c[1] * 1.12 + 0.02),
        min(1.0, base_c[2] * 1.05 + 0.01),
    )

    pixels = [1.0] * (size * size * 4)
    inv_size = 1.0 / size

    for y in range(size):
        v = (y + 0.5) * inv_size
        for x in range(size):
            u = (x + 0.5) * inv_size
            n_broad = _fbm_tileable(u, v, 4, 4, seed, octaves=3)
            n_scuff = _fbm_tileable(u, v, 6, 6, seed + 109, octaves=2)
            n_var = _fbm_tileable(u, v, 3, 2, seed + 223, octaves=2)

            dark_t = _smoothstep((0.50 - n_broad) / 0.28)
            col = _lerp_rgb(base_c, dark_c, dark_t * 0.78)
            scuff_mask = _smoothstep((n_scuff - 0.54) / 0.36)

            if mode == "shirt_orange":
                sun_fade = _smoothstep((v - 0.62) / 0.34) * (0.45 + 0.55 * n_var)
                col = _lerp_rgb(col, highlight_c, sun_fade * 0.40)
                low_grime = _smoothstep((0.46 - v) / 0.36)
                col = _lerp_rgb(col, dark_c, low_grime * 0.26 * (1.0 - scuff_mask * 0.5))
                col = _lerp_rgb(col, scuff_c, scuff_mask * 0.46)
            elif mode == "shirt_dark":
                hem_wear = 0.35 + 0.65 * _smoothstep((0.48 - v) / 0.42)
                col = _lerp_rgb(col, scuff_c, scuff_mask * hem_wear * 0.76)
            elif mode == "reflective":
                n_streak = _fbm_tileable(u, v, 8, 2, seed + 307, octaves=2)
                smudge = _smoothstep((0.52 - n_streak) / 0.32)
                col = _lerp_rgb(base_c, dark_c, smudge * 0.52)
                col = _lerp_rgb(col, scuff_c, scuff_mask * 0.36)
            elif mode == "pants_cargo":
                knee_band = math.exp(-((v - 0.44) / 0.14) ** 2)
                hem_band = _smoothstep((0.28 - v) / 0.26)
                hip_grime = _smoothstep((v - 0.78) / 0.20)
                wear_zone = min(1.0, 0.22 + knee_band * 0.85 + hem_band * 0.65)
                col = _lerp_rgb(col, dark_c, hip_grime * 0.24)
                col = _lerp_rgb(col, scuff_c, scuff_mask * wear_zone * 0.86)
            elif mode == "boots":
                toe_wear = 0.35 + 0.65 * _smoothstep((0.48 - v) / 0.44)
                col = _lerp_rgb(col, scuff_c, scuff_mask * toe_wear * 0.80)
            elif mode == "skin":
                # Subtle warm painterly tone: lighter outer forearm, warmer reddish knuckle/fingertip tint
                muscle_var = _smoothstep((n_broad - 0.36) / 0.44)
                col = _lerp_rgb(dark_c, base_c, 0.44 + muscle_var * 0.56)
                knuckle_warmth = _smoothstep((0.40 - v) / 0.38)
                warm_tint = (min(1.0, base_c[0] * 1.07), base_c[1] * 0.88, base_c[2] * 0.86)
                col = _lerp_rgb(col, warm_tint, knuckle_warmth * 0.28)
                col = _lerp_rgb(col, scuff_c, scuff_mask * 0.28)
            else:
                col = _lerp_rgb(col, scuff_c, scuff_mask * 0.55)

            idx = (y * size + x) * 4
            pixels[idx] = col[0]
            pixels[idx + 1] = col[1]
            pixels[idx + 2] = col[2]
            pixels[idx + 3] = 1.0

    img.pixels.foreach_set(pixels)
    img.file_format = "PNG"
    img.pack()
    return img


def make_textured_material(
    name: str,
    image: bpy.types.Image,
    roughness: float,
    metallic: float = 0.0,
    specular_ior_level: float = 0.22,
    emission_color: tuple = None,
    emission_strength: float = 0.0,
) -> bpy.types.Material:
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    nodes = nt.nodes
    links = nt.links
    nodes.clear()

    out = nodes.new("ShaderNodeOutputMaterial")
    out.location = (400, 0)

    bsdf = nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.location = (80, 0)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = specular_ior_level
    if emission_color is not None and emission_strength > 0.0:
        bsdf.inputs["Emission Color"].default_value = emission_color
        bsdf.inputs["Emission Strength"].default_value = emission_strength

    tex = nodes.new("ShaderNodeTexImage")
    tex.location = (-260, 0)
    tex.image = image
    tex.extension = "REPEAT"

    links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return mat


def make_solid_material(
    name: str,
    hex_color: str,
    roughness: float,
    metallic: float = 0.0,
    specular_ior_level: float = 0.18,
) -> bpy.types.Material:
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = _srgb_hex_to_linear_rgba(hex_color)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = specular_ior_level
    return mat


# ---------------------------------------------------------------------------
# Helpers: bmesh low-poly builders & clean UVs
# ---------------------------------------------------------------------------

def add_lofted_vert_rings(
    bm: bmesh.types.BMesh,
    vert_rings: list,
    band_materials: list,
    cap_bottom: bool = False,
    cap_top: bool = False,
    bottom_mat: int = 0,
    top_mat: int = 0,
    closed: bool = True,
) -> list:
    created = []
    n = len(vert_rings[0])
    for r in range(len(vert_rings) - 1):
        mat_idx = band_materials[r]
        r0 = vert_rings[r]
        r1 = vert_rings[r + 1]
        limit = n if closed else n - 1
        for i in range(limit):
            j = (i + 1) % n
            try:
                f = bm.faces.new((r0[i], r0[j], r1[j], r1[i]))
                f.material_index = mat_idx
                f.smooth = False
                created.append(f)
            except ValueError:
                pass
    if cap_bottom and closed:
        try:
            f = bm.faces.new(list(reversed(vert_rings[0])))
            f.material_index = bottom_mat
            f.smooth = False
            created.append(f)
        except ValueError:
            pass
    if cap_top and closed:
        try:
            f = bm.faces.new(vert_rings[-1])
            f.material_index = top_mat
            f.smooth = False
            created.append(f)
        except ValueError:
            pass
    return created


def add_lofted_rings(
    bm: bmesh.types.BMesh,
    rings: list,
    band_materials: list,
    cap_bottom: bool = False,
    cap_top: bool = False,
    bottom_mat: int = 0,
    top_mat: int = 0,
    closed: bool = True,
) -> list:
    vert_rings = [[bm.verts.new(p) for p in ring] for ring in rings]
    return add_lofted_vert_rings(
        bm, vert_rings, band_materials, cap_bottom, cap_top, bottom_mat, top_mat, closed
    )


def add_frame_box(
    bm: bmesh.types.BMesh,
    center: Vector,
    x_dir: Vector,
    y_dir: Vector,
    z_dir: Vector,
    size: Vector,
    mat_idx: int,
) -> list:
    hx, hy, hz = size.x * 0.5, size.y * 0.5, size.z * 0.5
    corners = []
    for sz in (-hz, hz):
        for sx, sy in ((-hx, -hy), (hx, -hy), (hx, hy), (-hx, hy)):
            corners.append(center + x_dir * sx + y_dir * sy + z_dir * sz)
    verts = [bm.verts.new(p) for p in corners]
    quads = [
        (0, 3, 2, 1),
        (4, 5, 6, 7),
        (0, 1, 5, 4),
        (2, 3, 7, 6),
        (1, 2, 6, 5),
        (3, 0, 4, 7),
    ]
    faces = []
    for q in quads:
        f = bm.faces.new([verts[idx] for idx in q])
        f.material_index = mat_idx
        f.smooth = False
        faces.append(f)
    return faces


def add_box(
    bm: bmesh.types.BMesh,
    center: Vector,
    size: Vector,
    mat_idx: int,
    rot_euler: tuple = (0.0, 0.0, 0.0),
    taper_top_x: float = 1.0,
    taper_top_y: float = 1.0,
    taper_bot_x: float = 1.0,
    taper_bot_y: float = 1.0,
) -> list:
    hx, hy, hz = size.x * 0.5, size.y * 0.5, size.z * 0.5
    local = [
        Vector((-hx * taper_bot_x, -hy * taper_bot_y, -hz)),
        Vector((hx * taper_bot_x, -hy * taper_bot_y, -hz)),
        Vector((hx * taper_bot_x, hy * taper_bot_y, -hz)),
        Vector((-hx * taper_bot_x, hy * taper_bot_y, -hz)),
        Vector((-hx * taper_top_x, -hy * taper_top_y, hz)),
        Vector((hx * taper_top_x, -hy * taper_top_y, hz)),
        Vector((hx * taper_top_x, hy * taper_top_y, hz)),
        Vector((-hx * taper_top_x, hy * taper_top_y, hz)),
    ]
    mat = (
        Matrix.Translation(center)
        @ Matrix.Rotation(rot_euler[2], 4, "Z")
        @ Matrix.Rotation(rot_euler[1], 4, "Y")
        @ Matrix.Rotation(rot_euler[0], 4, "X")
    )
    verts = [bm.verts.new(mat @ p) for p in local]
    quads = [
        (0, 3, 2, 1),
        (4, 5, 6, 7),
        (0, 1, 5, 4),
        (2, 3, 7, 6),
        (1, 2, 6, 5),
        (3, 0, 4, 7),
    ]
    faces = []
    for q in quads:
        f = bm.faces.new([verts[idx] for idx in q])
        f.material_index = mat_idx
        f.smooth = False
        faces.append(f)
    return faces


def add_disc(
    bm: bmesh.types.BMesh,
    center: Vector,
    normal: Vector,
    radius: float,
    thickness: float,
    sides: int,
    mat_idx: int,
) -> None:
    n = normal.normalized()
    ref = Vector((0.0, 0.0, 1.0)) if abs(n.z) < 0.9 else Vector((1.0, 0.0, 0.0))
    u = ref.cross(n).normalized()
    v = n.cross(u).normalized()
    r_back = []
    r_front = []
    for i in range(sides):
        ang = (2.0 * math.pi * i) / sides
        offset = u * (math.cos(ang) * radius) + v * (math.sin(ang) * radius)
        r_back.append(center + offset - n * (thickness * 0.25))
        r_front.append(center + offset + n * (thickness * 0.75))
    add_lofted_rings(bm, [r_back, r_front], [mat_idx], cap_bottom=False, cap_top=True, top_mat=mat_idx)


def add_conformed_patch(
    bm: bmesh.types.BMesh,
    grid_back: list,
    grid_front: list,
    row_materials: list,
) -> None:
    """Build a closed curved low-poly shell conforming directly to a garment surface grid.
       grid_back / grid_front: list of rows, each row a list of Vector (left -> right).
    """
    n_rows = len(grid_front)
    n_cols = len(grid_front[0])
    vf = [[bm.verts.new(p) for p in row] for row in grid_front]
    vb = [[bm.verts.new(p) for p in row] for row in grid_back]

    # Front faces
    for r in range(n_rows - 1):
        mat_idx = row_materials[r]
        for c in range(n_cols - 1):
            f = bm.faces.new((vf[r][c], vf[r][c + 1], vf[r + 1][c + 1], vf[r + 1][c]))
            f.material_index = mat_idx
            f.smooth = False

    # Side walls (left & right columns)
    for r in range(n_rows - 1):
        mat_idx = row_materials[r]
        fl = bm.faces.new((vb[r][0], vf[r][0], vf[r + 1][0], vb[r + 1][0]))
        fl.material_index = mat_idx
        fl.smooth = False
        fr = bm.faces.new((vf[r][-1], vb[r][-1], vb[r + 1][-1], vf[r + 1][-1]))
        fr.material_index = mat_idx
        fr.smooth = False

    # Bottom & top walls
    for c in range(n_cols - 1):
        f_bot = bm.faces.new((vb[0][c], vb[0][c + 1], vf[0][c + 1], vf[0][c]))
        f_bot.material_index = row_materials[0]
        f_bot.smooth = False
        f_top = bm.faces.new((vf[-1][c], vf[-1][c + 1], vb[-1][c + 1], vb[-1][c]))
        f_top.material_index = row_materials[-1]
        f_top.smooth = False


def add_lowpoly_d_ring(
    bm: bmesh.types.BMesh,
    top_center: Vector,
    radius_x: float,
    drop_z: float,
    tube_r: float,
    tube_sides: int,
    mat_idx: int,
) -> None:
    """Build a crisp low-poly weathered-steel D-ring in the XZ plane hanging at back waist (+Y)."""
    # Path points in XZ plane (0, +Y) starting top-left -> top-right -> curved bottom arc -> back to top-left
    path = [
        top_center + Vector((-radius_x * 0.92, 0.0, 0.0)),
        top_center + Vector((radius_x * 0.92, 0.0, 0.0)),
        top_center + Vector((radius_x * 1.02, 0.0, -drop_z * 0.36)),
        top_center + Vector((radius_x * 0.86, 0.0, -drop_z * 0.78)),
        top_center + Vector((radius_x * 0.38, 0.0, -drop_z)),
        top_center + Vector((-radius_x * 0.38, 0.0, -drop_z)),
        top_center + Vector((-radius_x * 0.86, 0.0, -drop_z * 0.78)),
        top_center + Vector((-radius_x * 1.02, 0.0, -drop_z * 0.36)),
    ]
    n_pts = len(path)
    rings = []
    for i in range(n_pts):
        p_prev = path[(i - 1) % n_pts]
        p_curr = path[i]
        p_next = path[(i + 1) % n_pts]
        tangent = (p_next - p_prev).normalized()
        normal_y = Vector((0.0, 1.0, 0.0))
        binorm = tangent.cross(normal_y).normalized()
        ring = []
        for s in range(tube_sides):
            ang = (2.0 * math.pi * s) / tube_sides
            ring.append(p_curr + binorm * (math.cos(ang) * tube_r) + normal_y * (math.sin(ang) * tube_r))
        rings.append(ring)

    # Loft closed D-loop
    vrings = [[bm.verts.new(p) for p in r] for r in rings]
    for i in range(n_pts):
        r0 = vrings[i]
        r1 = vrings[(i + 1) % n_pts]
        for s in range(tube_sides):
            sn = (s + 1) % tube_sides
            f = bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
            f.material_index = mat_idx
            f.smooth = False


def assign_garment_uvs(
    mesh: bpy.types.Mesh,
    z_min: float,
    z_max: float,
    ref_mat_idx: int = -1,
    skin_mat_idx: int = -1,
    skin_z_min: float = 0.245,
    skin_z_max: float = 0.405,
) -> None:
    """Clean height-aligned cylindrical UVs (V=0 bottom, V=1 top) so directional wear reads cleanly."""
    uv_layer = mesh.uv_layers.new(name="UVMap")
    uv_data = uv_layer.data
    verts = mesh.vertices
    z_span = max(0.01, z_max - z_min)
    skin_span = max(0.01, skin_z_max - skin_z_min)

    for poly in mesh.polygons:
        is_refl = (ref_mat_idx >= 0 and poly.material_index == ref_mat_idx)
        is_skin = (skin_mat_idx >= 0 and poly.material_index == skin_mat_idx)
        angles = [math.atan2(verts[mesh.loops[li].vertex_index].co.y, verts[mesh.loops[li].vertex_index].co.x) for li in poly.loop_indices]
        a0 = angles[0]
        unwrapped = [a0]
        for a in angles[1:]:
            da = a - a0
            while da > math.pi:
                da -= 2.0 * math.pi
            while da < -math.pi:
                da += 2.0 * math.pi
            unwrapped.append(a0 + da)

        for idx_in_poly, loop_idx in enumerate(poly.loop_indices):
            co = verts[mesh.loops[loop_idx].vertex_index].co
            u = (unwrapped[idx_in_poly] + math.pi) / (2.0 * math.pi)
            if is_refl:
                uv_data[loop_idx].uv = (u * 2.0, (co.z - z_min) / z_span * 2.5)
            elif is_skin:
                uv_data[loop_idx].uv = (u * 1.5, max(0.0, min(1.0, (co.z - skin_z_min) / skin_span)))
            else:
                uv_data[loop_idx].uv = (u, max(0.0, min(1.0, (co.z - z_min) / z_span)))


def finalize_mesh_object(
    name: str,
    bm: bmesh.types.BMesh,
    materials: list,
    col: bpy.types.Collection,
    uv_z_min: float,
    uv_z_max: float,
    refl_mat_idx: int = -1,
    skin_mat_idx: int = -1,
) -> bpy.types.Object:
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)

    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()

    for mat in materials:
        mesh.materials.append(mat)

    for poly in mesh.polygons:
        poly.use_smooth = False

    assign_garment_uvs(mesh, uv_z_min, uv_z_max, ref_mat_idx=refl_mat_idx, skin_mat_idx=skin_mat_idx)

    obj = bpy.data.objects.new(name, mesh)
    link_object(obj, col)
    obj.location = (0.0, 0.0, 0.0)
    obj.rotation_euler = (0.0, 0.0, 0.0)
    obj.scale = (1.0, 1.0, 1.0)
    return obj


# ---------------------------------------------------------------------------
# Outfit part 1: UNIFIED MANIFOLD WORK SHIRT (torso + welded sleeves + belt & D-ring)
# ---------------------------------------------------------------------------

def _torso_ring_coords(
    z: float,
    cy: float,
    rx: float,
    ry: float,
    chest_push: float,
    back_push: float,
    square: float,
    fold_amp: float = 0.0,
    hem_curve: float = 0.0,
    row_seed: int = 0,
) -> list:
    pts = []
    for i in range(16):
        ang = -math.pi * 0.5 + (2.0 * math.pi * i) / 16.0
        ca = math.cos(ang)
        sa = math.sin(ang)
        sx = math.copysign(abs(ca) ** (1.0 - square), ca)
        sy = math.copysign(abs(sa) ** (1.0 - square * 0.45), sa)

        fold = fold_amp * math.sin(i * 2.1 + row_seed * 1.7) if (fold_amp > 0.0 and i not in (0, 8)) else 0.0
        x = sx * (rx + fold)
        y = cy + sy * (ry + fold * 0.65)
        if sa < 0.0:
            y -= ((-sa) ** 1.7) * chest_push
        elif sa > 0.0:
            y += (sa ** 1.6) * back_push

        pts.append(Vector((x, y, z + hem_curve * (ca * ca))))
    return pts


def _sample_torso_front_y(torso_vrings: list, z_query: float) -> float:
    zs = [ring[0].co.z for ring in torso_vrings]
    fys = [ring[0].co.y for ring in torso_vrings]
    if z_query <= zs[0]:
        return fys[0]
    if z_query >= zs[-1]:
        return fys[-1]
    for r in range(len(zs) - 1):
        if zs[r] <= z_query <= zs[r + 1]:
            t = (z_query - zs[r]) / max(1e-6, zs[r + 1] - zs[r])
            return fys[r] + (fys[r + 1] - fys[r]) * t
    return fys[0]


def _sample_torso_surface_at_xz(torso_vrings: list, x_query: float, z_query: float, front: bool = True) -> tuple:
    """Return (surface_point, outward_normal) on the curved 16-sided torso front/back at (x, z)."""
    # Find bounding row pair
    r0, r1, t_z = 0, 1, 0.0
    for r in range(len(torso_vrings) - 1):
        z0 = torso_vrings[r][0].co.z
        z1 = torso_vrings[r + 1][0].co.z
        if z0 <= z_query <= z1:
            r0, r1 = r, r + 1
            t_z = (z_query - z0) / max(1e-6, z1 - z0)
            break

    # Interpolated ring points
    ring = [
        torso_vrings[r0][i].co.lerp(torso_vrings[r1][i].co, t_z)
        for i in range(16)
    ]

    # Pick front half indices [12..15, 0..4] or back half [4..12]
    seq = [12, 13, 14, 15, 0, 1, 2, 3, 4] if front else [12, 11, 10, 9, 8, 7, 6, 5, 4]
    y_val = ring[seq[0]].y
    n_vec = Vector((0.0, -1.0 if front else 1.0, 0.0))

    for idx in range(len(seq) - 1):
        p0 = ring[seq[idx]]
        p1 = ring[seq[idx + 1]]
        if min(p0.x, p1.x) - 1e-4 <= x_query <= max(p0.x, p1.x) + 1e-4:
            tx = (x_query - p0.x) / max(1e-6, p1.x - p0.x) if abs(p1.x - p0.x) > 1e-6 else 0.5
            tx = max(0.0, min(1.0, tx))
            y_val = p0.y + (p1.y - p0.y) * tx
            dx = p1.x - p0.x
            dy = p1.y - p0.y
            n_vec = Vector((dy, -dx, 0.0)) if front else Vector((-dy, dx, 0.0))
            if (front and n_vec.y > 0.0) or (not front and n_vec.y < 0.0):
                n_vec = -n_vec
            n_vec.normalize()
            break

    return Vector((x_query, y_val, z_query)), n_vec


def _make_sleeve_ring_verts(
    bm: bmesh.types.BMesh,
    center: Vector,
    axis: Vector,
    ru_fb: float,
    rv_ud: float,
    fold_amp: float = 0.0,
    fold_phase: float = 0.0,
) -> list:
    up_hint = Vector((0.0, 0.0, 1.0))
    up_perp = (up_hint - axis * up_hint.dot(axis)).normalized()
    front_hint = Vector((0.0, -1.0, 0.0))
    front_perp = (front_hint - axis * front_hint.dot(axis)).normalized()
    front_perp = (front_perp - up_perp * front_perp.dot(up_perp)).normalized()
    if front_perp.y > 0.0:
        front_perp = -front_perp

    angles_deg = [0, 36, 72, 108, 144, 180, 216, 252, 288, 324]
    verts = []
    for k, deg in enumerate(angles_deg):
        ang = math.radians(deg)
        crease = fold_amp * math.sin(k * 2.3 + fold_phase) if fold_amp > 0.0 else 0.0
        pt = (
            center
            + up_perp * (math.cos(ang) * (rv_ud + crease))
            + front_perp * (math.sin(ang) * (ru_fb + crease * 0.7))
        )
        verts.append(bm.verts.new(pt))
    return verts


def _loft_loop_adaptive(
    bm: bmesh.types.BMesh,
    loop_a: list,
    loop_b: list,
    mat_idx: int,
) -> list:
    """Watertight adaptive loft between two closed BMVert loops of unequal lengths (len_a <= len_b)."""
    na, nb = len(loop_a), len(loop_b)
    if na == nb:
        return add_lofted_vert_rings(bm, [loop_a, loop_b], [mat_idx], closed=True)

    faces = []
    ia, ib = 0, 0
    while ia < na or ib < nb:
        if ia >= na:
            # Close remaining b edges with fan triangles to loop_a[0]
            v_a = loop_a[0]
            v_b0 = loop_b[ib % nb]
            v_b1 = loop_b[(ib + 1) % nb]
            if len({v_a, v_b0, v_b1}) == 3:
                f = bm.faces.new((v_a, v_b0, v_b1))
                f.material_index = mat_idx
                f.smooth = False
                faces.append(f)
            ib += 1
        elif ib >= nb:
            v_a0 = loop_a[ia % na]
            v_a1 = loop_a[(ia + 1) % na]
            v_b = loop_b[0]
            if len({v_a0, v_a1, v_b}) == 3:
                f = bm.faces.new((v_a0, v_a1, v_b))
                f.material_index = mat_idx
                f.smooth = False
                faces.append(f)
            ia += 1
        else:
            frac_a_next = (ia + 1) / na
            frac_b_next = (ib + 1) / nb
            if abs(frac_a_next - frac_b_next) < 0.08:
                quad = (loop_a[ia % na], loop_a[(ia + 1) % na], loop_b[(ib + 1) % nb], loop_b[ib % nb])
                if len(set(quad)) == 4:
                    f = bm.faces.new(quad)
                    f.material_index = mat_idx
                    f.smooth = False
                    faces.append(f)
                ia += 1
                ib += 1
            elif frac_b_next < frac_a_next:
                tri = (loop_a[ia % na], loop_b[(ib + 1) % nb], loop_b[ib % nb])
                if len(set(tri)) == 3:
                    f = bm.faces.new(tri)
                    f.material_index = mat_idx
                    f.smooth = False
                    faces.append(f)
                ib += 1
            else:
                tri = (loop_a[ia % na], loop_a[(ia + 1) % na], loop_b[ib % nb])
                if len(set(tri)) == 3:
                    f = bm.faces.new(tri)
                    f.material_index = mat_idx
                    f.smooth = False
                    faces.append(f)
                ia += 1
    return faces


def _build_welded_anatomical_hand(
    bm: bmesh.types.BMesh,
    wrist_ring_10: list,
    wrist_center: Vector,
    dir_hand: Vector,
    side: int,
    mat_skin: int,
    mat_nail: int,
) -> None:
    """Build a sculpted, fully welded manifold anatomical hand directly from the 10-vert wrist ring.
       Topology:
         wrist (10) -> R1 carpal heel (16) -> R1b thumb base (32) -> R2 mid-palm (32) -> R3 knuckle arch (32)
         + 3 angled interdigital skin webs
         + 4 welded 8-sided 3-phalanx fingers with MCP/PIP/DIP knuckles, natural cascade curl & nails
         + 8-vert welded radial thumb socket (thenar mound + purlicue web) + 8-sided opposed thumb & nail
    """
    down = dir_hand.normalized()
    out_d = (Vector((side * 1.0, 0.0, 0.0)) - down * (side * down.x)).normalized()
    rad = (Vector((0.0, -1.0, 0.0)) - down * (-down.y)).normalized()
    rad = (rad - out_d * rad.dot(out_d)).normalized()
    if rad.y > 0.0:
        rad = -rad
    palm_in = -out_d

    def H(u_rad: float, v_dors: float, w_dist: float) -> Vector:
        return wrist_center + rad * u_rad + out_d * v_dors + down * w_dist

    # Reorder wrist_ring_10 monotonically: dorsal (radial->ulnar) then palmar (ulnar->radial)
    w_loop = [
        wrist_ring_10[2], wrist_ring_10[1], wrist_ring_10[0], wrist_ring_10[9], wrist_ring_10[8],
        wrist_ring_10[7], wrist_ring_10[6], wrist_ring_10[5], wrist_ring_10[4], wrist_ring_10[3],
    ]

    # Helper to create 2*M vertex anatomical palm ring (D[0..M-1] radial->ulnar, P[M-1..0] ulnar->radial)
    def make_palm_ring(M: int, w_base: float, u_half: float, dors_t: float, palm_t: float, row_kind: str) -> tuple:
        d_verts, p_verts = [], []
        for k in range(M):
            t = k / (M - 1)  # 0 = radial (+u), 1 = ulnar (-u)
            s_u = 1.0 - 2.0 * t
            u = s_u * u_half

            # Slight curve across hand width (convex transverse arch)
            arch_edge = 1.0 - (s_u * s_u) * 0.28
            vd = dors_t * arch_edge
            vp = -palm_t * arch_edge
            w = w_base

            if row_kind == "carpal":
                # Subtle radial/ulnar wrist heel widening & thenar mound start
                if t < 0.35:
                    vp -= (1.0 - t / 0.35) * 0.0022
            elif row_kind == "r1b":
                # Thenar eminence swelling (radial palmar) + hypothenar start (ulnar palmar)
                thenar = math.exp(-((t - 0.16) / 0.18) ** 2)
                hypo = math.exp(-((t - 0.86) / 0.16) ** 2)
                vp -= thenar * 0.0046 + hypo * 0.0020
                vd += math.exp(-((t - 0.50) / 0.38) ** 2) * 0.0012
            elif row_kind == "mid":
                # Sculpted central palm hollow + thenar/hypothenar pads + subtle dorsal tendons
                thenar = math.exp(-((t - 0.14) / 0.16) ** 2)
                hypo = math.exp(-((t - 0.86) / 0.16) ** 2)
                hollow = math.exp(-((t - 0.50) / 0.24) ** 2)
                vp = vp - thenar * 0.0042 - hypo * 0.0024 + hollow * 0.0022
                # Slight metacarpal tendon ridges toward 4 finger lines
                finger_t = (t * 4.0) % 1.0
                tendon = math.exp(-((finger_t - 0.5) / 0.22) ** 2)
                vd += tendon * 0.0009
                # Subtle distal knuckle arch curve (pinky slightly proximal)
                w += math.sin(t * math.pi) * 0.0022 - (t ** 2.2) * 0.0028
            elif row_kind == "knuckle":
                # Assign finger centers cleanly across 4 groups of 4 verts (k = 4*f + j, j=0..3)
                f = k // 4
                j = k % 4
                # Finger centers (u) and MCP distal reach (w)
                f_u_centers = [0.0154, 0.0054, -0.0048, -0.0144]
                f_w_reach = [0.0385, 0.0410, 0.0382, 0.0338]
                f_half_w = [0.0047, 0.0050, 0.0046, 0.0040]
                f_thick = [0.0052, 0.0056, 0.0051, 0.0044]
                # Cross-sectional offsets for j=0..3 (radial edge, mid-radial, mid-ulnar, ulnar edge)
                j_s = [1.0, 0.38, -0.38, -1.0][j]
                j_dors = [0.35, 1.08, 1.08, 0.35][j]
                j_palm = [-0.25, -0.95, -0.95, -0.25][j]

                u = f_u_centers[f] + j_s * f_half_w[f]
                w = f_w_reach[f]
                # Prominent dorsal MCP knuckle domes (middle peaks) + soft palmar knuckle pads
                vd = f_thick[f] * j_dors + (0.0014 if j in (1, 2) else 0.0)
                vp = f_thick[f] * j_palm - (0.0008 if j in (1, 2) else 0.0)
                # Slightly dip web valleys toward palm for natural angled webbing
                if j in (0, 3) and not (f == 0 and j == 0) and not (f == 3 and j == 3):
                    w -= 0.0012
                    vp -= 0.0008

            # Slight natural inward palm cup
            cup_d = (1.0 - s_u * s_u) * 0.0015
            d_verts.append(bm.verts.new(H(u, vd - cup_d * 0.3, w)))
            p_verts.append(bm.verts.new(H(u, vp + cup_d * 0.5, w)))
        return d_verts, p_verts

    r1_d, r1_p = make_palm_ring(8, 0.0075, 0.0182, 0.0092, 0.0086, "carpal")
    r1b_d, r1b_p = make_palm_ring(16, 0.0140, 0.0202, 0.0092, 0.0088, "r1b")
    r2_d, r2_p = make_palm_ring(16, 0.0252, 0.0216, 0.0086, 0.0082, "mid")
    r3_d, r3_p = make_palm_ring(16, 0.0385, 0.0208, 0.0068, 0.0068, "knuckle")
    # Gently taper the ulnar/pinky heel edge so wrist flows smoothly into hypothenar border
    for v_edge in (r1b_d[-1], r1b_p[-1], r2_d[-1], r2_p[-1]):
        v_edge.co += rad * 0.0018

    r1_loop = r1_d + list(reversed(r1_p))
    r1b_loop = r1b_d + list(reversed(r1b_p))
    r2_loop = r2_d + list(reversed(r2_p))
    r3_loop = r3_d + list(reversed(r3_p))

    # Wrist (10) -> Carpal heel (16) -> R1b thumb-base (32)
    _loft_loop_adaptive(bm, w_loop, r1_loop, mat_skin)
    _loft_loop_adaptive(bm, r1_loop, r1b_loop, mat_skin)

    # R1b (32) -> R2 (32), leaving out the exact 3 radial quads for the 8-vertex thumb socket!
    # Indices in loop: D[0..15] -> 0..15; P[15..0] -> 16..31 (so P[0]=31, P[1]=30, P[2]=29)
    # Edges skipped: (0->1), (31->0), (30->31)  =>  quads between D1-D0, D0-P0, P0-P1
    thumb_skip = {0, 30, 31}
    for i in range(32):
        if i in thumb_skip:
            continue
        j = (i + 1) % 32
        f = bm.faces.new((r1b_loop[i], r1b_loop[j], r2_loop[j], r2_loop[i]))
        f.material_index = mat_skin
        f.smooth = False

    # R2 (32) -> R3 (32): 100% pure quads leading directly to the 4 MCP knuckle domes!
    add_lofted_vert_rings(bm, [r2_loop, r3_loop], [mat_skin], closed=True)

    # 3 sloped interdigital skin webs between fingers (Index-Mid, Mid-Ring, Ring-Pinky)
    for f_idx in range(3):
        c_l = 4 * f_idx + 3
        c_r = 4 * f_idx + 4
        # Slight distal palmar slope on web edge
        r3_p[c_l].co += down * 0.0016
        r3_p[c_r].co += down * 0.0016
        wf = bm.faces.new((r3_d[c_l], r3_d[c_r], r3_p[c_r], r3_p[c_l]))
        wf.material_index = mat_skin
        wf.smooth = False

    # --- 4 WELDED 8-SIDED ANATOMICAL FINGERS (3 phalanges + PIP/DIP knuckles + nails) ---
    # Exact order around each finger matches ring winding: [d0, d1, d2, d3, p3, p2, p1, p0]
    finger_configs = [
        # (f_idx, len_prox, len_mid, len_dist, r_base, curls_deg(mcp,pip,dip), splay_deg)
        (0, 0.0155, 0.0105, 0.0082, 0.0049, (11.0, 16.0, 14.0), +3.0),  # Index
        (1, 0.0175, 0.0115, 0.0090, 0.0052, (15.0, 20.0, 16.0), +0.4),  # Middle
        (2, 0.0160, 0.0105, 0.0084, 0.0048, (19.0, 24.0, 18.0), -1.2),  # Ring
        (3, 0.0122, 0.0082, 0.0068, 0.0042, (23.0, 28.0, 20.0), -3.2),  # Pinky
    ]

    # Precomputed cross-section template (8 verts: d0,d1,d2,d3,p3,p2,p1,p0) in (u_rad, v_dors)
    prof_u = [1.0, 0.38, -0.38, -1.0, -1.0, -0.38, 0.38, 1.0]
    prof_v = [0.35, 1.02, 1.02, 0.35, -0.25, -0.94, -0.94, -0.25]

    for (f_idx, lp, lm, ld, rb, (c_mcp, c_pip, c_dip), splay_deg) in finger_configs:
        c0 = 4 * f_idx
        root_loop = [
            r3_d[c0 + 0], r3_d[c0 + 1], r3_d[c0 + 2], r3_d[c0 + 3],
            r3_p[c0 + 3], r3_p[c0 + 2], r3_p[c0 + 1], r3_p[c0 + 0],
        ]
        # Compute MCP root center directly from the welded 8 verts
        p_cur = sum((v.co for v in root_loop), Vector((0.0, 0.0, 0.0))) / 8.0

        splay_r = math.radians(splay_deg)
        f_rad = (rad * math.cos(splay_r) + down * math.sin(splay_r) * 0.15).normalized()
        f_down = down
        f_out = out_d

        def advance(pos: Vector, cur_down: Vector, cur_out: Vector, length: float, curl_deg: float) -> tuple:
            cr = math.radians(curl_deg)
            nxt_down = (cur_down * math.cos(cr) - cur_out * math.sin(cr)).normalized()
            nxt_out = (cur_out * math.cos(cr) + cur_down * math.sin(cr)).normalized()
            nxt_pos = pos + nxt_down * length
            return nxt_pos, nxt_down, nxt_out

        def make_f_ring(pos: Vector, cur_out: Vector, ru: float, rv_dors: float, rv_palm: float, pad_bulge: float = 0.0, nail_flat: bool = False) -> list:
            f_rad_o = (f_rad - cur_out * f_rad.dot(cur_out)).normalized()
            ring = []
            for k in range(8):
                du = prof_u[k] * ru
                if prof_v[k] >= 0.0:
                    dv = prof_v[k] * rv_dors
                    if nail_flat and k in (1, 2):
                        dv *= 0.88  # Slightly flattened nail bed
                else:
                    dv = prof_v[k] * rv_palm - (pad_bulge if k in (5, 6) else 0.0)
                ring.append(bm.verts.new(pos + f_rad_o * du + cur_out * dv))
            return ring

        p_pm, d_p, o_p = advance(p_cur, f_down, f_out, lp * 0.50, c_mcp)
        p_pip, d_p, o_p = advance(p_pm, d_p, o_p, lp * 0.50, 2.0)
        p_mm, d_m, o_m = advance(p_pip, d_p, o_p, lm * 0.52, c_pip)
        p_dip, d_m, o_m = advance(p_mm, d_m, o_m, lm * 0.48, 2.0)
        p_pad, d_d, o_d = advance(p_dip, d_m, o_m, ld * 0.64, c_dip)
        p_tip, d_d, o_d = advance(p_pad, d_d, o_d, ld * 0.36, 4.0)

        f_rings = [
            root_loop,
            make_f_ring(p_pm, o_p, rb * 0.90, rb * 0.92, rb * 0.88),
            make_f_ring(p_pip, o_p, rb * 0.96, rb * 1.04, rb * 0.84),  # PIP knuckle swell + palmar crease
            make_f_ring(p_mm, o_m, rb * 0.82, rb * 0.84, rb * 0.80),
            make_f_ring(p_dip, o_m, rb * 0.86, rb * 0.92, rb * 0.78),  # DIP knuckle swell
            make_f_ring(p_pad, o_d, rb * 0.78, rb * 0.72, rb * 0.84, pad_bulge=0.0007, nail_flat=True),
            make_f_ring(p_tip, o_d, rb * 0.52, rb * 0.48, rb * 0.50, nail_flat=True),
        ]

        # Build quads and assign subtle matte fingernail material ONLY to dorsal middle face (k=1->2) on distal segment
        for r_i in range(len(f_rings) - 1):
            r0, r1 = f_rings[r_i], f_rings[r_i + 1]
            for k in range(8):
                kn = (k + 1) % 8
                face = bm.faces.new((r0[k], r0[kn], r1[kn], r1[k]))
                face.material_index = mat_nail if (r_i == 5 and k == 1) else mat_skin
                face.smooth = False

        # Smooth rounded fingertip dome cap (center apex pushed forward 1.2 mm)
        tip_center = sum((v.co for v in f_rings[-1]), Vector((0.0, 0.0, 0.0))) / 8.0
        v_apex = bm.verts.new(tip_center + d_d * (rb * 0.24))
        last_f = f_rings[-1]
        for k in range(8):
            kn = (k + 1) % 8
            tf = bm.faces.new((last_f[k], last_f[kn], v_apex))
            tf.material_index = mat_skin
            tf.smooth = False

    # --- WELDED 8-SIDED ANATOMICAL THUMB (from exact radial 8-vert socket!) ---
    # Exact boundary loop of skipped quads (0->1, 31->0, 30->31) between R1b and R2:
    thumb_root = [
        r2_d[1], r2_d[0], r2_p[0], r2_p[1],
        r1b_p[1], r1b_p[0], r1b_d[0], r1b_d[1],
    ]
    th_c = sum((v.co for v in thumb_root), Vector((0.0, 0.0, 0.0))) / 8.0

    # Natural relaxed opposition direction (more vertical & natural close to index)
    th_dir1 = (rad * 0.48 + down * 0.78 + palm_in * 0.40).normalized()
    th_dir2 = (rad * 0.34 + down * 0.78 + palm_in * 0.52).normalized()
    th_dir3 = (rad * 0.20 + down * 0.76 + palm_in * 0.62).normalized()

    # Thumb dorsal direction (facing outward-forward)
    th_dors1 = (out_d * 0.70 + rad * 0.55 - down * 0.45).normalized()
    th_dors1 = (th_dors1 - th_dir1 * th_dors1.dot(th_dir1)).normalized()
    th_side1 = th_dir1.cross(th_dors1).normalized()

    def make_th_ring(pos: Vector, t_dir: Vector, ru: float, rv_d: float, rv_p: float, nail_flat: bool = False) -> list:
        d_vec = (th_dors1 - t_dir * th_dors1.dot(t_dir)).normalized()
        s_vec = t_dir.cross(d_vec).normalized()
        ring = []
        # Match semantic order around thumb_root (distal dorsal -> radial -> palmar -> proximal palmar -> dorsal)
        th_angles = [math.radians(a) for a in (20, 65, 115, 160, 200, 245, 295, 340)]
        for k, ang in enumerate(th_angles):
            ca, sa = math.cos(ang), math.sin(ang)
            rv = rv_d if ca >= 0.0 else rv_p
            if nail_flat and k in (0, 7):
                rv *= 0.88
            ring.append(bm.verts.new(pos + d_vec * (ca * rv) + s_vec * (sa * ru)))
        return ring

    # Align thumb_root ordering smoothly to thumb cross-section (0=dorsal, 2=palmar, 4=prox palmar, 6=prox dorsal)
    # Just use minimal-twist permutation matching radial dot with make_th_ring[0]
    th_p1 = th_c + th_dir1 * 0.0145   # Thumb MCP knuckle (broad muscular metacarpal)
    th_p2 = th_p1 + th_dir2 * 0.0145  # Thumb IP joint
    th_p3 = th_p2 + th_dir3 * 0.0095  # Distal thumb pad + thumbnail
    th_p4 = th_p3 + th_dir3 * 0.0052  # Rounded thumb tip dome

    t_r1 = make_th_ring(th_p1, th_dir1, 0.0074, 0.0070, 0.0072)
    t_r2 = make_th_ring(th_p2, th_dir2, 0.0064, 0.0066, 0.0060)
    t_r3 = make_th_ring(th_p3, th_dir3, 0.0058, 0.0052, 0.0062, nail_flat=True)
    t_r4 = make_th_ring(th_p4, th_dir3, 0.0040, 0.0036, 0.0038, nail_flat=True)

    # Pick cyclic shift & flip of thumb_root minimizing total edge distance to t_r1 (guarantees ZERO twist!)
    best_root = thumb_root
    best_cost = 1e9
    for candidate_base in (thumb_root, list(reversed(thumb_root))):
        for sh in range(8):
            cand = candidate_base[sh:] + candidate_base[:sh]
            cost = sum((cand[k].co - t_r1[k].co).length_squared for k in range(8))
            if cost < best_cost:
                best_cost = cost
                best_root = cand

    th_rings = [best_root, t_r1, t_r2, t_r3, t_r4]
    for r_i in range(len(th_rings) - 1):
        r0, r1 = th_rings[r_i], th_rings[r_i + 1]
        for k in range(8):
            kn = (k + 1) % 8
            face = bm.faces.new((r0[k], r0[kn], r1[kn], r1[k]))
            face.material_index = mat_nail if (r_i == 3 and k == 7) else mat_skin
            face.smooth = False

    # Rounded dome apex for thumb tip
    th_tip_c = sum((v.co for v in th_rings[-1]), Vector((0.0, 0.0, 0.0))) / 8.0
    v_th_apex = bm.verts.new(th_tip_c + th_dir3 * 0.0018)
    last_t = th_rings[-1]
    for k in range(8):
        kn = (k + 1) % 8
        tf = bm.faces.new((last_t[k], last_t[kn], v_th_apex))
        tf.material_index = mat_skin
        tf.smooth = False


def build_shirt(materials: list, col: bpy.types.Collection) -> bpy.types.Object:
    """Unified manifold work shirt + muscular welded sleeves, forearms & sculpted anatomical hands."""
    # materials: [Orange, Dark, Reflective, NeckTag, Metal, Skin, Nail]
    MAT_ORANGE = 0
    MAT_DARK = 1
    MAT_REFL = 2
    MAT_TAG = 3
    MAT_METAL = 4
    MAT_SKIN = 5
    MAT_NAIL = 6
    bm = bmesh.new()

    torso_specs = [
        (0.348, 0.004, 0.097, 0.060, 0.003, 0.002, 0.14, 0.0024, 0.012),  # 0: Curved shirttail hem
        (0.386, 0.004, 0.094, 0.058, 0.003, 0.002, 0.14, 0.0024, 0.005),  # 1: Lower dark fold
        (0.404, 0.003, 0.092, 0.057, 0.003, 0.002, 0.15, 0.0008, 0.000),  # 2: Waist belt bottom
        (0.422, 0.003, 0.091, 0.057, 0.004, 0.003, 0.16, 0.0000, 0.000),  # 3: Waist belt top / lower refl start
        (0.442, 0.003, 0.091, 0.057, 0.005, 0.003, 0.16, 0.0008, 0.000),  # 4: Lower refl end
        (0.464, 0.003, 0.094, 0.059, 0.006, 0.004, 0.18, 0.0010, 0.000),  # 5: Mid orange
        (0.480, 0.002, 0.097, 0.061, 0.007, 0.005, 0.20, 0.0000, 0.000),  # 6: Upper refl start
        (0.500, 0.002, 0.100, 0.063, 0.008, 0.005, 0.22, 0.0000, 0.000),  # 7: Upper refl end / armpit (r_pit)
        (0.519, 0.003, 0.104, 0.063, 0.008, 0.006, 0.24, 0.0000, 0.000),  # 8: Mid armhole (r_lo)
        (0.538, 0.004, 0.104, 0.060, 0.006, 0.006, 0.24, 0.0000, 0.000),  # 9: Upper armhole (r_hi)
        (0.556, 0.005, 0.094, 0.053, 0.003, 0.004, 0.20, 0.0000, 0.000),  # 10: Shoulder slope (r_top)
        (0.568, 0.007, 0.054, 0.041, 0.000, 0.002, 0.08, 0.0000, 0.000),  # 11: Neck base (r_neck)
    ]
    row_band_mats = [
        MAT_DARK,    # 0->1
        MAT_DARK,    # 1->2
        MAT_DARK,    # 2->3
        MAT_REFL,    # 3->4 (lower reflective)
        MAT_ORANGE,  # 4->5
        MAT_ORANGE,  # 5->6
        MAT_REFL,    # 6->7 (upper reflective)
        MAT_ORANGE,  # 7->8
        MAT_ORANGE,  # 8->9
        MAT_ORANGE,  # 9->10
        MAT_ORANGE,  # 10->11
    ]

    torso_vrings = [
        [bm.verts.new(p) for p in _torso_ring_coords(*spec, row_seed=r)]
        for r, spec in enumerate(torso_specs)
    ]

    # Armhole openings on rows 7..9, cols {3,4} (+X) and {11,12} (-X)
    armhole_skip = {
        (7, 3), (7, 4), (8, 3), (8, 4), (9, 3), (9, 4),
        (7, 11), (7, 12), (8, 11), (8, 12), (9, 11), (9, 12),
    }
    for r in range(len(torso_vrings) - 1):
        mat_idx = row_band_mats[r]
        r0, r1 = torso_vrings[r], torso_vrings[r + 1]
        for i in range(16):
            if (r, i) in armhole_skip:
                continue
            j = (i + 1) % 16
            f = bm.faces.new((r0[i], r0[j], r1[j], r1[i]))
            f.material_index = mat_idx
            f.smooth = False

    # Inward shirttail hem return lip
    hem_inner = [
        bm.verts.new(Vector((v.co.x * 0.90, v.co.y * 0.88, v.co.z + 0.012)))
        for v in torso_vrings[0]
    ]
    add_lofted_vert_rings(bm, [hem_inner, torso_vrings[0]], [MAT_DARK], cap_bottom=True, bottom_mat=MAT_DARK)

    # Recessed inner neck yoke + subtle tan tag
    neck_inner = [
        bm.verts.new(Vector((v.co.x * 0.84, v.co.y * 0.82, v.co.z - 0.024)))
        for v in torso_vrings[-1]
    ]
    add_lofted_vert_rings(bm, [torso_vrings[-1], neck_inner], [MAT_ORANGE], cap_top=True, top_mat=MAT_DARK)
    add_box(bm, Vector((0.0, 0.036, 0.562)), Vector((0.024, 0.004, 0.009)), MAT_TAG)

    # --- WELDED 10-SIDED MUSCULAR SLEEVES + FOREARMS + HANDS (inside Outfit_Shirt!) ---
    armhole_loops = {
        +1: [
            torso_vrings[10][4], torso_vrings[10][3], torso_vrings[9][3], torso_vrings[8][3],
            torso_vrings[7][3], torso_vrings[7][4], torso_vrings[7][5], torso_vrings[8][5],
            torso_vrings[9][5], torso_vrings[10][5],
        ],
        -1: [
            torso_vrings[10][12], torso_vrings[10][13], torso_vrings[9][13], torso_vrings[8][13],
            torso_vrings[7][13], torso_vrings[7][12], torso_vrings[7][11], torso_vrings[8][11],
            torso_vrings[9][11], torso_vrings[10][11],
        ],
    }

    for side in (-1, 1):
        loop0 = armhole_loops[side]
        arm_center = sum((v.co for v in loop0), Vector((0.0, 0.0, 0.0))) / 10.0
        loop0[0].co.x += side * 0.005
        loop0[0].co.z -= 0.002
        loop0[5].co.x += side * 0.004

        d1 = Vector((side * 0.015, -0.001, -0.016))
        d2 = Vector((side * 0.018, -0.003, -0.032))
        dir_arm = Vector((side * math.cos(math.radians(65.0)), -math.sin(math.radians(3.5)), -math.sin(math.radians(65.0)))).normalized()
        dir_fore = Vector((side * math.cos(math.radians(64.0)), -math.sin(math.radians(6.5)), -math.sin(math.radians(64.0)))).normalized()
        dir_forearm = Vector((side * math.cos(math.radians(77.0)), -math.sin(math.radians(8.5)), -math.sin(math.radians(77.0)))).normalized()
        dir_hand = Vector((side * 0.09, -0.08, -0.992)).normalized()

        # Beefed-up muscular upper sleeve & rolled cuff
        c1 = arm_center + d1
        c2 = c1 + d2
        c3 = c2 + dir_arm * 0.023
        c4 = c3 + dir_arm * 0.019
        c5 = c4 + dir_fore * 0.022
        c6 = c5 + dir_fore * 0.003
        c7 = c6 + dir_fore * 0.013
        c8 = c7 + dir_fore * 0.012
        c9 = c8 + dir_fore * 0.002
        c10 = c9 - dir_fore * 0.018

        # Muscular bare forearm (10 sides) -> wrist (10 sides), then welded anatomical hand!
        fa0 = c8 - dir_forearm * 0.003          # Tucked cleanly inside cuff mouth
        fa1 = c8 + dir_forearm * 0.020          # Muscular brachioradialis peak
        fa2 = c8 + dir_forearm * 0.043          # Mid forearm muscular taper
        fa3 = c8 + dir_forearm * 0.064          # Lower forearm taper
        wrist = c8 + dir_forearm * 0.077        # Anatomically flattened wrist near shirt hem

        r_specs = [
            # Sleeve (robust muscular upper arm + rolled dark cuff)
            (c1, dir_arm, 0.042, 0.041, 0.0008, 0.2),
            (c2, dir_arm, 0.040, 0.039, 0.0016, 1.1),
            (c3, dir_arm, 0.038, 0.037, 0.0006, 2.0),
            (c4, dir_arm, 0.036, 0.035, 0.0006, 2.4),
            (c5, dir_fore, 0.033, 0.032, 0.0018, 3.2),
            (c6, dir_fore, 0.039, 0.038, 0.0008, 4.0),
            (c7, dir_fore, 0.040, 0.039, 0.0010, 4.7),
            (c8, dir_fore, 0.039, 0.038, 0.0008, 5.2),
            (c9, dir_fore, 0.032, 0.031, 0.0000, 0.0),
            (c10, dir_fore, 0.0255, 0.0245, 0.0000, 0.0),
            # Bare muscular forearm (10 sides) -> anatomically flattened wrist
            (fa0, dir_forearm, 0.0255, 0.0240, 0.0004, 0.4),
            (fa1, dir_forearm, 0.0288, 0.0272, 0.0014, 1.2),
            (fa2, dir_forearm, 0.0248, 0.0222, 0.0010, 2.1),
            (fa3, dir_forearm, 0.0205, 0.0165, 0.0005, 2.9),
            (wrist, dir_hand, 0.0188, 0.0108, 0.0000, 0.0),
        ]
        arm_vrings = [loop0] + [
            _make_sleeve_ring_verts(bm, c_pt, ax, rfb, rud, famp, fph)
            for (c_pt, ax, rfb, rud, famp, fph) in r_specs
        ]
        arm_band_mats = [
            MAT_ORANGE, MAT_ORANGE, MAT_ORANGE, MAT_REFL, MAT_ORANGE,
            MAT_DARK, MAT_DARK, MAT_DARK, MAT_DARK, MAT_DARK,
            MAT_SKIN, MAT_SKIN, MAT_SKIN, MAT_SKIN, MAT_SKIN,
        ]
        add_lofted_vert_rings(bm, arm_vrings, arm_band_mats, cap_top=False)

        # Clean flush cuff-keeper strap (updated to robust cuff radius)
        out_hint = Vector((side * 0.85, 0.0, 0.55))
        radial_out = (out_hint - dir_fore * out_hint.dot(dir_fore)).normalized()
        tangent_dir = dir_fore.cross(radial_out).normalized()
        strap_center = (c6 + c8) * 0.5 + radial_out * 0.0398
        add_frame_box(bm, strap_center, dir_fore, tangent_dir, radial_out, Vector((0.025, 0.011, 0.0038)), MAT_DARK)

        # High-craft welded anatomical hand (palm + webbing + 4 welded 3-phalanx fingers + opposed thumb + nails)
        _build_welded_anatomical_hand(
            bm,
            wrist_ring_10=arm_vrings[-1],
            wrist_center=wrist,
            dir_hand=dir_hand,
            side=side,
            mat_skin=MAT_SKIN,
            mat_nail=MAT_NAIL,
        )

    # --- LOW-POLY WAIST HARNESS BELT + KEEPER LOOPS + 8-SIDED STEEL D-RING ---
    belt_bot = []
    belt_top = []
    belt_bot_in = []
    belt_top_in = []
    for i in range(16):
        vb = torso_vrings[2][i].co
        vt = torso_vrings[3][i].co
        radial_b = Vector((vb.x, vb.y, 0.0)).normalized()
        radial_t = Vector((vt.x, vt.y, 0.0)).normalized()
        belt_bot_in.append(vb + Vector((0.0, 0.0, 0.001)))
        belt_top_in.append(vt - Vector((0.0, 0.0, 0.001)))
        belt_bot.append(vb + radial_b * 0.0040 + Vector((0.0, 0.0, 0.001)))
        belt_top.append(vt + radial_t * 0.0040 - Vector((0.0, 0.0, 0.001)))
    add_lofted_rings(bm, [belt_bot_in, belt_bot, belt_top, belt_top_in], [MAT_DARK, MAT_DARK, MAT_DARK], closed=True)

    # 5 simple belt keeper loops (sides, back-left, back-right, back-center holding D-ring)
    for idx_loop, width in ((4, 0.009), (6, 0.009), (8, 0.013), (10, 0.009), (12, 0.009)):
        p_b = belt_bot[idx_loop]
        p_t = belt_top[idx_loop]
        mid = (p_b + p_t) * 0.5
        out_n = Vector((mid.x, mid.y, 0.0)).normalized()
        tan = Vector((-out_n.y, out_n.x, 0.0))
        up = Vector((0.0, 0.0, 1.0))
        add_frame_box(bm, mid + out_n * 0.0020, tan, out_n, up, Vector((width, 0.0048, 0.021)), MAT_DARK)

    # 8-sided weathered-steel back D-ring hanging at TetherAttachPoint (Z = 0.420)
    back_y = belt_bot[8].y + 0.0042
    add_lowpoly_d_ring(
        bm,
        top_center=Vector((0.0, back_y, 0.413)),
        radius_x=0.015,
        drop_z=0.026,
        tube_r=0.0028,
        tube_sides=6,
        mat_idx=MAT_METAL,
    )

    # --- CONTINUOUS FRONT PLACKET (clean low-poly, hugging torso) ---
    placket_zs = [0.348, 0.386, 0.404, 0.422, 0.442, 0.464, 0.480, 0.500, 0.519, 0.542]
    hw = 0.0080
    placket_rings = []
    for pz in placket_zs:
        fy = _sample_torso_front_y(torso_vrings, pz)
        out_off = 0.0052 if (0.402 <= pz <= 0.424) else 0.0042
        placket_rings.append([
            Vector((-hw, fy + 0.0025, pz)),
            Vector((hw, fy + 0.0025, pz)),
            Vector((hw, fy - out_off, pz)),
            Vector((-hw, fy - out_off, pz)),
        ])
    add_lofted_rings(bm, placket_rings, [MAT_DARK] * (len(placket_rings) - 1), cap_bottom=True, cap_top=True, bottom_mat=MAT_DARK, top_mat=MAT_DARK)

    # 4 clean simplified flat buttons along placket
    for bz in (0.376, 0.432, 0.484, 0.528):
        by = _sample_torso_front_y(torso_vrings, bz) - 0.0046
        add_disc(bm, Vector((0.0, by, bz)), Vector((0.0, -1.0, 0.0)), 0.0026, 0.0016, 6, MAT_DARK)

    # V-neck dark collar trim ascending to collar lapels
    for side in (-1, 1):
        p0 = Vector((side * 0.004, _sample_torso_front_y(torso_vrings, 0.540) - 0.0032, 0.540))
        p1 = Vector((side * 0.025, _sample_torso_front_y(torso_vrings, 0.564) - 0.0020, 0.565))
        ax_v = (p1 - p0).normalized()
        n_v = Vector((0.0, -1.0, 0.0))
        t_v = ax_v.cross(n_v).normalized()
        n_v = t_v.cross(ax_v).normalized()
        add_frame_box(bm, (p0 + p1) * 0.5, ax_v, t_v, n_v, Vector(((p1 - p0).length + 0.004, 0.0082, 0.0055)), MAT_DARK)

    # --- SURFACE-CONFORMED SLEEK LOW-POLY CHEST POCKETS (matching model sheet!) ---
    pocket_zs = [0.474, 0.480, 0.500, 0.520]
    pocket_row_mats = [MAT_ORANGE, MAT_REFL, MAT_ORANGE]
    for side in (-1, 1):
        xs = [0.021, 0.043, 0.065] if side > 0 else [-0.065, -0.043, -0.021]
        grid_back = []
        grid_front = []
        for pz in pocket_zs:
            row_b, row_f = [], []
            for px in xs:
                pt, norm = _sample_torso_surface_at_xz(torso_vrings, px, pz, front=True)
                row_b.append(pt - norm * 0.0025)
                row_f.append(pt + norm * 0.0038)  # Sleek 3.8 mm relief!
            grid_back.append(row_b)
            grid_front.append(row_f)
        add_conformed_patch(bm, grid_back, grid_front, pocket_row_mats)

        # Sleek thin pentagonal top flap conforming cleanly to chest (no micro-button!)
        flap_xs = [0.019, 0.043, 0.067] if side > 0 else [-0.067, -0.043, -0.019]
        flap_bot_zs = [0.514, 0.507, 0.514]  # Shallow V-point at center column
        flap_top_z = 0.524
        fb_bot, ff_bot, fb_top, ff_top = [], [], [], []
        for idx_c, fx in enumerate(flap_xs):
            pt_b, n_b = _sample_torso_surface_at_xz(torso_vrings, fx, flap_bot_zs[idx_c], front=True)
            pt_t, n_t = _sample_torso_surface_at_xz(torso_vrings, fx, flap_top_z, front=True)
            fb_bot.append(pt_b - n_b * 0.0010)
            ff_bot.append(pt_b + n_b * 0.0052)  # Thin crisp overhang above pocket!
            fb_top.append(pt_t - n_t * 0.0010)
            ff_top.append(pt_t + n_t * 0.0050)
        add_conformed_patch(bm, [fb_bot, fb_top], [ff_bot, ff_top], [MAT_ORANGE])

    # --- PROMINENT FOLDED TURN-DOWN COLLAR (max Z = 0.600 < 0.620 CameraRig) ---
    collar_deg = [-64, -36, -6, 28, 62, 90, 118, 152, 186, 216, 244]
    in_bot, in_top, out_top, out_bot = [], [], [], []
    for deg in collar_deg:
        ang = math.radians(deg)
        ca, sa = math.cos(ang), math.sin(ang)
        back_f = (sa + 1.0) * 0.5
        is_end = deg in (-64, 244)
        is_near = deg in (-36, 216)

        z_ib = 0.556 + back_f * 0.014
        z_t = 0.580 + back_f * 0.020
        z_ob = 0.542 if is_end else (0.556 if is_near else 0.562 + back_f * 0.018)
        flare = 1.28 if is_end else (1.10 if is_near else 1.00)

        in_bot.append(Vector((ca * 0.041, 0.007 + sa * 0.034, z_ib)))
        in_top.append(Vector((ca * 0.045, 0.007 + sa * 0.037, z_t)))
        out_top.append(Vector((ca * 0.056, 0.007 + sa * 0.045, z_t - 0.002)))
        out_bot.append(Vector((ca * 0.064 * flare, 0.007 + sa * 0.052 * flare, z_ob)))

    add_lofted_rings(bm, [in_bot, in_top, out_top, out_bot], [MAT_DARK, MAT_DARK, MAT_DARK], closed=False)
    add_lofted_rings(bm, [out_bot, in_bot], [MAT_DARK], closed=False)
    for end_idx, flip in ((0, True), (-1, False)):
        q = [in_bot[end_idx], in_top[end_idx], out_top[end_idx], out_bot[end_idx]]
        if flip:
            q.reverse()
        f = bm.faces.new([bm.verts.new(p) for p in q])
        f.material_index = MAT_DARK
        f.smooth = False

    return finalize_mesh_object("Outfit_Shirt", bm, materials, col, uv_z_min=0.348, uv_z_max=0.600, refl_mat_idx=MAT_REFL, skin_mat_idx=MAT_SKIN)


# ---------------------------------------------------------------------------
# Outfit part 2: UNIFIED MANIFOLD CARGO PANTS (wider thin pockets + rear pockets)
# ---------------------------------------------------------------------------

def build_pants(materials: list, col: bpy.types.Collection) -> bpy.types.Object:
    MAT_PANTS = 0
    bm = bmesh.new()

    pelvis_specs = [
        (0.420, 0.003, 0.088, 0.051, 0.000),
        (0.388, 0.003, 0.093, 0.054, 0.001),
        (0.356, 0.003, 0.096, 0.056, 0.002),
        (0.326, 0.003, 0.093, 0.054, 0.002),
    ]
    pelvis_vrings = []
    for (z, cy, rx, ry, cp) in pelvis_specs:
        ring = []
        for i in range(16):
            ang = -math.pi * 0.5 + (2.0 * math.pi * i) / 16.0
            ca, sa = math.cos(ang), math.sin(ang)
            y = cy + sa * ry - ((-sa) ** 1.5 * cp if sa < 0.0 else 0.0)
            ring.append(bm.verts.new(Vector((ca * rx, y, z))))
        pelvis_vrings.append(ring)

    add_lofted_vert_rings(bm, pelvis_vrings, [MAT_PANTS] * 3, cap_top=True, top_mat=MAT_PANTS)

    v_split = pelvis_vrings[-1]
    v_crotch = bm.verts.new(Vector((0.0, 0.003, 0.318)))  # Softer natural V-crotch

    left_loop = [v_split[0], v_split[1], v_split[2], v_split[3], v_split[4], v_split[5], v_split[6], v_split[7], v_split[8], v_crotch]
    right_loop = [v_split[0], v_split[15], v_split[14], v_split[13], v_split[12], v_split[11], v_split[10], v_split[9], v_split[8], v_crotch]

    leg_specs = [
        (0.288, 0.047, 0.003, 0.0480, 0.0500, 0.000, 0.0014, 1),
        (0.244, 0.051, 0.003, 0.0448, 0.0468, 0.001, 0.0018, 2),
        (0.208, 0.054, 0.002, 0.0424, 0.0440, 0.005, 0.0026, 3),
        (0.184, 0.055, 0.004, 0.0405, 0.0425, 0.002, 0.0028, 4),
        (0.138, 0.057, 0.006, 0.0385, 0.0402, 0.000, 0.0024, 5),
        (0.088, 0.059, 0.005, 0.0368, 0.0388, 0.001, 0.0020, 6),
        (0.064, 0.060, 0.004, 0.0388, 0.0408, 0.002, 0.0016, 7),
        (0.052, 0.060, 0.004, 0.0372, 0.0394, 0.000, 0.0008, 8),
    ]
    leg_angles_deg = [0, 22.5, 45, 67.5, 90, 112.5, 135, 157.5, 180, 270]

    for side, start_loop in ((+1, left_loop), (-1, right_loop)):
        vrings = [start_loop]
        for (z, ax, cy, rx, ry, kpush, famp, sd) in leg_specs:
            ring = []
            for k, deg in enumerate(leg_angles_deg):
                ang = math.radians(deg)
                ca, sa = math.cos(ang), math.sin(ang)
                fold = famp * math.sin(k * 2.5 + sd * 1.9 + side * 0.7)
                x = side * ax + side * sa * (rx + fold)
                y = cy - ca * (ry + fold * 0.7) - ((ca ** 1.6) * kpush if ca > 0.0 else 0.0)
                ring.append(bm.verts.new(Vector((x, y, z))))
            vrings.append(ring)

        hem_in = [
            bm.verts.new(Vector((
                side * 0.060 + (v.co.x - side * 0.060) * 0.78,
                0.004 + (v.co.y - 0.004) * 0.78,
                v.co.z + 0.014,
            )))
            for v in vrings[-1]
        ]
        vrings.append(hem_in)
        add_lofted_vert_rings(bm, vrings, [MAT_PANTS] * (len(vrings) - 1), cap_top=True, top_mat=MAT_PANTS)

        # Wide front-to-back, thin radially, thigh-hugging cargo pocket (matches VISTA LATERAL/FRONTAL)
        pocket_pos = Vector((side * 0.092, 0.003, 0.252))
        pocket_rot = (0.0, side * math.radians(-4.5), 0.0)
        add_box(bm, pocket_pos, Vector((0.0105, 0.058, 0.072)), MAT_PANTS, rot_euler=pocket_rot, taper_top_y=0.96, taper_bot_y=0.94)
        flap_pos = Vector((side * 0.094, 0.003, 0.282))
        flap_rot = (0.0, side * math.radians(-5.2), 0.0)
        add_box(bm, flap_pos, Vector((0.0125, 0.060, 0.018)), MAT_PANTS, rot_euler=flap_rot, taper_top_x=0.88)

        # Subtle low-profile rear pocket accent matching VISTA TRASEIRA
        add_box(bm, Vector((side * 0.044, 0.050, 0.336)), Vector((0.036, 0.005, 0.034)), MAT_PANTS, rot_euler=(math.radians(-6.0), 0.0, side * math.radians(-12.0)))

    return finalize_mesh_object("Outfit_Pants", bm, materials, col, uv_z_min=0.052, uv_z_max=0.420)


# ---------------------------------------------------------------------------
# Outfit part 3: CLEAN SIMPLIFIED LOW-POLY WORK BOOTS (continuous sole, zero bricks)
# ---------------------------------------------------------------------------

def build_boots(materials: list, col: bpy.types.Collection) -> bpy.types.Object:
    """Clean low-poly work boots matching model sheet: longer foot, single continuous lug sole, sleek vamp."""
    MAT_LEATHER = 0
    MAT_SOLE = 1
    bm = bmesh.new()

    for side in (-1, 1):
        base_x = side * 0.060
        yaw = side * math.radians(7.0)
        rot_z = Matrix.Rotation(yaw, 4, "Z")
        pivot = Vector((base_x, 0.0, 0.0))

        def xform(p: Vector) -> Vector:
            return pivot + (rot_z @ p)

        def boot_ring(z: float, ws: float, front_y: float, back_y: float, toe_round: float = 0.88, arch_lift: float = 0.0, toe_spring: float = 0.0) -> list:
            angles = [math.radians(a) for a in (0, 34, 68, 112, 146, 180, 214, 248, 292, 326)]
            half_ball = 0.0315 * ws
            half_heel = 0.0250 * ws
            pts = []
            for ang in angles:
                ca, sa = math.cos(ang), math.sin(ang)
                if sa <= 0.0:
                    y = sa * (-front_y)
                    rx = half_ball * (toe_round + (1.0 - toe_round) * (1.0 - abs(sa)))
                    x = ca * rx
                else:
                    y = sa * back_y
                    rx = half_heel * (0.88 + 0.12 * (1.0 - sa))
                    x = ca * rx

                dz = 0.0
                if -0.012 <= y <= 0.008:
                    dz = arch_lift
                elif y < -0.074:
                    dz = toe_spring * min(1.0, (-0.074 - y) / 0.012)
                pts.append(xform(Vector((x, y, z + dz))))
            return pts

        # Single continuous faceted low-poly rubber sole (flat heel + arch recess + flat forefoot + toe spring)
        sole_rings = [
            boot_ring(0.000, 1.04, -0.086, 0.038, toe_round=0.90, arch_lift=0.0055, toe_spring=0.0032),
            boot_ring(0.008, 1.06, -0.087, 0.039, toe_round=0.90, arch_lift=0.0018, toe_spring=0.0018),
            boot_ring(0.015, 1.03, -0.084, 0.037, toe_round=0.89, arch_lift=0.0000, toe_spring=0.0005),
        ]
        add_lofted_rings(
            bm, sole_rings, [MAT_SOLE, MAT_SOLE],
            cap_bottom=True, cap_top=True, bottom_mat=MAT_SOLE, top_mat=MAT_SOLE,
        )

        # Clean sculpted leather upper: rounded-faceted toe box + natural vamp slope + heel counter
        upper_rings = [
            boot_ring(0.014, 0.96, -0.082, 0.036, toe_round=0.88, toe_spring=0.0005),
            boot_ring(0.029, 0.95, -0.077, 0.036, toe_round=0.84),
            boot_ring(0.044, 0.87, -0.056, 0.033, toe_round=0.78),
            boot_ring(0.058, 0.79, -0.028, 0.030, toe_round=0.85),
        ]
        add_lofted_rings(
            bm, upper_rings, [MAT_LEATHER, MAT_LEATHER, MAT_LEATHER],
            cap_bottom=False, cap_top=True, top_mat=MAT_LEATHER,
        )

        # 10-sided ankle/boot shaft tucked cleanly inside pant hem
        shaft_rings = [
            [xform(Vector((math.cos(math.pi / 10.0 + 2 * math.pi * k / 10.0) * rx, 0.004 + math.sin(math.pi / 10.0 + 2 * math.pi * k / 10.0) * ry, z))) for k in range(10)]
            for (z, rx, ry) in ((0.046, 0.0245, 0.0278), (0.072, 0.0238, 0.0270), (0.098, 0.0232, 0.0262))
        ]
        add_lofted_rings(bm, shaft_rings, [MAT_LEATHER, MAT_LEATHER], cap_bottom=False, cap_top=True, top_mat=MAT_LEATHER)

        # Single simplified low-poly dark instep eyestay/tongue ridge (clean silhouette, zero micro-bars)
        add_box(bm, xform(Vector((0.0, -0.028, 0.053))), Vector((0.017, 0.032, 0.0065)), MAT_SOLE, rot_euler=(math.radians(32.0), 0.0, yaw), taper_top_x=0.85)

    return finalize_mesh_object("Outfit_Boots", bm, materials, col, uv_z_min=0.000, uv_z_max=0.098)


# ---------------------------------------------------------------------------
# Anchors
# ---------------------------------------------------------------------------

def create_anchor_empty(
    name: str,
    location: tuple,
    display_type: str,
    display_size: float,
    col: bpy.types.Collection,
    hidden_default: bool = False,
) -> bpy.types.Object:
    empty = bpy.data.objects.new(name, None)
    empty.empty_display_type = display_type
    empty.empty_display_size = display_size
    empty.location = location
    empty.rotation_euler = (0.0, 0.0, 0.0)
    empty.scale = (1.0, 1.0, 1.0)
    empty.hide_viewport = hidden_default
    empty.hide_render = hidden_default
    link_object(empty, col)
    return empty


def count_connected_components(obj: bpy.types.Object) -> int:
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.faces.ensure_lookup_table()
    visited = set()
    comps = 0
    for f in bm.faces:
        if f.index in visited:
            continue
        comps += 1
        stack = [f]
        visited.add(f.index)
        while stack:
            cur = stack.pop()
            for e in cur.edges:
                for lf in e.link_faces:
                    if lf.index not in visited:
                        visited.add(lf.index)
                        stack.append(lf)
    bm.free()
    return comps


# ---------------------------------------------------------------------------
# Main builder entry point
# ---------------------------------------------------------------------------

def build_character_outfit_base() -> dict:
    clear_scene_safe()

    root_col = ensure_collection("Character_Outfit_Base", bpy.context.scene.collection)
    meshes_col = ensure_collection("Outfit_Meshes", root_col)
    anchors_col = ensure_collection("Outfit_Anchors", root_col)

    img_orange = make_directional_weathered_image(
        "tex_outfit_shirt_orange", 512,
        base_hex="#A3491E", dark_hex="#682B10", scuff_hex="#BA774D",
        seed=4721, mode="shirt_orange",
    )
    img_dark = make_directional_weathered_image(
        "tex_outfit_shirt_dark", 512,
        base_hex="#30373F", dark_hex="#1E242A", scuff_hex="#525A62",
        seed=4722, mode="shirt_dark",
    )
    img_refl = make_directional_weathered_image(
        "tex_outfit_reflective", 256,
        base_hex="#A8B0B4", dark_hex="#848D92", scuff_hex="#C1C8CC",
        seed=4723, mode="reflective",
    )
    img_pants = make_directional_weathered_image(
        "tex_outfit_pants_cargo", 512,
        base_hex="#353935", dark_hex="#222623", scuff_hex="#5C5646",
        seed=4724, mode="pants_cargo",
    )
    img_boots = make_directional_weathered_image(
        "tex_outfit_boots", 256,
        base_hex="#544D42", dark_hex="#38332B", scuff_hex="#70685A",
        seed=4725, mode="boots",
    )
    img_skin = make_directional_weathered_image(
        "tex_outfit_skin", 512,
        base_hex="#B88464", dark_hex="#85563B", scuff_hex="#D1A180",
        seed=4726, mode="skin",
    )

    mat_shirt_orange = make_textured_material(
        "Mat_Outfit_Shirt_Orange", img_orange, roughness=0.84, metallic=0.0, specular_ior_level=0.22
    )
    mat_shirt_dark = make_textured_material(
        "Mat_Outfit_Shirt_Dark", img_dark, roughness=0.85, metallic=0.0, specular_ior_level=0.20
    )
    mat_reflective = make_textured_material(
        "Mat_Outfit_Reflective", img_refl, roughness=0.34, metallic=0.25, specular_ior_level=0.50,
        emission_color=(0.66, 0.70, 0.73, 1.0), emission_strength=0.05
    )
    mat_neck_tag = make_solid_material(
        "Mat_Outfit_Neck_Tag", "#8F7558", roughness=0.90, metallic=0.0, specular_ior_level=0.14
    )
    mat_metal = make_solid_material(
        "Mat_Outfit_Metal", "#6B7278", roughness=0.45, metallic=0.72, specular_ior_level=0.55
    )
    mat_skin = make_textured_material(
        "Mat_Outfit_Skin", img_skin, roughness=0.74, metallic=0.0, specular_ior_level=0.24
    )
    mat_nail = make_solid_material(
        "Mat_Outfit_Nail", "#C8A086", roughness=0.58, metallic=0.0, specular_ior_level=0.36
    )
    mat_pants_cargo = make_textured_material(
        "Mat_Outfit_Pants_Cargo", img_pants, roughness=0.87, metallic=0.0, specular_ior_level=0.18
    )
    mat_boots = make_textured_material(
        "Mat_Outfit_Boots", img_boots, roughness=0.80, metallic=0.0, specular_ior_level=0.20
    )
    mat_boots_sole = make_solid_material(
        "Mat_Outfit_Boots_Sole", "#22211F", roughness=0.90, metallic=0.0, specular_ior_level=0.16
    )

    obj_shirt = build_shirt([mat_shirt_orange, mat_shirt_dark, mat_reflective, mat_neck_tag, mat_metal, mat_skin, mat_nail], meshes_col)
    obj_pants = build_pants([mat_pants_cargo], meshes_col)
    obj_boots = build_boots([mat_boots, mat_boots_sole], meshes_col)

    tether_y = max(
        (v.co.y for v in obj_shirt.data.vertices if 0.395 <= v.co.z <= 0.425 and abs(v.co.x) <= 0.025),
        default=0.068,
    )
    dive_y = max(
        (v.co.y for v in obj_shirt.data.vertices if 0.480 <= v.co.z <= 0.515),
        default=0.065,
    )

    tether_pt = create_anchor_empty(
        "TetherAttachPoint",
        (0.0, round(tether_y, 4), 0.420),
        "PLAIN_AXES",
        0.06,
        anchors_col,
        hidden_default=False,
    )
    dive_mount = create_anchor_empty(
        "DiveGearMount",
        (0.0, round(dive_y + 0.008, 4), 0.495),
        "ARROWS",
        0.07,
        anchors_col,
        hidden_default=True,
    )

    bpy.context.view_layer.update()

    stats = {}
    for obj in (obj_shirt, obj_pants, obj_boots):
        zs = [v.co.z for v in obj.data.vertices]
        xs = [v.co.x for v in obj.data.vertices]
        ys = [v.co.y for v in obj.data.vertices]
        tris = sum(max(0, len(p.vertices) - 2) for p in obj.data.polygons)
        stats[obj.name] = {
            "verts": len(obj.data.vertices),
            "polys": len(obj.data.polygons),
            "tris": tris,
            "components": count_connected_components(obj),
            "min": [round(min(xs), 4), round(min(ys), 4), round(min(zs), 4)],
            "max": [round(max(xs), 4), round(max(ys), 4), round(max(zs), 4)],
        }

    stats["anchors"] = {
        tether_pt.name: {"loc": [round(c, 4) for c in tether_pt.location], "hide_viewport": tether_pt.hide_viewport},
        dive_mount.name: {"loc": [round(c, 4) for c in dive_mount.location], "hide_viewport": dive_mount.hide_viewport},
    }
    stats["total_tris"] = sum(stats[n]["tris"] for n in ("Outfit_Shirt", "Outfit_Pants", "Outfit_Boots"))
    return stats


if __name__ == "__main__":
    result = build_character_outfit_base()
    print("Built character_outfit_base:", result)
