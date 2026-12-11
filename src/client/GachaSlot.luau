-- 뽑기 슬롯 (Nick 12-09 "뽑기 화면 슬롯형태로 바꾸고 외곽선 하얀 까만 실루엣만 보이다가 얻게 되면 화려한 효과 주면서
-- 어떤 부품인지 보여줄것, 화려하게 부품이 등장할 수 있도록 해줘", "희귀도가 높을수록 더 큰 화려한 효과").
-- 2차 (Nick 12-09): "슬롯머신 이미지는 빼고 세로 줄만 양옆에 있고 위아래 아이템의 실루엣도 살짝 보이게 해서 슬롯이 돌아가게",
-- "하나의 실루엣이 결정되고 퍼센트 연출이 팍팍 터지면서 1/n 확률인지 표기", "1/xxxxxxxx 식으로 숫자가 타탁타탁 올라가면서
-- 단계별로 럭키 한번 뜨면 1/xxx 럭키 한번 더 뜨면 1/xxxxxxxx ... 이쪽에 공을 많이 들여서 더 극적으로".
-- 뽑기 결과 화면(GachaUi 의 결과 판)에서 1회는 큰 릴 하나, 10회는 작은 릴 11개(6 + 5). 판 그림은 없고 릴 양옆에 세로 빛줄
-- 두 개만. 릴 창 위아래로 이웃 실루엣이 흐리게 살짝 보임(가운데에서 멀수록 옅고, 창 끝으로 갈수록 투명).
-- 릴에는 고른 종류의 부품 모양들이 하얀 외곽선 · 까만 실루엣으로만 돌다가, 서버가 뽑은 부품 모양에서 멈춤.
-- 멈추면 LUCKY 사다리: 릴 위 숫자 1/N 이 1/1 부터 타탁타탁 오름(일반 범위). 고급 이상이면 'LUCKY!' 가 꽝 박히며 % 가 터지고
-- 숫자가 다음 단계의 가장 작은 1/N 으로 뜀(부품마다의 1/N 표 Config.Gacha.OneIn) → 다시 오름.
-- 3차 (Nick 12-11 희귀도 7단계 + "부품 슬롯 당첨시 레어도부터 당첨 이펙트 더 화려하게", "아이템 숫자 올라가는것도 좀 더 천천히",
-- "각 단계별 아이템 당첨 이펙트 화려하게 넣어줘야 더 뽑고싶은 마음이 들지"):
-- LUCKY 는 일반 0번 · 고급 1 · 희귀 2 · 초희귀 3 · 영웅 4 · 신화 5 · 전설 6번, 단계마다 글자·숫자가 커지고 줄·외곽선이 그 레어도
-- 색으로 물듦, 초희귀부터 둘레가 어두워지고 영웅부터 화면이 흔들림. 숫자는 전보다 천천히 오름 (LADDER 표, 약 1.7배).
-- 끝 숫자 = 그 부품의 1/N (Gacha.oneIn). 숫자가 서면 번쩍 터지며 실루엣이 벗겨지고 색이 든 부품 그림이 튀어나옴.
-- 공개 효과는 단계마다 하나씩 더해짐 (FX 표): 고급 = 레어도 도장('고급!') · 희귀 = 빛기둥·색종이·번쩍임 · 초희귀 = 카드 둘레를
-- 도는 별 · 영웅 = 빛기둥 세 줄·판 둘레 빛 · 신화 = 폭죽·폭발 별 · 전설 = 금빛 비·테두리 반짝임. 10회는 영웅부터 띠 글자('영웅!').
-- 그림은 한 장 (Catalog.SlotArt: 실루엣 + 빛·별·빛살·불똥·폭발 별, docs/parts/make_slot_art.py). Id 가 비어 있으면
-- 실루엣은 부품 그림(Catalog.IconImages)의 금속 층을 까맣게(몸통) + 하얗게 네 번 어긋나게(외곽선) 겹쳐 그리고, 빛은 Frame 으로.
-- 폰 사양: 릴마다 실루엣 3장을 돌려 씀(가운데를 지나 아래로 나간 장은 위로 올려 모양만 바꿈), 효과 조각은 다 쓰면 지움,
-- 한꺼번에 떠 있는 터짐 조각(% 글자 포함)은 POP_BUDGET 개까지, 어둠·띠 글자는 판에 하나씩. 흐려지는 이웃은 그림마다
-- UIGradient 하나의 Offset 만 옮김(새 객체 없음).
-- 연출 중 화면을 누르면 바로 모두 멈추고 끝 숫자로 열림. 뽑기 창 왼쪽 칸에도 작은 릴 하나가 천천히 돎 (GachaSlot.idle).
-- 층 돌파 뽑기(Nick 12-11, client/AirGacha)도 이 연출을 씀: 판 없이 투명한 층에 작은 릴 6개 한 줄 (opts.top), 누르는 칸 없음
-- (opts.noSkip: 아래 화면을 막지 않게), 둘레 어둠·판 둘레 빛·판 번쩍임은 판 대신 화면 전체에 (opts.screen).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Catalog = require(Shared:WaitForChild("Catalog"))
local Config = require(Shared:WaitForChild("Config"))
local Gacha = require(Shared:WaitForChild("Gacha"))
local Lang = require(Shared:WaitForChild("Lang"))
local Traits = require(Shared:WaitForChild("Traits"))

local BuildUi = require(script.Parent:WaitForChild("BuildUi"))
local PartIcon = require(script.Parent:WaitForChild("PartIcon"))
local State = require(script.Parent:WaitForChild("State"))
local Ui = require(script.Parent:WaitForChild("Ui"))

local GachaSlot = {}

local C = Ui.Colors
local RARITY_NAMES = Config.Parts.RarityNames
local GOLD = Color3.fromRGB(255, 200, 60)
local DARK = Color3.fromRGB(10, 12, 20)
local INK = Color3.fromRGB(0, 0, 0) -- 실루엣 몸통
local WHITE = Color3.new(1, 1, 1) -- 실루엣 외곽선
local LINE_COLOR = Color3.fromRGB(226, 220, 255) -- 릴 양옆 세로 줄 (LUCKY 마다 그 레어도 색으로)
local BACK_LIGHT = Color3.fromRGB(92, 104, 190) -- 가운데 실루엣 뒤 은은한 빛 (까만 몸통이 어두운 판에서도 보이게)
local ART_ORDER = { engine = 0, heat = 1, fuel = 2, sail = 3, nav = 4, core = 5 } -- 슬롯 그림 칸의 종류 차례
-- 슬롯 그림의 빛 칸: 실루엣 칸(종류 6 × 모양 Catalog.Shapes) 바로 뒤에 이 차례로. Catalog.SlotSprites 가 있으면 거기 적힌 자리·크기
local SPRITE_ORDER = { Glow = 0, Star = 1, Rays = 2, Streak = 3, Burst = 4 }
local TIER = Config.Parts.Tier
local CONFETTI = { GOLD, C.Pink, C.Cyan, C.Green, WHITE }

-- 배치 (GachaUi 결과 판 900x610 안의 픽셀). 결과 판 위쪽 0~68 은 제목·개수, 아래 486~ 는 축하·지금 부품·확인 버튼
local BIG = {
	cell = { 300, 152, 300, 328 }, -- x, y, 너비, 높이 (멈추면 그 자리에서 결과 카드가 됨)
	window = { 20, 6, 260, 232 }, -- 칸 안 릴 창
	shadow = 128, -- 실루엣 한 변
	pitch = 138, -- 릴에서 실루엣 사이 거리 (창 위아래로 이웃이 조금 보임)
	icon = 150, -- 공개된 부품 그림
	speed = 12, -- 다 빨라졌을 때 1초에 지나가는 칸
	line = 3, -- 양옆 세로 줄 두께
	lineGap = 12, -- 창 끝에서 줄까지
	lineOver = 16, -- 줄이 창 위아래로 더 나간 길이
	glow = true, -- 줄 뒤 번진 빛
	counterY = -58, -- 1/N 숫자 가운데 (칸 위쪽 끝 기준, 칸 위)
	counterWidth = 620,
	percentY = -18, -- 그 아래 작은 % 글자
}
local TEN = {
	cellW = 128,
	cellH = 172,
	gap = 12,
	perRow = 6,
	top = 74,
	window = { 8, 20, 112, 96 },
	shadow = 54,
	pitch = 58,
	icon = 66,
	speed = 16,
	line = 2,
	lineGap = 4,
	lineOver = 6,
	glow = false,
	counterY = 10, -- 칸 맨 위 (창 위)
	counterWidth = 124,
}
local POOL = 3 -- 릴 하나에 돌려 쓰는 실루엣 수 (창 높이 + 늘인 실루엣 < 칸 거리 × 3 이라 창에 많아야 3장)
local STRETCH = 0.4 -- 다 빨라졌을 때 실루엣을 위아래로 늘이는 정도 (흐릿하게)
local NEIGHBOR_DIM = 0.45 -- 가운데에서 한 칸 떨어진 이웃 실루엣은 이만큼 옅게
local FADE_PART = 0.4 -- 창 끝에서 실루엣 높이의 이만큼 안쪽까지 서서히 투명해짐
local FADE_TOP = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(FADE_PART, 0),
	NumberSequenceKeypoint.new(1, 0),
})
local FADE_BOTTOM = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0),
	NumberSequenceKeypoint.new(1 - FADE_PART, 0),
	NumberSequenceKeypoint.new(1, 1),
})
local LINE_FADE = NumberSequence.new({ -- 세로 줄: 가운데가 진하고 위아래 끝은 사라짐
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(0.2, 0.3),
	NumberSequenceKeypoint.new(0.5, 0),
	NumberSequenceKeypoint.new(0.8, 0.3),
	NumberSequenceKeypoint.new(1, 1),
})
local LINE_SHADE = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(150, 150, 150)),
	ColorSequenceKeypoint.new(0.5, WHITE),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(150, 150, 150)),
})

-- 시간 (초)
local SPIN_AT = 0.2 -- 판이 열린 뒤 릴이 돌기 시작
local ACCEL = 0.25 -- 다 빨라질 때까지
local CRUISE = 0.55 -- 1회: 다 빨라진 뒤 멈추기 시작할 때까지
local CRUISE_TEN = 0.35 -- 10회: 첫 릴이 멈추기 시작할 때까지
local WAVE = 0.03 -- 10회: 릴마다 도는 시작을 이만큼 늦춤 (물결처럼)
local STAGGER = 0.13 -- 10회: 릴이 차례로 멈추기 시작하는 간격
local OVER = 0.1 -- 멈출 때 칸을 조금 지나쳤다가 돌아옴 (칸 단위)
local SETTLE = 0.16 -- 지나친 만큼 돌아오는 시간
local TICK_GAP = 0.05 -- 딸깍 소리의 최소 간격
local TICK_SPEED = 10 -- 이보다 느리게 돌 때 칸이 가운데를 지나면 딸깍
local SKIP_FINISH = 0.35
local SCREEN_FLASH = 0.6 -- 투명한 층(opts.screen)이면 판 번쩍임 대신 화면 전체가 이 배만큼 옅게 번쩍임
local SCREEN_DARK = 0.8 -- 같은 때 둘레 어둠도 화면 전체에 이 배만큼
local POP_BUDGET = 200 -- 한꺼번에 떠 있는 터짐 조각(반짝이·불똥·색종이·% 글자) 상한: 10회에 높은 레어도가 몰려도 폰에서 가볍게
local POP_LIFE = 1.4 -- 터짐 조각이 떠 있는 시간 (색종이가 가장 김)
local POP_MIN = 0.2 -- 상한에 걸려도 이만큼은 터짐
local POP_BUDGET_FULL_TEN = POP_BUDGET - 30 -- 큰 무대 10회: 화면 쪽 조각(덮개·빛기둥·둘레 빛·번쩍)이 더 떠 있어 터짐 조각 상한을 줄임 (폰 사양)
-- 레어도별 (일반 · 고급 · 희귀 · 초희귀 · 영웅 · 신화 · 전설): 멈추는 데 걸리는 시간. 뜸은 멈춘 뒤 LUCKY 사다리가 들임
local DECEL = { 0.8, 0.82, 0.85, 0.88, 0.9, 0.95, 1.0 }
local DECEL_TEN = { 0.45, 0.47, 0.5, 0.52, 0.55, 0.58, 0.6 }
-- LUCKY 사다리 (멈춘 뒤): count = 1/1 부터 일반 범위를 세는 시간, 단계(1 고급 … 6 전설)마다 slam = LUCKY 가 박히고
-- 숫자가 다음 단계로 뛴 뒤 숨, climb = 그 범위에서 숫자가 오르는 시간, ticks = 그동안 숫자가 바뀌는 횟수(단계 0~6).
-- Nick 12-11 "아이템 숫자 올라가는것도 좀 더 천천히 올라가게": 숫자 한 번에 약 0.1초 (전에는 count 0.55 · climb 0.45~0.7, 약 0.05초).
-- 1회 확인 버튼까지 어림: 일반 4초 · 고급 5 · 희귀 6.5 · 초희귀 8 · 영웅 9.5 · 신화 11 · 전설 13초 (누르면 바로 멈춤)
local LADDER = { count = 1.0, slam = { 0.3, 0.32, 0.35, 0.38, 0.42, 0.5 }, climb = { 0.8, 0.85, 0.9, 1.0, 1.1, 1.25 }, ticks = { 10, 10, 10, 11, 11, 12, 13 } }
local LADDER_TEN = { count = 0.45, slam = { 0.12, 0.13, 0.14, 0.16, 0.18, 0.2 }, climb = { 0.4, 0.42, 0.45, 0.5, 0.55, 0.6 }, ticks = { 5, 5, 5, 5, 6, 6, 7 } }
local LOCK = { 0.12, 0.16, 0.2, 0.24, 0.28, 0.32, 0.35 } -- 끝 숫자에 선 뒤 공개까지 (레어도별)
local LOCK_TEN = { 0.05, 0.06, 0.08, 0.1, 0.12, 0.15, 0.18 }
local FINISH = { 0.55, 0.6, 0.7, 0.8, 0.95, 1.1, 1.3 } -- 마지막 공개 뒤 확인 버튼까지 (가장 높은 레어도별. 도장·폭죽이 보일 틈)
local FINISH_TEN = { 0.45, 0.48, 0.5, 0.55, 0.6, 0.7, 0.8 }
local COUNTER_SIZE = { 44, 47, 50, 54, 58, 62, 68 } -- 1회 숫자 글자 크기 (LUCKY 단계마다 커짐)
local DARK_STAGE = { 0, 0, 0.2, 0.35, 0.48, 0.6 } -- LUCKY 단계마다 둘레가 어두워지는 정도 (1회. 초희귀부터)
local DARK_STAGE_TEN = { 0, 0, 0.12, 0.22, 0.32, 0.42 }
local LUCKY_TILT = { -9, 7, -5, 8, -6, 4 } -- 1회 LUCKY 글자 기울기 (단계마다 번갈아)
-- 공개 효과 (레어도가 높을수록 큼, 일반부터 전설까지 일곱 줄). rings 빛 고리 · sparks 반짝이 · streaks 불똥 · confetti 색종이 ·
-- twinkles 둘레에 반짝이는 별 · rays 뒤에 도는 빛살 겹 수 · burst 폭발 별 · flash 판 전체 번쩍임 세기 · shake 흔들림(px) ·
-- banner 띠 글자(10회, 그 레어도 이름: 1회는 도장이 알려 줌).
-- 단계마다 하나씩 더해지는 효과 (Nick 12-11 "각 단계별 아이템 당첨 이펙트 화려하게"): stamp 레어도 도장 글자 크기('희귀!') ·
-- pillars 카드 뒤에 솟는 빛기둥 수 · orbit 카드 둘레를 도는 별 수 · edge 판 둘레가 레어도 색으로 빛나는 세기 ·
-- fireworks 판 여기저기 터지는 폭죽 수 · rain 위에서 쏟아지는 금빛 조각 수 · shimmer 카드 테두리가 반짝임.
-- 터짐 조각(sparks·streaks·confetti·fireworks·rain)은 POP_BUDGET 안에서만 (폰 사양)
local FX = {
	{ rings = 1, sparks = 10, streaks = 0, confetti = 0, twinkles = 0, rays = 0, burst = false, flash = 0, shake = 0 },
	{ rings = 2, sparks = 16, streaks = 6, confetti = 0, twinkles = 2, rays = 1, burst = false, flash = 0, shake = 0, stamp = 34 },
	{ rings = 3, sparks = 22, streaks = 10, confetti = 16, twinkles = 4, rays = 1, burst = false, flash = 0.3, shake = 3, stamp = 40, pillars = 1 },
	{ rings = 3, sparks = 26, streaks = 12, confetti = 22, twinkles = 5, rays = 1, burst = false, flash = 0.4, shake = 4, stamp = 44, pillars = 1, orbit = 3 },
	{ rings = 4, sparks = 30, streaks = 14, confetti = 30, twinkles = 6, rays = 2, burst = false, flash = 0.55, shake = 6, stamp = 50, pillars = 3, orbit = 4, edge = 0.6 },
	{ rings = 4, sparks = 34, streaks = 16, confetti = 36, twinkles = 7, rays = 2, burst = true, flash = 0.7, shake = 8, stamp = 56, pillars = 3, orbit = 5, edge = 0.8, fireworks = 3 },
	{ rings = 5, sparks = 38, streaks = 18, confetti = 44, twinkles = 8, rays = 3, burst = true, flash = 0.9, shake = 11, stamp = 64, pillars = 5, orbit = 6, edge = 1, fireworks = 5, rain = 36, shimmer = true },
}
local FX_TEN = {
	{ rings = 1, sparks = 4, streaks = 0, confetti = 0, twinkles = 0, rays = 0, burst = false, flash = 0, shake = 0 },
	{ rings = 1, sparks = 6, streaks = 2, confetti = 0, twinkles = 0, rays = 1, burst = false, flash = 0, shake = 0 },
	{ rings = 2, sparks = 8, streaks = 4, confetti = 6, twinkles = 2, rays = 1, burst = false, flash = 0, shake = 0, pillars = 1 },
	{ rings = 2, sparks = 10, streaks = 5, confetti = 8, twinkles = 2, rays = 1, burst = false, flash = 0, shake = 2, pillars = 1, orbit = 2 },
	{ rings = 2, sparks = 12, streaks = 6, confetti = 12, twinkles = 3, rays = 1, burst = false, flash = 0.25, shake = 3, pillars = 1, orbit = 3, edge = 0.5, banner = true },
	{ rings = 3, sparks = 15, streaks = 8, confetti = 18, twinkles = 4, rays = 2, burst = true, flash = 0.45, shake = 5, pillars = 1, orbit = 3, edge = 0.7, fireworks = 2, banner = true },
	{ rings = 3, sparks = 16, streaks = 8, confetti = 20, twinkles = 4, rays = 2, burst = true, flash = 0.6, shake = 7, pillars = 1, orbit = 3, edge = 1, fireworks = 3, rain = 16, shimmer = true, banner = true },
}
-- 레어도 도장·띠 글자 (공개 때): 일반은 없음
local TIER_SHOUT = { "", "고급!", "희귀!", "초희귀!", "영웅!", "신화!", "전설!" }
local FIREWORK_SPARKS = 10 -- 폭죽 하나의 반짝이 수 (10회는 6)

-- 4차 큰 무대 (Nick 12-11 참고 영상 + "이 동영상처럼 뽑기 이펙트 크게 해줄것"): play 의 opts.full 이 참이면 (뽑기 창 결과만 켬)
-- 판 그림 없이 화면 전체가 무대. 영상에서 크게 느껴지는 것을 우리 그림·문구로 옮김:
--  ① 화면 전체가 어두워지고 LUCKY 마다 더 까매짐 (STAGE.veil) ② 위쪽 가운데 거대한 1/N 숫자 + 그 아래 단계 문구 (STAGE.caption, ROFLY 길:
--  럭키 → 이륙 → 궤도 → 달 → 태양계 → 폭발권 탈출) ③ 1회는 멈춘 실루엣을 화면보다 크게 당겨 보다가 LUCKY 마다 뒤로 빠짐 (STAGE.close)
--  ④ LUCKY 마다 화면 전체가 그 레어도 색으로 물들고(wash) 초희귀부터 화면 둘레가 빛남(edge)·흔들림 ⑤ 공개 때 화면 전체 번쩍 +
--  화면 위아래를 꿰는 빛기둥 (희귀부터) ⑥ 공개 뒤 화면 가득 별·조각이 쏟아짐 (희귀부터, 터짐 조각 상한 안).
-- 무대는 결과 판(layer)의 형제 둘: 뒤 = 덮개(누르면 바로 멈춤)·물듦·둘레 빛·당겨 본 실루엣·빛기둥, 앞 = 번쩍·쏟아지는 조각.
-- layer 는 화면 가운데에 있어야 함 (GachaUi 결과 판). opts.full 이 없으면 (대기권 뽑기 등) 예전 그대로.
local STAGE = {
	veilOpen = 0.24, -- 화면 덮개 투명도 (낮을수록 까맘): 열릴 때. 뒤 화면 글자가 숫자와 겹쳐 보이지 않을 만큼
	veilLand = 0.17, -- 릴이 멈출 때
	veilLucky = { 0.12, 0.09, 0.065, 0.045, 0.03, 0.015 }, -- LUCKY 단계(1 고급 … 6 전설)마다
	veilSettle = 0.2, -- 모두 열린 뒤
	counter = { 66, 72, 78, 84, 90, 96, 100 }, -- 1회 1/N 숫자 글자 (단계마다 커짐, TextSize 상한 100)
	counterTen = { 48, 52, 57, 62, 67, 72, 78 }, -- 10회 위쪽 '가장 좋은' 1/N
	caption = { 36, 40, 44, 48, 52, 58 }, -- 단계 문구 글자
	captionTen = { 26, 28, 31, 34, 37, 41 },
	captionTilt = { -4, 3, -3, 4, -2, 0 },
	closeFrom = 1.7, -- 당겨 보기: 실루엣 높이 = 릴 창 높이 × (closeFrom + closePer × 남은 LUCKY 수). 전설 첫 LUCKY 약 800 (화면보다 큼)
	closePer = 0.25,
	wash = { 0.55, 0.5, 0.45, 0.4, 0.34, 0.28 }, -- LUCKY 때 화면이 그 색으로 물드는 시작 투명도
	washTen = 0.65,
	flashLucky = { 0, 0, 0, 0.45, 0.55, 0.7 }, -- LUCKY 때 하얀 번쩍 (영웅부터)
	edge = { 0, 0, 0.55, 0.45, 0.35, 0.25 }, -- 화면 둘레 빛 (초희귀부터, 투명도. 낮을수록 진함)
	edgeWidth = 170,
	shakeLucky = { 0, 0, 3, 5, 7, 9 },
	flash = { 0.2, 0.35, 0.6, 0.7, 0.8, 0.9, 1 }, -- 공개 때 화면 전체 번쩍 (레어도별)
	beams = { 0, 0, 1, 1, 3, 3, 5 }, -- 공개 때 화면 위아래를 꿰는 빛기둥 수
	beamWidth = { 0, 0, 70, 84, 104, 124, 150 },
	shower = { 0, 0, 16, 24, 34, 46, 64 }, -- 공개 뒤 화면 가득 떨어지는 별·조각 (터짐 조각 상한 안)
	showerTen = 0.5, -- 10회는 칸 11개 효과가 같이 떠 있어 절반 (폰 사양: 10회 모두 전설 GUI 수 한도 안에 여유)
	shakeReveal = { 0, 0, 5, 6, 9, 12, 16 },
	stampScale = 1.5, -- 공개 때 레어도 도장 글자 (1회)
	burstSize = 2.7, -- 공개 효과 거리 배율 (예전 2.2)
	tenTop = 132, -- 10회 칸 줄 위 끝 (위에 숫자·문구 자리, 예전 74)
	tenCounterY = 40, -- 10회 위쪽 숫자 가운데 (결과 판 기준)
	tenCaptionY = 96,
	captionY = 130, -- 1회 문구 가운데
	bannerY = 310, -- 10회 띠 글자 (두 줄 사이)
}
-- 단계 문구 (LUCKY 1 고급 … 6 전설): ROFLY 로켓 길을 따라 올라감
local CAPTION = { "럭키!", "이륙 럭키!", "궤도 럭키!", "달 럭키!", "태양계 럭키!", "폭발권 탈출!" }
-- 1회 큰 무대 릴 (BIG 보다 큼): 1/N 숫자는 결과 판 위쪽 끝 가까이 (판 y 56), 공개 뒤 '레어도 · 확률' 줄은 문구 자리
local BIG_FULL = {
	cell = { 265, 148, 370, 350 },
	window = { 25, 4, 320, 256 },
	shadow = 188,
	pitch = 206,
	icon = 184,
	speed = 12,
	line = 4,
	lineGap = 14,
	lineOver = 22,
	glow = true,
	counterY = -104, -- 결과 판 y 44
	counterWidth = 880,
	counterHeight = 108,
	percentY = STAGE.captionY - 148,
}
-- 큰 무대 공개 효과: 판 번쩍·판 둘레 빛·판 안 빛기둥 대신 화면 전체 번쩍·둘레 빛·빛기둥, 도장은 크게
local function fullFx(list: { any }, one: boolean): { any }
	local out = {}
	for i, row in ipairs(list) do
		local copy = table.clone(row)
		copy.flash = 0
		copy.edge = nil
		copy.rain = nil -- 판 안 금빛 비 대신 화면 가득 쏟아지는 조각 (shower)
		if one then
			copy.pillars = nil -- 10회는 칸마다 작은 빛기둥 그대로 (가장 좋은 칸에 화면 빛기둥이 더해짐)
			if copy.stamp then
				copy.stamp = math.floor(copy.stamp * STAGE.stampScale + 0.5)
			end
		end
		out[i] = copy
	end
	return out
end
local FX_FULL = fullFx(FX, true)
local FX_TEN_FULL = fullFx(FX_TEN, false)

-- 층 (결과 판의 자식끼리): 판 → 어둡게 → 뒤 빛 → 릴 칸(공개되면 결과 카드, 1/N 숫자 포함) → 앞 효과 → LUCKY·띠 글자 → 건너뛰기 버튼
local Z_DARK = 2
local Z_BACK = 3
local Z_CELL = 4
local Z_FRONT = 6
local Z_BANNER = 7
local Z_SKIP = 8

local rng = Random.new()
local active: any = nil -- 지금 연출 (하나만)
local idleReel: any = nil -- 뽑기 창 왼쪽 작은 릴
local lastTick = 0
local ranges: { { number } }? = nil -- 레어도별 1/N 범위 (표대로, 처음 쓸 때 셈)
local stageShow: any = nil -- 큰 무대를 깐 연출 (무대는 결과 판 밖이라 연출이 끝나면 따로 치움)

-- ------------------------------------------------------------ 작은 도구
local function dispose(obj: Instance, seconds: number)
	task.delay(seconds, function()
		if obj.Parent then
			obj:Destroy()
		end
	end)
end

local function rarityColor(rarity: number): Color3
	return Catalog.RarityColors[math.clamp(rarity, 1, #Catalog.RarityColors)]
end

local function hasArt(): boolean
	return type(Catalog.SlotArt) == "string" and Catalog.SlotArt ~= ""
end

-- 슬롯 그림 칸 index 의 자리와 크기
local function artRect(index: number): (Vector2, Vector2)
	local tile = Catalog.SlotTile
	local grid = Catalog.SlotGrid
	return Vector2.new((index % grid) * tile, math.floor(index / grid) * tile), Vector2.new(tile, tile)
end

local function shapeIndex(typeId: string, shape: number): number
	return (ART_ORDER[typeId] or 0) * Catalog.Shapes + (math.clamp(math.floor(shape), 1, Catalog.Shapes) - 1)
end

-- 슬롯 그림에서 빛 조각 kind 의 자리와 크기
local function spriteRect(kind: string): (Vector2, Vector2)
	local custom = (Catalog :: any).SlotSprites
	local rect = if type(custom) == "table" then custom[kind] else nil
	if type(rect) == "table" then
		return Vector2.new(rect[1], rect[2]), Vector2.new(rect[3], rect[3])
	end
	return artRect(#Config.Parts.Types * Catalog.Shapes + (SPRITE_ORDER[kind] or 0))
end

-- 효과음. 뽑기 소리(Nick 12-10 효과음 묶음 Config.SfxBank: SpinLoop·ReelStop·Tick·Lucky·Reveal…)가 있으면 그 이름으로,
-- 아직 없으면(묶음을 올리기 전이거나 그 코드 전) 예전 소리 old 로. pitch = 높이 배율 ({ pitch = } 로 보냄, 받는 Sfx 가 알면 들림)
local hasCache: { [string]: boolean } = {}

local function hasSound(name: string): boolean
	local cached = hasCache[name]
	if cached ~= nil then
		return cached
	end
	local info = (Config.Sounds :: any)[name]
	local bank = (Config :: any).SfxBank
	local found = false
	if type(info) == "table" then
		if type(info.Id) == "string" and info.Id ~= "" then
			found = true
		elseif type(bank) == "table" and type(bank.Id) == "string" and bank.Id ~= "" and type(bank.Clips) == "table" then
			found = type(bank.Clips[if type(info.Clip) == "string" then info.Clip else name]) == "table"
		end
	end
	hasCache[name] = found
	return found
end

local function sound(name: string, old: string?, pitch: number?)
	local use = if hasSound(name) then name else old
	if use then
		State.emit("Sound", use, if pitch then { pitch = pitch } else nil)
	end
end

-- 릴이 도는 동안 반복 소리 (묶음에 SpinLoop 가 있을 때만. 없으면 예전처럼 조용히 돎)
local function spinLoop(show: any, on: boolean)
	if show.spinSound == on then
		return
	end
	show.spinSound = on
	if hasSound("SpinLoop") then
		State.emit("SoundLoop", "SpinLoop", on)
	end
end

-- 공개 소리: 레어도가 높을수록 화려하게 (10회 일반은 멈출 때 딸깍만)
-- 일곱 단계마다 소리 하나씩 (효과음 3차, Nick 12-11). 그 단계 소리가 없는 묶음(2차)이면 네 가지(일반·희귀·영웅·전설)를
-- 일곱 단계가 나눠 씀: 새 단계(고급·초희귀·신화)는 아래 단계 소리를 조금 높게
local REVEAL_SOUNDS = { "RevealCommon", "RevealUncommon", "RevealRare", "RevealSuper", "RevealEpic", "RevealMythic", "RevealLegend" }
local REVEAL_OLD = { "RevealCommon", "RevealCommon", "RevealRare", "RevealRare", "RevealEpic", "RevealEpic", "RevealLegend" }
local REVEAL_PITCH = { 1, 1.15, 1, 1.12, 1, 1.1, 1 }

local function revealName(rarity: number): (string, number)
	local r = math.clamp(rarity, 1, #REVEAL_SOUNDS)
	if hasSound(REVEAL_SOUNDS[r]) then
		return REVEAL_SOUNDS[r], 1
	end
	return REVEAL_OLD[r], REVEAL_PITCH[r]
end

local function revealSound(show: any, rarity: number)
	if show.ten and rarity <= 1 then
		return
	end
	local name, pitch = revealName(rarity)
	if hasSound(name) then
		sound(name, nil, if pitch ~= 1 then pitch else nil)
	elseif rarity >= TIER.Epic then
		State.emit("Sound", "Combo")
		if rarity >= TIER.Legend then
			State.emit("Sound", "MissionSuccess")
		end
	else
		State.emit("Sound", if rarity >= TIER.Rare and not show.ten then "Combo" else "MissionSuccess")
	end
end

-- 딸깍 (pitch: 소리 높이, 숫자가 오를수록 높게)
local function tick(pitch: number?)
	local now = os.clock()
	if now - lastTick >= TICK_GAP then
		lastTick = now
		sound("Tick", "Press", pitch)
	end
end

-- 레어도 rarity 부품들의 1/N 가장 작은 값 · 가장 큰 값 (일반 1/8~1/48 · 고급 1/50~ · 희귀 1/100~ · 초희귀 1/450~ · 영웅 1/2,000~ · 신화 1/30,000~ · 전설 1/1,000,000~)
local function tierRange(rarity: number): (number, number)
	local list = ranges
	if list == nil then
		list = {}
		for r = 1, #RARITY_NAMES do
			local lo, hi = Gacha.oneInRange(r)
			list[r] = { lo, hi }
		end
		ranges = list
	end
	local range = (list :: { { number } })[math.clamp(rarity, 1, #RARITY_NAMES)]
	return range[1], range[2]
end

-- ------------------------------------------------------------ 실루엣 (하얀 외곽선 + 까만 몸통)
local EDGE = { { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } }

-- 그 모양의 부품 하나 (그림 Id 가 없어 Frame 으로 그릴 때)
local function variantOfShape(typeId: string, shape: number): Catalog.Variant
	for _, item in ipairs(Catalog.ofType(typeId)) do
		if item.Look.Shape == shape then
			return item
		end
	end
	return Catalog.starter(typeId)
end

local function drawShadow(holder: Frame, typeId: string, shape: number, px: number)
	for _, child in ipairs(holder:GetChildren()) do
		child:Destroy()
	end
	holder:SetAttribute("Shape", shape)
	holder:SetAttribute("Type", typeId)
	if hasArt() then
		local offset, size = artRect(shapeIndex(typeId, shape))
		local art = Ui.make("ImageLabel", {
			Name = "Art",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Image = Catalog.SlotArt,
			ImageRectOffset = offset,
			ImageRectSize = size,
			ImageColor3 = WHITE,
			Parent = holder,
		})
		-- 릴 창 위아래 끝에서 흐려지게 (place 가 창 기준으로 옮김)
		Ui.make("UIGradient", { Name = "Fade", Rotation = 90, Transparency = FADE_BOTTOM, Parent = art })
		return
	end
	local image = Catalog.IconImages[typeId]
	if image ~= nil and image ~= "" then
		-- 부품 그림의 금속 층(물체 전체 모양): 하얗게 네 방향으로 조금씩 어긋나게 깔고(외곽선) 위에 까맣게(몸통)
		local tile = Catalog.IconTile
		local n = (math.clamp(math.floor(shape), 1, Catalog.Shapes) - 1) * 3
		local offset = Vector2.new((n % Catalog.IconGrid) * tile, math.floor(n / Catalog.IconGrid) * tile)
		local d = math.max(2, math.floor(px * 0.035 + 0.5))
		for _, dir in ipairs(EDGE) do
			Ui.make("ImageLabel", {
				Name = "Edge",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(0.5, dir[1] * d, 0.5, dir[2] * d),
				Size = UDim2.fromScale(0.94, 0.94),
				BackgroundTransparency = 1,
				Image = image,
				ImageRectOffset = offset,
				ImageRectSize = Vector2.new(tile, tile),
				ImageColor3 = WHITE,
				ZIndex = 1,
				Parent = holder,
			})
		end
		Ui.make("ImageLabel", {
			Name = "Body",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.94, 0.94),
			BackgroundTransparency = 1,
			Image = image,
			ImageRectOffset = offset,
			ImageRectSize = Vector2.new(tile, tile),
			ImageColor3 = INK,
			ZIndex = 2,
			Parent = holder,
		})
		return
	end
	-- 그림이 하나도 없으면 도감의 그림자 아이콘
	local icon = PartIcon.make(holder, variantOfShape(typeId, shape), px, true)
	icon.Size = UDim2.fromScale(1, 1)
end

local function newShadow(parent: Instance, typeId: string, shape: number, px: number): Frame
	local holder = Ui.frame(parent, "Silhouette", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(px, px),
		ZIndex = 1,
	})
	drawShadow(holder, typeId, shape, px)
	return holder
end

-- 모양만 바꿈 (돌려 쓸 때): 같은 그림이면 칸 자리만 옮김
local function setShape(holder: Frame, typeId: string, shape: number, px: number)
	if holder:GetAttribute("Shape") == shape and holder:GetAttribute("Type") == typeId then
		return
	end
	local art = holder:FindFirstChild("Art")
	if art and art:IsA("ImageLabel") and hasArt() then
		art.ImageRectOffset = artRect(shapeIndex(typeId, shape))
		holder:SetAttribute("Shape", shape)
		holder:SetAttribute("Type", typeId)
		return
	end
	drawShadow(holder, typeId, shape, px)
end

-- 외곽선 색 (몸통은 까만 그대로)
local function tintShadow(holder: Instance, color: Color3)
	for _, child in ipairs(holder:GetChildren()) do
		if child:IsA("ImageLabel") and (child.Name == "Art" or child.Name == "Edge") then
			child.ImageColor3 = color
		end
	end
end

-- ------------------------------------------------------------ 빛 조각 (슬롯 그림이 없으면 Frame)
local function sprite(parent: Instance, name: string, kind: string, color: Color3, px: number, opacity: number, z: number): GuiObject
	if hasArt() then
		local offset, size = spriteRect(kind)
		return Ui.make("ImageLabel", {
			Name = name,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(px, px),
			BackgroundTransparency = 1,
			Image = Catalog.SlotArt,
			ImageRectOffset = offset,
			ImageRectSize = size,
			ImageColor3 = color,
			ImageTransparency = 1 - opacity,
			ZIndex = z,
			Parent = parent,
		})
	end
	if kind == "Rays" then
		local holder = Ui.frame(parent, name, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(px, px),
			ZIndex = z,
		})
		for i = 0, 3 do
			Ui.frame(holder, "Ray", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.new(0.1, 0, 1, 0),
				Rotation = i * 45,
				BackgroundColor3 = color,
				BackgroundTransparency = 1 - opacity * 0.5,
				ZIndex = z,
			})
		end
		return holder
	end
	local w, h, rotation, round = 1, 1, 0, true
	if kind == "Star" then
		w, h, rotation, round = 0.42, 0.42, 45, false
	elseif kind == "Streak" then
		w, h = 1, 0.14
	end
	-- 빛·폭발 별은 번지는 그림이 없어 납작한 원이라 옅게
	local fade = if kind == "Glow" then 0.35 elseif kind == "Burst" then 0.45 else 1
	local frame = Ui.frame(parent, name, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(math.max(2, px * w), math.max(2, px * h)),
		Rotation = rotation,
		BackgroundColor3 = color,
		BackgroundTransparency = 1 - opacity * fade,
		ZIndex = z,
	})
	frame:SetAttribute("Fade", fade)
	if round then
		Ui.make("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = frame })
	end
	return frame
end

-- 빛 조각 색 바꾸기 (그림이면 ImageColor3, Frame 이면 바탕)
local function tintSprite(obj: GuiObject, color: Color3)
	if obj:IsA("ImageLabel") then
		obj.ImageColor3 = color
	else
		obj.BackgroundColor3 = color
	end
end

-- 서서히 사라지게 하고 지움 (그림·글자·Frame·Frame 묶음 모두)
local function vanish(obj: GuiObject, seconds: number, after: number?)
	local function go()
		if not obj.Parent then
			return
		end
		if obj:IsA("ImageLabel") then
			Ui.tween(obj, seconds, { ImageTransparency = 1 })
			return
		end
		if obj:IsA("TextLabel") then
			Ui.tween(obj, seconds, { TextTransparency = 1, TextStrokeTransparency = 1 })
			return
		end
		if obj.BackgroundTransparency < 1 then
			Ui.tween(obj, seconds, { BackgroundTransparency = 1 })
		end
		for _, child in ipairs(obj:GetChildren()) do
			if child:IsA("GuiObject") and child.BackgroundTransparency < 1 then
				Ui.tween(child, seconds, { BackgroundTransparency = 1 })
			elseif child:IsA("UIStroke") then
				Ui.tween(child, seconds, { Transparency = 1 })
			end
		end
	end
	if after and after > 0 then
		task.delay(after, go)
	else
		go()
	end
	dispose(obj, (after or 0) + seconds + 0.05)
end

-- 지금 보이는 정도 (0~1) 를 바꿈 (그림은 ImageTransparency, Frame 은 바탕, 묶음은 그 안 조각)
local function setOpacity(obj: GuiObject, opacity: number)
	if obj:IsA("ImageLabel") then
		obj.ImageTransparency = 1 - opacity
	elseif #obj:GetChildren() > 0 and obj.BackgroundTransparency >= 1 then
		for _, child in ipairs(obj:GetChildren()) do
			if child:IsA("GuiObject") then
				child.BackgroundTransparency = 1 - opacity * 0.5
			end
		end
	else
		obj.BackgroundTransparency = 1 - opacity * (obj:GetAttribute("Fade") or 1)
	end
end

-- 반짝이 별 하나: (x, y) 에서 angle 쪽으로 날아가며 돌고 작아지다 사라짐
local function spark(parent: Instance, color: Color3, x: number, y: number, angle: number, dist: number, size: number, life: number)
	local star = sprite(parent, "Spark", "Star", color, size, 1, Z_FRONT)
	star.Position = UDim2.fromOffset(x, y)
	star.Rotation = rng:NextNumber(0, 90)
	Ui.tween(star, life, {
		Position = UDim2.fromOffset(x + math.cos(angle) * dist, y + math.sin(angle) * dist),
		Size = UDim2.fromOffset(size * 0.35, size * 0.35),
		Rotation = star.Rotation + 200,
	})
	vanish(star, life * 0.55, life * 0.45)
end

-- 불똥 하나: 가운데에서 바깥으로 길게 뻗어 나감 (머리가 바깥쪽)
local function streak(parent: Instance, color: Color3, x: number, y: number, angle: number, dist: number, length: number, life: number)
	local line = sprite(parent, "Streak", "Streak", color, length, 1, Z_FRONT)
	local start = length * 0.35
	line.Position = UDim2.fromOffset(x + math.cos(angle) * start, y + math.sin(angle) * start)
	line.Rotation = math.deg(angle)
	Ui.tween(line, life, { Position = UDim2.fromOffset(x + math.cos(angle) * dist, y + math.sin(angle) * dist) })
	vanish(line, life * 0.5, life * 0.5)
end

-- 퍼지는 빛 고리 하나
local function ring(parent: Instance, color: Color3, x: number, y: number, from: number, to: number, life: number, thickness: number)
	local circle = Ui.frame(parent, "Ring", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(from, from),
		ZIndex = Z_FRONT,
	})
	Ui.corner(circle, math.ceil(to))
	local stroke = Ui.stroke(circle, color, thickness, 0)
	Ui.tween(circle, life, { Size = UDim2.fromOffset(to, to) })
	Ui.tween(stroke, life, { Transparency = 1, Thickness = math.max(1, thickness * 0.4) })
	dispose(circle, life + 0.05)
end

-- 색종이: 위로 터져 오른 뒤 돌며 떨어짐
local function confetti(parent: Instance, x: number, y: number, count: number, spread: number, color: Color3)
	for i = 1, count do
		local piece = Ui.frame(parent, "Confetti", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(x, y),
			Size = UDim2.fromOffset(rng:NextInteger(6, 9), rng:NextInteger(10, 15)),
			Rotation = rng:NextNumber(0, 180),
			BackgroundColor3 = if i % 3 == 0 then color else CONFETTI[i % #CONFETTI + 1],
			BackgroundTransparency = 0,
			ZIndex = Z_FRONT,
		})
		local angle = -math.pi / 2 + rng:NextNumber(-1.25, 1.25)
		local reach = spread * rng:NextNumber(0.45, 1.05)
		local px, py = x + math.cos(angle) * reach, y + math.sin(angle) * reach
		local spin = if rng:NextNumber() < 0.5 then -1 else 1
		Ui.tween(piece, 0.35, { Position = UDim2.fromOffset(px, py), Rotation = piece.Rotation + 160 * spin })
		task.delay(0.35, function()
			if piece.Parent then
				Ui.tween(piece, 0.95, {
					Position = UDim2.fromOffset(px + rng:NextNumber(-60, 60), py + rng:NextNumber(220, 340)),
					Rotation = piece.Rotation + 420 * spin,
				}, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
				vanish(piece, 0.35, 0.6)
			end
		end)
		dispose(piece, 1.5)
	end
end

-- 하얗게 번쩍 (사각형)
local function flash(parent: Instance, x: number, y: number, w: number, h: number, opacity: number, life: number, z: number, corner: number?, name: string?)
	local light = Ui.frame(parent, name or "Flash", {
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(w, h),
		BackgroundColor3 = WHITE,
		BackgroundTransparency = 1 - opacity,
		ZIndex = z,
	})
	if corner then
		Ui.corner(light, corner)
	end
	Ui.tween(light, life, { BackgroundTransparency = 1 })
	dispose(light, life + 0.05)
end

-- 레어도 띠 글자 (10회, '영웅!'·'신화!'·'전설!'): 왼쪽에서 쾅 들어와 잠깐 멈췄다가 오른쪽으로 빠짐
local function banner(show: any, text: string, color: Color3, y: number)
	if show.full then
		y = STAGE.bannerY -- 큰 무대 10회는 위쪽이 큰 숫자 자리라 두 줄 사이로
	end
	local band = Ui.frame(show.layer, "Banner", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(-500, y),
		Size = UDim2.fromOffset(1000, 58),
		BackgroundColor3 = color:Lerp(DARK, 0.25),
		BackgroundTransparency = 0.05,
		ZIndex = Z_BANNER,
	})
	Ui.make("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.18, 0),
			NumberSequenceKeypoint.new(0.82, 0),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Parent = band,
	})
	local label = Ui.label(band, "BannerText", text, Ui.fitText(text, 40, 24, 760), {
		TextColor3 = WHITE,
		TextStrokeColor3 = color:Lerp(DARK, 0.6),
		TextStrokeTransparency = 0,
		ZIndex = Z_BANNER,
	})
	local slam = Ui.make("UIScale", { Scale = 2.2, Parent = label })
	Ui.tween(band, 0.22, { Position = UDim2.fromOffset(450, y) }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	Ui.tween(slam, 0.28, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	task.delay(0.95, function()
		if band.Parent then
			Ui.tween(band, 0.25, { Position = UDim2.fromOffset(1400, y) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		end
	end)
	dispose(band, 1.3)
end

-- 터짐 조각 need 개를 만들려 할 때 줄일 배율 (최근 POP_LIFE 초 동안 만든 조각이 POP_BUDGET 을 넘지 않게)
local function popScale(show: any, need: number): number
	local now = os.clock()
	local live = 0
	for i = #show.pops, 1, -1 do
		local made = show.pops[i]
		if now - made.at > POP_LIFE then
			table.remove(show.pops, i)
		else
			live += made.count
		end
	end
	local room = math.max((if show.full and show.ten then POP_BUDGET_FULL_TEN else POP_BUDGET) - live, 0)
	local scale = if need > room then math.max(room / need, POP_MIN) else 1
	table.insert(show.pops, { at = now, count = math.ceil(need * scale) })
	return scale
end

-- '%' 글자가 팍팍 터짐 (Nick "퍼센트 연출이 팍팍 터지면서"). mode "side" = 숫자 양 끝(half = 숫자 폭의 절반)에서 옆으로
-- 퍼지며 터짐 (판 밖으로 안 나가게 위아래는 조금만), "up" = (x, y) 에서 위로 살짝 떠오름. z: 층 (숫자 뒤면 숫자가 가려지지 않음)
local function percentPop(show: any, x: number, y: number, count: number, color: Color3, reach: number, size: number, mode: string, z: number, half: number?)
	local n = math.floor(count * popScale(show, count) + 0.5)
	for i = 1, n do
		local px = math.floor(size * rng:NextNumber(0.75, 1.25))
		local side = if i % 2 == 0 then 1 else -1
		local x0, angle = x, -math.pi / 2 + rng:NextNumber(-0.7, 0.7)
		if mode == "side" then
			x0 = x + side * (half or 0) * rng:NextNumber(0.3, 0.9)
			angle = (if side > 0 then 0 else math.pi) + rng:NextNumber(-0.6, 0.6)
		end
		local glyph = Ui.label(show.layer, "Percent", "%", px, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(x0, y + rng:NextNumber(-6, 6)),
			Size = UDim2.fromOffset(px * 1.4, px * 1.3),
			TextColor3 = if i % 3 == 0 then GOLD elseif i % 3 == 1 then color else WHITE,
			TextStrokeColor3 = DARK,
			TextStrokeTransparency = 0.25,
			Rotation = rng:NextNumber(-30, 30),
			ZIndex = z,
		})
		local dist = reach * rng:NextNumber(0.45, 1)
		local life = rng:NextNumber(0.5, 0.8)
		local pop = Ui.make("UIScale", { Scale = 0.4, Parent = glyph })
		Ui.tween(pop, 0.16, { Scale = 1.25 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		Ui.tween(glyph, life, {
			Position = UDim2.fromOffset(x0 + math.cos(angle) * dist, y + math.sin(angle) * dist * (if mode == "side" then 0.5 else 1)),
			Rotation = glyph.Rotation + rng:NextNumber(-140, 140),
		})
		vanish(glyph, life * 0.5, life * 0.5)
	end
end

-- 'LUCKY!' 글자: (x, y) 에 크게 꽝 박혔다가 위로 떠오르며 사라짐. 단계마다 ! 가 늘고 글자가 커짐
local function luckyLabel(show: any, stage: number, x: number, y: number, big: boolean): TextLabel?
	if show.full and big then
		return nil -- 큰 무대 1회: 칸 가운데 LUCKY 글자 대신 위쪽 단계 문구 (fullLucky)
	end
	local color = rarityColor(stage + 1)
	local text = "LUCKY" .. string.rep("!", stage)
	local size = if big then 40 + 7 * stage else math.floor(15 + 1.5 * stage) -- 1회 47(고급) … 82(전설)
	local label = Ui.label(show.layer, "Lucky", text, size, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(if big then 560 else 150, size + 14),
		TextColor3 = color:Lerp(WHITE, 0.3),
		TextStrokeColor3 = color:Lerp(DARK, 0.55),
		TextStrokeTransparency = 0,
		Rotation = if big then LUCKY_TILT[math.clamp(stage, 1, #LUCKY_TILT)] else 0,
		ZIndex = Z_BANNER,
	})
	-- 굵은 글자 테두리 (글자 모양대로)
	local outline = Ui.make("UIStroke", {
		Color = color:Lerp(DARK, 0.6),
		Thickness = if big then 3 else 1.5,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
		Parent = label,
	})
	local slam = Ui.make("UIScale", { Scale = if big then 2.8 else 2, Parent = label })
	Ui.tween(slam, 0.2, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	local hold = if big then 0.42 else 0.3
	task.delay(hold, function()
		if label.Parent then
			Ui.tween(label, 0.32, {
				Position = UDim2.fromOffset(x, y - (if big then 46 else 22)),
				TextTransparency = 1,
				TextStrokeTransparency = 1,
			})
			Ui.tween(slam, 0.32, { Scale = if big then 1.25 else 1.15 })
			Ui.tween(outline, 0.32, { Transparency = 1 })
		end
	end)
	dispose(label, hold + 0.36)
	return label
end

-- ------------------------------------------------------------ 단계별 공개 효과 (Nick 12-11 "각 단계별 아이템 당첨 이펙트 화려하게")
-- 레어도 도장 (1회, 고급부터): '희귀!' 같은 글자가 릴 창 위쪽에 비스듬히 꽝 찍혔다가 떠오르며 사라짐. 레어도가 높을수록 큼
local function stamp(show: any, reel: any, rarity: number, size: number)
	local color = rarityColor(rarity)
	local text = Lang.t(TIER_SHOUT[math.clamp(rarity, 1, #TIER_SHOUT)])
	if text == "" then
		return
	end
	local x, y = reel.center.X, reel.center.Y - reel.height * 0.5 + 34
	local wide = if show.full then 640 else 280 -- 큰 무대는 도장도 큼 (FX_FULL)
	local label = Ui.label(show.layer, "Stamp", text, Ui.fitText(text, size, math.floor(size * 0.6), wide), {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(wide + 20, size + 16),
		TextColor3 = color:Lerp(WHITE, 0.35),
		TextStrokeTransparency = 1,
		Rotation = -8,
		ZIndex = Z_BANNER,
	})
	local outline = Ui.make("UIStroke", {
		Color = color:Lerp(DARK, 0.55),
		Thickness = 3,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
		Parent = label,
	})
	if show.full then
		label.Font = Enum.Font.GothamBlack
		outline.Thickness = 5
	end
	local slam = Ui.make("UIScale", { Scale = 2.6, Parent = label })
	Ui.tween(slam, 0.2, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	local hold = 0.55 + 0.05 * rarity
	task.delay(hold, function()
		if label.Parent then
			Ui.tween(label, 0.35, { Position = UDim2.fromOffset(x, y - 40), TextTransparency = 1 })
			Ui.tween(outline, 0.35, { Transparency = 1 })
		end
	end)
	dispose(label, hold + 0.4)
end

-- 빛기둥 (희귀부터): 카드 뒤에서 위아래로 솟는 빛줄기. 확인을 누를 때까지 숨 쉬듯 남음. 영웅부터 양옆에 가는 줄이 더 섬
local function pillars(show: any, reel: any, color: Color3, count: number)
	local cx, cy = reel.center.X, reel.center.Y
	local tall = if show.ten then 230 else 600
	local wide = if show.ten then 30 else 84
	for i = 1, count do
		local side = math.floor(i / 2) * (if i % 2 == 0 then -1 else 1) -- 0, -1, 1, -2, 2
		local thick = wide * (if i == 1 then 1 else 0.45)
		local beam = sprite(show.layer, "Pillar", "Streak", (if i == 1 then color else GOLD):Lerp(WHITE, 0.3), 1, 0.6, Z_BACK)
		beam.Rotation = 90
		beam.Position = UDim2.fromOffset(cx + side * wide * 0.95, cy)
		beam.Size = UDim2.fromOffset(tall * 0.15, thick)
		Ui.tween(beam, 0.3, { Size = UDim2.fromOffset(tall, thick) }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		table.insert(show.spinners, { obj = beam, speed = 0, pulse = 0.3, base = 0.5, phase = i * 1.3 })
	end
end

-- 카드 둘레를 도는 별 (초희귀부터): 확인을 누를 때까지 카드 둘레를 돎 (stepShow 가 자리를 옮김)
local function orbiters(show: any, reel: any, color: Color3, count: number)
	local w, h = reel.rect[3], reel.rect[4]
	for i = 1, count do
		local star = sprite(show.layer, "Orbit", "Star", if i % 2 == 0 then GOLD else color:Lerp(WHITE, 0.4), if show.ten then 12 else 20, 1, Z_FRONT)
		local orbit = { cx = reel.center.X, cy = reel.rect[2] + h / 2, rx = w * 0.6, ry = h * 0.56, phase = i / count * math.pi * 2, rate = 1.5 }
		star.Position = UDim2.fromOffset(orbit.cx + math.cos(orbit.phase) * orbit.rx, orbit.cy + math.sin(orbit.phase) * orbit.ry)
		table.insert(show.spinners, { obj = star, speed = 90, orbit = orbit })
	end
end

-- 판 둘레 빛 (영웅부터): 결과 판 테두리가 그 레어도 색으로 숨 쉬듯 빛남. 판에 하나 (더 높은 레어도가 나오면 색·세기만 바꿈)
local function edgeGlow(show: any, rarity: number, strength: number)
	local color = rarityColor(rarity)
	local edge = show.edge
	if edge == nil or edge.frame.Parent == nil then
		local frame = Ui.frame(show.screen or show.layer, "EdgeGlow", {
			Position = UDim2.fromOffset(4, 4),
			Size = UDim2.new(1, -8, 1, -8),
			ZIndex = Z_BACK,
		})
		Ui.corner(frame, 12)
		local stroke = Ui.stroke(frame, color, 6, 1)
		edge = { frame = frame, stroke = stroke, rarity = 0, spin = { stroke = stroke, speed = 0, pulse = 0.5, base = 0.5, phase = 0 } }
		show.edge = edge
		table.insert(show.spinners, edge.spin)
	end
	if rarity > edge.rarity then
		edge.rarity = rarity
		edge.stroke.Color = color:Lerp(WHITE, 0.15)
		edge.spin.base = 0.25 + 0.45 * strength
	end
end

-- 폭죽 (신화부터): 판 여기저기에서 작은 고리와 반짝이가 차례로 터짐. sparks = 폭죽 하나의 반짝이 수 (상한에 맞춰 줄인 값)
local function fireworks(show: any, color: Color3, count: number, sparks: number)
	for i = 1, count do
		task.delay(0.25 + (i - 1) * 0.22, function()
			if active ~= show or not show.alive() then
				return
			end
			local x, y = rng:NextNumber(110, 790), rng:NextNumber(show.fireY[1], show.fireY[2])
			local main = if i % 2 == 0 then GOLD else color:Lerp(WHITE, 0.2)
			ring(show.layer, main, x, y, 14, if show.ten then 110 else 160, 0.5, 3)
			for k = 1, sparks do
				spark(show.layer, if k % 2 == 0 then WHITE else main, x, y, k / sparks * math.pi * 2 + rng:NextNumber(-0.2, 0.2),
					rng:NextNumber(46, 96) * (if show.ten then 0.8 else 1.2), rng:NextNumber(10, 16), rng:NextNumber(0.5, 0.8))
			end
			tick(1.3 + 0.1 * i)
		end)
	end
end

-- 금빛 비 (전설): 위에서 금빛·흰빛 조각이 판 가득 쏟아져 내림
local function rain(show: any, color: Color3, count: number)
	for i = 1, count do
		local x = rng:NextNumber(30, 870)
		local piece = Ui.frame(show.layer, "Rain", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(x, -16),
			Size = UDim2.fromOffset(rng:NextInteger(5, 8), rng:NextInteger(10, 16)),
			Rotation = rng:NextNumber(0, 180),
			BackgroundColor3 = if i % 3 == 0 then WHITE elseif i % 3 == 1 then GOLD else color,
			BackgroundTransparency = 0,
			ZIndex = Z_FRONT,
			Visible = false,
		})
		local wait = rng:NextNumber(0, 0.9)
		local life = rng:NextNumber(1.1, 1.7)
		task.delay(wait, function()
			if piece.Parent then
				piece.Visible = true
				Ui.tween(piece, life, {
					Position = UDim2.fromOffset(x + rng:NextNumber(-70, 70), 630),
					Rotation = piece.Rotation + rng:NextNumber(300, 600),
				}, Enum.EasingStyle.Linear)
			end
		end)
		dispose(piece, wait + life + 0.05)
	end
end

-- 릴 양옆 세로 줄 (판 그림 대신, Nick "세로 줄만 양옆에"): 가운데가 밝고 위아래 끝은 사라짐. 1회·작은 릴은 줄 뒤 번진 빛도
local function sideLines(parent: Instance, x: number, y: number, w: number, h: number, spec: any, z: number): ({ Frame }, { Frame })
	local lines, glows = {}, {}
	for _, side in ipairs({ -1, 1 }) do
		local lx = if side < 0 then x - spec.lineGap else x + w + spec.lineGap
		if spec.glow then
			local glow = Ui.frame(parent, "SideGlow", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromOffset(lx, y + h / 2),
				Size = UDim2.fromOffset(spec.line * 5, h + 2 * spec.lineOver),
				BackgroundColor3 = LINE_COLOR,
				BackgroundTransparency = 0.8,
				ZIndex = z,
			})
			Ui.corner(glow, spec.line * 3)
			Ui.make("UIGradient", { Rotation = 90, Transparency = LINE_FADE, Parent = glow })
			table.insert(glows, glow)
		end
		local line = Ui.frame(parent, "SideLine", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(lx, y + h / 2),
			Size = UDim2.fromOffset(spec.line, h + 2 * spec.lineOver),
			BackgroundColor3 = LINE_COLOR,
			BackgroundTransparency = 0,
			ZIndex = z,
		})
		Ui.make("UIGradient", { Rotation = 90, Transparency = LINE_FADE, Color = LINE_SHADE, Parent = line })
		table.insert(lines, line)
	end
	return lines, glows
end

-- ------------------------------------------------------------ 릴 칸
-- 릴 칸 하나 (공개되면 그 자리에서 결과 카드가 됨). 공개 전에는 바탕·테두리 없이 양옆 세로 줄과 창 속 실루엣만
local function makeReel(show: any, spec: any, big: boolean, result: any, x: number, y: number, w: number, h: number): any
	if show.full then -- 큰 무대: 1회는 더 큰 릴, 10회는 칸 줄을 내려 위에 큰 숫자·문구 자리
		if big then
			spec = BIG_FULL
			x, y, w, h = BIG_FULL.cell[1], BIG_FULL.cell[2], BIG_FULL.cell[3], BIG_FULL.cell[4]
		else
			y += STAGE.tenTop - TEN.top
		end
	end
	local variant = Catalog.get(result.id)
	local rarity = math.clamp(math.floor(tonumber(result.rarity) or 1), 1, #RARITY_NAMES)
	local typeId = if variant then variant.Type else show.typeId
	local cell = Ui.frame(show.layer, "Reel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(x + w / 2, y + h / 2),
		Size = UDim2.fromOffset(w, h),
		BackgroundColor3 = DARK,
		BackgroundTransparency = 1,
		ZIndex = Z_CELL,
	})
	Ui.corner(cell, 12)
	local edge = Ui.stroke(cell, GOLD, 2, 1)
	local bump = Ui.make("UIScale", { Parent = cell })
	local wx, wy, ww, wh = spec.window[1], spec.window[2], spec.window[3], spec.window[4]
	local lines, glows = sideLines(cell, wx, wy, ww, wh, spec, Z_CELL)
	local window = Ui.frame(cell, "Window", {
		Position = UDim2.fromOffset(wx, wy),
		Size = UDim2.fromOffset(ww, wh),
		BackgroundColor3 = DARK,
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		ZIndex = Z_CELL,
	})
	Ui.corner(window, 10)
	-- 가운데 실루엣 뒤 은은한 빛
	local backLight = sprite(window, "BackLight", "Glow", BACK_LIGHT, spec.shadow * 1.6, 0.4, 0)
	backLight.Position = UDim2.fromScale(0.5, 0.5)
	local items = {}
	for k = 1, POOL do
		local item = newShadow(window, typeId, 1, spec.shadow)
		item.Visible = false
		items[k] = item
	end
	-- 1/N 숫자 (멈추면 보임): 1회는 릴 위에 크게(그 아래 작은 % 글자), 10회는 칸 맨 위에 작게
	local counter = Ui.label(cell, "OneIn", "", if big then COUNTER_SIZE[1] else 15, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, spec.counterY),
		Size = UDim2.fromOffset(spec.counterWidth, if big then spec.counterHeight or 62 else 18),
		TextColor3 = WHITE,
		TextStrokeColor3 = DARK,
		TextStrokeTransparency = 0.15,
		ZIndex = Z_CELL + 2,
		Visible = false,
	})
	local counterPop = Ui.make("UIScale", { Parent = counter })
	local percent = nil
	if big then
		-- 큰 숫자는 굵은 글자 테두리 (글자 모양대로)
		counter.TextStrokeTransparency = 1
		Ui.make("UIStroke", { Color = DARK, Thickness = if show.full then 5 else 3, ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual, Parent = counter })
		if show.full then
			counter.Font = Enum.Font.GothamBlack
		end
		percent = Ui.label(cell, "OneInPercent", "", 17, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, 0, 0, spec.percentY),
			Size = UDim2.fromOffset(420, 22),
			TextColor3 = C.Dim,
			Font = Ui.FontLight,
			ZIndex = Z_CELL + 2,
			Visible = false,
		})
	end
	local textTop = wy + wh + 4
	local rarityLabel = Ui.label(cell, "Rarity", "", if big then 20 else 13, {
		Position = UDim2.new(0, 4, 0, textTop),
		Size = UDim2.new(1, -8, 0, if big then 24 else 16),
		ZIndex = Z_CELL + 1,
	})
	local nameLabel = Ui.label(cell, "Name", "???", if big then 24 else 14, {
		Position = UDim2.new(0, 4, 0, textTop + (if big then 24 else 15)),
		Size = UDim2.new(1, -8, 0, if big then 32 else 18),
		TextColor3 = C.Dim,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = Z_CELL + 1,
	})
	local outcomeLabel = Ui.label(cell, "Outcome", "", if big then 20 else 13, {
		Position = UDim2.new(0, 4, 0, textTop + (if big then 58 else 33)),
		Size = UDim2.new(1, -8, 0, if big then 26 else 16),
		ZIndex = Z_CELL + 1,
	})
	return {
		cell = cell,
		edge = edge,
		bump = bump,
		window = window,
		backLight = backLight,
		lines = lines,
		glows = glows,
		items = items,
		index = {}, -- 실루엣 장마다 지금 맡은 칸 번호
		fadeSide = {}, -- 실루엣 장마다 흐려지는 쪽 (1 위 · 2 아래)
		shapes = {}, -- 칸 번호 → 모양
		typeId = typeId,
		result = result,
		variant = variant,
		rarity = rarity,
		oneIn = if variant then Gacha.oneIn(variant) else 1, -- 끝 숫자 1/N
		chance = if variant then Gacha.chance(variant) else 1,
		big = big,
		width = ww,
		height = wh,
		shadow = spec.shadow,
		pitch = spec.pitch,
		speed = spec.speed,
		icon = spec.icon,
		center = Vector2.new(x + wx + ww / 2, y + wy + wh / 2), -- 결과 판 안에서 릴 창 가운데
		counterAt = Vector2.new(x + w / 2, y + spec.counterY), -- 결과 판 안에서 1/N 숫자 가운데
		rect = { x, y, w, h },
		counter = counter,
		counterPop = counterPop,
		percent = percent,
		rarityLabel = rarityLabel,
		nameLabel = nameLabel,
		outcomeLabel = outcomeLabel,
		lastCenter = 0,
		stage = 0, -- 지금 LUCKY 단계
		tremble = 0, -- 숨 고를 때 실루엣이 떨리는 폭 (px)
		landed = false,
		revealed = false,
	}
end

-- 칸 i 의 모양: 처음 볼 때 정함 (앞뒤 칸과 다른 모양). 멈출 칸은 미리 뽑힌 부품 모양으로 정해 둠
local function shapeAt(reel: any, i: number): number
	local shape = reel.shapes[i]
	if shape == nil then
		local before, after = reel.shapes[i - 1], reel.shapes[i + 1]
		for _ = 1, 8 do
			shape = rng:NextInteger(1, Catalog.Shapes)
			if shape ~= before and shape ~= after then
				break
			end
		end
		reel.shapes[i] = shape
	end
	return shape :: number
end

-- 멈추는 계획: 다 빨라진 뒤 decelAt(돌기 시작부터 초)에 멈추기 시작해서 대략 want 초 동안 점점 느려지며 target 칸에 섬.
-- 처음 빠르기가 그대로 이어지게(3차 곡선의 처음 빠르기 = speed) 칸 수를 정수로 맞추고 걸리는 시간을 그에 맞춤
local function plan(reel: any, startAt: number, decelAt: number, want: number)
	local v = reel.speed
	reel.startAt = startAt
	reel.decelAt = decelAt
	reel.from = 0.5 * v * ACCEL + v * (decelAt - ACCEL)
	reel.target = math.ceil(reel.from + v * want / 3 - OVER)
	reel.decel = 3 * (reel.target + OVER - reel.from) / v
	local shape = if reel.variant then reel.variant.Look.Shape else 1
	reel.shapes[reel.target] = shape -- 뽑힌 부품 모양에서 멈춤
end

-- 돌기 시작부터 s 초일 때 릴 위치(칸)·빠르기(칸/초)·단계
local function motion(reel: any, t: number): (number, number, string)
	local s = t - reel.startAt
	local v = reel.speed
	if s <= 0 then
		return 0, 0, "wait"
	end
	if s < ACCEL then
		return 0.5 * v * s * s / ACCEL, v * s / ACCEL, "spin"
	end
	if s < reel.decelAt then
		return 0.5 * v * ACCEL + v * (s - ACCEL), v, "spin"
	end
	local u = (s - reel.decelAt) / reel.decel
	if u < 1 then
		local ease = 1 - (1 - u) ^ 3
		return reel.from + (reel.target + OVER - reel.from) * ease, v * (1 - u) ^ 2, "decel"
	end
	local back = (s - reel.decelAt - reel.decel) / SETTLE
	if back < 1 then
		return reel.target + OVER * (1 - math.sin(back * math.pi / 2)), 0, "settle"
	end
	return reel.target, 0, "done"
end

-- 이웃 실루엣 흐리게 (Nick "위아래 아이템의 실루엣도 살짝 보이게"): 가운데에서 멀수록 옅고, 창 위아래 끝에 가까운 쪽은
-- 그림 안에서도 끝으로 갈수록 투명 (그림의 Fade 기울기를 창 기준으로 옮김: 위 절반이면 창 위쪽 끝, 아래 절반이면 아래쪽 끝).
-- 슬롯 그림이 없을 때(대신 그리는 길)는 창 끝에서 잘리기만 함
local function fadeItem(reel: any, k: number, item: Frame, y: number, tall: number)
	local art = item:FindFirstChild("Art")
	if art == nil or not art:IsA("ImageLabel") then
		return
	end
	local d = math.abs(y - reel.height / 2) / reel.pitch
	art.ImageTransparency = NEIGHBOR_DIM * math.clamp(d, 0, 1)
	local fade = art:FindFirstChild("Fade")
	if fade == nil or not fade:IsA("UIGradient") then
		return
	end
	local top = y - tall / 2
	if y < reel.height / 2 then
		if reel.fadeSide[k] ~= 1 then
			reel.fadeSide[k] = 1
			fade.Transparency = FADE_TOP
		end
		fade.Offset = Vector2.new(0, -top / tall)
	else
		if reel.fadeSide[k] ~= 2 then
			reel.fadeSide[k] = 2
			fade.Transparency = FADE_BOTTOM
		end
		fade.Offset = Vector2.new(0, (reel.height - top) / tall - 1)
	end
end

-- 실루엣을 릴 위치에 맞게 놓음 (빠를수록 위아래로 늘여 흐릿하게)
local function place(reel: any, offset: number, speed: number)
	local blur = math.clamp((speed - 5) / math.max(reel.speed - 5, 1), 0, 1)
	local px = reel.shadow
	local tall = px * (1 + STRETCH * blur)
	-- 창에 조금이라도 걸치는 칸 (늘인 높이까지, 많아야 POOL 칸)
	local reach = (reel.height + tall) / (2 * reel.pitch)
	local lo, hi = math.ceil(offset - reach), math.floor(offset + reach)
	local used = {}
	for i = lo, hi do
		local k = i % POOL + 1
		local item = reel.items[k]
		used[k] = true
		if reel.index[k] ~= i then
			reel.index[k] = i
			setShape(item, reel.typeId, shapeAt(reel, i), px)
			reel.fadeSide[k] = nil -- 그림을 새로 그렸으면 기울기도 새것
		end
		local y = reel.height / 2 + (offset - i) * reel.pitch
		item.Position = UDim2.fromOffset(reel.width / 2, y)
		item.Size = UDim2.fromOffset(px, tall)
		item.Visible = true
		fadeItem(reel, k, item, y, tall)
	end
	for k, item in ipairs(reel.items) do
		if not used[k] then
			item.Visible = false
		end
	end
end

-- 멈춘 칸의 실루엣
local function landedItem(reel: any): Frame?
	for k, item in ipairs(reel.items) do
		if reel.index[k] == reel.target then
			return item
		end
	end
	return nil
end

local function fxOf(show: any, rarity: number): any
	if show.full then -- 큰 무대: 판 번쩍·판 둘레 빛·금빛 비(1회는 카드 뒤 빛기둥도) 대신 화면 쪽 효과 (fullBurst)
		local rows = if show.ten then FX_TEN_FULL else FX_FULL
		return rows[math.clamp(rarity, 1, #rows)]
	end
	local list = if show.ten then FX_TEN else FX
	return list[math.clamp(rarity, 1, #list)]
end

-- ------------------------------------------------------------ 흔들림 · 어둠
local function shake(show: any, amp: number, seconds: number)
	local now = os.clock()
	if amp >= show.shakeAmp * math.max(show.shakeUntil - now, 0) / show.shakeLen then
		show.shakeUntil = now + seconds
		show.shakeAmp = amp
		show.shakeLen = seconds
	end
end

-- 둘레가 어두워짐 (초희귀 이상의 LUCKY): 판에 하나 (10회에 여러 칸이 함께 숨 고르면 더 진한 쪽으로, 모두 열리면 걷힘)
local function darken(show: any, reel: any, level: number, seconds: number)
	local shade = show.shade
	if shade == nil or shade.Parent == nil then
		shade = Ui.frame(show.screen or show.layer, "Darken", {
			Position = UDim2.fromOffset(4, 4),
			Size = UDim2.new(1, -8, 1, -8),
			BackgroundColor3 = INK,
			BackgroundTransparency = 1,
			ZIndex = Z_DARK,
		})
		Ui.corner(shade, 12)
		show.shade = shade
		show.shadeLevel = 0
	end
	if not reel.shade then
		reel.shade = true
		show.shadeHolders += 1
	end
	if level > show.shadeLevel then
		show.shadeLevel = level
		Ui.tween(shade, seconds, { BackgroundTransparency = 1 - level * (if show.screen then SCREEN_DARK else 1) })
	end
end

-- ------------------------------------------------------------ 큰 무대 (opts.full, 4차: Nick 12-11 참고 영상 "뽑기 이펙트 크게")
-- 결과 판 안의 자리 (x, y) → 무대(화면 전체) 안의 자리. 결과 판은 화면 가운데
local function stageAt(show: any, x: number, y: number): UDim2
	return UDim2.new(0.5, x - show.layerW / 2, 0.5, y - show.layerH / 2)
end

local function stageLive(show: any): boolean
	return show.back ~= nil and show.back.Parent ~= nil
end

-- 화면 덮개를 level(투명도, 낮을수록 까맘)로: 더 까매지는 쪽만 (settle 이면 그 값으로 걷힘)
local function veil(show: any, level: number, seconds: number, settle: boolean?)
	if not stageLive(show) then
		return
	end
	if settle or level < show.veilLevel then
		show.veilLevel = level
		Ui.tween(show.back, seconds, { BackgroundTransparency = level })
	end
end

-- 화면 전체 번쩍 (앞 무대: 숫자·카드 위까지)
local function screenFlash(show: any, opacity: number, life: number)
	if opacity <= 0 or not stageLive(show) then
		return
	end
	local light = Ui.frame(show.front, "Flash", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = WHITE,
		BackgroundTransparency = 1 - math.min(opacity, 1),
		ZIndex = 1,
	})
	Ui.tween(light, life, { BackgroundTransparency = 1 })
	dispose(light, life + 0.05)
end

-- 화면이 그 레어도 색으로 확 물들었다 빠짐 (뒤 무대: 덮개 위, 당겨 본 실루엣 아래)
local function screenWash(show: any, color: Color3, from: number, life: number)
	if not stageLive(show) then
		return
	end
	local wash = show.wash
	wash.BackgroundColor3 = color
	wash.BackgroundTransparency = from
	Ui.tween(wash, life, { BackgroundTransparency = 1 })
end

-- 화면 둘레 빛 (초희귀부터): 네 변에서 그 레어도 색이 안쪽으로 번짐. 무대에 하나 (색·진하기만 바꿈, fullStep 이 숨 쉬게)
local EDGE_FADE = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) })
local EDGE_SIDES = { -- 왼쪽 · 오른쪽 · 위 · 아래 (기울기는 화면 끝이 진하고 안쪽으로 투명)
	{ anchor = Vector2.new(0, 0), at = UDim2.fromScale(0, 0), wide = false, rotation = 0 },
	{ anchor = Vector2.new(1, 0), at = UDim2.fromScale(1, 0), wide = false, rotation = 180 },
	{ anchor = Vector2.new(0, 0), at = UDim2.fromScale(0, 0), wide = true, rotation = 90 },
	{ anchor = Vector2.new(0, 1), at = UDim2.fromScale(0, 1), wide = true, rotation = 270 },
}

local function screenEdge(show: any, color: Color3, level: number)
	if not stageLive(show) then
		return
	end
	if show.edges == nil then
		local edges = {}
		local w = STAGE.edgeWidth
		for i, side in ipairs(EDGE_SIDES) do
			local frame = Ui.frame(show.back, "ScreenEdge", {
				AnchorPoint = side.anchor,
				Position = side.at,
				Size = if side.wide then UDim2.new(1, 0, 0, w) else UDim2.new(0, w, 1, 0),
				BackgroundColor3 = color,
				BackgroundTransparency = 1,
				ZIndex = 4,
			})
			Ui.make("UIGradient", { Rotation = side.rotation, Transparency = EDGE_FADE, Parent = frame })
			edges[i] = frame
		end
		show.edges = edges
	end
	for _, frame in ipairs(show.edges) do
		frame.BackgroundColor3 = color
	end
	show.edgeBase = level
end

-- 단계 문구 (위쪽 숫자 아래): LUCKY 마다 그 단계 말로 바뀌며 꽝
local function caption(show: any, stage: number)
	local label = show.caption
	if label == nil or label.Parent == nil or stage < 1 then
		return
	end
	stage = math.clamp(stage, 1, #CAPTION)
	local text = Lang.t(CAPTION[stage])
	local size = (if show.ten then STAGE.captionTen else STAGE.caption)[stage]
	label.Text = text
	label.TextSize = Ui.fitText(text, size, math.floor(size * 0.6), 860, nil, Enum.Font.GothamBlack)
	label.TextColor3 = Catalog.rarityText(stage + 1):Lerp(WHITE, 0.2)
	label.TextTransparency = 0
	label.Rotation = STAGE.captionTilt[stage]
	label.Visible = true
	show.captionStroke.Color = rarityColor(stage + 1):Lerp(DARK, 0.65)
	show.captionStroke.Transparency = 0
	show.captionPop.Scale = 2.4
	Ui.tween(show.captionPop, 0.22, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
end

-- 10회 위쪽 큰 1/N: 칸 숫자 가운데 가장 큰 값만 따라 오름 (영상처럼 한 줄 숫자)
local function topCounter(show: any, value: number, stage: number)
	local top = show.top
	if top == nil or value <= top.value then
		return
	end
	top.value = value
	local text = Gacha.oneInText(value)
	local label = top.label
	label.Text = text
	label.TextSize = Ui.fitAny(Ui.digitShape(text, Enum.Font.GothamBlack), STAGE.counterTen[math.clamp(stage + 1, 1, #STAGE.counterTen)], 24, 860, nil, Enum.Font.GothamBlack)
	label.TextColor3 = if stage <= 0 then WHITE else Catalog.rarityText(stage + 1)
	local jump = stage > top.stage
	top.stage = math.max(top.stage, stage)
	top.pop.Scale = if jump then 1.5 else 1.08
	Ui.tween(top.pop, if jump then 0.26 else 0.09, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
end

-- 당겨 보기 (1회, LUCKY 마다): 멈춘 실루엣을 화면보다 크게 당겨 보다가 단계마다 뒤로 빠짐 (영상의 카메라처럼).
-- 뒤에 그 색 빛, 초희귀부터 도는 빛살. 작은 릴 실루엣·뒤 빛은 숨김 (당겨 본 것이 그 부품)
local function closeUp(show: any, reel: any, stage: number)
	local holder = show.closeHolder
	if show.ten or holder == nil or holder.Parent == nil then
		return
	end
	local color = rarityColor(stage + 1)
	local left = math.max(reel.rarity - 1 - stage, 0)
	local px = reel.height * (STAGE.closeFrom + STAGE.closePer * left)
	local close = reel.close
	if close == nil then
		local at = stageAt(show, reel.center.X, reel.center.Y)
		local shape = if reel.variant then reel.variant.Look.Shape else 1
		local glow = sprite(holder, "CloseGlow", "Glow", color, reel.shadow, 0.6, 1)
		glow.Position = at
		local rays = sprite(holder, "CloseRays", "Rays", color, reel.shadow, 0, 2)
		rays.Position = at
		local shadow = newShadow(holder, reel.typeId, shape, reel.shadow)
		shadow.Name = "CloseShadow"
		shadow.Position = at
		shadow.ZIndex = 3
		local art = shadow:FindFirstChild("Art")
		local fade = if art then art:FindFirstChild("Fade") else nil
		if fade then
			fade:Destroy() -- 릴 창 끝 흐림은 여기선 필요 없음
		end
		close = { glow = glow, rays = rays, shadow = shadow }
		reel.close = close
		table.insert(show.spinners, { obj = rays, speed = 14 })
		if reel.shadowItem then
			reel.shadowItem.Visible = false
		end
		setOpacity(reel.backLight, 0)
		reel.nameLabel.Visible = false -- '???' 가 당겨 본 실루엣 위에 뜨지 않게 (공개 때 다시)
		if reel.holdGlow then
			reel.holdGlow.Visible = false -- 릴 창 안 빛 (창에 잘려 네모로 보이지 않게)
		end
		for _, line in ipairs(reel.glows) do
			line.Visible = false
		end
	end
	tintShadow(close.shadow, color:Lerp(WHITE, 0.25))
	tintSprite(close.glow, color)
	tintSprite(close.rays, if stage >= 5 then GOLD else color:Lerp(WHITE, 0.2))
	setOpacity(close.rays, if stage >= 3 then 0.16 + 0.05 * stage else 0)
	local ease = Enum.EasingStyle.Quint
	Ui.tween(close.shadow, 0.38, { Size = UDim2.fromOffset(px, px) }, ease, Enum.EasingDirection.Out)
	Ui.tween(close.glow, 0.38, { Size = UDim2.fromOffset(px * 1.45, px * 1.45) }, ease, Enum.EasingDirection.Out)
	Ui.tween(close.rays, 0.38, { Size = UDim2.fromOffset(px * 1.9, px * 1.9) }, ease, Enum.EasingDirection.Out)
	show.closeTremble = 1 + 0.7 * stage
end

-- 끝 숫자에 서면: 당겨 본 실루엣이 릴 창 크기로 빨려 들어감 (곧 공개)
local function closeLock(show: any, reel: any)
	local close = reel.close
	if close == nil then
		return
	end
	local seconds = LOCK[math.clamp(reel.rarity, 1, #LOCK)]
	Ui.tween(close.shadow, seconds, { Size = UDim2.fromOffset(reel.shadow, reel.shadow) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	Ui.tween(close.glow, seconds, { Size = UDim2.fromOffset(reel.height, reel.height) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	vanish(close.rays, seconds)
	show.closeTremble = 0
end

-- 공개: 당겨 본 실루엣이 커지며 사라짐 (그 자리에서 색이 든 부품이 튀어나옴)
local function closeClear(show: any, reel: any)
	local close = reel.close
	if close == nil then
		return
	end
	reel.close = nil
	show.closeTremble = 0
	if close.shadow.Parent then
		Ui.tween(close.shadow, 0.3, { Size = UDim2.fromOffset(reel.shadow * 1.35, reel.shadow * 1.35) })
		for _, child in ipairs(close.shadow:GetChildren()) do
			if child:IsA("ImageLabel") then
				Ui.tween(child, 0.28, { ImageTransparency = 1 })
			end
		end
		dispose(close.shadow, 0.32)
	end
	if close.glow.Parent then
		vanish(close.glow, 0.3)
	end
	if close.rays.Parent then
		close.rays:Destroy()
	end
end

-- 화면 위아래를 꿰는 빛기둥 (희귀부터): 가운데가 하얗고 양옆이 그 색. 확인을 누를 때까지 숨 쉬듯 남음. 영웅부터 양옆에 가는 기둥
local BEAM_FADE = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(0.3, 0.45),
	NumberSequenceKeypoint.new(0.5, 0),
	NumberSequenceKeypoint.new(0.7, 0.45),
	NumberSequenceKeypoint.new(1, 1),
})

local function beams(show: any, reel: any, color: Color3, count: number, width: number)
	local holder = show.beamHolder
	if holder == nil or holder.Parent == nil then
		return
	end
	local x = reel.center.X
	for i = 1, count do
		local side = math.floor(i / 2) * (if i % 2 == 0 then -1 else 1) -- 0, -1, 1, -2, 2
		local w = width * (if i == 1 then 1 else 0.38)
		local tint = if i == 1 then color elseif reel.rarity >= TIER.Legend then GOLD else color:Lerp(WHITE, 0.35)
		local beam = Ui.frame(holder, "Beam", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, x - show.layerW / 2 + side * width * 0.9, 0.5, 0),
			Size = UDim2.new(0, 0, 1, 60),
			BackgroundColor3 = WHITE,
			BackgroundTransparency = 0.1,
			ZIndex = if i == 1 then 2 else 1,
		})
		Ui.make("UIGradient", {
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, tint),
				ColorSequenceKeypoint.new(0.5, tint:Lerp(WHITE, 0.85)),
				ColorSequenceKeypoint.new(1, tint),
			}),
			Transparency = BEAM_FADE,
			Parent = beam,
		})
		Ui.tween(beam, 0.14, { Size = UDim2.new(0, w * 1.8, 1, 60) }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		task.delay(0.14, function()
			if beam.Parent then
				Ui.tween(beam, 0.45, { Size = UDim2.new(0, w, 1, 60) })
			end
		end)
		table.insert(show.spinners, { obj = beam, speed = 0, pulse = 0.3, base = 0.78, phase = i * 1.1 })
	end
end

-- 공개 뒤 화면 가득 쏟아지는 별·조각 (앞 무대, 화면 위에서 아래로. 터짐 조각 상한 안)
local function shower(show: any, color: Color3, count: number)
	if count <= 0 or not stageLive(show) then
		return
	end
	local pieces = math.floor(count * popScale(show, count) + 0.5)
	for i = 1, pieces do
		local x = rng:NextNumber(0.02, 0.98)
		local tint = if i % 3 == 0 then GOLD elseif i % 3 == 1 then color:Lerp(WHITE, 0.25) else WHITE
		local piece: GuiObject
		if i % 2 == 0 then
			piece = sprite(show.front, "Shower", "Star", tint, rng:NextInteger(16, 30), 1, 2)
		else
			piece = Ui.frame(show.front, "Shower", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Size = UDim2.fromOffset(rng:NextInteger(6, 10), rng:NextInteger(12, 18)),
				BackgroundColor3 = tint,
				BackgroundTransparency = 0,
				ZIndex = 2,
			})
		end
		piece.Position = UDim2.new(x, 0, -0.05, 0)
		piece.Rotation = rng:NextNumber(0, 180)
		piece.Visible = false
		local wait = rng:NextNumber(0, 1.1)
		local life = rng:NextNumber(1.5, 2.3)
		local spin = if rng:NextNumber() < 0.5 then -1 else 1
		task.delay(wait, function()
			if piece.Parent then
				piece.Visible = true
				Ui.tween(piece, life, {
					Position = UDim2.new(x + rng:NextNumber(-0.05, 0.05), 0, 1.05, 0),
					Rotation = piece.Rotation + rng:NextNumber(220, 520) * spin,
				}, Enum.EasingStyle.Linear)
			end
		end)
		dispose(piece, wait + life + 0.05)
	end
end

-- LUCKY 때 화면 쪽 (1회는 늘, 10회는 칸들 가운데 새로 가장 높은 단계일 때만)
local function fullLucky(show: any, reel: any, stage: number, value: number)
	if show.ten then
		topCounter(show, value, stage)
		if stage <= show.luckyBest then
			return
		end
	end
	show.luckyBest = math.max(show.luckyBest, stage)
	local color = rarityColor(stage + 1)
	caption(show, stage)
	veil(show, STAGE.veilLucky[stage], 0.25)
	screenWash(show, color, if show.ten then STAGE.washTen else STAGE.wash[stage], 0.6)
	screenFlash(show, STAGE.flashLucky[stage] * (if show.ten then 0.6 else 1), 0.35)
	if STAGE.edge[stage] > 0 then
		screenEdge(show, color, STAGE.edge[stage])
	end
	closeUp(show, reel, stage)
	if STAGE.shakeLucky[stage] > 0 then
		shake(show, STAGE.shakeLucky[stage] * (if show.ten then 0.5 else 1), 0.35)
	end
	if stage == 1 then
		sound("GachaBlackout") -- 효과음 3차 묶음에 있을 때만
	end
end

-- 큰 공개 효과 (화면 번쩍·빛기둥·쏟아지는 조각·흔들림): 1회는 그 칸, 10회는 새로 가장 높은 레어도가 열릴 때, 건너뛰면 가장 좋은 칸만
local function fullBurst(show: any, reel: any, quick: boolean)
	local rarity = reel.rarity
	if show.ten and rarity <= show.revealBest then
		return
	end
	show.revealBest = math.max(show.revealBest, rarity)
	local color = rarityColor(rarity)
	local scale = if quick then 0.6 else 1
	if quick and show.ten and rarity >= TIER.Uncommon then
		caption(show, rarity - 1) -- 건너뛴 10회: 가장 높은 단계 문구 (1회는 그 자리에 '레어도 · 확률' 줄)
	end
	screenFlash(show, STAGE.flash[rarity] * scale * (if show.ten then 0.75 else 1), if rarity >= TIER.Mythic then 0.7 else 0.45)
	if STAGE.beams[rarity] > 0 then
		beams(show, reel, color, STAGE.beams[rarity], STAGE.beamWidth[rarity] * (if show.ten then 0.55 else 1))
		sound("GachaBeam")
	end
	if STAGE.shower[rarity] > 0 then
		shower(show, color, math.floor(STAGE.shower[rarity] * scale * (if show.ten then STAGE.showerTen else 1)))
		task.delay(0.2, function()
			if active == show and show.alive() then
				sound("GachaShards")
			end
		end)
	end
	if not quick and STAGE.shakeReveal[rarity] > 0 then
		shake(show, STAGE.shakeReveal[rarity] * (if show.ten then 0.6 else 1), 0.45)
	end
end

-- 공개 때 화면 쪽: 당겨 본 실루엣 치움, 10회 위 숫자, 숨 고르는 칸이 없으면 덮개가 걷힘, 1회는 문구 자리에 '레어도 · 확률'
local function fullReveal(show: any, reel: any, quick: boolean)
	closeClear(show, reel)
	reel.nameLabel.Visible = true
	if show.ten then
		topCounter(show, reel.oneIn, reel.rarity - 1)
	end
	local holding = false
	for _, other in ipairs(show.reels) do
		if other.landed and not other.revealed and other.stage > 0 then
			holding = true
			break
		end
	end
	if not holding then
		veil(show, STAGE.veilSettle, 0.6, true)
		if show.edges then
			show.edgeBase = if show.revealBest >= TIER.Epic or reel.rarity >= TIER.Epic then 0.7 else 1
		end
	end
	if not show.ten then
		local label = show.caption
		if label and label.Parent and label.Visible then
			Ui.tween(label, 0.2, { TextTransparency = 1 })
			Ui.tween(show.captionStroke, 0.2, { Transparency = 1 })
		end
		local percent = reel.percent
		if percent then
			percent.Visible = true
			percent.Size = UDim2.fromOffset(820, 34)
			percent.TextSize = Ui.fitAny(percent.Text, 26, 14, 800)
		end
	end
	if not quick then
		fullBurst(show, reel, false)
	end
end

-- ------------------------------------------------------------ LUCKY 사다리 (멈춘 뒤 1/N 숫자)
-- 숫자 칸에 value 를 씀 (stage: 지금 LUCKY 단계 → 글자 크기·색, pop: 튀는 크기)
local function setCounter(show: any, reel: any, value: number, stage: number, pop: number)
	local counter = reel.counter
	local text = Gacha.oneInText(value)
	counter.Visible = true
	counter.Text = text
	if show.ten then
		counter.TextSize = Ui.fitAny(Ui.digitShape(text), 15, 9, reel.rect[3] - 6)
	elseif show.full then
		counter.TextSize = Ui.fitAny(Ui.digitShape(text, Enum.Font.GothamBlack), STAGE.counter[math.clamp(stage + 1, 1, #STAGE.counter)], 30, BIG_FULL.counterWidth - 20, nil, Enum.Font.GothamBlack)
	else
		counter.TextSize = Ui.fitAny(Ui.digitShape(text), COUNTER_SIZE[math.clamp(stage + 1, 1, #COUNTER_SIZE)], 24, BIG.counterWidth - 20)
	end
	counter.TextColor3 = if stage <= 0 then WHITE else Catalog.rarityText(stage + 1)
	local percent = reel.percent
	if percent and not show.full then -- 큰 무대는 숫자 아래가 단계 문구 자리 (% 는 공개 뒤 '레어도 · 확률' 줄로)
		percent.Visible = true
		percent.Text = Gacha.percent(1 / math.max(value, 1))
	end
	if pop > 1 then
		reel.counterPop.Scale = pop
		if pop > 1.2 then
			Ui.tween(reel.counterPop, 0.26, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		else
			Ui.tween(reel.counterPop, 0.09, { Scale = 1 })
		end
	end
end

-- 지금 숫자 글자 폭의 절반 (아직 안 그려졌으면 글자 수로 어림)
local function counterHalf(reel: any): number
	local counter = reel.counter
	local width = counter.TextBounds.X
	if width <= 0 then
		width = #counter.Text * counter.TextSize * 0.55
	end
	return width / 2
end

-- 숫자 뒤에 번지는 빛 (칸 안, 숫자 아래 층)
local function counterFlash(show: any, reel: any, color: Color3, opacity: number)
	local x, y = reel.counterAt.X - reel.rect[1], reel.counterAt.Y - reel.rect[2]
	local w = if show.ten then reel.rect[3] else math.max(counterHalf(reel) * 2 + 140, 280)
	local h = if show.ten then 36 else 130
	local glow = sprite(reel.cell, "CounterFlash", "Glow", color:Lerp(WHITE, 0.35), 1, opacity, Z_CELL + 1)
	glow.Position = UDim2.fromOffset(x, y)
	glow.Size = UDim2.fromOffset(w * 0.55, h * 0.55)
	Ui.tween(glow, 0.45, { Size = UDim2.fromOffset(w * 1.15, h * 1.15) })
	vanish(glow, 0.38, 0.07)
end

-- 멈춘 뒤 할 일 표: 1/1 부터 일반 범위를 셈 → (고급 이상) LUCKY 마다 다음 레어도 범위의 가장 작은 1/N 으로 뛰고 다시 오름 →
-- 끝 숫자(이 부품의 1/N)에 섬 → 공개. 숫자는 처음엔 빠르게, 끝으로 갈수록 천천히 바뀜 (타탁타탁)
local function ladder(show: any, reel: any, t: number)
	local spec = if show.ten then LADDER_TEN else LADDER
	local rarity = reel.rarity
	local final = math.max(1, reel.oneIn)
	local events = {}
	local at = t
	for stage = 0, rarity - 1 do
		local lo, hi = tierRange(stage + 1)
		local from = if stage == 0 then 1 else math.max(lo, 1)
		local to = math.max(if stage == rarity - 1 then final else hi, from)
		local climb = if stage == 0 then spec.count else spec.climb[stage]
		if stage == 0 then
			table.insert(events, { at = at, kind = "count", value = from, stage = 0, step = 0, steps = 1 })
		else
			table.insert(events, { at = at, kind = "lucky", value = from, stage = stage })
			at += spec.slam[stage]
		end
		local steps = math.min(spec.ticks[stage + 1], to - from)
		local prev = from
		for k = 1, steps do
			local u = k / steps
			local value = to
			if k < steps then
				value = math.floor(from * (to / from) ^ u * rng:NextNumber(0.93, 1) + 0.5)
				value = math.clamp(value, prev + 1, to - (steps - k))
			end
			prev = value
			table.insert(events, { at = at + climb * u ^ 1.5, kind = "count", value = value, stage = stage, step = k, steps = steps })
		end
		at += if steps > 0 then climb else climb * 0.4
	end
	table.insert(events, { at = at, kind = "lock", value = final, stage = rarity - 1 })
	reel.events = events
	reel.nextEvent = 1
	reel.revealAt = at + (if show.ten then LOCK_TEN else LOCK)[rarity]
end

-- 숫자가 한 번 오름: 소리 높이도 조금씩 올라감, 1회는 숫자에서 % 가 하나씩 튀어 오름
local function countUp(show: any, reel: any, event: any)
	local first = event.step == 0
	setCounter(show, reel, event.value, event.stage, if first then 1.3 elseif show.ten then 1.06 else 1.12)
	tick(1 + 0.07 * event.stage + 0.2 * event.step / math.max(event.steps, 1))
	if not show.ten and not first then
		local color = if event.stage == 0 then WHITE else rarityColor(event.stage + 1)
		local side = if rng:NextNumber() < 0.5 then -1 else 1
		local x = reel.counterAt.X + side * (counterHalf(reel) + rng:NextNumber(4, 26))
		percentPop(show, x, reel.counterAt.Y + rng:NextNumber(-10, 10), 1, color, 44, 16 + event.stage, "up", Z_BACK)
	end
	if show.full and show.ten then
		topCounter(show, event.value, event.stage)
	end
end

-- LUCKY! (stage 1 고급 · 2 희귀 · 3 초희귀 · 4 영웅 · 5 신화 · 6 전설): 글자가 꽝, % 가 사방으로 팍팍, 숫자가 다음 단계로 뛰고,
-- 줄·외곽선이 그 레어도 색, 뒤 빛이 커지고 실루엣이 떨림, 초희귀부터 둘레가 어두워지고 영웅부터 흔들림.
-- 마지막 단계(희귀 이상)에는 빛이 가운데로 빨려 듦 (레어도가 높을수록 많이)
local function lucky(show: any, reel: any, stage: number, value: number)
	local ten = show.ten
	local color = rarityColor(stage + 1)
	reel.stage = stage
	setCounter(show, reel, value, stage, if ten then 1.35 else 1.6)
	counterFlash(show, reel, color, if ten then 0.5 else 0.7)
	local cx, cy = reel.center.X, reel.center.Y
	if reel.luckyLabel and reel.luckyLabel.Parent then
		reel.luckyLabel:Destroy() -- 앞 단계 글자가 아직 떠 있으면 새 글자만 (겹쳐 보이지 않게)
	end
	reel.luckyLabel = luckyLabel(show, stage, cx, if ten then cy - 6 else cy - 10, not ten)
	percentPop(show, reel.counterAt.X, reel.counterAt.Y, if ten then 3 + math.floor(stage / 2) else 8 + 3 * stage, color,
		if ten then 56 else 170 + 28 * stage, if ten then 13 else 22 + 2.5 * stage, "side", if ten then Z_FRONT else Z_BACK, counterHalf(reel))
	-- 줄·외곽선·뒤 빛이 그 레어도 색으로
	local lineColor = color:Lerp(WHITE, 0.25)
	for _, line in ipairs(reel.lines) do
		line.BackgroundColor3 = lineColor
		local base = line.Size
		line.Size = UDim2.fromOffset(base.X.Offset * 2.2, base.Y.Offset)
		Ui.tween(line, 0.3, { Size = base })
	end
	for _, glow in ipairs(reel.glows) do
		glow.BackgroundColor3 = color
		glow.BackgroundTransparency = 0.45
		Ui.tween(glow, 0.5, { BackgroundTransparency = 0.7 })
	end
	if reel.shadowItem then
		tintShadow(reel.shadowItem, color:Lerp(WHITE, 0.2))
	end
	local holdGlow = reel.holdGlow
	if holdGlow == nil then
		holdGlow = sprite(reel.window, "HoldGlow", "Glow", color, reel.height * 0.6, 0.4, 0)
		holdGlow.Position = UDim2.fromScale(0.5, 0.5)
		reel.holdGlow = holdGlow
	end
	tintSprite(holdGlow, color)
	local glowSize = reel.height * (0.75 + 0.18 * stage)
	Ui.tween(holdGlow, 0.35, { Size = UDim2.fromOffset(glowSize, glowSize) })
	reel.tremble = (if ten then 0.35 else 0.6) * stage
	reel.bump.Scale = 1.05
	Ui.tween(reel.bump, 0.2, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	-- 초희귀부터 둘레가 어두워지고, 영웅부터 흔들림 (10회는 신화부터)
	local darkList = if ten then DARK_STAGE_TEN else DARK_STAGE
	local dark = darkList[math.clamp(stage, 1, #darkList)]
	if dark > 0 and not show.full then -- 큰 무대는 화면 덮개가 대신 (fullLucky)
		darken(show, reel, dark, 0.3)
	end
	if stage >= TIER.Epic - 1 and (not ten or stage >= TIER.Mythic - 1) then
		shake(show, if ten then 3 else 2 + 1.25 * (stage - 2), 0.3) -- 1회: 영웅 4.5 · 신화 5.75 · 전설 7
	end
	-- 마지막 단계(희귀 이상): 빛이 가운데로 빨려 듦
	if stage == reel.rarity - 1 and reel.rarity >= TIER.Rare then
		local hold = math.max(reel.revealAt - (os.clock() - show.t0), 0.3)
		local count = if ten then 6 else 6 + 2 * (reel.rarity - TIER.Rare) -- 1회: 희귀 6 … 전설 14
		for i = 1, count do
			local angle = i / count * math.pi * 2
			local star = sprite(show.layer, "Spark", "Star", if i % 2 == 0 then color else GOLD, if ten then 14 else 22, 1, Z_FRONT)
			local far = if ten then 120 else 230
			star.Position = UDim2.fromOffset(cx + math.cos(angle) * far, cy + math.sin(angle) * far)
			Ui.tween(star, hold, { Position = UDim2.fromOffset(cx, cy), Rotation = 180 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			vanish(star, 0.1, hold)
		end
	end
	if hasSound("Lucky") then
		sound("Lucky", nil, 1 + 0.1 * (stage - 1)) -- 갈수록 높게 (1 · 1.1 · … · 1.5)
	else
		State.emit("Sound", "Combo", { pitch = 0.85 + 0.08 * stage })
		if stage >= TIER.Epic - 1 and not ten then
			State.emit("Sound", "ItemUse")
		end
	end
	if show.full then
		fullLucky(show, reel, stage, value)
	end
end

-- 끝 숫자에 섬 (이 부품의 1/N 과 % 그대로)
local function lockCounter(show: any, reel: any, quick: boolean)
	local rarity = reel.rarity
	setCounter(show, reel, reel.oneIn, rarity - 1, if quick then 1 else 1.3)
	reel.locked = true
	if reel.percent then
		reel.percent.Text = Gacha.percent(reel.chance)
	end
	if quick then
		return
	end
	if rarity >= TIER.Uncommon then
		counterFlash(show, reel, rarityColor(rarity), if show.ten then 0.45 else 0.8)
	end
	tick(0.75)
	if show.full then
		closeLock(show, reel)
		if show.ten then
			topCounter(show, reel.oneIn, rarity - 1)
		end
	end
end

-- ------------------------------------------------------------ 멈춤 → LUCKY 사다리 → 공개
local function land(show: any, reel: any, t: number, quick: boolean)
	reel.landed = true
	place(reel, reel.target, 0)
	reel.shadowItem = landedItem(reel)
	if quick then
		reel.revealAt = t
		return
	end
	ladder(show, reel, t)
	sound("ReelStop", "PartPlace")
	if show.full then
		veil(show, STAGE.veilLand, 0.3)
	end
	reel.bump.Scale = 1.04
	Ui.tween(reel.bump, 0.16, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	setOpacity(reel.backLight, 0.6)
end

-- 공개 효과 (레어도가 높을수록 큼). quick 이면 작게 (건너뛰기)
local function burst(show: any, reel: any, quick: boolean)
	local rarity = reel.rarity
	local color = rarityColor(rarity)
	local fx = fxOf(show, rarity)
	local cx, cy = reel.center.X, reel.center.Y
	local size = if show.ten then 1 elseif show.full then STAGE.burstSize else 2.2 -- 효과 거리 배율
	local layer = show.layer
	local scale = if quick then 0.5 else 1
	local confettiCount = if quick then 0 else fx.confetti
	-- 폭죽·금빛 비도 터짐 조각 상한(POP_BUDGET) 안에서 (건너뛰기에서는 없음)
	local fireSparks = if show.ten then 6 else FIREWORK_SPARKS
	local fireCount = if quick then 0 else (fx.fireworks or 0)
	local rainCount = if quick then 0 else (fx.rain or 0)
	local room = popScale(show, math.floor(fx.sparks * scale) + math.floor(fx.streaks * scale) + confettiCount + fireCount * fireSparks + rainCount)
	scale *= room
	confettiCount = math.floor(confettiCount * room)
	fireSparks = math.floor(fireSparks * room)
	rainCount = math.floor(rainCount * room)
	-- 고리
	for i = 1, fx.rings do
		local ringColor = if i == 1 then color elseif i == 2 then GOLD else WHITE
		local delay = (i - 1) * 0.07
		task.delay(delay, function()
			if show.alive() then
				ring(layer, ringColor, cx, cy, 40 * size, (150 + 70 * i) * size, 0.5 + 0.06 * i, if show.ten then 3 else 5)
			end
		end)
	end
	-- 반짝이 별
	for i = 1, math.max(1, math.floor(fx.sparks * scale)) do
		local sparkColor = if i % 3 == 0 then GOLD elseif i % 3 == 1 then color else WHITE
		spark(layer, sparkColor, cx, cy, rng:NextNumber(0, math.pi * 2), rng:NextNumber(70, 150) * size,
			rng:NextNumber(12, 20) * (if show.ten then 0.8 else 1.4), rng:NextNumber(0.55, 0.85))
	end
	-- 불똥
	for i = 1, math.floor(fx.streaks * scale) do
		local angle = (i / math.max(fx.streaks, 1)) * math.pi * 2 + rng:NextNumber(-0.15, 0.15)
		streak(layer, if i % 2 == 0 then GOLD else color, cx, cy, angle, rng:NextNumber(110, 170) * size, (if show.ten then 46 else 90), 0.45)
	end
	-- 색종이·흔들림·판 번쩍·띠 글자 (건너뛰기에서는 하나로 모은 마지막 효과만)
	if not quick then
		if confettiCount > 0 then
			confetti(layer, cx, cy, confettiCount, if show.ten then 150 else 260, color)
		end
		if fx.shake > 0 then
			shake(show, fx.shake, if rarity >= TIER.Mythic then 0.45 else 0.3)
		end
		if fx.flash > 0 then
			local life = if rarity >= TIER.Mythic then 0.55 else 0.4
			if show.screen then
				-- 투명한 층: 판(900x610) 모양으로 번쩍이면 창처럼 보이므로 화면 전체를 옅게 (릴 뒤)
				local light = Ui.frame(show.screen, "Flash", {
					Size = UDim2.fromScale(1, 1),
					BackgroundColor3 = WHITE,
					BackgroundTransparency = 1 - fx.flash * SCREEN_FLASH,
					ZIndex = Z_FRONT,
				})
				Ui.tween(light, life, { BackgroundTransparency = 1 })
				dispose(light, life + 0.05)
			else
				flash(layer, 0, 0, 900, 610, fx.flash, life, Z_FRONT, 12)
			end
		end
		if fx.banner and rarity > show.bannerRarity then -- 10회: 더 높은 레어도가 나올 때만 다시
			show.bannerRarity = rarity
			banner(show, Lang.t(TIER_SHOUT[rarity]), color, show.bannerY)
		end
		if fireCount > 0 and fireSparks > 0 then
			fireworks(show, color, fireCount, fireSparks)
		end
		if rainCount > 0 then
			rain(show, color, rainCount)
		end
	end
	-- 단계별 효과 (건너뛰어도 남는 것): 레어도 도장(1회) · 빛기둥 · 둘레를 도는 별 · 판 둘레 빛 · 테두리 반짝임
	if fx.stamp and not show.ten then
		stamp(show, reel, rarity, fx.stamp)
	end
	if fx.pillars then
		pillars(show, reel, color, fx.pillars)
	end
	if fx.orbit then
		orbiters(show, reel, color, fx.orbit)
	end
	if fx.edge then
		edgeGlow(show, rarity, fx.edge)
	end
	if fx.shimmer then
		table.insert(show.spinners, { stroke = reel.edge, speed = 0, shimmer = color, phase = rng:NextNumber(0, 6) })
	end
	-- 뒤에 남아 도는 빛살·빛 (확인을 누를 때까지)
	local w, h = reel.rect[3], reel.rect[4]
	local big = math.max(w, h)
	if rarity >= TIER.Uncommon then
		local glow = sprite(layer, "Glow", "Glow", color, big * (if show.ten then 1.5 else 1.7), 0.55, Z_BACK)
		glow.Position = UDim2.fromOffset(cx, cy)
		table.insert(show.spinners, { obj = glow, speed = 0, pulse = 0.5, base = 0.55, phase = rng:NextNumber(0, 6) })
	end
	for i = 1, fx.rays do
		-- 겹마다 조금 더 크고 반대로 돎 (셋째 겹은 전설만: 흰빛으로 천천히)
		local rayColor = if i == 3 then WHITE elseif i == 2 or rarity >= TIER.Legend then GOLD else color
		local rays = sprite(layer, "Rays", "Rays", rayColor, big * (if show.ten then 1.45 else 1.9) * (1 + 0.15 * (i - 1)),
			if i == 3 then 0.35 elseif rarity >= TIER.Epic then 0.75 else 0.4, Z_BACK)
		rays.Position = UDim2.fromOffset(cx, cy)
		rays.Rotation = if i == 2 then 11.25 elseif i == 3 then 22.5 else 0
		table.insert(show.spinners, { obj = rays, speed = if i == 2 then -14 elseif i == 3 then 8 else 20 })
	end
	if fx.burst then
		local star = sprite(layer, "Burst", "Burst", GOLD, big * (if show.ten then 1.2 else 1.35), 0.55, Z_BACK)
		star.Position = UDim2.fromOffset(cx, cy)
		table.insert(show.spinners, { obj = star, speed = 8, pulse = 0.25, base = 0.55, phase = 0 })
	end
	-- 둘레에 반짝이는 별
	for i = 1, fx.twinkles do
		local angle = i / math.max(fx.twinkles, 1) * math.pi * 2 + 0.4
		local twinkle = sprite(layer, "Twinkle", "Star", if i % 2 == 0 then GOLD else WHITE, if show.ten then 16 else 26, 0, Z_FRONT)
		local rx, ry = w * 0.55, h * 0.52
		twinkle.Position = UDim2.fromOffset(cx + math.cos(angle) * rx, cy + math.sin(angle) * ry)
		table.insert(show.spinners, { obj = twinkle, speed = 30, pulse = 1, base = 0.5, phase = i * 1.7, twinkle = true })
	end
end

local function reveal(show: any, reel: any, quick: boolean)
	reel.revealed = true
	reel.tremble = 0
	local rarity = reel.rarity
	local color = rarityColor(rarity)
	local result = reel.result
	local variant = reel.variant
	local window = reel.window
	if not reel.locked then
		lockCounter(show, reel, true)
	end
	-- 실루엣이 커지며 벗겨지고, 창이 하얗게 번쩍. 이웃 실루엣·뒤 빛은 치움 (창이 더는 안 잘라서)
	for _, item in ipairs(reel.items) do
		if item ~= reel.shadowItem then
			item:Destroy()
		end
	end
	local shadow = reel.shadowItem
	if shadow then
		shadow.Position = UDim2.fromScale(0.5, 0.5)
		local art = shadow:FindFirstChild("Art")
		if art then
			art:SetAttribute("Revealed", true)
			local fade = art:FindFirstChild("Fade")
			if fade then
				fade:Destroy()
			end
		end
		Ui.tween(shadow, 0.3, { Size = UDim2.fromOffset(reel.shadow * 1.35, reel.shadow * 1.35) })
		vanish(shadow, 0.28)
	end
	reel.items = {}
	for _, obj in ipairs({ reel.backLight, reel.holdGlow }) do
		if obj and obj.Parent then
			obj:Destroy()
		end
	end
	reel.holdGlow = nil
	if reel.shade then
		reel.shade = false
		show.shadeHolders -= 1
		if show.shadeHolders <= 0 and show.shade then
			vanish(show.shade, 0.4)
			show.shade = nil
			show.shadeLevel = 0
		end
	end
	-- 양옆 세로 줄은 번쩍하고 사라짐 (칸이 테두리 있는 결과 카드가 됨)
	for _, line in ipairs(reel.lines) do
		line.BackgroundColor3 = WHITE
		vanish(line, 0.3)
	end
	for _, glow in ipairs(reel.glows) do
		vanish(glow, 0.3)
	end
	reel.lines, reel.glows = {}, {}
	flash(reel.cell, window.Position.X.Offset, window.Position.Y.Offset, reel.width, reel.height, 0.95, 0.45, Z_CELL + 3, 10)
	window.ClipsDescendants = false -- 튀어나오는 그림이 창보다 잠깐 커져도 잘리지 않게 (이제 릴은 없음)
	window.BackgroundColor3 = color:Lerp(DARK, 0.45)
	Ui.tween(window, 0.3, { BackgroundTransparency = 0 })
	-- 색이 든 부품 그림이 튀어나옴
	if variant then
		local icon = PartIcon.make(window, variant, reel.icon)
		icon.AnchorPoint = Vector2.new(0.5, 0.5)
		icon.Position = UDim2.fromScale(0.5, 0.5)
		icon.ZIndex = 3
		local pop = Ui.make("UIScale", { Scale = 0.3, Parent = icon })
		Ui.tween(pop, if quick then 0.2 else 0.38, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	end
	-- 칸이 결과 카드가 됨: 레어도 색 테두리·바탕, 레어도·이름·결과 글자
	local cell = reel.cell
	cell.Name = "ResultCard"
	cell:SetAttribute("Rarity", rarity)
	cell:SetAttribute("Kind", result.kind)
	cell:SetAttribute("Variant", result.id)
	cell:SetAttribute("OneIn", reel.oneIn)
	cell.BackgroundColor3 = color:Lerp(DARK, 0.8)
	Ui.tween(cell, 0.25, { BackgroundTransparency = 0 })
	reel.edge.Color = color
	reel.edge.Thickness = if rarity >= TIER.Epic then 3 else 2
	Ui.tween(reel.edge, 0.25, { Transparency = 0 })
	local big = reel.big
	reel.rarityLabel.Text = Lang.t(RARITY_NAMES[rarity])
	reel.rarityLabel.TextColor3 = Catalog.rarityText(rarity)
	local cardName = if variant then Lang.t(variant.Name) else tostring(result.id)
	reel.nameLabel.Text = cardName
	reel.nameLabel.TextColor3 = C.Text
	reel.nameLabel.TextSize = Ui.fitText(cardName, if big then 26 else 14, if big then 16 else 10, reel.rect[3] - 8)
	local outcome, outcomeColor = show.outcome(result, big)
	reel.outcomeLabel.Text = outcome
	reel.outcomeLabel.TextColor3 = outcomeColor
	local namePop = Ui.make("UIScale", { Scale = 0.6, Parent = reel.nameLabel })
	Ui.tween(namePop, 0.25, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	-- 1회: 숫자 아래 작은 글자가 '레어도 · 확률%' 로 (레어도 색)
	if reel.percent then
		local text = Lang.t(RARITY_NAMES[rarity]) .. " · " .. Gacha.percent(reel.chance)
		reel.percent.Text = text
		reel.percent.TextSize = Ui.fitAny(text, 18, 12, 400)
		reel.percent.TextColor3 = Catalog.rarityText(rarity)
		reel.percent.Font = Ui.Font
		local subPop = Ui.make("UIScale", { Scale = 0.6, Parent = reel.percent })
		Ui.tween(subPop, 0.25, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	end
	-- 특성 표 (Config.Traits, Nick 12-11 "아이템간 특성을 추가할것"): 릴 창 아래쪽에 '추진 +5%' (특성 없는 기본 부품은 없음)
	local traitInfo = if variant then Traits.get(variant.Trait) else nil
	if traitInfo and variant then
		local rgb = traitInfo.Color
		local traitColor = Color3.fromRGB(rgb[1], rgb[2], rgb[3])
		local traitText = Lang.t(traitInfo.Name) .. " +" .. Traits.percentText(Traits.value(traitInfo.Id, variant.Rarity)) .. "%"
		local tagWidth = if big then 150 else reel.width - 8
		local traitTag = Ui.label(cell, "TraitTag", traitText, Ui.fitAny(traitText, if big then 16 else 10, if big then 11 else 8, tagWidth - 8), {
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromOffset(window.Position.X.Offset + reel.width / 2, window.Position.Y.Offset + reel.height - 4),
			Size = UDim2.fromOffset(tagWidth, if big then 24 else 14),
			BackgroundColor3 = traitColor:Lerp(DARK, 0.75),
			BackgroundTransparency = 0.1,
			TextColor3 = traitColor,
			TextStrokeTransparency = 1,
			ZIndex = Z_CELL + 2,
		})
		traitTag:SetAttribute("Trait", traitInfo.Id)
		cell:SetAttribute("Trait", traitInfo.Id)
		Ui.corner(traitTag, 6)
	end
	if result.isNew then
		local tag = Ui.label(cell, "NewTag", Lang.t("도감 NEW"), if big then 16 else 11, {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -4, 0, if big then 4 else 22),
			Size = UDim2.fromOffset(if big then 86 else 58, if big then 24 else 16),
			BackgroundColor3 = BuildUi.MineColor,
			BackgroundTransparency = 0,
			TextStrokeTransparency = 1,
			ZIndex = Z_CELL + 2,
		})
		Ui.corner(tag, 6)
	end
	if show.full then
		fullReveal(show, reel, quick)
	end
	burst(show, reel, quick)
	if quick then
		return
	end
	revealSound(show, rarity)
end

-- 모두 열렸을 때: 건너뛰기 버튼을 치우고 GachaUi 에 알림 (확인 버튼·지금 부품 줄)
local function finish(show: any)
	show.finished = true
	if show.skip and show.skip.Parent then
		show.skip:Destroy()
	end
	if show.hint and show.hint.Parent then
		show.hint:Destroy()
	end
	show.onDone()
end

-- 화면을 누르면: 아직 안 열린 릴을 모두 그 칸에 세우고 끝 숫자로 한꺼번에 열기 (효과는 작게, 가장 높은 레어도로 한 번 크게:
-- 고급 이상이면 그 단계의 LUCKY 글자 하나)
local function skipAll(show: any)
	if show.skipped or show.finished then
		return
	end
	show.skipped = true
	local t = os.clock() - show.t0
	local bestReel = nil
	for _, reel in ipairs(show.reels) do
		if not reel.revealed then
			if not reel.landed then
				land(show, reel, t, true)
			end
			reveal(show, reel, true)
			if bestReel == nil or reel.rarity > bestReel.rarity then
				bestReel = reel
			end
		end
	end
	if bestReel then
		local fx = fxOf(show, bestReel.rarity)
		local color = rarityColor(bestReel.rarity)
		local cx, cy = bestReel.center.X, bestReel.center.Y
		local count = math.floor(fx.confetti * popScale(show, fx.confetti))
		if count > 0 then
			confetti(show.layer, cx, cy, count, if show.ten then 150 else 260, color)
		end
		if bestReel.rarity >= TIER.Uncommon then
			luckyLabel(show, bestReel.rarity - 1, cx, if show.ten then cy - 6 else cy - 10, not show.ten)
		end
		if fx.banner and bestReel.rarity > show.bannerRarity then
			show.bannerRarity = bestReel.rarity
			banner(show, Lang.t(TIER_SHOUT[bestReel.rarity]), color, show.bannerY)
		end
		local name, pitch = revealName(bestReel.rarity)
		sound(name, if bestReel.rarity >= TIER.Epic then "Combo" else "MissionSuccess", if pitch ~= 1 then pitch else nil)
		if show.full then
			fullBurst(show, bestReel, true)
		end
	end
	show.finishAt = t + SKIP_FINISH
end

-- 그 판(layer)의 연출을 바로 끝까지 (아직 안 열린 릴을 모두 그 칸에 세우고 열기: 화면을 누른 것과 같음). 다른 판의 연출이면 그대로.
-- 층 돌파 뽑기(client/AirGacha)가 미션이 다시 뜰 때까지 다 못 열었거나 충격파에 잡혔을 때 부름
function GachaSlot.skip(layer: Instance)
	local show = active
	if show and show.layer == layer and show.alive() then
		skipAll(show)
	end
end

-- 그 판(layer)의 연출이 아직 돌고 있는지 (다른 판의 연출이 시작되면 그쪽으로 넘어가 false)
function GachaSlot.playing(layer: Instance): boolean
	return active ~= nil and active.layer == layer
end

-- 다른 연출이 아직 다 안 열린 채 돌고 있는지 (뽑기 창 결과: 층 돌파 뽑기는 그 연출을 끊지 않게 끝날 때까지 기다림)
function GachaSlot.busy(): boolean
	local show = active
	return show ~= nil and not show.finished and show.layer.Parent ~= nil and show.alive()
end

-- 큰 무대 깔기 (opts.full): 결과 판 뒤 = 화면 덮개(누르면 바로 멈춤) + 물듦 · 당겨 본 실루엣 · 빛기둥 · 둘레 빛, 앞 = 번쩍 · 쏟아지는 조각.
-- 판 안에는 단계 문구, 10회는 위쪽 큰 1/N. 판 그림(바탕·테두리)은 GachaUi 가 뺌
local function clearFull(show: any)
	for _, key in ipairs({ "back", "front" }) do
		local obj = show[key]
		if obj and obj.Parent then
			obj:Destroy()
		end
	end
	show.edges = nil
	if stageShow == show then
		stageShow = nil
	end
end

local function setupFull(show: any, opts: any)
	if stageShow and stageShow ~= show then
		clearFull(stageShow)
	end
	show.full = opts.full == true
	if not show.full then
		return
	end
	stageShow = show
	local layer = show.layer
	show.layerW = layer.Size.X.Offset
	show.layerH = layer.Size.Y.Offset
	show.veilLevel = 1
	show.edgeBase = 1
	show.luckyBest = 0
	show.revealBest = 0
	show.closeTremble = 0
	local back = Ui.make("TextButton", {
		Name = "SlotStage",
		Text = "",
		AutoButtonColor = false,
		BorderSizePixel = 0,
		BackgroundColor3 = INK,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = layer.ZIndex - 1,
		Parent = layer.Parent,
	})
	back.Activated:Connect(function()
		if show.alive() and active == show then
			skipAll(show) -- 덮개를 눌러도 바로 멈춤 (판 밖 어디든)
		end
	end)
	show.back = back
	show.wash = Ui.frame(back, "Wash", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE, ZIndex = 1 })
	show.closeHolder = Ui.frame(back, "CloseUp", { Size = UDim2.fromScale(1, 1), ZIndex = 2 })
	show.beamHolder = Ui.frame(back, "Beams", { Size = UDim2.fromScale(1, 1), ZIndex = 3 })
	show.front = Ui.frame(layer.Parent, "SlotStageFront", { Size = UDim2.fromScale(1, 1), ZIndex = layer.ZIndex + 1 })
	veil(show, STAGE.veilOpen, 0.25)
	-- 단계 문구 (LUCKY 마다 바뀜)
	local label = Ui.label(layer, "StageCaption", "", STAGE.caption[1], {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(show.layerW / 2, if show.ten then STAGE.tenCaptionY else STAGE.captionY),
		Size = UDim2.fromOffset(880, 64),
		Font = Enum.Font.GothamBlack,
		TextStrokeTransparency = 1,
		ZIndex = Z_BANNER,
		Visible = false,
	})
	show.captionStroke = Ui.make("UIStroke", { Color = DARK, Thickness = 4, ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual, Parent = label })
	show.captionPop = Ui.make("UIScale", { Parent = label })
	show.caption = label
	if show.ten then
		local top = Ui.label(layer, "TopOneIn", "", STAGE.counterTen[1], {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(show.layerW / 2, STAGE.tenCounterY),
			Size = UDim2.fromOffset(880, 90),
			Font = Enum.Font.GothamBlack,
			TextColor3 = WHITE,
			TextStrokeTransparency = 1,
			ZIndex = Z_BANNER,
		})
		Ui.make("UIStroke", { Color = DARK, Thickness = 4, ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual, Parent = top })
		show.top = { label = top, pop = Ui.make("UIScale", { Parent = top }), value = 0, stage = 0 }
	end
end

-- 매 프레임 (큰 무대): 화면 둘레 빛이 숨 쉬고, 당겨 본 실루엣은 떨리며 화면 흔들림을 따라감
local function fullStep(show: any, now: number)
	if show.edges then
		local level = math.clamp(show.edgeBase + 0.2 * (0.5 + 0.5 * math.sin(now * 3.4)), 0, 1)
		for _, frame in ipairs(show.edges) do
			frame.BackgroundTransparency = level
		end
	end
	local holder = show.closeHolder
	if holder and holder.Parent then
		local x, y = 0, 0
		if now < show.shakeUntil then
			local amp = show.shakeAmp * (show.shakeUntil - now) / show.shakeLen
			x, y = rng:NextNumber(-amp, amp), rng:NextNumber(-amp, amp)
		end
		local tremble = show.closeTremble
		if tremble > 0 then
			x += rng:NextNumber(-tremble, tremble)
			y += rng:NextNumber(-tremble, tremble)
		end
		holder.Position = UDim2.fromOffset(x, y)
	end
end

-- ------------------------------------------------------------ 연출 시작
-- 여러 개(10회·층 돌파 뽑기) 칸 index 의 자리: 판(900 너비) 안의 x, y, 너비, 높이. 한 줄에 TEN.perRow 개씩 가운데 맞춤,
-- top = 첫 줄 위 끝 (안 주면 결과 판의 TEN.top)
function GachaSlot.cellRect(index: number, count: number, top: number?): (number, number, number, number)
	local row = math.floor((index - 1) / TEN.perRow)
	local col = (index - 1) % TEN.perRow
	local inRow = math.min(TEN.perRow, count - row * TEN.perRow)
	local left = (900 - (inRow * TEN.cellW + (inRow - 1) * TEN.gap)) / 2
	return left + col * (TEN.cellW + TEN.gap), (top or TEN.top) + row * (TEN.cellH + TEN.gap), TEN.cellW, TEN.cellH
end

-- layer: GachaUi 결과 판 (900x610). opts = { typeId, results, alive(), outcome(result, big) → (글자, 색), onDone() }
-- 층 돌파 뽑기(투명한 층)는 더해서: top = 릴 줄 위 끝, noSkip = 누르는 칸·안내 없음, screen = 판 밖 화면 전체 (판 뒤에 깔린 칸:
-- 둘레 어둠·판 둘레 빛·번쩍임을 여기에), bannerY = 레어도 띠 글자 높이 (안 주면 40, 결과 판 제목 자리)
function GachaSlot.play(layer: Frame, opts: any)
	local results = if type(opts.results) == "table" then opts.results else {}
	local ten = #results > 1
	local top: number? = if type(opts.top) == "number" then opts.top else nil
	local show: any = {
		layer = layer,
		screen = if typeof(opts.screen) == "Instance" then opts.screen else nil,
		bannerY = if type(opts.bannerY) == "number" then opts.bannerY else 40,
		fireY = if top then { top - 50, top + TEN.cellH + 50 } else { 96, 330 }, -- 폭죽이 터지는 높이 범위 (판 안)
		typeId = opts.typeId,
		ten = ten,
		alive = opts.alive,
		outcome = opts.outcome,
		onDone = opts.onDone,
		t0 = os.clock(),
		reels = {},
		spinners = {}, -- 뒤에서 도는 빛살·반짝이는 별 (매 프레임)
		basePosition = layer.Position,
		shakeUntil = 0,
		shakeAmp = 0,
		shakeLen = 0.3,
		finished = false,
		skipped = false,
		pops = {}, -- 최근에 만든 터짐 조각 { at, count } (POP_BUDGET)
		shade = nil, -- LUCKY 때 판을 덮는 어둠 (하나)
		shadeLevel = 0,
		shadeHolders = 0,
		bannerRarity = 0, -- 띠 글자를 띄운 가장 높은 레어도
		edge = nil, -- 판 둘레 빛 (영웅부터, 하나)
	}
	if active and active ~= show then
		spinLoop(active, false)
	end
	active = show
	setupFull(show, opts) -- opts.full: 화면 전체 무대 (뽑기 창 결과)
	local best = 1
	if ten then
		local count = #results
		for index, result in ipairs(results) do
			local x, y, w, h = GachaSlot.cellRect(index, count, top)
			local reel = makeReel(show, TEN, false, result, x, y, w, h)
			local start = SPIN_AT + (index - 1) * WAVE
			-- 멈추기 시작: 첫 릴은 CRUISE_TEN 뒤, 다음 릴은 STAGGER 씩 늦게 (돌기 시작이 늦은 만큼은 빼서 차례가 고르게)
			local decelAt = ACCEL + CRUISE_TEN + (index - 1) * (STAGGER - WAVE)
			plan(reel, start, decelAt, DECEL_TEN[reel.rarity])
			table.insert(show.reels, reel)
			best = math.max(best, reel.rarity)
		end
	elseif results[1] then
		local c = BIG.cell
		local reel = makeReel(show, BIG, true, results[1], c[1], c[2], c[3], c[4])
		plan(reel, SPIN_AT, ACCEL + CRUISE, DECEL[reel.rarity])
		table.insert(show.reels, reel)
		best = reel.rarity
	end
	show.best = best
	-- 릴이 살짝 커지며 나타남
	for _, reel in ipairs(show.reels) do
		reel.bump.Scale = 0.9
		Ui.tween(reel.bump, 0.25, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		place(reel, 0, 0) -- 처음 모습 (돌기 전)
	end
	State.emit("Sound", "Press")
	spinLoop(show, true)
	if opts.noSkip then
		return -- 층 돌파 뽑기: 누르는 칸 없음 (아래 화면의 부스터 버튼 등을 막지 않게)
	end
	-- 연출 중 아무 데나 누르면 바로 열기
	show.hint = Ui.label(layer, "SkipHint", Lang.t("누르면 바로 멈춰요"), 15, {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -18),
		Size = UDim2.fromOffset(300, 22),
		TextColor3 = C.Dim,
		Font = Ui.FontLight,
		ZIndex = Z_SKIP,
	})
	local skip = Ui.make("TextButton", {
		Name = "SkipTap",
		Text = "",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = Z_SKIP,
		Parent = layer,
	})
	skip.Activated:Connect(function()
		if active == show and show.alive() then
			skipAll(show)
		end
	end)
	show.skip = skip
end

-- ------------------------------------------------------------ 매 프레임
local function stepShow(show: any, dt: number)
	local now = os.clock()
	local t = now - show.t0
	local allOpen = true
	for _, reel in ipairs(show.reels) do
		if not reel.revealed then
			allOpen = false
			if not reel.landed then
				local offset, speed, stage = motion(reel, t)
				if stage == "done" then
					land(show, reel, t, false)
				else
					place(reel, offset, speed)
					local center = math.floor(offset + 0.5)
					if center ~= reel.lastCenter then
						reel.lastCenter = center
						if speed > 0 and speed < TICK_SPEED then
							tick(0.8)
						end
					end
				end
			end
			if reel.landed and not reel.revealed then
				-- LUCKY 사다리: 때가 된 일을 차례로
				local events = reel.events
				while events and reel.nextEvent <= #events and events[reel.nextEvent].at <= t do
					local event = events[reel.nextEvent]
					reel.nextEvent += 1
					if event.kind == "count" then
						countUp(show, reel, event)
					elseif event.kind == "lucky" then
						lucky(show, reel, event.stage, event.value)
					else
						lockCounter(show, reel, false)
					end
				end
				if t >= reel.revealAt then
					reveal(show, reel, false)
				elseif reel.tremble > 0 and reel.shadowItem then
					local amp = reel.tremble
					reel.shadowItem.Position = UDim2.fromOffset(reel.width / 2 + rng:NextNumber(-amp, amp), reel.height / 2 + rng:NextNumber(-amp, amp))
				end
			end
		end
	end
	if show.spinSound then
		local spinning = false
		for _, reel in ipairs(show.reels) do
			if not reel.landed then
				spinning = true
				break
			end
		end
		if not spinning then
			spinLoop(show, false)
		end
	end
	if allOpen and not show.finished then
		if show.finishAt == nil then
			show.finishAt = t + (if show.ten then FINISH_TEN else FINISH)[show.best]
		elseif t >= show.finishAt then
			finish(show)
		end
	end
	-- 뒤 빛살은 돌고, 빛·별은 숨 쉬듯 밝아졌다 어두워짐
	for _, spin in ipairs(show.spinners) do
		local obj = spin.obj
		local stroke = spin.stroke
		if stroke then
			-- 테두리 (판 둘레 빛 · 전설 카드 테두리 반짝임): 숨 쉬듯 밝아지거나, 레어도 색과 흰빛 사이를 오감
			if stroke.Parent then
				local wave = 0.5 + 0.5 * math.sin(now * 3 + spin.phase)
				if spin.shimmer then
					stroke.Color = spin.shimmer:Lerp(WHITE, 0.7 * wave)
				else
					stroke.Transparency = 1 - math.clamp(spin.base + (wave - 0.5) * spin.pulse, 0, 1)
				end
			end
		elseif obj.Parent then
			if spin.speed ~= 0 then
				obj.Rotation += spin.speed * dt
			end
			if spin.pulse then
				local wave = 0.5 + 0.5 * math.sin(now * (if spin.twinkle then 5 else 2.4) + spin.phase)
				setOpacity(obj, math.clamp(spin.base + (wave - 0.5) * spin.pulse, 0, 1))
			end
			local orbit = spin.orbit
			if orbit then
				local angle = orbit.phase + (now - show.t0) * orbit.rate
				obj.Position = UDim2.fromOffset(orbit.cx + math.cos(angle) * orbit.rx, orbit.cy + math.sin(angle) * orbit.ry)
			end
		end
	end
	-- 흔들림 (끝나면 제자리)
	if now < show.shakeUntil then
		local amp = show.shakeAmp * (show.shakeUntil - now) / show.shakeLen
		local base = show.basePosition
		show.layer.Position = UDim2.new(base.X.Scale, base.X.Offset + rng:NextNumber(-amp, amp), base.Y.Scale, base.Y.Offset + rng:NextNumber(-amp, amp))
		show.shaking = true
	elseif show.shaking then
		show.shaking = false
		show.layer.Position = show.basePosition
	end
	if show.full then
		fullStep(show, now)
	end
end

-- 뽑기 창 작은 릴: IDLE_GAP 마다 한 칸씩 툭 내려감
local IDLE_GAP = 1.3
local IDLE_STEP = 0.4

local function stepIdle(reel: any, panelOpen: boolean)
	if not panelOpen or not reel.window.Parent then
		return
	end
	local now = os.clock()
	if now >= reel.nextStep then
		reel.nextStep = now + IDLE_GAP
		reel.stepFrom = reel.offset
		reel.stepAt = now
	end
	local target = reel.stepFrom + 1
	local u = math.clamp((now - reel.stepAt) / IDLE_STEP, 0, 1)
	-- 살짝 지나쳤다 돌아오는 멈춤 (Back)
	local s = 1.6
	local ease = 1 + (s + 1) * (u - 1) ^ 3 + s * (u - 1) ^ 2
	reel.offset = if u >= 1 then target else reel.stepFrom + ease
	place(reel, reel.offset, 0)
end

function GachaSlot.update(dt: number, panelOpen: boolean?)
	local show = active
	if show then
		if not show.alive() or not show.layer.Parent then
			if show.shaking then
				show.layer.Position = show.basePosition
			end
			spinLoop(show, false)
			clearFull(show) -- 큰 무대는 결과 판 밖이라 따로 치움
			active = nil
		else
			stepShow(show, dt)
		end
	end
	if idleReel then
		stepIdle(idleReel, panelOpen == true)
	end
end

-- 뽑기 창의 작은 릴 (width x height): 판 그림 없이 양옆 세로 줄, 고른 종류 모양의 실루엣이 천천히 돌고 위아래 이웃이 흐리게 보임
local IDLE_SPEC = { line = 2, lineGap = 6, lineOver = 0, glow = true }

function GachaSlot.idle(parent: Instance, width: number, height: number, typeId: string): Frame
	local holder = Ui.frame(parent, "SlotWindow", {
		Size = UDim2.fromOffset(width, height),
	})
	local inset = IDLE_SPEC.lineGap + IDLE_SPEC.line * 3
	local innerW = width - 2 * inset
	sideLines(holder, inset, 0, innerW, height, IDLE_SPEC, 1)
	local window = Ui.frame(holder, "Window", {
		Position = UDim2.fromOffset(inset, 0),
		Size = UDim2.fromOffset(innerW, height),
		ClipsDescendants = true,
		ZIndex = 2,
	})
	local shadowPx = math.floor(math.min(innerW, height * 0.6))
	local backLight = sprite(window, "BackLight", "Glow", BACK_LIGHT, shadowPx * 1.6, 0.45, 0)
	backLight.Position = UDim2.fromScale(0.5, 0.5)
	local items = {}
	for k = 1, POOL do
		local item = newShadow(window, typeId, 1, shadowPx)
		item.Visible = false
		items[k] = item
	end
	idleReel = {
		window = window,
		items = items,
		index = {},
		fadeSide = {},
		shapes = {},
		typeId = typeId,
		width = innerW,
		height = height,
		shadow = shadowPx,
		pitch = math.floor(shadowPx * 1.12),
		speed = 1,
		offset = 0,
		stepFrom = 0,
		stepAt = -math.huge,
		nextStep = os.clock() + IDLE_GAP,
	}
	place(idleReel, 0, 0)
	return holder
end

-- 뽑기 창에서 고른 종류가 바뀌면 작은 릴의 모양도 그 종류로
function GachaSlot.idleType(typeId: string)
	local reel = idleReel
	if reel == nil or reel.typeId == typeId then
		return
	end
	reel.typeId = typeId
	reel.shapes = {}
	reel.index = {}
	reel.fadeSide = {}
	place(reel, reel.offset, 0)
end

return GachaSlot
