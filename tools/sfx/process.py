#!/usr/bin/env python3
"""generate.py 가 만든 mp3 를 게임에 넣을 소리로 다듬습니다 (ffmpeg, numpy 필요).

    python3 tools/sfx/process.py <raw 폴더> <결과 폴더>

- 모두 모노 44.1 kHz 로 줄임 (용량을 줄이려고, 화면 소리라 좌우가 필요 없음).
- 짧은 소리: 앞 무음을 자르고, 뒤 무음·maxLength 넘는 부분을 자르며 끝을 부드럽게 줄임.
- 반복 소리(loop): 끝 0.4초를 처음 0.4초에 겹쳐 섞어(크로스페이드) 이음매에서 끊기거나 튀지 않게 함.
- 크기 (3차, Nick 12-11 "최대한 화려하고 크게"): 가장 큰 0.1초 구간의 세기를 짧은 소리 -10 dBFS, 반복 소리
  전체 -13 dBFS 로 크게 맞추고, 튀는 최고점은 리미터(미리 보고 줄였다 천천히 놓음, 최대 8 dB)로 눌러 -1.5 dBFS 아래로.
  반복 소리는 세 번 이어 붙여 리미터를 걸고 가운데를 써서 이음매에서 크기가 튀지 않게 함.
- smallSpeaker (sounds.json 표시, 또는 150 Hz 아래가 25% 넘는 짧은 소리): 노트북·폰 스피커는 150 Hz 아래를 거의 못 내므로, 낮은 소리의 배음을 만들어
  150~1500 Hz 에 섞고 35 Hz 아래는 덜어 냄 (심리 저음). 반복 소리는 원형(FFT) 필터라 이음매가 그대로 이어지고,
  짧은 소리는 앞뒤에 무음을 붙여 거름 (끝이 앞으로 넘어오지 않게).
- crop (sounds.json, 안마다 [시작, 끝] 초): 그 부분만 씀 (예: 시동이 섞여 크기가 뛰는 반복 소리에서 고른 부분).
- 결과: <결과>/ogg/<이름>_<안>.ogg (Roblox 에 올릴 파일), <결과>/wav/... (들어 보기용), <결과>/report.json
"""

import json
import os
import subprocess
import sys

import numpy as np

RATE = 44100
PEAK_MAX = 10 ** (-1.5 / 20)  # -1.5 dBFS (리미터 천장, ogg 로 바꾸면 최고점이 조금 오름)
ONESHOT_LOUD = 10 ** (-10 / 20)  # 짧은 소리: 가장 큰 0.1초 구간의 RMS (2차 -14)
LOOP_LOUD = 10 ** (-13 / 20)  # 반복 소리: 전체 RMS (2차 -17)
LIMIT_MAX_DB = 8  # 리미터가 줄이는 최대 dB (넘으면 전체 크기를 덜 올림)
LIMIT_BLOCK = 32  # 리미터 계산 단위 (샘플)
LIMIT_LOOKAHEAD = 0.003  # 최고점 3 ms 전부터 줄임
LIMIT_RELEASE = 0.08  # 놓는 시간
LOW_SHARE_AUTO = 0.25  # 짧은 소리의 150 Hz 아래 비율이 이보다 크면 smallSpeaker 를 저절로 씀
START_GATE = 10 ** (-45 / 20)
END_GATE = 10 ** (-52 / 20)
LOOP_XFADE = 0.4
OGG_QUALITY = "4"

HERE = os.path.dirname(os.path.abspath(__file__))


def decode(path):
    raw = subprocess.run(
        ["ffmpeg", "-v", "error", "-i", path, "-ac", "1", "-ar", str(RATE), "-f", "f32le", "-"],
        check=True, capture_output=True,
    ).stdout
    return np.frombuffer(raw, dtype=np.float32).astype(np.float64)


def encode_ogg(x, path):
    subprocess.run(
        ["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(RATE), "-ac", "1", "-i", "-",
         "-c:a", "libvorbis", "-q:a", OGG_QUALITY, path],
        input=x.astype(np.float32).tobytes(), check=True,
    )


def write_wav(x, path):
    subprocess.run(
        ["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(RATE), "-ac", "1", "-i", "-",
         "-c:a", "pcm_s16le", path],
        input=x.astype(np.float32).tobytes(), check=True,
    )


def db(v):
    return 20 * np.log10(max(float(v), 1e-9))


def frame_rms(x, seconds):
    n = max(1, int(RATE * seconds))
    if len(x) < n:
        return np.array([np.sqrt(np.mean(x ** 2))]) if len(x) else np.array([0.0])
    usable = len(x) // n * n
    return np.sqrt(np.mean(x[:usable].reshape(-1, n) ** 2, axis=1))


def max_window_rms(x, seconds=0.1):
    n = max(1, int(RATE * seconds))
    if len(x) <= n:
        return float(np.sqrt(np.mean(x ** 2)))
    c = np.concatenate([[0.0], np.cumsum(x ** 2)])
    return float(np.sqrt(np.max(c[n:] - c[:-n]) / n))


def centroid(x):
    if len(x) < 64:
        return 0.0
    spec = np.abs(np.fft.rfft(x * np.hanning(len(x))))
    freqs = np.fft.rfftfreq(len(x), 1 / RATE)
    return float(np.sum(freqs * spec) / max(np.sum(spec), 1e-9))


def limit_gain(x):
    """최고점이 PEAK_MAX 를 넘지 않게 하는 샘플별 배율 (미리 보기 + 천천히 놓기, 블록 단위로 계산)."""
    n = len(x)
    if n == 0:
        return np.ones(0)
    B = LIMIT_BLOCK
    nb = (n + B - 1) // B
    a = np.abs(np.concatenate([x, np.zeros(nb * B - n)])).reshape(nb, B).max(axis=1)
    req = np.minimum(1.0, PEAK_MAX / np.maximum(a, 1e-12))  # 블록마다 필요한 배율
    L = max(1, int(round(LIMIT_LOOKAHEAD * RATE / B)))
    padded = np.concatenate([req, np.ones(L)])
    look = np.min(np.stack([padded[i:i + nb] for i in range(L + 1)]), axis=0)  # 앞으로 L 블록 안의 최소
    rel = 1 - np.exp(-B / (LIMIT_RELEASE * RATE))
    g = np.empty(nb)
    cur = 1.0
    for i in range(nb):  # 줄일 때는 바로, 놓을 때는 천천히
        cur = min(look[i], cur + (1 - cur) * rel)
        g[i] = cur
    c = np.concatenate([np.full(L, g[0]), g])
    smooth = np.convolve(c, np.ones(L + 1) / (L + 1), mode="valid")  # 지난 L 블록 평균 (최고점에서는 필요한 배율 아래)
    # 블록 사이를 이어서 샘플별로 (각 블록 시작 = 그 블록 값, 다음 블록 값으로 넘어감; 안전하게 두 값 중 작은 쪽까지)
    nxt = np.concatenate([smooth[1:], smooth[-1:]])
    t = (np.arange(B) + 0.5) / B
    per = smooth[:, None] * (1 - t) + np.minimum(smooth, nxt)[:, None] * t
    return per.reshape(-1)[:n]


def soft_clip(y):
    """리미터 뒤 남은 아주 작은 넘침만 부드럽게 (천장 근처에서만 작동)."""
    knee = PEAK_MAX * 0.9
    over = np.abs(y) > knee
    if np.any(over):
        a = np.abs(y[over])
        room = PEAK_MAX - knee
        y = y.copy()
        y[over] = np.sign(y[over]) * (knee + room * np.tanh((a - knee) / room))
    return y


def loud_limit(x, loud, measure, loop=False):
    """크게 올리고 리미터로 최고점을 누름. 리미터가 줄인 만큼 세기가 모자라면 더 올려 다시 (최대 LIMIT_MAX_DB 까지).
    measure(소리) = 맞출 세기. (결과, 올린 배율, 리미터가 가장 많이 줄인 dB)."""
    peak = float(np.max(np.abs(x))) if len(x) else 0.0
    m = measure(x)
    if peak <= 0 or m <= 0:
        return x, 1.0, 0.0
    cap = PEAK_MAX * 10 ** (LIMIT_MAX_DB / 20) / peak
    g = min(loud / m, cap)
    out, lg = x, np.ones(len(x))
    for _ in range(5):
        y = x * g
        if loop:  # 세 번 이어 붙여 가운데: 이음매 앞뒤의 배율이 이어짐
            lg = limit_gain(np.concatenate([y, y, y]))[len(y):2 * len(y)]
        else:
            lg = limit_gain(y)
        out = soft_clip(y * lg)
        got = measure(out)
        if got >= loud * 10 ** (-0.3 / 20) or g >= cap * 0.999:
            break
        g = min(g * loud / max(got, 1e-9), cap)
    return out, g, round(-db(float(np.min(lg))) if len(lg) else 0.0, 1)


def low_share(x, cutoff=150):
    spec = np.abs(np.fft.rfft(x)) ** 2
    freqs = np.fft.rfftfreq(len(x), 1 / RATE)
    return float(spec[freqs < cutoff].sum() / max(spec.sum(), 1e-12))


def density(x):
    """가장 큰 0.05초 구간의 1/10(-20 dB) 넘는 구간 비율: 소리가 얼마나 꽉 차 있는지."""
    f = frame_rms(x, 0.05)
    return float(np.mean(f > np.max(f) * 0.1)) if len(f) else 0.0


def oneshot(x, max_length, speaker=None):
    info = {}
    x = x - np.mean(x)
    above = np.nonzero(np.abs(x) > START_GATE)[0]
    if len(above) == 0:
        raise ValueError("소리가 거의 없음")
    start = max(0, above[0] - int(0.004 * RATE))
    env = frame_rms(x[start:], 0.01)
    loud = np.nonzero(env > END_GATE)[0]
    end = start + (loud[-1] + 1) * int(0.01 * RATE) if len(loud) else len(x)
    end = min(end, len(x))
    cut = False
    if max_length and (end - start) > int(max_length * RATE):
        end = start + int(max_length * RATE)
        cut = True
    y = x[start:end].copy()
    info["trimStartMs"] = round(start / RATE * 1000)
    info["cut"] = cut
    fade_in = min(int(0.002 * RATE), len(y) // 4)
    if fade_in > 0:
        y[:fade_in] *= np.linspace(0, 1, fade_in)
    fade_out = int(min(0.08 if cut else 0.04, 0.3 * len(y) / RATE) * RATE)
    if fade_out > 1:
        y[-fade_out:] *= np.cos(np.linspace(0, np.pi / 2, fade_out)) ** 2
    info["lowShare"] = round(low_share(y), 3)
    if speaker is None:
        speaker = info["lowShare"] > LOW_SHARE_AUTO
    info["smallSpeaker"] = bool(speaker)
    if speaker:
        pad = np.zeros(int(0.25 * RATE))
        y = small_speaker(np.concatenate([pad, y, pad]))[len(pad):len(pad) + len(y)]
    y, g, gr = loud_limit(y, ONESHOT_LOUD, max_window_rms)
    info["gainDb"] = round(db(g), 1)
    info["limitDb"] = gr
    info["density"] = round(density(y), 3)
    peak_at = int(np.argmax(np.abs(y)))
    info["peakAtMs"] = round(peak_at / RATE * 1000)
    return y, info


def fft_filter(x, gain):
    """위상을 바꾸지 않는 원형 필터. gain(주파수 배열) -> 배율."""
    spec = np.fft.rfft(x)
    freqs = np.fft.rfftfreq(len(x), 1 / RATE)
    return np.fft.irfft(spec * gain(freqs), len(x))


def ramp(f, a, b):
    """주파수 a 아래 0, b 위 1 인 부드러운 계단 (가파른 필터용)."""
    t = np.clip((f - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def band_level(x, lo, hi):
    spec = np.abs(np.fft.rfft(x)) ** 2
    freqs = np.fft.rfftfreq(len(x), 1 / RATE)
    share = spec[(freqs >= lo) & (freqs < hi)].sum() / max(spec.sum(), 1e-12)
    return db(np.sqrt(np.mean(x ** 2) * share))


def rms(x):
    return float(np.sqrt(np.mean(x ** 2)))


SPEAKER_HARM_DB = -5  # 만든 배음을 원래 저음보다 이만큼 작게 섞음


def small_speaker(y):
    low = fft_filter(y, lambda f: 1 - ramp(f, 120, 170))  # 스피커가 못 내는 저음
    u = low / max(3 * rms(low), 1e-9)
    harm = np.tanh(4 * u) + 0.7 * (np.abs(u) - np.mean(np.abs(u)))  # 홀수·짝수 배음
    harm = fft_filter(harm, lambda f: ramp(f, 170, 240) * (1 - ramp(f, 1400, 2200)))  # 원래 저음은 빼고 배음만
    harm *= rms(low) / max(rms(harm), 1e-9) * 10 ** (SPEAKER_HARM_DB / 20)
    return fft_filter(y, lambda f: ramp(f, 25, 45)) + harm


def make_loop(x, speaker=False):
    info = {}
    x = x - np.mean(x)
    f = int(min(LOOP_XFADE, len(x) / RATE / 6) * RATE)
    head, tail = x[:f], x[len(x) - f:]
    t = np.linspace(0, np.pi / 2, f)
    y = x[: len(x) - f].copy()
    y[:f] = head * np.sin(t) + tail * np.cos(t)  # 이음매: 끝(tail)이 처음(head)으로 넘어감
    info["midDbBefore"] = round(band_level(y / max(float(np.sqrt(np.mean(y ** 2))), 1e-9) * LOOP_LOUD, 200, 4000), 1)
    if speaker:
        y = small_speaker(y)
    frames = frame_rms(y, 0.1)
    info["steadiness"] = round(float(np.std(frames) / max(np.mean(frames), 1e-9)), 3)  # 작을수록 고름
    y, g, gr = loud_limit(y, LOOP_LOUD, rms, loop=True)
    info["gainDb"] = round(db(g), 1)
    info["limitDb"] = gr
    local = float(np.sqrt(np.mean(np.concatenate([y[-441:], y[:441]]) ** 2)))
    info["seamJump"] = round(abs(float(y[-1] - y[0])) / max(local, 1e-9), 3)  # 이음매의 튐 (1 아래면 보통 소리 흐름 수준)
    info["midDb"] = round(band_level(y, 200, 4000), 1)  # 노트북·폰 스피커가 내는 대역의 세기
    return y, info


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    raw, out = sys.argv[1], sys.argv[2]
    with open(os.path.join(raw, "manifest.json"), encoding="utf-8") as fh:
        manifest = json.load(fh)
    spec_path = os.path.join(raw, "sounds.json")
    if not os.path.exists(spec_path):
        spec_path = os.path.join(HERE, "sounds.json")
    with open(spec_path, encoding="utf-8") as fh:
        spec = {s["name"]: s for s in json.load(fh)["sounds"]}
    os.makedirs(os.path.join(out, "ogg"), exist_ok=True)
    os.makedirs(os.path.join(out, "wav"), exist_ok=True)
    report = []
    for item in sorted(manifest["items"], key=lambda i: (list(spec).index(i["name"]) if i["name"] in spec else 99, i["variant"])):
        s = spec.get(item["name"], {})
        base = "%s_%d" % (item["name"], item["variant"])
        x = decode(os.path.join(raw, item["file"]))
        crop = (s.get("crop") or {}).get(str(item["variant"]))  # {"안": [시작 초, 끝 초]}: 고른 부분만 (예: 시동 소리가 섞인 엔진 반복)
        if crop:
            x = x[int(crop[0] * RATE):int(crop[1] * RATE)]
        if s.get("loop") or item.get("loop"):
            y, info = make_loop(x, bool(s.get("smallSpeaker")))
            info["loop"] = True
        else:
            y, info = oneshot(x, s.get("maxLength"), s.get("smallSpeaker"))
            info["loop"] = False
        ogg = os.path.join(out, "ogg", base + ".ogg")
        encode_ogg(y, ogg)
        write_wav(y, os.path.join(out, "wav", base + ".wav"))
        info.update({
            "name": item["name"], "variant": item["variant"], "model": item.get("model"), "influence": item.get("influence"),
            "sourceSeconds": round(len(x) / RATE, 2), "seconds": round(len(y) / RATE, 3),
            "oggBytes": os.path.getsize(ogg), "peakDb": round(db(np.max(np.abs(y))), 1),
            "rmsDb": round(db(np.sqrt(np.mean(y ** 2))), 1), "centroidHz": round(centroid(y)),
        })
        report.append(info)
        print("%-18s %5.2fs  %5.1f KB  peak %5.1f dB  rms %5.1f dB  %s" % (
            base, info["seconds"], info["oggBytes"] / 1024, info["peakDb"], info["rmsDb"],
            ("이음매 %.2f 고름 %.2f 중음 %.1f→%.1f dB 리미터 %.1f dB" % (info["seamJump"], info["steadiness"], info["midDbBefore"], info["midDb"], info["limitDb"])) if info["loop"] else ("앞 %dms 자름%s 리미터 %.1f dB%s" % (info["trimStartMs"], ", 길이 자름" if info["cut"] else "", info["limitDb"], ", 저음 보강" if info["smallSpeaker"] else ""))))
    with open(os.path.join(out, "report.json"), "w", encoding="utf-8") as fh:
        json.dump(report, fh, ensure_ascii=False, indent=1)
    total = sum(r["oggBytes"] for r in report)
    print("%d개, ogg 합계 %.0f KB" % (len(report), total / 1024))


if __name__ == "__main__":
    main()
