-- 대기권 풍경: 하늘 그림 앞에서 움직이는 대기 물체 (Nick 12-10 "하늘 더 다양하게 구성할것, 대기 움직이는건 오브젝트들을
-- 스튜디오상에서 넣어서 자연스럽게 구성"). 로켓은 원점에 서 있으므로 풍경 쪽을 움직입니다.
-- 발사장과 대기권(스테이지 1~4, 100 km까지)에서 보이고, 무엇이 나오는지는 행성·단계마다 다름 (표는 shared/AirScenes.luau):
--  · 구름: 가장자리가 부드러운 빛 덩이 여러 장을 겹친 덩어리(뭉게구름·탑구름·폭풍 구름 둑·연기 기둥)와 가늘고 긴 새털구름.
--    덩이마다 위는 밝고 아래는 어두워 하늘 그림 속 구름과 자연스럽게 이어짐. 발사 전에는 먼 하늘에서 바람을 타고 옆으로 천천히 흐르고,
--    날아오르면 로켓이 오르는 빠르기만큼 아래로 흘러 지나감 (가까운 구름은 빠르게, 먼 구름은 천천히 지나가 보임).
--    아래로 다 지나가면 지금 단계의 구름으로 위에서 다시 나옴 → 높이 오를수록 위에서 다음 단계의 구름이 내려옴.
--    색은 그 행성·단계 하늘 그림에서 뽑은 색
--    발사 전의 구름은 먼 하늘의 것: 카메라에서 본 방향을 지킨 채 카메라를 따라다녀, 걸어다니거나 시점을 바꿔도, 시작 화면 카메라가
--    로켓 둘레를 돌아도 제자리에 떠 있는 먼 구름으로 보임 (로켓·발사탑 앞에는 놓이지 않음). 날아오르면 낮게 떠 있던 것부터 하나씩
--    수평선 아래로 가라앉으며 사라지고, 사라진 칸을 이어받은 구름이 위에서 차례로 흘러 들어옴 (하늘이 한꺼번에 비지 않음).
--    하늘 그림을 못 받아 예전 하늘인 밤 행성의 발사장에서는 그 행성의 바깥 빛 색으로 어둡게 (그림이 씌워지면 그림 색 그대로)
--  · 부스러기: 그 행성의 것(용암 돌·얼음 조각·나뭇잎·사암·수정·물방울, 불티·눈송이·포자…)이 구름보다 가까이에서 빠르게 지나감
--  · 번개(폭풍 구름층): Backdrop 이 번개를 치는 순간 보이는 폭풍 구름 하나가 속에서 번쩍이고 번개 줄기가 내려침.
--    그 사이사이 다른 구름 속이 소리 없이 번쩍임
--  · 오로라(오로라 하늘): 창 위쪽 하늘에 일렁이는 빛 장막 (카메라를 따라다니는 먼 하늘의 것. 구름과 같은 부드러운 빛 띠를 더하기 섞기로)
-- 선실 외창 너머로 보이는 것과 바깥 시점에서 보이는 것은 같은 물체입니다(시점마다 따로 두지 않음). 다만 두는 자리는 지금 시점을 따름:
--  선실 시점이면 두 외창 앞, 바깥 시점이면 카메라가 있는 쪽 (화질이 낮은 기기는 카메라에서 500 스터드보다 먼 파트를 그리지 않음).
--  바깥 시점 카메라를 덮거나 카메라와 로켓 사이를 가리는 자리에는 두지 않고, 시점을 바꿔 그렇게 된 구름은 흐려지며 자리를 옮김.
-- 폰 사양: 이미지 에셋·입자·조명 없음. 구름 한 덩어리 = 안 보이는 파트 1개 + 빛 띠(Beam) 7장까지 (한 장이 네모 한 칸, 그림은 엔진 기본
-- 부드러운 빛 덩이라 받을 것이 없음), 덩어리 12개까지. 오로라 = 파트 1개 + 빛 띠 28장. 부스러기 8개 × 파트 2 + 번개 줄기 파트 6.
-- 매 프레임 옮기는 것은 구름 덩어리마다 파트 1개 + 부스러기 + (오로라가 뜬 동안) 빛살 위 끝 24곳.
-- 대기권 밖에서는 Workspace 에서 빼 둠. Backdrop 의 예전 구름 공 9개는 이 모듈이 켜지면 안 씀.
-- 전부 내 화면에서만 만들고 움직이는 것이라 다른 사람에게 영향이 없습니다.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AirScenes = require(Shared:WaitForChild("AirScenes"))
local Config = require(Shared:WaitForChild("Config"))
local Planets = require(Shared:WaitForChild("Planets"))
local Route = require(Shared:WaitForChild("Route"))

local Backdrop = require(script.Parent:WaitForChild("Backdrop"))
local Planet = require(script.Parent:WaitForChild("Planet"))
local State = require(script.Parent:WaitForChild("State"))

local AirScene = {}

local C = Config.AirScene
local W = Config.World
-- 하늘 그림이 선명한 색이라, 풍경도 빛을 받지 않고 제 색 그대로 보이게 함 (밤 행성·어두운 단계에서도 그림과 같은 색):
-- 파트는 네온, 구름 빛 띠는 조명 영향 0
local NEON = Enum.Material.Neon
local BALL = Enum.PartType.Ball
local BLOCK = Enum.PartType.Block

local OUTSIDE_X, OUTSIDE_Z = W.OutsideCamera[1], W.OutsideCamera[3]
local GOLDEN = 137.508 -- 황금각(도): 칸마다 이만큼씩 건너뛰면 몇 칸을 쓰든 둘레에 고르게 퍼짐
local WHITE = Color3.new(1, 1, 1)
local ORIGIN = Vector3.new(0, 132, 0) -- 카메라가 없을 때의 기준 자리: 선실 가운데
local MAX_LOBES = 7 -- 구름 한 덩어리의 빛 덩이 수 상한
local STEPS = 16 -- 보이는 정도는 이 단계로만 바꿈 (조금씩 바뀔 때마다 모든 파트를 건드리지 않게)
local NIGHT_STEPS = 8 -- 발사 전 구름을 어둡게 하는 정도도 이 단계로만 바꿈
local BOLT_PARTS = 6

local random = Random.new()
local container: Folder

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local function color(c: { number }): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end

local function newPart(name: string, shape: Enum.PartType, parent: Instance?): Part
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
	part.Material = NEON
	part.Size = Vector3.new(4, 4, 4)
	part.Transparency = 1
	part.CFrame = CFrame.new(0, C.Top, 0)
	part.Parent = parent
	return part
end

-- ------------------------------------------------------------ 구름 모양
-- 구름 한 덩어리 = 가장자리가 부드러운 빛 덩이 여러 장을 겹친 것. 빛 덩이 한 장 = 늘 카메라를 보는 빛 띠(Beam) 한 토막에
-- 엔진 기본 부드러운 그림(C.Texture)을 입힌 것이라, 가장자리가 흐릿해 하늘 그림 속 구름과 자연스럽게 섞임.
-- 덩이 하나 = { 가로 자리, 높이, 앞뒤 자리, 너비, 키, 색 } : 자리와 크기는 구름 너비에 대한 비율, 색은 0(밝은 쪽) ~ 1(어두운 쪽).
-- 덩이마다 위는 밝고 아래는 어둡게 물들여(빛 띠 색이 위→아래로 바뀜), 빛을 받지 않는 색인데도 위에서 빛을 받은 덩어리로 보임.
-- 새털구름(Streak)은 옆으로 누운 가늘고 긴 줄 = { 가로 자리, 높이, 앞뒤 자리, 길이, 굵기, 색 }
-- Width = 구름 너비(스터드)의 범위, Alpha = 불투명도, Storm = 번개가 치는 구름
type Shape = { Width: { number }, Alpha: number, Storm: boolean, Streak: boolean, Lobes: { { number } } }
local SHAPES: { [string]: Shape } = {
	-- 뭉게구름: 바닥은 평평하고 위는 봉긋봉긋
	puff = { Width = { 84, 132 }, Alpha = 1, Storm = false, Streak = false, Lobes = {
		{ 0.00, 0.00, 0.00, 0.96, 0.34, 0.70 },
		{ -0.26, 0.07, 0.04, 0.50, 0.36, 0.45 },
		{ 0.25, 0.08, -0.04, 0.54, 0.40, 0.40 },
		{ 0.00, 0.16, 0.02, 0.56, 0.46, 0.20 },
		{ -0.14, 0.26, -0.03, 0.34, 0.30, 0.05 },
		{ 0.13, 0.30, 0.03, 0.32, 0.30, 0.00 },
	} },
	-- 탑구름: 어두운 바닥에서 위로 높이 쌓이고 꼭대기는 옆으로 퍼진 소나기구름
	tower = { Width = { 84, 118 }, Alpha = 1, Storm = true, Streak = false, Lobes = {
		{ 0.00, 0.00, 0.00, 1.00, 0.36, 0.90 },
		{ -0.22, 0.14, 0.04, 0.56, 0.44, 0.70 },
		{ 0.22, 0.16, -0.04, 0.60, 0.46, 0.65 },
		{ 0.02, 0.42, 0.02, 0.62, 0.52, 0.42 },
		{ -0.06, 0.72, -0.02, 0.54, 0.48, 0.24 },
		{ 0.08, 0.98, 0.02, 0.60, 0.44, 0.10 },
		{ 0.00, 1.16, 0.00, 0.96, 0.30, 0.00 },
	} },
	-- 폭풍 구름 둑: 낮고 넓게 깔린 먹구름
	bank = { Width = { 150, 210 }, Alpha = 1, Storm = true, Streak = false, Lobes = {
		{ -0.36, 0.00, 0.03, 0.42, 0.22, 0.80 },
		{ -0.12, 0.01, -0.04, 0.50, 0.26, 0.68 },
		{ 0.14, 0.00, 0.04, 0.50, 0.25, 0.72 },
		{ 0.37, 0.00, -0.03, 0.40, 0.21, 0.82 },
		{ -0.20, 0.10, 0.00, 0.34, 0.22, 0.26 },
		{ 0.06, 0.12, 0.02, 0.36, 0.24, 0.12 },
		{ 0.26, 0.09, -0.02, 0.28, 0.18, 0.30 },
	} },
	-- 연기 기둥: 바람에 기울어 오르며 위로 갈수록 부풀어 퍼짐
	plume = { Width = { 46, 68 }, Alpha = 1, Storm = false, Streak = false, Lobes = {
		{ 0.00, 0.00, 0.00, 0.60, 0.66, 1.00 },
		{ 0.08, 0.46, 0.03, 0.74, 0.76, 0.80 },
		{ 0.24, 0.98, -0.03, 0.92, 0.90, 0.60 },
		{ 0.48, 1.56, 0.03, 1.14, 1.04, 0.38 },
		{ 0.84, 2.14, 0.00, 1.36, 1.10, 0.18 },
		{ 1.30, 2.56, -0.04, 1.30, 0.86, 0.05 },
	} },
	-- 새털구름: 높은 하늘의 옅고 긴 구름 줄
	wisp = { Width = { 150, 230 }, Alpha = 0.6, Storm = false, Streak = true, Lobes = {
		{ 0.00, 0.00, 0.00, 1.00, 0.10, 0.2 },
		{ 0.18, 0.05, 0.05, 0.66, 0.08, 0 },
		{ -0.22, -0.045, -0.04, 0.56, 0.07, 0.4 },
		{ 0.30, -0.08, 0.02, 0.42, 0.06, 0.3 },
	} },
}

-- 발사 전에는 먼 하늘에 뭉게구름(과 새털구름)만 떠 있음 (연기 기둥·폭풍 구름은 날아오른 뒤 아래에서부터 지나감)
local PAD_KINDS: { [string]: string } = { plume = "puff", tower = "puff", bank = "puff" }
local STREAK_TILT = 6 -- 새털구름 줄이 기우는 각(도)의 한도

-- 모양이 차지하는 범위(너비에 대한 비율): { 가운데 높이, 높이의 절반, 가운데 가로 자리, 가로 절반 }.
-- 구름의 자리(x, y, z)는 이 범위의 가운데
local EXTENTS: { [string]: { number } } = {}
for kind, shape in pairs(SHAPES) do
	local low, high, left, right, deep = math.huge, -math.huge, math.huge, -math.huge, 0
	for _, lobe in ipairs(shape.Lobes) do
		local reach = lobe[4] / 2
		local rise = if shape.Streak then lobe[5] / 2 + reach * math.tan(math.rad(STREAK_TILT)) else lobe[5] / 2
		low = math.min(low, lobe[2] - rise)
		high = math.max(high, lobe[2] + rise)
		left = math.min(left, lobe[1] - reach)
		right = math.max(right, lobe[1] + reach)
		deep = math.max(deep, math.abs(lobe[3]) + (if shape.Streak then 0 else reach))
	end
	EXTENTS[kind] = { (low + high) / 2, (high - low) / 2, (left + right) / 2, math.max((right - left) / 2, deep) }
end

-- ------------------------------------------------------------ 구름
type Lobe = {
	beam: Beam,
	head: Attachment, -- 위 끝 (새털구름은 줄의 한쪽 끝)
	foot: Attachment, -- 아래 끝 (새털구름은 다른 쪽 끝)
	top: Color3, -- 위 끝의 색 (꾸민 색. 발사 전의 밤 색은 빛 띠에 칠할 때 곱함)
	low: Color3, -- 아래 끝의 색
}
type Cloud = {
	anchor: Part, -- 빛 덩이들이 붙어 있는 안 보이는 파트. 구름을 옮길 때는 이 파트만 옮김
	lobes: { Lobe },
	used: number, -- 지금 쓰는 덩이 수
	kind: string, -- "" = 쉬는 중 (안 보임)
	key: string, -- 나올 때의 풍경 (행성:단계)
	storm: boolean,
	alpha: number, -- 다 나타났을 때의 불투명도
	x: number,
	y: number, -- 덩어리의 위아래 가운데
	z: number,
	half: number, -- 가로 절반 (로켓 축 쪽에서 본 너비의 절반)
	tall: number, -- 높이의 절반
	speed: number, -- 흐르는 빠르기 배율
	fade: number, -- 나타난 정도 0~1
	out: boolean, -- 흐려지며 사라지는 중 (다 사라지면 다시 나옴)
	far: boolean, -- 발사 전에 나온 먼 하늘의 구름: 자리(x, y, z)는 카메라에서 본 방향(az, el)으로 매 프레임 정함
	az: number, -- 먼 구름: 카메라에서 본 방위(라디안, 0 = +Z, +X 쪽으로 +)
	el: number, -- 먼 구름: 올려본 각(라디안)
	spin: number, -- 먼 구름: 바람을 타고 방위가 돈 만큼 덩어리도 돌려 둠 (늘 넓은 쪽이 카메라를 향하게)
	drop: number, -- 먼 구름: 날아오른 뒤 가라앉은 높이
	sink: number, -- 먼 구름: 이만큼 가라앉으면 사라짐 (날아오르는 순간 낮게 떠 있던 것부터 차례로 정함)
	cover: number, -- 먼 구름: 로켓·발사탑 앞에 놓여 가려진 정도의 반대 (1 = 다 보임, 0 = 가려짐)
	night: number, -- 먼 구름: 색에 곱해 둔 밤 색의 세기 0~1 (0 = 꾸민 색 그대로)
	relay: number, -- 먼 구름이 가라앉아 사라진 칸: 이 칸을 이어받는 구름이 위쪽 끝에서 이만큼 위에서 들어옴 (-1 = 이어받는 칸이 아님)
	q: number, -- 마지막으로 빛 띠에 넣은 보이는 단계 (0~STEPS)
	glow: Color3,
	flashUntil: number,
	flashLevel: number, -- 번쩍이는 세기 0~1
	flashShown: number,
}
local clouds: { Cloud } = {}

local function gap(x: number, z: number, cx: number, cz: number, half: number): number
	local dx, dz = x - cx, z - cz
	return math.sqrt(dx * dx + dz * dz) - half
end

-- 카메라(cx, cz)와 로켓 축 사이 길목에 걸리는지: 둘을 잇는 선에서 구름 가장자리까지가 C.Corridor 보다 가까움
local function inCorridor(x: number, z: number, cx: number, cz: number, half: number): boolean
	local range = math.sqrt(cx * cx + cz * cz)
	if range < 1 then
		return false
	end
	local dx, dz = x - cx, z - cz
	local along = -(dx * cx + dz * cz) / range
	local side = math.abs(dx * cz - dz * cx) / range
	return along > 0 and along < range and side - half < C.Corridor
end

-- 비행 중 구름을 둘 수 있는 자리인지. outside = 지금 카메라가 선체 밖(바깥 시점·시작 화면)
-- far = 카메라에서 이보다 멀면 안 됨 (새로 둘 때는 DrawLimit, 이미 있는 것은 조금 넉넉히 봐줌)
local function allowed(x: number, z: number, half: number, cx: number, cz: number, outside: boolean, far: number): boolean
	-- 선체에 걸치면 빛 덩이가 선체에 잘린 금이 보이므로 선체에서 띄움
	if gap(x, z, 0, 0, half) < W.HullRadius + C.HullGap then
		return false
	end
	-- 바깥 시점 카메라 자리: 시점을 바꾸는 순간 화면을 덮지 않게 늘 비워 둠
	if gap(x, z, OUTSIDE_X, OUTSIDE_Z, half) < C.Clearance then
		return false
	end
	if outside then
		if gap(x, z, cx, cz, half) < C.Clearance or gap(x, z, cx, cz, 0) > far then
			return false
		end
		if inCorridor(x, z, cx, cz, half) then
			return false
		end
	end
	return true
end

-- 비행 중 구름이 놓일 자리 (x, z). slot = 구름 칸 번호. 열여섯 번 뽑아도 자리가 없으면 nil (다음 프레임에 다시)
local function placeFlight(half: number, cx: number, cz: number, outside: boolean, slot: number): (number?, number?)
	local near = math.max(C.Near, W.HullRadius + C.HullGap + half)
	for _ = 1, 16 do
		local radius = random:NextNumber(near, math.max(C.Far, near))
		local azimuth: number
		if outside then
			azimuth = math.atan2(cx, cz) + math.rad(random:NextNumber(-C.Fan, C.Fan))
		else
			-- 선실 시점: 두 외창(+Z, -Z) 앞에 번갈아 (한쪽 창밖만 비지 않게)
			azimuth = math.rad((if slot % 2 == 0 then 0 else 180) + random:NextNumber(-C.Window, C.Window))
		end
		local x, z = math.sin(azimuth) * radius, math.cos(azimuth) * radius
		if allowed(x, z, half, cx, cz, outside, C.DrawLimit) then
			return x, z
		end
	end
	return nil, nil
end

-- 발사 전 구름이 가려져야 하는지: 카메라(cx, cz)에서 구름(x, z, 가로 절반 half)을 볼 때 발사장에 서 있는 것(로켓·발사탑, 로켓 축 둘레
-- C.PadClear)의 앞이나 그 안에 놓임. 구름은 카메라에서 C.PadDistance 떨어져 있으므로, 카메라가 발사장 가까이(선실·광장·시작 화면)
-- 있으면 구름은 늘 그 뒤라 가려지지 않고, 멀리서 볼 때(바깥 시점)만 로켓 쪽 하늘이 빔
local function padCovers(x: number, z: number, half: number, cx: number, cz: number): boolean
	local dx, dz = x - cx, z - cz
	local range = math.sqrt(dx * dx + dz * dz)
	if range < 1 then
		return true
	end
	local along = -(cx * dx + cz * dz) / range -- 시선 위에서 로켓 축에 가장 가까운 곳까지의 거리 (+ 면 그곳이 카메라 앞쪽)
	local side = math.abs(cx * dz - cz * dx) / range -- 그곳에서 로켓 축까지
	return along > 0 and side - half < C.PadClear and range < along + C.PadClear
end

-- 발사 전 구름을 둘 방향 (방위, 올려본 각. 라디안). slot = 구름 칸 번호: 칸마다 방위를 황금각씩 건너뛰어 하늘 둘레에 고르게 퍼지고
-- 종류가 섞임. streak = 새털구름 (더 높이), turn = 이번에 하늘 전체를 돌려 둔 각(라디안)
local function placePad(slot: number, streak: boolean, turn: number): (number, number)
	local band = if streak then C.PadWisp else C.PadPuff
	local azimuth = turn + math.rad(slot * GOLDEN + random:NextNumber(-C.PadJitter, C.PadJitter))
	return azimuth % (2 * math.pi), math.rad(random:NextNumber(band[1], band[2]))
end

-- 그 방향에 있는 먼 구름 가운데의 자리 (x, y, z): 카메라(eye)에서 C.PadDistance. tall = 구름 높이의 절반 (아래 끝은 발사장 땅에서
-- C.PadFloor 위), drop = 날아오른 뒤 가라앉은 높이
local function padSpot(eye: Vector3, azimuth: number, elevation: number, tall: number, drop: number): (number, number, number)
	local flat = math.cos(elevation) * C.PadDistance
	local y = math.max(eye.Y + math.sin(elevation) * C.PadDistance, C.PadFloor + tall) - drop
	return eye.X + math.sin(azimuth) * flat, y, eye.Z + math.cos(azimuth) * flat
end

-- 먼 구름이 날아오른 뒤 사라지는 깊이(가라앉은 높이). 날아오르는 순간 떠 있던 먼 구름 count 개를 낮게 떠 있던 것부터 세운 차례
-- (rank, 1 = 가장 낮음)로 정함: 가장 낮은 구름(올려본 각 lowest)이 수평선(카메라 눈높이) 아래 C.PadBelow 에 닿는 깊이부터 C.PadSink 까지를
-- 차례대로 고르게 나눔. 어느 구름이든 제 높이(올려본 각 elevation)에서 수평선 아래 C.PadBelow 까지는 가라앉은 뒤에 사라짐.
-- 구름이 다 비슷한 높이에 떠 있던 하늘(뭉게구름만 뜨는 행성)에서도 한꺼번에 사라지지 않고 하나씩 사라지므로, 사라진 칸을 이어받은
-- 구름이 위에서 흘러 들어오는 동안에도 아직 가라앉는 먼 구름이 남아 있어 하늘이 비지 않음
local function padDepth(elevation: number, lowest: number, rank: number, count: number): number
	local own = math.sin(elevation) * C.PadDistance + C.PadBelow
	local first = math.sin(lowest) * C.PadDistance + C.PadBelow
	local even = first + (C.PadSink - first) * (rank - 1) / math.max(count - 1, 1)
	return math.min(math.max(own, even), C.PadSink)
end

-- 발사장이 밤인 정도 0~1 (NIGHT_STEPS 단계): 지금 하늘의 시각(clock = Lighting.ClockTime)이 17.5시부터 18.5시까지(새벽은 6.5시부터
-- 5.5시까지) 서서히 오름. 하늘 그림이 씌워져 있으면 Backdrop 이 시각을 낮으로 당겨 두므로 0 (그림 속 하늘은 밝음):
-- 그림을 아직 못 받았거나 받지 못해 예전 하늘인 밤 행성의 발사장에서만 오름
local function padNight(clock: number): number
	local night = math.clamp(math.max(clock - 17.5, 6.5 - clock), 0, 1) * C.PadNight
	return math.floor(math.clamp(night, 0, 1) * NIGHT_STEPS + 0.5) / NIGHT_STEPS
end

-- 발사 전 구름에 곱하는 색: 밤인 정도(night)만큼 그 행성의 바깥 빛 색으로 어둡게
-- (구름 빛 띠는 조명을 받지 않으므로, 어두운 예전 하늘 앞에서 혼자 밝게 뜨지 않게 이렇게 맞춤)
local function padTint(planetId: string, night: number): Color3
	return WHITE:Lerp(Planets.get(planetId).Sky.Outdoor, math.clamp(night, 0, 1))
end

local HIDDEN = NumberSequence.new(1)

local function park(cloud: Cloud)
	if cloud.kind ~= "" then
		cloud.kind = ""
		cloud.fade = 0
		cloud.out = false
		cloud.q = 0
		for i = 1, cloud.used do
			cloud.lobes[i].beam.Enabled = false
		end
		cloud.used = 0
	end
end

-- 구름 덩어리를 kind 모양·scene 색으로 다시 꾸밈. yaw = 긴 쪽(가로)이 향하는 방향(라디안, 0 = +X)
local function dress(cloud: Cloud, kind: string, scene: AirScenes.Scene, key: string, yaw: number)
	local shape = SHAPES[kind]
	local extent = EXTENTS[kind]
	local width = random:NextNumber(shape.Width[1], shape.Width[2])
	local top, shade = color(scene.Top), color(scene.Shade)
	local flip = if random:NextNumber() < 0.5 then -1 else 1
	local cos, sin = math.cos(yaw), math.sin(yaw)
	for i = 1, cloud.used do
		cloud.lobes[i].beam.Enabled = false
	end
	cloud.used = #shape.Lobes
	for i, spec in ipairs(shape.Lobes) do
		local lobe = cloud.lobes[i]
		local beam = lobe.beam
		local lx = ((spec[1] - extent[3]) * flip + random:NextNumber(-0.03, 0.03)) * width
		local ly = (spec[2] - extent[1] + random:NextNumber(-0.02, 0.02)) * width
		local lz = (spec[3] + random:NextNumber(-0.03, 0.03)) * width
		-- 구름의 가로(X)를 yaw 만큼 돌린 자리
		local center = Vector3.new(lx * cos + lz * sin, ly, -lx * sin + lz * cos)
		if shape.Streak then
			local reach = spec[4] * width * random:NextNumber(0.85, 1.1) / 2
			local thick = spec[5] * width * random:NextNumber(0.9, 1.15)
			local rise = reach * math.tan(math.rad(random:NextNumber(-STREAK_TILT, STREAK_TILT)))
			local along = Vector3.new(cos * reach, rise, -sin * reach)
			lobe.head.Position = center - along
			lobe.foot.Position = center + along
			beam.Width0 = thick
			beam.Width1 = thick * random:NextNumber(0.55, 0.8) -- 한쪽 끝이 가늘어짐
		else
			local wide = spec[4] * width * random:NextNumber(0.92, 1.1)
			local rise = spec[5] * width * random:NextNumber(0.92, 1.1) / 2
			lobe.head.Position = center + Vector3.new(0, rise, 0)
			lobe.foot.Position = center - Vector3.new(0, rise, 0)
			beam.Width0 = wide * 0.9 -- 아래가 조금 넓음
			beam.Width1 = wide
		end
		lobe.top = top:Lerp(shade, math.clamp(spec[6] - 0.12, 0, 1))
		lobe.low = top:Lerp(shade, math.clamp(spec[6] + 0.28, 0, 1))
		beam.Color = ColorSequence.new(lobe.top, lobe.low)
		beam.Transparency = HIDDEN
		beam.Enabled = true
	end
	cloud.kind = kind
	cloud.key = key
	cloud.storm = shape.Storm
	cloud.alpha = shape.Alpha
	cloud.half = extent[4] * width
	cloud.tall = extent[2] * width
	cloud.speed = random:NextNumber(0.85, 1.15)
	cloud.fade = 0
	cloud.out = false
	cloud.far = false
	cloud.spin = 0
	cloud.drop = 0
	cloud.sink = C.PadSink
	cloud.cover = 1
	cloud.night = 0
	cloud.relay = -1
	cloud.q = 0
	cloud.glow = color(scene.Glow)
	cloud.flashUntil = 0
	cloud.flashLevel = 0
	cloud.flashShown = 0
end

-- 먼 구름의 덩이 색에 발사 전의 밤 색을 곱해 다시 칠함 (night = 0 이면 꾸민 색 그대로)
local function dim(cloud: Cloud, planetId: string, night: number)
	cloud.night = night
	local tint = padTint(planetId, night)
	for i = 1, cloud.used do
		local lobe = cloud.lobes[i]
		lobe.beam.Color = ColorSequence.new(
			Color3.new(lobe.top.R * tint.R, lobe.top.G * tint.G, lobe.top.B * tint.B),
			Color3.new(lobe.low.R * tint.R, lobe.low.G * tint.G, lobe.low.B * tint.B)
		)
	end
end

local function buildClouds(parent: Instance)
	for _ = 1, C.MaxClouds do
		local anchor = newPart("AirCloud", BLOCK, parent)
		anchor.Size = Vector3.new(1, 1, 1)
		local lobes: { Lobe } = {}
		for i = 1, MAX_LOBES do
			local head, foot = Instance.new("Attachment"), Instance.new("Attachment")
			head.Name = "Head"
			foot.Name = "Foot"
			head.Parent = anchor
			foot.Parent = anchor
			local beam = Instance.new("Beam")
			beam.Name = "Puff"
			beam.Attachment0 = head
			beam.Attachment1 = foot
			beam.FaceCamera = true
			beam.Segments = 1
			beam.Texture = C.Texture
			beam.TextureMode = Enum.TextureMode.Stretch
			beam.TextureLength = 1
			beam.TextureSpeed = 0
			beam.LightEmission = 0
			beam.LightInfluence = 0
			beam.Transparency = HIDDEN
			beam.Enabled = false
			beam.Parent = anchor
			lobes[i] = { beam = beam, head = head, foot = foot, top = Color3.new(1, 1, 1), low = Color3.new(1, 1, 1) }
		end
		table.insert(clouds, {
			anchor = anchor, lobes = lobes, used = 0, kind = "", key = "", storm = false, alpha = 1,
			x = 0, y = C.Top, z = -C.Far, half = 0, tall = 0, speed = 1,
			fade = 0, out = false, far = false, az = 0, el = 0, spin = 0, drop = 0, sink = 0, cover = 1, night = 0, relay = -1, q = 0,
			glow = Color3.new(1, 1, 1), flashUntil = 0, flashLevel = 0, flashShown = 0,
		})
	end
end

-- ------------------------------------------------------------ 부스러기
-- 부스러기 하나 = 파트 2개 (a 몸통, b 덧붙은 조각). 구름보다 로켓 가까이에서 빠르게 지나감
type Bit = {
	a: Part,
	b: Part,
	kind: string, -- "" = 쉬는 중
	x: number,
	y: number,
	z: number,
	speed: number,
	axis: Vector3,
	spinRate: number,
	turn: number,
	offset: CFrame, -- a 기준 b 의 자리
}
local bits: { Bit } = {}

local function paint(part: Part, shape: Enum.PartType, size: Vector3, tint: Color3, transparency: number)
	part.Shape = shape
	part.Size = size
	part.Color = tint
	part.Transparency = transparency
end

-- 빛나는 알갱이: 작은 공과 옅은 둘레 빛
local function glowBall(bit: Bit, rng: Random, tint: Color3, low: number, high: number, halo: number)
	local size = rng:NextNumber(low, high)
	paint(bit.a, BALL, Vector3.new(size, size, size), tint, 0)
	paint(bit.b, BALL, Vector3.new(size * halo, size * halo, size * halo), tint, 0.84)
	bit.offset = CFrame.new()
end

local SHARD_COLORS = { rgb(120, 240, 255), rgb(220, 150, 255), rgb(255, 170, 240) }

-- 종류마다 모양을 정함 (나올 때마다 크기가 조금씩 다름). 돌려준 값 = 도는 빠르기(라디안/초)의 범위 { 최소, 최대 }
local BIT_KINDS: { [string]: (Bit, AirScenes.Scene, Random) -> (number, number) } = {}

BIT_KINDS.cinder = function(bit, scene, rng)
	-- 식은 용암 돌: 검은 돌에 아직 빨갛게 빛나는 속
	local size = Vector3.new(rng:NextNumber(8, 15), rng:NextNumber(6, 11), rng:NextNumber(7, 13))
	paint(bit.a, BLOCK, size, rgb(62, 38, 40), 0)
	paint(bit.b, BLOCK, Vector3.new(size.X * 0.55, size.Y * 0.5, size.Z * 0.6), rgb(255, 120, 50), 0)
	bit.offset = CFrame.new(size.X * 0.3, size.Y * 0.32, 0) * CFrame.Angles(0.4, 0.3, 0.2)
	return 0.5, 1.6
end

BIT_KINDS.ember = function(bit, scene, rng)
	glowBall(bit, rng, color(scene.Glow), 2.6, 4.6, 2.8)
	return 0, 0
end

BIT_KINDS.icicle = function(bit, _scene, rng)
	-- 얼음 조각: 길쭉한 얼음과 작은 조각
	local length = rng:NextNumber(14, 26)
	paint(bit.a, BLOCK, Vector3.new(rng:NextNumber(3, 6), length, rng:NextNumber(3, 5)), rgb(200, 238, 255), 0.2)
	paint(bit.b, BLOCK, Vector3.new(2.4, rng:NextNumber(7, 12), 2.4), rgb(236, 250, 255), 0.3)
	bit.offset = CFrame.new(2.4, length * 0.2, 1.5) * CFrame.Angles(0.5, 0.2, 0.8)
	return 0.3, 1
end

BIT_KINDS.flake = function(bit, _scene, rng)
	glowBall(bit, rng, rgb(240, 248, 255), 2.6, 4.4, 2.2)
	return 0, 0
end

BIT_KINDS.leaf = function(bit, _scene, rng)
	-- 큰 나뭇잎과 꽃잎: 팔랑거리며 떨어짐
	local length = rng:NextNumber(10, 16)
	paint(bit.a, BLOCK, Vector3.new(length, 0.6, length * 0.45), rgb(80, 176, 84), 0)
	paint(bit.b, BLOCK, Vector3.new(length * 0.4, 0.5, length * 0.22), rgb(255, 150, 190), 0)
	bit.offset = CFrame.new(length * 0.55, 0.6, length * 0.2) * CFrame.Angles(0.3, 0.7, 0.2)
	return 1, 2.6
end

BIT_KINDS.spore = function(bit, scene, rng)
	glowBall(bit, rng, color(scene.Glow), 2.8, 4.8, 2.8)
	return 0, 0
end

BIT_KINDS.sandrock = function(bit, _scene, rng)
	local size = Vector3.new(rng:NextNumber(9, 18), rng:NextNumber(7, 13), rng:NextNumber(8, 15))
	paint(bit.a, BLOCK, size, rgb(206, 142, 98), 0)
	local lump = rng:NextNumber(5, 9)
	paint(bit.b, BLOCK, Vector3.new(lump, lump, lump), rgb(170, 108, 78), 0)
	bit.offset = CFrame.new(size.X * 0.4, size.Y * 0.3, size.Z * 0.2) * CFrame.Angles(0.7, 0.5, 0.3)
	return 0.3, 1.1
end

BIT_KINDS.grit = function(bit, _scene, rng)
	local size = rng:NextNumber(2.4, 4)
	paint(bit.a, BLOCK, Vector3.new(size, size, size), rgb(236, 186, 136), 0)
	paint(bit.b, BLOCK, Vector3.new(size * 0.6, size * 0.6, size * 0.6), rgb(200, 140, 100), 0)
	bit.offset = CFrame.new(size * 1.4, size * 0.8, 0) * CFrame.Angles(0.5, 0.5, 0)
	return 1.5, 3.5
end

BIT_KINDS.shard = function(bit, _scene, rng)
	-- 수정 조각: 긴 수정과 비스듬히 엇갈린 작은 수정
	local tint = SHARD_COLORS[rng:NextInteger(1, #SHARD_COLORS)]
	local length = rng:NextNumber(14, 26)
	local width = rng:NextNumber(3, 5)
	paint(bit.a, BLOCK, Vector3.new(width, length, width), tint, 0.1)
	paint(bit.b, BLOCK, Vector3.new(2.2, rng:NextNumber(8, 13), 2.2), tint:Lerp(Color3.new(1, 1, 1), 0.4), 0.25)
	bit.offset = CFrame.new(width * 0.6, -length * 0.15, 0) * CFrame.Angles(0, 0, 0.6)
	return 0.3, 1.2
end

BIT_KINDS.glint = function(bit, scene, rng)
	-- 수정 가루: 반짝이며 도는 작은 조각과 둘레 빛
	local size = rng:NextNumber(2, 3.4)
	local tint = color(scene.Glow):Lerp(Color3.new(1, 1, 1), 0.35)
	paint(bit.a, BLOCK, Vector3.new(size, size * 1.8, size), tint, 0)
	paint(bit.b, BALL, Vector3.new(size * 3.2, size * 3.2, size * 3.2), tint, 0.86)
	bit.offset = CFrame.new()
	return 2, 4.5
end

BIT_KINDS.drop = function(bit, _scene, rng)
	-- 굵은 물방울: 큰 방울과 뒤따르는 작은 방울
	local size = rng:NextNumber(5, 9)
	paint(bit.a, BALL, Vector3.new(size, size, size), rgb(150, 222, 255), 0.25)
	paint(bit.b, BALL, Vector3.new(size * 0.5, size * 0.5, size * 0.5), rgb(200, 240, 255), 0.25)
	bit.offset = CFrame.new(size * 0.2, size * 1.1, 0)
	return 0, 0
end

BIT_KINDS.spray = function(bit, _scene, rng)
	glowBall(bit, rng, rgb(224, 246, 255), 2.4, 4, 2.4)
	return 0, 0
end

BIT_KINDS.chunk = function(bit, _scene, rng)
	local size = Vector3.new(rng:NextNumber(8, 16), rng:NextNumber(6, 12), rng:NextNumber(7, 13))
	paint(bit.a, BLOCK, size, rgb(138, 124, 116), 0)
	local lump = rng:NextNumber(4, 8)
	paint(bit.b, BLOCK, Vector3.new(lump, lump, lump), rgb(104, 92, 90), 0)
	bit.offset = CFrame.new(size.X * 0.4, size.Y * 0.25, size.Z * 0.2) * CFrame.Angles(0.7, 0.5, 0.3)
	return 0.3, 1.1
end

BIT_KINDS.mote = function(bit, scene, rng)
	glowBall(bit, rng, color(scene.Glow), 2.6, 4.4, 2.6)
	return 0, 0
end

local function parkBit(bit: Bit)
	if bit.kind ~= "" then
		bit.kind = ""
		bit.a.Transparency = 1
		bit.b.Transparency = 1
	end
end

-- 부스러기가 놓일 자리: 구름과 같은 규칙이되 작아서 틈을 덜 둠. 열두 번 뽑아도 자리가 없으면 nil (다음 프레임에 다시)
local function placeBit(cx: number, cz: number, outside: boolean): (number?, number?)
	for _ = 1, 12 do
		local radius = random:NextNumber(C.DebrisNear, C.DebrisFar)
		local azimuth: number
		if outside then
			azimuth = math.atan2(cx, cz) + math.rad(random:NextNumber(-C.Fan, C.Fan))
		elseif random:NextNumber() < 0.45 then
			azimuth = math.rad(random:NextNumber(-C.Window, C.Window))
		else
			azimuth = math.rad(180 + random:NextNumber(-C.Window, C.Window))
		end
		local x, z = math.sin(azimuth) * radius, math.cos(azimuth) * radius
		local ok = gap(x, z, OUTSIDE_X, OUTSIDE_Z, 0) > C.DebrisClearance
		if ok and outside then
			local range = gap(x, z, cx, cz, 0)
			ok = range > C.DebrisClearance and range < C.DrawLimit and not inCorridor(x, z, cx, cz, -C.Corridor / 2)
		end
		if ok then
			return x, z
		end
	end
	return nil, nil
end

local function buildBits(parent: Instance)
	for _ = 1, C.MaxDebris do
		table.insert(bits, {
			a = newPart("AirBit", BLOCK, parent), b = newPart("AirBit", BLOCK, parent), kind = "",
			x = 0, y = C.Top, z = -C.DebrisFar, speed = 1, axis = Vector3.new(0, 1, 0), spinRate = 0, turn = 0, offset = CFrame.new(),
		})
	end
end

-- ------------------------------------------------------------ 번개 줄기
local boltParts: { Part } = {}
local boltAt = 0 -- 번개가 친 때 (os.clock). 0 = 없음
local boltShown = -1 -- 마지막으로 넣은 투명도
local seenStrikes = 0 -- 마지막으로 본 Backdrop.strikes
local nextFlicker = 0

local function buildBolt(parent: Instance)
	for i = 1, BOLT_PARTS do
		boltParts[i] = newPart("AirBolt", BLOCK, parent)
	end
end

local function hideBolt()
	if boltShown ~= 1 then
		boltShown = 1
		for _, part in ipairs(boltParts) do
			part.Transparency = 1
		end
	end
	boltAt = 0
end

-- 지금 잘 보이는 폭풍 구름 (번개가 칠 수 있는 구름)
local function stormClouds(): { Cloud }
	local found: { Cloud } = {}
	for _, cloud in ipairs(clouds) do
		if cloud.kind ~= "" and cloud.storm and not cloud.out and cloud.q >= STEPS * 0.75 and cloud.y > C.BoltLow and cloud.y < C.BoltHigh then
			table.insert(found, cloud)
		end
	end
	return found
end

-- 번개: 폭풍 구름 하나가 번쩍이고 그 밑에서 번개 줄기가 지그재그로 내려침
local function strike(clock: number)
	local found = stormClouds()
	if #found == 0 then
		return
	end
	local cloud = found[random:NextInteger(1, #found)]
	cloud.flashUntil = clock + C.FlashSeconds
	cloud.flashLevel = 1
	local away = Vector3.new(cloud.x, 0, cloud.z)
	local radial = if away.Magnitude > 1 then away.Unit else Vector3.new(0, 0, 1)
	local tangent = Vector3.new(radial.Z, 0, -radial.X)
	local tint = cloud.glow:Lerp(Color3.new(1, 1, 1), 0.5)
	local point = Vector3.new(cloud.x, cloud.y - cloud.tall * 0.4, cloud.z)
	for i, part in ipairs(boltParts) do
		local step = Vector3.new(0, -random:NextNumber(24, 38), 0) + tangent * random:NextNumber(-20, 20) + radial * random:NextNumber(-7, 7)
		local thick = 2.8 - 0.3 * i
		part.Size = Vector3.new(thick, thick, step.Magnitude + thick)
		part.CFrame = CFrame.lookAt(point + step / 2, point + step)
		part.Color = tint
		point += step
	end
	boltAt = clock
	boltShown = -1
end

-- ------------------------------------------------------------ 오로라 장막
-- 카메라를 따라다니는 먼 하늘의 것: 장막 하나 = 서로 겹치는 좁고 긴 빛살 여러 줄 + 아래 끝을 가로지르는 밝은 단.
-- 빛살과 단은 구름과 같은 부드러운 빛 띠(Beam)이되 더하기 섞기(겹칠수록 밝음)라 하늘 그림 속 오로라 위에서 일렁이는 빛으로 보임.
-- 모두 안 보이는 파트 하나에 붙어 있어, 카메라를 따라 옮기는 것은 그 파트 하나. 일렁임은 빛살 위 끝만 좌우로 흔듦.
-- 화질이 낮은 기기는 카메라에서 500 스터드보다 먼 것을 그리지 않을 수 있어 그 안쪽(C.AuroraDistance)에 둠
type Ray = {
	beam: Beam,
	foot: Attachment, -- 아래 끝 (단은 왼쪽 끝)
	head: Attachment, -- 위 끝 (단은 오른쪽 끝)
	base: Vector3, -- 아래 끝의 자리 (기준 파트에서)
	side: Vector3, -- 장막을 따라 옆으로 가는 방향 (일렁이는 쪽)
	height: number,
	tilt: number, -- 기본 기울기(라디안)
	sway: number, -- 일렁이는 폭(라디안). 0 = 아래 끝의 단 (움직이지 않음)
	phase: number,
	tone: number, -- 장막 안에서의 색 자리 0~1
	pair: number, -- 색 짝 (1 = 첫째·둘째 색, 2 = 둘째·셋째 색)
	alpha: number, -- 가장 진할 때의 불투명도
}
local rays: { Ray } = {}
local auroraAnchor: Part
local auroraShown = 0 -- 0~1
local auroraQ = 0
local auroraPlanet = "?" -- 지금 칠한 색의 행성
local CURTAINS = { -24, 22, 150, 184 } -- 장막 가운데의 방위(도): 두 외창 위. 바깥 시점 카메라에서 로켓이 보이는 쪽(212도 둘레)은 비켜 둠
local RAY_HEIGHTS = { 0.5, 0.85, 1, 0.7, 0.92, 0.55 }
local RAY_STEP = 4 -- 빛살 사이 간격(도). 빛살 너비보다 좁아 서로 겹침
local UP = Vector3.new(0, 1, 0)

local function auroraBeam(name: string, foot: Attachment, head: Attachment, width0: number, width1: number): Beam
	local beam = Instance.new("Beam")
	beam.Name = name
	beam.Attachment0 = foot
	beam.Attachment1 = head
	beam.FaceCamera = true
	beam.Segments = 1
	beam.Texture = C.Texture
	beam.TextureMode = Enum.TextureMode.Stretch
	beam.TextureLength = 1
	beam.TextureSpeed = 0
	beam.LightEmission = 1
	beam.LightInfluence = 0
	beam.Width0 = width0
	beam.Width1 = width1
	beam.Transparency = HIDDEN
	beam.Parent = auroraAnchor
	return beam
end

local function buildAurora()
	auroraAnchor = newPart("AirAurora", BLOCK, nil)
	auroraAnchor.Size = Vector3.new(1, 1, 1)
	local rng = Random.new(4107)
	local count = #RAY_HEIGHTS
	for index, azimuth in ipairs(CURTAINS) do
		local center = azimuth + rng:NextNumber(-3, 3)
		local lift = rng:NextNumber(-3, 5)
		local tall = rng:NextNumber(130, 172) -- 빛살 위 끝도 카메라에서 500 스터드 안
		local ripple = rng:NextNumber(0, 6.28)
		local pair = if index % 2 == 1 then 1 else 2
		local first: Vector3, last: Vector3 = Vector3.new(), Vector3.new()
		local side = Vector3.new(math.cos(math.rad(center)), 0, -math.sin(math.rad(center)))
		for i = 1, count do
			local along = i - (count + 1) / 2
			local az = math.rad(center + along * RAY_STEP)
			local el = math.rad(C.AuroraElevation + lift + 1.2 * math.sin(ripple + i * 1.3))
			local base = Vector3.new(math.sin(az) * math.cos(el), math.sin(el), math.cos(az) * math.cos(el)) * C.AuroraDistance
			local height = tall * RAY_HEIGHTS[i] * rng:NextNumber(0.9, 1.1)
			local width = rng:NextNumber(40, 56)
			local foot, head = Instance.new("Attachment"), Instance.new("Attachment")
			foot.Name = "Foot"
			head.Name = "Head"
			foot.Position = base
			head.Position = base + UP * height
			foot.Parent = auroraAnchor
			head.Parent = auroraAnchor
			table.insert(rays, {
				beam = auroraBeam("Ray", foot, head, width, width * 0.7), foot = foot, head = head, base = base, side = side,
				height = height, tilt = math.rad(-1.5 * along), sway = math.rad(4), phase = rng:NextNumber(0, 6.28),
				tone = (i - 1) / (count - 1), pair = pair, alpha = rng:NextNumber(0.4, 0.55),
			})
			if i == 1 then
				first = base
			end
			last = base
		end
		-- 아래 끝의 밝은 단: 빛살들을 가로질러 한 장막으로 묶음
		local left, right = Instance.new("Attachment"), Instance.new("Attachment")
		left.Name = "HemLeft"
		right.Name = "HemRight"
		left.Position = first - side * 30 + UP * 10
		right.Position = last + side * 30 + UP * 10
		left.Parent = auroraAnchor
		right.Parent = auroraAnchor
		table.insert(rays, {
			beam = auroraBeam("Hem", left, right, 34, 34), foot = left, head = right, base = first, side = side,
			height = 0, tilt = 0, sway = 0, phase = 0, tone = 0.5, pair = pair, alpha = 0.6,
		})
	end
end

local function tintAurora(planetId: string)
	if auroraPlanet == planetId then
		return
	end
	auroraPlanet = planetId
	local colors = AirScenes.planet(planetId).Aurora
	local white = Color3.new(1, 1, 1)
	for _, ray in ipairs(rays) do
		local tint = color(colors[ray.pair]):Lerp(color(colors[ray.pair + 1]), ray.tone)
		-- 빛살은 아래가 밝고 위로 갈수록 제 색, 단은 조금 밝게
		ray.beam.Color = if ray.sway == 0 then ColorSequence.new(tint:Lerp(white, 0.3)) else ColorSequence.new(tint:Lerp(white, 0.35), tint)
	end
end

-- 빛살 위 끝을 좌우로 흔듦 (아래 끝을 축으로 기울임)
local function swayAurora(clock: number)
	for _, ray in ipairs(rays) do
		if ray.sway ~= 0 then
			local lean = ray.tilt + ray.sway * math.sin(clock * 0.35 + ray.phase)
			ray.head.Position = ray.base + (UP * math.cos(lean) + ray.side * math.sin(lean)) * ray.height
		end
	end
end

-- target = 오로라의 진하기(0~1), level = 풍경 전체가 보이는 정도
local function showAurora(target: number, level: number, dt: number, planetId: string, anchor: Vector3, clock: number)
	auroraShown += math.clamp(target - auroraShown, -dt / C.AuroraFade, dt / C.AuroraFade)
	local q = math.floor(auroraShown * level * STEPS + 0.5)
	if q ~= auroraQ then
		if q == 0 then
			auroraAnchor.Parent = nil
		elseif auroraQ == 0 then
			auroraAnchor.Parent = container
		end
		auroraQ = q
		for _, ray in ipairs(rays) do
			local clear = 1 - ray.alpha * q / STEPS
			-- 빛살은 아래쪽이 진하고 위로 갈수록 옅어짐
			ray.beam.Transparency = if ray.sway == 0
				then NumberSequence.new(clear)
				else NumberSequence.new({ NumberSequenceKeypoint.new(0, clear), NumberSequenceKeypoint.new(0.45, clear), NumberSequenceKeypoint.new(1, 1) })
		end
	end
	if q > 0 then
		tintAurora(planetId)
		auroraAnchor.CFrame = CFrame.new(anchor)
		swayAurora(clock)
	end
end

-- ------------------------------------------------------------ 매 프레임
-- 날아오르는 순간: 떠 있는 먼 구름마다 사라질 깊이를 정함 (낮게 떠 있던 것부터 차례로, padDepth)
local function padSinks()
	local order: { Cloud } = {}
	for _, cloud in ipairs(clouds) do
		if cloud.kind ~= "" and cloud.far then
			table.insert(order, cloud)
		end
	end
	table.sort(order, function(a: Cloud, b: Cloud): boolean
		return a.el < b.el
	end)
	for rank, cloud in ipairs(order) do
		cloud.sink = padDepth(cloud.el, order[1].el, rank, #order)
	end
end

local active = false -- 대기권 풍경이 켜져 있는지
local shown = 0 -- 풍경 전체가 보이는 정도 0~1
local lastMode = ""
local relays = 0 -- 이번에 날아오른 뒤 가라앉아 사라진 먼 구름의 수 (그 칸을 이어받는 구름이 들어오는 높이를 차례대로 정함)
local lastScene: AirScenes.Scene? = nil -- 마지막으로 보인 풍경
local padWind = 1 -- 발사 전 바람이 부는 쪽 (+1 = 방위가 커지는 쪽으로 돎)
local padTurn = random:NextNumber(0, 2 * math.pi) -- 발사 전 하늘 전체를 돌려 둔 각 (들어올 때마다 다른 하늘)
local lastEye: Vector3? = nil -- 지난 프레임의 카메라 자리 (시점이 바뀌어 카메라가 건너뛰었는지 봄)

local function hideAll()
	for _, cloud in ipairs(clouds) do
		park(cloud)
	end
	for _, bit in ipairs(bits) do
		parkBit(bit)
	end
	hideBolt()
	if auroraQ ~= 0 then
		auroraQ = 0
		auroraShown = 0
		auroraAnchor.Parent = nil
	end
	container.Parent = nil
	shown = 0
	active = false
	lastMode = ""
	lastScene = nil
	lastEye = nil
end

-- 구름이 아래로 흐르는 빠르기(스터드/초, 배율을 곱하기 전). 발사 직후에는 실제로 오르는 빠르기(땅이 멀어지는 빠르기)이고
-- 빨라지면 배경 흐름(Backdrop.flow)과 같음 (추진운과 같은 규칙). 엔딩·정산은 천천히, 발사 전에는 흐르지 않음
local function fallSpeed(phase: string): number
	if phase == "Flight" and State.flying() then
		local actual = math.max(State.flight.speed, 0) * 1000 * W.StudsPerMeter
		local air = math.max(Backdrop.flow, 1)
		return if actual > 0.01 then (actual ^ -3 + air ^ -3) ^ (-1 / 3) else 0
	elseif phase == "Flight" or phase == "Results" then
		return math.max(Backdrop.flow, 0)
	end
	return 0
end

function AirScene.init()
	container = Instance.new("Folder")
	container.Name = "RoflyAirScene"
	if not C.Enabled then
		return
	end
	local cloudFolder = Instance.new("Folder")
	cloudFolder.Name = "Clouds"
	cloudFolder.Parent = container
	local bitFolder = Instance.new("Folder")
	bitFolder.Name = "Bits"
	bitFolder.Parent = container
	local boltFolder = Instance.new("Folder")
	boltFolder.Name = "Bolt"
	boltFolder.Parent = container
	buildClouds(cloudFolder)
	buildBits(bitFolder)
	buildBolt(boltFolder)
	buildAurora()
	-- 예전 구름 공(Backdrop)은 안 씀
	Backdrop.cloudsOff = true
	seenStrikes = Backdrop.strikes
end

function AirScene.update(dt: number)
	if not C.Enabled then
		return
	end
	local phase = State.phase()
	local inFlight = phase == "Flight" or phase == "Results"
	local km = if inFlight then State.flight.km else 0
	local stage = if inFlight then Route.stageIndex(km) else 1
	local planetId = State.text("Planet")
	local current = AirScenes.get(planetId, stage)
	-- 잡힌 판의 엔딩·정산(바깥 엔딩 카메라)에서는 카메라와 터지는 로켓 사이를 가리지 않게 숨김
	local endingView = State.caught() and State.aboard()
	local want = if current ~= nil and not endingView then 1 else 0
	local rate = if endingView then C.EndingFade elseif current == nil then C.LeaveFade else C.SceneFade
	shown += math.clamp(want - shown, -dt / rate, dt / rate)
	-- 대기권을 벗어난 직후에는 마지막 풍경이 서서히 사라짐 (새로 나오는 것은 없음)
	local scene = current or lastScene
	if shown <= 0 or scene == nil then
		if active then
			hideAll()
		end
		seenStrikes = Backdrop.strikes
		return
	end
	lastScene = scene
	if not active then
		active = true
		container.Parent = Workspace
	end

	local clock = os.clock()
	local camera = Workspace.CurrentCamera
	local anchor = if camera then camera.CFrame.Position else ORIGIN
	local cx, cz = anchor.X, anchor.Z
	-- 시점이 바뀌어 카메라가 건너뛴 프레임: 먼 구름이 가려지는 것을 서서히가 아니라 바로 맞춤 (새 화면에서 로켓 앞에 잠깐 남지 않게)
	local cut = lastEye == nil or (anchor - lastEye).Magnitude > C.PadCut
	lastEye = anchor
	local outside = cx * cx + cz * cz > C.HullView * C.HullView
	local mode = if inFlight then "flight" else "pad"
	local key = planetId .. ":" .. stage
	local fall = fallSpeed(phase)
	-- 구름이 흐르는 위아래 범위: 선실 시점에서는 외창으로 보이는 높이 둘레만 (같은 개수로 창밖이 덜 비게), 바깥 시점에서는 넓게
	local ceiling = if outside then C.Top else C.CabinTop
	local bottom = if outside then C.Bottom else C.CabinBottom
	-- 발사장 땅의 높이: 행성이 내려간 만큼. 구름·부스러기는 땅 밑으로 들어가지 않고 그 위에서 사라짐
	local floor = if inFlight then math.max(bottom, C.GroundGap - Planet.visualAltitude(math.max(km, 0))) else bottom
	local fresh = lastMode ~= mode -- 발사 전 ↔ 비행이 바뀐 첫 프레임, 또는 처음 켜짐
	lastMode = mode
	if fresh then
		relays = 0
		if mode == "flight" then
			padSinks()
		end
	end

	-- 번개: Backdrop 이 친 그 프레임에 폭풍 구름 하나를 번쩍이고 줄기를 세움 (구름 색은 바로 아래 구름 차례에서 바뀜),
	-- 그 사이사이 소리 없는 먼 번쩍임
	if Backdrop.strikes ~= seenStrikes then
		seenStrikes = Backdrop.strikes
		if scene.Lightning and mode == "flight" then
			strike(clock)
		end
	end
	if scene.Lightning and mode == "flight" and State.flying() and clock >= nextFlicker then
		nextFlicker = clock + random:NextNumber(C.FlickerGap[1], C.FlickerGap[2])
		local found = stormClouds()
		if #found > 0 then
			local cloud = found[random:NextInteger(1, #found)]
			if clock >= cloud.flashUntil then
				cloud.flashUntil = clock + C.FlickerSeconds
				cloud.flashLevel = 0.5
			end
		end
	end

	-- 구름
	local cloudFall = fall * C.Speed * dt
	local listed = AirScenes.total(scene.Clouds)
	local night = if mode == "pad" then padNight(Lighting.ClockTime) else 0
	for slot, cloud in ipairs(clouds) do
		local kind = AirScenes.kindAt(scene.Clouds, slot)
		if mode == "pad" then
			-- 발사 전의 먼 구름은 하늘 둘레 전체에 퍼지므로 칸을 다 씀: 표의 구름 종류를 차례로 되풀이
			if listed > 0 then
				kind = AirScenes.kindAt(scene.Clouds, (slot - 1) % listed + 1)
			end
			kind = PAD_KINDS[kind] or kind
		end
		local edge = 1 -- 위아래 끝에서 흐려지는 정도
		if cloud.kind == "" then
			-- 쉬는 칸: 지금 풍경에 이 칸이 있으면 나옴. 처음 켜질 때와 발사 전에는 제자리에서 서서히, 비행 중에는 위에서 흘러 들어옴
			if kind ~= "" and want > 0 then
				if mode == "pad" then
					-- 발사 전: 먼 하늘에, 넓은 쪽이 카메라를 향하게
					local azimuth, elevation = placePad(slot, SHAPES[kind].Streak, padTurn)
					dress(cloud, kind, scene, key, azimuth + math.rad(random:NextNumber(-20, 20)))
					cloud.far, cloud.az, cloud.el = true, azimuth, elevation
					cloud.x, cloud.y, cloud.z = padSpot(anchor, azimuth, elevation, cloud.tall, 0)
					cloud.cover = if padCovers(cloud.x, cloud.z, cloud.half, cx, cz) then 0 else 1
				else
					local extent = EXTENTS[kind]
					local widest = SHAPES[kind].Width[2]
					local x, z = placeFlight(extent[4] * widest, cx, cz, outside, slot)
					if x ~= nil and z ~= nil then
						local relay = cloud.relay
						dress(cloud, kind, scene, key, math.atan2(x, z) + math.rad(random:NextNumber(-35, 35)))
						cloud.x, cloud.z = x, z
						if fresh then
							-- 처음 보일 때: 위아래로 고르게 흩어 둠 (칸 번호 순서로 층을 나눔)
							local low, high = math.min(floor + C.FadeHeight + cloud.tall, ceiling - cloud.tall), ceiling - cloud.tall
							cloud.y = low + (high - low) * math.clamp((slot - random:NextNumber()) / math.max(AirScenes.total(scene.Clouds), 1), 0, 1)
						else
							-- 위쪽 끝 밖에서 흘러 들어옴: 위쪽으로 흩어 둠 (한꺼번에 들어오지 않게). 가라앉아 사라진 먼 구름의 칸을
							-- 이어받는 구름은 사라진 차례대로 정해 둔 높이에서 (먼저 사라진 칸일수록 끝 가까이에서 곧바로)
							cloud.y = ceiling + cloud.tall + (if relay >= 0 then relay else random:NextNumber(0, C.Stagger))
						end
					end
				end
			end
		else
			-- 움직임
			if cloud.far then
				-- 먼 구름: 발사 전에는 바람을 타고 방위가 돌고, 날아오르면 가라앉음. 자리는 늘 카메라에서 본 그 방향
				if mode == "pad" then
					local turn = padWind * C.Wind / C.PadDistance * cloud.speed * dt
					cloud.az += turn
					cloud.spin += turn
					-- 구름 색은 지금 하늘의 밝기를 따라감: 새로 나온 구름(아직 안 보이는 첫 프레임 다음)과, 떠 있는 동안 하늘이 바뀐
					-- (그림이 씌워지거나 벗겨진) 구름을 다시 칠함
					if cloud.night ~= night then
						dim(cloud, planetId, night)
					end
				else
					cloud.drop += cloudFall * cloud.speed
				end
				cloud.x, cloud.y, cloud.z = padSpot(anchor, cloud.az, cloud.el, cloud.tall, cloud.drop)
				local clear = if padCovers(cloud.x, cloud.z, cloud.half, cx, cz) then 0 else 1
				cloud.cover = if cut then clear else cloud.cover + math.clamp(clear - cloud.cover, -dt / C.PadCoverFade, dt / C.PadCoverFade)
			elseif mode ~= "pad" then
				cloud.y -= cloudFall * cloud.speed
			end
			-- 자리를 옮겨야 하는지
			if not cloud.out then
				if mode == "pad" then
					-- 발사 전: 풍경(행성)이 바뀐 구름과 지난 판에서 남은 구름(비행 중에 나온 것, 가라앉던 것)은 흐려지며 사라지고, 먼 하늘에 새로 나옴
					if not cloud.far or cloud.drop > 0 or cloud.key ~= key or kind ~= cloud.kind then
						cloud.out = true
					end
				elseif not cloud.far and not allowed(cloud.x, cloud.z, cloud.half, cx, cz, outside, C.DrawLimit + C.FarSlack) then
					cloud.out = true
				end
			end
			if mode ~= "pad" then
				if cloud.far then
					-- 먼 구름은 수평선 아래로 가라앉으며 사라짐: 낮게 떠 있던 것부터 하나씩 (그 칸에 지금 단계의 구름이 위에서 다시 나옴)
					local depth = cloud.sink
					edge = math.clamp((depth - cloud.drop) / C.FadeHeight, 0, 1)
					if cloud.drop >= depth then
						park(cloud)
						-- 그 칸을 이어받는 구름이 들어올 높이: 먼저 사라진 칸은 위쪽 끝 바로 밖(곧바로 들어옴), 마지막 칸은 C.Stagger 위.
						-- 차례대로 고르게 나눠, 하늘이 비지도 않고 구름이 한 무리로 몰려 지나가지도 않음
						cloud.relay = C.Stagger * relays / math.max(#clouds - 1, 1)
						relays += 1
					end
				else
					-- 위아래 끝에서는 서서히: 위는 구름 아래 끝이 범위 위 끝을 지나며 나타나고, 아래는 땅(또는 범위 아래 끝) 위에서 사라짐
					local above = (ceiling - (cloud.y - cloud.tall)) / C.FadeHeight
					local below = math.min((cloud.y - cloud.tall - floor) / C.FadeHeight, (cloud.y + cloud.tall - bottom) / C.FadeHeight)
					edge = math.clamp(math.min(above, below), 0, 1)
					if below <= 0 then
						-- 아래로 다 지나감: 지금 단계의 구름으로 위에서 다시 나옴 (이 칸을 안 쓰는 단계면 쉼)
						park(cloud)
					end
				end
			end
			if cloud.kind ~= "" then
				cloud.fade += if cloud.out then -dt / C.CloudFadeOut else dt / C.CloudFadeIn
				if cloud.fade <= 0 and cloud.out then
					park(cloud) -- 다 흐려짐: 다음 프레임에 이 칸의 구름이 새 자리에 다시 나옴
				else
					cloud.fade = math.clamp(cloud.fade, 0, 1)
				end
			end
		end
		if cloud.kind ~= "" then
			-- 카메라에서 멀면 옅게: 화질이 낮은 기기는 500 스터드보다 먼 것을 그리지 않으므로, 그 앞에서 미리 다 사라지게 함
			-- (어느 기기에서나 멀리서 서서히 나타나고, 갑자기 생기거나 없어지지 않음)
			local dx, dy, dz = cloud.x - anchor.X, cloud.y - anchor.Y, cloud.z - anchor.Z
			local reach = math.clamp((C.DrawReach - math.sqrt(dx * dx + dy * dy + dz * dz)) / C.DrawFade, 0, 1)
			local q = math.floor(cloud.fade * edge * reach * cloud.cover * shown * STEPS + 0.5)
			if q ~= cloud.q then
				cloud.q = q
				local fade = NumberSequence.new(1 - cloud.alpha * q / STEPS)
				for i = 1, cloud.used do
					cloud.lobes[i].beam.Transparency = fade
				end
			end
			-- 번쩍임: 덩이 색을 빛 색 쪽으로
			local level = if clock < cloud.flashUntil then cloud.flashLevel else 0
			if level ~= cloud.flashShown then
				cloud.flashShown = level
				for i = 1, cloud.used do
					local lobe = cloud.lobes[i]
					lobe.beam.Color = if level > 0
						then ColorSequence.new(lobe.top:Lerp(cloud.glow, 0.85 * level), lobe.low:Lerp(cloud.glow, 0.7 * level))
						else ColorSequence.new(lobe.top, lobe.low)
				end
			end
			if q > 0 then
				cloud.anchor.CFrame = if cloud.spin ~= 0
					then CFrame.new(cloud.x, cloud.y, cloud.z) * CFrame.Angles(0, cloud.spin, 0)
					else CFrame.new(cloud.x, cloud.y, cloud.z)
			end
		end
	end

	-- 부스러기 (비행 중에만)
	local bitFall = fall * C.DebrisSpeed * dt
	local bitQ = 1 - math.floor(shown * STEPS + 0.5) / STEPS
	for slot, bit in ipairs(bits) do
		local kind = if mode == "flight" then AirScenes.kindAt(scene.Debris, slot) else ""
		if bit.kind == "" then
			local x: number?, z: number? = nil, nil
			if kind ~= "" and want > 0 and BIT_KINDS[kind] ~= nil then
				x, z = placeBit(cx, cz, outside)
			end
			if x ~= nil and z ~= nil then
				local slow, fast = BIT_KINDS[kind](bit, scene, random)
				bit.kind = kind
				bit.spinRate = if fast > 0 then random:NextNumber(slow, fast) else 0
				bit.x, bit.z = x, z
				bit.y = if fresh then random:NextNumber(math.min(floor + 20, ceiling), ceiling) else ceiling + random:NextNumber(0, C.Stagger)
				bit.speed = random:NextNumber(0.75, 1.3)
				local ax, ay, az = random:NextNumber(-1, 1), random:NextNumber(-1, 1), random:NextNumber(-1, 1)
				bit.axis = if ax * ax + ay * ay + az * az > 0.01 then Vector3.new(ax, ay, az).Unit else Vector3.new(0, 1, 0)
				bit.turn = random:NextNumber(0, 6.28)
			end
		end
		-- 나온 그 프레임에 바로 제자리에 놓음 (쉬던 자리에서 한 프레임 보이지 않게)
		if bit.kind ~= "" then
			bit.y -= bitFall * bit.speed
			if bit.y < floor or kind == "" then
				parkBit(bit)
			else
				bit.turn += bit.spinRate * dt
				local frame = CFrame.new(bit.x, bit.y, bit.z) * CFrame.fromAxisAngle(bit.axis, bit.turn)
				bit.a.CFrame = frame
				bit.b.CFrame = frame * bit.offset
				if bit.a.LocalTransparencyModifier ~= bitQ then
					bit.a.LocalTransparencyModifier = bitQ
					bit.b.LocalTransparencyModifier = bitQ
				end
			end
		end
	end

	-- 번개 줄기: 번쩍 → 잠깐 꺼짐 → 옅게 한 번 더. 구름과 함께 아래로 흐름
	if boltAt > 0 then
		local t = (clock - boltAt) / C.BoltSeconds
		if t >= 1 then
			hideBolt()
		else
			-- 번쩍 → 잠깐 꺼짐 → 옅게 한 번 더
			local transparency = if t < 0.5 then 0 elseif t < 0.65 then 1 else 0.45
			if transparency ~= boltShown then
				boltShown = transparency
				for _, part in ipairs(boltParts) do
					part.Transparency = transparency
				end
			end
			local drop = Vector3.new(0, -cloudFall, 0)
			for _, part in ipairs(boltParts) do
				part.CFrame += drop
			end
		end
	end

	-- 오로라
	showAurora(scene.Aurora * want, shown, dt, planetId, anchor, clock)
end

-- 검사용
AirScene._internal = {
	clouds = clouds,
	bits = bits,
	rays = rays,
	boltParts = boltParts,
	shapes = SHAPES,
	extents = EXTENTS,
	bitKinds = BIT_KINDS,
	allowed = allowed,
	inCorridor = inCorridor,
	padCovers = padCovers,
	padSpot = padSpot,
	padDepth = padDepth,
	padNight = padNight,
	padTint = padTint,
	placeFlight = placeFlight,
	placePad = placePad,
	placeBit = placeBit,
	state = function(): { [string]: any }
		return { active = active, shown = shown, mode = lastMode, boltAt = boltAt, aurora = auroraShown, padTurn = padTurn }
	end,
}

return AirScene
