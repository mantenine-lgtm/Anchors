--!strict
-- ROFLY 데모 1의 모든 수치. 밸런스는 이 파일만 고치면 됩니다.
-- 비행 수치는 기획서 '수치 밸런스' 탭 1차 안(시뮬레이터 v8)과 같습니다.
-- 단, 데모 1에는 인접 시너지가 없어서(그리드의 어느 칸에 꽂아도 수치는 같음) 탭의 표(시너지 포함)보다 조금 짧게 납니다
-- (기본인 일반 Lv1 10명은 약 1%, 전설 Lv10 50명은 약 12%. 그래서 최대 구성도 80만 km 탈출에는 조금 못 미칩니다).
-- 맞춰 볼 값은 시너지 없는 확인값입니다: 일반 Lv1 10개 = 종류별 합계 32.2187, 전원 성공 + 완벽한 발사 26.9741 km, 82.05초.
-- "임시"라고 적힌 값은 기획서에 수치가 없어서 데모 1을 만들며 새로 잡은 값입니다.

local Config = {}

Config.Version = "demo1"

-- 페이즈 길이(초)
Config.Phase = {
	Join = 30, -- 참여 확인 ("붕괴까지" 타이머)
	JoinAllReady = 5, -- 임시: 서버의 모든 사람이 탑승을 누르면 이만큼만 더 기다림 (혼자 테스트할 때 30초를 다 기다리지 않게)
	Build = 45, -- 부품 조립 (기획서 본문 값)
	BuildAllPlaced = 5, -- 임시: 탄 사람이 모두 부품을 다 꽂으면 이만큼만 더 기다림 (혼자 테스트할 때 45초를 다 기다리지 않게)
	Countdown = 10,
	Results = 25, -- 정산 화면 + 다음 행성 슬롯 (임시: 슬롯을 넣으며 20초에서 늘림)
	FlightMax = 600, -- 안전장치: 이보다 길어지면 비행을 끝냄
}

-- 다음 행성 슬롯 (정산 페이즈 안에서, 임시 값): 정산 화면을 StartAfter 초 보여 준 뒤 슬롯이 Spin 초 돌고 멈춤.
-- 멈춘 뒤 정산이 끝날 때까지(25 - 15 - 5 = 5초) 뽑힌 행성을 보여 주고, 판이 끝나면 그 행성으로 바뀝니다.
Config.PlanetSlot = {
	StartAfter = 15,
	Spin = 5,
	Intro = 0.6, -- 돌기 전에 슬롯 판이 먼저 나와 있는 시간
	Cycles = 3, -- 멈추기 전에 후보를 몇 바퀴 돌리는지
	RarePercent = 10, -- 확률이 이 % 이하면 '희귀'로 표시
}

-- 행성마다 다른 규칙 (Nick 11-29 "행성마다 코인 보너스나 충격파 속도, 폭파 안정권 거리 등 여러 요소에서 다양성 넣어줘,
-- 수치적으로 그걸 보여주지는 말것"). 수치는 모두 임시. 이 숫자는 화면 어디에도 나오지 않고, 비행이 일찍 끝나거나 코인이 많이
-- 쌓이는 것처럼 플레이로만 느껴집니다 (코인 연출 크기는 기본 코인이 기준이라 코인이 많은 행성에서는 코인이 더 크게 튀어오름).
-- 판의 규칙은 조립이 시작할 때의 발사 행성으로 정하고(RoundState 의 RulesPlanet), 정산이 끝날 때까지 그대로입니다
-- (발사 전에 디버그 패널로 행성이나 시험 방식을 바꾸면 그때 다시 정함).
-- 1 이면 기본값 그대로 (EscapeKm 은 기본 Config.Flight.RouteEnd 80만). 목록에 없는 행성도 기본값. 계산은 PlanetRules.luau
--   Coins    코인 배율: 거리 코인·황금 항로·미션 보너스 모두
--   Wave     충격파가 빨라지는 빠르기 배율 (Config.Flight.WaveRate·WaveRateGrowth 에 곱함). 1.12 면 보통 판(약 80초)이 6초쯤 일찍 끝남
--   EscapeKm 폭발권 밖 = 탈출 지점 (km). 붕괴 폭발이 큰 행성일수록 멂. 전광판 결승선과 위쪽 '다음 스테이지까지'도 여기에 맞춤
--   Launch   발사 속도 배율 (행성 중력·공기. 충격파는 그대로라 거리가 거의 이만큼 바뀜)
--   Fever    부품 피버 확률 배율 (Config.Fever 의 SuccessChance·FailChance 에 곱함. 1 을 넘으면 1)
--   Exp      부품 경험치 배율 (Config.Progress.ExpPerSecond 에 곱함)
-- 다음 행성 슬롯에서 자주 나오는 만큼(가중치, 지난 행성 빼고) 평균하면 거리·비행 시간 +1%, 코인 +2%, 경험치 +3%
-- (시뮬레이션: 혼자 + 봇 9 일반 Lv1 부터 50명 전설 만렙까지, 미션 성공률 85%): 밸런스 v8.2·경제 v10 을 거의 그대로 둠.
-- 행성마다 거리 -5% ~ +5%, 비행 시간 -8% ~ +9%, 코인 0.8 ~ 1.6배. 최고 기록(뽑기 값 = 최고 기록 × 50)이 행성 운으로 크게
-- 뛰지 않도록 거리는 조금만 바꾸고, 보상 차이는 코인 배율로 줌.
Config.PlanetRules = {
	-- 디버그 패널에서 바꾸는 시험 방식. 끄기 = 모든 행성이 기본값 (행성끼리 견줘 보기용)
	Default = "normal",
	Modes = {
		{ Id = "normal", Name = "보통" },
		{ Id = "off", Name = "끄기" },
	},
	List = {
		-- 용암: 붕괴가 격렬함. 충격파가 빠르고 폭발권이 넓지만, 분화가 로켓을 밀어 올리고 코인이 많음
		lava = { Coins = 1.25, Wave = 1.12, EscapeKm = 900000, Launch = 1.05, Fever = 1, Exp = 1 },
		-- 얼음: 얼어붙어 붕괴가 느림. 오래 날지만 코인이 적음
		ice = { Coins = 0.8, Wave = 0.9, EscapeKm = 800000, Launch = 1, Fever = 1, Exp = 1 },
		-- 정글: 생명력. 부품 피버가 잘 걸리고 부품이 잘 자라지만, 짙은 공기 때문에 발사가 조금 느림
		jungle = { Coins = 1, Wave = 1, EscapeKm = 800000, Launch = 0.95, Fever = 1.4, Exp = 1.1 },
		-- 사막: 메마르고 가벼움. 발사가 빠르고 폭발권이 좁지만, 땅이 잘 부서져 충격파가 조금 빠름
		desert = { Coins = 0.97, Wave = 1.05, EscapeKm = 700000, Launch = 1.06, Fever = 1, Exp = 1 },
		-- 수정 (희귀): 공명. 코인과 부품 피버가 크게 늘고 작은 행성이라 폭발권이 가장 좁음. 수정이 깨지며 충격파가 조금 빠름
		crystal = { Coins = 1.5, Wave = 1.06, EscapeKm = 600000, Launch = 1, Fever = 1.6, Exp = 1 },
		-- 바다: 물이 충격을 머금어 충격파가 느림. 무거운 물 때문에 발사가 조금 느리고 코인이 조금 적음
		ocean = { Coins = 0.92, Wave = 0.92, EscapeKm = 850000, Launch = 0.96, Fever = 1, Exp = 1 },
	},
}

-- 정산 화면 시상식 (Nick 11-29 "시상되는 케릭터들은 케릭터 외형 띄워주고 좀 더 보기 이쁘게", client/ResultsUi.luau).
-- 시각은 정산 판이 나온 뒤 초. 판은 정산 신호 ShowDelay 초 뒤에 나와 다음 행성 슬롯이 나오기 직전까지(약 12초) 보임.
-- 거리 숫자가 오르고 → 미션왕(왼쪽) → 구원자(오른쪽) → 영웅(가운데) 차례로 아바타가 시상대에 오르고 → 내 보상 줄
Config.Results = {
	ShowDelay = 2.2, -- 정산 신호 뒤 판이 나오기까지 (그동안 비행 끝 문구)
	CountSeconds = 1.0, -- 거리 숫자가 0 에서 올라가는 시간
	AwardAt = 1.2, -- 첫 시상(미션왕)이 나오는 때
	AwardGap = 0.6, -- 시상 사이 (미션왕 → 구원자 → 영웅)
	MineAt = 3.4, -- 내 보상·기여·기록 줄이 나오는 때
	MineGap = 0.12, -- 내 줄 사이
	Confetti = 36, -- 영웅이 나올 때 터지는 색종이 수 (폰 사양: 작은 프레임, ConfettiSeconds 뒤 모두 지움)
	ConfettiSeconds = 2.6,
}

-- 비행 계산 (FlightSim.luau 가 사용)
Config.Flight = {
	Dt = 0.05, -- 계산 한 칸(초)
	RefPower = 1, -- 파워 자릿수 기준: 자릿수 = log10(1 + 합계 / RefPower)
	BaseSpeed = 0.00575, -- 기준 발사 속도 (km/s)
	EngineExp = 0.2, -- 엔진 자릿수 1당 발사 속도 10^0.2배
	HotRate = 0.10, -- 최대 출력 구간: 초당 속도 증가율
	CruiseRate = 0.05, -- 순항 구간
	SailRate = 0.03, -- 솔라 세일 구간
	DecayRate = 0.08, -- 관성 구간: 초당 속도 감소율
	HotBase = 0, -- 최대 출력 시간 = HotBase + HotPerDigit × 방열판 자릿수
	HotPerDigit = 8,
	FuelBase = 16, -- 연료 시간 = FuelBase + FuelPerDigit × 연료탱크 자릿수
	FuelPerDigit = 9,
	SailBase = 14, -- 세일 시간 = SailBase + SailPerDigit × 솔라 세일 자릿수
	SailPerDigit = 11,
	KickBase = 0.40, -- 미션 1회 성공 가속 (항법컴퓨터)
	NavExp = 0.2,
	ComboStepBase = 0.065, -- 콤보 1단계당 가속 증가 (코어)
	CoreExp = 0.2,
	ComboMax = 5,
	PerfectMultiplier = 1.2, -- 전원 성공 보너스
	BoostDecayTime = 12, -- 미션 가속이 줄어드는 시간 상수(초)
	WaveStartRatio = 0.5, -- 충격파 시작 속도 = 로켓 발사 속도 × 이 값
	WaveRate = 0.06, -- 충격파 초당 가속률
	WaveRateGrowth = 0.0003, -- 충격파 가속률이 초마다 커지는 양
	WaveGraceTime = 1.0, -- 발사 직후 이 시간 동안은 따라잡히지 않음
	RouteEnd = 800000, -- 폭발권 밖 (km)
}

-- 방향 미션
Config.Mission = {
	FirstAt = 6, -- 첫 미션 판정 시각(비행 시작 후 초)
	Interval = 9, -- 판정 간격(초)
	ComboRule = 0.8, -- 팀 성공률이 이 이상이면 콤보 +1, 아니면 0
	-- 멀리 갈수록 입력이 많아짐 (Nick 11-29 "비행거리 멀어지면 멀어질수록 미션 입력 더 많이", 수치는 임시):
	-- 미션이 뜰 때 로켓이 있는 스테이지(화면 위쪽 제목, Config.Route.Stages)의 줄을 씁니다. 표보다 먼 스테이지는 마지막 줄 그대로.
	-- Inputs = 방향 미션 입력 수, Limit = 그 제한 시간(초. 입력 1개당 1.0초에서 0.6초로 점점 빠듯하게),
	-- Taps = 연타 미션에서 한 사람이 성공하려면 누를 횟수 (Config.Tap.Seconds 4초 동안).
	-- 마지막 줄이 폰에서도 누를 수 있는 상한: 입력 8개를 4.8초에(1초에 1.7개), 연타 20번(1초에 5번, 양손 번갈아).
	-- 입력 칸은 미션 판 너비에 맞춰 줄어듦 (8개면 칸 62). 예전에는 챕터(대기권·지구 궤도·달·태양계)마다 3·4·5·6개, 3→2초여서
	-- 보통 판(대기권 안, 100 km 아래)은 늘 3개였음.
	ByStage = {
		{ Inputs = 3, Limit = 3.0, Taps = 10 }, -- 1 붕괴하는 고향 행성 (0~3 km)
		{ Inputs = 4, Limit = 3.6, Taps = 12 }, -- 2 폭풍 구름층 (~10 km)
		{ Inputs = 5, Limit = 4.0, Taps = 14 }, -- 3 화산재 하늘 (~30 km)
		{ Inputs = 6, Limit = 4.2, Taps = 16 }, -- 4 오로라 하늘 (~100 km)
		{ Inputs = 7, Limit = 4.6, Taps = 18 }, -- 5 궤도 고철 지대 (~400 km)
		{ Inputs = 8, Limit = 4.8, Taps = 20 }, -- 6 지구 궤도 2 부터 끝까지 (400 km~)
	},
	InputGrace = 0.25, -- 통신 지연 여유(초)
	WrongInputResets = true, -- 틀리면 처음부터 다시 (제한 시간 안에서)
	AfkMissions = 5, -- 이만큼 연속으로 아무 입력이 없으면 판정에서 빠지고 코인 절반
	Keys = { "Up", "Left", "Right", "Down", "Jump" },
	ResultShowSeconds = 1.6,
}

-- 연타 미션 (Nick 11-28, 수치는 임시): 방향 미션 몇 번에 한 번은 연타 미션입니다. Seconds 초 동안 탄 사람 모두가 양옆 버튼(또는
-- 키보드 ← → 키)을 왼쪽·오른쪽 번갈아 빠르게 누르고, 로켓 전체의 연타 합계가 클수록 그 미션의 가속이 커집니다.
-- 미션 번호 First, First + Every, First + 2 × Every ... 가 연타 미션 (기본 3·7·11번째 = 비행 24초·60초·96초 판정).
-- 한 사람이 그 스테이지의 Taps 번(Config.Mission.ByStage, 첫 스테이지 10번 → 멀리 가면 20번) 이상 누르면 그 사람은 성공.
-- 팀 성공률·콤보·선장(연속 성공)·부품 피버는 방향 미션과 같은 규칙입니다.
-- 연타 단계 = log2(1 + 합계 / Ref), 최대 MaxLevel: 합계가 Ref·3Ref·7Ref·15Ref ... (두 배씩)를 넘을 때마다 1단계 (25·75·175·375 ...).
-- 그 미션의 가속 × (1 + PerLevel × 단계). 혼자 + 봇 9 ≈ 합계 220 → 3.3단계 ×1.66 (거리 약 +11%),
-- 50명 × 25번 → 5.7단계 ×2.13 (약 +21%), 100명 → 6.7단계 ×2.33 (약 +25%). 인원이 늘수록 조금씩만 더 세짐 (인원 효과 완만).
-- 원격 호출이 몰리지 않게 클라이언트는 누른 횟수를 모아서 SendInterval 초마다 한 번(누적 횟수) 보내고,
-- 서버는 합계를 ShowInterval 초마다 RoundState.TapTotal 로 알립니다.
Config.Tap = {
	First = 3,
	Every = 4,
	Seconds = 4, -- 연타 시간 (판정 Seconds + Mission.InputGrace 초 전에 시작)
	-- 성공 기준(한 사람이 누를 횟수)은 거리에 따라 Config.Mission.ByStage 의 Taps (10 → 20번)
	AlternateSides = true, -- 왼쪽·오른쪽을 번갈아 눌러야 셈 (같은 쪽을 연달아 누르면 안 셈. 첫 번째는 어느 쪽이든, Nick 11-29)
	Ref = 25, -- 연타 단계 기준 합계
	PerLevel = 0.2, -- 단계 1당 미션 가속 +20%
	MaxLevel = 7, -- 합계 3,175번이면 최대
	MaxPerSecond = 20, -- 한 사람이 1초에 셀 수 있는 최대 횟수 (그보다 많이 보내면 잘라냄)
	SendInterval = 0.4, -- 클라이언트가 누른 횟수를 모아서 보내는 간격(초)
	ShowInterval = 0.2, -- 서버가 합계를 알리는 간격(초)
	ExpectedPerPerson = 20, -- 조립 화면 예상 거리에 쓰는 한 사람 연타 수 (초당 5번, 봇 포함)
	BotRateMin = 4, -- 성공하는 봇이 1초에 누르는 횟수 (판마다 이 사이에서 무작위)
	BotRateMax = 7,
	-- 디버그 패널에서 바꾸는 시험 방식. 전부 연타 = 모든 미션이 연타 미션 (폰에서 눌러 보기용)
	Default = "normal",
	Modes = {
		{ Id = "normal", Name = "보통" },
		{ Id = "all", Name = "전부 연타" },
		{ Id = "off", Name = "끄기" },
	},
}

-- 부품 피버타임 (Nick 11-28, 수치는 임시): 방향 미션이 판정될 때마다 로켓에 꽂힌 부품 하나하나가 따로 무작위로
-- 피버에 들어가고, 다음 미션 판정까지 이어집니다 (그때 다시 뽑음). 피버 중인 부품은 둘레에 반짝임이 뜹니다.
-- 부품 주인이 그 미션에 성공했으면 SuccessChance, 아니면(실패·자리 비움·나감) FailChance.
-- 피버 동안 로켓 속도 × (1 + SpeedBonus × 피버 부품 수 / 꽂힌 부품 수): 전부 피버면 +50%.
-- 봇 10명 보통 실력이면 평균 28%가 피버(속도 +14%), 시뮬레이션 200판 평균 거리 +15% (20.2 → 23.3 km).
-- 조립 화면의 예상 거리도 이 평균을 넣어 계산합니다 (Fever.expected).
Config.Fever = {
	SuccessChance = 0.3,
	FailChance = 0.1,
	SpeedBonus = 0.5,
	-- 디버그 패널에서 바꾸는 시험 방식. 전부 피버 = 미션마다 모든 부품이 피버 (반짝임·휴대폰 성능 확인용)
	Default = "normal",
	Modes = {
		{ Id = "normal", Name = "보통" },
		{ Id = "all", Name = "전부 피버" },
		{ Id = "off", Name = "끄기" },
	},
}

-- 선장 발사 버튼
Config.Captain = {
	PerfectWindow = 0.12, -- 0초와의 차이가 이 안이면 완벽
	PerfectBonus = 0.10, -- 초반 속도 +10%
	GoodWindow = 0.35,
	GoodBonus = 0.05,
	EarlyLimit = 1.0, -- 0초보다 이만큼 일찍부터 누를 수 있음
	AutoDelay = 0.6, -- 안 누르면 0초에서 이만큼 지나 자동 발사
	CloseupSeconds = 3, -- 카운트다운 시작 때 선장 클로즈업
	GaugeSeconds = 3, -- 발사 게이지가 움직이는 시간
	AlertSeconds = 5, -- 임시: 카운트다운이 이만큼 남으면 선장 화면에 '발사 임박' 알림 (금색 테두리, 경보음)
	BuildWarnSeconds = 5, -- 임시: 조립이 이만큼 남으면 조립 화면에서 선장에게 곧 카운트다운이라고 미리 알림
}

-- 구원 연료 (임시: 기획서에 수치 없음. 시뮬레이션으로 잡음)
-- 쓰는 순간 로켓 속도를 충격파 속도 × Match 까지 끌어올리고, Hold 초 동안 충격파와 같은 비율(+Extra)로 가속.
-- 신규 10명 기준 위기 막바지에 쓰면 거리 약 1.7~2.2배.
-- 티켓 값은 아래 Config.Boosters 에 있습니다. 클로즈업·감사 버튼 값은 부스터 6종이 함께 씁니다.
Config.Rescue = {
	Match = 1.0,
	Hold = 5,
	Extra = 0,
	CloseupSeconds = 2, -- 사용자 좌석 클로즈업
	ThanksWindow = 5, -- 감사 버튼이 떠 있는 시간(초)
	ThanksGrace = 1, -- 서버가 더 받아 주는 여유(초)
	ThanksCoins = 50, -- 임시: 감사를 누른 사람이 받는 코인 (경제 v9 에서 코인을 10배로 늘리며 5 → 50)
}

-- 부스터: 비행 중에 쓰는 현질 아이템 6종. 화면 왼쪽 메뉴에 떠 있고, 누르면 바로 씁니다.
-- 종류마다 한 비행에 로켓 전체에서 1번 (먼저 누른 사람이 씀). 쓸 때마다 티켓이 Cost 장 들고, 티켓은 Robux 로 삽니다 (Config.Shop).
-- 효과는 기획서 표 그대로이고, 수치(Seconds, Value)는 임시입니다 (기획서에 수치 없음).
-- 모든 줄이 같은 칸을 갖게 해서 타입 검사가 편하도록, 안 쓰는 칸은 0 입니다.
Config.Boosters = {
	List = {
		-- 위기 구간에서만. 효과 수치는 위의 Config.Rescue
		{ Id = "RescueFuel", Name = "구원 연료", Cost = 1, Seconds = 0, Value = 0, Desc = "위기 때 충격파 속도까지 가속" },
		-- Seconds 초 동안 속도 × Value
		{ Id = "Turbo", Name = "터보 엔진", Cost = 1, Seconds = 20, Value = 2, Desc = "20초간 속도 2배" },
		-- 쓰는 순간 기본 속도 × (1 + Value). 빠를 때 쓸수록 더 많이 빨라짐
		{ Id = "Slingshot", Name = "중력 새총", Cost = 1, Seconds = 0, Value = 0.5, Desc = "지금 속도에 비례해 +50% 가속" },
		-- 지금 속도로 Seconds 초 갈 거리를 순간이동 (충격파는 그대로)
		{ Id = "Wormhole", Name = "웜홀", Cost = 1, Seconds = 15, Value = 0, Desc = "지금 속도로 15초 갈 거리를 순간이동" },
		-- 쓴 뒤로 나는 거리의 코인 × Value (탄 사람 모두)
		{ Id = "Golden", Name = "황금 항로", Cost = 1, Seconds = 0, Value = 2, Desc = "이후 거리의 코인 2배 (모두)" },
		-- Seconds 초 동안 미션 가속 × Value
		{ Id = "Resonance", Name = "공명 코어", Cost = 1, Seconds = 30, Value = 2, Desc = "30초간 미션 보너스 2배" },
	},
	PendingSeconds = 1.5, -- 누른 뒤 서버가 받아 주지 않으면 이만큼 뒤 다시 누를 수 있게 함
}

-- 위기 구간: 충격파 도달 예상 시간이 EnterEta 이하면 시작
Config.Crisis = {
	EnterEta = 10,
	ExitEta = 12.5,
	CheckInterval = 0.25,
	EtaLimit = 30, -- 이보다 먼 도달 시간은 계산하지 않음
	MinFlightTime = 5, -- 발사 직후에는 위기를 띄우지 않음
}

-- 엔딩 (Nick 11-28): 충격파에 잡히면(탈출이 아니면) 탄 사람 모두 바깥 시점으로 로켓이 터지는 장면을 보고 정산으로 넘어감.
-- 서버는 잡힌 시각(속성 CaughtAt)을 알리고 비행 페이즈를 Seconds 만큼 더 둠 (정산 25초는 그대로, 그 앞에 붙음).
-- 화면 연출은 client/Ending.luau, 카메라는 CameraRig, 충격파 면은 Backdrop
Config.Ending = {
	Seconds = 3.5, -- 잡힌 뒤 정산까지
	BlastAt = 0.45, -- 잡힌 뒤 로켓이 터지는 시각(초). 그 전에는 꼬리에 불이 붙고 엔진음이 끊긴 채 조용함 (폭발음은 터질 때)
	Camera = { 290, 70, 457, 125 }, -- 엔딩 카메라 자리 (x, y, z)와 바라보는 로켓 축의 높이. 바깥 시점과 같은 쪽에서 조금 더 멀리
	PullBack = 0.2, -- 엔딩 동안 카메라가 이 비율만큼 천천히 물러남
	WaveY = 0, -- 엔딩·정산 동안 충격파 면 높이: 로켓 꼬리(엔진 아래 끝 = World.MountHeight) 바로 아래. 엔딩 카메라보다 낮아야 함
}

-- 둥둥 (Nick 11-29): 로켓이 터지면 탄 사람(승무원·관전자)과 봇이 여러 가지 앉은 자세로 우주에 둥둥 떠서 바깥으로 퍼져 나감.
-- 서버(Seating·Bots)는 잡힌 순간 캐릭터를 그 자리에 고정하고 언제·어디서 떠가는지만 알림. 길·자세·카메라는 client/Drift.luau·CameraRig.
-- 거리는 스터드, 시각은 터진 뒤 초
Config.Drift = {
	BurstMin = 24, -- 터질 때 바깥으로 튀어 나가는 처음 빠르기 (스터드/초, 사람마다 Min~Max). 점점 느려짐
	BurstMax = 40,
	BurstTime = 1.1, -- 튀어 나가는 빠르기가 줄어드는 시간 (이만큼 지나면 약 1/3). 튀어 나가는 거리 = 빠르기 × 이 시간
	FloatMin = 1.5, -- 그 뒤 천천히 떠가는 빠르기 (스터드/초)
	FloatMax = 3.2,
	Spread = 35, -- 선실 가운데에서 바깥쪽으로 나가면서 좌우로 흩어지는 각도 (도, ±)
	RiseMin = -0.25, -- 위아래로 흩어짐: 바깥쪽 1 에 대한 위쪽 비율 (음수 = 아래로)
	RiseMax = 0.5,
	BobHeight = 0.8, -- 위아래로 출렁이는 높이
	BobPeriod = 3.4, -- 출렁이는 주기(초, 사람마다 0.8~1.2배)
	-- 돌기: 앉은 자세가 잘 보이게 대부분은 똑바로 앉은 채 제자리에서 천천히 돌고(Spin), 조금 기울어(Tilt) 살랑살랑 흔들림(Rock).
	-- TumbleShare 만큼의 사람만 천천히 앞뒤로 공중제비(Tumble)
	SpinBurst = 1.3, -- 터질 때 제자리에서 도는 빠르기 (라디안/초, 튀어 나가는 빠르기처럼 줄어듦)
	SpinSlow = 0.22, -- 그 뒤 천천히 도는 빠르기 (라디안/초, 사람마다 0.5~1배)
	TiltMax = 30, -- 터지며 기우는 각도 (도, 사람마다 0~이만큼)
	RockDegrees = 8, -- 살랑살랑 흔들리는 각도 (도, ±)
	RockPeriod = 4.5, -- 흔들리는 주기(초, 사람마다 0.8~1.2배)
	TumbleShare = 0.25, -- 공중제비를 도는 사람 비율
	TumbleSpeed = 0.35, -- 공중제비 빠르기 (라디안/초, 사람마다 0.7~1배)
	SwayRange = 70, -- 카메라에서 이 거리 안의 사람만 팔·다리를 살짝 흔듦 (폰 사양)
	CameraFrom = 1.3, -- 터진 뒤 이 시각부터 카메라가 엔딩 카메라 자리에서 내 캐릭터 쪽으로 다가감 (불덩이가 사그라든 뒤)
	CameraTime = 2.0, -- 다가가는 데 걸리는 시간(초). 다 다가갈 무렵 연기가 거의 걷힘
	CameraDistance = 17, -- 다가간 뒤 내 캐릭터에서 카메라까지 거리
	PanelDistance = 27, -- 정산 판(화면 가운데)이 떠서 내가 판 왼쪽 빈 곳에 보일 때의 거리 (좁은 곳에 다 들어오게 조금 물러남)
	CameraElevation = 16, -- 다가간 카메라가 내 캐릭터를 내려다보는 각도 (도)
}

-- 봇 승무원 (데모 전용)
Config.Bots = {
	FillTo = 10, -- 사람이 모자라면 이 인원까지 봇으로 채움
	Skill = "normal",
	-- 챕터별 미션 성공 확률: 대기권, 지구 궤도, 달, 태양계
	Skills = {
		{ Id = "normal", Name = "보통", Rates = { 0.90, 0.85, 0.80, 0.75 } },
		{ Id = "good", Name = "잘함", Rates = { 0.97, 0.94, 0.91, 0.88 } },
		{ Id = "perfect", Name = "전원 성공", Rates = { 1, 1, 1, 1 } },
		{ Id = "fail", Name = "전부 실패", Rates = { 0, 0, 0, 0 } },
	},
	-- 임시: 봇이 감사 하트를 보낼 확률. 혼자 테스트할 때 호응을 보여 주는 연출이며,
	-- 화면의 "감사 N" 에는 들어가고 Output 지표에는 세지 않음. 사람끼리 테스트할 때는 0 으로.
	ThanksChance = 0.7,
}

-- 부품
Config.Parts = {
	Types = {
		{ Id = "engine", Name = "엔진" },
		{ Id = "heat", Name = "방열판" },
		{ Id = "fuel", Name = "연료탱크" },
		{ Id = "sail", Name = "솔라 세일" },
		{ Id = "nav", Name = "항법컴퓨터" },
		{ Id = "core", Name = "코어" },
	},
	RarityNames = { "일반", "희귀", "영웅", "전설" },
	RarityPower = { 10, 100, 1000, 10000 },
	-- 희귀도 색 (일반·희귀·영웅·전설). 머리 뒤 희귀도 구(Config.Halo)와 뽑기 화면이 같이 씀.
	-- 0~255 RGB 숫자 { R, G, B } 로 두고, 쓰는 쪽에서 Color3.fromRGB(c[1], c[2], c[3]) 로 바꿈
	-- (Config 에는 Color3 같은 Roblox 자료형 없이 순수 값만: 검사기가 Config 를 Roblox 없이 불러와 계산을 맞춰 봄)
	-- 구는 Neon 이라 밝게 번져 보이므로 진하고 또렷한 색으로 (옅은 색은 흰빛으로 바래 등급끼리 헷갈림)
	RarityColors = {
		{ 130, 138, 150 }, -- 일반: 회색
		{ 40, 130, 255 }, -- 희귀: 파랑
		{ 140, 60, 255 }, -- 영웅: 보라
		{ 255, 130, 0 }, -- 전설: 주황금
	},
	-- 레벨 배율은 Parts.levelMultiplier (Config.Progress 아래 설명)
	SlotBonus = 0.01, -- 꽂은 부품 1개당 그 종류 합계 +1%
	RankExp = 1, -- 종류별 합계에서 센 순서 k번째 부품은 1 / k^RankExp 만 더함 (인원 효과를 완만하게)
}

-- 희귀도 후광 (Nick 11-28 구 → 12-09 "어깨 위에 보이는 아이템 희귀도를 아이템 이미지로 변경하고 주변 글로우 효과는 아이템 형태대로"):
-- 캐릭터마다 머리 살짝 뒤에 후광처럼 장착 부품 6종의 그림(부품 도감 아이콘과 같은 그림·색)을 띄우고, 둘레를 아이템 모양을
-- 따라 희귀도 색(Config.Parts.RarityColors)으로 빛나게 해서 다른 사람이 그 캐릭터의 부품을 볼 수 있게 합니다.
-- 자리는 부품 종류 순서(Config.Parts.Types)대로 고정: 앞에서 볼 때 왼쪽 어깨 살짝 위(엔진)에서 머리 위를 지나 오른쪽 어깨 살짝 위까지.
-- 크기는 머리 높이 HeadSize 기준이고, 머리가 크거나 작으면 후광·그림도 그 비율로 (0.75~1.6배).
-- 폰 사양: 서버는 캐릭터마다 작은 Neon 구 6개(+ Weld 6개)만 만듦 (멀리서는 희귀도 색 점으로 보임). 부품 그림·빛·맥박·반짝이는
-- 각자 화면(client/HaloFx)이 카메라에 가까운 구에만 한도 안에서 붙이고 그 구는 내 화면에서 숨김. 빛(PointLight)·그림자 없음
Config.Halo = {
	-- 자리 (Nick 11-28: 머리 위가 아니라 후광처럼 머리 살짝 뒤, 어깨 살짝 위부터. 앞에서도 6개가 다 보이게):
	-- 머리 가운데를 둘러싼 원(반지름 Radius)에서 아래쪽(목·어깨)만 비운 모양. 맨 위 그림들은 선장 왕관 위로 비켜 감
	OrbSize = 0.24, -- 구(멀리서 보이는 점) 지름(스터드). 등급마다 Looks[].Core 배율을 곱함
	Radius = 1.6, -- 후광 반지름: 후광 가운데에서 그림 가운데까지
	Lift = 0.15, -- 후광 가운데를 머리 가운데보다 올림
	Behind = 0.8, -- 후광을 머리 가운데보다 뒤로 (머리 뒷면 살짝 뒤. 얼굴 앞으로 나오지 않음)
	-- 첫 종류(엔진)의 자리(도). 앞에서 볼 때 왼쪽 = 0, 위 = 90. 0 보다 작으면 어깨 쪽으로 내려감.
	-- 그림이 구보다 커서 (12-09) 양 끝 그림의 아래 끝이 어깨에 걸리지 않게 구 때(-20~200)보다 조금 올림
	ArcFrom = -14,
	ArcTo = 194, -- 종류 순서대로 후광을 따라 ArcTo 까지 같은 간격 (양 끝 그림이 어깨 살짝 위)
	HeadSize = 1.2, -- 기준 머리 높이(스터드)
	Interval = 0.5, -- 서버가 희귀도·모양을 다시 보는 간격(초). 희귀도가 바뀐 구만 다시 만듦 (뽑기 등 어떤 길로 바뀌어도 따라감)
	GhostTransparency = 0.65, -- 관전자(유령) 구·그림의 투명도 (몸과 같게). 관전자에는 빛·맥박·반짝이 없음
	-- 부품 그림 (Nick 12-09): 부품 도감 아이콘과 같은 그림 3층(금속·칠·빛, Catalog.IconImages)을 늘 카메라를 보는 판(BillboardGui)에
	IconSize = 0.85, -- 그림 칸 한 변(스터드, 머리 1.2 기준). 모양은 칸의 89% 안 (Studio 화면: 0.7 은 보통 카메라 거리에서 작음)
	IconBrightness = 1.15, -- 그림·빛 밝기 (주변 조명과 상관없이. 1 = 그림 색 그대로)
	IconRange = 80, -- 그림을 붙이는 거리 한도(스터드). 더 멀면 작은 구(점)만
	MaxIcons = 72, -- 한 화면에서 그림을 붙이는 구 수 한도 (카메라에서 가까운 것부터. 나머지는 작은 구만, 폰 사양)
	-- 아이템 모양 빛 (Nick 12-09 "주변 글로우 효과는 아이템 형태대로"): 모양을 넓히고 흐린 흰 그림 한 장(docs/parts/make_glow.py)을
	-- 그림 뒤에 희귀도 색으로 칠해 깜. 비어 있으면 예전처럼 둥근 판 여러 장(GlowSteps)
	GlowImage = "rbxassetid://73494999931003", -- 빛 그림 (docs/parts/halo_glow.png, 12-09 AnchorWorks99 로 올림)
	GlowTile = 128, -- 빛 그림 한 칸(픽셀). 가로 = 모양 1~5, 세로 = 종류 차례 (make_glow.py TILE)
	GlowCanvas = 1.6, -- 빛 칸이 덮는 넓이 = 그림 칸 × GlowCanvas (make_glow.py CANVAS)
	-- 등급별 모습 (Nick 11-28: 희귀도가 높을수록 화려하게, 테두리 말고 빛나게). 순서 = 일반·희귀·영웅·전설
	--  Core: 구(점) 크기 배율 · CoreWhite: 구 색을 흰빛 쪽으로 (0~1, 가운데가 달아오른 느낌)
	--  Glow: 빛 크기 = 그림 칸 × GlowCanvas × Glow (없으면 빛 없음) · GlowTransparency: 빛 그림 투명도 (작을수록 진함)
	--  Pulse: 빛이 숨쉬듯 커졌다 돌아오는 주기(초) · Glint: 그림 뒤 반짝 별 지름 = 그림 칸 × Glint (천천히 돎)
	--  Sparkle: 그림 둘레에서 반짝이가 튀어 나옴. 그림·빛·맥박·별·반짝이는 모두 각자 화면에서만
	Looks = {
		{ Core = 1.0, CoreWhite = 0 },
		{ Core = 1.0, CoreWhite = 0.1, Glow = 1.0, GlowTransparency = 0.3 },
		{ Core = 1.1, CoreWhite = 0.2, Glow = 1.12, GlowTransparency = 0.15, Pulse = 1.6 },
		{ Core = 1.2, CoreWhite = 0.35, Glow = 1.25, GlowTransparency = 0, Pulse = 0.9, Glint = 1.7, Sparkle = true },
	},
	-- 빛 그림(GlowImage)이 없을 때: 그림 뒤에 겹쳐 그리는 둥근 판들의 지름(빛 지름 대비)과 판 한 장의 진하기
	-- (판 투명도 = 1 - (1 - GlowTransparency) × GlowDiscAlpha)
	GlowSteps = { 1, 0.8, 0.62, 0.46, 0.32 },
	GlowDiscAlpha = 0.16,
	PulseScale = 0.18, -- 맥박 때 빛이 이만큼(비율) 커졌다 돌아옴
	GlintSpin = 6, -- 전설 반짝 별이 한 바퀴 도는 시간(초)
	MaxSparkles = 24, -- 한 화면에서 반짝이를 뿌리는 전설 그림 수 한도 (카메라에서 가까운 것부터)
	SparkleRange = 60, -- 반짝이를 뿌리는 거리 한도(스터드)
	SparkleRate = 5, -- 전설 그림 하나의 반짝이 수(초당)
}

-- 부품 조립 (빌드 페이즈). 기획서 '부품 그리드': 종류마다 정사각형 그리드, 판마다 승무원 수만큼 칸이 무작위로 열림,
-- 각자 종류마다 1개씩 열린 칸에 직접 꽂음, 시간이 끝나면 못 꽂은 부품은 빈 칸에 자동 장착.
-- 조립 중에는 꽂은 부품만으로 종류별 합계와 예상 거리를 계산해 보여 줍니다 (꽂을수록 예상 거리가 오름).
Config.Build = {
	CellsPerCrew = 1.5, -- 그리드 칸 수 ≈ 승무원 × 1.5 (그 이상인 가장 작은 정사각형)
	MinSize = 3, -- 그리드 한 변의 최소 칸 수 (6명까지 3×3)
	BotPlaceFrom = 1.5, -- 임시: 봇이 부품을 꽂기 시작하는 시각 (조립 시작 후 초)
	BotPlaceTo = 15, -- 임시: 봇은 이 시각까지 부품 6개를 무작위 시각에 하나씩 꽂음
	BotHurryMargin = 1.5, -- 사람이 모두 꽂아 조립이 줄어들면, 봇은 끝나기 이만큼 전까지 남은 부품을 서둘러 꽂음
	RecalcInterval = 0.2, -- 부품이 꽂힐 때 종류별 합계와 예상 거리를 다시 계산하는 최소 간격(초)
	AnnounceRarity = 3, -- 사람이 이 레어도(3 = 영웅) 이상 부품을 처음 꽂으면 전원에게 알림 (기획서 '장착 연출')
}

-- 장비 묶음 (디버그 패널에서 바꿈). 기본 "각자 부품": 사람은 자기 부품 6개(레어도·레벨, PartProgress)를 꽂고 봇은 일반 Lv1.
-- 나머지 묶음은 시험용으로 사람·봇 모두 같은 장비. 옛 Lv k(1~10 표)는 Lv 1+1111(k−1) 과 파워가 거의 같음 (Lv5 → 4,445)
Config.Gear = {
	Default = "own",
	Presets = {
		{ Id = "own", Name = "각자 부품", Rarity = 1, Level = 1, Own = true }, -- Rarity·Level 은 봇 장비
		{ Id = "common1", Name = "일반 Lv1", Rarity = 1, Level = 1 },
		{ Id = "rare5", Name = "희귀 Lv4,445", Rarity = 2, Level = 4445 },
		{ Id = "epic5", Name = "영웅 Lv4,445", Rarity = 3, Level = 4445 },
		{ Id = "legend10", Name = "전설 Lv10,000", Rarity = 4, Level = 10000 },
	},
}

-- 부품 레벨·경험치 (Nick 11-27: 만렙 약 10000, 비행 중 경험치 바가 쭉쭉 차고 레벨업마다 폭죽. 만렙까지 약 2000판, 초반엔 잘
-- 오르다가 갈수록 힘들게). Nick 11-28 "부품 레벨이 너무 빨리 오름" → 경제 v9 (뽑기 스레드): 초반을 느리게, 돌파(★)를 넣음.
-- 사람마다 부품 6종(종류별 1개)이 각자 레어도·레벨·경험치·돌파를 가짐. 시작은 6종 모두 일반 Lv1 ★1, 서버가 켜져 있는 동안만 기억.
-- 다음 레벨까지 경험치 = 내림(ExpRarityFactor[레어도] × (지금 레벨 + ExpLevelOffset)² / ExpDivisor).
-- 비행 중 경험치 = 비행 시간(초) × ExpPerSecond × 그때 로켓이 있는 스테이지의 ExpStageMultiplier (멀리 갈수록 1초에 더 많이).
-- Nick 11-29 "너무 빨리 오름, 초반엔 한 판에 2~3레벨, 고레벨 유저가 있으면 6~10레벨" (수치는 임시): 고수가 같이 타면 로켓이
-- 멀리 가서(비행이 길고 스테이지 배율이 큼) 다 같이 더 오름. Nick 11-30 "전설 만렙은 20-30레벨 올릴 수 있을 정도": 전설 만렙이
-- 같이 타면 로켓이 달까지 가니까 먼 스테이지 배율을 크게 (8스테이지 ×8, 9스테이지 달부터 ×18. 초보만·전설 Lv1 동승 판은 그대로).
-- 일반 Lv1 부품이 한 판에 오르는 레벨 (조립 화면 예상 거리와 같은 계산: 미션 성공률 85%·피버·연타 평균, 전설 = 6종 전설 장비):
--   초보만: 혼자(봇 없음) 1.6 · 10명 2.3 · 50명 2.9 / 영웅 1명 + 초보 9명 5.3 /
--   전설 Lv1 1명 + 초보 9명 7.6 · 초보 49명 9.3 / 전설 만렙 1명 + 초보 9명 22.1 · 초보 49명 25.7
--   (전설 만렙이 여럿이면 더 멀리 가서 조금 더: 10명 판 30.4 · 50명 판 35.9. 11-29 첫 값은 전설 만렙 동승 9.7 · 10.0,
--   전에는 초보 10명 첫 판 Lv1 → Lv37). 같은 판에서 희귀 부품은 그 1/2, 영웅 1/4, 전설 1/8 (전설 1명 + 초보 9명 판의 그 전설 부품은 약 1레벨).
-- 일반 부품 Lv1 레벨업 간격: 1스테이지 54초, 7스테이지(×4) 14초, 8스테이지(×8) 7초, 달부터(×18) 3초. 초보만 10명이면 10판 Lv23, 50판 Lv111.
-- ★1 한도(Lv2,000)까지 일반: 초보만 10명 약 1,200판 · 전설 1명과 같이 약 340판 · 전설 만렙과 같이 약 110판. 만렙은 일반도 수천 판이라 아주 먼 목표.
-- 희귀도가 높을수록 느리게 (Nick 11-28 "부품 희귀도가 높을수록 레벨이 덜 빨리 오르게"): 같은 레벨에서 필요한 경험치가 일반의
-- 희귀 2배·영웅 4배·전설 8배 (전에는 2·3·4배, Nick 11-28 카드에서 1·2·4·8 고름).
-- 경제 v10 곡선(ExpDivisor 2,200, 스테이지 배율 없음)은 첫 판 Lv37, 만렙까지 일반 약 460판·전설 약 3,700판이었음.
-- 돌파(★): 만렙 한도 = LevelsPerStar × ★ (★1 Lv2,000 … ★5 Lv10,000). 같은 레어도 부품을 또 뽑으면 ★+1 (Config.Gacha).
-- 한도에 닿으면 레벨은 멈추고 경험치는 쌓아 두었다가, 돌파하는 순간 쌓인 경험치만큼 레벨이 한꺼번에 오름.
-- 파워 = 레어도 기본값 × 레벨 배율 10^((레벨−1)/(만렙−1)): Lv1 ×1, Lv1,000 ×1.26, Lv5,000 ×3.16, Lv10,000 ×10 (Parts.power).
-- 비행 중 오른 레벨은 다음 판 조립부터 파워에 들어감 (판 도중에는 그대로).
Config.Progress = {
	MaxLevel = 10000,
	ExpRarityFactor = { 1, 2, 4, 8 }, -- 일반·희귀·영웅·전설 (같은 레벨에서 필요한 경험치 배율)
	ExpLevelOffset = 7000,
	ExpDivisor = 90, -- 일반 Lv1 → 2 에 544,600 (경제 v10 은 2,200 → 22,279)
	MaxStars = 5, -- 돌파 단계 (★1~★5)
	LevelsPerStar = 2000, -- ★ 하나당 만렙 한도
	ExpPerSecond = 10000, -- 발사부터 비행이 끝날 때까지 1초마다 탄 사람(봇·관전자 제외)의 부품 하나가 얻는 경험치 (1스테이지). 데모 2는 2배
	-- 스테이지(Config.Route.Stages, 화면 위쪽 제목)마다 1초 경험치 배율. 표보다 먼 스테이지는 마지막 값.
	-- 1 붕괴하는 고향 행성 ×1 · 2 폭풍 구름층 ×1.5 · 3 화산재 하늘 ×2 · 4 오로라 하늘 ×2.5 · 5 궤도 고철 지대 ×3 ·
	-- 6 지구 궤도 2 ×3.5 · 7 지구 궤도 3(2,000 km) ×4 · 8 지구 궤도 4(10,000 km) ×8 · 9 달 1(36,000 km)부터 끝까지 ×18.
	-- 초보만 탄 판은 보통 3~4 스테이지, 전설 Lv1 동승 판은 7~8 스테이지, 전설 만렙 동승 판은 10 스테이지(달 2)에서 끝남
	ExpStageMultiplier = { 1, 1.5, 2, 2.5, 3, 3.5, 4, 8, 18 },
	SendInterval = 0.25, -- 비행 중 경험치를 주고 그 사람 화면에 알리는 간격(초). 레벨업 폭죽도 이 간격으로 묶어서 터짐
	DebugLevels = 1000, -- 디버그 패널의 "내 부품 레벨 +" 버튼 한 번에 오르는 레벨 (열 번이면 만렙, 폭죽도 터짐). 한도에 닿으면 ★도 같이 올림
}

-- 보상 (임시)
Config.Rewards = {
	CoinsPerKm = 100, -- 코인 = 거리(km) × 이 값 (버림). 경제 v9 (Nick 11-28 "코인 얻는 양도 늘리고 소모량도 늘릴 것"): 10 → 100
	StartCoins = 10000, -- 서버에 들어올 때 받는 코인 (처음 값으로 뽑기 두 번)
	AfkCoinFactor = 0.5,
	AwardTickets = 0, -- 시상 1개당 티켓. Nick 12-04: 티켓을 Robux 로 팔면서 시상 티켓은 없앰 (전에는 1장이라 혼자 해도 판마다 2~3장이 생겼음)
	ExpectedRate = 0.85, -- 빌드 페이즈 예상 거리에 쓰는 미션 성공률
	-- 미션 보너스 (Nick 11-29 "미션 성공하면 코인을 보너스로 더 넣어주고", 수치는 임시): 방향·연타 미션에 성공할 때마다 그 사람만
	-- 이번 판 예상 코인(조립 때 예상 거리 × CoinsPerKm)의 MissionBonusShare 만큼 더 받음 (앞 두 자리만 남기고 반올림, 적어도
	-- MissionBonusMin). 판마다 한 번 정해서 그 판 미션은 모두 같은 값. 비행 중에는 미션 판에서 코인이 터져 나와 내 캐릭터로 모이고
	-- (CoinFx), 정산 때 거리 코인과 함께 보유 코인에 들어감 (자리 비움이면 합계를 절반). 봇·관전자는 없음.
	-- 한 판에 미션 9~16번 × 성공률 약 87% 라서 코인 약 +17%(첫 판) ~ +26%(10시간 뒤). 경제 v10 시뮬레이션(50명, 보통 실력):
	-- 6종 영웅 4.9 → 4.2시간, 첫 전설 43.5 → 36.8시간. 1%면 늘어나는 코인이 그 절반쯤
	MissionBonusShare = 0.02,
	MissionBonusMin = 10,
	-- 부스터 보너스 (Nick 11-30 "부스터 사용하면 1개당 거의 4-5배 정도의 보상이 있어야함", 수치는 임시): 누가 부스터를 하나 쓸 때마다
	-- 탄 사람 모두가 이번 판 예상 코인(조립 때 예상 거리 × CoinsPerKm × 행성 코인 배율)의 BoosterBonusShare 배를 더 받음 (앞 두 자리만
	-- 남기고 반올림, 적어도 BoosterBonusMin. 판마다 한 번 정해서 그 판 부스터는 모두 같은 값). 부스터 효과(속도·순간이동·황금 항로 2배 등)는
	-- 그대로 두고 그 위에 더함: 부스터 하나만의 코인은 안 쓴 판의 1.0~2.4배(터보·웜홀·공명 1.0~1.5, 새총 1.3~1.6, 황금 항로 1.6~2,
	-- 구원 연료 1.5~2.4)라서, 예상 코인 3배를 더하면 부스터 1개 쓴 판이 안 쓴 판의 약 4~5배. 쓴 개수만큼 더해서 2개면 약 8배, 6종 다 쓰면 약 20배.
	-- 비행 중에는 쓰고 나서 그 부스터 색 코인으로 크게 터져 나와 이번 비행 코인('+N')에 들어가고(CoinFx), 정산 보상 줄에 '부스터 +N'.
	-- 봇·관전자는 받지 않고, 자리 비움이면 합계를 절반. 거리·최고 기록·경험치는 그대로라 뽑기 1회 값(최고 기록 × PricePerKm)도 그대로
	BoosterBonusShare = 3,
	BoosterBonusMin = 100,
}

-- 부품 뽑기 (Nick 11-28 "부품 뽑기도 추가", "발사 전에 뽑을 수 있게"): 화면 오른쪽 위 버튼 줄(시점·디버그 아래)의 '부품 뽑기' 버튼.
-- 부품 종류(엔진 등 6종)를 고르고 1회 또는 10회. 탑승 대기·조립·정산 때만 되고 카운트다운·비행 중에는 막힘.
-- 뽑은 부품은 바로 내 부품이 되지만 판의 파워는 다음 조립부터 바뀜 (조립이 시작할 때의 부품으로 그 판을 날기 때문).
-- 결과마다 지금 그 종류 부품과 비교해서:
--   더 높은 레어도 → 새 부품으로 바꿔 낌 (Lv1·★1부터. 레어도 기본값이 10배라 파워는 그래도 오름)
--   같은 레어도 → 돌파 ★+1 (만렙 한도 +2,000, Config.Progress). 이미 ★5 면 경험치 DupeExp
--   더 낮은 레어도 → 경험치 DupeExp[뽑은 레어도]
-- 부품 이름·모양 180종(Catalog.luau, Nick 11-28 "300종은 너무 많은것 같다 180종 정도로")은 뽑을 때마다 도감에 모이고, 같은 레어도끼리는 도감에서
-- 모양을 바꿔 낄 수 있음 (능력치는 같음).
-- 값은 경제 v10 시뮬레이션 (4분에 한 판, 보통 실력, 아이템·보너스 코인 없음, 6종 중 약한 것부터 뽑음, 50명 서버):
-- 한 판에 약 2번 (1시간 30번), 6종 희귀 0.7시간, 첫 영웅 0.5시간, 6종 영웅 5시간, 첫 전설 약 44시간, 6종 전설 400시간 넘게.
-- (경제 v9 의 캡슐 3종은 첫 전설 10시간·6종 전설 29시간이었음 → Nick "전설 너무 빨리 나옴")
Config.Gacha = {
	-- 뽑기는 하나 (Nick 11-28 "일반 고급 최고급 넣지 말고 뽑기 일괄, 전설 너무 빨리 나옴")
	Odds = { 0.78, 0.18, 0.0395, 0.0005 }, -- 일반·희귀·영웅·전설 (전설 2,000번에 1번, Nick 11-28 카드에서 고름)
	-- 1회 값 = 내 최고 기록(km) × PricePerKm, BasePrice 보다 작으면 BasePrice. 앞 세 자리만 남기고 반올림.
	-- 코인은 km 만큼 받으므로 기록이 늘어도 늘 한 판에 2번쯤 뽑음 (값을 고정하면 후반엔 한 판에 수천 번)
	BasePrice = 5000,
	PricePerKm = 50,
	TenPrice = 10, -- 10회 뽑기 값 = 1회 값 × 이것
	TenCount = 11, -- 10회 뽑기로 받는 개수 (1개 덤)
	DupeExp = { 300000, 600000, 1200000, 2400000 }, -- 낮은 레어도·★5 중복을 경험치로 바꿀 때 (뽑은 레어도별). 일반은 1스테이지 비행 30초어치 (일반 Lv1 부품 0.55레벨)
	RequestGap = 0.3, -- 같은 사람의 뽑기 신호 사이 최소 간격(초). 더 빨리 오면 무시
	AnnounceRarity = 4, -- 이 레어도(4 = 전설) 이상을 뽑으면 서버 모두에게 알림 + 다른 사람에게 축하 버튼
	CheerSeconds = 6, -- 축하 버튼이 떠 있는 시간(초)
	CheerGrace = 1, -- 서버가 축하를 더 받아 주는 여유(초)
	CheerCoins = 50, -- 축하를 누른 사람이 받는 코인 (감사 버튼과 같은 값)
	ResultsDelay = 2.5, -- 정산 때는 비행 코인이 '보유 코인' 칸에 다 날아온 뒤에 뽑기 버튼을 보임 (초)
}

-- 비행 중 코인 연출 (CoinFx.luau). 거리만큼 쌓이는 이번 비행 코인이 화면 오른쪽 위 '보유 코인' 칸으로 날아 들어가고,
-- 부스터로 더 번 코인은 부스터 색으로 모았다가 화면 가운데에서 한꺼번에 터져 나와 들어갑니다.
-- 한 번에 들어오는 코인이 많을수록 코인 수·크기·퍼지는 폭·글자·반짝임·소리가 커집니다. 크기는 이번 판 예상 코인
-- (조립 때 계산한 예상 거리 × CoinsPerKm)에 대한 비율로 정해서, 장비가 좋아져도 같은 양이면 같은 느낌입니다.
Config.CoinFx = {
	DistanceInterval = 0.3, -- 거리 코인은 이만큼(초)마다 모아서 날림
	BoostGather = 1.2, -- 부스터 코인은 첫 코인부터 이만큼(초) 모았다가 한꺼번에 날림 (웜홀처럼 한 번에 생긴 코인은 한 무더기로)
	SmallRatio = 0.004, -- 한 번에 들어오는 코인이 예상 코인의 이 비율 이하면 가장 작은 효과 (코인 1개)
	HugeRatio = 0.25, -- 이 비율 이상이면 가장 화려한 효과
	MinExpected = 50, -- 예상 코인이 이보다 작거나 아직 모르면 이 값으로 봄
	MaxSprites = 80, -- 화면에 한꺼번에 날아다니는 코인 수 한도
	MaxPerBurst = 30, -- 한 무더기에 날리는 코인 수 한도 (가장 화려할 때)
	DistanceMaxSprites = 4, -- 거리 코인 한 번에 날리는 코인 수 한도 (작은 효과로 유지)
	-- 코인은 늘 때마다 내 캐릭터 머리에서 튀어올라 보유 코인 칸으로 날아가고, 칸 바로 아래 이번 비행 '+N' 글자가 오름
	-- (Nick 11-29 머리에서 튀어오름, 12-04 '이번 비행'은 상자 없이 + 숫자만).
	-- 기본 카메라가 나를 비추면 머리 위에 '+N'
	HeadLabelSeconds = 2.2, -- 거리 코인의 머리 위 '+N'은 이만큼(초)씩 모아 보여 주고 떠오르며 사라짐
	-- 미션 보너스 (Nick 11-29): 미션에 성공하면 보너스 코인(Rewards.MissionBonusShare)이 초록 빛무리로 내 머리에서 튀어오름
	MissionDelay = 0.25, -- 미션 결과를 받고 이만큼(초) 뒤에 날림 (결과 글자 '나: 성공'이 먼저 보이게)
	-- 코인 소리: ROFLY_Coin (ElevenLabs 로 만든 0.31초 밝은 코인 차임, Nick 계정으로 Roblox 에 올림).
	-- ElevenLabs 약관 때문에 소리 파일은 저장소에 두지 않고 에셋 ID 만 씀
	SoundId = "rbxassetid://125291667623272",
	SoundVolume = 0.55, -- 가장 작은 효과일 때. 클수록 0.3 더 커짐 (Nick 11-28: 레벨업 소리보다 커야 함)
	SoundSpeedMin = 1.0, -- 작은 코인의 재생 속도 (1.0~1.1). 빠르게 틀수록 날카롭고 짧아짐
	SoundSpeedMax = 1.3, -- 큰 무더기의 뒤쪽 코인도 이만큼까지만 높게
	SoundAccentSpeed = 0.85, -- 큰 무더기가 처음 닿을 때 한 번 더 내는 낮고 굵은 소리
	SoundGap = 0.045, -- 코인 소리 사이의 최소 간격(초). 많이 들어올 때 소리가 뭉개지지 않게
}

-- 루트: 챕터와 스테이지 끝 지점(km). 이름은 데모 스테이지 5개만 확정.
Config.Route = {
	EscapeName = "폭발권 밖", -- 루트 끝(80만 km)에 닿아 탈출했을 때의 도착 지점 이름 (16번째)
	Chapters = {
		{ Name = "대기권", EndKm = 100 },
		{ Name = "지구 궤도", EndKm = 36000 },
		{ Name = "달", EndKm = 400000 },
		{ Name = "태양계", EndKm = 800000 },
	},
	Stages = {
		{ Name = "붕괴하는 고향 행성", EndKm = 3, Chapter = 1 },
		{ Name = "폭풍 구름층", EndKm = 10, Chapter = 1 },
		{ Name = "화산재 하늘", EndKm = 30, Chapter = 1 },
		{ Name = "오로라 하늘", EndKm = 100, Chapter = 1 },
		{ Name = "궤도 고철 지대", EndKm = 400, Chapter = 2 },
		{ Name = "지구 궤도 2", EndKm = 2000, Chapter = 2 },
		{ Name = "지구 궤도 3", EndKm = 10000, Chapter = 2 },
		{ Name = "지구 궤도 4", EndKm = 36000, Chapter = 2 },
		{ Name = "달 1", EndKm = 80000, Chapter = 3 },
		{ Name = "달 2", EndKm = 180000, Chapter = 3 },
		{ Name = "달 3", EndKm = 400000, Chapter = 3 },
		{ Name = "태양계 1", EndKm = 500000, Chapter = 4 },
		{ Name = "태양계 2", EndKm = 600000, Chapter = 4 },
		{ Name = "태양계 3", EndKm = 700000, Chapter = 4 },
		{ Name = "태양계 4", EndKm = 800000, Chapter = 4 },
	},
}

-- 대기권(첫 챕터, 100 km까지) 연출. 대기권 안에서는 마찰로 코와 외창이 달아오르고 화면이 흔들립니다.
-- 별빛 줄기는 대기권을 벗어난 뒤에만 나옵니다.
Config.Atmosphere = {
	HeatStartSpeed = 80, -- 이 속도(m/s)부터 달아오르기 시작
	HeatFullSpeed = 450, -- 이 속도(m/s)에서 가장 뜨거움 (보통 한 판의 최고 속도쯤)
	ThinAirKm = 70, -- 여기부터 대기권 끝까지 공기가 옅어져 열과 흔들림이 줄어듦
	ShakeDeg = 0.7, -- 가장 뜨거울 때 화면 흔들림 각도(도)
	ShakeStuds = 0.35, -- 가장 뜨거울 때 화면 흔들림 거리(스터드)
}

-- 우주 풍경 (Nick 12-05): 대기권을 벗어난 뒤 창밖에 보이는 것. 구역·천체 표는 shared/SpaceZones.luau, 그리는 것은 client/Cosmos.luau.
-- 안정권 = 폭발권 밖(이번 판 탈출 지점, 행성 규칙 EscapeKm)에 다가가는 구간: 위에서 빛의 막이 내려오고 빛깔이 새벽빛으로 바뀜
Config.Space = {
	FadeKm = 150, -- 대기권 끝(100 km)에서 이만큼 더 가는 동안 우주 배경(성운·은하·별)이 서서히 나타남
	SafeEnterRatio = 0.4, -- 안정권 진입 연출이 시작되는 곳: 탈출 지점까지 거리의 이 비율 (0.4 = 80만 km 판이면 32만 km부터)
	VeilFarY = 480, -- 빛의 막(안정권 경계)이 내려오기 시작하는 높이(스터드). 화질이 낮은 기기는 카메라에서 500 스터드보다 먼 파트를 그리지 않으므로 그 안쪽
	VeilNearY = 185, -- 탈출 지점에 닿는 순간의 막 높이: 선실 천장(160) 바로 위
	SeaY = 40, -- 탈출한 뒤 막이 발아래 빛의 바다로 깔리는 높이. 바깥 시점 카메라(60)보다 낮아야 함
	Drifters = 16, -- 떠내려가는 물체 수의 상한 (물체 하나에 파트 2개)
	DriftSpeed = 0.15, -- 떠내려가는 빠르기: 별빛 줄기 빠르기의 이 비율 (멀리 있는 것처럼 천천히. 0.15 = 창 높이를 2초쯤에 지남)
}

-- 회색 상자 월드 치수(스터드). 로켓은 원점에 서 있고 배경이 움직입니다.
-- 선실은 승무원이 걸어다니는 둥근 방이고 4면으로 나뉩니다 (Cabin.luau):
-- +Z·-Z 는 외창, +X 는 진행도 전광판(Board), -X 는 부품 장착판(PartsBoard)과 그 아래 내 부품 판(MyPartsBoard).
-- 전광판들은 둥근 벽 앞에 세운 평평한 벽에 붙음.
Config.World = {
	GroundSize = 2048,
	MountRadius = 46,
	MountHeight = 4,
	RocketBaseY = 12, -- 선체 바닥
	RocketTopY = 212, -- 선체 꼭대기(코 제외)
	HullRadius = 38,
	CabinRadius = 36, -- 선실 바닥 반지름 (100명이 서도 한 사람에 약 40 제곱스터드)
	CabinFloorY = 120,
	CabinCeilY = 160,
	WallSegments = 48,
	WindowHalfAngle = 40, -- 외창 하나(+Z, -Z 두 곳)가 차지하는 각도의 절반(도)
	WindowBottomY = 121, -- 외창 아래 끝 (바닥 위 1 스터드). 낮게 두어 선실 어디에서 보든 창 너머 행성이 보임 (Planet.placement)
	WindowTopY = 154,
	PanelWallX = 28, -- 전광판을 붙이는 평평한 벽: 선실 가운데에서 ±X 로 이 거리 (벽 너비 약 45)
	BoardWidth = 40, -- 진행도 전광판 (+X 벽)
	BoardHeight = 20,
	BoardY = 140, -- 전광판 가운데 높이 (바닥에서 20)
	PartsBoardWidth = 40, -- 부품 장착판 (-X 벽 위쪽)
	PartsBoardHeight = 20,
	PartsBoardY = 147,
	MyPartsBoardWidth = 40, -- 내 부품 판 (-X 벽, 부품 장착판 바로 아래). 화면은 사람마다 자기 부품을 그림
	MyPartsBoardHeight = 9,
	MyPartsBoardY = 130.5,
	SpotRadius = 26, -- 탑승 자리(승무원이 처음 서는 곳)를 퍼뜨리는 반지름
	SpotHeight = 3.5, -- 탑승 자리 바닥에서 캐릭터 중심까지 (조금 떠서 내려앉음)
	CabinMaxZoom = 30, -- 선실 안에서 카메라가 내 캐릭터에서 멀어질 수 있는 최대 거리
	SpawnDistance = 95, -- 로켓 중심에서 리스폰 지점까지
	OutsideCamera = { 241, 60, 380, 36 }, -- 바깥 시점 카메라 자리 (x, y, z)와 바라보는 로켓 축의 높이. 로켓과 그 아래 추진운이 함께 보이게 조금 멀리서
	StudsPerMeter = 3.57,
}

-- 발사탑 엘리베이터 (Lift.luau). 판을 기다리는 동안(참여 확인) 광장과 탑승 팔 사이를 오르내림.
-- 칸 모양과 오르는 높이(칸의 속성 Rise, 약 119 스터드)는 LaunchPad.luau 가 정함
Config.Lift = {
	RideSeconds = 3, -- 한 번 오르거나 내려가는 시간 (출발·도착은 부드럽게)
	ButtonDistance = 10, -- 버튼을 누를 수 있는 거리(스터드)
	RiderHeight = 10, -- 칸 바닥 위로 이 높이 안에 캐릭터 중심이 있으면 태움 (뛰는 중이어도)
}

-- 소리. 나중에 바꾸려면 Id 만 고치면 됨
-- ROFLY_ 로 표시한 소리(와 아래 엔진음, 코인 소리)는 ElevenLabs 로 만들어(tools/sfx) Nick 의 계정으로 Roblox 에 올린 소리입니다.
-- 게임을 가진 계정으로 올린 소리만 납니다. 다른 계정이 올린 비공개 소리는 "not authorized" 로 안 나므로
-- 게임 주인 계정이 바뀌면 소리를 그 계정으로 다시 올리고 Id 를 바꿉니다 (2026-11-28 에 그렇게 다시 올림).
-- 이 게임에서만 쓰고, 소리 파일은 저장소에 올리지 않습니다 (ElevenLabs 약관). 크기를 같은 기준으로 맞춰 두었으므로
-- 소리끼리의 크기 균형은 Volume 만으로 정합니다 (자주 나는 소리는 작게, 발사·충격파처럼 가끔 오는 큰 순간은 크게).
-- 나머지는 Roblox 가 예전 기본 소리 파일을 공개 에셋으로 올려 둔 것(크리에이터 스토어, 만든 이 @Roblox,
-- 설명이 \sounds\<파일 이름>)입니다. 기본 내장 소리 파일(rbxasset://sounds/...)은 지금 설치본에 11개만 남아 있어
-- (2026-11 맥 Studio 설치 폴더 content/sounds 에서 확인: action_falling.ogg, impact_explosion_03.mp3 등)
-- 예전 경로(Rocket shot.wav, victory.wav 등)로는 소리가 나지 않습니다.
Config.Sounds = {
	Countdown = { Id = "rbxassetid://113912958580265", Volume = 0.6 }, -- ROFLY_Countdown: 짧고 맑은 전자음 삑
	Launch = { Id = "rbxassetid://88737136990816", Volume = 0.9 }, -- ROFLY_Launch: 점화 폭발음이 굉음으로 올라감
	MissionSuccess = { Id = "rbxassetid://123490030245354", Volume = 0.5 }, -- ROFLY_MissionSuccess: 짧고 밝은 성공 차임
	Combo = { Id = "rbxassetid://86110461835347", Volume = 0.6 }, -- ROFLY_Combo: 올라가는 콤보 차임
	CrisisAlarm = { Id = "rbxassetid://12221990", Volume = 0.8 }, -- electronicpingshort.wav
	ItemUse = { Id = "rbxassetid://98161551530447", Volume = 0.8 }, -- ROFLY_ItemUse: 에너지가 차오르는 부스터 소리
	Press = { Id = "rbxassetid://12221976", Volume = 0.5 }, -- clickfast.wav
	Wrong = { Id = "rbxassetid://12222242", Volume = 0.25 }, -- uuhhh.wav
	Caught = { Id = "rbxassetid://98178750186121", Volume = 0.9 }, -- ROFLY_Caught: 충격파가 덮치는 큰 폭발음
	Thunder = { Id = "rbxassetid://12222030", Volume = 0.25 }, -- HalloweenThunder.wav
	Thanks = { Id = "rbxassetid://12222170", Volume = 0.5 }, -- switch.wav
	PartPlace = { Id = "rbxassetid://12221976", Volume = 0.8 }, -- clickfast.wav. 내 부품을 꽂음
	LaunchAlert = { Id = "rbxassetid://12221990", Volume = 1 }, -- electronicpingshort.wav. 선장 발사 임박 (세 번 연달아 울림)
	-- ROFLY_LevelUp: 짧게 올라가다 맑게 끝나는 0.7초 차임. 내 부품 레벨업 (MyParts 가 0.45초 간격으로 틂. 자주 나므로 코인 소리보다 작게, Nick 11-28)
	LevelUp = { Id = "rbxassetid://120908015105749", Volume = 0.2 },
}

-- 엔진음: 비행 내내 반복해서 깔리는 소리 세 겹. 계산은 EngineMix.luau, 소리 내기는 클라이언트 Sfx.luau.
-- 굉음은 비행 구간(최대 출력·구원 연료 > 순항 > 솔라 세일 > 관성)의 추력만큼 커지고, 웅웅 소리는 추력이 없어도
-- 조금은 늘 남아서 비행 중에는 엔진 소리가 끊기지 않습니다. 바람 소리는 대기권 안에서 빠를수록 커집니다.
-- 엔진 소리는 ElevenLabs 로 만든 7.6초 반복 소리(ROFLY_Engine, 선실 안에서 듣는 로켓 엔진)입니다. 노트북·폰 스피커에서도
-- 들리도록 저음의 배음을 중음에 더해 두었습니다(tools/sfx/process.py 의 smallSpeaker).
-- 크기(Volume)는 게임 안에서 들어 보지 않고 잡은 값입니다. 크거나 작으면 이 표의 Volume 만 고치면 됩니다.
Config.EngineSound = {
	-- 엔진 소리 하나를 굉음·웅웅 두 겹이 같이 씀 (용량을 줄이려고). 웅웅 소리는 Pitch 배로 낮게,
	-- 소리 길이의 Offset 비율만큼 어긋난 자리부터 틀어서 굉음과 다른 겹으로 들림
	Roar = { Id = "rbxassetid://72652689019739", Volume = 0.6 },
	Hum = { Id = "rbxassetid://72652689019739", Volume = 0.4, Pitch = 0.75, Offset = 0.5 },
	-- 기본 내장 낙하 바람 소리 (설치본에 있음)
	Wind = { Id = "rbxasset://sounds/action_falling.ogg", Volume = 0.35 },
	-- 엔진 소리 에셋을 못 불러오면 대신 쓰는 기본 내장 소리. FallbackPitch 배로 낮춰 굉음처럼 들리게 함
	Fallback = "rbxasset://sounds/action_falling.ogg",
	FallbackPitch = 0.45,
	-- 비행 구간(FlightSim.phaseAt)별 추력 (0~1). 굉음 크기 비율이 됨
	Thrust = { rescue = 1, hot = 1, cruise = 0.6, sail = 0.25, coast = 0.1 },
	HumFloor = 0.4, -- 추력이 0이어도 남는 웅웅 소리 비율 (추력 1이면 1)
	TurboThrust = 0.35, -- 터보 엔진이 켜져 있는 동안 추력에 더함 (굉음이 더 커짐)
	TurboPitch = 0.1, -- 터보 엔진이 켜져 있는 동안 높이 +
	RoarPitchLow = 0.8, -- 추력 0일 때 굉음 높이 (추력 1이면 1)
	HumPitchLow = 0.75, -- 추력 0일 때 웅웅 소리 높이
	SpeedPitch = 0.12, -- 빠를수록 높이 + (10 m/s 에서 1만 m/s 까지 로그로 0~이 값)
	SpoolPitch = 0.6, -- 발사 순간의 높이. SpoolSeconds 동안 1까지 오름 (엔진이 힘을 받는 소리)
	SpoolSeconds = 1.5,
	LaunchSurge = 0.4, -- 발사 직후 크기 +40%, SurgeSeconds 동안 줄어듦
	SurgeSeconds = 4,
	PreIgniteSeconds = 3, -- 카운트다운 마지막 이 초 동안 웅웅 소리가 낮게 차오름 (0 이면 끔)
	PreIgniteLevel = 0.5,
	KickVolume = 0.3, -- 미션 성공·부스터를 쓴 순간 굉음 크기 +
	KickPitch = 0.08, -- 그때 높이 +
	KickSeconds = 1.5, -- 그 효과가 사라지는 시간(초)
	WindStartSpeed = 20, -- 바람 소리가 나기 시작하는 속도 (m/s)
	WindFullSpeed = 300, -- 바람 소리가 가장 큰 속도 (m/s)
	WindPitchLow = 0.8,
	WindPitchHigh = 1.3,
	Attack = 6, -- 커질 때 따라가는 빠르기 (초당)
	Release = 2.5, -- 작아질 때 따라가는 빠르기
	CaughtRelease = 10, -- 충격파에 잡혔을 때 엔진이 끊기는 빠르기
	PitchRate = 3, -- 높이가 따라가는 빠르기
	MaxLevel = 1.6, -- 크기 비율 상한
}

-- 상점 (Nick 12-04 "79로벅스 기준, 6종팩 5000원"): 부스터 티켓을 Robux 로 팝니다 (Roblox 개발자 상품, server/Shop·client/ShopUi).
-- 티켓 1장 = 부스터 1번 (종류 아무거나, Config.Boosters 의 Cost). 6장 묶음이면 한 비행에 6종을 모두 쓸 수 있습니다.
-- ProductId 는 Roblox 에 만든 상품 번호 (Creator Hub › Monetization › Developer Products). 실제로 받는 값은 Roblox 에 적은 값이고,
-- Robux 는 화면이 그 값을 아직 못 읽었을 때 보여 주는 값이라 Roblox 쪽 값을 바꾸면 여기도 같이 바꿉니다. ProductId 가 0 이면 안 팖.
-- 티켓은 계정마다 저장합니다 (DataStore StoreName, 키 "u" .. UserId): 산 티켓은 나갔다 와도·다른 서버에서도 그대로.
-- 코인·부품·최고 기록은 아직 저장하지 않습니다 (나가면 처음으로)
Config.Shop = {
	Products = {
		{ Id = "Ticket1", ProductId = 3739508467, Robux = 79, Tickets = 1, Name = "티켓 1장", Desc = "부스터 1번" },
		{ Id = "Ticket6", ProductId = 3739508540, Robux = 299, Tickets = 6, Name = "티켓 6장", Desc = "6종 모두 한 번씩" },
	},
	QuickBuy = "Ticket1", -- 티켓 없이 부스터 버튼을 누르면 바로 사는 상품
	FirstGift = 3, -- 처음 온 계정에 한 번만 주는 티켓 (저장됨. 전에는 서버에 들어올 때마다 3장)
	StoreName = "RoflyWallet",
	SaveInStudio = false, -- Studio 테스트는 저장소를 건드리지 않고 그 접속 동안만 기억 (실서버 티켓이 섞이지 않게). 저장까지 시험할 때만 true
	LoadTries = 3, -- 들어올 때 저장소 읽기를 이만큼 다시 해 봄 (그래도 안 되면 RetrySeconds 마다 계속)
	RetrySeconds = 15, -- 저장소 읽기·쓰기가 실패했을 때 다시 해 보는 간격(초)
	ReceiptsKept = 60, -- 계정마다 기억하는 지난 구매 번호 수 (같은 구매를 두 번 주지 않게. 오래된 것부터 지움)
	OpsKept = 20, -- 계정마다 기억하는 지난 티켓 변화 번호 수 (답을 못 받아 다시 보낸 저장을 두 번 적용하지 않게. 오래된 것부터 지움)
	CloseSeconds = 20, -- 서버가 꺼질 때 못 쓴 티켓 변화를 저장하려고 기다리는 최대 시간(초)
	RejoinSeconds = 30, -- 같은 계정이 나가자마자 다시 들어오면, 나갈 때의 저장이 끝나기를 이만큼까지 기다렸다가 읽음(초)
	WantSeconds = 90, -- 부스터 버튼으로 구매 창을 띄운 뒤 이 시간 안에 티켓이 들어오면 그 부스터를 바로 씀
}

-- 디버그 패널을 쓸 수 있는 사람. Nick 12-04 "디버그 메뉴도 없애줘야함": 공개 서버에서는 게임 주인에게도 안 보이게 (Studio 테스트에서만)
Config.Debug = {
	AllowInStudio = true,
	AllowCreator = false,
	CoinGrant = 100000000, -- 디버그 패널의 "코인 +" 버튼 한 번에 주는 코인 (뽑기를 많이 눌러 보기)
}

return Config
