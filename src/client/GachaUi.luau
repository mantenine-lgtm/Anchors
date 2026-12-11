-- 부품 뽑기 창과 내 장비 창 (Nick 11-28 "부품 뽑기도 추가", "발사 전에 뽑을 수 있게", "장비창과 뽑기창 분리할것").
-- 규칙·수치는 Config.Gacha, 서버는 GachaService. 두 창은 오른쪽 위 버튼 줄(시점·디버그 아래)의 '부품 뽑기'·'내 장비' 버튼으로
-- 엽니다(한 번에 하나만, Nick 11-28 "장비창도 우측에 메뉴"). 탑승 대기·조립·정산 때만 보이고 카운트다운·비행이 되면 닫힘.
-- 뽑기 창: 왼쪽 부품 종류 메뉴 6칸 · 오른쪽 뽑기 하나(작은 확률 칸, 1회·10회 버튼) → 안내 글 (Nick 12-09 "각 부품 선택을 왼쪽 메뉴로").
-- 값은 내 최고 기록 km × Config.Gacha.PricePerKm (Nick 11-28 "일반 고급 최고급 넣지 말고 뽑기 일괄").
-- 뽑기 버튼 그림은 캡슐 대신 빛이 새는 우주 보급 상자 (Nick 11-28 "뽑기 아이콘은 캡슐 아이콘 말고 적당한 아이콘", Catalog.GachaIcon).
-- 뽑으면 결과 화면이 슬롯 (Nick 12-09 "뽑기 화면 슬롯형태로", GachaSlot.luau): 양옆 세로 줄 사이로 하얀 외곽선 · 까만 실루엣이
-- 돌다가 멈추면 1/n 숫자가 오르고 희귀할수록 LUCKY 가 여러 번 터지며 숫자가 뛰고 (Nick 12-09 2차), 마지막에 터지며 부품 공개
-- (10회는 작은 릴 11개, 누르면 바로 멈춤). 결과마다 '새 부품!' / '★ 돌파' / '경험치 +N'. 뽑기 창 슬롯 칸에도 작은 릴이 돎.
-- 내 장비 창: 종류 탭 6개 → 그 종류 도감 → 안내 글 → 맨 아래 '현재 장착 중' 줄(아이콘·이름·레어도·★·레벨·경험치).
-- 도감은 그 종류 44개(일반 14·고급 7·희귀 9·초희귀 4·영웅 5·신화 3·전설 2, 모두 264개)를 레어도 버튼 7개로 나눠 한 번에 14장까지 보여 줌
-- (휴대폰 사양: 아이콘을 한꺼번에 많이 만들지 않음). 모은 것은 그림과 이름, 아직 못 뽑은 것은 그림 없이 물음표와 '???'
-- (Nick 11-28 "도감에서 아직 못뽑은건 못보게 물음표로 표시"). 카드를 누르면 오른쪽에 큰 그림·도감 번호·설명·나올 확률.
-- 지금 부품과 레어도가 같은 모은 부품은 '이 모양으로 바꾸기' 로 바꿔 낌 (파워는 같고 부품마다 특성이 다름, Config.Traits).
-- 누가 신화·전설(Config.Gacha.AnnounceRarity 이상)을 뽑으면 모두의 화면 위쪽에 알림이 뜨고, 다른 사람은 '축하' 를 누를 수 있음 (누른 사람 코인 +50).
-- 뽑은 사람은 결과 화면에 '모두에게 알렸어요 · 축하 N' 이 뜸 (위쪽 알림이 결과 제목을 가리지 않게).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Catalog = require(Shared:WaitForChild("Catalog"))
local Config = require(Shared:WaitForChild("Config"))
local Fmt = require(Shared:WaitForChild("Fmt"))
local Gacha = require(Shared:WaitForChild("Gacha"))
local Lang = require(Shared:WaitForChild("Lang"))
local Leveling = require(Shared:WaitForChild("Leveling"))
local Net = require(Shared:WaitForChild("Net"))
local Traits = require(Shared:WaitForChild("Traits"))

local BuildUi = require(script.Parent:WaitForChild("BuildUi"))
local GachaSlot = require(script.Parent:WaitForChild("GachaSlot"))
local PartIcon = require(script.Parent:WaitForChild("PartIcon"))
local State = require(script.Parent:WaitForChild("State"))
local Ui = require(script.Parent:WaitForChild("Ui"))

local GachaUi = {}

local C = Ui.Colors
local G = Config.Gacha
local RARITY_NAMES = Config.Parts.RarityNames
local GOLD = Color3.fromRGB(255, 200, 60)
local DARK = Color3.fromRGB(10, 12, 20)

-- 배치 (1280x720 기준 픽셀)
local BUTTON_TOP = 152 -- 오른쪽 위 버튼 줄: 시점(60) · 디버그(108) 아래
local BUTTON_WIDTH = 150
local BUTTON_HEIGHT = 48
local EQUIP_TOP = BUTTON_TOP + BUTTON_HEIGHT + 8 -- '내 장비' 버튼은 '부품 뽑기' 바로 아래
local PANEL_WIDTH = 900
local PANEL_HEIGHT = 610 -- 내 장비 창과 뽑기 결과 화면
local PAD = 16
local TAB_TOP = 60
local TAB_HEIGHT = 60
local BODY_TOP = TAB_TOP + TAB_HEIGHT + 8
local BODY_HEIGHT = 312
local FOOT_TOP = BODY_TOP + BODY_HEIGHT + 4
local GACHA_FOOT_HEIGHT = 44
local GACHA_HEIGHT = 60 + 6 * 50 + 5 * 6 + 6 + GACHA_FOOT_HEIGHT + 12 -- 뽑기 창: 왼쪽 메뉴 아래 안내 글까지 (아래 MENU_* 와 같은 셈)
local INFO_HEIGHT = 92
local INFO_TOP = PANEL_HEIGHT - PAD - INFO_HEIGHT -- 내 장비 창: '현재 장착 중' 줄은 맨 아래
local FOOT_HEIGHT = INFO_TOP - FOOT_TOP - 6 -- 내 장비 창 안내 글은 도감과 맨 아래 줄 사이
local EXP_WIDTH = 210 -- '현재 장착 중' 줄 오른쪽 경험치 막대
local NEWS_TOP = 84 -- 위쪽 가운데 안내 두 줄(0~76) 바로 아래
local NEWS_WIDTH = 700 -- 다른 사람이 뽑은 알림 (오른쪽에 축하 버튼)
local NEWS_WIDTH_MINE = 560 -- 내가 뽑은 알림 (축하 버튼 없음)
local NEWS_TEXT_LEFT = 64 -- 아이콘 오른쪽
local NEWS_CHEER_SPACE = 150 -- 축하 버튼 자리
local NEWS_TEXT_SIZE = 20
local NEWS_TEXT_MIN_SIZE = 13
local PENDING_TIMEOUT = 3 -- 결과가 이만큼(초) 안 오면 버튼을 다시 풂
-- 결과 화면 = 화면 전체 무대 (Nick 12-11 참고 영상 "뽑기 이펙트 크게", GachaSlot opts.full): 결과 판은 바탕·테두리 없이 화면 가운데,
-- 뒤는 GachaSlot 이 까는 화면 덮개. 제목·개수 줄은 판 위쪽 밖(위쪽 가운데는 큰 1/N 숫자 자리), 축하 수는 판 아래쪽 밖
local FULL_STAGE = true
-- 뽑기 창 (Nick 12-09 "확률은 표기 작게 줄이고 각 부품 선택을 왼쪽 메뉴로 변경"): 왼쪽 부품 종류 메뉴 6칸 · 오른쪽 위 슬롯 칸
-- (작은 릴 · 이름 · 작은 확률 7칸) · 오른쪽 아래 1회·10회 버튼과 값 설명 · 맨 아래 안내 글. 내 장비 창은 위쪽 탭 그대로
local MENU_TOP = 60
local MENU_WIDTH = 188
local MENU_ITEM_HEIGHT = 50
local MENU_GAP = 6
local MENU_HEIGHT = 6 * MENU_ITEM_HEIGHT + 5 * MENU_GAP
local SIDE_LEFT = PAD + MENU_WIDTH + 12 -- 오른쪽 내용 왼쪽 끝
local SIDE_WIDTH = PANEL_WIDTH - SIDE_LEFT - PAD
local SLOT_BOX_HEIGHT = 156
local BUTTON_BOX_TOP = SLOT_BOX_HEIGHT + 10
local IDLE_WIDTH = 104 -- 슬롯 칸 왼쪽 작은 릴 (양옆 세로 줄 + 위아래 이웃 실루엣)
local IDLE_HEIGHT = 136
local SLOT_TEXT_LEFT = 16 + IDLE_WIDTH + 16
local ODDS_TOP = 96 -- 작은 확률 칸 (레어도마다 하나 = 7칸, 전설부터 왼쪽에서 오른쪽으로)
local ODDS_HEIGHT = 44
local ODDS_GAP = 6
local GACHA_FOOT_TOP = MENU_TOP + MENU_HEIGHT + 6
local RETRY = 4 -- 내 부품 값을 못 받았으면 이 간격(초)으로 다시 요청

type Tab = { button: TextButton, sub: TextLabel, stroke: UIStroke, accent: Frame? }

local player = Players.LocalPlayer
local root: Frame
local openButton: TextButton
local panel: Frame
local coinLabel: TextLabel
local footLabel: TextLabel
local infoIconSlot: Frame
local infoName: TextLabel
local infoLine: TextLabel
local infoHint: TextLabel
local equipButton: TextButton
local equipIconSlot: Frame
local equipIconId = "" -- '내 장비' 버튼 그림에 쓴 엔진 모양
local equipPanel: Frame
local infoExpText: TextLabel
local infoExpFill: Frame
local pullArea: Frame
local pullOne: TextButton
local pullTen: TextButton
local priceNote: TextLabel
local dexArea: Frame
local resultLayer: Frame
local newsFrame: Frame
local newsText: TextLabel
local newsCount: TextLabel
local newsCheer: TextButton
local newsIconSlot: Frame
local resultCheers: TextLabel? = nil -- 내 전설 결과 화면의 '모두에게 알렸어요 · 축하 N'
local revealDone = false -- 결과 카드가 다 열렸는지 (그 전에는 전설 알림 글자를 숨겨 미리 알려 주지 않음)

local tabs: { [string]: Tab } = {} -- 뽑기 창 탭
local equipTabs: { [string]: Tab } = {} -- 내 장비 창 탭
local selected = Config.Parts.Types[1].Id
local progress: any = nil -- 서버가 보낸 내 부품 (PartProgress 신호)
local owned: { [string]: { [string]: boolean } } = {}
local isOpen = false
local equipOpen = false -- 내 장비 창 (뽑기 창 isOpen 과 한 번에 하나만)
local seq = 0 -- 결과 연출 차례: 건너뛰거나 다시 뽑으면 늘어서 남은 단계가 멈춤
local pending = false
local pendingAt = 0
local showingResult = false
local resultsAt = -math.huge -- 정산이 시작된 시각 (os.clock)
local footUntil = 0
local nextRequest = 0
local newsId = 0
local newsUntil = 0
local dexPick: string? = nil
local dexRarity = 1 -- 도감에서 보고 있는 레어도

-- ------------------------------------------------------------ 값
local function number(map: any, key: string, default: number): number
	local value = if type(map) == "table" then map[key] else nil
	return if type(value) == "number" and value == value then value else default
end

local function partOf(typeId: string): (number, number, number, number, Catalog.Variant)
	local rarity = math.clamp(math.floor(number(progress and progress.rarity, typeId, 1)), 1, #RARITY_NAMES)
	local star = math.clamp(math.floor(number(progress and progress.star, typeId, 1)), 1, Leveling.MaxStars)
	local level = math.floor(number(progress and progress.lv, typeId, 1))
	local cap = math.floor(number(progress and progress.cap, typeId, Leveling.cap(star)))
	local lookId = if progress and type(progress.look) == "table" then progress.look[typeId] else nil
	local variant = Catalog.get(lookId)
	if variant == nil or variant.Rarity ~= rarity then
		variant = Catalog.ofRarity(typeId, rarity)[1] or Catalog.starter(typeId)
	end
	return rarity, star, level, cap, variant :: Catalog.Variant
end

local function rarityText(rarity: number): Color3
	return Catalog.rarityText(rarity)
end

-- 모은 부품 수 (typeId 가 없으면 모든 종류, rarity 가 없으면 모든 레어도)
local function ownedCount(typeId: string?, rarity: number?): number
	local count = 0
	for _, info in ipairs(Config.Parts.Types) do
		if typeId == nil or info.Id == typeId then
			local mine = owned[info.Id] or {}
			for _, item in ipairs(Catalog.ofType(info.Id)) do
				if mine[item.Id] and (rarity == nil or item.Rarity == rarity) then
					count += 1
				end
			end
		end
	end
	return count
end

local function stars(star: number): string
	return string.rep("★", star) .. string.rep("☆", Leveling.MaxStars - star)
end

local function coins(): number
	return State.myNumber("Coins")
end

local function canPull(): boolean
	return Gacha.open(State.phase())
end

local function shortExp(n: number): string
	if n >= 10000 then
		if Lang.Code ~= "ko" then -- 영어: 15K · 1.2M
			local big = n >= 1000000
			local k = if big then n / 1000000 else n / 1000
			return (if k == math.floor(k) then string.format("%d", k) else string.format("%.1f", k)) .. (if big then "M" else "K")
		end
		local man = n / 10000
		return (if man == math.floor(man) then string.format("%d", man) else string.format("%.1f", man)) .. "만"
	end
	return Fmt.comma(n)
end

local function foot(text: string, color: Color3?, seconds: number?)
	footLabel.Text = text
	footLabel.TextColor3 = color or C.Dim
	footUntil = os.clock() + (seconds or 4)
end

local function defaultFoot(): string
	if not canPull() then
		return Lang.t("카운트다운·비행 중에는 뽑을 수 없어요")
	elseif State.phase() == "Build" then
		return Lang.t("지금 뽑은 부품은 다음 판 조립부터 로켓에 들어가요")
	end
	return Lang.f("같은 레어도를 또 뽑으면 ★ 돌파 (만렙 한도 +%s), 낮은 레어도는 경험치로", Fmt.comma(Config.Progress.LevelsPerStar))
end

-- ------------------------------------------------------------ 그리기
local function clear(parent: Instance)
	for _, child in ipairs(parent:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function refreshTabs(store: { [string]: Tab })
	for _, info in ipairs(Config.Parts.Types) do
		local tab = store[info.Id]
		if tab then
			local rarity, star = partOf(info.Id)
			local on = info.Id == selected
			tab.button.BackgroundColor3 = if on then C.PanelLight else C.Panel
			tab.button.BackgroundTransparency = if on then 0 else 0.25
			tab.stroke.Transparency = if on then 0 else 0.7
			tab.sub.Text = Lang.t(RARITY_NAMES[rarity]) .. " ★" .. star
			tab.sub.TextColor3 = rarityText(rarity)
			if tab.accent then
				tab.accent.Visible = on
			end
		end
	end
end

local function refreshInfo()
	local rarity, star, level, cap, variant = partOf(selected)
	clear(infoIconSlot)
	local icon = PartIcon.make(infoIconSlot, variant, 76)
	icon.Name = "CurrentIcon"
	infoName.Text = Lang.t(variant.Name)
	infoName.TextColor3 = rarityText(rarity)
	local levelText = if level >= Leveling.MaxLevel then "MAX" else "Lv " .. Fmt.comma(level) .. " / " .. Fmt.comma(cap)
	infoLine.Text = string.format("%s %s · %s", Lang.t(RARITY_NAMES[rarity]), stars(star), levelText)
	if level >= cap and cap < Leveling.MaxLevel then
		infoHint.Text = Lang.f("만렙 한도! 같은 %s 부품을 뽑으면 돌파해서 더 올라가요", RARITY_NAMES[rarity])
		infoHint.TextColor3 = GOLD
	else
		infoHint.Text = Lang.t(variant.Desc)
		infoHint.TextColor3 = C.Dim
	end
	-- 경험치 막대: 지금 레벨에서 쌓인 양 / 다음 레벨까지 (한도·만렙이면 가득)
	local exp = number(progress and progress.exp, selected, 0)
	local need = Leveling.need(level, rarity)
	if level >= Leveling.MaxLevel then
		infoExpText.Text = Lang.t("만렙")
		infoExpFill.Size = UDim2.fromScale(1, 1)
	elseif level >= cap then
		infoExpText.Text = Lang.t("한도 · 돌파하면 다시 올라요")
		infoExpFill.Size = UDim2.fromScale(1, 1)
	else
		infoExpText.Text = Lang.f("경험치 %s / %s", shortExp(math.floor(exp)), shortExp(need))
		infoExpFill.Size = UDim2.fromScale(math.clamp(exp / math.max(need, 1), 0, 1), 1)
	end
end

-- '내 장비' 버튼 그림: 내 엔진 모양 (바뀌면 다시 그림)
local function refreshEquipIcon()
	local _, _, _, _, variant = partOf(Config.Parts.Types[1].Id)
	if variant.Id ~= equipIconId then
		equipIconId = variant.Id
		clear(equipIconSlot)
		PartIcon.make(equipIconSlot, variant, 34)
	end
end

local function bestKm(): number
	return State.myNumber("BestKm")
end

local function refreshPull()
	local wallet = coins()
	local open = canPull() and not pending and not showingResult
	local best = bestKm()
	local one = Gacha.price(best, false)
	local ten = Gacha.price(best, true)
	pullOne.Text = Lang.f("1회 · %s", Fmt.comma(one))
	pullTen.Text = Lang.f("10회 · %s (+%d)", Fmt.comma(ten), G.TenCount - 10)
	local okOne = open and wallet >= one
	local okTen = open and wallet >= ten
	pullOne.BackgroundColor3 = if okOne then C.Purple else C.PanelLight
	pullTen.BackgroundColor3 = if okTen then GOLD:Lerp(C.Orange, 0.4) else C.PanelLight
	pullOne.TextColor3 = if okOne then C.Text else C.Dim
	pullTen.TextColor3 = if okTen then C.Text else C.Dim
	pullOne.AutoButtonColor = okOne
	pullTen.AutoButtonColor = okTen
	priceNote.Text = if Gacha.unitPrice(best) > G.BasePrice
		then Lang.f("1회 값 = 내 최고 기록 %s × %d (기록이 늘면 값도 올라요)", Fmt.km(best), G.PricePerKm)
		else Lang.f("1회 값 = 내 최고 기록 km × %d (처음엔 %s)", G.PricePerKm, Fmt.comma(G.BasePrice))
end

local refresh: () -> () -- 아래에서 정의 (도감 버튼이 씀)

-- 뽑기 버튼 그림: 빛이 새는 우주 보급 상자 (Nick 11-28 "뽑기 아이콘은 캡슐 아이콘 말고 적당한 아이콘 알아서 생각해서 생성").
-- Catalog.GachaIcon 에 올린 그림 Id 가 있으면 그 그림, 없으면 Frame 몇 개로 뚜껑이 들린 금색 상자와 새는 빛을 그림.
-- glow 를 주면 상자 뒤에 그 색 빛
local function crateIcon(parent: Instance, name: string, px: number, glow: Color3?): Frame
	local holder = Ui.frame(parent, name, { Size = UDim2.fromOffset(px, px) })
	if glow then
		local halo = Ui.frame(holder, "Glow", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(1.1, 1.1),
			BackgroundColor3 = glow,
			BackgroundTransparency = 0.45,
		})
		Ui.corner(halo, px)
	end
	if Catalog.GachaIcon ~= "" then
		Ui.make("ImageLabel", {
			Name = "Art",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Image = Catalog.GachaIcon,
			Parent = holder,
		})
		return holder
	end
	local light = Ui.frame(holder, "Light", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.34),
		Size = UDim2.fromScale(0.6, 0.6),
		BackgroundColor3 = Color3.fromRGB(255, 250, 220),
		BackgroundTransparency = 0.35,
	})
	Ui.corner(light, px)
	local box = Ui.frame(holder, "Box", {
		Position = UDim2.fromScale(0.1, 0.44),
		Size = UDim2.fromScale(0.8, 0.5),
		BackgroundColor3 = GOLD,
		BackgroundTransparency = 0,
	})
	Ui.corner(box, math.max(2, math.floor(px * 0.08)))
	Ui.frame(box, "Band", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0, 0.42),
		Size = UDim2.fromScale(1, 0.16),
		BackgroundColor3 = Color3.fromRGB(205, 110, 30),
		BackgroundTransparency = 0,
	})
	local lid = Ui.frame(holder, "Lid", {
		Position = UDim2.fromScale(0.05, 0.27),
		Size = UDim2.fromScale(0.82, 0.15),
		Rotation = -12,
		BackgroundColor3 = Color3.fromRGB(255, 226, 120),
		BackgroundTransparency = 0,
	})
	Ui.corner(lid, math.max(2, math.floor(px * 0.06)))
	return holder
end

-- 도감 한 쪽 (Nick 11-28 "도감 목록도 너무 성의없어보임"): 위에 레어도 버튼 7개(모은 수와 막대)와 모은 부품 수,
-- 왼쪽에 그 레어도 부품 카드(한 줄 7장, 많아야 14장 = 두 줄, 카드마다 도감 번호·그림·이름. 전설처럼 2장 이하면 큰 카드),
-- 오른쪽에 고른 부품의 큰 그림·번호·이름·설명·뽑기 1회에 나올 확률과 '이 모양으로 바꾸기' 버튼
-- (지금 부품과 레어도가 같고 모은 것만)
local DEX_FILTER_WIDTH = 92 -- 레어도 버튼 7개 (12-11 일곱 단계. 네 단계일 때는 124)
local DEX_FILTER_GAP = 6
local DEX_TOTAL_WIDTH = PANEL_WIDTH - 2 * PAD - #RARITY_NAMES * (DEX_FILTER_WIDTH + DEX_FILTER_GAP) -- 버튼 줄 오른쪽 '모은 부품' 글자
local DEX_FILTER_HEIGHT = 38
local DEX_CELL_WIDTH = 76
local DEX_CELL_HEIGHT = 112
local DEX_BIG_WIDTH = 168 -- 2장 이하인 쪽(전설)의 큰 카드
local DEX_GAP = 6
local DEX_BIG_HEIGHT = 2 * DEX_CELL_HEIGHT + DEX_GAP
local DEX_PER_ROW = 7
local DEX_GRID_TOP = DEX_FILTER_HEIGHT + 10
local DEX_GRID_WIDTH = DEX_PER_ROW * DEX_CELL_WIDTH + (DEX_PER_ROW - 1) * DEX_GAP
local DEX_DETAIL_LEFT = PAD + DEX_GRID_WIDTH + 14
local DEX_DETAIL_WIDTH = PANEL_WIDTH - PAD - DEX_DETAIL_LEFT
local DEX_DETAIL_ICON = 96
local DEX_TRAIT_HEIGHT = 24 -- 설명 칸의 특성 줄 (그림 아래)

local function dexNumber(item: Catalog.Variant): string
	return string.format("No.%02d", item.No)
end

-- 아직 못 뽑은 부품 자리: 그림 없이 레어도 색 칸에 물음표 (Nick 11-28 "도감에서 아직 못뽑은건 못보게 물음표로 표시")
local function mystery(parent: Instance, px: number, rarity: number): Frame
	local color = Catalog.RarityColors[rarity]
	local box = Ui.frame(parent, "Mystery", {
		Size = UDim2.fromOffset(px, px),
		BackgroundColor3 = color:Lerp(DARK, 0.78),
		BackgroundTransparency = 0,
	})
	Ui.corner(box, math.floor(px * 0.18))
	Ui.stroke(box, color, 2, 0.55)
	Ui.label(box, "Mark", "?", math.floor(px * 0.6), {
		Size = UDim2.fromScale(1, 1),
		TextColor3 = rarityText(rarity),
		TextStrokeTransparency = 1,
	})
	return box
end

-- 부품의 특성 글자와 색 (Config.Traits): "추진 · 이 부품 파워 +5%". 특성이 없는 기본 부품은 '특성 없음', 못 뽑은 부품은 물음표
local function traitLine(item: Catalog.Variant, have: boolean): (string, Color3)
	if not have then
		return Lang.t("특성 ???"), C.Dim
	end
	local info = Traits.get(item.Trait)
	if info == nil then
		return Lang.t("특성 없음 (기본 부품)"), C.Dim
	end
	local rgb = info.Color
	local effect = Lang.f(info.Effect, Traits.percentText(Traits.value(info.Id, item.Rarity)))
	return Lang.t(info.Name) .. " · " .. effect, Color3.fromRGB(rgb[1], rgb[2], rgb[3])
end

-- 오른쪽 설명 칸: 고른 부품 (모은 것은 그림·이름·특성·설명, 못 뽑은 것은 물음표와 확률만)
local function dexDetail(item: Catalog.Variant, have: boolean, wearing: boolean, rarity: number)
	local color = Catalog.RarityColors[item.Rarity]
	local detail = Ui.frame(dexArea, "DexDetail", {
		Position = UDim2.fromOffset(DEX_DETAIL_LEFT, DEX_GRID_TOP),
		Size = UDim2.fromOffset(DEX_DETAIL_WIDTH, BODY_HEIGHT - DEX_GRID_TOP - 6),
		BackgroundColor3 = color:Lerp(DARK, 0.86),
		BackgroundTransparency = 0,
	})
	detail:SetAttribute("Variant", item.Id)
	Ui.corner(detail, 12)
	Ui.stroke(detail, color, 2, 0.35)
	local slot = Ui.frame(detail, "DetailIcon", {
		Position = UDim2.fromOffset(12, 12),
		Size = UDim2.fromOffset(DEX_DETAIL_ICON, DEX_DETAIL_ICON),
	})
	if have then
		PartIcon.make(slot, item, DEX_DETAIL_ICON)
	else
		mystery(slot, DEX_DETAIL_ICON, item.Rarity)
	end
	local textLeft = 12 + DEX_DETAIL_ICON + 12
	local textWidth = DEX_DETAIL_WIDTH - textLeft - 10
	Ui.label(detail, "DetailNo", dexNumber(item) .. " · " .. Lang.t(RARITY_NAMES[item.Rarity]), 15, {
		Position = UDim2.fromOffset(textLeft, 14),
		Size = UDim2.fromOffset(textWidth, 20),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = rarityText(item.Rarity),
		Font = Ui.FontLight,
	})
	local detailName = if have then Lang.t(item.Name) else "???"
	Ui.label(detail, "DetailName", detailName, Ui.fitText(detailName, 22, 14, textWidth, 52), {
		Position = UDim2.fromOffset(textLeft, 36),
		Size = UDim2.fromOffset(textWidth, 52),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
		TextColor3 = if have then C.Text else C.Dim,
	})
	local chanceText = Lang.f("1회에 %s", Gacha.oneInText(Gacha.oneIn(item)) .. " (" .. Gacha.percent(Gacha.chance(item)) .. ")")
	Ui.label(detail, "DetailChance", chanceText, Ui.fitAny(chanceText, 14, 10, textWidth), {
		Position = UDim2.fromOffset(textLeft, 90),
		Size = UDim2.fromOffset(textWidth, 18),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = C.Dim,
		Font = Ui.FontLight,
	})
	-- 특성 줄 (Nick 12-11 "아이템간 특성을 추가할것"): 모은 부품만 보임. 못 뽑은 부품은 물음표
	local traitText, traitColor = traitLine(item, have)
	local traitTop = 12 + DEX_DETAIL_ICON + 6
	local trait = Ui.label(detail, "DetailTrait", traitText, Ui.fitAny(traitText, 15, 10, DEX_DETAIL_WIDTH - 28 - 16), {
		Position = UDim2.fromOffset(14, traitTop),
		Size = UDim2.fromOffset(DEX_DETAIL_WIDTH - 28, DEX_TRAIT_HEIGHT),
		BackgroundColor3 = traitColor:Lerp(DARK, 0.8),
		BackgroundTransparency = 0,
		TextColor3 = traitColor,
		TextStrokeTransparency = 1,
	})
	trait:SetAttribute("Trait", if have then item.Trait or "" else "")
	Ui.corner(trait, 8)
	Ui.label(detail, "DetailDesc", Lang.t(if have then item.Desc else "아직 못 뽑은 부품이에요. 부품 뽑기에서 나와요."), 16, {
		Position = UDim2.fromOffset(14, traitTop + DEX_TRAIT_HEIGHT + 6),
		Size = UDim2.fromOffset(DEX_DETAIL_WIDTH - 28, 58),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
		TextColor3 = if have then C.Text else C.Dim,
		Font = Ui.FontLight,
	})
	local bottom = BODY_HEIGHT - DEX_GRID_TOP - 6 - 50
	if have and wearing then
		Ui.label(detail, "DetailState", Lang.t("장착 중"), 18, {
			Position = UDim2.fromOffset(14, bottom),
			Size = UDim2.fromOffset(DEX_DETAIL_WIDTH - 28, 40),
			TextColor3 = BuildUi.MineColor,
		})
	elseif have and item.Rarity == rarity then
		local wear = Ui.button(detail, "DexWear", Lang.t("이 모양으로 바꾸기"), 18, C.Purple, {
			Position = UDim2.fromOffset(14, bottom),
			Size = UDim2.fromOffset(DEX_DETAIL_WIDTH - 28, 40),
		})
		wear.Activated:Connect(function()
			State.emit("Sound", "Press")
			Net.event("GachaLook"):FireServer(selected, item.Id)
		end)
	else
		Ui.label(detail, "DetailState", if have
			then Lang.f("지금 부품이 %s이라 바꿔 낄 수 없어요", RARITY_NAMES[rarity])
			else Lang.t("같은 레어도를 모으면 모양을 골라 낄 수 있어요"), 14, {
			Position = UDim2.fromOffset(14, bottom),
			Size = UDim2.fromOffset(DEX_DETAIL_WIDTH - 28, 40),
			TextWrapped = true,
			TextColor3 = C.Dim,
			Font = Ui.FontLight,
		})
	end
end

local function refreshDex()
	clear(dexArea)
	local rarity, _, _, _, current = partOf(selected)
	local mine = owned[selected] or {}
	for r = 1, #RARITY_NAMES do
		local on = r == dexRarity
		local total = #Catalog.ofRarity(selected, r)
		local have = ownedCount(selected, r)
		local filterText = string.format("%s %d/%d", Lang.t(RARITY_NAMES[r]), have, total)
		local filter = Ui.button(dexArea, "DexRarity_" .. r, filterText, Ui.fitAny(filterText, 16, 9, DEX_FILTER_WIDTH - 8),
			if on then C.PanelLight else C.Panel, {
				Position = UDim2.fromOffset(PAD + (r - 1) * (DEX_FILTER_WIDTH + DEX_FILTER_GAP), 0),
				Size = UDim2.fromOffset(DEX_FILTER_WIDTH, DEX_FILTER_HEIGHT),
				BackgroundTransparency = if on then 0 else 0.3,
				TextColor3 = rarityText(r),
			})
		Ui.stroke(filter, Catalog.RarityColors[r], if on then 3 else 1, if on then 0 else 0.5)
		local _, fill = Ui.bar(filter, "Got", Catalog.RarityColors[r], {
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -4),
			Size = UDim2.new(1, -20, 0, 4),
		})
		fill.Size = UDim2.fromScale(if total > 0 then have / total else 0, 1)
		filter.Activated:Connect(function()
			if dexRarity ~= r then
				dexRarity = r
				dexPick = nil
				State.emit("Sound", "Press")
				refresh()
			end
		end)
	end
	local totalText = Lang.f("모은 부품 %d / %d", ownedCount(nil, nil), Catalog.count())
	Ui.label(dexArea, "DexTotal", totalText, Ui.fitAny(totalText, 16, 10, DEX_TOTAL_WIDTH), {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -PAD, 0, 0),
		Size = UDim2.fromOffset(DEX_TOTAL_WIDTH, DEX_FILTER_HEIGHT),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = C.Dim,
		Font = Ui.FontLight,
	})
	local list = Catalog.ofRarity(selected, dexRarity)
	-- 고른 부품: 누른 것 → 이 쪽의 지금 부품 → 이 쪽에서 처음 모은 것 → 첫 칸
	local pick: Catalog.Variant? = nil
	local picked = if dexPick then Catalog.get(dexPick) else nil
	if picked and picked.Type == selected and picked.Rarity == dexRarity then
		pick = picked
	elseif current.Rarity == dexRarity then
		pick = current
	else
		for _, item in ipairs(list) do
			if mine[item.Id] then
				pick = item
				break
			end
		end
		pick = pick or list[1]
	end
	local big = #list <= 2
	local cellWidth = if big then DEX_BIG_WIDTH else DEX_CELL_WIDTH
	local cellHeight = if big then DEX_BIG_HEIGHT else DEX_CELL_HEIGHT
	local iconSize = if big then 128 else 60
	local iconTop = if big then 26 else 17
	for index, item in ipairs(list) do
		local row = math.floor((index - 1) / DEX_PER_ROW)
		local col = (index - 1) % DEX_PER_ROW
		local have = mine[item.Id] == true
		local wearing = item.Id == current.Id
		local chosen = pick ~= nil and item.Id == pick.Id
		local cell = Ui.button(dexArea, "Dex_" .. item.Id, "", 14, if chosen then C.PanelLight else C.Panel, {
			Position = UDim2.fromOffset(PAD + col * (cellWidth + DEX_GAP), DEX_GRID_TOP + row * (cellHeight + DEX_GAP)),
			Size = UDim2.fromOffset(cellWidth, cellHeight),
			BackgroundTransparency = if chosen then 0 else 0.25,
		})
		local edge = if wearing then BuildUi.MineColor elseif chosen then C.Text else C.Line
		local stroke = Ui.stroke(cell, edge, if wearing or chosen then 3 else 1, if wearing or chosen then 0 else 0.4)
		stroke.Name = "Edge"
		local icon = if have then PartIcon.make(cell, item, iconSize) else mystery(cell, iconSize, item.Rarity)
		icon.AnchorPoint = Vector2.new(0.5, 0)
		icon.Position = UDim2.new(0.5, 0, 0, iconTop)
		Ui.label(cell, "No", string.format("%02d", item.No), if big then 14 else 11, {
			Position = UDim2.fromOffset(6, 2),
			Size = UDim2.fromOffset(24, if big then 20 else 14),
			TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = C.Dim,
			Font = Ui.FontLight,
			ZIndex = 3,
		})
		-- 영어 이름은 길어서 (Cotton Candy Ramjet) 두 줄에 안 들어가면 글자를 줄임
		local nameText = if have then Lang.t(item.Name) else "???"
		local nameHeight = if big then 50 else 30
		Ui.label(cell, "Name", nameText, Ui.fitText(nameText, if big then 18 else 13, if big then 12 else 9, cellWidth - 6, nameHeight), {
			Position = UDim2.new(0, 3, 0, iconTop + iconSize + 2),
			Size = UDim2.new(1, -6, 0, nameHeight),
			TextColor3 = if have then rarityText(item.Rarity) else C.Dim,
			TextWrapped = true,
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
		local tag = Ui.label(cell, "Tag", if wearing then Lang.t("장착 중") else "", if big then 13 else 10, {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -4, 0, 2),
			Size = UDim2.fromOffset(if big then 56 else 42, if big then 20 else 14),
			BackgroundColor3 = BuildUi.MineColor,
			BackgroundTransparency = if wearing then 0 else 1,
			TextColor3 = DARK,
			TextStrokeTransparency = 1,
			Visible = wearing,
			ZIndex = 3,
		})
		Ui.corner(tag, 8)
		cell.Activated:Connect(function()
			if dexPick ~= item.Id then
				dexPick = item.Id
				State.emit("Sound", "Press")
				refresh()
			end
		end)
	end
	if pick then
		dexDetail(pick, mine[pick.Id] == true, pick.Id == current.Id, rarity)
	end
end

function refresh()
	refreshEquipIcon()
	if isOpen then
		GachaSlot.idleType(selected)
		coinLabel.Text = Lang.f("보유 코인 %s", Fmt.comma(coins()))
		refreshTabs(tabs)
		refreshPull()
		if os.clock() >= footUntil then
			footLabel.Text = defaultFoot()
			footLabel.TextColor3 = if canPull() then C.Dim else C.Red
		end
	end
	if equipOpen then
		refreshTabs(equipTabs)
		refreshInfo()
		refreshDex()
	end
end

local function askProgress()
	if progress == nil or progress.owned == nil then
		Net.event("PartProgress"):FireServer()
	end
end

-- 뽑기 창 (열면 내 장비 창은 닫힘)
local function setOpen(open: boolean)
	isOpen = open
	panel.Visible = open
	if not open then
		seq += 1
		resultLayer.Visible = false
		showingResult = false
	else
		equipOpen = false
		equipPanel.Visible = false
		askProgress()
		refresh()
	end
end

-- 내 장비 창 (열면 뽑기 창은 닫힘). 도감은 지금 부품의 레어도 쪽부터
local function setEquipOpen(open: boolean)
	if open and isOpen then
		setOpen(false)
	end
	equipOpen = open
	equipPanel.Visible = open
	if open then
		dexPick = nil
		dexRarity = partOf(selected)
		askProgress()
		refresh()
	end
end

-- ------------------------------------------------------------ 결과 연출
local OUTCOME_COLOR = { new = GOLD, star = C.Cyan, exp = C.Dim }

local function outcomeText(result: any): string
	if result.kind == "new" then
		return Lang.t("새 부품! 바꿔 꼈어요")
	elseif result.kind == "star" then
		return Lang.f("★%d 돌파! 한도 Lv %s", result.star, Fmt.comma(Leveling.cap(result.star)))
	end
	return Lang.f("경험치 +%s", shortExp(number(result, "exp", 0)))
end

local function shortOutcome(result: any): string
	if result.kind == "new" then
		return Lang.t("새 부품!")
	elseif result.kind == "star" then
		return Lang.f("★%s 돌파", tostring(result.star))
	end
	return Lang.f("+%s 경험치", shortExp(number(result, "exp", 0)))
end

-- 결과 카드 아래 글자와 그 색: big 이면 1회 큰 카드 글자, 아니면 작은 카드 글자 (층 돌파 뽑기 화면도 씀: client/AirGacha)
function GachaUi.outcome(result: any, big: boolean?): (string, Color3)
	return if big then outcomeText(result) else shortOutcome(result), OUTCOME_COLOR[result.kind] or C.Dim
end

-- 결과 화면: 위에 제목(종류 · 1회/10회), 가운데 슬롯머신(GachaSlot), 다 열리면 레어도별 개수 · 지금 부품 줄 · 확인 버튼
local function showResults(data: any)
	seq += 1
	local token = seq
	clear(resultLayer)
	resultLayer.Visible = true
	showingResult = true
	resultCheers = nil
	revealDone = false
	local list = if type(data.results) == "table" then data.results else {}
	local best = 1
	local counts: { number } = table.create(#RARITY_NAMES, 0)
	for _, result in ipairs(list) do
		local r = math.clamp(math.floor(number(result, "rarity", 1)), 1, #RARITY_NAMES)
		counts[r] += 1
		best = math.max(best, r)
	end
	-- 제목 색과 레어도별 개수는 다 열린 뒤에 보임 (미리 알려 주지 않음)
	local title = Ui.label(resultLayer, "ResultTitle", Lang.f("%s 뽑기 %s", Gacha.typeName(data.typeId),
		if data.ten then Lang.t("10회") else Lang.t("1회")), if FULL_STAGE then 22 else 26, {
		Position = UDim2.fromOffset(PAD, if FULL_STAGE then -46 else 10),
		Size = UDim2.new(1, -2 * PAD, 0, if FULL_STAGE then 28 else 34),
		TextXAlignment = if FULL_STAGE then Enum.TextXAlignment.Left else Enum.TextXAlignment.Center, -- 위쪽 가운데는 화면 글자 자리
		ZIndex = 2,
	})
	local parts = {}
	for r = #RARITY_NAMES, 1, -1 do
		if counts[r] > 0 then
			table.insert(parts, string.format("%s %d", Lang.t(RARITY_NAMES[r]), counts[r]))
		end
	end
	local countLabel = Ui.label(resultLayer, "ResultCounts", table.concat(parts, " · "), 18, {
		Position = UDim2.fromOffset(PAD, if FULL_STAGE then -18 else 44),
		TextXAlignment = if FULL_STAGE then Enum.TextXAlignment.Left else Enum.TextXAlignment.Center,
		Size = UDim2.new(1, -2 * PAD, 0, 24),
		TextColor3 = C.Dim,
		ZIndex = 2,
		Visible = false,
	})
	local rarity, star, level = partOf(data.typeId)
	rarity = math.clamp(math.floor(number(data, "rarity", rarity)), 1, #RARITY_NAMES)
	star = math.floor(number(data, "star", star))
	level = math.floor(number(data, "level", level))
	local afterText = Lang.f("지금 %s: %s %s · Lv %s / %s", Gacha.typeName(data.typeId), RARITY_NAMES[rarity], stars(star),
		Fmt.comma(level), Fmt.comma(Leveling.cap(star)))
	local after = Ui.label(resultLayer, "ResultAfter", afterText, 18, {
		Position = UDim2.new(0, PAD, 1, -96),
		Size = UDim2.new(1, -2 * PAD, 0, 24),
		TextColor3 = rarityText(rarity),
		ZIndex = 2,
	})
	after.Visible = false
	local okButton = Ui.button(resultLayer, "ResultOk", Lang.t("확인"), 22, C.PanelLight, {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -16),
		Size = UDim2.fromOffset(220, 52),
		ZIndex = 3,
		Visible = false,
	})
	Ui.stroke(okButton, C.White, 2, 0.4)
	okButton.Activated:Connect(function()
		seq += 1
		resultLayer.Visible = false
		showingResult = false
		clear(resultLayer)
		panel.Visible = isOpen
		refresh()
	end)
	if FULL_STAGE then
		panel.Visible = false -- 뽑기 창은 결과 동안 숨김 (판이 투명해서 뒤로 비치지 않게)
	end
	GachaSlot.play(resultLayer, {
		typeId = data.typeId,
		results = list,
		full = FULL_STAGE,
		-- 그사이 다시 뽑거나 창을 닫았으면 연출을 멈춤
		alive = function(): boolean
			return token == seq and showingResult
		end,
		outcome = GachaUi.outcome,
		onDone = function()
			title.TextColor3 = rarityText(best)
			-- 1회는 개수 줄 대신 슬롯 위 1/n 숫자·희귀도 줄이 같은 것을 알려 줌 (폰에서 숫자와 겹치지 않게)
			countLabel.Visible = data.ten == true
			after.Visible = true
			okButton.Visible = true
			revealDone = true
			if resultCheers then
				(resultCheers :: TextLabel).Visible = true
			end
		end,
	})
end

-- ------------------------------------------------------------ 전설 알림
local function showNews(data: any)
	if type(data) ~= "table" or type(data.id) ~= "number" then
		return
	end
	local variant = Catalog.get(data.variantId)
	if variant == nil then
		return
	end
	newsId = data.id
	newsUntil = os.clock() + number(data, "seconds", G.CheerSeconds)
	local mine = data.userId == player.UserId
	if mine and isOpen and showingResult then
		-- 내가 뽑은 전설: 결과 화면이 이미 축하하므로 위쪽 알림 대신 결과 화면에 축하 수를 띄움
		local label = Ui.label(resultLayer, "ResultCheers", Lang.f("모두에게 알렸어요 · 축하 %s", "0"), 18, {
			Position = UDim2.new(0, PAD, 1, if FULL_STAGE then 6 else -124),
			Size = UDim2.new(1, -2 * PAD, 0, 24),
			TextColor3 = C.Pink,
			ZIndex = 2,
			Visible = revealDone,
		})
		resultCheers = label
		newsFrame.Visible = false
		return
	end
	clear(newsIconSlot)
	PartIcon.make(newsIconSlot, variant, 48)
	local particle = string.sub(Fmt.josa(variant.Name, "을", "를"), #variant.Name + 1)
	local news = if mine
		then Lang.f("내가 %s '%s'%s 뽑았어요!", RARITY_NAMES[variant.Rarity], variant.Name, particle)
		else Lang.f("%s 님이 %s '%s'%s 뽑았어요!", Lang.name(data.name), RARITY_NAMES[variant.Rarity], variant.Name, particle)
	-- 글자 칸: 내 알림은 축하 버튼이 없어 오른쪽 끝까지. 영어는 이름이 길면 글자를 줄임 (잘리지 않게)
	local newsWidth = if mine then NEWS_WIDTH_MINE else NEWS_WIDTH
	local textWidth = newsWidth - NEWS_TEXT_LEFT - (if mine then 12 else NEWS_CHEER_SPACE)
	newsText.Text = news
	newsText.TextSize = Ui.fitText(news, NEWS_TEXT_SIZE, NEWS_TEXT_MIN_SIZE, textWidth)
	newsText.Size = UDim2.fromOffset(textWidth, 30)
	newsText.TextColor3 = rarityText(variant.Rarity)
	newsCount.Text = Lang.f("축하 %s", "0")
	newsCheer.Visible = not mine
	newsCheer.Text = Lang.f("축하 +%s", Fmt.comma(G.CheerCoins))
	newsCheer.AutoButtonColor = true
	newsCheer.BackgroundColor3 = GOLD:Lerp(C.Orange, 0.3)
	newsFrame.Visible = true
	newsFrame.Size = UDim2.fromOffset(newsWidth, 64)
	local pop = newsFrame:FindFirstChildOfClass("UIScale")
	if pop then
		pop.Scale = 0.6
		Ui.tween(pop, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
	end
	State.emit("Sound", "Combo")
end

-- ------------------------------------------------------------ 만들기
-- 오른쪽 메뉴 버튼 (부품 뽑기·내 장비): 왼쪽에 작은 그림, 글자는 그림 오른쪽 칸의 가운데
-- (Nick 11-28 "우측에 폰트 정렬 이상": 전에는 글자가 버튼 오른쪽 끝에 붙어 있었음)
local function menuButton(name: string, text: string, top: number, color: Color3, edge: Color3): TextButton
	local button = Ui.button(root, name, "", 20, color, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -16, 0, top),
		Size = UDim2.fromOffset(BUTTON_WIDTH, BUTTON_HEIGHT),
		Visible = false,
	})
	Ui.stroke(button, edge, 2, 0.2)
	Ui.label(button, "Label", text, 20, {
		Position = UDim2.fromOffset(46, 0),
		Size = UDim2.new(1, -52, 1, 0),
	})
	return button
end

local function buildButtons()
	openButton = menuButton("GachaButton", Lang.t("부품 뽑기"), BUTTON_TOP, C.Purple, GOLD)
	-- 왼쪽에 작은 보급 상자
	local icon = crateIcon(openButton, "GachaIcon", 34)
	icon.AnchorPoint = Vector2.new(0, 0.5)
	icon.Position = UDim2.new(0, 8, 0.5, 0)
	openButton.Activated:Connect(function()
		State.emit("Sound", "Press")
		setOpen(not isOpen)
	end)
	-- 내 장비 (Nick 11-28 "장비창도 우측에 메뉴 만들어줘"): 그림은 내 엔진 모양
	equipButton = menuButton("EquipButton", Lang.t("내 장비"), EQUIP_TOP, BuildUi.MineColor:Lerp(DARK, 0.55), BuildUi.MineColor)
	equipIconSlot = Ui.frame(equipButton, "EquipIcon", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 8, 0.5, 0),
		Size = UDim2.fromOffset(34, 34),
	})
	equipButton.Activated:Connect(function()
		State.emit("Sound", "Press")
		setEquipOpen(not equipOpen)
	end)
end

-- 창 제목과 닫기 버튼
local function titleBar(parent: Frame, title: string, color: Color3, closeName: string, onClose: () -> ())
	Ui.label(parent, "Title", title, 26, {
		Position = UDim2.fromOffset(PAD, 8),
		Size = UDim2.fromOffset(200, 40),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = color,
	})
	local close = Ui.button(parent, closeName, Lang.t("닫기"), 20, C.PanelLight, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -PAD, 0, 6),
		Size = UDim2.fromOffset(120, 44),
		Modal = true, -- 열려 있는 동안은 마우스가 풀려 있음
	})
	Ui.stroke(close, C.Line, 2, 0)
	close.Activated:Connect(onClose)
end

-- 부품 종류를 고름 (두 창이 고른 종류를 같이 씀)
local function pick(typeId: string)
	if selected ~= typeId then
		selected = typeId
		dexPick = nil
		dexRarity = partOf(selected)
		State.emit("Sound", "Press")
		refresh()
	end
end

-- 내 장비 창 위쪽 부품 종류 탭 6개. 탭 아래 줄은 그 종류 지금 부품의 레어도(레어도 색)·★.
-- 종류 이름·테두리는 종류와 상관없이 같은 흰빛 (Nick 11-29: 부품 색은 종류별이 아니라 희귀도별. 고른 탭은 테두리가 진함)
local function buildTabs(parent: Frame, prefix: string, store: { [string]: Tab })
	local types = Config.Parts.Types
	local tabWidth = (PANEL_WIDTH - 2 * PAD - (#types - 1) * 8) / #types
	for index, info in ipairs(types) do
		local button = Ui.button(parent, prefix .. info.Id, "", 18, C.Panel, {
			Position = UDim2.fromOffset(PAD + (index - 1) * (tabWidth + 8), TAB_TOP),
			Size = UDim2.fromOffset(tabWidth, TAB_HEIGHT),
		})
		local stroke = Ui.stroke(button, C.Text, 2, 0.7)
		Ui.label(button, "TypeName", Lang.t(info.Name), 19, {
			Position = UDim2.fromOffset(0, 6),
			Size = UDim2.new(1, 0, 0, 24),
			TextColor3 = C.Text,
		})
		local sub = Ui.label(button, "Part", "", 15, {
			Position = UDim2.fromOffset(0, 32),
			Size = UDim2.new(1, 0, 0, 20),
			Font = Ui.FontLight,
		})
		button.Activated:Connect(function()
			pick(info.Id)
		end)
		store[info.Id] = { button = button, sub = sub, stroke = stroke }
	end
end

-- 뽑기 창 왼쪽 부품 종류 메뉴 (Nick 12-09 "각 부품 선택을 왼쪽 메뉴로 변경"): 위에서 아래로 6칸, 칸마다 종류 이름과
-- 그 종류 지금 부품의 레어도·★ (탭과 같은 글자). 고른 칸은 밝고 왼쪽에 금색 줄
local function buildMenu(parent: Frame, prefix: string, store: { [string]: Tab })
	for index, info in ipairs(Config.Parts.Types) do
		local button = Ui.button(parent, prefix .. info.Id, "", 18, C.Panel, {
			Position = UDim2.fromOffset(PAD, MENU_TOP + (index - 1) * (MENU_ITEM_HEIGHT + MENU_GAP)),
			Size = UDim2.fromOffset(MENU_WIDTH, MENU_ITEM_HEIGHT),
		})
		local stroke = Ui.stroke(button, C.Text, 2, 0.7)
		local typeName = Lang.t(info.Name)
		Ui.label(button, "TypeName", typeName, Ui.fitText(typeName, 18, 13, MENU_WIDTH - 32), {
			Position = UDim2.fromOffset(18, 5),
			Size = UDim2.new(1, -26, 0, 22),
			TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = C.Text,
		})
		local sub = Ui.label(button, "Part", "", 14, {
			Position = UDim2.fromOffset(18, 27),
			Size = UDim2.new(1, -26, 0, 18),
			TextXAlignment = Enum.TextXAlignment.Left,
			Font = Ui.FontLight,
		})
		local accent = Ui.frame(button, "Accent", {
			Position = UDim2.fromOffset(6, 9),
			Size = UDim2.new(0, 4, 1, -18),
			BackgroundColor3 = GOLD,
			BackgroundTransparency = 0,
			Visible = false,
		})
		Ui.corner(accent, 2)
		button.Activated:Connect(function()
			pick(info.Id)
		end)
		store[info.Id] = { button = button, sub = sub, stroke = stroke, accent = accent }
	end
end

-- 뽑기 창: 왼쪽 종류 메뉴 · 오른쪽 슬롯 칸과 뽑기 버튼 → 맨 아래 안내 글 (장비·도감은 내 장비 창)
local function buildPanel()
	panel = Ui.panel(root, "GachaPanel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(PANEL_WIDTH, GACHA_HEIGHT),
		BackgroundTransparency = 0,
		Visible = false,
	})
	Ui.stroke(panel, GOLD, 2, 0.3)
	titleBar(panel, Lang.t("부품 뽑기"), GOLD, "GachaClose", function()
		setOpen(false)
	end)
	coinLabel = Ui.label(panel, "Coins", "", 20, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -150, 0, 10),
		Size = UDim2.fromOffset(360, 36),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = C.Yellow,
	})
	buildMenu(panel, "GachaTab_", tabs)

	-- 뽑기 (하나): 위 슬롯 칸(작은 릴이 실루엣으로 천천히 돎 · 이름 · 작은 확률 7칸), 아래 1회·10회 버튼과 값 설명
	pullArea = Ui.frame(panel, "PullArea", {
		Position = UDim2.fromOffset(SIDE_LEFT, MENU_TOP),
		Size = UDim2.fromOffset(SIDE_WIDTH, MENU_HEIGHT),
	})
	local oddsBox = Ui.frame(pullArea, "OddsBox", {
		Size = UDim2.fromOffset(SIDE_WIDTH, SLOT_BOX_HEIGHT),
		BackgroundColor3 = Catalog.RarityColors[#Catalog.RarityColors]:Lerp(DARK, 0.85),
		BackgroundTransparency = 0,
	})
	Ui.corner(oddsBox, 12)
	Ui.stroke(oddsBox, GOLD, 2, 0.5)
	local slotWindow = GachaSlot.idle(oddsBox, IDLE_WIDTH, IDLE_HEIGHT, selected)
	slotWindow.Position = UDim2.fromOffset(16, (SLOT_BOX_HEIGHT - IDLE_HEIGHT) / 2)
	local textWidth = SIDE_WIDTH - SLOT_TEXT_LEFT - 16
	local slotName = Lang.t("부품 슬롯")
	Ui.label(oddsBox, "CrateName", slotName, Ui.fitText(slotName, 26, 18, textWidth), {
		Position = UDim2.fromOffset(SLOT_TEXT_LEFT, 14),
		Size = UDim2.fromOffset(textWidth, 34),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = GOLD,
	})
	local slotSub = Lang.t("고른 종류의 부품이 나와요")
	Ui.label(oddsBox, "CrateSub", slotSub, Ui.fitText(slotSub, 16, 12, textWidth), {
		Position = UDim2.fromOffset(SLOT_TEXT_LEFT, 50),
		Size = UDim2.fromOffset(textWidth, 24),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = C.Dim,
		Font = Ui.FontLight,
	})
	-- 확률: 작은 칸을 레어도 수(7)만큼 (Nick "확률은 표기 작게"), 전설부터 왼쪽에서 오른쪽으로. 부품마다의 1/N 은 도감 설명 칸에
	local tiers = #RARITY_NAMES
	local chipWidth = (textWidth - (tiers - 1) * ODDS_GAP) / tiers
	for line = 1, tiers do
		local r = tiers + 1 - line
		local row = Ui.frame(oddsBox, "Odds_" .. r, {
			Position = UDim2.fromOffset(SLOT_TEXT_LEFT + (line - 1) * (chipWidth + ODDS_GAP), ODDS_TOP),
			Size = UDim2.fromOffset(chipWidth, ODDS_HEIGHT),
			BackgroundColor3 = Catalog.RarityColors[r]:Lerp(DARK, 0.7),
			BackgroundTransparency = 0.2,
		})
		Ui.corner(row, 8)
		local rarityName = Lang.t(RARITY_NAMES[r])
		Ui.label(row, "Name", rarityName, Ui.fitText(rarityName, 13, 9, chipWidth - 8), {
			Position = UDim2.fromOffset(4, 3),
			Size = UDim2.new(1, -8, 0, 17),
			TextColor3 = rarityText(r),
			Font = Ui.FontLight,
		})
		local percent = Gacha.percent(Gacha.Odds[r])
		Ui.label(row, "Percent", percent, Ui.fitAny(percent, 16, 9, chipWidth - 8), {
			Position = UDim2.fromOffset(4, 20),
			Size = UDim2.new(1, -8, 0, 21),
			TextColor3 = rarityText(r),
		})
	end
	local buttons = Ui.frame(pullArea, "Buttons", {
		Position = UDim2.fromOffset(0, BUTTON_BOX_TOP),
		Size = UDim2.fromOffset(SIDE_WIDTH, MENU_HEIGHT - BUTTON_BOX_TOP),
		BackgroundColor3 = C.PanelLight,
		BackgroundTransparency = 0.4,
	})
	Ui.corner(buttons, 12)
	local buttonWidth = (SIDE_WIDTH - 48) / 2
	pullOne = Ui.button(buttons, "PullOne", "", 22, C.Purple, {
		Position = UDim2.fromOffset(16, 16),
		Size = UDim2.fromOffset(buttonWidth, 64),
	})
	pullTen = Ui.button(buttons, "PullTen", "", 22, GOLD, {
		Position = UDim2.fromOffset(32 + buttonWidth, 16),
		Size = UDim2.fromOffset(buttonWidth, 64),
	})
	Ui.shine(pullOne) -- UI 틀 그림이 있으면 몇 초마다 은은한 빛 띠 (주 버튼)
	Ui.shine(pullTen)
	Ui.label(buttons, "TenNote", Lang.f("10회는 %d개 (%d개 덤)", G.TenCount, G.TenCount - 10), 15, {
		Position = UDim2.fromOffset(32 + buttonWidth, 84),
		Size = UDim2.fromOffset(buttonWidth, 22),
		TextColor3 = C.Yellow,
		Font = Ui.FontLight,
	})
	priceNote = Ui.label(buttons, "PriceNote", "", 15, {
		Position = UDim2.fromOffset(16, 112),
		Size = UDim2.new(1, -32, 0, 42),
		TextColor3 = C.Dim,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Font = Ui.FontLight,
	})
	local function press(isTen: boolean)
		if pending or showingResult then
			return
		end
		if not canPull() then
			foot(Lang.t("카운트다운·비행 중에는 뽑을 수 없어요"), C.Red)
			return
		end
		local price = Gacha.price(bestKm(), isTen)
		if coins() < price then
			foot(Lang.f("코인이 모자라요 (%s 코인 더 필요)", Fmt.comma(price - coins())), C.Red)
			return
		end
		pending = true
		pendingAt = os.clock()
		State.emit("Sound", "Press")
		foot(Lang.t("뽑는 중..."), C.Yellow, PENDING_TIMEOUT)
		Net.event("GachaPull"):FireServer(selected, isTen)
		refresh()
	end
	pullOne.Activated:Connect(function()
		press(false)
	end)
	pullTen.Activated:Connect(function()
		press(true)
	end)

	footLabel = Ui.label(panel, "Foot", "", 16, {
		Position = UDim2.fromOffset(PAD, GACHA_FOOT_TOP),
		Size = UDim2.new(1, -2 * PAD, 0, GACHA_FOOT_HEIGHT),
		TextColor3 = C.Dim,
		TextWrapped = true,
	})
end

-- 내 장비 창: 종류 탭 → 그 종류 도감 → 안내 글 → 맨 아래 현재 장착 중
local function buildEquipPanel()
	equipPanel = Ui.panel(root, "EquipPanel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(PANEL_WIDTH, PANEL_HEIGHT),
		BackgroundTransparency = 0,
		Visible = false,
	})
	Ui.stroke(equipPanel, BuildUi.MineColor, 2, 0.3)
	titleBar(equipPanel, Lang.t("내 장비"), BuildUi.MineColor, "EquipClose", function()
		setEquipOpen(false)
	end)
	buildTabs(equipPanel, "EquipTab_", equipTabs)
	dexArea = Ui.frame(equipPanel, "Dex", {
		Position = UDim2.fromOffset(0, BODY_TOP),
		Size = UDim2.new(1, 0, 0, BODY_HEIGHT),
	})
	Ui.label(equipPanel, "EquipFoot",
		Lang.t("같은 레어도로 모은 부품은 '이 모양으로 바꾸기'로 바꿔 낄 수 있어요 (파워는 같고 특성이 달라요)"), 16, {
			Position = UDim2.fromOffset(PAD, FOOT_TOP),
			Size = UDim2.new(1, -2 * PAD, 0, FOOT_HEIGHT),
			TextColor3 = C.Dim,
			TextWrapped = true,
		})

	-- 현재 장착 중 (맨 아래): 아이콘·이름·레어도·★·레벨·설명, 오른쪽에 경험치 막대
	local info = Ui.frame(equipPanel, "Current", {
		Position = UDim2.fromOffset(PAD, INFO_TOP),
		Size = UDim2.new(1, -2 * PAD, 0, INFO_HEIGHT),
		BackgroundColor3 = C.PanelLight,
		BackgroundTransparency = 0.4,
	})
	Ui.corner(info, 10)
	infoIconSlot = Ui.frame(info, "IconSlot", {
		Position = UDim2.fromOffset(8, 8),
		Size = UDim2.fromOffset(76, 76),
	})
	local equipped = Ui.label(info, "EquippedTag", Lang.t("현재 장착 중"), 15, {
		Position = UDim2.fromOffset(98, 9),
		Size = UDim2.fromOffset(104, 24),
		BackgroundColor3 = BuildUi.MineColor,
		BackgroundTransparency = 0,
		TextColor3 = DARK,
		TextStrokeTransparency = 1,
	})
	Ui.corner(equipped, 8)
	infoName = Ui.label(info, "PartName", "", 24, {
		Position = UDim2.fromOffset(212, 6),
		Size = UDim2.new(1, -(212 + EXP_WIDTH + 24), 0, 30),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	infoLine = Ui.label(info, "PartLine", "", 18, {
		Position = UDim2.fromOffset(98, 36),
		Size = UDim2.new(1, -(98 + EXP_WIDTH + 24), 0, 24),
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	infoHint = Ui.label(info, "PartHint", "", 15, {
		Position = UDim2.fromOffset(98, 62),
		Size = UDim2.new(1, -110, 0, 22),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Font = Ui.FontLight,
	})
	infoExpText = Ui.label(info, "ExpText", "", 15, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 12),
		Size = UDim2.fromOffset(EXP_WIDTH, 22),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = C.Dim,
		Font = Ui.FontLight,
	})
	local _, fill = Ui.bar(info, "ExpBar", BuildUi.MineColor, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 40),
		Size = UDim2.fromOffset(EXP_WIDTH, 10),
	})
	infoExpFill = fill
end

-- 뽑기 결과 화면: 뽑기 창 위를 덮는 따로 된 판 (뽑기 창보다 커서 연출과 카드 11장이 넉넉히 들어감)
local function buildResultLayer()
	resultLayer = Ui.frame(root, "GachaResult", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(PANEL_WIDTH, PANEL_HEIGHT),
		BackgroundColor3 = DARK,
		BackgroundTransparency = if FULL_STAGE then 1 else 0.04,
		ZIndex = 5,
		Visible = false,
	})
	Ui.corner(resultLayer, 12)
	if not FULL_STAGE then
		Ui.stroke(resultLayer, GOLD, 2, 0.3)
	end
end

local function buildNews()
	newsFrame = Ui.panel(root, "GachaNews", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, NEWS_TOP),
		Size = UDim2.fromOffset(NEWS_WIDTH, 64),
		BackgroundTransparency = 0.1,
		Visible = false,
	})
	Ui.stroke(newsFrame, GOLD, 3, 0)
	Ui.make("UIScale", { Parent = newsFrame })
	newsIconSlot = Ui.frame(newsFrame, "IconSlot", {
		Position = UDim2.fromOffset(8, 8),
		Size = UDim2.fromOffset(48, 48),
	})
	newsText = Ui.label(newsFrame, "NewsText", "", NEWS_TEXT_SIZE, {
		Position = UDim2.fromOffset(NEWS_TEXT_LEFT, 6),
		Size = UDim2.fromOffset(NEWS_WIDTH - NEWS_TEXT_LEFT - NEWS_CHEER_SPACE, 30),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	newsCount = Ui.label(newsFrame, "NewsCount", "", 16, {
		Position = UDim2.fromOffset(64, 36),
		Size = UDim2.new(1, -64 - 150, 0, 22),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = C.Pink,
	})
	newsCheer = Ui.button(newsFrame, "CheerButton", "", 18, GOLD, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -10, 0.5, 0),
		Size = UDim2.fromOffset(132, 46),
	})
	newsCheer.Activated:Connect(function()
		if newsId > 0 and newsCheer.AutoButtonColor then
			newsCheer.AutoButtonColor = false
			newsCheer.BackgroundColor3 = C.PanelLight
			newsCheer.Text = Lang.t("축하했어요")
			State.emit("Sound", "Thanks")
			Net.event("GachaCheer"):FireServer(newsId)
		end
	end)
end

-- ------------------------------------------------------------ 신호
local function onProgress(payload: any)
	if type(payload) ~= "table" then
		return
	end
	progress = payload
	if type(payload.owned) == "table" then
		for typeId, ids in pairs(payload.owned) do
			if type(ids) == "table" then
				local set = {}
				for _, id in ipairs(ids) do
					set[id] = true
				end
				owned[typeId] = set
			end
		end
	end
	refresh()
end

local function onResult(data: any)
	pending = false
	if type(data) ~= "table" then
		return
	end
	if data.ok ~= true then
		foot(Lang.msg(data.reason or "뽑지 못했어요", table.unpack(if type(data.args) == "table" then data.args else {})), C.Red) -- 서버는 한국어 틀 + 값
		refresh()
		return
	end
	foot(defaultFoot(), C.Dim, 0)
	if isOpen then
		showResults(data)
	end
	refresh()
end

function GachaUi.init()
	local _, base = Ui.screen("RoflyGacha", 16)
	root = base
	buildButtons()
	buildPanel()
	buildEquipPanel()
	buildResultLayer()
	buildNews()
	Net.event("PartProgress").OnClientEvent:Connect(onProgress)
	Net.event("GachaResult").OnClientEvent:Connect(onResult)
	Net.event("GachaNews").OnClientEvent:Connect(showNews)
	Net.event("GachaCheered").OnClientEvent:Connect(function(data: any)
		if type(data) == "table" and data.id == newsId then
			local count = Fmt.comma(number(data, "count", 0))
			newsCount.Text = Lang.f("축하 %s", count)
			if resultCheers and (resultCheers :: TextLabel).Parent then
				(resultCheers :: TextLabel).Text = Lang.f("모두에게 알렸어요 · 축하 %s", count)
			end
		end
	end)
	State.on("Phase", function(phase: any)
		if phase == "Results" then
			resultsAt = os.clock()
		end
		if not Gacha.open(tostring(phase)) then
			if isOpen then
				setOpen(false)
			end
			if equipOpen then
				setEquipOpen(false)
			end
		end
	end)
	player:GetAttributeChangedSignal("Coins"):Connect(refresh)
	player:GetAttributeChangedSignal("BestKm"):Connect(refresh) -- 값이 최고 기록을 따라감
	nextRequest = os.clock() + RETRY
end

function GachaUi.update(dt: number)
	GachaSlot.update(dt, isOpen and not showingResult)
	local phase = State.phase()
	local show = Gacha.open(phase) and (phase ~= "Results" or os.clock() - resultsAt >= G.ResultsDelay)
	openButton.Visible = show
	equipButton.Visible = show
	if not Gacha.open(phase) then
		if isOpen then
			setOpen(false)
		end
		if equipOpen then
			setEquipOpen(false)
		end
	end
	if pending and os.clock() - pendingAt > PENDING_TIMEOUT then
		pending = false
		foot(Lang.t("응답이 없어요. 다시 눌러 주세요"), C.Red)
		refresh()
	end
	if progress == nil and os.clock() >= nextRequest then
		nextRequest = os.clock() + RETRY
		Net.event("PartProgress"):FireServer()
	end
	if isOpen and footUntil > 0 and os.clock() >= footUntil then
		footUntil = 0
		refresh()
	end
	if newsFrame.Visible and os.clock() >= newsUntil then
		newsFrame.Visible = false
	end
end

return GachaUi
