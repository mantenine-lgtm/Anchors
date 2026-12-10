-- 카메라와 조작: 로켓에 타 있는 동안(승무원·관전자)과 발사장에 있을 때를 나눠 맡습니다.
--  · 선실 시점(기본): Roblox 기본 카메라가 내 캐릭터를 따라갑니다. 승무원은 선실 안을 걸어다니고,
--    관전자는 천장 가까이 떠 있는 자리에서 둘러봅니다. 카메라는 선실 벽 너머로 멀어지지 않게 최대 거리를 줄이고,
--    외창 유리 밖으로도 나가지 않게 선실 안으로 당깁니다 (keepInCabin).
--  · 바깥 시점: 오른쪽 위 '시점' 버튼으로 바꾸는 연출 카메라 (로켓을 밖에서 봄)
--  · 클로즈업: 카운트다운 시작 때 선장, 부스터를 쓴 사람을 잠깐 비춤 (그 사람이 선실 어디에 있든 따라감)
--  · 엔딩: 충격파에 잡히면 정산이 끝날 때까지 모두 바깥 엔딩 카메라로 강제로 옮김 (시점 버튼 숨김, 조작 잠금. 폭발은 Ending.luau)
--    로켓이 터진 뒤에는 로켓 둘레를 돌며 내 캐릭터 쪽으로 다가가, 우주로 둥둥 떠가는 나를 비춤 (Drift.luau, Nick 11-29).
--    정산 판이 뜨면 내가 판 왼쪽 빈 곳에 보이게 카메라를 살짝 돌림
--  · 시작 화면 (Nick 12-09, TitleScreen.luau): 들어오면 로켓 바깥을 도는 카메라. 넘기면 화면이 어두워진 사이에 내 캐릭터 뒤 기본 카메라로
--  · 처음 거리 (Nick 12-09 "조금 더 뒤에서"): 기본 카메라는 Roblox 기본 12.5 대신 Config.World.CameraZoom 스터드 뒤에서 시작 (releaseZoom)
-- 승무원은 내 미션 입력을 받는 동안만 걷기·점프가 잠기고(방향키·스페이스가 미션 입력이 되도록), 관전자는 늘 잠깁니다.
-- 시작 화면이 떠 있는 동안도 잠깁니다 (아무 키나 눌러 넘기므로). 타 있는 동안은 캐릭터 초기화 버튼을 막습니다.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Cabin = require(Shared:WaitForChild("Cabin"))
local Config = require(Shared:WaitForChild("Config"))
local Lang = require(Shared:WaitForChild("Lang"))

local Breakup = require(script.Parent:WaitForChild("Breakup"))
local Drift = require(script.Parent:WaitForChild("Drift"))
local Ending = require(script.Parent:WaitForChild("Ending"))
local State = require(script.Parent:WaitForChild("State"))
local TitleScreen = require(script.Parent:WaitForChild("TitleScreen"))
local Ui = require(script.Parent:WaitForChild("Ui"))
local UiIcons = require(script.Parent:WaitForChild("UiIcons"))

local CameraRig = {}

local W = Config.World
local C = Ui.Colors
local player = Players.LocalPlayer

local FIELD_OF_VIEW = 70
local HANDOVER_LOCK = 4 -- 판이 끝난 뒤 새 캐릭터를 기다리며 조작을 잠가 두는 최대 시간(초)
local HANDOVER_MAX = 20 -- 새 캐릭터를 기다리며 발사장을 비추는 최대 시간(초). 넘으면 기본 카메라로 넘김
local CLOSEUP_DISTANCE = 9 -- 클로즈업 카메라가 그 사람 머리에서 떨어진 거리(스터드)
local OFFSET_SHAKE = 12 -- 선실 시점(기본 카메라)의 흔들림: 연출 카메라의 흔들림 각도(라디안)를 이 거리(스터드)만큼 옮겨 비슷하게 보임
local ROCKET_CENTER = Vector3.new(0, 128, 0) -- 바깥 시점에서 조명 초점을 맞추는 곳 (로켓 가운데쯤)
local ENDING_SHAKE = 1.5 -- 엔딩에서 로켓이 터지는 순간의 흔들림
local DRIFT_LOOK_LEAD = 1.3 -- 내 캐릭터로 다가갈 때 바라보는 곳은 카메라 자리보다 이만큼 빨리 옮겨감
local SHIFT_SPEED = 3 -- 정산 판을 피해 카메라를 돌리는 빠르기 (1/초)
local RELEASE_DISTANCE = W.CameraZoom -- 시작 화면을 넘긴 뒤 카메라가 내 캐릭터 머리에서 떨어진 거리 (기본 카메라의 처음 거리와 같게)
local RELEASE_PITCH = math.rad(12) -- 그때 내려다보는 각도
local ZOOM_HOLD = 0.3 -- 처음 거리: 기본 카메라가 내 캐릭터를 이만큼(초) 따라간 뒤에 올려 둔 최소 거리를 6 으로 내림 (releaseZoom)
local CABIN_WALL_GAP = 1 -- 선실 시점 카메라를 선실 둘레 벽(외창 유리 포함)·천장·바닥에서 이만큼 안쪽에 둠 (스터드, keepInCabin)
local CABIN_NEAR = 3 -- 그래도 내 머리에서 이만큼은 떨어짐 (유리에 등을 붙이고 서 있을 때 카메라가 캐릭터 속으로 들어가지 않게)
-- 엔딩·정산 동안 화면 가운데를 덮는 판: (ScreenGui 이름, 판 이름). 정산 판(Hud)과 다음 행성 슬롯 판(PlanetSlot)
local CENTER_PANELS = { { "RoflyHud", "Results" }, { "RoflyPlanetSlot", "SlotPanel" } }

local view = "Interior" -- "Interior" 선실 | "Exterior" 바깥
local managed = false -- 타 있는 동안 이 모듈이 카메라를 맡고 있음 (내리면 판 끝 넘기기를 거쳐 기본 카메라로 돌려줌)
local shake = 0
local closeupSeat = 0
local closeupUntil = 0
local viewButton: TextButton
local controls: any = nil
local highlight: Highlight? = nil
local revealAt = 0
local handover = false
local handoverFrom: Model? = nil
local handoverStart = 0
local subjectPending = false -- 기다리다 넘긴 뒤, 늦게 나타날 새 캐릭터를 카메라가 따라가게 해야 하는지
local movementLocked = false -- 지금 바라는 조작 잠금 상태
local resetBlocked = false -- 지금 바라는 초기화 버튼 상태 (타 있는 동안 true = 막음)
local resetApplied: boolean? = nil -- 초기화 버튼에 마지막으로 적용한 값 (nil = 아직 적용한 적 없음)
local resetSyncing = false -- 초기화 버튼을 맞추는 반복이 돌고 있는지
local lobbyMaxZoom: number? = nil -- 발사장에서 쓰는 원래 최대 확대 거리
local zoomHeld: number? = 0 -- 처음 거리를 잡으려고 최소 거리를 올려 둔 동안 기본 카메라가 내 캐릭터를 따라간 시간(초). nil = 6 으로 내림
local offsetHumanoid: Humanoid? = nil -- 흔들림을 넣어 둔 Humanoid (CameraOffset 을 되돌릴 대상)
local panels: { GuiObject } = {} -- 화면 가운데를 덮는 판 (찾아 둔 것)
local panelsAt = 0 -- 판을 마지막으로 찾은 os.clock()
local shiftWeight = 0 -- 정산 판을 피해 카메라를 돌린 정도 (0~1)
local shiftX = 0.5 -- 그때 내 캐릭터를 둘 화면 가로 자리 (비율)
local swoopTurn: number? = nil -- 내 캐릭터로 다가가며 로켓 축 둘레를 도는 각도 (지난 프레임. 반대편에 있어도 도는 쪽이 바뀌지 않게)
local titleHeld = false -- 시작 화면이 카메라를 쓰고 있음 (끝나는 프레임에 한 번 기본 카메라로 돌려줌)

-- ------------------------------------------------------------ 조작과 기본 UI 켜고 끄기
local function getControls(): any
	if controls == nil then
		controls = false
		local ok, result = pcall(function()
			local scripts = player:WaitForChild("PlayerScripts", 5)
			local module = scripts and scripts:WaitForChild("PlayerModule", 5)
			if module and module:IsA("ModuleScript") then
				return (require :: any)(module):GetControls()
			end
			return nil
		end)
		if ok and result then
			controls = result
		end
	end
	return controls
end

-- 캐릭터 초기화 버튼을 지금 바라는 상태(타 있으면 막음)로 맞춤. 클라이언트가 막 시작했을 때는 SetCore 가
-- 실패하므로 0.5초마다 다시 해 봅니다(8번 실패하면 그만둠). 반복은 하나만 돌고, 돌 때마다 바라는 상태를
-- 새로 읽으므로 그 사이에 여러 번 바뀌어도 마지막 상태로 맞춰집니다.
local function syncResetButton()
	if resetSyncing then
		return
	end
	resetSyncing = true
	task.spawn(function()
		local failures = 0
		while true do
			local want = not resetBlocked
			if resetApplied == want then
				break
			end
			local ok = pcall(function()
				StarterGui:SetCore("ResetButtonCallback", want)
			end)
			if ok then
				resetApplied = want
			else
				failures += 1
				if failures >= 8 then
					break
				end
				task.wait(0.5)
			end
		end
		resetSyncing = false
	end)
end

-- 타 있는 동안 캐릭터 초기화를 막음 (선실 밖 발사장으로 리스폰되지 않게). 상태가 바뀔 때만 일합니다.
local function blockReset(blocked: boolean)
	if resetBlocked == blocked then
		return
	end
	resetBlocked = blocked
	syncResetButton()
end

-- 걷기·점프를 잠그거나 풉니다. 상태가 바뀔 때만 일합니다.
local function lockMovement(locked: boolean)
	if movementLocked == locked then
		return
	end
	movementLocked = locked
	task.spawn(function()
		local c = getControls()
		if c then
			pcall(function()
				-- 조작 모듈을 기다리는 사이에 다시 바뀌었을 수 있으므로 지금 바라는 상태로 맞춤
				if movementLocked then
					c:Disable()
				else
					c:Enable()
				end
			end)
		end
	end)
	-- 기본 터치 조작(이동 스틱·점프 버튼)은 잠긴 동안 숨김 (미션 입력 중에는 그 자리에 미션 버튼이 뜸)
	pcall(function()
		GuiService.TouchControlsEnabled = not locked
	end)
end

-- 선실 안에서는 카메라가 캐릭터에서 멀리 빠지지 않게 최대 거리를 줄이고, 내리면 원래대로 되돌림
local function setCabinZoom(aboard: boolean)
	if lobbyMaxZoom == nil then
		return
	end
	local want = if aboard then math.min(W.CabinMaxZoom, lobbyMaxZoom :: number) else lobbyMaxZoom :: number
	if player.CameraMaxZoomDistance ~= want then
		pcall(function()
			player.CameraMaxZoomDistance = want
		end)
	end
end

-- 처음 카메라 거리 (Nick 12-09 "조금 더 뒤에서 캐릭터를 볼 수 있게"). Roblox 기본 카메라는 12.5 스터드에서 시작하고 그 거리를 정하는
-- 속성은 없음. 그래서 init 에서 최소 거리를 W.CameraZoom 으로 올려 두면 기본 카메라가 그 거리로 물러나고, 최소 거리를 다시 내려도
-- 그 거리에 머묾 (기본 카메라는 최소·최대 거리가 바뀌거나 다시 켜질 때 지금 거리를 그 사이로 자르기만 함).
-- 기본 카메라(Custom)가 나타난 내 캐릭터를 ZOOM_HOLD 초 따라가면 최소 거리를 6 으로 내려, 휠·손가락으로 다시 당길 수 있게 함
-- (시작 화면·연출 카메라 동안은 기다림). 그 뒤 바꾼 거리는 판이 끝나고 리스폰해도 기본 카메라가 그대로 이어감
local function releaseZoom(camera: Camera, dt: number)
	local held = zoomHeld
	if held == nil then
		return
	end
	local character = player.Character
	if camera.CameraType == Enum.CameraType.Custom and character ~= nil and character:IsDescendantOf(Workspace) then
		held += dt
	else
		held = 0
	end
	if held < ZOOM_HOLD then
		zoomHeld = held
		return
	end
	zoomHeld = nil
	pcall(function()
		player.CameraMinZoomDistance = 6
	end)
end

-- 기본 카메라의 흔들림(Humanoid.CameraOffset)을 지움
local function clearOffset()
	local humanoid = offsetHumanoid
	if humanoid then
		offsetHumanoid = nil
		if humanoid.Parent then
			humanoid.CameraOffset = Vector3.zero
		end
	end
end

-- ------------------------------------------------------------ 카메라 위치
local function exteriorCFrame(): CFrame
	-- 조금 멀리서 로켓 전체와 그 아래로 길게 흐르는 추진운이 함께 보이게 (자리와 바라보는 높이는 Config.World.OutsideCamera)
	local at = W.OutsideCamera
	return CFrame.lookAt(Vector3.new(at[1], at[2], at[3]), Vector3.new(0, at[4], 0))
end

-- 엔딩 카메라: 바깥 시점과 같은 쪽에서 로켓과 그 아래 충격파 면이 함께 보이게 (Config.Ending.Camera).
-- 충격파가 로켓을 아래부터 집어삼키는 동안(터지기 전) 조금씩 다가가고(PushIn), 면이 다가오면 면보다 Above 위를 지키며 올라감.
-- 바라보는 높이는 차오른 높이의 LookRise 만큼만 올라가서 면이 화면에서 차오르는 게 보임. 터진 뒤에는 그 높이에서
-- 정산까지 천천히 물러나며(PullBack) 정산 동안은 가장 물러난 자리에 머묾. 돌려줌: 카메라 자리, 바라보는 곳
local LIFT_KNEE = 14 -- 카메라가 올라가기 시작할 때 부드럽게 이어 붙이는 폭 (스터드)

local function endingEyeLook(): (Vector3, Vector3)
	local E = Config.Ending
	local at = E.Camera
	local elapsed = Ending.elapsed() or math.max(0, State.now() - State.caughtAt())
	local rise = Breakup.rise(elapsed)
	local over = E.WaveY + rise + E.Above - at[2]
	local lift = if over >= LIFT_KNEE then over elseif over <= -LIFT_KNEE then 0 else (over + LIFT_KNEE) ^ 2 / (4 * LIFT_KNEE)
	local look = Vector3.new(0, at[4] + rise * E.LookRise, 0)
	local eye = Vector3.new(at[1], at[2] + lift, at[3])
	local scale
	if elapsed < E.BlastAt then
		scale = 1 - E.PushIn * rise / math.max(E.SwallowY - E.WaveY, 1)
	else
		local u = math.clamp((elapsed - E.BlastAt) / math.max(E.Seconds - E.BlastAt, 0.1), 0, 1)
		scale = (1 - E.PushIn) * (1 + E.PullBack * (1 - (1 - u) * (1 - u)))
	end
	return look + (eye - look) * scale, look
end

-- 판이 화면에 보이는지 (자기와 위의 판이 모두 보이고 ScreenGui 가 켜져 있음)
local function onScreen(item: Instance): boolean
	local current: Instance? = item
	while current do
		if current:IsA("GuiObject") then
			if not current.Visible then
				return false
			end
		elseif current:IsA("LayerCollector") then
			return current.Enabled
		end
		current = current.Parent
	end
	return false
end

-- 화면 가운데를 덮는 판(정산·다음 행성 슬롯)의 왼쪽 끝 (화면 너비 비율). 보이는 판이 없으면 nil
local function panelLeft(width: number, clock: number): number?
	if #panels < #CENTER_PANELS and clock >= panelsAt then
		panelsAt = clock + 1
		table.clear(panels)
		local playerGui = player:FindFirstChildOfClass("PlayerGui")
		for _, spec in ipairs(CENTER_PANELS) do
			local screen = playerGui and playerGui:FindFirstChild(spec[1])
			local found = screen and screen:FindFirstChild(spec[2], true)
			if found and found:IsA("GuiObject") then
				table.insert(panels, found)
			end
		end
	end
	local left: number? = nil
	for _, panel in ipairs(panels) do
		if panel.Parent and onScreen(panel) then
			local x = panel.AbsolutePosition.X / width
			if x > 0.02 and x < 0.5 then
				left = math.min(left or 1, x)
			end
		end
	end
	return left
end

local function smooth(u: number): number
	local x = math.clamp(u, 0, 1)
	return x * x * (3 - 2 * x)
end

-- 엔딩·정산 카메라. 터진 뒤 Config.Drift.CameraFrom 초까지는 바깥 엔딩 카메라. 그 뒤 CameraTime 초 동안 로켓 축 둘레를 돌며
-- (곧장 오면 터진 자리 한가운데를 지나감) 내 캐릭터 쪽으로 다가가, CameraDistance 떨어져 CameraElevation 도로 내려다보며
-- 둥둥 떠가는 나를 따라감 (방향은 다른 사람에게 가리지 않는 쪽: Drift.mine().side). 정산 판이 뜨면 내가 판 왼쪽 빈 곳에
-- 보이게 카메라를 오른쪽으로 돌리고 PanelDistance 까지 물러남. 돌려줌: 카메라 자리, 조명 초점, 다가간 정도(0 = 바깥 엔딩 카메라, 1 = 나를 따라감)
local function endingView(camera: Camera, clock: number, dt: number): (CFrame, Vector3, number)
	local farEye, farLook = endingEyeLook()
	local mine = Drift.mine()
	local D = Config.Drift
	-- 정산 중에 들어왔으면 처음 본 때부터 다가감
	local u = if mine then math.min(mine.since - D.CameraFrom, clock - mine.seen) / math.max(D.CameraTime, 0.1) else 0
	if not mine or u <= 0 then
		shiftWeight = 0
		swoopTurn = nil
		return CFrame.lookAt(farEye, farLook), ROCKET_CENTER, 0
	end
	-- 정산 판을 피함: 판이 뜨면 내가 판 왼쪽 빈 곳의 가운데에 오도록 카메라를 오른쪽으로 돌리고 조금 물러남 (판이 사라지면 천천히 되돌림)
	local viewport = camera.ViewportSize
	local left = if viewport.X > 0 and viewport.Y > 0 then panelLeft(viewport.X, clock) else nil
	if left then
		shiftX = left * 0.5
	end
	local want = if left and u >= 1 then 1 else 0
	shiftWeight += (want - shiftWeight) * math.min(1, dt * SHIFT_SPEED)
	local s = smooth(u)
	local elevation = math.rad(D.CameraElevation)
	local distance = D.CameraDistance + (D.PanelDistance - D.CameraDistance) * shiftWeight
	local nearEye = mine.position + mine.side * (distance * math.cos(elevation)) + Vector3.new(0, distance * math.sin(elevation), 0)
	local farRadius = Vector2.new(farEye.X, farEye.Z).Magnitude
	local nearRadius = Vector2.new(nearEye.X, nearEye.Z).Magnitude
	local farAngle = math.atan2(farEye.Z, farEye.X)
	-- 처음에는 가까운 쪽으로 돌고, 그 뒤로는 지난 프레임 각도에서 이어지게 (내가 엔딩 카메라 반대편으로 떠가도 도는 쪽이 갑자기 바뀌지 않음)
	local raw = math.atan2(nearEye.Z, nearEye.X) - farAngle
	local previous = swoopTurn or 0
	local turn = previous + (raw - previous + math.pi) % (math.pi * 2) - math.pi
	swoopTurn = turn
	local radius = farRadius + (nearRadius - farRadius) * s
	local angle = farAngle + turn * s
	local eye = Vector3.new(math.cos(angle) * radius, farEye.Y + (nearEye.Y - farEye.Y) * s, math.sin(angle) * radius)
	local view = CFrame.lookAt(eye, farLook:Lerp(mine.position, smooth(u * DRIFT_LOOK_LEAD)))
	if shiftWeight > 0.001 and viewport.Y > 0 then
		local spread = math.tan(math.rad(FIELD_OF_VIEW) / 2) * viewport.X / viewport.Y
		view = view * CFrame.Angles(0, -math.atan((1 - 2 * shiftX) * spread) * shiftWeight, 0)
	end
	return view, if s > 0.5 then mine.position else ROCKET_CENTER, s
end

-- 발사장 리스폰 지점(탑승 팔 아래, 엘리베이터를 바라봄)과 그곳을 뒤에서 비추는 자리 (새 캐릭터가 나타났을 때 기본 카메라가 잡는 구도와 비슷하게)
local function padSpot(): Vector3
	return Vector3.new(W.LobbySpawn[1], 5, W.LobbySpawn[2])
end

local function padCFrame(): CFrame
	local spot = padSpot()
	local facing = Vector3.new(W.LobbyFace[1] - spot.X, 0, W.LobbyFace[2] - spot.Z)
	local back = if facing.Magnitude > 0.01 then facing.Unit else Vector3.new(1, 0, 0)
	return CFrame.lookAt(spot - back * W.CameraZoom + Vector3.new(0, W.CameraZoom / 3, 0), spot)
end

-- 승무원 번호 seat 인 사람(봇)을 앞에서 비추는 자리와 그 사람 머리 위치. 그 사람이 벽을 보고 있으면 선실 가운데 쪽에서 비춤.
local function closeupCFrame(seat: number): (CFrame?, Vector3)
	local head = State.memberPart(seat)
	if not head then
		return nil, Vector3.zero
	end
	local at = head.Position
	local look = head.CFrame.LookVector
	local directions: { Vector3 } = {}
	local front = Vector3.new(look.X, 0, look.Z)
	if front.Magnitude > 0.01 then
		table.insert(directions, front.Unit)
	end
	local inward = Vector3.new(-at.X, 0, -at.Z)
	if inward.Magnitude > 0.01 then
		table.insert(directions, inward.Unit)
	end
	for _, direction in ipairs(directions) do
		local eye = at + direction * CLOSEUP_DISTANCE + Vector3.new(0, 2, 0)
		if Cabin.contains(eye, -2) then -- 벽에서 2 스터드 넘게 안쪽만
			return CFrame.lookAt(eye, at - Vector3.new(0, 0.5, 0)), at
		end
	end
	-- 선실 가운데 가까이 서 있으면(방향을 못 정함) 위에서 비스듬히
	return CFrame.lookAt(at + Vector3.new(0, 6, CLOSEUP_DISTANCE * 0.6), at), at
end

-- 연출 카메라로 바꿨을 때 1인칭 근처까지 다가가 있던 기본 카메라가 내 캐릭터를 투명하게 만든 채 멈추므로, 다시 보이게 함
local function revealCharacter()
	local character = player.Character
	if not character then
		return
	end
	for _, item in ipairs(character:GetDescendants()) do
		if item:IsA("BasePart") or item:IsA("Decal") then
			item.LocalTransparencyModifier = 0
		end
	end
end

-- 내 캐릭터에 테두리를 둘러 여러 사람 사이에서도 내가 어디 있는지 보이게 함
local function updateHighlight(aboard: boolean)
	local character = player.Character
	if aboard and character and State.role() == "Crew" then
		if not highlight or highlight.Parent ~= character then
			if highlight then
				highlight:Destroy()
			end
			local created = Instance.new("Highlight")
			created.Name = "RoflyMe"
			created.FillTransparency = 1
			created.OutlineColor = C.Cyan
			created.OutlineTransparency = 0.1
			created.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
			created.Parent = character
			highlight = created
		end
	elseif highlight then
		highlight:Destroy()
		highlight = nil
	end
end

function CameraRig.addShake(amount: number)
	shake = math.min(1.5, math.max(shake, amount))
end

function CameraRig.closeup(seat: number, seconds: number)
	if seat > 0 then
		closeupSeat = seat
		closeupUntil = os.clock() + seconds
	end
end

function CameraRig.view(): string
	return view
end

-- 클로즈업(카운트다운의 선장, 부스터를 쓴 사람)을 보여 주는 중인지
function CameraRig.closeupActive(): boolean
	return os.clock() < closeupUntil
end

-- 기본 카메라가 지금 로켓 안에서 내 캐릭터를 따라가는지 (선실 시점이고 클로즈업·엔딩 중이 아님).
-- 코인 연출(CoinFx)이 코인을 내 캐릭터로 모을지 정할 때 씀. 충격파에 잡히면(엔딩·정산) 바깥 엔딩 카메라라서 false
function CameraRig.followsMe(): boolean
	return view == "Interior" and not CameraRig.closeupActive() and State.aboard() and not State.caught() and not TitleScreen.active()
end

-- 선실 시점에서 카메라가 외창 유리 너머 선체 밖으로 나가지 않게 함. 기본 카메라는 불투명한 벽은 피하지만 반투명(0.25 넘게 투명)한
-- 파트는 그냥 지나가서, 창가에서 창을 등지면 카메라가 유리 밖으로 나감 (카메라가 멀수록 자주: Config.World.CameraZoom).
-- 기본 카메라가 자리를 정한 뒤(RenderPriority.Camera + 1) 내 머리에서 카메라 쪽으로 선실 안에 남는 가장 먼 곳으로 당김.
-- 보는 방향은 그대로라 기본 카메라의 다음 프레임(지금 카메라 방향을 이어받음)은 바뀌지 않음
local function keepInCabin()
	local camera = Workspace.CurrentCamera
	if not camera or camera.CameraType ~= Enum.CameraType.Custom or not CameraRig.followsMe() then
		return
	end
	local character = player.Character
	local rootPart = character and character:FindFirstChild("HumanoidRootPart")
	if not rootPart or not rootPart:IsA("BasePart") then
		return
	end
	local head = rootPart.Position + Vector3.new(0, 1.5, 0)
	local eye = camera.CFrame.Position
	if Cabin.contains(eye, -CABIN_WALL_GAP) or not Cabin.contains(head, 0) then
		return
	end
	local away = eye - head
	local length = away.Magnitude
	if length <= CABIN_NEAR then
		return
	end
	-- 머리에서 카메라 쪽으로 선실 안(벽에서 CABIN_WALL_GAP)에 남는 가장 먼 곳. 선실은 볼록해서 경계를 한 번만 지남
	local inside, outside = 0, 1
	for _ = 1, 10 do
		local middle = (inside + outside) / 2
		if Cabin.contains(head + away * middle, -CABIN_WALL_GAP) then
			inside = middle
		else
			outside = middle
		end
	end
	camera.CFrame = camera.CFrame.Rotation + head + away * math.max(inside, CABIN_NEAR / length)
end

-- 시작 화면이 끝나는 순간(화면이 다 어두워졌을 때): 카메라를 내 캐릭터 뒤에 두고 기본 카메라로 돌려줌.
-- 기본 카메라는 지금 카메라가 보는 방향을 이어받으므로, 캐릭터가 보는 쪽(발사장이면 엘리베이터)을 뒤에서 살짝 내려다보게 둠.
-- 판 도중에 들어와 타 있으면(관전) 이어서 아래 선실 시점 코드가 맡음
local function releaseTitle(camera: Camera)
	lockMovement(false)
	blockReset(false) -- 아직 타 있으면 이어서 아래 선실 시점 코드가 다시 막음
	camera.CameraType = Enum.CameraType.Custom
	camera.FieldOfView = FIELD_OF_VIEW
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local rootPart = character and character:FindFirstChild("HumanoidRootPart")
	if character and humanoid and rootPart and rootPart:IsA("BasePart") and character:IsDescendantOf(Workspace) then
		local look = rootPart.CFrame.LookVector
		local flat = Vector3.new(look.X, 0, look.Z)
		flat = if flat.Magnitude > 0.01 then flat.Unit else Vector3.new(1, 0, 0)
		local head = rootPart.Position + Vector3.new(0, 1.5, 0)
		local direction = flat * math.cos(RELEASE_PITCH) - Vector3.new(0, math.sin(RELEASE_PITCH), 0)
		camera.CFrame = CFrame.lookAt(head - direction * RELEASE_DISTANCE, head)
		camera.Focus = CFrame.new(head)
		camera.CameraSubject = humanoid
		subjectPending = false
	else
		-- 캐릭터가 아직 안 나타남: 나타나면 아래 발사장 코드가 따라가게 맞춤
		subjectPending = true
	end
end

function CameraRig.init()
	-- 발사장에서 1인칭까지 확대하면 마우스가 화면 가운데에 묶여 탑승 버튼을 누를 수 없으므로 막음 (최소 거리 6).
	-- 처음에는 기본 카메라가 W.CameraZoom 까지 물러나게 최소 거리를 그만큼 올려 두고, 따라가기 시작하면 6 으로 내림 (releaseZoom)
	pcall(function()
		player.CameraMinZoomDistance = math.max(W.CameraZoom, 6)
	end)
	lobbyMaxZoom = player.CameraMaxZoomDistance
	RunService:BindToRenderStep("RoflyCabinCamera", Enum.RenderPriority.Camera.Value + 1, keepInCabin)
	local _, root = Ui.screen("RoflyCamera", 11)
	-- 오른쪽 위 칸 줄의 둘째 (티켓 칸 아래, Ui.Side)
	viewButton = Ui.button(root, "ViewButton", Lang.t("시점: 선실"), 18, C.PanelLight, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -Ui.Side.Right, 0, Ui.Side.ViewTop),
		Size = UDim2.fromOffset(150, Ui.Side.ViewHeight),
		BackgroundTransparency = 0.15,
		Visible = false,
	})
	Ui.stroke(viewButton, C.Line, 2, 0)
	-- 카메라 그림이 있으면(UiIcons, Nick 12-09) 글자 왼쪽에. 글자는 그림 몫을 뺀 칸에 맞춤 (영어 'View: Outside')
	if UiIcons.beside(viewButton, "View", 26, 5) then
		local function fit()
			viewButton.TextSize = Ui.fitText(viewButton.Text, 18, 11, 150 - 26 - 5 - 10)
		end
		viewButton:GetPropertyChangedSignal("Text"):Connect(fit)
		fit()
	end
	viewButton.Activated:Connect(function()
		view = if view == "Interior" then "Exterior" else "Interior"
		viewButton.Text = if view == "Interior" then Lang.t("시점: 선실") else Lang.t("시점: 바깥")
		closeupUntil = 0
		State.emit("Sound", "Press")
	end)

	State.on("Phase", function(phase: string)
		if phase == "Countdown" then
			-- 카운트다운 시작: 선장 클로즈업
			CameraRig.closeup(State.number("CaptainSeat"), Config.Captain.CloseupSeconds)
		elseif phase == "Build" or phase == "Join" then
			-- 새 판: 선실 시점으로 되돌리고, 지난 판의 클로즈업이 남아 있으면 지움
			view = "Interior"
			viewButton.Text = Lang.t("시점: 선실")
			closeupUntil = 0
		end
	end)
	State.on("Launched", function()
		CameraRig.addShake(1.2)
	end)
	State.on("ItemUsed", function(info: any)
		if type(info) == "table" and type(info.seat) == "number" then
			CameraRig.closeup(info.seat, Config.Rescue.CloseupSeconds)
			CameraRig.addShake(0.8)
		end
	end)
	State.on("MissionFx", function(rate: number)
		if rate >= Config.Mission.ComboRule then
			CameraRig.addShake(0.35)
		end
	end)
	State.on("FlightEnd", function(info: any)
		if type(info) == "table" and not info.escaped then
			-- 탄 사람은 엔딩 카메라로 바뀌는 순간 살짝만 (로켓이 터지는 순간 크게: EndingBlast)
			CameraRig.addShake(if State.aboard() then 0.6 else 1.5)
		end
	end)
	State.on("EndingBlast", function()
		CameraRig.addShake(ENDING_SHAKE)
	end)
	-- 충격파가 로켓을 집어삼키며 큰 부품이 뜯겨 나가는 순간 (Breakup.luau)
	State.on("EndingCrack", function(strength: any)
		if type(strength) == "number" then
			CameraRig.addShake(strength)
		end
	end)
end

-- 흔들림: 발사·미션 성공·위기 때 크게, 비행 중에는 엔진 떨림만 약하게, 대기권에서는 마찰 열만큼.
-- 돌려줌: 연출 카메라에 곱할 회전·이동, 기본 카메라에 줄 이동(Humanoid.CameraOffset)
local function shakeAmount(dt: number, clock: number): (CFrame, Vector3)
	shake = math.max(0, shake - dt * 1.6)
	local rumble = 0
	if State.flying() then
		rumble = if State.flag("Crisis") then 0.3 else 0.1
	end
	-- 엔딩에서 충격파가 로켓을 집어삼키는 동안 갈수록 크게 떨림 (터지는 순간의 큰 흔들림 전까지)
	rumble = math.max(rumble, Ending.rumble())
	local strength = shake * shake + rumble * rumble
	local turn = CFrame.new()
	local offset = Vector3.zero
	if strength > 0.0001 then
		local t = clock * 19
		local pitch = math.noise(t, 1.7) * 0.05 * strength
		local yaw = math.noise(t, 9.2) * 0.05 * strength
		local roll = math.noise(t, 21.4) * 0.03 * strength
		turn = CFrame.Angles(pitch, yaw, roll)
		offset = Vector3.new(yaw, pitch, 0) * OFFSET_SHAKE
	end
	-- 대기권 마찰 흔들림: 뜨거울수록 크게 (선실·바깥 시점 모두). 대기권을 벗어나면 멈춤.
	local heat = State.heat
	if heat > 0.001 then
		local t = clock * 23
		local angle = math.rad(Config.Atmosphere.ShakeDeg) * heat
		local move = Config.Atmosphere.ShakeStuds * heat
		local mx, my = math.noise(t, 31.7) * 2 * move, math.noise(t, 47.3) * 2 * move
		local ax, ay = math.noise(t, 5.3) * 2 * angle, math.noise(t, 13.9) * 2 * angle
		turn = turn * CFrame.new(mx, my, 0) * CFrame.Angles(ax, ay, math.noise(t, 61.1) * angle)
		offset += Vector3.new(mx + ay * OFFSET_SHAKE, my + ax * OFFSET_SHAKE, 0)
	end
	return turn, offset
end

function CameraRig.update(dt: number)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	releaseZoom(camera, dt)
	-- 시작 화면: 로켓 바깥을 도는 카메라 (조작 잠금, 시점 버튼·내 테두리 없음). 끝나는 프레임에 기본 카메라로 돌려줌
	local titleView = TitleScreen.camera(os.clock())
	if titleView then
		titleHeld = true
		viewButton.Visible = false
		updateHighlight(false)
		clearOffset()
		lockMovement(true)
		blockReset(State.aboard()) -- 판 도중에 들어와 관전 중이면 시작 화면 동안에도 초기화 막음 (선실 밖으로 리스폰되지 않게)
		if camera.CameraType ~= Enum.CameraType.Scriptable then
			camera.CameraType = Enum.CameraType.Scriptable
		end
		camera.CFrame = titleView
		camera.Focus = CFrame.new(0, Config.Title.LookY, 0)
		camera.FieldOfView = FIELD_OF_VIEW
		return
	elseif titleHeld then
		titleHeld = false
		releaseTitle(camera)
	end
	local aboard = State.aboard()
	-- 엔딩·정산(충격파에 잡힌 판): 로켓이 터졌으므로 엔딩 카메라에 고정. 시점 버튼 없음.
	-- 내 테두리는 바깥 엔딩 카메라에서는 없고, 카메라가 떠가는 나에게 다가가면 다시 (여러 사람 사이에서 나를 찾게)
	local ending = aboard and State.caught()
	local clock = os.clock()
	local endTarget, endFocus, nearness = CFrame.identity, ROCKET_CENTER, 0
	if ending then
		endTarget, endFocus, nearness = endingView(camera, clock, dt)
	else
		shiftWeight = 0
		swoopTurn = nil
	end
	viewButton.Visible = aboard and not ending
	updateHighlight(aboard and (not ending or nearness > 0.5))
	setCabinZoom(aboard)

	if not aboard then
		clearOffset()
		if managed then
			-- 판이 끝나면 서버가 캐릭터를 새로 만들어 발사장에 놓습니다. 새 캐릭터가 나타나기 전에 기본 카메라로
			-- 넘기면 따라갈 대상이 없어 빈 선실이나 선체 벽이 잠깐 보이므로, 나타날 때까지 발사장을 비춥니다.
			if not handover then
				handover = true
				handoverFrom = player.Character
				handoverStart = clock
				lockMovement(true)
			end
			local character = player.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			local rootPart = character and character:FindFirstChild("HumanoidRootPart")
			-- 새 캐릭터인지: 판 중의 캐릭터와 다르거나, 선실 밖(발사장)에 있으면 새 캐릭터로 봄
			local fresh = character ~= handoverFrom or (rootPart ~= nil and rootPart:IsA("BasePart") and not Cabin.contains(rootPart.Position, 2))
			local arrived = character ~= nil and humanoid ~= nil and fresh and character:IsDescendantOf(Workspace)
			local waited = clock - handoverStart
			if not arrived and waited < HANDOVER_MAX then
				-- 아바타를 불러오는 데 오래 걸려도 조작 잠금은 길게 끌지 않음
				if waited >= HANDOVER_LOCK then
					lockMovement(false)
					blockReset(false)
				end
				if camera.CameraType ~= Enum.CameraType.Scriptable then
					camera.CameraType = Enum.CameraType.Scriptable
				end
				camera.CFrame = padCFrame()
				camera.Focus = CFrame.new(padSpot())
				camera.FieldOfView = FIELD_OF_VIEW
				return
			end
			managed = false
			handover = false
			handoverFrom = nil
			lockMovement(false)
			blockReset(false)
			camera.CameraType = Enum.CameraType.Custom
			camera.FieldOfView = FIELD_OF_VIEW
			if arrived and humanoid then
				camera.CameraSubject = humanoid
			end
			-- 끝내 나타나지 않아 그냥 넘겼으면, 나중에 나타났을 때 카메라가 따라가게 표시해 둠
			subjectPending = not arrived
		elseif subjectPending then
			-- 엔진이 새 캐릭터로 카메라를 알아서 돌려 주는지는 문서에 없어서, 따라갈 대상이 비었거나 사라진 것이면 직접 맞춤
			local character = player.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if character and humanoid and character:IsDescendantOf(Workspace) then
				subjectPending = false
				local subject = camera.CameraSubject
				if subject == nil or not subject:IsDescendantOf(Workspace) then
					camera.CameraSubject = humanoid
				end
			end
		end
		return
	end
	subjectPending = false
	handover = false
	handoverFrom = nil
	managed = true
	blockReset(true)
	-- 관전자는 늘, 승무원은 내 미션 입력을 받는 동안과 엔딩·정산(바깥 카메라에 고정) 동안 걷기·점프를 잠금
	-- (넘기는 중에 풀렸다가 다음 판이 시작돼도 다시 맞춰짐)
	lockMovement(State.role() ~= "Crew" or State.missionInput or ending)

	local turn, offset = shakeAmount(dt, clock)
	local target: CFrame? = nil
	local focus = ROCKET_CENTER
	if ending then
		target, focus = endTarget, endFocus -- 남은 클로즈업은 다음 판(탑승·조립)이 시작될 때 지움
	elseif clock < closeupUntil then
		target, focus = closeupCFrame(closeupSeat)
	end
	if target == nil and view == "Exterior" then
		target = exteriorCFrame()
		focus = ROCKET_CENTER
	end

	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if target == nil then
		-- 선실 시점: 기본 카메라가 내 캐릭터를 따라감. 캐릭터가 새로 생기면 따라갈 대상을 다시 맞춤
		if camera.CameraType ~= Enum.CameraType.Custom then
			camera.CameraType = Enum.CameraType.Custom
		end
		if humanoid and camera.CameraSubject ~= humanoid then
			camera.CameraSubject = humanoid
		end
		camera.FieldOfView = FIELD_OF_VIEW
		-- 기본 카메라는 매 프레임 자기 방향을 다시 읽으므로 회전을 더하면 쌓임. 그래서 이동(CameraOffset)으로만 흔듦
		if humanoid then
			if offsetHumanoid ~= humanoid then
				clearOffset()
				offsetHumanoid = humanoid
			end
			humanoid.CameraOffset = offset
		end
		return
	end

	-- 연출 카메라 (바깥 시점·클로즈업)
	clearOffset()
	if camera.CameraType ~= Enum.CameraType.Scriptable then
		camera.CameraType = Enum.CameraType.Scriptable
	end
	if clock >= revealAt then -- 엔딩에서도 (터지면 우주로 떠가는 내 캐릭터를 비춤)
		revealAt = clock + 0.25
		revealCharacter()
	end
	camera.CFrame = (target :: CFrame) * turn
	-- 연출 카메라에서는 엔진이 초점(Focus)을 옮겨 주지 않음. 조명이 제대로 그려지게 비추는 곳(그 사람·로켓)으로 맞춤.
	camera.Focus = CFrame.new(focus)
	camera.FieldOfView = FIELD_OF_VIEW
end

return CameraRig
