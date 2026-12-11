"""뽑기 슬롯 그림 한 장 (Nick 12-09 "뽑기 화면 슬롯형태로 ... 외곽선 하얀 까만 실루엣만 보이다가 얻게 되면 화려한 효과").

1024x1024, 칸 128x128 이 8x8 (12-11 희귀도 7단계부터 모양 8개: 그 전에는 170 칸 6x6 에 모양 5개).
  칸 0~47: 부품 실루엣. 칸 번호 = 종류 차례(엔진 0 · 방열판 1 · 연료탱크 2 · 솔라 세일 3 · 항법컴퓨터 4 · 코어 5) × 8 + (모양 - 1).
           까만 몸통 + 하얀 외곽선 (ImageColor3 를 곱하면 외곽선만 그 색이 되고 몸통은 까만 그대로).
           모양은 parts_<종류>.png 의 금속 층(물체 전체 모양) 알파에서 따옴.
  아래 두 줄(y 768~1023)은 빛 조각 (크게 늘여 쓰는 것은 256 칸으로): 자리·크기는 SPRITES (게임의 Catalog.SlotSprites 와 같아야 함)
    Glow  (0, 768) 256: 부드러운 빛 (가운데 하얗고 가장자리로 사라짐)   Rays (256, 768) 256: 빛살 16줄 (가운데에서 퍼짐)
    Burst (512, 768) 256: 뾰족한 폭발 별 (신화·전설 뒤)                 Star (768, 768) 128: 네 갈래 반짝이 별
    Streak (896, 768) 128: 꼬리 긴 불똥 (오른쪽이 머리)                  나머지 (768~1023, 896~1023) 는 비어 있음
모두 흰색 + 알파라서 게임에서 ImageColor3 로 레어도 색을 입힘. 칸 가장자리는 모두 투명 (이웃 칸이 번지지 않게).

쓰는 법: python3 make_slot_art.py <parts_*.png 폴더> <출력 png>
"""
import math
import os
import sys

import numpy as np
from PIL import Image

TYPES = ["engine", "heat", "fuel", "sail", "nav", "core"]
SHAPES = 8
SRC_TILE = 204
SRC_GRID = 5
TILE = 128
GRID = 8
SIZE = 1024
WORK = TILE * 2  # 두 배로 그린 뒤 줄임 (가장자리를 매끄럽게)
FIT = 204  # WORK 칸 안에서 물체의 긴 변
OUTLINE = 10  # WORK 칸에서 외곽선 두께 (줄이면 약 5px)
# 빛 조각: 이름 → (x, y, 한 변). 게임의 Catalog.SlotSprites 와 같아야 함
SPRITES = {"Glow": (0, 768, 256), "Rays": (256, 768, 256), "Burst": (512, 768, 256), "Star": (768, 768, 128), "Streak": (896, 768, 128)}


def disk_dilate(alpha, radius):
    """부드러운 원판으로 알파를 넓힘 (외곽선 두께 radius, 가장자리는 반 픽셀 부드럽게)"""
    out = alpha.copy()
    r = int(math.ceil(radius + 1))
    h, w = alpha.shape
    padded = np.pad(alpha, r)
    for dy in range(-r, r + 1):
        for dx in range(-r, r + 1):
            d = math.hypot(dx, dy)
            wgt = min(1.0, max(0.0, radius + 0.5 - d))
            if wgt <= 0:
                continue
            shifted = padded[r + dy:r + dy + h, r + dx:r + dx + w]
            np.maximum(out, shifted * wgt, out=out)
    return out


def metal_alpha(folder, kind, shape):
    sheet = Image.open(os.path.join(folder, f"parts_{kind}.png")).convert("RGBA")
    n = (shape - 1) * 3  # 금속 층 = 물체 전체
    x, y = (n % SRC_GRID) * SRC_TILE, (n // SRC_GRID) * SRC_TILE
    tile = np.asarray(sheet.crop((x, y, x + SRC_TILE, y + SRC_TILE))).astype(np.float64)
    return tile[..., 3] / 255.0


def grow4(mask, allowed):
    """mask 를 allowed 안에서 상하좌우로 더 퍼지지 않을 때까지 넓힘 (이어진 영역 채우기)"""
    while True:
        nxt = mask.copy()
        nxt[1:, :] |= mask[:-1, :]
        nxt[:-1, :] |= mask[1:, :]
        nxt[:, 1:] |= mask[:, :-1]
        nxt[:, :-1] |= mask[:, 1:]
        nxt &= allowed
        if (nxt == mask).all():
            return mask
        mask = nxt


def fill_small_holes(solid, max_area):
    """물체 안쪽 구멍 중 작은 것(티끌·반투명 얼룩)은 메움. 큰 구멍(바퀴살 사이 등)은 둠 → 안쪽 흰 선으로 보임"""
    outside = np.zeros_like(solid)
    outside[0, :] = outside[-1, :] = outside[:, 0] = outside[:, -1] = True
    outside &= ~solid
    outside = grow4(outside, ~solid)
    holes = ~solid & ~outside
    filled = solid.copy()
    while holes.any():
        ys, xs = np.nonzero(holes)
        seed = np.zeros_like(holes)
        seed[ys[0], xs[0]] = True
        part = grow4(seed, holes)
        if part.sum() <= max_area:
            filled |= part
        holes &= ~part
    return filled


def silhouette(alpha):
    """금속 알파 → WORK 칸에 긴 변 FIT 로 가운데 맞춤 → 까만 몸통 + 하얀 외곽선 → TILE 칸 RGBA"""
    ys, xs = np.nonzero(alpha > 0.08)
    x0, x1, y0, y1 = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1
    crop = Image.fromarray((alpha[y0:y1, x0:x1] * 255).round().astype(np.uint8), "L")
    side = max(x1 - x0, y1 - y0)
    scale = FIT / side
    nw, nh = max(1, round((x1 - x0) * scale)), max(1, round((y1 - y0) * scale))
    crop = crop.resize((nw, nh), Image.LANCZOS)
    canvas = Image.new("L", (WORK, WORK), 0)
    canvas.paste(crop, ((WORK - nw) // 2, (WORK - nh) // 2))
    body = np.asarray(canvas).astype(np.float64) / 255.0
    body = np.clip((body - 0.15) / 0.7, 0, 1)  # 반투명 가장자리를 단단하게
    solid = fill_small_holes(body > 0.5, max_area=int(0.0025 * WORK * WORK))
    body = np.where(solid, 1.0, np.where(body > 0.5, 0.0, body))  # 안쪽 얼룩은 까맣게, 바깥 가장자리만 부드럽게
    ring = disk_dilate(body, OUTLINE)
    a = np.maximum(ring, body)
    # 흰 외곽선 위에 까만 몸통: 색 = 흰색 × (외곽선만 보이는 정도)
    white = np.where(a > 0, ring * (1 - body) / np.maximum(a, 1e-6), 0)
    rgb = np.clip(white, 0, 1)
    return to_tile(rgb, rgb, rgb, a)


def to_tile(r, g, b, a, size=TILE):
    """그린 크기(size × 2) RGB+알파 → size 크기 (미리 곱한 알파로 줄여서 가장자리에 검은 테가 안 생기게)"""
    pre = np.dstack([r * a, g * a, b * a, a]) * 255
    im = Image.fromarray(pre.round().clip(0, 255).astype(np.uint8), "RGBa")
    im = im.resize((size, size), Image.LANCZOS).convert("RGBA")
    arr = np.asarray(im).copy()
    arr[0, :, 3] = arr[-1, :, 3] = arr[:, 0, 3] = arr[:, -1, 3] = 0  # 가장자리 1px 은 늘 투명
    return Image.fromarray(arr, "RGBA")


SPRITE_SIZE = TILE  # 지금 그리는 빛 조각의 한 변 (build 가 조각마다 바꿈)


def polar():
    work = SPRITE_SIZE * 2
    c = (work - 1) / 2
    yy, xx = np.mgrid[0:work, 0:work].astype(np.float64)
    dx, dy = (xx - c) / c, (yy - c) / c
    return np.hypot(dx, dy), np.arctan2(dy, dx), dx, dy


def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def white(alpha):
    one = np.ones_like(alpha)
    return to_tile(one, one, one, np.clip(alpha, 0, 1), SPRITE_SIZE)


def glow():
    r, _, _, _ = polar()
    return white(np.exp(-(r / 0.45) ** 2 * 1.6) * (1 - smoothstep(0.8, 0.98, r)))


def star():
    r, _, dx, dy = polar()
    ax, ay = np.abs(dx), np.abs(dy)
    # 가로·세로로 긴 마름모 두 개 + 가운데 빛
    arm = np.maximum(np.clip(1 - (ax / 0.95 + ay / 0.11), 0, 1), np.clip(1 - (ay / 0.95 + ax / 0.11), 0, 1)) ** 0.8
    core = np.exp(-(r / 0.2) ** 2 * 2.0)
    halo = 0.35 * np.exp(-(r / 0.42) ** 2 * 2.0)
    return white(np.maximum(np.maximum(arm, core), halo) * (1 - smoothstep(0.92, 0.99, r)))


def rays():
    r, th, _, _ = polar()
    n = 16
    wedge = 0.5 + 0.5 * np.cos(th * n)
    wedge = smoothstep(0.35, 0.9, wedge)
    fall = (1 - smoothstep(0.15, 0.97, r)) * smoothstep(0.02, 0.14, r)
    return white(wedge * fall * 0.95)


def streak():
    _, _, dx, dy = polar()
    # 오른쪽(머리)이 굵고 밝고 왼쪽으로 가늘어지는 꼬리
    t = np.clip((dx + 0.92) / 1.7, 0, 1)  # 0 = 꼬리 끝, 1 = 머리
    width = 0.02 + 0.13 * t ** 1.5
    body = np.exp(-(dy / width) ** 2 * 2.2) * smoothstep(0.0, 0.25, t) * (1 - smoothstep(0.93, 1.0, (dx + 0.92) / 1.7))
    head = np.exp(-(((dx - 0.62) / 0.16) ** 2 + (dy / 0.16) ** 2) * 2.0)
    return white(np.maximum(body, head))


def burst():
    r, th, _, _ = polar()
    n = 12
    # 뾰족한 별: 반지름이 갈래마다 0.55~0.96 사이를 오감
    edge = 0.58 + 0.38 * np.abs(np.cos(th * n / 2)) ** 6
    inside = 1 - smoothstep(edge - 0.03, edge + 0.01, r)
    shade = 0.55 + 0.45 * (1 - r)
    return white(inside * shade)


def build(folder):
    sheet = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))

    def put(index, tile):
        sheet.paste(tile, ((index % GRID) * TILE, (index // GRID) * TILE))

    for t, kind in enumerate(TYPES):
        for shape in range(1, SHAPES + 1):
            put(t * SHAPES + (shape - 1), silhouette(metal_alpha(folder, kind, shape)))
    global SPRITE_SIZE
    for name, make in (("Glow", glow), ("Star", star), ("Rays", rays), ("Streak", streak), ("Burst", burst)):
        x, y, side = SPRITES[name]
        SPRITE_SIZE = side
        sheet.paste(make(), (x, y))
    return sheet


if __name__ == "__main__":
    src, out = sys.argv[1], sys.argv[2]
    art = build(src)
    art.save(out, optimize=True)
    print(out, os.path.getsize(out), "bytes")
