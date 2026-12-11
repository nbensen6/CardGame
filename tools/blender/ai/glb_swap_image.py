"""Swap one embedded image in a .glb for a PNG file, wherever it sits.

glb_image_patch.py only handles an image whose bufferView is last; this one
rebuilds the binary chunk and shifts every later bufferView, keeping 4-byte
alignment. Plain Python, no bpy.

    python tools/blender/ai/glb_swap_image.py MODEL.glb IMAGE_NAME NEW.png
"""
import json
import struct
import sys

from glb_image_patch import load_glb


def swap(path, image_name, png_path):
    j, bin_data = load_glb(path)
    img = next(i for i in j["images"] if i.get("name") == image_name)
    bv_idx = img["bufferView"]
    bv = j["bufferViews"][bv_idx]
    new = open(png_path, "rb").read()
    start, old_len = bv["byteOffset"], bv["byteLength"]
    pad_new = (len(new) + 3) // 4 * 4
    pad_old = (old_len + 3) // 4 * 4
    shift = pad_new - pad_old
    tail_at = start + pad_old
    out = bytes(bin_data[:start]) + new + b"\x00" * (pad_new - len(new)) \
        + bytes(bin_data[tail_at:])
    for i, other in enumerate(j["bufferViews"]):
        if i != bv_idx and other.get("byteOffset", 0) >= tail_at:
            other["byteOffset"] += shift
    bv["byteLength"] = len(new)
    j["buffers"][0]["byteLength"] = len(out)
    js = json.dumps(j, separators=(",", ":")).encode("utf-8")
    js += b" " * (-len(js) % 4)
    out += b"\x00" * (-len(out) % 4)
    with open(path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(out)))
        f.write(struct.pack("<II", len(js), 0x4E4F534A))
        f.write(js)
        f.write(struct.pack("<II", len(out), 0x004E4942))
        f.write(out)


if __name__ == "__main__":
    swap(sys.argv[1], sys.argv[2], sys.argv[3])
