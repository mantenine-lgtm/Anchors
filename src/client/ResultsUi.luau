-- 정산 화면 (시상식). Nick 11-29: "정산 결과 너무 결과만 딱 보여줌, 시상되는 케릭터들은 케릭터 외형 띄워주고 좀 더 보기 이쁘게".
-- Nick 12-09: "시상식 화면 아직 너무 평범함, 시상대에 케릭터도 부품 보여주고 더 화려하게 변경, 텍스트는 최소화".
-- Hud 가 바탕(RoflyHud)에 만들고(init) 매 프레임 부릅니다(update).
--
-- 무대 (판 756x516, 글자는 거리 숫자·상 이름·받은 사람 이름·내 보상 숫자만):
--   위       거리 숫자 하나 (0 에서 올라감). 서버 신기록이면 오른쪽 위 도장
--   가운데   시상대 셋: 미션왕(왼쪽) · 영웅(가운데, 가장 높은 단) · 구원자(오른쪽). 단 위에 받은 사람의 아바타 전신,
--            그 둘레에 게임 속 후광처럼 장착 부품 6개(왼쪽 어깨 → 머리 위 → 오른쪽 어깨, 종류 순서)와 맨 위 가운데에 상 표.
--            부품 그림은 후광과 같은 그림(Catalog.IconImages) + 아이템 모양 빛(Config.Halo.GlowImage, 희귀도 색), 전설은 반짝 별.
--            부품 자료는 정산 자료의 받은 사람 gear (서버 RarityHalo.gear = 그 사람 후광과 같은 6개). 단에는 상 이름·이름만
--   아래     내 보상 칩: 내가 받은 상 표 · 코인 +N(숫자가 올라감) · 티켓 +N · 내 최고 기록 (낱말 대신 그림 + 숫자)
-- 빛 연출은 뽑기 슬롯 그림(Catalog.SlotArt: 빛·별·빛살·꼬리 칸)을 다시 씀 (새 그림 없음): 무대 바닥 빛, 받은 사람마다 위에서
-- 내리는 빛 기둥과 뒤 빛무리, 단이 오를 때 솟는 빛줄기, 영웅 뒤에 서로 반대로 도는 빛살 두 겹, 떠오르는 금빛 먼지, 영웅 색종이.
-- 시각은 판이 나온 뒤 초 (Config.Results):
--   0          판이 살짝 커지며 나타나고 거리 숫자가 0 에서 올라감(CountSeconds). 서버 신기록이면 끝에 도장
--   AwardAt    시상대: 미션왕 → 구원자 → 영웅 차례로 AwardGap 간격. 단이 올라오고 빛줄기가 솟고 아바타가 튀어나오고,
--              상 표가 돌며 맨 위에 앉고, 부품이 아바타 가운데에서 하나씩(PartsAt 부터 PartGap 간격, PartFly 동안) 날아 자리에 앉음.
--              앉을 때마다 반짝 (희귀도가 높을수록 크게, 전설은 빛살까지). 영웅은 번쩍 고리·색종이
--   MineAt     내 보상 칩이 MineGap 간격으로 (코인 숫자는 0 에서 올라감)
-- 다음 행성 슬롯이 나오는 순간(PlanetSlot 과 같은 조건) 사라집니다. 슬롯 판(760x520)이 이 판(756x516)을 다 덮음.
--
-- 아바타는 Roblox 가 그려 두는 전신 썸네일(rbxthumb, 투명 배경 352px)이라 3D 모델·뷰포트가 없어 가볍습니다(폰 사양).
-- 불러오기 전이거나 불러올 수 없으면(Studio 의 가상 플레이어는 UserId 가 0 이하) 그 자리에 실루엣을 그립니다.
-- 폰 사양: 그림은 모두 이미 올린 아틀라스의 칸(ImageRectOffset)이라 새로 받을 그림이 없음. 부품 그림 18개(층 3장씩) ·
-- 빛 조각 60개 안팎, 날아오는 꼬리·도착 반짝은 끝나면 숨김, 색종이는 ConfettiSeconds 뒤 지움.

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Catalog = require(Shared:WaitForChild("Catalog"))
local Config = require(Shared:WaitForChild("Config"))
local Fmt = require(Shared:WaitForChild("Fmt"))
local Lang = require(Shared:WaitForChild("Lang"))

local PartIcon = require(script.Parent:WaitForChild("PartIcon"))
local State = require(script.Parent:WaitForChild("State"))
local Ui = require(script.Parent:WaitForChild("Ui"))
local UiIcons = require(script.Parent:WaitForChild("UiIcons"))

local ResultsUi = {}

local C = Ui.Colors
local R = Config.Results
local HALO = Config.Halo
local TYPES = Config.Parts.Types
local player = Players.LocalPlayer
local WHITE = Color3.new(1, 1, 1)
local GOLD = Color3.fromRGB(255, 200, 60)
local CHAMPAGNE = Color3.fromRGB(255, 236, 190)

-- 판 크기 (기준 단위). 다음 행성 슬롯 판(760x520, 같은 가운데)이 다 덮는 크기
local W = 756
local H = 516
ResultsUi.Width = W
ResultsUi.Height = H

-- 위쪽: 거리
local DISTANCE_Y = 4
local DISTANCE_SIZE = 56
local DISTANCE_MIN_SIZE = 30
local DISTANCE_WIDTH = W - 2 * 176 -- 거리 글자가 들어갈 너비 (오른쪽 위 신기록 도장과 겹치지 않게)

-- 시상대: 단 아래 끝을 맞추고 가운데(영웅) 단이 더 높고 넓음
local PODIUM_BOTTOM = 414
local PODIUM_GAP = 10
local HERO_BLOCK = Vector2.new(236, 84)
local SIDE_BLOCK = Vector2.new(214, 68)
local HERO_AVATAR = 186
local SIDE_AVATAR = 152
local FEET_SINK = 20 -- 아바타 발이 단 뒤로 살짝 묻힘 (썸네일 아래 여백만큼. 아바타는 단 뒤에 그려서 떠 보이지 않게)
local NAME_MIN_SIZE = 12
local SHINE_EVERY = 3.2 -- 받은 사람 단을 빛 띠가 다시 훑는 간격(초)

-- 부품 후광 (아바타 칸 한 변 대비): 게임 속 후광처럼 왼쪽 어깨 → 머리 위 → 오른쪽 어깨. 자리 7개 중 가운데(맨 위)는 상 표
local HALO_CENTER = 0.40 -- 후광 가운데 높이 (아바타 칸 위에서)
local HALO_RADIUS = 0.53
local HALO_ICON = 0.23 -- 부품 그림 한 변
local HALO_MEDAL = 0.30 -- 상 표 한 변
local HALO_FROM = 194 -- 첫 자리(엔진) 각도: 화면 기준 0 = 오른쪽, 90 = 위 (0 보다 아래면 어깨 쪽)
local HALO_TO = -14
local HALO_SLOTS = 7
local MEDAL_SLOT = 4
local PART_SLOTS = { 1, 2, 3, 5, 6, 7 } -- 종류 차례 → 자리

-- 아래: 내 보상 칩
local CHIP_Y = 440
local CHIP_H = 52
local CHIP_GAP = 12
local CHIP_ICON = 32
local CHIP_TEXT = 26
local CHIP_MIN_TEXT = 16
local CHIP_SIDE = 24 -- 칩 줄이 판 가장자리에서 떨어지는 거리 (칩이 많으면 줄 전체를 줄여 이 안에)

-- 영웅 색종이: 아바타 가운데에서 위로 터져 나풀나풀 떨어짐 (기준 단위/초). 금·흰빛만 (Nick: 유치한 색 장식 싫음)
local CONFETTI_GRAVITY = 900
local CONFETTI_FALL = 220 -- 떨어지는 빠르기 한도 (공기 저항)
local CONFETTI_COLORS = { GOLD, C.Yellow, CHAMPAGNE, WHITE }

local AVATAR_URL = "rbxthumb://type=Avatar&id=%d&w=352&h=352"

-- 뽑기 슬롯 그림의 빛 조각 (Catalog.SlotArt, GachaSlot 과 같은 자리): Catalog.SlotSprites 에 적힌 자리·크기,
-- 그 표가 없으면 실루엣 칸(종류 × 모양 수) 바로 뒤에 이 차례로 한 칸씩
local SPRITE_ORDER = { Glow = 0, Star = 1, Rays = 2, Streak = 3 }

-- 시상 3종. order: 나오는 차례(0 부터), side: -1 왼쪽 · 0 가운데 · 1 오른쪽
type Spec = { key: string, title: string, color: Color3, order: number, side: number }
local SPECS: { Spec } = {
	{ key = "King", title = "미션왕", color = C.Cyan, order = 0, side = -1 },
	{ key = "Savior", title = "구원자", color = C.Pink, order = 1, side = 1 },
	{ key = "Hero", title = "영웅", color = C.Yellow, order = 2, side = 0 },
}
ResultsUi.Specs = SPECS

-- 부품 하나 (후광 자리로 날아와 앉음)
type HaloPart = {
	holder: Frame,
	scale: UIScale,
	glow: GuiObject?,
	glowAlpha: number,
	glint: GuiObject?,
	trail: GuiObject?,
	pop: GuiObject?,
	rarity: number,
	x: number,
	y: number,
	fromX: number,
	fromY: number,
	start: number, -- 날기 시작 (단이 나온 뒤 초)
	sounded: boolean,
}

type Podium = {
	spec: Spec,
	at: number, -- 나오는 시각 (판이 나온 뒤 초)
	winner: boolean,
	mine: boolean,
	x: number,
	centerY: number, -- 아바타 가운데 높이
	haloY: number, -- 후광 가운데 높이
	avatarSize: number,
	block: Frame,
	blockSize: Vector2,
	shine: Frame,
	title: TextLabel,
	name: TextLabel?,
	avatar: Frame,
	avatarScale: UIScale,
	image: ImageLabel?,
	silhouette: Frame,
	backGlow: GuiObject?,
	beam: GuiObject?,
	pillar: GuiObject?,
	ring: Frame?,
	ringStroke: UIStroke?,
	medal: Frame,
	medalScale: UIScale,
	medalGlow: GuiObject?,
	twinkle: GuiObject?,
	medalX: number,
	medalY: number,
	parts: { HaloPart },
	meTag: Frame?,
	meScale: UIScale?,
	sounded: boolean,
}

type Piece = { frame: Frame, x: number, y: number, vx: number, vy: number, rot: number, spin: number, sway: number, born: number }

type Mote = { sprite: GuiObject, x: number, y: number, speed: number, sway: number, size: number, phase: number }

type Chip = { frame: Frame, scale: UIScale, fit: number, at: number, label: TextLabel?, coins: number?, sounded: boolean }

type View = {
	prefix: string,
	km: number,
	record: boolean,
	counted: boolean,
	distance: TextLabel,
	distanceGlow: GuiObject?,
	stamp: Frame?,
	stampScale: UIScale?,
	stampSounded: boolean,
	floor: GuiObject?,
	podiums: { Podium },
	hero: Podium?,
	rays: { GuiObject },
	confetti: { Piece },
	confettiDone: boolean,
	motes: { Mote },
	rng: Random,
	chips: { Chip },
	spectator: TextLabel?,
	chipsSounded: boolean,
}

local panel: Frame
local panelScale: UIScale
local pending: any = nil -- 받은 정산 자료
local showAt = 0 -- 판을 보일 시각 (os.clock)
local shownAt = 0 -- 판이 처음 보인 시각 (os.clock)
local view: View? = nil -- 지금 판에 만든 것들

-- 빛 그림 세로 칸 = 종류 차례 (docs/parts/make_glow.py, HaloFx 와 같음)
local typeRow: { [string]: number } = {}
for index, info in ipairs(TYPES) do
	typeRow[info.Id] = index - 1
end

-- ------------------------------------------------------------ 도우미
local function clamp01(x: number): number
	return math.clamp(x, 0, 1)
end

local function easeOut(x: number): number
	local u = 1 - clamp01(x)
	return 1 - u * u * u
end

-- 살짝 넘쳤다가 돌아옴 (0 → 약 1.1 → 1)
local function easeBack(x: number): number
	local u = clamp01(x) - 1
	return 1 + 2.70158 * u * u * u + 1.70158 * u * u
end

-- 0 → 1 → 0 (한 번 번쩍)
local function blip(x: number): number
	if x <= 0 or x >= 1 then
		return 0
	end
	return math.sin(x * math.pi)
end

local function mix(a: Color3, b: Color3, t: number): Color3
	return a:Lerp(b, t)
end

local function rarityColor(rarity: number): Color3
	return Catalog.RarityColors[math.clamp(math.floor(rarity), 1, #Catalog.RarityColors)]
end

-- 아바타 전신 썸네일 주소. 진짜 계정이 아니면(UserId 0 이하) nil
function ResultsUi.avatarUrl(userId: any): string?
	if type(userId) ~= "number" or userId <= 0 then
		return nil
	end
	return string.format(AVATAR_URL, userId)
end

-- 글자가 width 안에 한 줄로 들어가는 가장 큰 크기: size 에서 2씩 줄여 minSize 까지.
-- TextScaled 와 UITextSizeConstraint 는 화면 전체를 줄이는 UIScale 아래에서 어떻게 되는지 문서로 확인되지
-- 않아 쓰지 않고, 글자 너비를 직접 잽니다 (너비는 글자 크기에 비례하므로 기준 단위 그대로 견줌).
local function textWidth(text: string, size: number): number
	local ok, bounds = pcall(function()
		return TextService:GetTextSize(text, size, Ui.Font, Vector2.new(100000, 1000))
	end)
	return if ok then bounds.X else #text * size * 0.55
end

-- 효과음. 시상식 새 소리(효과음 작업, Nick 12-10)가 Config.Sounds 에 있으면 그 소리, 아직 없으면 예전 소리
-- opts = { pitch = 높이 배율, volume = 크기 배율 } (그 소리를 틀 때만 씀)
local function cue(name: string, fallback: string, opts: { [string]: number }?)
	if (Config.Sounds :: any)[name] ~= nil then
		State.emit("Sound", name, opts)
	else
		State.emit("Sound", fallback)
	end
end

local function fitSize(text: string, size: number, width: number, minSize: number): number
	local fit = size
	while fit > minSize do
		if textWidth(text, fit) <= width then
			break
		end
		fit = math.max(fit - 2, minSize)
	end
	return fit
end
ResultsUi.fitSize = fitSize

-- 이름 첫 글자 (실루엣 머리에)
local function initialOf(name: string): string
	local ok, first = pcall(function(): string?
		for _, code in utf8.codes(name) do
			return utf8.char(code)
		end
		return nil
	end)
	if ok and first then
		return string.upper(first)
	end
	return "?"
end

local function circle(parent: Instance, name: string, props: { [string]: any }): Frame
	local frame = Ui.frame(parent, name, props)
	Ui.make("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = frame })
	return frame
end

local function gradient(parent: Instance, top: Color3, bottom: Color3)
	Ui.make("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new(top, bottom),
		Parent = parent,
	})
end

-- ------------------------------------------------------------ 빛 조각 (뽑기 슬롯 그림의 빛 칸)
local function hasArt(): boolean
	return type(Catalog.SlotArt) == "string" and Catalog.SlotArt ~= ""
end

local function spriteRect(kind: string): (Vector2, Vector2)
	local custom = (Catalog :: any).SlotSprites
	local rect = if type(custom) == "table" then custom[kind] else nil
	if type(rect) == "table" then
		return Vector2.new(rect[1], rect[2]), Vector2.new(rect[3], rect[3])
	end
	local tile = Catalog.SlotTile
	local index = #Config.Parts.Types * Catalog.Shapes + (SPRITE_ORDER[kind] or 0)
	return Vector2.new((index % Catalog.SlotGrid) * tile, math.floor(index / Catalog.SlotGrid) * tile), Vector2.new(tile, tile)
end

-- 빛 조각 하나 (가운데 기준, 처음엔 안 보임). 슬롯 그림이 없으면 Glow 만 둥근 판으로(옅게), 나머지는 없음(nil)
local function sprite(parent: Instance, name: string, kind: string, color: Color3, w: number, h: number, z: number): GuiObject?
	if hasArt() then
		local offset, size = spriteRect(kind)
		return Ui.make("ImageLabel", {
			Name = name,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(w, h),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Image = Catalog.SlotArt,
			ImageRectOffset = offset,
			ImageRectSize = size,
			ImageColor3 = color,
			ImageTransparency = 1,
			ZIndex = z,
			Parent = parent,
		})
	end
	if kind ~= "Glow" then
		return nil
	end
	local frame = circle(parent, name, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(w, h),
		BackgroundColor3 = color,
		BackgroundTransparency = 1,
		ZIndex = z,
	})
	frame:SetAttribute("Fade", 0.35) -- 번지는 그림이 없어 납작한 원이라 옅게
	return frame
end

-- 빛 조각의 진하기 (0 = 안 보임, 1 = 그림 그대로)
local function setAlpha(obj: GuiObject?, alpha: number)
	if obj == nil then
		return
	end
	local a = clamp01(alpha)
	obj.Visible = a > 0.002
	if obj:IsA("ImageLabel") then
		obj.ImageTransparency = 1 - a
	else
		local fade = obj:GetAttribute("Fade")
		obj.BackgroundTransparency = 1 - a * (if type(fade) == "number" then fade else 1)
	end
end

-- ------------------------------------------------------------ 상 표 (그림이 없으면 예전 도형: 왕관·과녁·하트)
local function crown(parent: Frame, color: Color3)
	local base = Ui.frame(parent, "Base", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.new(0.9, 0, 0.3, 0),
		BackgroundColor3 = color,
		BackgroundTransparency = 0,
		ZIndex = 3,
	})
	Ui.corner(base, 2)
	for i, spot in ipairs({ { 0.2, 0.42 }, { 0.5, 0.28 }, { 0.8, 0.42 } }) do
		local tip = Ui.frame(parent, "Tip" .. i, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(spot[1], spot[2]),
			Size = UDim2.fromScale(0.36, 0.42),
			Rotation = 45,
			BackgroundColor3 = color,
			BackgroundTransparency = 0,
			ZIndex = 3,
		})
		Ui.make("UIAspectRatioConstraint", { AspectRatio = 1, Parent = tip })
		Ui.corner(tip, 2)
	end
	Ui.stroke(base, Color3.fromRGB(120, 80, 0), 1.5, 0.2)
end

local function target(parent: Frame, color: Color3)
	local ring = circle(parent, "Ring", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.86, 0.86),
		BackgroundTransparency = 1,
		ZIndex = 3,
	})
	Ui.make("UIAspectRatioConstraint", { AspectRatio = 1, Parent = ring })
	Ui.stroke(ring, color, 3, 0)
	local dot = circle(parent, "Dot", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.32, 0.32),
		BackgroundColor3 = color,
		BackgroundTransparency = 0,
		ZIndex = 3,
	})
	Ui.make("UIAspectRatioConstraint", { AspectRatio = 1, Parent = dot })
end

-- 상 표 그림 (holder 를 꽉 채움). 받은 사람이 없으면 흐린 회색
local function medalArt(holder: Frame, spec: Spec, px: number, winner: boolean)
	local icon = UiIcons.make(holder, spec.key, px, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		ZIndex = 3,
	})
	if icon then
		if not winner then
			icon.ImageColor3 = Color3.fromRGB(70, 78, 100)
			icon.ImageTransparency = 0.35
		end
		return
	end
	local color = if winner then spec.color else C.Line
	if spec.key == "Hero" then
		crown(holder, color)
	elseif spec.key == "King" then
		target(holder, color)
	else
		local heart = Ui.heart(holder, math.floor(px * 0.6), color)
		heart.Position = UDim2.fromScale(0.5, 0.5)
		heart.ZIndex = 3
		for _, piece in ipairs(heart:GetChildren()) do
			if piece:IsA("GuiObject") then
				piece.ZIndex = 3
			end
		end
	end
end

-- ------------------------------------------------------------ 부품 그림 (후광과 같은 그림·빛)
local LAYERS = { "Metal", "Paint", "Light" } -- 부품 그림 층 (PartIcon 과 같은 차례: 금속 → 칠 → 빛)

-- 받은 사람의 그 종류 부품 (정산 자료 gear[i] = { r = 희귀도, l = 모양 Id }). 모양이 그 종류·희귀도가 아니면 그 희귀도의 첫 부품
local function variantOf(typeId: string, entry: any): (Catalog.Variant?, number)
	local rarity = 1
	if type(entry) == "table" and type(entry.r) == "number" and entry.r == entry.r then
		rarity = math.clamp(math.floor(entry.r), 1, #Catalog.RarityColors)
	end
	local variant = if type(entry) == "table" then Catalog.get(entry.l) else nil
	if variant and variant.Type == typeId and variant.Rarity == rarity then
		return variant, rarity
	end
	return Catalog.ofRarity(typeId, rarity)[1], rarity
end

-- 그림 3층 (금속·칠·빛, PartIcon 과 같은 칸·색). 그림 Id 가 없으면 도감 아이콘 칸 그대로
local function partArt(holder: Frame, variant: Catalog.Variant, px: number)
	local image = Catalog.IconImages[variant.Type]
	if image == nil or image == "" then
		local tile = PartIcon.make(holder, variant, px)
		tile.AnchorPoint = Vector2.new(0.5, 0.5)
		tile.Position = UDim2.fromScale(0.5, 0.5)
		tile.ZIndex = 3
		return
	end
	local paint = variant.Look
	local shape = math.clamp(math.floor(paint.Shape), 1, Catalog.Shapes)
	local tile = Catalog.IconTile
	local colors = {
		WHITE:Lerp(paint.Accent, 0.25), -- 금속: 장식 색을 조금
		paint.Main, -- 칠
		paint.Glow:Lerp(WHITE, 0.15), -- 빛: 조금 더 밝게
	}
	for layer = 1, 3 do
		local n = (shape - 1) * 3 + (layer - 1)
		Ui.make("ImageLabel", {
			Name = LAYERS[layer],
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Image = image,
			ImageRectOffset = Vector2.new((n % Catalog.IconGrid) * tile, math.floor(n / Catalog.IconGrid) * tile),
			ImageRectSize = Vector2.new(tile, tile),
			ImageColor3 = colors[layer],
			ZIndex = 2 + layer,
			Parent = holder,
		})
	end
end

-- 아이템 모양 빛 (희귀도 색). 일반은 후광엔 빛이 없지만 어두운 판에서 모양이 보이게 옅게.
-- 빛 그림이 없으면 둥근 빛 조각. 돌려주는 값: 빛, 다 나왔을 때 진하기
local function partGlow(holder: Frame, variant: Catalog.Variant, rarity: number): (GuiObject?, number)
	local look = HALO.Looks[rarity] or HALO.Looks[1]
	local size = HALO.GlowCanvas * (look.Glow or 1)
	local alpha = if look.Glow then 1 - look.GlowTransparency else 0.4
	local color = rarityColor(rarity)
	local image = HALO.GlowImage
	if type(image) == "string" and image ~= "" then
		local tile = HALO.GlowTile
		local shape = math.clamp(math.floor(variant.Look.Shape), 1, Catalog.Shapes)
		local glow = Ui.make("ImageLabel", {
			Name = "Glow",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(size, size),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Image = image,
			ImageRectOffset = Vector2.new((shape - 1) * tile, (typeRow[variant.Type] or 0) * tile),
			ImageRectSize = Vector2.new(tile, tile),
			ImageColor3 = color,
			ImageTransparency = 1,
			ZIndex = 1,
			Parent = holder,
		})
		return glow, alpha
	end
	local glow = sprite(holder, "Glow", "Glow", color, 1, 1, 1)
	if glow then
		glow.Position = UDim2.fromScale(0.5, 0.5)
		glow.Size = UDim2.fromScale(size * 1.3, size * 1.3)
	end
	return glow, alpha
end

-- ------------------------------------------------------------ 시상 내용
-- 받은 사람(없으면 nil), 이름
local function awardWinner(spec: Spec, common: any): (any, string)
	local info = if spec.key == "Hero" then common.hero elseif spec.key == "King" then common.king else common.savior
	if type(info) == "table" then
		return info, Lang.name(info.name)
	end
	return nil, ""
end

-- 후광 자리 k (1 ~ HALO_SLOTS) 의 판 좌표
local function slotPos(cx: number, cy: number, radius: number, k: number): (number, number)
	local angle = math.rad(HALO_FROM + (HALO_TO - HALO_FROM) * (k - 1) / (HALO_SLOTS - 1))
	return cx + math.cos(angle) * radius, cy - math.sin(angle) * radius
end

local function buildPart(p: any, index: number, entry: any, cx: number, cy: number, radius: number, px: number): HaloPart?
	local info = TYPES[index]
	local variant, rarity = variantOf(info.Id, entry)
	if variant == nil then
		return nil
	end
	local x, y = slotPos(cx, cy, radius, PART_SLOTS[index])
	local look = HALO.Looks[rarity] or HALO.Looks[1]
	-- 꼬리: 날아오는 길을 따라 늘어나는 빛 (밝은 끝이 앞)
	local trail = sprite(panel, "PartTrail", "Streak", mix(rarityColor(rarity), WHITE, 0.45), 10, px * 0.55, 5)
	local holder = Ui.frame(panel, "Part_" .. info.Id, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(px, px),
		ZIndex = 6,
		Visible = false,
	})
	holder:SetAttribute("Variant", variant.Id)
	holder:SetAttribute("Rarity", rarity)
	local scale = Ui.make("UIScale", { Scale = 0, Parent = holder })
	local glow, glowAlpha = partGlow(holder, variant, rarity)
	local glint = nil
	if look.Glint then
		glint = sprite(holder, "Glint", "Star", mix(WHITE, rarityColor(rarity), 0.25), px * look.Glint, px * look.Glint, 2)
		if glint then
			glint.Position = UDim2.fromScale(0.5, 0.5)
		end
	end
	partArt(holder, variant, px)
	-- 도착 반짝 (희귀도가 높을수록 크게)
	local pop = sprite(panel, "PartPop", if rarity >= Config.Parts.Tier.Mythic then "Rays" else "Star", mix(WHITE, rarityColor(rarity), 0.3), px, px, 7)
	if pop then
		pop.Position = UDim2.fromOffset(x, y)
	end
	return {
		holder = holder,
		scale = scale,
		glow = glow,
		glowAlpha = glowAlpha,
		glint = glint,
		trail = trail,
		pop = pop,
		rarity = rarity,
		x = x,
		y = y,
		fromX = cx,
		fromY = cy + radius * 0.25,
		start = R.PartsAt + (index - 1) * R.PartGap,
		sounded = false,
	}
end

local function buildPodium(spec: Spec, common: any): Podium
	local hero = spec.side == 0
	local winnerInfo, nameText = awardWinner(spec, common)
	local winner = winnerInfo ~= nil
	local mine = winner and winnerInfo.userId == player.UserId
	local size = if hero then HERO_BLOCK else SIDE_BLOCK
	local x = W / 2 + spec.side * ((HERO_BLOCK.X + SIDE_BLOCK.X) / 2 + PODIUM_GAP)
	local blockTop = PODIUM_BOTTOM - size.Y
	local avatarSize = if hero then HERO_AVATAR else SIDE_AVATAR
	local avatarTop = blockTop + FEET_SINK - avatarSize
	local centerY = avatarTop + avatarSize * 0.5
	local haloY = avatarTop + avatarSize * HALO_CENTER
	local radius = avatarSize * HALO_RADIUS
	local accent = if winner then spec.color else C.Line

	-- 위에서 내리는 빛 기둥 · 뒤 빛무리 (받은 사람이 있을 때). 빛은 모두 판 안에서 끝남 (판 밖 화면·위쪽 안내 띠를 덮지 않게)
	local beam, backGlow, pillar = nil, nil, nil
	if winner then
		beam = sprite(panel, "Beam", "Glow", mix(spec.color, WHITE, 0.35), avatarSize * 1.05, blockTop, 2)
		if beam then
			beam.Position = UDim2.fromOffset(x, blockTop * 0.5)
		end
		backGlow = sprite(panel, "Glow", "Glow", spec.color, avatarSize * 1.85, avatarSize * 1.85, 3)
		if backGlow then
			backGlow.Position = UDim2.fromOffset(x, haloY)
		end
		-- 단이 오를 때 위로 솟는 빛줄기 (꼬리 그림을 세워서: 밝은 끝이 위)
		pillar = sprite(panel, "Pillar", "Streak", mix(spec.color, WHITE, 0.5), blockTop - 8, avatarSize * 0.7, 7)
		if pillar then
			pillar.Rotation = -90
			pillar.Position = UDim2.fromOffset(x, blockTop * 0.5)
		end
	end

	-- 단: 위가 상 색으로 살짝 물든 판, 윗면에 상 색 띠, 안에 상 이름(작게)·받은 사람 이름
	local block = Ui.frame(panel, "Podium_" .. spec.key, {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromOffset(x, PODIUM_BOTTOM),
		Size = UDim2.fromOffset(size.X, size.Y),
		BackgroundColor3 = C.White,
		BackgroundTransparency = 0,
		ClipsDescendants = true,
		ZIndex = 5,
		Visible = false,
	})
	Ui.corner(block, 12)
	gradient(block, mix(C.PanelLight, accent, if winner then 0.26 else 0.05), mix(C.Panel, accent, if winner then 0.05 else 0))
	Ui.stroke(block, if mine then C.Pink else accent, if mine then 3 else 1.5, if mine then 0 elseif winner then 0.2 else 0.55)
	local band = Ui.frame(block, "Band", {
		Position = UDim2.fromOffset(12, 0),
		Size = UDim2.new(1, -24, 0, 3),
		BackgroundColor3 = accent,
		BackgroundTransparency = if winner then 0 else 0.4,
		ZIndex = 5,
	})
	Ui.corner(band, 2)
	-- 단이 다 오르면 한 번 훑고 지나가는 빛 띠 (판 밖은 잘림)
	local shine = Ui.frame(block, "Shine", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromOffset(-60, 0),
		Size = UDim2.new(0, 46, 1, 0),
		BackgroundColor3 = C.White,
		BackgroundTransparency = if winner then 0.55 else 1,
		ZIndex = 6,
	})
	Ui.make("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.5, 0),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Parent = shine,
	})
	-- 폰에서는 화면 전체가 0.5배쯤 줄어드므로 작은 글자도 16 이상
	local titleSize = if hero then 17 else 16
	local nameSize = if hero then 26 else 22
	local inner = size.X - 20
	local titleY = if hero then 12 else 9
	local title = Ui.label(block, "AwardTitle", Lang.t(spec.title, "award"), titleSize, {
		Position = UDim2.fromOffset(0, titleY),
		Size = UDim2.new(1, 0, 0, titleSize + 4),
		TextColor3 = if winner then spec.color else C.Line,
		TextTransparency = 1,
		TextStrokeTransparency = 1,
		ZIndex = 7,
	})
	local name = nil
	if winner then
		name = Ui.label(block, "AwardName", nameText, fitSize(nameText, nameSize, inner, NAME_MIN_SIZE), {
			Position = UDim2.fromOffset(10, titleY + titleSize + 6),
			Size = UDim2.fromOffset(inner, nameSize + 6),
			TextColor3 = C.Text,
			TextTransparency = 1,
			TextStrokeTransparency = 1,
			TextTruncate = Enum.TextTruncate.AtEnd, -- 가장 작게 해도 넘치면 끝을 줄임
			ZIndex = 7,
		})
	end

	-- 아바타: 발이 단 뒤에 살짝 묻혀 서고, 발 쪽을 축으로 커지며 단 뒤에서 솟아오름
	local avatar = Ui.frame(panel, "Avatar_" .. spec.key, {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromOffset(x, blockTop + FEET_SINK),
		Size = UDim2.fromOffset(avatarSize, avatarSize),
		ZIndex = 4, -- 빛무리(3) 위, 단(5) 뒤
		Visible = false,
	})
	local avatarScale = Ui.make("UIScale", { Scale = 0, Parent = avatar })
	-- 실루엣 (썸네일이 오기 전·못 불러올 때. 받은 사람이 없으면 흐린 물음표)
	local silhouette = Ui.frame(avatar, "Silhouette", { Size = UDim2.fromScale(1, 1), ZIndex = 6 })
	local tint = if winner then spec.color else C.Line
	local headPart = circle(silhouette, "Head", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.08),
		Size = UDim2.fromScale(0.32, 0.32),
		BackgroundColor3 = tint,
		BackgroundTransparency = if winner then 0.35 else 0.6,
		ZIndex = 6,
	})
	local body = Ui.frame(silhouette, "Body", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.43),
		Size = UDim2.fromScale(0.48, 0.5),
		BackgroundColor3 = tint,
		BackgroundTransparency = if winner then 0.35 else 0.6,
		ZIndex = 6,
	})
	Ui.make("UICorner", { CornerRadius = UDim.new(0.3, 0), Parent = body })
	Ui.label(headPart, "Initial", if winner then initialOf(nameText) else "?", math.floor(avatarSize * 0.2), {
		TextColor3 = if winner then C.White else C.Dim,
		ZIndex = 7,
	})
	local image: ImageLabel? = nil
	local url = if winner then ResultsUi.avatarUrl(winnerInfo.userId) else nil
	if url then
		image = Ui.make("ImageLabel", {
			Name = "AvatarImage",
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Size = UDim2.fromScale(1, 1),
			Image = url,
			ScaleType = Enum.ScaleType.Fit,
			ZIndex = 7,
			Parent = avatar,
		})
	end

	-- 상 표: 후광 맨 위 가운데 (받은 사람이 없으면 흐린 회색으로 빈 자리)
	local medalPx = math.floor(avatarSize * HALO_MEDAL + 0.5)
	local medalX, medalY = slotPos(x, haloY, radius, MEDAL_SLOT)
	local medalGlow = nil
	if winner then
		medalGlow = sprite(panel, "MedalGlow", "Glow", spec.color, medalPx * 2.4, medalPx * 2.4, 6)
		if medalGlow then
			medalGlow.Position = UDim2.fromOffset(medalX, medalY)
		end
	end
	local medal = Ui.frame(panel, "Badge_" .. spec.key, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(medalX, medalY),
		Size = UDim2.fromOffset(medalPx, medalPx),
		ZIndex = 8,
		Visible = false,
	})
	local medalScale = Ui.make("UIScale", { Scale = 0, Parent = medal })
	medalArt(medal, spec, medalPx, winner)
	-- 영웅 상 표 위에서 가끔 반짝이는 별
	local twinkle = nil
	if winner and hero then
		twinkle = sprite(panel, "Twinkle", "Star", WHITE, medalPx * 1.3, medalPx * 1.3, 9)
		if twinkle then
			twinkle.Position = UDim2.fromOffset(medalX + medalPx * 0.3, medalY - medalPx * 0.28)
		end
	end

	-- 장착 부품 6개 (받은 사람이 있고 정산 자료에 부품이 있을 때)
	local parts: { HaloPart } = {}
	local gear = if winner then winnerInfo.gear else nil
	if type(gear) == "table" then
		local px = math.floor(avatarSize * HALO_ICON + 0.5)
		for index = 1, #TYPES do
			local part = buildPart(nil, index, gear[index], x, haloY, radius, px)
			if part then
				table.insert(parts, part)
			end
		end
	end

	-- 번쩍 고리 (받은 사람이 나올 때 한 번 퍼짐)
	local ring, ringStroke = nil, nil
	if winner then
		ring = circle(panel, "FlashRing", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(x, haloY),
			Size = UDim2.fromOffset(40, 40),
			BackgroundTransparency = 1,
			ZIndex = 7,
			Visible = false,
		})
		ringStroke = Ui.stroke(ring :: Frame, mix(spec.color, WHITE, 0.3), if hero then 5 else 3, 0)
	end

	-- 내가 받은 상: 단 오른쪽 위 모서리에 분홍 '나' 딱지 (다른 화면의 내 칸 표시와 같은 색)
	local meTag, meScale = nil, nil
	if mine then
		meTag = Ui.frame(panel, "MeTag", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(x + size.X / 2 - 22, blockTop + 2),
			Size = UDim2.fromOffset(40, 24),
			BackgroundColor3 = C.Pink,
			BackgroundTransparency = 0,
			ZIndex = 9,
			Visible = false,
		})
		Ui.corner(meTag :: Frame, 12)
		Ui.stroke(meTag :: Frame, C.White, 2, 0)
		Ui.label(meTag :: Frame, "Text", Lang.t("나"), 16, { ZIndex = 10, TextStrokeTransparency = 1 })
		meScale = Ui.make("UIScale", { Scale = 0, Parent = meTag })
	end

	return {
		spec = spec,
		at = R.AwardAt + spec.order * R.AwardGap,
		winner = winner,
		mine = mine,
		x = x,
		centerY = centerY,
		haloY = haloY,
		avatarSize = avatarSize,
		block = block,
		blockSize = size,
		shine = shine,
		title = title,
		name = name,
		avatar = avatar,
		avatarScale = avatarScale,
		image = image,
		silhouette = silhouette,
		backGlow = backGlow,
		beam = beam,
		pillar = pillar,
		ring = ring,
		ringStroke = ringStroke,
		medal = medal,
		medalScale = medalScale,
		medalGlow = medalGlow,
		twinkle = twinkle,
		medalX = medalX,
		medalY = medalY,
		parts = parts,
		meTag = meTag,
		meScale = meScale,
		sounded = false,
	}
end

-- ------------------------------------------------------------ 내 보상 칩 (그림 + 숫자)
local function chipFrame(name: string, width: number, at: number, accent: Color3?): (Frame, UIScale)
	local frame = Ui.frame(panel, name, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(width, CHIP_H),
		BackgroundColor3 = C.PanelLight,
		BackgroundTransparency = 0.15,
		ZIndex = 9,
		Visible = false,
	})
	Ui.make("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = frame })
	gradient(frame, Color3.fromRGB(255, 255, 255), Color3.fromRGB(150, 150, 165))
	Ui.stroke(frame, accent or C.Line, 1.5, if accent then 0.35 else 0.5)
	local scale = Ui.make("UIScale", { Scale = 0, Parent = frame })
	return frame, scale
end

-- 그림 + 글자 칩 하나. 그림이 없으면 글자만
local function textChip(chips: { Chip }, name: string, icon: string, text: string, color: Color3, at: number, coins: number?): Chip
	local hasIcon = UiIcons.has(icon)
	-- 코인 칩은 숫자가 0 부터 끝 숫자까지 오름: 오르는 중의 숫자(예 +10,888)가 끝 숫자(+11,117)보다 넓을 수 있어서
	-- 같은 자릿수에서 가장 넓은 숫자 모양으로 재어 오르는 동안에도 칸을 넘지 않게
	local shape = if coins ~= nil then Ui.digitShape(text) else text
	local size = fitSize(shape, CHIP_TEXT, 220, CHIP_MIN_TEXT)
	size = math.min(size, Ui.fitText(shape, size, CHIP_MIN_TEXT, 220))
	local tw = math.ceil(textWidth(shape, size))
	local left = if hasIcon then 10 + CHIP_ICON + 8 else 18
	local width = left + tw + 18
	local frame, scale = chipFrame(name, width, at, nil)
	if hasIcon then
		UiIcons.make(frame, icon, CHIP_ICON, {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 10, 0.5, 0),
			ZIndex = 10,
		})
	end
	local label = Ui.label(frame, "Text", text, size, {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, left, 0.5, 0),
		Size = UDim2.fromOffset(tw + 4, CHIP_H),
		TextColor3 = color,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextStrokeTransparency = 0.5,
		ZIndex = 10,
	})
	local chip = { frame = frame, scale = scale, fit = 1, at = at, label = label, coins = coins, sounded = false }
	table.insert(chips, chip)
	return chip
end

-- 내가 받은 상 표만 (글자 없음)
local function medalChip(chips: { Chip }, spec: Spec, at: number)
	local frame, scale = chipFrame("Chip_" .. spec.key, CHIP_H, at, spec.color)
	local glow = sprite(frame, "Glow", "Glow", spec.color, CHIP_H * 1.6, CHIP_H * 1.6, 9)
	if glow then
		glow.Position = UDim2.fromScale(0.5, 0.5)
		setAlpha(glow, 0.45)
	end
	local holder = Ui.frame(frame, "Medal", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(CHIP_H - 10, CHIP_H - 10),
		ZIndex = 10,
	})
	medalArt(holder, spec, CHIP_H - 10, true)
	table.insert(chips, { frame = frame, scale = scale, fit = 1, at = at, label = nil, coins = nil, sounded = false })
end

local function buildChips(me: any, common: any): ({ Chip }, TextLabel?)
	local chips: { Chip } = {}
	if me == nil then
		local note = Ui.label(panel, "Spectator", Lang.t("관전했습니다. 다음 판에 탑승하면 보상을 받습니다."), 22, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(W / 2, CHIP_Y + CHIP_H / 2),
			Size = UDim2.fromOffset(W - 68, 30),
			TextColor3 = C.Dim,
			TextTransparency = 1,
			TextStrokeTransparency = 1,
			ZIndex = 9,
			Visible = false,
		})
		note.TextSize = fitSize(note.Text, 22, W - 68, 16)
		return chips, note
	end
	local at = R.MineAt
	for _, spec in ipairs({ SPECS[3], SPECS[1], SPECS[2] }) do -- 영웅 · 미션왕 · 구원자
		local won = (spec.key == "Hero" and me.isHero) or (spec.key == "King" and me.isKing) or (spec.key == "Savior" and me.isSavior)
		if won then
			medalChip(chips, spec, at)
			at += R.MineGap
		end
	end
	local coins = if type(me.coins) == "number" then me.coins else 0
	local coinChip = textChip(chips, "Chip_Coins", "Coin", "+" .. Fmt.comma(coins), C.Yellow, at, coins)
	-- 주말 이벤트 2배 판 (Nick 12-09, Config.WeekendEvent): 코인 칩 오른쪽 위에 작은 '×2'
	local boost = if type(common.eventBoost) == "number" then common.eventBoost else 1
	if boost > 1 then
		local tag = Ui.frame(coinChip.frame, "Boost", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(1, -6, 0, 4),
			Size = UDim2.fromOffset(40, 22),
			BackgroundColor3 = C.Yellow,
			BackgroundTransparency = 0,
			ZIndex = 11,
		})
		Ui.corner(tag, 11)
		Ui.label(tag, "Text", string.format("×%d", math.floor(boost + 0.5)), 16, {
			TextColor3 = Color3.fromRGB(70, 40, 0),
			TextStrokeTransparency = 1,
			ZIndex = 12,
		})
	end
	at += R.MineGap
	if type(me.tickets) == "number" and me.tickets > 0 then
		textChip(chips, "Chip_Tickets", "Ticket", "+" .. Fmt.comma(me.tickets), C.Cyan, at, nil)
		at += R.MineGap
	end
	if me.newBest then
		textChip(chips, "Chip_Best", "Trophy", Lang.t("최고 기록 갱신!"), C.Yellow, at, nil)
		at += R.MineGap
	end
	if me.afk then
		textChip(chips, "Chip_Afk", "", Lang.t("자리 비움: 코인 절반"), C.Dim, at, nil)
	end
	-- 가운데 맞춰 한 줄로. 칩이 많아(상 표 여럿 + 최고 기록 + 자리 비움 등) 판보다 넓으면 줄 전체를 같은 비율로 줄임
	local total = -CHIP_GAP
	for _, chip in ipairs(chips) do
		total += chip.frame.Size.X.Offset + CHIP_GAP
	end
	local fit = math.min(1, (W - 2 * CHIP_SIDE) / math.max(1, total))
	local left = (W - total * fit) / 2
	for _, chip in ipairs(chips) do
		local width = chip.frame.Size.X.Offset
		chip.frame.Position = UDim2.fromOffset(left + width * fit / 2, CHIP_Y + CHIP_H / 2)
		chip.fit = fit
		left += (width + CHIP_GAP) * fit
	end
	return chips, nil
end

-- ------------------------------------------------------------ 만들기
local function buildMotes(rng: Random): { Mote }
	local motes = {}
	for i = 1, R.Motes do
		local size = rng:NextNumber(5, 11)
		local color = if i % 3 == 0 then WHITE else CHAMPAGNE
		local spark = sprite(panel, "Mote", "Glow", color, size * 2.2, size * 2.2, 2)
		if spark then
			table.insert(motes, {
				sprite = spark,
				x = rng:NextNumber(30, W - 30),
				y = rng:NextNumber(90, PODIUM_BOTTOM),
				speed = rng:NextNumber(14, 30),
				sway = rng:NextNumber(6, 16),
				size = size,
				phase = rng:NextNumber(0, 6.28),
			})
		end
	end
	return motes
end

local function build(data: any): View
	panel:ClearAllChildren()
	local common = data.common
	local me = data.me
	local record = common.newServerBest == true
	local rng = Random.new(math.floor((tonumber(common.round) or 0) * 7919 + 17))

	Ui.corner(panel, 16)
	-- 판 바탕: 위가 살짝 밝은 남색. 서버 신기록이면 금색 테두리
	Ui.make("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(30, 34, 64)),
			ColorSequenceKeypoint.new(0.6, Color3.fromRGB(16, 19, 34)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(11, 13, 23)),
		}),
		Parent = panel,
	})
	Ui.stroke(panel, if record then C.Yellow else C.Line, 2, if record then 0 else 0.2)
	panelScale = Ui.make("UIScale", { Scale = 0.9, Parent = panel })

	-- 무대 바닥 빛 (단 아래로 넓게 퍼짐)
	local floor = sprite(panel, "Floor", "Glow", Color3.fromRGB(110, 130, 255), W * 0.98, 120, 1)
	if floor then
		floor.Position = UDim2.fromOffset(W / 2, PODIUM_BOTTOM + 4)
	end

	-- 위쪽: 거리 숫자 하나
	local prefix = if common.escaped then Lang.t("탈출 성공! ") else ""
	local final = prefix .. Fmt.km(common.km)
	local distanceGlow = sprite(panel, "DistanceGlow", "Glow", GOLD, 420, 72, 4)
	if distanceGlow then
		distanceGlow.Position = UDim2.fromOffset(W / 2, DISTANCE_Y + DISTANCE_SIZE / 2 + 4)
	end
	local distance = Ui.label(panel, "Distance", prefix .. Fmt.km(0), fitSize(final, DISTANCE_SIZE, DISTANCE_WIDTH, DISTANCE_MIN_SIZE), {
		Position = UDim2.fromOffset(0, DISTANCE_Y),
		Size = UDim2.new(1, 0, 0, DISTANCE_SIZE + 8),
		TextColor3 = C.Text,
		TextStrokeTransparency = 0.4,
		ZIndex = 5,
	})
	local stamp, stampScale = nil, nil
	if record then
		-- 서버 신기록 도장 (오른쪽 위, 거리 숫자가 다 오른 뒤 쾅)
		stamp = Ui.frame(panel, "RecordStamp", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(W - 98, 36),
			Size = UDim2.fromOffset(152, 38),
			BackgroundColor3 = Color3.fromRGB(52, 40, 12),
			BackgroundTransparency = 0.05,
			ZIndex = 8,
			Visible = false,
		})
		Ui.corner(stamp :: Frame, 19)
		Ui.stroke(stamp :: Frame, C.Yellow, 2, 0)
		local text = Lang.t("서버 신기록!")
		local stampLabel = Ui.label(stamp :: Frame, "Text", text, 18, {
			TextColor3 = C.Yellow,
			TextStrokeTransparency = 1,
			ZIndex = 9,
		})
		stampLabel.TextSize = Ui.fitAny(text, 18, 13, if UiIcons.has("Trophy") then 112 else 140)
		UiIcons.beside(stampLabel, "Trophy", 24, 4)
		stampScale = Ui.make("UIScale", { Scale = 1, Parent = stamp })
	end

	-- 시상대
	local podiums = {}
	local heroPodium: Podium? = nil
	for _, spec in ipairs(SPECS) do
		local podium = buildPodium(spec, common)
		table.insert(podiums, podium)
		if spec.key == "Hero" and podium.winner then
			heroPodium = podium
		end
	end
	-- 영웅 뒤 빛살 두 겹 (서로 반대로 천천히 돎)
	local rays = {}
	if heroPodium then
		local big = sprite(panel, "Ray", "Rays", GOLD, heroPodium.avatarSize * 2.5, heroPodium.avatarSize * 2.5, 2)
		local small = sprite(panel, "Ray", "Rays", CHAMPAGNE, heroPodium.avatarSize * 1.9, heroPodium.avatarSize * 1.9, 2)
		for _, ray in ipairs({ big, small }) do
			if ray then
				ray.Position = UDim2.fromOffset(heroPodium.x, heroPodium.haloY)
				table.insert(rays, ray)
			end
		end
	end

	local chips, spectator = buildChips(me, common)

	return {
		prefix = prefix,
		km = if type(common.km) == "number" then common.km else 0,
		record = record,
		counted = false,
		distance = distance,
		distanceGlow = distanceGlow,
		stamp = stamp,
		stampScale = stampScale,
		stampSounded = false,
		floor = floor,
		podiums = podiums,
		hero = heroPodium,
		rays = rays,
		confetti = {},
		confettiDone = false,
		motes = buildMotes(rng),
		rng = rng,
		chips = chips,
		spectator = spectator,
		chipsSounded = false,
	}
end

-- ------------------------------------------------------------ 움직임
local function spawnConfetti(v: View, x: number, y: number, t: number)
	for _ = 1, R.Confetti do
		local rng = v.rng
		local frame = Ui.frame(panel, "Confetti", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(x, y),
			Size = UDim2.fromOffset(rng:NextInteger(5, 8), rng:NextInteger(9, 13)),
			BackgroundColor3 = CONFETTI_COLORS[rng:NextInteger(1, #CONFETTI_COLORS)],
			BackgroundTransparency = 0,
			ZIndex = 8, -- 단·부품 앞, 내 보상 칩(9) 뒤
		})
		table.insert(v.confetti, {
			frame = frame,
			x = x,
			y = y,
			vx = rng:NextNumber(-320, 320),
			vy = rng:NextNumber(-480, -200),
			rot = rng:NextNumber(0, 360),
			spin = rng:NextNumber(-420, 420),
			sway = rng:NextNumber(0, 6.28),
			born = t,
		})
	end
end

local function updateConfetti(v: View, t: number, dt: number)
	local life = R.ConfettiSeconds
	for i = #v.confetti, 1, -1 do
		local piece = v.confetti[i]
		local age = t - piece.born
		if age >= life then
			piece.frame:Destroy()
			table.remove(v.confetti, i)
		else
			piece.vy = math.min(piece.vy + CONFETTI_GRAVITY * dt, CONFETTI_FALL)
			piece.vx *= math.max(0, 1 - 1.6 * dt)
			piece.x += (piece.vx + math.sin(age * 6 + piece.sway) * 40) * dt
			piece.y += piece.vy * dt
			piece.rot += piece.spin * dt
			piece.frame.Position = UDim2.fromOffset(piece.x, piece.y)
			piece.frame.Rotation = piece.rot
			piece.frame.BackgroundTransparency = clamp01((age - (life - 0.5)) / 0.5)
		end
	end
end

-- 부품 하나: 아바타 가운데에서 자리로 날아와(꼬리) 톡 앉고(반짝) 빛이 번짐. s = 단이 나온 뒤 초
local function animatePart(p: Podium, q: HaloPart, s: number, t: number)
	local u = (s - q.start) / R.PartFly
	q.holder.Visible = u >= 0
	if u < 0 then
		setAlpha(q.trail, 0)
		setAlpha(q.pop, 0)
		return
	end
	local e = easeOut(u)
	-- 살짝 바깥으로 휘어 날아옴
	local bow = math.sin(clamp01(u) * math.pi) * 14
	local dx, dy = q.x - p.x, q.y - p.haloY
	local len = math.max(1, math.sqrt(dx * dx + dy * dy))
	local px = q.fromX + (q.x - q.fromX) * e + dx / len * bow
	local py = q.fromY + (q.y - q.fromY) * e + dy / len * bow
	q.holder.Position = UDim2.fromOffset(px, py)
	q.scale.Scale = if u < 1 then 0.4 + 0.6 * e else 1 + 0.18 * blip((u - 1) * R.PartFly / 0.22)
	-- 꼬리: 출발점에서 지금 자리까지, 앉은 뒤 금방 사라짐
	local trail = q.trail
	if trail then
		local tx, ty = px - q.fromX, py - q.fromY
		local tl = math.sqrt(tx * tx + ty * ty)
		trail.Position = UDim2.fromOffset((px + q.fromX) / 2, (py + q.fromY) / 2)
		trail.Size = UDim2.fromOffset(math.max(4, tl), trail.Size.Y.Offset)
		trail.Rotation = math.deg(math.atan2(ty, tx))
		setAlpha(trail, 0.8 * (1 - clamp01((u - 0.7) / 0.6)))
	end
	-- 앉는 순간 반짝 (희귀도가 높을수록 크게·오래)
	local pop = q.pop
	if pop then
		local grade = 1 + (q.rarity - 1) / 2 -- 일곱 단계를 예전 네 단계 크기(일반 1 … 전설 4)로
		local life = 0.3 + 0.08 * grade
		local a = (s - q.start - R.PartFly) / life
		local px2 = q.holder.Size.X.Offset * (1 + 0.45 * grade) * (0.5 + easeOut(a))
		pop.Size = UDim2.fromOffset(px2, px2)
		pop.Rotation = t * 40
		setAlpha(pop, if a >= 0 and a < 1 then 1 - a else 0)
	end
	-- 아이템 모양 빛: 앉을 때 진하게 번쩍였다가 제 빛으로, 영웅·전설은 숨쉬듯
	local landed = clamp01((u - 0.8) / 0.4)
	local look = HALO.Looks[q.rarity] or HALO.Looks[1]
	local breathe = if look.Pulse then 1 + 0.12 * math.sin(t * 2 * math.pi / look.Pulse) else 1
	local flash = 0.6 * blip((s - q.start - R.PartFly) / 0.5)
	setAlpha(q.glow, (q.glowAlpha * landed + flash) * breathe)
	local glint = q.glint
	if glint then
		setAlpha(glint, landed * (0.75 + 0.25 * math.sin(t * 3.1)))
		glint.Rotation = t * 360 / HALO.GlintSpin
	end
	if u >= 1 and not q.sounded then
		q.sounded = true
		if q.rarity >= Config.Parts.Tier.Mythic then
			State.emit("Sound", "Combo")
		end
	end
end

local function animatePodium(v: View, p: Podium, t: number)
	local s = t - p.at
	local shown = s >= 0
	p.block.Visible = shown
	p.avatar.Visible = s >= 0.12
	p.medal.Visible = s >= 0.38
	if not shown then
		setAlpha(p.beam, 0)
		setAlpha(p.backGlow, 0)
		setAlpha(p.pillar, 0)
		setAlpha(p.medalGlow, 0)
		setAlpha(p.twinkle, 0)
		for _, q in ipairs(p.parts) do
			q.holder.Visible = false
			setAlpha(q.trail, 0)
			setAlpha(q.pop, 0)
		end
		if p.meTag then
			p.meTag.Visible = false
		end
		if p.ring then
			p.ring.Visible = false
		end
		return
	end
	if not p.sounded then
		p.sounded = true
		if p.winner then
			-- 영웅은 팡파르, 다른 단은 솟는 소리(차례마다 조금씩 높게, 내 상은 조금 크게)
			if p.spec.key == "Hero" then
				cue("Fanfare", "Combo")
			else
				cue("PodiumRise", if p.mine then "Combo" else "LevelUp", {
					pitch = 1 + 0.06 * p.spec.order,
					volume = if p.mine then 1.2 else 1,
				})
			end
		end
	end
	-- 단이 올라옴 (아래 끝 고정), 다 오르면 빛 띠가 훑고 지나감 (받은 사람 단은 SHINE_EVERY 초마다 다시)
	local size = p.blockSize
	p.block.Size = UDim2.fromOffset(size.X, math.max(1, math.floor(size.Y * easeBack(s / 0.32) + 0.5)))
	local since = s - 0.35
	if p.winner and since > SHINE_EVERY then
		since = (since - SHINE_EVERY) % SHINE_EVERY
	end
	local sweep = clamp01(since / 0.6)
	p.shine.Visible = since > 0 and sweep < 1
	p.shine.Position = UDim2.fromOffset(-60 + (size.X + 120) * sweep, 0)
	-- 상 이름·이름
	local textIn = clamp01((s - 0.3) / 0.3)
	p.title.TextTransparency = 1 - textIn
	p.title.TextStrokeTransparency = 1 - 0.5 * textIn
	if p.name then
		local nameIn = clamp01((s - 0.42) / 0.3)
		p.name.TextTransparency = 1 - nameIn
		p.name.TextStrokeTransparency = 1 - 0.5 * nameIn
	end
	-- 아바타가 발을 축으로 튀어나옴
	p.avatarScale.Scale = math.max(0, easeBack((s - 0.12) / 0.36))
	-- 빛: 위에서 내리는 기둥, 뒤 빛무리(숨쉬듯), 솟는 빛줄기(한 번)
	local glowIn = clamp01((s - 0.1) / 0.5)
	local breathe = 1 + 0.12 * math.sin(t * 2.4 + p.spec.order)
	setAlpha(p.beam, 0.22 * glowIn * breathe)
	setAlpha(p.backGlow, (if p.spec.side == 0 then 0.55 else 0.42) * glowIn * breathe)
	local pillar = p.pillar
	if pillar then
		local k = (s - 0.05) / 0.55
		setAlpha(pillar, 0.95 * blip(k))
		pillar.Size = UDim2.fromOffset(pillar.Size.X.Offset, p.avatarSize * (0.35 + 0.5 * easeOut(k)))
	end
	-- 번쩍 고리: 아바타가 튀어나올 때 한 번 퍼짐
	local ring, ringStroke = p.ring, p.ringStroke
	if ring and ringStroke then
		local r = (s - 0.1) / 0.5
		ring.Visible = r >= 0 and r < 1
		if ring.Visible then
			local d = 40 + p.avatarSize * (if p.spec.side == 0 then 1.5 else 1.1) * easeOut(r)
			ring.Size = UDim2.fromOffset(d, d)
			ringStroke.Transparency = clamp01(r)
		end
	end
	-- 상 표: 돌며 맨 위에 앉고 살짝 둥둥
	local m = (s - 0.38) / 0.34
	p.medalScale.Scale = math.max(0, easeBack(m))
	p.medal.Rotation = -90 * (1 - easeOut(m))
	local bob = math.sin(t * 2.2 + p.spec.order * 1.7) * 2.5
	p.medal.Position = UDim2.fromOffset(p.medalX, p.medalY + bob)
	local medalGlow = p.medalGlow
	if medalGlow then
		medalGlow.Position = UDim2.fromOffset(p.medalX, p.medalY + bob)
		setAlpha(medalGlow, 0.6 * clamp01(m) * breathe)
	end
	local twinkle = p.twinkle
	if twinkle then
		-- 상 표가 앉은 뒤 1.6초마다 한 번 반짝
		local k = ((s - 0.75) % 1.6) / 0.5
		setAlpha(twinkle, if s >= 0.75 then blip(k) else 0)
		twinkle.Rotation = t * 60
	end
	-- 부품
	for _, q in ipairs(p.parts) do
		animatePart(p, q, s, t)
	end
	-- '나' 딱지
	if p.meTag and p.meScale then
		local k = (s - 0.5) / 0.25
		p.meTag.Visible = k >= 0
		p.meScale.Scale = math.max(0, easeBack(k)) * (1 + 0.06 * math.sin(t * 5))
	end
	-- 썸네일이 오면 실루엣을 숨김
	local image = p.image
	if image and p.silhouette.Visible and image.IsLoaded then
		p.silhouette.Visible = false
	end
end

local function animateHero(v: View, t: number, dt: number)
	local p = v.hero
	if p == nil then
		return
	end
	local s = t - p.at
	-- 빛살 두 겹: 서로 반대로 천천히 돎
	local raysIn = clamp01((s - 0.1) / 0.6)
	for i, ray in ipairs(v.rays) do
		setAlpha(ray, (if i == 1 then 0.42 else 0.3) * raysIn)
		ray.Rotation = if i == 1 then t * 9 else -t * 6 + 15
	end
	-- 색종이: 한 번 터짐
	if not v.confettiDone and s >= 0.15 then
		v.confettiDone = true
		spawnConfetti(v, p.x, p.haloY, t)
	end
	updateConfetti(v, t, dt)
end

-- 떠오르는 금빛 먼지 (판이 나오고 조금 뒤부터, 단 위 무대에서 천천히)
local function animateMotes(v: View, t: number, dt: number)
	local fadeIn = clamp01((t - 0.6) / 1.2)
	for _, mote in ipairs(v.motes) do
		mote.y -= mote.speed * dt
		if mote.y < 80 then
			mote.y = PODIUM_BOTTOM - 10
			mote.x = v.rng:NextNumber(30, W - 30)
		end
		local x = mote.x + math.sin(t * 0.9 + mote.phase) * mote.sway
		mote.sprite.Position = UDim2.fromOffset(x, mote.y)
		-- 위로 갈수록 옅어지고 반짝반짝
		local height = clamp01((mote.y - 80) / 120)
		setAlpha(mote.sprite, fadeIn * height * (0.35 + 0.3 * math.sin(t * 3 + mote.phase * 2)))
	end
end

local function animate(v: View, t: number, dt: number)
	-- 판이 살짝 커지며 나타남
	panelScale.Scale = 0.9 + 0.1 * easeBack(t / 0.3)
	setAlpha(v.floor, 0.32 * clamp01(t / 0.6))

	-- 거리 숫자가 0 에서 올라가고, 다 오르면 뒤가 한 번 빛남
	if not v.counted then
		local u = clamp01(t / R.CountSeconds)
		v.distance.Text = v.prefix .. Fmt.km(v.km * easeOut(u))
		if u >= 1 then
			v.counted = true
			v.distance.Text = v.prefix .. Fmt.km(v.km)
			v.distance.TextColor3 = if v.record then C.Yellow else C.Text
		end
	end
	setAlpha(v.distanceGlow, (if v.record then 0.5 else 0.3) * blip((t - R.CountSeconds + 0.1) / 0.8))

	-- 서버 신기록 도장: 크게 찍혔다가 제자리로
	local stamp, stampScale = v.stamp, v.stampScale
	if stamp and stampScale then
		local s = t - R.CountSeconds
		stamp.Visible = s >= 0
		if s >= 0 then
			stampScale.Scale = 1 + 0.8 * (1 - easeOut(s / 0.3))
			if not v.stampSounded then
				v.stampSounded = true
				State.emit("Sound", "LevelUp")
			end
		end
	end

	animateMotes(v, t, dt)
	-- 시상대
	for _, podium in ipairs(v.podiums) do
		animatePodium(v, podium, t)
	end
	animateHero(v, t, dt)

	-- 내 보상 칩: 톡톡 튀어나오고 코인 숫자는 0 에서 올라감
	for _, chip in ipairs(v.chips) do
		local s = t - chip.at
		chip.frame.Visible = s >= 0
		chip.scale.Scale = chip.fit * math.max(0, easeBack(s / 0.3))
		if s >= 0 and not chip.sounded then
			chip.sounded = true
			if not v.chipsSounded then
				v.chipsSounded = true
				State.emit("Sound", "MissionSuccess")
			end
		end
		local coins = chip.coins
		if coins and chip.label then
			local u = clamp01((s - 0.1) / 0.9)
			chip.label.Text = "+" .. Fmt.comma(math.floor(coins * easeOut(u) + 0.5))
		end
	end
	local note = v.spectator
	if note then
		local s = t - R.MineAt
		local a = clamp01(s / 0.3)
		note.Visible = s >= 0
		note.TextTransparency = 1 - a
		note.TextStrokeTransparency = 1 - 0.4 * a
	end
end

-- 다음 행성 슬롯 판이 나와 있는지 (PlanetSlot.update 와 같은 조건)
local function slotShowing(): boolean
	local startAt = State.number("SlotStartAt")
	return startAt > 0
		and State.number("SlotStopAt") > startAt
		and State.text("NextPlanet") ~= ""
		and State.now() >= startAt - Config.PlanetSlot.Intro
end

local function clearConfetti()
	local v = view
	if v then
		for _, piece in ipairs(v.confetti) do
			piece.frame:Destroy()
		end
		v.confetti = {}
	end
end

-- ------------------------------------------------------------ 바깥에서 부름
function ResultsUi.update(dt: number)
	local data = pending
	if data == nil or State.phase() ~= "Results" then
		panel.Visible = false
		return
	end
	local clock = os.clock()
	if clock < showAt or slotShowing() then
		if panel.Visible then
			panel.Visible = false
			clearConfetti()
		end
		return
	end
	if view == nil then
		view = build(data)
		shownAt = clock
		State.emit("Sound", "MissionSuccess")
	end
	panel.Visible = true
	animate(view :: View, clock - shownAt, dt)
end

-- 정산 자료를 받음: ShowDelay 뒤에 판을 만들어 보임. 아바타 썸네일은 지금부터 미리 불러 둠
local function onResults(data: any)
	if type(data) ~= "table" or type(data.common) ~= "table" then
		return
	end
	clearConfetti()
	pending = data
	view = nil
	showAt = os.clock() + R.ShowDelay
	local urls = {}
	for _, key in ipairs({ "hero", "king", "savior" }) do
		local award = data.common[key]
		local url = if type(award) == "table" then ResultsUi.avatarUrl(award.userId) else nil
		if url then
			table.insert(urls, url)
		end
	end
	if #urls > 0 then
		task.spawn(function()
			pcall(function()
				ContentProvider:PreloadAsync(urls)
			end)
		end)
	end
end

function ResultsUi.init(root: Frame)
	panel = Ui.frame(root, "Results", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.53),
		Size = UDim2.fromOffset(W, H),
		BackgroundColor3 = C.White, -- 색은 UIGradient 가 정함
		BackgroundTransparency = 0.03,
		Visible = false,
	})
	panelScale = Ui.make("UIScale", { Scale = 1, Parent = panel })

	State.on("Results", onResults)
	State.on("Phase", function(phase: string)
		if phase ~= "Results" then
			clearConfetti()
			pending = nil
			view = nil
			panel.Visible = false
		end
	end)
end

-- 검사용
ResultsUi._internal = {
	view = function(): any
		return view
	end,
	shownAt = function(): number
		return shownAt
	end,
}

return ResultsUi
