-- 캐릭터 발소리·점프·착지 (Nick 12-10 "기본 로블록스 사운드 쓰지말고 새롭게 구성").
-- Roblox 기본 캐릭터 소리 스크립트(PlayerScripts 의 RbxCharacterSounds: 걷기·점프·착지·낙하 바람 등)를 끄고,
-- 효과음 묶음(Config.SfxBank)의 Footstep·Jump·Land 로 냅니다. Sfx 가 켜고(init) 매 프레임 돌립니다(update).
-- 소리는 캐릭터마다 HumanoidRootPart 에 붙여 3D 로 들립니다: 가까운 사람 발소리만 들리고 멀수록 작아짐.
-- 걸음 간격은 걷는 빠르기에 맞추고, 걸음마다 높이를 조금씩 바꿔 같은 소리가 되풀이돼도 덜 기계적으로 들리게 합니다.
-- 사람이 많을 때 가볍게: 카메라에서 HearDistance 밖의 캐릭터는 셈하지 않음.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local CharacterSfx = {}

-- 기본 캐릭터 소리 스크립트가 HumanoidRootPart 에 만드는 소리 이름 (끈 뒤 남은 것을 지움)
local DEFAULT_NAMES = {
	Climbing = true, Died = true, FreeFalling = true, GettingUp = true, Jumping = true,
	Landing = true, Running = true, Splash = true, Swimming = true,
}
local STEP_GAP = 0.34 -- 기본 걷기 빠르기(16)일 때 걸음 사이(초). 빠르면 짧아짐
local WALK_SPEED = 16
local MIN_SPEED = 1.5 -- 이보다 느리면 걷는 소리 없음 (스터드/초)
local FIRST_STEP = 0.08 -- 서 있다가 걷기 시작하면 이만큼 뒤 첫 걸음
local LAND_MIN_FALL = 12 -- 이보다 느리게 떨어지면 착지 소리 없음 (계단·작은 턱)
local HEAR_DISTANCE = 60 -- 카메라에서 이보다 먼 캐릭터는 발소리를 셈하지 않음
local ROLL_MIN, ROLL_MAX = 8, 55 -- 3D 소리가 줄어들기 시작하는 거리, 안 들리는 거리

type Rig = {
	character: Model,
	humanoid: Humanoid,
	root: BasePart,
	step: Sound?,
	jump: Sound?,
	land: Sound?,
	nextStep: number,
	foot: number, -- 0 왼발, 1 오른발 (높이를 번갈아 조금 다르게)
	fall: number, -- 떨어지는 동안 가장 빠른 아래 속도
	conns: { RBXScriptConnection },
}

local rigs: { [Model]: Rig } = {}
local pending: { [Model]: boolean } = {} -- 몸(Humanoid·HumanoidRootPart)을 기다리는 캐릭터
local scanAt = 0
local SCAN_EVERY = 0.5 -- 놓친 캐릭터를 이만큼마다 다시 찾음
local Sfx: any = nil
local rng = Random.new()

local function voice(name: string, root: BasePart): Sound?
	local sound = Sfx.newSound(name, nil)
	if not sound then
		return nil
	end
	sound.Name = "Rofly" .. name
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = ROLL_MIN
	sound.RollOffMaxDistance = ROLL_MAX
	sound.Parent = root
	return sound
end

-- name 소리를 Config 높이의 pitch 배, Config 크기의 volume 배로 구간 처음부터
local function play(sound: Sound?, name: string, pitch: number, volume: number)
	if not sound then
		return
	end
	local info = Config.Sounds[name]
	local baseVolume = if type(info) == "table" and type(info.Volume) == "number" then info.Volume else 0.4
	local baseSpeed = if type(info) == "table" and type(info.Speed) == "number" then info.Speed else 1
	sound.PlaybackSpeed = baseSpeed * pitch
	sound.Volume = baseVolume * volume
	if sound.PlaybackRegionsEnabled then
		sound.TimePosition = sound.PlaybackRegion.Min
	end
	sound:Play()
end

local function clearDefault(root: Instance)
	for _, child in ipairs(root:GetChildren()) do
		if child:IsA("Sound") and DEFAULT_NAMES[child.Name] then
			child:Destroy()
		end
	end
end

local function drop(character: Model)
	local rig = rigs[character]
	if not rig then
		return
	end
	rigs[character] = nil
	for _, conn in ipairs(rig.conns) do
		conn:Disconnect()
	end
	for _, sound in ipairs({ rig.step, rig.jump, rig.land } :: { any }) do
		if sound then
			sound:Destroy()
		end
	end
end

-- CharacterAdded 때 캐릭터는 아직 Workspace 밖일 수 있음 (Roblox 순서: CharacterAdded → 겉모습 → Workspace 에 넣음).
-- 그때 못 붙인 캐릭터와 이 모듈이 켜지기 전에 생긴 캐릭터는 update 가 SCAN_EVERY 마다 다시 찾아 붙임
local function attach(player: Player, character: Model)
	if rigs[character] or pending[character] then
		return
	end
	pending[character] = true
	local humanoid = character:WaitForChild("Humanoid", 10)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	pending[character] = nil
	if not humanoid or not root or not humanoid:IsA("Humanoid") or not root:IsA("BasePart") then
		return
	end
	if player.Character ~= character or not player.Parent or rigs[character] then
		return -- 기다리는 사이 다시 태어났거나 나갔거나, 이미 붙임
	end
	clearDefault(root)
	local rig: Rig = {
		character = character,
		humanoid = humanoid,
		root = root,
		step = voice("Footstep", root),
		jump = voice("Jump", root),
		land = voice("Land", root),
		nextStep = 0,
		foot = 0,
		fall = 0,
		conns = {},
	}
	rigs[character] = rig
	-- 기본 스크립트가 늦게 만든 소리도 지움 (끄기 전에 만들어진 것)
	table.insert(rig.conns, root.ChildAdded:Connect(function(child)
		if child:IsA("Sound") and DEFAULT_NAMES[child.Name] then
			task.defer(function()
				if child.Parent then
					child:Destroy()
				end
			end)
		end
	end))
	table.insert(rig.conns, humanoid.StateChanged:Connect(function(_old: Enum.HumanoidStateType, new: Enum.HumanoidStateType)
		if new == Enum.HumanoidStateType.Jumping then
			play(rig.jump, "Jump", 0.96 + rng:NextNumber() * 0.08, 1)
		elseif new == Enum.HumanoidStateType.Landed then
			if rig.fall >= LAND_MIN_FALL then
				play(rig.land, "Land", 0.95 + rng:NextNumber() * 0.1, math.clamp(rig.fall / 50, 0.5, 1.3))
			end
			rig.fall = 0
			rig.nextStep = os.clock() + STEP_GAP * 0.6 -- 착지 소리 바로 뒤 발소리가 겹치지 않게
		end
	end))
	table.insert(rig.conns, character.Destroying:Connect(function()
		drop(character)
	end))
end

local function watch(player: Player)
	if player.Character then
		task.spawn(attach, player, player.Character)
	end
	player.CharacterAdded:Connect(function(character)
		task.spawn(attach, player, character)
	end)
	player.CharacterRemoving:Connect(drop)
end

-- Roblox 기본 캐릭터 소리 스크립트를 끔 (끄면 그 스크립트가 만든 연결도 끊김). 이미 만든 소리는 캐릭터마다 지움
local function stopDefault()
	local scripts = Players.LocalPlayer:WaitForChild("PlayerScripts", 15)
	if not scripts then
		return
	end
	local default = scripts:WaitForChild("RbxCharacterSounds", 15)
	if default and default:IsA("BaseScript") then
		default.Enabled = false
	end
	for character, rig in pairs(rigs) do
		if character.Parent then
			clearDefault(rig.root)
		end
	end
end

function CharacterSfx.init(sfx: any)
	if not sfx.bankClip("Footstep") then
		return -- 효과음 묶음이 없으면 Roblox 기본 캐릭터 소리를 그대로 둠 (아무 소리도 없는 것보다 나음). update 도 쉼
	end
	Sfx = sfx
	for _, player in ipairs(Players:GetPlayers()) do
		watch(player)
	end
	Players.PlayerAdded:Connect(watch)
	task.spawn(stopDefault)
end

-- 소리를 붙인 캐릭터 수 (검사·디버그용)
function CharacterSfx.count(): number
	local n = 0
	for _ in pairs(rigs) do
		n += 1
	end
	return n
end

function CharacterSfx.update(_dt: number)
	if not Sfx then
		return
	end
	local camera = Workspace.CurrentCamera
	local eye = if camera then camera.CFrame.Position else nil
	local now = os.clock()
	if now >= scanAt then
		scanAt = now + SCAN_EVERY
		for _, player in ipairs(Players:GetPlayers()) do
			local character = player.Character
			if character and not rigs[character] and not pending[character] then
				task.spawn(attach, player, character)
			end
		end
	end
	for character, rig in pairs(rigs) do
		local root = rig.root
		if not character.Parent or not root.Parent then
			continue
		end
		local velocity = root.AssemblyLinearVelocity
		local state = rig.humanoid:GetState()
		if state == Enum.HumanoidStateType.Freefall then
			rig.fall = math.max(rig.fall, -velocity.Y)
		end
		local speed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
		local near = eye == nil or (root.Position - eye).Magnitude <= HEAR_DISTANCE
		-- Running 은 땅을 딛고 있을 때만 (떨어지는 중은 Freefall)
		local walking = near and speed >= MIN_SPEED and state == Enum.HumanoidStateType.Running
		if walking then
			if now >= rig.nextStep then
				rig.foot = 1 - rig.foot
				rig.nextStep = now + STEP_GAP * math.clamp(WALK_SPEED / speed, 0.6, 1.8)
				local pitch = (if rig.foot == 0 then 0.96 else 1.04) + (rng:NextNumber() - 0.5) * 0.06
				play(rig.step, "Footstep", pitch, math.clamp(speed / WALK_SPEED, 0.5, 1.15))
			end
		else
			rig.nextStep = math.max(rig.nextStep, now + FIRST_STEP)
		end
	end
end

return CharacterSfx
