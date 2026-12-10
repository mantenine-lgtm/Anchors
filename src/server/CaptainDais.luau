-- 선장 단상 (Nick 12-10 "선장으로 뽑히면 약간 높은 단상같은 조종석 패널에서 아래 움직이는 사람들을 보게끔 안에 모델링 수정할것,
-- 발사 이후에는 내려와서 같이 돌아다닐수도 있고 조종석에서 그대로 있을수도 있음"):
-- 선실 한가운데의 둥근 단상. 선장(탑승 자리 1번)은 판이 시작하면 단상 위 가운데(금빛 원)에 서서, 앞(+Z 외창 쪽)의
-- 둥근 조종 패널 너머로 선실을 내려다봅니다. 뒤(-Z)에 계단이 있고, 계단 위 문은 각 화면(client/DaisFx)이 만듭니다:
-- 발사 전에는 선장도 단상 위에 머물고, 발사 뒤에는 선장 화면에서만 문이 열려 내려가 같이 돌아다니거나 그대로 있을 수 있음.
-- 다른 사람은 올라오지 못함 (뛰어 올라와도 서버 Seating 이 자기 탑승 자리로 되돌림).
--
-- 폰 사양: 파트 21개(몸통·금빛 테두리·선장 자리 원·계단 3·조종 책상 3·화면 3·발사 버튼·난간 기둥 4·가로대 4)와 빛 1개.
-- 투명한 파트 없음. 창밖 행성이 가리지 않게 낮게 (윗면이 바닥에서 4, 조종 패널·난간은 그 위로 약 3).
-- 선장이 탄 판(조립~정산)에는 테두리·자리 원이 금빛 네온으로 빛나고 빛이 켜짐 (setLit). 판이 없으면 어둡게.
-- 난간·계단 문은 강철색 (금빛으로 두르면 우리처럼 보여서)
-- 이름 계약 (DaisFx·검사가 이름으로 찾음): 모델 CaptainDais, DaisBody·DaisTrim·DaisMark·DaisStep·DaisConsole·DaisScreen·
-- DaisLaunchButton·DaisPost·DaisRail, 빛 DaisLight (가운데 화면 안). 가운데 조종 책상에는 속성 Center = true

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Cabin = require(Shared:WaitForChild("Cabin"))
local Config = require(Shared:WaitForChild("Config"))

local W = Config.World
local D = Cabin.Dais

local CaptainDais = {}

local BODY = Color3.fromRGB(58, 63, 74) -- 단상 몸통·계단: 선실 바닥보다 조금 밝은 어두운 강철
local DESK = Color3.fromRGB(44, 49, 60) -- 조종 책상
local POST = Color3.fromRGB(92, 98, 110) -- 난간 기둥
local RAIL = Color3.fromRGB(128, 134, 148) -- 난간 가로대 (밝은 강철. 각 화면의 계단 문 가로대도 같은 색)
local GOLD = Color3.fromRGB(255, 196, 64) -- 선장 금빛 (빛날 때)
local GOLD_DIM = Color3.fromRGB(104, 84, 44) -- 판이 없을 때 (빛 안 남)
local SCREEN_SIDE = Color3.fromRGB(70, 220, 255) -- 옆 화면 (UI 청록)
local SCREEN_CENTER = Color3.fromRGB(255, 160, 60) -- 가운데 화면 (주황)
local BUTTON = Color3.fromRGB(255, 64, 52) -- 발사 버튼
local LIGHT = Color3.fromRGB(255, 226, 170)
local LIGHT_BRIGHTNESS = 1.1

local model: Model? = nil
local glowing: { BasePart } = {} -- 선장이 있을 때 금빛으로 빛나는 파트 (테두리·자리 원)
local light: PointLight? = nil
local lit: boolean? = nil

local function block(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material, solid: boolean): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = solid
	p.CanQuery = solid
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = material
	p.Color = color
	p.Size = size
	p.CFrame = cframe
	p.Parent = parent
	return p
end

-- 세로로 선 원기둥 (y0 ~ y1)
local function disc(parent: Instance, name: string, radius: number, y0: number, y1: number, color: Color3, material: Enum.Material, solid: boolean): Part
	local p = block(parent, name, Vector3.new(y1 - y0, radius * 2, radius * 2), CFrame.new(0, (y0 + y1) / 2, 0) * CFrame.Angles(0, 0, math.rad(90)), color, material, solid)
	p.Shape = Enum.PartType.Cylinder
	return p
end

-- 단상 둘레를 따라 놓는 파트의 자리: angleDeg 방향으로 radius, 높이 y. 파트의 +Z 가 바깥을 향함
local function around(angleDeg: number, radius: number, y: number): CFrame
	return CFrame.new(Cabin.daisPoint(angleDeg, radius, y)) * CFrame.Angles(0, math.rad(angleDeg), 0)
end

-- 선실 모델(로켓) 안에 단상을 만듦. 돌려줌: 단상 모델
function CaptainDais.build(parent: Instance): Model
	local dais = Instance.new("Model")
	dais.Name = "CaptainDais"
	table.clear(glowing)

	local floorY = W.CabinFloorY
	local deckY = Cabin.daisTopY() + D.Deck -- 보이는 윗면 (서는 곳)
	local radius = W.DaisRadius
	local railRadius = radius - D.RailInset

	-- 몸통: 바닥 판 속에서부터 윗면까지 (윗면은 미끄럼 방지 철판)
	local body = disc(dais, "DaisBody", radius, floorY - 0.4, deckY, BODY, Enum.Material.DiamondPlate, true)
	dais.PrimaryPart = body
	-- 금빛 테두리: 윗면 바로 아래 둘레로 살짝 튀어나온 띠 (위에서 보면 가는 금빛 고리)
	table.insert(glowing, disc(dais, "DaisTrim", radius + 0.25, deckY - 0.55, deckY - 0.15, GOLD, Enum.Material.Neon, false))
	-- 선장 자리: 가운데 금빛 원 (선장이 서는 곳)
	table.insert(glowing, disc(dais, "DaisMark", 1.7, deckY, deckY + 0.1, GOLD, Enum.Material.Neon, false))

	-- 계단 (-Z, 4단: 셋은 파트, 마지막 단은 단상 윗면). 맨 위 단은 단상 몸통 속까지 들어가 틈이 없게
	local rise = W.DaisHeight / 4
	local edge = math.sqrt(radius * radius - (D.StairWidth / 2) ^ 2) - 0.4 -- 계단 양끝에서 몸통 가장자리 안쪽
	local outer = radius
	for step = 3, 1, -1 do
		local top = floorY + 0.2 + rise * step
		local from = if step == 3 then edge else outer
		local to = radius + D.StairRun * (4 - step)
		block(dais, "DaisStep", Vector3.new(D.StairWidth, top - (floorY - 0.4), to - from), CFrame.new(0, (top + floorY - 0.4) / 2, -(from + to) / 2), BODY, Enum.Material.DiamondPlate, true)
		outer = to
	end

	-- 조종 패널 (+Z): 둥글게 놓은 책상 3개와 그 위에 선장 쪽으로 기운 화면. 가운데 화면에 발사 버튼
	local deskDepth = 1.4
	local deskHeight = 2.9
	local deskRadius = railRadius - deskDepth / 2
	local deskHalf = D.ConsoleHalfDeg / 3 -- 책상 하나가 덮는 각도의 절반
	local deskWidth = 2 * railRadius * math.tan(math.rad(deskHalf)) + 0.1
	for i = -1, 1 do
		local angle = i * deskHalf * 2
		local desk = block(dais, "DaisConsole", Vector3.new(deskWidth, deskHeight, deskDepth), around(angle, deskRadius, deckY + deskHeight / 2), DESK, Enum.Material.Metal, true)
		-- 화면: 바깥쪽 가장자리가 높고 선장 쪽이 낮게 30도 기움
		local screen = block(dais, "DaisScreen", Vector3.new(deskWidth - 0.4, 0.16, deskDepth - 0.15), desk.CFrame * CFrame.new(0, deskHeight / 2 + 0.36, 0) * CFrame.Angles(math.rad(-30), 0, 0), if i == 0 then SCREEN_CENTER else SCREEN_SIDE, Enum.Material.Neon, false)
		if i == 0 then
			desk:SetAttribute("Center", true)
			local button = block(dais, "DaisLaunchButton", Vector3.new(0.3, 0.9, 0.9), screen.CFrame * CFrame.new(0, 0.2, 0) * CFrame.Angles(0, 0, math.rad(90)), BUTTON, Enum.Material.Neon, false)
			button.Shape = Enum.PartType.Cylinder
			local created = Instance.new("PointLight")
			created.Name = "DaisLight"
			created.Color = LIGHT
			created.Range = 10
			created.Brightness = LIGHT_BRIGHTNESS
			created.Shadows = false
			created.Parent = screen
			light = created
		end
	end

	-- 난간: 조종 패널 양끝에서 계단 문까지 양옆으로 (기둥 2개 + 강철 가로대 2개씩). 계단 위(문 자리)는 비움
	local railTop = deckY + D.RailHeight
	local fromDeg, toDeg = D.ConsoleHalfDeg, 180 - D.GateHalfDeg
	local midDeg = (fromDeg + toDeg) / 2
	for _, side in ipairs({ 1, -1 }) do
		for _, angle in ipairs({ midDeg, toDeg }) do
			block(dais, "DaisPost", Vector3.new(0.45, D.RailHeight, 0.45), around(side * angle, railRadius, deckY + D.RailHeight / 2), POST, Enum.Material.Metal, true)
		end
		for _, span in ipairs({ { fromDeg, midDeg }, { midDeg, toDeg } }) do
			local a0, a1 = span[1], span[2]
			local half = (a1 - a0) / 2
			local chord = 2 * railRadius * math.sin(math.rad(half))
			block(dais, "DaisRail", Vector3.new(chord + 0.3, 0.35, 0.35), around(side * (a0 + half), railRadius * math.cos(math.rad(half)), railTop - 0.2), RAIL, Enum.Material.Metal, true)
		end
	end

	dais.Parent = parent
	model = dais
	lit = nil
	CaptainDais.setLit(false)
	return dais
end

-- 선장이 탄 판이면 금빛으로 빛나게 (테두리·자리 원 네온 + 빛), 아니면 어둡게
function CaptainDais.setLit(on: boolean)
	if lit == on or model == nil then
		return
	end
	lit = on
	for _, part in ipairs(glowing) do
		part.Material = if on then Enum.Material.Neon else Enum.Material.SmoothPlastic
		part.Color = if on then GOLD else GOLD_DIM
	end
	if light then
		-- 켜고 끄기는 밝기로 (Enabled 는 엔딩이 로켓을 숨겼다 되돌릴 때 각 화면에서 바꾸므로 건드리지 않음)
		light.Brightness = if on then LIGHT_BRIGHTNESS else 0
	end
	if model then
		model:SetAttribute("Lit", on)
	end
end

function CaptainDais.model(): Model?
	return model
end

return CaptainDais
