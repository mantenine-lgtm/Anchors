"""우주 하늘 상자 그림 (Nick 12-12 "배경도 우주배경으로 서서히 바뀌어야함", "배경 이미지도 필요하면 만들어줘").
대기권 끝(100 km)을 넘으면 client/AirSky.luau 가 이 그림으로 서서히 바꿈. 하늘 방향마다 계산하는 그림이라 여섯 면이 이음매 없이 이어짐.
면 방향(FACES)은 docs/sky/make_faces.py · client/AirSky.luau COVER_FACES 와 같음.
네온 은하 · 카툰 톤: 짙은 남색 바탕, 기울어진 은하수 띠(보라·하늘색), 자홍·청록 성운 두 덩이, 크고 작은 별 (큰 별은 십자 빛).

    python3 make_space.py <출력 폴더> [--side 512] [--seed 7]
"""
import argparse, math, os
import numpy as np
from PIL import Image

FACES = {
    "Ft": dict(center=(0, 0, -1), right=(1, 0, 0), up=(0, 1, 0)),
    "Bk": dict(center=(0, 0, 1), right=(-1, 0, 0), up=(0, 1, 0)),
    "Lf": dict(center=(1, 0, 0), right=(0, 0, 1), up=(0, 1, 0)),
    "Rt": dict(center=(-1, 0, 0), right=(0, 0, -1), up=(0, 1, 0)),
    "Up": dict(center=(0, 1, 0), right=(0, 0, -1), up=(1, 0, 0)),
    "Dn": dict(center=(0, -1, 0), right=(0, 0, -1), up=(-1, 0, 0)),
}

def unit(v):
    v = np.asarray(v, dtype=np.float64)
    return v / np.linalg.norm(v)

class Noise3:
    """격자 값 잡음 (삼선형 보간), 주기 없이 방향 벡터 × 배율 자리에서 뽑음."""
    def __init__(self, rng, size=64):
        self.size = size
        self.g = rng.random((size, size, size))
    def __call__(self, p):
        s = self.size
        p = p + 1000.0
        i = np.floor(p).astype(np.int64)
        f = p - i
        f = f * f * (3 - 2 * f)
        out = 0
        for dx in (0, 1):
            for dy in (0, 1):
                for dz in (0, 1):
                    w = (f[..., 0] if dx else 1 - f[..., 0]) * (f[..., 1] if dy else 1 - f[..., 1]) * (f[..., 2] if dz else 1 - f[..., 2])
                    out = out + w * self.g[(i[..., 0] + dx) % s, (i[..., 1] + dy) % s, (i[..., 2] + dz) % s]
        return out

def fbm(noise, d, scale, octaves=5, gain=0.5):
    total = 0; amp = 1; norm = 0; sc = scale
    for _ in range(octaves):
        total = total + amp * noise(d * sc)
        norm += amp; amp *= gain; sc *= 2.03
    return total / norm

def face_dirs(face, side, sup=2):
    c, r, u = (np.array(face[k], dtype=np.float64) for k in ("center", "right", "up"))
    n = side * sup
    t = (np.arange(n) + 0.5) / n * 2 - 1
    uu, vv = np.meshgrid(t, -t)  # 0 행 = 위 (v = +1)
    d = c[None, None, :] + uu[..., None] * r[None, None, :] + vv[..., None] * u[None, None, :]
    return d / np.linalg.norm(d, axis=-1, keepdims=True)

def smooth(x):
    t = np.clip(x, 0, 1)
    return t * t * (3 - 2 * t)

def render(d, rng_seed):
    rng = np.random.default_rng(rng_seed)
    nz = Noise3(rng)
    nz2 = Noise3(np.random.default_rng(rng_seed + 1))
    # 바탕: 위쪽이 조금 더 밝은 짙은 남색 → 아래 검푸름
    y = d[..., 1]
    base = np.stack([0.020 + 0.012 * y, 0.022 + 0.010 * y, 0.060 + 0.025 * y], -1)
    base = np.clip(base, 0, 1)
    # 은하수 띠: 기울어진 큰 원 둘레
    axis = unit((0.35, 0.82, -0.45))
    band_d = np.abs(np.tensordot(d, axis, axes=([-1], [0])))
    warp = fbm(nz, d, 2.2, 4) - 0.5
    band = np.exp(-((band_d + 0.10 * warp) / 0.17) ** 2)
    dust = smooth((fbm(nz2, d, 4.0, 5) - 0.42) / 0.30)
    band_col = np.array([0.36, 0.22, 0.62]) * (0.55 + 0.45 * dust[..., None]) + np.array([0.10, 0.30, 0.55]) * (1 - dust[..., None]) * 0.6
    core = np.exp(-((band_d + 0.06 * warp) / 0.06) ** 2) * smooth((fbm(nz, d, 6.0, 4) - 0.35) / 0.4)
    img = base + band[..., None] * band_col * 0.85 + core[..., None] * np.array([0.60, 0.48, 0.85]) * 0.55
    # 어두운 먼지 줄 (띠 가운데를 가르는)
    lane = np.exp(-((band_d - 0.015 + 0.05 * warp) / 0.025) ** 2) * smooth((fbm(nz2, d, 8.0, 3) - 0.3) / 0.4)
    img = img * (1 - 0.45 * lane[..., None])
    # 성운 두 덩이 (자홍·청록), 은하수에서 조금 떨어진 자리
    for center, col, rad, sc in (((0.75, 0.35, 0.55), (0.95, 0.25, 0.70), 0.62, 2.6),
                                  ((-0.55, 0.15, -0.80), (0.15, 0.85, 0.85), 0.55, 3.0),
                                  ((-0.2, 0.9, 0.35), (0.55, 0.35, 1.0), 0.45, 3.4),
                                  ((0.1, -0.35, 0.95), (1.0, 0.55, 0.25), 0.40, 3.2)):
        cdir = unit(center)
        ang = np.arccos(np.clip(np.tensordot(d, cdir, axes=([-1], [0])), -1, 1))
        shape = fbm(nz, d + cdir * 3.0, sc, 5)
        m = smooth(1 - ang / rad) * smooth((shape - 0.38) / 0.35)
        img = img + m[..., None] * np.array(col) * 0.62
        img = img + (m ** 3)[..., None] * np.array([1, 1, 1]) * 0.14
    return np.clip(img, 0, 1)

def add_stars(img_faces, side, sup, seed, count=4200):
    """방향을 고르게 뽑은 별을 면마다 찍음 (작은 별 1~2 화소, 큰 별은 빛무리 + 십자)."""
    rng = np.random.default_rng(seed + 99)
    v = rng.normal(size=(count, 3)); v /= np.linalg.norm(v, axis=1, keepdims=True)
    mag = rng.random(count) ** 11  # 대부분 어둡고 몇 개만 밝음
    tint_pick = rng.random(count)
    n = side * sup
    for name, face in FACES.items():
        c, r, u = (np.array(face[k], dtype=np.float64) for k in ("center", "right", "up"))
        img = img_faces[name]
        dc = v @ c
        ok = dc > 0.2
        for k in np.nonzero(ok)[0]:
            p = v[k] / dc[k]
            uu, vv = p @ r, p @ u
            if abs(uu) > 1.02 or abs(vv) > 1.02:
                continue
            x = (uu + 1) / 2 * n - 0.5
            yv = (1 - vv) / 2 * n - 0.5
            b = 0.22 + 0.78 * mag[k]
            col = np.array([1.0, 1.0, 1.0])
            if tint_pick[k] < 0.18:
                col = np.array([0.70, 0.85, 1.0])
            elif tint_pick[k] < 0.28:
                col = np.array([1.0, 0.85, 0.65])
            elif tint_pick[k] < 0.33:
                col = np.array([1.0, 0.70, 0.95])
            radius = (0.9 + 2.6 * mag[k]) * sup
            reach = int(math.ceil(radius * (4 if mag[k] > 0.6 else 2)))
            x0, x1 = max(0, int(x) - reach), min(n, int(x) + reach + 2)
            y0, y1 = max(0, int(yv) - reach), min(n, int(yv) + reach + 2)
            if x0 >= x1 or y0 >= y1:
                continue
            gx, gy = np.meshgrid(np.arange(x0, x1), np.arange(y0, y1))
            dx, dy = gx - x, gy - yv
            r2 = dx * dx + dy * dy
            spot = np.exp(-r2 / (2 * (radius * 0.55) ** 2))
            glow = np.exp(-np.sqrt(r2) / (radius * 1.6)) * 0.25 * mag[k]
            add = spot + glow
            if mag[k] > 0.6:  # 큰 별: 십자 빛
                cross = (np.exp(-np.abs(dy) / (0.6 * sup)) * np.exp(-np.abs(dx) / (radius * 2.2)) +
                         np.exp(-np.abs(dx) / (0.6 * sup)) * np.exp(-np.abs(dy) / (radius * 2.2))) * 0.55 * mag[k]
                add = add + cross
            img[y0:y1, x0:x1] = np.maximum(img[y0:y1, x0:x1], np.clip(add, 0, 1)[..., None] * col * b + img[y0:y1, x0:x1] * 0)
            img[y0:y1, x0:x1] = np.clip(img[y0:y1, x0:x1] + (add[..., None] * col * b * 0.25), 0, 1)

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("out")
    ap.add_argument("--side", type=int, default=512)
    ap.add_argument("--seed", type=int, default=7)
    a = ap.parse_args()
    os.makedirs(a.out, exist_ok=True)
    sup = 2
    faces = {}
    for name, face in FACES.items():
        faces[name] = render(face_dirs(face, a.side, sup), a.seed)
    add_stars(faces, a.side, sup, a.seed)
    for name, img in faces.items():
        n = a.side
        small = img.reshape(n, sup, n, sup, 3).mean(axis=(1, 3))
        im = Image.fromarray((np.clip(small, 0, 1) ** (1 / 1.0) * 255 + 0.5).astype(np.uint8))
        path = os.path.join(a.out, f"space_{name}.png")
        im.save(path, optimize=True)
        print(path, os.path.getsize(path))

if __name__ == "__main__":
    main()
