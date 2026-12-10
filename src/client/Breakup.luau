-- 집어삼킴 (Nick 12-10 "충격파가 로켓 하단에 닿으면 부품이 하나둘씩 파편화되면서 떨어지고 충격파가 더 집어삼키면 전체가 폭발"):
-- 충격파에 잡히면 로켓이 바로 터지지 않고, 꼬리에 닿은 충격파 면이 아래부터 차오르며 로켓을 집어삼킵니다.
--  · 충격파 면(Backdrop 이 그림)은 잡힌 순간 꼬리 아래(Config.Ending.WaveY)에서 BlastAt 초 동안 SwallowY(선실 바닥 바로 아래)까지
--    처음엔 천천히, 갈수록 빠르게(Rise 제곱) 차오름. 엔딩 카메라(CameraRig)는 조금씩 다가가며 면보다 위를 지키고 차츰 크게 떨림
--  · 면이 닿은 선체 둘레에는 이글거리는 띠(2개). 면 아래로 잠긴 로켓 파트는 내 화면에서 숨김 (아래 선체는 같은 모양의 원기둥으로
--    바꿔 두고 면 높이부터 선실 바닥까지만 그림: 집어삼킨 만큼 짧아짐)
--  · 떨어져 나가는 부품: 엔진 노즐 8개가 하나씩 튕겨 나가 면에 떨어짐(BellsUntil 초까지) → 뒤쪽 핀 2장이 달아올라 꺾이며 떨어짐
--    (면 높이 Flaps) → 선체 판 Plates 장이 아래부터 차례로 달아올라 젖혀지며 뜯겨 떨어짐 (면이 그 판 아래 끝에 닿을 때마다)
--    노즐·핀은 진짜 로켓 파트를 내 화면에서만 숨기고(Ending 의 숨기기: 다음 판에 되돌림) 같은 모양의 사본을 날림.
--    선체 판은 선체와 같은 색 판을 그 자리에 띄움. 뜯길 때마다 불티, 큰 것(첫 노즐·핀·판 몇 장)은 '쾅' 소리와 흔들림(EndingCrack).
--    잡힌 뒤 0.5초에 충격파가 차오르는 굉음 (효과음 묶음의 ShockRise)
--  · 면이 선실 바닥 바로 아래에 닿으면(BlastAt) 로켓 전체가 터짐 (Ending.luau). 터진 바람에 면은 SinkTime 초 동안 꼬리 아래로 가라앉음
-- 시각 t 는 Ending 이 넘겨 줌 (잡힌 뒤 흐른 초). 떨어져 나가는 순서·방향은 잡힌 시각으로 정해서 모든 사람에게 같게 보입니다.
-- 폰 사양(프로젝트 규칙): 파트만 (파티클·빛 없음). 선체 판·불티·띠는 미리 만들어 다시 쓰고, 노즐·핀 사본은 처음 잡힐 때 한 번 만들어 다시 씀.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local State = require(script.Parent:WaitForChild("State"))

local Breakup = {}

local E = Config.Ending
local W = Config.World
local R = W.HullRadius

local WAVE_HALF = 3 -- 충격파 면(두께 6 원판)의 윗면은 가운데보다 이만큼 위
local SINK = 1.5 -- 떨어진 조각의 가운데가 면 윗면보다 이만큼 아래로 가면 잠긴 것으로 숨김
local GRAVITY = 62 -- 떨어지는 가속 (Ending 파편과 같음)
local SPARK_GRAVITY = 40
local SPARK_COUNT = 6
local BELLS_FLOWN = 8 -- 날리는 바깥 노즐 수 (안쪽 노즐은 선체 밑에 가려 보이지 않으므로 숨기기만)
local BELL_FROM = 0.06 -- 첫 노즐이 튕겨 나가는 시각(초)
local HEAT_TIME = 0.3 -- 핀·선체 판이 뜯기기 전 그 자리에서 달아오르는 시간(초)
local PEEL_TIME = 0.16 -- 선체 판이 윗변을 축으로 바깥으로 젖혀지는 시간
local PEEL_ANGLE = math.rad(70)
local BEND_TIME = 0.22 -- 핀이 붙은 아래 끝을 축으로 바깥·아래로 꺾이는 시간
local BEND_ANGLE = math.rad(28)
local LIFE = 3 -- 떨어져 나간 조각이 면에 잠기지 않아도 이 시간(초) 뒤에는 숨김
local CAMERA_NEAR = 30 -- 카메라(둥둥 카메라가 다가가는 길)에 이만큼 가까이 온 조각은 숨김 (화면을 덮지 않게, Ending 파편과 같음)
local PLATE_LOW = W.RocketBaseY + 1 -- 맨 아래 선체 판의 아래 끝
local PLATE_TOP_GAP = 12 -- 맨 위 선체 판의 아래 끝은 SwallowY 보다 이만큼 아래 (판 위 끝이 선실 바닥 아래)
-- 선체 판 자리: 엔딩 카메라 쪽에서 몇 도, 아래 판부터 (앞쪽 판은 달아오르는 색이 보이고, 좌우 가장자리에서 뜯기는 판은 배경에 잘 보임.
-- 갈수록 세게 날아가는 위쪽 판은 옆으로: 카메라 쪽으로 날아와 화면을 덮지 않게)
local PLATE_OFFSETS = { 18, -24, 62, -70, -10, 40, -46, 85, -88, 75 }
local PLATE_LEAD = 4 -- 선체 판은 면 윗면이 아래 끝보다 이만큼 아래일 때 뜯김 (날아가기 전에 면에 잠기지 않게)
local CRACK_PLATES = { [3] = true, [6] = true, [9] = true } -- '쾅' 소리·흔들림을 내는 선체 판 차례
-- 충격파가 차오르는 굉음 (효과음 묶음의 "ShockRise", 약 2.3초: 터지기 직전에 끝나게). 묶음에 없으면 조용히 넘어감 (Sfx)
local RISE_SOUND = "ShockRise"
local RISE_SOUND_AT = 0.5
local CAMERA_ANGLE = math.deg(math.atan2(E.Camera[1], E.Camera[3])) -- 엔딩 카메라 쪽 (선체 각도: x = sin, z = cos)

local HOT = Color3.fromRGB(255, 136, 58) -- 달아오른 쇠 (Ending 파편과 같음)
local DARK_HOT = Color3.fromRGB(176, 64, 32) -- 떨어지며 조금 식은 색
local STEEL = Color3.fromRGB(178, 182, 188) -- 선체 강철·용접선 (RocketShell 과 같은 색)
local WELD = Color3.fromRGB(129, 132, 137)
local BAND_HOT = Color3.fromRGB(255, 244, 196) -- 면이 닿은 선체 둘레 띠
local BAND_MID = Color3.fromRGB(255, 142, 46)
local EMBER_HOT = Color3.fromRGB(255, 196, 90)
local EMBER_COOL = Color3.fromRGB(255, 84, 30)

-- 한 덩어리로 움직이는 조각: 선체 판(파트 1), 노즐(2), 핀(약 6)
type Body = {
	kind: string, -- "plate" | "bell" | "flap"
	parts: { BasePart },
	rel: { CFrame }, -- 덩어리 기준 자리(pivot)에서 본 파트 자리
	base: { Color3 }, -- 파트마다 원래 색
	real: { BasePart }, -- 숨길 진짜 로켓 파트 (선체 판은 없음)
	center: Vector3, -- 덩어리 기준 자리에서 본 가운데 (날아갈 때 이 점을 축으로 돎)
	rest: CFrame, -- 처음 기준 자리 (월드). 판은 윗변, 핀은 붙은 아래 끝, 노즐은 가운데. X 축 = 젖히는 축
	heatAt: number, -- 그 자리에서 달아오르기 시작 (진짜 파트를 숨기고 사본을 보임)
	breakAt: number, -- 젖혀지기(꺾이기) 시작
	flyAt: number, -- 떨어져 나감
	bend: number, -- 젖히는 각도 (부호 포함, 기준 자리 X 축 둘레)
	velocity: Vector3,
	axis: Vector3, -- 날아가며 도는 축 (월드)
	spin: number,
	sunk: { boolean }, -- 파트마다 면에 잠겨 숨겼는지
	shown: boolean,
	realHidden: boolean,
}
type Spark = { at: number, origin: Vector3, velocity: Vector3, life: number, size: number, slot: number }
type Event = { at: number, strength: number, sound: string? }

local container: Folder
local hull: Part -- 아래 선체(LowerHull) 대신 그리는 원기둥: 면 높이부터 선실 바닥까지 (집어삼킨 만큼 짧아짐)
local band: Part -- 면이 닿은 선체 둘레의 밝은 띠
local halo: Part -- 그 바깥으로 면 위에 번지는 빛
local plates: { Body } = {}
local sparkParts: { Part } = {}
local bells: { Body } = {}
local innerBells: { BasePart } = {} -- 숨기기만 하는 안쪽 노즐 파트
local flaps: { Body } = {}
local lowerHull: BasePart? = nil -- 진짜 아래 선체 (잡히면 숨기고 hull 로 그림)
type Sunk = { part: BasePart, top: number }
local sinking: { Sunk } = {} -- 이번 판에 면에 잠기면 숨길 로켓 파트 (위 끝 높이 순): sinkBase + 날리지 않는 노즐
local sunkUpTo = 0 -- sinking 에서 숨긴 데까지
local hullHidden = false
local builtFor: Instance? = nil -- 노즐·핀 사본을 만든 로켓 모델
local sinkBase: { Sunk } = {} -- 로켓에서 모은 잠길 수 있는 파트 (노즐·핀·아래 선체 빼고, 안쪽 노즐 포함)
local bodies: { Body } = {} -- 이번 판에 움직이는 덩어리 전부
local sparks: { Spark } = {}
local events: { Event } = {}
local nextEvent = 1
local slotShown: { boolean } = {}

-- ------------------------------------------------------------ 충격파 면 높이 (Backdrop·CameraRig·Ending 이 같은 값을 씀)
-- 터지기 전 차오른 정도: 0 = 꼬리 아래(WaveY), 1 = SwallowY
local function climb(t: number): number
	if t <= 0 then
		return 0
	end
	return math.clamp(t / E.BlastAt, 0, 1) ^ E.Rise
end

-- 잡힌 뒤 t 초의 충격파 면 높이 (면 가운데 y). 터진 뒤에는 SinkTime 초 동안 다시 WaveY 로 가라앉음
function Breakup.waveY(t: number): number
	local top = E.SwallowY
	if t < E.BlastAt then
		return E.WaveY + (top - E.WaveY) * climb(t)
	end
	local v = math.clamp((t - E.BlastAt) / math.max(E.SinkTime, 0.01), 0, 1)
	return top + (E.WaveY - top) * (v * v * (3 - 2 * v))
end

-- 엔딩 카메라가 차오르는 면을 따라 올라간 높이 (터진 뒤에는 그 높이에 머묾: 불덩이가 화면 밖으로 빠지지 않게)
function Breakup.rise(t: number): number
	return (E.SwallowY - E.WaveY) * climb(math.min(t, E.BlastAt))
end

-- 집어삼키는 동안 카메라가 떨리는 세기 (0.12 ~ 0.62, 갈수록 커짐. 비행 중 위기 떨림은 0.3. 터진 뒤에는 0: 터지는 흔들림이 이어받음)
function Breakup.rumble(t: number): number
	if t < 0 or t >= E.BlastAt then
		return 0
	end
	local u = t / E.BlastAt
	return 0.12 + 0.5 * u * u
end

-- 충격파 면(가운데)이 높이 h 에 닿는 시각 (터지기 전)
local function timeAt(h: number): number
	local share = math.clamp((h - E.WaveY) / math.max(E.SwallowY - E.WaveY, 1), 0, 1)
	return E.BlastAt * share ^ (1 / E.Rise)
end

-- ------------------------------------------------------------ 만들기
local function localPart(class: string, name: string, material: Enum.Material): BasePart
	local part = Instance.new(class) :: BasePart
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Material = material
	part.Transparency = 1
	part.Parent = container
	return part
end

local function newBody(kind: string): Body
	return {
		kind = kind,
		parts = {},
		rel = {},
		base = {},
		real = {},
		center = Vector3.zero,
		rest = CFrame.new(),
		heatAt = math.huge,
		breakAt = math.huge,
		flyAt = math.huge,
		bend = 0,
		velocity = Vector3.zero,
		axis = Vector3.xAxis,
		spin = 0,
		sunk = {},
		shown = false,
		realHidden = false,
	}
end

function Breakup.init()
	container = Instance.new("Folder")
	container.Name = "RoflyBreakup"
	container.Parent = Workspace
	hull = localPart("Part", "SwallowHull", Enum.Material.Metal) :: Part
	hull.Shape = Enum.PartType.Cylinder
	band = localPart("Part", "SwallowBand", Enum.Material.Neon) :: Part
	band.Shape = Enum.PartType.Cylinder
	halo = localPart("Part", "SwallowHalo", Enum.Material.Neon) :: Part
	halo.Shape = Enum.PartType.Cylinder
	for i = 1, E.Plates do
		local body = newBody("plate")
		local part = localPart("Part", "HullPlate", Enum.Material.Metal)
		body.parts[1] = part
		body.rel[1] = CFrame.new()
		body.base[1] = STEEL
		body.sunk[1] = false
		plates[i] = body
	end
	for i = 1, SPARK_COUNT do
		sparkParts[i] = localPart("Part", "SwallowSpark", Enum.Material.Neon) :: Part
	end
end

-- 진짜 로켓 파트와 같은 모양의 사본 (Part·쐐기만. 다른 종류는 사본 없이 숨기기만)
local function copyOf(real: BasePart): BasePart?
	local class = real.ClassName
	if class ~= "Part" and class ~= "WedgePart" and class ~= "CornerWedgePart" then
		return nil
	end
	local part = localPart(class, "Broken" .. real.Name, real.Material)
	if real:IsA("Part") then
		(part :: Part).Shape = (real :: Part).Shape
	end
	part.Size = real.Size
	part.Color = real.Color
	part.CFrame = real.CFrame
	return part
end

-- 덩어리에 진짜 파트들을 넣음: 사본을 만들고 기준 자리에서 본 자리를 적어 둠
local function fill(body: Body, reals: { BasePart }, rest: CFrame)
	body.rest = rest
	local sum = Vector3.zero
	for _, real in ipairs(reals) do
		table.insert(body.real, real)
		local copy = copyOf(real)
		if copy then
			table.insert(body.parts, copy)
			local rel = rest:ToObjectSpace(real.CFrame)
			table.insert(body.rel, rel)
			table.insert(body.base, real.Color)
			table.insert(body.sunk, false)
			sum += rel.Position
		end
	end
	body.center = if #body.parts > 0 then sum / #body.parts else Vector3.zero
end

local function clearCopies()
	for _, list in ipairs({ bells, flaps }) do
		for _, body in ipairs(list) do
			for _, part in ipairs(body.parts) do
				part:Destroy()
			end
		end
		table.clear(list)
	end
	table.clear(innerBells)
	table.clear(sinkBase)
	table.clear(sinking)
	lowerHull = nil
	builtFor = nil
end

-- 파트의 위 끝 높이 (돌려 놓인 모양도: 세 축의 반 길이를 위쪽으로 잰 합)
local function topOf(part: BasePart): number
	local frame = part.CFrame
	local half = part.Size / 2
	return frame.Position.Y + math.abs(frame.RightVector.Y) * half.X + math.abs(frame.UpVector.Y) * half.Y + math.abs(frame.LookVector.Y) * half.Z
end

-- 로켓 모델에서 노즐(BellFlare·BellCollar)과 뒤쪽 핀(AftFlap…)을 찾아 사본을 만듦 (로켓이 바뀌었으면 다시)
local function collect()
	local rofly = Workspace:FindFirstChild("Rofly")
	local rocket = rofly and rofly:FindFirstChild("Rocket")
	if rocket == builtFor and rocket ~= nil then
		local stale = false
		for _, list in ipairs({ bells, flaps }) do
			for _, body in ipairs(list) do
				for _, real in ipairs(body.real) do
					if not real:IsDescendantOf(rocket) then
						stale = true
					end
				end
			end
		end
		if not stale then
			return
		end
	end
	clearCopies()
	if not rocket then
		return
	end
	builtFor = rocket
	-- 노즐: 나팔(BellFlare)과 목(BellCollar)을 가운데 (x, z) 로 묶음
	local groups: { [string]: { BasePart } } = {}
	local order: { string } = {}
	local flapParts: { BasePart } = {}
	local bots = rocket:FindFirstChild("Bots")
	local reach = E.SwallowY + WAVE_HALF + 0.5 -- 터지기 전에 잠길 수 있는 높이
	for _, item in ipairs(rocket:GetDescendants()) do
		if item:IsA("BasePart") and not (bots and item:IsDescendantOf(bots)) then
			local name = item.Name
			if name == "LowerHull" and item:IsA("Part") then
				lowerHull = item
			elseif name == "BellFlare" or name == "BellCollar" then
				local p = item.Position
				local key = string.format("%d,%d", math.round(p.X * 2), math.round(p.Z * 2))
				if not groups[key] then
					groups[key] = {}
					table.insert(order, key)
				end
				table.insert(groups[key], item)
			elseif string.sub(name, 1, 7) == "AftFlap" then
				table.insert(flapParts, item)
			else
				local top = topOf(item)
				if top < reach then
					table.insert(sinkBase, { part = item, top = top })
				end
			end
		end
	end
	table.sort(order)
	for _, key in ipairs(order) do
		local list = groups[key]
		local low, high = math.huge, -math.huge
		local x, z = 0, 0
		for _, part in ipairs(list) do
			local half = part.Size.X / 2 -- 세운 원기둥: 길이 축(X)이 위아래
			low = math.min(low, part.Position.Y - half)
			high = math.max(high, part.Position.Y + half)
			x, z = part.Position.X, part.Position.Z
		end
		if Vector2.new(x, z).Magnitude > R * 0.4 then
			local body = newBody("bell")
			fill(body, list, CFrame.new(x, (low + high) / 2, z))
			table.insert(bells, body)
		else
			-- 안쪽 노즐: 선체 밑에 가려 보이지 않으므로 날리지 않고 면에 잠기면 숨기기만
			for _, part in ipairs(list) do
				table.insert(innerBells, part)
				table.insert(sinkBase, { part = part, top = topOf(part) })
			end
		end
	end
	-- 뒤쪽 핀: 서로 반대쪽 두 장. 처음 파트 쪽과 같은 쪽인지로 나눔
	if #flapParts > 0 then
		local first = Vector3.new(flapParts[1].Position.X, 0, flapParts[1].Position.Z)
		local sides: { { BasePart } } = { {}, {} }
		for _, part in ipairs(flapParts) do
			local flat = Vector3.new(part.Position.X, 0, part.Position.Z)
			table.insert(sides[if flat:Dot(first) >= 0 then 1 else 2], part)
		end
		for _, list in ipairs(sides) do
			if #list == 0 then
				continue
			end
			local sum = Vector3.zero
			local hinge: BasePart? = nil
			for _, part in ipairs(list) do
				sum += part.Position
				if part.Name == "AftFlapHinge" then
					hinge = part
				end
			end
			local mid = sum / #list
			local out = Vector3.new(mid.X, 0, mid.Z)
			out = if out.Magnitude > 0.01 then out.Unit else Vector3.xAxis
			local tangent = Vector3.yAxis:Cross(out) -- 기준 자리 X 축 (선체 둘레 방향). Z 축 = 바깥쪽
			-- 꺾이는 축: 핀이 선체에 붙은 변의 아래 끝 (경첩 파트가 없으면 가장 낮은 파트의 안쪽)
			local pivot: Vector3
			if hinge then
				local a = hinge.CFrame:PointToWorldSpace(Vector3.new(0, -hinge.Size.Y / 2, 0))
				local b = hinge.CFrame:PointToWorldSpace(Vector3.new(0, hinge.Size.Y / 2, 0))
				pivot = if a.Y <= b.Y then a else b
			else
				local lowest = list[1]
				for _, part in ipairs(list) do
					if part.Position.Y < lowest.Position.Y then
						lowest = part
					end
				end
				pivot = Vector3.new(out.X * R, lowest.Position.Y, out.Z * R)
			end
			local body = newBody("flap")
			fill(body, list, CFrame.fromMatrix(pivot, tangent, Vector3.yAxis))
			table.insert(flaps, body)
		end
	end
end

-- ------------------------------------------------------------ 이번 판 계획 (잡힌 시각이 같으면 모두 같은 모양)
local function jitter(rng: Random, amount: number): number
	return (rng:NextNumber() * 2 - 1) * amount
end

local function addSpark(rng: Random, at: number, origin: Vector3, out: Vector3, speed: number)
	local dir = (out * (0.6 + rng:NextNumber() * 0.6) + Vector3.new(jitter(rng, 0.5), 0.5 + rng:NextNumber() * 0.7, jitter(rng, 0.5))).Unit
	table.insert(sparks, {
		at = at,
		origin = origin,
		velocity = dir * speed * (0.7 + rng:NextNumber() * 0.6),
		life = 0.45 + rng:NextNumber() * 0.25,
		size = 1.4 + rng:NextNumber() * 0.9,
		slot = #sparks % SPARK_COUNT + 1,
	})
end

local function addEvent(at: number, strength: number)
	table.insert(events, { at = at, strength = strength })
end

local function randomAxis(rng: Random): Vector3
	local v = Vector3.new(jitter(rng, 1), jitter(rng, 1), jitter(rng, 1))
	return if v.Magnitude > 0.05 then v.Unit else Vector3.xAxis
end

local function resetBody(body: Body)
	body.shown = false
	body.realHidden = false
	for i in ipairs(body.sunk) do
		body.sunk[i] = false
	end
end

function Breakup.plan(caughtAt: number)
	collect()
	local rng = Random.new((math.floor(caughtAt * 1000) + 7331) % 2147483647)
	table.clear(bodies)
	table.clear(sparks)
	table.clear(events)
	nextEvent = 1
	sunkUpTo = 0
	hullHidden = false
	table.clear(sinking)
	for _, entry in ipairs(sinkBase) do
		table.insert(sinking, entry)
	end
	if lowerHull then
		hull.Color = lowerHull.Color
		hull.Material = lowerHull.Material
	end

	-- 노즐: 섞은 차례로 BELL_FROM ~ BellsUntil 초에 하나씩 바깥으로 튕겨 나가 면에 떨어짐 (다다닥)
	local shuffled = table.clone(bells)
	for i = #shuffled, 2, -1 do
		local j = rng:NextInteger(1, i)
		shuffled[i], shuffled[j] = shuffled[j], shuffled[i]
	end
	local flown = math.min(#shuffled, BELLS_FLOWN)
	for i, body in ipairs(shuffled) do
		resetBody(body)
		if i > flown then
			-- 더 있으면 날리지 않고 안쪽 노즐처럼 면에 잠기면 숨기기만
			body.heatAt, body.breakAt, body.flyAt = math.huge, math.huge, math.huge
			for _, real in ipairs(body.real) do
				table.insert(sinking, { part = real, top = topOf(real) })
			end
			continue
		end
		local u = if flown > 1 then (i - 1) / (flown - 1) else 0
		local at = math.max(0.02, BELL_FROM + (E.BellsUntil - BELL_FROM) * u + jitter(rng, 0.02))
		body.heatAt, body.breakAt, body.flyAt = at, at, at
		body.bend = 0
		local p = body.rest.Position
		local out = Vector3.new(p.X, 0, p.Z).Unit
		local tangent = Vector3.yAxis:Cross(out)
		-- 위로도 튀어 올라 면 위로 포물선을 그리며 떨어짐 (노즐은 선체 밑에 있어 그대로 떨어지면 거의 안 보임)
		body.velocity = out * (30 + rng:NextNumber() * 14) + Vector3.new(0, 16 + rng:NextNumber() * 10, 0) + tangent * jitter(rng, 8)
		body.axis = randomAxis(rng)
		body.spin = (4 + rng:NextNumber() * 4) * (if rng:NextNumber() < 0.5 then -1 else 1)
		table.insert(bodies, body)
		addSpark(rng, at, p + out * 6, out, 55)
		if i == 1 then
			addEvent(at, 0.35)
		end
	end
	table.sort(sinking, function(a: Sunk, b: Sunk): boolean
		return a.top < b.top
	end)

	-- 뒤쪽 핀: 면이 Flaps 높이에 닿으면 (먼저 HEAT_TIME 동안 달아오름) 붙은 아래 끝을 축으로 바깥·아래로 꺾였다가 떨어져 나가며 돎
	local first = rng:NextInteger(1, math.max(1, #flaps))
	for i, body in ipairs(flaps) do
		resetBody(body)
		local k = (i - first) % math.max(1, #flaps) + 1 -- 먼저 꺾이는 핀이 판마다 바뀜
		local height = E.Flaps[k] or E.Flaps[#E.Flaps] or 20
		local at = timeAt(height) + jitter(rng, 0.03)
		body.heatAt = at - HEAT_TIME
		body.breakAt = at
		body.flyAt = at + BEND_TIME
		body.bend = BEND_ANGLE * (0.85 + rng:NextNumber() * 0.3)
		local out = body.rest.ZVector
		local tangent = body.rest.XVector
		body.velocity = out * (16 + rng:NextNumber() * 8) + Vector3.new(0, 6 + rng:NextNumber() * 6, 0) + tangent * jitter(rng, 5)
		-- 꺾이던 쪽으로 계속 돌며 (둘레 방향 축), 조금씩 다른 축도 섞음
		body.axis = (tangent + randomAxis(rng) * 0.35).Unit
		body.spin = 1.8 + rng:NextNumber() * 1.0
		table.insert(bodies, body)
		local hinge = body.rest.Position
		for s = 1, 3 do
			addSpark(rng, at, hinge + Vector3.new(0, s * 8, 0) + out * 2, out, 65)
		end
		addEvent(at, 0.55)
	end

	-- 선체 판: 아래부터 위로 Plates 장. 면 윗면이 그 판 아래 끝에 닿으면 뜯김 (먼저 HEAT_TIME 동안 그 자리에서 달아오름)
	local count = #plates
	for i, body in ipairs(plates) do
		resetBody(body)
		local u = if count > 1 then (i - 1) / (count - 1) else 0
		local bottom = PLATE_LOW + (E.SwallowY - PLATE_TOP_GAP - PLATE_LOW) * u
		local height = math.min(17 + rng:NextNumber() * 5, W.CabinFloorY - 2 - bottom)
		local width = 23 + rng:NextNumber() * 6
		local angle = CAMERA_ANGLE + PLATE_OFFSETS[(i - 1) % #PLATE_OFFSETS + 1] + jitter(rng, 6)
		local theta = math.rad(angle)
		local out = Vector3.new(math.sin(theta), 0, math.cos(theta))
		local part = body.parts[1]
		part.Size = Vector3.new(width, height, 1.1)
		body.base[1] = STEEL:Lerp(WELD, 0.05 + rng:NextNumber() * 0.25)
		-- 기준 자리 = 판 윗변 (X 축 = 선체 둘레 방향, Z 축 = 바깥쪽: RocketShell 의 판과 같은 방향)
		local top = bottom + height
		body.rest = CFrame.new(out * (R + 0.8) + Vector3.new(0, top, 0)) * CFrame.Angles(0, theta, 0)
		body.rel[1] = CFrame.new(0, -height / 2, 0)
		body.center = body.rel[1].Position
		local at = timeAt(bottom - PLATE_LEAD - WAVE_HALF) + jitter(rng, 0.03)
		body.heatAt = at - HEAT_TIME
		body.breakAt = at
		body.flyAt = at + PEEL_TIME
		body.bend = -PEEL_ANGLE * (0.85 + rng:NextNumber() * 0.25) -- 음수: 아래 끝이 바깥으로
		local tangent = body.rest.XVector
		-- 위쪽 판일수록 세게 (면이 갈수록 빨리 차올라 약하게 날리면 곧 잠김. 터지기 직전엔 거세게 뜯겨 나감)
		body.velocity = out * (30 + 25 * u + rng:NextNumber() * 14) + Vector3.new(0, 14 + 36 * u + rng:NextNumber() * 12, 0)
			+ tangent * jitter(rng, 10)
		body.axis = (-tangent + randomAxis(rng) * 0.6).Unit
		body.spin = 3 + rng:NextNumber() * 2.5
		table.insert(bodies, body)
		addSpark(rng, at, out * (R + 1) + Vector3.new(0, bottom, 0), out, 50)
		if CRACK_PLATES[i] then
			addEvent(at, 0.3)
		end
	end
	table.insert(events, { at = RISE_SOUND_AT, strength = 0, sound = RISE_SOUND })
	table.sort(events, function(a: Event, b: Event): boolean
		return a.at < b.at
	end)
	table.sort(sparks, function(a: Spark, b: Spark): boolean
		return a.at < b.at
	end)
	for i, spark in ipairs(sparks) do
		spark.slot = (i - 1) % SPARK_COUNT + 1
	end
end

-- ------------------------------------------------------------ 그리기 (모두 잡힌 뒤 흐른 시간 t 로 계산: 프레임이 끊겨도 같은 자리)
local function hideBody(body: Body)
	if body.shown then
		body.shown = false
		for _, part in ipairs(body.parts) do
			part.Transparency = 1
		end
	end
end

-- 덩어리 기준 자리: 그 자리 → 젖혀짐(꺾임) → 가운데를 축으로 돌며 던진 물체처럼 날아감
local function pivotAt(body: Body, t: number): CFrame
	if t < body.breakAt then
		return body.rest
	end
	local bendTime = body.flyAt - body.breakAt
	if t < body.flyAt and bendTime > 0 then
		local k = (t - body.breakAt) / bendTime
		return body.rest * CFrame.Angles(body.bend * k * k, 0, 0) -- 처음엔 천천히, 끝에 확
	end
	local bent = body.rest * CFrame.Angles(body.bend, 0, 0)
	local tau = t - body.flyAt
	local center = bent:PointToWorldSpace(body.center) + body.velocity * tau - Vector3.new(0, 0.5 * GRAVITY * tau * tau, 0)
	local rotation = CFrame.fromAxisAngle(body.axis, body.spin * tau) * bent.Rotation
	return CFrame.new(center) * rotation * CFrame.new(-body.center)
end

local function colorAt(body: Body, base: Color3, t: number): Color3
	if body.kind == "bell" then
		return base:Lerp(HOT, math.clamp((t - body.flyAt) / 0.15, 0, 1))
	end
	if t < body.breakAt then
		return base:Lerp(HOT, 0.75 * math.clamp((t - body.heatAt) / HEAT_TIME, 0, 1))
	end
	local tau = t - body.breakAt
	if tau < 0.2 then
		return base:Lerp(HOT, 0.75 + 0.25 * tau / 0.2)
	end
	return HOT:Lerp(DARK_HOT, math.clamp((tau - 0.2) / 1.2, 0, 1))
end

local function stepBody(body: Body, t: number, surface: number, hide: (Instance) -> (), eye: Vector3?)
	if t < body.heatAt then
		hideBody(body)
		return
	end
	if not body.realHidden then
		body.realHidden = true
		for _, real in ipairs(body.real) do
			hide(real)
		end
	end
	if t - body.flyAt > LIFE then
		hideBody(body)
		return
	end
	local pivot = pivotAt(body, t)
	local any = false
	for i, part in ipairs(body.parts) do
		if body.sunk[i] then
			continue
		end
		local frame = pivot * body.rel[i]
		if t >= body.flyAt and frame.Position.Y < surface - SINK then
			body.sunk[i] = true -- 면에 잠김 (다시 나오지 않음)
			part.Transparency = 1
			continue
		end
		if eye and (frame.Position - eye).Magnitude < CAMERA_NEAR then
			part.Transparency = 1
			continue
		end
		any = true
		part.CFrame = frame
		part.Color = colorAt(body, body.base[i], t)
		part.Transparency = 0
	end
	body.shown = any
end

local function stepBand(t: number, surface: number)
	if t < 0 or t >= E.BlastAt then
		band.Transparency = 1
		halo.Transparency = 1
		return
	end
	local flicker = math.noise(t * 9, 3.1) -- -0.5 ~ 0.5 쯤
	local warm = math.clamp(0.5 + flicker, 0, 1)
	local height = 7 + 2.5 * flicker
	band.Size = Vector3.new(height, 2 * (R + 5), 2 * (R + 5))
	band.CFrame = CFrame.new(0, surface + height / 2 - 1, 0) * CFrame.Angles(0, 0, math.pi / 2)
	band.Color = BAND_HOT:Lerp(BAND_MID, 0.35 + 0.4 * warm)
	band.Transparency = 0.08 + 0.12 * warm
	local spread = 2 * (R + 16 + 3 * math.noise(t * 4, 7.7))
	halo.Size = Vector3.new(2.4, spread, spread)
	halo.CFrame = CFrame.new(0, surface + 0.6, 0) * CFrame.Angles(0, 0, math.pi / 2)
	halo.Color = BAND_MID
	halo.Transparency = 0.6 + 0.1 * warm
end

local function stepSparks(t: number, surface: number)
	local active: { Spark? } = {}
	for _, spark in ipairs(sparks) do
		local tau = t - spark.at
		if tau >= 0 and tau < spark.life then
			active[spark.slot] = spark -- 같은 칸이면 나중 불티가 이어받음
		end
	end
	for slot, part in ipairs(sparkParts) do
		local spark = active[slot]
		local shown = false
		if spark then
			local tau = t - spark.at
			local position = spark.origin + spark.velocity * tau - Vector3.new(0, 0.5 * SPARK_GRAVITY * tau * tau, 0)
			if position.Y >= surface - SINK then
				local age = tau / spark.life
				part.Size = Vector3.one * spark.size
				part.CFrame = CFrame.new(position) * CFrame.Angles(tau * 7, tau * 5, 0)
				part.Color = EMBER_HOT:Lerp(EMBER_COOL, age)
				part.Transparency = math.clamp((age - 0.5) / 0.5, 0, 1)
				shown = true
			end
		end
		if not shown and slotShown[slot] then
			part.Transparency = 1
		end
		slotShown[slot] = shown
	end
end

-- 아래 선체: 진짜 파트를 숨기고 면 높이부터 위 끝까지만 같은 원기둥으로 그림 (터지면 숨김)
local function stepHull(t: number, surface: number, hide: (Instance) -> ())
	local real = lowerHull
	if not real or t >= E.BlastAt then
		hull.Transparency = 1
		return
	end
	if not hullHidden then
		hullHidden = true
		hide(real)
	end
	local half = real.Size.X / 2 -- 세운 원기둥: 길이 축(X)이 위아래
	local top = real.Position.Y + half
	local bottom = math.max(real.Position.Y - half, surface - 1)
	if top - bottom < 0.2 then
		hull.Transparency = 1
		return
	end
	hull.Size = Vector3.new(top - bottom, real.Size.Y, real.Size.Z)
	hull.CFrame = CFrame.new(real.Position.X, (top + bottom) / 2, real.Position.Z) * real.CFrame.Rotation
	hull.Transparency = 0
end

-- 매 프레임 (Ending.update 가 부름): t = 잡힌 뒤 흐른 초, hide = 진짜 로켓 파트를 내 화면에서 숨기는 함수 (다음 판에 되돌림)
function Breakup.step(t: number, hide: (Instance) -> ())
	local surface = Breakup.waveY(t) + WAVE_HALF
	stepBand(t, surface)
	stepHull(t, surface, hide)
	-- 면 아래로 잠긴 로켓 파트 (위 끝이 면 윗면보다 아래)
	while sunkUpTo < #sinking and sinking[sunkUpTo + 1].top < surface - 0.3 do
		sunkUpTo += 1
		hide(sinking[sunkUpTo].part)
	end
	local camera = Workspace.CurrentCamera
	local eye = if camera then camera.CFrame.Position else nil
	for _, body in ipairs(bodies) do
		stepBody(body, t, surface, hide, eye)
	end
	stepSparks(t, surface)
	-- 큰 것이 뜯기는 순간: '쾅' 소리·흔들림 (늦게 받아 지난 것은 건너뜀)
	while nextEvent <= #events and events[nextEvent].at <= t do
		local event = events[nextEvent]
		nextEvent += 1
		if t - event.at < 0.25 then
			if event.sound then
				State.emit("Sound", event.sound)
			else
				State.emit("EndingCrack", event.strength)
			end
		end
	end
end

-- 모두 숨김 (엔딩이 끝나거나 다음 판)
function Breakup.clear()
	hull.Transparency = 1
	band.Transparency = 1
	halo.Transparency = 1
	sunkUpTo = 0
	hullHidden = false
	for _, list in ipairs({ plates, bells, flaps }) do
		for _, body in ipairs(list) do
			hideBody(body)
			body.realHidden = false
		end
	end
	for slot, part in ipairs(sparkParts) do
		part.Transparency = 1
		slotShown[slot] = false
	end
	table.clear(bodies)
	table.clear(sparks)
	table.clear(events)
	nextEvent = 1
end

-- 검사용
Breakup._internal = {
	folder = function(): Folder
		return container
	end,
	bodies = bodies,
	plates = plates,
	bells = bells,
	flaps = flaps,
	innerBells = innerBells,
	sinking = sinking,
	hull = function(): Part
		return hull
	end,
	sparks = sparks,
	events = events,
	timeAt = timeAt,
	collect = collect,
}

return Breakup
