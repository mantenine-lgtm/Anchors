# UI 틀 그림 (Nick 12-09)

요청: "발사 바 라던지 부품칸이라던지 전체적인 UI UX의 이미지를 변경" → 고른 방향: "색은 깔끔하고 어두운 색 유지, 다만 UI/UX 디자인만 깔끔하고 세련되게".
그림은 GPT(맥 ChatGPT 앱, Nick 규칙 "UI에 추가가 필요한 이미지 생성은 지피티 통해서")가 그린 미니멀 다크 글래스 6장 (raw/kit4_*.png).

- `make_skin.py raw <출력 폴더>` → `rofly_ui_skin.png` (256x256 RGBA 약 17KB, 게임에 올린 그림) + `skin_pieces.luau` (src/client/UiSkin.luau 의 UiSkin.Pieces 표).
- 판·게이지 홈 = 판 색을 뺀 덧칠(테두리 헤어라인·위 광), 버튼·부품 칸·게이지 채움 = 흰 빛/검은 그림자만 → 게임의 판·희귀도·켜짐 색 그대로.
- 작은 칸(모서리 6)에서도 선이 1px 넘게 보이게 밝은 선만 안쪽으로 두껍게 (`grow`). 바늘은 위 화살촉만 잘라 막대 양 끝 촉으로.
- 게임 코드: src/client/UiSkin.luau (Image 가 "" 면 예전 화면 그대로), Ui.panel·Ui.bar·Ui.button, BuildUi 칸, Hud 발사 게이지.
- 올린 그림: `rbxassetid://79553309291408` "ROFLY UI Skin" (게임 주인 AnchorWorks99, 12-09 Nick 결정 카드 "이대로 적용", Open Cloud, 승인됨). 그림을 바꾸면 새로 올려 UiSkin.Image 를 바꿈.
