-- 상점 화면 (Nick 12-04): 부스터 티켓을 Robux 로 삽니다. 오른쪽 위 티켓 칸이나 부스터 메뉴의 + 를 누르면 열립니다.
-- 상품은 Config.Shop.Products (티켓 1장·6장). 값은 Roblox 에서 읽고(나라마다 다른 값도 그대로), 못 읽으면 Config 의 값.
-- 구매 창은 Roblox 가 띄우고, 티켓은 서버가 결제를 확인해 저장한 뒤에 들어옵니다 (server/Shop). 이 화면은 구매 창을 띄우기만 합니다.
-- 부스터 메뉴는 티켓 없이 누른 버튼의 값·구매를 여기서 가져다 씁니다 (ShopUi.priceText·ShopUi.buy).
-- 폰 사양: 그림 없이 판 하나에 글자·버튼 몇 개. 닫혀 있으면 아무것도 고치지 않습니다.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Fmt = require(Shared:WaitForChild("Fmt"))
local Lang = require(Shared:WaitForChild("Lang"))
local Net = require(Shared:WaitForChild("Net"))

local State = require(script.Parent:WaitForChild("State"))
local Ui = require(script.Parent:WaitForChild("Ui"))
local UiIcons = require(script.Parent:WaitForChild("UiIcons"))

local ShopUi = {}

local C = Ui.Colors
local S = Config.Shop
local player = Players.LocalPlayer

-- Roblox 글꼴에 들어 있는 Robux 기호 (U+E002)
ShopUi.Robux = string.char(238, 128, 130)

-- 창 배치 (기준 화면 1280x720 단위): 위쪽 안내 두 줄(0~78) 아래, 아래쪽 미션 판(위 끝 486) 위
local PANEL_WIDTH = 560
local PANEL_HEIGHT = 330
local PANEL_TOP = 96
local PAD = 16
local CARD_TOP = 92
local CARD_HEIGHT = 190
local PROMPT_GUARD = 3 -- 구매 창을 띄운 뒤 이만큼은 다시 띄우지 않음 (창이 뜨기 전에 여러 번 눌린 것). 창이 닫히면 바로 풀림
local PROMPT_SECONDS = 90 -- '구매 창에서 결제해 주세요' 안내를 두는 시간 (구매 창이 닫히면 바로 지움)

type Card = {
	product: any, -- Config.Shop.Products 의 한 줄
	buy: TextButton,
	badge: TextLabel,
}

local products: { [string]: any } = {}
local byProductId: { [number]: any } = {}
for _, product in ipairs(S.Products) do
	products[product.Id] = product
	if product.ProductId > 0 then
		byProductId[product.ProductId] = product
	end
end
local prices: { [string]: number } = {} -- Roblox 에서 읽은 값 (상품 Id -> Robux)

local root: Frame
local panel: Frame
local ownedLabel: TextLabel
local statusLabel: TextLabel
local cards: { Card } = {}
local isOpen = false
local promptUntil = 0 -- 구매 창을 막 띄워서 다시 띄우지 않는 동안 (os.clock)
local statusUntil = 0

-- 살 수 있는 상품인지 (Roblox 상품 번호가 있어야 함)
function ShopUi.canBuy(id: string): boolean
	local product = products[id]
	return product ~= nil and product.ProductId > 0
end

-- 상품 값 (Robux): Roblox 에서 읽은 값, 아직 못 읽었으면 Config 의 값
function ShopUi.price(id: string): number
	local product = products[id]
	return prices[id] or (if product then product.Robux else 0)
end

function ShopUi.priceText(id: string): string
	return ShopUi.Robux .. " " .. Fmt.comma(ShopUi.price(id))
end

local function setStatus(text: string, color: Color3?, seconds: number?)
	if statusLabel == nil then
		return
	end
	statusLabel.Text = text
	statusLabel.TextColor3 = color or C.Dim
	statusUntil = if text ~= "" and seconds then os.clock() + seconds else 0
end

-- 6장 묶음이 낱장보다 얼마나 싼지 (%, 싸지 않으면 0)
local function discount(product: any): number
	local single = products[S.QuickBuy]
	if single == nil or product == single or single.Tickets <= 0 or product.Tickets <= 0 then
		return 0
	end
	local each = ShopUi.price(single.Id) / single.Tickets
	if each <= 0 then
		return 0
	end
	return math.max(0, math.floor((1 - ShopUi.price(product.Id) / (each * product.Tickets)) * 100 + 0.5))
end

local function refresh()
	if panel == nil or not isOpen then
		return
	end
	ownedLabel.Text = Lang.f("부스터를 쓸 때마다 티켓 1장 · 보유 %d장", State.myNumber("Tickets"))
	for _, card in ipairs(cards) do
		local id = card.product.Id
		card.buy.Text = if ShopUi.canBuy(id) then ShopUi.priceText(id) else Lang.t("준비 중")
		local off = discount(card.product)
		card.badge.Visible = off >= 5
		if off >= 5 then
			card.badge.Text = Lang.f("%d%% 할인", off)
		end
	end
end

-- 분석 알림을 서버로 (server/Analytics). 신호를 기다리느라 화면이 멈추지 않게 따로 보냄
local function report(key: string, detail: string?)
	task.spawn(function()
		Net.event("Funnel"):FireServer(key, detail)
	end)
end

function ShopUi.setOpen(open: boolean)
	if panel == nil or isOpen == open then
		return
	end
	isOpen = open
	panel.Visible = open
	if open then
		setStatus("")
		refresh()
		report("ShopOpen", "Panel") -- 분석: 상점 깔때기 '상점 열기' (server/Analytics)
	end
end

function ShopUi.isOpen(): boolean
	return isOpen
end

-- Roblox 구매 창을 띄움. 띄웠으면(또는 이미 떠 있으면) true. 티켓은 결제가 끝난 뒤 서버가 넣어 줌
function ShopUi.buy(id: string): boolean
	local product = products[id]
	if product == nil or product.ProductId <= 0 then
		return false
	end
	if os.clock() < promptUntil then
		return true
	end
	local ok, message = pcall(function()
		MarketplaceService:PromptProductPurchase(player, product.ProductId)
	end)
	if not ok then
		warn("[ROFLY] 구매 창을 띄우지 못했습니다: " .. tostring(message))
		return false
	end
	promptUntil = os.clock() + PROMPT_GUARD
	-- 분석: 상점 깔때기 '구매 창'. 상점 창 없이(티켓 없이 부스터를 누름) 띄웠으면 '상점 열기'(입구 Booster)부터
	if not isOpen then
		report("ShopOpen", "Booster")
	end
	report("ShopPrompt", product.Id)
	return true
end

-- Roblox 에 적힌 값을 읽음 (실패하면 Config 값 그대로 보임)
local function fetchPrices()
	for _, product in ipairs(S.Products) do
		if product.ProductId > 0 then
			for try = 1, 3 do
				local ok, info = pcall(function()
					return MarketplaceService:GetProductInfoAsync(product.ProductId, Enum.InfoType.Product)
				end)
				if ok and type(info) == "table" and type(info.PriceInRobux) == "number" then
					prices[product.Id] = info.PriceInRobux
					break
				end
				task.wait(2 * try)
			end
		end
	end
	refresh()
end

local function buildCard(product: any, index: number, width: number)
	local card = Ui.frame(panel, "ShopCard_" .. product.Id, {
		Position = UDim2.fromOffset(PAD + (index - 1) * (width + PAD), CARD_TOP),
		Size = UDim2.fromOffset(width, CARD_HEIGHT),
		BackgroundColor3 = C.PanelLight,
		BackgroundTransparency = 0,
	})
	Ui.corner(card, 12)
	Ui.stroke(card, C.Line, 2, 0)
	local nameLabel = Ui.label(card, "ShopName", Lang.t(product.Name), 30, {
		Position = UDim2.fromOffset(0, 16),
		Size = UDim2.new(1, 0, 0, 38),
	})
	UiIcons.beside(nameLabel, "Ticket", 40) -- 티켓 그림이 있으면 이름 왼쪽에 (UiIcons, Nick 12-09)
	Ui.label(card, "ShopDesc", Lang.t(product.Desc), 17, {
		Position = UDim2.fromOffset(0, 56),
		Size = UDim2.new(1, 0, 0, 24),
		Font = Ui.FontLight,
		TextColor3 = C.Dim,
	})
	local badge = Ui.label(card, "ShopBadge", "", 15, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 8, 0, -10),
		Size = UDim2.fromOffset(104, 26),
		BackgroundColor3 = C.Yellow,
		BackgroundTransparency = 0,
		TextColor3 = C.Black,
		TextStrokeTransparency = 1,
		ZIndex = 2,
		Visible = false,
	})
	Ui.corner(badge, 8)
	local buy = Ui.button(card, "ShopBuy_" .. product.Id, "", 28, C.Green:Lerp(C.Panel, 0.35), {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -14),
		Size = UDim2.new(1, -28, 0, 64),
	})
	Ui.stroke(buy, C.Green, 2, 0)
	Ui.shine(buy) -- UI 틀 그림이 있으면 몇 초마다 은은한 빛 띠 (주 버튼)
	buy.Activated:Connect(function()
		if ShopUi.buy(product.Id) then
			State.emit("Sound", "Press")
			setStatus(Lang.t("Roblox 구매 창에서 결제해 주세요"), C.Dim, PROMPT_SECONDS)
		else
			State.emit("Sound", "Wrong")
			setStatus(Lang.t("지금은 살 수 없어요. 잠시 뒤에 다시 눌러 주세요"), C.Red, 4)
		end
	end)
	table.insert(cards, { product = product, buy = buy, badge = badge })
end

local function buildPanel()
	panel = Ui.panel(root, "ShopPanel", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, PANEL_TOP),
		Size = UDim2.fromOffset(PANEL_WIDTH, PANEL_HEIGHT),
		BackgroundTransparency = 0.04,
		Visible = false,
	})
	Ui.stroke(panel, C.Yellow, 2, 0.2)
	Ui.label(panel, "ShopTitle", Lang.t("부스터 티켓"), 26, {
		Position = UDim2.fromOffset(PAD, 8),
		Size = UDim2.fromOffset(300, 40),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = C.Yellow,
	})
	local close = Ui.button(panel, "ShopClose", Lang.t("닫기"), 20, C.PanelLight, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -PAD, 0, 6),
		Size = UDim2.fromOffset(120, 44),
		Modal = true, -- 열려 있는 동안은 마우스가 풀려 있음
	})
	Ui.stroke(close, C.Line, 2, 0)
	close.Activated:Connect(function()
		State.emit("Sound", "Press")
		ShopUi.setOpen(false)
	end)
	ownedLabel = Ui.label(panel, "ShopOwned", "", 17, {
		Position = UDim2.fromOffset(PAD, 52),
		Size = UDim2.new(1, -2 * PAD, 0, 26),
		TextXAlignment = Enum.TextXAlignment.Left,
		Font = Ui.FontLight,
		TextColor3 = C.Dim,
	})
	local count = math.max(1, #S.Products)
	local width = (PANEL_WIDTH - (count + 1) * PAD) / count
	for index, product in ipairs(S.Products) do
		buildCard(product, index, width)
	end
	statusLabel = Ui.label(panel, "ShopStatus", "", 17, {
		Position = UDim2.fromOffset(PAD, CARD_TOP + CARD_HEIGHT + 8),
		Size = UDim2.new(1, -2 * PAD, 0, 28),
		Font = Ui.FontLight,
		TextColor3 = C.Dim,
	})
end

function ShopUi.init()
	local _, base = Ui.screen("RoflyShop", 17)
	root = base
	buildPanel()

	-- 티켓 칸·부스터 메뉴의 + 가 보냄
	State.on("ShopOpen", function()
		ShopUi.setOpen(not isOpen)
	end)
	-- 정산이 시작되면 닫음 (시상식을 가리지 않게). 그 밖에는 연 사람이 닫을 때까지 둠: 비행 중에도 미션 판 위쪽이라 가리지 않음
	State.on("Phase", function(phase: any)
		if phase == "Results" then
			ShopUi.setOpen(false)
		end
	end)
	State.onMyChange("Tickets", refresh)
	Lang.onChanged(refresh) -- 숫자가 든 글자(보유 수·할인)는 언어가 바뀌면 직접 다시 씀
	-- 서버가 결제를 확인하고 티켓을 넣었음: 알리고, 하던 일로 돌아가게 창을 닫음
	Net.event("ShopBought").OnClientEvent:Connect(function(_id: any, tickets: any)
		promptUntil = 0
		State.emit("Sound", "Purchase") -- 구매 성공 (효과음 묶음, Nick 12-10)
		if type(tickets) == "number" then
			State.emit("Toast", Lang.f("티켓 %d장을 받았습니다", tickets))
		end
		ShopUi.setOpen(false)
	end)
	-- 구매 창이 닫힘 (산 것은 서버가 확인한 뒤 티켓으로 들어옴. 여기서는 화면만 고침)
	MarketplaceService.PromptProductPurchaseFinished:Connect(function(userId: number, productId: number, purchased: boolean)
		if userId ~= player.UserId then
			return
		end
		promptUntil = 0
		local product = byProductId[productId]
		State.emit("ShopPrompt", if product then product.Id else "", purchased == true)
		if purchased then
			setStatus(Lang.t("결제 확인 중…"), C.Yellow, 20)
		else
			setStatus("")
		end
	end)
	task.spawn(fetchPrices)
end

function ShopUi.update(_dt: number)
	if isOpen and statusUntil > 0 and os.clock() >= statusUntil then
		setStatus("")
	end
end

return ShopUi
