-- 시작 화면 (Nick 12-09 "서버 참가하면 바로 시작하지 않고 로켓을 둘러보는 시점에서 시작 뷰", "로켓 내부 말고 밖에서",
-- "360도 회전하는 화면, 거기에 설명이나 간단한 안내 등도 넣고 타이틀"): 들어오면 카메라가 로켓 바깥을 천천히 360도 돌고,
-- 왼쪽에 제목 그림(ALL ABOARD!)과 제목만큼 큰 두 줄 '행성이 무너지고 있다! / 지금 바로 탈출하라!', 아래 가운데에 작게
-- '아무 키나 누르면 시작' (Nick 12-10 "플레이 방법은 빼줘", "레트로 느낌 말고 세련된 이미지를 직접 생성해서",
-- "좀 더 긴박한 것 같은 문구, 타이틀과 비슷한 크기로").
-- 제목 그림은 GPT 로 만든 배경 투명 PNG (Config.Title.LogoImage). 비어 있으면 굵은 글자 제목.
-- 아무 키·클릭(휴대폰은 화면 터치, 게임패드는 아무 버튼)이면 화면이 잠깐 어두워졌다가 내 캐릭터 뒤 카메라로 넘어갑니다.
--  · 카메라와 조작 잠금은 CameraRig 가 맡음: 떠 있는 동안 TitleScreen.camera() 가 돌아가는 카메라 자리를 주고,
--    화면이 다 어두워지는 순간 nil 을 돌려주면 CameraRig 가 내 캐릭터 뒤 기본 카메라로 돌려줌.
--  · 떠 있는 동안 다른 ROFLY 화면(이름이 Rofly 로 시작하는 ScreenGui)은 꺼 두었다가, 넘어가면 원래대로 켬.
--  · 한 번 넘기면 그 접속 동안 다시 뜨지 않음 (리스폰·다음 판에도). 판 도중에 들어왔으면 넘긴 뒤 선실에서 관전.
-- 폰 사양: 파트 없이 그림 한 장·글자·Frame 몇 개뿐이고, 카메라는 매 프레임 계산만 함. 값은 Config.Title.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Lang = require(Shared:WaitForChild("Lang"))

local State = require(script.Parent:WaitForChild("State"))
local Ui = require(script.Parent:WaitForChild("Ui"))

local TitleScreen = {}

local T = Config.Title
local C = Ui.Colors
local player = Players.LocalPlayer

local SCREEN_NAME = "RoflyTitle"
local FIELD_OF_VIEW = 70 -- CameraRig 와 같은 세로 시야각
local LOGO_FONT = Enum.Font.GothamBlack -- 제목 그림이 없을 때의 글자 제목
local LOGO_EDGE = Color3.fromRGB(14, 17, 26) -- 글자 제목 테두리 (UI 판 색)
local LEFT = 64 -- 왼쪽 글자 묶음의 왼쪽 끝 (기준 화면 단위)
local TEXT_WIDTH = 620 -- 왼쪽 묶음 폭 (로켓 축이 화면 가로 RocketScreenX 라서 그 왼쪽까지만)
local TAGLINE_SIZE = 52 -- 두 줄 문구 글자 크기 (제목 그림의 ALL 과 비슷하게)
local TAGLINE_MIN = 30 -- 영어가 길면 여기까지 줄임 (두 줄 같은 크기로)
local TAGLINE_GAP = 6 -- 줄 사이
local ALARM = Color3.fromRGB(255, 92, 72) -- 둘째 줄 '지금 바로 탈출하라!' (경보 빛)
local PULSE_SECONDS = 2.4 -- '시작' 글자가 은은하게 숨 쉬는 주기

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

-- 넘기기 (떠 있는 동안 한 번만. 막 떴을 때의 입력은 무시)
local function accept()
	if stage ~= "open" or os.clock() - openedAt < T.MinShow then
		return
	end
	stage = "out"
	stageAt = os.clock()
	State.emit("Sound", "Press")
end

-- 제목: GPT 로 만든 로고 그림 (LogoImage) 한 장. 그림이 없으면 굵은 흰 글자 한 줄
local function buildLogo(parent: Instance)
	local width, height = T.LogoSize[1], T.LogoSize[2]
	if T.LogoImage ~= "" then
		Ui.make("ImageLabel", {
			Name = "Logo",
			Image = T.LogoImage,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ScaleType = Enum.ScaleType.Fit,
			Size = UDim2.fromOffset(width, height),
			Parent = parent,
		})
		return
	end
	local label = Ui.label(parent, "Logo", "ALL ABOARD!", 96, {
		Size = UDim2.fromOffset(width, height),
		Font = LOGO_FONT,
		TextScaled = true,
		TextColor3 = C.White,
		TextStrokeTransparency = 1,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	Ui.make("UITextSizeConstraint", { MaxTextSize = 96, Parent = label })
	Ui.make("UIStroke", { Color = LOGO_EDGE, Thickness = 3, Parent = label })
end

local function build()
	local screen, root = Ui.screen(SCREEN_NAME, 30)
	gui = screen

	-- 글자 뒤 그늘: 왼쪽(제목)과 아래(시작 안내)만 살짝. 로켓이 도는 오른쪽은 그대로.
	-- 둘 다 화면 전체 크기 + UIGradient: 휴대폰 노치·홈 바 쪽(안전 영역 밖)은 화면 전체 크기 GUI 만 이어서 그려지므로,
	-- 왼쪽 0.6 폭 판으로 만들면 노치 쪽에 그늘이 끊긴 띠가 생김
	local shade = Ui.frame(root, "Shade", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = C.Panel,
		BackgroundTransparency = 0,
	})
	Ui.make("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.35),
			NumberSequenceKeypoint.new(0.33, 0.7),
			NumberSequenceKeypoint.new(0.6, 1),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Parent = shade,
	})
	local bottomShade = Ui.frame(root, "BottomShade", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = C.Panel,
		BackgroundTransparency = 0,
	})
	Ui.make("UIGradient", {
		Rotation = 90,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.79, 1),
			NumberSequenceKeypoint.new(1, 0.5),
		}),
		Parent = bottomShade,
	})

	-- 왼쪽 가운데: 제목 그림 + 두 줄 문구 (Nick 12-10: 이것만, 문구는 긴박하게·제목만큼 크게)
	local width, height = T.LogoSize[1], T.LogoSize[2]
	local lines = { Lang.t("행성이 무너지고 있다!"), Lang.t("지금 바로 탈출하라!") }
	-- 두 줄은 같은 크기: 영어에서 한 줄이라도 칸을 넘으면 둘 다 같이 줄임
	local size = TAGLINE_SIZE
	for _, text in ipairs(lines) do
		size = math.min(size, Ui.fitText(text, TAGLINE_SIZE, TAGLINE_MIN, TEXT_WIDTH - 8, nil, LOGO_FONT))
	end
	local lineHeight = TAGLINE_SIZE + TAGLINE_GAP
	local box = Ui.frame(root, "Content", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, LEFT, 0.45, 0),
		Size = UDim2.fromOffset(math.max(width, TEXT_WIDTH), height + 10 + lineHeight * #lines),
	})
	content = box
	buildLogo(box)
	for index, text in ipairs(lines) do
		local line = Ui.label(box, if index == 1 then "Story" else "Alarm", text, size, {
			Position = UDim2.fromOffset(4, height + 10 + (index - 1) * lineHeight),
			Size = UDim2.fromOffset(TEXT_WIDTH - 8, lineHeight),
			Font = LOGO_FONT,
			TextColor3 = if index == 1 then C.Text else ALARM,
			TextStrokeTransparency = 1,
			TextXAlignment = Enum.TextXAlignment.Left,
		})
		Ui.make("UIStroke", { Color = LOGO_EDGE, Thickness = 2.5, Parent = line })
	end

	-- 아래 가운데: 시작 안내 (상자 없이 글자만, 은은하게 숨 쉼)
	local prompt = promptText()
	promptLabel = Ui.label(root, "Prompt", prompt, Ui.fitText(prompt, 20, 15, 560, nil, Ui.FontLight), {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -44),
		Size = UDim2.fromOffset(560, 30),
		Font = Ui.FontLight,
		TextColor3 = C.Text,
		TextStrokeTransparency = 0.6,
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
		return
	end
	local ok, message = pcall(build)
	if not ok then
		if gui then
			gui:Destroy()
			gui = nil
		end
		warn("[ROFLY] 시작 화면을 만들지 못해 건너뜁니다: " .. tostring(message))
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
		local label = promptLabel
		if label then
			local wave = 0.5 - 0.5 * math.cos((clock - openedAt) / PULSE_SECONDS * math.pi * 2)
			label.TextTransparency = 0.1 + 0.45 * wave
		end
	elseif stage == "out" then
		hideOthers()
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
