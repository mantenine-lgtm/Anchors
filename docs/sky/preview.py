"""하늘 상자 여섯 면(make_faces.py 가 만든 것)을 게임 카메라로 본 그림 (미리보기·시안용).

    python3 preview.py <면 폴더> <하늘 이름 lava_1> <출력.png> [방위=212.4] [위아래=-3] [시야=70] [가로=960] [세로=540]

방위·위아래는 도: 방위 0 = +Z, 90 = +X (make_faces.py 와 같음), 위아래 + 가 위. 시야는 세로 시야(Roblox FieldOfView).
기본값은 바깥 시점 카메라 (Config.World.OutsideCamera: 자리 241, 60, 380 에서 로켓 축 높이 36 을 봄).
라이브러리로 쓸 때: view(faces, yaw, pitch, fov, w, h) -> 이미지 배열 (0~1), load_faces(폴더, 이름).
"""
import math
import os
import sys

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_faces import FACES  # noqa: E402

OUTSIDE = (212.4, -3.05)  # 바깥 시점: 방위, 위아래 (도)


def load_faces(folder, stem):
    faces = {}
    for name in FACES:
        im = Image.open(os.path.join(folder, f"{stem}_{name}.png")).convert("RGB")
        faces[name] = np.asarray(im, dtype=np.float32) / 255.0
    return faces


def camera_dirs(yaw, pitch, fov, w, h):
    y, p = math.radians(yaw), math.radians(pitch)
    fwd = np.array([math.sin(y) * math.cos(p), math.sin(p), math.cos(y) * math.cos(p)])
    right = np.cross(fwd, [0.0, 1.0, 0.0])
    right /= np.linalg.norm(right)
    up = np.cross(right, fwd)
    ty = math.tan(math.radians(fov) / 2)
    tx = ty * w / h
    xs = (2 * (np.arange(w) + 0.5) / w - 1) * tx
    ys = (1 - 2 * (np.arange(h) + 0.5) / h) * ty
    xx, yy = np.meshgrid(xs, ys)
    d = fwd + xx[..., None] * right + yy[..., None] * up
    return d / np.linalg.norm(d, axis=-1, keepdims=True)


def sample_faces(faces, d):
    out = np.zeros(d.shape[:-1] + (3,), dtype=np.float32)
    best = np.full(d.shape[:-1], -1.0)
    pick = np.empty(d.shape[:-1], dtype=object)
    for name, spec in FACES.items():
        c = np.array(spec["center"], dtype=np.float32)
        dot = d @ c
        better = dot > best
        best = np.where(better, dot, best)
        pick = np.where(better, name, pick)
    for name, spec in FACES.items():
        mask = pick == name
        if not mask.any():
            continue
        c, r, u = (np.array(spec[k], dtype=np.float32) for k in ("center", "right", "up"))
        dd = d[mask]
        den = dd @ c
        a = (dd @ r) / den
        b = (dd @ u) / den
        img = faces[name]
        n = img.shape[0]
        col = np.clip((a + 1) / 2 * n - 0.5, 0, n - 1)
        row = np.clip((1 - b) / 2 * n - 0.5, 0, n - 1)
        r0 = np.floor(row).astype(int)
        c0 = np.floor(col).astype(int)
        r1 = np.minimum(r0 + 1, n - 1)
        c1 = np.minimum(c0 + 1, n - 1)
        fr = (row - r0)[:, None]
        fc = (col - c0)[:, None]
        out[mask] = (img[r0, c0] * (1 - fr) * (1 - fc) + img[r0, c1] * (1 - fr) * fc
                     + img[r1, c0] * fr * (1 - fc) + img[r1, c1] * fr * fc)
    return out


def view(faces, yaw=OUTSIDE[0], pitch=OUTSIDE[1], fov=70.0, w=960, h=540):
    return sample_faces(faces, camera_dirs(yaw, pitch, fov, w, h))


def to_image(pix):
    return Image.fromarray(np.clip(pix * 255 + 0.5, 0, 255).astype(np.uint8))


def main():
    folder, stem, out = sys.argv[1:4]
    nums = [float(v) for v in sys.argv[4:]]
    yaw = nums[0] if len(nums) > 0 else OUTSIDE[0]
    pitch = nums[1] if len(nums) > 1 else OUTSIDE[1]
    fov = nums[2] if len(nums) > 2 else 70.0
    w = int(nums[3]) if len(nums) > 3 else 960
    h = int(nums[4]) if len(nums) > 4 else 540
    to_image(view(load_faces(folder, stem), yaw, pitch, fov, w, h)).save(out)


if __name__ == "__main__":
    main()
