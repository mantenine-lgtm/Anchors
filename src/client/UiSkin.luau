--!strict
-- UI 엠보 틀 (Nick 12-10 "UX/UI는 깔끔하고 엠보 느낌 조금 있게 구성할것, 인기 많은 로블록스 게임들의 UX/UI를 참고"):
-- 판·버튼·부품 칸·게이지를 그림 한 장 없이 살짝 볼록/오목하게 그립니다.
--   볼록 (판·버튼·꽂힌 칸·게이지 채움): 위쪽 안에 얇은 밝은 선 + 위에서 번지는 옅은 빛 + 아래쪽 안에 어두운 턱 + 바깥에 부드러운 그림자
--   오목 (빈 칸·게이지 홈): 위쪽 안에 어두운 그림자 + 아래쪽 안에 얇은 밝은 선
--   테두리: 위는 밝고 아래는 어두운 가는 선 (빛이 위에서 비치는 것처럼). 화면이 따로 테두리를 그리면 그 테두리를 쓰되
--     아래쪽만 살짝 어둡게 (색·굵기·깜빡임은 화면이 정한 그대로)
-- 모두 Roblox 의 UIShadow(그림자, 2026 정식 기능)와 UIStroke + UIGradient 로 그려서 어떤 크기·화질에서도 또렷하고,
-- 내려받을 그림이 없습니다 (예전 12-09 틀 그림 아틀라스 kit4 는 안 씀. 만든 기록은 docs/ui-skin).
-- 색은 예전 어두운 색 그대로 (Nick 12-09 "색은 깔끔하고 어두운 색 유지"): 판 색(BackgroundColor3) 위에 흰/검은 그림자만 얹으므로
-- 희귀도 색·켜짐/꺼짐 색·깜빡임은 예전 그대로 보입니다. 판이 옅어지면(BackgroundTransparency, 페이드) 엠보도 같이 옅어집니다.
-- 버튼은 누르면 아래 턱이 납작해졌다가 떼면 다시 올라옵니다 (눌리는 느낌. 크기·자리는 안 바뀜).
-- 폰 사양: 프레임마다 도는 코드 없음. 물체 하나에 그림자 2~4개, 칸이 많은 조립 화면은 칸마다 2개 (가장 작은 칸은 안 그림).

local TweenService = game:GetService("TweenService")

local UiSkin = {}

UiSkin.Enabled = true -- false 면 아무것도 안 얹음 (엠보 없는 예전 평면 화면)

-- 이 Roblox 가 UIShadow 를 아는지 (모르면 테두리 선만 그림)
local SHADOWS = pcall(function()
	Instance.new("UIShadow"):Destroy()
end)

local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)

-- 그림자 하나: T = 다 보일 때 투명도, Y = 아래(+)·위(-)로 민 거리, Blur = 퍼짐, Inset = 판 안쪽에 그림
export type Shade = { White: boolean?, T: number, Y: number, Blur: number, Inset: boolean, Z: number }
-- 엠보 한 벌. Full = 판 투명도가 이 값 이하일 때 다 보임 (그보다 옅으면 같이 옅어짐)
export type Kind = {
	Full: number,
	Rim: { Top: Color3, Bottom: Color3, Thickness: number }?, -- 테두리 선 (위 색 → 아래 색)
	Drop: Shade?, -- 바깥 그림자
	Hi: Shade?, -- 안쪽 밝은 선
	Sheen: Shade?, -- 위에서 안쪽으로 번지는 옅은 빛 (면이 위에서 빛을 받는 것처럼)
	Lo: Shade?, -- 안쪽 어두운 턱·그림자
	Glow: boolean?, -- 판 색으로 은은하게 번지는 빛 (게이지 채움)
	Text: boolean?, -- 판 자체 글자(TextButton)에 얇은 그림자
}

UiSkin.Kinds = {
	-- 정보판: 살짝 떠 있는 판
	Panel = {
		Full = 0.25,
		Rim = { Top = Color3.fromRGB(142, 158, 208), Bottom = Color3.fromRGB(24, 29, 48), Thickness = 1.5 },
		Drop = { T = 0.38, Y = 8, Blur = 18, Inset = false, Z = -4 },
		Hi = { White = true, T = 0.74, Y = 1.5, Blur = 0, Inset = true, Z = -1 },
		Sheen = { White = true, T = 0.93, Y = 16, Blur = 30, Inset = true, Z = -3 },
		Lo = { T = 0.42, Y = -4, Blur = 8, Inset = true, Z = -2 },
	},
	-- 버튼: 아래 턱이 있는 볼록한 단추 (턱 높이는 버튼 크기에 맞춤)
	Button = {
		Full = 0,
		Rim = { Top = Color3.fromRGB(156, 172, 222), Bottom = Color3.fromRGB(16, 20, 36), Thickness = 1.5 },
		Drop = { T = 0.4, Y = 4, Blur = 6, Inset = false, Z = -4 },
		Hi = { White = true, T = 0.5, Y = 2, Blur = 0, Inset = true, Z = -1 },
		Sheen = { White = true, T = 0.86, Y = 10, Blur = 14, Inset = true, Z = -3 },
		Lo = { T = 0.5, Y = -4, Blur = 0, Inset = true, Z = -2 },
		Text = true,
	},
	-- 부품 칸: 꽂힌 칸은 볼록, 빈 칸은 오목 (UiSkin.raise). 칸이 많아 테두리 선·바깥 그림자는 없음
	Slot = {
		Full = 0,
		Hi = { White = true, T = 0.5, Y = 2, Blur = 0, Inset = true, Z = -1 },
		Lo = { T = 0.5, Y = -4, Blur = 0, Inset = true, Z = -2 },
	},
	-- 미션 입력 칸·작은 딱지: 자판 키처럼 볼록
	Key = {
		Full = 0,
		Rim = { Top = Color3.fromRGB(140, 156, 206), Bottom = Color3.fromRGB(18, 22, 38), Thickness = 1 },
		Drop = { T = 0.42, Y = 3, Blur = 4, Inset = false, Z = -4 },
		Hi = { White = true, T = 0.5, Y = 2, Blur = 0, Inset = true, Z = -1 },
		Sheen = { White = true, T = 0.88, Y = 8, Blur = 12, Inset = true, Z = -3 },
		Lo = { T = 0.45, Y = -5, Blur = 0, Inset = true, Z = -2 },
	},
	-- 게이지 홈: 오목 (테두리는 위가 어둡고 아래가 밝게: 파인 홈)
	Track = {
		Full = 0.45,
		Rim = { Top = Color3.fromRGB(20, 24, 40), Bottom = Color3.fromRGB(104, 116, 158), Thickness = 1 },
		Lo = { T = 0.28, Y = 2, Blur = 4, Inset = true, Z = -1 },
		Hi = { White = true, T = 0.82, Y = -1, Blur = 0, Inset = true, Z = -2 },
	},
	-- 게이지 채움: 볼록한 막대 + 같은 색 빛
	Fill = {
		Full = 0,
		Hi = { White = true, T = 0.38, Y = 2, Blur = 1, Inset = true, Z = -1 },
		Lo = { T = 0.6, Y = -2, Blur = 1, Inset = true, Z = -2 },
		Glow = true,
	},
} :: { [string]: Kind }

-- 오목한 칸 (UiSkin.raise(owner, false)): 위 안쪽 그림자 + 아래 안쪽 얇은 빛
local WELL_LO: Shade = { T = 0.3, Y = 3, Blur = 5, Inset = true, Z = -1 }
local WELL_HI: Shade = { White = true, T = 0.82, Y = -1.5, Blur = 0, Inset = true, Z = -2 }

local GLOW_T = 0.35
local GLOW_BLUR = 10
local TEXT_T = 0.5 -- 버튼 글자 그림자
local PRESS_SECONDS = 0.07
local RELEASE_SECONDS = 0.22

function UiSkin.has(): boolean
	return UiSkin.Enabled
end

-- 둥근 모서리 반지름 (UICorner 의 Offset 중 가장 큰 것). 비율(Scale)로 준 모서리(원·알약)는 nil
local function cornerOf(gui: Instance): number?
	local radius = 0
	for _, child in ipairs(gui:GetChildren()) do
		if child:IsA("UICorner") then
			if child.CornerRadius.Scale > 0 then
				return nil
			end
			radius = math.max(radius, child.CornerRadius.Offset)
		end
	end
	return radius
end

-- 판이 얼마나 보이는지 0~1 (투명도가 full 이하면 1, 안 보이면 0)
local function shown(owner: GuiObject, full: number): number
	local background = owner.BackgroundTransparency
	if background >= 1 then
		return 0
	end
	return math.clamp((1 - background) / (1 - full), 0, 1)
end

local function paintShade(shadow: any, shade: Shade)
	shadow.Color = if shade.White then WHITE else BLACK
	shadow.Offset = UDim2.fromOffset(0, shade.Y)
	shadow.BlurRadius = UDim.new(0, shade.Blur)
	shadow.Inset = shade.Inset
	shadow.ZIndex = shade.Z
	shadow:SetAttribute("Base", shade.T) -- 다 보일 때 투명도 (검사 도구도 봄)
end

local function addShade(owner: Instance, name: string, shade: Shade): any
	if not SHADOWS then
		return nil
	end
	local shadow: any = Instance.new("UIShadow")
	shadow.Name = name
	shadow.ShowBehindParent = false -- 반투명 판 뒤로는 그림자를 안 그림 (판이 어두워지지 않게)
	paintShade(shadow, shade)
	shadow.Transparency = shade.T
	shadow.Parent = owner
	return shadow
end

-- owner 의 엠보 그림자·테두리를 판 투명도에 맞춤
local function fade(owner: GuiObject, full: number)
	local alpha = shown(owner, full)
	for _, child in ipairs(owner:GetChildren()) do
		if child:IsA("UIStroke") then
			if child.Name == "EmbossRim" then
				child.Transparency = 1 - alpha
			end
		elseif child.ClassName == "UIShadow" then
			local base = child:GetAttribute("Base")
			if type(base) == "number" then
				(child :: any).Transparency = 1 - (1 - base) * alpha
			end
		end
	end
end

-- 화면이 그린 테두리(UIStroke)에 위는 그대로·아래는 살짝 어두운 음영을 얹음 (색은 화면이 정한 그대로 곱해짐)
local SHADE = ColorSequence.new(WHITE, Color3.fromRGB(150, 150, 150))

local function shadeStroke(stroke: UIStroke)
	if stroke.ApplyStrokeMode ~= Enum.ApplyStrokeMode.Border or stroke:FindFirstChildOfClass("UIGradient") then
		return
	end
	local gradient = Instance.new("UIGradient")
	gradient.Name = "EmbossShade"
	gradient.Rotation = 90
	gradient.Color = SHADE
	gradient.Parent = stroke
end

-- 테두리 선: 위는 밝고 아래는 어두운 가는 선. 화면이 따로 테두리(UIStroke)를 그리면 그쪽을 쓰고 이 선은 뺌
local function addRim(owner: GuiObject, rim: { Top: Color3, Bottom: Color3, Thickness: number })
	local own = owner:FindFirstChildOfClass("UIStroke")
	if own then
		shadeStroke(own)
		return
	end
	local stroke = Instance.new("UIStroke")
	stroke.Name = "EmbossRim"
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = WHITE
	stroke.Thickness = rim.Thickness
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90
	gradient.Color = ColorSequence.new(rim.Top, rim.Bottom)
	gradient.Parent = stroke
	stroke.Parent = owner
	local connection: RBXScriptConnection
	connection = owner.ChildAdded:Connect(function(child)
		if child:IsA("UIStroke") and child ~= stroke then
			connection:Disconnect()
			stroke:Destroy()
			shadeStroke(child)
		end
	end)
end

-- 버튼 높이에 맞는 아래 턱 높이
local function lipOf(owner: GuiObject): number
	local height = owner.Size.Y.Offset
	if owner.Size.Y.Scale ~= 0 or height <= 0 then
		return 3
	end
	return if height >= 60 then 6 elseif height >= 36 then 4 else 3
end

-- owner 에 kind 엠보를 얹음. 이미 얹었으면 아무것도 안 함
local function emboss(owner: GuiObject, kindName: string)
	local kind = UiSkin.Kinds[kindName]
	if not UiSkin.Enabled or kind == nil or owner:GetAttribute("Skin") ~= nil then
		return
	end
	owner:SetAttribute("Skin", kindName) -- 검사 도구가 봄
	if kind.Rim then
		addRim(owner, kind.Rim)
	end
	if kind.Drop then
		addShade(owner, "EmbossDrop", kind.Drop)
	end
	if kind.Hi then
		addShade(owner, "EmbossHi", kind.Hi)
	end
	if kind.Sheen then
		addShade(owner, "EmbossSheen", kind.Sheen)
	end
	if kind.Lo then
		local lo = addShade(owner, "EmbossLo", kind.Lo)
		if lo and kindName == "Button" then
			lo.Offset = UDim2.fromOffset(0, -lipOf(owner))
		end
	end
	if kind.Glow and SHADOWS then
		local glow: any = Instance.new("UIShadow")
		glow.Name = "EmbossGlow"
		glow.Color = owner.BackgroundColor3
		glow.BlurRadius = UDim.new(0, GLOW_BLUR)
		glow.ZIndex = -3
		glow.Transparency = GLOW_T
		glow:SetAttribute("Base", GLOW_T)
		glow.Parent = owner
		-- 빛은 채움 색을 따라가고, 채움이 거의 없으면(너비 0) 끔
		local function sync()
			glow.Color = owner.BackgroundColor3
			glow.Enabled = owner.Size.X.Scale > 0.012 or owner.Size.X.Offset > 3
		end
		owner:GetPropertyChangedSignal("BackgroundColor3"):Connect(sync)
		owner:GetPropertyChangedSignal("Size"):Connect(sync)
		sync()
	end
	if kind.Text and SHADOWS and owner:IsA("TextButton") and owner.Text ~= "" then
		local text: any = Instance.new("UIShadow")
		text.Name = "EmbossText"
		text.Mode = Enum.ApplyShadowMode.Text
		text.Color = BLACK
		text.Offset = UDim2.fromOffset(0, 2)
		text.BlurRadius = UDim.new(0, 1)
		text.ZIndex = -4
		text.Transparency = TEXT_T
		text:SetAttribute("Base", TEXT_T)
		text.Parent = owner
	end
	local full = kind.Full
	owner:GetPropertyChangedSignal("BackgroundTransparency"):Connect(function()
		fade(owner, full)
	end)
	fade(owner, full)
end

-- 판·게이지 홈·게이지 채움 (Ui.panel·Ui.bar): kind = "Panel" | "Track" | "Fill" | "Key" …
function UiSkin.dress(owner: GuiObject, kind: string)
	emboss(owner, kind)
end

-- 버튼·부품 칸·게이지 (Ui.button·조립 칸·발사 게이지): kind = "Button" | "Slot" | "Track" | "Fill" | "Key" …
-- 판 안에 줄 맞춤(UIListLayout 등)이 있어도 됨 (그림자는 자리를 차지하지 않음)
function UiSkin.overlay(owner: GuiObject, kind: string)
	emboss(owner, kind)
end

-- 엠보를 얹은 칸을 볼록(꽂힌 부품 칸·안 누른 입력 칸)·오목(빈 부품 칸·누른 입력 칸)으로 바꿈.
-- 칸이 많으므로 신호를 걸지 않고 화면 코드가 칸을 칠할 때 부름. 엠보가 없는 칸은 아무것도 안 함
function UiSkin.raise(owner: GuiObject, raised: boolean)
	if owner:GetAttribute("Raised") == raised then
		return
	end
	owner:SetAttribute("Raised", raised)
	local hi: any = owner:FindFirstChild("EmbossHi")
	local lo: any = owner:FindFirstChild("EmbossLo")
	local name = owner:GetAttribute("Skin")
	local kind = if type(name) == "string" then UiSkin.Kinds[name] else nil
	if hi == nil or lo == nil or kind == nil or kind.Hi == nil or kind.Lo == nil then
		return
	end
	paintShade(hi, if raised then kind.Hi else WELL_HI)
	paintShade(lo, if raised then kind.Lo else WELL_LO)
	local drop: any = owner:FindFirstChild("EmbossDrop")
	if drop then
		drop.Enabled = raised -- 오목한 칸은 바닥에 붙어 있어 바깥 그림자가 없음
	end
	local sheen: any = owner:FindFirstChild("EmbossSheen")
	if sheen then
		sheen.Enabled = raised -- 오목한 칸은 위쪽이 그늘이라 빛이 없음
	end
	fade(owner, kind.Full)
end

-- 버튼을 누르면 아래 턱이 납작해지고 바깥 그림자가 붙었다가, 떼면 다시 올라옴 (크기·자리는 그대로).
-- Ui.button 이 부름. 엠보가 없는 버튼(Skin = false)은 아무것도 안 함
function UiSkin.pressable(button: GuiButton)
	local lo: any = button:FindFirstChild("EmbossLo")
	local hi: any = button:FindFirstChild("EmbossHi")
	local drop: any = button:FindFirstChild("EmbossDrop")
	if lo == nil then
		return
	end
	local lip = lo.Offset
	local hiUp = if hi then hi.Offset else nil
	local dropUp = if drop then drop.Offset else nil
	local dropBlur = if drop then drop.BlurRadius else nil
	local down = false
	local moving: { Tween } = {} -- 지금 도는 누름·뗌 움직임 (같은 값을 움직이는 새 트윈이 시작하면 앞의 것은 Roblox 가 멈춤)
	local function move(object: Instance, info: TweenInfo, goal: { [string]: any })
		local tween = TweenService:Create(object, info, goal)
		table.insert(moving, tween)
		tween:Play()
	end
	local function set(pressed: boolean)
		if down == pressed then
			return
		end
		down = pressed
		table.clear(moving)
		local info = if pressed
			then TweenInfo.new(PRESS_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
			else TweenInfo.new(RELEASE_SECONDS, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		move(lo, info, { Offset = if pressed then UDim2.fromOffset(0, -1) else lip })
		if hi and hiUp then
			move(hi, info, { Offset = if pressed then UDim2.fromOffset(0, 1) else hiUp })
		end
		if drop and dropUp and dropBlur then
			move(drop, info, {
				Offset = if pressed then UDim2.fromOffset(0, 1) else dropUp,
				BlurRadius = if pressed then UDim.new(0, 2) else dropBlur,
			})
		end
	end
	button.InputBegan:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			set(true)
		end
	end)
	button.InputEnded:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			set(false)
		end
	end)
	button.MouseLeave:Connect(function()
		set(false)
	end)
	-- 버튼이 숨겨졌다 다시 나오면 눌린 채로 남지 않게 (누르는 움직임이 아직 돌고 있으면 그것도 멈춤: 연타 버튼은 누르는 중에 숨겨짐)
	button:GetPropertyChangedSignal("Visible"):Connect(function()
		if not button.Visible and down then
			down = false
			for _, tween in ipairs(moving) do
				tween:Cancel()
			end
			table.clear(moving)
			lo.Offset = lip
			if hi and hiUp then
				hi.Offset = hiUp
			end
			if drop and dropUp and dropBlur then
				drop.Offset = dropUp
				drop.BlurRadius = dropBlur
			end
		end
	end)
end

-- 발사 게이지 바늘: 흰 막대(marker)를 가늘게 하고 은은하게 빛나게, 위·아래 끝에 게이지를 가리키는 작은 마름모 촉
function UiSkin.needle(marker: GuiObject): { Frame }?
	if not UiSkin.Enabled then
		return nil
	end
	marker.Size = UDim2.new(0, 4, marker.Size.Y.Scale, marker.Size.Y.Offset)
	if SHADOWS then
		local glow: any = Instance.new("UIShadow")
		glow.Name = "NeedleGlow"
		glow.Color = WHITE
		glow.BlurRadius = UDim.new(0, 8)
		glow.Transparency = 0.35
		glow.Parent = marker
	end
	local caps = {}
	for _, top in ipairs({ true, false }) do
		local cap = Instance.new("Frame")
		cap.Name = if top then "NeedleTop" else "NeedleBottom"
		cap.BackgroundColor3 = WHITE
		cap.BorderSizePixel = 0
		cap.AnchorPoint = Vector2.new(0.5, 0.5)
		cap.Position = UDim2.fromScale(0.5, if top then 0 else 1)
		cap.Size = UDim2.fromOffset(9, 9)
		cap.Rotation = 45
		cap:SetAttribute("Skin", "NeedleCap")
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 2)
		corner.Parent = cap
		cap.Parent = marker
		table.insert(caps, cap)
	end
	return caps
end

-- 주 버튼 빛 (탑승·발사·뽑기·구매): every 초마다 은은한 흰 빛 띠가 비스듬히 한 번 훑고 지나감.
-- 둥근 모서리(UICorner Offset) 버튼만. 트윈이 끝날 때 다음 번을 예약하는 방식이라 프레임마다 도는 코드 없음 (폰 사양)
function UiSkin.shine(owner: GuiObject, every: number?): Frame?
	if not UiSkin.Enabled or owner:FindFirstChild("Shine") then
		return nil
	end
	local radius = cornerOf(owner)
	if radius == nil then
		return nil
	end
	local band = Instance.new("Frame")
	band.Name = "Shine"
	band.BackgroundColor3 = WHITE
	band.BorderSizePixel = 0
	band.Size = UDim2.fromScale(1, 1)
	band.ZIndex = 4
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = band
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 20
	gradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.42, 1),
		NumberSequenceKeypoint.new(0.5, 0.72),
		NumberSequenceKeypoint.new(0.58, 1),
		NumberSequenceKeypoint.new(1, 1),
	})
	gradient.Offset = Vector2.new(-1, 0)
	gradient.Parent = band
	band.Parent = owner
	-- 버튼 모서리가 바뀌면 따라가고, 버튼 바탕이 안 보이면(투명) 빛도 숨김
	local function sync()
		local now = cornerOf(owner)
		band.Visible = now ~= nil and owner.BackgroundTransparency < 1
		if now then
			corner.CornerRadius = UDim.new(0, now)
		end
		-- 아이콘 옆 글자처럼 UIPadding 이 있으면 그만큼 넓혀 버튼 전체를 훑음
		local padding = owner:FindFirstChildOfClass("UIPadding")
		local left, right = if padding then padding.PaddingLeft.Offset else 0, if padding then padding.PaddingRight.Offset else 0
		local top, bottom = if padding then padding.PaddingTop.Offset else 0, if padding then padding.PaddingBottom.Offset else 0
		band.Position = UDim2.fromOffset(-left, -top)
		band.Size = UDim2.new(1, left + right, 1, top + bottom)
	end
	owner:GetPropertyChangedSignal("BackgroundTransparency"):Connect(sync)
	local function hook(child: Instance)
		if child:IsA("UICorner") then
			child:GetPropertyChangedSignal("CornerRadius"):Connect(sync)
		elseif child:IsA("UIPadding") then
			child.Changed:Connect(sync)
		end
	end
	for _, child in ipairs(owner:GetChildren()) do
		hook(child)
	end
	owner.ChildAdded:Connect(function(child)
		hook(child)
		if child:IsA("UICorner") or child:IsA("UIPadding") then
			sync()
		end
	end)
	sync()
	local sweep = TweenService:Create(gradient, TweenInfo.new(0.9, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), {
		Offset = Vector2.new(1, 0),
	})
	local function play()
		if band.Parent == nil then
			return
		end
		gradient.Offset = Vector2.new(-1, 0)
		sweep:Play()
	end
	sweep.Completed:Connect(function(state)
		if state ~= Enum.PlaybackState.Completed or band.Parent == nil then
			return
		end
		task.delay(every or 4, play)
	end)
	task.delay(1 + (#owner.Name % 5) * 0.4, play) -- 버튼마다 조금씩 엇갈려 시작
	return band
end

return UiSkin
