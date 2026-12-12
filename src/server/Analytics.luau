-- 분석 이벤트 (Nick 12-12: Creator Hub › 애널리틱스 › 유입 경로(Funnel) 대시보드 켜기). 단계 이름·번호는 Config.Analytics.
-- Roblox AnalyticsService 로 보내는 곳을 여기 한 곳에 모읍니다. 다른 서버 코드는 아래 함수만 부릅니다.
--
-- 유입 경로 (Funnel)
--   · 온보딩 (처음 한 번): 들어옴 → 시작 화면 넘김 → 처음 탑승 → 처음 발사 → 처음 정산 → 처음 코인 뽑기.
--     Roblox 는 단계를 건너뛰면 앞 단계를 지난 것으로 세므로, 이 접속에서 바로 앞 단계를 보낸 사람에게만 다음 단계를 보냄
--     (시작 화면에 머문 채 자동 탑승한 사람이 '넘김'으로 세지지 않게). 이미 해 본 사람이 또 보내면 Roblox 가 처음 것만 셈.
--   · 판 진행 "Round Flow" (판마다): 탑승 대기 → 탑승 → 카운트다운 → 발사 → 정산. 깔때기 세션 = 판 (판마다 새 GUID).
--     이 판에서 바로 앞 단계를 보낸 사람에게만 다음 단계를 보냄 (판 도중에 들어온 사람은 다음 판의 탑승 대기부터).
--   · 비행 거리 "Flight Distance" (판마다): 비행이 끝날 때 탄 사람마다 이번 비행이 닿은 가장 먼 이정표 한 번 (앞 이정표는 Roblox 가 채움).
--   · 최고 기록 "Best Distance" (계정마다 한 번 = 진행): 정산 때 최고 기록의 이정표가 이 접속에서 보낸 것보다 높으면 한 번.
--   · 상점 "Booster Shop" (상점을 열 때마다): 열기 → 구매 창 → 구매 완료. 열기·구매 창은 화면이 알리고(신호 Funnel),
--     구매 완료는 결제를 확인해 티켓을 넣은 서버(Shop)가 알림. 화면이 보낸 값은 정해진 이름·상품만 받음.
-- 경제 활동 (Economy): 코인 (정산 +, 뽑기 -, 축하 +), 부스터 티켓 (첫 선물·구매·시상·커뮤니티 +, 부스터 -). 잔액은 바뀐 뒤 값.
--
-- 폰 사양·한도: 한 사람이 한 판에 10번 안팎 (Roblox 한도 분당 120 + 20 × 접속자). 기다리는 일 없이 바로 보내고, 실패는 무시.
-- Studio·화면 코드에서 부르면 Roblox 가 버림 (게시된 게임의 서버에서만 기록). Config.Analytics.PrintInStudio 면 Studio Output 에 찍음.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))

local Analytics = {}

local A = Config.Analytics

local service: any = nil
do
	local ok, found = pcall(function()
		return game:GetService("AnalyticsService")
	end)
	if ok then
		service = found
	end
end

local studio = false
pcall(function()
	studio = RunService:IsStudio()
end)

-- 단계 Key -> 번호
local function indexOf(steps: { any }): { [string]: number }
	local map = {}
	for i, step in ipairs(steps) do
		map[step.Key] = i
	end
	return map
end
local ONBOARD = indexOf(A.Onboarding)
local ROUND = indexOf(A.Round.Steps)
local SHOP = indexOf(A.Shop.Steps)

local products: { [string]: boolean } = {}
for _, product in ipairs(Config.Shop.Products) do
	products[product.Id] = true
end

local onboarded: { [Player]: number } = {} -- 이 접속에서 보낸 온보딩 마지막 단계
local rounds: { [Player]: { id: string, step: number } } = {} -- 이 판에서 보낸 판 진행 마지막 단계
local bestSent: { [Player]: number } = {} -- 이 접속에서 보낸 최고 기록 이정표
local shops: { [Player]: string } = {} -- 지금 열린 상점 깔때기 세션
local reported: { [Player]: { [string]: number } } = {} -- 화면 알림 종류마다 받은 시각
local roundId = "" -- 지금 판의 깔때기 세션 (Analytics.roundBegin)

-- 보내기 실패는 처음 한 번만 알림 (같은 오류로 Output 이 넘치지 않게)
local warned = false
local function failed(message: any)
	if not warned then
		warned = true
		warn("[ROFLY] 분석 이벤트를 보내지 못했습니다 (이후 실패는 알리지 않음): " .. tostring(message))
	end
end

-- 보낼지: Studio 에서는 Roblox 가 받지 않으므로 부르지 않음 (PrintInStudio 면 찍기만)
local function on(): boolean
	return A.Enabled == true and service ~= nil and not studio
end

local function field(text: string?): { [string]: string }?
	if text == nil or text == "" then
		return nil
	end
	return { CustomField01 = text }
end

local function show(text: string)
	if studio and A.Enabled and A.PrintInStudio then
		print("[분석] " .. text)
	end
end

local function funnel(player: Player, name: string, session: string?, step: number, stepName: string, extra: string?)
	show(string.format("%s %s #%d %s%s", player.Name, name, step, stepName, if extra then " (" .. extra .. ")" else ""))
	if not on() then
		return
	end
	local ok, message = pcall(function()
		service:LogFunnelStepEvent(player, name, session, step, stepName, field(extra))
	end)
	if not ok then
		failed(message)
	end
end

-- 거리 km 가 닿은 가장 먼 이정표 번호 (1 = 발사). 탈출했으면 마지막
local function milestone(km: number, escaped: boolean): number
	local list = A.Distance
	if escaped then
		return #list
	end
	local index = 1
	for i, item in ipairs(list) do
		if km >= item.Km then
			index = i
		else
			break
		end
	end
	return index
end
Analytics.milestone = milestone

-- ------------------------------------------------------------ 온보딩
-- key 단계를 보냄 (바로 앞 단계를 이 접속에서 보낸 사람만)
function Analytics.onboard(player: Player, key: string)
	local step = ONBOARD[key]
	if step == nil or (onboarded[player] or 0) ~= step - 1 or player.Parent ~= Players then
		return
	end
	onboarded[player] = step
	local name = A.Onboarding[step].Name
	show(string.format("%s 온보딩 #%d %s", player.Name, step, name))
	if not on() then
		return
	end
	local ok, message = pcall(function()
		service:LogOnboardingFunnelStepEvent(player, step, name)
	end)
	if not ok then
		failed(message)
	end
end

-- ------------------------------------------------------------ 판 진행
-- 새 판의 탑승 대기가 시작됨: 새 세션을 만들고 서버에 있는 모두에게 '탑승 대기'
function Analytics.roundBegin()
	roundId = HttpService:GenerateGUID(false)
	for _, player in ipairs(Players:GetPlayers()) do
		Analytics.roundStep(player, "Waiting")
	end
end

-- 이번 판의 key 단계 ('탑승 대기'는 새로, 나머지는 이 판에서 바로 앞 단계를 보낸 사람만)
function Analytics.roundStep(player: Player, key: string)
	local step = ROUND[key]
	if step == nil or roundId == "" or player.Parent ~= Players then
		return
	end
	local mine = rounds[player]
	if step == 1 then
		if mine and mine.id == roundId then
			return
		end
		mine = { id = roundId, step = 0 }
		rounds[player] = mine
	end
	if mine == nil or mine.id ~= roundId or mine.step ~= step - 1 then
		return
	end
	mine.step = step
	funnel(player, A.Round.Name, roundId, step, A.Round.Steps[step].Name)
end

-- 비행이 끝남: 이번 판에서 발사까지 간 사람에게 이번 비행이 닿은 가장 먼 이정표
function Analytics.flightReach(player: Player, km: number, escaped: boolean)
	local mine = rounds[player]
	if mine == nil or mine.id ~= roundId or mine.step < ROUND.Launched or player.Parent ~= Players then
		return
	end
	local step = milestone(km, escaped)
	funnel(player, A.FlightName, roundId, step, A.Distance[step].Name)
end

-- 정산: 최고 기록(bestKm, 이번 판까지)의 이정표가 이 접속에서 보낸 것보다 높으면 한 번 (계정마다 한 번뿐인 깔때기: 세션 없음)
function Analytics.bestReach(player: Player, bestKm: number, escaped: boolean)
	local step = milestone(bestKm, escaped)
	if step <= (bestSent[player] or 0) or player.Parent ~= Players then
		return
	end
	bestSent[player] = step
	funnel(player, A.BestName, nil, step, A.Distance[step].Name)
end

-- ------------------------------------------------------------ 상점
local function shopOpen(player: Player, entry: string)
	local session = HttpService:GenerateGUID(false)
	shops[player] = session
	funnel(player, A.Shop.Name, session, SHOP.Open, A.Shop.Steps[SHOP.Open].Name, "Entry - " .. entry)
end

local function shopPrompt(player: Player, productId: string)
	local session = shops[player]
	if session == nil then
		return
	end
	funnel(player, A.Shop.Name, session, SHOP.Prompt, A.Shop.Steps[SHOP.Prompt].Name, "Product - " .. productId)
end

-- 결제를 확인하고 티켓을 넣었음 (server/Shop). 연 상점이 있으면 그 세션의 마지막 단계, 그리고 세션을 닫음
-- (지난 접속에서 못 받은 결제를 들어올 때 처리한 것처럼 연 상점이 없으면 깔때기는 건너뜀)
function Analytics.shopBought(player: Player, productId: string)
	local session = shops[player]
	if session == nil then
		return
	end
	shops[player] = nil
	funnel(player, A.Shop.Name, session, SHOP.Bought, A.Shop.Steps[SHOP.Bought].Name, "Product - " .. productId)
end

-- ------------------------------------------------------------ 경제 활동
-- 화폐 하나가 바뀜. amount 는 늘 양수, balance 는 바뀐 뒤 잔액, kind = Roblox 거래 종류 이름 (Gameplay·Shop·IAP·Onboarding 또는 새 이름)
local function economy(player: Player, currency: string, gain: boolean, amount: number, balance: number, kind: string, sku: string?, extra: string?)
	if amount <= 0 or player.Parent ~= Players then
		return
	end
	show(string.format("%s %s %s%d → %d (%s %s)", player.Name, currency, if gain then "+" else "-", amount, balance, kind, sku or ""))
	if not on() then
		return
	end
	local ok, message = pcall(function()
		local flow = if gain then Enum.AnalyticsEconomyFlowType.Source else Enum.AnalyticsEconomyFlowType.Sink
		service:LogEconomyEvent(player, flow, currency, amount, balance, kind, sku, field(extra))
	end)
	if not ok then
		failed(message)
	end
end

function Analytics.coins(player: Player, gain: boolean, amount: number, balance: number, kind: string, sku: string?, extra: string?)
	economy(player, A.Coins, gain, math.floor(amount + 0.5), math.floor(balance + 0.5), kind, sku, extra)
end

function Analytics.tickets(player: Player, gain: boolean, amount: number, balance: number, kind: string, sku: string?)
	economy(player, A.Tickets, gain, amount, balance, kind, sku, nil)
end

-- ------------------------------------------------------------ 시작
local function onPlayerAdded(player: Player)
	Analytics.onboard(player, "Joined")
end

local function onPlayerRemoving(player: Player)
	onboarded[player] = nil
	rounds[player] = nil
	bestSent[player] = nil
	shops[player] = nil
	reported[player] = nil
end

-- 화면이 보내는 알림 (신호 Funnel): "Title" 시작 화면을 넘김 | "ShopOpen" 상점 열기 (detail "Panel"·"Booster") | "ShopPrompt" 구매 창 (detail 상품 Id)
local function onReport(player: Player, key: any, detail: any)
	if type(key) ~= "string" then
		return
	end
	local t = os.clock()
	local times = reported[player]
	if times == nil then
		times = {}
		reported[player] = times
	end
	if t - (times[key] or -math.huge) < A.ReportGap then
		return
	end
	times[key] = t
	if key == "Title" then
		Analytics.onboard(player, "Title")
	elseif key == "ShopOpen" then
		shopOpen(player, if detail == "Booster" then "Booster" else "Panel")
	elseif key == "ShopPrompt" then
		if type(detail) == "string" and products[detail] then
			shopPrompt(player, detail)
		end
	end
end

function Analytics.start()
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in ipairs(Players:GetPlayers()) do
		task.spawn(onPlayerAdded, player)
	end
	Net.event("Funnel").OnServerEvent:Connect(onReport)
end

return Analytics
