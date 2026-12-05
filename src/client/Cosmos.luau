-- 우주 풍경 (Nick 12-05): 대기권(100 km)을 벗어난 뒤 선실 외창 너머와 바깥 시점에 보이는 것.
-- 로켓은 원점에 서 있으므로 풍경 쪽을 움직입니다. 외창 너머로 보이는 것과 바깥 시점에서 보이는 것은 같은 물체입니다.
--  · 먼 배경(늘 같은 자리): 성운 세 무더기, 나선 은하, 반짝이는 별. 대기권을 벗어나며 서서히 나타남
--  · 구역(거리마다 바뀜, 표는 shared/SpaceZones.luau): 고철 → 정거장 → 오로라 → 얼음·혜성 → 달 → 소행성대·고리 행성 → 깊은 우주.
--    구역마다 다른 물체가 별빛 줄기보다 천천히 아래로 떠내려감 (고철, 위성, 빛 알갱이, 얼음, 바위, 수정)
--  · 큰 천체: 정해진 거리에서 나타나 커지며 지나감 (버려진 정거장, 오로라 장막, 혜성, 달, 고리 행성)
--  · 안정권(폭발권 밖에 다가가는 구간): 위에서 빛의 막이 내려오고 빛 알갱이가 떠다님.
--    탈출하면 그 막을 뚫고 올라온 것이라, 막은 발아래 빛의 바다가 되어 잔물결이 퍼지고 새벽별이 뜸
-- 하늘빛(선실·선체에 닿는 빛)과 별빛 줄기 색은 Backdrop 이 같은 표를 보고 바꿉니다.
-- 폰 사양: 이미지·입자·조명 없이 파트만 씀 (모두 합쳐 160개 안쪽). 보이지 않는 것은 Workspace 에서 빼 둠.
-- 전부 내 화면에서만 만들고 움직이는 것이라 다른 사람에게 영향이 없습니다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local SpaceZones = require(Shared:WaitForChild("SpaceZones"))

local Backdrop = require(script.Parent:WaitForChild("Backdrop"))
local State = require(script.Parent:WaitForChild("State"))

local Cosmos = {}

local W = Config.World
local S = Config.Space
local NEON = Enum.Material.Neon
local PLASTIC = Enum.Material.SmoothPlastic
-- 우주에서는 주변 빛이 아주 어두워 보통 재질은 거의 안 보이므로, 고철·위성·바위·정거장도 네온(빛을 받지 않고 제 색 그대로)으로 칠함
local SOLID = Enum.Material.Neon
local BALL = Enum.PartType.Ball
local BLOCK = Enum.PartType.Block
local DISC = Enum.PartType.Cylinder -- 원기둥은 X 축이 축 방향

-- 방위·높이각을 재는 곳: 선실 가운데, 외창 가운데 높이쯤
local ORIGIN = Vector3.new(0, 132, 0)
local FAR = 1350 -- 먼 배경까지 거리(스터드). 너무 멀면 폰에서 안 그려질 수 있어 발사 행성(최대 3000)보다 가깝게 둠
local BODY_MAX_DISTANCE = 1500 -- 큰 천체는 이보다 멀리 두지 않고 크기를 줄여 그만큼 가깝게 둠 (보이는 모습은 같음)
local OUTSIDE_X, OUTSIDE_Z = W.OutsideCamera[1], W.OutsideCamera[3]

-- 떠내려가는 물체가 흐르는 범위(높이)와 로켓 축에서의 거리
local DRIFT_TOP = 430
local DRIFT_BOTTOM = -190
local DRIFT_CLEARANCE = 200 -- 바깥 시점 카메라에서 이 거리 안으로는 지나가지 않음 (화면을 덮지 않게)

local random = Random.new()
local container: Folder

-- ------------------------------------------------------------ 작은 도구
local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local function smooth(x: number): number
	local t = math.clamp(x, 0, 1)
	return t * t * (3 - 2 * t)
end

-- 방위(도, 0 = +Z, 90 = +X)와 높이각(도)이 가리키는 방향
local function direction(azimuth: number, elevation: number): Vector3
	local az, el = math.rad(azimuth), math.rad(elevation)
	return Vector3.new(math.sin(az) * math.cos(el), math.sin(el), math.cos(az) * math.cos(el))
end

local function newPart(name: string, shape: Enum.PartType, size: Vector3, color: Color3, material: Enum.Material, transparency: number): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Shape = shape
	part.Size = size
	part.Color = color
	part.Material = material
	part.Transparency = transparency
	return part
end

-- 한 덩어리로 나타나고 사라지는 물체 묶음. 보이는 정도가 0 이면 Workspace 에서 빼 둠.
-- pieces 는 중심 기준 쉬는 자세(크기 1배): place 가 중심·회전·배율을 주면 그 자리로 옮김
type Piece = { part: Part, offset: CFrame, size: Vector3 }
type Group = { name: string, holder: Folder, parts: { Part }, pieces: { Piece }, shown: number, scale: number }

local groups: { [string]: Group } = {}

local function newGroup(name: string): Group
	local holder = Instance.new("Folder")
	holder.Name = name
	local group: Group = { name = name, holder = holder, parts = {}, pieces = {}, shown = 0, scale = 0 }
	groups[name] = group
	return group
end

-- 제자리에 그대로 두는 파트 (먼 배경·빛의 막처럼 직접 옮기는 것)
local function addFixed(group: Group, shape: Enum.PartType, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material, transparency: number): Part
	local part = newPart(group.name, shape, size, color, material, transparency)
	part.CFrame = cframe
	part.LocalTransparencyModifier = 1
	part.Parent = group.holder
	table.insert(group.parts, part)
	return part
end

-- 묶음과 함께 움직이는 파트 (offset = 묶음 중심 기준 자리)
local function addPiece(group: Group, shape: Enum.PartType, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material, transparency: number): Part
	local part = addFixed(group, shape, size, offset, color, material, transparency)
	table.insert(group.pieces, { part = part, offset = offset, size = size })
	return part
end

-- 보이는 정도(0~1)를 맞춤. 조금씩 바뀔 때마다 모든 파트를 건드리지 않게 25단계로만 바꿈
local function show(group: Group, fade: number)
	local value = if fade <= 0.01 then 0 elseif fade >= 0.99 then 1 else math.floor(fade * 25 + 0.5) / 25
	if value == group.shown then
		return
	end
	if value == 0 then
		group.holder.Parent = nil
	elseif group.shown == 0 then
		group.holder.Parent = container
	end
	group.shown = value
	for _, part in ipairs(group.parts) do
		part.LocalTransparencyModifier = 1 - value
	end
end

local function place(group: Group, center: Vector3, rotation: CFrame, scale: number)
	local resize = math.abs(scale - group.scale) > group.scale * 0.004
	if resize then
		group.scale = scale
	end
	local base = CFrame.new(center) * rotation
	for _, piece in ipairs(group.pieces) do
		if resize then
			piece.part.Size = piece.size * scale
		end
		piece.part.CFrame = base * CFrame.new(piece.offset.Position * scale) * piece.offset.Rotation
	end
end

-- 큰 천체의 자리: 방위·높이각과 보이는 크기(각반지름, 도)로 중심, 선실을 바라보는 회전, 배율을 구함.
-- restRadius = 쉬는 자세의 반지름(스터드). 회전의 -Z 가 선실 쪽, +X 는 선실에서 볼 때 왼쪽
local function bodyPose(azimuth: number, elevation: number, angularRadius: number, restRadius: number): (Vector3, CFrame, number)
	local slope = math.tan(math.rad(math.max(angularRadius, 0.05)))
	local distance = math.min(restRadius / slope, BODY_MAX_DISTANCE)
	local center = ORIGIN + direction(azimuth, elevation) * distance
	return center, CFrame.lookAt(center, ORIGIN).Rotation, distance * slope / restRadius
end

-- 원기둥(축 = X)의 축이 방향 n 을 향하게 하는 회전
local function axisAlong(n: Vector3): CFrame
	local up = if math.abs(n.Y) > 0.99 then Vector3.new(1, 0, 0) else Vector3.new(0, 1, 0)
	return CFrame.lookAt(Vector3.new(0, 0, 0), n, up) * CFrame.Angles(0, math.rad(90), 0)
end

-- ------------------------------------------------------------ 먼 배경
-- 성운: 아주 옅은 네온 공을 여러 겹 겹침 (겹친 곳일수록 밝아져 가장자리가 부드럽게 보임).
-- 값 = 선실에서 볼 때의 자리 { 왼쪽(+), 위(+), 뒤(+), 지름, R, G, B, 투명도 }
type Lobe = { number }
local NEBULAE: { { Az: number, El: number, Lobes: { Lobe } } } = {
	{ -- 보랏빛 성운: +Z 외창 오른쪽 위 (고향 행성 위쪽)
		Az = -16, El = 23,
		Lobes = {
			{ 0, 0, 0, 440, 140, 70, 255, 0.93 },
			{ -120, 40, 30, 340, 255, 70, 190, 0.93 },
			{ 130, -20, -20, 360, 60, 110, 255, 0.93 },
			{ 40, 110, 10, 280, 255, 130, 215, 0.94 },
			{ -60, -90, -10, 290, 80, 70, 230, 0.94 },
			{ -230, 90, 40, 240, 255, 70, 190, 0.94 },
			{ 250, -50, 20, 260, 60, 110, 255, 0.94 },
			{ 120, 190, 0, 180, 255, 130, 215, 0.94 },
			{ -30, 10, -60, 200, 200, 140, 255, 0.9 },
			{ -30, 20, -90, 110, 255, 210, 255, 0.82 },
		},
	},
	{ -- 청록 성운: -Z 외창 오른쪽 (바깥 시점에서는 로켓 오른쪽 위)
		Az = 170, El = 21,
		Lobes = {
			{ 0, 0, 0, 430, 40, 200, 220, 0.93 },
			{ 130, 30, 30, 330, 50, 110, 255, 0.93 },
			{ -120, -30, -20, 350, 60, 230, 170, 0.93 },
			{ -50, 110, 10, 270, 120, 230, 255, 0.94 },
			{ 70, -100, -10, 280, 120, 90, 255, 0.94 },
			{ 240, 70, 40, 230, 50, 110, 255, 0.94 },
			{ -240, -40, 20, 250, 60, 230, 170, 0.94 },
			{ -130, 180, 0, 170, 120, 230, 255, 0.94 },
			{ 30, 0, -60, 190, 130, 240, 240, 0.9 },
			{ 30, 10, -90, 100, 215, 255, 250, 0.82 },
		},
	},
	{ -- 장밋빛 작은 성운: 바깥 시점에서 로켓 왼쪽
		Az = 246, El = 17,
		Lobes = {
			{ 0, 0, 0, 310, 255, 90, 130, 0.93 },
			{ 110, 30, 10, 240, 255, 170, 80, 0.93 },
			{ -100, -30, -10, 250, 170, 90, 255, 0.93 },
			{ 30, 90, 0, 170, 255, 150, 120, 0.94 },
			{ 10, 0, -40, 150, 255, 170, 170, 0.9 },
			{ 20, 10, -60, 80, 255, 225, 205, 0.82 },
		},
	},
}

-- 반짝이는 별: { 방위, 높이각, 크기, 색 번호, 밝은 별(가로 빛줄기가 붙음) }
local GLINT_COLORS = { rgb(220, 235, 255), rgb(255, 240, 200), rgb(255, 210, 235), rgb(200, 250, 255) }
local GLINTS: { { number } } = {
	{ -34, 28, 13, 1, 0 }, { -22, 9, 10, 2, 0 }, { 4, 34, 16, 4, 1 }, { 14, 19, 11, 3, 0 }, { 36, 30, 12, 1, 0 }, { 31, 6, 15, 2, 1 },
	{ 148, 30, 12, 2, 0 }, { 156, 8, 11, 4, 0 }, { 178, 34, 17, 1, 1 }, { 189, 14, 10, 3, 0 }, { 212, 31, 13, 4, 0 }, { 218, 9, 15, 1, 1 },
	{ 236, 30, 11, 2, 0 }, { 258, 22, 13, 3, 0 },
}
type Glint = { part: Part, base: number, rate: number, phase: number }
local glints: { Glint } = {}
local glintCursor = 0

local function buildFar(): Group
	local group = newGroup("Far")
	for _, nebula in ipairs(NEBULAE) do
		local center = ORIGIN + direction(nebula.Az, nebula.El) * FAR
		local frame = CFrame.lookAt(center, ORIGIN)
		for _, lobe in ipairs(nebula.Lobes) do
			local position = frame:PointToWorldSpace(Vector3.new(lobe[1], lobe[2], lobe[3]))
			local part = addFixed(group, BALL, Vector3.new(lobe[4], lobe[4], lobe[4]), CFrame.new(position), rgb(lobe[5], lobe[6], lobe[7]), NEON, lobe[8])
			part.Name = "Nebula"
		end
	end

	-- 나선 은하: 밝은 중심과 두 갈래 팔 (작은 네온 상자). 비스듬히 누운 원반으로 보이게 기울임
	local galaxyCenter = ORIGIN + direction(197, 27) * (FAR + 50)
	local disc = CFrame.lookAt(galaxyCenter, ORIGIN) * CFrame.Angles(0, 0, math.rad(24)) * CFrame.Angles(math.rad(62), 0, 0)
	local function galaxyPart(shape: Enum.PartType, size: Vector3, offset: CFrame, color: Color3, transparency: number)
		local part = addFixed(group, shape, size, disc * offset, color, NEON, transparency)
		part.Name = "Galaxy"
	end
	galaxyPart(BALL, Vector3.new(58, 58, 58), CFrame.new(), rgb(255, 240, 210), 0)
	galaxyPart(BALL, Vector3.new(120, 120, 120), CFrame.new(), rgb(255, 210, 170), 0.8)
	galaxyPart(DISC, Vector3.new(2, 500, 500), CFrame.Angles(0, math.rad(90), 0), rgb(150, 150, 255), 0.9)
	local warm, cool = rgb(255, 226, 180), rgb(140, 160, 255)
	for arm = 0, 1 do
		for i = 1, 9 do
			local angle = arm * math.pi + 0.55 + i * 0.4
			local radius = 30 + i * 22.5
			local size = 27 - i * 1.7
			local offset = CFrame.new(math.cos(angle) * radius, math.sin(angle) * radius, 0) * CFrame.Angles(i * 0.7, i * 1.3, i * 0.4)
			galaxyPart(BLOCK, Vector3.new(size, size, size), offset, warm:Lerp(cool, (i - 1) / 8), 0.1 + 0.055 * i)
		end
	end

	-- 반짝이는 별: 선실을 바라보는 마름모. 밝은 별에는 가로로 긴 빛줄기
	for i, info in ipairs(GLINTS) do
		local position = ORIGIN + direction(info[1], info[2]) * (FAR - 60)
		local facing = CFrame.lookAt(position, ORIGIN)
		local color = GLINT_COLORS[info[4]]
		local size = info[3]
		local part = addFixed(group, BLOCK, Vector3.new(size, size, 0.6), facing * CFrame.Angles(0, 0, math.rad(45)), color, NEON, 0)
		part.Name = "Glint"
		table.insert(glints, { part = part, base = 0, rate = 0.9 + (i % 5) * 0.35, phase = i * 1.7 })
		if info[5] == 1 then
			local flare = addFixed(group, BLOCK, Vector3.new(size * 4.2, size * 0.14, 0.5), facing, color, NEON, 0.35)
			flare.Name = "Glint"
			table.insert(glints, { part = flare, base = 0.35, rate = 0.9 + (i % 5) * 0.35, phase = i * 1.7 })
		end
	end
	return group
end

-- 별 반짝임: 한 프레임에 두 개씩만 고침
local function twinkle(clock: number)
	for _ = 1, 2 do
		glintCursor = glintCursor % #glints + 1
		local glint = glints[glintCursor]
		local wave = 0.5 + 0.5 * math.sin(clock * glint.rate + glint.phase)
		glint.part.Transparency = glint.base + (1 - glint.base) * 0.55 * wave * wave
	end
end

-- ------------------------------------------------------------ 큰 천체
local STATION_RADIUS = 100
local MOON_RADIUS = 190
local GIANT_RADIUS = 140
local COMET_DISTANCE = 1100
local AURORA_DISTANCE = 940
-- SpaceZones 의 천체 이름 → 이 모듈의 묶음 이름
local BODY_GROUPS = { station = "Station", aurora = "Aurora", comet = "Comet", moon = "Moon", giant = "Giant" }

-- 버려진 궤도 정거장: 한 칸이 떨어져 나간 바퀴 모양. 고리는 XY 평면 (축 = Z)
local function buildStation(): Group
	local group = newGroup("Station")
	local hull = rgb(172, 180, 196)
	local dark = rgb(104, 112, 130)
	local count = 10
	local length = 2 * math.pi * STATION_RADIUS / count * 1.03
	for i = 0, count - 1 do
		if i ~= 3 then
			local offset = CFrame.Angles(0, 0, i / count * math.pi * 2) * CFrame.new(STATION_RADIUS, 0, 0) * CFrame.Angles(0, 0, math.rad(90))
			addPiece(group, BLOCK, Vector3.new(length, 13, 16), offset, if i % 2 == 0 then hull else dark, SOLID, 0)
		end
	end
	addPiece(group, DISC, Vector3.new(46, 40, 40), CFrame.Angles(0, math.rad(90), 0), hull, SOLID, 0) -- 가운데 통
	addPiece(group, BLOCK, Vector3.new(2 * STATION_RADIUS - 14, 5, 5), CFrame.Angles(0, 0, math.rad(18)), dark, SOLID, 0) -- 살
	addPiece(group, BLOCK, Vector3.new(2 * STATION_RADIUS - 14, 5, 5), CFrame.Angles(0, 0, math.rad(108)), dark, SOLID, 0)
	addPiece(group, BLOCK, Vector3.new(4, 4, 150), CFrame.new(), dark, SOLID, 0) -- 축
	local panel = rgb(44, 96, 214)
	addPiece(group, BLOCK, Vector3.new(64, 1.2, 34), CFrame.new(0, 0, 62), panel, NEON, 0.1) -- 태양 전지판
	addPiece(group, BLOCK, Vector3.new(64, 1.2, 34), CFrame.new(0, 0, -62) * CFrame.Angles(0, 0, math.rad(40)), panel, NEON, 0.1)
	-- 아직 켜져 있는 창 불빛과 빨간 표시등
	local lamp = rgb(255, 196, 120)
	for _, turn in ipairs({ 0.3, 2.2, 4.1 }) do
		addPiece(group, BLOCK, Vector3.new(7, 3, 3), CFrame.Angles(0, 0, turn) * CFrame.new(STATION_RADIUS, 0, 8.6), lamp, NEON, 0)
	end
	addPiece(group, BALL, Vector3.new(6, 6, 6), CFrame.new(0, 0, -77), rgb(255, 70, 60), NEON, 0)
	return group
end

-- 달: 밝은 공 + 한쪽을 덮는 어두운 공(초승달처럼 보임) + 분화구
local function buildMoon(): Group
	local group = newGroup("Moon")
	local R = MOON_RADIUS
	addPiece(group, BALL, Vector3.new(2 * R, 2 * R, 2 * R), CFrame.new(), rgb(176, 182, 204), NEON, 0)
	addPiece(group, BALL, Vector3.new(2.06 * R, 2.06 * R, 2.06 * R), CFrame.new(0.5 * R, 0.1 * R, -0.25 * R), rgb(8, 10, 22), PLASTIC, 0.3)
	-- 분화구: 선실 쪽 반구의 밝은 쪽(-X)에 놓인 얇은 원판 { 방향 x, y, z, 지름 비율 }
	local craters = { { -0.5, 0.3, -0.81, 0.3 }, { -0.75, -0.2, -0.63, 0.2 }, { -0.2, -0.55, -0.81, 0.24 }, { -0.62, 0.62, -0.48, 0.16 }, { -0.82, 0.22, -0.52, 0.12 } }
	for _, crater in ipairs(craters) do
		local n = Vector3.new(crater[1], crater[2], crater[3]).Unit
		local size = crater[4] * R
		addPiece(group, DISC, Vector3.new(3, size, size), CFrame.new(n * R) * axisAlong(n), rgb(128, 134, 160), NEON, 0)
	end
	return group
end

-- 고리 행성: 줄무늬 띠 3줄, 고리(얇은 반투명 원판 2장), 작은 위성 2개. 자전축 = Y
local function buildGiant(): Group
	local group = newGroup("Giant")
	local R = GIANT_RADIUS
	local upright = CFrame.Angles(0, 0, math.rad(90)) -- 원기둥 축(X)을 자전축(Y)으로
	addPiece(group, BALL, Vector3.new(2 * R, 2 * R, 2 * R), CFrame.new(), rgb(236, 160, 110), NEON, 0)
	-- 띠: 위도 lat1(적도 쪽)~lat2 사이를 덮는 원기둥 (적도 쪽 가장자리가 공 표면에 닿음)
	local bands = { { 20, 34, 255, 208, 160 }, { -16, -3, 198, 112, 84 }, { -44, -30, 255, 220, 176 } }
	for _, band in ipairs(bands) do
		local a, b = math.rad(band[1]), math.rad(band[2])
		local near = if math.abs(a) < math.abs(b) then a else b
		local diameter = 2 * (R * math.cos(near) + 0.6)
		local thickness = R * math.abs(math.sin(b) - math.sin(a))
		addPiece(group, DISC, Vector3.new(thickness, diameter, diameter), CFrame.new(0, R * (math.sin(a) + math.sin(b)) / 2, 0) * upright, rgb(band[3], band[4], band[5]), NEON, 0)
	end
	addPiece(group, BALL, Vector3.new(2.06 * R, 2.06 * R, 2.06 * R), CFrame.new(-0.5 * R, 0.12 * R, -0.25 * R), rgb(20, 8, 26), PLASTIC, 0.35)
	addPiece(group, DISC, Vector3.new(1.4, 4.1 * R, 4.1 * R), upright, rgb(255, 232, 190), NEON, 0.45)
	addPiece(group, DISC, Vector3.new(1, 5 * R, 5 * R), upright, rgb(220, 190, 255), NEON, 0.72)
	addPiece(group, BALL, Vector3.new(0.17 * R, 0.17 * R, 0.17 * R), CFrame.new(2.9 * R, 0, 0.4 * R), rgb(200, 230, 255), NEON, 0)
	addPiece(group, BALL, Vector3.new(0.11 * R, 0.11 * R, 0.11 * R), CFrame.new(-3.3 * R, 0, -0.6 * R), rgb(255, 214, 170), NEON, 0)
	return group
end

-- 혜성: 머리와 둘레 빛, 뒤로 끄는 꼬리 4줄 (꼬리는 -Z 방향으로 뻗음)
local function buildComet(): Group
	local group = newGroup("Comet")
	addPiece(group, BALL, Vector3.new(36, 36, 36), CFrame.new(), rgb(214, 248, 255), NEON, 0)
	addPiece(group, BALL, Vector3.new(84, 84, 84), CFrame.new(), rgb(150, 220, 255), NEON, 0.78)
	local tails = { { 30, 260, 150, 215, 255, 0.72 }, { 18, 420, 165, 200, 255, 0.8 }, { 9, 580, 190, 170, 255, 0.86 } }
	for _, tail in ipairs(tails) do
		addPiece(group, BLOCK, Vector3.new(tail[1], tail[1] * 0.5, tail[2]), CFrame.new(0, 0, -(tail[2] / 2 + 8)), rgb(tail[3], tail[4], tail[5]), NEON, tail[6])
	end
	addPiece(group, BLOCK, Vector3.new(4, 4, 460), CFrame.Angles(math.rad(5), math.rad(-7), 0) * CFrame.new(0, 0, -238), rgb(120, 190, 255), NEON, 0.7)
	return group
end

-- 혜성 꼬리가 뻗는 방향: 지나온 쪽 (길의 처음 자리 쪽)
local cometRotation = CFrame.new()

-- 오로라 장막: 양쪽 외창 위에 두 무더기씩, 한 무더기는 좁고 긴 빛살 4줄 (아래 끝이 가지런하고 위로 뻗음). 천천히 일렁임
type Ray = { part: Part, azimuth: number, lift: number, width: number, height: number, phase: number, applied: number }
local rays: { Ray } = {}

local function buildAurora(): Group
	local group = newGroup("Aurora")
	local green, teal, violet = rgb(90, 255, 170), rgb(70, 220, 255), rgb(170, 120, 255)
	local rng = Random.new(2031)
	local shape = { 0.6, 1, 0.85, 0.5 } -- 빛살 높이 비율 (가운데가 높음)
	for side = 0, 1 do
		for curtain = 0, 1 do
			local center = side * 180 + (if curtain == 0 then -24 else 22) + rng:NextNumber(-4, 4)
			local lift = rng:NextNumber(-3, 5)
			local tall = rng:NextNumber(300, 420)
			local from = if curtain == 0 then green else teal
			local to = if curtain == 0 then teal else violet
			for i = 1, 4 do
				local width = rng:NextNumber(44, 66)
				local height = tall * shape[i] * rng:NextNumber(0.9, 1.1)
				local part = addFixed(group, BLOCK, Vector3.new(width, height, 3), CFrame.new(), from:Lerp(to, (i - 1) / 3), NEON, rng:NextNumber(0.78, 0.84))
				table.insert(rays, {
					part = part,
					azimuth = center + (i - 2.5) * 3.3,
					lift = lift,
					width = width,
					height = height,
					phase = rng:NextNumber(0, 6.28),
					applied = 1,
				})
			end
		end
	end
	return group
end

-- elevation = 빛살 아래 끝의 높이각(도), stretch = 높이 배율
local function placeAurora(elevation: number, stretch: number, clock: number)
	for _, ray in ipairs(rays) do
		if math.abs(stretch - ray.applied) > 0.01 then
			ray.applied = stretch
			ray.part.Size = Vector3.new(ray.width, ray.height * stretch, 3)
		end
		local foot = ORIGIN + direction(ray.azimuth, elevation + ray.lift) * AURORA_DISTANCE
		local position = foot + Vector3.new(0, ray.height * ray.applied / 2, 0)
		local lean = math.rad(5) * math.sin(clock * 0.35 + ray.phase)
		ray.part.CFrame = CFrame.lookAt(position, Vector3.new(0, position.Y, 0)) * CFrame.Angles(0, 0, lean)
	end
end

-- ------------------------------------------------------------ 안정권: 빛의 막, 잔물결, 새벽별
-- 빛의 막: 충격파 면(아래에서 올라오는 붉은 판)과 짝을 이루는, 위에서 내려오는 빛나는 판.
-- 옅은 원판 5겹을 가운데로 갈수록 작게, 조금씩 높게 쌓아 둥근 천장처럼 보임 (가운데일수록 밝고 금빛, 가장자리는 청록).
-- 탈출한 뒤에는 납작하게 겹쳐 발아래 빛의 바다가 됨. 값 = { 지름, R, G, B, 투명도 }
local VEIL_LAYERS = {
	{ 2040, 60, 220, 255, 0.88 },
	{ 1720, 90, 235, 240, 0.89 },
	{ 1400, 130, 245, 230, 0.89 },
	{ 1040, 200, 245, 205, 0.88 },
	{ 640, 255, 236, 180, 0.86 },
}
local VEIL_GAP = 40 -- 내려오는 동안 겹 사이 높이 차이 (둥근 천장)
local SEA_GAP = 3 -- 탈출한 뒤 (납작한 바다. 맨 위 겹도 바깥 시점 카메라보다 낮음)
type VeilLayer = { part: Part, index: number, base: number }
local veilLayers: { VeilLayer } = {}
local ripple: Part
local veilY = S.VeilFarY -- 맨 아래(가장 큰) 겹의 높이
local veilGap = VEIL_GAP
local burstAt = 0 -- 탈출한 순간 (os.clock). 0 = 아직

local function discFrame(y: number): CFrame
	return CFrame.new(0, y, 0) * CFrame.Angles(0, 0, math.rad(90))
end

local function buildVeil(): Group
	local group = newGroup("Veil")
	for i, layer in ipairs(VEIL_LAYERS) do
		local part = addFixed(group, DISC, Vector3.new(2, layer[1], layer[1]), discFrame(veilY + (i - 1) * veilGap), rgb(layer[2], layer[3], layer[4]), NEON, layer[5])
		table.insert(veilLayers, { part = part, index = i - 1, base = layer[5] })
	end
	ripple = addFixed(group, DISC, Vector3.new(1, 80, 80), discFrame(veilY), rgb(224, 255, 250), NEON, 1)
	ripple.Name = "Ripple"
	return group
end

-- 새벽별: 탈출한 뒤 빛의 바다 수평선 위에 뜸 (-Z 외창과 바깥 시점의 로켓 오른쪽)
local function buildDawn(): Group
	local group = newGroup("Dawn")
	local center = ORIGIN + direction(190, 6.5) * (FAR - 50)
	local facing = CFrame.lookAt(center, ORIGIN)
	addFixed(group, BALL, Vector3.new(46, 46, 46), CFrame.new(center), rgb(255, 244, 214), NEON, 0)
	addFixed(group, BALL, Vector3.new(110, 110, 110), CFrame.new(center), rgb(255, 226, 170), NEON, 0.72)
	addFixed(group, BALL, Vector3.new(230, 230, 230), CFrame.new(center), rgb(255, 200, 150), NEON, 0.88)
	addFixed(group, BLOCK, Vector3.new(520, 7, 2), facing, rgb(255, 240, 210), NEON, 0.5)
	addFixed(group, BLOCK, Vector3.new(7, 300, 2), facing, rgb(255, 240, 210), NEON, 0.6)
	return group
end

-- ------------------------------------------------------------ 떠내려가는 물체
-- 물체 하나 = 파트 2개 (a 몸통, b 덧붙은 조각). 아래로 흘러 범위를 벗어나면 위에서 그 구역의 물체로 다시 나옴
type Drifter = {
	a: Part,
	b: Part,
	kind: string, -- "" = 쉬는 중 (안 보임)
	radius: number,
	angle: number,
	y: number,
	speedScale: number,
	axis: Vector3,
	spinRate: number,
	turn: number,
	offset: CFrame, -- a 기준 b 의 자리
}
local drifters: { Drifter } = {}

local function paint(part: Part, shape: Enum.PartType, size: Vector3, color: Color3, material: Enum.Material, transparency: number)
	part.Shape = shape
	part.Size = size
	part.Color = color
	part.Material = material
	part.Transparency = transparency
end

local MOTE_COLORS = { rgb(120, 255, 190), rgb(190, 140, 255), rgb(120, 230, 255) }
local SHARD_COLORS = { rgb(120, 240, 255), rgb(200, 150, 255), rgb(255, 170, 240) }
local LIGHT_COLORS = { rgb(255, 240, 200), rgb(170, 245, 255) }

-- 종류마다 모양을 정함 (나올 때마다 크기가 조금씩 다름). 돌려준 값 = 도는 빠르기(라디안/초)의 범위 { 최소, 최대 }
local DRIFT_KINDS: { [string]: (Drifter, Random) -> (number, number) } = {}

DRIFT_KINDS.junk = function(d, rng)
	if rng:NextNumber() < 0.5 then
		-- 떨어져 나온 선체 판과 아직 깜박이는 불빛
		local length, width = rng:NextNumber(10, 20), rng:NextNumber(6, 12)
		paint(d.a, BLOCK, Vector3.new(length, 0.8, width), rgb(132, 138, 152), SOLID, 0)
		paint(d.b, BLOCK, Vector3.new(1.6, 1.6, 1.6), rgb(255, 150, 60), NEON, 0)
		d.offset = CFrame.new(length * 0.4, 0.9, width * 0.3)
	else
		-- 부러진 뼈대와 전지판 조각
		local length = rng:NextNumber(14, 26)
		paint(d.a, BLOCK, Vector3.new(2, length, 2), rgb(156, 158, 170), SOLID, 0)
		paint(d.b, BLOCK, Vector3.new(9, 0.6, 6), rgb(48, 96, 214), NEON, 0.1)
		d.offset = CFrame.new(4, length * 0.35, 0) * CFrame.Angles(0.5, 0.2, 0)
	end
	return 0.3, 1.1
end

DRIFT_KINDS.sat = function(d, rng)
	-- 위성: 금빛 몸통과 푸른 전지판
	local body = rng:NextNumber(5, 7)
	paint(d.a, BLOCK, Vector3.new(body, body, body * 1.5), rgb(214, 182, 118), SOLID, 0)
	paint(d.b, BLOCK, Vector3.new(rng:NextNumber(26, 34), 0.5, 8), rgb(48, 96, 214), NEON, 0.1)
	d.offset = CFrame.new()
	return 0.1, 0.4
end

DRIFT_KINDS.mote = function(d, rng)
	-- 오로라 빛 알갱이: 작은 빛과 둘레 빛
	local size = rng:NextNumber(4, 8)
	local color = MOTE_COLORS[rng:NextInteger(1, #MOTE_COLORS)]
	paint(d.a, BALL, Vector3.new(size, size, size), color, NEON, 0)
	paint(d.b, BALL, Vector3.new(size * 2.6, size * 2.6, size * 2.6), color, NEON, 0.82)
	d.offset = CFrame.new()
	return 0, 0
end

DRIFT_KINDS.ice = function(d, rng)
	-- 얼음 파편: 길쭉한 얼음과 반짝이는 조각
	local length = rng:NextNumber(14, 30)
	paint(d.a, BLOCK, Vector3.new(rng:NextNumber(5, 10), length, rng:NextNumber(4, 8)), rgb(190, 235, 255), NEON, 0.25)
	paint(d.b, BLOCK, Vector3.new(rng:NextNumber(3, 5), rng:NextNumber(8, 14), rng:NextNumber(3, 5)), rgb(170, 240, 255), NEON, 0.35)
	d.offset = CFrame.new(3, length * 0.2, 2) * CFrame.Angles(0.6, 0.3, 0.9)
	return 0.2, 0.8
end

DRIFT_KINDS.rock = function(d, rng)
	-- 바위: 두 덩이를 비스듬히 붙임. 셋에 하나는 빛나는 수정이 박혀 있음
	local size = Vector3.new(rng:NextNumber(14, 30), rng:NextNumber(10, 22), rng:NextNumber(12, 24))
	paint(d.a, BLOCK, size, rgb(138, 124, 116), SOLID, 0)
	if rng:NextNumber() < 0.35 then
		paint(d.b, BLOCK, Vector3.new(3, rng:NextNumber(10, 16), 3), rgb(120, 240, 255), NEON, 0.1)
		d.offset = CFrame.new(size.X * 0.2, size.Y * 0.5, 0) * CFrame.Angles(0.3, 0, 0.4)
	else
		local lump = rng:NextNumber(8, 16)
		paint(d.b, BLOCK, Vector3.new(lump, lump, lump), rgb(104, 92, 90), SOLID, 0)
		d.offset = CFrame.new(size.X * 0.4, size.Y * 0.25, size.Z * 0.2) * CFrame.Angles(0.7, 0.5, 0.3)
	end
	return 0.15, 0.6
end

DRIFT_KINDS.shard = function(d, rng)
	-- 빛나는 수정: 긴 수정과 비스듬히 엇갈린 작은 수정
	local color = SHARD_COLORS[rng:NextInteger(1, #SHARD_COLORS)]
	local length = rng:NextNumber(22, 40)
	local width = rng:NextNumber(4, 7)
	paint(d.a, BLOCK, Vector3.new(width, length, width), color, NEON, 0.15)
	paint(d.b, BLOCK, Vector3.new(3, rng:NextNumber(14, 22), 3), color:Lerp(Color3.new(1, 1, 1), 0.4), NEON, 0.3)
	d.offset = CFrame.new(width * 0.6, -length * 0.15, 0) * CFrame.Angles(0, 0, 0.6)
	return 0.1, 0.5
end

DRIFT_KINDS.light = function(d, rng)
	-- 안정권의 빛 알갱이
	local size = rng:NextNumber(5, 9)
	local color = LIGHT_COLORS[rng:NextInteger(1, #LIGHT_COLORS)]
	paint(d.a, BALL, Vector3.new(size, size, size), color, NEON, 0)
	paint(d.b, BALL, Vector3.new(size * 3, size * 3, size * 3), color, NEON, 0.84)
	d.offset = CFrame.new()
	return 0, 0
end

-- 물체가 놓일 방향(도): 두 외창 앞(+Z, -Z)과 바깥 시점 카메라가 비추는 쪽에 몰아 둠.
-- 바깥 시점 카메라 가까이로는 지나가지 않게 다시 뽑음
local function driftAngle(radius: number): number
	for _ = 1, 12 do
		local azimuth = if random:NextNumber() < 0.4 then random:NextNumber(-48, 48) else random:NextNumber(128, 268)
		local angle = math.rad(azimuth)
		local dx = math.sin(angle) * radius - OUTSIDE_X
		local dz = math.cos(angle) * radius - OUTSIDE_Z
		if math.sqrt(dx * dx + dz * dz) > DRIFT_CLEARANCE then
			return angle
		end
	end
	return math.pi
end

local function park(d: Drifter)
	if d.kind ~= "" then
		d.kind = ""
		d.a.Transparency = 1
		d.b.Transparency = 1
	end
end

-- 위(또는 처음에는 아무 높이)에서 지금 거리의 물체로 다시 나옴. 그 구역의 개수를 넘는 번호는 쉼
local function respawn(d: Drifter, index: number, km: number, escapeKm: number)
	local kind, count = SpaceZones.drift(km, escapeKm)
	local build = DRIFT_KINDS[kind]
	if index > count or build == nil then
		park(d)
		return
	end
	d.kind = kind
	local slow, fast = build(d, random)
	d.spinRate = if fast > 0 then random:NextNumber(slow, fast) else 0
	local nearGlow = kind == "mote" or kind == "light"
	d.radius = if nearGlow then random:NextNumber(110, 360) else random:NextNumber(170, 420)
	d.angle = driftAngle(d.radius)
	d.speedScale = random:NextNumber(0.7, 1.3)
	local x, y, z = random:NextNumber(-1, 1), random:NextNumber(-1, 1), random:NextNumber(-1, 1)
	d.axis = if x * x + y * y + z * z > 0.01 then Vector3.new(x, y, z).Unit else Vector3.new(0, 1, 0)
	d.turn = random:NextNumber(0, 6.28)
end

local function buildDrift(): Group
	local group = newGroup("Drift")
	for _ = 1, S.Drifters do
		local a = addFixed(group, BLOCK, Vector3.new(4, 4, 4), CFrame.new(0, DRIFT_TOP, 0), Color3.new(1, 1, 1), PLASTIC, 1)
		local b = addFixed(group, BLOCK, Vector3.new(4, 4, 4), CFrame.new(0, DRIFT_TOP, 0), Color3.new(1, 1, 1), PLASTIC, 1)
		table.insert(drifters, {
			a = a,
			b = b,
			kind = "",
			radius = 200,
			angle = math.pi,
			y = DRIFT_BOTTOM + random:NextNumber() * (DRIFT_TOP - DRIFT_BOTTOM),
			speedScale = 1,
			axis = Vector3.new(0, 1, 0),
			spinRate = 0,
			turn = 0,
			offset = CFrame.new(),
		})
	end
	return group
end

-- 처음 나타날 때: 그 구역의 개수만큼 지금 높이 그대로 채움 (나머지는 흘러 내려간 뒤 차례로 나옴)
local function fillDrift(km: number, escapeKm: number)
	for i, d in ipairs(drifters) do
		d.y = DRIFT_BOTTOM + random:NextNumber() * (DRIFT_TOP - DRIFT_BOTTOM)
		respawn(d, i, km, escapeKm)
	end
end

local function moveDrift(dt: number, km: number, escapeKm: number)
	local fall = Backdrop.flow * S.DriftSpeed * dt
	local span = DRIFT_TOP - DRIFT_BOTTOM
	for i, d in ipairs(drifters) do
		local y = d.y - fall * d.speedScale
		if y < DRIFT_BOTTOM then
			y += span
			respawn(d, i, km, escapeKm)
		end
		d.y = y
		if d.kind ~= "" then
			d.turn += d.spinRate * dt
			local frame = CFrame.new(math.sin(d.angle) * d.radius, y, math.cos(d.angle) * d.radius) * CFrame.fromAxisAngle(d.axis, d.turn)
			d.a.CFrame = frame
			d.b.CFrame = frame * d.offset
		end
	end
end

-- ------------------------------------------------------------ 매 프레임
local active = false -- 우주 풍경이 켜져 있는지 (대기권 밖 비행·정산)
local stationTurn = 0

local function hideAll()
	for _, group in pairs(groups) do
		show(group, 0)
	end
	for _, d in ipairs(drifters) do
		park(d)
	end
	veilY = S.VeilFarY
	veilGap = VEIL_GAP
	burstAt = 0
	active = false
end

function Cosmos.init()
	container = Instance.new("Folder")
	container.Name = "RoflyCosmos"
	container.Parent = Workspace

	buildFar()
	buildStation()
	buildAurora()
	buildComet()
	buildMoon()
	buildGiant()
	buildVeil()
	buildDawn()
	buildDrift()

	local comet = SpaceZones.body("comet")
	local first, last = comet.Path[1], comet.Path[#comet.Path]
	cometRotation = CFrame.lookAt(Vector3.new(0, 0, 0), direction(first.Az, first.El) - direction(last.Az, last.El))

	State.on("FlightEnd", function(info: any)
		if type(info) == "table" and info.escaped then
			burstAt = os.clock()
		end
	end)
end

function Cosmos.update(dt: number)
	local phase = State.phase()
	local inFlight = phase == "Flight" or phase == "Results"
	local km = if inFlight then State.flight.km else 0
	local shown = if inFlight then SpaceZones.shown(km) else 0
	if shown <= 0 then
		if active then
			hideAll()
		end
		return
	end
	local clock = os.clock()
	local escapeKm = State.rules().EscapeKm
	local escaped = State.flag("Escaped")
	local safety = if escaped then 1 else SpaceZones.safety(km, escapeKm)
	local endingView = State.caught() and State.aboard() -- 잡힌 판의 엔딩·정산 (바깥 엔딩 카메라)

	if not active then
		active = true
		fillDrift(km, escapeKm)
	end

	-- 먼 배경
	show(groups.Far, shown)
	twinkle(clock)

	-- 큰 천체
	for _, body in ipairs(SpaceZones.bodies()) do
		local group = groups[BODY_GROUPS[body.Id]]
		local fade, azimuth, elevation, size = SpaceZones.pose(body, km)
		show(group, fade * shown)
		if group.shown > 0 then
			if body.Id == "station" then
				stationTurn += dt * 0.12
				local center, rotation, scale = bodyPose(azimuth, elevation, size, STATION_RADIUS)
				place(group, center, rotation * CFrame.Angles(math.rad(58), math.rad(-18), 0) * CFrame.Angles(0, 0, stationTurn), scale)
			elseif body.Id == "moon" then
				place(group, bodyPose(azimuth, elevation, size, MOON_RADIUS))
			elseif body.Id == "giant" then
				local center, rotation, scale = bodyPose(azimuth, elevation, size, GIANT_RADIUS)
				place(group, center, rotation * CFrame.Angles(math.rad(-22), 0, math.rad(18)), scale)
			elseif body.Id == "comet" then
				place(group, ORIGIN + direction(azimuth, elevation) * COMET_DISTANCE, cometRotation, size)
			elseif body.Id == "aurora" then
				placeAurora(elevation, size, clock)
			end
		end
	end

	-- 떠내려가는 물체: 엔딩에서는 카메라와 터지는 로켓 사이를 가리지 않게 숨김
	show(groups.Drift, if endingView then 0 else shown)
	if groups.Drift.shown > 0 then
		moveDrift(dt, km, escapeKm)
	end

	-- 안정권: 빛의 막. 다가갈수록 내려오고, 탈출하면 선실을 지나 발아래 빛의 바다로 깔림
	local veil = groups.Veil
	show(veil, if safety > 0 then shown * math.min(1, safety / 0.06) else 0)
	if veil.shown > 0 then
		if escaped then
			if burstAt <= 0 then
				burstAt = clock
			end
			local rate = math.min(1, dt * 2.6)
			veilY += (S.SeaY - veilY) * rate
			veilGap += (SEA_GAP - veilGap) * rate
		else
			veilY = SpaceZones.veilY(safety)
			veilGap = VEIL_GAP
		end
		local since = clock - burstAt
		local flash = if escaped then math.max(0, 1 - since / 0.9) else 0
		local shimmer = 0.015 * math.sin(clock * 1.3)
		for _, layer in ipairs(veilLayers) do
			layer.part.CFrame = discFrame(veilY + layer.index * veilGap)
			layer.part.Transparency = layer.base - 0.3 * flash + shimmer
		end
		-- 잔물결: 탈출한 순간과 그 뒤 5초마다 로켓 둘레에서 퍼져 나감
		local wave = if escaped then (since % 5) / 3.2 else 2
		if wave <= 1 then
			local diameter = 80 + 1700 * (1 - (1 - wave) * (1 - wave))
			ripple.Size = Vector3.new(1, diameter, diameter)
			ripple.CFrame = discFrame(veilY + #veilLayers * veilGap + 2)
			ripple.Transparency = 0.5 + 0.5 * wave
		elseif ripple.Transparency < 1 then
			ripple.Transparency = 1
		end
	end

	-- 새벽별: 탈출한 뒤 서서히 뜸
	show(groups.Dawn, if escaped and burstAt > 0 then shown * smooth((clock - burstAt - 0.4) / 1.6) else 0)
end

-- 검사용
Cosmos._internal = {
	groups = groups,
	drifters = drifters,
	origin = ORIGIN,
	direction = direction,
	bodyPose = bodyPose,
	veilY = function(): number
		return veilY
	end,
}

return Cosmos
