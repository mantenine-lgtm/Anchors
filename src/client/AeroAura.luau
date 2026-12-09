-- 대기권 원뿔 아우라 (Nick 12-09): 대기권을 빠르게 뚫고 올라갈 때 공기 저항으로 생기는 빛의 막.
-- 로켓 코 끝 바로 앞이 꼭짓점이고, 거기서 뒤(아래)로 원뿔 모양으로 길게 퍼집니다.
--  · 모양: 맨 위(꼭짓점 → 선체 어깨)는 곧은 원뿔 선, 그 아래로 갈수록 구불구불 일렁이며 자연스럽게 이어지고 꼬리 끝은 흐려짐.
--    일렁임 무늬는 아래 이음점일수록 늦게 와서 물결이 꼬리 쪽으로 흘러가는 것처럼 보임
--  · 바람 줄기: 가는 빛줄기가 막(빛 띠 한 줄의 곡선)을 따라 어깨에서 꼬리까지 공기처럼 흘러내림 (빠를수록 빨리)
--  · 크기: 빠를수록 길고 넓고 크게 일렁임 (속도를 로그로 봄. 보통 판 최고 속도 450 m/s 면 중간쯤, 아주 빠르면 가장 큼)
--  · 세기: 속도가 붙으면 나타나고, 공기가 옅어지는 대기권 끝(FadeFromKm ~ 100 km)에서 사라짐. 비행이 아니거나 로켓이 터지면 꺼짐
--  · 빛깔: 마찰 열(State.heat, 선체가 달아오르는 정도)이 낮으면 옅은 수증기빛, 뜨거우면 코 쪽 흰빛 → 주황 → 붉은빛 → 꼬리 보랏빛
-- 그리는 법: 꼭짓점에서 퍼지는 빛 띠(Beam) Rays 줄 × 4토막(곧은 위 · 조금 휘는 가운데 · 일렁이는 아래 · 크게 일렁이며 흐려지는 꼬리).
-- 토막 끝 이음점(Attachment)을 앞뒤 토막이 같이 쓰고 그 X축을 흐름 방향으로 두어 꺾임 없이 이어짐
-- (빛 띠 곡선은 Attachment0 의 +X 로 나가서 Attachment1 의 +X 를 따라 들어옴).
-- 빛 띠는 늘 카메라를 보고(FaceCamera) 더하기 섞기(LightEmission 1)라, 원뿔 가장자리에서 띠가 겹쳐 테두리가 더 밝게 빛남.
-- 파트·파티클·빛(Light)·그림 없이 빛 띠만 씀 (폰 사양. 이음점을 다는 보이지 않는 파트 하나뿐).
-- 월드 공간이라 선실 외창 너머와 바깥 시점이 같은 막을 봅니다. 선체가 달아오르는 빛은 Backdrop 이 그대로 맡음.
-- 전부 내 화면에서만 만드는 것이라 다른 사람에게 영향이 없습니다. 수치는 Config.AeroAura

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Route = require(Shared:WaitForChild("Route"))

local State = require(script.Parent:WaitForChild("State"))

local AeroAura = {}

local A = Config.AeroAura
local W = Config.World

local RAYS = A.Rays
local STREAKS = A.Streaks
local TAU = math.pi * 2
local DOWN = Vector3.new(0, -1, 0)
local RINGS = 3 -- 일렁이는 이음점 줄 수 (가운데 끝 · 아래 끝 · 꼬리 끝). 토막 = 곧은 위 1 + 이 수
local SEGMENTS = { 6, 6, 8, 10 } -- 토막마다 곡선을 나누는 수 (위는 거의 곧아서 적게)
local OVERLAP = 1.45 -- 이웃 줄과 겹치는 정도: 빛 띠 너비 = 그 자리 둘레 / 줄 수 × 이 값
local APEX_WIDTH = 1.5 -- 꼭짓점의 빛 띠 너비 (줄이 모두 한 점에 모임)
local TOP_CURL = 0.3 -- 첫 토막이 어깨에서 가운데 토막 방향으로 휘어 들어가는 손잡이 = 토막 길이 × 이 값 (코를 비켜 감)
local CURL = 0.38 -- 가운데·아래 토막의 곡선 손잡이 = 토막 길이 × 이 값
local FLARE = 1.12 -- 꼬리 끝으로 갈수록 조금 더 벌어짐 (끝 반지름이 곧게 퍼질 때의 이 배)
local SHAPE_STEP = 0.004 -- 크기가 이만큼 바뀌면 어깨 자리·빛 띠 너비·손잡이를 다시 넣음 (매 프레임 넣지 않게)
local FLICKER_LOW, FLICKER_TAIL = 0.08, 0.14 -- 아래 토막·꼬리 토막의 깜박임 폭 (줄마다 조금씩 일렁이듯)
local NOSE_FALLBACK = 1.84 -- 코 끝(NoseTip)을 못 찾으면: 선체 꼭대기 + 선체 반지름 × 이 값 (RocketShell 의 코 높이)
local HIDE_RATE = 6 -- 비행이 끝나면 이 빠르기(1/초)로 사라짐
local GLOW_RATE = 2.5 -- 세기가 따라가는 빠르기(1/초)
local SIZE_RATE = 1.2 -- 크기가 따라가는 빠르기(1/초). 미션 가속으로 속도가 확 뛰어도 부드럽게 커짐
local STREAK_WIDTH = { 2.6, 0.7 } -- 바람 줄기 너비 (앞머리, 꼬리)
local STREAK_LENGTH = { 0.14, 0.24 } -- 바람 줄기 길이: 원뿔 길이에 대한 비율 (줄기마다 이 사이)

-- 토막별 빛깔 (길이 따라 { 자리, R, G, B }). 수증기빛(열이 낮을 때)과 플라스마빛(뜨거울 때)은 자리가 같아야 섞을 수 있음.
-- 5번째 줄은 바람 줄기 (앞머리 → 꼬리)
local VAPOR = {
	{ { 0, 238, 246, 255 }, { 0.4, 214, 232, 255 }, { 1, 196, 222, 255 } },
	{ { 0, 196, 222, 255 }, { 1, 180, 212, 255 } },
	{ { 0, 180, 212, 255 }, { 1, 160, 194, 255 } },
	{ { 0, 160, 194, 255 }, { 0.6, 146, 180, 255 }, { 1, 138, 172, 255 } },
	{ { 0, 248, 252, 255 }, { 1, 196, 222, 255 } },
}
local PLASMA = {
	{ { 0, 255, 248, 228 }, { 0.4, 255, 198, 120 }, { 1, 255, 148, 74 } },
	{ { 0, 255, 148, 74 }, { 1, 255, 104, 64 } },
	{ { 0, 255, 104, 64 }, { 1, 246, 80, 120 } },
	{ { 0, 246, 80, 120 }, { 0.6, 214, 84, 190 }, { 1, 152, 98, 255 } },
	{ { 0, 255, 240, 210 }, { 1, 255, 150, 90 } },
}
local STREAK_PART = #VAPOR -- 빛깔·투명도 표에서 바람 줄기 줄
local COLOR_LEVELS = 6 -- 수증기빛 → 플라스마빛 단계 수 (미리 만들어 두고 열이 바뀔 때만 바꿔 넣음)

-- 투명도 (길이 따라 { 자리, 투명도 }). 전체 세기는 빛 띠의 Brightness 로 조절 (더하기 섞기라 어두울수록 옅음)
local FADE = {
	{ { 0, 0.94 }, { 0.3, 0.8 }, { 1, 0.8 } }, -- 꼭짓점은 줄이 모두 모여 겹치므로 하나하나는 옅게
	{ { 0, 0.8 }, { 1, 0.82 } },
	{ { 0, 0.82 }, { 1, 0.86 } },
	{ { 0, 0.86 }, { 0.5, 0.91 }, { 1, 1 } }, -- 꼬리: 끝으로 갈수록 흐려져 사라짐
	{ { 0, 0.3 }, { 0.35, 0.55 }, { 1, 1 } }, -- 바람 줄기: 앞머리가 밝고 꼬리로 흐려짐
}

type Ray = {
	angle: number,
	out: Vector3, -- 로켓 축에서 바깥쪽 (수평)
	side: Vector3, -- 둘레 방향 (수평)
	harm: { number }, -- 일렁임 무늬의 둘레 부분 { sin 2a, cos 2a, sin 3a, cos 3a, sin 5a, cos 5a } (a = angle)
	shoulder: Attachment, -- 첫 토막 끝 = 둘째 토막 처음 (어깨, 움직이지 않음)
	rings: { Attachment }, -- 일렁이는 이음점 (가운데 끝 · 아래 끝 · 꼬리 끝)
	beams: { Beam }, -- 토막 1 ~ RINGS + 1
	at: { Vector3 }, -- 지금 자리: 어깨, 이음점 1 ~ RINGS (바람 줄기가 같은 곡선을 따라감)
	dir: { Vector3 }, -- 지금 흐름 방향(길이 1): 어깨, 이음점 1 ~ RINGS
	seed: number, -- 깜박임 씨앗
}

type Streak = {
	beam: Beam,
	head: Attachment, -- 앞머리 (아래, 흐름 앞쪽)
	tail: Attachment, -- 꼬리 (위)
	ray: Ray, -- 따라 흐르는 줄
	depth: number, -- 앞머리가 꼭짓점에서 내려온 깊이 (스터드)
	length: number, -- 원뿔 길이에 대한 비율
	pace: number, -- 흐르는 빠르기 배율
}

local CHANNELS = 5 -- 일렁임 무늬 종류: 반지름 · 높이 · 안팎 기울기 · 둘레 비틀림 · 둘레 돌기

local container: Folder
local anchor: Part
local apex: Attachment
local rays: { Ray } = {}
local streaks: { Streak } = {}
local colors: { { ColorSequence } } = {} -- [단계][토막 1~4, 바람 줄기 5]
local phases: { { { number } } } = {} -- [이음점 줄][무늬] = 이번 프레임 무늬의 시간 부분 { cos, sin } × 3
local noseTop = W.RocketTopY + W.HullRadius * NOSE_FALLBACK
local random = Random.new()

local glow = 0 -- 지금 세기 (0~1, 부드럽게 따라감)
local size = 0 -- 지금 크기 (0~1, 부드럽게 따라감)
local shown = false -- 빛 띠가 켜져 있는지
local wavePhase = 0 -- 일렁임 시간: 프레임마다 (빠를수록 크게) 더함. 크기가 바뀌어도 무늬가 튀지 않음
local shapeSize = -1 -- 어깨·너비·손잡이를 마지막으로 넣은 크기
local colorLevel = -1 -- 마지막으로 넣은 빛깔 단계
local brightTop = -1 -- 위·가운데 토막에 마지막으로 넣은 밝기

-- 지금 모양 (applyShape 가 정함). 깊이는 꼭짓점에서 아래로 잰 거리
local shape = {
	apexY = 0,
	shoulderY = 0,
	shoulderDepth = 0,
	shoulderR = 0,
	spread = 0,
	length = 0,
	ringDepth = {} :: { number }, -- 일렁이는 이음점 줄마다: 꼭짓점에서 깊이, 높이, 반지름, 퍼지는 기울기
	ringY = {} :: { number },
	ringR = {} :: { number },
	ringSlope = {} :: { number },
	curl = {} :: { number }, -- 토막별 곡선 손잡이 길이 (빛 띠의 CurveSize)
	widths = {} :: { number }, -- 어깨, 이음점 줄마다 빛 띠 너비
	tipY = 0, -- 꼬리 끝 (미리보기 표시용)
	tipR = 0,
}

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local function ramp(x: number, a: number, b: number): number
	return math.clamp((x - a) / (b - a), 0, 1)
end

-- ------------------------------------------------------------ 만들기
local function numberSequence(points: { { number } }): NumberSequence
	local keys = {}
	for i, point in ipairs(points) do
		keys[i] = NumberSequenceKeypoint.new(point[1], point[2])
	end
	return NumberSequence.new(keys)
end

local function buildColors()
	for level = 1, COLOR_LEVELS do
		local mix = (level - 1) / (COLOR_LEVELS - 1)
		local set = {}
		for part, cold in ipairs(VAPOR) do
			local keys = {}
			for i, from in ipairs(cold) do
				local to = PLASMA[part][i]
				keys[i] = ColorSequenceKeypoint.new(from[1], Color3.fromRGB(
					math.floor(lerp(from[2], to[2], mix) + 0.5),
					math.floor(lerp(from[3], to[3], mix) + 0.5),
					math.floor(lerp(from[4], to[4], mix) + 0.5)
				))
			end
			set[part] = ColorSequence.new(keys)
		end
		colors[level] = set
	end
end

local function newAttachment(name: string): Attachment
	local attachment = Instance.new("Attachment")
	attachment.Name = name
	attachment.Parent = anchor
	return attachment
end

local function newBeam(name: string, from: Attachment, to: Attachment, segments: number, fade: NumberSequence, color: ColorSequence): Beam
	local beam = Instance.new("Beam")
	beam.Name = name
	beam.Attachment0 = from
	beam.Attachment1 = to
	beam.FaceCamera = true
	beam.LightEmission = 1
	beam.LightInfluence = 0
	beam.Brightness = 0
	beam.Segments = segments
	beam.Transparency = fade
	beam.Color = color
	beam.Enabled = false
	beam.Parent = anchor
	return beam
end

local function build()
	container = Instance.new("Folder")
	container.Name = "RoflyAeroAura"
	container.Parent = Workspace
	-- 이음점을 다는 보이지 않는 파트 (원점, 돌림 없음: 이음점 자리 = 월드 자리)
	anchor = Instance.new("Part")
	anchor.Name = "AuraAnchor"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.CastShadow = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(1, 1, 1)
	anchor.CFrame = CFrame.new()
	anchor.Parent = container

	buildColors()
	local fades = {}
	for part, points in ipairs(FADE) do
		fades[part] = numberSequence(points)
	end
	apex = newAttachment("Apex")
	for i = 1, RAYS do
		local angle = (i - 0.5) / RAYS * TAU
		local ray: Ray = {
			angle = angle,
			out = Vector3.new(math.sin(angle), 0, math.cos(angle)),
			side = Vector3.new(math.cos(angle), 0, -math.sin(angle)),
			harm = {
				math.sin(2 * angle), math.cos(2 * angle),
				math.sin(3 * angle), math.cos(3 * angle),
				math.sin(5 * angle), math.cos(5 * angle),
			},
			shoulder = newAttachment("Shoulder"),
			rings = {},
			beams = {},
			at = {},
			dir = {},
			seed = i * 1.37,
		}
		ray.beams[1] = newBeam("AuraTop", apex, ray.shoulder, SEGMENTS[1], fades[1], colors[1][1])
		local from = ray.shoulder
		for ring = 1, RINGS do
			local to = newAttachment("Ring" .. ring)
			ray.rings[ring] = to
			ray.beams[ring + 1] = newBeam("AuraRing" .. ring, from, to, SEGMENTS[ring + 1], fades[ring + 1], colors[1][ring + 1])
			from = to
		end
		rays[i] = ray
	end
	for i = 1, STREAKS do
		local head, tail = newAttachment("StreakHead"), newAttachment("StreakTail")
		local beam = newBeam("AuraStreak", head, tail, 1, fades[STREAK_PART], colors[1][STREAK_PART])
		beam.Width0 = STREAK_WIDTH[1]
		beam.Width1 = STREAK_WIDTH[2]
		streaks[i] = {
			beam = beam,
			head = head,
			tail = tail,
			ray = rays[(i - 1) % RAYS + 1],
			depth = -1, -- 처음 켜질 때 자리를 뽑음
			length = lerp(STREAK_LENGTH[1], STREAK_LENGTH[2], random:NextNumber()),
			pace = 0.8 + random:NextNumber() * 0.45,
		}
	end
	for ring = 1, RINGS do
		phases[ring] = {}
		for channel = 1, CHANNELS do
			phases[ring][channel] = { 1, 0, 1, 0, 1, 0 }
		end
	end
end

-- 코 끝 높이: 선체의 NoseTip(공 모양) 꼭대기
local function findNose()
	local rofly = Workspace:WaitForChild("Rofly", 30)
	local rocket = rofly and rofly:WaitForChild("Rocket", 30)
	local tip = rocket and rocket:WaitForChild("NoseTip", 10)
	if tip and tip:IsA("BasePart") then
		noseTop = tip.Position.Y + tip.Size.Y / 2
		shapeSize = -1
	end
end

-- ------------------------------------------------------------ 모양
-- 이음점 방향: X축 = x (길이 1, 빛 띠 곡선이 나가고 들어오는 방향), side 는 둘레 방향 (x 와 거의 직각)
local function frame(position: Vector3, x: Vector3, side: Vector3): CFrame
	local z = x:Cross(side).Unit
	local y = z:Cross(x)
	return CFrame.fromMatrix(position, x, y, z)
end

-- 크기(0~1)에 맞춘 원뿔: 꼭짓점·어깨·이음점 줄의 높이와 반지름. 어깨 이음점, 빛 띠 너비, 곡선 손잡이를 넣음
local function applyShape(s: number)
	shapeSize = s
	local apexY = noseTop + A.Standoff
	local shoulderY = W.RocketTopY - A.ShoulderDrop
	local shoulderDepth = apexY - shoulderY
	local shoulderR = lerp(A.ShoulderRadius[1], A.ShoulderRadius[2], s)
	local spread = lerp(A.Spread[1], A.Spread[2], s)
	local length = math.max(lerp(A.Length[1], A.Length[2], s), shoulderDepth + 60)
	local reach = length - shoulderDepth -- 어깨에서 꼬리 끝까지
	shape.apexY = apexY
	shape.shoulderY = shoulderY
	shape.shoulderDepth = shoulderDepth
	shape.shoulderR = shoulderR
	shape.spread = spread
	shape.length = length

	local function width(radius: number): number
		return TAU * radius / RAYS * OVERLAP
	end
	shape.curl[1] = math.sqrt(shoulderR * shoulderR + shoulderDepth * shoulderDepth) * TOP_CURL
	shape.widths[1] = width(shoulderR)
	local lastR, lastY = shoulderR, shoulderY
	for ring = 1, RINGS do
		-- f = 어깨에서 꼬리 끝까지 중 이 줄의 자리. 반지름 = 곧게 퍼진 반지름 × (1 + (FLARE - 1) f²): 끝으로 갈수록 조금 더 벌어짐
		local f = if ring < RINGS then A.RingAt[ring] else 1
		local x = reach * f
		local radius = shoulderR + spread * x * (1 + (FLARE - 1) * f * f)
		local y = shoulderY - x
		shape.ringDepth[ring] = shoulderDepth + x
		shape.ringY[ring] = y
		shape.ringR[ring] = radius
		shape.ringSlope[ring] = spread * (1 + 3 * (FLARE - 1) * f * f)
		shape.curl[ring + 1] = math.sqrt((radius - lastR) ^ 2 + (lastY - y) ^ 2) * CURL
		shape.widths[ring + 1] = width(radius) * (if ring == RINGS then 1.08 else 1)
		lastR, lastY = radius, y
	end
	shape.tipY = shape.ringY[RINGS]
	shape.tipR = shape.ringR[RINGS]

	apex.CFrame = CFrame.new(0, apexY, 0)
	for _, ray in ipairs(rays) do
		local position = Vector3.new(0, shoulderY, 0) + ray.out * shoulderR
		local forward = (ray.out * spread + DOWN).Unit
		ray.at[1] = position
		ray.dir[1] = forward
		ray.shoulder.CFrame = frame(position, forward, ray.side)
		for part, beam in ipairs(ray.beams) do
			-- 위 토막은 꼭짓점에서 곧게 나가고(손잡이 0) 어깨에서 다음 토막 방향으로 휘어 들어감 (코를 비켜 감)
			beam.Width0 = if part == 1 then APEX_WIDTH else shape.widths[part - 1]
			beam.Width1 = shape.widths[part]
			beam.CurveSize0 = if part == 1 then 0 else shape.curl[part]
			beam.CurveSize1 = shape.curl[part]
		end
	end
end

-- 일렁임 무늬: 둘레(a)와 시간(t)에 따라 부드럽게 바뀌는 -1~1 값 (c = 무늬마다 다른 씨앗)
--   0.55 sin(2a + t - 1.3 ring + c) + 0.3 sin(3a - 1.37 t - 1.9 ring + 2.3 c) + 0.15 sin(5a + 2.21 t - 2.7 ring + 3.1 c)
-- ring 이 클수록(아래 이음점) 같은 무늬가 늦게 와서 일렁임이 꼬리 쪽으로 흘러감.
-- sin(n a + φ) = sin(n a) cos φ + cos(n a) sin φ 로 나눠, 시간 부분은 프레임마다 줄·무늬마다 한 번(여기),
-- 둘레 부분은 줄마다 처음 한 번(ray.harm) 구해 둠 (폰에서 가볍게)
local function updatePhases(t: number)
	for ring = 1, RINGS do
		for channel = 1, CHANNELS do
			local c = (channel - 1) * 1.7
			local p = phases[ring][channel]
			local a1 = t - ring * 1.3 + c
			local a2 = -1.37 * t - ring * 1.9 + c * 2.3
			local a3 = 2.21 * t - ring * 2.7 + c * 3.1
			p[1], p[2] = math.cos(a1), math.sin(a1)
			p[3], p[4] = math.cos(a2), math.sin(a2)
			p[5], p[6] = math.cos(a3), math.sin(a3)
		end
	end
end

-- 위 토막(꼭짓점 → 어깨)은 곧게 두고, 그 아래 이음점 줄(ring 1 = 가운데 끝, 2 = 아래 끝, 3 = 꼬리 끝)을 일렁이게 함.
-- 반지름(Wave)·높이(Heave)가 흔들리고 흐름 방향이 안팎으로 기울고(Tilt) 둘레로 비틀리고(Twist) 줄이 둘레를 따라 조금 돎(Turn).
-- 아래 줄일수록 폭이 큼. 무늬 값 w1~w5 는 위 식 (줄마다 미리 구한 둘레 부분 × 이번 프레임 시간 부분)
local function applyWave(strength: number)
	for ring = 1, RINGS do
		local p = phases[ring]
		local p1, p2, p3, p4, p5 = p[1], p[2], p[3], p[4], p[5]
		local waveAmp = A.Wave[ring] * strength
		local heaveAmp = shape.length * A.Heave[ring] * strength
		local tiltAmp = A.Tilt[ring] * strength
		local twistAmp = A.Twist[ring] * strength
		local turnAmp = math.pi / RAYS * A.Turn[ring] * strength
		local baseR, baseY, slope = shape.ringR[ring], shape.ringY[ring], shape.ringSlope[ring]
		for _, ray in ipairs(rays) do
			local h = ray.harm
			local s2, c2, s3, c3, s5, c5 = h[1], h[2], h[3], h[4], h[5], h[6]
			local w1 = 0.55 * (s2 * p1[1] + c2 * p1[2]) + 0.3 * (s3 * p1[3] + c3 * p1[4]) + 0.15 * (s5 * p1[5] + c5 * p1[6])
			local w2 = 0.55 * (s2 * p2[1] + c2 * p2[2]) + 0.3 * (s3 * p2[3] + c3 * p2[4]) + 0.15 * (s5 * p2[5] + c5 * p2[6])
			local w3 = 0.55 * (s2 * p3[1] + c2 * p3[2]) + 0.3 * (s3 * p3[3] + c3 * p3[4]) + 0.15 * (s5 * p3[5] + c5 * p3[6])
			local w4 = 0.55 * (s2 * p4[1] + c2 * p4[2]) + 0.3 * (s3 * p4[3] + c3 * p4[4]) + 0.15 * (s5 * p4[5] + c5 * p4[6])
			local w5 = 0.55 * (s2 * p5[1] + c2 * p5[2]) + 0.3 * (s3 * p5[3] + c3 * p5[4]) + 0.15 * (s5 * p5[5] + c5 * p5[6])
			-- 둘레를 따라 돎: 줄의 바깥·둘레 방향을 그만큼 돌림
			local turn = turnAmp * w5
			local cosTurn, sinTurn = math.cos(turn), math.sin(turn)
			local out = ray.out * cosTurn + ray.side * sinTurn
			local side = ray.side * cosTurn - ray.out * sinTurn
			local position = Vector3.new(0, baseY + heaveAmp * w2, 0) + out * (baseR * (1 + waveAmp * w1))
			local forward = (out * (slope + tiltAmp * w3) + side * (twistAmp * w4) + DOWN).Unit
			ray.at[ring + 1] = position
			ray.dir[ring + 1] = forward
			ray.rings[ring].CFrame = frame(position, forward, side)
		end
	end
end

-- 빛 띠 곡선 (3차 베지어): 손잡이 p1 = 시작 이음점 + X축 × CurveSize0, p2 = 끝 이음점 - X축 × CurveSize1
local function bezier(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, u: number): Vector3
	local v = 1 - u
	return p0 * (v * v * v) + p1 * (3 * v * v * u) + p2 * (3 * v * u * u) + p3 * (u * u * u)
end

-- 막 위의 한 점: 줄 ray 의 빛 띠 곡선에서 꼭짓점으로부터 깊이 depth 인 곳 (바람 줄기가 빛 띠와 같은 곡선을 따라 흐름)
local function surfacePoint(ray: Ray, depth: number): Vector3
	local from, fromDir = ray.at[1], ray.dir[1]
	if depth <= shape.shoulderDepth then
		local top = Vector3.new(0, shape.apexY, 0)
		return bezier(top, top, from - fromDir * shape.curl[1], from, math.max(depth, 0) / shape.shoulderDepth)
	end
	local fromDepth = shape.shoulderDepth
	for ring = 1, RINGS do
		local to, toDir = ray.at[ring + 1], ray.dir[ring + 1]
		local toDepth = shape.ringDepth[ring]
		if depth <= toDepth or ring == RINGS then
			local curl = shape.curl[ring + 1]
			local u = math.clamp((depth - fromDepth) / (toDepth - fromDepth), 0, 1)
			return bezier(from, from + fromDir * curl, to - toDir * curl, to, u)
		end
		from, fromDir, fromDepth = to, toDir, toDepth
	end
	return from
end

-- 바람 줄기: 어깨 근처에서 생겨 아무 줄이나 따라 꼬리까지 흘러내리고, 지나가면 다른 줄에서 다시 생김
local function respawn(streak: Streak, spread: boolean)
	streak.ray = rays[random:NextInteger(1, RAYS)]
	local start = shape.shoulderDepth * 0.85
	streak.depth = if spread then lerp(start, shape.length, random:NextNumber()) else start - random:NextNumber() * 40
end

local function applyStreaks(dt: number)
	local metersPerSecond = math.max(State.flight.speed, 0) * 1000
	local flow = 60 + 140 * math.log10(1 + metersPerSecond / 5) -- 배경이 흐르는 빠르기와 같은 식 (Backdrop)
	local length = shape.length
	for _, streak in ipairs(streaks) do
		if streak.depth < 0 then
			respawn(streak, true)
		end
		streak.depth += flow * streak.pace * dt
		local reach = streak.length * length
		if streak.depth - reach > length then
			respawn(streak, false)
		end
		local ray = streak.ray
		local headDepth = math.min(streak.depth, length)
		local tailDepth = math.max(streak.depth - reach, shape.shoulderDepth * 0.6)
		local lift = ray.out * 1.5 -- 막보다 아주 조금 바깥 (막 띠와 겹쳐 깜박이지 않게)
		local head = surfacePoint(ray, headDepth) + lift
		local tail = surfacePoint(ray, tailDepth) + lift
		local along = tail - head
		local unit = if along.Magnitude < 0.5 then Vector3.yAxis else along.Unit
		streak.head.CFrame = frame(head, unit, ray.side)
		streak.tail.CFrame = frame(tail, unit, ray.side)
		-- 생길 때 서서히 나타나고 끝에 닿으면 사라짐
		local fadeIn = math.clamp((streak.depth - shape.shoulderDepth * 0.85) / (length * 0.12), 0, 1)
		local fadeOut = math.clamp((length - tailDepth) / (length * 0.3), 0, 1)
		streak.beam.Brightness = glow * fadeIn * fadeOut
	end
end

-- ------------------------------------------------------------ 켜고 끄기·빛깔·밝기
local function eachBeam(callback: (Beam, number) -> ())
	for _, ray in ipairs(rays) do
		for part, beam in ipairs(ray.beams) do
			callback(beam, part)
		end
	end
	for _, streak in ipairs(streaks) do
		callback(streak.beam, STREAK_PART)
	end
end

local function setShown(on: boolean)
	if shown == on then
		return
	end
	shown = on
	eachBeam(function(beam: Beam, _part: number)
		beam.Enabled = on
	end)
	if on then
		shapeSize = -1
		brightTop = -1
		for _, streak in ipairs(streaks) do
			streak.depth = -1
		end
	end
end

-- 마찰 열(0~1)에 맞는 빛깔 단계. 단계 경계에서 왔다 갔다 하지 않게 반 단계 넘게 벗어날 때만 바꿈
local function applyColors(heat: number)
	local want = math.clamp(heat * 1.25, 0, 1) * (COLOR_LEVELS - 1) + 1
	if colorLevel > 0 and math.abs(want - colorLevel) < 0.6 then
		return
	end
	local level = math.clamp(math.floor(want + 0.5), 1, COLOR_LEVELS)
	if level == colorLevel then
		return
	end
	colorLevel = level
	local set = colors[level]
	eachBeam(function(beam: Beam, part: number)
		beam.Color = set[part]
	end)
end

local function applyBrightness(clock: number)
	if math.abs(glow - brightTop) > 0.003 then
		brightTop = glow
		for _, ray in ipairs(rays) do
			for part = 1, RINGS - 1 do
				ray.beams[part].Brightness = glow
			end
		end
	end
	-- 아래 두 토막(아래 · 꼬리)은 줄마다 조금씩 일렁이듯 깜박임 (매 프레임)
	for _, ray in ipairs(rays) do
		local flicker = math.noise(clock * 2.3, ray.seed)
		ray.beams[RINGS].Brightness = glow * (1 - FLICKER_LOW + FLICKER_LOW * flicker)
		ray.beams[RINGS + 1].Brightness = glow * (1 - FLICKER_TAIL + FLICKER_TAIL * flicker)
	end
end

-- ------------------------------------------------------------ 매 프레임
function AeroAura.init()
	build()
	task.spawn(findNose)
end

-- 이번 프레임에 바라는 세기와 크기 (0~1)
local function targets(): (number, number)
	if not State.flying() or State.wrecked then
		return 0, 0
	end
	local f = State.flight
	local endKm = Route.atmosphereEndKm()
	local air = math.clamp((endKm - f.km) / (endKm - A.FadeFromKm), 0, 1)
	local metersPerSecond = math.max(f.speed, 0) * 1000
	local fast = ramp(metersPerSecond, A.GlowFromSpeed, A.GlowFullSpeed)
	local big = ramp(math.log(math.max(metersPerSecond, 1)), math.log(A.SizeFromSpeed), math.log(A.SizeFullSpeed))
	return fast * fast * (3 - 2 * fast) * air, big
end

function AeroAura.update(dt: number)
	local wantGlow, wantSize = targets()
	if State.wrecked then
		glow = 0 -- 로켓이 터지면 바로 끔
	else
		local rate = if wantGlow < glow and not State.flying() then HIDE_RATE else GLOW_RATE
		glow += (wantGlow - glow) * math.min(1, dt * rate)
	end
	if glow < 0.004 then
		if wantGlow <= 0 then
			glow = 0
		end
		size = wantSize -- 안 보이는 동안은 크기를 바로 맞춰 둠 (나타날 때 지금 속도의 크기로)
		setShown(false)
		return
	end
	size += (wantSize - size) * math.min(1, dt * SIZE_RATE)
	setShown(true)
	-- 빠를수록(크기가 클수록) 조금 더 빨리·크게 일렁임
	wavePhase += dt * A.WaveSpeed * (1 + 0.6 * size)
	if shapeSize < 0 or math.abs(size - shapeSize) >= SHAPE_STEP then
		applyShape(size)
	end
	updatePhases(wavePhase)
	applyWave(0.6 + 0.4 * size)
	applyStreaks(dt)
	applyColors(State.heat)
	applyBrightness(os.clock())
end

-- 검사·미리보기용: 지금 상태를 들여다봄
AeroAura._internal = {
	rays = rays,
	streaks = streaks,
	shape = shape,
	state = function(): (number, number, boolean)
		return glow, size, shown
	end,
	reshape = function()
		shapeSize = -1
	end,
}

return AeroAura
