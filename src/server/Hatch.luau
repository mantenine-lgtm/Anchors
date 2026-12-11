-- 탑승 해치 (Nick 12-09 "게임 시작시 브릿지쪽 지면에서 시작, 타볼 수 있게 구성"):
-- 리스폰 지점(탑승 팔 아래 광장) → 발사탑 엘리베이터(Lift.luau) → 탑승 팔(브릿지) → 선체 해치 → 진행도 전광판 벽 아래 문 → 선실.
--  · 문 파트는 World.luau 가 만듭니다: 둘레 벽의 Hatch·HatchLining (Walls 안), 진행도 전광판 벽의 HatchInner, 문 위 등 HatchLight.
--  · 참여 확인(Join, 엘리베이터가 도는 단계) 동안만 열립니다 (문 파트를 투명하게, 부딪히지 않게). 조립부터는 닫혀서
--    선실 밖으로 나갈 수 없고, 비행 중 바깥에서는 보통 선체 벽으로 보입니다.
--  · 열려 있는 동안 광장에 있던 사람(Role Lobby)이 걸어서 선실 안에 들어오면 먼저 탄 것(Joined = true)으로 칩니다 = 탑승 버튼을 누른 것.
--    나가도 그대로입니다. 참여 확인이 끝나면 어차피 서버의 모두가 자동으로 탑니다 (Nick 12-11, Round.runJoin):
--    걸어 들어오기는 먼저 타는 길이고(모두 먼저 타면 곧 출발), 걸어 들어온 사람은 판이 시작돼도 그 자리 그대로입니다.
--    '이번 판은 관전'(Join 신호 false, 화면에 버튼은 없음)을 고른 사람도 그 뒤에 걸어 들어오면 탑니다 (선실 안에서 골랐으면 나갔다 다시 들어올 때).
--  · 같은 캐릭터가 선실 밖에 있는 것을 본 뒤 안에서 보일 때만 셉니다. 판이 끝나 참여 확인이 시작될 때 엔진이 캐릭터를 늦게
--    바꿔 옛 캐릭터가 아직 선실에 남아 있어도, 그 사람을 먼저 탄 것으로 치지 않게 (모두 먼저 탄 것으로 보고 곧 출발하지 않게).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Cabin = require(Shared:WaitForChild("Cabin"))
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))

local Hatch = {}

local OPEN_PHASE = "Join" -- 해치가 열리는 단계 (모두 광장에서 기다릴 때. 엘리베이터와 같음)
local DOOR_NAMES = { Hatch = true, HatchLining = true, HatchInner = true }
local LIGHT_OPEN = Color3.fromRGB(90, 235, 140)
local LIGHT_CLOSED = Color3.fromRGB(90, 30, 30)

type Saved = { transparency: number, collide: boolean, query: boolean, touch: boolean }

local doors: { BasePart } = {}
local saved: { [BasePart]: Saved } = {}
local light: BasePart? = nil
local state: Instance? = nil
local isOpen = false
-- 열려 있는 동안 사람마다 지난번에 본 캐릭터와 그때 선실 안이었는지 (밖에 있던 그 캐릭터가 들어오는 순간만 탑승으로 침)
local seen: { [Player]: { character: Model, inside: boolean } } = {}

local function phase(): string
	local current = state and state:GetAttribute("Phase")
	return if typeof(current) == "string" then current else ""
end

local function setOpen(open: boolean)
	if open == isOpen then
		return
	end
	isOpen = open
	for _, door in ipairs(doors) do
		if open then
			saved[door] = { transparency = door.Transparency, collide = door.CanCollide, query = door.CanQuery, touch = door.CanTouch }
			door.Transparency = 1
			door.CanCollide = false
			door.CanQuery = false
			door.CanTouch = false
		else
			local before = saved[door]
			if before then
				door.Transparency = before.transparency
				door.CanCollide = before.collide
				door.CanQuery = before.query
				door.CanTouch = before.touch
			end
		end
	end
	if not open then
		table.clear(saved)
	end
	if light then
		light.Color = if open then LIGHT_OPEN else LIGHT_CLOSED
	end
end

local function onPhase()
	setOpen(phase() == OPEN_PHASE)
end

-- 광장에서 기다리던 사람이 선실 안으로 걸어 들어왔는지 봄
local function scan()
	local open = isOpen and phase() == OPEN_PHASE
	for _, player in ipairs(Players:GetPlayers()) do
		local role = player:GetAttribute("Role")
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if
			open
			and (role == nil or role == "Lobby")
			and character
			and root
			and root:IsA("BasePart")
			and humanoid
			and humanoid.Health > 0
			and character:IsDescendantOf(Workspace)
		then
			local now = Cabin.contains(root.Position, 0)
			local last = seen[player]
			if last and last.character == character then
				if now and not last.inside then
					player:SetAttribute("Joined", true)
				end
				last.inside = now
			else
				seen[player] = { character = character, inside = now }
			end
		else
			seen[player] = nil
		end
	end
	for player in pairs(seen) do
		if player.Parent ~= Players then
			seen[player] = nil
		end
	end
end

-- 서버 시작 때 한 번 (World.build·Round.start 뒤). 로켓에 해치가 없으면 아무것도 하지 않음
function Hatch.start()
	local rofly = Workspace:FindFirstChild("Rofly")
	local rocket = rofly and rofly:FindFirstChild("Rocket")
	if rocket == nil then
		return
	end
	for _, item in ipairs(rocket:GetDescendants()) do
		if item:IsA("BasePart") then
			if DOOR_NAMES[item.Name] then
				table.insert(doors, item)
			elseif item.Name == "HatchLight" then
				light = item
			end
		end
	end
	if #doors == 0 then
		return
	end
	state = ReplicatedStorage:WaitForChild(Net.StateName, 10)
	if state then
		state:GetAttributeChangedSignal("Phase"):Connect(onPhase)
	end
	onPhase()
	task.spawn(function()
		while true do
			task.wait(Config.Hatch.CheckSeconds)
			scan()
		end
	end)
end

return Hatch
