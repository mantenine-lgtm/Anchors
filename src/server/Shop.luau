-- 상점 (서버): 부스터 티켓을 Robux 로 팔고, 티켓을 계정마다 저장합니다 (Nick 12-04 처음 1장 79·6장 299, 12-11 1장 5·6장 19).
-- 상품·값·선물 수는 Config.Shop, 사는 화면은 client/ShopUi.
--
-- 티켓 지갑
--   · 저장소(DataStore Config.Shop.StoreName)의 키 "u<UserId>" 에 { v, tickets, gift, receipts, ops } 로 둡니다.
--   · 들어오면 읽어서 플레이어 속성 Tickets 에 적고(화면이 읽음), 처음 온 계정이면 FirstGift 장을 한 번만 줍니다 (gift).
--   · 쓰거나 받으면 이 서버의 값을 바로 바꾸고, 저장소에는 '변화량'만 더합니다 (UpdateAsync). 값을 통째로 덮어쓰지 않아서
--     다른 서버의 늦은 저장이나 접속 중 구매와 겹쳐도 티켓이 사라지지 않습니다. 저장이 끝나면 저장소 값에 맞춥니다.
--   · 저장 요청은 실패로 답이 와도 실제로는 적혔을 수 있습니다 (Roblox 문서). 그래서 변화마다 번호를 붙여 보내고(ops),
--     답을 못 받으면 같은 번호로 다시 보냅니다: 저장소에 그 번호가 있으면 다시 적용하지 않아 티켓이 두 번 깎이지 않습니다.
--   · 저장소를 아직 못 읽었으면 티켓 0 으로 보이고(화면은 '티켓 …') 쓰지도 못하며 저장소에 적지도 않습니다.
--     읽힐 때까지 다시 읽습니다 (그사이 구매가 오면 그 요청으로 같이 읽음).
--   · 저장이 실패하면 RetrySeconds 마다 다시 하고, 나가거나 서버가 꺼질 때는 기다리지 않고 바로 몇 번 더 해 봅니다.
--     그래도 안 되면 그 변화(쓴 티켓)는 버립니다: 티켓이 안 깎인 채 남을 뿐, 산 티켓이 사라지는 일은 없습니다 (산 티켓은 저장된 뒤에만 줌).
--   · 같은 계정이 나가자마자 다시 들어오면 나갈 때의 저장이 끝난 뒤에 읽습니다 (RejoinSeconds 까지).
--   · Studio 테스트는 저장소를 건드리지 않고 그 접속 동안만 기억합니다 (SaveInStudio = false. 들어올 때마다 FirstGift 장).
--   · 계정마다 한 번만 주는 보상(커뮤니티 가입 등, Shop.claim)은 '받음'(claims)을 티켓과 같은 키에 한 번에 적어 두 번 주지 않습니다.
--     받았는지는 플레이어 속성 Claimed_<이름> 으로 화면에 알립니다.
--   · 이 코드가 모르는 칸이 저장소 값에 있으면 지우지 않고 그대로 둡니다 (나중 버전이 칸을 늘려도 옛 서버가 지우지 않게).
-- 구매 (MarketplaceService.ProcessReceipt)
--   · Roblox 는 결제가 끝나면, 그리고 처리하지 못한 결제가 남아 있으면 그 사람이 들어올 때마다 이 함수를 부릅니다.
--     같은 결제로 여러 번, 두 서버에서 동시에 부를 수도 있어서, 구매 번호(PurchaseId)를 티켓과 같은 키에 같이 적어 한 번만 줍니다.
--   · 저장소에 적힌 뒤에만 PurchaseGranted 를 돌려줍니다. 못 적었으면 NotProcessedYet: Robux 는 보류된 채 Roblox 가 나중에 다시 부릅니다.
--     실패로 답이 왔는데 실제로는 적힌 경우를 위해, 조금 뒤 저장소 값을 다시 읽어 산 티켓을 보여 줍니다 (resync).
--   · 화면이 보내는 신호는 없습니다 (구매 창은 화면이 Roblox 에 바로 띄움). 티켓은 여기서만 생기고 줄어듭니다.
--     새로 준 구매는 그 사람 화면에 ShopBought 로 알립니다 (소리·한 줄 안내).

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))

local Analytics = require(script.Parent.Analytics)

local Shop = {}

local S = Config.Shop

-- 저장소에 두는 값
type Data = {
	v: number,
	tickets: number,
	gift: boolean, -- 첫 선물을 이미 받음
	receipts: { [string]: number }, -- 준 구매 번호 -> 준 시각(os.time)
	ops: { [string]: number }, -- 적용한 티켓 변화 번호 -> 적용한 시각 (같은 번호를 다시 보내면 한 번만 적용)
	claims: { [string]: number }, -- 받은 한 번뿐인 보상 이름(Shop.claim) -> 받은 시각
}

-- 저장소에 보내는 티켓 변화 하나. 답을 못 받으면 같은 번호로 다시 보냄
type Op = {
	id: string,
	delta: number,
}

type Wallet = {
	userId: number,
	player: Player,
	tickets: number, -- 지금 가진 티켓 (이 서버가 아는 값 = 속성 Tickets). 저장소 값 + pending
	loaded: boolean, -- 저장소에서 읽어 옴 (저장 없이 돌 때는 늘 true)
	pending: number, -- 저장소에 아직 보내지 않은 변화량 (쓴 만큼 음수)
	op: Op?, -- 저장소에 보냈지만 적혔는지 아직 모르는 변화 (같은 번호로 다시 보냄)
	busy: boolean, -- 이 계정 키로 저장소 요청이 가 있는 중 (한 번에 하나씩)
	flushing: boolean, -- 변화량을 저장하는 중
	loading: boolean, -- 읽는 중 (실패하면 다시 읽기까지)
	syncing: boolean, -- 구매 저장이 실패로 끝난 뒤 저장소 값을 다시 읽으려는 중
	gone: boolean, -- 나갔거나 서버가 꺼지는 중
	claimed: { [string]: boolean }, -- 받은 것으로 아는 한 번뿐인 보상 (저장소 값을 읽을 때마다 맞춤. 저장 없이 돌 때는 이 접속 동안만)
	claiming: { [string]: boolean }, -- 지금 저장소에 받음을 적는 중인 보상 (같은 보상을 겹쳐 적지 않게)
}

local wallets: { [number]: Wallet } = {}
local byProduct: { [number]: any } = {}
local studio = RunService:IsStudio()
local store: any = nil -- 티켓 저장소. nil 이면 저장 없이 그 접속 동안만 기억
local memoryReceipts: { [string]: boolean } = {} -- 저장 없이 돌 때 이미 준 구매 번호 (Studio 테스트 구매)
local unsureReceipts: { [string]: boolean } = {} -- 저장이 실패로 답이 와서 적혔는지 모르는 구매 번호 (다시 알릴 때 '이미 준 구매'로 보여도 그 사람에게 알림)
local sold = 0 -- 이 서버에서 판 횟수 (지표)

local function keyOf(userId: number): string
	return "u" .. tostring(math.floor(userId))
end

local function whole(value: any): number
	if type(value) ~= "number" or value ~= value then
		return 0
	end
	return math.max(0, math.floor(value))
end

-- 번호 -> 시각 표 (구매 번호·변화 번호)를 읽음. 모양이 다른 것은 버림
local function stamps(value: any): { [string]: number }
	local out: { [string]: number } = {}
	if type(value) == "table" then
		for id, at in pairs(value) do
			if type(id) == "string" and type(at) == "number" then
				out[id] = at
			end
		end
	end
	return out
end

-- 저장소에서 읽은 값을 쓸 수 있는 모양으로 (없거나 깨졌으면 빈 지갑). 모르는 칸은 그대로 둠
local function normalize(old: any): Data
	local data: Data = { v = 1, tickets = 0, gift = false, receipts = {}, ops = {}, claims = {} }
	if type(old) == "table" then
		data.tickets = whole(old.tickets)
		data.gift = old.gift == true
		data.receipts = stamps(old.receipts)
		data.ops = stamps(old.ops)
		data.claims = stamps(old.claims)
		for key, value in pairs(old) do
			if type(key) == "string" and (data :: any)[key] == nil then
				(data :: any)[key] = value
			end
		end
	end
	return data
end

-- 지난 번호(구매·변화)가 너무 쌓이지 않게 오래된 것부터 지워 kept 개만 남김
local function prune(times: { [string]: number }, kept: number)
	local ids: { string } = {}
	for id in pairs(times) do
		table.insert(ids, id)
	end
	local over = #ids - kept
	if over <= 0 then
		return
	end
	table.sort(ids, function(a: string, b: string): boolean
		if times[a] ~= times[b] then
			return times[a] < times[b]
		end
		return a < b
	end)
	for i = 1, over do
		times[ids[i]] = nil
	end
end

local function setTickets(wallet: Wallet, tickets: number)
	wallet.tickets = math.max(0, math.floor(tickets))
	if not wallet.gone then
		wallet.player:SetAttribute("Tickets", wallet.tickets)
	end
end

-- 한 번뿐인 보상을 받은 것으로 기억하고 화면에 알림 (속성 Claimed_<이름>)
local function markClaimed(wallet: Wallet, id: string)
	if wallet.claimed[id] then
		return
	end
	wallet.claimed[id] = true
	if not wallet.gone then
		wallet.player:SetAttribute("Claimed_" .. id, true)
	end
end

-- 저장소 값에 적힌 받은 보상을 모두 기억
local function markClaims(wallet: Wallet, data: Data)
	for id in pairs(data.claims) do
		markClaimed(wallet, id)
	end
end

-- 저장소에서 막 받은 값에 이 서버의 티켓 수를 맞춤: 아직 안 보낸 변화(pending)를 더하고,
-- 보냈지만 답을 못 받은 변화(op)는 저장소에 그 번호가 있으면 이미 적힌 것, 없으면 아직 안 적힌 것이라 더함
local function settle(wallet: Wallet, data: Data)
	local tickets = data.tickets + wallet.pending
	local op = wallet.op
	if op ~= nil then
		if data.ops[op.id] ~= nil then
			wallet.op = nil
		else
			tickets += op.delta
		end
	end
	setTickets(wallet, tickets)
	markClaims(wallet, data)
end

-- 저장소의 그 계정 값을 한 번에 고침 (다른 서버와 겹쳐도 안전한 UpdateAsync). 성공하면 true 와 고친 뒤의 값.
-- change 는 값을 고치기만 하고 기다리지 않음. 겹치면 Roblox 가 새 값으로 여러 번 부를 수 있음 (마지막 것이 적힘)
local function update(userId: number, change: (data: Data) -> ()): (boolean, Data?)
	local result: Data? = nil
	local ok, message = pcall(function()
		store:UpdateAsync(keyOf(userId), function(old: any, _info: any)
			local data = normalize(old)
			change(data)
			result = data
			return data, { userId }
		end)
	end)
	if not ok or result == nil then
		warn(string.format("[ROFLY] 티켓 저장소 요청 실패 (%s): %s", keyOf(userId), tostring(message)))
		return false, nil
	end
	return true, result
end

-- 한 계정의 저장소 요청은 한 번에 하나씩 (저장이 끝난 값으로 화면 값을 맞출 때 순서가 섞이지 않게)
local function lock(wallet: Wallet)
	while wallet.busy do
		task.wait(0.1)
	end
	wallet.busy = true
end

local function unlock(wallet: Wallet)
	wallet.busy = false
end

-- 저장소에 아직 더하지 못한 변화량을 더함. 실패하면 다시 (나간 사람은 몇 번만).
-- 변화마다 번호를 붙여 보내고, 답을 못 받으면 같은 번호·같은 양으로 다시 보냄 (그사이 더 쌓인 변화는 그다음 번호로)
local function flush(wallet: Wallet)
	if wallet.flushing then
		return -- 돌고 있는 쪽이 남은 것까지 씀
	end
	wallet.flushing = true
	local fails = 0
	while (wallet.pending ~= 0 or wallet.op ~= nil) and store ~= nil and wallet.loaded do
		lock(wallet)
		local op: Op = wallet.op or { id = HttpService:GenerateGUID(false), delta = wallet.pending }
		if wallet.op == nil then
			wallet.op = op
			wallet.pending = 0
		end
		local ok, data = update(wallet.userId, function(data: Data)
			if data.ops[op.id] == nil then
				data.tickets = math.max(0, data.tickets + op.delta)
				data.ops[op.id] = os.time()
				prune(data.ops, S.OpsKept)
			end
		end)
		if ok and data then
			fails = 0
			wallet.op = nil -- 적혔음 (이번에, 또는 답을 못 받았던 지난번에)
			settle(wallet, data) -- 저장소 값이 기준 (그동안 더 쌓인 변화는 아직 안 적힘)
		else
			fails += 1
		end
		unlock(wallet)
		if not ok then
			if wallet.gone and fails >= 3 then
				warn(string.format("[ROFLY] 티켓 변화 %d장을 저장하지 못했습니다 (%s)", op.delta + wallet.pending, keyOf(wallet.userId)))
				break
			end
			-- 조금 있다가 다시. 그사이 나가거나 서버가 꺼지면 길게 기다리지 않음
			local waited = 0
			while waited < (if wallet.gone then 2 else S.RetrySeconds) do
				waited += task.wait(0.5)
			end
		end
	end
	wallet.flushing = false
end

-- 구매 저장이 실패로 답이 왔어도 실제로는 적혔을 수 있음 (그러면 산 티켓이 저장소에는 있는데 이 서버는 모름):
-- 조금 뒤 저장소 값을 다시 읽어 맞춤. 정말 안 적혔으면 값은 그대로이고, 그 구매는 Roblox 가 나중에 다시 알림
local function resync(wallet: Wallet)
	if wallet.syncing then
		return
	end
	wallet.syncing = true
	while not wallet.gone and store ~= nil do
		local waited = 0
		while waited < S.RetrySeconds and not wallet.gone do
			waited += task.wait(0.5)
		end
		if wallet.gone or store == nil then
			break
		end
		lock(wallet)
		local ok, value = pcall(function()
			return store:GetAsync(keyOf(wallet.userId))
		end)
		if ok and not wallet.gone then
			settle(wallet, normalize(value))
		end
		unlock(wallet)
		if ok then
			break
		end
	end
	wallet.syncing = false
end

-- 저장소에서 처음 읽을 때 같이 하는 일: 처음 온 계정이면 선물을 한 번만. 이번에 줬으면 true
local function gift(data: Data): boolean
	if not data.gift then
		data.gift = true
		data.tickets += S.FirstGift
		return true
	end
	return false
end

-- 저장소 값을 읽었음: 이제부터 이 지갑은 티켓을 쓰고 저장할 수 있음
local function ready(wallet: Wallet, data: Data)
	wallet.loaded = true
	setTickets(wallet, data.tickets + wallet.pending)
	markClaims(wallet, data)
	wallet.player:SetAttribute("TicketsReady", true)
end

-- 저장 없이 도는 방식으로 바꿈 (Studio 에서 저장소를 쓸 수 없을 때). 지금 있는 사람들은 선물만 받은 것으로
local function useMemory(reason: string)
	if store == nil then
		return
	end
	store = nil
	warn("[ROFLY] 티켓을 저장하지 않고 이 서버 동안만 기억합니다: " .. reason)
	for _, wallet in pairs(wallets) do
		if not wallet.loaded then
			wallet.loaded = true
			setTickets(wallet, S.FirstGift + wallet.pending)
			wallet.pending = 0
			wallet.player:SetAttribute("TicketsReady", true)
		end
	end
end

-- 저장소에서 읽음 (처음 온 계정이면 선물도 같이). 될 때까지 다시 해 봄
local function load(wallet: Wallet)
	if wallet.loading or wallet.loaded then
		return
	end
	wallet.loading = true
	local tries = 0
	while not wallet.loaded and not wallet.gone and store ~= nil do
		tries += 1
		lock(wallet)
		-- 차례를 기다리는 사이에 구매 처리(grant)가 대신 읽었거나, 나갔거나, 저장 없이 돌기로 바뀌었으면 요청하지 않음
		if not wallet.loaded and not wallet.gone and store ~= nil then
			local gave = false
			local ok, data = update(wallet.userId, function(data: Data)
				gave = gift(data)
			end)
			if ok and data and not wallet.gone then
				ready(wallet, data)
				if gave then
					Analytics.tickets(wallet.player, true, S.FirstGift, wallet.tickets, "Onboarding", "First Gift") -- 분석: 첫 선물
				end
			end
		end
		unlock(wallet)
		if wallet.loaded or wallet.gone or store == nil then
			break
		end
		if tries >= S.LoadTries and studio then
			-- Studio 에서 API 접근이 꺼져 있으면 계속 실패함: 저장 없이 돌게 함
			useMemory("Studio 에서 저장소에 닿지 않습니다 (Game Settings › Security › Enable Studio Access to API Services)")
			break
		end
		-- 조금 있다가 다시 (처음 몇 번은 짧게). 그사이 읽었거나 나갔으면 그만
		local pause = if tries < S.LoadTries then math.min(2 ^ tries, S.RetrySeconds) else S.RetrySeconds
		local waited = 0
		while waited < pause and not wallet.loaded and not wallet.gone and store ~= nil do
			waited += task.wait(0.5)
		end
	end
	wallet.loading = false
	if wallet.loaded and wallet.pending ~= 0 then
		flush(wallet)
	end
end

local function onPlayerAdded(player: Player)
	local userId = player.UserId
	local old = wallets[userId]
	if old ~= nil and old.player == player then
		return -- 이미 만든 지갑
	end
	player:SetAttribute("Tickets", 0)
	player:SetAttribute("TicketsReady", false)
	-- 같은 계정이 방금 나갔다가 바로 다시 왔고 그때의 저장이 아직 안 끝났으면 기다림 (끝나기 전에 읽으면 쓰기 전 값을 읽음)
	local deadline = os.clock() + S.RejoinSeconds
	while wallets[userId] ~= nil and os.clock() < deadline do
		task.wait(0.2)
	end
	if player.Parent ~= Players then
		return -- 기다리는 사이에 나갔음
	end
	local wallet: Wallet = {
		userId = userId,
		player = player,
		tickets = 0,
		loaded = false,
		pending = 0,
		op = nil,
		busy = false,
		flushing = false,
		loading = false,
		syncing = false,
		gone = false,
		claimed = {},
		claiming = {},
	}
	wallets[userId] = wallet
	if store == nil then
		-- 저장 없이: Studio 테스트는 들어올 때마다 선물 (부스터를 바로 눌러 볼 수 있게). 실서버에서 저장소를 못 열었으면 0 장
		wallet.loaded = true
		setTickets(wallet, if studio then S.FirstGift else 0)
		player:SetAttribute("TicketsReady", true)
		return
	end
	load(wallet)
end

local function onPlayerRemoving(player: Player)
	local wallet = wallets[player.UserId]
	if wallet == nil or wallet.player ~= player then
		return
	end
	wallet.gone = true
	flush(wallet)
	while wallet.flushing do -- 이미 저장하는 중이었으면 그것이 끝날 때까지 (서버가 꺼질 때·바로 다시 들어올 때 이 지갑을 기다림)
		task.wait(0.2)
	end
	if wallets[player.UserId] == wallet then
		wallets[player.UserId] = nil
	end
end

-- ------------------------------------------------------------ 다른 서버 코드가 쓰는 것
-- 지금 가진 티켓 (아직 못 읽었으면 0)
function Shop.tickets(player: Player): number
	local wallet = wallets[player.UserId]
	if wallet == nil or wallet.player ~= player then
		return 0
	end
	return wallet.tickets
end

-- 티켓을 count 장 씀. 모자라면 false (아무것도 안 바뀜). 기다리지 않음: 저장은 뒤에서
function Shop.spend(player: Player, count: number): boolean
	count = whole(count)
	if count <= 0 then
		return true
	end
	local wallet = wallets[player.UserId]
	if wallet == nil or wallet.player ~= player or wallet.gone or wallet.tickets < count then
		return false
	end
	setTickets(wallet, wallet.tickets - count)
	if store ~= nil then
		wallet.pending -= count
		task.spawn(flush, wallet)
	end
	return true
end

-- 티켓을 count 장 줌 (시상·디버그). 기다리지 않음
function Shop.add(player: Player, count: number): boolean
	count = whole(count)
	local wallet = wallets[player.UserId]
	if count <= 0 or wallet == nil or wallet.player ~= player or wallet.gone then
		return false
	end
	setTickets(wallet, wallet.tickets + count)
	if store ~= nil then
		wallet.pending += count
		task.spawn(flush, wallet)
	end
	return true
end

-- 한 번뿐인 보상(id)을 이 사람이 이미 받았는지 (이 서버가 아는 것: 저장소를 읽을 때마다 맞춤)
function Shop.claimed(player: Player, id: string): boolean
	local wallet = wallets[player.UserId]
	return wallet ~= nil and wallet.player == player and wallet.claimed[id] == true
end

-- 계정마다 한 번만 주는 보상 (커뮤니티 가입 등): 티켓 count 장과 '받음'을 저장소의 같은 키에 한 번에 적음 (첫 선물과 같은 방식).
-- 다른 서버에서 동시에 불러도, 저장이 실패로 답이 왔는데 실제로는 적혔어도 두 번 주지 않음. 저장소 요청을 기다림.
-- 돌려주는 값: "Granted" 줬음 | "Already" 전에 받음 | "NotReady" 아직 티켓을 못 읽음(나중에 다시) | "Busy" 적는 중 | "Failed" 저장 실패(나중에 다시)
function Shop.claim(player: Player, id: string, count: number): string
	count = whole(count)
	local wallet = wallets[player.UserId]
	if count <= 0 or id == "" or wallet == nil or wallet.player ~= player or wallet.gone or not wallet.loaded then
		return "NotReady"
	end
	if wallet.claimed[id] then
		return "Already"
	end
	if wallet.claiming[id] then
		return "Busy"
	end
	if store == nil then
		if not studio then
			return "Failed" -- 실서버에서 저장소를 못 열었음: 한 번만 줬다는 것을 적을 수 없어 주지 않음
		end
		-- Studio 테스트: 이 접속 동안만 기억 (다시 들어오면 또 받음)
		markClaimed(wallet, id)
		setTickets(wallet, wallet.tickets + count)
		return "Granted"
	end
	wallet.claiming[id] = true
	lock(wallet)
	local fresh = false
	local ok, data = update(wallet.userId, function(data: Data)
		fresh = data.claims[id] == nil
		if fresh then
			data.tickets += count
			data.claims[id] = os.time()
		end
	end)
	if ok and data and not wallet.gone then
		settle(wallet, data) -- 티켓과 받음(claims)을 저장소 값에 맞춤 (그동안 쌓인 변화는 아직 안 적힘)
	end
	unlock(wallet)
	wallet.claiming[id] = nil
	if wallet.pending ~= 0 or wallet.op ~= nil then
		task.spawn(flush, wallet)
	end
	if not ok then
		-- 실패로 답이 왔어도 실제로는 적혔을 수 있음: 조금 뒤 저장소 값을 다시 읽어 맞춤 (적혔으면 받음으로 바뀌어 다시 눌러도 안 줌)
		if not wallet.gone then
			task.spawn(resync, wallet)
		end
		return "Failed"
	end
	if fresh then
		Analytics.tickets(player, true, count, wallet.tickets, "Reward", id) -- 분석: 한 번뿐인 보상 (커뮤니티 가입 등)
	end
	return if fresh then "Granted" else "Already"
end

-- ------------------------------------------------------------ 구매
-- 저장 없이 돌 때의 구매 (Studio 테스트 구매): 이 서버가 켜져 있는 동안만 기억
local function grantInMemory(wallet: Wallet?, purchaseId: string, count: number): (boolean, boolean)
	if not studio then
		return false, false -- 실서버에서 저장소를 못 열었음: 저장하지 못할 티켓은 주지 않고 보류 (Roblox 가 나중에 다시 알림)
	end
	if memoryReceipts[purchaseId] then
		return true, false
	end
	memoryReceipts[purchaseId] = true
	if wallet and not wallet.gone then
		setTickets(wallet, wallet.tickets + count)
	end
	return true, true
end

-- 구매 하나를 한 번만 줌. 돌려주는 값: 저장됐는지(false 면 나중에 다시), 이번에 새로 줬는지(false 면 전에 이미 주고 알린 구매)
local function grant(userId: number, purchaseId: string, count: number): (boolean, boolean)
	local wallet = wallets[userId]
	local locked = false
	if store ~= nil and wallet ~= nil then
		lock(wallet)
		locked = true
	end
	if store == nil then
		if locked and wallet then
			unlock(wallet)
		end
		return grantInMemory(wallet, purchaseId, count)
	end
	-- 아직 저장소를 못 읽은 지갑이면 이 요청으로 읽기까지 같이 함 (첫 선물 포함): 산 티켓이 바로 보이게
	local reading = wallet ~= nil and not wallet.loaded
	local fresh = false
	local ok, data = update(userId, function(data: Data)
		if reading then
			gift(data)
		end
		fresh = data.receipts[purchaseId] == nil
		if fresh then
			data.tickets += count
			data.receipts[purchaseId] = os.time()
			prune(data.receipts, S.ReceiptsKept)
		end
	end)
	-- 실패로 답이 왔는데 적는 함수는 새 구매로 돌았음: 실제로는 적혔을 수도 있음. 그러면 다시 알릴 때 '이미 준 구매'로 보이므로 기억해 둠
	local unsure = unsureReceipts[purchaseId] == true
	if ok then
		unsureReceipts[purchaseId] = nil
	elseif fresh then
		unsureReceipts[purchaseId] = true
	end
	if wallet then
		if ok and data and not wallet.gone then
			if wallet.loaded then
				settle(wallet, data)
			else
				ready(wallet, data)
			end
		end
		unlock(wallet)
		if wallet.loaded and (wallet.pending ~= 0 or wallet.op ~= nil) then
			task.spawn(flush, wallet)
		end
		if not ok and wallet.loaded and not wallet.gone then
			task.spawn(resync, wallet)
		end
	end
	return ok, ok and (fresh or unsure)
end

local function processReceipt(receipt: any): Enum.ProductPurchaseDecision
	local product = if type(receipt) == "table" then byProduct[receipt.ProductId] else nil
	if product == nil then
		warn("[ROFLY] 모르는 상품의 결제는 처리하지 않습니다: " .. tostring(type(receipt) == "table" and receipt.ProductId))
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local userId = receipt.PlayerId
	local purchaseId = tostring(receipt.PurchaseId)
	if type(userId) ~= "number" or purchaseId == "" or purchaseId == "nil" then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local saved, fresh = grant(userId, purchaseId, product.Tickets)
	if not saved then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	if fresh then
		sold += 1
		print(string.format("[ROFLY] 구매: %s 티켓 %d장 (%s, 구매 번호 %s)", product.Id, product.Tickets, keyOf(userId), purchaseId))
		local player = Players:GetPlayerByUserId(userId)
		if player then
			Net.event("ShopBought"):FireClient(player, product.Id, product.Tickets)
			-- 분석: 산 티켓 (잔액은 저장소 값에 맞춘 뒤), 상점 깔때기 '구매 완료'
			Analytics.tickets(player, true, product.Tickets, Shop.tickets(player), "IAP", product.Id)
			Analytics.shopBought(player, product.Id)
		end
	end
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

-- 이 서버에서 판 횟수 (지표·검사용)
function Shop.sold(): number
	return sold
end

function Shop.start()
	for _, product in ipairs(S.Products) do
		if product.ProductId > 0 then
			byProduct[product.ProductId] = product
		end
	end
	if not studio or S.SaveInStudio then
		local ok, result = pcall(function()
			return DataStoreService:GetDataStore(S.StoreName)
		end)
		if ok and result then
			store = result
		else
			warn("[ROFLY] 티켓 저장소를 열지 못했습니다: " .. tostring(result))
		end
	end

	MarketplaceService.ProcessReceipt = function(receipt: any): Enum.ProductPurchaseDecision
		local ok, decision = pcall(processReceipt, receipt)
		if not ok then
			warn("[ROFLY] 결제 처리 중 오류: " .. tostring(decision))
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		return decision
	end

	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in ipairs(Players:GetPlayers()) do
		task.spawn(onPlayerAdded, player)
	end

	-- 서버가 꺼질 때: 아직 못 쓴 티켓 변화를 저장하고 끔 (나가는 사람마다 저장하는 것과 겹쳐도 한 번만 적힘)
	game:BindToClose(function()
		if store == nil then
			return
		end
		local waiting: { Wallet } = {}
		for _, wallet in pairs(wallets) do
			wallet.gone = true
			table.insert(waiting, wallet)
			task.spawn(flush, wallet)
		end
		local deadline = os.clock() + S.CloseSeconds
		while os.clock() < deadline do
			local left = false
			for _, wallet in ipairs(waiting) do
				if wallet.flushing then
					left = true
					break
				end
			end
			if not left then
				break
			end
			task.wait(0.2)
		end
	end)
end

return Shop
