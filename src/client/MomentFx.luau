-- 순간 연출 (Nick 12-10 "전체적인 화려한 효과나 이펙트 … 효과나 이펙트는 창의적으로 구성할것"):
-- 게임의 큰 순간마다 화면에 터지는 2D 이펙트. 예전에는 화면이 한 번 번쩍이고 글자 한 줄이 뜨는 정도였습니다.
--   카운트다운: 숫자마다 잔상·고리, 마지막 3초는 노랑 → 주황 → 빨강으로 위·아래 끝과 가장자리가 두근거림
--   발사: 가운데에서 터지는 속도선·위에서 쏟아지는 줄(솟구치는 느낌)·충격 고리·아래 끝 엔진 불빛과 불티, 도장 글자
--   미션 결과: '미션 성공!' 도장 뒤 햇살, 콤보가 쌓일수록 색이 바뀌고 빛줄기·불티·색종이가 늘어남. 실패는 짧은 붉은 가장자리
--   부스터: 알림 글자 뒤 그 색 띠 + 쓴 사람 얼굴 뒤 햇살 (영웅심리: 누가 썼는지 크게) + 쾅 찍히는 부스터 그림, 그리고 종류마다 다른 연출
--     구원 연료 = 아래에서 차오르는 연료·방울 / 터보 = 쏟아지는 속도선·치솟는 꺾쇠 / 중력 새총 = 행성을 돌아 튕겨 나가는 빛
--     행성 레이더 = 탐지 부채·탐지 점 / 웜홀 = 빨려 들어가는 별빛 → 고리 터널 → 하얗게 빠져나옴
--     황금 항로 = 위에서 내리는 빛기둥·동전 분수와 동전 비 / 공명 코어 = 박자 고리·양옆 음파·위아래 파형 막대
--   고마워요: 하트가 닿는 자리에서 작게 터짐 · 위기 시작(달리는 경고 조각)/탈출 · 신기록 · 폭발권 탈출 · 탑승
-- 모두 Fx 도구(돌려 쓰는 물체·한도)로 그려 폰에서도 가볍고, 글자는 Lang 을 거칩니다. 연출만 하고 게임 상태는 건드리지 않습니다.
-- 다른 화면이 맡은 연출은 그대로: 코인(CoinFx), 정산·시상(ResultsUi), 뽑기(GachaSlot), 충격파에 잡히는 엔딩(Ending).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Fmt = require(Shared:WaitForChild("Fmt"))
local Lang = require(Shared:WaitForChild("Lang"))

local BoosterMenu = require(script.Parent:WaitForChild("BoosterMenu"))
local Fx = require(script.Parent:WaitForChild("Fx"))
local State = require(script.Parent:WaitForChild("State"))
local Ui = require(script.Parent:WaitForChild("Ui"))
local UiIcons = require(script.Parent:WaitForChild("UiIcons"))

local MomentFx = {}

-- 미리보기·검사용: true 면 게임 신호로는 아무것도 안 띄우고 MomentFx.play 로 부른 것만 띄움
MomentFx.muted = false

local C = Ui.Colors
local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)
local Ease = Fx.Ease

local back: any -- 화면 글자 뒤 층
local front: any -- 화면 글자 앞 층

local CENTER = Vector2.new(0.5, 0.5)
local COUNT_AT = Vector2.new(0.5, 0.42) -- 카운트다운 큰 숫자 자리 (Hud)
local TOP_AT = Vector2.new(0.5, 0.22) -- 위쪽 안내(화면 높이 10%까지)와 한 줄 안내(33%쯤) 사이 빈 자리
local MISSION_AT = Vector2.new(0.5, 0.6) -- 미션 결과 도장: 미션 판·감사 버튼 위. 콤보 글자(그 위 58)까지 부스터 알림(336 까지) 아래

-- 콤보가 쌓일수록 바뀌는 색
local COMBO_COLORS = { C.Green, C.Cyan, C.Yellow, C.Orange, C.Pink, C.Purple }
local TICK_COLORS = { [1] = C.Red, [2] = C.Orange, [3] = C.Yellow }
local GOLD_DEEP = Color3.fromRGB(255, 186, 56)
local GOLD_PALE = Color3.fromRGB(255, 240, 180)

local function rand(a: number, b: number): number
	return a + (b - a) * math.random()
end

-- 글자 외곽선 색: 그 색을 어둡게
local function dark(color: Color3): Color3
	return color:Lerp(BLACK, 0.78)
end

-- 다른 화면의 판을 이름으로 찾음 (자리만 읽음). 없으면 nil
local function find(screen: string, ...: string): GuiObject?
	local playerGui = Players.LocalPlayer:FindFirstChild("PlayerGui")
	local node: Instance? = playerGui and playerGui:FindFirstChild(screen)
	node = node and node:FindFirstChild("Root")
	for _, name in ipairs({ ... }) do
		node = node and node:FindFirstChild(name)
	end
	return if node and node:IsA("GuiObject") then node else nil
end

-- 위쪽 빈 자리의 도장 글자는 겹치지 않게 차례로 (앞 글자가 거의 사라진 뒤에 다음 글자). 돌려주는 값 = 이 글자가 뜨기까지 기다리는 시간
-- 같은 자리를 층 돌파 글자(AirBreak)도 씀: 그 글자가 떠 있으면 다 사라진 뒤에 띄우고, 이 글자가 다 사라질 때까지 AirBreak 가 기다리게 적어 둠 (State.topStampUntil)
local topUntil = 0
local function sayTop(p: any): number
	local wait = math.max(0, topUntil - Fx.clock)
	wait = math.max(wait, State.topTextUntil - os.clock()) -- 층 돌파 글자(AirBreak)가 떠 있으면 다 사라진 뒤에
	p.at = p.at or TOP_AT
	p.delay = (p.delay or 0) + wait
	topUntil = Fx.clock + p.delay + (p.time or 1.2) * 0.85
	State.topStampUntil = math.max(State.topStampUntil, os.clock() + p.delay + (p.time or 1.2))
	front:stamp(p)
	return p.delay
end

-- 도장 글자 뒤에서 천천히 도는 햇살
local function sunburst(at: Vector2, color: Color3, power: number, delay: number?, y: number?)
	back:burst({
		at = at,
		y = y,
		count = 8 + 2 * power,
		inner = 36,
		length = 50,
		lengthTo = 150 + 40 * power,
		width = 16 + 3 * power,
		colors = { color, WHITE },
		alpha = 0.42,
		time = 0.95,
		delay = delay,
		spin = 46,
	})
end

-- ------------------------------------------------------------ 카운트다운
local lastTick = 0

local function tick(n: number)
	local hot = n <= 3
	local color = TICK_COLORS[n] or C.Text
	back:ring({
		at = COUNT_AT,
		from = 64,
		to = if hot then 310 else 170,
		thick = if hot then 12 else 6,
		thickTo = 1,
		color = color,
		alpha = if hot then 0.95 else 0.6,
		time = if hot then 0.75 else 0.5,
	})
	-- 숫자 잔상: 같은 숫자가 커지며 옅게 사라짐
	front:stamp({
		text = tostring(n),
		at = COUNT_AT,
		size = 130,
		color = color,
		echo = true,
		from = if hot then 2.1 else 1.5,
		time = if hot then 0.7 else 0.45,
	})
	if hot then
		local power = 4 - n -- 3초 = 1 … 1초 = 3
		back:veil({ color = color, alpha = 0.45 + 0.15 * power, blur = 150, time = 0.8 })
		for _, edge in ipairs({ "top", "bottom" }) do
			back:wash({ edge = edge, size = 50 + 30 * power, sizeTo = 90 + 45 * power, color = color, alpha = 0.3 + 0.12 * power, time = 0.75, hold = 0.12 })
		end
		back:rays({
			at = COUNT_AT,
			count = 12 + 2 * power,
			turn = n * 13,
			from = 120,
			to = { 240, 340 },
			length = { 50, 110 },
			lengthTo = 12,
			width = { 4, 7 },
			color = color,
			alpha = 0.9,
			time = 0.5,
		})
		if n == 1 then
			back:ring({ at = COUNT_AT, from = 40, to = 460, thick = 6, thickTo = 1, color = WHITE, alpha = 0.8, time = 0.8, delay = 0.08 })
		end
	end
end

-- ------------------------------------------------------------ 발사
local function onLaunched(info: any)
	if type(info) ~= "table" then
		return
	end
	local perfect = info.quality == "perfect"
	local good = info.quality == "good"
	local accent = if perfect then C.Yellow elseif good then C.Cyan else C.Orange
	-- 가운데에서 터지는 속도선 두 겹
	for wave = 0, 1 do
		back:rays({
			at = COUNT_AT,
			count = 16,
			turn = wave * 11,
			jitter = 8,
			from = { 150, 260 },
			to = { 640, 920 },
			length = { 170, 340 },
			lengthTo = 60,
			width = { 4, 9 },
			colors = { WHITE, accent, C.Orange },
			alpha = 0.9,
			time = { 0.45, 0.75 },
			delay = wave * 0.16,
		})
	end
	-- 위에서 아래로 쏟아지는 줄: 로켓이 위로 솟구치는 느낌 (1.5초 동안)
	for index = 1, 20 do
		back:ray({
			at = Vector2.new(rand(0.03, 0.97), 0),
			angle = 90,
			from = -180,
			to = 980,
			length = rand(180, 380),
			width = rand(3, 6),
			color = if index % 3 == 0 then accent else WHITE,
			alpha = 0.7,
			time = rand(0.32, 0.55),
			delay = rand(0.2, 1.5),
			ease = Ease.linear,
		})
	end
	back:ring({ at = COUNT_AT, from = 50, to = 640, thick = 20, thickTo = 2, color = WHITE, alpha = 0.95, time = 0.75 })
	back:ring({ at = COUNT_AT, from = 30, to = 470, thick = 11, thickTo = 1, color = accent, alpha = 0.9, time = 0.95, delay = 0.12 })
	-- 엔진 불빛: 아래 끝에서 솟는 불빛 두 겹(바깥 주황, 안쪽 노랑) + 위로 튀는 불티
	back:wash({ edge = "bottom", size = 140, sizeTo = 430, color = C.Orange, color2 = C.Red, alpha = 0.85, time = 1.8, hold = 0.35, beats = 6 })
	back:wash({ edge = "bottom", size = 60, sizeTo = 200, color = GOLD_PALE, color2 = C.Yellow, alpha = 0.9, time = 1.4, hold = 0.3, beats = 5 })
	back:glow({ at = Vector2.new(0.5, 1), from = 160, to = 540, color = C.Orange, alpha = 0.7, time = 1.4 })
	front:sparks({
		at = Vector2.new(0.5, 1),
		count = 22,
		angle = { 215, 325 },
		speed = { 380, 900 },
		gravity = 620,
		size = { 5, 12 },
		colors = { C.Yellow, C.Orange, WHITE },
		time = { 0.7, 1.3 },
		delay = { 0, 0.5 },
		spin = 300,
	})
	-- 도장 글자: 완벽·좋은 발사는 크게, 그 밖에는 '발사!'
	local text = if perfect then Lang.t("완벽한 발사") .. "!" elseif good then Lang.t("좋은 발사") .. "!" else Lang.t("발사!")
	local wait = sayTop({
		text = text,
		size = if perfect then 78 elseif good then 66 else 58,
		color = WHITE,
		color2 = accent,
		outline = dark(accent),
		tilt = -3,
		time = if perfect or good then 1.6 else 1.2,
	})
	sunburst(TOP_AT, accent, if perfect then 3 elseif good then 2 else 1, wait)
	if perfect or good then
		front:sparks({
			at = TOP_AT,
			count = if perfect then 28 else 14,
			speed = { 240, 660 },
			gravity = 760,
			size = { 6, 13 },
			colors = { accent, WHITE, C.Orange },
			time = { 0.6, 1.1 },
			delay = wait,
			spin = 300,
		})
		for _ = 1, if perfect then 7 else 3 do
			front:glint({ at = TOP_AT, x = rand(-340, 340), y = rand(-60, 60), size = rand(34, 70), color = accent, delay = wait + rand(0.05, 0.7) })
		end
	end
end

-- ------------------------------------------------------------ 충격파 밀어내기 (Config.Push, Nick 12-11)
-- 미션 성공 도장 아래에 '충격파 밀어냄! +N초', 거리 판의 충격파와의 거리 숫자에서 벌어진 km 가 튀어 오르고, 화면 아래 끝(충격파 쪽)이 하늘색으로 물듦.
-- 거리 판 제목 줄·전광판 충격파 면·창밖 충격파 면은 각 화면(Hud·ChaseView·Backdrop)이 따로 맡음
local PUSH_COLOR = Color3.fromRGB(90, 230, 255)

local function pushMoment(info: any)
	local seconds = math.max(1, math.floor(info.pushSeconds + 0.5))
	front:stamp({
		text = Lang.f("충격파 밀어냄! +%d초", seconds),
		at = MISSION_AT,
		y = 54,
		size = 34,
		color = WHITE,
		color2 = PUSH_COLOR,
		outline = dark(PUSH_COLOR),
		tilt = -2,
		from = 1.8,
		time = 1.4,
		delay = 0.22,
	})
	back:wash({ edge = "bottom", size = 60, sizeTo = 200, color = PUSH_COLOR, alpha = 0.45, time = 0.8, hold = 0.15, delay = 0.15 })
	local gap = find("RoflyHud", "DistanceBar", "WaveKm")
	local at = if gap and gap.Visible then front:pointOf(gap) else nil
	if at then
		back:ring({ at = at, from = 16, to = 150, thick = 6, thickTo = 1, color = PUSH_COLOR, alpha = 0.9, time = 0.6, delay = 0.2 })
		front:sparks({
			at = at,
			count = 10,
			speed = { 160, 320 },
			gravity = 500,
			size = { 4, 8 },
			colors = { PUSH_COLOR, WHITE },
			time = { 0.4, 0.7 },
			delay = 0.2,
			spin = 200,
		})
		local km: number = if type(info.push) == "number" then info.push else 0
		if km > 0 then
			front:stamp({
				text = "+" .. Fmt.km(km),
				at = at,
				y = -30,
				size = 28,
				color = WHITE,
				color2 = PUSH_COLOR,
				outline = dark(PUSH_COLOR),
				from = 1.6,
				rise = 28,
				time = 1.4,
				delay = 0.25,
			})
		end
	end
	State.emit("Sound", Config.Push.Sound, { pitch = Config.Push.SoundPitch })
end

-- ------------------------------------------------------------ 미션 결과
local function onMissionResult(info: any)
	if type(info) ~= "table" or type(info.rate) ~= "number" then
		return
	end
	if not State.flying() or not State.aboard() then
		return
	end
	local combo: number = if type(info.combo) == "number" then info.combo else 0
	if info.rate < Config.Mission.ComboRule then
		-- 실패: 짧게만 (기운 빠지지 않게 작고 빨리 사라짐)
		back:veil({ color = C.Red, alpha = 0.5, blur = 130, time = 0.6 })
		front:stamp({
			text = Lang.t("미션 실패"),
			at = MISSION_AT,
			size = 42,
			color = Color3.fromRGB(255, 190, 190),
			color2 = C.Red,
			outline = dark(C.Red),
			from = 1.5,
			time = 0.95,
		})
		return
	end
	local perfect = info.perfect == true
	local level = math.clamp(combo, 1, #COMBO_COLORS)
	local color = COMBO_COLORS[(math.max(combo, 1) - 1) % #COMBO_COLORS + 1]
	local main = if perfect then C.Yellow else C.Green
	front:stamp({
		text = Lang.t(if perfect then "전원 성공!" else "미션 성공!"),
		at = MISSION_AT,
		size = if perfect then 64 else 56,
		color = WHITE,
		color2 = main,
		outline = dark(main),
		tilt = -3,
		time = 1.1,
	})
	sunburst(MISSION_AT, main, math.ceil(level / 2))
	back:ring({ at = MISSION_AT, from = 40, to = 200 + 34 * level, thick = 8, thickTo = 1, color = main, alpha = 0.85, time = 0.55 })
	front:sparks({
		at = MISSION_AT,
		count = 4 + 5 * level,
		speed = { 220, 420 + 40 * level },
		gravity = 700,
		size = { 5, 11 },
		colors = { color, WHITE, main },
		time = { 0.5, 0.9 },
		spin = 300,
	})
	if combo >= 2 then
		front:stamp({
			text = Lang.f("콤보 x%d", combo),
			at = MISSION_AT,
			y = -58,
			size = 30 + 3 * level,
			color = WHITE,
			color2 = color,
			outline = dark(color),
			tilt = 4,
			from = 1.9,
			time = 1.1,
			delay = 0.12,
		})
		back:rays({
			at = MISSION_AT,
			count = 8 + 3 * level,
			jitter = 6,
			from = 110,
			to = { 260, 340 + 40 * level },
			length = { 60, 140 },
			lengthTo = 18,
			width = { 3, 6 },
			colors = { color, WHITE },
			alpha = 0.9,
			time = { 0.35, 0.6 },
		})
		back:ring({ at = MISSION_AT, from = 30, to = 150 + 30 * level, thick = 5, thickTo = 1, color = color, alpha = 0.8, time = 0.6, delay = 0.12 })
	end
	if combo >= 4 then
		-- 콤보가 높으면 화면 양옆 끝도 그 색으로 물듦
		for _, edge in ipairs({ "left", "right" }) do
			back:wash({ edge = edge, size = 80, sizeTo = 170 + 20 * level, color = color, alpha = 0.4, time = 0.8, hold = 0.2 })
		end
	end
	if combo >= 5 then
		back:veil({ color = color, alpha = 0.5, blur = 130, time = 0.75 })
		back:sweep({ color = color, alpha = 0.26, time = 0.6 })
	end
	if combo >= 6 then
		front:confetti({ count = 18, colors = { color, WHITE, C.Yellow }, time = { 1.1, 1.6 }, delay = { 0, 0.4 } })
	end
	if perfect then
		for _ = 1, 5 do
			front:glint({ at = MISSION_AT, x = rand(-280, 280), y = rand(-56, 44), size = rand(30, 60), color = C.Yellow, delay = rand(0, 0.45) })
		end
	end
	if type(info.pushSeconds) == "number" and info.pushSeconds > 0 then
		pushMoment(info)
	end
end

-- ------------------------------------------------------------ 부스터: 알림 띠 + 쓴 사람 얼굴 + 쾅 찍히는 부스터 그림
local HEAD_URL = "rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150"
local PORTRAIT_SIZE = 60
local BADGE_SIZE = 62
local portrait: ImageLabel? = nil
local portraitStroke: UIStroke? = nil
local badge: ImageLabel? = nil
local ribbonBars: { Frame } = {} -- 글자 뒤 어두운 띠, 위·아래 가는 빛 줄
local ribbonRun = 0 -- 지금 띠를 띄운 차례 (새 띠가 뜨면 예전 띠·얼굴·그림은 그만 움직임: 띠는 늘 하나)
local ribbonOn = false -- 띠가 떠 있는 동안

-- 띠: 양옆이 옅어짐
local RIBBON_FADE = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(0.3, 0.15),
	NumberSequenceKeypoint.new(0.5, 0),
	NumberSequenceKeypoint.new(0.7, 0.15),
	NumberSequenceKeypoint.new(1, 1),
})
-- 띠 세 줄: { 세로 자리, 너비, 높이, 진하기 }
local RIBBON_BARS = { { 0, 1000, 56, 0.8 }, { -29, 820, 3, 1 }, { 29, 820, 3, 1 } }

local function textWidth(label: TextLabel): number
	local ok, bounds = pcall(function()
		return TextService:GetTextSize(label.Text, label.TextSize, label.Font, Vector2.new(100000, 1000))
	end)
	return if ok then bounds.X else #label.Text * label.TextSize * 0.5
end

local function buildRibbonParts()
	for index = 1, #RIBBON_BARS do
		local bar = Ui.frame(back.root, "Ribbon" .. index, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundTransparency = 0,
			ZIndex = 3,
			Visible = false,
		})
		Ui.make("UIGradient", { Transparency = RIBBON_FADE, Parent = bar })
		ribbonBars[index] = bar
	end
	local image = Ui.make("ImageLabel", {
		Name = "Portrait",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(PORTRAIT_SIZE, PORTRAIT_SIZE),
		BackgroundColor3 = C.PanelLight,
		BorderSizePixel = 0,
		ZIndex = 8,
		Visible = false,
		Parent = front.root,
	})
	Ui.make("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = image })
	portraitStroke = Ui.stroke(image, WHITE, 4, 0)
	Ui.make("UIScale", { Parent = image })
	portrait = image
	if UiIcons.Image ~= "" then
		badge = Ui.make("ImageLabel", {
			Name = "BoosterBadge",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(BADGE_SIZE, BADGE_SIZE),
			BackgroundTransparency = 1,
			Image = UiIcons.Image,
			ImageRectSize = Vector2.new(UiIcons.Tile, UiIcons.Tile),
			ScaleType = Enum.ScaleType.Fit,
			ZIndex = 8,
			Visible = false,
			Parent = front.root,
		})
		Ui.make("UIScale", { Parent = badge })
	end
end

-- 띠·얼굴·그림을 바로 접음 (비행이 끝나 알림 글자가 사라질 때)
local function hideRibbon()
	ribbonRun += 1
	ribbonOn = false
	for _, bar in ipairs(ribbonBars) do
		bar.Visible = false
	end
	if portrait then
		portrait.Visible = false
	end
	if badge then
		badge.Visible = false
	end
end

-- 얼굴·부스터 그림: from 배 크기에서 제 크기로 (0 = 톡 튀어나옴, 1보다 크면 쾅 찍힘) 머물다가 작아지며 사라짐
local function popIn(image: ImageLabel, at: Vector2, x: number, seconds: number, turn: number, from: number)
	local scale = image:FindFirstChildOfClass("UIScale")
	local mine = ribbonRun
	Fx.run(0.1, seconds, function()
		if mine ~= ribbonRun then
			return
		end
		image.Position = UDim2.new(at.X, x, at.Y, 0)
		image.Visible = true
	end, function(u: number)
		if mine ~= ribbonRun or scale == nil then
			return
		end
		local t = u * seconds
		local s
		if t < 0.28 then
			s = from + (1 - from) * Ease.outBack(t / 0.28)
		elseif t > seconds - 0.2 then
			s = math.max(0, (seconds - t) / 0.2)
		else
			-- 머무는 동안 살짝 숨쉬듯
			s = 1 + 0.04 * math.sin((t - 0.28) * 6)
		end
		scale.Scale = math.max(0.01, s)
		image.Rotation = turn * (1 - math.min(1, t / 0.3))
		image.ImageTransparency = 1 - math.min(1, t / 0.08)
	end, function()
		if mine == ribbonRun then
			image.Visible = false
		end
	end)
end

local function ribbon(info: any, color: Color3)
	local banner = find("RoflyHud", "ItemBanner")
	local shown = banner ~= nil and banner.Visible
	local at = (if shown then back:pointOf(banner) else nil) or Vector2.new(0.5, 0.45)
	local seconds = math.clamp((if type(info.thanksSeconds) == "number" then info.thanksSeconds else 4) + 1, 2, 7)
	if portrait == nil then
		buildRibbonParts()
	end
	ribbonRun += 1
	ribbonOn = true
	local mine = ribbonRun
	-- 글자 뒤 어두운 색 띠 + 위·아래 가는 빛 줄: 가운데에서 쫙 펴졌다가 머문 뒤 얇아지며 사라짐
	Fx.run(0, seconds, function()
		if mine ~= ribbonRun then
			return
		end
		for index, bar in ipairs(ribbonBars) do
			bar.BackgroundColor3 = if index == 1 then color:Lerp(BLACK, 0.5) else color
			bar.Position = UDim2.new(at.X, 0, at.Y, RIBBON_BARS[index][1])
			bar.Visible = true
		end
	end, function(u: number)
		if mine ~= ribbonRun then
			return
		end
		local w, h, a
		if u < 0.056 then
			local e = Ease.outCubic(u / 0.056)
			w, h, a = 0.2 + 0.8 * e, 0.2 + 0.8 * e, e
		elseif u < 0.916 then
			w, h, a = 1, 1, 1
		else
			local e = (u - 0.916) / 0.084
			w, h, a = 1 + 0.08 * e, 1 - e, 1 - e
		end
		for index, bar in ipairs(ribbonBars) do
			local shape = RIBBON_BARS[index]
			bar.Size = UDim2.fromOffset(shape[2] * w, math.max(1, shape[3] * h))
			bar.BackgroundTransparency = 1 - shape[4] * a
		end
	end, function()
		if mine == ribbonRun then
			ribbonOn = false
			for _, bar in ipairs(ribbonBars) do
				bar.Visible = false
			end
		end
	end)
	-- 빛 줄을 따라 달리는 빛
	back:ray({ at = at, y = -29, angle = 0, from = -430, to = 430, length = 170, width = 5, color = WHITE, alpha = 1, time = 0.7, delay = 0.12, ease = Ease.outQuad })
	back:ray({ at = at, y = 29, angle = 180, from = -430, to = 430, length = 170, width = 5, color = WHITE, alpha = 1, time = 0.7, delay = 0.12, ease = Ease.outQuad })
	back:sweep({ color = color, alpha = 0.24, time = 0.55 })
	-- 알림 글자의 반 너비: 글자가 아직 안 떠 있으면 어림값
	local half = if shown and banner and banner:IsA("TextLabel") then math.clamp(textWidth(banner) / 2, 120, 400) else 210
	local faceX = -(half + PORTRAIT_SIZE / 2 + 14)
	local iconX = half + BADGE_SIZE / 2 + 14
	local face = portrait
	local userId = info.userId
	local hasFace = false
	if face then
		face.Visible = false
		if type(userId) == "number" and userId > 0 and info.isBot ~= true then
			hasFace = true
			face.Image = string.format(HEAD_URL, userId)
			if portraitStroke then
				portraitStroke.Color = color
			end
			popIn(face, at, faceX, seconds - 0.1, -25, 0)
		end
	end
	local icon = badge
	local hasIcon = false
	if icon then
		icon.Visible = false
		local cell = UiIcons.Cells[info.item]
		if cell ~= nil then
			hasIcon = true
			icon.ImageRectOffset = Vector2.new((cell % UiIcons.Grid) * UiIcons.Tile, (cell // UiIcons.Grid) * UiIcons.Tile)
			popIn(icon, at, iconX, seconds - 0.1, 30, 3.4)
		end
	end
	-- 영웅 햇살: 쓴 사람 얼굴 뒤 (봇이면 부스터 그림 뒤)
	local heroX = if hasFace then faceX elseif hasIcon then iconX else 0
	back:burst({
		at = at,
		x = heroX,
		count = 12,
		inner = 30,
		length = 30,
		lengthTo = 130,
		width = 15,
		colors = { color, WHITE },
		alpha = 0.55,
		time = math.min(seconds, 2.4),
		delay = 0.1,
		spin = 60,
		hold = 0.7,
	})
	front:ring({ at = at, x = heroX, from = 20, to = 110, thick = 7, thickTo = 1, color = color, alpha = 0.95, time = 0.5, delay = 0.12 })
	if hasIcon then
		-- 부스터 그림이 찍히는 순간
		front:ring({ at = at, x = iconX, from = 16, to = 96, thick = 6, thickTo = 1, color = WHITE, alpha = 0.95, time = 0.4, delay = 0.3 })
		front:sparks({
			at = at,
			x = iconX,
			count = 10,
			speed = { 160, 380 },
			gravity = 520,
			size = { 5, 10 },
			colors = { color, WHITE },
			time = { 0.4, 0.7 },
			delay = 0.3,
			spin = 300,
		})
	end
end

-- ------------------------------------------------------------ 부스터: 종류마다 다른 연출
local Signature: { [string]: (color: Color3) -> () } = {}

-- 구원 연료: 아래에서 연료가 차오르고(불빛 두 겹) 방울이 올라오며, 굵은 빛 줄이 아래 끝을 채움
function Signature.RescueFuel(color: Color3)
	back:veil({ color = color, alpha = 0.6, blur = 170, time = 1.6, beats = 2 })
	back:wash({ edge = "bottom", size = 60, sizeTo = 440, color = color, color2 = C.Red, alpha = 0.8, time = 1.8, hold = 0.45, ease = Ease.outQuad })
	back:wash({ edge = "bottom", size = 30, sizeTo = 210, color = GOLD_PALE, color2 = C.Yellow, alpha = 0.85, time = 1.6, hold = 0.4, ease = Ease.outQuad })
	-- 아래 끝을 왼쪽에서 오른쪽으로 채우는 빛 줄 (연료 게이지가 차는 것처럼)
	back:ray({ at = Vector2.new(0, 0.94), angle = 0, from = -300, to = 1700, length = 700, lengthTo = 900, width = 18, widthTo = 6, color = WHITE, alpha = 0.95, time = 0.85 })
	back:ring({ at = Vector2.new(0.5, 1), from = 80, to = 800, thick = 20, thickTo = 2, color = color, alpha = 0.85, time = 0.9 })
	back:ring({ at = Vector2.new(0.5, 1), from = 40, to = 580, thick = 10, thickTo = 1, color = C.Yellow, alpha = 0.8, time = 0.9, delay = 0.18 })
	-- 아래에서 위로 치솟는 줄
	for index = 1, 12 do
		back:ray({
			at = Vector2.new(rand(0.06, 0.94), 1),
			angle = -90,
			from = -60,
			to = rand(360, 620),
			length = rand(140, 300),
			lengthTo = 40,
			width = rand(4, 8),
			color = if index % 3 == 0 then WHITE else if index % 3 == 1 then color else C.Yellow,
			alpha = 0.85,
			time = rand(0.45, 0.7),
			delay = rand(0, 0.9),
		})
	end
	local tints = { color, C.Yellow, WHITE }
	for index = 1, 26 do
		front:dot({
			at = Vector2.new(rand(0.05, 0.95), 1),
			y = 14,
			vy = -rand(260, 620),
			gravity = -60,
			size = rand(9, 24),
			sizeTo = 4,
			round = true,
			sway = rand(8, 24),
			color = tints[index % 3 + 1],
			alpha = 0.9,
			time = rand(0.8, 1.6),
			delay = rand(0, 0.7),
		})
	end
end

-- 양옆에서 치솟는 꺾쇠 하나 (가속 표시 '^')
local function chevron(at: Vector2, color: Color3, delay: number)
	for _, lean in ipairs({ -1, 1 }) do
		back:box({ time = 0.66, delay = delay, color = color, radius = 5 }, function(u: number, frame: Frame)
			frame.Position = UDim2.new(at.X, lean * 23, at.Y, 150 - 400 * Ease.outQuad(u))
			frame.Size = UDim2.fromOffset(62, 14)
			frame.Rotation = lean * 38
			frame.BackgroundTransparency = 1 - 0.95 * math.sin(u * math.pi)
		end)
	end
end

-- 터보 엔진: 만화 속도선이 1.5초 동안 쏟아지고, 양옆 끝이 달아오르며 꺾쇠가 치솟음
function Signature.Turbo(color: Color3)
	back:veil({ color = color, alpha = 0.7, blur = 190, time = 1.8, beats = 3 })
	for _, edge in ipairs({ "left", "right" }) do
		back:wash({ edge = edge, size = 90, sizeTo = 230, color = color, color2 = C.Orange, alpha = 0.55, time = 1.7, hold = 0.6, beats = 6 })
	end
	for wave = 0, 13 do
		back:rays({
			at = CENTER,
			count = 8,
			turn = wave * 23,
			jitter = 20,
			from = { 100, 230 },
			to = { 600, 860 },
			length = { 200, 420 },
			lengthTo = 110,
			width = { 4, 9 },
			colors = { WHITE, C.Orange, color, C.Yellow },
			alpha = 0.95,
			time = { 0.3, 0.46 },
			delay = wave * 0.1,
			ease = Ease.outQuad,
			hold = 0.5,
		})
	end
	back:ring({ at = CENTER, from = 60, to = 620, thick = 18, thickTo = 1, color = color, alpha = 0.9, time = 0.6 })
	back:ring({ at = CENTER, from = 40, to = 440, thick = 9, thickTo = 1, color = C.Orange, alpha = 0.85, time = 0.7, delay = 0.14 })
	for side = 0, 1 do
		for n = 0, 6 do
			chevron(Vector2.new(if side == 0 then 0.075 else 0.925, 0.6), if n % 2 == 0 then color else C.Orange, n * 0.14)
		end
	end
end

-- 중력 새총: 빛이 행성(가운데 빛무리) 둘레를 크게 돌아 오른쪽 위로 튕겨 나가고, 그 방향으로 줄이 쏟아짐
function Signature.Slingshot(color: Color3)
	back:veil({ color = color, alpha = 0.55, blur = 160, time = 1.6 })
	back:glow({ at = CENTER, from = 70, to = 170, color = color, alpha = 0.55, time = 1.1, hold = 0.7, ease = Ease.outQuad })
	back:ring({ at = CENTER, from = 150, to = 190, thick = 4, thickTo = 2, color = color, alpha = 0.7, time = 1.0, ease = Ease.outQuad, fadeFrom = 0.7 })
	for trail = 0, 13 do
		front:box({ time = 0.95, delay = trail * 0.02, color = if trail == 0 then WHITE else color, round = true }, function(u: number, frame: Frame)
			-- 왼쪽에서 아래를 돌아 오른쪽 위로 (화면은 아래가 +)
			local angle = math.rad(200 - 240 * Ease.inQuad(u))
			local size = 28 - trail * 1.7
			frame.Position = UDim2.new(0.5, math.cos(angle) * 450, 0.5, math.sin(angle) * 190)
			frame.Size = UDim2.fromOffset(size, size)
			local ends = math.min(1, u * 6) * (if u > 0.85 then (1 - u) / 0.15 else 1)
			frame.BackgroundTransparency = 1 - (1 - trail / 16) * ends
		end)
	end
	-- 튕겨 나가는 순간
	local release = Vector2.new(0.5, 0.5)
	local rx, ry = 345, -125
	back:rays({
		at = release,
		x = rx,
		y = ry,
		count = 9,
		spread = 40,
		turn = -50,
		from = 30,
		to = { 460, 720 },
		length = { 160, 300 },
		lengthTo = 40,
		width = { 4, 8 },
		colors = { WHITE, color },
		alpha = 0.95,
		time = { 0.35, 0.55 },
		delay = 0.9,
	})
	back:ring({ at = release, x = rx, y = ry, from = 10, to = 230, thick = 12, thickTo = 1, color = color, alpha = 0.95, time = 0.5, delay = 0.9 })
	back:ring({ at = release, x = rx, y = ry, from = 10, to = 130, thick = 6, thickTo = 1, color = WHITE, alpha = 0.95, time = 0.4, delay = 0.95 })
	front:glint({ at = release, x = rx, y = ry, size = 120, color = WHITE, delay = 0.9 })
	-- 튕겨 나간 뒤: 오른쪽 위로 쏟아지는 줄
	for index = 1, 14 do
		back:ray({
			at = Vector2.new(rand(-0.1, 0.8), rand(0.3, 1.1)),
			angle = -24,
			from = -100,
			to = 900,
			length = rand(200, 400),
			width = rand(3, 7),
			color = if index % 2 == 0 then WHITE else color,
			alpha = 0.8,
			time = rand(0.3, 0.5),
			delay = 0.95 + rand(0, 0.6),
			ease = Ease.linear,
		})
	end
end

-- 행성 레이더: 고리 세 겹·십자선 위로 탐지 부채가 한 바퀴 반 돌고, 지나간 자리에 탐지 점 (마지막 금빛 점 = 희귀 행성)
local RADAR_BLIPS = { { -20, 190 }, { 75, 280 }, { 160, 150 }, { 235, 310 } }
function Signature.PlanetRadar(color: Color3)
	local seconds = 1.6
	back:veil({ color = color, alpha = 0.5, blur = 160, time = 1.7 })
	for index = 1, 3 do
		back:ring({ at = CENTER, from = 110 * index, to = 110 * index + 14, thick = 3, thickTo = 2, color = color, alpha = 0.7, time = seconds, fadeFrom = 0.7 })
	end
	-- 십자선
	for _, angle in ipairs({ 0, 90 }) do
		back:ray({ at = CENTER, angle = angle, from = 0, to = 0, length = 200, lengthTo = 720, width = 2, color = color, alpha = 0.6, time = seconds, even = true, hold = 0.7 })
	end
	-- 탐지 부채: 앞선 줄 하나 + 뒤따르는 옅은 줄들
	for trail = 0, 4 do
		back:box({ time = seconds, color = if trail == 0 then WHITE else color, z = 5 }, function(u: number, frame: Frame)
			local angle = -90 + 540 * u - trail * 7
			local length = 345
			frame.Position = UDim2.new(0.5, math.cos(math.rad(angle)) * length / 2, 0.5, math.sin(math.rad(angle)) * length / 2)
			frame.Size = UDim2.fromOffset(length, if trail == 0 then 5 else 16)
			frame.Rotation = angle
			local tail = if trail == 0 then 1 else 0.36 - trail * 0.07
			frame.BackgroundTransparency = 1 - tail * (1 - math.max(0, (u - 0.8) / 0.2))
		end)
	end
	for index, blip in ipairs(RADAR_BLIPS) do
		local angle, radius = math.rad(blip[1]), blip[2]
		local x, y = math.cos(angle) * radius, math.sin(angle) * radius
		local rare = index == #RADAR_BLIPS
		local tint = if rare then C.Yellow else color
		local delay = seconds * (blip[1] + 90) / 540
		front:dot({ at = CENTER, x = x, y = y, size = if rare then 24 else 14, sizeTo = 6, round = true, color = tint, time = 1.0, delay = delay })
		back:ring({ at = CENTER, x = x, y = y, from = 6, to = if rare then 96 else 44, thick = 5, thickTo = 1, color = tint, alpha = 0.95, time = 0.6, delay = delay })
		if rare then
			back:ring({ at = CENTER, x = x, y = y, from = 6, to = 150, thick = 4, thickTo = 1, color = GOLD_PALE, alpha = 0.9, time = 0.8, delay = delay + 0.12 })
			back:glow({ at = CENTER, x = x, y = y, from = 20, to = 110, color = C.Yellow, alpha = 0.8, time = 0.8, delay = delay })
			front:glint({ at = CENTER, x = x, y = y, size = 110, color = GOLD_PALE, delay = delay + 0.05 })
			front:sparks({ at = CENTER, x = x, y = y, count = 10, speed = { 120, 300 }, gravity = 300, size = { 5, 9 }, colors = { C.Yellow, WHITE }, time = { 0.5, 0.8 }, delay = delay, spin = 300 })
		end
	end
end

-- 웜홀: 별빛이 소용돌이치며 가운데로 빨려 들어가고 → 고리 터널이 점점 빠르게 지나가고 → 하얗게 터지며 빠져나옴
function Signature.Wormhole(color: Color3)
	local hues = { color, C.Pink, C.Cyan, WHITE }
	back:veil({ color = Color3.fromRGB(26, 6, 60), alpha = 0.9, blur = 260, time = 2.0 }) -- 어두운 터널 벽
	back:veil({ color = color, alpha = 0.8, blur = 150, time = 1.9, beats = 2 })
	-- 빨려 들어감
	for index = 1, 16 do
		local a0, r0 = rand(0, 360), rand(380, 640)
		front:box({ time = 0.6, delay = rand(0, 0.12), color = hues[index % #hues + 1], round = true }, function(u: number, frame: Frame)
			local e = Ease.inQuad(u)
			local angle = math.rad(a0 + 300 * e)
			local radius = r0 * (1 - e)
			frame.Position = UDim2.new(0.5, math.cos(angle) * radius, 0.5, math.sin(angle) * radius * 0.62)
			local size = 16 * (1 - 0.6 * e)
			frame.Size = UDim2.fromOffset(size, size)
			frame.BackgroundTransparency = 1 - math.min(1, u * 5)
		end)
	end
	back:glow({ at = CENTER, from = 30, to = 150, color = color, alpha = 0.9, time = 0.9, hold = 0.75, ease = Ease.outQuad })
	-- 고리 터널
	for index = 0, 8 do
		back:ring({
			at = CENTER,
			from = 10,
			to = 840,
			thick = 3,
			thickTo = 46,
			color = hues[index % #hues + 1],
			alpha = 0.9,
			time = 0.8,
			delay = 0.3 + index * 0.09,
			ease = Ease.inCubic,
			fadeFrom = 0.8,
		})
	end
	-- 별빛이 뒤로 길게 늘어짐
	back:rays({
		at = CENTER,
		count = 30,
		jitter = 6,
		from = { 40, 130 },
		to = { 580, 920 },
		length = { 30, 80 },
		lengthTo = { 260, 460 },
		width = { 2, 5 },
		colors = { WHITE, color, C.Cyan, C.Pink },
		alpha = 0.9,
		time = { 0.45, 0.8 },
		delay = { 0.3, 1.3 },
		ease = Ease.inQuad,
	})
	-- 빠져나옴
	back:flash({ color = WHITE, alpha = 0.5, time = 0.5, delay = 0.95 })
	back:ring({ at = CENTER, from = 20, to = 920, thick = 26, thickTo = 2, color = WHITE, alpha = 0.95, time = 0.55, delay = 0.95 })
	back:glow({ at = CENTER, from = 60, to = 460, color = WHITE, alpha = 0.9, time = 0.6, delay = 0.9 })
end

-- 황금 항로: 위에서 금빛 빛기둥이 내려오고, 아래에서 동전이 분수처럼 솟았다가 비처럼 쏟아지며 곳곳이 반짝임
function Signature.Golden(color: Color3)
	back:veil({ color = color, alpha = 0.55, blur = 160, time = 1.9, beats = 2 })
	back:wash({ edge = "top", size = 120, sizeTo = 380, color = GOLD_PALE, color2 = color, alpha = 0.6, time = 2.0, hold = 0.6, ease = Ease.outQuad })
	for index = 1, 5 do
		back:ray({
			at = Vector2.new(0.5, 0),
			y = -60,
			angle = 90 + (index - 3) * 19,
			inner = 0,
			length = 300,
			lengthTo = 900,
			width = if index % 2 == 0 then 70 else 110,
			color = if index % 2 == 0 then WHITE else GOLD_PALE,
			alpha = 0.32,
			time = 2.0,
			delay = 0.04 * index,
			spin = (index - 3) * 2.5,
			hold = 0.6,
			out = true,
			ease = Ease.outQuad,
		})
	end
	back:sweep({ color = color, alpha = 0.45, time = 0.75, width = 0.28 })
	back:sweep({ color = WHITE, alpha = 0.25, time = 0.75, width = 0.12, delay = 0.45 })
	-- 동전 분수
	front:sparks({
		at = Vector2.new(0.5, 1),
		count = 16,
		angle = { 240, 300 },
		speed = { 560, 980 },
		gravity = 1000,
		size = { 14, 24 },
		shrink = 0.8,
		round = true,
		colors = { color, GOLD_DEEP, GOLD_PALE },
		time = { 1.0, 1.5 },
		delay = { 0, 0.3 },
	})
	-- 동전 비
	front:confetti({
		count = 34,
		round = true,
		colors = { color, GOLD_DEEP, GOLD_PALE },
		size = { 13, 24 },
		fall = { 360, 640 },
		time = { 1.2, 1.9 },
		delay = { 0.25, 1.0 },
	})
	for index = 1, 10 do
		front:glint({
			at = Vector2.new(rand(0.1, 0.9), rand(0.14, 0.82)),
			size = rand(40, 86),
			color = if index % 3 == 0 then WHITE else GOLD_PALE,
			delay = rand(0, 1.3),
			turn = rand(-15, 15),
		})
	end
end

-- 공명 코어: 박자마다 가운데 고리와 양옆 음파가 퍼지고, 화면 위·아래 끝에서 소리 파형 막대가 뜀
function Signature.Resonance(color: Color3)
	back:veil({ color = color, alpha = 0.6, blur = 160, time = 1.8, beats = 4 })
	for beat = 0, 3 do
		local tint = if beat % 2 == 0 then color else C.Cyan
		local delay = beat * 0.4
		back:ring({ at = CENTER, from = 40, to = 380 + beat * 60, thick = 12, thickTo = 1, color = tint, alpha = 0.85, time = 0.7, delay = delay })
		back:ring({ at = Vector2.new(0, 0.5), from = 60, to = 420, thick = 8, thickTo = 1, color = tint, alpha = 0.8, time = 0.7, delay = delay + 0.06 })
		back:ring({ at = Vector2.new(1, 0.5), from = 60, to = 420, thick = 8, thickTo = 1, color = tint, alpha = 0.8, time = 0.7, delay = delay + 0.06 })
		back:glow({ at = CENTER, from = 50, to = 190, color = tint, alpha = 0.6, time = 0.38, delay = delay })
	end
	local bars = 22
	for index = 1, bars do
		local seed, speed, tall = rand(0, 6.28), rand(9, 15), rand(70, 190)
		back:box({ time = 1.8, color = color:Lerp(C.Cyan, (index % 3) / 3), radius = 4, anchor = Vector2.new(0.5, 1) }, function(u: number, frame: Frame)
			local envelope = math.max(0, math.sin(math.min(1, u * 1.05) * math.pi)) ^ 0.6
			frame.Position = UDim2.new((index - 0.5) / bars, 0, 1, 0)
			frame.Size = UDim2.new(0.7 / bars, 0, 0, 12 + tall * math.abs(math.sin(u * 1.8 * speed + seed)) * envelope)
			frame.BackgroundTransparency = 1 - 0.8 * envelope
		end)
	end
	-- 위쪽 끝에는 거꾸로 선 낮은 막대
	local tops = 16
	for index = 1, tops do
		local seed, speed, tall = rand(0, 6.28), rand(9, 15), rand(30, 80)
		back:box({ time = 1.8, color = C.Cyan:Lerp(color, (index % 3) / 3), radius = 3, anchor = Vector2.new(0.5, 0) }, function(u: number, frame: Frame)
			local envelope = math.max(0, math.sin(math.min(1, u * 1.05) * math.pi)) ^ 0.6
			frame.Position = UDim2.new((index - 0.5) / tops, 0, 0, 0)
			frame.Size = UDim2.new(0.5 / tops, 0, 0, 6 + tall * math.abs(math.sin(u * 1.8 * speed + seed)) * envelope)
			frame.BackgroundTransparency = 1 - 0.55 * envelope
		end)
	end
end

-- 모르는 부스터: 그 색 고리와 빛줄기
local function signatureDefault(color: Color3)
	back:veil({ color = color, alpha = 0.6, blur = 160, time = 1.3 })
	back:ring({ at = CENTER, from = 50, to = 600, thick = 16, thickTo = 1, color = color, alpha = 0.9, time = 0.7 })
	back:ring({ at = CENTER, from = 30, to = 420, thick = 8, thickTo = 1, color = WHITE, alpha = 0.85, time = 0.8, delay = 0.12 })
	back:rays({ at = CENTER, count = 20, from = 130, to = { 420, 620 }, length = { 110, 220 }, lengthTo = 30, width = { 4, 7 }, colors = { WHITE, color }, alpha = 0.9, time = { 0.4, 0.65 } })
end

local function boosterColor(id: string): Color3
	local ok, color = pcall(BoosterMenu.colorOf, id)
	return if ok and typeof(color) == "Color3" then color else C.Cyan
end

local function onItemUsed(info: any)
	if type(info) ~= "table" or type(info.item) ~= "string" or not State.flying() then
		return
	end
	local color = boosterColor(info.item)
	ribbon(info, color)
	local play = Signature[info.item] or signatureDefault
	play(color)
end

-- ------------------------------------------------------------ 고마워요: 하트가 닿는 자리에서 작게 터짐
local HEART_SECONDS = 0.9 -- Hud 의 하트가 날아가는 시간

local function memberPoint(seat: any): Vector2?
	if type(seat) ~= "number" then
		return nil
	end
	local camera = Workspace.CurrentCamera
	local head = State.memberPart(seat)
	if camera and head then
		local point, onScreen = camera:WorldToViewportPoint(head.Position + Vector3.new(0, 1.5, 0))
		local size = front.root.AbsoluteSize
		if onScreen and size.X > 0 and size.Y > 0 then
			return Vector2.new(point.X / size.X, point.Y / size.Y)
		end
	end
	return nil
end

local function onThanksFx(info: any)
	if type(info) ~= "table" then
		return
	end
	local to = memberPoint(info.toSeat) or COUNT_AT
	front:ring({ at = to, from = 8, to = 64, thick = 6, thickTo = 1, color = C.Pink, alpha = 0.95, time = 0.45, delay = HEART_SECONDS })
	front:sparks({
		at = to,
		count = 9,
		speed = { 100, 250 },
		gravity = 260,
		size = { 5, 10 },
		round = true,
		colors = { C.Pink, WHITE },
		time = { 0.4, 0.7 },
		delay = HEART_SECONDS,
	})
	front:glint({ at = to, size = 46, color = WHITE, delay = HEART_SECONDS })
end

-- ------------------------------------------------------------ 위기 시작·탈출
local crisisOn = false
local crisisSince = 0
local crisisFxAt = -100
local reliefFxAt = -100

local function crisisStart()
	back:veil({ color = C.Red, alpha = 0.9, blur = 220, time = 1.4, beats = 3 })
	for _, edge in ipairs({ "top", "bottom" }) do
		back:wash({ edge = edge, size = 90, sizeTo = 170, color = C.Red, alpha = 0.6, time = 1.4, hold = 0.5, beats = 3 })
	end
	back:ring({ at = CENTER, from = 80, to = 820, thick = 22, thickTo = 2, color = C.Red, alpha = 0.8, time = 0.8 })
	-- 화면 위·아래 끝을 서로 반대로 달리는 경고 조각 (비스듬한 빨강·흰 조각이 번갈아)
	local pieces = 12
	for side = 0, 1 do
		for index = 0, pieces - 1 do
			back:box({ time = 1.4, color = if index % 2 == 0 then C.Red else WHITE, radius = 3 }, function(u: number, frame: Frame)
				local travel = u * 0.45 * (if side == 0 then 1 else -1)
				frame.Position = UDim2.new((index / pieces + travel) % 1, 0, side, if side == 0 then 16 else -16)
				frame.Size = UDim2.fromOffset(70, 12)
				frame.Rotation = -32
				frame.BackgroundTransparency = 1 - 0.9 * math.sin(u * math.pi) ^ 0.5
			end)
		end
	end
end

local function crisisEnd()
	back:veil({ color = C.Green, alpha = 0.6, blur = 160, time = 1.0 })
	back:wash({ edge = "bottom", size = 80, sizeTo = 260, color = C.Green, alpha = 0.5, time = 1.1, hold = 0.25 })
	back:ring({ at = CENTER, from = 60, to = 620, thick = 14, thickTo = 1, color = C.Green, alpha = 0.8, time = 0.7 })
	local wait = sayTop({ text = Lang.t("위기 탈출!"), size = 54, color = WHITE, color2 = C.Green, outline = dark(C.Green), time = 1.3 })
	sunburst(TOP_AT, C.Green, 1, wait)
	front:sparks({
		at = TOP_AT,
		count = 14,
		speed = { 200, 480 },
		gravity = 700,
		size = { 5, 11 },
		colors = { C.Green, WHITE },
		time = { 0.5, 0.9 },
		delay = wait,
		spin = 300,
	})
end

-- ------------------------------------------------------------ 신기록 · 폭발권 탈출 · 탑승
local recordDone = false
local recordArmed = false -- 이번 비행에서 아직 기록에 못 미친 때를 봄 (기록을 이미 넘긴 판에 늦게 들어온 사람에게는 안 뜨게)

local function record()
	local panel = find("RoflyHud", "FlightRight")
	local at = (if panel and panel.Visible then front:pointOf(panel) else nil) or Vector2.new(0.9, 0.3)
	front:ring({ at = at, from = 20, to = 170, thick = 8, thickTo = 1, color = C.Yellow, alpha = 0.95, time = 0.6 })
	front:sparks({
		at = at,
		count = 20,
		speed = { 160, 440 },
		gravity = 520,
		size = { 5, 11 },
		colors = { C.Yellow, WHITE, C.Orange },
		time = { 0.6, 1.0 },
		spin = 300,
	})
	for _ = 1, 4 do
		front:glint({ at = at, x = rand(-90, 90), y = rand(-40, 40), size = rand(28, 52), color = C.Yellow, delay = rand(0, 0.5) })
	end
	local wait = sayTop({ text = Lang.t("신기록!"), size = 68, color = WHITE, color2 = C.Yellow, outline = dark(C.Yellow), tilt = -3, time = 1.5 })
	sunburst(TOP_AT, C.Yellow, 3, wait)
	back:wash({ edge = "top", size = 80, sizeTo = 240, color = C.Yellow, alpha = 0.45, time = 1.3, hold = 0.3, delay = wait })
	front:confetti({ count = 30, time = { 1.3, 1.9 }, delay = { wait, wait + 0.5 } })
	back:sweep({ color = C.Yellow, alpha = 0.34, time = 0.7 })
end

local function escaped()
	local at = Vector2.new(0.5, 0.4) -- '폭발권 밖으로 탈출했습니다!' 글자 자리 (Hud)
	-- 새벽빛: 위·아래 끝에서 번지는 금빛
	back:wash({ edge = "bottom", size = 120, sizeTo = 420, color = GOLD_PALE, color2 = C.Yellow, alpha = 0.6, time = 2.6, hold = 0.6, ease = Ease.outQuad })
	back:wash({ edge = "top", size = 80, sizeTo = 260, color = WHITE, color2 = C.Yellow, alpha = 0.45, time = 2.4, hold = 0.6, ease = Ease.outQuad })
	back:glow({ at = at, from = 120, to = 520, color = C.Yellow, alpha = 0.6, time = 2.0, hold = 0.4 })
	-- 글자 뒤에서 도는 큰 햇살 두 겹
	back:burst({ at = at, count = 14, inner = 70, length = 120, lengthTo = 520, width = 34, colors = { C.Yellow, WHITE }, alpha = 0.4, time = 2.4, spin = 22, hold = 0.65 })
	back:burst({ at = at, count = 14, inner = 60, length = 80, lengthTo = 330, width = 16, turn = 13, colors = { WHITE, GOLD_PALE }, alpha = 0.5, time = 2.0, spin = -30, hold = 0.6, delay = 0.1 })
	for index = 0, 2 do
		back:ring({
			at = at,
			from = 60,
			to = 560 + index * 110,
			thick = 16,
			thickTo = 1,
			color = if index == 1 then WHITE else C.Yellow,
			alpha = 0.9,
			time = 0.9,
			delay = index * 0.22,
		})
	end
	front:confetti({ count = 46, time = { 1.6, 2.4 }, delay = { 0, 1.2 } })
	front:sparks({
		at = at,
		count = 20,
		speed = { 300, 760 },
		gravity = 620,
		size = { 6, 13 },
		colors = { C.Yellow, WHITE, C.Orange },
		time = { 0.7, 1.2 },
		spin = 300,
	})
	for index = 1, 9 do
		front:glint({
			at = Vector2.new(rand(0.12, 0.88), rand(0.14, 0.72)),
			size = rand(44, 90),
			color = if index % 2 == 0 then WHITE else GOLD_PALE,
			delay = rand(0.1, 1.8),
		})
	end
end

local function onFlightEnd(info: any)
	if type(info) == "table" and info.escaped then
		escaped()
	end
end

local joinedBefore = false

local function boarded()
	local button = find("RoflyHud", "JoinButton")
	local at = (if button and button.Visible then front:pointOf(button) else nil) or Vector2.new(0.5, 0.87)
	front:ring({ at = at, from = 40, to = 280, thick = 10, thickTo = 1, color = C.Green, alpha = 0.9, time = 0.55 })
	front:ring({ at = at, from = 20, to = 170, thick = 5, thickTo = 1, color = WHITE, alpha = 0.85, time = 0.5, delay = 0.08 })
	front:sparks({
		at = at,
		count = 20,
		angle = { 200, 340 },
		speed = { 280, 620 },
		gravity = 800,
		size = { 6, 12 },
		colors = { C.Green, WHITE, C.Yellow },
		time = { 0.6, 1.0 },
		spin = 300,
	})
	sunburst(at, C.Green, 1, 0, -100)
	front:stamp({ text = Lang.t("탑승 완료!"), at = at, y = -100, size = 50, color = WHITE, color2 = C.Green, outline = dark(C.Green), tilt = -2, time = 1.2 })
end

-- ------------------------------------------------------------ 미리보기·검사: 순간 하나를 바로 띄움
-- MomentFx.play("booster", "Turbo") · ("tick", 3) · ("launch", "perfect") · ("mission", 0.9, 4, false) · ("record") · ("escape") …
function MomentFx.play(name: string, a: any, b: any, c: any)
	if name == "tick" then
		tick(a or 3)
	elseif name == "launch" then
		onLaunched({ quality = a or "perfect", bonus = 0.2 })
	elseif name == "booster" then
		local color = boosterColor(a or "Turbo")
		ribbon({ item = a or "Turbo", thanksSeconds = if type(c) == "number" then c else 3, userId = b, isBot = b == nil }, color);
		(Signature[a or "Turbo"] or signatureDefault)(color)
	elseif name == "thanks" then
		onThanksFx({ toSeat = a or 0 })
	elseif name == "crisis" then
		crisisStart()
	elseif name == "relief" then
		crisisEnd()
	elseif name == "record" then
		record()
	elseif name == "escape" then
		escaped()
	elseif name == "board" then
		boarded()
	elseif name == "mission" then
		-- 비행 중이 아니어도 보이게 바로 그림
		local rate, combo = a or 1, b or 1
		local flying, aboard = State.flying, State.aboard
		State.flying = function()
			return true
		end
		State.aboard = function()
			return true
		end
		onMissionResult({ rate = rate, combo = combo, perfect = c == true })
		State.flying, State.aboard = flying, aboard
	end
end

function MomentFx.update(_dt: number)
	if MomentFx.muted then
		return
	end
	local phase = State.phase()
	local flying = State.flying()

	-- 비행이 끝나면 부스터 띠도 접음 (알림 글자가 그때 사라짐)
	if ribbonOn and not flying then
		hideRibbon()
	end

	-- 카운트다운: 숫자가 바뀔 때마다
	if phase == "Countdown" then
		local n = math.ceil(State.number("LaunchAt") - State.now())
		if n ~= lastTick then
			lastTick = n
			if n >= 1 and n <= 10 then
				tick(n)
			end
		end
	else
		lastTick = 0
	end

	-- 위기: 시작과 탈출 (경계에서 깜빡일 때 연달아 뜨지 않게 간격을 둠)
	local crisis = flying and State.flag("Crisis") and not State.caught()
	if crisis ~= crisisOn then
		crisisOn = crisis
		local clock = Fx.clock
		if crisis then
			crisisSince = clock
			if clock - crisisFxAt > 4 then
				crisisFxAt = clock
				crisisStart()
			end
		elseif flying and not State.caught() and clock - crisisSince > 2 and clock - reliefFxAt > 8 then
			reliefFxAt = clock
			crisisEnd()
		end
	end

	-- 신기록: 이 서버 최고 기록을 넘는 순간 한 번 (넘는 순간을 본 사람에게만)
	if flying and not recordDone then
		local best = State.number("BestKm")
		if best > 0 then
			if State.flight.km < best then
				recordArmed = true
			elseif recordArmed then
				recordDone = true
				record()
			end
		end
	end

	-- 탑승: 참여 확인 동안 내가 탄 순간
	local joined = phase == "Join" and State.joined()
	if joined and not joinedBefore then
		boarded()
	end
	joinedBefore = joined
end

function MomentFx.init()
	back = Fx.back
	front = Fx.front
	-- 게임 신호로 띄우는 연출 (미리보기 중에는 쉼)
	local function live(handler: (info: any) -> ()): (info: any) -> ()
		return function(info: any)
			if not MomentFx.muted then
				handler(info)
			end
		end
	end
	State.on("Launched", live(onLaunched))
	State.on("MissionResult", live(onMissionResult))
	State.on("ItemUsed", live(onItemUsed))
	State.on("ThanksFx", live(onThanksFx))
	State.on("FlightEnd", live(onFlightEnd))
	State.on("Phase", function(phase: string)
		recordDone = false
		recordArmed = false
		if MomentFx.muted then
			return
		end
		if phase == "Build" then
			back:sweep({ color = WHITE, alpha = 0.16, time = 0.6 })
		elseif phase == "Countdown" then
			back:sweep({ color = C.Yellow, alpha = 0.2, time = 0.6 })
		end
	end)
end

return MomentFx
