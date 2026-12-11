-- 층 돌파 뽑기 화면 (Nick 12-11 "대기권 특정 층 돌파하면 보상으로 뽑기 슬롯 실행되기, 그동안 미션은 잠깐 멈추는걸로",
-- "뽑기는 6개 전체 제품 뽑기 진행, 안내문구 화려하게 아이콘으로 떠줘", "뽑기 창이 따로 뜨는게 아니라 투명한 창에서 슬롯만 돌면서
-- 당첨 이펙트 보여주기", 층은 카드로 '대류권'). 서버가 'AirGacha' { layer, startAt, untilAt, results } 를 보내면 (Config.AirGacha):
--  1) 안내 띠: 'OO 돌파!' 글자(AirBreak, 위 116~214) 바로 아래에 어두운 금빛 띠가 가운데서 펴지며 큰 글자 '부품 6종 무료 뽑기!'가
--     쾅 박히고, 양옆에 보급 상자 아이콘(Catalog.GachaIcon, 뽑기 버튼과 같은 그림)이 톡 튀어나와 까딱이며 뒤로 빛살·빛무리·불티,
--     띠 위아래 가는 금빛 줄을 따라 빛이 달림. 그 아래 작은 글자 'OO 돌파 보상 · 미션 잠시 멈춤'.
--  2) 슬롯: 뽑기 창 없이 투명한 층에 작은 릴 6개가 한 줄로 (종류 차례, 릴 위에 종류 이름) 돌고 멈추며 LUCKY 사다리 → 공개·당첨
--     이펙트 (GachaSlot 10회 연출 그대로: 레어도가 높을수록 화려. 둘레 어둠·둘레 빛·번쩍임은 판 대신 화면 전체에).
--     누르는 칸 없음: 아래 화면(부스터 버튼 등)을 막지 않음. 릴 뒤에는 둥글게 번지는 아주 옅은 그림자 한 장뿐 (밝은 하늘에서도 실루엣이 보이게).
--  3) 다 열리면 Hold 초 보여 주고 작아지며 사라짐. 미션이 다시 뜨는 때(untilAt)에는 늦어도 사라짐 (못 다 연 릴은 그 전에 바로 열기).
--     충격파에 잡히면(엔딩) 남은 릴을 바로 열고 CaughtHold 초 뒤, 비행이 끝나면 바로 사라짐.
-- 한 번에 하나: 잇달아 오면 차례로 (서버가 앞 멈춤 끝에 이어 붙인 startAt 에). 미션 판은 그동안 MissionUi 가 숨김.
-- 폰 사양: 파트·파티클 없음. 글자 2개 + 그림 3장 + Frame 몇 개, 이펙트는 Fx 층(돌려 쓰는 물체·한도)과 GachaSlot(터짐 조각 상한).
-- 검사 도구가 보는 Root 속성: Showing(지금 뜬 층, 없으면 0)·Shown(띄운 수)·Stage(""·"banner"·"spin"·"done"·"fade")·Reels(릴 수)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AirLayers = require(Shared:WaitForChild("AirLayers"))
local Catalog = require(Shared:WaitForChild("Catalog"))
local Config = require(Shared:WaitForChild("Config"))
local Gacha = require(Shared:WaitForChild("Gacha"))
local Lang = require(Shared:WaitForChild("Lang"))
local Net = require(Shared:WaitForChild("Net"))

local Fx = require(script.Parent:WaitForChild("Fx"))
local GachaSlot = require(script.Parent:WaitForChild("GachaSlot"))
local GachaUi = require(script.Parent:WaitForChild("GachaUi"))
local State = require(script.Parent:WaitForChild("State"))
local Ui = require(script.Parent:WaitForChild("Ui"))

local AirGacha = {}

local A = Config.AirGacha
local C = Ui.Colors
local Ease = Fx.Ease
local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)
local GOLD = Color3.fromRGB(255, 200, 60)
local GOLD_PALE = Color3.fromRGB(255, 240, 180)
local BAND_COLOR = Color3.fromRGB(46, 28, 6) -- 안내 띠 바탕: 어두운 금빛
local TITLE_INK = Color3.fromRGB(74, 36, 0) -- 큰 글자 테두리
local INK = Color3.fromRGB(10, 14, 30)

-- 자리 (기준 단위 1280x720, 화면 위 끝에서 잰 높이)
local DISPLAY_ORDER = 12 -- 미션 판(12, 그동안 숨음)과 같은 층: HUD·부스터 메뉴·'OO 돌파!'(10·11) 위, 날아가는 코인(13)·앞 이펙트(14) 아래
local BANNER_Y = 262 -- 안내 띠 가운데: 'OO 돌파!' 글자 칸(Config.AirLayers.Top 116 ~ 214)과 그 빛 띠 아래 (띠 230~294)
local BANNER_W = 720 -- 띠 너비 (양 끝은 옅어짐)
local BANNER_H = 64
local LINE_W = 600 -- 띠 위아래 가는 금빛 줄
local TITLE_SIZE = 40
local TITLE_W = 520 -- 큰 글자 칸 (양옆 상자 아이콘 사이. 영어처럼 길면 이 안에 맞게 줄임)
local SUB_SIZE = 17
local SUB_W = 600
local ICON = 60 -- 보급 상자 아이콘 한 변
local ICON_GAP = 16 -- 큰 글자 끝 ~ 아이콘
local SLOT_W, SLOT_H = 900, 610 -- GachaSlot 판 크기 (뽑기 결과 판과 같은 좌표)
local ROW_TOP = 256 -- 판 안 릴 줄 위 끝 (GachaSlot.cellRect 의 top)
local ROW_Y = 320 -- 화면에서 릴 줄 위 끝: 릴 높이 172 → 492 까지, 그 위 18 에 종류 이름 (띠 아래 끝 294 와 안 겹침)
local CELL_H = 172 -- GachaSlot 10회 칸 높이
local TYPE_SIZE = 15
local TYPE_H = 18
local RARITY_BANNER_GAP = 34 -- 레어도 띠 글자('영웅!' 등, GachaSlot): 릴 줄 아래 끝에서 이만큼 아래 가운데
local SHADE_W, SHADE_H = 1100, 300 -- 릴 뒤 옅은 그림자 (둥글게 번지는 빛 그림을 까맣게)
local SHADE_ALPHA = 0.45
local POP = 0.28 -- 큰 글자가 쾅 박히는 시간
local SKIP_HOLD = 0.9 -- 미션이 다시 뜨는 때까지 다 못 열었으면 이만큼 앞에서 바로 열기 (열린 모습을 잠깐은 보이게)

-- 띠·그림자: 양 끝이 옅어짐
local BAND_FADE = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(0.18, 0.25),
	NumberSequenceKeypoint.new(0.5, 0),
	NumberSequenceKeypoint.new(0.82, 0.25),
	NumberSequenceKeypoint.new(1, 1),
})
local LINE_FADE = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(0.3, 0),
	NumberSequenceKeypoint.new(0.7, 0),
	NumberSequenceKeypoint.new(1, 1),
})

local TOP = Vector2.new(0.5, 0) -- Fx 자리: 화면 위 가운데 + 기준 단위 거리

local root: Frame
local fxBack: any -- 띠 뒤 이펙트 (빛살·빛무리·달리는 빛)
local fxFront: any -- 띠 앞 이펙트 (고리·불티·반짝임)
local queue: { any } = {} -- 아직 안 띄운 뽑기 (서버가 보낸 차례)
local current: any = nil -- 지금 떠 있는 뽑기 (하나)
local shown = 0

local function clamp01(x: number): number
	return math.clamp(x, 0, 1)
end

local function textWidth(text: string, size: number): number
	local ok, bounds = pcall(function()
		return TextService:GetTextSize(text, size, Ui.Font, Vector2.new(100000, 1000))
	end)
	return if ok then bounds.X else #text * size * 0.5
end

local function setStage(stage: string)
	root:SetAttribute("Stage", stage)
end

-- 보급 상자 아이콘 (뽑기 버튼과 같은 그림). 그림 Id 가 비면 금색 상자
local function crate(parent: Instance, name: string): GuiObject
	if Catalog.GachaIcon ~= "" then
		return Ui.make("ImageLabel", {
			Name = name,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(ICON, ICON),
			BackgroundTransparency = 1,
			Image = Catalog.GachaIcon,
			ImageTransparency = 1,
			ZIndex = 4,
			Parent = parent,
		})
	end
	local box = Ui.frame(parent, name, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(math.floor(ICON * 0.8), math.floor(ICON * 0.56)),
		BackgroundColor3 = GOLD,
		BackgroundTransparency = 1,
		ZIndex = 4,
	})
	Ui.corner(box, 6)
	return box
end

local function setIconAlpha(icon: GuiObject, alpha: number)
	if icon:IsA("ImageLabel") then
		icon.ImageTransparency = 1 - alpha
	else
		icon.BackgroundTransparency = 1 - alpha
	end
end

-- 릴 뒤 옅은 그림자: 슬롯 그림의 둥근 빛 조각을 까맣게 늘여 씀 (창처럼 테두리가 생기지 않게). 그림이 없으면 양 끝이 옅은 둥근 칸
local function makeShade(parent: Instance): GuiObject
	local sprites = (Catalog :: any).SlotSprites
	local rect = if type(sprites) == "table" then sprites.Glow else nil
	local position = UDim2.new(0.5, 0, 0, ROW_Y + CELL_H / 2 - 6)
	if Catalog.SlotArt ~= "" and type(rect) == "table" then
		return Ui.make("ImageLabel", {
			Name = "Shade",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = position,
			Size = UDim2.fromOffset(SHADE_W, SHADE_H),
			BackgroundTransparency = 1,
			Image = Catalog.SlotArt,
			ImageRectOffset = Vector2.new(rect[1], rect[2]),
			ImageRectSize = Vector2.new(rect[3], rect[3]),
			ImageColor3 = BLACK,
			ImageTransparency = 1,
			ZIndex = 2,
			Parent = parent,
		})
	end
	local frame = Ui.frame(parent, "Shade", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = position,
		Size = UDim2.fromOffset(SHADE_W * 0.8, SHADE_H * 0.7),
		BackgroundColor3 = BLACK,
		BackgroundTransparency = 1,
		ZIndex = 2,
	})
	Ui.corner(frame, math.floor(SHADE_H * 0.35))
	Ui.make("UIGradient", { Transparency = BAND_FADE, Parent = frame })
	return frame
end

local function setShadeAlpha(shade: GuiObject, alpha: number)
	if shade:IsA("ImageLabel") then
		shade.ImageTransparency = 1 - alpha
	else
		shade.BackgroundTransparency = 1 - alpha * 0.7
	end
end

-- 뽑기 하나의 화면을 만듦 (아직 안 보이는 상태: update 가 시간에 맞춰 나타나게 함)
local function build(data: any): any
	local layer = math.floor(tonumber(data.layer) or 1)
	local results = data.results
	local holder = Ui.frame(root, "AirGacha", { Size = UDim2.fromScale(1, 1), ZIndex = 4 })
	-- 판 뒤 화면 전체 칸: 슬롯의 둘레 어둠·둘레 빛·번쩍임이 여기에 그려짐 (GachaSlot opts.screen, 릴 뒤)
	local screen = Ui.frame(holder, "Screen", { Size = UDim2.fromScale(1, 1), ZIndex = 1 })
	local shade = makeShade(holder)
	-- 슬롯 판 (투명, 판 그림·테두리 없음). 릴 줄 가운데를 기준으로 커졌다 작아짐
	local slot = Ui.frame(holder, "Slot", {
		AnchorPoint = Vector2.new(0.5, (ROW_TOP + CELL_H / 2) / SLOT_H),
		Position = UDim2.new(0.5, 0, 0, ROW_Y + CELL_H / 2),
		Size = UDim2.fromOffset(SLOT_W, SLOT_H),
		ZIndex = 5,
	})
	local slotScale = Ui.make("UIScale", { Scale = 1, Parent = slot })
	-- 릴마다 위에 종류 이름 (결과는 서버가 종류 차례로 보냄)
	local count = #results
	local labels = {}
	local firstType = ""
	for index, result in ipairs(results) do
		local variant = Catalog.get(result.id)
		local info = Config.Parts.Types[index]
		local typeId = if variant then variant.Type elseif info then info.Id else ""
		if firstType == "" then
			firstType = typeId
		end
		local x, y, w = GachaSlot.cellRect(index, count, ROW_TOP)
		local name = Lang.t(Gacha.typeName(typeId))
		labels[index] = Ui.label(slot, "Type" .. index, name, Ui.fitText(name, TYPE_SIZE, 10, w - 4), {
			Position = UDim2.fromOffset(x, y - TYPE_H - 2),
			Size = UDim2.fromOffset(w, TYPE_H),
			TextColor3 = GOLD_PALE,
			TextStrokeColor3 = INK,
			TextStrokeTransparency = 1,
			TextTransparency = 1,
			ZIndex = 4,
		})
	end
	-- 안내 띠
	local banner = Ui.frame(holder, "Banner", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, BANNER_Y),
		Size = UDim2.fromOffset(BANNER_W, BANNER_H),
		ZIndex = 6,
	})
	local band = Ui.frame(banner, "Band", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(0, BANNER_H),
		BackgroundColor3 = BAND_COLOR,
		BackgroundTransparency = 1,
		ZIndex = 1,
	})
	Ui.make("UIGradient", { Transparency = BAND_FADE, Parent = band })
	local lines = {}
	for i, y in ipairs({ -BANNER_H / 2, BANNER_H / 2 }) do
		local line = Ui.frame(banner, "Line" .. i, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, 0, 0.5, y),
			Size = UDim2.fromOffset(0, 3),
			BackgroundColor3 = GOLD,
			BackgroundTransparency = 1,
			ZIndex = 2,
		})
		Ui.make("UIGradient", { Transparency = LINE_FADE, Parent = line })
		lines[i] = line
	end
	local titleText = Lang.f("부품 %d종 무료 뽑기!", count)
	local titleSize = Ui.fitText(titleText, TITLE_SIZE, 24, TITLE_W)
	local title = Ui.label(banner, "Title", titleText, titleSize, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, -8),
		Size = UDim2.fromOffset(TITLE_W, 44),
		TextColor3 = WHITE,
		TextStrokeTransparency = 1,
		TextTransparency = 1,
		ZIndex = 3,
	})
	Ui.make("UIGradient", { Rotation = 90, Color = ColorSequence.new(GOLD_PALE, GOLD), Parent = title })
	local titleStroke = Ui.make("UIStroke", {
		Color = TITLE_INK,
		Thickness = 3,
		Transparency = 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
		LineJoinMode = Enum.LineJoinMode.Round,
		Parent = title,
	})
	local titleScale = Ui.make("UIScale", { Scale = 1.8, Parent = title })
	local subText = Lang.f("%s 돌파 보상 · 미션 잠시 멈춤", Lang.t(AirLayers.breakName(layer)))
	local sub = Ui.label(banner, "Sub", subText, Ui.fitText(subText, SUB_SIZE, 12, SUB_W), {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, 20),
		Size = UDim2.fromOffset(SUB_W, 20),
		TextColor3 = C.Cyan:Lerp(WHITE, 0.4),
		TextStrokeColor3 = INK,
		TextStrokeTransparency = 1,
		TextTransparency = 1,
		ZIndex = 3,
	})
	-- 양옆 보급 상자: 큰 글자 바로 옆
	local half = math.min(textWidth(titleText, titleSize) / 2, TITLE_W / 2)
	local iconX = half + ICON_GAP + ICON / 2
	local icons = {}
	for i, side in ipairs({ -1, 1 }) do
		local icon = crate(banner, "Crate" .. i)
		icon.Position = UDim2.new(0.5, side * iconX, 0.5, -2)
		icons[i] = { obj = icon, scale = Ui.make("UIScale", { Scale = 0, Parent = icon }), side = side }
	end
	return {
		data = data,
		layer = layer,
		count = count,
		firstType = firstType,
		holder = holder,
		screen = screen,
		shade = shade,
		slot = slot,
		slotScale = slotScale,
		labels = labels,
		banner = banner,
		band = band,
		lines = lines,
		title = title,
		titleStroke = titleStroke,
		titleScale = titleScale,
		sub = sub,
		icons = icons,
		iconX = iconX,
		titleHalf = half,
		t0 = os.clock(),
		started = false, -- 슬롯이 돌기 시작했는지
		done = false, -- 릴이 모두 열렸는지 (GachaSlot onDone)
		doneAt = 0,
		skipped = false,
		fading = false,
		fadeAt = 0,
		closeAt = math.huge, -- 이 때(os.clock)가 되면 사라지기 시작 (엔딩)
	}
end

-- 안내 띠가 뜰 때: 양옆 상자 뒤 빛살·빛무리, 앞에 고리·불티 (아래쪽으로만 튐: 위의 'OO 돌파!' 글자에 안 닿게), 줄 따라 달리는 빛, 반짝임
local function bannerFx(show: any)
	for _, icon in ipairs(show.icons) do
		local x = icon.side * show.iconX
		fxBack:burst({ at = TOP, x = x, y = BANNER_Y, count = 8, inner = 20, length = 6, lengthTo = 14, width = 6, widthTo = 3,
			color = GOLD, alpha = 0.75, time = 2.4, delay = 0.12, spin = 40, hold = 0.7 })
		fxBack:glow({ at = TOP, x = x, y = BANNER_Y, from = 8, to = 34, color = GOLD, alpha = 0.6, time = 1.4, delay = 0.12, hold = 0.4 })
		fxFront:ring({ at = TOP, x = x, y = BANNER_Y, from = 10, to = 34, thick = 4, thickTo = 1, color = GOLD_PALE, alpha = 0.95,
			time = 0.45, delay = 0.14 })
		fxFront:sparks({ at = TOP, x = x, y = BANNER_Y, count = 9, speed = { 70, 160 }, angle = { 20, 160 }, gravity = 240,
			size = { 4, 7 }, colors = { GOLD, WHITE, GOLD_PALE }, time = { 0.45, 0.75 }, delay = 0.14 })
	end
	fxBack:ray({ at = TOP, y = BANNER_Y - BANNER_H / 2, angle = 0, from = -LINE_W / 2, to = LINE_W / 2, length = 130, width = 4,
		color = WHITE, alpha = 1, time = 0.7, delay = 0.22, ease = Ease.outQuad })
	fxBack:ray({ at = TOP, y = BANNER_Y + BANNER_H / 2, angle = 180, from = -LINE_W / 2, to = LINE_W / 2, length = 130, width = 4,
		color = WHITE, alpha = 1, time = 0.7, delay = 0.22, ease = Ease.outQuad })
	local half = show.titleHalf
	fxFront:glint({ at = TOP, x = -half * 0.55, y = BANNER_Y - 18, size = 26, color = WHITE, time = 0.45, delay = 0.36 })
	fxFront:glint({ at = TOP, x = half * 0.7, y = BANNER_Y - 2, size = 22, color = WHITE, time = 0.45, delay = 0.7 })
	fxFront:glint({ at = TOP, x = half * 0.1, y = BANNER_Y - 20, size = 20, color = GOLD_PALE, time = 0.45, delay = 1.15 })
end

local function show(data: any)
	shown += 1
	local s = build(data)
	current = s
	root:SetAttribute("Showing", s.layer)
	root:SetAttribute("Shown", shown)
	root:SetAttribute("Reels", s.count)
	setStage("banner")
	bannerFx(s)
	State.emit("Sound", "Lucky", { pitch = 1.08 })
end

-- 슬롯을 돌림 (안내가 뜨고 Lead 초 뒤)
local function startSlot(s: any)
	s.started = true
	setStage("spin")
	for _, label in ipairs(s.labels) do
		Ui.tween(label, 0.25, { TextTransparency = 0, TextStrokeTransparency = 0.25 })
	end
	s.slotScale.Scale = 0.86
	Ui.tween(s.slotScale, 0.28, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	GachaSlot.play(s.slot, {
		typeId = s.firstType,
		results = s.data.results,
		alive = function(): boolean
			return current == s and not s.fading and s.holder.Parent ~= nil
		end,
		outcome = GachaUi.outcome,
		onDone = function()
			if current == s and not s.done then
				s.done = true
				s.doneAt = os.clock()
				setStage("done")
			end
		end,
		top = ROW_TOP,
		noSkip = true,
		screen = s.screen,
		bannerY = ROW_TOP + CELL_H + RARITY_BANNER_GAP,
	})
end

local function startFade(s: any)
	if s.fading then
		return
	end
	s.fading = true
	s.fadeAt = os.clock()
	setStage("fade")
end

local function finish(s: any)
	if s.holder.Parent then
		s.holder:Destroy()
	end
	if current == s then
		current = nil
	end
	root:SetAttribute("Showing", 0)
	setStage("")
end

-- 시간에 맞춰 띠·아이콘을 움직임 (t = 띄운 뒤 초, fade = 사라짐 0~1)
local function animate(s: any, t: number, fade: number)
	local keep = 1 - fade
	-- 띠: 가운데서 양옆으로 쫙 펴짐
	local open = Ease.outCubic(clamp01(t / 0.18))
	s.band.Size = UDim2.fromOffset(BANNER_W * (0.2 + 0.8 * open), BANNER_H)
	s.band.BackgroundTransparency = 1 - 0.85 * open * keep
	local lineOpen = Ease.outCubic(clamp01((t - 0.05) / 0.25))
	for _, line in ipairs(s.lines) do
		line.Size = UDim2.fromOffset(LINE_W * lineOpen, 3)
		line.BackgroundTransparency = 1 - lineOpen * keep
	end
	-- 큰 글자: 1.8배에서 쾅 박힘 (위 'OO 돌파!' 칸에 안 닿게) (살짝 지나쳤다 돌아옴)
	local u = clamp01((t - 0.05) / POP)
	s.titleScale.Scale = math.max(0.01, (1.8 - 0.8 * Ease.outBack(u)) * (1 - 0.15 * fade))
	local titleAlpha = clamp01(u * 3) * keep
	s.title.TextTransparency = 1 - titleAlpha
	s.titleStroke.Transparency = 1 - titleAlpha
	local subAlpha = clamp01((t - 0.35) / 0.25) * keep
	s.sub.TextTransparency = 1 - subAlpha
	s.sub.TextStrokeTransparency = 1 - 0.8 * subAlpha
	-- 상자 아이콘: 톡 튀어나와 기울었다 바로 서고, 떠 있는 동안 까딱까딱
	local p = clamp01((t - 0.12) / 0.3)
	for _, icon in ipairs(s.icons) do
		local scale = if p < 1 then Ease.outBack(p) else 1 + 0.05 * math.sin((t - 0.42) * 5 + icon.side)
		icon.scale.Scale = math.max(0.01, scale * keep)
		icon.obj.Rotation = icon.side * 16 * (1 - p) + 6 * math.sin(t * 3.4 + icon.side * 1.3) * p
		setIconAlpha(icon.obj, clamp01(p * 4) * keep)
	end
	-- 릴 뒤 그림자: 슬롯이 돌 때 나타남
	setShadeAlpha(s.shade, (if s.started then SHADE_ALPHA * clamp01((t - A.Lead) / 0.3) else 0) * keep)
	-- 슬롯: 작아지며 사라짐
	if s.fading then
		s.slotScale.Scale = math.max(0.01, 1 - fade * fade)
		for _, label in ipairs(s.labels) do
			label.TextTransparency = math.max(label.TextTransparency, fade)
		end
	end
end

local function step(s: any)
	local clock = os.clock()
	local t = clock - s.t0
	local now = State.now()
	local untilAt = s.data.untilAt
	if State.phase() ~= "Flight" then
		-- 비행이 끝남 (정산): 바로 사라짐
		startFade(s)
	elseif State.caught() and s.closeAt == math.huge then
		-- 충격파에 잡힘 (엔딩): 남은 릴을 바로 열고 잠깐 보여 준 뒤 사라짐
		s.closeAt = clock + A.CaughtHold
		if s.started and not s.done and not s.skipped then
			s.skipped = true
			GachaSlot.skip(s.slot)
		end
	end
	-- 슬롯은 안내가 뜨고 Lead 초 뒤에 돎. 뽑기 창 결과가 아직 돌고 있으면(같은 슬롯 연출은 하나뿐) 그게 끝날 때까지 기다림:
	-- 산 뽑기의 공개를 끊지 않게. 끝까지 안 끝나면 슬롯 없이 안내만 보이고 사라짐 (부품은 이미 내 부품에 들어감)
	local late = now >= untilAt - A.Fade - SKIP_HOLD - 1.5
	if not s.started and not s.fading and t >= A.Lead and s.closeAt == math.huge and not late and not GachaSlot.busy() then
		startSlot(s)
	end
	if s.started and not s.done and not s.fading and not GachaSlot.playing(s.slot) then
		-- 뽑기 창에서 새로 뽑아 슬롯 연출이 그쪽으로 넘어감: 멈춘 릴을 두지 않고 바로 사라짐
		startFade(s)
	end
	if s.started and not s.done and not s.skipped and not s.fading and now >= untilAt - A.Fade - SKIP_HOLD then
		-- 미션이 곧 다시 뜸: 못 다 연 릴을 바로 열기
		s.skipped = true
		GachaSlot.skip(s.slot)
	end
	if not s.fading then
		local due = clock >= s.closeAt or now >= untilAt - A.Fade or (s.done and clock >= s.doneAt + A.Hold)
		if due then
			startFade(s)
		end
	end
	local fade = if s.fading then clamp01((clock - s.fadeAt) / A.Fade) else 0
	animate(s, t, fade)
	if s.fading and fade >= 1 then
		finish(s)
	end
end

local function onAirGacha(data: any)
	if type(data) ~= "table" or type(data.results) ~= "table" or #data.results == 0 then
		return
	end
	if type(data.startAt) ~= "number" or type(data.untilAt) ~= "number" then
		return
	end
	table.insert(queue, data)
end

function AirGacha.init()
	local _, base = Ui.screen("RoflyAirGacha", DISPLAY_ORDER)
	root = base
	fxBack = Fx.layer(root, "AirGachaFxBack", 2)
	fxFront = Fx.layer(root, "AirGachaFx", 7)
	root:SetAttribute("Showing", 0)
	root:SetAttribute("Shown", 0)
	root:SetAttribute("Reels", 0)
	setStage("")
	Net.event("AirGacha").OnClientEvent:Connect(onAirGacha)
end

function AirGacha.update(_dt: number)
	if current then
		step(current)
		return
	end
	if #queue == 0 then
		return
	end
	if not State.flying() then
		table.clear(queue) -- 비행이 끝났거나 잡힘: 밀린 뽑기는 안 띄움 (부품은 이미 내 부품에 들어감)
		return
	end
	if State.now() >= queue[1].startAt - 0.05 then
		show(table.remove(queue, 1))
	end
end

return AirGacha
