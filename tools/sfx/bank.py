#!/usr/bin/env python3
"""효과음 묶음 만들기: 고른 소리들을 무음을 사이에 두고 이어 붙여 소리 파일 하나로 만듭니다 (ffmpeg, numpy 필요).

    python3 tools/sfx/bank.py <process.py 결과 폴더> <결과 폴더> [--picks picks.json] [--id rbxassetid://...] [--apply]

- Roblox 소리 업로드 횟수가 달마다 정해져 있어서 짧은 소리 여러 개를 파일 하나로 올리고, 게임은 소리마다 그 구간만 틉니다
  (Sound.PlaybackRegion, 반복 소리는 LoopRegion). 구간은 Config.SfxBank.Clips 의 At(시작 초)·Len(길이 초).
- 넣는 소리: sounds.json 에서 bank 가 true 인 것, 그 순서대로. 안(variant)은 --picks 의 {이름: 안 번호} (없으면 2안).
- 소리마다 시작을 10 ms 칸(441 샘플)에 맞추고, 사이에 GAP 초 무음을 둠 (구간 끝이 조금 넘쳐도 다음 소리가 안 섞이게).
  반복 소리는 길이도 10 ms 칸의 배수여야 이음매가 정확함 (아니면 가장 가까운 배수로 원형 FFT 로 늘이거나 줄임).
- 결과: <결과>/ROFLY_SfxBank.ogg (Roblox 에 올릴 파일), ROFLY_SfxBank.wav (들어 보기용), bank.json, bank.luau
  (Config.SfxBank 블록). --apply 면 src/shared/Config.luau 의 Config.SfxBank 블록을 그 내용으로 바꿈 (--id 와 같이).
- 소리 파일은 저장소에 올리지 않습니다 (ElevenLabs 약관).
"""

import argparse
import json
import os
import re
import subprocess
import sys

import numpy as np

RATE = 44100
GRID = 441  # 10 ms
LEAD = 0.05  # 파일 맨 앞 무음 (초)
GAP = 0.25  # 소리 사이 무음 (초)
OGG_QUALITY = "3"

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))


def decode(path):
    raw = subprocess.run(
        ["ffmpeg", "-v", "error", "-i", path, "-ac", "1", "-ar", str(RATE), "-f", "f32le", "-"],
        check=True, capture_output=True,
    ).stdout
    return np.frombuffer(raw, dtype=np.float32).astype(np.float64)


def encode(x, path, codec):
    args = ["-c:a", "libvorbis", "-q:a", OGG_QUALITY] if codec == "ogg" else ["-c:a", "pcm_s16le"]
    subprocess.run(
        ["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(RATE), "-ac", "1", "-i", "-"] + args + [path],
        input=x.astype(np.float32).tobytes(), check=True,
    )


def fit_loop(x):
    """반복 소리 길이를 가장 가까운 10 ms 칸의 배수로 (원형 FFT 로 늘이거나 줄여서 이음매가 그대로 이어짐, 높이 차이 0.5% 아래)."""
    n = len(x)
    m = max(GRID, int(round(n / GRID)) * GRID)
    spec = np.fft.rfft(x)
    out = np.zeros(m // 2 + 1, dtype=complex)
    k = min(len(spec), len(out))
    out[:k] = spec[:k]
    return np.fft.irfft(out, m) * (m / n)


def up(n):
    return (n + GRID - 1) // GRID * GRID


def fmt(v):
    text = ("%.4f" % v).rstrip("0").rstrip(".")
    return text if text else "0"


def luau_block(bank_id, clips):
    lines = ["Config.SfxBank = {", '\tId = "%s",' % bank_id, "\tClips = {"]
    for c in clips:
        extra = ", Loop = true" if c["loop"] else ""
        lines.append("\t\t%s = { At = %s, Len = %s%s }, -- %s %d안" % (c["name"], fmt(c["at"]), fmt(c["len"]), extra, c["use"], c["variant"]))
    lines += ["\t},", "}"]
    return "\n".join(lines)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("proc", help="process.py 결과 폴더 (wav/<이름>_<안>.wav)")
    ap.add_argument("out")
    ap.add_argument("--spec", default=os.path.join(HERE, "sounds.json"))
    ap.add_argument("--picks", default="", help='{"이름": 안 번호} JSON 파일')
    ap.add_argument("--id", default="", help="올린 묶음의 rbxassetid://숫자 (bank.luau·--apply 에 씀)")
    ap.add_argument("--apply", action="store_true", help="src/shared/Config.luau 의 Config.SfxBank 블록을 바꿈")
    args = ap.parse_args()

    with open(args.spec, encoding="utf-8") as f:
        sounds = [s for s in json.load(f)["sounds"] if s.get("bank")]
    picks = {}
    if args.picks:
        with open(args.picks, encoding="utf-8") as f:
            picks = {k: int(v) for k, v in json.load(f).items()}
    unknown = set(picks) - {s["name"] for s in sounds}
    if unknown:
        sys.exit("sounds.json 의 묶음 소리가 아님: " + ", ".join(sorted(unknown)))
    if args.id and not re.fullmatch(r"rbxassetid://[0-9]+", args.id):
        sys.exit("--id 는 rbxassetid://숫자")

    parts = [np.zeros(up(int(LEAD * RATE)))]
    pos = len(parts[0])
    clips = []
    for s in sounds:
        variant = picks.get(s["name"], 2)
        x = decode(os.path.join(args.proc, "wav", "%s_%d.wav" % (s["name"], variant)))
        loop = bool(s.get("loop"))
        if loop and len(x) % GRID:
            x = fit_loop(x)
        start = pos
        clips.append({"name": s["name"], "variant": variant, "loop": loop, "use": s.get("use", ""),
                      "at": start / RATE, "len": len(x) / RATE, "samples": len(x)})
        gap = up(len(x) + int(GAP * RATE)) - len(x)
        parts += [x, np.zeros(gap)]
        pos += len(x) + gap
    y = np.concatenate(parts)
    peak = float(np.max(np.abs(y)))
    if peak > 1:
        sys.exit("소리가 1.0 을 넘음 (%.3f): process.py 결과를 쓰세요" % peak)

    os.makedirs(args.out, exist_ok=True)
    ogg = os.path.join(args.out, "ROFLY_SfxBank.ogg")
    encode(y, ogg, "ogg")
    encode(y, os.path.join(args.out, "ROFLY_SfxBank.wav"), "wav")
    back = decode(ogg)
    report = {
        "seconds": round(len(y) / RATE, 3), "oggBytes": os.path.getsize(ogg), "oggSeconds": round(len(back) / RATE, 3),
        "gap": GAP, "rate": RATE, "id": args.id,
        "clips": [{k: (round(v, 4) if isinstance(v, float) else v) for k, v in c.items()} for c in clips],
    }
    # 다시 읽은 ogg 에서 구간마다 소리가 제자리에 있는지 (앞뒤 무음, 가운데 소리)
    bad = []
    for c in clips:
        a, n = int(round(c["at"] * RATE)), c["samples"]
        body = back[a:a + n]
        before = back[max(0, a - 2000):max(0, a - 600)]  # 바로 앞 600 샘플은 ogg 의 앞울림이 있을 수 있음 (구간 밖이라 안 들림)
        if len(body) < n or np.sqrt(np.mean(body ** 2)) < 1e-3 or (len(before) and np.max(np.abs(before)) > 0.02):
            bad.append(c["name"])
    report["misplaced"] = bad
    with open(os.path.join(args.out, "bank.json"), "w", encoding="utf-8") as f:
        json.dump(report, f, ensure_ascii=False, indent=1)
    block = luau_block(args.id, clips)
    with open(os.path.join(args.out, "bank.luau"), "w", encoding="utf-8") as f:
        f.write(block + "\n")
    print("소리 %d개, %.2f초, ogg %.0f KB%s" % (len(clips), len(y) / RATE, os.path.getsize(ogg) / 1024,
                                              ("  자리 어긋남: " + ", ".join(bad)) if bad else ""))
    if bad:
        sys.exit(1)
    if args.apply:
        if not args.id:
            sys.exit("--apply 에는 --id 가 필요함")
        path = os.path.join(REPO, "src", "shared", "Config.luau")
        with open(path, encoding="utf-8") as f:
            text = f.read()
        pattern = re.compile(r"Config\.SfxBank = \{\n.*?\n\}", re.S)
        if len(pattern.findall(text)) != 1:
            sys.exit("Config.luau 에서 Config.SfxBank 블록을 하나만 찾지 못함")
        text = pattern.sub(lambda _m: block, text, count=1)
        with open(path, "w", encoding="utf-8") as f:
            f.write(text)
        print("Config.SfxBank 를 바꿈: " + path)


if __name__ == "__main__":
    main()
