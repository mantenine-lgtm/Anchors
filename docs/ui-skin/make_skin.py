#!/usr/bin/env python3
"""UI 틀 그림 (GPT, Nick 12-09 "발사 바 라던지 부품칸이라던지 전체적인 UI UX의 이미지를 변경") → 게임용 한 장(아틀라스) + Luau 표.

조각마다:
  1. 알파(solid 이상) 테두리 상자로 자름 (판 바깥 번짐은 버림: 그림은 판 안에만 그려지므로).
  2. 모서리 반지름이 R(아틀라스 px)이 되게 같은 비율로 줄이고, 좌우는 왼쪽 반을 거울로 (대칭 보장).
  3. 네 변 띠(borders, GPT px) + 가운데 CENTER px 만 남기고 접음 → 9칸(9-slice) 조각.
     띠 안쪽 끝으로 갈수록 덧칠을 0 으로 (fade): 가운데 칸과 이어지는 곳에 턱이 안 생기게.
  4. 덧칠로 바꿈 (게임은 기존 판·버튼 색 BackgroundColor3 위에 이 그림만 얹음 → 희귀도 색·켜짐/꺼짐 색이 그대로):
     c2a   = 남색 유리 판·홈: 기본 색(base, "interior" = 그림 가운데 색)을 빼서 반투명 덧칠 (color-to-alpha),
             tint 가 있으면 가운데 색을 그만큼 판 전체에 깔음 (판이 GPT 그림처럼 조금 파래짐).
     light = 흰 버튼·칸·채움: 몸통 밝기보다 밝은 곳은 흰 빛, 어두운 곳은 검은 그림자 (세기 kw·kb).
             rows=True 면 줄마다 가운데 색으로 (사선 줄무늬처럼 늘리면 번지는 무늬를 뺌).
     image = 그대로 (발사 게이지 바늘).
  5. 다 모아 ATLAS_W x ATLAS_H 한 장 (RGBA 그대로, 약 17KB: 폰 사양).

쓰기: python3 make_skin.py <원본 폴더> <출력 폴더> [prefix=kit4]
출력: rofly_ui_skin.png (게임에 올릴 것), skin_pieces.json, skin_pieces.luau (UiSkin.Pieces 에 붙여 넣을 표), skin_sheet.png (검토용)
"""
import json
import os
import sys

import numpy as np
from PIL import Image

CENTER = 4  # 가운데 칸 (px). 무늬 없는 몸통이라 작아도 됨
ATLAS_W, ATLAS_H = 256, 256

# 조각 설정 (prefix 별, 저장소엔 고른 kit4 원본만 raw/ 에). R = 아틀라스 속 모서리 반지름 (게임: SliceScale = 화면 반지름 / R).
# 시안 1~3벌(kit·kit2 네온/금속·kit3 발랄한 보라)은 Nick 이 다른 스타일을 골라 뺌 (원본은 프로젝트 파일 ui-skin/raw~raw3)
# borders = (왼, 위, 오른, 아래) GPT 그림 px. 테두리 빛·광택·꺾쇠가 들어가게. fade = 띠 안쪽 몇 할에서 덧칠을 0 으로.
SETS = {
    "kit4": {  # 4벌 (깔끔·세련, Nick 12-09 "색은 깔끔하고 어두운 색 유지, 다만 UI/UX 디자인만 깔끔하고 세련되게 변경"):
        # 미니멀 다크 글래스. 얇은 헤어라인 테두리·은은한 위 광·안쪽 그림자뿐 → 게임 색(예전 어두운 남색) 그대로 위에 얹음.
        # 화면 선 굵기 = GPT 선 굵기 x 화면 반지름 / GPT 반지름 (R 과 상관없음). 바늘은 위 화살촉만 잘라 막대 양 끝 촉으로 씀
        "Panel": dict(src="panel", mode="c2a", base="interior", R=24, borders=(34, 52, 34, 34), solid=200, fade=0.3),
        # grow = 선을 아틀라스 px 만큼 안쪽으로 두껍게: 화면 모서리가 작은 칸(6)·막대(6)·버튼(12)에서도 선이 약 1.2~1.5px
        "Button": dict(src="button", mode="light", R=24, borders=(38, 40, 38, 40), kw=0.9, kb=0.8, fade=0.3, grow=1),
        "Slot": dict(src="slot", mode="light", R=24, borders=(66, 100, 66, 66), kw=0.9, kb=0.8, fade=0.3, grow=3),
        "Track": dict(src="bar_track", mode="c2a", base="interior", R=12, borders=(33, 43, 33, 37), solid=200, fade=0.3,
                      grow=1),
        "Fill": dict(src="bar_fill", mode="light", R=12, borders=(30, 38, 30, 36), kw=0.9, kb=0.8, rows=True, grow=1),
        "NeedleCap": dict(src="marker", mode="image", height=18, head=True),  # 바늘 위 화살촉 (막대는 게임의 흰 막대)
    },
}


def load(path, solid):
    im = Image.open(path).convert("RGBA")
    a = np.asarray(im).astype(np.float32) / 255.0
    al = a[..., 3]
    ys, xs = np.nonzero(al > solid / 255)
    x0, x1, y0, y1 = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1
    out = a[y0:y1, x0:x1].copy()
    out[..., 3] = np.where(out[..., 3] > solid / 255, out[..., 3], 0)  # 판 바깥 번짐은 버림
    return out


def corner_radius(a):
    """왼쪽 위 모서리: 맨 윗줄에서 처음 불투명해지는 자리 = 곧은 윗변이 시작하는 곳 ≈ 반지름"""
    al = a[..., 3]
    for row in range(3):
        top = np.nonzero(al[row] > 0.5)[0]
        if len(top):
            return float(top.min())
    return 1.0


def resize(a, w, h):
    """미리 곱한 알파로 줄임 (가장자리 색 번짐 없게)"""
    pm = a.copy()
    pm[..., :3] *= pm[..., 3:4]
    im = Image.fromarray((pm * 255).clip(0, 255).astype(np.uint8), "RGBa")
    im = im.resize((max(1, int(round(w))), max(1, int(round(h)))), Image.LANCZOS)
    out = np.asarray(im).astype(np.float32) / 255.0
    rgb = out[..., :3] / np.maximum(out[..., 3:4], 1e-6)
    return np.concatenate([rgb.clip(0, 1), out[..., 3:4]], axis=2)


def mirror_lr(a):
    w = a.shape[1]
    half = w // 2
    out = a.copy()
    out[:, w - half:] = a[:, :half][:, ::-1]
    return out


def flatten_rows(a):
    """줄마다 가운데 반의 중앙값 색으로 (알파는 그대로)"""
    h, w = a.shape[:2]
    mid = a[:, w // 4: w * 3 // 4, :3]
    med = np.median(mid, axis=1)
    out = a.copy()
    out[..., :3] = med[:, None, :]
    return out


def fold(a, bl, bt, br, bb):
    """네 변 띠 + 가운데 CENTER px. 가운데 줄·칸은 가운데 반(25~75%)의 중앙값으로:
    변 가운데에만 있는 반짝임·줄무늬가 늘린 변 전체로 번지지 않게 (늘어나는 칸은 길이 방향으로 고르게)"""
    h, w = a.shape[:2]
    x0, x1 = max(bl, w // 4), min(w - br, w * 3 // 4)
    y0, y1 = max(bt, h // 4), min(h - bb, h * 3 // 4)
    if x1 <= x0:
        x0, x1 = w // 2 - CENTER // 2, w // 2 + CENTER // 2
    if y1 <= y0:
        y0, y1 = h // 2 - CENTER // 2, h // 2 + CENTER // 2
    pm = a.copy()
    pm[..., :3] *= pm[..., 3:4]
    col_mid = np.median(pm[:, x0:x1], axis=1, keepdims=True)  # 줄마다 (h, 1, 4)
    row_mid = np.median(pm[y0:y1, :], axis=0, keepdims=True)  # 열마다 (1, w, 4)
    center = np.median(pm[y0:y1, x0:x1].reshape(-1, 4), axis=0)
    left, right = pm[:, :bl], pm[:, w - br:]
    mid_cols = np.repeat(col_mid, CENTER, axis=1)
    full_rows = np.concatenate([left, mid_cols, right], axis=1)  # (h, bl+C+br)
    top, bottom = full_rows[:bt], full_rows[h - bb:]
    mid_row = np.concatenate([row_mid[:, :bl], np.tile(center, (1, CENTER, 1)), row_mid[:, w - br:]], axis=1)
    mid_rows = np.repeat(mid_row, CENTER, axis=0)
    out = np.concatenate([top, mid_rows, bottom], axis=0)
    rgb = out[..., :3] / np.maximum(out[..., 3:4], 1e-6)
    return np.concatenate([rgb.clip(0, 1), out[..., 3:4]], axis=2)


def fade_mask(w, h, bl, bt, br, bb, frac):
    """가운데 칸에서 멀어질수록 0→1 (띠 안쪽 frac 만큼에서 오름). 바깥 테두리 쪽은 1"""
    if not frac:
        return np.ones((h, w), np.float32)
    xs = np.arange(w, dtype=np.float32) + 0.5
    ys = np.arange(h, dtype=np.float32) + 0.5
    cx0, cx1 = bl, bl + CENTER
    cy0, cy1 = bt, bt + CENTER
    dx = np.maximum(np.maximum(cx0 - xs, xs - cx1), 0)
    dy = np.maximum(np.maximum(cy0 - ys, ys - cy1), 0)
    fx = np.where(xs < cx0, dx / max(bl * frac, 1e-6), dx / max(br * frac, 1e-6)).clip(0, 1)
    fy = np.where(ys < cy0, dy / max(bt * frac, 1e-6), dy / max(bb * frac, 1e-6)).clip(0, 1)
    f = np.maximum(fx[None, :], fy[:, None])
    return (f * f * (3 - 2 * f)).astype(np.float32)  # smoothstep


def grow(col, alpha, px, line):
    """밝은 선(line = 판보다 밝은 덧칠 자리)만 안쪽으로 px 만큼 두껍게. 작은 칸에서도 얇은 테두리가 1px 넘게 보이게.
    어두운 그림자는 그대로 (번지면 칸 위가 시커메짐). 바깥(그림 밖)으로는 안 번짐: 부른 쪽이 그림 모양(알파)을 미리·나중에 곱함"""
    h, w = alpha.shape
    la = np.where(line, alpha, 0).astype(np.float32)
    lc = col.copy()
    for _ in range(px):
        best_a, best_c = la.copy(), lc.copy()
        pa = np.pad(la, 1)  # 가장자리 밖은 0 (돌려 붙이지 않음)
        pc = np.pad(lc, ((1, 1), (1, 1), (0, 0)))
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                if dx == 0 and dy == 0:
                    continue
                sa = pa[1 + dy:1 + dy + h, 1 + dx:1 + dx + w]
                sc = pc[1 + dy:1 + dy + h, 1 + dx:1 + dx + w]
                take = sa > best_a
                best_a = np.where(take, sa, best_a)
                best_c = np.where(take[..., None], sc, best_c)
        la, lc = best_a, best_c
    use = la > 0.08  # 두꺼워진 선 자리는 선이 이김 (그 밖은 원래 덧칠)
    return np.where(use[..., None], lc, col), np.where(use, np.maximum(la, np.where(line, alpha, 0)), alpha)


def lum(rgb):
    return rgb[..., 0] * 0.299 + rgb[..., 1] * 0.587 + rgb[..., 2] * 0.114


def to_c2a(a, base):
    b = np.array(base, np.float32)
    rgb = a[..., :3]
    up = np.where(rgb > b, (rgb - b) / np.maximum(1 - b, 1e-6), 0)
    down = np.where(rgb < b, (b - rgb) / np.maximum(b, 1e-6), 0)
    alpha = np.maximum(up, down).max(axis=2).clip(0, 1)
    col = (rgb - (1 - alpha[..., None]) * b) / np.maximum(alpha[..., None], 1e-6)
    shape = (a[..., 3] / max(np.percentile(a[..., 3][a[..., 3] > 0], 75), 1e-6)).clip(0, 1)
    return col.clip(0, 1), alpha, shape


def over(top_rgb, top_a, bot_rgb, bot_a):
    out_a = top_a + bot_a * (1 - top_a)
    out_rgb = (top_rgb * top_a[..., None] + bot_rgb * (bot_a * (1 - top_a))[..., None]) / np.maximum(out_a[..., None], 1e-6)
    return out_rgb, out_a


def to_light(a, kw, kb):
    y = lum(a[..., :3])
    h, w = y.shape
    body = float(np.median(y[h // 2 - 2:h // 2 + 2, w // 2 - 2:w // 2 + 2]))
    white = np.where(y > body, (y - body) / max(1 - body, 1e-6), 0) * kw
    black = np.where(y < body, (body - y) / max(body, 1e-6), 0) * kb
    is_white = white >= black
    alpha = np.where(is_white, white, black).clip(0, 1)
    col = np.where(is_white[..., None], 1.0, 0.0) * np.ones_like(a[..., :3])
    return col, alpha, body


def build(src_dir, prefix):
    kinds = SETS[prefix]
    pieces = {}
    for kind, cfg in kinds.items():
        a = load(os.path.join(src_dir, f"{prefix}_{cfg['src']}.png"), cfg.get("solid", 127))
        h, w = a.shape[:2]
        info = {"kind": kind, "src_size": [w, h]}
        if cfg["mode"] == "image":
            if cfg.get("head"):
                # 막대 위 머리(별)만: 위에서부터 내려가다 불투명 폭이 막대 폭(전체의 3할 아래)으로 줄어드는 줄에서 자름
                widths = (a[..., 3] > 0.5).sum(axis=1)
                cut = next((y for y in range(int(w * 0.6), h) if widths[y] < w * 0.3), h)
                a = a[:cut]
                h = a.shape[0]
            th = cfg["height"]
            tw = max(2, int(round(w * th / h)))
            piece = resize(a, tw, th)
            info.update(mode="image", size=[tw, th])
            pieces[kind] = (piece, info)
            continue
        r_src = corner_radius(a)
        if cfg.get("rows"):
            a = flatten_rows(a)
        if cfg.get("cap"):
            # 캡슐 (게이지): 높이를 cap 으로. 위아래는 통째로 띠 (가운데 CENTER 줄만 늘림)
            s = cfg["cap"] / h
            R = max(1, int(round(r_src * s)))
        else:
            s = cfg["R"] / r_src
            R = cfg["R"]
        small = mirror_lr(resize(a, w * s, h * s))
        sh, sw = small.shape[:2]
        if cfg.get("cap"):
            bl = br = max(R, int(round(sh / 2)))
            bt = sh // 2 - CENTER // 2
            bb = sh - bt - CENTER
        else:
            bl, bt, br, bb = (int(round(v * s)) for v in cfg["borders"])
        piece = fold(small, bl, bt, br, bb)
        ph, pw = piece.shape[:2]
        fade = fade_mask(pw, ph, bl, bt, br, bb, cfg.get("fade", 0))
        if cfg["mode"] == "c2a":
            base = cfg["base"]
            if base == "interior":
                base = tuple(np.median(piece[bt:bt + CENTER, bl:bl + CENTER, :3].reshape(-1, 3), axis=0))
            else:
                base = tuple(v / 255 for v in base)
            col, alpha, shape = to_c2a(piece, base)
            if cfg.get("grow"):
                light = lum(col) > lum(np.array(base, np.float32))  # 판 색보다 밝은 곳 = 테두리 선
                col, alpha = grow(col, alpha * shape, cfg["grow"], light)  # 그림 밖(투명한 곳의 쓰레기 색)은 번지지 않게
            alpha = alpha * fade
            if cfg.get("tint"):
                tint_rgb = np.ones_like(col) * np.array(base, np.float32)
                col, alpha = over(col, alpha, tint_rgb, np.full(alpha.shape, cfg["tint"], np.float32))
            alpha = alpha * shape
            info.update(base=[round(float(v) * 255) for v in base], tint=cfg.get("tint", 0))
        else:
            col, alpha, body = to_light(piece, cfg["kw"], cfg["kb"])
            if cfg.get("grow"):
                col, alpha = grow(col, alpha * piece[..., 3], cfg["grow"], col[..., 0] > 0.5)  # 흰 빛 선만
            alpha = alpha * fade * piece[..., 3]
            info.update(body=round(body, 3), kw=cfg["kw"], kb=cfg["kb"])
        piece = np.concatenate([col, alpha[..., None]], axis=2)
        info.update(mode=cfg["mode"], R=R, r_src=r_src, scale=round(s, 4), borders=[bl, bt, br, bb])
        info["size"] = [pw, ph]
        pieces[kind] = (piece, info)
    return pieces


def pack(pieces):
    """줄마다 왼쪽부터 (높이 순). 조각 사이 2px 틈 (늘릴 때 옆 조각이 번지지 않게)"""
    order = sorted(pieces, key=lambda k: -pieces[k][0].shape[0])
    atlas = np.zeros((ATLAS_H, ATLAS_W, 4), np.float32)
    x = y = row_h = 0
    gap = 2
    for kind in order:
        p, info = pieces[kind]
        h, w = p.shape[:2]
        if x + w > ATLAS_W:
            x, y, row_h = 0, y + row_h + gap, 0
        if y + h > ATLAS_H:
            raise SystemExit(f"아틀라스가 작음: {kind}")
        atlas[y:y + h, x:x + w] = p
        info["offset"] = [x, y]
        x += w + gap
        row_h = max(row_h, h)
    return atlas


def save_png(a, path, colors=256):
    im = Image.fromarray((a * 255).round().clip(0, 255).astype(np.uint8), "RGBA")
    if colors:
        im = im.quantize(colors=colors, method=Image.Quantize.FASTOCTREE, dither=Image.Dither.NONE)
    im.save(path, optimize=True)
    return im


def luau_table(pieces, kinds):
    lines = []
    for kind in kinds:
        info = pieces[kind][1]
        ox, oy = info["offset"]
        w, h = info["size"]
        if info["mode"] == "image":
            lines.append(f"\t{kind} = {{ Offset = Vector2.new({ox}, {oy}), Size = Vector2.new({w}, {h}) }},")
        else:
            bl, bt, br, bb = info["borders"]
            lines.append(
                f"\t{kind} = {{ Offset = Vector2.new({ox}, {oy}), Size = Vector2.new({w}, {h}), "
                f"Center = Rect.new({bl}, {bt}, {w - br}, {h - bb}), Radius = {info['R']} }},")
    return "\n".join(lines)


def main():
    src_dir, out_dir = sys.argv[1], sys.argv[2]
    prefix = sys.argv[3] if len(sys.argv) > 3 else "kit4"
    os.makedirs(out_dir, exist_ok=True)
    pieces = build(src_dir, prefix)
    atlas = pack(pieces)
    # 256색으로 줄이면 얇은 선·은은한 빛의 알파가 최대 31/255 어긋남 → 줄이지 않음 (그래도 약 17KB, 폰 사양 충분)
    save_png(atlas, os.path.join(out_dir, "rofly_ui_skin.png"), colors=0)
    with open(os.path.join(out_dir, "skin_pieces.json"), "w", encoding="utf-8") as f:
        json.dump({k: v[1] for k, v in pieces.items()}, f, ensure_ascii=False, indent=1)
    with open(os.path.join(out_dir, "skin_pieces.luau"), "w", encoding="utf-8") as f:
        f.write(luau_table(pieces, SETS[prefix]) + "\n")
    sheet = Image.new("RGBA", (ATLAS_W * 2 * 2, ATLAS_H * 2), (0, 0, 0, 255))
    big = Image.fromarray((atlas * 255).astype(np.uint8), "RGBA").resize((ATLAS_W * 2, ATLAS_H * 2), Image.NEAREST)
    for i, bg in enumerate([(14, 17, 26, 255), (120, 130, 150, 255)]):
        tile = Image.new("RGBA", big.size, bg)
        tile.alpha_composite(big)
        sheet.paste(tile, (i * big.width, 0))
    sheet.save(os.path.join(out_dir, "skin_sheet.png"))
    for k, (p, info) in pieces.items():
        print(k, info)
    print("atlas bytes", os.path.getsize(os.path.join(out_dir, "rofly_ui_skin.png")))


if __name__ == "__main__":
    main()
