-- 부품 조립 화면: 조립(빌드) 단계에 승무원에게 따로 뜨는 화면.
-- 부품 종류마다 그리드가 있고(기획서 '부품 그리드' 그림처럼 발사·비행·버튼 입력 3열 × 2줄), 테두리가 빛나는 그리드의
-- 열린 빈 칸(+)을 눌러 내 부품을 종류마다 1개씩 꽂습니다. 다른 승무원(봇 포함)이 꽂는 것도 바로 보이고,
-- 부품이 꽂힐수록 예상 거리가 오릅니다. 이미 꽂은 종류는 다른 빈 칸을 누르면 그 칸으로 옮깁니다.
-- 꽂힌 칸 색은 부품 종류가 아니라 그 부품의 희귀도 색입니다 (Nick 11-29, 아래 rarityColor).
-- 화면은 '닫기' / '부품 조립 열기' 버튼이나 B 키(게임패드 Y)로 껐다 켤 수 있고, 조립이 시작될 때마다 다시 열립니다.
-- 그리드는 서버가 RoundState.Grid 폴더의 속성으로 알려 줍니다 (서버 Assembly.luau 참고).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Catalog = require(Shared:WaitForChild("Catalog"))
local Config = require(Shared:WaitForChild("Config"))
local Fmt = require(Shared:WaitForChild("Fmt"))
local Lang = require(Shared:WaitForChild("Lang"))
local Net = require(Shared:WaitForChild("Net"))

local State = require(script.Parent:WaitForChild("State"))
local Ui = require(script.Parent:WaitForChild("Ui"))
local UiSkin = require(script.Parent:WaitForChild("UiSkin"))
local Fx = require(script.Parent:WaitForChild("Fx"))

local BuildUi = {}

local C = Ui.Colors
local stateFolder: Instance = ReplicatedStorage:WaitForChild(Net.StateName)

-- 부품 종류별 짧은 설명 (카드 제목 옆)
local TYPE_DESC: { [string]: string } = {
	engine = "발사 속도",
	heat = "최대 출력 시간",
	fuel = "추진 시간",
	sail = "연료 뒤 추진",
	nav = "미션 성공 가속",
	core = "콤보 배율",
}
-- 부품 색 = 희귀도 색 (Nick 11-29 "부품은 종류별로 색을 주지 말고 희귀도 별로 색을 띄울것"):
-- 꽂힌 칸은 그 사람 부품의 희귀도 색 (일반 회색·희귀 파랑·영웅 보라·전설 주황금. Config.Parts.RarityColors 를 그대로,
-- 머리 뒤 희귀도 구·뽑기와 같은 표). 부품 종류마다 색을 따로 두지 않고(종류 색이 희귀도 색과 헷갈리지 않게) 종류는 카드 제목·자리로 구별.
-- 카드 테두리·빈 칸(+)은 종류와 상관없이 같은 흰빛. 선실 장착판(PartsBoard)·'내 부품' 판(MyParts)·뽑기/내 장비 탭(GachaUi)도 같은 규칙
local SLOT_COLOR = Color3.fromRGB(220, 228, 245) -- 빈 칸(+)의 테두리와 + 글자
local TODO_COLOR = Color3.fromRGB(240, 244, 255) -- 내 부품을 아직 안 꽂은 종류의 카드 테두리 (어디에 꽂을지 보이게)
local STARS = { "★", "★★", "★★★", "★★★★" } -- 예전 레어도 표시. 뽑기 PR 부터 ★ 는 돌파 단계라 칸에는 레어도 이름을 씀
-- 내 부품 표시 색 (Nick 11-27: 현황판에서 내 부품은 구별되게). 희귀도 색 4개 어디에도 없는 분홍으로,
-- 조립 화면·장착판·'내 부품' 패널이 같이 씀
local MINE_COLOR = Color3.fromRGB(255, 72, 196)
local TAKEN_FADE = 0.4 -- 남이 꽂은 칸은 이만큼 흐리게 (내 칸이 더 눈에 띄게)
local PENDING_FADE = 0.55 -- 누르고 서버를 기다리는 칸은 내 부품 희귀도 색을 이만큼 옅게
BuildUi.Stars = STARS
BuildUi.MineColor = MINE_COLOR
BuildUi.TakenFade = TAKEN_FADE
local CELL_CLOSED = Color3.fromRGB(20, 24, 36)
local CELL_OPEN = Color3.fromRGB(32, 38, 56)
local INK = Color3.fromRGB(18, 22, 32) -- 밝은 칸 위의 글자
-- 칸 글자 색: 화면에 보이는 칸 색이 밝으면 어두운 글자(INK), 어두우면 흰 글자.
-- 영웅 보라와 흐린 남의 칸(뒤 카드 색 BACKDROP 과 섞여 어두워짐)은 흰 글자가 잘 읽힘. 밝기는 sRGB 상대 휘도,
-- 두 글자 색의 대비가 같아지는 곳이 약 0.2 (일반 회색 0.25·희귀 파랑 0.24·전설 주황 0.37 은 어두운 글자, 영웅 보라 0.16 은 흰 글자)
local BACKDROP = Color3.fromRGB(26, 31, 46)
local INK_SWITCH = 0.2
local TOGGLE_KEYS: { [Enum.KeyCode]: boolean } = { [Enum.KeyCode.B] = true, [Enum.KeyCode.ButtonY] = true }
local PENDING_TIMEOUT = 2 -- 누른 칸이 이 시간(초) 안에 서버에서 내 칸이 되지 않으면 다시 누르게 안내

-- 배치 (기준 1280x720 단위). 위쪽 안내(조립 남은 시간, 0~78) 바로 아래부터 화면 아래 가까이까지 씀
local PANEL_WIDTH = 940 -- 오른쪽 위 시점·디버그 버튼(오른쪽 끝에서 166)과 겹치지 않게
local PANEL_TOP = 82
local PANEL_BOTTOM = 10
local HEADER_HEIGHT = 56 -- 버튼 높이 44 (휴대폰에서도 누르기 쉽게)
local GAUGE_HEIGHT = 5
local NOTICE_TOP = HEADER_HEIGHT + GAUGE_HEIGHT + 2
local NOTICE_HEIGHT = 22
local CARDS_TOP = NOTICE_TOP + NOTICE_HEIGHT + 3
local CARD_GAP = 10
local CARD_PAD = 8
local CARD_TITLE = 26
local CELL_GAP = 4
-- 그리드 한 변 (기준 화면 높이 720 일 때: 카드에서 제목 줄을 뺀 높이. 화면이 더 높으면 그리드도 커짐). 칸 글자 크기를 정할 때 씀
local GRID_SIDE = math.min(
	(PANEL_WIDTH - 4 * CARD_GAP) / 3 - 2 * CARD_PAD,
	(Ui.RefHeight - PANEL_TOP - PANEL_BOTTOM - CARDS_TOP - 2 * CARD_GAP) / 2 - (CARD_TITLE + CARD_PAD)
)
local SUB_MIN_SIZE = 8 -- 칸의 희귀도 이름: 영어(Legendary)가 칸보다 넓으면 여기까지 줄임

type Cell = {
	button: TextButton,
	stroke: UIStroke,
	main: TextLabel?,
	sub: TextLabel?,
	who: TextLabel?,
	look: string, -- "closed" | "open" | "pending" | "mine" | "taken"
	value: number,
	rarity: number, -- 칸 색을 정한 부품 희귀도 (꽂힌 칸은 꽂은 사람, 누른 칸은 내 부품)
	level: number,
}
type Card = {
	frame: Frame,
	stroke: UIStroke,
	count: TextLabel,
	check: TextLabel,
	cells: { [number]: Cell },
}

local root: Frame
local panel: Frame
local mineLabel: TextLabel
local statusLabel: TextLabel
local autoButton: TextButton
local closeButton: TextButton
local gaugeFill: Frame
local noticeLabel: TextLabel
local expectLabel: TextLabel
local cardsFrame: Frame
local openButton: TextButton

local cards: { [string]: Card } = {}
local bound: Instance? = nil -- 지금 그려 둔 Grid 폴더
local boundTypes = 0 -- 그때 찾은 종류 폴더 수 (덜 왔으면 다시 그림)
local connections: { RBXScriptConnection } = {}
local dirty = false
local open = true -- 화면을 켜 둠 (조립이 시작될 때마다 다시 켬)
local pending: { [string]: { cell: number, at: number } } = {} -- 종류 -> 내가 누르고 서버를 기다리는 칸
local myCount = 0 -- 내가 꽂은 종류 수 (서버 기준)
local prevCount = 0 -- 지난번 refresh 때의 myCount (다 꽂은 순간을 알려고)
local statusUntil = 0
local warned = false -- 이번 조립에 선장에게 곧 카운트다운이라고 알렸는지
local lastExpected = -1

-- ------------------------------------------------------------ 작은 도구
local function say(text: string, color: Color3?, seconds: number?)
	statusLabel.Text = text
	statusLabel.TextColor3 = color or C.Text
	statusUntil = os.clock() + (seconds or 3)
end

local function nameOf(seat: number): string
	local folder = bound
	local name = folder and folder:GetAttribute("Name" .. tostring(seat))
	return if type(name) == "string" then Lang.name(name) else Lang.t("다른 승무원")
end

local function gridNumber(name: string, default: number): number
	local folder = bound
	local value = folder and folder:GetAttribute(name)
	return if type(value) == "number" then value else default
end

-- 그 좌석 승무원의 그 종류 부품 레어도·레벨: 종류 폴더 속성(attrs) Ra<좌석>·Lv<좌석> ('각자 부품'이면 사람마다 다름).
-- 없으면 이번 판 장비 (gearRarity·gearLevel = Grid 의 Rarity·Level)
local function partFrom(attrs: { [string]: any }, seat: number, gearRarity: number, gearLevel: number): (number, number)
	local rarity = attrs["Ra" .. tostring(seat)]
	local level = attrs["Lv" .. tostring(seat)]
	return if type(rarity) == "number" then rarity else gearRarity, if type(level) == "number" then level else gearLevel
end

-- 희귀도 색 (1 일반 · 2 희귀 · 3 영웅 · 4 전설). 표는 Config.Parts.RarityColors (Catalog.RarityColors 가 Color3 로 바꿔 둠)
local function rarityColor(rarity: number): Color3
	local colors = Catalog.RarityColors
	return colors[math.clamp(math.floor(rarity), 1, #colors)]
end
BuildUi.rarityColor = rarityColor

local function linear(c: number): number
	return if c <= 0.04045 then c / 12.92 else ((c + 0.055) / 1.055) ^ 2.4
end

-- 칸 색 color 를 fade 만큼 흐리게 칠했을 때 그 위에 쓸 글자 색 (INK 또는 흰색)
local function inkOn(color: Color3, fade: number): Color3
	local seen = color:Lerp(BACKDROP, fade)
	local luminance = 0.2126 * linear(seen.R) + 0.7152 * linear(seen.G) + 0.0722 * linear(seen.B)
	return if luminance > INK_SWITCH then INK else C.White
end

-- 칸에 쓰는 레벨 (만렙은 MAX)
local function levelText(level: number): string
	if level >= Config.Progress.MaxLevel then
		return "MAX"
	end
	return "Lv" .. tostring(math.floor(level))
end
BuildUi.levelText = levelText

local function setOpen(value: boolean)
	if open ~= value then
		open = value
		State.emit("Sound", "Press")
	end
end

-- 장착 연출 (Nick 12-10 "효과들이나 이펙트는 화려하게"): 꽂히는 순간 그 칸에서 희귀도 색 고리가 퍼짐.
-- 내 부품은 불티도 튀고(희귀도가 높을수록 많이), 영웅·전설은 반짝임까지. 남의 부품은 작은 고리만 (여럿이 한꺼번에 꽂아도 어지럽지 않게)
local fxLayer: any = nil

local function placedFx(cell: Cell, color: Color3, mine: boolean, rarity: number)
	local at = if fxLayer then fxLayer:pointOf(cell.button) else nil
	if at == nil then
		return
	end
	fxLayer:ring({ at = at, from = 12, to = if mine then 60 else 34, thick = if mine then 5 else 3, thickTo = 1, color = color, alpha = 0.9, time = 0.42 })
	if mine then
		fxLayer:sparks({
			at = at,
			count = 7 + math.floor(1.5 * (math.clamp(math.floor(rarity), 1, #Config.Parts.RarityNames) - 1)), -- 일반 7 … 전설 16
			speed = { 120, 300 },
			gravity = 520,
			size = { 4, 8 },
			colors = { color, C.White },
			time = { 0.35, 0.6 },
			spin = 300,
		})
		if rarity >= Config.Parts.Tier.Epic then
			fxLayer:glint({ at = at, size = 34 + 8 * rarity, color = C.White }) -- 영웅 74 · 신화 82 · 전설 90
		end
	end
end

-- ------------------------------------------------------------ 칸 그리기
-- rarity·level: 칸에 든 부품 (꽂힌 칸은 꽂은 사람 것, 누른 칸은 내 것. 빈 칸·닫힌 칸은 쓰지 않음)
local function paint(cell: Cell, look: string, value: number, rarity: number, level: number)
	if cell.look == look and cell.value == value and cell.rarity == rarity and cell.level == level then
		return
	end
	local before = cell.look
	cell.look = look
	cell.value = value
	cell.rarity = rarity
	cell.level = level
	local color = rarityColor(rarity)
	local ink = INK
	local button = cell.button
	local stroke = cell.stroke
	local main, sub, who = cell.main, cell.sub, cell.who
	local mainText, subText, whoText = "", "", ""
	button.Text = ""
	-- 꽂힌 칸·누른 칸은 볼록한 부품, 빈 칸·닫힌 칸은 오목한 자리
	UiSkin.raise(button, look ~= "closed" and look ~= "open")
	if look == "closed" then
		button.BackgroundColor3 = CELL_CLOSED
		button.BackgroundTransparency = 0.3
		stroke.Enabled = false
	elseif look == "open" then
		-- 빈 칸: 종류와 상관없이 같은 흰빛 테두리와 +
		button.BackgroundColor3 = CELL_OPEN
		button.BackgroundTransparency = 0
		stroke.Enabled = true
		stroke.Color = SLOT_COLOR
		stroke.Thickness = 1.5
		stroke.Transparency = 0.25
		ink = SLOT_COLOR
		if main then
			mainText = "+"
		else
			button.Text = "+"
			button.TextColor3 = SLOT_COLOR
		end
	elseif look == "pending" then
		-- 누르고 서버를 기다리는 칸: 내 부품 희귀도 색으로 옅게
		button.BackgroundColor3 = color
		button.BackgroundTransparency = PENDING_FADE
		stroke.Enabled = true
		stroke.Color = C.White
		stroke.Thickness = 2
		stroke.Transparency = 0
		ink = inkOn(color, PENDING_FADE)
		mainText = "…"
	else
		-- 꽂힌 칸: 그 사람 부품의 희귀도 색, 레벨과 희귀도 이름, 꽂은 사람.
		-- 내 칸은 분홍 굵은 테두리와 분홍 '나' 딱지, 남의 칸은 조금 흐리게
		local mine = look == "mine"
		button.BackgroundColor3 = color
		button.BackgroundTransparency = if mine then 0 else TAKEN_FADE
		stroke.Enabled = mine
		stroke.Color = MINE_COLOR
		stroke.Thickness = 4
		stroke.Transparency = 0
		ink = inkOn(color, if mine then 0 else TAKEN_FADE)
		mainText = levelText(level)
		subText = Lang.t(Config.Parts.RarityNames[math.clamp(math.floor(rarity), 1, #Config.Parts.RarityNames)])
		whoText = if mine then Lang.t("나") else nameOf(value)
		if before == "open" or before == "pending" then
			-- 장착 연출: 꽂히는 순간 잠깐 밝게 + 희귀도 색 고리·불티
			button.BackgroundColor3 = C.White
			Ui.tween(button, 0.35, { BackgroundColor3 = color })
			placedFx(cell, color, mine, rarity)
		end
	end
	if main then
		main.Text = mainText
		main.TextColor3 = ink
	end
	if sub then
		sub.Text = subText
		sub.TextColor3 = ink
	end
	if who then
		local badge = look == "mine"
		who.Text = whoText
		who.TextColor3 = if badge then C.White else ink
		who.BackgroundColor3 = MINE_COLOR
		who.BackgroundTransparency = if badge then 0 else 1
	end
end

-- 칸 하나 (TextButton). mode: "big"(이름까지) | "mid"(레벨·별) | "small"(색만). subSize = 희귀도 이름 글자 크기
local function makeCell(parent: Instance, typeId: string, index: number, size: number, mode: string, subSize: number): Cell
	local row = math.floor((index - 1) / size)
	local col = (index - 1) % size
	local button = Ui.make("TextButton", {
		Name = string.format("Cell_%s_%d", typeId, index),
		AutoButtonColor = false,
		BackgroundColor3 = CELL_CLOSED,
		BorderSizePixel = 0,
		Font = Ui.Font,
		Text = "",
		TextSize = 14,
		TextColor3 = C.Text,
		Position = UDim2.new(col / size, CELL_GAP / 2, row / size, CELL_GAP / 2),
		Size = UDim2.new(1 / size, -CELL_GAP, 1 / size, -CELL_GAP),
		Parent = parent,
	})
	Ui.corner(button, if mode == "small" then 3 else 6)
	if mode ~= "small" then
		UiSkin.overlay(button, "Slot") -- 엠보: 꽂힌 칸은 볼록, 빈 칸은 오목 (paint). 칸이 아주 많은 작은 칸은 평면 (폰 사양)
	end
	local stroke = Ui.stroke(button, C.White, 2, 0)
	stroke.Enabled = false
	local cell: Cell = { button = button, stroke = stroke, main = nil, sub = nil, who = nil, look = "", value = -1, rarity = 0, level = 0 }
	if mode ~= "small" then
		local big = mode == "big"
		local mainSize = if big then (if size <= 3 then 24 else 19) else 15
		cell.main = Ui.label(button, "Main", "", mainSize, {
			Position = UDim2.new(0, 2, if big then 0.06 else 0.1, 0),
			Size = UDim2.new(1, -4, if big then 0.42 else 0.5, 0),
			TextColor3 = INK,
			TextStrokeTransparency = 1,
			TextScaled = true, -- "Lv9999" 처럼 길어지면 칸 안에 들게 줄임
		})
		Ui.make("UITextSizeConstraint", { MaxTextSize = mainSize, Parent = cell.main })
		cell.sub = Ui.label(button, "Sub", "", subSize, {
			Position = UDim2.fromScale(0, if big then 0.46 else 0.6),
			Size = UDim2.fromScale(1, if big then 0.22 else 0.3),
			TextColor3 = INK,
			TextStrokeTransparency = 1,
		})
		if big then
			cell.who = Ui.label(button, "Who", "", 11, {
				Position = UDim2.new(0, 2, 0.7, 0),
				Size = UDim2.new(1, -4, 0.26, 0),
				Font = Ui.FontLight,
				TextColor3 = INK,
				TextStrokeTransparency = 1,
				TextTruncate = Enum.TextTruncate.AtEnd,
			})
			Ui.corner(cell.who, 4)
		end
	end
	return cell
end

local onCellClick: (string, number) -> ()

-- 종류마다 카드(제목 + 그리드) 하나. 발사·비행·버튼 입력 순으로 3열, 열마다 2종류
local function makeCards(size: number)
	cardsFrame:ClearAllChildren()
	table.clear(cards)
	local mode = if size <= 4 then "big" elseif size <= 5 then "mid" else "small"
	-- 희귀도 이름 글자: 가장 긴 이름이 칸에 들어가는 크기로 칸마다 같게 (한국어는 그대로 12·10)
	local subSize = if mode == "big" then 12 else 10
	local cellSide = GRID_SIDE / size - CELL_GAP
	for _, rarityName in ipairs(Config.Parts.RarityNames) do
		subSize = math.min(subSize, Ui.fitText(Lang.t(rarityName), subSize, SUB_MIN_SIZE, cellSide - 2))
	end
	for index, info in ipairs(Config.Parts.Types) do
		local col = math.ceil(index / 2)
		local row = (index - 1) % 2 + 1
		local frame = Ui.frame(cardsFrame, "Card_" .. info.Id, {
			Position = UDim2.new((col - 1) / 3, (col - 1) * CARD_GAP / 3, (row - 1) / 2, (row - 1) * CARD_GAP / 2),
			Size = UDim2.new(1 / 3, -2 * CARD_GAP / 3, 1 / 2, -CARD_GAP / 2),
			BackgroundColor3 = C.PanelLight,
			BackgroundTransparency = 0.35,
		})
		Ui.corner(frame, 10)
		-- 내 부품을 아직 안 꽂은 종류는 카드 테두리를 밝게 (어디에 꽂을지 보이게. 종류와 상관없이 같은 색)
		local stroke = Ui.stroke(frame, TODO_COLOR, 2, 0)
		Ui.label(frame, "Title", string.format('%s  <font size="13" color="#A8B0C4">%s</font>', Lang.t(info.Name), Lang.t(TYPE_DESC[info.Id] or "")), 17, {
			Position = UDim2.fromOffset(CARD_PAD + 4, 1),
			Size = UDim2.new(1, -(CARD_PAD + 4 + 74), 0, CARD_TITLE - 2),
			RichText = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
		local check = Ui.label(frame, "Check", "", 17, {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -(CARD_PAD + 48), 0, 1),
			Size = UDim2.fromOffset(24, CARD_TITLE - 2),
			TextColor3 = C.Green,
		})
		local count = Ui.label(frame, "Count", "", 15, {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -CARD_PAD, 0, 1),
			Size = UDim2.fromOffset(48, CARD_TITLE - 2),
			TextColor3 = C.Dim,
			TextXAlignment = Enum.TextXAlignment.Right,
		})
		local gridFrame = Ui.frame(frame, "Grid", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, CARD_TITLE),
			Size = UDim2.new(1, -2 * CARD_PAD, 1, -(CARD_TITLE + CARD_PAD)),
		})
		Ui.make("UIAspectRatioConstraint", { AspectRatio = 1, Parent = gridFrame })
		local card: Card = { frame = frame, stroke = stroke, count = count, check = check, cells = {} }
		for cellIndex = 1, size * size do
			local cell = makeCell(gridFrame, info.Id, cellIndex, size, mode, subSize)
			card.cells[cellIndex] = cell
			local typeId = info.Id
			cell.button.Activated:Connect(function()
				onCellClick(typeId, cellIndex)
			end)
		end
		cards[info.Id] = card
	end
end

-- 서버가 알려 준 그리드를 다시 읽어 칸·숫자를 맞춤
local function refresh()
	dirty = false
	local folder = bound
	if not folder then
		return
	end
	local mySeat = State.myNumber("Seat")
	local gearRarity, gearLevel = gridNumber("Rarity", 1), gridNumber("Level", 1)
	local placedAll, openAll = 0, 0
	local placedNow = false -- 이번에 누른 칸이 내 칸이 됨 (꽂는 소리를 냄)
	myCount = 0
	for _, info in ipairs(Config.Parts.Types) do
		local card = cards[info.Id]
		local typeFolder = folder:FindFirstChild(info.Id)
		if card and typeFolder then
			local attrs = typeFolder:GetAttributes()
			local placed, opened = 0, 0
			local myCell: number? = nil
			local waiting = pending[info.Id]
			for index, cell in pairs(card.cells) do
				local value = attrs["C" .. tostring(index)]
				local look = "closed"
				local seat = 0
				local owner = 0 -- 칸 색·레벨을 정하는 부품의 좌석 (꽂은 사람, 누르고 기다리는 칸이면 나)
				if type(value) == "number" then
					opened += 1
					seat = value
					if value == 0 then
						look = if waiting and waiting.cell == index then "pending" else "open"
						owner = if look == "pending" then mySeat else 0
					else
						placed += 1
						owner = value
						if value == mySeat and mySeat > 0 then
							look = "mine"
							myCell = index
						else
							look = "taken"
						end
					end
				end
				local rarity, level = 1, 1
				if owner > 0 then
					rarity, level = partFrom(attrs, owner, gearRarity, gearLevel)
				end
				paint(cell, look, seat, rarity, level)
			end
			-- 누르고 기다리던 칸: 내 칸이 됐으면 끝, 다른 사람이 먼저 꽂았거나 오래 걸리면 다시 누르게 안내
			if waiting then
				if myCell == waiting.cell then
					pending[info.Id] = nil
					say(Lang.f("%s 꽂음!", info.Name), C.Green, 2)
					State.emit("Sound", "PartPlace")
					placedNow = true
				elseif attrs["C" .. tostring(waiting.cell)] ~= 0 then
					pending[info.Id] = nil
					say(Lang.t("다른 승무원이 먼저 꽂았습니다. 다른 빈 칸(+)을 누르세요"), C.Orange)
					State.emit("Sound", "Wrong")
				elseif os.clock() - waiting.at > PENDING_TIMEOUT then
					pending[info.Id] = nil
					say(Lang.t("꽂지 못했습니다. 다시 눌러 보세요"), C.Orange)
				end
			end
			if myCell then
				myCount += 1
			end
			card.count.Text = string.format("%d/%d", placed, opened)
			card.check.Text = if myCell then "✓" else ""
			card.stroke.Enabled = myCell == nil
			placedAll += placed
			openAll += opened
		end
	end
	-- 방금 다 꽂음 (직접 또는 자동 꽂기): 바로 알림
	local total = #Config.Parts.Types
	if myCount >= total and prevCount < total then
		say(Lang.t("모두 꽂았습니다! 다른 빈 칸을 누르면 옮길 수 있어요"), C.Green, 3)
		if not placedNow then
			State.emit("Sound", "PartPlace")
		end
	end
	prevCount = myCount
	gaugeFill.Size = UDim2.fromScale(if openAll > 0 then placedAll / openAll else 0, 1)
	expectLabel.Text = Lang.f("로켓 조립 %d/%d · 예상 거리 %s", placedAll, openAll, Fmt.km(State.number("ExpectedKm")))
end

function onCellClick(typeId: string, index: number)
	local folder = bound
	if not folder or State.phase() ~= "Build" or State.role() ~= "Crew" then
		return
	end
	local typeFolder = folder:FindFirstChild(typeId)
	local value = typeFolder and typeFolder:GetAttribute("C" .. tostring(index))
	if type(value) ~= "number" then
		say(Lang.t("닫힌 칸입니다. 테두리가 있는 빈 칸(+)에 꽂으세요"), C.Orange)
		State.emit("Sound", "Wrong")
		return
	end
	if value ~= 0 then
		if value == State.myNumber("Seat") then
			say(Lang.t("이미 내 부품이 꽂힌 칸입니다"), C.Dim)
		else
			say(Lang.f("%s 님이 꽂은 칸입니다. 다른 빈 칸(+)을 누르세요", nameOf(value)), C.Orange)
			State.emit("Sound", "Wrong")
		end
		return
	end
	pending[typeId] = { cell = index, at = os.clock() }
	dirty = true
	State.emit("Sound", "Press")
	Net.event("PlacePart"):FireServer(typeId, index)
end

-- 새 Grid 폴더(새 판)를 그림. 아직 덜 왔으면 다음 프레임에 다시.
local function bind(folder: Instance?)
	for _, connection in ipairs(connections) do
		connection:Disconnect()
	end
	table.clear(connections)
	table.clear(pending)
	cardsFrame:ClearAllChildren()
	table.clear(cards)
	bound = nil
	boundTypes = 0
	myCount = 0
	prevCount = 0
	lastExpected = -1
	if folder == nil then
		return
	end
	local size = folder:GetAttribute("Size")
	if type(size) ~= "number" or size < 1 then
		return
	end
	bound = folder
	makeCards(size)
	local function mark(_name: string)
		dirty = true
	end
	table.insert(connections, folder.AttributeChanged:Connect(mark))
	for _, info in ipairs(Config.Parts.Types) do
		local typeFolder = folder:FindFirstChild(info.Id)
		if typeFolder then
			boundTypes += 1
			table.insert(connections, typeFolder.AttributeChanged:Connect(mark))
		end
	end
	dirty = true
end

-- ------------------------------------------------------------ 만들기
local function buildPanel()
	panel = Ui.panel(root, "BuildPanel", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, PANEL_TOP),
		Size = UDim2.new(0, PANEL_WIDTH, 1, -(PANEL_TOP + PANEL_BOTTOM)),
		BackgroundTransparency = 0.08,
		Visible = false,
	})
	Ui.stroke(panel, C.Line, 2, 0)

	Ui.label(panel, "Title", Lang.t("부품 조립"), 24, {
		Position = UDim2.fromOffset(16, 6),
		Size = UDim2.fromOffset(120, 30),
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	mineLabel = Ui.label(panel, "Mine", "", 18, {
		Position = UDim2.fromOffset(140, 9),
		Size = UDim2.fromOffset(150, 26),
		TextColor3 = C.Yellow,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	statusLabel = Ui.label(panel, "Status", "", 15, {
		Position = UDim2.fromOffset(16, 35),
		Size = UDim2.new(1, -420, 0, 18),
		TextColor3 = C.Dim,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	closeButton = Ui.button(panel, "BuildClose", Lang.t("닫기 (B)"), 18, C.PanelLight, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -10, 0, 6),
		Size = UDim2.fromOffset(130, 44),
		Modal = true, -- 이 버튼이 보이는 동안은 마우스가 풀려 있음
	})
	Ui.stroke(closeButton, C.Line, 2, 0)
	autoButton = Ui.button(panel, "AutoPlace", Lang.t("남은 부품 자동으로 꽂기"), 17, C.Purple, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -150, 0, 6),
		Size = UDim2.fromOffset(240, 44),
	})
	Ui.stroke(autoButton, C.White, 2, 0.5)

	-- 로켓 전체 조립 진행 (꽂힌 부품 / 열린 칸)
	local _, fill = Ui.bar(panel, "Gauge", C.Cyan, {
		Position = UDim2.fromOffset(12, HEADER_HEIGHT),
		Size = UDim2.new(1, -24, 0, GAUGE_HEIGHT),
	})
	gaugeFill = fill
	noticeLabel = Ui.label(panel, "Notice", "", 16, {
		Position = UDim2.fromOffset(16, NOTICE_TOP),
		Size = UDim2.new(0.58, -16, 0, NOTICE_HEIGHT),
		TextColor3 = C.Dim,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	expectLabel = Ui.label(panel, "Expect", "", 16, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -16, 0, NOTICE_TOP),
		Size = UDim2.new(0.42, -16, 0, NOTICE_HEIGHT),
		TextColor3 = C.Cyan,
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	cardsFrame = Ui.frame(panel, "Cards", {
		Position = UDim2.fromOffset(CARD_GAP, CARDS_TOP),
		Size = UDim2.new(1, -2 * CARD_GAP, 1, -(CARDS_TOP + CARD_GAP)),
	})
	fxLayer = Fx.layer(panel, "Fx", 30) -- 장착 연출 (칸 위에 그림)

	-- 화면을 닫았을 때 다시 여는 버튼 (화면 아래 가운데, 탑승 버튼 자리)
	openButton = Ui.button(root, "BuildOpen", "", 20, C.PanelLight, {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -24),
		Size = UDim2.fromOffset(400, 58),
		BackgroundTransparency = 0.1,
		Modal = true,
		Visible = false,
	})
	Ui.stroke(openButton, C.Cyan, 2, 0.2)

	closeButton.Activated:Connect(function()
		setOpen(false)
	end)
	openButton.Activated:Connect(function()
		setOpen(true)
	end)
	autoButton.Activated:Connect(function()
		if State.phase() == "Build" and State.role() == "Crew" then
			State.emit("Sound", "Press")
			say(Lang.t("남은 부품을 빈 칸에 꽂는 중..."), C.Dim, 1.5)
			Net.event("AutoPlace"):FireServer()
		end
	end)
end

function BuildUi.init()
	local _, base = Ui.screen("RoflyBuild", 15)
	root = base
	buildPanel()

	UserInputService.InputBegan:Connect(function(input: InputObject)
		if TOGGLE_KEYS[input.KeyCode] and not State.typing() and State.phase() == "Build" and State.role() == "Crew" then
			setOpen(not open)
		end
	end)
	State.on("Phase", function(phase: string)
		if phase == "Build" then
			-- 조립이 시작될 때마다 화면을 다시 엶
			open = true
			warned = false
			statusUntil = 0
			table.clear(pending)
		end
	end)
	-- 서버의 한 줄 안내(장착 알림, 자동 장착, 디버그 답)는 조립 화면이 가리므로 화면 안 안내 줄에도 띄움
	State.on("Announce", function(text: any, ...: any)
		if type(text) == "string" and panel.Visible then
			say(Lang.msg(text, ...), C.Yellow, 4) -- 서버는 한국어 틀 + 값: 내 언어로
		end
	end)
end

function BuildUi.update(_dt: number)
	local folder = stateFolder:FindFirstChild("Grid")
	if folder ~= bound or (bound ~= nil and boundTypes < #Config.Parts.Types) then
		bind(folder)
	end
	local active = State.phase() == "Build" and State.role() == "Crew" and bound ~= nil
	if active and open and not panel.Visible then
		Ui.pop(panel) -- 창이 열릴 때 살짝 커지며 톡
	end
	panel.Visible = active and open
	openButton.Visible = active and not open
	if not active then
		return
	end
	if next(pending) ~= nil then
		dirty = true -- 기다리는 칸이 있으면 시간 초과를 보려고 매 프레임 확인
	end
	if dirty then
		refresh()
	end
	local total = #Config.Parts.Types
	local clock = os.clock()

	-- 내 진행과 안내
	mineLabel.Text = Lang.f("내 부품 %d/%d", myCount, total)
	mineLabel.TextColor3 = if myCount >= total then C.Green else C.Yellow
	autoButton.Visible = myCount < total
	if clock > statusUntil then
		if myCount >= total then
			statusLabel.Text = Lang.t("모두 꽂았습니다! 다른 빈 칸을 누르면 옮길 수 있어요")
			statusLabel.TextColor3 = C.Green
		else
			statusLabel.Text = Lang.t("테두리가 빛나는 그리드의 빈 칸(+)을 눌러 종류마다 1개씩 꽂으세요")
			statusLabel.TextColor3 = C.Dim
		end
	end
	openButton.Text = Lang.f("부품 조립 열기 (B) · 내 부품 %d/%d", myCount, total)
	openButton.TextColor3 = if myCount >= total then C.Text else C.Yellow

	-- 예상 거리가 오르면 잠깐 노랗게 (기획서 '장착 연출': 꽂으면 예상 거리 게이지가 km로 오름)
	local expected = State.number("ExpectedKm")
	if expected ~= lastExpected then
		if lastExpected >= 0 and expected > lastExpected then
			expectLabel.TextColor3 = C.Yellow
			Ui.tween(expectLabel, 0.6, { TextColor3 = C.Cyan })
		end
		lastExpected = expected
		dirty = true
	end

	-- 선장: 조립이 끝나 가면 곧 카운트다운이라고 미리 알림 (화면을 닫아 둬도 소리는 남)
	local left = State.phaseLeft()
	if State.isCaptain() then
		if left > 0 and left <= Config.Captain.BuildWarnSeconds then
			if not warned then
				warned = true
				State.emit("Sound", "LaunchAlert")
			end
			noticeLabel.Text = Lang.f("곧 발사 카운트다운! 선장님, 발사 버튼 준비 (%d초)", math.ceil(left))
			noticeLabel.TextColor3 = if math.floor(clock * 4) % 2 == 0 then C.Orange else C.Yellow
		else
			noticeLabel.Text = Lang.t("당신이 선장! 조립이 끝나면 카운트다운 0초에 발사 버튼")
			noticeLabel.TextColor3 = C.Yellow
		end
	else
		local captain = State.text("CaptainName")
		noticeLabel.Text = if captain ~= "" then Lang.f("선장 %s · 조립이 끝나면 선장이 발사합니다", captain) else Lang.t("조립이 끝나면 자동으로 발사됩니다")
		noticeLabel.TextColor3 = C.Dim
	end
end

return BuildUi
