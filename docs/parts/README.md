# 부품 그림 (뽑기)

Nick 11-28: "부품 이미지 GPT로 생성", "300종 다 생성하지 말고 ... 색 필터를 덧씌워서", "애셋 크기 고려 ... 색 필터 바꿔서 애셋 사용을 줄여줘",
"아예 새로 이미지 다시 생성해서 다시 적용해볼것", "뽑기 아이콘은 캡슐 아이콘 말고 적당한 아이콘 알아서 생각해서 생성".

## 부품 180종 = 모양 30개 × 색

- `raw/<종류>_<1~5>.png`: GPT(ChatGPT 앱)가 그린 원본. 종류마다 모양 5개 (일반 1·2, 희귀 3, 영웅 4, 전설 5).
  열쇠 색으로 그림: 금속 회색, 칠 빨강(#FF0000), 빛 초록(#00FF00), 바탕 파랑(#0000FF). 글은 `prompts.txt`.
- `make_icons.py raw <출력 폴더>`: 바탕을 빼고 금속·칠·빛 3층(흑백+알파)으로 나눠 종류마다 `parts_<종류>.png` 한 장
  (1024×1024, 256 칸 4×4, 칸 번호 = (모양-1)×3 + 층).
- 게임(`src/client/PartIcon.luau`)은 같은 자리에 ImageLabel 3장을 겹쳐 금속 = 흰색(조금 Accent), 칠 = Main, 빛 = Glow 로 칠함.
  부품마다 색(`src/shared/Catalog.luau` 의 Look)만 달라서 그림 6장으로 180종을 그림.

## 뽑기 그림

- `gacha_icon.png` (512×512, 투명 바탕): 부품이 삐져나온 금색 우주 보급 상자. 뽑기 버튼·뽑기 칸·결과 연출에 씀.
  원본 `raw/gacha_icon_1.png` (바탕 자홍 #FF00FF, 글은 `gacha_icon_prompt.txt`), `key_icon.py raw/gacha_icon_1.png gacha_icon.png` 로 바탕을 뺌.

## 희귀도 후광 빛 (모양대로 빛남)

Nick 12-09: "어깨 위에 보이는 아이템 희귀도를 아이템 이미지로 변경하고 주변 글로우 효과는 아이템 형태대로".

- 머리 뒤 후광(`src/client/HaloFx.luau`)은 위 부품 그림 3층을 그대로 쓰고, 그 뒤에 모양을 따라 퍼지는 빛을 희귀도 색으로 깜.
- `halo_glow.png` (640×768, 칸 128, 투명 바탕 흰색): `make_glow.py . halo_glow.png` 로 만듦. 부품 그림의 금속 층 알파(= 모양 전체)를
  칸 가운데에 줄여 넣고(칸 = 아이콘 칸의 1.6배 넓이) 조금 넓힌 뒤 흐림. 가로 = 모양 1~5, 세로 = 종류(engine, heat, fuel, sail, nav, core).
- 게임은 이 그림을 `ImageColor3` 로 희귀도 색 칠함 (`Config.Halo.GlowImage`·`GlowTile`·`GlowCanvas`). 부품 그림을 바꾸면 다시 만들고 올림.

## 슬롯 그림 (뽑기 슬롯머신)

Nick 12-09: "뽑기 화면 슬롯형태로 바꾸고 외곽선 하얀 까만 실루엣만 보이다가 얻게 되면 화려한 효과 주면서 어떤 부품인지 보여줄것",
"희귀도가 높을수록 더 큰 화려한 효과".

- `slot_art.png` (1024×1024, 170 칸 6×6, 투명 바탕): 칸 0~29 = 부품 모양 30개의 실루엣 (속 까만색, 둘레 하얀 선),
  칸 번호 = 종류 순서(엔진·방열판·연료탱크·솔라 세일·항법컴퓨터·코어) × 5 + 모양 - 1.
  칸 30~34 = 효과 그림 (빛 번짐·별·빛줄기·빛 꼬리·폭발).
- `make_slot_art.py <parts 폴더> <출력>`: `parts_<종류>.png` 의 금속 층 알파로 실루엣을 만듦 (둥근 붓으로 둘레를 넓혀 하얀 선,
  안쪽 작은 구멍은 메움). 효과 그림도 같이 그림. 이 폴더에서 `python3 make_slot_art.py . slot_art.png`.
- 12-09 게임 계정(AnchorWorks99)에 올림: `rbxassetid://129550077397581` (Nick 결정 카드 "올리기"). 다시 만들면 새로 올리고
  `Catalog.SlotArt` 를 바꿈.
- 게임(`src/client/GachaSlot.luau`)은 `Catalog.SlotArt` 가 비어 있으면 종류 그림(`IconImages`) 금속 층을 까맣게 칠하고
  하얗게 칠한 4장을 살짝 비껴 깔아 둘레를 만듦. 그것도 없으면 PartIcon 의 실루엣 모드, 효과는 Frame.

## 올린 Id

`Catalog.IconImages` (종류마다 하나), `Catalog.GachaIcon`, `Catalog.SlotArt` (슬롯 그림). 비어 있으면 예전처럼 Frame 으로 그림.
`Config.Halo.GlowImage` = `halo_glow.png` (12-09 게임 주인 계정으로 올림, rbxassetid://73494999931003). 비우면 둥근 빛 여러 장으로 그림.
