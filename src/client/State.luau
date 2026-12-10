-- 서버가 알려 주는 판 상태(ReplicatedStorage.RoundState 의 속성)를 읽기 쉽게 감싼 것.
-- 화면 모듈끼리 주고받는 간단한 알림(on / emit)도 여기 있습니다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextChatService = game:GetService("TextChatService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))
local PlanetRules = require(Shared:WaitForChild("PlanetRules"))
local Route = require(Shared:WaitForChild("Route"))

local State = {}

local player = Players.LocalPlayer
local folder: Instance = ReplicatedStorage:WaitForChild(Net.StateName)

-- ------------------------------------------------------------ 서버 상태 읽기
function State.number(name: string): number
	local value = folder:GetAttribute(name)
	if typeof(value) == "number" then
		return value
	end
	return 0
end

function State.text(name: string): string
	local value = folder:GetAttribute(name)
	if typeof(value) == "string" then
		return value
	end
	return ""
end

function State.flag(name: string): boolean
	return folder:GetAttribute(name) == true
end

function State.phase(): string
	local value = folder:GetAttribute("Phase")
	if typeof(value) == "string" then
		return value
	end
	return "Join"
end

function State.onChange(name: string, callback: () -> ()): RBXScriptConnection
	return folder:GetAttributeChangedSignal(name):Connect(callback)
end

-- 충격파에 잡힌 서버 시각 (잡히지 않았으면 0). 잡히면 서버가 비행 페이즈를 Config.Ending.Seconds 만큼 더 두고(엔딩) 정산으로 넘어감
function State.caughtAt(): number
	return State.number("CaughtAt")
end

-- 충격파에 잡혀 비행이 끝난 판의 엔딩(아직 페이즈 "Flight")과 정산 동안 true. 탈출한 판은 false
function State.caught(): boolean
	local phase = State.phase()
	return (phase == "Flight" or phase == "Results") and State.number("CaughtAt") > 0
end

-- 이번 판 행성 규칙 (Config.PlanetRules): 서버가 조립을 시작할 때 RoundState 의 RulesPlanet 에 적은 행성의 규칙.
-- 판이 없거나 규칙 '끄기'면 기본 규칙. 화면은 이 값으로 서버와 같은 계산을 함 (이번 비행 코인, 전광판 결승선, '다음 스테이지까지')
local rulesId: string? = nil
local rulesNow: PlanetRules.Rules = PlanetRules.default()
function State.rules(): PlanetRules.Rules
	local id = State.text("RulesPlanet")
	if id ~= rulesId then
		rulesId = id
		rulesNow = PlanetRules.get(id)
	end
	return rulesNow
end

-- 이번 판 주말 이벤트 배율 (Config.WeekendEvent): 서버가 조립을 시작할 때 RoundState 의 EventBoost 에 적은 값 (판이 없거나 이벤트가 아니면 1).
-- 화면의 이번 비행 코인은 행성 규칙 코인 배율 × 이 값으로 셈 (정산과 같음)
function State.eventBoost(): number
	local boost = State.number("EventBoost")
	return if boost >= 1 then boost else 1
end

-- 비행이 진행 중인지 (비행 페이즈이고 아직 잡히지 않음. 엔딩 동안은 false)
function State.flying(): boolean
	return State.phase() == "Flight" and State.number("CaughtAt") <= 0
end

-- 서버 시각 (서버와 클라이언트가 같은 값을 봄)
function State.now(): number
	return Workspace:GetServerTimeNow()
end

-- 지금 페이즈가 끝나기까지 남은 초 (끝이 정해지지 않았으면 0)
function State.phaseLeft(): number
	local endsAt = State.number("PhaseEndsAt")
	if endsAt <= 0 then
		return 0
	end
	return math.max(0, endsAt - State.now())
end

-- ------------------------------------------------------------ 내 상태
function State.myNumber(name: string): number
	local value = player:GetAttribute(name)
	if typeof(value) == "number" then
		return value
	end
	return 0
end

-- "Lobby" 발사장 | "Crew" 승무원 | "Ghost" 관전
function State.role(): string
	local value = player:GetAttribute("Role")
	if typeof(value) == "string" then
		return value
	end
	return "Lobby"
end

function State.isCaptain(): boolean
	return player:GetAttribute("Captain") == true
end

function State.joined(): boolean
	return player:GetAttribute("Joined") == true
end

function State.canDebug(): boolean
	return player:GetAttribute("Debug") == true
end

function State.onMyChange(name: string, callback: () -> ()): RBXScriptConnection
	return player:GetAttributeChangedSignal(name):Connect(callback)
end

-- 로켓 안에 있는 동안(승무원·관전자)은 선실 카메라와 비행 화면을 씀
function State.aboard(): boolean
	local role = State.role()
	if role ~= "Crew" and role ~= "Ghost" then
		return false
	end
	local phase = State.phase()
	return phase == "Build" or phase == "Countdown" or phase == "Flight" or phase == "Results"
end

-- 이번 판 승무원 번호(seat, 속성 Seat)로 그 승무원의 머리 파트를 찾음 (사람이면 캐릭터, 봇이면 블록 인형).
-- 승무원은 선실 안을 걸어다니므로 클로즈업·하트는 이 파트의 지금 자리를 씁니다. 못 찾으면 nil.
function State.memberPart(seat: number): BasePart?
	if seat <= 0 then
		return nil
	end
	for _, other in ipairs(Players:GetPlayers()) do
		if other:GetAttribute("Role") == "Crew" and other:GetAttribute("Seat") == seat then
			local character = other.Character
			local head = character and (character:FindFirstChild("Head") or character:FindFirstChild("HumanoidRootPart"))
			if head and head:IsA("BasePart") and character and character:IsDescendantOf(Workspace) then
				return head
			end
			return nil
		end
	end
	local rofly = Workspace:FindFirstChild("Rofly")
	local rocket = rofly and rofly:FindFirstChild("Rocket")
	local bots = rocket and rocket:FindFirstChild("Bots")
	if bots then
		for _, bot in ipairs(bots:GetChildren()) do
			if bot:GetAttribute("Seat") == seat then
				local head = bot:FindFirstChild("Head")
				if head and head:IsA("BasePart") then
					return head
				end
			end
		end
	end
	return nil
end

-- ------------------------------------------------------------ 빌드 정보 (서버가 짧은 속성으로 보냄)
-- 종류별 파워 합계 (typeId: Config.Parts.Types 의 Id)
function State.buildTotal(typeId: string): number
	return State.number("Total_" .. typeId)
end

-- 이번 판 장비 묶음 이름
function State.gearName(): string
	return State.text("GearName")
end

-- ------------------------------------------------------------ 입력
-- 글자를 치는 중인지. 기본 채팅 입력창은 GetFocusedTextBox 로는 보이지 않아서 따로 확인합니다.
function State.typing(): boolean
	if UserInputService:GetFocusedTextBox() ~= nil then
		return true
	end
	local ok, focused = pcall(function()
		local bar = TextChatService:FindFirstChildOfClass("ChatInputBarConfiguration")
		return bar ~= nil and bar.IsFocused
	end)
	return ok and focused == true
end

-- ------------------------------------------------------------ 화면 배치 (서버 값이 아니라 클라이언트가 계산)
-- Hud 가 한 줄 안내·위기 경고·아이템 알림을 두는 높이의 기준 (0 = 맨 위, 1 = 맨 아래).
-- 예전 고정 선실 카메라에서 전광판 아래 끝이 오던 자리입니다. 지금은 카메라가 내 캐릭터를 따라가서 늘 이 값입니다.
State.BoardBottomDefault = 0.313
State.boardBottom = State.BoardBottomDefault

-- 내 미션 입력을 받는 중인지 (MissionUi 가 매 프레임 맞춤). 이 동안 CameraRig 가 걷기·점프를 잠가서
-- 방향키·WASD·스페이스가 미션 입력으로만 쓰이고, 터치 기기는 이동 스틱 대신 미션 버튼을 보여 줍니다.
State.missionInput = false

-- 엔딩에서 로켓이 터져 로켓·탄 사람을 내 화면에서 숨긴 동안 true (Ending 이 맞춤). Backdrop 은 이때 선체 마찰 열 빛을 끔
State.wrecked = false

-- 위쪽 가운데 빈 자리(위쪽 안내와 한 줄 안내 사이)는 두 화면이 같이 씀: MomentFx 의 도장 글자(발사·위기 탈출·신기록)와
-- AirBreak 의 'OO 돌파!' 글자. 겹치지 않게 서로 상대 글자가 다 사라질 때까지 기다림 (먼저 온 쪽이 먼저). 값은 os.clock 기준 그 글자가 다 사라지는 때
State.topStampUntil = 0 -- MomentFx 가 맞춤 (띄웠거나 띄우려고 줄 세운 도장 글자)
State.topTextUntil = 0 -- AirBreak 가 맞춤 (떠 있는 층 돌파 글자, 없으면 0)

-- ------------------------------------------------------------ 부드러운 비행 값
-- 서버는 0.1초마다 값을 보내므로, 화면에는 그 사이를 이어서 보여 줍니다.
State.flight = {
	km = 0,
	speed = 0, -- km/s
	waveKm = 0,
	t = 0,
}

local function updateFlight(dt: number)
	local f = State.flight
	if not State.flying() then
		-- 비행 전·엔딩·정산: 서버 값 그대로 (엔딩 동안 마지막 속도로 계속 가는 것처럼 보이지 않게)
		f.km = State.number("Km")
		f.speed = State.number("Speed")
		f.waveKm = State.number("WaveKm")
		f.t = State.number("T")
		return
	end
	local serverKm = State.number("Km")
	local serverWave = State.number("WaveKm")
	local serverT = State.number("T")
	f.speed += (State.number("Speed") - f.speed) * math.min(1, dt * 8)
	f.km += f.speed * dt
	f.waveKm += State.number("WaveSpeed") * dt
	f.t += dt
	-- 서버 값에서 크게 벗어나면(디버그 건너뛰기 등) 바로 맞추고, 아니면 천천히 당김
	local pull = math.min(1, dt * 4)
	if math.abs(serverT - f.t) > 1 then
		f.km = serverKm
		f.waveKm = serverWave
		f.t = serverT
		f.speed = State.number("Speed")
	else
		f.km += (serverKm - f.km) * pull
		f.waveKm += (serverWave - f.waveKm) * pull
		f.t += (serverT - f.t) * pull
	end
end

-- 대기권 마찰 열(0~1). 화면 흔들림(CameraRig)과 선체가 달아오르는 연출(Backdrop)이 같이 씁니다.
-- 비행이 아니면 식습니다.
State.heat = 0

function State.update(dt: number)
	updateFlight(dt)
	local f = State.flight
	local target = if State.flying() then Route.heat(f.km, f.speed) else 0
	State.heat += (target - State.heat) * math.min(1, dt * 1.5)
end

-- ------------------------------------------------------------ 화면 모듈끼리의 알림
local listeners: { [string]: { (...any) -> () } } = {}

function State.on(name: string, callback: (...any) -> ())
	local list = listeners[name]
	if not list then
		list = {}
		listeners[name] = list
	end
	table.insert(list, callback)
end

function State.emit(name: string, ...: any)
	local list = listeners[name]
	if not list then
		return
	end
	for _, callback in ipairs(list) do
		task.spawn(callback, ...)
	end
end

-- 서버가 보내는 신호를 화면 모듈들에게 그대로 전달
function State.init()
	for _, name in ipairs({ "Launched", "MissionStart", "MissionResult", "ItemUsed", "ThanksFx", "FlightEnd", "Results", "Announce" }) do
		Net.event(name).OnClientEvent:Connect(function(...)
			State.emit(name, ...)
		end)
	end
	folder:GetAttributeChangedSignal("Phase"):Connect(function()
		State.emit("Phase", State.phase())
	end)
	folder:GetAttributeChangedSignal("Crisis"):Connect(function()
		State.emit("Crisis", State.flag("Crisis"))
	end)
	player:GetAttributeChangedSignal("Role"):Connect(function()
		State.emit("Role", State.role())
	end)
end

State.Config = Config

return State
