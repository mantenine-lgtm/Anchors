-- 배경 연출. 로켓은 제자리에 있고 배경이 움직여서 날아가는 것처럼 보입니다.
-- 선실 외창 너머로 보이는 것과 바깥 시점에서 보이는 것은 모두 같은 물체입니다(시점마다 따로 두지 않음).
--  · 발사 행성과 발사장은 Planet.luau 가 움직임. 고향 하늘(1단계) 빛은 판마다 바뀌는 행성의 하늘(Planets.luau)
--  · 충격파: 아래에서 올라오는 빛나는 판. 도달 예상 시간이 줄수록 가까이 옴. 잡힌 뒤(엔딩·정산)에는 로켓 꼬리 높이에 머묾
--  · 대기권(100 km까지): 마찰로 코와 외창 바깥면이 빨갛게 달아오름(빠를수록 셈). 화면 흔들림은 CameraRig
--  · 별빛 줄기: 대기권을 벗어난 뒤에만, 속도가 빠를수록 빠르게 아래로 흐름 (발사 전에는 천천히 떠오르는 불티)
--  · 하늘: 스테이지마다 빛과 안개 색이 바뀜, 폭풍 구름층에서는 번개. 우주에서는 구역마다 빛깔이 조금씩 다르고
--    안정권(폭발권 밖 근처)에 다가가면 새벽빛으로 바뀜 (SpaceZones.luau. 창밖 풍경은 Cosmos.luau).
--    대기권의 하늘 그림(행성·단계마다 다른 하늘 상자 그림)은 AirSky.luau, 그 앞에서 흐르는 구름·부스러기·번개 줄기·오로라는
--    AirScene.luau (여기의 구름 공은 AirScene 을 끈 때만 보임)
--  · 위기: 경보등이 깜박이고 화면이 붉어짐
--  · 엔진 불꽃과 추진운은 Exhaust.luau
-- 전부 내 화면에서만 바꾸는 것이라 다른 사람에게 영향이 없습니다.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Planets = require(Shared:WaitForChild("Planets"))
local Route = require(Shared:WaitForChild("Route"))
local SpaceZones = require(Shared:WaitForChild("SpaceZones"))

local Ending = require(script.Parent:WaitForChild("Ending"))
local State = require(script.Parent:WaitForChild("State"))

local Backdrop = {}

-- 지금 배경이 아래로 흐르는 빠르기(스터드/초, 별빛 줄기 기준). 우주 풍경(Cosmos)의 떠내려가는 물체가 같은 값을 씀
Backdrop.flow = 0
-- 대기권 하늘 그림(AirSky)이 씌워졌을 때 AirSky 가 바꾸는 값 (그 밖에는 1, 1, 0):
-- 대기 안개(Atmosphere) Haze·Density 배율 (안개가 그림을 덮지 않게), 시각을 낮으로 당기는 정도 0~1
-- (하늘 상자는 해가 지면 어두워지므로 저녁·밤 시각을 Config.AirSky.ClockMax 로)
Backdrop.airHaze = 1
Backdrop.airDensity = 1
Backdrop.airClock = 0
-- 대기권 풍경(AirScene)이 구름을 그리면 true: 여기의 예전 구름 공은 안 보임
Backdrop.cloudsOff = false
-- 폭풍 구름층에서 번개가 친 횟수. AirScene 이 이 값이 오르는 순간 구름 속 번쩍임과 번개 줄기를 그림
Backdrop.strikes = 0

local W = Config.World
local random = Random.new()

-- 별빛 줄기: 로켓을 빙 두른 한 무리. 외창 너머로 보이는 줄기도 바깥 시점에서 보이는 줄기도 같은 것입니다.
-- 고르게 퍼져 있어서 외창 너머로는 한 번에 8개쯤 보입니다(예전 앞쪽 무리는 20개쯤).
local STREAK_COUNT = 300
local EMBER_COUNT = 70 -- 발사 전 불티로는 이 개수만 씀
local STREAK_TOP = 380
local STREAK_BOTTOM = -160
local STREAK_RADIUS_MIN = 60 -- 선실 카메라(선체 뒤쪽 바깥)보다 바깥에서만 흐름
local STREAK_RADIUS_MAX = 220
local STREAK_CLEARANCE = 15 -- 바깥 시점 카메라 바로 옆으로는 지나가지 않음
local CLOUD_COUNT = 9

-- 마찰 열: 원래 부품 위에 살짝 큰 빛나는 껍데기를 씌워 달아오르게 보임.
-- 부위별 열 비율(0~1, 코 끝이 가장 뜨거움)은 선체 파트의 숫자 속성 Heat (server/RocketShell.luau 가 붙임)
local HEAT_GLOW_ALPHA = 0.9 -- 가장 뜨거울 때 껍데기의 진하기
-- 외창 바깥면 (선실에서 외창 너머가 붉게 보이는 정도). 외창이 보이지 않는 벽이 된 뒤(Nick 12-09 "밖이 잘 안보임") 창밖이 비쳐 보이게 0.45 → 0.3
local HEAT_PANE_ALPHA = 0.3
local HEAT_PANE_DEPTH = 0.1 -- 외창 바깥면 두께: 얇아야 비스듬히 볼 때 옆면이 세로줄로 안 보임
local HEAT_PANE_SEED = 0.5 -- 외창 바깥면 깜빡임 자리: 모든 판이 같이 깜빡여 한 장처럼 보임 (판마다 다르면 칸칸이 얼룩져 각져 보임)
local HEAT_DIM = Color3.fromRGB(150, 26, 8)
local HEAT_RED = Color3.fromRGB(255, 72, 24)
local HEAT_HOT = Color3.fromRGB(255, 168, 70)

type Sky = {
	ClockTime: number,
	Brightness: number,
	Ambient: Color3,
	Outdoor: Color3,
	Density: number,
	Haze: number,
	Color: Color3,
	Decay: Color3, -- 해에서 먼 쪽 하늘빛. Atmosphere.Glare 가 0 보다 커야 보임 (지금은 0 이라 Color 만 보임)
	Streak: Color3,
	Clouds: number, -- 구름이 보이는 정도 (0~1)
}

-- 스테이지별 하늘. 5번째부터는 우주.
-- Density(안개 짙기)가 높으면 빛줄기·구름과 충격파가 흐려지므로 너무 올리지 않습니다.
-- Ambient 는 하늘이 가린 곳(선실 안), Outdoor 는 바깥의 빛입니다. 선실이 바깥보다 어둡게 Ambient 는 Outdoor 의 38% 쯤
-- (행성 하늘도 같음. 바깥이 아주 어두운 단계는 가장 밝은 색 성분이 40 이 되게 해서 선실이 너무 어둡지 않게)
local SKIES: { Sky } = {
	{ -- 붕괴하는 고향 행성: 노을빛 먼지
		ClockTime = 17.6, Brightness = 2, Ambient = Color3.fromRGB(52, 48, 46), Outdoor = Color3.fromRGB(138, 126, 120),
		Density = 0.3, Haze = 2.2, Color = Color3.fromRGB(230, 150, 110), Decay = Color3.fromRGB(120, 60, 40),
		Streak = Color3.fromRGB(255, 240, 205), Clouds = 0.25,
	},
	{ -- 폭풍 구름층: 어둡고 푸른 구름
		ClockTime = 18.4, Brightness = 1, Ambient = Color3.fromRGB(30, 32, 40), Outdoor = Color3.fromRGB(70, 74, 92),
		Density = 0.38, Haze = 2.8, Color = Color3.fromRGB(90, 96, 116), Decay = Color3.fromRGB(40, 44, 60),
		Streak = Color3.fromRGB(205, 225, 255), Clouds = 1,
	},
	{ -- 화산재 하늘: 붉은 재
		ClockTime = 18.7, Brightness = 1.2, Ambient = Color3.fromRGB(40, 27, 24), Outdoor = Color3.fromRGB(106, 70, 62),
		Density = 0.34, Haze = 2.6, Color = Color3.fromRGB(150, 80, 60), Decay = Color3.fromRGB(70, 30, 24),
		Streak = Color3.fromRGB(255, 205, 150), Clouds = 0.7,
	},
	{ -- 오로라 하늘
		ClockTime = 21, Brightness = 0.9, Ambient = Color3.fromRGB(21, 35, 40), Outdoor = Color3.fromRGB(48, 80, 92),
		Density = 0.2, Haze = 0.6, Color = Color3.fromRGB(70, 160, 150), Decay = Color3.fromRGB(30, 60, 90),
		Streak = Color3.fromRGB(200, 255, 230), Clouds = 0,
	},
	{ -- 우주
		ClockTime = 0, Brightness = 0.7, Ambient = Color3.fromRGB(26, 27, 40), Outdoor = Color3.fromRGB(36, 38, 56),
		Density = 0.02, Haze = 0, Color = Color3.fromRGB(20, 22, 40), Decay = Color3.fromRGB(10, 10, 20),
		Streak = Color3.fromRGB(215, 235, 255), Clouds = 0,
	},
}

local container: Folder

local wave: Part
-- 멀리 있을 때의 충격파 높이: 바깥 시점 화면 아래 끝보다 낮아서 안 보임. 다가오면(도달 30초 이내) 올라와 보이기 시작
local WAVE_FAR_Y = -1150
local waveY = WAVE_FAR_Y
local WAVE_COLOR = Color3.fromRGB(255, 96, 40)
-- 충격파 밀어내기 (Config.Push): 로켓 밑에서 하늘색 빛 원판이 충격파 쪽으로 퍼지며 내려가고, 충격파 면이 하늘색으로 번쩍이며
-- 평소보다 빨리 아래로 물러남 (도달 예상이 늘어 목표 높이가 내려감). 원판 하나를 돌려 씀
local PUSH_COLOR = Color3.fromRGB(90, 230, 255)
local PUSH_RING_TIME = 0.6 -- 빛 원판이 퍼지며 내려가는 시간(초)
local PUSH_RING_DROP = 220 -- 그동안 내려가는 높이(스터드)
local PUSH_FLASH_TIME = 0.8 -- 충격파 면이 하늘색으로 번쩍였다 돌아오는 시간(초)
local PUSH_FOLLOW_TIME = 1.2 -- 충격파 면이 빨리 물러나는 시간(초)
local pushRing: Part
local pushAt = -100 -- 밀어낸 시각 (os.clock)
local pushFromY = 0 -- 빛 원판이 떠나는 높이

type Streak = {
	part: Part,
	radius: number,
	angle: number,
	y: number,
	speedScale: number,
	width: number,
	-- 마지막으로 부품에 넣은 값 (바뀔 때만 다시 넣어 매 프레임 일을 줄임)
	length: number,
	color: Color3?,
	transparency: number,
}
local streaks: { Streak } = {}
-- 줄기가 보이는 정도(0~1)와 지금 그리는 종류: "ember" 발사 전 불티 | "star" 대기권 밖 별빛 | "none" 숨김(대기권 안)
-- 종류가 바뀌면 지금 것을 먼저 흐리게 지우고 바꿈
local streakShown = 1
local streakMode = "ember"
local streaksHidden = false
type Glow = { part: Part, weight: number, alpha: number, seed: number? } -- seed: 깜빡임 자리 (없으면 껍데기마다 다름)
local glows: { Glow } = {}
local heatLight: PointLight? = nil
local glowShown = false
type Cloud = { part: Part, radius: number, angle: number, y: number, size: number }
local clouds: { Cloud } = {}

local atmosphere: Atmosphere
local correction: ColorCorrectionEffect
local sky: Sky = table.clone(SKIES[1])
local boostUntil = 0
local nextLightning = 0
local lightningUntil = 0
local caughtAt = 0
local alarmParts: { BasePart } = {}
local alarmOn = false
local lamps: { PointLight } = {}

-- ------------------------------------------------------------ 만들기
local function localPart(name: string, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function buildWave()
	wave = localPart("Shockwave", container)
	wave.Shape = Enum.PartType.Cylinder
	wave.Material = Enum.Material.Neon
	wave.Color = WAVE_COLOR
	wave.Transparency = 1
	wave.Size = Vector3.new(6, 2040, 2040)
	wave.CFrame = CFrame.new(0, waveY, 0) * CFrame.Angles(0, 0, math.rad(90))
	pushRing = localPart("ShockPush", container)
	pushRing.Shape = Enum.PartType.Cylinder
	pushRing.Material = Enum.Material.Neon
	pushRing.Color = PUSH_COLOR
	pushRing.Transparency = 1
	pushRing.Size = Vector3.new(2, 100, 100)
	pushRing.CFrame = CFrame.new(0, WAVE_FAR_Y, 0) * CFrame.Angles(0, 0, math.rad(90))
end

-- 로켓 둘레에 놓일 방향(각도)을 뽑음. 구름 공이나 빛줄기가 바깥 시점 카메라를 덮으면 화면이 갑자기
-- 가려졌다 걷히므로, 카메라에서 clearance 안으로 오는 자리는 다시 뽑습니다.
local function aroundAngle(radius: number, clearance: number): number
	local cameraX, cameraZ = W.OutsideCamera[1], W.OutsideCamera[3]
	local angle = random:NextNumber() * math.pi * 2
	for _ = 1, 12 do
		local dx = math.sin(angle) * radius - cameraX
		local dz = math.cos(angle) * radius - cameraZ
		if math.sqrt(dx * dx + dz * dz) > clearance then
			break
		end
		angle = random:NextNumber() * math.pi * 2
	end
	return angle
end

local function cloudAngle(radius: number, size: number): number
	return aroundAngle(radius, size / 2 + 20)
end

local function buildStreaks()
	for i = 1, STREAK_COUNT do
		local part = localPart("Streak", container)
		part.Material = Enum.Material.Neon
		local width = 0.45 + random:NextNumber() * 0.4
		part.Size = Vector3.new(width, 4, width)
		local radius = STREAK_RADIUS_MIN + random:NextNumber() * (STREAK_RADIUS_MAX - STREAK_RADIUS_MIN)
		local streak: Streak = {
			part = part,
			radius = radius,
			angle = aroundAngle(radius, STREAK_CLEARANCE),
			y = STREAK_BOTTOM + random:NextNumber() * (STREAK_TOP - STREAK_BOTTOM),
			speedScale = 0.7 + random:NextNumber() * 0.6,
			width = width,
			length = 4,
			color = nil,
			transparency = 0,
		}
		streaks[i] = streak
	end
	for i = 1, CLOUD_COUNT do
		local part = localPart("Cloud", container)
		part.Shape = Enum.PartType.Ball
		part.Material = Enum.Material.SmoothPlastic
		part.Transparency = 1
		local size = 90 + random:NextNumber() * 110
		part.Size = Vector3.new(size, size, size)
		local radius = 190 + random:NextNumber() * 260
		local cloud: Cloud = {
			part = part,
			radius = radius,
			angle = cloudAngle(radius, size),
			y = STREAK_BOTTOM + random:NextNumber() * (STREAK_TOP - STREAK_BOTTOM),
			size = size,
		}
		clouds[i] = cloud
	end
end

local function findRocketParts()
	local rofly = Workspace:WaitForChild("Rofly")
	local rocket = rofly:WaitForChild("Rocket")
	rocket:WaitForChild("NoseTip", 10)
	local walls = rocket:WaitForChild("Walls", 10)
	for _, item in ipairs(rocket:GetChildren()) do
		if item:IsA("BasePart") and item.Name == "AlarmLight" then
			table.insert(alarmParts, item)
		elseif item:IsA("BasePart") and item.Name == "Lamp" then
			local light = item:FindFirstChildOfClass("PointLight")
			if light then
				table.insert(lamps, light)
			end
		end
	end
	-- 마찰 열 껍데기: Heat 속성이 있는 선체 파트마다 같은 모양(쐐기는 쐐기)으로 조금 크게
	for _, item in ipairs(rocket:GetDescendants()) do
		local weight = item:GetAttribute("Heat")
		if not item:IsA("BasePart") or type(weight) ~= "number" then
			continue
		end
		local glow: BasePart
		if item:IsA("Part") then
			local shell = localPart("HeatGlow", container)
			shell.Shape = item.Shape
			shell.Size = item.Size + (if item.Shape == Enum.PartType.Cylinder then Vector3.new(0.2, 0.8, 0.8) else Vector3.new(0.8, 0.8, 0.8))
			glow = shell
		else
			glow = Instance.new(item.ClassName) :: BasePart
			glow.Name = "HeatGlow"
			glow.Anchored = true
			glow.CanCollide = false
			glow.CanQuery = false
			glow.CanTouch = false
			glow.CastShadow = false
			glow.Size = item.Size + Vector3.new(0.8, 0.8, 0.8)
			glow.Parent = container
		end
		glow.Material = Enum.Material.Neon
		glow.Transparency = 1
		glow.CFrame = item.CFrame
		table.insert(glows, { part = glow, weight = math.clamp(weight, 0, 1), alpha = HEAT_GLOW_ALPHA })
		if item.Name == "NoseTip" and heatLight == nil then
			local light = Instance.new("PointLight")
			light.Range = 45
			light.Brightness = 0
			light.Shadows = false
			light.Parent = glow
			heatLight = light
		end
	end
	-- 외창 바깥면: 외창(보이지 않는 벽 Window)마다 선체 바깥면 바로 밖에 빛나는 판 (선실에서는 외창 너머가 붉게, 바깥에서는 외창이 달아올라 보임).
	-- 판끼리 겹치면 겹친 곳이 진한 세로줄이 되어 각져 보이므로 (Nick 12-09 "유리창 각져보여서"), 너비는 이웃 판과 모서리가 딱 맞게
	-- (외창 둘레를 감싸는 정다각형의 한 변), 두께는 얇게, 깜빡임은 모두 같이 (HEAT_PANE_SEED) 해서 한 장처럼 보이게
	if walls then
		local panelRadius = (W.CabinRadius + W.HullRadius) / 2
		local paneRadius = W.HullRadius + 0.5
		local paneWidth = 2 * paneRadius * math.tan(math.pi / W.WallSegments)
		for _, panel in ipairs(walls:GetChildren()) do
			if panel:IsA("BasePart") and panel.Name == "Window" then
				local pane = localPart("HeatPane", container)
				pane.Material = Enum.Material.Neon
				pane.Transparency = 1
				pane.Size = Vector3.new(paneWidth, W.WindowTopY - W.WindowBottomY + 2, HEAT_PANE_DEPTH)
				-- 벽판의 앞(+Z)이 바깥쪽
				pane.CFrame = panel.CFrame * CFrame.new(0, 0, paneRadius - panelRadius)
				table.insert(glows, { part = pane, weight = 1, alpha = HEAT_PANE_ALPHA, seed = HEAT_PANE_SEED })
			end
		end
	end
end

-- ------------------------------------------------------------ 하늘
local function lerpNumber(a: number, b: number, t: number): number
	return a + (b - a) * t
end

-- 고향 하늘(1단계): 이번 판 행성의 하늘
local function homeSky(): Sky
	return Planets.get(State.text("Planet")).Sky
end

-- 우주 하늘(5번째): 구역마다 빛깔이 조금씩 다르고, 안정권에 다가갈수록 새벽빛이 섞임 (값은 SpaceZones.luau).
-- 탈출한 판의 정산에서는 새벽빛 그대로. 매 프레임 같은 표를 고쳐 씀
type Tint = { Brightness: number, Ambient: Color3, Outdoor: Color3, Color: Color3, Streak: Color3 }
local function toTint(tint: SpaceZones.Tint): Tint
	local function color(c: { number }): Color3
		return Color3.fromRGB(c[1], c[2], c[3])
	end
	return { Brightness = tint.Brightness, Ambient = color(tint.Ambient), Outdoor = color(tint.Outdoor), Color = color(tint.Color), Streak = color(tint.Streak) }
end
local zoneTints: { Tint } = {}
for i, zone in ipairs(SpaceZones.zones()) do
	zoneTints[i] = toTint(zone.Tint)
end
local safeTint = toTint(SpaceZones.safeTint())
local spaceSky: Sky = table.clone(SKIES[#SKIES])

local function spaceSkyAt(km: number): Sky
	local tint = zoneTints[math.max(SpaceZones.zoneIndex(km), 1)]
	local glow = if State.flag("Escaped") then 1 else SpaceZones.safeGlow(km, State.rules().EscapeKm)
	spaceSky.Brightness = lerpNumber(tint.Brightness, safeTint.Brightness, glow)
	spaceSky.Ambient = tint.Ambient:Lerp(safeTint.Ambient, glow)
	spaceSky.Outdoor = tint.Outdoor:Lerp(safeTint.Outdoor, glow)
	spaceSky.Color = tint.Color:Lerp(safeTint.Color, glow)
	spaceSky.Streak = tint.Streak:Lerp(safeTint.Streak, glow)
	return spaceSky
end

local function blendSky(target: Sky, t: number)
	-- 시각은 24시간이 한 바퀴이므로 가까운 쪽으로 돌려 섞음 (21시에서 0시로 갈 때 낮을 거치지 않게)
	local hours = (target.ClockTime - sky.ClockTime + 12) % 24 - 12
	sky.ClockTime = (sky.ClockTime + hours * t) % 24
	sky.Brightness = lerpNumber(sky.Brightness, target.Brightness, t)
	sky.Ambient = sky.Ambient:Lerp(target.Ambient, t)
	sky.Outdoor = sky.Outdoor:Lerp(target.Outdoor, t)
	sky.Density = lerpNumber(sky.Density, target.Density, t)
	sky.Haze = lerpNumber(sky.Haze, target.Haze, t)
	sky.Color = sky.Color:Lerp(target.Color, t)
	sky.Decay = sky.Decay:Lerp(target.Decay, t)
	sky.Streak = sky.Streak:Lerp(target.Streak, t)
	sky.Clouds = lerpNumber(sky.Clouds, target.Clouds, t)
end

-- 하늘 그림이 씌워졌을 때 시각: 낮 범위(Config.AirSky.ClockMin~ClockMax) 밖이면 ClockMax 로 Backdrop.airClock 만큼 당김
-- (가까운 쪽으로 돌려 섞음)
local function airClock(clock: number): number
	local w = math.clamp(Backdrop.airClock, 0, 1)
	if w <= 0 then
		return clock
	end
	local limits = Config.AirSky
	if clock >= limits.ClockMin and clock <= limits.ClockMax then
		return clock
	end
	local hours = (limits.ClockMax - clock + 12) % 24 - 12
	return (clock + hours * w) % 24
end

local function applySky(flashBoost: number, crisisPulse: number)
	Lighting.ClockTime = airClock(sky.ClockTime)
	Lighting.Brightness = sky.Brightness + flashBoost * 3
	Lighting.Ambient = sky.Ambient
	Lighting.OutdoorAmbient = sky.Outdoor
	atmosphere.Density = sky.Density * Backdrop.airDensity
	atmosphere.Haze = sky.Haze * Backdrop.airHaze
	atmosphere.Color = sky.Color
	atmosphere.Decay = sky.Decay
	correction.Brightness = flashBoost * 0.25
	correction.TintColor = Color3.new(1, 1 - 0.3 * crisisPulse, 1 - 0.34 * crisisPulse)
end

local function heatColor(h: number): Color3
	if h < 0.5 then
		return HEAT_DIM:Lerp(HEAT_RED, h * 2)
	end
	return HEAT_RED:Lerp(HEAT_HOT, math.min(1, (h - 0.5) * 2))
end

-- 마찰 열(0~1)만큼 껍데기와 외창 바깥면을 달아오르게 함. 식으면 숨김.
local function applyHeat(heat: number, clock: number)
	if heat < 0.01 then
		if glowShown then
			glowShown = false
			for _, glow in ipairs(glows) do
				glow.part.Transparency = 1
			end
			if heatLight then
				heatLight.Brightness = 0
			end
		end
		return
	end
	glowShown = true
	for i, glow in ipairs(glows) do
		local h = heat * glow.weight
		local flicker = 0.88 + 0.12 * math.noise(clock * 6, glow.seed or i * 1.37)
		glow.part.Color = heatColor(h)
		glow.part.Transparency = 1 - glow.alpha * math.clamp(h * 1.15, 0, 1) * flicker
	end
	if heatLight then
		heatLight.Color = heatColor(heat)
		heatLight.Brightness = 4 * heat
	end
end

local function setAlarm(on: boolean)
	if alarmOn == on then
		return
	end
	alarmOn = on
	for _, part in ipairs(alarmParts) do
		part.Material = if on then Enum.Material.Neon else Enum.Material.SmoothPlastic
		part.Color = if on then Color3.fromRGB(255, 50, 40) else Color3.fromRGB(90, 20, 20)
	end
	for _, light in ipairs(lamps) do
		light.Color = if on then Color3.fromRGB(255, 120, 110) else Color3.fromRGB(225, 232, 255)
	end
end

-- ------------------------------------------------------------ 매 프레임
function Backdrop.init()
	container = Instance.new("Folder")
	container.Name = "RoflyBackdrop"
	container.Parent = Workspace

	local existing = Lighting:FindFirstChildOfClass("Atmosphere")
	if existing then
		atmosphere = existing
	else
		atmosphere = Instance.new("Atmosphere")
		atmosphere.Parent = Lighting
	end
	atmosphere.Glare = 0
	atmosphere.Offset = 0.2
	correction = Instance.new("ColorCorrectionEffect")
	correction.Name = "RoflyTint"
	correction.Parent = Lighting
	-- 기본 맵에 들어 있는 흐림 효과는 선실 화면을 뿌옇게 만들어서 끔
	for _, effect in ipairs(Lighting:GetChildren()) do
		if effect:IsA("DepthOfFieldEffect") then
			effect.Enabled = false
		end
	end

	sky = table.clone(homeSky())
	buildWave()
	buildStreaks()
	task.spawn(findRocketParts)

	State.on("MissionFx", function(rate: number)
		if rate >= Config.Mission.ComboRule then
			boostUntil = os.clock() + 0.9
		end
	end)
	State.on("FlightEnd", function(info: any)
		if type(info) == "table" and not info.escaped then
			caughtAt = os.clock()
		end
	end)
	State.on("MissionResult", function(info: any)
		if type(info) == "table" and type(info.pushSeconds) == "number" and info.pushSeconds > 0 then
			pushAt = os.clock()
			-- 로켓 밑동(선체 바닥)에서 떠남. 충격파가 그보다 위로 올라와 있으면(선실 바로 밑까지 옴) 충격파 면에서
			pushFromY = math.max(W.RocketBaseY, if waveY > WAVE_FAR_Y then waveY else W.RocketBaseY)
		end
	end)
	State.on("Phase", function(phase: string)
		if phase == "Join" or phase == "Build" then
			caughtAt = 0
		end
	end)
end

function Backdrop.update(dt: number)
	local phase = State.phase()
	local clock = os.clock()
	local flying = phase == "Flight"
	local moving = State.flying() -- 비행 중이고 아직 잡히지 않음 (엔딩 동안은 정산처럼 멈춘 듯이)
	local endingView = State.caught() and State.aboard() -- 잡힌 판의 엔딩·정산을 바깥 엔딩 카메라로 보는 중
	local f = State.flight
	local crisis = flying and State.flag("Crisis")

	-- 하늘
	local stage = if flying or phase == "Results" then math.min(Route.stageIndex(f.km), #SKIES) else 1
	blendSky(if stage == 1 then homeSky() elseif stage == #SKIES then spaceSkyAt(f.km) else SKIES[stage], math.min(1, dt * 0.9))
	local flashBoost = 0
	if moving and stage == 2 then
		if clock >= nextLightning then
			nextLightning = clock + 2.5 + random:NextNumber() * 4
			lightningUntil = clock + 0.14
			Backdrop.strikes += 1
			State.emit("Sound", "Thunder")
		end
		if clock < lightningUntil then
			flashBoost = 1
		end
	end
	local crisisPulse = if crisis then 0.5 + 0.5 * math.sin(clock * 9) else 0
	applySky(flashBoost, crisisPulse)
	setAlarm(crisis and math.floor(clock * 4) % 2 == 0)

	-- 마찰 열 (대기권 안에서 빠를수록). 엔딩(탄 사람)에서는 잡히자마자 끔: 충격파가 로켓을 집어삼키며 아래 선체를 숨기므로
	-- 열 빛 껍데기만 떠 보이지 않게 (바깥 엔딩 카메라로 넘어가는 순간이라 끊겨 보이지 않음). 로켓이 터져 숨겨져도 끔
	applyHeat(if State.wrecked or endingView then 0 else State.heat, clock)

	-- 빛줄기의 흐름 빠르기 (구름도 씀)
	local speedStuds: number
	local length: number
	if moving then
		local metersPerSecond = f.speed * 1000
		speedStuds = 60 + 140 * math.log10(1 + metersPerSecond / 5)
		if clock < boostUntil then
			speedStuds *= 1.7
		end
		if State.number("RescueUntil") > f.t then
			speedStuds *= 1.8
		end
		length = math.clamp(speedStuds * 0.09, 6, 44)
	elseif flying or phase == "Results" then
		-- 엔딩·정산: 천천히 흐르는 별
		speedStuds = 8
		length = 2.2
	else
		-- 발사 전: 천천히 떠오르는 불티
		speedStuds = -9
		length = 1.6
	end
	Backdrop.flow = speedStuds

	-- 별빛 줄기: 대기권을 벗어난 뒤에만. 대기권 안(비행·정산)에서는 숨기고, 발사장에서는 불티
	local mode = "ember"
	if flying or phase == "Results" then
		mode = if f.km >= Route.atmosphereEndKm() then "star" else "none"
	end
	if streakMode ~= mode then
		streakShown = math.max(0, streakShown - dt * 2.5)
		if streakShown <= 0 then
			streakMode = mode
		end
	elseif mode ~= "none" then
		streakShown = math.min(1, streakShown + dt * 0.8)
	end
	if streakShown <= 0 or streakMode == "none" then
		if not streaksHidden then
			streaksHidden = true
			for _, streak in ipairs(streaks) do
				streak.part.Transparency = 1
				streak.transparency = 1
			end
		end
	else
		streaksHidden = false
		local count = if streakMode == "ember" then EMBER_COUNT else #streaks
		local transparency = 1 - streakShown
		for i, streak in ipairs(streaks) do
			local part = streak.part
			if i > count then
				if streak.transparency < 1 then
					part.Transparency = 1
					streak.transparency = 1
				end
			else
				local y = streak.y - speedStuds * streak.speedScale * dt
				if y < STREAK_BOTTOM then
					y += STREAK_TOP - STREAK_BOTTOM
					streak.angle = aroundAngle(streak.radius, STREAK_CLEARANCE)
				elseif y > STREAK_TOP then
					y -= STREAK_TOP - STREAK_BOTTOM
					streak.angle = aroundAngle(streak.radius, STREAK_CLEARANCE)
				end
				streak.y = y
				if streak.transparency ~= transparency then
					streak.transparency = transparency
					part.Transparency = transparency
				end
				if math.abs(streak.length - length) > 0.25 then
					streak.length = length
					part.Size = Vector3.new(streak.width, length, streak.width)
				end
				if streak.color ~= sky.Streak then
					streak.color = sky.Streak
					part.Color = sky.Streak
				end
				part.CFrame = CFrame.new(math.sin(streak.angle) * streak.radius, y, math.cos(streak.angle) * streak.radius)
			end
		end
	end
	local span = STREAK_TOP - STREAK_BOTTOM
	for _, cloud in ipairs(clouds) do
		-- 엔딩에서는 구름 공이 카메라와 터지는 로켓 사이에 머물러 가리지 않게 숨김
		local visible = if flying and not endingView and not Backdrop.cloudsOff then sky.Clouds else 0
		local part = cloud.part
		if visible <= 0.02 then
			part.Transparency = 1
		else
			local y = cloud.y - speedStuds * 0.45 * dt
			if y < STREAK_BOTTOM - 100 then
				y += span + 200
				cloud.angle = cloudAngle(cloud.radius, cloud.size)
			end
			cloud.y = y
			part.Transparency = 1 - 0.5 * visible
			part.Color = sky.Color:Lerp(Color3.new(0, 0, 0), 0.35)
			part.CFrame = CFrame.new(math.sin(cloud.angle) * cloud.radius, y, math.cos(cloud.angle) * cloud.radius)
		end
	end

	-- 충격파: 도달 예상 시간이 짧을수록 선실 바닥 가까이 올라옴.
	-- 위기(10초 이내)에는 로켓 밑동 아래에서 선실 바닥까지(선실 외창에 보임), 그 전에는 바깥 시점 화면 아래 끝에서 로켓 밑동까지
	local targetY = WAVE_FAR_Y
	local waveVisible = false
	local snap = false
	if endingView then
		-- 잡힘(엔딩·정산): 엔딩 카메라에서 로켓 꼬리에 닿은 빛나는 면으로 보이게 꼬리 바로 아래에 두고, 터지기 전까지
		-- 로켓을 아래부터 집어삼키며 차오르다 터진 뒤 다시 꼬리 아래로 가라앉음 (Ending.waveY: 집어삼킴과 같은 시계, 카메라보다 낮게)
		waveVisible = true
		targetY = Ending.waveY()
		snap = true
	elseif flying then
		waveVisible = true
		local eta = math.clamp(State.number("Eta"), 0, Config.Crisis.EtaLimit)
		local below = if eta <= 10 then eta * 23.4 else 234 + (eta - 10) * 51.8
		targetY = math.max(W.CabinFloorY - below, WAVE_FAR_Y)
	elseif phase == "Results" and caughtAt > 0 then
		-- 따라잡힘: 충격파가 선실을 덮고 지나감
		waveVisible = true
		targetY = W.CabinCeilY + 60
	end
	local sincePush = clock - pushAt
	if waveVisible then
		local rate = if phase == "Results" then 2.2 elseif moving and sincePush < PUSH_FOLLOW_TIME then 7 else 3
		if snap then
			waveY = targetY
		else
			waveY += (targetY - waveY) * math.min(1, dt * rate)
		end
		wave.Transparency = 0.12
		wave.CFrame = CFrame.new(0, waveY, 0) * CFrame.Angles(0, 0, math.rad(90))
		local flash = if moving and sincePush >= 0 then 1 - sincePush / PUSH_FLASH_TIME else 0
		if flash > 0 then
			wave.Color = WAVE_COLOR:Lerp(PUSH_COLOR, 0.75 * flash)
		elseif wave.Color ~= WAVE_COLOR then
			wave.Color = WAVE_COLOR
		end
	else
		waveY = WAVE_FAR_Y
		wave.Transparency = 1
	end
	-- 밀어내는 빛 원판: 선체 반지름에서 퍼지며 아래(충격파 쪽)로 내려가 사라짐
	local ring = if moving and not endingView and sincePush >= 0 then sincePush / PUSH_RING_TIME else 1
	if ring < 1 then
		local k = 1 - (1 - ring) * (1 - ring)
		local diameter = 2 * (W.HullRadius * 1.15 + 300 * k)
		pushRing.Size = Vector3.new(2, diameter, diameter)
		pushRing.CFrame = CFrame.new(0, pushFromY - PUSH_RING_DROP * k, 0) * CFrame.Angles(0, 0, math.rad(90))
		pushRing.Transparency = 0.25 + 0.75 * ring
	elseif pushRing.Transparency < 1 then
		pushRing.Transparency = 1
	end
end

return Backdrop
