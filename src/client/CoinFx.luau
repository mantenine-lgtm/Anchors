-- 보유 코인 칸과 비행 중 코인 연출: 화면 오른쪽 위 티켓 칸 옆에 '보유 코인' 칸을 늘 두고, 그 바로 아래에 이번 비행으로
-- 번 코인을 상자 없이 '+N' 글자로만 둡니다 (Nick 12-04: 보유 코인 칸과 같은 칸으로 두지 말고 그 밑에 + 숫자만, 대신 잘 보이게
-- -> 보유 코인 숫자보다 큰 굵은 글자 + 어두운 외곽선, 코인이 닿을 때마다 커졌다 돌아오며 번쩍임). 탄 사람에게 비행 ~ 정산 동안 보임.
-- - 코인이 늘 때마다(거리·부스터·미션 보너스) 코인이 내 캐릭터 머리에서 튀어올라 잠깐 떠 있다가 보유 코인 칸의 코인 그림으로
--   날아가 쌓입니다. '+N' 숫자는 코인이 칸에 닿을 때 오르고, 보유 코인 숫자도 같이 오름 (비행 전 보유 코인 + 이번 비행).
-- - 거리 코인: 거리만큼 쌓이는 코인은 0.3초마다 모아 작게(1~4개) 튀어오릅니다.
-- - 부스터 코인: 부스터로 더 번 코인(서버가 알려 주는 '그 부스터 하나만 안 쓴 비행'과의 거리 차이, 황금 항로는 늘어난 코인)은
--   부스터 색으로 잠깐 모았다가 한꺼번에 크게 튀어오릅니다 (쓴 사람을 비추는 클로즈업이 끝나 카메라가 내 캐릭터로 돌아온 뒤에).
-- - 미션 보너스 (Nick 11-29): 미션에 성공하면 서버가 보너스 코인(Config.Rewards.MissionBonusShare)을 알려 주고, 그 코인이 부스터 코인처럼
--   초록 빛무리로 튀어오릅니다.
-- - 부스터 보너스 (Nick 11-30 "부스터 1개당 4~5배 보상"): 누가 부스터를 쓰면 탄 사람 모두가 예상 코인의 몇 배
--   (Config.Rewards.BoosterBonusShare)를 받습니다. 서버가 Bonus_<Id> 로 알려 주면 그 부스터의 첫 무더기에 함께 실어 가장 크게
--   튀어오릅니다 ('+N 터보 엔진'). 거리·부스터 거리 코인(earned·claimed)과는 따로 셈.
-- - 대기권 층 돌파 보너스 (Nick 12-09 "xxx 돌파! 하면서 보너스 코인 더 지급"): 로켓이 대기층(Config.AirLayers)을 뚫으면 서버가
--   AirBroken(뚫은 층 수)·AirBonus_<층>으로 알려 주고, 'OO 돌파!' 글자(AirBreak)가 뜬 뒤 그 층 색 빛무리로 튀어오릅니다
--   ('+N 대류권 돌파'). 이것도 따로 셈.
-- - 기본 카메라가 내 캐릭터를 비추면 머리 위에 '+N'(부스터면 '+N 터보 엔진')이 뜨고, 아니면(바깥 시점·클로즈업) 그 '+N'은
--   이번 비행 '+N' 아래에 뜹니다. 바깥 시점에서는 로켓 안 내 자리에서, 내 캐릭터가 화면에 없으면 화면 가운데에서 튀어오릅니다.
-- - 한 번에 들어오는 코인이 많을수록 코인 수·크기·튀어오르는 높이와 폭·글자·고리·반짝임·소리가 커지고, 적으면 작게 들어옵니다.
--   크기는 이번 판 예상 코인(조립 때 예상 거리 × CoinsPerKm)에 대한 비율이라 장비가 좋아져도 같은 비율이면 같은 느낌입니다.
-- - 숫자는 정산과 같은 계산(Scoring.liveCoins, 자리 비움이면 절반, 이번 판 행성 규칙의 코인 배율 State.rules().Coins)이라
--   비행이 끝나면 이번 비행 '+N'은 정산 화면의 '코인 +N'과, 보유 코인은 서버의 보유 코인과 같아집니다 (정산 코인을 두 번 세지 않음).
--   효과 크기의 기준(예상 코인)에는 행성 코인 배율을 넣지 않아서, 코인이 많은 행성에서는 같은 거리에도 코인이 더 크게 튀어오름
--   (행성마다 다른 규칙은 숫자로 보여 주지 않고 이렇게 느껴지게, Nick 11-29).
-- 수치는 Config.CoinFx. 보유 코인 칸은 모두에게 보이고, 이번 비행 '+N'과 날아오는 코인은 탄 사람에게만 (관전자는 코인을 받지 않음).
-- 코인 그림은 3D 화면 위의 평면 그림이라 가볍고(폰), 내 머리 자리는 매 프레임 카메라로 화면 자리로 바꿔 씀.
-- 이번 비행 '+N'은 글자 하나 + 외곽선 하나뿐이고, 커지는 효과는 글자 크기를 정수 몇 단계로만 바꿈 (폰에서 글자를 매번 새로 그리지 않게).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TextService = game:GetService("TextService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AirLayers = require(Shared:WaitForChild("AirLayers"))
local Boosters = require(Shared:WaitForChild("Boosters"))
local Config = require(Shared:WaitForChild("Config"))
local Fmt = require(Shared:WaitForChild("Fmt"))
local Lang = require(Shared:WaitForChild("Lang"))
local Scoring = require(Shared:WaitForChild("Scoring"))

local BoosterMenu = require(script.Parent:WaitForChild("BoosterMenu"))
local CameraRig = require(script.Parent:WaitForChild("CameraRig"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local State = require(script.Parent:WaitForChild("State"))
local Ui = require(script.Parent:WaitForChild("Ui"))
local UiIcons = require(script.Parent:WaitForChild("UiIcons"))

local CoinFx = {}

local C = Ui.Colors
local FX = Config.CoinFx
local player = Players.LocalPlayer
local rng = Random.new()

-- 칸 배치 (기준 화면 1280x720 단위, 화면 폭은 1280 이상). 오른쪽 위 티켓 칸(오른쪽 끝에서 146) 왼쪽에 붙여 두어
-- 위쪽 가운데 제목(스테이지 이름·'행성 붕괴까지 0:30'·'로켓 조립 중' 등, 가운데에서 좌우 170 안쪽)과 떨어지고,
-- 보유 코인 칸 아래 끝(48)이 그 밑의 안내 글자(52쯤부터)에 닿지 않습니다. 이번 비행 '+N' 글자는 그 바로 아래 줄(56~94)에
-- 보유 코인 숫자와 왼쪽 끝을 맞춰 두어 (칸 너비 안), 안내 글자(가운데 좁은 줄)의 오른쪽, 시점·디버그 버튼(오른쪽 끝에서 166 안쪽)의
-- 왼쪽에 들어갑니다.
CoinFx.Right = 176 -- 화면 오른쪽 끝에서 칸 오른쪽 끝까지 (커져도 티켓 칸과 10 띄움)
CoinFx.Top = 8
CoinFx.Width = 220
CoinFx.Height = 40
CoinFx.Gap = 8 -- 보유 코인 칸과 이번 비행 '+N' 줄 사이 (칸이 18% 커지고 테두리가 빛날 때도 커진 글자의 외곽선에 안 닿게)
CoinFx.GainTop = CoinFx.Top + CoinFx.Height + CoinFx.Gap -- 이번 비행 '+N' 줄의 위 끝
CoinFx.GainHeight = 38 -- 그 줄의 높이 (글자가 가장 커졌을 때도 이 안)
local ICON = 30
local ICON_X = 8 -- 칸 왼쪽 끝에서 코인 그림 왼쪽 끝까지
local TEXT_X = ICON_X + ICON + 8
local TEXT_WIDTH = CoinFx.Width - TEXT_X - 8
local NUMBER_SIZE = 24
local NUMBER_MIN = 14
local CAPTION_SIZE = 11
-- 코인이 들어올 때 보유 코인 칸이 커지는 최대 비율 (가운데를 두고 커져도 티켓 칸에 닿지 않음)
local MAX_PULSE = 0.18
local POPUP_SECONDS = 1.4
-- 이번 비행 '+N' 글자 (Nick 12-04: 상자 없이 + 숫자만, 대신 잘 보이게). 보유 코인 숫자(24)보다 크고 굵은 노란 글자에
-- 어두운 외곽선을 둘러 밝은 하늘·어두운 선실 어디서나 또렷하고, 코인이 닿을 때마다 커졌다 돌아오며 하얗게 번쩍임
-- (많이 들어올수록 크게 커지고 더 하얗게. 자주 들어오는 작은 거리 코인에는 살짝만)
local GAIN_WIDTH = CoinFx.Width - TEXT_X -- 보유 코인 숫자의 왼쪽 끝 ~ 칸 오른쪽 끝
local GAIN_SIZE = 32 -- 평소 글자 크기
local GAIN_MIN = 16 -- 숫자가 아주 길어 줄일 때의 한도
local GAIN_POP = 0.2 -- 코인이 닿을 때 글자가 커지는 최대 비율 (가장 큰 무더기)
local GAIN_POP_MIN = 0.07 -- 가장 작은 코인이 닿을 때
local GAIN_FLASH_MIN = 0.35 -- 가장 작은 코인이 닿을 때의 번쩍임 (0.3초마다 들어오는 거리 코인에는 은은하게, 큰 무더기는 1 = 가장 하얗게)
local GAIN_TINTS = 6 -- 번쩍임 색 단계 수 (하양 -> 노랑)
local GAIN_STROKE = 2.5 -- 외곽선 두께
local GAIN_OUTLINE = Color3.fromRGB(34, 22, 6) -- 외곽선 색 (아주 어두운 갈색)

-- 코인이 다니는 곳·내 머리 (기준 단위)
local EDGE = 28 -- 코인이 다닐 수 있는 곳의 좌우 가장자리 여백
local EDGE_TOP = 64 -- 위쪽 가장자리 (위쪽 제목·칸 줄 아래)
local BOTTOM_KEEP = Ui.Bottom.MissionTop + 16 -- 아래쪽 미션 판·거리 판(아래 끝에서 Ui.Bottom.MissionTop 까지) 자리: 코인이 그 위로 지나가지 않게 비워 둠
local HEAD_MAX_DEPTH = 45 -- 내 머리가 카메라에서 이보다 멀면 (바깥 시점처럼) 머리 위에 '+N'을 띄우지 않음
local HEAD_LABEL_GAP = 6 -- 머리 꼭대기와 '+N' 글자 사이
local BOOST_LABEL_SECONDS = 1.2 -- 부스터·미션 보너스의 머리 위 '+N'이 떠 있는 시간 (그 뒤 떠오르며 사라짐)
local HEAD_LABEL_FADE = 0.7 -- '+N' 글자가 떠오르며 사라지는 시간
local HEAD_LABEL_CUT = 0.15 -- 카메라가 내 캐릭터를 떠나면(클로즈업·바깥 시점) '+N' 글자를 이 시간 안에 지움 (안내 글자와 안 겹치게)
local BOOST_WAIT_MAX = 3 -- 클로즈업이 끝나기를 기다려 부스터 코인을 날리는 가장 긴 시간 (모으는 시간 뒤로)
local CAMERA_SETTLE = 0.15 -- 클로즈업이 끝난 뒤 카메라가 내 캐릭터로 돌아와 자리 잡기를 기다리는 시간
-- 화면 가운데의 안내 글자 (Hud: 한 줄 안내·위기 경고·부스터 알림). 내 머리 바로 위가 이 글자들 자리라,
-- 머리 위 '+N'이 이 글자들과 겹치면 그 위로 올림
local HUD_TEXTS = { "Toast", "CrisisLabel", "ItemBanner" }
local HEAD_LABEL_WIDTH = 360

-- 미션 보너스 무더기 (부스터 코인과 같은 길로 날지만 부스터가 아님): 무더기·코인 그림의 Booster 속성에 이 이름을 씀
local MISSION = "Mission"
local MISSION_NAME = "미션 보너스"
local MISSION_COLOR = C.Green -- 미션 결과의 '나: 성공' 글자 색

local GOLD = Color3.fromRGB(255, 196, 46)
local GOLD_DARK = Color3.fromRGB(184, 116, 12)
local GOLD_LIGHT = Color3.fromRGB(255, 238, 150)

type Burst = {
	serial: number,
	id: string?, -- 부스터 Id (거리 코인이면 nil, 미션 보너스면 MISSION)
	amount: number, -- 이 무더기의 코인 (자리 비움 반영 전)
	bonus: number, -- 그중 부스터 보너스 (없으면 0)
	power: number, -- 0(가장 작음) ~ 1(가장 화려함)
	count: number, -- 날린 코인 그림 수
	left: number, -- 아직 칸에 닿지 않은 그림 수
	landed: boolean, -- 첫 그림이 칸에 닿았는지
	color: Color3,
	viaHead: boolean, -- 머리 위에 '+N'을 띄움 (칸 아래에는 안 띄움)
}

type Sprite = {
	holder: Frame,
	coin: Frame,
	burst: Burst,
	value: number, -- 칸에 닿을 때 더할 코인
	bonus: number, -- 그중 부스터 보너스 (무더기의 보너스를 그림마다 고르게 나눈 것)
	index: number, -- 무더기 안에서 몇 번째인지
	age: number,
	stage: string, -- "out" 튀어올라 떠 있음 | "pill" 보유 코인 칸으로
	stageAt: number, -- 지금 단계를 시작한 때 (age 기준)
	scatter: number, -- 튀어오르는 시간
	flyAt: number, -- 떠 있다가 날아가기 시작하는 때 (age 기준)
	fly: number, -- 칸까지 날아가는 시간
	fromX: number,
	fromY: number,
	midX: number, -- 튀어올라 떠 있는 자리
	midY: number,
	hop: number, -- 튀어오를 때 mid 로 가는 길 위로 더 솟는 높이
	legX: number, -- 칸으로 날아가는 길의 시작점
	legY: number,
	bendX: number,
	bendY: number,
	x: number, -- 지난 프레임 자리
	y: number,
	size: number,
	spin: number,
	phase: number,
}

type HeadLabel = {
	label: TextLabel,
	id: string?, -- 부스터 Id (거리 코인이면 nil, 미션 보너스면 MISSION)
	serial: number, -- 이 글자를 만든 무더기
	burst: Burst,
	amount: number, -- 지금까지 머리에서 튀어오른 코인 (자리 비움 반영 전)
	power: number,
	born: number, -- os.clock
	last: number, -- 마지막으로 코인이 튀어오른 때
	released: number?, -- 떠오르며 사라지기 시작한 때
	fadeTime: number, -- 사라지는 데 걸리는 시간 (카메라가 바뀌면 짧게)
	size: number,
	lift: number, -- 머리 위로 쌓인 높이 (먼저 뜬 글자 위로)
	pop: number,
	x: number, -- 머리 꼭대기 자리 (내 캐릭터가 안 보이면 마지막 자리)
	y: number,
}

type Effect = {
	frame: GuiObject,
	age: number,
	life: number,
	kind: string, -- "popup" | "ring" | "spark"
	x: number,
	y: number,
	vx: number,
	vy: number,
	size: number,
	grow: number,
	stroke: UIStroke?,
}

local root: Frame -- 칸·글자·고리·반짝이 (다른 화면 요소 위)
local flyRoot: Frame -- 날아가는 코인과 금빛 번쩍임 (비행 화면 글자·판 아래: 코인이 '누가 썼습니다' 같은 글을 가리지 않게)
local counter: Frame -- 보유 코인 칸 (검사 도구가 보는 속성도 여기에)
local counterScale: UIScale
local counterStroke: UIStroke
local numberLabel: TextLabel
local gainLabel: TextLabel -- 이번 비행 '+N' (보유 코인 칸 바로 아래, 상자 없이 글자만)
local layer: Frame -- 칸 위의 효과 (root 안)
local flyLayer: Frame -- 날아가는 코인 (flyRoot 안)
local gleamFrame: Frame
local sounds: { Sound } = {}
local soundIndex = 0
local lastSound = 0

local sprites: { Sprite } = {}
local effects: { Effect } = {}
local headLabels: { HeadLabel } = {}
local pulse = 0 -- 보유 코인 칸이 커지는 정도 (코인이 닿을 때, 또는 날아온 코인이 아닌 것으로 늘 때: 감사·디버그)
local glow = 0
local gainPop = 0 -- 이번 비행 '+N' 글자가 커지는 정도 (코인이 닿을 때)
local gainFlash = 0 -- 그 글자가 하얗게 번쩍이는 정도
local gainBase = GAIN_SIZE -- 그 글자의 평소 크기 (숫자가 아주 길면 줄임)
local gainLimit = GAIN_SIZE -- 그 글자가 커질 수 있는 가장 큰 크기 (줄 너비에 들어가는 만큼)
local gainSize = -1 -- 지금 적어 둔 글자 크기 (바뀔 때만 다시 적음)
local gainTint = 0 -- 지금 적어 둔 번쩍임 단계 (0 = 평소 노랑)
local burstSerial = 0
local fittedLength = -1
local fittedGain = -1

-- 이번 비행의 코인 셈 (모두 자리 비움 반영 전 값)
local counting = false -- 승무원으로 비행 중이라 코인을 세는 중
local earned = 0 -- 지금까지 번 코인 (정산과 같은 계산. 화면 거리가 잠깐 뒤로 당겨져도 줄지 않게 가장 큰 값)
local claimed = 0 -- 칸으로 날려 보낸 코인 (날아가는 중 + 닿은 것)
local claimedBy: { [string]: number } = {} -- 그중 부스터마다의 몫
local distanceClaimed = 0 -- 그중 거리 코인
local gatherFrom: { [string]: number } = {} -- 부스터 코인을 모으기 시작한 때 (os.clock)
local landed = 0 -- 칸에 닿은 코인 = 화면 숫자
local lastDistance = 0
local official: number? = nil -- 정산에서 받은 코인 (자리 비움 반영 후)
local lastPhase = ""

-- 이번 프레임의 내 머리 (기준 단위). 기본 카메라가 내 캐릭터를 따라가고 머리가 화면 안에 보일 때만 headOn
local headOn = false
local headX = 0
local headTopY = 0 -- 머리 꼭대기 (코인이 튀어오르는 곳, '+N' 글자 자리)
local headFresh = false -- 이번 프레임에 머리가 다시 보이기 시작함 (카메라가 바뀜)
local labelBase = 0 -- 머리 위 '+N' 글자 묶음의 아래 끝 (안내 글자와 겹치면 그 위로)
local labelDodge = 0 -- 안내 글자를 피해 글자 묶음을 머리 위에서 더 올린 만큼
local labelHold = false -- 안내 글자 위로 비킨 적이 있음: 내려오는 길에 그 글자가 있으면 사라질 때까지 위에 머묾
local closeupSeen = -math.huge -- 클로즈업을 마지막으로 본 때 (os.clock)
local hudTexts: { GuiObject } = {}

-- 이번 비행의 미션 보너스 (모두 자리 비움 반영 전 값). 서버가 미션 결과와 함께 보내 주고, 정산 코인에도 들어 있음
local bonusEarned = 0 -- 받은 미션 보너스 합
local bonusDue = 0 -- 받았지만 아직 날리지 않은 것
local bonusFrom = 0 -- 그것을 받은 때 (os.clock)
local bonusClaimed = 0 -- 날려 보낸 것
local bonusLanded = 0 -- 그중 칸에 닿은 것

-- 이번 비행의 부스터 보너스 (Nick 11-30, 모두 자리 비움 반영 전 값). 누가 부스터를 쓰면 서버가 Bonus_<Id> 로 탄 사람 한 명마다의
-- 보너스를 알려 주고, 정산 코인에도 들어 있음. 그 부스터의 거리 코인과 한 무더기로 날리지만 셈은 따로
local boostBonusClaimed: { [string]: number } = {} -- 부스터마다 날려 보낸 보너스
local boostBonusSeen = 0 -- 받은 보너스 합 (서버가 알린 Bonus_<Id> 의 합)
local boostBonusSent = 0 -- 날려 보낸 것 합
local boostBonusLanded = 0 -- 그중 칸에 닿은 것

-- 이번 비행의 대기권 층 돌파 보너스 (Nick 12-09, 모두 자리 비움 반영 전 값). 서버가 AirBroken(뚫은 층 수)과 층마다의 보너스
-- AirBonus_<층>을 알려 주고, 정산 코인에도 들어 있음. 'OO 돌파!' 글자가 뜨면(State 알림 "AirBreak") Config.AirLayers.CoinDelay 뒤에
-- 그 층 무더기를 날림 (글자 알림이 오지 않으면 AIR_WAIT_MAX 뒤에 그냥, 비행이 끝나면 바로)
type AirDue = { index: number, amount: number, seenAt: number }
local AIR_WAIT_MAX = 7 -- 'OO 돌파!' 글자가 뜨기를 기다리는 가장 긴 시간 (층을 잇달아 뚫어 글자가 밀려도(1.2초씩 4개 = 3.6초) 같은 자리 위쪽 도장 글자(발사 1.6초·신기록 1.5초)를 기다려도 이 안에는 뜸)
local airSeen = 0 -- 알게 된 층 수 (서버 AirBroken)
local airDue: { AirDue } = {} -- 알게 됐지만 아직 날리지 않은 층 (낮은 층부터)
local airShown: { [number]: number } = {} -- 층 번호 -> 그 층 글자가 뜬 때 (os.clock)
local airEarned = 0 -- 받은 돌파 보너스 합
local airClaimed = 0 -- 날려 보낸 것
local airLanded = 0 -- 그중 칸에 닿은 것

-- 보유 코인 (칸의 큰 숫자). 서버는 정산 때 한꺼번에 보유 코인을 늘리므로, 비행 중에는 화면에서 따로 셈
local inFlight = false -- 탄 사람: 비행 시작 ~ 정산 코인이 다 날아와 닿을 때까지 '비행 전 보유 코인 + 닿은 코인'을 보임
local walletBase = 0 -- 비행을 시작할 때의 보유 코인 + 비행 중에 따로 받은 코인 (감사·디버그)
local flightOver = false -- 비행 끝 신호를 받음: 이 뒤로 늘어나는 보유 코인은 정산 몫이라 더하지 않음 (날아와 닿으며 오름)
local lastWallet = 0
local walletAfter: number? = nil -- 정산 뒤 보유 코인 (서버가 정산 신호에 같이 보냄)
local lastValue = -1 -- 지난 프레임에 칸에 적은 보유 코인
local arrivedNow = false -- 이번 프레임에 코인이 보유 코인 칸에 닿았는지

-- 부스터 코인을 나눠 줄 순서: 황금 항로가 먼저 (정산의 '황금 항로 +N'과 끝까지 같게), 다른 부스터는 나중에 쓴 것부터.
-- 부스터끼리 겹쳐 세는 거리(터보 중에 쓴 웜홀은 터보 덕에 더 멀리 감: 두 부스터 몫에 다 들어감)는 먼저 쓴 부스터가
-- 그 뒤에 받아서, 방금 쓴 부스터의 코인이 한 무더기로 다 나옴
local ORDER: { string } = { "Golden" }
for _, info in ipairs(Boosters.List) do
	if info.Id ~= "Golden" then
		table.insert(ORDER, info.Id)
	end
end
local order: { string } = table.clone(ORDER) -- 이번 비행에서 나눠 줄 차례
local usedAt: { [string]: number } = {} -- 부스터를 쓴 것을 본 차례
local usedCount = 0

local function sortOrder()
	table.sort(order, function(a: string, b: string): boolean
		if a == "Golden" or b == "Golden" then
			return a == "Golden" and b ~= "Golden"
		end
		local x, y = usedAt[a] or 0, usedAt[b] or 0
		if x ~= y then
			return x > y
		end
		return a < b
	end)
end

-- 대기권 층 색 (Config.AirLayers 의 { R, G, B })
local function airColor(index: number): Color3
	local layer = AirLayers.get(index)
	local c = if layer then layer.Color else { 255, 255, 255 }
	return Color3.fromRGB(c[1], c[2], c[3])
end

-- 무더기 이름 ('+N 이름'): 부스터 이름, '미션 보너스' 또는 'OO 돌파' (대기권 층)
local function nameOf(id: string): string
	if id == MISSION then
		return Lang.t(MISSION_NAME)
	end
	local air = AirLayers.fromBurstId(id)
	if air ~= nil then
		return Lang.f("%s 돌파", Lang.t(AirLayers.breakName(air)))
	end
	local info = Boosters.get(id)
	return Lang.t(if info then info.Name else "부스터")
end

-- 무더기 색: 부스터 색, 미션 보너스 초록 또는 대기권 층 색
local function colorOf(id: string): Color3
	if id == MISSION then
		return MISSION_COLOR
	end
	local air = AirLayers.fromBurstId(id)
	if air ~= nil then
		return airColor(air)
	end
	return BoosterMenu.colorOf(id)
end

-- ------------------------------------------------------------ 계산
local function afkFactor(): number
	return if player:GetAttribute("Afk") == true then Config.Rewards.AfkCoinFactor else 1
end

-- 화면에 적는 숫자. 비행이 끝나 정산 값을 받았고 날아가는 코인이 없으면 정산 값 그대로.
local function shownCoins(): number
	if official ~= nil and not counting and #sprites == 0 then
		return official
	end
	return math.floor(landed * afkFactor())
end

-- 칸에 적는 보유 코인
local function walletCoins(): number
	if inFlight then
		return walletBase + shownCoins()
	end
	return State.myNumber("Coins")
end

-- 이번 판 예상 코인: 효과 크기의 기준. 행성 코인 배율은 일부러 빼서 코인이 많은 행성에서는 효과가 더 큼
local function expectedCoins(): number
	return math.max(State.number("ExpectedKm") * Config.Rewards.CoinsPerKm, FX.MinExpected)
end

-- 한 번에 들어오는 코인 양 -> 효과 크기 0~1 (예상 코인에 대한 비율의 로그 눈금)
function CoinFx.powerOf(amount: number, expected: number): number
	local ratio = amount / math.max(expected, 1)
	if ratio <= FX.SmallRatio then
		return 0
	end
	return math.clamp(math.log(ratio / FX.SmallRatio) / math.log(FX.HugeRatio / FX.SmallRatio), 0, 1)
end

-- 지금 거리에서의 이번 비행 코인과 부스터마다의 몫 (서버가 알려 준 부스터 거리·황금 항로 시작점으로),
-- 그리고 황금 항로 몫을 뺀 '거리만'의 코인
local function liveCoins(km: number): (number, { [string]: number }, number)
	local extras: { [string]: number } = {}
	local goldenFrom: number? = nil
	for _, info in ipairs(Boosters.List) do
		local id = info.Id
		if State.flag(Boosters.usedAttribute(id)) then
			if id == "Golden" then
				local from = State.number("GoldenFromKm")
				if from >= 0 then
					goldenFrom = from
				end
			else
				extras[id] = State.number(Boosters.extraAttribute(id))
			end
		end
	end
	local golden = Boosters.get("Golden")
	local coinScale = State.rules().Coins * State.eventBoost() -- 이번 판 행성 규칙의 코인 배율 × 주말 이벤트 배율 (정산과 같은 값)
	coinScale *= 1 + math.max(State.myNumber("CoinTrait"), 0) -- × 내 수확 특성 (꽂은 수확 부품의 합, 서버가 발사 때 알림. Config.Traits)
	local total, shares = Scoring.liveCoins(km, goldenFrom, if golden then golden.Value else 1, extras, coinScale)
	return total, shares, Scoring.coins(km, false, nil, nil, nil, coinScale)
end

-- ------------------------------------------------------------ 그림
local function round(frame: GuiObject)
	Ui.make("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = frame })
end

-- 코인 하나. holder 는 크기를 정하는 바깥 틀(돌지 않음), coin 은 좌우로 줄었다 늘었다 하며 도는 동전.
-- glow 를 주면 뒤에 그 색의 빛무리를 둠 (부스터 코인)
local function makeCoin(parent: Instance, name: string, size: number, glowColor: Color3?, glowAlpha: number?): (Frame, Frame)
	local holder = Ui.frame(parent, name, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(size, size),
	})
	if glowColor then
		local halo = Ui.frame(holder, "Glow", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(1.6, 1.6),
			BackgroundColor3 = glowColor,
			BackgroundTransparency = glowAlpha or 0.7,
		})
		round(halo)
	end
	if UiIcons.has("Coin") then
		-- GPT 코인 그림 (UiIcons, Nick 12-09). 도는 효과는 Body 의 가로 크기만 바꾸므로 그림이어도 같음
		local image = UiIcons.make(holder, "Coin", size, {
			Name = "Body",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(1, 1),
			ScaleType = Enum.ScaleType.Stretch,
		})
		return holder, (image :: any) :: Frame
	end
	local coin = Ui.frame(holder, "Body", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = GOLD,
		BackgroundTransparency = 0,
	})
	round(coin)
	Ui.stroke(coin, GOLD_DARK, math.max(1, math.floor(size / 12 + 0.5)), 0)
	local inner = Ui.frame(coin, "Inner", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.56, 0.56),
	})
	round(inner)
	Ui.stroke(inner, GOLD_DARK, math.max(1, math.floor(size / 16 + 0.5)), 0.25)
	local shine = Ui.frame(coin, "Shine", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.32, 0.3),
		Size = UDim2.fromScale(0.28, 0.18),
		Rotation = -35,
		BackgroundColor3 = GOLD_LIGHT,
		BackgroundTransparency = 0.1,
	})
	round(shine)
	return holder, coin
end

-- 바탕(root)의 크기를 기준 단위로 (화면 전체를 줄이는 UIScale 을 되돌림)
local function refSize(): (number, number)
	local size = root.AbsoluteSize
	local scale = root:FindFirstChildOfClass("UIScale")
	local s = if scale and scale.Scale > 0 then scale.Scale else 1
	local w, h = size.X / s, size.Y / s
	if w <= 0 or h <= 0 then
		return Ui.RefWidth, Ui.RefHeight
	end
	return w, h
end

-- 보유 코인 칸의 코인 그림 가운데 (코인이 날아가는 곳)
local function target(refW: number): (number, number)
	return refW - CoinFx.Right - CoinFx.Width + ICON_X + ICON / 2, CoinFx.Top + CoinFx.Height / 2
end

-- 코인이 다닐 수 있는 곳 (왼쪽, 오른쪽, 위, 아래): 좌우 가장자리 여백 안, 위쪽 제목·칸 줄 아래, 아래쪽 미션 판 위
local function band(refW: number, refH: number): (number, number, number, number)
	return EDGE, refW - EDGE, EDGE_TOP, math.max(refH - BOTTOM_KEEP, EDGE_TOP + 40)
end

-- 월드 좌표 -> 이 화면의 자리(기준 단위), 카메라에서의 깊이, 화면 안(카메라 앞)인지.
-- WorldToScreenPoint 와 AbsolutePosition 은 같은 화면 글자 좌표(맨 위 막대 아래가 0)라 빼면 이 화면 안의 자리가 됨
local function screenPoint(camera: Camera, world: Vector3): (number, number, number, boolean)
	local point, on = camera:WorldToScreenPoint(world)
	local origin = flyRoot.AbsolutePosition
	local scale = flyRoot:FindFirstChildOfClass("UIScale")
	local s = if scale and scale.Scale > 0 then scale.Scale else 1
	return (point.X - origin.X) / s, (point.Y - origin.Y) / s, point.Z, on and point.Z > 0
end

-- 내 머리가 이번 프레임 화면 어디인지 (기본 카메라가 내 캐릭터를 따라가고 머리가 다닐 수 있는 곳 안에 보일 때만 headOn)
local function updateHead()
	local was = headOn
	headOn = false
	if CameraRig.closeupActive() then
		closeupSeen = os.clock()
	end
	if not CameraRig.followsMe() then
		return
	end
	local camera = Workspace.CurrentCamera
	local character = player.Character
	local head = character and character:FindFirstChild("Head")
	if camera == nil or camera.CameraType ~= Enum.CameraType.Custom or head == nil or not head:IsA("BasePart") then
		return
	end
	local refW, refH = refSize()
	local left, right, top, bottom = band(refW, refH)
	local x, y, depth, on = screenPoint(camera, head.Position)
	if not on or depth > HEAD_MAX_DEPTH or x < left or x > right or y < top + 20 or y > bottom - 20 then
		return
	end
	local _, topY = screenPoint(camera, head.Position + Vector3.new(0, head.Size.Y * 0.5 + 0.3, 0))
	headOn = true
	headFresh = not was
	headX = x
	headTopY = math.clamp(topY, top, y - 8)
end

-- 코인이 튀어오르는 화면 자리: 내 머리 꼭대기. 기본 카메라가 나를 비추면(headOn) 그 자리, 아니면(바깥 시점·클로즈업·엔딩)
-- 지금 카메라로 본 내 머리 자리 (바깥 시점이면 로켓 안 내 자리). 그것도 화면에 없으면 코인이 다닐 수 있는 곳 가운데.
-- 돌려줌: x, y, 내 머리에서 나오는지
local function popPoint(): (number, number, boolean)
	if headOn then
		return headX, headTopY, true
	end
	local refW, refH = refSize()
	local left, right, top, bottom = band(refW, refH)
	local camera = Workspace.CurrentCamera
	local character = player.Character
	local head = character and character:FindFirstChild("Head")
	if camera ~= nil and head ~= nil and head:IsA("BasePart") then
		local x, y, _, on = screenPoint(camera, head.Position + Vector3.new(0, head.Size.Y * 0.5, 0))
		if on and x >= left and x <= right and y >= top + 20 and y <= bottom then
			return x, y, true
		end
	end
	return (left + right) * 0.5, (top + bottom) * 0.5, false
end

-- 화면 가운데의 안내 글자들을 찾아 둠 (Hud 가 만든 것)
local function findHudTexts()
	if #hudTexts > 0 then
		return
	end
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	local hud = playerGui and playerGui:FindFirstChild("RoflyHud")
	local hudRoot = hud and hud:FindFirstChild("Root")
	if hudRoot == nil then
		return
	end
	for _, name in ipairs(HUD_TEXTS) do
		local item = hudRoot:FindFirstChild(name)
		if item and item:IsA("GuiObject") then
			table.insert(hudTexts, item)
		end
	end
end

-- 머리 위 글자 묶음(아래 끝 bottom, 높이 height)이 보이는 안내 글자와 겹치면 그 글자 위로 올린 아래 끝
local function clearOfHud(x: number, bottom: number, height: number): number
	findHudTexts()
	local origin = flyRoot.AbsolutePosition
	local scale = flyRoot:FindFirstChildOfClass("UIScale")
	local s = if scale and scale.Scale > 0 then scale.Scale else 1
	for _ = 1, #HUD_TEXTS do
		local moved = false
		for _, item in ipairs(hudTexts) do
			if item.Visible and item.Parent ~= nil then
				local position, size = item.AbsolutePosition, item.AbsoluteSize
				local top = (position.Y - origin.Y) / s
				local low = (position.Y + size.Y - origin.Y) / s
				local left = (position.X - origin.X) / s
				local right = (position.X + size.X - origin.X) / s
				if bottom > top and bottom - height < low and x + HEAD_LABEL_WIDTH / 2 > left and x - HEAD_LABEL_WIDTH / 2 < right then
					bottom = top - 4
					moved = true
				end
			end
		end
		if not moved then
			break
		end
	end
	return bottom
end

-- 글자 묶음이 지금 아래 끝(current)에서 target 까지 내려가는 길에 보이는 안내 글자가 있으면 그 글자 바로 위의 아래 끝
-- (없으면 target). 천천히 내려오며 글자 위를 오래 지나가지 않게, 그 글자가 사라질 때까지 위에 머물게 함
local function stopAboveHud(x: number, current: number, target: number): number
	findHudTexts()
	local origin = flyRoot.AbsolutePosition
	local scale = flyRoot:FindFirstChildOfClass("UIScale")
	local s = if scale and scale.Scale > 0 then scale.Scale else 1
	local stop = target
	for _, item in ipairs(hudTexts) do
		if item.Visible and item.Parent ~= nil then
			local position, size = item.AbsolutePosition, item.AbsoluteSize
			local top = (position.Y - origin.Y) / s
			local left = (position.X - origin.X) / s
			local right = (position.X + size.X - origin.X) / s
			if top >= current and top - 4 < stop and x + HEAD_LABEL_WIDTH / 2 > left and x - HEAD_LABEL_WIDTH / 2 < right then
				stop = top - 4
			end
		end
	end
	return stop
end

-- ------------------------------------------------------------ 소리
local function playSound(speed: number, volume: number, force: boolean?)
	if #sounds == 0 then
		return
	end
	local clock = os.clock()
	if not force and clock - lastSound < FX.SoundGap then
		return
	end
	lastSound = clock
	soundIndex = soundIndex % #sounds + 1
	local sound = sounds[soundIndex]
	sound.PlaybackSpeed = speed
	sound.Volume = volume
	Sfx.rewind(sound) -- 효과음 묶음의 Coin 구간 처음으로
	sound:Play()
end

-- ------------------------------------------------------------ 효과
local function addEffect(effect: Effect)
	table.insert(effects, effect)
end

-- 이번 비행 '+N' 줄 아래에 뜨는 '+N 부스터 이름'. 머리 위에 '+N'을 띄우지 않은 무더기만.
-- 거리 코인은 아주 많이 들어올 때만 (평소에는 숫자만 오름)
local function popup(burst: Burst)
	local amount = math.floor(burst.amount * afkFactor())
	local text = "+" .. Fmt.comma(amount)
	if burst.id ~= nil then
		text ..= " " .. nameOf(burst.id)
	end
	if burst.power >= 0.7 then
		text ..= "!"
	end
	-- 영어는 칸(360)에 들어가게 줄임 ('+1,000 Stratosphere Breakthrough!' 처럼 층 돌파 이름이 길 때, 12-12 병합 검사에서 폰 넘침)
	local size = Ui.fitText(text, math.floor(16 + 16 * burst.power + 0.5), 10, 360)
	-- 겹치지 않게: 막 뜬 글자가 있으면 그 아래에
	local below = 0
	for _, effect in ipairs(effects) do
		if effect.kind == "popup" and effect.age < 0.6 then
			below += effect.size + 4
		end
	end
	local refW = refSize()
	local x = refW - CoinFx.Right
	local y = CoinFx.GainTop + CoinFx.GainHeight + 2 + below
	local label = Ui.label(layer, "CoinPopup", text, size, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(360, size + 6),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = burst.color,
		TextStrokeTransparency = 0.15,
		ZIndex = 4,
	})
	label:SetAttribute("Amount", burst.amount)
	label:SetAttribute("Power", burst.power)
	label:SetAttribute("Burst", burst.serial)
	addEffect({ frame = label, age = 0, life = POPUP_SECONDS, kind = "popup", x = x, y = y, vx = 0, vy = 10, size = size, grow = 0, stroke = nil })
end

-- 보유 코인 칸의 코인 그림(또는 코인이 튀어오르는 내 머리)에서 퍼지는 고리 (조금 큰 무더기부터). at: "Pill" | "Head"
local function ring(burst: Burst, x: number, y: number, parent: Instance, at: string)
	local frame = Ui.frame(parent, "CoinRing", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(ICON, ICON),
		ZIndex = 3,
	})
	frame:SetAttribute("At", at)
	round(frame)
	local stroke = Ui.stroke(frame, burst.color, 3 + 4 * burst.power, 0.1)
	addEffect({ frame = frame, age = 0, life = 0.35 + 0.3 * burst.power, kind = "ring", x = x, y = y, vx = 0, vy = 0, size = ICON, grow = 50 + 170 * burst.power, stroke = stroke })
end

-- 보유 코인 칸의 코인 그림(또는 코인이 튀어오르는 내 머리)에서 튀어 나가는 반짝이 (큰 무더기)
local function sparks(burst: Burst, x: number, y: number, parent: Instance, at: string)
	local count = math.floor(4 + 10 * burst.power)
	for i = 1, count do
		local angle = (i / count) * math.pi * 2 + rng:NextNumber() * 0.5
		local speed = 90 + 160 * burst.power * (0.6 + 0.4 * rng:NextNumber())
		local size = 6 + 6 * burst.power
		local spark = Ui.frame(parent, "CoinSpark", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(x, y),
			Size = UDim2.fromOffset(size, size),
			Rotation = 45,
			BackgroundColor3 = if i % 2 == 0 then GOLD_LIGHT else burst.color,
			BackgroundTransparency = 0,
			ZIndex = 4,
		})
		spark:SetAttribute("At", at)
		addEffect({ frame = spark, age = 0, life = 0.45 + 0.2 * burst.power, kind = "spark", x = x, y = y, vx = math.cos(angle) * speed, vy = math.sin(angle) * speed, size = size, grow = 0, stroke = nil })
	end
end

-- 가장 큰 무더기: 화면 전체가 금빛으로 살짝 번쩍
local function gleam(power: number)
	gleamFrame.BackgroundTransparency = 1 - 0.18 * power
	Ui.tween(gleamFrame, 0.6, { BackgroundTransparency = 1 })
end

-- ------------------------------------------------------------ 머리 위 '+N'
-- 머리 위 '+N' 글자
local function headLabelText(h: HeadLabel): string
	local text = "+" .. Fmt.comma(math.floor(h.amount * afkFactor()))
	if h.id ~= nil then
		text ..= " " .. nameOf(h.id)
	end
	if h.power >= 0.7 then
		text ..= "!"
	end
	return text
end

-- 머리에서 튀어오른 코인을 머리 위 '+N'에 더함. 거리 코인은 한 글자에 잠깐씩 모으고, 부스터 코인은 무더기마다 한 글자
local function addHeadLabel(burst: Burst, value: number)
	local now = os.clock()
	local entry: HeadLabel? = nil
	for _, h in ipairs(headLabels) do
		if h.released == nil and ((burst.id == nil and h.id == nil) or (burst.id ~= nil and h.serial == burst.serial)) then
			entry = h
			break
		end
	end
	if entry == nil then
		if #headLabels == 0 then
			local base = headTopY - HEAD_LABEL_GAP
			labelDodge = base - clearOfHud(headX, base, 24)
			labelBase = base - labelDodge
		end
		local label = Ui.label(flyLayer, "CoinHead", "", 16, {
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromOffset(headX, labelBase),
			Size = UDim2.fromOffset(360, 44),
			TextColor3 = if burst.id ~= nil then burst.color else GOLD_LIGHT,
			TextStrokeTransparency = 0.15,
			TextYAlignment = Enum.TextYAlignment.Bottom,
			ZIndex = 5,
		})
		label:SetAttribute("Burst", burst.serial)
		label:SetAttribute("Booster", burst.id or "")
		entry = {
			label = label,
			id = burst.id,
			serial = burst.serial,
			burst = burst,
			amount = 0,
			power = 0,
			born = now,
			last = now,
			released = nil,
			fadeTime = HEAD_LABEL_FADE,
			size = 16,
			lift = 0,
			pop = 0,
			x = headX,
			y = labelBase,
		}
		table.insert(headLabels, entry :: HeadLabel)
	end
	local h = entry :: HeadLabel
	h.amount += value
	h.last = now
	h.pop = 1
	-- 부스터 글자는 그 무더기 크기, 거리 글자는 모인 양만큼 (작게: 15~22)
	h.power = if burst.id ~= nil then burst.power else CoinFx.powerOf(h.amount, expectedCoins())
	h.size = if burst.id ~= nil then math.floor(18 + 16 * burst.power + 0.5) else math.floor(15 + 7 * h.power + 0.5)
	h.label.Text = headLabelText(h)
	h.label:SetAttribute("Amount", h.amount)
	h.label:SetAttribute("Power", h.power)
	h.label:SetAttribute("Size", h.size) -- 검사 도구가 봄: 커졌다 돌아오기 전 글자 크기
end

-- ------------------------------------------------------------ 날리기
-- 코인 amount 개를 한 무더기로 날림. id 가 있으면 부스터 코인(MISSION 이면 미션 보너스), 없으면 거리 코인.
-- 코인은 내 머리(popPoint)에서 튀어올라 잠깐 떠 있다가 차례로 보유 코인 칸으로 날아감.
-- 기본 카메라가 나를 비추면 머리 위에 '+N'을 띄우고, 큰 무더기는 머리에서 고리·반짝이가 터짐
-- bonus = 그중 부스터 보너스 (거리·부스터 거리 코인과 따로 셈. 없으면 0)
local function launch(id: string?, amount: number, bonus: number?)
	if amount < 1 then
		return
	end
	local extra = math.clamp(math.floor(bonus or 0), 0, amount)
	local power = CoinFx.powerOf(amount, expectedCoins())
	local boost = id ~= nil
	local maxCount = if boost then FX.MaxPerBurst else FX.DistanceMaxSprites
	local wanted = math.clamp(math.floor(1 + (maxCount - 1) * power ^ 1.2 + 0.5), 1, maxCount)
	-- 화면에 이미 많이 날아다니면 줄여서 날림. 그래도 하나는 날림 (숫자는 코인 그림이 칸에 닿을 때만 오름)
	local count = math.max(1, math.min(wanted, FX.MaxSprites - #sprites))
	burstSerial += 1
	local color = if id ~= nil then colorOf(id) else GOLD_LIGHT
	local burst: Burst = {
		serial = burstSerial,
		id = id,
		amount = amount,
		bonus = extra,
		power = power,
		count = count,
		left = count,
		landed = false,
		color = color,
		viaHead = headOn,
	}
	-- 검사 도구와 디버그용: 마지막 무더기
	counter:SetAttribute("Bursts", burstSerial)
	counter:SetAttribute("LastBooster", id or "")
	counter:SetAttribute("LastAmount", amount)
	counter:SetAttribute("LastPower", power)
	counter:SetAttribute("LastSprites", burst.count)
	local refW, refH = refSize()
	local left, right, top, bottom = band(refW, refH)
	-- 코인이 튀어오르는 곳: 내 머리 (화면에 없으면 가운데)
	local sx, sy, fromHead = popPoint()
	local source = if fromHead then "Head" else "Center"
	if burst.viaHead then
		addHeadLabel(burst, amount)
		if power >= (if boost then 0.25 else 0.6) then
			ring(burst, sx, sy, flyLayer, "Head")
		end
		if power >= (if boost then 0.55 else 0.8) then
			sparks(burst, sx, sy, flyLayer, "Head")
			playSound(FX.SoundAccentSpeed, FX.SoundVolume + 0.4 * power, true)
			State.emit("Sound", "CoinBurst", { volume = 0.6 + 0.4 * power }) -- 코인 무더기가 쏟아지는 소리 (Nick 12-10)
		end
	end
	-- 크기·튀어오르는 높이와 폭·떠 있는 시간·떠나는 간격: 큰 무더기일수록 높고 넓게 (부스터 코인은 거리 코인보다 크게)
	local size = if boost then 16 + 22 * power else 15 + 10 * power
	local pop = if boost then 0.32 + 0.18 * power else 0.26
	local spread = if boost then 40 + 150 * power else 16 + 12 * power -- 좌우로 퍼지는 폭 (한쪽)
	local rise = if boost then 50 + 110 * power else 30 + 14 * power -- 머리 위로 올라가 떠 있는 높이
	local hover = if boost then 0.12 else 0.05
	local gap = if boost then math.clamp(0.9 / count, 0.025, 0.07) else 0.05
	for i = 1, count do
		-- 코인을 그림마다 고르게 나눔 (그림이 코인보다 많으면 일부는 0)
		local value = math.floor(amount * i / count) - math.floor(amount * (i - 1) / count)
		local bonusValue = math.floor(extra * i / count) - math.floor(extra * (i - 1) / count)
		local fromX = math.clamp(sx + (rng:NextNumber() - 0.5) * (if boost then 18 else 10), left, right)
		local fromY = math.clamp(sy, top, bottom)
		local midX = math.clamp(fromX + (rng:NextNumber() * 2 - 1) * spread, left, right)
		local midY = math.clamp(fromY - rise * (0.6 + 0.4 * rng:NextNumber()), top, bottom)
		local scatter = pop * (0.85 + 0.3 * rng:NextNumber())
		local glowColor: Color3? = if boost then color else nil
		local holder, coin = makeCoin(flyLayer, "Coin", size, glowColor, 0.75 - 0.2 * power)
		holder.Position = UDim2.fromOffset(fromX, fromY)
		holder.ZIndex = 2
		holder:SetAttribute("Booster", id or "")
		holder:SetAttribute("Burst", burst.serial)
		holder:SetAttribute("Value", value)
		holder:SetAttribute("Size", size)
		holder:SetAttribute("Amount", amount)
		holder:SetAttribute("Bonus", extra) -- 검사 도구가 봄: 이 무더기 중 부스터 보너스
		holder:SetAttribute("Power", power)
		holder:SetAttribute("Wanted", wanted) -- 한도로 줄이기 전 코인 그림 수
		holder:SetAttribute("Source", source) -- 검사 도구가 봄: Head (내 머리) | Center (화면 가운데)
		holder:SetAttribute("Stage", "out")
		table.insert(sprites, {
			holder = holder,
			coin = coin,
			burst = burst,
			value = value,
			bonus = bonusValue,
			index = i,
			age = -rng:NextNumber() * 0.05,
			stage = "out",
			stageAt = 0,
			scatter = scatter,
			flyAt = scatter + hover + (i - 1) * gap + rng:NextNumber() * 0.04,
			fly = 0.4,
			fromX = fromX,
			fromY = fromY,
			midX = midX,
			midY = midY,
			hop = (if boost then 24 + 40 * power else 14) * (0.7 + 0.6 * rng:NextNumber()),
			legX = midX,
			legY = midY,
			bendX = 0,
			bendY = 0,
			x = fromX,
			y = fromY,
			size = size,
			spin = 7 + rng:NextNumber() * 6,
			phase = rng:NextNumber() * math.pi * 2,
		})
	end
end

-- 떠 있던 코인이 (x, y) 에서 보유 코인 칸의 코인 그림(gx, gy)으로 날아가기 시작함
local function beginLeg(s: Sprite, x: number, y: number, gx: number, gy: number)
	s.stage = "pill"
	s.stageAt = s.age
	s.legX, s.legY = x, y
	local dx, dy = gx - x, gy - y
	local length = math.max(math.sqrt(dx * dx + dy * dy), 1)
	local boost = s.burst.id ~= nil
	-- 옆으로 휘는 정도
	local bend = (rng:NextNumber() - 0.5) * (if boost then 0.5 else 0.3) * length
	s.bendX, s.bendY = -dy / length * bend, dx / length * bend
	s.fly = if boost then 0.42 + 0.12 * rng:NextNumber() else 0.3 + 0.06 * rng:NextNumber()
	s.holder:SetAttribute("Stage", "pill")
end

-- 코인 소리: 작은 코인은 원래 높이 가까이(1.0~1.1). 무더기 안에서 뒤로 갈수록, 큰 무더기일수록 크고 조금 높게 (1.3 까지)
local function coinSound(sprite: Sprite)
	local burst = sprite.burst
	local progress = sprite.index / math.max(burst.count, 1)
	if burst.id == nil and burst.power < 0.6 then
		playSound(FX.SoundSpeedMin + rng:NextNumber() * 0.1, FX.SoundVolume * 0.5)
	else
		local rise = math.clamp(progress * (0.4 + 0.6 * burst.power), 0, 1)
		local speed = FX.SoundSpeedMin + (FX.SoundSpeedMax - FX.SoundSpeedMin - 0.05) * rise + rng:NextNumber() * 0.05
		playSound(speed, FX.SoundVolume + 0.3 * burst.power)
	end
end

-- 코인 그림 하나가 보유 코인 칸에 닿음: 칸이 커졌다 돌아오고, 그 아래 이번 비행 '+N' 글자도 커졌다 돌아오며 번쩍임
local function arrive(sprite: Sprite)
	local burst = sprite.burst
	landed += sprite.value
	if burst.id == MISSION then
		bonusLanded += sprite.value
		counter:SetAttribute("MissionLanded", bonusLanded) -- 검사 도구가 봄
	elseif AirLayers.fromBurstId(burst.id) ~= nil then
		airLanded += sprite.value
		counter:SetAttribute("AirLanded", airLanded) -- 검사 도구가 봄
	end
	if sprite.bonus > 0 then
		boostBonusLanded += sprite.bonus
		counter:SetAttribute("BoosterBonusLanded", boostBonusLanded) -- 검사 도구가 봄
	end
	arrivedNow = true
	burst.left -= 1
	pulse = math.max(pulse, 0.04 + (MAX_PULSE - 0.04) * burst.power)
	glow = math.max(glow, burst.power)
	gainPop = math.max(gainPop, GAIN_POP_MIN + (GAIN_POP - GAIN_POP_MIN) * burst.power)
	gainFlash = math.max(gainFlash, GAIN_FLASH_MIN + (1 - GAIN_FLASH_MIN) * burst.power)
	coinSound(sprite)
	if not burst.landed then
		burst.landed = true
		-- 부스터 코인은 글자·고리·반짝이를 더 일찍(작은 양부터) 붙이고, 거리 코인은 평소에는 숫자만 오르게 아주 많을 때만.
		-- 머리 위에 '+N'을 띄운 무더기는 '+N'·반짝이를 머리에서 이미 보였으므로 칸에서는 고리만
		local boost = burst.id ~= nil
		local x, y = target((refSize()))
		if not burst.viaHead and (boost or burst.power >= 0.6) then
			popup(burst)
		end
		if burst.power >= (if boost then 0.25 else 0.6) then
			ring(burst, x, y, layer, "Pill")
		end
		if not burst.viaHead and burst.power >= (if boost then 0.55 else 0.8) then
			sparks(burst, x, y, layer, "Pill")
			playSound(FX.SoundAccentSpeed, FX.SoundVolume + 0.4 * burst.power, true)
			State.emit("Sound", "CoinBurst", { volume = 0.6 + 0.4 * burst.power })
		end
		if boost and burst.power >= 0.8 then
			gleam(burst.power)
		end
	end
end

-- ------------------------------------------------------------ 이번 비행 코인 세기
local function resetCount()
	earned = 0
	claimed = 0
	distanceClaimed = 0
	landed = 0
	table.clear(claimedBy)
	table.clear(gatherFrom)
	table.clear(usedAt)
	usedCount = 0
	sortOrder()
	lastDistance = 0
	official = nil
	walletAfter = nil
	bonusEarned = 0
	bonusDue = 0
	bonusClaimed = 0
	bonusLanded = 0
	counter:SetAttribute("Official", -1)
	counter:SetAttribute("Mismatch", 0)
	-- 검사 도구가 봄: 이번 비행에 받은·날린·칸에 닿은 미션 보너스 (Earned·Claimed 는 거리·부스터 코인만)
	counter:SetAttribute("MissionBonus", 0)
	counter:SetAttribute("MissionClaimed", 0)
	counter:SetAttribute("MissionLanded", 0)
	table.clear(boostBonusClaimed)
	boostBonusSeen = 0
	boostBonusSent = 0
	boostBonusLanded = 0
	-- 검사 도구가 봄: 이번 비행에 받은·날린·칸에 닿은 부스터 보너스 (이것도 Earned·Claimed 에 안 들어감)
	counter:SetAttribute("BoosterBonus", 0)
	counter:SetAttribute("BoosterBonusClaimed", 0)
	counter:SetAttribute("BoosterBonusLanded", 0)
	airSeen = 0
	table.clear(airDue)
	table.clear(airShown)
	airEarned = 0
	airClaimed = 0
	airLanded = 0
	-- 검사 도구가 봄: 이번 비행에 받은·날린·칸에 닿은 대기권 층 돌파 보너스 (이것도 Earned·Claimed 에 안 들어감)
	counter:SetAttribute("AirBonus", 0)
	counter:SetAttribute("AirClaimed", 0)
	counter:SetAttribute("AirLanded", 0)
	for _, id in ipairs(ORDER) do
		counter:SetAttribute("Boost_" .. id, 0) -- 검사 도구가 봄: 부스터마다 날려 보낸 코인
	end
end

local function clearSprites()
	for _, sprite in ipairs(sprites) do
		sprite.holder:Destroy()
	end
	table.clear(sprites)
	for _, effect in ipairs(effects) do
		effect.frame:Destroy()
	end
	table.clear(effects)
	for _, h in ipairs(headLabels) do
		h.label:Destroy()
	end
	table.clear(headLabels)
end

-- 번 코인을 거리 코인과 부스터 코인으로 나눠 날림. flush 면 기다리지 않고 남은 것을 모두 날림 (비행이 끝났을 때).
-- 거리는 화면용으로 부드럽게 이은 값이 아니라 서버가 보낸 값(Km)을 씀: 부스터 거리와 같은 순간의 값이고,
-- 앞질러 어림한 거리로 정산보다 많이 세는 일이 없음 (어차피 0.3초마다 모아서 날리므로 0.1초 간격이면 충분)
-- 코인은 두 몫으로 나눠 셈: 황금 항로 몫(전체 - 거리만)과 '거리만' 몫. 거리 코인과 다른 부스터 코인은 '거리만' 몫
-- 안에서만 날려서, 끝에 황금 항로 코인 합이 정산의 '황금 항로 +N'과 꼭 같게 함.
local function collect(flush: boolean)
	local total, shares, plain = liveCoins(State.number("Km"))
	earned = math.max(earned, total)
	if not flush and shares.Golden ~= nil then
		-- 황금 항로 몫은 내림 때문에 잠깐 1개 줄었다가 돌아올 때가 있어, 비행 중에는 1개 덜 날리고 끝에 맞춤
		shares.Golden = math.max(shares.Golden - 1, 0)
	end
	local clock = os.clock()
	local seen = 0
	for _, info in ipairs(Boosters.List) do
		if usedAt[info.Id] == nil and State.flag(Boosters.usedAttribute(info.Id)) then
			usedCount += 1
			usedAt[info.Id] = usedCount
			sortOrder()
		end
		seen += math.max(math.floor(State.number(Boosters.bonusAttribute(info.Id))), 0)
	end
	if seen ~= boostBonusSeen then
		boostBonusSeen = seen
		counter:SetAttribute("BoosterBonus", seen) -- 검사 도구가 봄: 받은 부스터 보너스 합
	end
	local othersClaimed = 0 -- 황금 항로가 아닌 부스터로 날린 코인
	for id, amount in pairs(claimedBy) do
		if id ~= "Golden" then
			othersClaimed += amount
		end
	end
	local othersPending = 0 -- 그 부스터들이 모으는 중인 코인 (이 줄에서는 지금 부스터보다 나중에 쓴 것들의 몫)
	for _, id in ipairs(order) do
		local due = (shares[id] or 0) - (claimedBy[id] or 0)
		-- 부스터 보너스: 이 부스터를 썼으면 서버가 알린 보너스 중 아직 안 날린 것. 그 부스터의 거리 코인과 한 무더기로 날림
		local bonus = math.max(math.floor(State.number(Boosters.bonusAttribute(id)) - (boostBonusClaimed[id] or 0)), 0)
		if due >= 1 or bonus >= 1 then
			local started = gatherFrom[id]
			if started == nil then
				started = clock
				gatherFrom[id] = clock
			end
			-- 쓴 사람을 비추는 클로즈업이 끝나 카메라가 내 캐릭터로 돌아온 뒤에 날림 (너무 오래 기다리면 그냥)
			local waited = clock - started
			local settling = clock - closeupSeen < CAMERA_SETTLE
			if flush or (waited >= FX.BoostGather and (not settling or waited >= FX.BoostGather + BOOST_WAIT_MAX)) then
				local give = 0
				if due >= 1 then
					local room = earned - claimed
					if id ~= "Golden" then
						room = math.min(room, plain - distanceClaimed - othersClaimed - othersPending)
					end
					give = math.min(math.floor(due), room)
					if give < 1 then
						give = 0
					end
				end
				if give + bonus >= 1 then
					launch(id, give + bonus, bonus)
				end
				if give >= 1 then
					claimedBy[id] = (claimedBy[id] or 0) + give
					claimed += give
					due -= give
					if id ~= "Golden" then
						othersClaimed += give
					end
					counter:SetAttribute("Boost_" .. id, claimedBy[id])
				end
				if bonus >= 1 then
					boostBonusClaimed[id] = (boostBonusClaimed[id] or 0) + bonus
					boostBonusSent += bonus
					counter:SetAttribute("BoosterBonusClaimed", boostBonusSent) -- 검사 도구가 봄
				end
				gatherFrom[id] = nil
			end
		else
			gatherFrom[id] = nil
		end
		if id ~= "Golden" and due > 0 then
			othersPending += due
		end
	end
	-- 거리 코인: '거리만' 몫에서 다른 부스터 코인(날린 것 + 모으는 중)을 뺀 나머지
	local distanceDue = math.floor(math.min(plain - distanceClaimed - othersClaimed - othersPending, earned - claimed))
	if distanceDue >= 1 and (flush or clock - lastDistance >= FX.DistanceInterval) then
		launch(nil, distanceDue)
		claimed += distanceDue
		distanceClaimed += distanceDue
		lastDistance = clock
	end
	if flush and earned - claimed >= 1 then
		-- 부스터 몫이 다 못 받고 남은 것까지 모두
		local rest = earned - claimed
		launch(nil, rest)
		claimed += rest
		distanceClaimed += rest
	end
	counter:SetAttribute("Earned", earned)
	counter:SetAttribute("Claimed", claimed)
end

-- 미션 보너스: 받은 뒤 MissionDelay 초 기다렸다가 (미션 결과 글자가 먼저 뜨게) 내 머리에서 한 무더기로 튀어오름.
-- 부스터 코인처럼 클로즈업 중이면 끝나 카메라가 내 캐릭터로 돌아온 뒤에 (너무 오래 기다리면 그냥). flush 면 바로 (비행이 끝남)
local function collectBonus(flush: boolean)
	if bonusDue < 1 then
		return
	end
	local clock = os.clock()
	local waited = clock - bonusFrom
	local settled = clock - closeupSeen >= CAMERA_SETTLE
	if flush or (waited >= FX.MissionDelay and (settled or waited >= FX.MissionDelay + BOOST_WAIT_MAX)) then
		local give = bonusDue
		bonusDue = 0
		launch(MISSION, give)
		bonusClaimed += give
		counter:SetAttribute("MissionClaimed", bonusClaimed)
	end
end

-- 대기권 층 돌파 보너스: 서버가 뚫은 층 수(AirBroken)를 늘리면 그 층 보너스를 받아 두고, 그 층 'OO 돌파!' 글자가 뜬 뒤
-- CoinDelay 초에 (클로즈업 중이면 끝나 카메라가 내 캐릭터로 돌아온 뒤에) 그 층 색 무더기로 날림. 낮은 층부터 차례로.
-- flush 면 기다리지 않고 남은 것을 모두 날림 (비행이 끝남)
local function collectAir(flush: boolean)
	local broken = State.number("AirBroken")
	if broken > airSeen then
		local clock = os.clock()
		for index = airSeen + 1, broken do
			local amount = math.max(math.floor(State.number(AirLayers.bonusAttribute(index))), 0)
			if amount >= 1 then
				table.insert(airDue, { index = index, amount = amount, seenAt = clock })
				airEarned += amount
			end
		end
		airSeen = broken
		counter:SetAttribute("AirBonus", airEarned)
	end
	if #airDue == 0 then
		return
	end
	local clock = os.clock()
	local settled = clock - closeupSeen >= CAMERA_SETTLE
	while #airDue > 0 do
		local due = airDue[1]
		local shown = airShown[due.index]
		local waited = clock - due.seenAt
		local ready = flush
			or (shown ~= nil and clock - shown >= Config.AirLayers.CoinDelay and (settled or waited >= AIR_WAIT_MAX))
			or waited >= AIR_WAIT_MAX + Config.AirLayers.CoinDelay
		if not ready then
			break
		end
		table.remove(airDue, 1)
		launch(AirLayers.burstId(due.index), due.amount)
		airClaimed += due.amount
		counter:SetAttribute("AirClaimed", airClaimed)
	end
end

-- ------------------------------------------------------------ 매 프레임
local function animateSprites(dt: number)
	local refW, refH = refSize()
	local tx, ty = target(refW)
	local _, _, _, bottom = band(refW, refH)
	for i = #sprites, 1, -1 do
		local s = sprites[i]
		s.age += dt
		-- 단계 넘기기: 튀어올라 떠 있다가 -> 보유 코인 칸으로
		if s.stage == "out" and s.age >= s.flyAt then
			beginLeg(s, s.x, s.y, tx, ty)
		end
		if s.stage == "pill" and s.age - s.stageAt >= s.fly then
			arrive(s)
			s.holder:Destroy()
			table.remove(sprites, i)
			continue
		end
		local x, y, scale
		if s.stage == "out" then
			if s.age < 0 then
				x, y, scale = s.fromX, s.fromY, 0.01
			elseif s.age < s.scatter then
				-- 머리에서 튀어오름: 떠 있을 자리로 가는 길 위로 hop 만큼 더 솟았다가 내려앉음 (포물선)
				local u = s.age / s.scatter
				x = s.fromX + (s.midX - s.fromX) * u
				y = s.fromY + (s.midY - s.fromY) * u - s.hop * 4 * u * (1 - u)
				scale = 0.4 + 0.6 * math.min(u * 2.5, 1)
			else
				-- 잠깐 떠 있음
				x = s.midX
				y = s.midY + math.sin((s.age - s.scatter) * 9 + s.phase) * 2
				scale = 1
			end
		else
			-- 보유 코인 칸으로 빨려 들어감 (가까울수록 빨라짐)
			local u = math.clamp((s.age - s.stageAt) / s.fly, 0, 1)
			local e = u ^ 1.8
			local cx = (s.legX + tx) * 0.5 + s.bendX
			local cy = (s.legY + ty) * 0.5 + s.bendY
			local a = 1 - e
			x = a * a * s.legX + 2 * a * e * cx + e * e * tx
			y = a * a * s.legY + 2 * a * e * cy + e * e * ty
			scale = 1 - 0.35 * e
		end
		-- 화면 안, 아래쪽 미션 판 위로만
		x = math.clamp(x, 0, refW)
		y = math.clamp(y, 0, bottom)
		s.x, s.y = x, y
		local px = s.size * scale
		s.holder.Position = UDim2.fromOffset(x, y)
		s.holder.Size = UDim2.fromOffset(px, px)
		-- 동전이 도는 모습: 좌우 폭만 줄었다 늘었다
		local flip = math.abs(math.cos(math.max(s.age, 0) * s.spin + s.phase))
		s.coin.Size = UDim2.fromScale(math.max(flip, 0.2), 1)
	end
end

-- 머리 위 '+N' 글자: 거리 코인이 더 안 튀어오르면(부스터는 잠깐 뒤) 떠오르며 사라짐. 여러 개면 위로 쌓음
local function updateHeadLabels(dt: number)
	if #headLabels == 0 then
		return
	end
	local now = os.clock()
	for _, h in ipairs(headLabels) do
		local released = h.released
		if released == nil then
			local quiet = now - h.last
			local done
			if h.id == nil then
				done = quiet > 0.45 or now - h.born > FX.HeadLabelSeconds
			else
				done = now - h.born > BOOST_LABEL_SECONDS
			end
			if not headOn then
				h.released, h.fadeTime = now, HEAD_LABEL_CUT
			elseif done then
				h.released = now
			end
		elseif not headOn and h.fadeTime > HEAD_LABEL_CUT then
			-- 사라지던 글자도 카메라가 바뀌면 빨리 (지금 흐린 정도에서 이어서)
			local u = (now - released) / h.fadeTime
			h.released, h.fadeTime = now - u * HEAD_LABEL_CUT, HEAD_LABEL_CUT
		end
	end
	-- 거리 '+N'이 머리에 가장 가깝게, 그 위로 부스터 '+N'(먼저 생긴 것부터)
	local stack = 0
	local reach = 0 -- 코인이 닿을 때 커졌다 돌아오는 글자(최대 1.25배)까지 든 높이
	for pass = 1, 2 do
		for _, h in ipairs(headLabels) do
			if h.released == nil and ((pass == 1) == (h.id == nil)) then
				h.lift += (stack - h.lift) * math.min(1, dt * 12)
				reach = math.max(reach, stack + h.size * 1.25)
				stack += h.size + 4
			end
		end
	end
	if headOn then
		-- 머리 바로 위 (걸어도 바로 따라감). 안내 글자와 겹치면 그 위로: 떠오르며 사라지는 글자까지 비키게 높이를 잼.
		-- 새 안내 글자가 뜨면 빠르게 올리고, 내려올 때는 천천히. 카메라가 바뀌었거나 많이 옮기면 바로
		local extent = math.max(stack, reach, 24)
		for _, h in ipairs(headLabels) do
			local released = h.released
			if released ~= nil then
				extent = math.max(extent, h.lift + h.size + 30 * math.min((now - released) / h.fadeTime, 1))
			end
		end
		local base = headTopY - HEAD_LABEL_GAP
		local dodge = base - clearOfHud(headX, base, extent)
		-- 비킨 뒤 글자 묶음이 줄어 내려올 때: 길에 안내 글자가 있으면 그 글자가 사라질 때까지 위에 머묾
		-- (예전에는 천천히 내려오며 글자 위를 지나가 큰 글자는 오래 겹쳐 보이고, 묶음이 늘었다 줄었다 하면 오르내렸음)
		if dodge > 0 then
			labelHold = true
		end
		if headFresh or labelDodge < 0.5 then
			labelHold = false
		elseif labelHold and dodge < labelDodge then
			dodge = math.max(dodge, base - stopAboveHud(headX, base - labelDodge, base - dodge))
		end
		local rate = if dodge > labelDodge then 30 else 10
		labelDodge = if headFresh or math.abs(dodge - labelDodge) > 200 then dodge else labelDodge + (dodge - labelDodge) * math.min(1, dt * rate)
		labelBase = base - labelDodge
	end
	for i = #headLabels, 1, -1 do
		local h = headLabels[i]
		local fade, rise = 0, 0
		local released = h.released
		if released ~= nil then
			local u = (now - released) / h.fadeTime
			if u >= 1 then
				h.label:Destroy()
				table.remove(headLabels, i)
				continue
			end
			fade, rise = u, 30 * u
		end
		if headOn then
			h.x, h.y = headX, labelBase
		end
		h.pop *= math.exp(-dt * 10)
		h.label.Position = UDim2.fromOffset(h.x, h.y - h.lift - rise)
		h.label.TextSize = math.max(1, math.floor(h.size * (1 + 0.25 * h.pop) + 0.5))
		h.label.TextTransparency = fade
		h.label.TextStrokeTransparency = 0.15 + 0.85 * fade
	end
end

local function animateEffects(dt: number)
	for i = #effects, 1, -1 do
		local effect = effects[i]
		effect.age += dt
		local u = effect.age / effect.life
		if u >= 1 then
			effect.frame:Destroy()
			table.remove(effects, i)
			continue
		end
		local frame = effect.frame
		if effect.kind == "popup" then
			-- 처음 0.25초는 커지며 나타나고, 뒤쪽 40% 동안 흐려짐
			local label = frame :: TextLabel
			local fade = math.clamp((u - 0.6) / 0.4, 0, 1)
			label.Position = UDim2.fromOffset(effect.x, effect.y + effect.vy * effect.age)
			label.TextTransparency = fade
			label.TextStrokeTransparency = 0.15 + 0.85 * fade
			local pop = math.clamp(effect.age / 0.25, 0, 1)
			label.TextSize = math.max(1, math.floor(effect.size * (0.6 + 0.4 * pop) + 0.5))
		elseif effect.kind == "ring" then
			local e = 1 - (1 - u) * (1 - u)
			local size = effect.size + effect.grow * e
			frame.Size = UDim2.fromOffset(size, size)
			if effect.stroke then
				effect.stroke.Transparency = 0.1 + 0.9 * u
			end
		else
			effect.x += effect.vx * dt
			effect.y += effect.vy * dt
			effect.vx *= math.exp(-dt * 3)
			effect.vy *= math.exp(-dt * 3)
			frame.Position = UDim2.fromOffset(effect.x, effect.y)
			frame.BackgroundTransparency = u
			local size = effect.size * (1 - 0.6 * u)
			frame.Size = UDim2.fromOffset(size, size)
		end
	end
end

-- 글자가 width 안에 들어가는 가장 큰 글자 크기 (maxSize 에서 minSize 까지 줄여 봄). TextScaled 는 화면 전체 UIScale 아래에서
-- 어떻게 되는지 확인되지 않아 직접 잼. 글자 수가 바뀔 때만 부름
local function fitSize(text: string, maxSize: number, minSize: number, width: number): number
	local fit = maxSize
	while fit > minSize do
		local ok, bounds = pcall(function()
			return TextService:GetTextSize(text, fit, Ui.Font, Vector2.new(100000, 1000))
		end)
		if not ok or bounds.X <= width then
			break
		end
		fit -= 1
	end
	return fit
end

local function updateCounter(dt: number)
	-- 보유 코인 칸: 코인이 닿을 때 커졌다 돌아오고 테두리가 빛남. 날아온 코인이 아닌 것으로 늘 때도 (감사 코인·디버그) 살짝
	pulse *= math.exp(-dt * 9)
	glow *= math.exp(-dt * 4)
	local value = walletCoins()
	if lastValue >= 0 and value > lastValue and not arrivedNow then
		pulse = math.max(pulse, 0.08)
		glow = math.max(glow, 0.4)
	end
	counterScale.Scale = 1 + math.min(pulse, MAX_PULSE)
	counterStroke.Thickness = 2 + 3 * glow
	counterStroke.Transparency = 0.35 * (1 - glow)
	lastValue = value
	arrivedNow = false
	local text = Fmt.comma(value)
	numberLabel.Text = text
	if #text ~= fittedLength then
		fittedLength = #text
		numberLabel.TextSize = fitSize(text, NUMBER_SIZE, NUMBER_MIN, TEXT_WIDTH)
	end
	-- 이번 비행으로 번 코인: 탄 사람에게 비행 ~ 정산 동안 보유 코인 칸 바로 아래에 '+N' 글자로만
	local flight = shownCoins()
	local showFlight = inFlight or (official ~= nil and State.phase() == "Results")
	gainLabel.Visible = showFlight
	if showFlight then
		local flightText = "+" .. Fmt.comma(flight)
		gainLabel.Text = flightText
		if #flightText ~= fittedGain then
			-- 줄 너비에 들어가는 가장 큰 크기까지만 커짐. 숫자가 아주 길면 평소 크기도 그만큼 줄어듦 (그때는 번쩍임만)
			fittedGain = #flightText
			gainLimit = fitSize(flightText, math.floor(GAIN_SIZE * (1 + GAIN_POP) + 0.5), GAIN_MIN, GAIN_WIDTH)
			gainBase = math.min(GAIN_SIZE, gainLimit)
			gainLabel:SetAttribute("Base", gainBase) -- 검사 도구가 봄: 커졌다 돌아오기 전 글자 크기
		end
		-- 코인이 닿을 때 커졌다 돌아오며 하얗게 번쩍임. 글자 크기·색은 몇 단계로만 바꿈 (평소 32 -> 가장 클 때 38)
		gainPop *= math.exp(-dt * 9)
		gainFlash *= math.exp(-dt * 6)
		local size = math.min(math.floor(gainBase * (1 + math.min(gainPop, GAIN_POP)) + 0.5), gainLimit)
		local tint = math.floor(gainFlash * GAIN_TINTS + 0.5)
		if size ~= gainSize then
			gainSize = size
			gainLabel.TextSize = size
		end
		if tint ~= gainTint then
			gainTint = tint
			gainLabel.TextColor3 = C.Yellow:Lerp(C.White, 0.85 * tint / GAIN_TINTS)
		end
	else
		gainPop, gainFlash = 0, 0
	end
	counter:SetAttribute("Wallet", value) -- 검사 도구가 봄
	counter:SetAttribute("Shown", flight)
	counter:SetAttribute("Landed", landed)
	counter:SetAttribute("InFlight", inFlight)
end

function CoinFx.update(dt: number)
	local phase = State.phase()
	local crew = State.role() == "Crew"
	local wallet = State.myNumber("Coins")
	if phase ~= lastPhase then
		local previous = lastPhase
		lastPhase = phase
		if phase == "Flight" then
			clearSprites()
			resetCount()
			counting = crew
			inFlight = crew
			flightOver = false
			walletBase = wallet
			lastWallet = wallet
		elseif previous == "Flight" and counting then
			-- 비행이 끝남: 남은 코인을 모두 날려 보냄 (정산 값과 같아짐)
			collect(true)
			counting = false
			flightOver = true
		end
		if phase == "Join" then
			counting = false
			inFlight = false
			clearSprites()
			resetCount()
		end
	end
	updateHead()
	if counting and phase == "Flight" then
		collect(false)
	end
	if inFlight then
		collectBonus(not counting) -- 비행이 끝난 뒤에 온 미션 보너스는 바로
		collectAir(not counting) -- 대기권 층 돌파 보너스도 (비행이 끝나면 남은 것을 바로)
	end
	if inFlight then
		local change = wallet - lastWallet
		if change ~= 0 and (not flightOver or change < 0) then
			-- 비행 중에 따로 받거나 쓴 코인 (감사·디버그). 비행이 끝난 뒤 늘어나는 것은 정산 몫이라 빼고, 줄어드는 것(정산 중 뽑기)은 바로 뺌
			walletBase += change
			if flightOver and walletAfter ~= nil then
				walletAfter = (walletAfter :: number) + change
			end
		end
		if official ~= nil and not counting and #sprites == 0 and wallet >= (walletAfter or 0) then
			inFlight = false -- 정산 코인이 다 날아와 닿았고 서버의 보유 코인에도 들어감: 이제 그 값을 그대로 보임
		end
	end
	lastWallet = wallet
	animateSprites(dt)
	updateHeadLabels(dt)
	animateEffects(dt)
	if official ~= nil and not counting and #sprites == 0 then
		-- 날아가는 코인이 다 닿은 뒤에도 정산 값과 다르면 알림용으로 기록 (검사 도구가 봄)
		counter:SetAttribute("Mismatch", official - math.floor(landed * afkFactor()))
	end
	updateCounter(dt)
end

function CoinFx.init()
	-- 날아가는 코인은 비행 화면(Hud 10)·부스터 메뉴(11)·미션 판(12) 아래, 화면 번쩍임(5) 위
	local _, flyBase = Ui.screen("RoflyCoinFly", 9)
	flyRoot = flyBase
	gleamFrame = Ui.frame(flyRoot, "CoinGleam", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = GOLD,
		BackgroundTransparency = 1,
	})
	flyLayer = Ui.frame(flyRoot, "CoinFlyLayer", { Size = UDim2.fromScale(1, 1) })
	-- 칸과 그 위의 글자·고리는 맨 위 (코인이 칸 안으로 들어가 사라지는 것처럼 보임)
	local _, base = Ui.screen("RoflyCoins", 13)
	root = base
	-- 보유 코인 칸: 가운데를 기준으로 두어야 커지는 효과(UIScale)가 제자리에서 커짐
	counter = Ui.panel(root, "CoinCounter", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -(CoinFx.Right + CoinFx.Width / 2), 0, CoinFx.Top + CoinFx.Height / 2),
		Size = UDim2.fromOffset(CoinFx.Width, CoinFx.Height),
		BackgroundTransparency = 0.3,
	})
	counterStroke = Ui.stroke(counter, GOLD, 2, 0.35)
	counterScale = Ui.make("UIScale", { Parent = counter })
	local icon = makeCoin(counter, "CoinIcon", ICON, nil, nil)
	icon.Position = UDim2.fromOffset(ICON_X + ICON / 2, CoinFx.Height / 2)
	local body = icon:FindFirstChild("Body")
	if body and body:IsA("ImageLabel") then
		body.Size = UDim2.fromScale(1.2, 1.2) -- 코인 그림은 비스듬해서 도형 코인보다 작아 보임: 칸 안에서 조금 크게
	end
	Ui.label(counter, "CoinCaption", Lang.t("보유 코인"), CAPTION_SIZE, {
		Position = UDim2.fromOffset(TEXT_X, 3),
		Size = UDim2.fromOffset(TEXT_WIDTH, 13),
		Font = Ui.FontLight,
		TextColor3 = C.Dim,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextStrokeTransparency = 0.5,
	})
	numberLabel = Ui.label(counter, "CoinCount", "0", NUMBER_SIZE, {
		Position = UDim2.fromOffset(TEXT_X, 14),
		Size = UDim2.fromOffset(TEXT_WIDTH, 24),
		TextColor3 = C.Yellow,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextStrokeTransparency = 0.3,
	})
	-- 이번 비행 '+N': 보유 코인 칸 바로 아래 줄에 상자·그림 없이 글자만 (Nick 12-04). 보유 코인 숫자와 왼쪽 끝을 맞추고,
	-- 굵은 노란 글자에 어두운 외곽선을 둘러 어떤 배경에서도 잘 보이게. 글자는 왼쪽 끝·줄 가운데를 두고 커짐
	gainLabel = Ui.label(root, "CoinFlightGain", "+0", GAIN_SIZE, {
		Position = UDim2.new(1, -(CoinFx.Right + CoinFx.Width) + TEXT_X, 0, CoinFx.GainTop),
		Size = UDim2.fromOffset(GAIN_WIDTH, CoinFx.GainHeight),
		TextColor3 = C.Yellow,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextStrokeColor3 = GAIN_OUTLINE,
		TextStrokeTransparency = 0,
		Visible = false,
	})
	Ui.make("UIStroke", {
		Color = GAIN_OUTLINE,
		Thickness = GAIN_STROKE,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual, -- 글자 둘레에
		LineJoinMode = Enum.LineJoinMode.Round,
		Parent = gainLabel,
	})
	layer = Ui.frame(root, "CoinLayer", { Size = UDim2.fromScale(1, 1) })
	resetCount()

	-- 코인 소리: 여러 개를 돌려 써서 빨리 이어져도 앞 소리가 끊기지 않게 (효과음 묶음의 Coin 구간, 묶음이 없으면 조용함)
	local folder = Instance.new("Folder")
	folder.Name = "RoflyCoinSounds"
	for i = 1, 6 do
		local sound = Sfx.newSound("Coin", folder)
		if sound then
			sound.Name = "Coin" .. tostring(i)
			sound.Volume = FX.SoundVolume
			table.insert(sounds, sound)
		end
	end
	folder.Parent = SoundService

	State.on("FlightEnd", function(_info: any)
		flightOver = true
	end)
	State.on("AirBreak", function(index: any)
		-- 'OO 돌파!' 글자가 떴음 (client/AirBreak): 그 층 보너스 코인을 CoinDelay 뒤에 날림
		if type(index) == "number" and airShown[index] == nil then
			airShown[index] = os.clock()
		end
	end)
	State.on("MissionResult", function(info: any)
		-- 미션 보너스: 내가 성공한 미션만 서버가 보너스 코인을 알려 줌 (정산 코인에도 들어 있음). 탄 사람이 비행하는 동안만
		if type(info) ~= "table" or type(info.bonus) ~= "number" or not (info.bonus >= 1) or not inFlight then
			return
		end
		local amount = math.floor(info.bonus)
		if bonusDue < 1 then
			bonusFrom = os.clock()
		end
		bonusDue += amount
		bonusEarned += amount
		counter:SetAttribute("MissionBonus", bonusEarned)
	end)
	State.on("Results", function(data: any)
		if type(data) == "table" and type(data.me) == "table" and type(data.me.coins) == "number" then
			official = data.me.coins
			if type(data.me.wallet) == "number" then
				walletAfter = data.me.wallet
				-- 정산 전 보유 코인 (비행 중 따로 받은 코인 포함). 신호가 어떤 순서로 와도 끝 숫자가 서버와 같게 다시 맞춤
				walletBase = data.me.wallet - data.me.coins
			end
			counter:SetAttribute("Official", data.me.coins)
		end
	end)
end

return CoinFx
