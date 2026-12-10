-- 대기권 층 돌파 (Nick 12-09 "대기권을 각 층으로 나누고 xxx 돌파! 하면서 보너스 코인 더 지급할것"): 로켓이 대기층의 꼭대기를
-- 넘을 때마다 화면 위쪽 가운데(스테이지 제목 줄 아래)에 'OO 돌파!'를 크게, 그 아래 작게 'OO 진입'을 띄웁니다.
--  · 층(대류권 10 km · 성층권 50 km · 중간권 80 km · 대기권 100 km)과 보너스는 Config.AirLayers. 서버가 RoundState 의 AirBroken
--    (이번 비행에 뚫은 층 수)를 늘리면 그 층 글자를 띄움. 보너스 코인은 CoinFx 가 이 글자가 뜬 뒤 그 층 색 빛무리로 터뜨림
--    (State 알림 "AirBreak" = 층 번호).
--  · 글자는 크게 튀어나왔다 제자리에 붙고, 뒤로 층 색 빛 띠가 가운데서 양옆으로 퍼지며, 고리 하나가 퍼지고, 화면이 층 색으로
--    살짝 번쩍이며 카메라가 조금 흔들리고 차임이 울림 (마지막 대기권 돌파는 더 크게).
--  · 층을 바로 이어서 넘으면(빠른 로켓의 중간권 → 대기권, 웜홀·빨리 감기) 앞 글자를 MinShowSeconds 는 보여 준 뒤 다음 글자로 바꿈.
--  · 관전자에게도 글자는 보임 (코인은 탄 사람만). 비행이 아니거나 충격파에 잡히면(엔딩) 바로 숨김. 판 도중에 들어와도 지난 층은 다시 안 띄움.
-- 폰 사양: 화면 글자 2개와 Frame 3개뿐 (파트·이미지·파티클 없음), 떠 있는 동안만 매 프레임 크기·투명도를 바꿈.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AirLayers = require(Shared:WaitForChild("AirLayers"))
local Config = require(Shared:WaitForChild("Config"))
local Lang = require(Shared:WaitForChild("Lang"))

local CameraRig = require(script.Parent:WaitForChild("CameraRig"))
local State = require(script.Parent:WaitForChild("State"))
local Ui = require(script.Parent:WaitForChild("Ui"))

local AirBreak = {}

local A = Config.AirLayers
local C = Ui.Colors

local WIDTH = 820 -- 글자 칸 너비 (기준 단위). 영어처럼 길면 이 안에 맞게 줄임
local TITLE_HEIGHT = 70
local SUB_SIZE = 22
local SUB_HEIGHT = 28
local BAND_HEIGHT = 84 -- 글자 뒤 빛 띠 높이 (칸 위 끝 바로 아래부터: 위의 주말 이벤트 띠와 안 겹치게)
local POP_SECONDS = 0.22 -- 글자가 크게 튀어나왔다 제자리에 붙는 시간
local POP_SCALE = 1.6 -- 처음 크기 배율 (가장 클 때. 커진 글자도 글자 칸 안에 들어가게 긴 글자는 덜 커짐: 오른쪽 위 기록 판 등에 안 닿게)
local FADE_SECONDS = 0.5 -- 사라지는 시간 (살짝 작아지며 투명해짐. 제자리에서: 위의 주말 이벤트 띠에 안 닿게)
local FADE_SHRINK = 0.08 -- 사라지는 동안 줄어드는 비율
local BAND_GROW = 0.3 -- 빛 띠가 가운데서 양옆으로 다 퍼지는 시간
local RING_SECONDS = 0.7
local RING_FROM = 80 -- 고리 처음 지름
local RING_TO = 620 -- 고리 마지막 지름
local FLASH = 0.22 -- 화면 번쩍임 세기 (0~1, 마지막 층은 FLASH_LAST)
local FLASH_LAST = 0.4
local FLASH_SECONDS = 0.55
local SHAKE = 0.45 -- 카메라 흔들림 (마지막 층은 SHAKE_LAST)
local SHAKE_LAST = 0.9
local INK = Color3.fromRGB(10, 14, 30) -- 글자 테두리 바깥 어두운 색

local root: Frame
local flashFrame: Frame
local holder: Frame -- 글자·빛 띠·고리를 담는 칸 (위치만)
local band: Frame
local ring: Frame
local ringStroke: UIStroke
local title: TextLabel
local titleStroke: UIStroke
local titleScale: UIScale
local titleGradient: UIGradient
local sub: TextLabel

local seen = 0 -- 알게 된 층 수 (서버 AirBroken)
local queue: { number } = {} -- 아직 안 띄운 층 번호
local current = 0 -- 지금 떠 있는 층 (없으면 0)
local shownAt = 0 -- 그 층을 띄운 때 (os.clock)
local popScale = POP_SCALE -- 이번 글자가 처음 튀어나오는 크기 배율
local lastPhase = ""

local function layerColor(index: number): Color3
	local layer = AirLayers.get(index)
	local c = if layer then layer.Color else { 255, 255, 255 }
	return Color3.fromRGB(c[1], c[2], c[3])
end

local function hide()
	current = 0
	State.topTextUntil = 0
	holder.Visible = false
	flashFrame.BackgroundTransparency = 1
	root:SetAttribute("Showing", 0) -- 검사 도구가 봄: 지금 떠 있는 층 (없으면 0)
end

-- index 번째 층 돌파 글자를 띄움
local function show(index: number)
	local color = layerColor(index)
	local last = index >= AirLayers.count()
	current = index
	shownAt = os.clock()
	State.topTextUntil = shownAt + A.ShowSeconds + FADE_SECONDS -- 위쪽 도장 글자(MomentFx)는 이 글자가 다 사라진 뒤에 뜸
	local text = Lang.f("%s 돌파!", Lang.t(AirLayers.breakName(index)))
	title.Text = text
	title.TextSize = Ui.fitText(text, A.TextSize, 28, WIDTH - 40, TITLE_HEIGHT)
	-- 튀어나올 때도 글자 칸(WIDTH) 안: 한국어처럼 짧으면 POP_SCALE 배, 영어처럼 길면 칸에 맞는 만큼만
	popScale = Ui.fitAny(text, math.floor(title.TextSize * POP_SCALE), title.TextSize, WIDTH - 20) / title.TextSize
	titleStroke.Color = color
	titleGradient.Color = ColorSequence.new(C.White, color:Lerp(C.White, 0.35))
	local nextName = AirLayers.nextName(index)
	sub.Text = if nextName ~= "" then Lang.f("%s 진입", Lang.t(nextName)) else ""
	sub.TextSize = Ui.fitText(sub.Text, SUB_SIZE, 14, WIDTH - 80, SUB_HEIGHT)
	sub.TextColor3 = color:Lerp(C.White, 0.5)
	band.BackgroundColor3 = color
	ringStroke.Color = color
	flashFrame.BackgroundColor3 = color
	holder.Visible = true
	root:SetAttribute("Showing", index)
	root:SetAttribute("Shown", (root:GetAttribute("Shown") or 0) + 1) -- 검사 도구가 봄: 띄운 글자 수 (이 접속 동안)
	root:SetAttribute("LastText", text)
	State.emit("AirBreak", index) -- CoinFx: 이 층 보너스 코인을 조금 뒤에 터뜨림
	State.emit("Sound", if last then "AirBreakBig" else "AirBreak")
	CameraRig.addShake(if last then SHAKE_LAST else SHAKE)
end

-- 떠 있는 글자를 시간에 맞춰 움직임: 튀어나왔다 붙기, 빛 띠 퍼짐, 고리, 번쩍임, 끝에 살짝 작아지며 사라짐
local function animate(t: number)
	local last = current >= AirLayers.count()
	-- 사라짐 (0 → 1): ShowSeconds 뒤 FADE_SECONDS 동안
	local fade = math.clamp((t - A.ShowSeconds) / FADE_SECONDS, 0, 1)
	-- 글자: 처음 POP_SECONDS 동안 popScale → 1 (끝에서 살짝 덜 줄어든 것처럼 부드럽게), 사라지며 살짝 작아짐
	local pop = math.clamp(t / POP_SECONDS, 0, 1)
	titleScale.Scale = 1 + (popScale - 1) * (1 - pop) ^ 3 - FADE_SHRINK * fade
	title.TextTransparency = fade
	titleStroke.Transparency = fade
	sub.TextTransparency = math.max(fade, math.clamp(1 - (t - 0.15) / 0.25, 0, 1)) -- 아래 줄은 글자가 붙은 뒤 나타남
	-- 빛 띠: 가운데서 양옆으로 퍼진 뒤 그대로 있다가 글자와 함께 사라짐
	local grow = math.clamp(t / BAND_GROW, 0, 1)
	band.Size = UDim2.fromOffset(WIDTH * (1 - (1 - grow) ^ 2), BAND_HEIGHT)
	band.BackgroundTransparency = 0.45 + 0.55 * math.max(fade, math.clamp((t - 1.2) / (A.ShowSeconds - 1.2), 0, 1) * 0.5)
	-- 고리: 글자 가운데서 크게 퍼지며 옅어짐
	local r = math.clamp(t / RING_SECONDS, 0, 1)
	local d = RING_FROM + (RING_TO - RING_FROM) * (1 - (1 - r) ^ 2)
	ring.Size = UDim2.fromOffset(d, d * 0.42)
	ring.Visible = r < 1
	ringStroke.Transparency = 0.15 + 0.85 * r
	ringStroke.Thickness = if last then 6 - 3 * r else 4 - 2 * r
	-- 화면 번쩍임
	local flash = if last then FLASH_LAST else FLASH
	flashFrame.BackgroundTransparency = 1 - flash * (1 - math.clamp(t / FLASH_SECONDS, 0, 1))
end

function AirBreak.init()
	local _, base = Ui.screen("RoflyAirBreak", 11)
	root = base
	-- 화면 번쩍임 (층 색, 아주 옅게): 글자 뒤 화면 전체
	flashFrame = Ui.frame(root, "AirFlash", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = C.White,
		BackgroundTransparency = 1,
	})
	holder = Ui.frame(root, "AirBreak", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, A.Top),
		Size = UDim2.fromOffset(WIDTH, TITLE_HEIGHT + SUB_HEIGHT),
		Visible = false,
	})
	-- 빛 띠: 가운데가 진하고 양 끝으로 갈수록 사라짐
	band = Ui.frame(holder, "AirBand", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(WIDTH / 2, 1 + BAND_HEIGHT / 2),
		Size = UDim2.fromOffset(0, BAND_HEIGHT),
		BackgroundColor3 = C.Cyan,
		BackgroundTransparency = 0.45,
	})
	Ui.make("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.25, 0.55),
			NumberSequenceKeypoint.new(0.5, 0.2),
			NumberSequenceKeypoint.new(0.75, 0.55),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Parent = band,
	})
	-- 고리 (납작한 타원: 막을 뚫고 지나가는 느낌)
	ring = Ui.frame(holder, "AirRing", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(WIDTH / 2, TITLE_HEIGHT / 2),
		Size = UDim2.fromOffset(RING_FROM, RING_FROM * 0.42),
		Visible = false,
	})
	Ui.corner(ring, 999)
	ringStroke = Ui.stroke(ring, C.Cyan, 4, 0.15)
	-- 'OO 돌파!': 흰 글자에 층 색 테두리, 그 바깥은 어두운 글자 그림자 (밝은 하늘·어두운 우주 어디서나 또렷하게)
	-- 가운데를 기준으로 (UIScale 은 AnchorPoint 를 기준으로 커짐: 튀어나올 때 양옆·위아래로 고르게)
	title = Ui.label(holder, "AirTitle", "", A.TextSize, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(WIDTH / 2, TITLE_HEIGHT / 2),
		Size = UDim2.fromOffset(WIDTH, TITLE_HEIGHT),
		TextColor3 = C.White,
		TextStrokeColor3 = INK,
		TextStrokeTransparency = 1,
	})
	titleStroke = Ui.make("UIStroke", {
		Color = C.Cyan,
		Thickness = 3,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
		LineJoinMode = Enum.LineJoinMode.Round,
		Parent = title,
	})
	titleScale = Ui.make("UIScale", { Parent = title })
	titleGradient = Ui.make("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new(C.White, C.Cyan),
		Parent = title,
	})
	-- 'OO 진입'
	sub = Ui.label(holder, "AirSub", "", SUB_SIZE, {
		Position = UDim2.fromOffset(0, TITLE_HEIGHT),
		Size = UDim2.fromOffset(WIDTH, SUB_HEIGHT),
		TextColor3 = C.Text,
		TextStrokeColor3 = INK,
		TextStrokeTransparency = 0.2,
	})
	root:SetAttribute("Showing", 0)
	root:SetAttribute("Shown", 0)
	root:SetAttribute("LastText", "")
	-- 판 도중에 들어왔거나 다시 시작해도 지난 층은 다시 안 띄움
	seen = State.number("AirBroken")
	lastPhase = State.phase()
	hide()
end

function AirBreak.update(_dt: number)
	local phase = State.phase()
	local broken = State.number("AirBroken")
	if phase ~= lastPhase then
		lastPhase = phase
		if phase == "Flight" then
			-- 새 비행: 서버가 조립을 시작할 때 AirBroken 을 0 으로 되돌림
			seen = math.min(seen, broken)
		end
	end
	if phase ~= "Flight" or State.caught() then
		-- 비행이 아니거나 충격파에 잡힘(엔딩): 글자를 숨기고 밀린 층은 버림 (코인은 CoinFx 가 비행 끝에 모두 날림)
		table.clear(queue)
		seen = broken
		if current ~= 0 then
			hide()
		end
		return
	end
	if broken < seen then
		seen = broken
	end
	for index = seen + 1, broken do
		table.insert(queue, index)
	end
	seen = math.max(seen, broken)
	local clock = os.clock()
	if #queue > 0 and (current == 0 or clock - shownAt >= A.MinShowSeconds) then
		-- 같은 자리의 위쪽 도장 글자(MomentFx: 발사·위기 탈출·신기록)가 떠 있거나 뜨려고 줄 서 있으면 다 사라질 때까지 기다림
		if clock >= State.topStampUntil then
			show(table.remove(queue, 1))
		end
	end
	if current ~= 0 then
		local t = clock - shownAt
		if t >= A.ShowSeconds + FADE_SECONDS then
			hide()
		else
			animate(t)
		end
	end
end

return AirBreak
