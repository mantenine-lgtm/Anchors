--!strict
-- UI 틀 그림 (Nick 12-09 "발사 바 라던지 부품칸이라던지 전체적인 UI UX의 이미지를 변경", 그림은 GPT 로):
-- 정보판·버튼·부품 칸·게이지 홈·게이지 채움·발사 게이지 바늘 촉. GPT 로 만든 6장을 늘어나는 틀(9칸, ScaleType.Slice) 조각으로
-- 접어 한 장(256x256 약 17KB, 폰 사양)에 모음 (docs/ui-skin/make_skin.py, kit4).
-- 색은 예전 어두운 색 그대로 (Nick 12-09 "색은 깔끔하고 어두운 색 유지, 다만 UI/UX 디자인만 깔끔하고 세련되게"):
-- 그림은 기존 판 색(BackgroundColor3) 위에 얹는 얇은 테두리 빛·은은한 광·안쪽 그림자라 희귀도 색·켜짐/꺼짐 색·깜빡임은 예전 그대로 보임.
--   판·게이지 홈·채움: 판 자체를 ImageLabel 로 만들어 그 그림으로 (그림은 판 배경 위, 자식 글자 아래). → UiSkin.dress
--   버튼·부품 칸: 맨 뒤 자식 ImageLabel 'Skin' (버튼 자체 글자보다는 위라서 가운데는 거의 투명한 그림). → UiSkin.overlay
-- 판이 옅어지면(BackgroundTransparency, 페이드) 그림도 같이 옅어짐. 둥근 모서리(UICorner)가 바뀌면 그림 모서리도 맞춤.
-- 주 버튼(탑승·발사·뽑기·구매)은 몇 초마다 은은한 빛 띠가 한 번 훑고 지나감 (UiSkin.shine, 트윈 하나: 폰 사양).
-- Image 가 "" 면 아무것도 안 만듦 (예전 화면 그대로).

local TweenService = game:GetService("TweenService")

local UiSkin = {}

UiSkin.Image = "rbxassetid://79553309291408" :: string -- "ROFLY UI Skin" (AnchorWorks99, 12-09 Nick "이대로 적용", docs/ui-skin)

export type Piece = { Offset: Vector2, Size: Vector2, Center: Rect?, Radius: number? }

-- 아틀라스 속 조각 (make_skin.py 가 만든 표). Center = 9칸 가운데 (조각 안 좌표), Radius = 그림 속 모서리 반지름 px
UiSkin.Pieces = {
	Panel = { Offset = Vector2.new(0, 0), Size = Vector2.new(62, 78), Center = Rect.new(29, 45, 33, 49), Radius = 24 },
	Button = { Offset = Vector2.new(126, 0), Size = Vector2.new(60, 62), Center = Rect.new(28, 29, 32, 33), Radius = 24 },
	Slot = { Offset = Vector2.new(64, 0), Size = Vector2.new(60, 75), Center = Rect.new(28, 43, 32, 47), Radius = 24 },
	Track = { Offset = Vector2.new(188, 0), Size = Vector2.new(32, 37), Center = Rect.new(14, 18, 18, 22), Radius = 12 },
	Fill = { Offset = Vector2.new(222, 0), Size = Vector2.new(30, 37), Center = Rect.new(13, 17, 17, 21), Radius = 12 },
	NeedleCap = { Offset = Vector2.new(0, 80), Size = Vector2.new(16, 18) },
} :: { [string]: Piece }

-- 판 투명도가 이 값 이하일 때 그림이 다 보임. 더 투명해지면 같이 옅어지고, 판이 안 보이면(1) 그림도 안 보임
UiSkin.FullAt = {
	Panel = 0.25,
	Button = 0,
	Slot = 0,
	Track = 0.45,
	Fill = 0,
} :: { [string]: number }

function UiSkin.has(): boolean
	return UiSkin.Image ~= ""
end

-- 둥근 모서리 반지름 (UICorner 의 Offset 중 가장 큰 것). 비율(Scale)로 준 모서리(원·알약)는 nil: 그림을 안 씀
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

local function transparencyFor(kind: string, background: number): number
	local full = UiSkin.FullAt[kind] or 0
	if background >= 1 then
		return 1
	end
	return math.clamp(1 - (1 - background) / (1 - full), 0, 1)
end

-- image 에 조각 그림을 넣음 (자리·크기는 건드리지 않음)
local function paint(image: ImageLabel, kind: string)
	local piece = UiSkin.Pieces[kind]
	image.Image = UiSkin.Image
	image.ImageRectOffset = piece.Offset
	image.ImageRectSize = piece.Size
	image.ImageColor3 = Color3.new(1, 1, 1)
	if piece.Center then
		image.ScaleType = Enum.ScaleType.Slice
		image.SliceCenter = piece.Center
	else
		image.ScaleType = Enum.ScaleType.Stretch
	end
end

-- 모서리·투명도를 owner(모서리와 배경이 있는 판)에 맞춤. 둥근 모서리가 비율이면 그림을 숨김
local function fit(image: ImageLabel, owner: GuiObject, kind: string)
	local piece = UiSkin.Pieces[kind]
	local radius = cornerOf(owner)
	if radius == nil or piece.Radius == nil then
		image.ImageTransparency = 1
		return
	end
	image.SliceScale = math.max(radius, 0.01) / piece.Radius
	image.ImageTransparency = transparencyFor(kind, owner.BackgroundTransparency)
end

local function watch(owner: GuiObject, refresh: () -> ())
	owner:GetPropertyChangedSignal("BackgroundTransparency"):Connect(refresh)
	local function hook(child: Instance)
		if child:IsA("UICorner") then
			child:GetPropertyChangedSignal("CornerRadius"):Connect(refresh)
		end
	end
	for _, child in ipairs(owner:GetChildren()) do
		hook(child)
	end
	owner.ChildAdded:Connect(function(child)
		hook(child)
		if child:IsA("UICorner") then
			refresh()
		end
	end)
end

-- 판 자체가 ImageLabel 일 때 (Ui.panel·Ui.bar·발사 게이지): 그 판의 그림으로 씀
function UiSkin.dress(image: ImageLabel, kind: string)
	if not UiSkin.has() or UiSkin.Pieces[kind] == nil then
		return
	end
	paint(image, kind)
	image:SetAttribute("Skin", kind) -- 검사 도구가 봄
	local function refresh()
		fit(image, image, kind)
	end
	watch(image, refresh)
	refresh()
end

-- 버튼·부품 칸: 맨 뒤(ZIndex 0) 자식 ImageLabel 'Skin'. 판 안에 줄 맞춤(UIListLayout 등)이 있으면 그 줄에 끼므로 안 만듦/뺌.
-- 판에 UIPadding 이 있으면(아이콘 옆 글자) 그만큼 넓혀 판 전체를 덮음
function UiSkin.overlay(owner: GuiObject, kind: string): ImageLabel?
	if not UiSkin.has() or UiSkin.Pieces[kind] == nil or owner:FindFirstChild("Skin") then
		return nil
	end
	local skin = Instance.new("ImageLabel")
	skin.Name = "Skin"
	skin.BackgroundTransparency = 1
	skin.BorderSizePixel = 0
	skin.Size = UDim2.fromScale(1, 1)
	skin.ZIndex = 0
	skin:SetAttribute("Skin", kind)
	paint(skin, kind)
	local function refresh()
		local blocked = false
		local left, right, top, bottom = 0, 0, 0, 0
		for _, child in ipairs(owner:GetChildren()) do
			if child:IsA("UIGridStyleLayout") then
				blocked = true
			elseif child:IsA("UIPadding") then
				left, right = child.PaddingLeft.Offset, child.PaddingRight.Offset
				top, bottom = child.PaddingTop.Offset, child.PaddingBottom.Offset
			end
		end
		if blocked then
			skin.Parent = nil
			return
		end
		skin.Position = UDim2.fromOffset(-left, -top)
		skin.Size = UDim2.new(1, left + right, 1, top + bottom)
		fit(skin, owner, kind)
		skin.Parent = owner
	end
	watch(owner, refresh)
	owner.ChildAdded:Connect(function(child)
		if child:IsA("UIGridStyleLayout") then
			refresh()
		elseif child:IsA("UIPadding") then
			child.Changed:Connect(refresh)
			refresh()
		end
	end)
	for _, child in ipairs(owner:GetChildren()) do
		if child:IsA("UIPadding") then
			child.Changed:Connect(refresh)
		end
	end
	refresh()
	return skin
end

-- 발사 게이지 바늘: 흰 막대(marker)를 가늘게 하고 위·아래 끝에 게이지를 가리키는 작은 촉 (GPT 바늘 그림의 화살촉)
function UiSkin.needle(marker: GuiObject): { ImageLabel }?
	if not UiSkin.has() or UiSkin.Pieces.NeedleCap == nil then
		return nil
	end
	marker.Size = UDim2.new(0, 4, marker.Size.Y.Scale, marker.Size.Y.Offset)
	local caps = {}
	for _, top in ipairs({ true, false }) do
		local cap = Instance.new("ImageLabel")
		cap.Name = if top then "NeedleTop" else "NeedleBottom"
		cap.BackgroundTransparency = 1
		cap.BorderSizePixel = 0
		cap.AnchorPoint = Vector2.new(0.5, if top then 0 else 1)
		cap.Position = UDim2.fromScale(0.5, if top then 0 else 1)
		cap.Size = UDim2.fromOffset(10, 11)
		cap.Rotation = if top then 180 else 0 -- 그림은 위를 가리키는 촉: 위 끝은 뒤집어 아래(게이지)를 가리킴
		paint(cap, "NeedleCap")
		cap:SetAttribute("Skin", "NeedleCap")
		cap.Parent = marker
		table.insert(caps, cap)
	end
	return caps
end

-- 주 버튼 빛 (탑승·발사·뽑기·구매): every 초마다 은은한 흰 빛 띠가 비스듬히 한 번 훑고 지나감.
-- 둥근 모서리(UICorner Offset) 버튼만. 트윈이 끝날 때 다음 번을 예약하는 방식이라 프레임마다 도는 코드 없음 (폰 사양)
function UiSkin.shine(owner: GuiObject, every: number?): Frame?
	if not UiSkin.has() or owner:FindFirstChild("Shine") then
		return nil
	end
	local radius = cornerOf(owner)
	if radius == nil then
		return nil
	end
	local band = Instance.new("Frame")
	band.Name = "Shine"
	band.BackgroundColor3 = Color3.new(1, 1, 1)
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
	watch(owner, sync)
	owner.ChildAdded:Connect(function(child)
		if child:IsA("UIPadding") then
			child.Changed:Connect(sync)
			sync()
		end
	end)
	local padding = owner:FindFirstChildOfClass("UIPadding")
	if padding then
		padding.Changed:Connect(sync)
	end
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
