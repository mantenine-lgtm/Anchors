-- 피버 기운 (Nick 12-09 "내 부품이 부스트인 경우 내 캐릭터도 콰콰콰 하는 아우라"): 장착한 부품이 피버(부품 부스트) 중인 승무원
-- (사람·봇)의 몸 둘레에서 금빛 기운이 불꽃처럼 위로 솟구칩니다. 다른 사람 화면에도 보입니다 (영웅심리).
--  · 피버 부품이 많을수록 기운이 크고 거셈: 모습은 Config.FeverAura.Levels[피버 부품 수 1~6]
--    (불꽃 수·크기·솟구치는 빠르기, 2개부터 위로 쏘는 기운 줄기)
--  · 피버에 들어가거나 피버 부품이 늘어나는 순간(미션 판정) 몸에서 기운이 사방으로 확 터짐 (Burst)
--  · 몸·머리 뒤 희귀도 후광을 가리지 않게 기운은 몸 뒤로 밀어 그림 (ZOffset 음수): 앞에서도 뒤에서도 몸 둘레 테두리로만 보임
-- 피버 여부는 서버가 RoundState.Grid/<종류>의 F<좌석> 속성으로 알려 줌 (shared/Fever.luau, 서버 Round 의 rollFever).
-- 좌석 → 몸: 사람은 속성 Seat(승무원 번호)인 플레이어의 캐릭터, 봇은 Rofly/Rocket/Bots 의 인형 (State.memberPart 와 같은 길).
-- 폰 사양 (프로젝트 규칙): 각자 화면에서만 만듦. 카메라에서 Range 스터드 안의 가까운 MaxAuras 명까지만(내 기운은 늘 먼저),
-- 한 명에 투명한 자리 파트 1개 + 파티클 3개(터짐은 평소 0개), 빛(PointLight)·그림자 없음. 비행 중에만 (엔딩·정산엔 꺼짐).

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
	offset: number, -- 자리 파트 가운데 = 뿌리 파트 자리 + (0, offset, 0)
	scale: number,
	level: number,
}

type Candidate = { seat: number, model: Instance, root: BasePart, count: number, distance: number, rise: boolean }

local stateFolder: Instance = ReplicatedStorage:WaitForChild(Net.StateName)
local container: Folder? = nil
local auras: { [Instance]: Aura } = {} -- 몸(사람 캐릭터·봇 인형) -> 기운
local known: { [number]: number } = {} -- 좌석 -> 지난번에 본 피버 부품 수 (늘어나는 순간 터짐). 훑을 때마다 새로 만듦
local untilScan = 0

local function rgb(c: { number }): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end

local function seq(points: { { number } }): NumberSequence
	local keys = {}
	for _, p in ipairs(points) do
		table.insert(keys, NumberSequenceKeypoint.new(p[1], p[2]))
	end
	return NumberSequence.new(keys)
end

local function colors(): ColorSequence
	local c = A.Colors
	return ColorSequence.new({
		ColorSequenceKeypoint.new(0, rgb(c[1])),
		ColorSequenceKeypoint.new(0.35, rgb(c[2])),
		ColorSequenceKeypoint.new(1, rgb(c[3])),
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
	e.Color = colors()
	e.LightEmission = 1
	e.LightInfluence = 0
	e.Brightness = A.Brightness
	e.Shape = Enum.ParticleEmitterShape.Box
	e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	e.EmissionDirection = Enum.NormalId.Top
	e.Rate = 0
	e.Parent = parent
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
	-- 자리 파트 = 발밑부터 몸 높이 × Fill 까지의 상자 (불꽃이 생기는 곳. 위로 솟아 머리 위까지 감)
	local fill = height * A.Fill
	local part = Instance.new("Part")
	part.Name = "Aura" .. tostring(seat)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = Vector3.new(A.Width * scale, fill, A.Depth * scale)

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
	streak.Size = seq({ { 0, A.StreakSize * scale }, { 1, A.StreakSize * 0.4 * scale } })
	streak.Squash = seq({ { 0, A.StreakSquash }, { 1, A.StreakSquash } })
	streak.Speed = NumberRange.new(A.StreakSpeed[1] * scale, A.StreakSpeed[2] * scale)
	streak.SpreadAngle = Vector2.new(6, 6)
	streak.Enabled = false

	-- 터짐: 피버에 들어가거나 늘어나는 순간 몸 둘레에서 바깥으로 확 퍼지며 솟는 큰 불꽃 (평소 0개, Emit 으로만)
	local burst = emitter(part, "AuraBurst", A.FlameTexture)
	burst.Shape = Enum.ParticleEmitterShape.Cylinder
	burst.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	burst.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
	burst.Orientation = Enum.ParticleOrientation.FacingCameraWorldUp
	burst.ZOffset = zOffset * 0.5
	burst.Lifetime = NumberRange.new(A.BurstLife[1], A.BurstLife[2])
	burst.Speed = NumberRange.new(A.BurstSpeed[1] * scale, A.BurstSpeed[2] * scale)
	burst.Drag = 5
	burst.Acceleration = Vector3.new(0, A.FlameRise * scale, 0)
	burst.Size = seq({ { 0, A.BurstSize * 0.6 * scale }, { 0.3, A.BurstSize * scale }, { 1, 0 } })
	burst.Transparency = seq({ { 0, 0.15 }, { 0.5, 0.45 }, { 1, 1 } })
	burst.Squash = seq({ { 0, 0 }, { 1, A.FlameSquash } })
	burst.Rotation = NumberRange.new(-20, 20)

	part.Parent = box
	return {
		seat = seat,
		model = model,
		root = root,
		part = part,
		flame = flame,
		streak = streak,
		burst = burst,
		offset = bottom + fill / 2,
		scale = scale,
		level = 0,
	}
end

-- 피버 부품 수에 맞춰 모습을 바꿈 (바뀔 때만 일함. 이미 나온 불꽃은 그대로, 새로 나오는 것부터)
local function setLevel(aura: Aura, count: number)
	local level = math.clamp(count, 1, #A.Levels)
	if aura.level == level then
		return
	end
	aura.level = level
	local l = A.Levels[level]
	local s = aura.scale
	local flame = aura.flame
	flame.Rate = l.Flame
	flame.Size = seq({ { 0, l.Size * 0.55 * s }, { 0.3, l.Size * s }, { 1, l.Size * 0.3 * s } })
	flame.Speed = NumberRange.new(A.FlameSpeed[1] * l.Lift * s, A.FlameSpeed[2] * l.Lift * s)
	flame.Acceleration = Vector3.new(0, A.FlameRise * l.Lift * s, 0)
	aura.streak.Rate = l.Streak
	aura.streak.Enabled = l.Streak > 0
end

-- 기운이 확 터짐 (피버에 들어가거나 피버 부품이 늘어난 순간)
local function burstNow(aura: Aura)
	local l = A.Levels[aura.level] or A.Levels[1]
	aura.burst:Emit(l.Burst)
	if l.Streak > 0 then
		aura.streak:Emit(math.ceil(l.Burst / 2))
	end
end

-- 자리 파트를 몸에 맞춤 (몸이 보는 방향으로 돌리되 늘 똑바로 세움: 불꽃은 늘 위로)
local function follow(aura: Aura)
	local cf = aura.root.CFrame
	local position = cf.Position + Vector3.new(0, aura.offset, 0)
	local look = cf.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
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
		setLevel(aura, c.count)
		follow(aura)
		if c.rise then
			burstNow(aura)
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
end

-- 지금 붙은 기운 (검사·디버그용): 좌석 -> 피버 부품 수에 맞춘 단계
function FeverAura.levels(): { [number]: number }
	local out: { [number]: number } = {}
	for _, aura in pairs(auras) do
		out[aura.seat] = aura.level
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
