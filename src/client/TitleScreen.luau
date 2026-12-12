-- 시작 화면 (Nick 12-09 "서버 참가하면 바로 시작하지 않고 로켓을 둘러보는 시점에서 시작 뷰", "로켓 내부 말고 밖에서",
-- "360도 회전하는 화면, 거기에 설명이나 간단한 안내 등도 넣고 타이틀"): 들어오면 카메라가 로켓 바깥을 천천히 360도 돌고,
-- 왼쪽 묶음(제목·말풍선·PLAY 버튼)과 그 아래 작은 '아무 키나 누르면 시작' 안내가 뜸.
-- Nick 12-11 "세련되지만 해외 초딩들에게 인기있을것같은 타이틀화면", "Lock In": 게임 썸네일 v4 와 같은 톤으로 —
--   · 제목 ALL ABOARD! = 썸네일 제목 글꼴(Luckiest Guy, Roblox 기본 글꼴 Config.Title.LogoFont)에 노랑→주황 그라데이션·짙은 보라 테두리·
--     아래로 비친 입체, 튀어나온 뒤 천천히 숨 쉬고 몇 초마다 빛이 훑음. 한국어 화면은 밑에 빨간 띠 '모두 탑승!' (썸네일 한국어판처럼)
--   · 만화 말풍선(흰 뾰족 풍선 + 금색 그림자): '행성 폭발!'(PLANET EXPLODING!) + LOCK IN! (두 언어 모두 영어 밈 그대로), 몇 초마다 쿵
--   · 초록 PLAY! 버튼이 콩닥콩닥 + 빛 훑기, 뒤로 네온 레이저가 천천히 흔들리고 반짝이가 깜빡임
-- 아무 키·클릭(휴대폰은 화면 터치, 게임패드는 아무 버튼)이면 화면이 잠깐 어두워졌다가 내 캐릭터 뒤 카메라로 넘어갑니다.
--  · 카메라와 조작 잠금은 CameraRig 가 맡음: 떠 있는 동안 TitleScreen.camera() 가 돌아가는 카메라 자리를 주고,
--    화면이 다 어두워지는 순간 nil 을 돌려주면 CameraRig 가 내 캐릭터 뒤 기본 카메라로 돌려줌.
--  · 떠 있는 동안 다른 ROFLY 화면(이름이 Rofly 로 시작하는 ScreenGui)은 꺼 두었다가, 넘어가면 원래대로 켬.
--  · 한 번 넘기면 그 접속 동안 다시 뜨지 않음 (리스폰·다음 판에도). 판 도중에 들어왔으면 넘긴 뒤 선실에서 관전.
-- 폰 사양: 그림·파트 없이 Frame·글자·UIGradient·UIStroke 뿐(받을 그림 없음, 약 90개). 움직임은 update 한 곳에서 시간에 대한 식으로
-- 계산(트윈·새 물체 없음)하고, 넘긴 뒤에는 화면을 통째로 지움. 값은 Config.Title.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Lang = require(Shared:WaitForChild("Lang"))
local Net = require(Shared:WaitForChild("Net"))

local State = require(script.Parent:WaitForChild("State"))
local Ui = require(script.Parent:WaitForChild("Ui"))

local TitleScreen = {}

local T = Config.Title
local C = Ui.Colors
local player = Players.LocalPlayer

local SCREEN_NAME = "RoflyTitle"
local FIELD_OF_VIEW = 70 -- CameraRig 와 같은 세로 시야각
local LEFT = 88 -- 왼쪽 묶음의 왼쪽 끝 (기준 화면 단위. 휴대폰 노치 쪽 여백을 넉넉히)
local COLUMN = 560 -- 왼쪽 묶음 폭 (로켓 축이 화면 가로 RocketScreenX 라서 그 왼쪽까지만)
local PULSE_SECONDS = 2.4 -- '시작' 안내 글자가 은은하게 숨 쉬는 주기

-- 글꼴: 제목·말풍선·PLAY 는 썸네일 제목과 같은 Luckiest Guy (한글이 없어서 한글 글자는 굵은 Gotham)
local function fontNamed(name: string?, fallback: Enum.Font): Enum.Font
	local ok, font = pcall(function()
		return (Enum.Font :: any)[name]
	end)
	return if ok and font ~= nil then font else fallback
end
local LOGO_FONT = fontNamed(T.LogoFont, Enum.Font.GothamBlack)
local HANGUL_FONT = Enum.Font.GothamBlack

-- 색 (게임 썸네일 v4 와 같은 톤: 노랑→주황 제목·짙은 보라 테두리, 흰 말풍선에 금색 그림자, 빨강·남색 글자, 초록 버튼, 분홍·하늘 레이저)
local GOLD_TOP = Color3.fromRGB(255, 242, 112)
local GOLD_BOTTOM = Color3.fromRGB(255, 140, 22)
local INK = Color3.fromRGB(54, 18, 96) -- 제목 테두리
local INK_DEEP = Color3.fromRGB(30, 8, 62) -- 제목 아래로 비친 입체
local SHADE = Color3.fromRGB(22, 10, 50) -- 글자 뒤 그늘 (보랏빛 밤하늘)
local BURST_GOLD = Color3.fromRGB(255, 192, 34)
local BURST_RED = Color3.fromRGB(236, 30, 44)
local BURST_RED_EDGE = Color3.fromRGB(112, 6, 22)
local BURST_INK = Color3.fromRGB(26, 18, 62)
local PLAY_TOP = Color3.fromRGB(132, 246, 98)
local PLAY_BOTTOM = Color3.fromRGB(28, 176, 70)
local PLAY_INK = Color3.fromRGB(8, 76, 34)
local RIBBON_TOP = Color3.fromRGB(255, 78, 78)
local RIBBON_BOTTOM = Color3.fromRGB(206, 22, 44)
local RIBBON_DEEP = Color3.fromRGB(128, 10, 30)
local LASER_COLORS = { Color3.fromRGB(255, 86, 210), Color3.fromRGB(86, 226, 255), Color3.fromRGB(180, 116, 255), Color3.fromRGB(86, 226, 255) }

-- 크기·자리 (기준 화면 단위). 제목은 글자 크기 100 까지만 되므로 작게 짜서 묶음째 LOGO_SCALE 배로 키움
local LOGO_W, LOGO_H = 420, 170 -- 제목 묶음 (키우기 전)
local LOGO_SCALE = 1.3
local LOGO_TILT = -4
local RIBBON_W, RIBBON_H = 300, 52
local BURST_W, BURST_H = 410, 148 -- 말풍선 몸통 (알약 모양). 뾰족한 끝은 그 밖으로 약 30
local BURST_PAD = 34
local BURST_TILT = 4
local PLAY_W, PLAY_H = 290, 80
local PLAY_BOTTOM_GAP = 60 -- 화면 아래 끝 ~ PLAY 버튼 아래 끝
local PROMPT_BOTTOM_GAP = 22 -- 화면 아래 끝 ~ 시작 안내 아래 끝

-- 움직임 (초)
local POP_SECONDS = 0.55 -- 튀어나오는 시간
local RIBBON_DELAY = 0.15 -- 제목 뒤 띠(한국어 화면)가 튀어나오는 때
local BURST_DELAY = 0.25 -- 제목 뒤 말풍선이 튀어나오는 때
local PLAY_DELAY = 0.45
local SHINE_EVERY, SHINE_SECONDS = 3.6, 0.7 -- 제목·버튼 빛 훑기
local BEAT_EVERY = 2.2 -- 말풍선 '쿵' 간격
local BOB_SECONDS = 3.2 -- 제목 둥둥

-- 넘기기에 쓰지 않는 키: Roblox 메뉴(Esc)·채팅(/)·창 전환·화면 캡처·개발자 콘솔 등
local IGNORED_KEYS = {
	Escape = true, Slash = true, Tab = true, Unknown = true, Print = true,
	LeftSuper = true, RightSuper = true, LeftMeta = true, RightMeta = true,
	F1 = true, F2 = true, F3 = true, F4 = true, F5 = true, F6 = true, F7 = true, F8 = true, F9 = true, F10 = true, F11 = true, F12 = true,
}

-- "open" 떠 있음 → "out" 어두워지는 중 → "in" 내 캐릭터 카메라로 넘어간 뒤 밝아지는 중 → "done".
-- 처음은 "done": 화면을 다 만든 뒤에만 띄움 (만들다 오류가 나도 카메라·조작이 잠긴 채 남지 않게)
local stage = "done"
local stageAt = os.clock() -- 지금 단계가 시작된 때
local openedAt = os.clock()
local gui: ScreenGui? = nil
local fade: Frame? = nil
local content: Frame? = nil
local promptLabel: TextLabel? = nil
local hidden: { [ScreenGui]: true } = {} -- 시작 화면이 꺼 둔 다른 화면

-- 움직이는 것들 (update 가 매 프레임 시간에 대한 식으로 바꿈)
type Sparkle = { holder: Frame, scale: UIScale, phase: number, period: number, spin: number }
type Laser = { frame: Frame, base: number, swing: number, speed: number, phase: number }
local moving = {
	logo = nil :: Frame?,
	logoScale = nil :: UIScale?,
	ribbonScale = nil :: UIScale?,
	burst = nil :: Frame?,
	burstScale = nil :: UIScale?,
	play = nil :: Frame?,
	playScale = nil :: UIScale?,
	shines = {} :: { UIGradient },
	sparkles = {} :: { Sparkle },
	lasers = {} :: { Laser },
}
local LOGO_Y = 0 -- 제목 묶음 가운데 높이 (Content 안, 만들 때 정함)

-- 지금 기기에 맞는 '시작' 안내
local function promptText(): string
	if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
		return Lang.t("화면을 터치하면 시작해요")
	elseif UserInputService.GamepadEnabled and not UserInputService.KeyboardEnabled then
		return Lang.t("아무 버튼이나 누르면 시작해요")
	end
	return Lang.t("아무 키나 누르거나 클릭하면 시작해요")
end

-- 다른 ROFLY 화면을 꺼 둠 (나중에 생긴 화면도). 화면 모듈들은 ScreenGui.Enabled 를 바꾸지 않고 판의 Visible 만 바꿈
local function hideOthers()
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	if playerGui == nil then
		return
	end
	for _, child in ipairs(playerGui:GetChildren()) do
		if child:IsA("ScreenGui") and child ~= gui and child.Enabled and string.sub(child.Name, 1, 5) == "Rofly" then
			hidden[child] = true
			child.Enabled = false
		end
	end
end

local function restoreOthers()
	for screen in pairs(hidden) do
		if screen.Parent then
			screen.Enabled = true
		end
	end
	table.clear(hidden)
end

-- 분석 알림을 서버로 (server/Analytics). 신호를 기다리느라 화면이 멈추지 않게 따로 보냄
local function report(key: string, detail: string?)
	task.spawn(function()
		Net.event("Funnel"):FireServer(key, detail)
	end)
end

-- 넘기기 (떠 있는 동안 한 번만. 막 떴을 때의 입력은 무시)
local function accept()
	if stage ~= "open" or os.clock() - openedAt < T.MinShow then
		return
	end
	stage = "out"
	stageAt = os.clock()
	State.emit("Sound", "Press")
	report("Title") -- 분석: 온보딩 '시작 화면 넘김' (server/Analytics)
end

-- 0 → 1 로 튀어나옴 (살짝 넘쳤다가 돌아옴)
local function popIn(t: number, delay: number): number
	local u = math.clamp((t - delay) / POP_SECONDS, 0, 1)
	local back = 1.70158
	return 1 + (back + 1) * (u - 1) ^ 3 + back * (u - 1) ^ 2
end

local function gradient(parent: Instance, top: Color3, bottom: Color3): UIGradient
	return Ui.make("UIGradient", { Color = ColorSequence.new(top, bottom), Rotation = 90, Parent = parent })
end

local function outline(parent: Instance, color: Color3, thickness: number): UIStroke
	return Ui.make("UIStroke", { Color = color, Thickness = thickness, LineJoinMode = Enum.LineJoinMode.Round, Parent = parent })
end

-- 빛 훑기: 흰 띠가 왼쪽 밖(-1)에서 오른쪽 밖(1)으로 지나감 (update 가 Offset 을 옮김)
local function shineGradient(parent: Instance): UIGradient
	local g = Ui.make("UIGradient", {
		Rotation = 18,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.4, 1),
			NumberSequenceKeypoint.new(0.5, 0.25),
			NumberSequenceKeypoint.new(0.6, 1),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Offset = Vector2.new(-1, 0),
		Parent = parent,
	})
	table.insert(moving.shines, g)
	return g
end

-- 큰 글자 한 줄 (칸에 맞춰 엔진이 크기를 정함, maxSize 까지)
local function word(parent: Instance, name: string, text: string, maxSize: number, props: { [string]: any }): TextLabel
	local full: { [string]: any } = {
		TextScaled = true,
		TextStrokeTransparency = 1,
		Font = LOGO_FONT,
	}
	for key, value in pairs(props) do
		full[key] = value
	end
	local label = Ui.label(parent, name, text, maxSize, full)
	Ui.make("UITextSizeConstraint", { MaxTextSize = maxSize, Parent = label })
	return label
end

-- 제목 한 줄: 아래로 비친 입체(짙은 보라) → 노랑→주황 글자(보라 테두리) → 빛 훑기 (같은 칸 세 겹)
local function logoLine(parent: Frame, name: string, text: string, maxSize: number, y: number, height: number)
	local box = { Size = UDim2.fromOffset(LOGO_W, height) }
	local depth = word(parent, name .. "Depth", text, maxSize, {
		Position = UDim2.fromOffset(0, y + 7),
		Size = box.Size,
		TextColor3 = INK_DEEP,
		ZIndex = 1,
	})
	outline(depth, INK_DEEP, 7)
	local face = word(parent, name, text, maxSize, {
		Position = UDim2.fromOffset(0, y),
		Size = box.Size,
		TextColor3 = C.White,
		ZIndex = 2,
	})
	gradient(face, GOLD_TOP, GOLD_BOTTOM)
	outline(face, INK, 6)
	local shine = word(parent, name .. "Shine", text, maxSize, {
		Position = UDim2.fromOffset(0, y),
		Size = box.Size,
		TextColor3 = C.White,
		ZIndex = 3,
	})
	shineGradient(shine)
end

-- 제목 ALL ABOARD! (썸네일과 같은 두 줄, 살짝 기울임). 묶음 가운데를 중심으로 튀어나오고 숨 쉼
local function buildLogo(parent: Frame, centerY: number)
	local logo = Ui.frame(parent, "Logo", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(COLUMN / 2, centerY),
		Size = UDim2.fromOffset(LOGO_W, LOGO_H),
		Rotation = LOGO_TILT,
		ZIndex = 4,
	})
	moving.logo = logo
	moving.logoScale = Ui.make("UIScale", { Scale = 0.001, Parent = logo })
	logoLine(logo, "LogoTop", "ALL", 64, 0, 66)
	logoLine(logo, "LogoMain", "ABOARD!", 100, 62, 102)
end

-- 한국어 화면: 제목 밑 빨간 띠 '모두 탑승!' (썸네일 한국어판처럼). 양 끝은 접힌 띠 꼬리
local function buildRibbon(parent: Frame, centerY: number)
	local ribbon = Ui.frame(parent, "Ribbon", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(COLUMN / 2, centerY),
		Size = UDim2.fromOffset(RIBBON_W, RIBBON_H),
		Rotation = -3,
		ZIndex = 4,
	})
	moving.ribbonScale = Ui.make("UIScale", { Scale = 0.001, Parent = ribbon })
	for side = -1, 1, 2 do
		local tail = Ui.frame(ribbon, "RibbonTail", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, side * (RIBBON_W / 2 + 4), 0.5, 8),
			Size = UDim2.fromOffset(56, RIBBON_H - 8),
			BackgroundColor3 = RIBBON_DEEP,
			BackgroundTransparency = 0,
			ZIndex = 1,
		})
		Ui.corner(tail, 4)
	end
	local band = Ui.frame(ribbon, "RibbonBand", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = C.White,
		BackgroundTransparency = 0,
		ZIndex = 2,
	})
	Ui.corner(band, 6)
	gradient(band, RIBBON_TOP, RIBBON_BOTTOM)
	outline(band, RIBBON_DEEP, 3)
	local text = word(ribbon, "RibbonText", Lang.t("모두 탑승!"), 34, {
		Size = UDim2.new(1, -40, 1, -10),
		Position = UDim2.fromOffset(20, 5),
		Font = HANGUL_FONT,
		TextColor3 = C.White,
		ZIndex = 3,
	})
	outline(text, RIBBON_DEEP, 3)
end

-- 알약 모양 둘레를 고르게 count 곳: (x, y, 바깥 방향 x, y) — 말풍선 가운데 기준
local function pillPoints(width: number, height: number, count: number): { { number } }
	local r = height / 2
	local straight = width - height
	local arc = math.pi * r
	local perimeter = 2 * straight + 2 * arc
	local points = {}
	for i = 0, count - 1 do
		local s = (i + 0.5) / count * perimeter
		local x, y, nx, ny
		if s < straight then -- 위 변 (왼쪽 → 오른쪽)
			x, y, nx, ny = -straight / 2 + s, -r, 0, -1
		elseif s < straight + arc then -- 오른쪽 반원 (위 → 아래)
			local a = -math.pi / 2 + (s - straight) / r
			nx, ny = math.cos(a), math.sin(a)
			x, y = straight / 2 + nx * r, ny * r
		elseif s < 2 * straight + arc then -- 아래 변 (오른쪽 → 왼쪽)
			x, y, nx, ny = straight / 2 - (s - straight - arc), r, 0, 1
		else -- 왼쪽 반원 (아래 → 위)
			local a = math.pi / 2 + (s - 2 * straight - arc) / r
			nx, ny = math.cos(a), math.sin(a)
			x, y = -straight / 2 + nx * r, ny * r
		end
		table.insert(points, { x, y, nx, ny })
	end
	return points
end

-- 뾰족한 만화 풍선 한 겹: 알약 몸통 + 둘레의 마름모(꼭짓점이 바깥을 향함). 크기가 들쭉날쭉해야 만화 느낌
local SPIKES = { 40, 30, 48, 34, 44, 28, 50, 36 }
local function burstLayer(parent: Frame, name: string, color: Color3, grow: number, shift: Vector2, zIndex: number)
	local cx, cy = BURST_W / 2 + BURST_PAD + shift.X, BURST_H / 2 + BURST_PAD + shift.Y
	local body = Ui.frame(parent, name, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(cx, cy),
		Size = UDim2.fromOffset(BURST_W + grow, BURST_H + grow),
		BackgroundColor3 = color,
		BackgroundTransparency = 0,
		ZIndex = zIndex,
	})
	Ui.make("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = body })
	for index, point in ipairs(pillPoints(BURST_W, BURST_H, 18)) do
		local size = SPIKES[(index - 1) % #SPIKES + 1] + grow
		local angle = math.deg(math.atan2(point[4], point[3]))
		local inset = size * 0.2 - grow / 2
		Ui.frame(parent, name .. "Spike", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(cx + point[1] - point[3] * inset, cy + point[2] - point[4] * inset),
			Size = UDim2.fromOffset(size, size),
			Rotation = angle - 45, -- 꼭짓점 하나가 바깥 방향
			BackgroundColor3 = color,
			BackgroundTransparency = 0,
			ZIndex = zIndex,
		})
	end
end

-- 말풍선: 금색 그림자 겹 + 흰 겹, 그 위에 '행성 폭발!' (빨강) / LOCK IN! (남색, 크게)
local function buildBurst(parent: Frame, centerY: number)
	local burst = Ui.frame(parent, "Burst", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(COLUMN / 2 + 12, centerY),
		Size = UDim2.fromOffset(BURST_W + 2 * BURST_PAD, BURST_H + 2 * BURST_PAD),
		Rotation = BURST_TILT,
		ZIndex = 4,
	})
	moving.burst = burst
	moving.burstScale = Ui.make("UIScale", { Scale = 0.001, Parent = burst })
	burstLayer(burst, "BurstEdge", BURST_GOLD, 6, Vector2.new(7, 8), 1)
	burstLayer(burst, "BurstBody", C.White, 0, Vector2.zero, 2)
	local korean = Lang.Code == "ko"
	local top = word(burst, "BurstTop", Lang.t("행성 폭발!"), if korean then 44 else 40, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, -28),
		Size = UDim2.fromOffset(BURST_W - 60, 48),
		Font = if korean then HANGUL_FONT else LOGO_FONT,
		TextColor3 = BURST_RED,
		ZIndex = 3,
	})
	outline(top, BURST_RED_EDGE, 2.5)
	word(burst, "BurstMain", "LOCK IN!", 66, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, 26),
		Size = UDim2.fromOffset(BURST_W - 80, 66),
		TextColor3 = BURST_INK,
		ZIndex = 3,
	})
end

-- 초록 PLAY! 버튼 (보이기만 함: 클릭·터치는 화면 전체 버튼 TitleStart 가 받음). 아래 턱 + 그라데이션 + 빛 훑기
local function buildPlay(root: Frame)
	local play = Ui.frame(root, "Play", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0, LEFT + COLUMN / 2, 1, -PLAY_BOTTOM_GAP),
		Size = UDim2.fromOffset(PLAY_W, PLAY_H),
		ZIndex = 4,
	})
	moving.play = play
	moving.playScale = Ui.make("UIScale", { Scale = 0.001, Parent = play })
	local lip = Ui.frame(play, "PlayLip", {
		Position = UDim2.fromOffset(0, 7),
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = PLAY_INK,
		BackgroundTransparency = 0,
		ZIndex = 1,
	})
	Ui.make("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = lip })
	local face = Ui.frame(play, "PlayFace", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = C.White,
		BackgroundTransparency = 0,
		ZIndex = 2,
	})
	Ui.make("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = face })
	gradient(face, PLAY_TOP, PLAY_BOTTOM)
	outline(face, PLAY_INK, 4)
	local gloss = Ui.frame(play, "PlayShine", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = C.White,
		BackgroundTransparency = 0,
		ZIndex = 3,
	})
	Ui.make("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = gloss })
	shineGradient(gloss)
	local korean = Lang.Code == "ko"
	local label = word(play, "PlayText", Lang.t("플레이!"), if korean then 40 else 54, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -56, 1, -18),
		Font = if korean then HANGUL_FONT else LOGO_FONT,
		TextColor3 = C.White,
		ZIndex = 4,
	})
	outline(label, PLAY_INK, 3)
end

-- 네 갈래 반짝이 (가로·세로 빛줄기 + 가운데 점). 자리는 parent 안 (x, y)
local function sparkle(parent: Frame, x: number, y: number, size: number, phase: number)
	local holder = Ui.frame(parent, "Sparkle", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(size, size),
		ZIndex = 6,
	})
	local fadeEnds = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.5, 0),
		NumberSequenceKeypoint.new(1, 1),
	})
	for _, vertical in ipairs({ false, true }) do
		local bar = Ui.frame(holder, "SparkleRay", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = if vertical then UDim2.new(0, 5, 1, 0) else UDim2.new(1, 0, 0, 5),
			BackgroundColor3 = C.White,
			BackgroundTransparency = 0,
			ZIndex = 6,
		})
		Ui.make("UIGradient", { Transparency = fadeEnds, Rotation = if vertical then 90 else 0, Parent = bar })
	end
	local dot = Ui.frame(holder, "SparkleCore", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.34, 0.34),
		BackgroundColor3 = Color3.fromRGB(255, 236, 150),
		BackgroundTransparency = 0,
		ZIndex = 6,
	})
	Ui.make("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = dot })
	table.insert(moving.sparkles, {
		holder = holder,
		scale = Ui.make("UIScale", { Scale = 0.001, Parent = holder }),
		phase = phase,
		period = 1.6 + (phase * 7) % 0.9,
		spin = if phase * 10 % 2 < 1 then 40 else -40,
	})
end

-- 뒤에 흔들리는 네온 레이저 (썸네일처럼 화면 아래 구석에서 위로). 축을 중심으로 돌도록 두 배 길이 막대의 한쪽 반만 보임
local function buildLasers(root: Frame)
	local holder = Ui.frame(root, "Lasers", {
		Size = UDim2.fromScale(1, 1),
		ClipsDescendants = true,
		ZIndex = 2,
	})
	local count = math.clamp(math.floor(T.Lasers or 0), 0, #LASER_COLORS)
	for index = 1, count do
		local fromLeft = index % 2 == 1
		local base = if fromLeft then -52 - (index - 1) * 6 else -128 + (index - 2) * 6
		local color = LASER_COLORS[index]
		for _, glow in ipairs({ true, false }) do
			local beam = Ui.frame(holder, if glow then "LaserGlow" else "Laser", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(if fromLeft then 0.02 + 0.06 * index else 0.98 - 0.06 * index, 1.04),
				Size = UDim2.fromOffset(3200, if glow then 14 else 3),
				Rotation = base,
				BackgroundColor3 = color,
				BackgroundTransparency = 0,
				ZIndex = 2,
			})
			-- 막대 오른쪽 반(바깥으로 뻗는 쪽)만, 멀어질수록 옅게
			Ui.make("UIGradient", {
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1),
					NumberSequenceKeypoint.new(0.5, 1),
					NumberSequenceKeypoint.new(0.501, if glow then 0.86 else 0.4),
					NumberSequenceKeypoint.new(0.75, if glow then 0.93 else 0.7),
					NumberSequenceKeypoint.new(1, 1),
				}),
				Parent = beam,
			})
			table.insert(moving.lasers, { frame = beam, base = base, swing = 7, speed = 0.21 + index * 0.05, phase = index * 1.7 })
		end
	end
end

local function build()
	local screen, root = Ui.screen(SCREEN_NAME, 30)
	gui = screen
	table.clear(moving.shines)
	table.clear(moving.sparkles)
	table.clear(moving.lasers)
	moving.ribbonScale = nil

	-- 글자 뒤 그늘: 왼쪽(제목)과 아래(시작 안내)만 보랏빛으로. 로켓이 도는 오른쪽은 그대로.
	-- 둘 다 화면 전체 크기 + UIGradient: 휴대폰 노치·홈 바 쪽(안전 영역 밖)은 화면 전체 크기 GUI 만 이어서 그려지므로,
	-- 왼쪽 0.6 폭 판으로 만들면 노치 쪽에 그늘이 끊긴 띠가 생김
	local shade = Ui.frame(root, "Shade", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = SHADE,
		BackgroundTransparency = 0,
		ZIndex = 1,
	})
	Ui.make("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.3),
			NumberSequenceKeypoint.new(0.35, 0.62),
			NumberSequenceKeypoint.new(0.62, 1),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Parent = shade,
	})
	local bottomShade = Ui.frame(root, "BottomShade", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = SHADE,
		BackgroundTransparency = 0,
		ZIndex = 1,
	})
	Ui.make("UIGradient", {
		Rotation = 90,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.76, 1),
			NumberSequenceKeypoint.new(1, 0.45),
		}),
		Parent = bottomShade,
	})
	buildLasers(root)

	-- 왼쪽 묶음: 제목 → (한국어) 빨간 띠 → 말풍선. 화면 세로 가운데보다 살짝 위
	local korean = Lang.Code == "ko"
	local logoHeight = LOGO_H * LOGO_SCALE
	local ribbonY = logoHeight + 4 + RIBBON_H / 2
	local burstTop = if korean then ribbonY + RIBBON_H / 2 + 2 else logoHeight - 6
	local burstY = burstTop + BURST_H / 2 + BURST_PAD
	local height = burstY + BURST_H / 2 + BURST_PAD
	local box = Ui.frame(root, "Content", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, LEFT, 0.44, 0),
		Size = UDim2.fromOffset(COLUMN, height),
		ZIndex = 3,
	})
	content = box
	LOGO_Y = logoHeight / 2
	buildLogo(box, LOGO_Y)
	if korean then
		buildRibbon(box, ribbonY)
	end
	buildBurst(box, burstY)
	sparkle(box, COLUMN / 2 + 236, 22, 52, 0.1)
	sparkle(box, COLUMN / 2 - 250, logoHeight * 0.6, 40, 0.55)
	sparkle(box, COLUMN / 2 + 250, logoHeight - 4, 34, 0.85)
	sparkle(box, COLUMN / 2 + 246, burstY - BURST_H / 2 - 4, 42, 0.35)
	sparkle(box, COLUMN / 2 - 222, burstY + BURST_H / 2 + 12, 36, 0.7)

	-- 아래 왼쪽: PLAY 버튼, 그 밑에 작게 시작 안내 (상자 없이 글자만, 은은하게 숨 쉼)
	buildPlay(root)
	local prompt = promptText()
	promptLabel = Ui.label(root, "Prompt", prompt, Ui.fitText(prompt, 18, 14, 560, nil, Ui.FontLight), {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0, LEFT + COLUMN / 2, 1, -PROMPT_BOTTOM_GAP),
		Size = UDim2.fromOffset(560, 26),
		Font = Ui.FontLight,
		TextColor3 = C.Text,
		TextStrokeTransparency = 0.6,
		ZIndex = 4,
	})

	-- 화면 전체를 덮는 투명 버튼: 클릭·터치는 어디를 눌러도 넘김 (Modal: 1인칭·시프트 락이어도 마우스가 풀림)
	local start = Ui.make("TextButton", {
		Name = "TitleStart",
		Text = "",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		Modal = true,
		ZIndex = 15,
		Parent = root,
	})
	start.Activated:Connect(function()
		accept()
	end)

	fade = Ui.frame(root, "Fade", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = C.Black,
		BackgroundTransparency = 1,
		ZIndex = 20,
	})
end

-- 움직임 한 장면 (t = 뜬 뒤 지난 초). 넘기는 중(pressed)이면 PLAY 가 꾹 눌린 모양
local function animate(t: number, pressed: boolean)
	local tau = math.pi * 2
	local logo, logoScale = moving.logo, moving.logoScale
	if logo and logoScale then
		local bob = math.sin(t * tau / BOB_SECONDS)
		logoScale.Scale = math.max(LOGO_SCALE * popIn(t, 0) * (1 + 0.016 * bob), 0.001)
		logo.Position = UDim2.fromOffset(COLUMN / 2, LOGO_Y + 4 * math.sin(t * tau / BOB_SECONDS + 1.2))
	end
	-- 빛 훑기: 제목은 0.8초부터 SHINE_EVERY 마다, 버튼은 반 박자 늦게
	for index, g in ipairs(moving.shines) do
		local start = if index == #moving.shines then 0.8 + SHINE_EVERY / 2 else 0.8
		local u = if t > start then ((t - start) % SHINE_EVERY) / SHINE_SECONDS else 2
		g.Offset = Vector2.new(if u <= 1 then -1 + 2 * u else -1, 0)
	end
	if moving.ribbonScale then
		moving.ribbonScale.Scale = math.max(popIn(t, RIBBON_DELAY), 0.001)
	end
	local burst, burstScale = moving.burst, moving.burstScale
	if burst and burstScale then
		local beat = (t - 1.2) % BEAT_EVERY
		local punch = if t > 1.2 and beat < 0.3 then math.sin(beat / 0.3 * math.pi) else 0
		burstScale.Scale = math.max(popIn(t, BURST_DELAY) * (1 + 0.08 * punch), 0.001)
		burst.Rotation = BURST_TILT + 1.8 * math.sin(t * tau / 1.9) - 3 * punch
	end
	local playScale = moving.playScale
	if playScale then
		local beat = 0.5 - 0.5 * math.cos(t * tau / 1.1)
		playScale.Scale = if pressed then 0.9 else math.max(popIn(t, PLAY_DELAY) * (1 + 0.05 * beat), 0.001)
	end
	for _, s in ipairs(moving.sparkles) do
		local wave = math.sin(((t / s.period) + s.phase) * tau)
		s.scale.Scale = math.max(wave, 0) ^ 3 * popIn(t, 0.3) + 0.001
		s.holder.Rotation = t * s.spin
	end
	for _, laser in ipairs(moving.lasers) do
		laser.frame.Rotation = laser.base + laser.swing * math.sin(t * laser.speed * tau + laser.phase)
	end
end

-- 시작 화면이 카메라를 쓰는 동안(떠 있을 때와 어두워지는 동안) 돌아가는 카메라 자리. 끝나면 nil (CameraRig 가 기본 카메라로 돌려줌).
-- 로켓 축 둘레를 OrbitSeconds 에 한 바퀴. 로켓 축이 화면 가로 RocketScreenX 에 오게 옆으로 돌려서 왼쪽 글자를 피함
function TitleScreen.camera(clock: number): CFrame?
	if stage ~= "open" and stage ~= "out" then
		return nil
	end
	local angle = math.rad(T.StartAngle) + (clock - openedAt) / T.OrbitSeconds * math.pi * 2
	local eye = Vector3.new(math.cos(angle) * T.Radius, T.Height, math.sin(angle) * T.Radius)
	local toTarget = Vector3.new(0, T.LookY, 0) - eye
	local across = Vector3.new(toTarget.X, 0, toTarget.Z)
	local yaw = math.atan2(-across.X, -across.Z)
	local pitch = math.atan2(toTarget.Y, across.Magnitude)
	local camera = Workspace.CurrentCamera
	local viewport = if camera then camera.ViewportSize else Vector2.new(16, 9)
	if viewport.X > 0 and viewport.Y > 0 then
		local spread = math.tan(math.rad(FIELD_OF_VIEW) / 2) * viewport.X / viewport.Y
		yaw += math.atan((2 * T.RocketScreenX - 1) * spread)
	end
	return CFrame.new(eye) * CFrame.fromOrientation(pitch, yaw, 0)
end

-- 시작 화면이 떠 있는지 (넘어가는 중 포함, 다 밝아질 때까지)
function TitleScreen.active(): boolean
	return stage ~= "done"
end

function TitleScreen.init()
	if not T.Enabled then
		report("Title") -- 시작 화면이 없으면 넘긴 것으로 (온보딩 다음 단계가 막히지 않게)
		return
	end
	local ok, message = pcall(build)
	if not ok then
		if gui then
			gui:Destroy()
			gui = nil
		end
		warn("[ROFLY] 시작 화면을 만들지 못해 건너뜁니다: " .. tostring(message))
		report("Title")
		return
	end
	openedAt = os.clock()
	stageAt = openedAt
	stage = "open"
	hideOthers()
	UserInputService.InputBegan:Connect(function(input: InputObject)
		if stage ~= "open" or State.typing() then
			return
		end
		local menuOpen = false
		pcall(function()
			menuOpen = GuiService.MenuIsOpen
		end)
		if menuOpen then
			return
		end
		local kind = input.UserInputType
		if kind == Enum.UserInputType.Keyboard then
			if not IGNORED_KEYS[input.KeyCode.Name] then
				accept()
			end
		elseif string.sub(kind.Name, 1, 7) == "Gamepad" then
			accept()
		end
		-- 마우스 클릭·터치는 화면 전체 버튼(TitleStart)이 받음
	end)
	UserInputService.LastInputTypeChanged:Connect(function()
		local label = promptLabel
		if label and stage == "open" then
			local text = promptText()
			label.Text = text
			label.TextSize = Ui.fitText(text, 20, 15, 560, nil, Ui.FontLight)
		end
	end)
end

function TitleScreen.update(_dt: number)
	if stage == "done" then
		return
	end
	local clock = os.clock()
	if stage == "open" then
		hideOthers()
		animate(clock - openedAt, false)
		local label = promptLabel
		if label then
			local wave = 0.5 - 0.5 * math.cos((clock - openedAt) / PULSE_SECONDS * math.pi * 2)
			label.TextTransparency = 0.1 + 0.45 * wave
		end
	elseif stage == "out" then
		hideOthers()
		animate(clock - openedAt, true)
		local u = math.clamp((clock - stageAt) / math.max(T.FadeOut, 0.01), 0, 1)
		if fade then
			fade.BackgroundTransparency = 1 - u
		end
		if u >= 1 then
			-- 다 어두워짐: 이 프레임부터 CameraRig 가 내 캐릭터 카메라로 돌려줌. 글자는 치우고 다른 화면은 다시 켬
			stage = "in"
			stageAt = clock
			if content then
				content.Visible = false
			end
			local root = fade and fade.Parent
			if root then
				for _, child in ipairs(root:GetChildren()) do
					if child:IsA("GuiObject") and child ~= fade then
						child.Visible = false
					end
				end
			end
			restoreOthers()
		end
	elseif stage == "in" then
		local u = math.clamp((clock - stageAt) / math.max(T.FadeIn, 0.01), 0, 1)
		if fade then
			fade.BackgroundTransparency = u
		end
		if u >= 1 then
			stage = "done"
			if gui then
				gui:Destroy()
				gui = nil
			end
		end
	end
end

return TitleScreen
