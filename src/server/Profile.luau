-- 계정 저장 (Nick 12-11 "부품뽑기는 서버 상관없이 상태 저장되야함", "코인도 마찬가지", "전역으로 저장되게끔").
-- 코인(속성 Coins)·최고 기록(속성 BestKm)·부품 6종(PartProgress: 희귀도·레벨·경험치·돌파·모양·도감)을 계정마다 저장해서
-- 어느 서버에 들어가도 이어집니다. 수치는 Config.Save. 티켓은 따로 상점(server/Shop)이 저장합니다.
--
-- 저장소 (DataStore Config.Save.StoreName) 의 키 "u<UserId>" 에 { v, coins, bestKm, parts, lock, session, seq, at } 로 둡니다.
--   · 잠금 (lock = { id, job, at }): 그 계정을 지금 쓰는 서버 하나만 저장할 수 있게. 들어올 때 읽으면서 잠그고(UpdateAsync 한 번),
--     저장할 때마다 내 잠금인지 보고 시각을 갱신하며, 나갈 때 마지막 저장과 함께 풉니다.
--     다른 서버가 쥐고 있으면(방금 그 서버에서 나와 아직 저장 중) 놓을 때까지 기다리고, WaitSeconds 가 지나면 가져옵니다.
--     그 서버가 꺼졌으면(잠금이 LockSeconds 넘게 갱신 안 됨) 바로 가져옵니다.
--     가져간 뒤에는 옛 서버의 저장이 '내 잠금이 아님'을 보고 적지 않으므로, 늦게 도착한 옛 값이 새 값을 덮지 못합니다.
--     (그 사람이 아직 옛 서버에 있으면 내보냄: 같은 계정이 두 서버에서 각자 코인을 쌓아 하나가 사라지는 일을 막음)
--   · 저장은 통째로 (그 순간의 코인·기록·부품). 잠금이 있어서 두 서버가 같은 계정 값을 동시에 고치지 않으므로 덮어써도 됩니다.
--     답이 실패로 왔어도 실제로는 적혔을 수 있음 (Roblox 문서): 같은 값을 다시 보내도 결과가 같고,
--     마지막 저장(잠금 풀기)이 적혔는데 실패로 답했으면 다시 보낼 때 '마지막으로 적은 세션이 나'(session)인 것으로 알아봄.
--   · 언제 저장: 코인·최고 기록이 바뀌거나 뽑기·모양 바꾸기를 하면 QuickSeconds 뒤, 아니어도 AutosaveSeconds 마다(비행 경험치),
--     나갈 때, 서버가 꺼질 때(BindToClose). 실패하면 RetrySeconds 마다 다시 (나가는 사람은 몇 번만).
-- 들어올 때
--   · 읽기 전에는 속성 ProfileReady = false, 코인 0. 그동안 뽑기는 못 함(GachaService). 그사이 받은 코인은 읽은 값에 더하고,
--     부품은 저장된 값으로 바꿈(그사이 비행 경험치는 버려짐: 보통 1초도 안 걸림).
--   · 처음 온 계정(저장된 값 없음)이면 코인 Config.Rewards.StartCoins·기본 부품 6개.
--   · 읽기가 실패하면 될 때까지 다시 (그동안은 저장하지 않음: 저장된 값을 처음 값으로 덮지 않게).
--   · 같은 계정이 나가자마자 같은 서버에 다시 들어오면 나갈 때의 저장이 끝난 뒤에 읽습니다 (RejoinSeconds 까지).
-- Studio 테스트는 저장소를 건드리지 않습니다 (SaveInStudio = false): 들어올 때마다 코인 StartCoins, 부품은 서버가 켜진 동안만 (전과 같음).

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))

local PartProgress = require(script.Parent.PartProgress)

local Profile = {}

local S = Config.Save
local VERSION = 1

type Lock = { id: string, job: string, at: number }

-- 저장소에 두는 값
type Data = {
	v: number,
	coins: number,
	bestKm: number,
	parts: any, -- PartProgress.export 의 모양 (nil 이면 처음 부품)
	lock: Lock?,
	session: string, -- 마지막으로 적은 세션 (답을 못 받은 마지막 저장을 다시 보낼 때 알아봄)
	seq: number, -- 그 세션이 적은 횟수
	at: number, -- 마지막으로 적은 시각 (os.time)
	fresh: boolean, -- 저장된 값이 없었음 (저장소에는 안 적음)
}

type Session = {
	userId: number,
	player: Player,
	token: string, -- 이 접속의 잠금 번호
	loaded: boolean, -- 저장된 값을 넣었음 (이때부터 저장함)
	gone: boolean, -- 나갔거나 서버가 꺼지는 중
	lost: boolean, -- 다른 서버가 잠금을 가져감: 더는 저장하지 않음
	busy: boolean, -- 저장소 요청이 가 있는 중 (한 번에 하나씩)
	saving: boolean, -- 저장 중
	finishing: boolean, -- 마지막 저장(잠금 풀기)을 하는 중
	done: boolean, -- 마지막 저장까지 끝남 (또는 포기)
	seq: number,
	dirtyAt: number?, -- 저장할 변화가 처음 생긴 때 (os.clock)
	changes: number, -- 변화 수 (저장하는 사이 생긴 변화를 놓치지 않게)
	lastSave: number, -- 마지막으로 저장에 성공한 때 (os.clock)
	seenCoins: number, -- 마지막으로 넣거나 저장한 코인·최고 기록 (속성이 이것과 달라지면 저장할 변화)
	seenBest: number,
	connections: { RBXScriptConnection },
}

local sessions: { [number]: Session } = {}
local studio = RunService:IsStudio()
local store: any = nil -- 계정 저장소. nil 이면 저장 없이 (Studio 테스트)
local closing = false

local function keyOf(userId: number): string
	return "u" .. tostring(math.floor(userId))
end

local function jobId(): string
	local ok, id = pcall(function()
		return game.JobId
	end)
	return if ok and type(id) == "string" then id else ""
end

local function number(value: any, default: number): number
	if type(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge then
		return default
	end
	return value
end

local function attr(player: Player, name: string): number
	return math.max(0, number(player:GetAttribute(name), 0))
end

local function readLock(value: any): Lock?
	if type(value) == "table" and type(value.id) == "string" and type(value.at) == "number" then
		return { id = value.id, job = if type(value.job) == "string" then value.job else "", at = value.at }
	end
	return nil
end

-- 저장소에서 읽은 값을 쓸 수 있는 모양으로 (없거나 깨졌으면 처음 온 계정)
local function normalize(old: any): Data
	if type(old) ~= "table" or type(old.v) ~= "number" then
		return {
			v = VERSION,
			coins = Config.Rewards.StartCoins,
			bestKm = 0,
			parts = nil,
			lock = if type(old) == "table" then readLock(old.lock) else nil,
			session = "",
			seq = 0,
			at = 0,
			fresh = true,
		}
	end
	return {
		v = VERSION,
		coins = math.max(0, math.floor(number(old.coins, 0))),
		bestKm = math.max(0, number(old.bestKm, 0)),
		parts = if type(old.parts) == "table" then old.parts else nil,
		lock = readLock(old.lock),
		session = if type(old.session) == "string" then old.session else "",
		seq = math.max(0, math.floor(number(old.seq, 0))),
		at = number(old.at, 0),
		fresh = false,
	}
end

-- 저장소에 적는 모양 (fresh 는 빼고)
local function encode(data: Data): any
	return {
		v = data.v,
		coins = data.coins,
		bestKm = data.bestKm,
		parts = data.parts,
		lock = data.lock,
		session = data.session,
		seq = data.seq,
		at = data.at,
	}
end

-- 이 잠금을 가져가도 되는지: 없음 / 내 것 / 갱신이 끊긴 지 오래(꺼진 서버) / 이 서버의 지난 접속(이미 끝남)
local function free(lock: Lock?, session: Session): boolean
	if lock == nil or lock.id == session.token then
		return true
	end
	if os.time() - lock.at > S.LockSeconds then
		return true
	end
	local job = jobId()
	if job ~= "" and lock.job == job then
		for _, other in pairs(sessions) do
			if other.token == lock.id and not other.done then
				return false -- 이 서버에서 아직 마지막 저장 중
			end
		end
		return true
	end
	return false
end

-- 한 계정의 저장소 요청은 한 번에 하나씩
local function lockSession(session: Session)
	while session.busy do
		task.wait(0.1)
	end
	session.busy = true
end

local function unlockSession(session: Session)
	session.busy = false
end

-- 저장소의 그 계정 값을 한 번에 고침. change 가 false 를 돌려주면 적지 않음.
-- 돌려주는 값: 요청이 성공했는지, 적었는지, 고친 뒤(또는 읽은)의 값
local function update(userId: number, change: (data: Data) -> boolean): (boolean, boolean, Data?)
	local result: Data? = nil
	local wrote = false
	local ok, message = pcall(function()
		store:UpdateAsync(keyOf(userId), function(old: any, _info: any)
			local data = normalize(old)
			result = data
			wrote = change(data)
			if not wrote then
				return nil -- 적지 않음
			end
			return encode(data), { userId }
		end)
	end)
	if not ok then
		warn(string.format("[ROFLY] 계정 저장소 요청 실패 (%s): %s", keyOf(userId), tostring(message)))
		return false, false, nil
	end
	return true, wrote, result
end

local function markDirty(session: Session)
	session.changes += 1
	if session.dirtyAt == nil then
		session.dirtyAt = os.clock()
	end
end

local function kick(session: Session)
	local player = session.player
	if player.Parent ~= Players then
		return
	end
	local okLocale, locale = pcall(function()
		return player.LocaleId
	end)
	local korean = okLocale and string.sub(string.lower(tostring(locale)), 1, 2) == "ko"
	pcall(function()
		player:Kick(
			if korean
				then "같은 계정이 다른 서버에 들어와 이 서버의 저장을 멈췄어요. 다시 들어와 주세요."
				else "Your account joined another server, so saving stopped here. Please rejoin."
		)
	end)
end

-- 지금 값을 저장 (release 면 잠금도 풂). 저장했으면 true
local function save(session: Session, release: boolean): boolean
	if not session.loaded or session.lost or store == nil then
		return false
	end
	lockSession(session)
	if session.lost then
		unlockSession(session)
		return false
	end
	local player = session.player
	local coins = math.floor(attr(player, "Coins"))
	local bestKm = attr(player, "BestKm")
	local parts = PartProgress.export(session.userId)
	session.seenCoins = coins
	session.seenBest = bestKm
	local changes = session.changes
	local seq = session.seq + 1
	local stolen = false
	local ok, wrote, data = update(session.userId, function(data: Data): boolean
		local lock = data.lock
		-- 내 잠금이거나, 마지막 저장(잠금 풀기)이 적혔는데 답을 못 받았던 것 (그 뒤로 아무도 안 적음)
		local mine = (lock ~= nil and lock.id == session.token) or (lock == nil and data.session == session.token)
		stolen = not mine
		if not mine then
			return false
		end
		data.coins = coins
		data.bestKm = bestKm
		data.parts = parts
		data.session = session.token
		data.seq = seq
		data.at = os.time()
		data.lock = if release then nil else { id = session.token, job = jobId(), at = os.time() }
		return true
	end)
	if ok then
		session.seq = seq
	end
	unlockSession(session)
	if ok and stolen then
		session.lost = true
		local holder = if data and data.lock then data.lock.job else "?"
		warn(string.format("[ROFLY] 다른 서버(%s)가 계정 잠금을 가져가 저장을 멈춥니다 (%s)", holder, keyOf(session.userId)))
		kick(session)
		return false
	end
	if ok and wrote then
		session.lastSave = os.clock()
		if session.changes == changes then
			session.dirtyAt = nil
		end
		return true
	end
	return false
end

-- 들어온 뒤 읽었으나 이미 나간 사람: 값은 그대로 두고 잠금만 풂 (부품을 아직 안 넣었으니 저장하면 안 됨)
local function releaseOnly(session: Session)
	for _ = 1, 3 do
		lockSession(session)
		local ok = update(session.userId, function(data: Data): boolean
			if data.lock ~= nil and data.lock.id == session.token then
				data.lock = nil
				return true
			end
			return false
		end)
		unlockSession(session)
		if ok then
			return
		end
		task.wait(2)
	end
end

-- 읽은 값을 넣음: 이제부터 저장함
local function apply(session: Session, data: Data)
	local player = session.player
	-- 읽기 전에 받은 코인은 더하고, 최고 기록은 큰 쪽
	local earned = math.floor(attr(player, "Coins"))
	local best = attr(player, "BestKm")
	PartProgress.import(session.userId, data.parts)
	session.seenCoins = data.coins + earned
	session.seenBest = math.max(data.bestKm, best)
	session.loaded = true
	player:SetAttribute("Coins", session.seenCoins)
	player:SetAttribute("BestKm", session.seenBest)
	player:SetAttribute("ProfileReady", true)
	if earned > 0 or best > data.bestKm then
		markDirty(session) -- 읽기 전에 받은 코인·기록을 곧 적어 둠 (처음 온 계정의 처음 값은 읽을 때 이미 적음)
	end
	PartProgress.send(player, nil, true)
end

-- 저장 없이 도는 방식으로 바꿈 (Studio 에서 저장소에 닿지 않을 때)
local function useMemory(reason: string)
	if store == nil then
		return
	end
	store = nil
	warn("[ROFLY] 코인·부품을 저장하지 않고 이 서버 동안만 기억합니다: " .. reason)
	for _, session in pairs(sessions) do
		if not session.loaded and not session.gone then
			session.loaded = true
			session.player:SetAttribute("Coins", Config.Rewards.StartCoins + math.floor(attr(session.player, "Coins")))
			session.player:SetAttribute("ProfileReady", true)
		end
	end
end

-- 저장소에서 읽으며 잠금. 될 때까지 다시 해 봄
local function load(session: Session)
	local tries = 0
	local lockedSince: number? = nil
	while not session.loaded and not session.gone and store ~= nil do
		local force = lockedSince ~= nil and os.clock() - lockedSince >= S.WaitSeconds
		local blocked: Lock? = nil
		lockSession(session)
		local ok, wrote, data = update(session.userId, function(data: Data): boolean
			if not force and not free(data.lock, session) then
				blocked = data.lock
				return false
			end
			blocked = nil
			if force and data.lock ~= nil and data.lock.id ~= session.token then
				warn(string.format("[ROFLY] 다른 서버(%s)가 %d초 넘게 계정 잠금을 놓지 않아 가져옵니다 (%s)", data.lock.job, S.WaitSeconds, keyOf(session.userId)))
			end
			data.lock = { id = session.token, job = jobId(), at = os.time() }
			data.session = session.token
			data.seq = 0
			data.at = os.time()
			return true
		end)
		unlockSession(session)
		if ok and wrote and data then
			if session.gone then
				releaseOnly(session) -- 읽는 사이 나감
			else
				apply(session, data)
			end
			break
		end
		if ok and blocked ~= nil then
			-- 다른 서버가 아직 쥐고 있음: 그 서버가 저장하고 놓을 때까지 조금씩 기다림
			lockedSince = lockedSince or os.clock()
			local waited = 0
			while waited < 2 and not session.gone do
				waited += task.wait(0.5)
			end
		elseif not ok then
			tries += 1
			if tries >= S.LoadTries and studio then
				useMemory("Studio 에서 저장소에 닿지 않습니다 (Game Settings › Security › Enable Studio Access to API Services)")
				break
			end
			local pause = if tries < S.LoadTries then math.min(2 ^ tries, S.RetrySeconds) else S.RetrySeconds
			local waited = 0
			while waited < pause and not session.gone and store ~= nil do
				waited += task.wait(0.5)
			end
		end
	end
end

-- 마지막 저장 (나갈 때·서버가 꺼질 때): 잠금도 풂. 실패하면 조금 기다렸다 몇 번 더
local function finish(session: Session)
	if session.finishing then
		while not session.done do
			task.wait(0.2)
		end
		return
	end
	session.finishing = true
	session.gone = true
	for _, connection in ipairs(session.connections) do
		connection:Disconnect()
	end
	while session.saving do -- 하던 주기 저장이 끝나기를
		task.wait(0.1)
	end
	if session.loaded and not session.lost and store ~= nil then
		local saved = false
		for attempt = 1, 4 do
			if save(session, true) or session.lost then
				saved = true
				break
			end
			if attempt < 4 then
				task.wait(if closing then 1 else 2)
			end
		end
		if not saved then
			warn(string.format("[ROFLY] 계정 값을 저장하지 못하고 나갔습니다 (%s)", keyOf(session.userId)))
		end
	end
	session.done = true
	if sessions[session.userId] == session then
		sessions[session.userId] = nil
		if store ~= nil then
			PartProgress.reset(session.userId) -- 다음에 들어오면 저장소에서 다시 읽음
		end
	end
end

local function onPlayerAdded(player: Player)
	local userId = player.UserId
	local old = sessions[userId]
	if old ~= nil and old.player == player then
		return
	end
	player:SetAttribute("ProfileReady", false)
	if store == nil then
		-- 저장 없이: 전처럼 들어올 때마다 처음 코인 (부품은 서버가 켜진 동안 기억)
		player:SetAttribute("Coins", Config.Rewards.StartCoins)
		player:SetAttribute("BestKm", 0)
		player:SetAttribute("ProfileReady", true)
		return
	end
	player:SetAttribute("Coins", 0)
	player:SetAttribute("BestKm", 0)
	-- 같은 계정이 방금 나갔고 그때의 저장이 아직 안 끝났으면 기다림
	local deadline = os.clock() + S.RejoinSeconds
	while sessions[userId] ~= nil and os.clock() < deadline do
		task.wait(0.2)
	end
	if player.Parent ~= Players or closing then
		return
	end
	local session: Session = {
		userId = userId,
		player = player,
		token = HttpService:GenerateGUID(false),
		loaded = false,
		gone = false,
		lost = false,
		busy = false,
		saving = false,
		finishing = false,
		done = false,
		seq = 0,
		dirtyAt = nil,
		changes = 0,
		lastSave = os.clock(),
		seenCoins = 0,
		seenBest = 0,
		connections = {},
	}
	sessions[userId] = session
	local function touched()
		if session.loaded and (math.floor(attr(player, "Coins")) ~= session.seenCoins or attr(player, "BestKm") ~= session.seenBest) then
			markDirty(session)
		end
	end
	table.insert(session.connections, player:GetAttributeChangedSignal("Coins"):Connect(touched))
	table.insert(session.connections, player:GetAttributeChangedSignal("BestKm"):Connect(touched))
	load(session)
end

local function onPlayerRemoving(player: Player)
	local session = sessions[player.UserId]
	if session == nil or session.player ~= player then
		return
	end
	finish(session)
end

-- 저장할 때가 된 사람마다 저장 (1초마다 훑음)
local function step()
	local now = os.clock()
	for _, session in pairs(sessions) do
		if session.loaded and not session.gone and not session.lost and not session.saving then
			local due = now - session.lastSave >= S.AutosaveSeconds
			if session.dirtyAt ~= nil and now - session.dirtyAt >= S.QuickSeconds then
				due = true
			end
			if due then
				session.saving = true
				task.spawn(function()
					local ok = save(session, false)
					if not ok and not session.lost then
						-- 실패: RetrySeconds 뒤에 다시 (주기 저장 시계를 그만큼 당겨 둠)
						session.lastSave = os.clock() - S.AutosaveSeconds + S.RetrySeconds
						if session.dirtyAt ~= nil then
							session.dirtyAt = os.clock() - S.QuickSeconds + S.RetrySeconds
						end
					end
					session.saving = false
				end)
			end
		end
	end
end

-- ------------------------------------------------------------ 다른 서버 코드가 쓰는 것
-- 저장된 코인·부품을 넣었는지 (그 전에는 뽑기를 못 함). 저장 없이 돌 때는 늘 true
function Profile.ready(player: Player): boolean
	return player:GetAttribute("ProfileReady") == true
end

function Profile.start()
	if not studio or S.SaveInStudio then
		local ok, result = pcall(function()
			return DataStoreService:GetDataStore(S.StoreName)
		end)
		if ok and result then
			store = result
		else
			warn("[ROFLY] 계정 저장소를 열지 못했습니다: " .. tostring(result))
		end
	end

	PartProgress.onChange(function(userId: number)
		local session = sessions[userId]
		if session and session.loaded then
			markDirty(session)
		end
	end)

	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in ipairs(Players:GetPlayers()) do
		task.spawn(onPlayerAdded, player)
	end

	task.spawn(function()
		while true do
			task.wait(1)
			if store ~= nil and not closing then
				step()
			end
		end
	end)

	-- 서버가 꺼질 때: 남은 사람 모두 마지막 저장 (나가는 사람마다 하는 것과 겹쳐도 한 번만)
	game:BindToClose(function()
		closing = true
		if store == nil then
			return
		end
		local waiting: { Session } = {}
		for _, session in pairs(sessions) do
			table.insert(waiting, session)
			task.spawn(finish, session)
		end
		local deadline = os.clock() + S.CloseSeconds
		while os.clock() < deadline do
			local left = false
			for _, session in ipairs(waiting) do
				if not session.done then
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

return Profile
