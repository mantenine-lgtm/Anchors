"""대기권 하늘 그림 시안 한 장: 행성 6 x 단계 4 를 바깥 시점 카메라로 본 모습 + 단계가 바뀌는 모습.

    python3 make_sheet.py <면 폴더> <출력.jpg> [바뀌는 예 = jungle_1,jungle_2]
"""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from preview import load_faces, to_image, view  # noqa: E402

FONT = "/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc"
PLANETS = [("lava", "용암 행성"), ("ice", "얼음 행성"), ("jungle", "정글 행성"),
           ("desert", "사막 행성"), ("crystal", "수정 행성"), ("ocean", "바다 행성")]
STAGES = ["1 고향 하늘 · 0~3 km", "2 폭풍 구름층 · 3~10 km", "3 화산재 하늘 · 10~30 km", "4 오로라 하늘 · 30~100 km"]
BG = (13, 18, 32)
FG = (230, 236, 248)
DIM = (150, 160, 184)
FADE = 4.0  # Config.AirSky.FadeSeconds


def smooth(x):
    t = min(max(x, 0.0), 1.0)
    return t * t * (3 - 2 * t)


def shot(faces, w, h):
    big = to_image(view(faces, w=w * 2, h=h * 2))
    return big.resize((w, h), Image.LANCZOS)


def main():
    folder, out = sys.argv[1], sys.argv[2]
    pair = (sys.argv[3] if len(sys.argv) > 3 else "jungle_1,jungle_2").split(",")
    cw, ch, gap, left, margin = 400, 225, 8, 150, 24
    tw, th = 320, 180
    width = margin * 2 + left + cw * 4 + gap * 3
    top = 70
    head = 40
    grid_h = (ch + gap) * len(PLANETS)
    trans_top = top + head + grid_h + 20
    height = trans_top + 44 + th + 30 + 110
    sheet = Image.new("RGB", (width, height), BG)
    d = ImageDraw.Draw(sheet)
    f34 = ImageFont.truetype(FONT, 34)
    f24 = ImageFont.truetype(FONT, 24)
    f21 = ImageFont.truetype(FONT, 21)
    d.text((margin, 18), "대기권 하늘 그림 시안 · 바깥 시점 카메라로 본 하늘 (로켓·UI 빼고 하늘만)", font=f34, fill=FG)
    x0 = margin + left
    for i, name in enumerate(STAGES):
        d.text((x0 + i * (cw + gap) + 4, top + 6), name, font=f24, fill=FG)
    for r, (pid, label) in enumerate(PLANETS):
        y = top + head + r * (ch + gap)
        d.text((margin, y + ch // 2 - 14), label, font=f24, fill=FG)
        for s in range(4):
            faces = load_faces(folder, f"{pid}_{s + 1}")
            sheet.paste(shot(faces, cw, ch), (x0 + s * (cw + gap), y))
    # 단계가 바뀌는 모습
    a, b = (load_faces(folder, stem) for stem in pair)
    old = np.asarray(shot(a, tw, th), dtype=np.float32)
    new = np.asarray(shot(b, tw, th), dtype=np.float32)
    label = dict(PLANETS)[pair[0].split("_")[0]]
    d.text((margin, trans_top), f"단계가 바뀔 때 ({label} {pair[0][-1]} → {pair[1][-1]}): 앞 하늘이 {FADE:g}초 동안 서서히 녹아 사라지며 새 하늘이 드러남",
           font=f24, fill=FG)
    for i in range(5):
        t = FADE * i / 4
        alpha = 1 - smooth(t / FADE)
        mix = old * alpha + new * (1 - alpha)
        x = margin + i * (tw + gap * 2)
        sheet.paste(Image.fromarray(mix.astype(np.uint8)), (x, trans_top + 44))
        d.text((x + 4, trans_top + 44 + th + 4), f"{t:g}초", font=f21, fill=DIM)
    notes = [
        "그림 24장 = 행성 6 × 대기권 4단계 (GPT 앱으로 그림). 100 km 넘으면 지금처럼 우주 풍경. 높이 오를수록 지평선이 조금씩 내려가 보이게 둠.",
        "그림 한 장 = 하늘 반 바퀴, 이음매 없이 두 번 이어 한 바퀴. 선실 창·바깥 시점 어디서 봐도 끊김 없음.",
        "폰 사양: 하늘 한 벌 = 그림 4장 (옆면 512×512 2장 + 천장·바닥 256×256 2장, 약 0.4 MB). 한 판에 지금 단계·다음 단계 하늘만 미리 받음.",
    ]
    y = trans_top + 44 + th + 40
    for line in notes:
        d.text((margin, y), line, font=f21, fill=DIM)
        y += 32
    sheet.save(out, quality=90)


if __name__ == "__main__":
    main()
