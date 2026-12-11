-- 클라이언트 시작점 (StarterPlayerScripts > Client > Main)
-- ROFLY 데모 1: 화면 모듈들을 차례로 켜고, 매 프레임 갱신합니다.
-- 모듈 하나가 오류를 내도 나머지는 계속 돌도록 각각 따로 감쌉니다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))

-- 서버가 만든 신호 폴더와 상태 폴더가 올 때까지 기다림
ReplicatedStorage:WaitForChild(Net.FolderName)
ReplicatedStorage:WaitForChild(Net.StateName)

-- 화면 언어(내 Roblox 언어)를 먼저 정함: 모듈들이 처음 만드는 글자부터 내 언어로 (Locale·Lang)
local localeOk, localeError = pcall(function()
	(require :: any)(script.Parent:WaitForChild("Locale")).start()
end)
if not localeOk then
	warn("[ROFLY] 화면 언어 시작 실패: " .. tostring(localeError))
end

local State = require(script.Parent:WaitForChild("State"))

-- 매 프레임 이 순서로 update. Ending 은 CameraRig·Backdrop 보다 먼저 (로켓이 터지는 그 프레임에 흔들림과 마찰 열 빛 끄기가 바로 맞게).
-- Cosmos·AirScene(대기권 풍경)은 Backdrop 다음 (그 프레임의 배경 흐름 빠르기와 번개를 씀). AirSky(대기권 하늘 그림)는 CameraRig 다음·Backdrop 앞 (그 프레임 카메라 둘레에 덮개, 안개·시각 배율을 Backdrop 이 같은 프레임에 씀). AeroAura 도 Ending 다음 (로켓이 터지는 그 프레임에 원뿔 아우라를 끔)
local MODULE_NAMES = { "Sfx", "Hud", "EventBanner", "BuildUi", "CaptainAlert", "MissionUi", "BoosterMenu", "ShopUi", "CoinFx", "AirBreak", "Board", "PartsBoard", "GachaUi", "MyParts", "Ending", "Drift", "CameraRig", "Planet", "PlanetSlot", "AirSky", "Backdrop", "AirScene", "Cosmos", "Exhaust", "AeroAura", "FeverFx", "HaloFx", "FeverAura", "PlanetMood", "DebugPanel" }

type Entry = { name: string, module: any, warned: boolean }
local entries: { Entry } = {}
-- 화면 이펙트 (Nick 12-10): 이펙트 도구 Fx 는 맨 앞 (다른 화면이 시작할 때 Fx 층을 쓸 수 있게), 순간 연출 MomentFx 는 맨 뒤
table.insert(MODULE_NAMES, 1, "Fx")
table.insert(MODULE_NAMES, "MomentFx")

State.init()
-- 시작 화면(TitleScreen, Nick 12-09)은 맨 앞: 다른 화면보다 먼저 뜨고, CameraRig 가 같은 프레임에 시작 화면이 떠 있는지 봄
table.insert(MODULE_NAMES, 1, "TitleScreen")
-- 선장 단상의 문·울타리·이름판 (DaisFx, Nick 12-10). 줄을 따로 두어 위 목록 줄을 고치는 다른 작업과 겹치지 않게
table.insert(MODULE_NAMES, "DaisFx")
-- 대류권 돌파 보상 6종 무료 뽑기 슬롯 (AirGacha, Nick 12-11). 줄을 따로 두어 다른 작업과 겹치지 않게
table.insert(MODULE_NAMES, "AirGacha")
-- 커뮤니티 가입 보상 게시판 (CommunityBoard, Nick 12-11). 줄을 따로 두어 다른 작업과 겹치지 않게
table.insert(MODULE_NAMES, "CommunityBoard")
for _, name in ipairs(MODULE_NAMES) do
	local ok, result = pcall(function()
		local module = (require :: any)(script.Parent:WaitForChild(name))
		module.init()
		return module
	end)
	if ok then
		table.insert(entries, { name = name, module = result, warned = false })
	else
		warn(string.format("[ROFLY] 화면 모듈 %s 시작 실패: %s", name, tostring(result)))
	end
end

-- 휴대폰은 가로 화면으로 (세로로 들면 화면 요소가 아주 작아짐)
task.spawn(function()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	pcall(function()
		(playerGui :: PlayerGui).ScreenOrientation = Enum.ScreenOrientation.LandscapeSensor
	end)
end)

-- 내 화면 오른쪽 위와 겹치는 기본 UI(플레이어 목록 등)를 끔. 채팅은 그대로 둠.
task.spawn(function()
	local hidden = { Enum.CoreGuiType.PlayerList, Enum.CoreGuiType.Backpack, Enum.CoreGuiType.Health, Enum.CoreGuiType.EmotesMenu }
	for _, coreType in ipairs(hidden) do
		for _ = 1, 6 do
			local ok = pcall(function()
				StarterGui:SetCoreGuiEnabled(coreType, false)
			end)
			if ok then
				break
			end
			task.wait(0.5)
		end
	end
end)

RunService.RenderStepped:Connect(function(dt: number)
	State.update(dt)
	for _, entry in ipairs(entries) do
		local update = entry.module.update
		if update then
			local ok, message = pcall(update, dt)
			if not ok and not entry.warned then
				entry.warned = true
				warn(string.format("[ROFLY] 화면 모듈 %s 오류: %s", entry.name, tostring(message)))
			end
		end
	end
end)

print("[ROFLY] 데모 1 클라이언트 시작")
