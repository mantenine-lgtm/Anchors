-- 대기권 하늘 그림 (Nick 12-09 "대기권 돌파 때 배경 하늘이 너무 밋밋함, 다양한 이미지들로 각 거리마다의 대기권 배경이
-- 서서히 자연스럽게 바뀌게", "행성별로 이미지가 달라야함").
--  · 발사장과 대기권(스테이지 1~4, 100 km까지)에서 이번 판 행성의 그 단계 하늘 그림(shared/AirSkies.luau)을 Lighting 의
--    하늘 상자(Sky)에 씌웁니다. 하늘 상자는 무엇보다 뒤에 그려지므로 로켓·행성·충격파·아우라를 가리지 않고 파트도 들지 않습니다.
--  · 단계가 바뀌면 바로 바꾸지 않고: 카메라를 둘러싼 덮개 상자(여섯 면, 면마다 SurfaceGui 그림)에 지금 하늘을 똑같이 띄운 뒤
--    그 뒤의 하늘 상자를 새 그림으로 바꾸고, 덮개를 Config.AirSky.FadeSeconds 동안 서서히 투명하게 합니다
--    → 앞 하늘이 녹아 사라지며 새 하늘이 드러남. 덮개는 바뀌는 몇 초 동안만 있고, 화질이 낮은 기기도 그리도록
--    카메라에서 CoverDistance(500 스터드 안쪽)에 둡니다.
--  · 대기권을 벗어나면(스테이지 5부터) 같은 방법으로 우주 하늘 그림(AirSkies.space, 모든 행성 같음)으로 바꿉니다 (Nick 12-12
--    "배경도 우주배경으로 서서히 바뀌어야함": 덮개가 Config.AirSky.SpaceFadeSeconds 동안 사라지며 별과 은하수가 드러남).
--    그 앞의 성운·은하·천체 같은 우주 풍경은 Cosmos 가 그립니다. 우주 그림이 없거나 못 받으면 예전 하늘(맵의 하늘 그림)로.
--    예전 하늘에서 그림 하늘로(접속 직후, 판이 끝나 발사장으로 돌아올 때)는 덮개 없이 바로 바꿈: 예전 하늘은 안개·밤 시각
--    때문에 덮개 그림과 다르게 보여 덮개가 오히려 튐. 우주 하늘에서 발사장으로 돌아올 때도 바로.
--  · 그림 하늘일 때 (Studio 에서 잰 것): 대기 안개(Haze)는 0 (조금만 있어도 지평선 아래 그림이 안개 빛깔로 덮임),
--    짙기(Density)는 줄임 (짙으면 덮개 그림이 뿌옇게 보임), 시각은 낮(Config.AirSky.ClockMax 까지)으로 당김
--    (해가 지면 하늘 상자 그림이 어두워지고 붉어짐), 엔진이 그리는 해·달·별은 숨김(PlanetMood, 하늘은 그림에 다 있음).
--    Backdrop.airHaze·airDensity·airClock 으로 넘김.
--  · 폰 사양: 이번 판 행성의 지금 단계와 다음 단계 그림만 미리 내려받음. 아직 못 받은 그림이면 받을 때까지 지금 하늘을 둠.
-- 그림이 없는 행성·단계는 예전 하늘 그대로. 전부 내 화면에서만 바꾸는 것이라 다른 사람에게 영향이 없습니다.

local ContentProvider = game:GetService("ContentProvider")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AirSkies = require(Shared:WaitForChild("AirSkies"))
local Config = require(Shared:WaitForChild("Config"))
local Route = require(Shared:WaitForChild("Route"))

local Backdrop = require(script.Parent:WaitForChild("Backdrop"))
local State = require(script.Parent:WaitForChild("State"))

local AirSky = {}

local C = Config.AirSky
local FACES = AirSkies.faceNames() -- Bk, Dn, Ft, Lf, Rt, Up
local BASE = "base" -- 예전 하늘 (맵의 하늘 그림)
local SPACE = "space" -- 우주 하늘 그림 (대기권 밖, AirSkies.space)
local CANVAS = Vector2.new(512, 512)

-- 덮개 상자의 면: 하늘 상자의 같은 이름 면과 같은 방향·같은 모양으로 보이게 둡니다.
-- dir = 카메라에서 면 가운데 쪽 방향, up = 그 면 그림의 위쪽이 가리키는 방향. Studio 에서 하늘 상자에 겹쳐 잰 값 (12-10):
-- Lf 가 +X, Rt 가 -X 쪽이고 천장 그림 위쪽은 +X, 바닥 그림 위쪽은 -X (docs/sky/make_faces.py 의 FACES 와 같음)
local COVER_FACES: { [string]: { dir: Vector3, up: Vector3 } } = {
	Ft = { dir = Vector3.new(0, 0, -1), up = Vector3.new(0, 1, 0) },
	Bk = { dir = Vector3.new(0, 0, 1), up = Vector3.new(0, 1, 0) },
	Lf = { dir = Vector3.new(1, 0, 0), up = Vector3.new(0, 1, 0) },
	Rt = { dir = Vector3.new(-1, 0, 0), up = Vector3.new(0, 1, 0) },
	Up = { dir = Vector3.new(0, 1, 0), up = Vector3.new(1, 0, 0) },
	Dn = { dir = Vector3.new(0, -1, 0), up = Vector3.new(-1, 0, 0) },
}

type Six = { [string]: string } -- 면 이름 -> 그림 Id

local sky: Sky
local base: Six = {}
local shownKey = BASE -- 지금 하늘 상자에 씌운 하늘: BASE 또는 "<행성 Id>:<단계>"
local shown: Six = {}

-- 바꾸는 단계: "idle" 그대로 | "cover" 덮개 그림을 불러오는 중 (하늘 상자는 아직 앞 하늘) | "fade" 덮개가 사라지는 중
local step = "idle"
local nextKey = BASE
local timer = 0
local fadeSeconds = C.FadeSeconds
local broken: { [string]: boolean } = {} -- 그림을 못 받은 하늘 (예전 하늘로 둠)
local requested: { [string]: boolean } = {} -- 내려받기를 청한 하늘
local sixes: { [string]: Six } = {}
local keyParts: { [string]: { planet: string, stage: number } } = {} -- 하늘 이름 -> 행성·단계

local cover: Folder
local coverParts: { [string]: Part } = {}
local coverImages: { [string]: ImageLabel } = {}
local coverShown = false
-- 그림 하늘 무게 0~1: 안개·짙기·시각을 그림 하늘 값으로 당기는 정도. 그림이 씌워지면 바로 1,
-- 예전 하늘로 돌아가면 덮개가 사라지는 동안 0 으로 (드러나는 예전 하늘이 차츰 원래 안개·시각이 되게)
local weight = 0

-- ------------------------------------------------------------ 하늘 고르기
local function keyOf(planet: string, stage: number): string
	local key = planet .. ":" .. tostring(stage)
	if keyParts[key] == nil then
		keyParts[key] = { planet = planet, stage = stage }
	end
	return key
end

-- 지금 보여야 할 하늘. 비행·정산 중에는 거리로 정한 스테이지, 그 밖(발사장·시작 화면)에는 1단계
local function stageNow(): number
	local phase = State.phase()
	if phase == "Flight" or phase == "Results" then
		return Route.stageIndex(State.flight.km)
	end
	return 1
end

local function targetKey(planet: string, stage: number): string
	if stage > AirSkies.stages() then
		-- 대기권 밖: 우주 하늘 그림 (없거나 못 받았으면 예전 하늘)
		if AirSkies.space() == nil or broken[SPACE] then
			return BASE
		end
		return SPACE
	end
	if AirSkies.get(planet, stage) == nil then
		return BASE
	end
	local key = keyOf(planet, stage)
	if broken[key] then
		return BASE
	end
	return key
end

-- 하늘 이름 -> 면 그림 (BASE 는 처음 읽어 둔 맵의 하늘)
local function sixOf(key: string): Six
	if key == BASE then
		return base
	end
	local cached = sixes[key]
	if cached then
		return cached
	end
	local parts = keyParts[key]
	local faces = if key == SPACE then AirSkies.space() elseif parts then AirSkies.get(parts.planet, parts.stage) else nil
	local six: Six = {}
	if faces then
		for _, name in ipairs(FACES) do
			six[name] = (faces :: any)[name]
		end
	end
	sixes[key] = six
	return six
end

-- 하늘 그림을 미리 내려받음 (한 하늘에 한 번)
local function request(key: string)
	if key == BASE or requested[key] then
		return
	end
	requested[key] = true
	local six = sixOf(key)
	local list = {}
	for _, name in ipairs(FACES) do
		table.insert(list, six[name])
	end
	task.spawn(function()
		pcall(function()
			ContentProvider:PreloadAsync(list)
		end)
	end)
end

-- 그림을 다 받았는지: "ok" | "wait" 받는 중 | "bad" 못 받음
local function fetched(key: string): string
	if key == BASE then
		return "ok"
	end
	local six = sixOf(key)
	local waiting = false
	for _, name in ipairs(FACES) do
		local ok, status = pcall(function()
			return ContentProvider:GetAssetFetchStatus(six[name])
		end)
		if ok then
			if status == Enum.AssetFetchStatus.Failure or status == Enum.AssetFetchStatus.TimedOut then
				return "bad"
			elseif status ~= Enum.AssetFetchStatus.Success then
				waiting = true
			end
		end
	end
	return if waiting then "wait" else "ok"
end

local function applySky(six: Six)
	for _, name in ipairs(FACES) do
		local id = six[name]
		if id ~= nil and (sky :: any)["Skybox" .. name] ~= id then
			(sky :: any)["Skybox" .. name] = id
		end
	end
end

-- ------------------------------------------------------------ 덮개 상자
local function buildCover()
	cover = Instance.new("Folder")
	cover.Name = "RoflyAirSkyCover"
	local size = C.CoverDistance * 2 + 2 -- 면끼리 조금 겹쳐 모서리에 틈이 보이지 않게
	for _, name in ipairs(FACES) do
		local part = Instance.new("Part")
		part.Name = "Cover" .. name
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Transparency = 1
		part.Size = Vector3.new(size, size, 0.2)
		local gui = Instance.new("SurfaceGui")
		gui.Name = "Sky"
		gui.Face = Enum.NormalId.Front
		gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		gui.CanvasSize = CANVAS
		gui.LightInfluence = 0 -- 빛을 받지 않고 그림 빛깔 그대로 (하늘 상자처럼)
		gui.Brightness = 1
		gui.AlwaysOnTop = false
		gui.ClipsDescendants = true
		local image = Instance.new("ImageLabel")
		image.Name = "Image"
		image.Size = UDim2.fromScale(1, 1)
		image.BackgroundTransparency = 1
		image.BorderSizePixel = 0
		image.ScaleType = Enum.ScaleType.Stretch
		image.ImageTransparency = 1
		image.Parent = gui
		gui.Parent = part
		part.Parent = cover
		coverParts[name] = part
		coverImages[name] = image
	end
end

-- 덮개를 카메라 둘레로 옮김: 면마다 카메라 쪽(Front)이 안을 보게
local function placeCover()
	local camera = Workspace.CurrentCamera
	local anchor = if camera then camera.CFrame.Position else Vector3.new(0, 132, 0)
	for name, part in pairs(coverParts) do
		local face = COVER_FACES[name]
		local center = anchor + face.dir * C.CoverDistance
		part.CFrame = CFrame.lookAt(center, center - face.dir, face.up)
	end
end

local function showCover(six: Six)
	for name, image in pairs(coverImages) do
		image.Image = six[name] or ""
		image.ImageTransparency = 0
	end
	placeCover()
	cover.Parent = Workspace
	coverShown = true
end

local function hideCover()
	if coverShown then
		coverShown = false
		cover.Parent = nil
		for _, image in pairs(coverImages) do
			image.ImageTransparency = 1
		end
	end
end

local function coverLoaded(): boolean
	for _, image in pairs(coverImages) do
		if image.Image ~= "" and not image.IsLoaded then
			return false
		end
	end
	return true
end

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local function smooth(x: number): number
	local t = math.clamp(x, 0, 1)
	return t * t * (3 - 2 * t)
end

-- ------------------------------------------------------------ 시작·매 프레임
function AirSky.init()
	local existing = Lighting:FindFirstChildOfClass("Sky")
	if existing then
		sky = existing
	else
		-- 맵에 하늘이 없으면 새로 만듦 (PlanetMood 도 같은 하늘을 찾아 별 개수 등을 바꿈)
		sky = Instance.new("Sky")
		sky.Name = "RoflySkybox"
		sky.Parent = Lighting
	end
	for _, name in ipairs(FACES) do
		base[name] = (sky :: any)["Skybox" .. name]
	end
	shown = base
	buildCover()
end

function AirSky.update(dt: number)
	local planet = State.text("Planet")
	local stage = stageNow()
	local key = targetKey(planet, stage)
	-- 지금 단계와 다음 단계 그림을 미리 받아 둠
	request(key)
	if stage <= AirSkies.stages() then
		request(targetKey(planet, stage + 1)) -- 4단계(오로라 하늘)면 다음은 우주 하늘
	end

	if step == "idle" then
		if key ~= shownKey then
			local state = fetched(key)
			if state == "bad" then
				broken[key] = true
			elseif state == "ok" then
				local phase = State.phase()
				local backToPad = shownKey == SPACE and phase ~= "Flight" and phase ~= "Results"
				if shownKey == BASE or backToPad then
					-- 예전 하늘 -> 그림 하늘: 덮개 없이 바로 (위 설명). 판이 끝나 우주에서 발사장으로 돌아올 때도 바로
					-- (모두 발사장으로 옮겨지는 순간이라 우주 하늘이 발사장 위에서 몇 초 녹아 보이지 않게)
					shown = sixOf(key)
					shownKey = key
					applySky(shown)
				else
					-- 덮개에 지금 하늘을 똑같이 띄움. 덮개 그림이 다 불러와지면 그 뒤의 하늘 상자를 바꿈
					nextKey = key
					step = "cover"
					timer = 0
					showCover(shown)
				end
			end
		end
	elseif step == "cover" then
		timer += dt
		if key == shownKey then
			-- 바꾸기 전에 다시 지금 하늘로 돌아옴 (디버그로 행성을 되돌리는 등)
			hideCover()
			step = "idle"
		else
			if key ~= nextKey and fetched(key) == "ok" then
				nextKey = key
			end
			local loaded = coverLoaded()
			if loaded or timer >= C.CoverWait then
				shown = sixOf(nextKey)
				shownKey = nextKey
				applySky(shown)
				if loaded then
					step = "fade"
					timer = 0
					-- 우주로 나갈 때는 더 천천히 (대기권 하늘이 녹아 사라지며 별·은하수가 드러남)
					fadeSeconds = if shownKey == SPACE then C.SpaceFadeSeconds else C.FadeSeconds
				else
					-- 덮개 그림을 못 불러옴: 덮개 없이 바로 바꿈
					hideCover()
					step = "idle"
				end
			end
		end
	elseif step == "fade" then
		timer += dt
		if key ~= shownKey then
			-- 바뀌는 사이에 또 다음 하늘로 가야 함 (빠른 로켓): 남은 것을 빨리 마저 바꿈
			fadeSeconds = math.min(fadeSeconds, timer + C.CatchUpSeconds)
		end
		local alpha = 1 - smooth(timer / math.max(fadeSeconds, 0.05))
		if alpha <= 0 then
			hideCover()
			step = "idle"
		else
			for _, image in pairs(coverImages) do
				image.ImageTransparency = 1 - alpha
			end
		end
	end
	if coverShown then
		placeCover()
	end

	-- 그림 하늘이면 안개 0·짙기 줄임·낮 시각 (Backdrop 이 이 프레임에 씀: Main 에서 AirSky 가 Backdrop 앞)
	if shownKey ~= BASE then
		weight = 1
	else
		weight = math.max(0, weight - dt / math.max(C.FadeSeconds, 0.1))
	end
	Backdrop.airHaze = lerp(1, C.Haze, weight)
	Backdrop.airDensity = lerp(1, C.Density, weight)
	Backdrop.airClock = weight
end

-- 지금 하늘 상자에 그림 하늘이 씌워져 있는지 (PlanetMood 가 엔진 해·달·별을 숨김)
function AirSky.pictured(): boolean
	return shownKey ~= BASE
end

-- 검사용
AirSky._internal = {
	coverFaces = COVER_FACES,
	state = function(): { [string]: any }
		return { step = step, shownKey = shownKey, nextKey = nextKey, timer = timer, weight = weight }
	end,
	cover = function(): Folder
		return cover
	end,
	sky = function(): Sky
		return sky
	end,
	base = function(): Six
		return base
	end,
}

return AirSky
