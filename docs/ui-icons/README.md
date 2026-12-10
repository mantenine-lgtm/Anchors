# 화면(UI) 아이콘

Nick 12-09: "UI 아이콘 등이 너무 단순함, 좀 더 깔끔한 UI 이미지들로 변경", "UI에 추가가 필요한 이미지 생성은 지피티 통해서 진행".

- `raw/ui_<이름>.png`: GPT(맥 ChatGPT 앱)가 그린 원본 16장 (1024×1024, 투명 바탕, 네온 우주·카툰 느낌).
  `ui_planet_radar.png` 는 12-10 에 새로 그림 (레이더 화면 + 보라 행성, 예전 `ui_slingshot.png` 자리).
- `make_atlas.py raw <출력 폴더> 256 8`: 그림을 꼭 맞게 잘라 칸 가운데에 두고 한 장으로 모음
  → `rofly_ui_icons.png` (1024×1024, 256 칸 4×4, 256색으로 줄여 약 186KB: 폰 사양).
  256색으로 줄이기: Pillow `Image.open(그림).quantize(colors=256, method=Image.Quantize.FASTOCTREE).save(그림, optimize=True)`.
- 칸 번호 = 줄 × 4 + 열, 순서는 `src/client/UiIcons.luau` 의 `Cells` 와 같음:
  0 코인 · 1 티켓 · 2 구원 연료 · 3 터보 엔진 · 4 행성 레이더 (12-10, 예전 중력 새총) · 5 웜홀 · 6 황금 항로 · 7 공명 코어 ·
  8 시점(카메라) · 9 감사(하트) · 10 로켓(탑승·발사) · 11 화살표(예비, 미션 화살표는 검사기가 막대 색을 읽어서 안 바꿈) ·
  12 최고 기록(트로피) · 13 미션왕 · 14 구원자 · 15 영웅.
- 올린 그림: `UiIcons.Image` = rbxassetid://139824934271251 "ROFLY UI Icons 2" (게임 주인 AnchorWorks99, 12-10) = 이 폴더의 `rofly_ui_icons.png` (칸 4 = 행성 레이더).
  그 전 12-09 판(칸 4 = 중력 새총 그림)은 rbxassetid://86108022233026.
  비우면("") 아이콘 없이 예전 모습(글자·도형) 그대로.
- 새 아이콘을 더하면: GPT 로 그린 뒤 `NAMES`·`Cells` 에 같은 순서로 넣고 아틀라스를 다시 만들어 올림 (칸이 모자라면 새 장).
