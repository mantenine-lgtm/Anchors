"""희귀도 후광 빛 그림 (Nick 12-09 "주변 글로우 효과는 아이템 형태대로"): 부품 그림(parts_<종류>.png)의 금속 층 알파
(= 모양 전체)를 조금 넓히고 흐리게 해서, 모양을 따라 퍼지는 빛 한 장으로 모음. 흰색 + 알파라서 게임에서 ImageColor3 로
희귀도 색을 칠함 (src/client/HaloFx.luau).

칸: 한 칸 TILE 픽셀. 가로 = 모양 1~8 (12-11 희귀도 7단계부터. 그 전에는 1~5), 세로 = 종류 (Config.Parts.Types 차례: engine, heat, fuel, sail, nav, core).
빛 칸 하나는 부품 그림 한 칸(204)의 CANVAS 배 넓이를 덮음: 모양을 칸 가운데에 1/CANVAS 크기로 줄여 넣고 넓히고 흐림.
게임은 빛 칸을 아이콘의 CANVAS 배 크기로, 아이콘과 같은 가운데에 그림 (Config.Halo.GlowCanvas = CANVAS, GlowTile = TILE).

쓰는 법: python3 make_glow.py <부품 그림 폴더(parts_<종류>.png)> <출력 png>
"""
import os
import sys
import numpy as np
from PIL import Image, ImageFilter

TYPES = ["engine", "heat", "fuel", "sail", "nav", "core"]
SHAPES = 8
ICON_TILE = 204   # 부품 그림 한 칸 (make_icons.py TILE)
ICON_GRID = 5
TILE = 128        # 빛 칸 (흐린 빛이라 작아도 됨: 폰 사양)
CANVAS = 1.6      # 빛 칸이 덮는 넓이 = 아이콘 칸 × CANVAS
DILATE = 2        # 모양을 이만큼(빛 칸 픽셀) 넓힌 뒤 흐림: 가장자리 바로 바깥이 가장 밝게
SIGMA = 5.0       # 흐림 (빛 칸 픽셀). 빛이 모양 바깥으로 퍼지는 길이
GAIN = 1.3        # 모양 안쪽을 꽉 차게 (1 을 넘으면 잘림)


def silhouette(atlas, shape):
    """그 모양의 금속 층 알파 (금속 층 = 모양 전체)"""
    n = (shape - 1) * 3
    x, y = (n % ICON_GRID) * ICON_TILE, (n // ICON_GRID) * ICON_TILE
    return atlas.crop((x, y, x + ICON_TILE, y + ICON_TILE)).split()[3]


def glow_tile(alpha):
    inner = int(round(TILE / CANVAS))
    small = alpha.resize((inner, inner), Image.LANCZOS)
    canvas = Image.new("L", (TILE, TILE), 0)
    canvas.paste(small, ((TILE - inner) // 2, (TILE - inner) // 2))
    if DILATE > 0:
        canvas = canvas.filter(ImageFilter.MaxFilter(DILATE * 2 + 1))
    canvas = canvas.filter(ImageFilter.GaussianBlur(SIGMA))
    a = np.asarray(canvas).astype(np.float64) / 255.0
    a = np.clip(a * GAIN, 0.0, 1.0)
    # 칸 가장자리는 꼭 투명 (이웃 칸으로 번지지 않게)
    edge = 2
    a[:edge, :] = 0
    a[-edge:, :] = 0
    a[:, :edge] = 0
    a[:, -edge:] = 0
    return a


def build(src):
    sheet = np.zeros((TILE * len(TYPES), TILE * SHAPES), np.float64)
    for row, kind in enumerate(TYPES):
        atlas = Image.open(os.path.join(src, f"parts_{kind}.png")).convert("RGBA")
        for shape in range(1, SHAPES + 1):
            a = glow_tile(silhouette(atlas, shape))
            sheet[row * TILE:(row + 1) * TILE, (shape - 1) * TILE:shape * TILE] = a
    a8 = (sheet * 255).round().astype(np.uint8)
    white = np.full_like(a8, 255)
    return Image.fromarray(np.dstack([white, white, white, a8]), "RGBA")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        print(__doc__)
        sys.exit(2)
    out = build(sys.argv[1])
    out.save(sys.argv[2], optimize=True)
    print(sys.argv[2], out.size, os.path.getsize(sys.argv[2]), "bytes")
