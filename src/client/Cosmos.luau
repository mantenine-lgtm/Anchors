-- 우주 풍경 (Nick 12-05): 대기권(100 km)을 벗어난 뒤 선실 외창 너머와 바깥 시점에 보이는 것.
-- 로켓은 원점에 서 있으므로 풍경 쪽을 움직입니다.
--  · 하늘(카메라를 따라다님): 성운 세 무더기, 나선 은하, 반짝이는 별, 그리고 거리마다 지나가는 큰 천체
--    (버려진 정거장, 오로라 장막, 혜성, 달, 고리 행성). 아주 멀리 있는 것이라 카메라가 움직여도 보이는 방향이 그대로입니다.
--    화질이 낮은 기기(폰)는 카메라에서 500 스터드보다 먼 파트를 그리지 않으므로(Studio 에서 재 봄), 모두 카메라에서
--    400~470 스터드 거리에 카메라를 바라보는 납작한 조각으로 두고 카메라와 함께 옮깁니다 (멀리 크게 둔 것과 보이는 모습은 같음).
--  · 구역(거리마다 바뀜, 표는 shared/SpaceZones.luau): 고철 → 정거장 → 오로라 → 얼음·혜성 → 달 → 소행성대·고리 행성 → 깊은 우주.
--    구역마다 다른 물체가 로켓 둘레에서 별빛 줄기보다 천천히 아래로 떠내려감 (고철, 위성, 빛 알갱이, 얼음, 바위, 수정)
--  · 안정권(폭발권 밖에 다가가는 구간): 위에서 빛의 막이 내려오고, 떠내려가는 물체 사이에 빛 알갱이가 점점 늘어남.
--    탈출하면 그 막을 뚫고 올라온 것이라, 막은 발아래 빛의 바다가 되어 잔물결이 퍼지고 새벽별이 뜸
-- 하늘빛(선실·선체에 닿는 빛)과 별빛 줄기 색은 Backdrop 이 같은 표를 보고 바꿉니다.
-- 폰 사양: 이미지·입자·조명 없이 파트만 씀 (모두 합쳐 210개 안쪽, 한 번에 보이는 것은 150개 안쪽). 보이지 않는 것은 Workspace 에서 빼 둠.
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
-- 우주에서는 주변 빛이 아주 어두워 보통 재질은 거의 안 보이므로, 고철·위성·바위·정거장도 네온(빛을 받지 않고 제 색 그대로)으로 칠함
local NEON = Enum.Material.Neon
local PLASTIC = Enum.Material.SmoothPlastic
local BALL = Enum.PartType.Ball
local BLOCK = Enum.PartType.Block
local DISC = Enum.PartType.Cylinder -- 원기둥은 X 축이 축 방향

local ZERO = Vector3.new(0, 0, 0)
local QUARTER = CFrame.Angles(0, math.rad(90), 0) -- 원기둥의 축(X)을 시선 방향(Z)으로 돌림: 카메라를 바라보는 원판

-- 하늘 조각까지의 거리(스터드, 카메라에서). 가까운 것이 먼 것을 가림:
-- 떠내려가는 물체(외창으로 보이는 것은 415 안쪽) < 정거장 < 큰 천체 < 오로라 < 새벽별 < 별 < 은하 < 성운.
-- 화질이 낮은 기기는 500 보다 먼 파트를 그리지 않으므로 가장 먼 것도 470 안쪽에 둠
local STATION = 400
local BODY = 424
local REACH = 448 -- 큰 천체의 조각은 중심이 이보다 멀어지지 않게 시선을 따라 당겨 둠 (고리 끝, 위성)
local AURORA = 440
local DAWN = 450
local GLINT = 455
local GALAXY = 457
local NEBULA = 462
local FLAT = 0.4 -- 납작한 조각의 두께
local LAYER = 1.2 -- 납작한 조각을 겹칠 때 한 겹의 앞뒤 간격
local FOLLOW_STEP = 0.25 -- 카메라가 이만큼 움직일 때마다 하늘을 옮김 (이 거리에서는 한 화소도 안 되는 차이)
local ORIGIN = Vector3.new(0, 132, 0) -- 카메라가 없을 때 하늘의 기준 자리: 선실 가운데, 외창 가운데 높이쯤
local OUTSIDE_X, OUTSIDE_Z = W.OutsideCamera[1], W.OutsideCamera[3]
local OUTSIDE_RANGE = math.sqrt(OUTSIDE_X * OUTSIDE_X + OUTSIDE_Z * OUTSIDE_Z) -- 로켓 축에서 바깥 시점 카메라까지
local OUTSIDE_AZ = math.deg(math.atan2(OUTSIDE_X, OUTSIDE_Z)) -- 로켓 축에서 본 바깥 시점 카메라의 방위

-- 떠내려가는 물체가 흐르는 범위(높이). 로켓 축에서의 거리는 respawn 에서 정함
local DRIFT_TOP = 380
local DRIFT_BOTTOM = -150
local DRIFT_CLEARANCE = 200 -- 바깥 시점 카메라에서 이 거리 안으로는 지나가지 않음 (화면을 덮지 않게)
local DRIFT_CORRIDOR = 60 -- 바깥 시점 카메라와 로켓 사이에서는, 둘을 잇는 선에서 이 거리 안으로 지나가지 않음 (로켓을 가리지 않게)
local DRIFT_FAN = 50 -- 바깥 시점일 때 물체를 두는 범위: 카메라 방위에서 좌우로 이만큼(도). 이 안이면 화면에 들어오는 높이에서는 늘 카메라에서 500 스터드 안

local random = Random.new()
local container: Folder
local anchor = ORIGIN -- 하늘의 기준 자리: 지금 카메라 위치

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

-- 카메라 기준 자리 point 에서 카메라를 바라보는 자세: -Z 가 카메라 쪽, +X 는 카메라에서 볼 때 왼쪽, +Y 는 위
local function facing(point: Vector3): CFrame
	return CFrame.lookAt(point, ZERO)
end

-- 원기둥(축 = X)의 축이 방향 n 을 향하게 하는 회전
local function axisAlong(n: Vector3): CFrame
	local up = if math.abs(n.Y) > 0.99 then Vector3.new(1, 0, 0) else Vector3.new(0, 1, 0)
	return CFrame.lookAt(ZERO, n, up) * QUARTER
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
-- pieces = 카메라를 따라다니는 하늘 조각. rel 은 카메라 기준 자리이고 follow 가 카메라 위치를 더해 옮김.
-- 큰 천체의 조각은 중심 기준 쉬는 자세(offset, 크기 1배)를 갖고, pose 가 중심·회전·배율을 주면 rel 을 다시 구함:
--   size = 배율에 따라 커지는 크기, thin = 배율과 상관없는 두께, depth = 배율과 상관없는 앞뒤 자리(+ 가 뒤)
type Piece = { part: Part, offset: CFrame, depth: number, size: Vector3, thin: Vector3, rel: CFrame }
type Group = {
	name: string,
	holder: Folder,
	parts: { Part },
	pieces: { Piece },
	shown: number,
	scale: number,
	at: Vector3?, -- 마지막으로 옮겼을 때의 카메라 위치
	moved: boolean, -- rel 이 바뀌어 다시 옮겨야 함
}

local groups: { [string]: Group } = {}

local function newGroup(name: string): Group
	local holder = Instance.new("Folder")
	holder.Name = name
	local group: Group = { name = name, holder = holder, parts = {}, pieces = {}, shown = 0, scale = 1, at = nil, moved = true }
	groups[name] = group
	return group
end

-- 세계에 그대로 두는 파트 (빛의 막·떠내려가는 물체처럼 로켓 둘레에 있는 것)
local function addFixed(group: Group, shape: Enum.PartType, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material, transparency: number): Part
	local part = newPart(group.name, shape, size, color, material, transparency)
	part.CFrame = cframe
	part.LocalTransparencyModifier = 1
	part.Parent = group.holder
	table.insert(group.parts, part)
	return part
end

-- 카메라 기준 자리가 정해진 하늘 조각 (성운·은하·별·새벽별·오로라)
local function addSky(group: Group, shape: Enum.PartType, size: Vector3, rel: CFrame, color: Color3, transparency: number): Piece
	local part = addFixed(group, shape, size, rel, color, NEON, transparency)
	local piece: Piece = { part = part, offset = rel, depth = 0, size = size, thin = ZERO, rel = rel }
	table.insert(group.pieces, piece)
	return piece
end

-- 큰 천체의 조각 (offset = 천체 중심 기준 자리)
local function addPiece(group: Group, shape: Enum.PartType, size: Vector3, thin: Vector3, offset: CFrame, depth: number, color: Color3, transparency: number): Part
	local part = addFixed(group, shape, size + thin, offset, color, NEON, transparency)
	table.insert(group.pieces, { part = part, offset = offset, depth = depth, size = size, thin = thin, rel = offset })
	return part
end

-- 카메라를 바라보는 납작한 원판. x = 카메라에서 볼 때 왼쪽(+), y = 위(+), layer = 겹치는 순서 (클수록 앞)
local function flatDisc(group: Group, diameter: number, x: number, y: number, layer: number, color: Color3, transparency: number): Part
	return addPiece(group, DISC, Vector3.new(0, diameter, diameter), Vector3.new(FLAT, 0, 0), CFrame.new(x, y, 0) * QUARTER, -layer * LAYER, color, transparency)
end

-- 카메라를 바라보는 납작한 판 (가로 width, 세로 height). roll = 기울기(라디안): 긴 쪽이 (cos, sin) 방향을 향함
local function flatSlab(group: Group, width: number, height: number, x: number, y: number, roll: number, layer: number, color: Color3, transparency: number): Part
	return addPiece(group, BLOCK, Vector3.new(width, height, 0), Vector3.new(0, 0, FLAT), CFrame.new(x, y, 0) * CFrame.Angles(0, 0, roll), -layer * LAYER, color, transparency)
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

-- 큰 천체를 중심(카메라 기준)·회전·배율에 맞춰 놓음. 중심이 REACH 보다 먼 조각은 시선을 따라 당겨 둠 (보이는 방향은 그대로)
local function pose(group: Group, center: Vector3, rotation: CFrame, scale: number)
	local resize = math.abs(scale - group.scale) > group.scale * 0.004
	if resize then
		group.scale = scale
	end
	local base = CFrame.new(center) * rotation
	for _, piece in ipairs(group.pieces) do
		if resize then
			piece.part.Size = piece.size * scale + piece.thin
		end
		local at = piece.offset.Position * scale
		local rel = base * CFrame.new(at.X, at.Y, at.Z + piece.depth) * piece.offset.Rotation
		local distance = rel.Position.Magnitude
		if distance > REACH then
			rel = rel.Rotation + rel.Position * (REACH / distance)
		end
		piece.rel = rel
	end
	group.moved = true
end

-- 하늘 조각을 카메라 위치에 맞춰 옮김. 카메라가 거의 그대로이고 조각 자리도 안 바뀌었으면 건드리지 않음
local function follow(group: Group)
	local at = group.at
	if at ~= nil and not group.moved and (anchor - at).Magnitude < FOLLOW_STEP then
		return
	end
	group.at = anchor
	group.moved = false
	for _, piece in ipairs(group.pieces) do
		piece.part.CFrame = piece.rel + anchor
	end
end

-- 큰 천체의 자리: 방위·높이각과 보이는 크기(각반지름, 도)로 중심(카메라 기준), 카메라를 바라보는 회전, 배율을 구함.
-- restRadius = 쉬는 자세의 반지름(스터드), distance = 카메라에서 중심까지 거리
local function bodyPose(azimuth: number, elevation: number, angularRadius: number, restRadius: number, distance: number): (Vector3, CFrame, number)
	local center = direction(azimuth, elevation) * distance
	local slope = math.tan(math.rad(math.clamp(angularRadius, 0.05, 40)))
	return center, facing(center).Rotation, distance * slope / restRadius
end

-- ------------------------------------------------------------ 먼 배경
-- 성운: 아주 옅은 네온 원판을 여러 겹 겹침 (겹친 곳일수록 밝아짐). 뒤에 적은 것일수록 앞에 놓임.
-- 값 = 무더기 중심에서의 자리 { 왼쪽(+), 위(+), 지름, R, G, B, 투명도 }. 길이는 1350 스터드 거리에서 잰 값 (100 = 4.2도)
type Lobe = { number }
local LOBE_UNIT = NEBULA / 1350
local NEBULAE: { { Az: number, El: number, Lobes: { Lobe } } } = {
	{ -- 보랏빛 성운: +Z 외창 오른쪽 위 (고향 행성 위쪽). 오른쪽 아래로 옅은 꼬리 (꼬리의 원판도 절반쯤씩 겹쳐 끊겨 보이지 않게)
		Az = -16, El = 23,
		Lobes = {
			{ -340, -370, 150, 80, 70, 230, 0.955 },
			{ -270, -270, 190, 140, 70, 255, 0.95 },
			{ -170, -190, 250, 110, 70, 245, 0.95 },
			{ 0, 0, 440, 140, 70, 255, 0.94 },
			{ -120, 40, 340, 255, 70, 190, 0.94 },
			{ 130, -20, 360, 60, 110, 255, 0.94 },
			{ 40, 110, 280, 255, 130, 215, 0.95 },
			{ -60, -90, 290, 80, 70, 230, 0.95 },
			{ -230, 90, 240, 255, 70, 190, 0.95 },
			{ 250, -50, 260, 60, 110, 255, 0.95 },
			{ 120, 190, 180, 255, 130, 215, 0.95 },
			{ -30, 10, 200, 200, 140, 255, 0.93 },
			{ -30, 20, 96, 255, 210, 255, 0.88 },
		},
	},
	{ -- 청록 성운: -Z 외창 오른쪽 (바깥 시점에서는 로켓 오른쪽 위). 왼쪽 아래로 옅은 꼬리
		Az = 170, El = 21,
		Lobes = {
			{ 390, -400, 130, 60, 230, 170, 0.955 },
			{ 300, -330, 180, 50, 110, 255, 0.95 },
			{ 250, -230, 200, 40, 200, 220, 0.95 },
			{ 150, -150, 270, 50, 150, 240, 0.95 },
			{ 0, 0, 430, 40, 200, 220, 0.94 },
			{ 130, 30, 330, 50, 110, 255, 0.94 },
			{ -120, -30, 350, 60, 230, 170, 0.94 },
			{ -50, 110, 270, 120, 230, 255, 0.95 },
			{ 70, -100, 280, 120, 90, 255, 0.95 },
			{ 240, 70, 230, 50, 110, 255, 0.95 },
			{ -240, -40, 250, 60, 230, 170, 0.95 },
			{ -130, 180, 170, 120, 230, 255, 0.95 },
			{ 30, 0, 190, 130, 240, 240, 0.93 },
			{ 30, 10, 90, 215, 255, 250, 0.88 },
		},
	},
	{ -- 장밋빛 작은 성운: 바깥 시점에서 로켓 왼쪽. 왼쪽 아래로 옅은 꼬리
		Az = 246, El = 17,
		Lobes = {
			{ 170, -340, 130, 170, 90, 255, 0.955 },
			{ 130, -240, 170, 255, 90, 130, 0.95 },
			{ 60, -130, 230, 255, 120, 110, 0.95 },
			{ 0, 0, 310, 255, 90, 130, 0.94 },
			{ 110, 30, 240, 255, 170, 80, 0.94 },
			{ -100, -30, 250, 170, 90, 255, 0.94 },
			{ 30, 90, 170, 255, 150, 120, 0.95 },
			{ 10, 0, 150, 255, 170, 170, 0.93 },
			{ 20, 10, 72, 255, 225, 205, 0.88 },
		},
	},
}

-- 나선 은하의 자리 (-Z 외창 왼쪽 위, 바깥 시점에서는 로켓 바로 오른쪽 위).
-- 바깥 시점에서 화면 위쪽 글자판(제목·보유 코인)에 가리지 않게 높이각 24 도 아래에 둠
local GALAXY_AZ, GALAXY_EL = 195, 19

-- 반짝이는 별: { 방위, 높이각, 크기, 색 번호, 밝은 별(가로 빛줄기가 붙음) }.
-- 바깥 시점에서 로켓이 있는 쪽(방위 203~222)과 고향 행성이 보이는 쪽(+Z 외창 아래 가운데, 바깥 시점 왼쪽 아래)에는 두지 않음.
-- 마지막 둘은 바깥 시점의 로켓 오른쪽 아래를 채우는 별
local GLINT_COLORS = { rgb(220, 235, 255), rgb(255, 240, 200), rgb(255, 210, 235), rgb(200, 250, 255) }
local GLINTS: { { number } } = {
	{ -34, 28, 5.2, 1, 0 }, { -22, 9, 4.2, 2, 0 }, { 4, 34, 6.4, 4, 1 }, { 14, 19, 4.5, 3, 0 }, { 36, 30, 5, 1, 0 }, { 31, 6, 6, 2, 1 },
	{ 148, 30, 5, 2, 0 }, { 156, 8, 4.5, 4, 0 }, { 178, 34, 6.8, 1, 1 }, { 187, 11, 4.2, 3, 0 }, { 227, 21, 5.2, 4, 0 }, { 229, 6, 6, 1, 1 },
	{ 237, 25, 4.5, 2, 0 }, { 258, 22, 5.2, 3, 0 }, { 172, -10, 4.6, 2, 0 }, { 186, -22, 5, 4, 0 },
}
type Glint = { part: Part, base: number, rate: number, phase: number }
local glints: { Glint } = {}
local glintCursor = 0

local function buildFar(): Group
	local group = newGroup("Far")
	for _, nebula in ipairs(NEBULAE) do
		local frame = facing(direction(nebula.Az, nebula.El) * NEBULA)
		local count = #nebula.Lobes
		for i, lobe in ipairs(nebula.Lobes) do
			local toward = frame:PointToWorldSpace(Vector3.new(lobe[1] * LOBE_UNIT, lobe[2] * LOBE_UNIT, 0)).Unit
			local point = toward * (NEBULA + (count - i) * 0.6)
			local size = lobe[3] * LOBE_UNIT
			local piece = addSky(group, DISC, Vector3.new(FLAT, size, size), facing(point) * QUARTER, rgb(lobe[4], lobe[5], lobe[6]), lobe[7])
			piece.part.Name = "Nebula"
		end
	end

	-- 나선 은하: 비스듬히 누운 옅은 원반 두 겹(타원으로 보임), 밝은 중심, 두 갈래 팔을 따라 놓인 작은 별 무리
	local tilt = facing(direction(GALAXY_AZ, GALAXY_EL) * GALAXY) * CFrame.Angles(0, 0, math.rad(24))
	local lean = math.rad(64) -- 원반이 누운 각도: 세로가 가로의 cos 64도(0.44)배로 보임
	local normal = Vector3.new(0, math.sin(lean), -math.cos(lean))
	local function galaxyPart(shape: Enum.PartType, size: Vector3, offset: CFrame, color: Color3, transparency: number)
		local piece = addSky(group, shape, size, tilt * offset, color, transparency)
		piece.part.Name = "Galaxy"
	end
	for _, haze in ipairs({ { 80, 120, 130, 255, 0.9 }, { 50, 170, 150, 255, 0.86 } }) do
		-- 누운 원반은 앞뒤로 길므로, 가장 가까운 가장자리가 은하 중심 바로 뒤에 오게 뒤로 물림
		local back = haze[1] * math.sin(lean) + 3
		galaxyPart(DISC, Vector3.new(FLAT, 2 * haze[1], 2 * haze[1]), CFrame.new(0, 0, back) * axisAlong(normal), rgb(haze[2], haze[3], haze[4]), haze[5])
	end
	galaxyPart(DISC, Vector3.new(FLAT, 34, 34), CFrame.new(0, 0, LAYER) * QUARTER, rgb(255, 214, 180), 0.6)
	galaxyPart(DISC, Vector3.new(FLAT, 13, 13), CFrame.new(0, 0, LAYER / 2) * QUARTER, rgb(255, 244, 222), 0)
	local warm, cool = rgb(255, 232, 190), rgb(150, 170, 255)
	for arm = 0, 1 do
		for i = 1, 6 do
			local angle = arm * math.pi + 0.5 + i * 0.45
			local radius = 10 + i * 10.5
			local size = 5.4 - i * 0.5
			local offset = CFrame.new(math.cos(angle) * radius, math.sin(angle) * radius * math.cos(lean), 0)
			galaxyPart(BALL, Vector3.new(size, size, size), offset, warm:Lerp(cool, (i - 1) / 5), 0.05 + 0.08 * i)
		end
	end

	-- 반짝이는 별: 카메라를 바라보는 마름모. 밝은 별에는 가로로 긴 빛줄기
	for i, info in ipairs(GLINTS) do
		local face = facing(direction(info[1], info[2]) * GLINT)
		local color = GLINT_COLORS[info[4]]
		local size = info[3]
		local piece = addSky(group, BLOCK, Vector3.new(size, size, FLAT), face * CFrame.Angles(0, 0, math.rad(45)), color, 0)
		piece.part.Name = "Glint"
		table.insert(glints, { part = piece.part, base = 0, rate = 0.9 + (i % 5) * 0.35, phase = i * 1.7 })
		if info[5] == 1 then
			local flare = addSky(group, BLOCK, Vector3.new(size * 4.2, size * 0.16, FLAT), face * CFrame.new(0, 0, LAYER / 2), color, 0.35)
			flare.part.Name = "Glint"
			table.insert(glints, { part = flare.part, base = 0.35, rate = 0.9 + (i % 5) * 0.35, phase = i * 1.7 })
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
local REST = 100 -- 쉬는 자세의 반지름
-- SpaceZones 의 천체 이름 → 이 모듈의 묶음 이름
local BODY_GROUPS = { station = "Station", aurora = "Aurora", comet = "Comet", moon = "Moon", giant = "Giant" }

-- 버려진 궤도 정거장: 한 칸이 떨어져 나간 바퀴 모양 (이것만 입체). 고리는 XY 평면 (축 = Z)
local function buildStation(): Group
	local group = newGroup("Station")
	local hull = rgb(172, 180, 196)
	local dark = rgb(104, 112, 130)
	local function piece(shape: Enum.PartType, size: Vector3, offset: CFrame, color: Color3, transparency: number)
		addPiece(group, shape, size, ZERO, offset, 0, color, transparency)
	end
	local count = 10
	local length = 2 * math.pi * REST / count * 1.03
	for i = 0, count - 1 do
		if i ~= 3 then
			local offset = CFrame.Angles(0, 0, i / count * math.pi * 2) * CFrame.new(REST, 0, 0) * CFrame.Angles(0, 0, math.rad(90))
			piece(BLOCK, Vector3.new(length, 13, 16), offset, if i % 2 == 0 then hull else dark, 0)
		end
	end
	piece(DISC, Vector3.new(46, 40, 40), QUARTER, hull, 0) -- 가운데 통
	piece(BLOCK, Vector3.new(2 * REST - 14, 5, 5), CFrame.Angles(0, 0, math.rad(18)), dark, 0) -- 살
	piece(BLOCK, Vector3.new(2 * REST - 14, 5, 5), CFrame.Angles(0, 0, math.rad(108)), dark, 0)
	piece(BLOCK, Vector3.new(4, 4, 150), CFrame.new(), dark, 0) -- 축
	local panel = rgb(44, 96, 214)
	piece(BLOCK, Vector3.new(64, 1.2, 34), CFrame.new(0, 0, 62), panel, 0.1) -- 태양 전지판
	piece(BLOCK, Vector3.new(64, 1.2, 34), CFrame.new(0, 0, -62) * CFrame.Angles(0, 0, math.rad(40)), panel, 0.1)
	-- 아직 켜져 있는 창 불빛과 빨간 표시등
	local lamp = rgb(255, 196, 120)
	for _, turn in ipairs({ 0.3, 2.2, 4.1 }) do
		piece(BLOCK, Vector3.new(7, 3, 3), CFrame.Angles(0, 0, turn) * CFrame.new(REST, 0, 8.6), lamp, 0)
	end
	piece(BALL, Vector3.new(6, 6, 6), CFrame.new(0, 0, -77), rgb(255, 70, 60), 0)
	return group
end

-- 달: 그늘진 원판 위에 빛 받는 쪽 원판을 조금 비켜 겹치고(가장자리에 초승달 모양 그늘이 남음) 분화구를 얹음
local CRATERS = { { 0.38, 0.3, 0.3 }, { 0.62, -0.18, 0.2 }, { 0.05, -0.42, 0.24 }, { 0.52, 0.6, 0.16 }, { -0.25, 0.25, 0.12 } } -- { 왼쪽, 위, 지름 }
local function buildMoon(): Group
	local group = newGroup("Moon")
	flatDisc(group, 2 * REST, 0, 0, 0, rgb(124, 130, 158), 0)
	flatDisc(group, 1.72 * REST, 0.12 * REST, 0.07 * REST, 1, rgb(190, 196, 218), 0)
	for _, crater in ipairs(CRATERS) do
		flatDisc(group, crater[3] * REST, crater[1] * REST, crater[2] * REST, 2, rgb(150, 156, 184), 0)
	end
	return group
end

-- 고리 행성: 그늘·빛 두 겹 원판, 줄무늬 띠 3줄, 고리(위쪽 절반은 행성 뒤, 아래쪽 절반은 앞), 작은 위성 2개
local RING_TIP = { -31, -24.5, -14, 0, 14, 24.5, 31 } -- 고리 양 끝을 채우는 원판의 자리 (타원 매개각, 도)
local RING_ARM = { 34, 48, 66, 90 } -- 그 사이 팔을 잇는 판 조각의 경계 (4분의 1 바퀴, 도)
local function buildGiant(): Group
	local group = newGroup("Giant")
	local R = REST
	flatDisc(group, 2 * R, 0, 0, 0, rgb(186, 118, 88), 0)
	flatDisc(group, 1.72 * R, 0.12 * R, 0.07 * R, 1, rgb(240, 172, 120), 0)
	-- 띠: { 가운데 높이, 두께, 가로, R, G, B } (길이는 반지름의 배수). 빛 받는 쪽 원판 안에만 그려 가장자리 그늘이 남게 함
	for _, band in ipairs({ { 0.5, 0.2, 1.33, 255, 208, 160 }, { 0.12, 0.2, 1.66, 198, 112, 84 }, { -0.2, 0.14, 1.55, 255, 220, 176 } }) do
		flatSlab(group, band[3] * R, band[2] * R, 0.12 * R, band[1] * R, 0, 2, rgb(band[4], band[5], band[6]), 0)
	end
	-- 고리: 가운데 선이 타원(가로 반지름 a, 세로 b = a × q)이고 폭이 width 인 띠.
	-- 양 끝은 띠가 두껍고 급하게 휘어 판 조각을 이으면 톱니가 생기므로 원판을 겹쳐 둥글게 채우고, 완만한 위아래 팔만 판 조각으로 이음
	local a, q, width = 1.85 * R, 0.3, 0.6 * R
	local b = a * q
	local ring = rgb(226, 214, 255)
	local function thickness(t: number): number -- 가운데 선에 수직으로 잰 띠의 두께
		return width * q * a / math.sqrt(a * a * math.sin(t) ^ 2 + b * b * math.cos(t) ^ 2)
	end
	for side = 0, 1 do
		for _, degrees in ipairs(RING_TIP) do
			local t = side * math.pi + math.rad(degrees)
			local slant = math.abs(math.sin(t))
			-- 끝에서 멀어질수록 원판이 타원 바깥으로 조금 불거지므로 살짝 줄이고 안쪽으로 당김
			local diameter = thickness(t) * (1 - 0.1 * math.min(1, slant * 3))
			local inset = 1 - 0.01 * slant
			flatDisc(group, diameter, a * math.cos(t) * inset, b * math.sin(t) * inset, 3, ring, 0)
		end
	end
	for i = 1, #RING_ARM - 1 do
		local from, to = math.rad(RING_ARM[i]), math.rad(RING_ARM[i + 1])
		for _, span in ipairs({ { from, to }, { math.pi - to, math.pi - from }, { math.pi + from, math.pi + to }, { 2 * math.pi - to, 2 * math.pi - from } }) do
			local t0, t1 = span[1], span[2]
			local x0, y0, x1, y1 = a * math.cos(t0), b * math.sin(t0), a * math.cos(t1), b * math.sin(t1)
			local tm = (t0 + t1) / 2
			-- 가운데 선이 휘어 있으므로 판을 현과 호의 가운데에 둠
			local x, y = ((x0 + x1) / 2 + a * math.cos(tm)) / 2, ((y0 + y1) / 2 + b * math.sin(tm)) / 2
			local dx, dy = x1 - x0, y1 - y0
			local height = (thickness(t0) + thickness(t1)) / 2
			flatSlab(group, math.sqrt(dx * dx + dy * dy) * 1.04, height, x, y, math.atan2(dy, dx), if y > 0 then -1 else 3, ring, 0)
		end
	end
	addPiece(group, BALL, Vector3.new(0.17 * R, 0.17 * R, 0.17 * R), ZERO, CFrame.new(-2.75 * R, 0.55 * R, 0), 0, rgb(200, 230, 255), 0)
	addPiece(group, BALL, Vector3.new(0.11 * R, 0.11 * R, 0.11 * R), ZERO, CFrame.new(3 * R, -0.35 * R, 0), 0, rgb(255, 214, 170), 0)
	return group
end

-- 혜성: 머리와 둘레 빛, 뒤로 끄는 꼬리 3겹과 가는 빛줄기 (꼬리는 +X 방향으로 뻗음). 크기 1배 = BODY 거리에서의 스터드
local function buildComet(): Group
	local group = newGroup("Comet")
	local tails = { { 104, 12, 150, 215, 255, 0.72 }, { 168, 7.2, 165, 200, 255, 0.8 }, { 232, 3.6, 190, 170, 255, 0.86 } }
	for i, tail in ipairs(tails) do
		flatSlab(group, tail[1], tail[2], tail[1] / 2 + 3, 0, 0, i - 1, rgb(tail[3], tail[4], tail[5]), tail[6])
	end
	flatSlab(group, 184, 1.6, 95, 0, math.rad(4), 3, rgb(120, 190, 255), 0.7)
	flatDisc(group, 34, 0, 0, 4, rgb(150, 220, 255), 0.78)
	flatDisc(group, 14.5, 0, 0, 5, rgb(214, 248, 255), 0)
	return group
end

-- 혜성 꼬리가 뻗는 쪽: 지나온 쪽 (길의 처음 자리 쪽)
local cometTail = Vector3.new(1, 0, 0)

-- 혜성의 회전: +Z 가 카메라 반대쪽, +X 가 꼬리 쪽 (시선에 수직인 면 위로 눕힘)
local function cometRotation(center: Vector3): CFrame
	local away = center.Unit
	local tail = cometTail - away * cometTail:Dot(away)
	if tail.Magnitude < 1e-4 then
		return facing(center).Rotation
	end
	tail = tail.Unit
	return CFrame.fromMatrix(ZERO, tail, away:Cross(tail), away)
end

-- 오로라 장막: 양쪽 외창 위에 두 무더기씩. 한 무더기 = 서로 겹치는 좁고 긴 빛살 6줄 + 아래 끝을 따라 밝은 단 하나.
-- 빛살은 높이가 들쭉날쭉하고 아래 끝이 물결치며, 겹친 곳(아래쪽)일수록 밝음. 아래 끝을 축으로 부채꼴로 조금 벌어져 천천히 일렁임.
-- 바깥 시점에서 로켓이 있는 쪽을 피해 -Z 쪽 장막은 조금 오른쪽으로 둠
type Ray = {
	piece: Piece,
	azimuth: number,
	lift: number, -- 장막 높이각에 더하는 값(도)
	width: number,
	height: number,
	distance: number,
	tilt: number, -- 늘 기울어 있는 각(라디안, + 는 위 끝이 오른쪽으로)
	sway: number, -- 일렁이는 폭(라디안). 0 = 아래 끝의 단 (늘어나지도 않음)
	phase: number,
	applied: number,
}
local rays: { Ray } = {}
local CURTAINS = { -24, 22, 156, 190 } -- 장막 가운데의 방위
local RAY_HEIGHTS = { 0.5, 0.85, 1, 0.7, 0.92, 0.55 } -- 빛살 높이 비율
local RAY_STEP = 2.3 -- 빛살 사이 간격(도). 빛살 너비(2.6~3.9도)보다 좁아 서로 겹침

local function buildAurora(): Group
	local group = newGroup("Aurora")
	local green, teal, violet = rgb(90, 255, 170), rgb(70, 220, 255), rgb(170, 120, 255)
	local rng = Random.new(2031)
	local function addRay(azimuth: number, lift: number, width: number, height: number, tilt: number, sway: number, color: Color3, transparency: number)
		local piece = addSky(group, BLOCK, Vector3.new(width, height, FLAT), CFrame.new(), color, transparency)
		table.insert(rays, {
			piece = piece,
			azimuth = azimuth,
			lift = lift,
			width = width,
			height = height,
			distance = AURORA + #rays * 0.3,
			tilt = tilt,
			sway = sway,
			phase = rng:NextNumber(0, 6.28),
			applied = height,
		})
	end
	local count = #RAY_HEIGHTS
	for index, azimuth in ipairs(CURTAINS) do
		local center = azimuth + rng:NextNumber(-3, 3)
		local lift = rng:NextNumber(-3, 5)
		local tall = rng:NextNumber(140, 200)
		local ripple = rng:NextNumber(0, 6.28)
		local from = if index % 2 == 1 then green else teal
		local to = if index % 2 == 1 then teal else violet
		for i = 1, count do
			local along = i - (count + 1) / 2 -- 장막 가운데에서 몇 번째 (-2.5 ~ 2.5, + 가 왼쪽)
			local height = tall * RAY_HEIGHTS[i] * rng:NextNumber(0.9, 1.1)
			local foot = lift + 1.2 * math.sin(ripple + i * 1.3)
			local color = from:Lerp(to, (i - 1) / (count - 1))
			addRay(center + along * RAY_STEP, foot, rng:NextNumber(20, 30), height, math.rad(-1.5 * along), math.rad(4), color, rng:NextNumber(0.84, 0.9))
		end
		-- 아래 끝의 밝은 단: 빛살들을 가로질러 한 장막으로 묶음
		addRay(center, lift, 122, 12, 0, 0, from:Lerp(to, 0.5):Lerp(Color3.new(1, 1, 1), 0.35), 0.74)
	end
	return group
end

-- elevation = 장막 아래 끝의 높이각(도), stretch = 빛살 높이 배율
local function placeAurora(elevation: number, stretch: number, clock: number)
	for _, ray in ipairs(rays) do
		local height = if ray.sway > 0 then ray.height * stretch else ray.height
		if math.abs(height - ray.applied) > 0.01 * ray.height then
			ray.applied = height
			ray.piece.part.Size = Vector3.new(ray.width, height, FLAT)
		end
		local foot = direction(ray.azimuth, elevation + ray.lift) * ray.distance
		local lean = ray.tilt + ray.sway * math.sin(clock * 0.35 + ray.phase)
		-- 아래 끝(foot)을 축으로 기울임: 카메라를 바라보게 세운 뒤 시선 둘레로 돌리고, 그 방향으로 높이의 절반만큼 올림
		ray.piece.rel = CFrame.lookAt(foot, Vector3.new(0, foot.Y, 0)) * CFrame.Angles(0, 0, lean) * CFrame.new(0, ray.applied / 2, 0)
	end
	groups.Aurora.moved = true
end

-- ------------------------------------------------------------ 안정권: 빛의 막, 잔물결, 새벽별
-- 빛의 막: 충격파 면(아래에서 올라오는 붉은 판)과 짝을 이루는, 위에서 내려오는 빛나는 판. 로켓 축을 가운데로 세계에 놓임.
-- 옅은 원판 5겹을 가운데로 갈수록 작게, 조금씩 높게 쌓아 둥근 천장처럼 보임 (가운데일수록 밝고 금빛, 가장자리는 청록).
-- 탈출한 뒤에는 납작하게 겹쳐 발아래 빛의 바다가 됨. 값 = { 지름, R, G, B, 투명도 }
-- 투명도: 네온은 겹칠수록 하얗게 밝아짐. 이보다 진하면(0.88) 실제 화면에서 막 뒤의 은하·성운과 위쪽 제목 글자가 묻힘 (Studio 에서 봄)
local VEIL_LAYERS = {
	{ 2040, 60, 220, 255, 0.915 },
	{ 1720, 90, 235, 240, 0.92 },
	{ 1400, 130, 245, 230, 0.92 },
	{ 1040, 200, 245, 205, 0.915 },
	{ 640, 255, 236, 180, 0.9 },
}
local VEIL_GAP = 14 -- 내려오는 동안 겹 사이 높이 차이 (둥근 천장)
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
	local face = facing(direction(190, 6.5) * DAWN)
	addSky(group, DISC, Vector3.new(FLAT, 80, 80), face * CFrame.new(0, 0, 3 * LAYER) * QUARTER, rgb(255, 200, 150), 0.88)
	addSky(group, DISC, Vector3.new(FLAT, 38, 38), face * CFrame.new(0, 0, 2 * LAYER) * QUARTER, rgb(255, 226, 170), 0.72)
	addSky(group, DISC, Vector3.new(FLAT, 16, 16), face * CFrame.new(0, 0, LAYER) * QUARTER, rgb(255, 244, 214), 0)
	addSky(group, BLOCK, Vector3.new(180, 2.4, FLAT), face * CFrame.new(0, 0, LAYER / 2), rgb(255, 240, 210), 0.5)
	addSky(group, BLOCK, Vector3.new(2.4, 104, FLAT), face, rgb(255, 240, 210), 0.6)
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

local function paint(part: Part, shape: Enum.PartType, size: Vector3, color: Color3, transparency: number)
	part.Shape = shape
	part.Size = size
	part.Color = color
	part.Material = NEON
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
		paint(d.a, BLOCK, Vector3.new(length, 0.8, width), rgb(132, 138, 152), 0)
		paint(d.b, BLOCK, Vector3.new(1.6, 1.6, 1.6), rgb(255, 150, 60), 0)
		d.offset = CFrame.new(length * 0.4, 0.9, width * 0.3)
	else
		-- 부러진 뼈대와 전지판 조각
		local length = rng:NextNumber(14, 26)
		paint(d.a, BLOCK, Vector3.new(2, length, 2), rgb(156, 158, 170), 0)
		paint(d.b, BLOCK, Vector3.new(9, 0.6, 6), rgb(48, 96, 214), 0.1)
		d.offset = CFrame.new(4, length * 0.35, 0) * CFrame.Angles(0.5, 0.2, 0)
	end
	return 0.3, 1.1
end

DRIFT_KINDS.sat = function(d, rng)
	-- 위성: 금빛 몸통과 푸른 전지판
	local body = rng:NextNumber(5, 7)
	paint(d.a, BLOCK, Vector3.new(body, body, body * 1.5), rgb(214, 182, 118), 0)
	paint(d.b, BLOCK, Vector3.new(rng:NextNumber(26, 34), 0.5, 8), rgb(48, 96, 214), 0.1)
	d.offset = CFrame.new()
	return 0.1, 0.4
end

DRIFT_KINDS.mote = function(d, rng)
	-- 오로라 빛 알갱이: 작은 빛과 둘레 빛
	local size = rng:NextNumber(4, 8)
	local color = MOTE_COLORS[rng:NextInteger(1, #MOTE_COLORS)]
	paint(d.a, BALL, Vector3.new(size, size, size), color, 0)
	paint(d.b, BALL, Vector3.new(size * 2.6, size * 2.6, size * 2.6), color, 0.82)
	d.offset = CFrame.new()
	return 0, 0
end

DRIFT_KINDS.ice = function(d, rng)
	-- 얼음 파편: 길쭉한 얼음과 반짝이는 조각
	local length = rng:NextNumber(14, 30)
	paint(d.a, BLOCK, Vector3.new(rng:NextNumber(5, 10), length, rng:NextNumber(4, 8)), rgb(190, 235, 255), 0.25)
	paint(d.b, BLOCK, Vector3.new(rng:NextNumber(3, 5), rng:NextNumber(8, 14), rng:NextNumber(3, 5)), rgb(170, 240, 255), 0.35)
	d.offset = CFrame.new(3, length * 0.2, 2) * CFrame.Angles(0.6, 0.3, 0.9)
	return 0.2, 0.8
end

DRIFT_KINDS.rock = function(d, rng)
	-- 바위: 두 덩이를 비스듬히 붙임. 셋에 하나는 빛나는 수정이 박혀 있음
	local size = Vector3.new(rng:NextNumber(14, 30), rng:NextNumber(10, 22), rng:NextNumber(12, 24))
	paint(d.a, BLOCK, size, rgb(138, 124, 116), 0)
	if rng:NextNumber() < 0.35 then
		paint(d.b, BLOCK, Vector3.new(3, rng:NextNumber(10, 16), 3), rgb(120, 240, 255), 0.1)
		d.offset = CFrame.new(size.X * 0.2, size.Y * 0.5, 0) * CFrame.Angles(0.3, 0, 0.4)
	else
		local lump = rng:NextNumber(8, 16)
		paint(d.b, BLOCK, Vector3.new(lump, lump, lump), rgb(104, 92, 90), 0)
		d.offset = CFrame.new(size.X * 0.4, size.Y * 0.25, size.Z * 0.2) * CFrame.Angles(0.7, 0.5, 0.3)
	end
	return 0.15, 0.6
end

DRIFT_KINDS.shard = function(d, rng)
	-- 빛나는 수정: 긴 수정과 비스듬히 엇갈린 작은 수정
	local color = SHARD_COLORS[rng:NextInteger(1, #SHARD_COLORS)]
	local length = rng:NextNumber(22, 40)
	local width = rng:NextNumber(4, 7)
	paint(d.a, BLOCK, Vector3.new(width, length, width), color, 0.15)
	paint(d.b, BLOCK, Vector3.new(3, rng:NextNumber(14, 22), 3), color:Lerp(Color3.new(1, 1, 1), 0.4), 0.3)
	d.offset = CFrame.new(width * 0.6, -length * 0.15, 0) * CFrame.Angles(0, 0, 0.6)
	return 0.1, 0.5
end

DRIFT_KINDS.light = function(d, rng)
	-- 안정권의 빛 알갱이
	local size = rng:NextNumber(5, 9)
	local color = LIGHT_COLORS[rng:NextInteger(1, #LIGHT_COLORS)]
	paint(d.a, BALL, Vector3.new(size, size, size), color, 0)
	paint(d.b, BALL, Vector3.new(size * 3, size * 3, size * 3), color, 0.84)
	d.offset = CFrame.new()
	return 0, 0
end

-- 물체가 놓일 방향(라디안).
--  · 선실 시점: 두 외창 앞(+Z, -Z)에 몰아 둠
--  · 바깥 시점: 카메라가 있는 쪽에만 둠. 화질이 낮은 기기는 500 스터드보다 먼 파트를 그리지 않는데,
--    로켓 뒤쪽 물체는 바깥 시점 카메라에서 600 스터드가 넘어 안 보이기 때문
-- 어느 시점이든 바깥 시점 카메라 가까이와, 그 카메라가 로켓을 보는 길목으로는 지나가지 않게 다시 뽑음
local function driftAngle(radius: number): number
	local outsideView = anchor.X * anchor.X + anchor.Z * anchor.Z > 120 * 120 -- 카메라가 선체 밖
	for _ = 1, 12 do
		local azimuth
		if outsideView then
			azimuth = OUTSIDE_AZ + random:NextNumber(-DRIFT_FAN, DRIFT_FAN)
		elseif random:NextNumber() < 0.45 then
			azimuth = random:NextNumber(-48, 48)
		else
			azimuth = random:NextNumber(130, 250)
		end
		local angle = math.rad(azimuth)
		local dx = math.sin(angle) * radius - OUTSIDE_X
		local dz = math.cos(angle) * radius - OUTSIDE_Z
		-- 카메라에서 로켓 축 쪽으로 잰 거리(along)와, 그 선에서 옆으로 벗어난 거리(side)
		local along = -(dx * OUTSIDE_X + dz * OUTSIDE_Z) / OUTSIDE_RANGE
		local side = math.abs(dx * OUTSIDE_Z - dz * OUTSIDE_X) / OUTSIDE_RANGE
		local between = along > 0 and along < OUTSIDE_RANGE
		if math.sqrt(dx * dx + dz * dz) > DRIFT_CLEARANCE and not (between and side < DRIFT_CORRIDOR) then
			return angle
		end
	end
	-- 열두 번 다 걸렸을 때: 늘 비어 있는 자리 (바깥 시점은 부채꼴의 끝, 선실 시점은 -Z 외창 정면)
	return if outsideView then math.rad(OUTSIDE_AZ + DRIFT_FAN) else math.pi
end

local function park(d: Drifter)
	if d.kind ~= "" then
		d.kind = ""
		d.a.Transparency = 1
		d.b.Transparency = 1
	end
end

-- 위(또는 처음에는 아무 높이)에서 지금 거리의 물체로 다시 나옴. 그 거리에서 쓰지 않는 칸은 쉼.
-- 로켓 축에서의 거리: 외창으로 내다볼 때 하늘 조각(가장 가까운 것이 400)보다 늘 앞에 있도록 300 안쪽
local function respawn(d: Drifter, slot: number, km: number, escapeKm: number)
	local kind = SpaceZones.driftKind(slot, km, escapeKm)
	local build = DRIFT_KINDS[kind]
	if build == nil then
		park(d)
		return
	end
	d.kind = kind
	local slow, fast = build(d, random)
	d.spinRate = if fast > 0 then random:NextNumber(slow, fast) else 0
	local nearGlow = kind == "mote" or kind == "light"
	d.radius = if nearGlow then random:NextNumber(110, 280) else random:NextNumber(160, 300)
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
local spaceSince = -1 -- 이번 비행에서 대기권 끝을 넘은 시각 (os.clock, 아직이면 -1)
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
	cometTail = direction(first.Az, first.El) - direction(last.Az, last.El)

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
	local clock = os.clock()
	-- 대기권 끝을 넘은 시각: 느린 로켓도 늦어도 Config.Space.FadeSeconds 안에 우주 배경이 다 나타나게 (SpaceZones.shown)
	if inFlight and km >= SpaceZones.startKm() then
		if spaceSince < 0 then
			spaceSince = clock
		end
	else
		spaceSince = -1
	end
	local shown = if inFlight then SpaceZones.shown(km, if spaceSince >= 0 then clock - spaceSince else nil) else 0
	if shown <= 0 then
		if active then
			hideAll()
		end
		return
	end
	local escapeKm = State.rules().EscapeKm
	local escaped = State.flag("Escaped")
	local safety = if escaped then 1 else SpaceZones.safety(km, escapeKm)
	local endingView = State.caught() and State.aboard() -- 잡힌 판의 엔딩·정산 (바깥 엔딩 카메라)
	local camera = Workspace.CurrentCamera
	anchor = if camera then camera.CFrame.Position else ORIGIN

	if not active then
		active = true
		fillDrift(km, escapeKm)
	end

	-- 먼 배경
	local far = groups.Far
	show(far, shown)
	if far.shown > 0 then
		follow(far)
		twinkle(clock)
	end

	-- 큰 천체
	for _, body in ipairs(SpaceZones.bodies()) do
		local group = groups[BODY_GROUPS[body.Id]]
		local fade, azimuth, elevation, size = SpaceZones.pose(body, km)
		show(group, fade * shown)
		if group.shown > 0 then
			if body.Id == "station" then
				stationTurn += dt * 0.12
				local center, rotation, scale = bodyPose(azimuth, elevation, size, REST, STATION)
				pose(group, center, rotation * CFrame.Angles(math.rad(50), math.rad(-16), 0) * CFrame.Angles(0, 0, stationTurn), scale)
			elseif body.Id == "moon" then
				pose(group, bodyPose(azimuth, elevation, size, REST, BODY))
			elseif body.Id == "giant" then
				local center, rotation, scale = bodyPose(azimuth, elevation, size, REST, BODY)
				pose(group, center, rotation * CFrame.Angles(0, 0, math.rad(18)), scale)
			elseif body.Id == "comet" then
				local center = direction(azimuth, elevation) * BODY
				pose(group, center, cometRotation(center), size)
			elseif body.Id == "aurora" then
				placeAurora(elevation, size, clock)
			end
			follow(group)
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
	local dawn = groups.Dawn
	show(dawn, if escaped and burstAt > 0 then shown * smooth((clock - burstAt - 0.4) / 1.6) else 0)
	if dawn.shown > 0 then
		follow(dawn)
	end
end

-- 검사용
Cosmos._internal = {
	groups = groups,
	drifters = drifters,
	direction = direction,
	bodyPose = bodyPose,
	distances = { station = STATION, body = BODY, reach = REACH, aurora = AURORA, dawn = DAWN, glint = GLINT, galaxy = GALAXY, nebula = NEBULA },
	anchor = function(): Vector3
		return anchor
	end,
	veilY = function(): number
		return veilY
	end,
}

return Cosmos
