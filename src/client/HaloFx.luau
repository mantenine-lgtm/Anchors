-- 희귀도 후광 연출 (Nick 11-28 구 → 12-09 "어깨 위에 보이는 아이템 희귀도를 아이템 이미지로 변경하고 주변 글로우 효과는
-- 아이템 형태대로"). 서버(RarityHalo)가 캐릭터·봇 머리 뒤에 띄운 작은 구(속성 PartType·Rarity·Look·Scale·Ghost)에 내 화면에서만:
--  · 부품 그림: 늘 카메라를 보는 판(BillboardGui "HaloIcon")에 부품 도감 아이콘과 같은 그림 3층(금속·칠·빛, Catalog.IconImages)을
--    같은 색으로 겹쳐 그림 (PartIcon). 그림을 붙인 구는 내 화면에서 숨김(LocalTransparencyModifier). 머리에 가리면 뒤에 숨음
--  · 아이템 모양 빛 (희귀 이상): 그림 뒤에 그 모양을 넓히고 흐린 흰 그림(Config.Halo.GlowImage, docs/parts/make_glow.py)을
--    희귀도 색으로 칠해 깜. 크기·진하기는 Config.Halo.Looks[].Glow·GlowTransparency. 빛 그림 Id 가 비어 있으면 둥근 판 여러 장
--  · 맥박 (영웅·전설): 빛이 숨쉬듯 커졌다 돌아옴 (주기 Looks[].Pulse, 전설이 더 빠름)
--  · 반짝 별 (전설): 그림 뒤에서 반짝이는 별이 천천히 돎 · 반짝이 (전설): 그림 둘레에서 반짝이 파티클이 튀어 나옴
-- 관전자(유령)는 옅은 그림만 (빛·맥박·별·반짝이 없음).
-- 폰 사양 (프로젝트 규칙): 그림은 IconRange 스터드 안의 카메라에서 가까운 구 MaxIcons 개까지 (나머지는 서버의 작은 구가
-- 희귀도 색 점으로 보임). 맥박·별 돌기는 그 그림에만 붙는 반복 트윈(엔진이 돌림, 매 프레임 스크립트 없음). 반짝이는
-- SparkleRange 스터드 안의 가까운 전설 구 MaxSparkles 개까지, 하나에 초당 SparkleRate 개. 0.5초마다 구를 훑어 새로 붙이고
-- 멀어진 것은 치웁니다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Catalog = require(Shared:WaitForChild("Catalog"))
local Config = require(Shared:WaitForChild("Config"))

local HaloFx = {}

local H = Config.Halo
local FOLDER = "RarityHalo" -- 서버 RarityHalo.FolderName
local ICON = "HaloIcon"
local SPARKLE = "HaloSparkle"
local GLINT_IMAGE = "rbxasset://textures/particles/sparkles_main.dds" -- 엔진 기본 반짝이 그림 (이미지 에셋 없음)
local SCAN = 0.5 -- 구를 다시 훑는 간격(초)
local WHITE = Color3.new(1, 1, 1)
local LAYERS = { "Metal", "Paint", "Light" } -- 부품 그림 층 (PartIcon 과 같은 차례: 금속 → 칠 → 빛)

type Candidate = { part: BasePart, distance: number, rarity: number }
type Icon = { gui: BillboardGui, key: string, glow: boolean, tweens: { Tween } }

local icons: { [BasePart]: Icon } = {}
local sparkles: { [BasePart]: ParticleEmitter } = {}
local random = Random.new()
local untilScan = 0

-- 빛 그림의 세로 칸 = 종류 차례 (make_glow.py)
local typeRow: { [string]: number } = {}
for index, info in ipairs(Config.Parts.Types) do
	typeRow[info.Id] = index - 1
end

local function rarityIndex(rarity: any): number
	local r = if type(rarity) == "number" and rarity == rarity then math.floor(rarity) else 1
	return math.clamp(r, 1, #H.Looks)
end

local function look(rarity: number): any
	return H.Looks[rarityIndex(rarity)]
end

local function rarityColor(rarity: number): Color3
	local colors = Config.Parts.RarityColors
	local rgb = colors[math.clamp(math.floor(rarity), 1, #colors)]
	return Color3.fromRGB(rgb[1], rgb[2], rgb[3])
end

-- 지금 화면의 모든 구 폴더 (사람 캐릭터 + 봇)
local function haloFolders(): { Instance }
	local out = {}
	for _, player in ipairs(Players:GetPlayers()) do
		local character = player.Character
		local folder = if character then character:FindFirstChild(FOLDER) else nil
		if folder then
			table.insert(out, folder)
		end
	end
	local rofly = Workspace:FindFirstChild("Rofly")
	local rocket = if rofly then rofly:FindFirstChild("Rocket") else nil
	local bots = if rocket then rocket:FindFirstChild("Bots") else nil
	if bots then
		for _, bot in ipairs(bots:GetChildren()) do
			local folder = bot:FindFirstChild(FOLDER)
			if folder then
				table.insert(out, folder)
			end
		end
	end
	return out
end

local function byDistance(a: Candidate, b: Candidate): boolean
	return a.distance < b.distance
end

local function forever(seconds: number, style: Enum.EasingStyle, reverses: boolean): TweenInfo
	return TweenInfo.new(seconds, style, Enum.EasingDirection.InOut, -1, reverses)
end

-- 그 구에 그릴 부품 (속성 Look. 없거나 종류가 다르면 그 희귀도의 첫 부품)
local function variantOf(orb: BasePart, rarity: number): Catalog.Variant?
	local typeId = orb:GetAttribute("PartType")
	local variant = Catalog.get(orb:GetAttribute("Look"))
	if variant and variant.Type == typeId then
		return variant
	end
	if type(typeId) == "string" then
		return Catalog.ofRarity(typeId, rarity)[1]
	end
	return nil
end

local function headScale(orb: BasePart): number
	local scale = orb:GetAttribute("Scale")
	return if type(scale) == "number" and scale > 0 then scale else 1
end

-- 그림이 있는 동안 작은 구(멀리서 보이는 점)를 내 화면에서 숨기고, 그림을 치우면 되돌림
local function hideOrb(orb: BasePart, hidden: boolean)
	orb.LocalTransparencyModifier = if hidden then 1 else 0
end

-- 판 가운데에 놓는 칸 (크기는 판 대비 비율)
local function centered(class: string, name: string, size: number, z: number): any
	local item = Instance.new(class)
	item.Name = name
	item.AnchorPoint = Vector2.new(0.5, 0.5)
	item.Position = UDim2.fromScale(0.5, 0.5)
	item.Size = UDim2.fromScale(size, size)
	item.BackgroundTransparency = 1
	item.BorderSizePixel = 0
	item.ZIndex = z
	return item
end

-- 아이템 모양 빛 (빛 그림이 없으면 둥근 판 여러 장)
local function glowLayer(variant: Catalog.Variant, rarity: number, size: number): GuiObject
	local l = look(rarity)
	local color = rarityColor(rarity)
	local image = H.GlowImage
	if type(image) == "string" and image ~= "" then
		local tile = H.GlowTile
		local shape = math.clamp(math.floor(variant.Look.Shape), 1, Catalog.Shapes)
		local glow = centered("ImageLabel", "Glow", size, 1)
		glow.Image = image
		glow.ImageRectOffset = Vector2.new((shape - 1) * tile, (typeRow[variant.Type] or 0) * tile)
		glow.ImageRectSize = Vector2.new(tile, tile)
		glow.ImageColor3 = color
		glow.ImageTransparency = l.GlowTransparency
		return glow
	end
	local holder = centered("Frame", "Glow", size, 1)
	for index, step in ipairs(H.GlowSteps) do
		local disc = centered("Frame", "Glow" .. index, step, 1)
		disc.BackgroundColor3 = color
		disc.BackgroundTransparency = 1 - (1 - l.GlowTransparency) * H.GlowDiscAlpha
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = disc
		disc.Parent = holder
	end
	return holder
end

-- 구 하나에 부품 그림 (+ 희귀 이상은 빛, 영웅·전설 맥박, 전설 별). 그림 Id 가 없으면 nil (작은 구 그대로)
local function startIcon(orb: BasePart, rarity: number, variant: Catalog.Variant, ghost: boolean, key: string): Icon?
	local image = Catalog.IconImages[variant.Type]
	if image == nil or image == "" then
		return nil
	end
	local l = look(rarity)
	local color = rarityColor(rarity)
	local studs = H.IconSize * headScale(orb)
	local glowSize = if not ghost and l.Glow then H.GlowCanvas * l.Glow else 0 -- 그림 칸 대비
	local pulse = if glowSize > 0 and l.Pulse then 1 + H.PulseScale else 1
	local glint = if not ghost and l.Glint then l.Glint else 0
	local canvas = math.max(1, glowSize * pulse, glint) -- 판 크기 (그림 칸 대비): 맥박으로 커진 빛·별까지 판 안에
	local gui = Instance.new("BillboardGui")
	gui.Name = ICON
	gui.Size = UDim2.new(studs * canvas, 0, studs * canvas, 0) -- 스터드
	gui.LightInfluence = 0
	gui.Brightness = H.IconBrightness
	gui.MaxDistance = H.IconRange
	local tweens: { Tween } = {}
	if glowSize > 0 then
		local glow = glowLayer(variant, rarity, glowSize / canvas)
		glow.Parent = gui
		if l.Pulse then
			local big = glowSize * pulse / canvas
			table.insert(tweens, TweenService:Create(glow, forever(l.Pulse / 2, Enum.EasingStyle.Sine, true), { Size = UDim2.fromScale(big, big) }))
		end
	end
	if glint > 0 then
		local star = centered("ImageLabel", "Glint", glint / canvas, 2)
		star.Image = GLINT_IMAGE
		star.ImageColor3 = WHITE:Lerp(color, 0.25)
		star.Rotation = random:NextNumber(0, 90)
		star.Parent = gui
		table.insert(tweens, TweenService:Create(star, forever(H.GlintSpin, Enum.EasingStyle.Linear, false), { Rotation = star.Rotation + 360 }))
	end
	-- 그림 3층: PartIcon 의 GPT 그림과 같은 칸·색 (금속 = 흰빛에 장식 색 조금, 칠 = Main, 빛 = Glow 를 조금 밝게)
	local paint = variant.Look
	local shape = math.clamp(math.floor(paint.Shape), 1, Catalog.Shapes)
	local tile = Catalog.IconTile
	local colors = { WHITE:Lerp(paint.Accent, 0.25), paint.Main, paint.Glow:Lerp(WHITE, 0.15) }
	for layer = 1, #LAYERS do
		local n = (shape - 1) * 3 + (layer - 1)
		local art = centered("ImageLabel", LAYERS[layer], 1 / canvas, 2 + layer)
		art.Image = image
		art.ImageRectOffset = Vector2.new((n % Catalog.IconGrid) * tile, math.floor(n / Catalog.IconGrid) * tile)
		art.ImageRectSize = Vector2.new(tile, tile)
		art.ImageColor3 = colors[layer]
		art.ImageTransparency = if ghost then H.GhostTransparency else 0
		art.Parent = gui
	end
	gui.Parent = orb
	hideOrb(orb, true)
	local icon: Icon = { gui = gui, key = key, glow = glowSize > 0, tweens = tweens }
	icons[orb] = icon
	-- 구마다 박자를 어긋나게 (한꺼번에 깜박이면 기계 같음)
	if #tweens > 0 then
		task.delay(random:NextNumber(0, (l.Pulse or 1) / 2), function()
			if icons[orb] == icon then
				for _, tween in ipairs(tweens) do
					tween:Play()
				end
			end
		end)
	end
	return icon
end

local function stopIcon(orb: BasePart)
	local icon = icons[orb]
	if icon then
		icons[orb] = nil
		for _, tween in ipairs(icon.tweens) do
			tween:Cancel()
		end
		icon.gui:Destroy()
		if orb.Parent then
			hideOrb(orb, false) -- 멀어지면 다시 작은 구(점)
		end
	end
end

local function startSparkle(orb: BasePart, color: Color3)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = SPARKLE
	local size = H.IconSize * headScale(orb) * 0.4
	emitter.Color = ColorSequence.new(WHITE, color)
	emitter.LightEmission = 1
	emitter.LightInfluence = 0
	emitter.Brightness = 3 -- 밝은 빛·하늘 앞에서도 또렷하게 (Studio 화면으로 맞춤)
	emitter.ZOffset = 1 -- 그림·빛 판에 가려지지 않게 카메라 쪽으로 당겨 그림
	-- 그림 가운데에서 태어날 때는 작고 옅게, 그림 밖으로 나가면서 커지고 또렷해짐 (Studio 화면: 처음부터 크면 전설 그림을 하얗게 덮음)
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, size * 0.2),
		NumberSequenceKeypoint.new(0.35, size * 1.5),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.75),
		NumberSequenceKeypoint.new(0.3, 0.1),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Lifetime = NumberRange.new(0.5, 0.9)
	emitter.Speed = NumberRange.new(size * 6, size * 11) -- 그림 밖까지 튀어 나감
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.RotSpeed = NumberRange.new(-120, 120)
	emitter.Drag = 3
	emitter.Rate = H.SparkleRate
	emitter.Parent = orb
	sparkles[orb] = emitter
end

local function stopSparkle(orb: BasePart)
	local emitter = sparkles[orb]
	if emitter then
		sparkles[orb] = nil
		emitter:Destroy()
	end
end

-- 한 번 훑기: 그림·반짝이를 붙일 구를 카메라에서 가까운 순서로 한도까지 고르고, 나머지는 치움
function HaloFx.scan()
	local camera = Workspace.CurrentCamera
	local eye = if camera then camera.CFrame.Position else Vector3.zero
	local iconWant: { Candidate } = {}
	local sparkleWant: { Candidate } = {}
	for _, folder in ipairs(haloFolders()) do
		for _, orb in ipairs(folder:GetChildren()) do
			local rarity = orb:GetAttribute("Rarity")
			if orb:IsA("BasePart") and type(rarity) == "number" then
				local distance = (orb.Position - eye).Magnitude
				if distance <= H.IconRange then
					table.insert(iconWant, { part = orb, distance = distance, rarity = rarityIndex(rarity) })
				end
				if look(rarity).Sparkle and orb:GetAttribute("Ghost") ~= true and distance <= H.SparkleRange then
					table.insert(sparkleWant, { part = orb, distance = distance, rarity = rarityIndex(rarity) })
				end
			end
		end
	end
	table.sort(iconWant, byDistance)
	table.sort(sparkleWant, byDistance)

	local keepIcon: { [BasePart]: boolean } = {}
	for i = 1, math.min(#iconWant, H.MaxIcons) do
		local c = iconWant[i]
		local orb = c.part
		local ghost = orb:GetAttribute("Ghost") == true
		local variant = variantOf(orb, c.rarity)
		if variant then
			-- 그림·희귀도·관전자·머리 크기·빛 그림이 같으면 그대로 둠 (모양을 바꾸면 속성 Look 이 바뀌어 새로 그림)
			local key = table.concat({ variant.Id, tostring(c.rarity), tostring(ghost), tostring(headScale(orb)), tostring(H.GlowImage) }, "|")
			local icon = icons[orb]
			if not icon or icon.key ~= key or icon.gui.Parent ~= orb then
				stopIcon(orb)
				icon = startIcon(orb, c.rarity, variant, ghost, key)
			end
			if icon then
				keepIcon[orb] = true
				-- 내 캐릭터의 구는 기본 카메라가 투명도를 되돌릴 때가 있음 (캐릭터에 파트가 새로 붙을 때)
				if orb.LocalTransparencyModifier < 1 then
					hideOrb(orb, true)
				end
			end
		end
	end
	for orb in pairs(icons) do
		if not keepIcon[orb] then
			stopIcon(orb)
		end
	end

	local keepSparkle: { [BasePart]: boolean } = {}
	for i = 1, math.min(#sparkleWant, H.MaxSparkles) do
		local c = sparkleWant[i]
		keepSparkle[c.part] = true
		if not sparkles[c.part] or sparkles[c.part].Parent ~= c.part then
			stopSparkle(c.part)
			startSparkle(c.part, rarityColor(c.rarity))
		end
	end
	for orb in pairs(sparkles) do
		if not keepSparkle[orb] then
			stopSparkle(orb)
		end
	end
end

-- 지금 붙은 그림·빛·움직이는 트윈·반짝이 수 (검사·디버그용)
function HaloFx.counts(): (number, number, number, number)
	local n, g, t, s = 0, 0, 0, 0
	for _, icon in pairs(icons) do
		n += 1
		if icon.glow then
			g += 1
		end
		t += #icon.tweens
	end
	for _ in pairs(sparkles) do
		s += 1
	end
	return n, g, t, s
end

function HaloFx.init() end

function HaloFx.update(dt: number)
	untilScan -= dt
	if untilScan > 0 then
		return
	end
	untilScan = SCAN
	HaloFx.scan()
end

return HaloFx
