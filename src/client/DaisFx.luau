-- 선장 단상의 각자 화면 몫 (Nick 12-10 "선장으로 뽑히면 약간 높은 단상같은 조종석 패널에서 아래 움직이는 사람들을 보게끔",
-- "발사 이후에는 내려와서 같이 돌아다닐수도 있고 조종석에서 그대로 있을수도 있음"). 단상 모양은 서버 CaptainDais.luau.
--  · 울타리: 단상 가장자리를 두른 보이지 않는 벽(윗면에서 높이 8, 부딪힘). 캐릭터는 각자 화면이 움직이므로 이 화면의 울타리는
--    내 캐릭터만 막음. 발사 전(조립·카운트다운)에는 선장도 단상 위에 머물고, 다른 사람은 늘 못 올라옴.
--  · 계단 문: 계단 위 강철 가로대 2개 (난간과 같은 색). 발사 뒤(비행·정산)에는 선장 화면에서만 울타리를 치우고 가로대를 단상 속으로 내림
--    → 선장은 계단으로 내려가 같이 돌아다니거나 조종석에 그대로 있음. 다른 사람 화면에서는 늘 닫혀 있음.
--    (뛰어넘어 올라와도 서버 Seating 이 자기 탑승 자리로 되돌리고, 발사 전에 뛰어내린 선장은 단상으로 되돌림)
--  · 이름판: 가운데 조종 책상 앞면(+Z, 선실 쪽)에 '선장 이름' (금색). 선장이 없으면 비움
--  · 발사 버튼: 발사 순간(Launched) 하얗게 번쩍이며 살짝 눌림
-- 파트는 이 화면에서만 만듦 (가로대 2개 + 보이지 않는 울타리 조각 12개). 엔딩이 로켓을 숨기면 같이 숨음(로켓 모델 아래에 둠).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Cabin = require(Shared:WaitForChild("Cabin"))
local Config = require(Shared:WaitForChild("Config"))
local Lang = require(Shared:WaitForChild("Lang"))

local State = require(script.Parent:WaitForChild("State"))
local Ui = require(script.Parent:WaitForChild("Ui"))

local DaisFx = {}

local W = Config.World
local D = Cabin.Dais

local OPEN_PHASES = { Flight = true, Results = true } -- 선장 화면에서 문이 열리는 단계 (발사 뒤)
local NAME_PHASES = { Build = true, Countdown = true, Flight = true, Results = true } -- 이름판이 보이는 단계 (판 중)
local FENCE_SIDES = 12 -- 울타리 조각 수 (12각형: 모서리가 단상 가장자리 밖으로 거의 안 나감)
local GATE_BARS = { 1.2, 2.4 } -- 문 가로대 높이 (윗면에서. 위 가로대 = 난간 높이)
local GATE_SINK = 3.6 -- 문이 열리면 가로대가 내려가는 깊이 (단상 속으로)
local GATE_SPEED = 3 -- 문이 열리고 닫히는 빠르기 (1/초, 약 0.3초)
local GOLD = Color3.fromRGB(255, 196, 64) -- 이름판 글자
local RAIL = Color3.fromRGB(128, 134, 148) -- 문 가로대 (서버 CaptainDais 의 난간 가로대와 같은 색)
local FLASH = Color3.fromRGB(255, 250, 235)
local FLASH_SECONDS = 0.6
local PRESS_DEPTH = 0.12 -- 발사 버튼이 눌리는 깊이
local PLATE_PPS = 40 -- 이름판 해상도 (1 스터드에 40 픽셀)
local PLATE_TEXT = 40 -- 이름판 글자 크기 (픽셀, = 1 스터드). 이름이 길면 칸 너비에 맞게 줄임 (Ui.fitAny)
local PLATE_MIN = 14
local PLATE_FONT = Enum.Font.GothamBlack
local PLATE_WIDTH = 0.92 -- 글자 칸 너비 (책상 앞면 너비에 대한 비율)

local dais: Model? = nil
local fence: { BasePart } = {}
local bars: { { part: BasePart, rest: CFrame } } = {}
local playerGui: Instance? = nil
local plateGui: SurfaceGui? = nil
local plate: TextLabel? = nil
local plateWidth = 0 -- 이름판 글자 칸 너비 (픽셀)
local button: BasePart? = nil
local buttonRest: CFrame? = nil
local buttonColor: Color3? = nil
local flashAt = -math.huge
local openness = 0 -- 0 닫힘 ~ 1 열림 (가로대가 내려간 정도)
local fenceSolid: boolean? = nil

local function localPart(parent: Instance, name: string, size: Vector3, cframe: CFrame): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Size = size
	p.CFrame = cframe
	p.Parent = parent
	return p
end

-- 단상 둘레 자리 (파트의 +Z 가 바깥)
local function around(angleDeg: number, radius: number, y: number): CFrame
	return CFrame.new(Cabin.daisPoint(angleDeg, radius, y)) * CFrame.Angles(0, math.rad(angleDeg), 0)
end

-- 서버가 만든 단상 모델을 찾으면 이 화면의 울타리·문·이름판을 만듦
local function setup(model: Model)
	dais = model
	local deckY = Cabin.daisTopY() + D.Deck
	local railRadius = W.DaisRadius - D.RailInset

	-- 울타리: 단상 가장자리 바로 안쪽에 선 12각형 벽 (보이지 않고 카메라도 막지 않음. 기본 카메라는 투명한 파트에 안 걸림)
	local inner = W.DaisRadius - 0.3
	local width = 2 * inner * math.tan(math.pi / FENCE_SIDES) + 0.2
	for i = 0, FENCE_SIDES - 1 do
		local angle = i * 360 / FENCE_SIDES
		local wall = localPart(model, "DaisFence", Vector3.new(width, D.FenceHeight, 0.4), around(angle, inner, deckY + D.FenceHeight / 2))
		wall.Transparency = 1
		wall.CanCollide = true
		table.insert(fence, wall)
	end
	fenceSolid = true

	-- 계단 문: 계단 위(-Z) 난간 기둥 사이 가로대 (부딪힘은 울타리가 맡음)
	local half = D.GateHalfDeg
	local chord = 2 * railRadius * math.sin(math.rad(half))
	for _, height in ipairs(GATE_BARS) do
		local cframe = around(180, railRadius * math.cos(math.rad(half)), deckY + height)
		local bar = localPart(model, "DaisGate", Vector3.new(chord - 0.3, 0.3, 0.3), cframe)
		bar.CanCollide = false
		bar.Color = RAIL
		bar.Material = Enum.Material.Metal
		table.insert(bars, { part = bar, rest = cframe })
	end

	-- 이름판: 가운데 조종 책상의 바깥 면 (책상의 +Z = 선실 쪽. NormalId.Back 이 +Z 면). 전광판처럼 PlayerGui 에 두고 책상에 붙임
	if plateGui then
		plateGui:Destroy()
		plateGui = nil
	end
	for _, item in ipairs(model:GetChildren()) do
		if item:IsA("BasePart") and item.Name == "DaisConsole" and item:GetAttribute("Center") == true and playerGui then
			local gui = Instance.new("SurfaceGui")
			gui.Name = "RoflyDaisPlate"
			gui.Adornee = item
			gui.Face = Enum.NormalId.Back
			gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
			gui.PixelsPerStud = PLATE_PPS
			gui.LightInfluence = 0
			gui.ResetOnSpawn = false
			gui.Parent = playerGui
			plateGui = gui
			local label = Instance.new("TextLabel")
			label.Name = "Name"
			label.BackgroundTransparency = 1
			label.AnchorPoint = Vector2.new(0.5, 0.5)
			label.Position = UDim2.fromScale(0.5, 0.42)
			label.Size = UDim2.fromScale(PLATE_WIDTH, 0.5)
			label.Font = PLATE_FONT
			label.TextSize = PLATE_TEXT
			label.TextTruncate = Enum.TextTruncate.AtEnd
			label.TextColor3 = GOLD
			label.TextStrokeColor3 = Color3.new(0, 0, 0)
			label.TextStrokeTransparency = 0.35
			label.Text = ""
			label.Parent = gui
			plate = label
			plateWidth = item.Size.X * PLATE_PPS * PLATE_WIDTH
		elseif item:IsA("BasePart") and item.Name == "DaisLaunchButton" then
			button = item
			buttonRest = item.CFrame
			buttonColor = item.Color
		end
	end
end

local function findDais(): Model?
	local rofly = Workspace:FindFirstChild("Rofly")
	local rocket = rofly and rofly:FindFirstChild("Rocket")
	local found = rocket and rocket:FindFirstChild("CaptainDais")
	if found and found:IsA("Model") then
		return found
	end
	return nil
end

-- 이 화면의 문이 열려 있어야 하는지: 내가 선장이고 발사 뒤
function DaisFx.open(): boolean
	return State.isCaptain() and OPEN_PHASES[State.phase()] == true
end

function DaisFx.init()
	playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	State.on("Launched", function()
		flashAt = os.clock()
	end)
end

function DaisFx.update(dt: number)
	if dais == nil or dais.Parent == nil then
		if State.wrecked then
			-- 로켓이 터져 숨겨진 동안(정산 중에 들어온 사람)은 만들지 않음: 새 가로대·이름판이 빈자리에 떠 보이므로.
			-- 다음 판에 Ending 이 로켓을 되돌리면 만듦
			return
		end
		local found = findDais()
		if not found then
			return
		end
		table.clear(fence)
		table.clear(bars)
		plate = nil
		button = nil
		setup(found)
	end

	-- 울타리와 문: 열림이면 울타리를 치우고(내 캐릭터가 지나감) 가로대를 내림
	local open = DaisFx.open()
	if open ~= not fenceSolid then
		fenceSolid = not open
		for _, wall in ipairs(fence) do
			wall.CanCollide = not open
		end
	end
	local target = if open then 1 else 0
	if openness ~= target then
		openness = if target > openness then math.min(target, openness + dt * GATE_SPEED) else math.max(target, openness - dt * GATE_SPEED)
		local sink = GATE_SINK * openness * openness * (3 - 2 * openness)
		for _, bar in ipairs(bars) do
			bar.part.CFrame = bar.rest - Vector3.new(0, sink, 0)
		end
	end

	-- 이름판
	if plate then
		local name = State.text("CaptainName")
		local text = if name ~= "" and NAME_PHASES[State.phase()] then Lang.f("선장 %s", name) else ""
		if plate.Text ~= text then
			plate.TextSize = Ui.fitAny(text, PLATE_TEXT, PLATE_MIN, plateWidth, nil, PLATE_FONT)
			plate.Text = text
		end
	end

	-- 발사 버튼: 발사 순간 번쩍이며 눌렸다가 돌아옴
	if button and buttonRest and buttonColor then
		local u = (os.clock() - flashAt) / FLASH_SECONDS
		local k = if u >= 0 and u < 1 then 1 - u else 0
		local color = buttonColor:Lerp(FLASH, k)
		if button.Color ~= color then
			button.Color = color
		end
		local rest = buttonRest :: CFrame
		local pressed = rest * CFrame.new(-PRESS_DEPTH * k, 0, 0) -- 버튼(원기둥)의 축 = 자기 X, 화면 쪽이 -X
		if button.CFrame ~= pressed then
			button.CFrame = pressed
		end
	end
end

return DaisFx
