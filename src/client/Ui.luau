-- 화면(UI)을 코드로 만들 때 쓰는 도구 모음. Frame 과 글자로 그리고, UI 틀 그림(UiSkin)이 있으면 판·버튼·게이지에 얹습니다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")
local TweenService = game:GetService("TweenService")

local Lang = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Lang"))

local UiSkin = require(script.Parent:WaitForChild("UiSkin"))

local Ui = {}

Ui.Colors = {
	Text = Color3.fromRGB(240, 244, 255),
	Dim = Color3.fromRGB(168, 176, 196),
	Panel = Color3.fromRGB(14, 17, 26),
	PanelLight = Color3.fromRGB(34, 40, 58),
	Line = Color3.fromRGB(70, 80, 110),
	Cyan = Color3.fromRGB(70, 220, 255),
	Green = Color3.fromRGB(90, 235, 140),
	Yellow = Color3.fromRGB(255, 214, 74),
	Orange = Color3.fromRGB(255, 150, 60),
	Red = Color3.fromRGB(255, 76, 76),
	Pink = Color3.fromRGB(255, 110, 170),
	Purple = Color3.fromRGB(170, 120, 255),
	Black = Color3.fromRGB(0, 0, 0),
	White = Color3.fromRGB(255, 255, 255),
}

-- 주 버튼 빛 (몇 초마다 은은한 빛 띠). UI 틀 그림이 없으면 아무것도 안 함
Ui.shine = UiSkin.shine

Ui.Font = Enum.Font.GothamBold
Ui.FontLight = Enum.Font.GothamMedium

-- 기준 화면 높이. 화면이 이보다 작으면 전체를 같은 비율로 줄입니다.
Ui.RefWidth = 1280
Ui.RefHeight = 720

-- 비행 화면 아래 가운데에 쌓는 것들 (기준 단위, 화면 아래 끝에서 잰 높이. Nick 11-29: 비행 거리와 충격파와의 거리는
-- 화면 아래쪽에 같이, 커맨드는 그 위에): 맨 아래 거리 판(Hud) → 그 바로 위 미션 판(MissionUi) → 그 위 감사 버튼(Hud).
-- Nick 12-09 "UI가 너무 난잡해, 화면 잘 보이도록 크기나 배치 변경": 600x56 + 600x162 에서 줄여 화면 아래쪽 3D 화면이 더 보이게.
-- 너비 480 은 양옆 연타 버튼(구석에서 24 띄운 지름 150, MissionUi) 사이에 넉넉히 들어감 (기준 화면 가로는 늘 1280 이상).
-- 그 위 한 줄 안내·위기 경고·아이템 알림(화면 높이 33% 쯤부터)과 닿지 않게 틈은 작게: 휴대폰 안전 영역(홈 막대)에서도 안 닿음.
Ui.Bottom = {
	Width = 480,
	DistanceGap = 8, -- 화면 아래 끝 ~ 거리 판 아래 끝
	DistanceHeight = 46,
	MissionGap = 6, -- 거리 판 위 끝 ~ 미션 판 아래 끝
	MissionHeight = 128,
}
Ui.Bottom.Mission = Ui.Bottom.DistanceGap + Ui.Bottom.DistanceHeight + Ui.Bottom.MissionGap -- 미션 판 아래 끝
Ui.Bottom.MissionTop = Ui.Bottom.Mission + Ui.Bottom.MissionHeight -- 미션 판 위 끝 (코인은 이보다 아래로 안 감)

-- 오른쪽 위 칸 줄 (기준 단위, 화면 위 끝에서 잰 높이. Nick 12-09 "UI가 너무 난잡해"): 모두 오른쪽 끝에서 Right 만큼 띄우고
-- 위에서부터 티켓 칸(Hud) → 시점 버튼(CameraRig) → 디버그 버튼(DebugPanel, Studio 테스트에서만) → 이 서버 최고 기록 판(Hud, 비행 중).
-- 보유 코인 칸과 그 아래 이번 비행 '+N'(CoinFx)은 티켓 칸·시점 버튼 왼쪽. 최고 기록 판은 화면 가운데 오른쪽에 떠 있던 것을
-- 이 줄 맨 아래로 올려 가운데 3D 화면을 비움 (디버그 버튼이 있으면 그 아래, 없으면 시점 버튼 바로 아래).
Ui.Side = {
	Right = 16,
	Gap = 8,
	TicketTop = 8, -- 보유 코인 칸(CoinFx.Top)과 같은 높이
	TicketHeight = 40,
	ViewHeight = 36,
	DebugHeight = 32,
	RecordWidth = 186,
	RecordHeight = 66,
}
Ui.Side.ViewTop = Ui.Side.TicketTop + Ui.Side.TicketHeight + Ui.Side.Gap
Ui.Side.DebugTop = Ui.Side.ViewTop + Ui.Side.ViewHeight + Ui.Side.Gap
Ui.Side.DebugPanelTop = Ui.Side.DebugTop + Ui.Side.DebugHeight + 6 -- 열면 디버그 버튼 바로 아래 (최고 기록 판을 덮어도 됨: 개발용)
Ui.Side.RecordTop = Ui.Side.DebugTop -- 디버그 버튼이 없을 때 (공개 서버)
Ui.Side.RecordTopDebug = Ui.Side.DebugTop + Ui.Side.DebugHeight + Ui.Side.Gap -- 디버그 버튼이 있을 때 (Studio)

-- 인스턴스를 만들고 속성을 한 번에 넣음 (Parent 는 맨 마지막에)
function Ui.make(className: string, props: { [string]: any }?): any
	local instance: any = Instance.new(className)
	local parent: Instance? = nil
	if props then
		for key, value in pairs(props) do
			if key == "Parent" then
				parent = value
			else
				instance[key] = value
			end
		end
	end
	if parent then
		instance.Parent = parent
	end
	return instance
end

function Ui.corner(parent: Instance, radius: number)
	Ui.make("UICorner", { CornerRadius = UDim.new(0, radius), Parent = parent })
end

function Ui.stroke(parent: Instance, color: Color3, thickness: number, transparency: number?): UIStroke
	return Ui.make("UIStroke", {
		Color = color,
		Thickness = thickness,
		Transparency = transparency or 0,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = parent,
	})
end

function Ui.frame(parent: Instance, name: string, props: { [string]: any }?): Frame
	local frame = Ui.make("Frame", {
		Name = name,
		BackgroundColor3 = Ui.Colors.Panel,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
	})
	if props then
		for key, value in pairs(props) do
			(frame :: any)[key] = value
		end
	end
	frame.Parent = parent
	return frame
end

-- props 의 Skin 은 속성이 아니라 UI 틀 그림 고르기: false = 그림 없음, 문자열 = 그 조각 (UiSkin.Pieces)
local function skinOf(props: { [string]: any }?, default: string): string?
	if props and props.Skin ~= nil then
		return if props.Skin == false then nil else props.Skin
	end
	return default
end

local function apply(instance: Instance, props: { [string]: any }?)
	if props then
		for key, value in pairs(props) do
			if key ~= "Skin" then
				(instance :: any)[key] = value
			end
		end
	end
end

-- 반투명 판 (둥근 모서리). UI 틀 그림이 있으면 판을 ImageLabel 로 만들어 그 그림(얇은 테두리·은은한 위 빛)을 배경 위·자식 아래에 깔음
function Ui.panel(parent: Instance, name: string, props: { [string]: any }?): Frame
	local skin = skinOf(props, "Panel")
	if UiSkin.has() and skin then
		local image = Ui.make("ImageLabel", {
			Name = name,
			BackgroundColor3 = Ui.Colors.Panel,
			BackgroundTransparency = 0.25,
			BorderSizePixel = 0,
		})
		Ui.corner(image, 12)
		apply(image, props)
		UiSkin.dress(image, skin)
		image.Parent = parent
		return image :: any
	end
	local frame = Ui.frame(parent, name, { BackgroundTransparency = 0.25 })
	Ui.corner(frame, 12)
	apply(frame, props)
	return frame
end

function Ui.label(parent: Instance, name: string, text: string, size: number, props: { [string]: any }?): TextLabel
	local label = Ui.make("TextLabel", {
		Name = name,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Font = Ui.Font,
		Text = text,
		TextSize = size,
		TextColor3 = Ui.Colors.Text,
		TextStrokeColor3 = Ui.Colors.Black,
		TextStrokeTransparency = 0.6,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		Size = UDim2.fromScale(1, 1),
	})
	if props then
		for key, value in pairs(props) do
			(label :: any)[key] = value
		end
	end
	label.Parent = parent
	return label
end

-- 글자 크기(TextSize)는 100 까지만 되므로, 그보다 큰 글자는 UIScale 로 키웁니다.
-- 위치와 크기는 바깥 틀(이름 + "Holder")이 갖고, 돌려주는 글자는 그 틀을 꽉 채웁니다.
-- Position 은 비율(Scale)로만 주세요.
local HOLDER_PROPS = { AnchorPoint = true, Position = true, Size = true, ZIndex = true }

function Ui.bigLabel(parent: Instance, name: string, text: string, size: number, props: { [string]: any }?): TextLabel
	local factor = math.max(size / 100, 1)
	local holder = Ui.frame(parent, name .. "Holder", {})
	local labelProps: { [string]: any } = {}
	if props then
		for key, value in pairs(props) do
			if HOLDER_PROPS[key] then
				(holder :: any)[key] = value
			else
				labelProps[key] = value
			end
		end
	end
	local full = holder.Size
	holder.Size = UDim2.new(full.X.Scale / factor, full.X.Offset / factor, full.Y.Scale / factor, full.Y.Offset / factor)
	Ui.make("UIScale", { Scale = factor, Parent = holder })
	return Ui.label(holder, name, text, size / factor, labelProps)
end

function Ui.button(parent: Instance, name: string, text: string, size: number, color: Color3, props: { [string]: any }?): TextButton
	local button = Ui.make("TextButton", {
		Name = name,
		AutoButtonColor = true,
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		Font = Ui.Font,
		Text = text,
		TextSize = size,
		TextColor3 = Ui.Colors.Text,
		TextStrokeColor3 = Ui.Colors.Black,
		TextStrokeTransparency = 0.6,
	})
	Ui.corner(button, 12)
	apply(button, props)
	button.Parent = parent
	local skin = skinOf(props, "Button")
	if skin then
		UiSkin.overlay(button, skin) -- 그림이 없으면 아무것도 안 함
	end
	return button
end

-- 화면 하나: ScreenGui + 기준 해상도로 맞춘 바탕 Frame.
-- 돌려주는 root 안에서는 1280x720 기준 픽셀로 배치하면 됩니다 (가로로 긴 화면은 더 넓어짐).
function Ui.screen(name: string, displayOrder: number): (ScreenGui, Frame)
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")
	local gui = Ui.make("ScreenGui", {
		Name = name,
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = displayOrder,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})
	local root = Ui.frame(gui, "Root", { Size = UDim2.fromScale(1, 1) })
	local scale = Ui.make("UIScale", { Parent = root })
	local function fit()
		local size = gui.AbsoluteSize
		if size.X <= 0 or size.Y <= 0 then
			return
		end
		local s = math.clamp(math.min(size.X / Ui.RefWidth, size.Y / Ui.RefHeight), 0.3, 2)
		scale.Scale = s
		root.Size = UDim2.fromScale(1 / s, 1 / s)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	gui.Parent = playerGui
	fit()
	return gui, root
end

-- 화살표: 막대 3개로 그림. direction = "Up" | "Down" | "Left" | "Right"
local ARROW_ROTATION = { Up = 0, Right = 90, Down = 180, Left = 270 }

function Ui.arrow(parent: Instance, direction: string, color: Color3): Frame
	local holder = Ui.frame(parent, "Arrow", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.62, 0.62),
		Rotation = ARROW_ROTATION[direction] or 0,
	})
	Ui.make("UIAspectRatioConstraint", { AspectRatio = 1, Parent = holder })
	local function bar(position: UDim2, size: UDim2, rotation: number)
		local part = Ui.frame(holder, "Bar", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = position,
			Size = size,
			Rotation = rotation,
			BackgroundColor3 = color,
			BackgroundTransparency = 0,
		})
		Ui.corner(part, 4)
	end
	bar(UDim2.fromScale(0.5, 0.56), UDim2.fromScale(0.17, 0.8), 0) -- 기둥
	bar(UDim2.fromScale(0.3, 0.36), UDim2.fromScale(0.17, 0.62), 45) -- 왼쪽 날
	bar(UDim2.fromScale(0.7, 0.36), UDim2.fromScale(0.17, 0.62), -45) -- 오른쪽 날
	return holder
end

-- 화살표·하트의 색을 한 번에 바꿈
function Ui.tint(holder: Instance, color: Color3)
	for _, child in ipairs(holder:GetChildren()) do
		if child:IsA("Frame") then
			child.BackgroundColor3 = color
		end
	end
end

-- 하트: 원 2개 + 마름모 1개
function Ui.heart(parent: Instance, sizePx: number, color: Color3): Frame
	local holder = Ui.frame(parent, "Heart", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(sizePx, sizePx),
	})
	local function piece(position: UDim2, size: UDim2, rotation: number, round: boolean)
		local part = Ui.frame(holder, "Piece", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = position,
			Size = size,
			Rotation = rotation,
			BackgroundColor3 = color,
			BackgroundTransparency = 0,
		})
		if round then
			Ui.make("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = part })
		end
	end
	piece(UDim2.fromScale(0.3, 0.34), UDim2.fromScale(0.5, 0.5), 0, true)
	piece(UDim2.fromScale(0.7, 0.34), UDim2.fromScale(0.5, 0.5), 0, true)
	piece(UDim2.fromScale(0.5, 0.55), UDim2.fromScale(0.5, 0.5), 45, false)
	return holder
end

function Ui.tween(instance: Instance, seconds: number, goals: { [string]: any }, style: Enum.EasingStyle?, direction: Enum.EasingDirection?): Tween
	local info = TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out)
	local tween = TweenService:Create(instance, info, goals)
	tween:Play()
	return tween
end

-- 가로 게이지: 바탕 + 채움. 돌려주는 함수에 0~1 을 넣으면 채움이 바뀜.
-- UI 틀 그림이 있으면 바탕·채움을 ImageLabel 로 만들어 홈(얇은 테두리·안쪽 그림자)·채움(위쪽 얇은 빛) 그림을 얹음
function Ui.bar(parent: Instance, name: string, color: Color3, props: { [string]: any }?): (Frame, Frame)
	if UiSkin.has() and skinOf(props, "Track") then
		local back = Ui.make("ImageLabel", {
			Name = name,
			BackgroundColor3 = Ui.Colors.Black,
			BackgroundTransparency = 0.45,
			BorderSizePixel = 0,
		})
		apply(back, props)
		local radius = 6 -- 예전 모서리 그대로
		Ui.corner(back, radius)
		UiSkin.dress(back, "Track")
		back.Parent = parent
		local fill = Ui.make("ImageLabel", {
			Name = "Fill",
			BackgroundColor3 = color,
			BackgroundTransparency = 0,
			BorderSizePixel = 0,
			Size = UDim2.fromScale(0, 1),
		})
		Ui.corner(fill, radius)
		UiSkin.dress(fill, "Fill")
		fill.Parent = back
		return back :: any, fill :: any
	end
	local back = Ui.frame(parent, name, {
		BackgroundColor3 = Ui.Colors.Black,
		BackgroundTransparency = 0.45,
	})
	Ui.corner(back, 6)
	apply(back, props)
	local fill = Ui.frame(back, "Fill", {
		BackgroundColor3 = color,
		BackgroundTransparency = 0,
		Size = UDim2.fromScale(0, 1),
	})
	Ui.corner(fill, 6)
	return back, fill
end

-- ------------------------------------------------------------ 영어 글자를 칸에 맞추기 (Nick 12-05 "UI/UX도 영문도")
-- 영어는 같은 뜻이어도 한글보다 길어서 (공명 → Resonance, 나 → Me) 한글에 맞춘 칸에서 넘치거나 잘립니다.
-- Ui.fitText 는 영어 화면에서만 글자가 칸에 들어가는 가장 큰 글자 크기(size ~ minSize)를 돌려줍니다.
--   height 없음: 줄마다(줄바꿈 글자 기준) 한 줄로 width 안에.
--   height 있음: TextWrapped 칸. 낱말 사이에서 줄을 바꿔 width x height 안에 (낱말 하나는 안 쪼갬).
-- 한국어 화면은 size 그대로 (칸이 한글에 맞춰져 있어 예전과 똑같이 보임). minSize 로도 안 들어가면 minSize (칸의 TextTruncate 가 자름).
-- 폰 사양: 낱말마다 크기 100 으로 한 번만 재서(TextService) 크기에 비례해 셈. 같은 낱말은 다시 재지 않고, 화면에 글자를 그려 보지 않음.
-- Ui.fitAny 는 같은 일을 한국어 화면에서도 합니다: 숫자처럼 언어와 상관없이 길어지는 글자용 (경험치 '1,500,000 / 2,178,400').
--   계속 바뀌는 숫자는 Ui.digitShape 로 꼴만 넘김 → 자릿수가 바뀔 때만 새로 재고, 글자 크기도 그때만 바뀜.
local FIT_SLACK = 0.97 -- 칸 너비의 이만큼만 씀 (작은 글자는 폭이 크기에 딱 비례하지 않을 수 있어 여유를 둠)
local wordWidths: { [Enum.Font]: { [string]: number } } = {}

-- 글자 한 덩이의 폭 (크기 100 기준). 못 재면 nil
local function measure(text: string, font: Enum.Font): number?
	local known = wordWidths[font]
	if known == nil then
		known = {}
		wordWidths[font] = known
	end
	local width = known[text]
	if width == nil then
		local ok, bounds = pcall(function()
			return TextService:GetTextSize(text, 100, font, Vector2.new(100000, 1000))
		end)
		if not ok then
			return nil
		end
		width = bounds.X
		known[text] = width
	end
	return width
end

local function fit(text: string, size: number, minSize: number, width: number, height: number?, font: Enum.Font?): number
	local useFont = font or Ui.Font
	local letter = measure("x", useFont)
	local spaced = measure("x x", useFont)
	if letter == nil or spaced == nil then
		return size
	end
	local space = spaced - 2 * letter -- 낱말 사이 한 칸
	local lines: { { number } } = {} -- 줄마다 낱말 폭
	local widestWord = 0
	local widestLine = 0 -- 줄을 안 바꿨을 때 가장 긴 줄
	for _, line in ipairs(string.split(text, "\n")) do
		local widths: { number } = {}
		local total = 0
		for _, word in ipairs(string.split(line, " ")) do
			if word ~= "" then
				local wordWidth = measure(word, useFont)
				if wordWidth == nil then
					return size
				end
				total += wordWidth + (if #widths > 0 then space else 0)
				table.insert(widths, wordWidth)
				widestWord = math.max(widestWord, wordWidth)
			end
		end
		table.insert(lines, widths)
		widestLine = math.max(widestLine, total)
	end
	for fit = size, minSize + 1, -1 do
		local limit = width * FIT_SLACK * 100 / fit -- 이 크기일 때 칸 너비를 크기 100 기준으로
		if height == nil then
			if widestLine <= limit then
				return fit
			end
		elseif widestWord <= limit then
			local count = 0
			for _, widths in ipairs(lines) do
				count += 1
				local used = 0
				for index, wordWidth in ipairs(widths) do
					if index > 1 and used + space + wordWidth > limit then
						count += 1 -- 다음 줄로
						used = wordWidth
					else
						used += wordWidth + (if index > 1 then space else 0)
					end
				end
			end
			if count * fit <= height then
				return fit
			end
		end
	end
	return minSize
end

function Ui.fitText(text: string, size: number, minSize: number, width: number, height: number?, font: Enum.Font?): number
	if Lang.Code == "ko" or text == "" or size <= minSize then
		return size
	end
	return fit(text, size, minSize, width, height, font)
end

function Ui.fitAny(text: string, size: number, minSize: number, width: number, height: number?, font: Enum.Font?): number
	if text == "" or size <= minSize then
		return size
	end
	return fit(text, size, minSize, width, height, font)
end

-- 숫자는 글자마다 폭이 다릅니다 (1 은 좁고 4·0 은 넓음). 값이 바뀔 때마다 글자 크기가 흔들리지 않게,
-- 숫자를 모두 그 글꼴의 가장 넓은 숫자로 바꾼 꼴을 돌려줍니다 ("1,500,000 / 2,178,400" → "4,444,444 / 4,444,444").
-- 이 꼴로 Ui.fitAny 를 부르면 같은 자릿수의 숫자는 늘 같은 크기이고, 어떤 숫자가 와도 칸 안에 들어갑니다.
local widestDigit: { [Enum.Font]: string } = {}

function Ui.digitShape(text: string, font: Enum.Font?): string
	local useFont = font or Ui.Font
	local digit = widestDigit[useFont]
	if digit == nil then
		digit = "0"
		local widest = -1
		for value = 0, 9 do
			local digitWidth = measure(tostring(value), useFont)
			if digitWidth ~= nil and digitWidth > widest then
				widest = digitWidth
				digit = tostring(value)
			end
		end
		if widest >= 0 then
			widestDigit[useFont] = digit -- 못 쟀으면 다음에 다시 잼
		end
	end
	local parts = table.create(#text)
	for index = 1, #text do
		local byte = string.byte(text, index)
		parts[index] = if byte >= 48 and byte <= 57 then digit else string.sub(text, index, index)
	end
	return table.concat(parts)
end

return Ui
