-- 부스터 메뉴: 비행 중 화면 왼쪽에 떠 있는 부스터 6종 버튼. 누르면 바로 씁니다.
-- 종류마다 한 비행에 로켓 전체에서 1번 (먼저 누른 사람이 씀). 티켓을 1장씩 씁니다.
-- 버튼 칸 아래 줄에 지금 상태를 적습니다: 티켓 1 / 위기 때만 / 값(티켓이 없을 때) / 사용 중… / 12초(효과 남은 시간) / 적용 중 / 사용됨.
-- 티켓이 없을 때 누르면 티켓 1장 구매 창(Roblox)을 띄우고, 사면 그 부스터를 바로 씁니다 (Nick 12-04, 값·구매는 ShopUi).
-- 머리글 오른쪽의 + 는 상점 창(티켓 6장 묶음도 있음)을 엽니다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Boosters = require(Shared:WaitForChild("Boosters"))
local Config = require(Shared:WaitForChild("Config"))
local Lang = require(Shared:WaitForChild("Lang"))
local Net = require(Shared:WaitForChild("Net"))

local ShopUi = require(script.Parent:WaitForChild("ShopUi"))
local State = require(script.Parent:WaitForChild("State"))
local Ui = require(script.Parent:WaitForChild("Ui"))
local UiIcons = require(script.Parent:WaitForChild("UiIcons"))

local BoosterMenu = {}

local C = Ui.Colors

-- 부스터마다 버튼 색
local COLORS: { [string]: Color3 } = {
	RescueFuel = C.Orange,
	Turbo = C.Red,
	PlanetRadar = C.Cyan, -- 행성 레이더 (Nick 12-10, 중력 새총 자리)
	Wormhole = C.Purple,
	Golden = C.Yellow,
	Resonance = C.Green,
}

-- 칸 배치 (기준 화면 1280x720 단위). 한 줄에 2칸씩 3줄, 왼쪽 끝에 붙임.
-- 세로로는 예전 비행 정보 판과 같은 높이(화면 높이의 40% 를 가운데로)라서
-- 위쪽의 Roblox 메뉴 아이콘(휴대폰에서 기준 단위로 약 115 까지)과 아래쪽 터치 방향 버튼(432 부터)에 닿지 않습니다.
-- 누르면 확인 없이 바로 쓰므로, 손가락으로 누르는 기기(키보드 없음)는 칸을 키워 잘못 누르기 어렵게 합니다.
-- Nick 12-09 "UI가 너무 난잡해, 화면 잘 보이도록 크기나 배치 변경": 칸 80·66 → 72·60, 틈·머리글·글자도 같이 줄임
local TOUCH_ONLY = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local TILE = if TOUCH_ONLY then 72 else 60
local NAME_SIZE = if TOUCH_ONLY then 17 else 15
local NAME_MIN_SIZE = 11 -- 영어 이름이 칸보다 길 때 여기까지 줄임 (Resonance·Wormhole)
local NAME_PAD = 2 -- 이름 글자와 칸 양옆 테두리 사이
local NAME_SPREAD = 2 -- 가장 작은 이름보다 이만큼까지만 크게 (칸마다 글자 크기가 들쭉날쭉하지 않게)
local STATUS_SIZE = if TOUCH_ONLY then 13 else 12
local GAP = 5
local COLS = 2
local HEADER = 22
local HEADER_SIZE = 14
local SHOP_WIDTH = if TOUCH_ONLY then 34 else 26 -- 머리글 오른쪽 끝의 + (상점 창 열기)
-- 아이콘 그림이 있으면(UiIcons, Nick 12-09) 칸 위쪽에 그림, 그 아래 한 줄 이름(영어는 짧은 이름), 맨 아래 상태 줄
local ICON_SIZE = if TOUCH_ONLY then 36 else 27
local ICON_TOP = 2
local ICON_NAME_SIZE = if TOUCH_ONLY then 13 else 11
local ICON_NAME_MIN_SIZE = 9
BoosterMenu.Left = 16
BoosterMenu.Width = COLS * TILE + (COLS - 1) * GAP

type Tile = {
	info: any, -- Config.Boosters.List 의 한 줄
	button: TextButton,
	nameLabel: TextLabel,
	statusLabel: TextLabel,
	stroke: UIStroke,
	color: Color3,
	icon: ImageLabel?, -- 아이콘 그림 (없으면 nil: 예전처럼 두 줄 이름)
}

local root: Frame
local menu: Frame
local header: TextLabel
local tooltip: TextLabel
local tooltipUntil = 0
local tiles: { Tile } = {}
local pendingUntil: { [string]: number } = {} -- 누른 뒤 서버 답을 기다리는 동안 (os.clock 기준)
-- 티켓 없이 눌러 구매 창을 띄운 부스터: 티켓이 들어오면 바로 씀 (wantUntil 까지만 기억, os.clock 기준)
local wantId: string? = nil
local wantUntil = 0

-- 부스터의 색 (사용 알림의 화면 번쩍임도 같은 색)
function BoosterMenu.colorOf(id: string): Color3
	return COLORS[id] or C.Cyan
end

local function toast(text: string)
	State.emit("Toast", text)
end

-- 지금 이 부스터를 쓸 수 있는지와, 버튼 아래 줄에 적을 글
local function status(tile: Tile): (boolean, string, string)
	local id = tile.info.Id
	local t = State.flight.t
	if State.flag(Boosters.usedAttribute(id)) then
		local untilT = State.number(Boosters.untilAttribute(id))
		if untilT > t then
			return false, Lang.f("%d초", math.ceil(untilT - t)), "active"
		elseif id == "Golden" or id == "PlanetRadar" then
			-- 황금 항로는 비행 끝까지, 행성 레이더는 정산 때 다음 행성 슬롯에서 효과가 남
			return false, Lang.t("적용 중"), "active"
		end
		return false, Lang.t("사용됨"), "used"
	end
	if (pendingUntil[id] or 0) > os.clock() then
		return false, Lang.t("사용 중…"), "pending"
	end
	if id == "RescueFuel" and not State.flag("Crisis") then
		return false, Lang.t("위기 때만"), "locked"
	end
	if State.myNumber("Tickets") < tile.info.Cost then
		if ShopUi.canBuy(Config.Shop.QuickBuy) then
			return false, ShopUi.priceText(Config.Shop.QuickBuy), "buy" -- 누르면 구매 창
		end
		return false, Lang.t("티켓 없음"), "locked"
	end
	-- 쓰는 값: 한국어 "티켓 1", 영어 "Ticket ×1" (화면 위 보유 티켓 "Tickets 3" 과 헷갈리지 않게 뜻 구분 cost)
	return true, Lang.format(Lang.t("티켓 %d", "cost"), { tile.info.Cost }), "ready"
end

-- 서버에 부스터 사용을 보냄
local function use(id: string)
	pendingUntil[id] = os.clock() + Config.Boosters.PendingSeconds
	Net.event("UseItem"):FireServer(id)
end

local function press(tile: Tile)
	if State.phase() ~= "Flight" or State.role() ~= "Crew" then
		return
	end
	local info = tile.info
	local id = info.Id
	if State.flag(Boosters.usedAttribute(id)) then
		local by = State.text(Boosters.byAttribute(id))
		toast(if by ~= "" then Lang.f("%s: %s 님이 이미 썼습니다", info.Name, by) else Lang.f("%s: 이번 비행에 이미 썼습니다", info.Name))
		State.emit("Sound", "Wrong")
		return
	end
	if (pendingUntil[id] or 0) > os.clock() then
		return
	end
	if id == "RescueFuel" and not State.flag("Crisis") then
		toast(Lang.t("구원 연료는 위기 때만 쓸 수 있습니다"))
		State.emit("Sound", "Wrong")
		return
	end
	if State.myNumber("Tickets") < info.Cost then
		-- 티켓 1장 구매 창을 띄우고, 사면 이 부스터를 바로 쓰도록 기억해 둠
		if ShopUi.buy(Config.Shop.QuickBuy) then
			wantId = id
			wantUntil = os.clock() + Config.Shop.WantSeconds
			State.emit("Sound", "Press")
		else
			toast(Lang.t("티켓이 없습니다"))
			State.emit("Sound", "Wrong")
		end
		return
	end
	State.emit("Sound", "Press")
	use(id)
end

-- 구매 창을 띄워 둔 부스터: 티켓이 들어왔으면 바로 씀. 비행이 끝났거나(다음 판으로 넘어가지 않게 바로 잊음) 그사이 못 쓰게 됐으면 티켓만 남김
local function useWanted()
	local id = wantId
	if id == nil then
		return
	end
	local info = Boosters.get(id)
	if info == nil or os.clock() > wantUntil or not State.flying() or State.role() ~= "Crew" then
		wantId = nil
		return
	end
	if State.myNumber("Tickets") < info.Cost then
		return -- 아직 결제 중
	end
	wantId = nil
	if State.flag(Boosters.usedAttribute(id)) or (id == "RescueFuel" and not State.flag("Crisis")) then
		return
	end
	use(id)
end

-- 마우스를 올리면 버튼 오른쪽에 설명 (터치 기기는 쓰고 나면 위쪽 알림으로 알 수 있음)
local TIP_SIZE = 17
local function showTooltip(tile: Tile, index: number)
	local row = math.floor((index - 1) / COLS)
	local text = Lang.f("%s · %s · 티켓 %d", tile.info.Name, tile.info.Desc, tile.info.Cost)
	local width = 360
	local ok, bounds = pcall(function()
		return TextService:GetTextSize(text, TIP_SIZE, Ui.Font, Vector2.new(100000, 1000))
	end)
	if ok then
		width = bounds.X + 24
	end
	tooltip.Text = text
	tooltip.Size = UDim2.fromOffset(width, 34)
	tooltip.Position = UDim2.new(0, BoosterMenu.Width + 10, 0, HEADER + row * (TILE + GAP) + TILE / 2)
	tooltip.Visible = true
	tooltipUntil = os.clock() + 4
end

-- 이름은 두 줄로 ("터보 엔진" -> "터보" / "엔진"). 아이콘이 있으면 아이콘 아래 한 줄 (영어는 짧은 이름: Rescue·Turbo·Radar…)
local function nameText(info: any): string
	if UiIcons.has(info.Id) then
		return Lang.t(info.Name, "short")
	end
	return (string.gsub(Lang.t(info.Name), " ", "\n"))
end

-- 이름 글자와 크기를 지금 언어로. 영어는 낱말이 칸보다 길면 줄이고, 다른 칸도 그와 비슷한 크기로 맞춤 (한국어는 NAME_SIZE 그대로)
local function fitNames()
	local smallest = math.huge
	local sizes: { number } = {}
	for index, tile in ipairs(tiles) do
		local text = nameText(tile.info)
		tile.nameLabel.Text = text
		if tile.icon then
			sizes[index] = Ui.fitAny(text, ICON_NAME_SIZE, ICON_NAME_MIN_SIZE, TILE - 2 * NAME_PAD)
		else
			sizes[index] = Ui.fitText(text, NAME_SIZE, NAME_MIN_SIZE, TILE - 2 * NAME_PAD)
		end
		smallest = math.min(smallest, sizes[index])
	end
	for index, tile in ipairs(tiles) do
		tile.nameLabel.TextSize = math.min(sizes[index], smallest + NAME_SPREAD)
	end
end

local function buildTile(info: any, index: number): Tile
	local col = (index - 1) % COLS
	local row = math.floor((index - 1) / COLS)
	local color = BoosterMenu.colorOf(info.Id)
	local button = Ui.button(menu, "Booster_" .. info.Id, "", NAME_SIZE, C.PanelLight, {
		Position = UDim2.fromOffset(col * (TILE + GAP), HEADER + row * (TILE + GAP)),
		Size = UDim2.fromOffset(TILE, TILE),
		AutoButtonColor = true,
	})
	local stroke = Ui.stroke(button, color, 2, 0)
	local icon = UiIcons.make(button, info.Id, ICON_SIZE, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, ICON_TOP),
		ZIndex = button.ZIndex,
	})
	local nameLabel = Ui.label(button, "Name", nameText(info), if icon then ICON_NAME_SIZE else NAME_SIZE, {
		Position = if icon then UDim2.fromOffset(NAME_PAD, ICON_TOP + ICON_SIZE - 1) else UDim2.fromOffset(0, 5),
		Size = if icon then UDim2.new(1, -2 * NAME_PAD, 0, ICON_NAME_SIZE + 2) else UDim2.new(1, 0, 1, -(STATUS_SIZE + 12)),
		TextStrokeTransparency = 0.3,
	})
	nameLabel:SetAttribute("OwnLang", true) -- 언어가 바뀌면 fitNames 가 다시 씀 (Locale 은 건드리지 않음)
	local statusLabel = Ui.label(button, "Status", "", STATUS_SIZE, {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 0, 1, -4),
		Size = UDim2.new(1, 0, 0, STATUS_SIZE + 3),
		Font = Ui.FontLight,
		TextStrokeTransparency = 0.4,
	})
	local tile: Tile = {
		info = info,
		button = button,
		nameLabel = nameLabel,
		statusLabel = statusLabel,
		stroke = stroke,
		color = color,
		icon = icon,
	}
	button.Activated:Connect(function()
		press(tile)
	end)
	button.MouseEnter:Connect(function()
		showTooltip(tile, index)
	end)
	button.MouseLeave:Connect(function()
		tooltip.Visible = false
	end)
	return tile
end

function BoosterMenu.init()
	local _, base = Ui.screen("RoflyBoosters", 11)
	root = base
	local rows = math.ceil(#Boosters.List / COLS)
	menu = Ui.frame(root, "BoosterMenu", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, BoosterMenu.Left, 0.4, 0),
		Size = UDim2.fromOffset(BoosterMenu.Width, HEADER + rows * TILE + (rows - 1) * GAP),
		Visible = false,
	})
	-- 머리글은 + 버튼 왼쪽까지만: 티켓 수가 길어지면(두 자리·다른 언어) 글자를 줄여서 + 를 가리지 않게
	header = Ui.label(menu, "Header", Lang.t("부스터"), HEADER_SIZE, {
		Size = UDim2.new(1, -(SHOP_WIDTH + 4), 0, HEADER - 4),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = C.Dim,
		TextStrokeTransparency = 0.3,
		TextScaled = true,
	})
	Ui.make("UITextSizeConstraint", { MaxTextSize = HEADER_SIZE, MinTextSize = 10, Parent = header })
	-- 상점 창 열기 (티켓 6장 묶음). 머리글 오른쪽 끝
	local shopButton = Ui.button(menu, "BoosterShop", "+", 18, C.Green:Lerp(C.Panel, 0.35), {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 0),
		Size = UDim2.fromOffset(SHOP_WIDTH, HEADER - 4),
	})
	Ui.corner(shopButton, 7)
	Ui.stroke(shopButton, C.Green, 1, 0)
	shopButton.Activated:Connect(function()
		State.emit("Sound", "Press")
		State.emit("ShopOpen")
	end)
	tooltip = Ui.label(menu, "BoosterTip", "", TIP_SIZE, {
		AnchorPoint = Vector2.new(0, 0.5),
		Size = UDim2.fromOffset(360, 34),
		BackgroundColor3 = C.Panel,
		BackgroundTransparency = 0.1,
		TextStrokeTransparency = 1,
		ZIndex = 3,
		Visible = false,
	})
	Ui.corner(tooltip, 8)
	for index, info in ipairs(Boosters.List) do
		table.insert(tiles, buildTile(info, index))
	end
	fitNames()
	Lang.onChanged(fitNames) -- 게임 도중에 언어를 바꾸면 이름도 다시 (줄을 나눈 이름은 Locale 이 못 되돌림)
	State.on("Phase", function(phase: string)
		if phase == "Flight" then
			table.clear(pendingUntil)
		end
	end)
	-- 구매 창을 사지 않고 닫았으면 기억해 둔 부스터를 잊음 (나중에 상점에서 산 티켓으로 갑자기 쓰이지 않게)
	State.on("ShopPrompt", function(_id: any, purchased: any)
		if purchased ~= true then
			wantId = nil
		end
	end)
end

function BoosterMenu.update(_dt: number)
	local show = State.flying() and State.role() == "Crew" -- 충격파에 잡히면(엔딩) 바로 숨김
	menu.Visible = show
	useWanted()
	if not show then
		tooltip.Visible = false
		return
	end
	local clock = os.clock()
	if tooltip.Visible and clock > tooltipUntil then
		tooltip.Visible = false
	end
	header.Text = Lang.f("부스터 · 티켓 %d", State.myNumber("Tickets"))
	local crisis = State.flag("Crisis")
	local pulse = 0.5 + 0.5 * math.sin(clock * 9)
	for _, tile in ipairs(tiles) do
		local id = tile.info.Id
		if pendingUntil[id] and State.flag(Boosters.usedAttribute(id)) then
			pendingUntil[id] = nil -- 서버가 받아 줌
		end
		local ready, text, kind = status(tile)
		tile.statusLabel.Text = text
		tile.button:SetAttribute("Ready", ready) -- 검사 도구가 읽음
		local button = tile.button
		if kind == "ready" then
			-- 쓸 수 있음: 부스터 색 (아이콘이 있으면 그림이 돋보이게 조금 어둡게)
			button.BackgroundColor3 = tile.color:Lerp(C.Panel, if tile.icon then 0.6 else 0.35)
			button.BackgroundTransparency = 0.05
			tile.nameLabel.TextColor3 = C.Text
			tile.statusLabel.TextColor3 = C.Text
			tile.stroke.Color = tile.color
			tile.stroke.Thickness = 2
			if id == "RescueFuel" and crisis then
				-- 위기 때 구원 연료는 깜박여서 눈에 띄게
				tile.stroke.Color = C.White
				tile.stroke.Thickness = 2 + 2 * pulse
				button.BackgroundColor3 = tile.color:Lerp(C.Panel, 0.15 * pulse)
			end
		elseif kind == "active" then
			-- 효과가 도는 중: 밝게
			button.BackgroundColor3 = tile.color:Lerp(C.Panel, if tile.icon then 0.3 else 0.1)
			button.BackgroundTransparency = 0
			tile.nameLabel.TextColor3 = C.Text
			tile.statusLabel.TextColor3 = C.Text
			tile.stroke.Color = C.White
			tile.stroke.Thickness = 2
		elseif kind == "buy" then
			-- 티켓이 없음: 누르면 살 수 있으니 어둡게 하지 않고 값을 금색으로
			button.BackgroundColor3 = C.PanelLight
			button.BackgroundTransparency = 0.1
			tile.nameLabel.TextColor3 = C.Text
			tile.statusLabel.TextColor3 = C.Yellow
			tile.stroke.Color = tile.color
			tile.stroke.Thickness = 1
		else
			-- 못 씀 (위기 때만·티켓 없음·사용 중·사용됨): 어둡게
			button.BackgroundColor3 = if kind == "used" then C.Panel else C.PanelLight
			button.BackgroundTransparency = 0.15
			tile.nameLabel.TextColor3 = if kind == "used" then C.Dim else C.Text
			tile.statusLabel.TextColor3 = C.Dim
			tile.stroke.Color = if kind == "used" then C.Line else tile.color
			tile.stroke.Thickness = 1
		end
		local icon = tile.icon
		if icon then
			-- 쓸 수 있으면 그림 그대로, 못 쓰면 흐리게, 다 쓴 것은 회색으로
			icon.ImageTransparency = if kind == "used" then 0.55 elseif kind == "locked" or kind == "pending" then 0.35 else 0
			icon.ImageColor3 = if kind == "used" then Color3.fromRGB(150, 150, 160) else C.White
		end
	end
end

return BoosterMenu
