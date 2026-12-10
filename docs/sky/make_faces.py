"""대기권 하늘 그림 -> Roblox 하늘 상자(Sky) 여섯 면 (Nick 12-09, client/AirSky.luau · shared/AirSkies.luau).

GPT 앱으로 그린 하늘 그림 한 장(가로 1536 x 세로 1024, 왼쪽·오른쪽 끝이 이어지게 그린 것)을 반 바퀴(180도)로 보고
두 번 이어(--wrap repeat, 기본) 한 바퀴를 만든 뒤 하늘 상자 면으로 자릅니다. 그림 가운데가 바깥 시점 가운데(방위 CENTER_AZ)에
옵니다. 반 바퀴 건너편은 같은 그림이라 Ft 와 Bk, Lf 와 Rt 면 그림이 같아져 올릴 그림이 하늘마다 4장(옆 2 + 천장 + 바닥).
끝이 이어지지 않는 그림이면 --wrap mirror: 나머지 반 바퀴를 좌우로 뒤집어 이음 (거울 축은 방위 MIRROR_AZ 와 그 반대편).
세로는 지평선 줄(그림 높이의 HORIZON 비율)을 높이각 0도(--dip 이면 그만큼 아래)로 하고 가로와 같은 눈금(원근 그림처럼
tan)으로 폅니다. 그림 위·아래를 넘는 곳(천장·바닥)은 그림 위·아래 끝의 빛깔을 방위마다 흐리게 이어 칠하고
꼭대기·밑바닥 평균 빛깔로 모읍니다.

    python3 make_faces.py <그림 폴더> <출력 폴더> [--side 512] [--cap 256] [--wrap repeat|mirror] [--dip 4,6,9,12] [--only lava_1,...]

--dip: 단계 1~4 의 지평선을 이만큼(도) 아래로 내림 (높이 올라갈수록 지평선이 내려가 보이게, 위쪽 그림이 더 보임).
  기본 4,6,9,12 (Nick 12-11 "4도로 하자"): 반지름 3000 행성(client/Planet.luau)의 땅 끝은 발사장에서 높이각 약 -2~-10도
  (광장 위 캐릭터 -2~-3, 시작 화면 카메라 약 -8)라 그 사이 4도로 내려 땅 끝과 그림 바다·산이 맞닿게 함.
  높이각이 일정한 선은 화면에서 가운데가 솟은 곡선(휜 지평선)으로 보임.
  행성 반지름을 바꾸면 이 값도 다시 맞춤.

그림 폴더의 <행성>_<단계>.png 마다 출력 폴더에 <행성>_<단계>_<면>.png (Bk·Dn·Ft·Lf·Rt·Up) 를 씁니다.
그림마다 지평선이 다르면 horizons.json ({"lava_1": 0.58, ...}) 을 그림 폴더에 둡니다.
면 방향(FACES)은 client/AirSky.luau 의 COVER_FACES 와 같아야 합니다 (Studio 에서 하늘 상자와 맞춰 잰 값).
"""
import argparse
import json
import math
import os
import sys

import numpy as np
from PIL import Image

HORIZON = 0.60  # 지평선 줄: 그림 높이의 이 비율 (위에서)
CENTER_AZ = 212.4  # repeat: 그림 가운데가 오는 방위(도) = 바깥 시점이 보는 방위 (Config.World.OutsideCamera)
MIRROR_AZ = 135.0  # mirror: 거울 축 방위(도). 반대편 315 도 거울 축
FEATHER = 0.06  # 그림 위·아래 끝에서 이 비율(그림 높이) 동안 끝 빛깔로 부드럽게 넘어감
SUPER = 2  # 면 한 화소를 이만큼 x 이만큼 나눠 뽑아 평균 (계단 무늬 방지)

# 면: center = 카메라에서 면 가운데 쪽, right·up = 면 그림의 오른쪽·위쪽이 가리키는 방향 (방위 0 = +Z, 90 = +X)
# Studio 에서 잰 값 (12-10): Lf 가 +X, Rt 가 -X 쪽. 천장 그림 위쪽 = +X, 바닥 그림 위쪽 = -X. 어느 면이든 안에서 보면 뒤집히지 않음.
FACES = {
    "Ft": dict(center=(0, 0, -1), right=(1, 0, 0), up=(0, 1, 0)),
    "Bk": dict(center=(0, 0, 1), right=(-1, 0, 0), up=(0, 1, 0)),
    "Lf": dict(center=(1, 0, 0), right=(0, 0, 1), up=(0, 1, 0)),
    "Rt": dict(center=(-1, 0, 0), right=(0, 0, -1), up=(0, 1, 0)),
    "Up": dict(center=(0, 1, 0), right=(0, 0, -1), up=(1, 0, 0)),
    "Dn": dict(center=(0, -1, 0), right=(0, 0, -1), up=(-1, 0, 0)),
}


def smooth(x):
    t = np.clip(x, 0.0, 1.0)
    return t * t * (3 - 2 * t)


def blur_rows(img, sigma):
    """가로로만 흐리게 (방위를 따라 둥글게 이어서)."""
    radius = int(sigma * 3)
    k = np.exp(-0.5 * (np.arange(-radius, radius + 1) / sigma) ** 2)
    k /= k.sum()
    out = np.zeros_like(img)
    for i, w in enumerate(k):
        out += w * np.roll(img, i - radius, axis=1)
    return out


class Panorama:
    def __init__(self, path, horizon, wrap="repeat", dip=0.0):
        self.wrap = wrap
        self.dip = math.radians(dip)
        im = Image.open(path).convert("RGB")
        self.src = np.asarray(im, dtype=np.float32) / 255.0
        self.h, self.w = self.src.shape[:2]
        self.horizon = horizon * self.h
        self.f = self.w / math.pi  # 1 라디안(지평선 눈금)당 화소
        band = max(2, int(self.h * 0.02))
        # 위·아래 끝 빛깔: 끝 몇 줄 평균을 방위를 따라 흐리게
        top = self.src[:band].mean(axis=0, keepdims=True)
        bottom = self.src[-band:].mean(axis=0, keepdims=True)
        self.top = blur_rows(top, self.w * 0.03)[0]
        self.bottom = blur_rows(bottom, self.w * 0.03)[0]
        self.zenith = self.top.mean(axis=0)
        self.nadir = self.bottom.mean(axis=0)
        self.el_top = math.atan(self.horizon / self.f) - self.dip
        self.el_bottom = -math.atan((self.h - self.horizon) / self.f) - self.dip

    def u_of(self, az):
        """방위(도) -> 그림 가로 비율 0~1. 오른쪽으로 돌면(방위가 줄면) 그림 오른쪽이 나옴."""
        if self.wrap == "mirror":
            d = np.mod(az - MIRROR_AZ, 360.0)
            return np.where(d <= 180.0, 1.0 - d / 180.0, (d - 180.0) / 180.0)
        return np.mod((CENTER_AZ - az) / 180.0 + 0.5, 1.0)

    def sample(self, dirs):
        x, y, z = dirs[..., 0], dirs[..., 1], dirs[..., 2]
        az = np.degrees(np.arctan2(x, z))
        el = np.arcsin(np.clip(y, -1, 1))
        u = self.u_of(az)
        if self.wrap == "mirror":
            col = np.clip(u * (self.w - 1), 0, self.w - 1)
        else:
            col = np.mod(u * self.w - 0.5, self.w)
        row = self.horizon - np.tan(np.clip(el + self.dip, -1.55, 1.55)) * self.f
        # 그림 안: 두 줄 사이 섞어 뽑기
        rr = np.clip(row, 0, self.h - 1)
        r0 = np.floor(rr).astype(int)
        c0 = np.floor(col).astype(int)
        r1 = np.minimum(r0 + 1, self.h - 1)
        c1 = np.minimum(c0 + 1, self.w - 1) if self.wrap == "mirror" else (c0 + 1) % self.w
        fr = (rr - r0)[..., None]
        fc = (col - c0)[..., None]
        s = self.src
        pix = (s[r0, c0] * (1 - fr) * (1 - fc) + s[r0, c1] * (1 - fr) * fc
               + s[r1, c0] * fr * (1 - fc) + s[r1, c1] * fr * fc)
        ci = np.round(col).astype(int) % self.w if self.wrap != "mirror" else np.clip(np.round(col).astype(int), 0, self.w - 1)
        top = self.top[ci]
        bottom = self.bottom[ci]
        feather = FEATHER * self.h
        # 위 끝: 그림 -> 끝 빛깔 -> 꼭대기 빛깔
        wt = smooth((feather - row) / feather)[..., None]
        pix = pix * (1 - wt) + top * wt
        above = smooth((el - self.el_top) / (math.pi / 2 - self.el_top))[..., None]
        pix = np.where((row < 0)[..., None], top * (1 - above) + self.zenith * above, pix)
        # 아래 끝
        wb = smooth((row - (self.h - 1 - feather)) / feather)[..., None]
        pix = pix * (1 - wb) + bottom * wb
        below = smooth((self.el_bottom - el) / (math.pi / 2 + self.el_bottom))[..., None]
        pix = np.where((row > self.h - 1)[..., None], bottom * (1 - below) + self.nadir * below, pix)
        return pix


def face_dirs(name, n):
    spec = FACES[name]
    c, r, u = (np.array(spec[k], dtype=np.float32) for k in ("center", "right", "up"))
    a = (2 * (np.arange(n) + 0.5) / n - 1).astype(np.float32)
    b = (1 - 2 * (np.arange(n) + 0.5) / n).astype(np.float32)
    aa, bb = np.meshgrid(a, b)
    d = c + aa[..., None] * r + bb[..., None] * u
    return d / np.linalg.norm(d, axis=-1, keepdims=True)


def render_face(pano, name, size):
    n = size * SUPER
    pix = pano.sample(face_dirs(name, n))
    pix = pix.reshape(size, SUPER, size, SUPER, 3).mean(axis=(1, 3))
    return Image.fromarray(np.clip(pix * 255 + 0.5, 0, 255).astype(np.uint8))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("src")
    ap.add_argument("out")
    ap.add_argument("--side", type=int, default=512)
    ap.add_argument("--cap", type=int, default=256)
    ap.add_argument("--wrap", choices=("repeat", "mirror"), default="repeat")
    ap.add_argument("--dip", default="4,6,9,12", help="단계 1~4 지평선을 내리는 각도(도)")
    ap.add_argument("--only", default="", help="이 그림들만 (쉼표로)")
    args = ap.parse_args()
    dips = [float(v) for v in args.dip.split(",")]
    os.makedirs(args.out, exist_ok=True)
    horizons = {}
    hp = os.path.join(args.src, "horizons.json")
    if os.path.exists(hp):
        horizons = json.load(open(hp))
    names = sorted(f[:-4] for f in os.listdir(args.src) if f.endswith(".png") and "_" in f and f[:-4].split("_")[-1].isdigit())
    if args.only:
        keep = set(args.only.split(","))
        names = [n for n in names if n in keep]
    for stem in names:
        stage = int(stem.split("_")[-1])
        dip = dips[min(stage, len(dips)) - 1]
        pano = Panorama(os.path.join(args.src, stem + ".png"), horizons.get(stem, HORIZON), args.wrap, dip)
        for face in FACES:
            size = args.cap if face in ("Up", "Dn") else args.side
            render_face(pano, face, size).save(os.path.join(args.out, f"{stem}_{face}.png"), optimize=True)
        print(stem, "el", round(math.degrees(pano.el_bottom), 1), "~", round(math.degrees(pano.el_top), 1))


if __name__ == "__main__":
    main()
