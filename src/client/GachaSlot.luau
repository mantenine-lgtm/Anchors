-- 뽑기 슬롯 (Nick 12-09 "뽑기 화면 슬롯형태로 바꾸고 외곽선 하얀 까만 실루엣만 보이다가 얻게 되면 화려한 효과 주면서
-- 어떤 부품인지 보여줄것, 화려하게 부품이 등장할 수 있도록 해줘", "희귀도가 높을수록 더 큰 화려한 효과").
-- 뽑기 결과 화면(GachaUi 의 결과 판)이 슬롯머신: 1회는 큰 릴 하나(오른쪽 손잡이를 당기면 돎), 10회는 작은 릴 11개(6 + 5).
-- 릴에는 고른 종류의 부품 모양 5가지가 하얀 외곽선 · 까만 실루엣으로만 돌다가, 서버가 뽑은 부품 모양에서 하나씩 멈춤.
-- 멈추면 숨을 고르고(희귀할수록 길게: 외곽선이 레어도 색으로 물들고 뒤 빛이 커짐, 영웅 이상은 둘레가 어두워지고 실루엣이
-- 떨리며 빛이 빨려 듦) 번쩍 터지며 실루엣이 벗겨지고 색이 든 부품 그림이 튀어나옴. 레어도가 높을수록 효과가 큼:
--   빛 고리·반짝이·불똥 수, 뒤에 도는 빛살(희귀 1겹 · 영웅 진하게 · 전설 2겹 + 폭발 별), 색종이·화면 흔들림·번쩍임,
--   '영웅!'·'전설!' 띠 글자, 소리 (레어도별 수치는 아래 FX 표).
-- 그림은 한 장 (Catalog.SlotArt: 실루엣 30개 + 빛·별·빛살·불똥·폭발 별, docs/parts/make_slot_art.py). Id 가 비어 있으면
-- 실루엣은 부품 그림(Catalog.IconImages)의 금속 층을 까맣게(몸통) + 하얗게 네 번 어긋나게(외곽선) 겹쳐 그리고, 빛은 Frame 으로.
-- 폰 사양: 릴마다 실루엣 3장을 돌려 씀(가운데를 지나 아래로 나간 장은 위로 올려 모양만 바꿈), 효과 조각은 다 쓰면 지움,
-- 한꺼번에 떠 있는 터짐 조각은 POP_BUDGET 개까지(10회에 높은 레어도가 몰리면 뒤 칸 조각을 줄임), 어둠·띠 글자는 판에 하나씩.
-- 연출 중 화면을 누르면 바로 모두 멈추고 열림. 뽑기 창 왼쪽 칸에도 작은 릴 하나가 천천히 돎 (GachaSlot.idle).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Catalog = require(Shared:WaitForChild("Catalog"))
local Config = require(Shared:WaitForChild("Config"))
local Lang = require(Shared:WaitForChild("Lang"))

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
local REEL_COLOR = Color3.fromRGB(78, 86, 146) -- 릴 바탕 (까만 실루엣과 하얀 외곽선이 둘 다 잘 보이는 남보라)
local CELL_COLOR = Color3.fromRGB(26, 22, 46)
local CABINET_COLOR = Color3.fromRGB(46, 30, 84)
local BULB_WARM = Color3.fromRGB(255, 236, 200)
local ART_ORDER = { engine = 0, heat = 1, fuel = 2, sail = 3, nav = 4, core = 5 } -- 슬롯 그림 칸의 종류 차례
local SPRITE = { Glow = 30, Star = 31, Rays = 32, Streak = 33, Burst = 34 } -- 슬롯 그림의 빛 칸
local CONFETTI = { GOLD, C.Pink, C.Cyan, C.Green, WHITE }

-- 배치 (GachaUi 결과 판 900x610 안의 픽셀). 결과 판 위쪽 0~68 은 제목·개수, 아래 486~ 는 축하·지금 부품·확인 버튼
local BIG = {
	cabinet = { 250, 72, 400, 410 }, -- x, y, 너비, 높이
	cell = { 300, 136, 300, 330 },
	window = { 20, 14, 260, 200 }, -- 칸 안 릴 창
	shadow = 140, -- 실루엣 한 변
	pitch = 150, -- 릴에서 실루엣 사이 거리 (위아래 이웃이 조금 보임)
	icon = 150, -- 공개된 부품 그림
	speed = 12, -- 다 빨라졌을 때 1초에 지나가는 칸
	spacing = 25, -- 전구 간격
}
local TEN = {
	cabinet = { 20, 70, 860, 342 },
	cellW = 128,
	cellH = 150,
	gap = 12,
	perRow = 6,
	top = 84,
	window = { 8, 8, 112, 84 },
	shadow = 60,
	pitch = 66,
	icon = 72,
	speed = 16,
	spacing = 34,
}
local POOL = 3 -- 릴 하나에 돌려 쓰는 실루엣 수 (창 높이 + 실루엣 < 칸 거리 × 3 이라 창에 많아야 3장)

-- 시간 (초)
local SPIN_AT = 0.25 -- 판이 열리고 손잡이를 당긴 뒤 릴이 돌기 시작
local ACCEL = 0.25 -- 다 빨라질 때까지
local CRUISE = 0.6 -- 1회: 다 빨라진 뒤 멈추기 시작할 때까지
local CRUISE_TEN = 0.45 -- 10회: 첫 릴이 멈추기 시작할 때까지
local WAVE = 0.03 -- 10회: 릴마다 도는 시작을 이만큼 늦춤 (물결처럼)
local STAGGER = 0.16 -- 10회: 릴이 차례로 멈추기 시작하는 간격
local OVER = 0.1 -- 멈출 때 칸을 조금 지나쳤다가 돌아옴 (칸 단위)
local SETTLE = 0.16 -- 지나친 만큼 돌아오는 시간
local TICK_GAP = 0.05 -- 딸깍 소리의 최소 간격
local TICK_SPEED = 10 -- 이보다 느리게 돌 때 칸이 가운데를 지나면 딸깍
local FINISH = { 0.55, 0.6, 0.75, 0.9 } -- 마지막 공개 뒤 확인 버튼까지 (가장 높은 레어도별)
local SKIP_FINISH = 0.35
local POP_BUDGET = 200 -- 한꺼번에 떠 있는 터짐 조각(반짝이·불똥·색종이) 상한: 10회에 높은 레어도가 몰려도 폰에서 가볍게
local POP_LIFE = 1.4 -- 터짐 조각이 떠 있는 시간 (색종이가 가장 김)
local POP_MIN = 0.2 -- 상한에 걸려도 이만큼은 터짐
-- 레어도별 (일반 · 희귀 · 영웅 · 전설): 멈추는 데 걸리는 시간(희귀할수록 천천히 멈춤)과 멈춘 뒤 숨 고르는 시간
local DECEL = { 0.8, 1.0, 1.3, 1.7 }
local DECEL_TEN = { 0.45, 0.55, 0.8, 1.1 }
local HOLD = { 0.18, 0.35, 0.6, 0.9 }
local HOLD_TEN = { 0.05, 0.12, 0.3, 0.55 }
-- 공개 효과 (레어도가 높을수록 큼). rings 빛 고리 · sparks 반짝이 · streaks 불똥 · confetti 색종이 · twinkles 둘레에 반짝이는 별 ·
-- rays 뒤에 도는 빛살 겹 수 · burst 전설 폭발 별 · flash 판 전체 번쩍임 세기 · shake 흔들림(px) · dark 숨 고를 때 어두워지는 정도 ·
-- banner 띠 글자
local FX = {
	{ rings = 1, sparks = 10, streaks = 0, confetti = 0, twinkles = 0, rays = 0, burst = false, flash = 0, shake = 0, dark = 0 },
	{ rings = 2, sparks = 16, streaks = 6, confetti = 0, twinkles = 2, rays = 1, burst = false, flash = 0, shake = 0, dark = 0 },
	{ rings = 3, sparks = 24, streaks = 12, confetti = 22, twinkles = 4, rays = 1, burst = false, flash = 0.5, shake = 5, dark = 0.3, banner = true },
	{ rings = 4, sparks = 34, streaks = 18, confetti = 40, twinkles = 7, rays = 2, burst = true, flash = 0.85, shake = 10, dark = 0.55, banner = true },
}
local FX_TEN = {
	{ rings = 1, sparks = 4, streaks = 0, confetti = 0, twinkles = 0, rays = 0, burst = false, flash = 0, shake = 0, dark = 0 },
	{ rings = 1, sparks = 7, streaks = 3, confetti = 0, twinkles = 0, rays = 1, burst = false, flash = 0, shake = 0, dark = 0 },
	{ rings = 2, sparks = 11, streaks = 6, confetti = 10, twinkles = 2, rays = 1, burst = false, flash = 0, shake = 3, dark = 0 },
	{ rings = 3, sparks = 18, streaks = 10, confetti = 24, twinkles = 4, rays = 2, burst = true, flash = 0.6, shake = 7, dark = 0.35, banner = true },
}

-- 층 (결과 판의 자식끼리): 판 → 어둡게 → 뒤 빛 → 릴 칸(공개되면 결과 카드) → 앞 효과 → 띠 글자 → 건너뛰기 버튼
local Z_CABINET = 1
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

-- ------------------------------------------------------------ 작은 도구
local function dispose(obj: Instance, seconds: number)
	task.delay(seconds, function()
		if obj.Parent then
			obj:Destroy()
		end
	end)
end

-- 띠 글자 (영웅 · 전설)
local function bannerText(rarity: number): string
	return if rarity >= 4 then Lang.t("전설!") else Lang.t("영웅!")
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

local function tick()
	local now = os.clock()
	if now - lastTick >= TICK_GAP then
		lastTick = now
		State.emit("Sound", "Press")
	end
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
		Ui.make("ImageLabel", {
			Name = "Art",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Image = Catalog.SlotArt,
			ImageRectOffset = offset,
			ImageRectSize = size,
			ImageColor3 = WHITE,
			Parent = holder,
		})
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
		local offset, size = artRect(SPRITE[kind])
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

-- 서서히 사라지게 하고 지움 (그림·Frame·Frame 묶음 모두)
local function vanish(obj: GuiObject, seconds: number, after: number?)
	local function go()
		if not obj.Parent then
			return
		end
		if obj:IsA("ImageLabel") then
			Ui.tween(obj, seconds, { ImageTransparency = 1 })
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
local function flash(parent: Instance, x: number, y: number, w: number, h: number, opacity: number, life: number, z: number, corner: number?)
	local light = Ui.frame(parent, "Flash", {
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

-- '영웅!' · '전설!' 띠 글자: 왼쪽에서 쾅 들어와 잠깐 멈췄다가 오른쪽으로 빠짐
local function banner(show: any, text: string, color: Color3, y: number, big: boolean)
	local height = if big then 78 else 58
	local band = Ui.frame(show.layer, "Banner", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(-500, y),
		Size = UDim2.fromOffset(1000, height),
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
	local label = Ui.label(band, "BannerText", text, Ui.fitText(text, if big then 56 else 40, 24, 760), {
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

-- ------------------------------------------------------------ 슬롯머신 판
local function cabinet(show: any, spec: any, big: boolean)
	local x, y, w, h = spec.cabinet[1], spec.cabinet[2], spec.cabinet[3], spec.cabinet[4]
	local box = Ui.frame(show.layer, "Cabinet", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(x + w / 2, y + h / 2),
		Size = UDim2.fromOffset(w, h),
		BackgroundColor3 = CABINET_COLOR,
		BackgroundTransparency = 0,
		ZIndex = Z_CABINET,
	})
	Ui.corner(box, 18)
	Ui.stroke(box, GOLD, 3, 0)
	Ui.make("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new(WHITE, Color3.fromRGB(110, 105, 150)),
		Parent = box,
	})
	show.cabinet = box
	show.cabinetRect = spec.cabinet
	-- 위아래 전구 (돌 때는 빠르게 돌아가며 켜지고, 열리면 레어도 색으로 번쩍)
	local spacing = spec.spacing
	local count = math.floor((w - 28) / spacing) + 1
	local left = (w - (count - 1) * spacing) / 2
	for row = 0, 1 do
		for i = 0, count - 1 do
			local bulb = Ui.frame(box, "Bulb", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromOffset(left + i * spacing, if row == 0 then 9 else h - 9),
				Size = UDim2.fromOffset(9, 9),
				BackgroundColor3 = if i % 2 == 0 then GOLD else BULB_WARM,
				BackgroundTransparency = 0.65,
			})
			Ui.corner(bulb, 5)
			table.insert(show.bulbs, { frame = bulb, index = i + row * count, lit = false })
		end
	end
	if not big then
		return
	end
	-- 1회: 위 간판 '부품 슬롯'과 오른쪽 손잡이
	local sign = Ui.frame(box, "Sign", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 18),
		Size = UDim2.fromOffset(w - 100, 40),
		BackgroundColor3 = Color3.fromRGB(16, 10, 30),
		BackgroundTransparency = 0,
	})
	Ui.corner(sign, 10)
	show.signStroke = Ui.stroke(sign, GOLD, 2, 0.1)
	local signText = Lang.t("부품 슬롯")
	Ui.label(sign, "SignText", signText, Ui.fitText(signText, 26, 16, w - 120), {
		TextColor3 = GOLD,
		TextStrokeTransparency = 0.2,
	})
	local pivotY = y + 230
	local base = Ui.frame(show.layer, "LeverBase", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromOffset(x + w - 2, pivotY),
		Size = UDim2.fromOffset(24, 46),
		BackgroundColor3 = Color3.fromRGB(70, 56, 110),
		BackgroundTransparency = 0,
		ZIndex = Z_CABINET,
	})
	Ui.corner(base, 6)
	Ui.stroke(base, GOLD, 2, 0.3)
	-- 손잡이는 가운데(돌아가는 중심)가 받침 위에 오도록 두 배 길이 틀의 위쪽 절반에 그림
	local arm = Ui.frame(show.layer, "Lever", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(x + w + 16, pivotY),
		Size = UDim2.fromOffset(30, 220),
		ZIndex = Z_CABINET,
	})
	local rod = Ui.frame(arm, "Rod", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(0, 7, 0.5, -14),
		BackgroundColor3 = Color3.fromRGB(205, 205, 220),
		BackgroundTransparency = 0,
	})
	Ui.corner(rod, 3)
	local ball = Ui.frame(arm, "Ball", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.fromOffset(30, 30),
		BackgroundColor3 = C.Red,
		BackgroundTransparency = 0,
	})
	Ui.corner(ball, 15)
	show.lever = arm
end

-- 릴 칸 하나 (공개되면 그 자리에서 결과 카드가 됨)
local function makeReel(show: any, spec: any, big: boolean, result: any, x: number, y: number, w: number, h: number): any
	local variant = Catalog.get(result.id)
	local rarity = math.clamp(math.floor(tonumber(result.rarity) or 1), 1, #RARITY_NAMES)
	local typeId = if variant then variant.Type else show.typeId
	local cell = Ui.frame(show.layer, "Reel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(x + w / 2, y + h / 2),
		Size = UDim2.fromOffset(w, h),
		BackgroundColor3 = CELL_COLOR,
		BackgroundTransparency = 0,
		ZIndex = Z_CELL,
	})
	Ui.corner(cell, 12)
	local edge = Ui.stroke(cell, GOLD, 2, 0.25)
	local bump = Ui.make("UIScale", { Parent = cell })
	local wx, wy, ww, wh = spec.window[1], spec.window[2], spec.window[3], spec.window[4]
	local window = Ui.frame(cell, "Window", {
		Position = UDim2.fromOffset(wx, wy),
		Size = UDim2.fromOffset(ww, wh),
		BackgroundColor3 = REEL_COLOR,
		BackgroundTransparency = 0,
		ClipsDescendants = true,
		ZIndex = Z_CELL,
	})
	Ui.corner(window, 10)
	-- 위아래가 어두운 둥근 릴처럼 (UIGradient 는 바탕색에 곱해짐)
	Ui.make("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(60, 60, 60)),
			ColorSequenceKeypoint.new(0.5, WHITE),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(60, 60, 60)),
		}),
		Parent = window,
	})
	if big then
		-- 가운데 줄 표시 (양옆 금색 세모)
		for _, side in ipairs({ -1, 1 }) do
			Ui.frame(cell, "Payline", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromOffset(if side < 0 then wx - 2 else wx + ww + 2, wy + wh / 2),
				Size = UDim2.fromOffset(14, 14),
				Rotation = 45,
				BackgroundColor3 = GOLD,
				BackgroundTransparency = 0,
				ZIndex = Z_CELL + 1,
			})
		end
	end
	local items = {}
	for k = 1, POOL do
		local item = newShadow(window, typeId, 1, spec.shadow)
		item.Visible = false
		items[k] = item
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
		items = items,
		index = {}, -- 실루엣 장마다 지금 맡은 칸 번호
		shapes = {}, -- 칸 번호 → 모양
		typeId = typeId,
		result = result,
		variant = variant,
		rarity = rarity,
		big = big,
		width = ww,
		height = wh,
		shadow = spec.shadow,
		pitch = spec.pitch,
		speed = spec.speed,
		icon = spec.icon,
		center = Vector2.new(x + wx + ww / 2, y + wy + wh / 2), -- 결과 판 안에서 릴 창 가운데
		rect = { x, y, w, h },
		rarityLabel = rarityLabel,
		nameLabel = nameLabel,
		outcomeLabel = outcomeLabel,
		lastCenter = 0,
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

-- 실루엣을 릴 위치에 맞게 놓음 (빠를수록 위아래로 늘여 흐릿하게)
local function place(reel: any, offset: number, speed: number)
	local blur = math.clamp((speed - 5) / math.max(reel.speed - 5, 1), 0, 1)
	local px = reel.shadow
	local tall = px * (1 + 0.55 * blur)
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
		end
		item.Position = UDim2.fromOffset(reel.width / 2, reel.height / 2 + (offset - i) * reel.pitch)
		item.Size = UDim2.fromOffset(px, tall)
		item.Visible = true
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
	return (if show.ten then FX_TEN else FX)[math.clamp(rarity, 1, 4)]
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
	local room = math.max(POP_BUDGET - live, 0)
	local scale = if need > room then math.max(room / need, POP_MIN) else 1
	table.insert(show.pops, { at = now, count = math.ceil(need * scale) })
	return scale
end

-- ------------------------------------------------------------ 멈춤 → 숨 고르기 → 공개
local function land(show: any, reel: any, t: number, quick: boolean)
	reel.landed = true
	place(reel, reel.target, 0)
	reel.shadowItem = landedItem(reel)
	reel.revealAt = t + (if quick then 0 else (if show.ten then HOLD_TEN else HOLD)[reel.rarity])
	if quick then
		return
	end
	State.emit("Sound", "PartPlace")
	reel.bump.Scale = 1.04
	Ui.tween(reel.bump, 0.16, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	local rarity = reel.rarity
	local color = rarityColor(rarity)
	local hold = reel.revealAt - t
	if rarity >= 2 and reel.shadowItem then
		-- 외곽선이 레어도 색으로 물들고 뒤 빛이 커짐
		tintShadow(reel.shadowItem, color:Lerp(WHITE, 0.2))
		local glow = sprite(reel.window, "HoldGlow", "Glow", color, reel.height * 0.6, 0.35, 0)
		glow.Position = UDim2.fromScale(0.5, 0.5)
		glow.ZIndex = 0
		Ui.tween(glow, hold, { Size = UDim2.fromOffset(reel.height * 1.5, reel.height * 1.5) })
		reel.holdGlow = glow
	end
	local fx = fxOf(show, rarity)
	if fx.dark > 0 then
		-- 영웅 이상: 판이 어두워지고(릴 칸만 밝게) 실루엣이 떨리며 빛이 가운데로 빨려 듦.
		-- 어둠은 판에 하나 (10회에 여러 칸이 함께 숨 고르면 더 진한 쪽으로, 모두 열리면 걷힘)
		local shade = show.shade
		if shade == nil or shade.Parent == nil then
			local r = show.cabinetRect
			shade = Ui.frame(show.layer, "Darken", {
				Position = UDim2.fromOffset(r[1], r[2]),
				Size = UDim2.fromOffset(r[3], r[4]),
				BackgroundColor3 = INK,
				BackgroundTransparency = 1,
				ZIndex = Z_DARK,
			})
			Ui.corner(shade, 18)
			show.shade = shade
			show.shadeLevel = 0
		end
		if fx.dark > show.shadeLevel then
			show.shadeLevel = fx.dark
			Ui.tween(shade, hold * 0.8, { BackgroundTransparency = 1 - fx.dark })
		end
		show.shadeHolders += 1
		reel.shade = true
		reel.tremble = true
		local cx, cy = reel.center.X, reel.center.Y
		local count = if show.ten then 6 else 10
		for i = 1, count do
			local angle = i / count * math.pi * 2
			local star = sprite(show.layer, "Spark", "Star", if i % 2 == 0 then color else GOLD, if show.ten then 14 else 22, 1, Z_FRONT)
			local far = if show.ten then 120 else 230
			star.Position = UDim2.fromOffset(cx + math.cos(angle) * far, cy + math.sin(angle) * far)
			Ui.tween(star, hold, { Position = UDim2.fromOffset(cx, cy), Rotation = 180 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			vanish(star, 0.1, hold)
		end
		State.emit("Sound", "ItemUse")
	end
end

-- 공개 효과 (레어도가 높을수록 큼). quick 이면 작게 (건너뛰기)
local function burst(show: any, reel: any, quick: boolean)
	local rarity = reel.rarity
	local color = rarityColor(rarity)
	local fx = fxOf(show, rarity)
	local cx, cy = reel.center.X, reel.center.Y
	local size = if show.ten then 1 else 2.2 -- 효과 거리 배율
	local layer = show.layer
	local scale = if quick then 0.5 else 1
	local confettiCount = if quick then 0 else fx.confetti
	local room = popScale(show, math.floor(fx.sparks * scale) + math.floor(fx.streaks * scale) + confettiCount)
	scale *= room
	confettiCount = math.floor(confettiCount * room)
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
			show.shakeUntil = os.clock() + (if rarity >= 4 then 0.45 else 0.3)
			show.shakeAmp = fx.shake
		end
		if fx.flash > 0 then
			flash(layer, 0, 0, 900, 610, fx.flash, if rarity >= 4 then 0.55 else 0.4, Z_FRONT, 12)
		end
		if fx.banner and rarity > show.bannerRarity then -- 10회: 더 높은 레어도가 나올 때만 다시
			show.bannerRarity = rarity
			banner(show, bannerText(rarity), color, if show.ten then 40 else 104, not show.ten)
		end
	end
	-- 뒤에 남아 도는 빛살·빛 (확인을 누를 때까지)
	local w, h = reel.rect[3], reel.rect[4]
	local big = math.max(w, h)
	if rarity >= 2 then
		local glow = sprite(layer, "Glow", "Glow", color, big * (if show.ten then 1.5 else 1.7), 0.55, Z_BACK)
		glow.Position = UDim2.fromOffset(cx, cy)
		table.insert(show.spinners, { obj = glow, speed = 0, pulse = 0.5, base = 0.55, phase = rng:NextNumber(0, 6) })
	end
	for i = 1, fx.rays do
		local rays = sprite(layer, "Rays", "Rays", if i == 2 or rarity >= 4 then GOLD else color, big * (if show.ten then 1.45 else 1.9) * (if i == 2 then 1.15 else 1),
			if rarity >= 3 then 0.75 else 0.4, Z_BACK)
		rays.Position = UDim2.fromOffset(cx, cy)
		rays.Rotation = if i == 2 then 11.25 else 0
		table.insert(show.spinners, { obj = rays, speed = if i == 2 then -14 else 20 })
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
	reel.tremble = false
	local rarity = reel.rarity
	local color = rarityColor(rarity)
	local result = reel.result
	local variant = reel.variant
	local window = reel.window
	-- 실루엣이 커지며 벗겨지고, 창이 하얗게 번쩍
	for _, item in ipairs(reel.items) do
		if item ~= reel.shadowItem then
			item:Destroy()
		end
	end
	local shadow = reel.shadowItem
	if shadow then
		shadow.Position = UDim2.fromScale(0.5, 0.5)
		Ui.tween(shadow, 0.3, { Size = UDim2.fromOffset(reel.shadow * 1.35, reel.shadow * 1.35) })
		vanish(shadow, 0.28)
	end
	reel.items = {}
	if reel.holdGlow then
		vanish(reel.holdGlow, 0.5)
	end
	if reel.shade then
		reel.shade = false
		show.shadeHolders -= 1
		if show.shadeHolders <= 0 and show.shade then
			vanish(show.shade, 0.4)
			show.shade = nil
		end
	end
	flash(reel.cell, reel.window.Position.X.Offset, reel.window.Position.Y.Offset, reel.width, reel.height, 0.95, 0.45, Z_CELL + 3, 10)
	window.ClipsDescendants = false -- 튀어나오는 그림이 창보다 잠깐 커져도 잘리지 않게 (이제 릴은 없음)
	Ui.tween(window, 0.3, { BackgroundColor3 = color:Lerp(DARK, 0.45) })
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
	cell.BackgroundColor3 = color:Lerp(DARK, 0.8)
	reel.edge.Color = color
	reel.edge.Thickness = if rarity >= 3 then 3 else 2
	reel.edge.Transparency = 0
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
	if result.isNew then
		local tag = Ui.label(cell, "NewTag", Lang.t("도감 NEW"), if big then 16 else 11, {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -4, 0, 4),
			Size = UDim2.fromOffset(if big then 86 else 58, if big then 24 else 16),
			BackgroundColor3 = BuildUi.MineColor,
			BackgroundTransparency = 0,
			TextStrokeTransparency = 1,
			ZIndex = Z_CELL + 2,
		})
		Ui.corner(tag, 6)
	end
	burst(show, reel, quick)
	show.flashBulbs = os.clock() + 0.35
	show.bulbColor = if rarity >= (show.bulbRarity or 1) then color else show.bulbColor
	show.bulbRarity = math.max(show.bulbRarity or 1, rarity)
	if quick then
		return
	end
	-- 소리: 10회 일반은 멈출 때 딸깍만, 희귀부터 차임 (레어도가 높을수록 화려하게)
	if rarity >= 3 then
		State.emit("Sound", "Combo")
		if rarity >= 4 then
			State.emit("Sound", "MissionSuccess")
		end
	elseif rarity == 2 then
		State.emit("Sound", if show.ten then "MissionSuccess" else "Combo")
	elseif not show.ten then
		State.emit("Sound", "MissionSuccess")
	end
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

-- 화면을 누르면: 아직 안 멈춘 릴을 모두 그 칸에 세우고 한꺼번에 열기 (효과는 작게, 가장 높은 레어도로 한 번 크게)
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
		if fx.banner and bestReel.rarity > show.bannerRarity then
			show.bannerRarity = bestReel.rarity
			banner(show, bannerText(bestReel.rarity), color, if show.ten then 40 else 104, not show.ten)
		end
		State.emit("Sound", if bestReel.rarity >= 3 then "Combo" else "MissionSuccess")
	end
	show.finishAt = t + SKIP_FINISH
end

-- ------------------------------------------------------------ 연출 시작
-- layer: GachaUi 결과 판 (900x610). opts = { typeId, results, alive(), outcome(result, big) → (글자, 색), onDone() }
function GachaSlot.play(layer: Frame, opts: any)
	local results = if type(opts.results) == "table" then opts.results else {}
	local ten = #results > 1
	local show: any = {
		layer = layer,
		typeId = opts.typeId,
		ten = ten,
		alive = opts.alive,
		outcome = opts.outcome,
		onDone = opts.onDone,
		t0 = os.clock(),
		reels = {},
		bulbs = {},
		spinners = {}, -- 뒤에서 도는 빛살·반짝이는 별 (매 프레임)
		basePosition = layer.Position,
		shakeUntil = 0,
		shakeAmp = 0,
		flashBulbs = 0,
		finished = false,
		skipped = false,
		pops = {}, -- 최근에 만든 터짐 조각 { at, count } (POP_BUDGET)
		shade = nil, -- 숨 고를 때 판을 덮는 어둠 (하나)
		shadeLevel = 0,
		shadeHolders = 0,
		bannerRarity = 0, -- 띠 글자를 띄운 가장 높은 레어도
	}
	active = show
	local spec = if ten then TEN else BIG
	cabinet(show, spec, not ten)
	local best = 1
	if ten then
		local count = #results
		for index, result in ipairs(results) do
			local row = math.floor((index - 1) / TEN.perRow)
			local col = (index - 1) % TEN.perRow
			local inRow = math.min(TEN.perRow, count - row * TEN.perRow)
			local left = (900 - (inRow * TEN.cellW + (inRow - 1) * TEN.gap)) / 2
			local reel = makeReel(show, TEN, false, result, left + col * (TEN.cellW + TEN.gap), TEN.top + row * (TEN.cellH + TEN.gap), TEN.cellW, TEN.cellH)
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
	-- 판과 칸이 살짝 커지며 나타남, 1회는 손잡이를 당김
	local pop = Ui.make("UIScale", { Scale = 0.9, Parent = show.cabinet })
	Ui.tween(pop, 0.25, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	for _, reel in ipairs(show.reels) do
		reel.bump.Scale = 0.9
		Ui.tween(reel.bump, 0.25, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	end
	if show.lever then
		local lever = show.lever
		task.delay(0.06, function()
			if lever.Parent then
				Ui.tween(lever, 0.16, { Rotation = 150 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
				State.emit("Sound", "Press")
			end
		end)
		task.delay(0.26, function()
			if lever.Parent then
				Ui.tween(lever, 0.45, { Rotation = 0 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
			end
		end)
	end
	-- 처음 모습 (돌기 전)
	for _, reel in ipairs(show.reels) do
		place(reel, 0, 0)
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
	local spinning = false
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
					spinning = spinning or stage ~= "wait"
					local center = math.floor(offset + 0.5)
					if center ~= reel.lastCenter then
						reel.lastCenter = center
						if speed > 0 and speed < TICK_SPEED then
							tick()
						end
					end
				end
			end
			if reel.landed and not reel.revealed then
				if t >= reel.revealAt then
					reveal(show, reel, false)
				elseif reel.tremble and reel.shadowItem then
					reel.shadowItem.Position = UDim2.fromOffset(reel.width / 2 + rng:NextNumber(-2.5, 2.5), reel.height / 2 + rng:NextNumber(-2.5, 2.5))
				end
			end
		end
	end
	if allOpen and not show.finished then
		if show.finishAt == nil then
			show.finishAt = t + FINISH[show.best]
		elseif t >= show.finishAt then
			finish(show)
		end
	end
	-- 전구: 돌 때 빠르게 차례로, 열리는 순간 모두 번쩍, 다 열리면 레어도 색으로 천천히
	local flashing = now < show.flashBulbs
	local step = math.floor(t / (if spinning then 0.08 else 0.22))
	for _, bulb in ipairs(show.bulbs) do
		local lit = flashing or (bulb.index + step) % 3 == 0
		if lit ~= bulb.lit then
			bulb.lit = lit
			bulb.frame.BackgroundTransparency = if lit then 0 else 0.65
		end
		if show.bulbColor and bulb.color ~= show.bulbColor then
			bulb.color = show.bulbColor
			bulb.frame.BackgroundColor3 = if bulb.index % 2 == 0 then show.bulbColor else show.bulbColor:Lerp(WHITE, 0.5)
		end
	end
	-- 뒤 빛살은 돌고, 빛·별은 숨 쉬듯 밝아졌다 어두워짐
	for _, spin in ipairs(show.spinners) do
		local obj = spin.obj
		if obj.Parent then
			if spin.speed ~= 0 then
				obj.Rotation += spin.speed * dt
			end
			if spin.pulse then
				local wave = 0.5 + 0.5 * math.sin(now * (if spin.twinkle then 5 else 2.4) + spin.phase)
				setOpacity(obj, math.clamp(spin.base + (wave - 0.5) * spin.pulse, 0, 1))
			end
		end
	end
	-- 흔들림 (끝나면 제자리)
	if now < show.shakeUntil then
		local amp = show.shakeAmp * (show.shakeUntil - now) / 0.45
		local base = show.basePosition
		show.layer.Position = UDim2.new(base.X.Scale, base.X.Offset + rng:NextNumber(-amp, amp), base.Y.Scale, base.Y.Offset + rng:NextNumber(-amp, amp))
		show.shaking = true
	elseif show.shaking then
		show.shaking = false
		show.layer.Position = show.basePosition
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
			active = nil
		else
			stepShow(show, dt)
		end
	end
	if idleReel then
		stepIdle(idleReel, panelOpen == true)
	end
end

-- 뽑기 창의 작은 릴 (px 정사각형): 고른 종류 모양의 실루엣이 천천히 돎
function GachaSlot.idle(parent: Instance, px: number, typeId: string): Frame
	local window = Ui.frame(parent, "SlotWindow", {
		Size = UDim2.fromOffset(px, px),
		BackgroundColor3 = REEL_COLOR,
		BackgroundTransparency = 0,
		ClipsDescendants = true,
	})
	Ui.corner(window, 12)
	Ui.stroke(window, GOLD, 2, 0.15)
	Ui.make("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(60, 60, 60)),
			ColorSequenceKeypoint.new(0.5, WHITE),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(60, 60, 60)),
		}),
		Parent = window,
	})
	local shadowPx = math.floor(px * 0.74)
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
		shapes = {},
		typeId = typeId,
		width = px,
		height = px,
		shadow = shadowPx,
		pitch = math.floor(px * 0.9),
		speed = 1,
		offset = 0,
		stepFrom = 0,
		stepAt = -math.huge,
		nextStep = os.clock() + IDLE_GAP,
	}
	place(idleReel, 0, 0)
	return window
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
	place(reel, reel.offset, 0)
end

return GachaSlot
