"""Pad a model's base-colour texture so no UV seam can sample the background.

Meshy bakes each UV island onto black. Mipmaps (and plain bilinear filtering)
average across the island edge, so the black bleeds back onto the model as a
thin dark line along every seam -- worst at the small mips a hunter uses on the
climb, where the frog's back read as stitched (Nick, 2026-12-10: "i can see
lines in the frog").

Which pixels are background is decided by the mesh's own UVs, not by colour:
the frog's pupils are as black as the gaps. Every pixel outside the islands
then takes the average of its already-filled neighbours, ring by ring, until
the whole sheet is filled.

    blender --background --python tools/blender/ai/texture_pad.py -- MODEL.glb IMAGE_NAME OUT.png [ERODE]
"""
import sys

import bpy
import numpy as np

argv = sys.argv[sys.argv.index("--") + 1:]
src, image_name, out_png = argv[0], argv[1], argv[2]

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)

img = bpy.data.images[image_name]
w, h = img.size
px = np.empty(w * h * 4, dtype=np.float32)
img.pixels.foreach_get(px)
px = px.reshape(h, w, 4)

# --- which texels the mesh actually uses ------------------------------------
mask = np.zeros((h, w), dtype=bool)
tris = 0
for ob in bpy.data.objects:
    if ob.type != "MESH":
        continue
    me = ob.data
    uv = me.uv_layers.active.data
    me.calc_loop_triangles()
    for t in me.loop_triangles:
        p = np.array([uv[i].uv for i in t.loops], dtype=np.float64)
        p[:, 0] *= w
        p[:, 1] *= h
        # one texel of slack: bilinear reads a texel past the edge
        x0 = max(int(np.floor(p[:, 0].min())) - 1, 0)
        x1 = min(int(np.ceil(p[:, 0].max())) + 1, w - 1)
        y0 = max(int(np.floor(p[:, 1].min())) - 1, 0)
        y1 = min(int(np.ceil(p[:, 1].max())) + 1, h - 1)
        if x1 < x0 or y1 < y0:
            continue
        xs, ys = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
        a, b, c = p
        d = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
        if abs(d) < 1e-12:
            continue
        l1 = ((b[1] - c[1]) * (xs - c[0]) + (c[0] - b[0]) * (ys - c[1])) / d
        l2 = ((c[1] - a[1]) * (xs - c[0]) + (a[0] - c[0]) * (ys - c[1])) / d
        l3 = 1.0 - l1 - l2
        # a texel counts when its centre is within ~1 texel of the triangle
        eps = 1.5 / max(abs(d) ** 0.5, 1.0)
        inside = (l1 >= -eps) & (l2 >= -eps) & (l3 >= -eps)
        mask[y0:y1 + 1, x0:x1 + 1] |= inside
        tris += 1
print("PAD triangles %d, used texels %.1f%%" % (tris, 100.0 * mask.mean()))

rgb = px[:, :, :3].copy()


def grow_into(rgb, filled, allowed, max_rings):
    """Fill `allowed` & ~filled texels from filled neighbours, ring by ring."""
    rings = 0
    while rings < max_rings:
        acc = np.zeros_like(rgb)
        cnt = np.zeros(filled.shape, dtype=np.float32)
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                if dx == 0 and dy == 0:
                    continue
                f = np.roll(np.roll(filled, dy, 0), dx, 1)
                acc += np.roll(np.roll(rgb, dy, 0), dx, 1) * f[:, :, None]
                cnt += f
        grow = allowed & (~filled) & (cnt > 0)
        if not grow.any():
            break
        rgb[grow] = acc[grow] / cnt[grow][:, None]
        filled |= grow
        rings += 1
    return rings


# --- repaint each island's rim from just inside it --------------------------
# Meshy's bake leaves a stray-coloured rim a couple of texels wide on every
# island; where two islands meet on the body, the two rims draw as a line even
# at full resolution (the frog's back, after the mip fix). Shave ERODE texels
# off each island and regrow them from its interior. An island too thin to
# have an interior keeps its own texels.
ERODE = int(argv[3]) if len(argv) > 3 else 0
if ERODE > 0:
    core = mask.copy()
    for _ in range(ERODE):
        k = core.copy()
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            k &= np.roll(np.roll(core, dy, 0), dx, 1)
        core = k
    rim = mask & ~core
    filled = core.copy()
    grow_into(rgb, filled, rim, ERODE + 1)
    print("PAD rim %d texels, repainted %d" % (rim.sum(), (rim & filled).sum()))

# --- grow the islands outward until nothing is left unfilled ----------------
filled = mask.copy()
rings = 0
while not filled.all():
    acc = np.zeros_like(rgb)
    cnt = np.zeros((h, w), dtype=np.float32)
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            if dx == 0 and dy == 0:
                continue
            f = np.roll(np.roll(filled, dy, 0), dx, 1)
            c = np.roll(np.roll(rgb, dy, 0), dx, 1)
            acc += c * f[:, :, None]
            cnt += f
    grow = (~filled) & (cnt > 0)
    if not grow.any():
        break
    rgb[grow] = acc[grow] / cnt[grow][:, None]
    filled |= grow
    rings += 1
print("PAD grew %d rings" % rings)

px[:, :, :3] = rgb
px[:, :, 3] = 1.0
out = bpy.data.images.new("padded", w, h, alpha=False)
out.colorspace_settings.name = img.colorspace_settings.name
out.pixels.foreach_set(px.ravel())
out.filepath_raw = out_png
out.file_format = "PNG"
out.save()
print("PAD saved", out_png)
