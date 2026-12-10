"""docs/sky/ids.json (올린 하늘 그림의 Roblox 그림 Id) -> src/shared/AirSkies.luau 의 그림 표.

    python3 docs/sky/fill_ids.py            # 표를 다시 씀
    python3 docs/sky/fill_ids.py --check    # 표가 ids.json 과 같은지만 봄 (다르면 종료 코드 1)

그림을 다시 올리면 ids.json 의 Id 만 고치고 이 스크립트를 돌립니다 (손으로 옮겨 적지 않음).
ids.json: skies["<행성>_<단계>"] = {side_a, side_b, up, dn} (make_faces.py 가 만든 파일 이름과 같은 조각)."""
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
TARGET = os.path.join(ROOT, "src", "shared", "AirSkies.luau")
BEGIN = "-- BEGIN SKIES (docs/sky/fill_ids.py 가 이 사이를 다시 씀)\n"
END = "-- END SKIES\n"
PLANETS = ["lava", "ice", "jungle", "desert", "crystal", "ocean"]
STAGES = 4
PARTS = ["side_a", "side_b", "up", "dn"]


def table(skies):
    lines = ["local SKIES: { [string]: { Faces } } = {\n"]
    for planet in PLANETS:
        lines.append("\t%s = {\n" % planet)
        for stage in range(1, STAGES + 1):
            ids = skies["%s_%d" % (planet, stage)]
            for part in PARTS:
                if not re.fullmatch(r"\d{8,20}", ids[part]):
                    raise SystemExit("%s_%d %s: 그림 Id 가 숫자가 아님 (%r)" % (planet, stage, part, ids[part]))
            lines.append("\t\tfaces(%s),\n" % ", ".join('"%s"' % ids[part] for part in PARTS))
        lines.append("\t},\n")
    lines.append("}\n")
    return "".join(lines)


def main():
    with open(os.path.join(HERE, "ids.json"), encoding="utf-8") as f:
        skies = json.load(f)["skies"]
    want = sorted("%s_%d" % (p, s) for p in PLANETS for s in range(1, STAGES + 1))
    if sorted(skies) != want:
        raise SystemExit("ids.json 의 하늘이 행성 6 x 단계 4 와 다름: %s" % sorted(set(skies) ^ set(want)))
    with open(TARGET, encoding="utf-8") as f:
        source = f.read()
    if source.count(BEGIN) != 1 or source.count(END) != 1:
        raise SystemExit("AirSkies.luau 에 BEGIN SKIES / END SKIES 줄이 하나씩 있어야 함")
    head, rest = source.split(BEGIN)
    _, tail = rest.split(END)
    filled = head + BEGIN + table(skies) + END + tail
    if "--check" in sys.argv[1:]:
        print("같음" if filled == source else "다름: fill_ids.py 를 돌려야 함")
        return 0 if filled == source else 1
    with open(TARGET, "w", encoding="utf-8") as f:
        f.write(filled)
    print("AirSkies.luau 그림 표를 다시 씀 (하늘 %d개, 그림 %d장)" % (len(skies), len(skies) * len(PARTS)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
