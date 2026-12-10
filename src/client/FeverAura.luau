-- 피버 기운 (Nick 12-09 "내 부품이 부스트인 경우 내 캐릭터도 콰콰콰 하는 아우라"): 장착한 부품이 피버(부품 부스트) 중인 승무원
-- (사람·봇)의 몸 둘레에서 금빛 기운이 불꽃처럼 위로 솟구칩니다. 다른 사람 화면에도 보입니다 (영웅심리).
--  · 피버 부품이 많을수록 기운이 크고 거셈: 모습은 Config.FeverAura.Levels[피버 부품 수 1~6]
--    (불꽃 수·크기·솟구치는 빠르기, 2개부터 위로 쏘는 기운 줄기)
--  · 피버에 들어가거나 피버 부품이 늘어나는 순간(미션 판정) 몸에서 기운이 사방으로 확 터짐 (Burst)
--  · 콤보 (Nick 12-09 "금빛 기운 고정하지 말고 연속 콤보마다 아우라가 점점 더 크고 화려하게"): 팀 콤보(RoundState.Combo, 미션 판의
--    '콤보 xN')가 오를 때마다 기운이 한 단계씩 커지고 화려해짐 (Config.FeverAura.Combo[콤보 + 1]: 크기·밝기·뜨거운 색,
--    x2 부터 바깥 빛무리, x3 부터 튀는 반짝이, x4 부터 맥박처럼 퍼지는 빛 고리). 팀이 미션에 성공해 콤보가 이어질 때마다
--    (x5 에서 멈춘 뒤에도) 그 단계만큼 확 터지고, 콤보가 끊기면(0) 기본 모습으로 돌아감.
--    콤보가 한 단계 오른 판정에는 화면마다 한 번 기운이 커지는 소리 (Config.FeverAura.UpSound, 기운이 하나라도 보일 때만)
--  · 몸·머리 뒤 희귀도 후광을 가리지 않게 기운은 몸 뒤로 밀어 그림 (ZOffset 음수): 앞에서도 뒤에서도 몸 둘레 테두리로만 보임
-- 피버 여부는 서버가 RoundState.Grid/<종류>의 F<좌석> 속성으로 알려 줌 (shared/Fever.luau, 서버 Round 의 rollFever).
-- 좌석 → 몸: 사람은 속성 Seat(승무원 번호)인 플레이어의 캐릭터, 봇은 Rofly/Rocket/Bots 의 인형 (State.memberPart 와 같은 길).
-- 폰 사양 (프로젝트 규칙): 각자 화면에서만 만듦. 카메라에서 Range 스터드 안의 가까운 MaxAuras 명까지만(내 기운은 늘 먼저),
-- 한 명에 투명한 자리 파트 1개 + 파티클 6개(터짐·고리는 평소 0개, 빛무리·반짝이는 높은 콤보에서만), 빛(PointLight)·그림자 없음.
-- 비행 중에만 (엔딩·정산엔 꺼짐).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Fever = require(Shared:WaitForChild("Fever"))
local Net = require(Shared:WaitForChild("Net"))

local State = require(script.Parent:WaitForChild("State"))

local FeverAura = {}

local A = Config.FeverAura
local FOLDER = "RoflyFeverAura"
local BASE_HEIGHT = 5.2 -- 기준 몸 높이(스터드, 발밑~머리 꼭대기). 몸이 크거나 작으면 기운도 그 비율로

type Aura = {
	seat: number,
	model: Instance,
	root: BasePart,
	part: Part,
	flame: ParticleEmitter,
	streak: ParticleEmitter,
	burst: ParticleEmitter,
	outer: ParticleEmitter,
	spark: ParticleEmitter,
	pulse: ParticleEmitter,
	bottom: number, -- 뿌리 파트 가운데에서 발밑까지 (음수)
	fill: number, -- 자리 상자 높이 (몸 높이 × Fill)
	offset: number, -- 자리 파트 가운데 = 뿌리 파트 자리 + (0, offset, 0)
	scale: number,
	level: number, -- 피버 부품 수 단계 (Levels 번호)
	tier: number, -- 콤보 단계 (Combo 번호 = 콤보 + 1)
	pulseIn: number, -- 다음 빛 고리까지 남은 시간(초)
}

type Candidate = { seat: number, model: Instance, root: BasePart, count: number, distance: number, rise: boolean }

local stateFolder: Instance = ReplicatedStorage:WaitForChild(Net.StateName)
local container: Folder? = nil
local auras: { [Instance]: Aura } = {} -- 몸(사람 캐릭터·봇 인형) -> 기운
local known: { [number]: number } = {} -- 좌석 -> 지난번에 본 피버 부품 수 (늘어나는 순간 터짐). 훑을 때마다 새로 만듦
local lastMission: number? = nil -- 지난번에 본 미션 판정 번호 (RoundState.MissionCount). 바뀌면 그 판정의 콤보를 봄
local lastCombo = 0 -- 지난 판정의 팀 콤보 (판정 번호가 바뀔 때만 적음: 콤보가 판정 번호보다 먼저 와도 오른 것을 놓치지 않게)
local untilScan = 0

local function seq(points: { { number } }): NumberSequence
	local keys = {}
	for _, p in ipairs(points) do
		table.insert(keys, NumberSequenceKeypoint.new(p[1], p[2]))
	end
	return NumberSequence.new(keys)
end

local function mix(a: { number }, b: { number }, t: number): Color3
	return Color3.fromRGB(a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t)
end

-- 기운 색: 가운데 흰 금빛 → 금색 → 끝 진한 금빛. hot(0~1)만큼 HotColors 쪽으로 (콤보가 높을수록 하얗게 뜨겁고 끝이 진함)
local function colors(hot: number): ColorSequence
	local c, h = A.Colors, A.HotColors
	return ColorSequence.new({
		ColorSequenceKeypoint.new(0, mix(c[1], h[1], hot)),
		ColorSequenceKeypoint.new(0.35, mix(c[2], h[2], hot)),
		ColorSequenceKeypoint.new(1, mix(c[3], h[3], hot)),
	})
end

-- 피버 기운을 그리는 동안인지: 비행 중(잡히기 전)이고 로켓이 터지지 않음
local function active(): boolean
	return State.flying() and not State.wrecked
end

-- ------------------------------------------------------------ 좌석 → 몸
local function botsFolder(): Instance?
	local rofly = Workspace:FindFirstChild("Rofly")
	local rocket = rofly and rofly:FindFirstChild("Rocket")
	return rocket and rocket:FindFirstChild("Bots")
end

-- 이번 판 승무원의 몸 (좌석 -> 사람 캐릭터 또는 봇 인형)
local function crewBodies(): { [number]: Instance }
	local out: { [number]: Instance } = {}
	for _, other in ipairs(Players:GetPlayers()) do
		local seat = other:GetAttribute("Seat")
		local character = other.Character
		if other:GetAttribute("Role") == "Crew" and type(seat) == "number" and seat > 0
			and character ~= nil and character:IsDescendantOf(Workspace) then
			out[seat] = character
		end
	end
	local bots = botsFolder()
	if bots then
		for _, bot in ipairs(bots:GetChildren()) do
			local seat = bot:GetAttribute("Seat")
			if type(seat) == "number" and seat > 0 and out[seat] == nil then
				out[seat] = bot
			end
		end
	end
	return out
end

-- 몸의 뿌리 파트: 사람은 HumanoidRootPart, 봇은 몸통(PrimaryPart)
local function rootOf(model: Instance): BasePart?
	local root = model:FindFirstChild("HumanoidRootPart")
	if root == nil and model:IsA("Model") then
		root = model.PrimaryPart
	end
	if root == nil then
		root = model:FindFirstChild("Torso")
	end
	if root ~= nil and root:IsA("BasePart") then
		return root
	end
	return nil
end

-- 뿌리 파트 가운데에서 발밑(아래, 음수)·머리 꼭대기(위)까지의 높이
local function measure(model: Instance, root: BasePart): (number, number)
	local legs = 2 -- R6 캐릭터·봇 인형: 다리 2 스터드
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.RigType == Enum.HumanoidRigType.R15 then
		legs = humanoid.HipHeight -- R15: 뿌리 파트 아래 끝에서 땅까지
	end
	local bottom = -(root.Size.Y / 2 + legs)
	local top = root.Size.Y / 2 + 1.5
	local head = model:FindFirstChild("Head")
	if head and head:IsA("BasePart") then
		top = head.Position.Y + head.Size.Y / 2 - root.Position.Y
	end
	return bottom, math.max(top, bottom + 2)
end

-- 그 좌석 승무원의 부품 중 지금 피버인 수 (0~6)
local function feverCount(grid: Instance?, seat: number): number
	if grid == nil then
		return 0
	end
	local name = Fever.attribute(seat)
	local count = 0
	for _, info in ipairs(Config.Parts.Types) do
		local folder = grid:FindFirstChild(info.Id)
		if folder and folder:GetAttribute(name) == true then
			count += 1
		end
	end
	return count
end

-- ------------------------------------------------------------ 기운 만들기
local function emitter(parent: Instance, name: string, texture: string): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Name = name
	e.Texture = texture
	e.LightEmission = 1
	e.LightInfluence = 0
	e.Shape = Enum.ParticleEmitterShape.Box
	e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	e.EmissionDirection = Enum.NormalId.Top
	e.Rate = 0
	e.Parent = parent
	return e
end

-- 몸 둘레 원기둥 겉면에서 바깥으로 퍼지는 불꽃 (터짐·빛 고리. 평소 0개, Emit 으로만)
local function ring(parent: Instance, name: string, zOffset: number): ParticleEmitter
	local e = emitter(parent, name, A.FlameTexture)
	e.Shape = Enum.ParticleEmitterShape.Cylinder
	e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	e.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
	e.Orientation = Enum.ParticleOrientation.FacingCameraWorldUp
	e.ZOffset = zOffset * 0.5
	e.Rotation = NumberRange.new(-20, 20)
	return e
end

local function make(seat: number, model: Instance, root: BasePart): Aura
	local box = container
	if box == nil or box.Parent == nil then
		local created = Instance.new("Folder")
		created.Name = FOLDER
		created.Parent = Workspace
		container = created
		box = created
	end
	local bottom, top = measure(model, root)
	local height = math.clamp(top - bottom, 3, 9)
	local scale = math.clamp(height / BASE_HEIGHT, 0.7, 1.6)
	-- 자리 파트 = 발밑부터 몸 높이 × Fill 까지의 상자 (불꽃이 생기는 곳. 위로 솟아 머리 위까지 감). 너비는 콤보만큼 (style 에서)
	local part = Instance.new("Part")
	part.Name = "Aura" .. tostring(seat)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1

	local zOffset = A.ZOffset * scale
	-- 불꽃: 몸 안 곳곳에서 생겨 위로 솟구치며 길쭉해지다 사라짐 (세로는 늘 위로 선 채)
	local flame = emitter(part, "AuraFlame", A.FlameTexture)
	flame.Orientation = Enum.ParticleOrientation.FacingCameraWorldUp
	flame.ZOffset = zOffset
	flame.Lifetime = NumberRange.new(A.FlameLife[1], A.FlameLife[2])
	flame.Transparency = seq({ { 0, 1 }, { 0.15, A.FlameAlpha }, { 0.6, A.FlameAlpha + 0.15 }, { 1, 1 } })
	flame.Squash = seq({ { 0, 0 }, { 0.5, A.FlameSquash }, { 1, A.FlameSquash * 1.5 } })
	flame.Rotation = NumberRange.new(-12, 12)
	flame.RotSpeed = NumberRange.new(-40, 40)
	flame.SpreadAngle = Vector2.new(10, 10)

	-- 기운 줄기: 몸에서 위로 빠르게 쏘는 가는 빛줄기 (세로로 선 채 가늘고 길게. VelocityParallel 은 Studio 에서 가로 줄로 보였음)
	local streak = emitter(part, "AuraStreak", A.StreakTexture)
	streak.Orientation = Enum.ParticleOrientation.FacingCameraWorldUp
	streak.ZOffset = zOffset
	streak.Lifetime = NumberRange.new(A.StreakLife[1], A.StreakLife[2])
	streak.Transparency = seq({ { 0, 0.2 }, { 0.7, 0.4 }, { 1, 1 } })
	streak.Squash = seq({ { 0, A.StreakSquash }, { 1, A.StreakSquash } })
	streak.SpreadAngle = Vector2.new(6, 6)
	streak.Enabled = false

	-- 터짐: 피버에 들어가거나 늘어나는 순간·콤보가 이어지는 순간 몸 둘레에서 바깥으로 확 퍼지며 솟는 큰 불꽃
	local burst = ring(part, "AuraBurst", zOffset)
	burst.Lifetime = NumberRange.new(A.BurstLife[1], A.BurstLife[2])
	burst.Drag = 5
	burst.Transparency = seq({ { 0, 0.15 }, { 0.5, 0.45 }, { 1, 1 } })
	burst.Squash = seq({ { 0, 0 }, { 1, A.FlameSquash } })

	-- 바깥 빛무리 (콤보 x2 부터): 불꽃 바깥을 크게 감싸며 천천히 솟는 옅은 빛 덩이. 불꽃보다 더 뒤에 그림
	local outer = emitter(part, "AuraOuter", A.FlameTexture)
	outer.Orientation = Enum.ParticleOrientation.FacingCamera
	outer.ZOffset = zOffset * 1.3
	outer.Lifetime = NumberRange.new(A.OuterLife[1], A.OuterLife[2])
	outer.Transparency = seq({ { 0, 1 }, { 0.3, A.OuterAlpha }, { 0.7, A.OuterAlpha + 0.1 }, { 1, 1 } })
	outer.Rotation = NumberRange.new(0, 360)
	outer.RotSpeed = NumberRange.new(-25, 25)
	outer.SpreadAngle = Vector2.new(15, 15)
	outer.Enabled = false

	-- 튀는 반짝이 (콤보 x3 부터): 몸에서 사방으로 튀었다 금방 꺼지는 작은 별빛 (콰콰콰)
	local spark = emitter(part, "AuraSpark", A.StreakTexture)
	spark.Orientation = Enum.ParticleOrientation.FacingCamera
	spark.ZOffset = zOffset * 0.5
	spark.Lifetime = NumberRange.new(A.SparkLife[1], A.SparkLife[2])
	spark.Transparency = seq({ { 0, 0 }, { 0.6, 0.2 }, { 1, 1 } })
	spark.Rotation = NumberRange.new(0, 360)
	spark.RotSpeed = NumberRange.new(-300, 300)
	spark.SpreadAngle = Vector2.new(180, 180)
	spark.Drag = 3
	spark.Enabled = false

	-- 빛 고리 (콤보 x4 부터): Pulse 초마다 몸 둘레에서 바깥으로 맥박처럼 퍼졌다 멈추는 빛 (평소 0개, Emit 으로만)
	local pulse = ring(part, "AuraPulse", zOffset)
	pulse.Lifetime = NumberRange.new(A.PulseLife[1], A.PulseLife[2])
	pulse.Drag = 7
	pulse.Transparency = seq({ { 0, 0.25 }, { 0.6, 0.55 }, { 1, 1 } })

	part.Parent = box
	return {
		seat = seat,
		model = model,
		root = root,
		part = part,
		flame = flame,
		streak = streak,
		burst = burst,
		outer = outer,
		spark = spark,
		pulse = pulse,
		bottom = bottom,
		fill = height * A.Fill,
		offset = 0,
		scale = scale,
		level = 0,
		tier = 0,
		pulseIn = 0,
	}
end

-- 피버 부품 수와 팀 콤보에 맞춰 모습을 바꿈 (바뀔 때만 일함. 이미 나온 불꽃은 그대로, 새로 나오는 것부터)
local function style(aura: Aura, count: number, combo: number)
	local level = math.clamp(count, 1, #A.Levels)
	local tier = math.clamp(combo, 0, #A.Combo - 1) + 1
	if aura.level == level and aura.tier == tier then
		return
	end
	local tierBefore = aura.tier
	aura.level = level
	aura.tier = tier
	local l = A.Levels[level]
	local t = A.Combo[tier]
	local s = aura.scale * t.Scale
	-- 자리 상자: 콤보만큼 넓게 (높이는 몸 높이 × Fill 그대로, 아래 끝은 늘 발밑. 불꽃이 크고 빨라져서 더 높이 솟음)
	local fill = aura.fill
	aura.part.Size = Vector3.new(A.Width * s, fill, A.Depth * s)
	aura.offset = aura.bottom + fill / 2
	local color = colors(t.Hot)
	local bright = A.Brightness * t.Glow
	local flame, streak, burst = aura.flame, aura.streak, aura.burst
	local outer, spark, pulse = aura.outer, aura.spark, aura.pulse
	for _, e in ipairs({ flame, streak, burst, outer, spark, pulse }) do
		e.Color = color
		e.Brightness = bright
	end
	flame.Rate = l.Flame * t.Rate
	flame.Size = seq({ { 0, l.Size * 0.55 * s }, { 0.3, l.Size * s }, { 1, l.Size * 0.3 * s } })
	flame.Speed = NumberRange.new(A.FlameSpeed[1] * l.Lift * s, A.FlameSpeed[2] * l.Lift * s)
	flame.Acceleration = Vector3.new(0, A.FlameRise * l.Lift * s, 0)
	streak.Rate = l.Streak * t.Rate
	streak.Enabled = l.Streak > 0
	streak.Size = seq({ { 0, A.StreakSize * s }, { 1, A.StreakSize * 0.4 * s } })
	streak.Speed = NumberRange.new(A.StreakSpeed[1] * s, A.StreakSpeed[2] * s)
	burst.Speed = NumberRange.new(A.BurstSpeed[1] * s, A.BurstSpeed[2] * s)
	burst.Acceleration = Vector3.new(0, A.FlameRise * s, 0)
	burst.Size = seq({ { 0, A.BurstSize * 0.6 * s }, { 0.3, A.BurstSize * s }, { 1, 0 } })
	outer.Rate = t.Outer
	outer.Enabled = t.Outer > 0
	outer.Size = seq({ { 0, A.OuterSize * 0.6 * s }, { 0.4, A.OuterSize * s }, { 1, A.OuterSize * 0.7 * s } })
	outer.Speed = NumberRange.new(A.FlameSpeed[1] * 0.5 * s, A.FlameSpeed[2] * 0.5 * s)
	outer.Acceleration = Vector3.new(0, A.FlameRise * 0.4 * s, 0)
	spark.Rate = t.Spark
	spark.Enabled = t.Spark > 0
	spark.Size = seq({ { 0, A.SparkSize * s }, { 1, A.SparkSize * 0.3 * s } })
	spark.Speed = NumberRange.new(A.SparkSpeed[1] * s, A.SparkSpeed[2] * s)
	pulse.Speed = NumberRange.new(A.PulseSpeed[1] * s, A.PulseSpeed[2] * s)
	pulse.Acceleration = Vector3.new(0, A.FlameRise * 0.3 * s, 0)
	pulse.Size = seq({ { 0, A.PulseSize * 0.5 * s }, { 0.4, A.PulseSize * s }, { 1, 0 } })
	if tier ~= tierBefore and t.Pulse > 0 then
		-- 빛 고리는 사람마다 박자를 어긋나게 (한꺼번에 깜박이지 않게)
		aura.pulseIn = t.Pulse * ((aura.seat * 0.37) % 1)
	end
end

-- 기운이 확 터짐 (피버에 들어가거나 피버 부품이 늘어난 순간)
local function burstNow(aura: Aura)
	local l = A.Levels[aura.level] or A.Levels[1]
	aura.burst:Emit(l.Burst)
	if l.Streak > 0 then
		aura.streak:Emit(math.ceil(l.Burst / 2))
	end
end

-- 콤보가 이어지는 순간 (팀이 미션에 성공) 그 콤보 단계만큼 확 터짐 + 반짝이
local function comboBurst(aura: Aura)
	local t = A.Combo[aura.tier] or A.Combo[1]
	if t.Burst > 0 then
		aura.burst:Emit(t.Burst)
		aura.spark:Emit(math.ceil(t.Burst / 2))
	end
end

-- 자리 파트를 몸에 맞춤 (몸이 보는 방향으로 돌리되 늘 똑바로 세움: 불꽃은 늘 위로)
local function follow(aura: Aura)
	local cf = aura.root.CFrame
	local position = cf.Position + Vector3.new(0, aura.offset, 0)
	local facing = cf.LookVector
	local flat = Vector3.new(facing.X, 0, facing.Z)
	if flat.Magnitude > 1e-3 then
		aura.part.CFrame = CFrame.lookAt(position, position + flat)
	else
		aura.part.CFrame = CFrame.new(position)
	end
end

-- 기운을 끔: 새 불꽃은 멈추고, 이미 나온 것은 사라질 때까지 둔 뒤 파트를 치움
local function drop(aura: Aura)
	aura.flame.Enabled = false
	aura.streak.Enabled = false
	aura.outer.Enabled = false
	aura.spark.Enabled = false
	aura.pulseIn = math.huge
	local part = aura.part
	task.delay(A.FadeSeconds, function()
		part:Destroy()
	end)
end

local function dropAll()
	for _, aura in pairs(auras) do
		drop(aura)
	end
	table.clear(auras)
	table.clear(known)
	lastMission = nil
	lastCombo = 0
end

local function byDistance(a: Candidate, b: Candidate): boolean
	if a.distance ~= b.distance then
		return a.distance < b.distance
	end
	return a.seat < b.seat
end

-- ------------------------------------------------------------ 훑기
-- 피버 부품이 있는 승무원을 카메라에서 가까운 순서로 한도까지 골라 기운을 붙이고, 나머지는 끔
function FeverAura.scan()
	if not active() then
		dropAll()
		return
	end
	local camera = Workspace.CurrentCamera
	local eye = if camera then camera.CFrame.Position else Vector3.zero
	local mySeat = if State.role() == "Crew" then State.myNumber("Seat") else 0
	local grid = stateFolder:FindFirstChild("Grid")
	-- 팀 콤보: 판정 번호가 바뀌었는데 콤보가 0 보다 크면 이번 판정에서 콤보가 이어진 것 (x5 에서 멈춘 뒤에도)
	local combo = State.number("Combo")
	local mission = State.number("MissionCount")
	local fresh = lastMission ~= nil and mission ~= lastMission
	local hit = fresh and combo > 0
	-- 콤보가 한 단계 오른 판정 (0→x1 … x4→x5). x5 에서 멈추거나 끊기면 아님
	local rose = fresh and combo > lastCombo
	if mission ~= lastMission then
		lastCombo = combo
	end
	lastMission = mission
	local want: { Candidate } = {}
	local now: { [number]: number } = {}
	for seat, model in pairs(crewBodies()) do
		local count = feverCount(grid, seat)
		local before = known[seat]
		now[seat] = count
		local root = rootOf(model)
		if count > 0 and root ~= nil then
			local distance = (root.Position - eye).Magnitude
			if distance <= A.Range then
				table.insert(want, {
					seat = seat,
					model = model,
					root = root,
					count = count,
					distance = if seat == mySeat then -1 else distance, -- 내 기운은 늘 먼저
					rise = before ~= nil and count > before,
				})
			end
		end
	end
	known = now
	table.sort(want, byDistance)

	local keep: { [Instance]: boolean } = {}
	for i = 1, math.min(#want, A.MaxAuras) do
		local c = want[i]
		keep[c.model] = true
		local aura = auras[c.model]
		if aura == nil or aura.seat ~= c.seat or aura.root ~= c.root or aura.part.Parent == nil then
			if aura ~= nil then
				drop(aura)
			end
			aura = make(c.seat, c.model, c.root)
			auras[c.model] = aura
		end
		style(aura, c.count, combo)
		follow(aura)
		if c.rise then
			burstNow(aura)
		end
		if hit then
			comboBurst(aura)
		end
	end
	-- 표를 도는 중에 지우지 않고 모아 두었다가 지움
	local off: { Instance } = {}
	for model in pairs(auras) do
		if not keep[model] then
			table.insert(off, model)
		end
	end
	for _, model in ipairs(off) do
		drop(auras[model])
		auras[model] = nil
	end
	-- 기운이 커지는 소리: 콤보가 오른 판정에 화면마다 한 번 (기운마다 부르면 겹침), 기운이 하나라도 보일 때만.
	-- 높을수록 높은 소리 (x1 = 원래 높이). Config.Sounds 에 그 이름이 없으면 Sfx 가 조용히 넘어감
	if rose and next(keep) ~= nil then
		State.emit("Sound", A.UpSound, { pitch = 1 + A.UpPitchStep * (combo - 1) })
	end
end

-- 지금 붙은 기운 (검사·디버그용): 좌석 -> 피버 부품 수에 맞춘 단계
function FeverAura.levels(): { [number]: number }
	local out: { [number]: number } = {}
	for _, aura in pairs(auras) do
		out[aura.seat] = aura.level
	end
	return out
end

-- 지금 붙은 기운의 콤보 단계 (검사·디버그용): 좌석 -> Combo 번호 (콤보 + 1)
function FeverAura.tiers(): { [number]: number }
	local out: { [number]: number } = {}
	for _, aura in pairs(auras) do
		out[aura.seat] = aura.tier
	end
	return out
end

function FeverAura.init()
	State.on("Phase", function()
		untilScan = 0 -- 페이즈가 바뀌면 다음 프레임에 바로 다시 봄 (비행이 끝나면 곧바로 꺼짐)
	end)
end

function FeverAura.update(dt: number)
	untilScan -= dt
	if untilScan <= 0 then
		untilScan = A.Scan
		FeverAura.scan()
	end
	local lost: { Instance }? = nil
	for model, aura in pairs(auras) do
		if aura.root.Parent == nil or aura.part.Parent == nil then
			lost = lost or {}
			table.insert(lost :: { Instance }, model)
		else
			follow(aura)
			-- 빛 고리: 콤보 단계의 Pulse 초마다 한 번
			local t = A.Combo[aura.tier]
			if t ~= nil and t.Pulse > 0 then
				aura.pulseIn -= dt
				if aura.pulseIn <= 0 then
					aura.pulseIn += t.Pulse
					if aura.pulseIn <= 0 then
						aura.pulseIn = t.Pulse
					end
					aura.pulse:Emit(A.PulseCount)
				end
			end
		end
	end
	if lost then
		for _, model in ipairs(lost) do
			drop(auras[model])
			auras[model] = nil
		end
	end
end

return FeverAura
