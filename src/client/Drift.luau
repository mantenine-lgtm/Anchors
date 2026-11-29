-- 둥둥 (Nick 11-29): 로켓이 터지면 탄 사람(승무원·관전자)과 봇이 여러 가지 앉은 자세로 우주에 둥둥 떠서 바깥으로 퍼져 나갑니다.
-- 서버(Seating.drift·Bots.drift)는 잡힌 순간 캐릭터를 그 자리에 고정하고, 로켓이 터지는 서버 시각(DriftAt)·떠나는 자리(DriftFrom)·
-- 번호(DriftOrder)를 캐릭터·봇 모델 속성으로 알립니다. 떠가는 길과 자세는 잡힌 시각과 번호로 정해서 모든 화면에서 같게 보이고,
-- 움직임은 각자 화면에서만 계산합니다 (서버가 고정한 파트를 내 화면에서만 옮김. 서버·네트워크 일 없음).
--  · 길: 선실 가운데에서 바깥쪽으로(좌우 ±Spread 도, 위아래로도 조금) 처음엔 빠르게 튀어 나갔다가 점점 느려지고(Burst),
--    그 뒤 천천히 계속 떠감(Float). 위아래로 살짝 출렁이고(Bob), 앉은 자세가 잘 보이게 대부분은 똑바로 앉은 채 처음엔
--    빠르게, 그 뒤 천천히 제자리에서 돌며(Spin) 조금 기울어 살랑살랑 흔들림(Tilt·Rock). 몇 명만 천천히 공중제비(Tumble)
--  · 자세: 앉은 자세 8가지(의자·무릎 끌어안기·책상다리·뒤로 기대기·한쪽 무릎 세우기·손 흔들기·만세·명상)를 번호대로 돌아가며.
--    캐릭터는 관절(Motor6D)의 C0 만 바꾸고(R15·R6 이름), 봇은 블록 인형의 팔·다리·머리 파트를 몸통에 맞춰 놓음
--  · 카메라(CameraRig)는 Drift.mine() 으로 내 캐릭터가 떠가는 길과, 다른 사람에게 가리지 않는 카메라 방향을 받음
-- 폰 사양(프로젝트 규칙): 사람마다 매 프레임 몸통 자리 하나만 옮기고(관절은 자세를 정할 때 한 번), 카메라에서 SwayRange 안의
-- 사람만 팔·다리를 살짝 흔듦. 새로 떠오른 사람은 0.5초마다 찾음. 엔딩이 끝나면(다음 판) 관절과 자리를 되돌림
-- (서버도 판이 끝나면 캐릭터를 새로 만들고 봇을 치움)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local State = require(script.Parent:WaitForChild("State"))

local Drift = {}

local D = Config.Drift
local W = Config.World
local player = Players.LocalPlayer

local RESCAN = 0.5 -- 새로 떠오른 사람·봇을 찾는 간격(초)
local CENTER = Vector3.new(0, (W.CabinFloorY + W.CabinCeilY) / 2, 0) -- 선실 가운데 (여기서 바깥으로 퍼짐)
local SEED_STEP = 7919 -- 번호마다 다른 난수가 나오게 곱하는 수 (소수)
local REST = "DriftRest" -- 자세를 바꾸기 전 관절 C0·봇 파트 자리 (내 화면에서만 붙여 둠. 되돌릴 때 씀)
local CAMERA_SIDES = { 35, -35, 70, -70, 0 } -- 카메라를 둘 방향 후보: 내가 떠가는 바깥쪽에서 좌우로 몇 도 (앞쪽이 먼저)
local CAMERA_AHEAD = { 0.5, 3, 8, 16 } -- 카메라 방향을 고를 때 다른 사람이 가리는지 보는 때 (지금부터 몇 초 뒤)
local CAMERA_CLEAR = 2.5 -- 시선이 내 캐릭터 이만큼 앞에서 끝나는 것으로 봄 (내 옆에 붙은 사람은 가리는 것으로 안 셈)
local WAVE_DEGREES = 22 -- 손 흔들기: 흔드는 각도 (도, ±)
local WAVE_SPEED = 10 -- 손 흔들기: 빠르기 (라디안/초, 약 1.6번/초)
local SWAY_SPEED = 1.9 -- 팔·다리를 살짝 흔드는 빠르기 (라디안/초)
-- 팔·다리를 살짝 흔드는 각도 (도). 물에 뜬 것처럼 느릿하게
local SWAY = { LeftShoulder = 6, RightShoulder = 6, LeftHip = 4, RightHip = 4, Neck = 3 }

-- R6 관절 이름 -> 자세 표의 이름 (R6 은 무릎·팔꿈치·허리가 없어서 다리·팔을 편 채로 앉음)
local R6_NAMES: { [string]: string } = {
	["Left Shoulder"] = "LeftShoulder",
	["Right Shoulder"] = "RightShoulder",
	["Left Hip"] = "LeftHip",
	["Right Hip"] = "RightHip",
	["Neck"] = "Neck",
}
-- 봇 블록 인형 파트 -> 자세 표의 관절 (머리는 아래 끝, 팔·다리는 위 끝을 축으로 돎. 무릎·팔꿈치 없음)
local BOT_JOINTS: { [string]: string } = {
	Head = "Neck",
	LeftArm = "LeftShoulder",
	RightArm = "RightShoulder",
	LeftLeg = "LeftHip",
	RightLeg = "RightHip",
}

type Pose = { name: string, joints: { [string]: { number } }, wave: string? }

-- 앉은 자세: 관절 이름 -> { x, y, z } 도 (몸통 쪽 파트 기준으로 돌림. z 먼저, 그다음 y, 마지막 x)
--  x: 팔·다리는 앞으로 듦(+), 허리·목은 뒤로 젖힘(+), 무릎은 굽힘(-), 팔꿈치는 굽힘(+)
--  z: 오른쪽 팔·다리는 바깥으로(+), 왼쪽은 바깥으로(-)   y: 비틂
--  wave: 그 관절을 크게 흔듦 (손 흔들기)
local POSES: { Pose } = {
	{
		name = "의자",
		joints = {
			LeftHip = { 90, 0, -4 },
			RightHip = { 90, 0, 4 },
			LeftKnee = { -90, 0, 0 },
			RightKnee = { -90, 0, 0 },
			LeftShoulder = { 38, 0, -6 },
			RightShoulder = { 38, 0, 6 },
			LeftElbow = { 40, 0, 0 },
			RightElbow = { 40, 0, 0 },
		},
	},
	{
		name = "무릎 끌어안기",
		joints = {
			Waist = { -22, 0, 0 },
			Neck = { -8, 0, 0 },
			LeftHip = { 120, 0, -3 },
			RightHip = { 120, 0, 3 },
			LeftKnee = { -135, 0, 0 },
			RightKnee = { -135, 0, 0 },
			LeftShoulder = { 72, 0, 14 },
			RightShoulder = { 72, 0, -14 },
			LeftElbow = { 70, 0, 0 },
			RightElbow = { 70, 0, 0 },
		},
	},
	{
		name = "책상다리",
		joints = {
			LeftHip = { 171, 57, -90 },
			RightHip = { 171, -57, 90 },
			LeftKnee = { -102, 0, 0 },
			RightKnee = { -102, 0, 0 },
			LeftShoulder = { 26, 0, -14 },
			RightShoulder = { 26, 0, 14 },
			LeftElbow = { 52, 0, 0 },
			RightElbow = { 52, 0, 0 },
		},
	},
	{
		name = "뒤로 기대기",
		joints = {
			Waist = { 20, 0, 0 },
			Neck = { 10, 0, 0 },
			LeftHip = { 68, 0, -6 },
			RightHip = { 68, 0, 6 },
			LeftKnee = { -48, 0, 0 },
			RightKnee = { -48, 0, 0 },
			LeftShoulder = { 0, 0, -150 },
			RightShoulder = { 0, 0, 150 },
			LeftElbow = { 118, 0, 0 },
			RightElbow = { 118, 0, 0 },
		},
	},
	{
		name = "한쪽 무릎 세우기",
		joints = {
			RightHip = { 112, 0, 8 },
			RightKnee = { -122, 0, 0 },
			LeftHip = { 82, 0, -6 },
			LeftKnee = { -16, 0, 0 },
			RightShoulder = { 55, 0, 10 },
			RightElbow = { 30, 0, 0 },
			LeftShoulder = { -24, 0, -16 },
			LeftElbow = { 10, 0, 0 },
		},
	},
	{
		name = "손 흔들기",
		joints = {
			LeftHip = { 90, 0, -4 },
			RightHip = { 90, 0, 4 },
			LeftKnee = { -80, 0, 0 },
			RightKnee = { -80, 0, 0 },
			RightShoulder = { 0, 0, 150 },
			RightElbow = { 22, 0, 0 },
			LeftShoulder = { 34, 0, -6 },
			LeftElbow = { 40, 0, 0 },
		},
		wave = "RightShoulder",
	},
	{
		name = "만세",
		joints = {
			Neck = { 14, 0, 0 },
			LeftHip = { 95, 0, -10 },
			RightHip = { 95, 0, 10 },
			LeftKnee = { -70, 0, 0 },
			RightKnee = { -70, 0, 0 },
			LeftShoulder = { 0, 0, -165 },
			RightShoulder = { 0, 0, 165 },
			LeftElbow = { 10, 0, 0 },
			RightElbow = { 10, 0, 0 },
		},
	},
	{
		name = "명상",
		joints = {
			Neck = { -12, 0, 0 },
			LeftHip = { 180, 51, -93 },
			RightHip = { 180, -51, 93 },
			LeftKnee = { -110, 0, 0 },
			RightKnee = { -110, 0, 0 },
			LeftShoulder = { 20, 0, -26 },
			RightShoulder = { 20, 0, 26 },
			LeftElbow = { 34, 0, 0 },
			RightElbow = { 34, 0, 0 },
		},
	},
}

type Joint = { motor: Motor6D, rest: CFrame, turn: CFrame, name: string }
type BotPart = { part: BasePart, rest: CFrame, pivot: CFrame, rel: CFrame, turn: CFrame, name: string }
type Rider = {
	model: Model,
	root: BasePart,
	bot: boolean,
	order: number,
	from: CFrame,
	dir: Vector3,
	burst: number,
	float: number,
	bobHeight: number,
	bobSpeed: number,
	bobPhase: number,
	axis: Vector3,
	spinBurst: number,
	spinSlow: number,
	tilt: number,
	rockAngle: number,
	rockSpeed: number,
	rockPhase: number,
	tumble: number,
	swayPhase: number,
	poseIndex: number,
	pose: Pose,
	joints: { Joint },
	parts: { BotPart },
	posed: boolean,
	swaying: boolean,
	seen: number,
}
export type Mine = { position: Vector3, since: number, seen: number, side: Vector3 }

local riders: { [Model]: Rider } = {}
local activeFor = 0 -- 지금 둥둥 중인 판의 잡힌 시각 (0 = 둥둥 아님)
local scanAt = 0
local cameraSide: Vector3? = nil -- 이번 판에 고른 카메라 방향 (가로 단위 벡터)

-- ------------------------------------------------------------ 길 (모두 터진 뒤 흐른 시간 t 로 계산: 프레임이 끊겨도, 늦게 봐도 같은 자리)
local function driftAt(): number
	return activeFor + Config.Ending.BlastAt
end

-- 출렁임을 뺀 몸통 자리: 튀어 나간 거리는 빠르기 × BurstTime 에 가까워지며 멈추고, 그 뒤로는 Float 빠르기로 떠감
local function track(r: Rider, t: number): Vector3
	local k = 1 - math.exp(-t / D.BurstTime)
	return r.from.Position + r.dir * (r.burst * D.BurstTime * k + r.float * t)
end

-- 몸통 자리와 방향: 길 + 출렁임, 제자리 돌기(세로축) 뒤에 가로축으로 기울기·흔들림·공중제비 (t = 0 이면 떠나는 자리 그대로)
local function bodyCFrame(r: Rider, t: number): CFrame
	local k = 1 - math.exp(-t / D.BurstTime)
	local bob = r.bobHeight * (math.sin(r.bobSpeed * t + r.bobPhase) - math.sin(r.bobPhase))
	local spin = r.spinBurst * D.BurstTime * k + r.spinSlow * t
	local tilt = r.tilt * k + r.rockAngle * (math.sin(r.rockSpeed * t + r.rockPhase) - math.sin(r.rockPhase)) + r.tumble * t
	return CFrame.new(track(r, t) + Vector3.new(0, bob, 0))
		* CFrame.fromAxisAngle(r.axis, tilt)
		* CFrame.Angles(0, spin, 0)
		* r.from.Rotation
end

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

-- 이번 판·이 번호의 길과 자세 (잡힌 시각과 번호가 같으면 모든 화면에서 같음)
local function plan(r: Rider)
	local rng = Random.new((math.floor(activeFor * 1000) + r.order * SEED_STEP) % 2147483647)
	local flat = Vector3.new(r.from.X - CENTER.X, 0, r.from.Z - CENTER.Z)
	local angle = rng:NextNumber() * math.pi * 2 -- 선실 한가운데에 서 있던 사람만 씀
	local out = if flat.Magnitude > 3 then flat.Unit else Vector3.new(math.cos(angle), 0, math.sin(angle))
	out = CFrame.Angles(0, math.rad(D.Spread) * (rng:NextNumber() * 2 - 1), 0):VectorToWorldSpace(out)
	r.dir = (out + Vector3.new(0, lerp(D.RiseMin, D.RiseMax, rng:NextNumber()), 0)).Unit
	r.burst = lerp(D.BurstMin, D.BurstMax, rng:NextNumber())
	r.float = lerp(D.FloatMin, D.FloatMax, rng:NextNumber())
	r.bobHeight = D.BobHeight * (0.7 + rng:NextNumber() * 0.6)
	r.bobSpeed = math.pi * 2 / (D.BobPeriod * (0.8 + rng:NextNumber() * 0.4))
	r.bobPhase = rng:NextNumber() * math.pi * 2
	local tiltAngle = rng:NextNumber() * math.pi * 2
	r.axis = Vector3.new(math.cos(tiltAngle), 0, math.sin(tiltAngle)) -- 기우는 축 (가로)
	local sign = if rng:NextNumber() < 0.5 then -1 else 1
	r.spinBurst = D.SpinBurst * (0.6 + rng:NextNumber() * 0.4) * sign
	r.spinSlow = D.SpinSlow * (0.5 + rng:NextNumber() * 0.5) * sign
	r.tilt = math.rad(D.TiltMax) * rng:NextNumber()
	r.rockAngle = math.rad(D.RockDegrees) * (0.6 + rng:NextNumber() * 0.4)
	r.rockSpeed = math.pi * 2 / (D.RockPeriod * (0.8 + rng:NextNumber() * 0.4))
	r.rockPhase = rng:NextNumber() * math.pi * 2
	local tumbles = rng:NextNumber() < D.TumbleShare
	r.tumble = if tumbles then D.TumbleSpeed * (0.7 + rng:NextNumber() * 0.3) * (if rng:NextNumber() < 0.5 then -1 else 1) else 0
	r.swayPhase = rng:NextNumber() * math.pi * 2
	-- 자세는 번호대로 돌아가며 (판마다 시작이 바뀜): 몇 명이 타든 여러 자세가 섞임
	r.poseIndex = (r.order - 1 + math.floor(activeFor) % #POSES) % #POSES + 1
	r.pose = POSES[r.poseIndex]
end

-- ------------------------------------------------------------ 자세
local function turnOf(angles: { number }?): CFrame
	if not angles then
		return CFrame.identity
	end
	return CFrame.Angles(math.rad(angles[1]), math.rad(angles[2]), math.rad(angles[3]))
end

-- 자세를 바꾸기 전 값 (처음 볼 때 붙여 두고 다시 씀: 이미 자세를 바꾼 뒤에 다시 읽어도 처음 값)
local function restOf(item: Instance, current: CFrame): CFrame
	local saved = item:GetAttribute(REST)
	if typeof(saved) == "CFrame" then
		return saved
	end
	item:SetAttribute(REST, current)
	return current
end

local function collectJoints(r: Rider)
	for _, item in ipairs(r.model:GetDescendants()) do
		if item:IsA("Motor6D") then
			local name = R6_NAMES[item.Name] or item.Name
			local angles = r.pose.joints[name]
			if angles or SWAY[name] then
				table.insert(r.joints, { motor = item, rest = restOf(item, item.C0), turn = turnOf(angles), name = name })
			end
		end
	end
end

-- 봇: 몸통 기준 자리를 기억해 두고, 팔·다리·머리를 붙은 끝을 축으로 돌림
local function collectBotParts(r: Rider)
	local inverse = r.from:Inverse()
	for _, part in ipairs(r.model:GetChildren()) do
		if part:IsA("BasePart") then
			local rest = restOf(part, inverse * part.CFrame)
			local name = BOT_JOINTS[part.Name]
			local pivot = CFrame.identity
			if name then
				local half = part.Size.Y / 2
				pivot = CFrame.new((rest * CFrame.new(0, if part.Name == "Head" then -half else half, 0)).Position)
			end
			table.insert(r.parts, {
				part = part,
				rest = rest,
				pivot = pivot,
				rel = pivot:Inverse() * rest,
				turn = if name then turnOf(r.pose.joints[name]) else CFrame.identity,
				name = name or "",
			})
		end
	end
end

-- 살짝 흔들기 (손 흔들기 자세는 그 팔을 크게)
local function swayTurn(r: Rider, name: string, t: number): CFrame
	if r.pose.wave == name then
		return CFrame.Angles(0, 0, math.rad(WAVE_DEGREES) * math.sin(t * WAVE_SPEED + r.swayPhase))
	end
	local degrees = SWAY[name]
	if not degrees then
		return CFrame.identity
	end
	local offset = if string.sub(name, 1, 4) == "Left" then 0 else math.pi * 0.6
	return CFrame.Angles(math.rad(degrees) * math.sin(t * SWAY_SPEED + r.swayPhase + offset), 0, 0)
end

local function setJoint(j: Joint, extra: CFrame?)
	local turn = if extra then j.turn * extra else j.turn
	j.motor.C0 = CFrame.new(j.rest.Position) * turn * j.rest.Rotation
end

-- ------------------------------------------------------------ 매 프레임: 길 따라 옮기기
local function place(r: Rider, t: number, eye: Vector3?)
	local body = bodyCFrame(r, t)
	local sway = eye ~= nil and (body.Position - eye).Magnitude < D.SwayRange
	if r.bot then
		for _, p in ipairs(r.parts) do
			local turn = if sway and p.name ~= "" then p.turn * swayTurn(r, p.name, t) else p.turn
			p.part.CFrame = body * p.pivot * turn * p.rel
		end
		return
	end
	-- 서버가 아직 고정하지 않았으면(늦게 받음) 옮기지 않음 (내 캐릭터는 내가 움직이면 서버로 퍼지므로)
	if not r.root.Anchored then
		return
	end
	r.root.CFrame = body
	if not r.posed or sway or r.swaying then
		for _, j in ipairs(r.joints) do
			setJoint(j, if sway then swayTurn(r, j.name, t) else nil)
		end
		r.posed = true
		r.swaying = sway
	end
end

-- ------------------------------------------------------------ 떠가는 사람 찾기·되돌리기
local function addRider(model: Model, bot: boolean)
	local root = model:FindFirstChild(if bot then "Torso" else "HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return
	end
	local from = model:GetAttribute("DriftFrom")
	local order = model:GetAttribute("DriftOrder")
	local r: Rider = {
		model = model,
		root = root,
		bot = bot,
		order = if typeof(order) == "number" then order else 1,
		from = if typeof(from) == "CFrame" then from else root.CFrame,
		dir = Vector3.xAxis,
		burst = 0,
		float = 0,
		bobHeight = 0,
		bobSpeed = 0,
		bobPhase = 0,
		axis = Vector3.xAxis,
		spinBurst = 0,
		spinSlow = 0,
		tilt = 0,
		rockAngle = 0,
		rockSpeed = 0,
		rockPhase = 0,
		tumble = 0,
		swayPhase = 0,
		poseIndex = 1,
		pose = POSES[1],
		joints = {},
		parts = {},
		posed = false,
		swaying = false,
		seen = os.clock(),
	}
	plan(r)
	if bot then
		collectBotParts(r)
	else
		collectJoints(r)
	end
	riders[model] = r
end

local function restoreRider(r: Rider)
	for _, j in ipairs(r.joints) do
		if j.motor.Parent then
			j.motor.C0 = j.rest
		end
	end
	if r.bot then
		for _, p in ipairs(r.parts) do
			if p.part.Parent then
				p.part.CFrame = r.from * p.rest
			end
		end
	elseif r.root.Parent and r.root.Anchored then
		r.root.CFrame = r.from -- 서버가 고정해 둔 자리
	end
end

local function drifting(model: Instance, want: number): boolean
	local at = model:GetAttribute("DriftAt")
	return typeof(at) == "number" and math.abs(at - want) < 0.05
end

local function scan()
	local want = driftAt()
	local seen: { [Model]: boolean } = {}
	for _, other in ipairs(Players:GetPlayers()) do
		local character = other.Character
		if character and character:IsDescendantOf(Workspace) and drifting(character, want) then
			seen[character] = true
			if not riders[character] then
				addRider(character, false)
			end
		end
	end
	local rofly = Workspace:FindFirstChild("Rofly")
	local rocket = rofly and rofly:FindFirstChild("Rocket")
	local bots = rocket and rocket:FindFirstChild("Bots")
	if bots then
		for _, model in ipairs(bots:GetChildren()) do
			if model:IsA("Model") and drifting(model, want) then
				seen[model] = true
				if not riders[model] then
					addRider(model, true)
				end
			end
		end
	end
	for model, r in pairs(riders) do
		if not seen[model] then
			if model.Parent then
				restoreRider(r)
			end
			riders[model] = nil
		end
	end
end

local function finish()
	for _, r in pairs(riders) do
		restoreRider(r)
	end
	table.clear(riders)
	activeFor = 0
	cameraSide = nil
end

-- ------------------------------------------------------------ 카메라 방향
-- 점 p 와 선분 a-b 사이 거리
local function segmentDistance(p: Vector3, a: Vector3, b: Vector3): number
	local ab = b - a
	local length2 = ab:Dot(ab)
	local u = if length2 > 0 then math.clamp((p - a):Dot(ab) / length2, 0, 1) else 0
	return (a + ab * u - p).Magnitude
end

-- 카메라를 둘 방향: 내가 떠가는 바깥쪽(뒤로 퍼져 나가는 사람들이 보이게)에서 좌우 후보 가운데, 앞으로 몇 초 동안 다른 사람이
-- 시선을 가장 덜 가리는 쪽 (길을 미리 계산할 수 있으므로). 판마다 한 번 고르고 그대로 둠
local function chooseSide(me: Rider, t: number): Vector3
	local here = track(me, t + 2)
	local flat = Vector3.new(here.X, 0, here.Z)
	if flat.Magnitude < 1 then
		flat = Vector3.new(me.dir.X, 0, me.dir.Z)
	end
	local out = if flat.Magnitude > 0.01 then flat.Unit else Vector3.xAxis
	local elevation = math.rad(D.CameraElevation)
	local distance = math.max(D.CameraDistance, D.PanelDistance) -- 정산 판이 뜨면 조금 물러나므로 먼 쪽으로 봄
	local best, bestScore = out, -math.huge
	for _, degrees in ipairs(CAMERA_SIDES) do
		local side = CFrame.Angles(0, math.rad(degrees), 0):VectorToWorldSpace(out)
		local offset = side * (distance * math.cos(elevation)) + Vector3.new(0, distance * math.sin(elevation), 0)
		local stop = offset.Unit * CAMERA_CLEAR
		local score = math.huge
		for _, ahead in ipairs(CAMERA_AHEAD) do
			local target = track(me, t + ahead)
			for _, other in pairs(riders) do
				if other ~= me then
					score = math.min(score, segmentDistance(track(other, t + ahead), target + offset, target + stop))
				end
			end
		end
		if score > bestScore + 0.5 then
			best, bestScore = side, score
		end
	end
	return best
end

-- ------------------------------------------------------------ 밖에서 쓰는 것
-- 내 캐릭터가 떠가는 중이면: 지금 몸통 자리(출렁임 뺀 길), 터진 뒤 흐른 초, 처음 본 os.clock(), 카메라를 둘 방향. 아니면 nil
function Drift.mine(): Mine?
	if activeFor == 0 then
		return nil
	end
	local character = player.Character
	local r = if character then riders[character] else nil
	if not r then
		return nil
	end
	local t = State.now() - driftAt()
	if t < 0 then
		return nil
	end
	if cameraSide == nil then
		cameraSide = chooseSide(r, t)
	end
	return { position = track(r, t), since = t, seen = r.seen, side = cameraSide :: Vector3 }
end

-- 지금 떠가는 사람·봇 수 (검사·디버그용)
function Drift.count(): number
	local n = 0
	for _ in pairs(riders) do
		n += 1
	end
	return n
end

function Drift.init() end

function Drift.update(_dt: number)
	local caughtAt = State.caughtAt()
	local active = caughtAt > 0 and State.caught() and State.aboard()
	if not active then
		if activeFor ~= 0 then
			finish()
		end
		return
	end
	if activeFor ~= caughtAt then
		if activeFor ~= 0 then
			finish()
		end
		activeFor = caughtAt
		scanAt = 0
	end
	local clock = os.clock()
	if clock >= scanAt then
		scanAt = clock + RESCAN
		scan()
	end
	local t = State.now() - driftAt()
	if t < 0 then
		return -- 터지기 전: 선실 안 그대로
	end
	local camera = Workspace.CurrentCamera
	local eye = if camera then camera.CFrame.Position else nil
	for _, r in pairs(riders) do
		place(r, t, eye)
	end
end

-- 검사용
Drift._internal = {
	poses = POSES,
	-- 떠가는 사람마다 이번 판의 길과 자세 (화면마다 따로 계산한 값)
	snapshot = function(): { any }
		local out = {}
		for model, r in pairs(riders) do
			table.insert(out, {
				model = model,
				bot = r.bot,
				order = r.order,
				pose = r.poseIndex,
				poseName = r.pose.name,
				dir = r.dir,
				burst = r.burst,
				float = r.float,
				axis = r.axis,
				spinBurst = r.spinBurst,
				spinSlow = r.spinSlow,
				tilt = r.tilt,
				tumble = r.tumble,
				bobHeight = r.bobHeight,
				bobPhase = r.bobPhase,
				from = r.from,
				joints = #r.joints,
				parts = #r.parts,
			})
		end
		return out
	end,
	-- 그 사람(모델)의 터진 뒤 t 초 몸통 자리 (출렁임 포함)
	body = function(model: Model, t: number): CFrame?
		local r = riders[model]
		return if r then bodyCFrame(r, t) else nil
	end,
	cameraSide = function(): Vector3?
		return cameraSide
	end,
}

return Drift
