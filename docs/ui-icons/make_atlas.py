"""UI 아이콘 16장(GPT) -> 아틀라스 한 장 (1024x1024, 칸 256, 4x4) + 확인용 모음 그림.
  python3 make_atlas.py <원본 폴더> <출력 폴더> [칸=256] [여백=10]
원본 이름 = ui_<이름>.png (NAMES 순서가 칸 번호, src/client/UiIcons.luau 의 Cells 와 같아야 함).
투명 바탕이 아니면(알파가 거의 다 불투명) 가장자리에서 이어진 흰 바탕을 지움. 그림을 꼭 맞게 자른 뒤 칸 가운데,
투명한 곳의 색은 가까운 그림 색으로 채움(축소할 때 테두리에 흰/검은 띠가 안 생기게)."""
import json
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont

NAMES = ["coin", "ticket", "rescue_fuel", "turbo", "planet_radar", "wormhole", "golden_route", "resonance",
         "view", "thanks", "rocket", "arrow", "trophy", "award_mission", "award_savior", "award_hero"]
GRID = 4


def remove_white(rgba):
    """알파가 없는 그림: 네 변에서 이어진 밝은 바탕(흰색 근처)을 지우고 경계는 밝기로 반투명하게."""
    a = np.asarray(rgba).astype(np.float32) / 255.0
    rgb = a[..., :3]
    h, w, _ = rgb.shape
    border = np.concatenate([rgb[:3].reshape(-1, 3), rgb[-3:].reshape(-1, 3), rgb[:, :3].reshape(-1, 3), rgb[:, -3:].reshape(-1, 3)])
    bg = np.median(border, axis=0)
    dist = np.sqrt(((rgb - bg) ** 2).sum(axis=2))
    near = dist < 0.10
    # 가장자리에서 이어진 바탕만 (그림 안의 흰 부분은 남김)
    from collections import deque
    seen = np.zeros((h, w), bool)
    q = deque()
    for x in range(w):
        for y in (0, h - 1):
            if near[y, x] and not seen[y, x]:
                seen[y, x] = True
                q.append((y, x))
    for y in range(h):
        for x in (0, w - 1):
            if near[y, x] and not seen[y, x]:
                seen[y, x] = True
                q.append((y, x))
    while q:
        y, x = q.popleft()
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            ny, nx = y + dy, x + dx
            if 0 <= ny < h and 0 <= nx < w and not seen[ny, nx] and near[ny, nx]:
                seen[ny, nx] = True
                q.append((ny, nx))
    alpha = np.where(seen, 0.0, 1.0)
    # 바탕과 맞닿은 가장자리 1~2 픽셀은 바탕과의 거리로 부드럽게
    grow = seen.copy()
    for _ in range(2):
        g2 = grow.copy()
        g2[1:] |= grow[:-1]
        g2[:-1] |= grow[1:]
        g2[:, 1:] |= grow[:, :-1]
        g2[:, :-1] |= grow[:, 1:]
        grow = g2
    edge = grow & ~seen
    alpha[edge] = np.clip(dist[edge] / 0.35, 0.0, 1.0)
    out = np.dstack([rgb, alpha])
    return Image.fromarray((out * 255).round().astype(np.uint8), "RGBA")


def bleed(im, steps=12):
    """투명한 곳의 RGB 를 가까운 불투명 색으로 (알파는 그대로)."""
    a = np.asarray(im).astype(np.float32)
    rgb, al = a[..., :3], a[..., 3]
    known = al > 8
    out = np.where(known[..., None], rgb, 0.0)
    for _ in range(steps):
        acc = np.zeros_like(out)
        cnt = np.zeros(known.shape, np.float32)
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (1, -1), (-1, 1), (-1, -1)):
            k2 = np.roll(np.roll(known, dy, 0), dx, 1)
            o2 = np.roll(np.roll(out, dy, 0), dx, 1)
            acc += o2 * k2[..., None]
            cnt += k2
        new = (~known) & (cnt > 0)
        out[new] = acc[new] / cnt[new][..., None]
        known |= new
    return Image.fromarray(np.dstack([out, al]).clip(0, 255).round().astype(np.uint8), "RGBA")


def load(path):
    im = Image.open(path).convert("RGBA")
    al = np.asarray(im)[..., 3]
    transparent = (al < 250).mean()
    if transparent < 0.02:
        im = remove_white(im)
        how = "white-keyed"
    else:
        how = f"alpha {transparent:.0%} clear"
    return im, how


def fit_tile(im, tile, margin):
    al = np.asarray(im)[..., 3]
    ys, xs = np.nonzero(al > 10)
    box = (xs.min(), ys.min(), xs.max() + 1, ys.max() + 1)
    crop = im.crop(box)
    side = tile - 2 * margin
    s = side / max(crop.size)
    nw, nh = max(1, round(crop.size[0] * s)), max(1, round(crop.size[1] * s))
    crop = crop.convert("RGBa").resize((nw, nh), Image.LANCZOS).convert("RGBA")
    out = Image.new("RGBA", (tile, tile), (0, 0, 0, 0))
    out.paste(crop, ((tile - nw) // 2, (tile - nh) // 2))
    return out, box


def main():
    src, dst = sys.argv[1], sys.argv[2]
    tile = int(sys.argv[3]) if len(sys.argv) > 3 else 256
    margin = int(sys.argv[4]) if len(sys.argv) > 4 else 10
    os.makedirs(dst, exist_ok=True)
    atlas = Image.new("RGBA", (tile * GRID, tile * GRID), (0, 0, 0, 0))
    info = {}
    for i, name in enumerate(NAMES):
        path = os.path.join(src, f"ui_{name}.png")
        if not os.path.exists(path):
            print("missing", path)
            continue
        im, how = load(path)
        t, box = fit_tile(im, tile, margin)
        atlas.paste(t, ((i % GRID) * tile, (i // GRID) * tile))
        info[name] = {"cell": i, "source": how, "box": [int(v) for v in box], "size": list(Image.open(path).size)}
        print(f"{i:2d} {name:14s} {how:18s} box {box}")
    atlas = bleed(atlas)
    out = os.path.join(dst, "rofly_ui_icons.png")
    atlas.save(out, optimize=True)
    json.dump(info, open(os.path.join(dst, "atlas_info.json"), "w"), indent=1)
    print("saved", out, os.path.getsize(out), "bytes")
    # 확인용 모음: 어두운 바탕·밝은 바탕, 작은 크기(32·48)
    sheet_w = GRID * 2 * 150 + 40
    sheet = Image.new("RGB", (sheet_w, GRID * 150 + 60), (24, 28, 40))
    d = ImageDraw.Draw(sheet)
    for i, name in enumerate(NAMES):
        cell = atlas.crop(((i % GRID) * tile, (i // GRID) * tile, (i % GRID + 1) * tile, (i // GRID + 1) * tile))
        for half, bgc in ((0, (24, 28, 40)), (1, (210, 214, 224))):
            ox = 20 + half * (GRID * 150) + (i % GRID) * 150
            oy = 20 + (i // GRID) * 150
            d.rectangle([ox, oy, ox + 140, oy + 140], fill=bgc)
            big = cell.resize((96, 96), Image.LANCZOS)
            sheet.paste(big, (ox + 4, oy + 4), big)
            small = cell.resize((32, 32), Image.LANCZOS)
            sheet.paste(small, (ox + 104, oy + 8), small)
            d.text((ox + 4, oy + 122), name, fill=(255, 255, 255) if half == 0 else (20, 20, 20))
    sheet.save(os.path.join(dst, "atlas_sheet.png"))


if __name__ == "__main__":
    main()
