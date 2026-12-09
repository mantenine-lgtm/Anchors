-- 시작 화면 (Nick 12-09 "서버 참가하면 바로 시작하지 않고 로켓을 둘러보는 시점에서 시작 뷰", "로켓 내부 말고 밖에서",
-- "360도 회전하는 화면, 거기에 설명이나 간단한 안내 등도 넣고 타이틀"): 들어오면 카메라가 로켓 바깥을 천천히 360도 돌고,
-- 왼쪽에 제목(ALL ABOARD!)·한 줄 설명·플레이 방법 4줄, 아래 가운데에 '아무 키나 누르면 시작'.
-- 아무 키·클릭(휴대폰은 화면 터치, 게임패드는 아무 버튼)이면 화면이 잠깐 어두워졌다가 내 캐릭터 뒤 카메라로 넘어갑니다.
--  · 카메라와 조작 잠금은 CameraRig 가 맡음: 떠 있는 동안 TitleScreen.camera() 가 돌아가는 카메라 자리를 주고,
--    화면이 다 어두워지는 순간 nil 을 돌려주면 CameraRig 가 내 캐릭터 뒤 기본 카메라로 돌려줌.
--  · 떠 있는 동안 다른 ROFLY 화면(이름이 Rofly 로 시작하는 ScreenGui)은 꺼 두었다가, 넘어가면 원래대로 켬.
--  · 한 번 넘기면 그 접속 동안 다시 뜨지 않음 (리스폰·다음 판에도). 판 도중에 들어왔으면 넘긴 뒤 선실에서 관전.
-- 폰 사양: 파트 없이 화면 글자와 Frame 몇 개뿐이고, 카메라는 매 프레임 계산만 함. 값은 Config.Title.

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
local LOGO_FONT = Enum.Font.LuckiestGuy -- 게임 썸네일의 굵은 제목 글꼴과 비슷하게 (영어 글자만)
local LOGO_TOP = Color3.fromRGB(255, 240, 120)
local LOGO_MID = Color3.fromRGB(255, 196, 60)
local LOGO_BOTTOM = Color3.fromRGB(255, 138, 40)
local LOGO_EDGE = Color3.fromRGB(48, 18, 72)
local RIBBON = Color3.fromRGB(222, 50, 64)
local RIBBON_EDGE = Color3.fromRGB(120, 18, 40)
local PULSE_SECONDS = 1.6 -- '시작' 글자가 깜빡이는 주기

-- 넘기기에 쓰지 않는 키: Roblox 메뉴(Esc)·채팅(/)·창 전환·화면 캡처·개발자 콘솔 등
local IGNORED_KEYS = {
	Escape = true, Slash = true, Tab = true, Unknown = true, Print = true,
	LeftSuper = true, RightSuper = true, LeftMeta = true, RightMeta = true,
	F1 = true, F2 = true, F3 = true, F4 = true, F5 = true, F6 = true, F7 = true, F8 = true, F9 = true, F10 = true, F11 = true, F12 = true,
}

-- 플레이 방법 (색, 제목, 설명): 화면을 만들 때 내 언어로
local function steps(): { { any } }
	return {
		{ C.Cyan, Lang.t("탑승"), Lang.t("엘리베이터로 올라가 브릿지를 건너 로켓에 타요") },
		{ C.Green, Lang.t("조립"), Lang.t("내 부품을 로켓 칸에 꽂아 힘을 모아요") },
		{ C.Yellow, Lang.t("비행"), Lang.t("화면에 뜨는 방향 미션을 다 같이 맞혀요") },
		{ C.Orange, Lang.t("보상"), Lang.t("멀리 갈수록 코인! 뽑기로 더 센 부품을 얻어요") },
	}
end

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

-- 굵은 제목 한 줄: 그림자 + 노랑→주황 글자 + 진보라 테두리. 글자 크기는 칸에 맞춤 (TextScaled)
local function logoLine(parent: Instance, name: string, text: string, y: number, height: number)
	local shadow = Ui.label(parent, name .. "Shadow", text, 100, {
		Position = UDim2.fromOffset(5, y + 7),
		Size = UDim2.new(1, 0, 0, height),
		Font = LOGO_FONT,
		TextScaled = true,
		TextColor3 = LOGO_EDGE,
		TextStrokeTransparency = 1,
	})
	Ui.make("UITextSizeConstraint", { MaxTextSize = 100, Parent = shadow })
	local label = Ui.label(parent, name, text, 100, {
		Position = UDim2.fromOffset(0, y),
		Size = UDim2.new(1, 0, 0, height),
		Font = LOGO_FONT,
		TextScaled = true,
		TextColor3 = C.White,
		TextStrokeTransparency = 1,
	})
	Ui.make("UITextSizeConstraint", { MaxTextSize = 100, Parent = label })
	Ui.make("UIGradient", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, LOGO_TOP),
			ColorSequenceKeypoint.new(0.55, LOGO_MID),
			ColorSequenceKeypoint.new(1, LOGO_BOTTOM),
		}),
		Rotation = 90,
		Parent = label,
	})
	Ui.make("UIStroke", { Color = LOGO_EDGE, Thickness = 4, Parent = label })
end

local function build()
	local screen, root = Ui.screen(SCREEN_NAME, 30)
	gui = screen

	-- 글자 뒤 그늘: 왼쪽(제목·안내)과 아래(시작 안내). 로켓이 도는 오른쪽은 그대로
	local shade = Ui.frame(root, "Shade", {
		Size = UDim2.fromScale(0.62, 1),
		BackgroundColor3 = C.Black,
		BackgroundTransparency = 0,
	})
	Ui.make("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.25),
			NumberSequenceKeypoint.new(0.6, 0.55),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Parent = shade,
	})
	local bottomShade = Ui.frame(root, "BottomShade", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 170),
		BackgroundColor3 = C.Black,
		BackgroundTransparency = 0,
	})
	Ui.make("UIGradient", { Rotation = 90, Transparency = NumberSequence.new(1, 0.4), Parent = bottomShade })

	local box = Ui.frame(root, "Content", {
		Position = UDim2.fromOffset(56, 30),
		Size = UDim2.fromOffset(480, 600),
	})
	content = box

	-- 제목: 게임 이름 ALL ABOARD! (썸네일처럼 두 줄) + 빨간 띠
	local logo = Ui.frame(box, "Logo", { Position = UDim2.fromOffset(10, 0), Size = UDim2.fromOffset(460, 166) })
	logoLine(logo, "LogoTop", "ALL", 0, 62)
	logoLine(logo, "LogoMain", "ABOARD!", 54, 104)
	local ribbonText = Lang.t("모두 탑승!")
	local ribbon = Ui.frame(logo, "Ribbon", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 168),
		Size = UDim2.fromOffset(300, 48),
		Rotation = -3,
		BackgroundColor3 = RIBBON,
		BackgroundTransparency = 0,
	})
	Ui.corner(ribbon, 6)
	Ui.stroke(ribbon, RIBBON_EDGE, 3, 0)
	Ui.label(ribbon, "RibbonText", ribbonText, Ui.fitText(ribbonText, 30, 18, 280), {
		TextStrokeTransparency = 0.3,
	})

	-- 한 줄 설명
	local story = Lang.t("행성이 무너지고 있어요! 다 함께 로켓을 조립해서 최대한 멀리 탈출하세요.")
	Ui.label(box, "Story", story, Ui.fitText(story, 20, 14, 470, 54), {
		Position = UDim2.fromOffset(4, 236),
		Size = UDim2.fromOffset(470, 54),
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextStrokeTransparency = 0.4,
	})

	-- 플레이 방법 4줄
	local guide = Ui.panel(box, "Guide", {
		Position = UDim2.fromOffset(0, 300),
		Size = UDim2.fromOffset(480, 262),
		BackgroundTransparency = 0.3,
	})
	Ui.stroke(guide, C.Line, 2, 0.2)
	local header = Lang.t("플레이 방법")
	Ui.label(guide, "GuideTitle", header, Ui.fitText(header, 18, 14, 440), {
		Position = UDim2.fromOffset(18, 8),
		Size = UDim2.fromOffset(440, 26),
		TextColor3 = C.Cyan,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	for index, step in ipairs(steps()) do
		local y = 40 + (index - 1) * 54
		local row = Ui.frame(guide, "Step" .. index, { Position = UDim2.fromOffset(0, y), Size = UDim2.new(1, 0, 0, 52) })
		local badge = Ui.frame(row, "Badge", {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 16, 0.5, 0),
			Size = UDim2.fromOffset(32, 32),
			BackgroundColor3 = step[1],
			BackgroundTransparency = 0,
		})
		Ui.make("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = badge })
		Ui.label(badge, "Number", tostring(index), 20, { TextColor3 = C.Panel, TextStrokeTransparency = 1 })
		local name = step[2]
		Ui.label(row, "StepName", name, Ui.fitText(name, 21, 14, 76), {
			Position = UDim2.fromOffset(58, 0),
			Size = UDim2.new(0, 76, 1, 0),
			TextColor3 = step[1],
			TextXAlignment = Enum.TextXAlignment.Left,
		})
		local text = step[3]
		Ui.label(row, "StepText", text, Ui.fitText(text, 17, 13, 324, 46, Ui.FontLight), {
			Position = UDim2.fromOffset(138, 3),
			Size = UDim2.fromOffset(324, 46),
			Font = Ui.FontLight,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextStrokeTransparency = 0.5,
		})
	end

	-- 아래 가운데: 시작 안내 (깜빡임)
	local pill = Ui.frame(root, "PromptPill", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -40),
		Size = UDim2.fromOffset(620, 58),
		BackgroundColor3 = C.Black,
		BackgroundTransparency = 0.45,
	})
	Ui.make("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = pill })
	Ui.stroke(pill, C.White, 2, 0.6)
	local prompt = promptText()
	promptLabel = Ui.label(pill, "Prompt", prompt, Ui.fitText(prompt, 28, 18, 590), {
		TextStrokeTransparency = 0.3,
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
			label.TextSize = Ui.fitText(text, 28, 18, 590)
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
			label.TextTransparency = 0.05 + 0.4 * wave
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
