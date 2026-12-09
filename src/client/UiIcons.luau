--!strict
-- 화면(UI) 아이콘 그림 (Nick 12-09 "UI 아이콘 등이 너무 단순함, 좀 더 깔끔한 UI 이미지들로 변경",
-- "UI에 추가가 필요한 이미지 생성은 지피티 통해서 진행"): 부스터 6칸·코인·티켓·시점·고마워요·발사/탑승·최고 기록·시상 3개.
-- 그림은 GPT 로 만든 16장을 폰 사양에 맞게 한 장(1024x1024, 256 칸 4 x 4)에 모아 게임 주인 계정으로 올림.
-- 칸 번호 = 줄 * Grid + 열 (Cells). Image 가 비어 있으면 아이콘을 만들지 않고 예전 모습(글자·도형) 그대로.

local TextService = game:GetService("TextService")

local Ui = require(script.Parent:WaitForChild("Ui"))

local UiIcons = {}

UiIcons.Image = "rbxassetid://139824934271251" :: string -- 아이콘 16개 한 장 (AnchorWorks99 가 올림, Nick 12-09 승인, 12-10 칸 4 = 행성 레이더). "" 면 아이콘 없이 예전 화면
UiIcons.Tile = 256
UiIcons.Grid = 4

-- 그림 이름 → 칸 번호. 부스터는 부스터 Id, 시상은 ResultsUi 의 상 key 와 같은 이름
UiIcons.Cells = {
	Coin = 0,
	Ticket = 1,
	RescueFuel = 2,
	Turbo = 3,
	PlanetRadar = 4, -- 행성 레이더 (Nick 12-10, 예전 중력 새총 칸)
	Wormhole = 5,
	Golden = 6,
	Resonance = 7,
	View = 8,
	Thanks = 9,
	Rocket = 10,
	Arrow = 11,
	Trophy = 12,
	King = 13,
	Savior = 14,
	Hero = 15,
} :: { [string]: number }

function UiIcons.has(name: string): boolean
	return UiIcons.Image ~= "" and UiIcons.Cells[name] ~= nil
end

-- 아이콘 하나 (정사각형 ImageLabel). 그림이 없으면 nil
function UiIcons.make(parent: Instance, name: string, size: number, props: { [string]: any }?): ImageLabel?
	if not UiIcons.has(name) then
		return nil
	end
	local cell = UiIcons.Cells[name]
	local tile = UiIcons.Tile
	local icon = Ui.make("ImageLabel", {
		Name = "Icon",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(size, size),
		Image = UiIcons.Image,
		ImageRectOffset = Vector2.new((cell % UiIcons.Grid) * tile, (cell // UiIcons.Grid) * tile),
		ImageRectSize = Vector2.new(tile, tile),
		ScaleType = Enum.ScaleType.Fit,
	})
	icon:SetAttribute("Icon", name) -- 검사 도구가 봄
	if props then
		for key, value in pairs(props) do
			(icon :: any)[key] = value
		end
	end
	icon.Parent = parent
	return icon
end

local function textWidth(text: string, size: number, font: Enum.Font): number
	local ok, bounds = pcall(function()
		return TextService:GetTextSize(text, size, font, Vector2.new(100000, 1000))
	end)
	return if ok then bounds.X else #text * size * 0.5
end

-- 가운데 글자 버튼에 아이콘을 글자 바로 왼쪽에 붙임: 글자를 아이콘 몫만큼 오른쪽으로 밀어(UIPadding) 아이콘 + 글자 묶음이 가운데.
-- UIPadding 은 글자와 자식(아이콘) 모두의 칸을 줄이므로, 아이콘은 줄어든 칸의 가운데(= 글자 가운데)에서 글자 반 폭 + 틈 + 아이콘만큼 왼쪽.
-- 글자·크기·언어가 바뀌면 다시 맞춤. 그림이 없으면 아무것도 안 함
function UiIcons.beside(button: TextButton | TextLabel, name: string, size: number, gap: number?): ImageLabel?
	local icon = UiIcons.make(button, name, size, { AnchorPoint = Vector2.new(0, 0.5), ZIndex = button.ZIndex })
	if icon == nil then
		return nil
	end
	local space = gap or math.max(4, math.floor(size * 0.22 + 0.5))
	Ui.make("UIPadding", { Name = "IconPadding", PaddingLeft = UDim.new(0, size + space), Parent = button })
	local function place()
		local width = textWidth(button.Text, button.TextSize, button.Font)
		icon.Position = UDim2.new(0.5, -math.floor(width / 2 + space + size + 0.5), 0.5, 0)
	end
	button:GetPropertyChangedSignal("Text"):Connect(place)
	button:GetPropertyChangedSignal("TextSize"):Connect(place)
	place()
	return icon
end

return UiIcons
