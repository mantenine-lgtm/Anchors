--!strict
-- 정산 계산 (순수 계산): 기여 거리, 시상, 코인

local Config = require(script.Parent.Config)

local Scoring = {}

export type Entry = {
	id: string,
	isBot: boolean,
	power: number, -- 그 사람 부품 파워 합
	successes: number, -- 미션 성공 수
	bestStreak: number, -- 미션 최고 연속 성공
}

-- 기여 거리(km): 부스터로 늘린 거리는 쓴 사람 몫, 나머지는 부품 파워 비율과 미션 성공 수로 반씩 나눔.
-- itemKms: 승무원 id -> 그 사람이 쓴 부스터로 늘린 거리. 합이 비행 거리보다 크면(부스터끼리 효과가 겹칠 때)
-- 비행 거리에 맞게 같은 비율로 줄입니다. 목록에 없는 id(나간 사람 등)의 몫은 나머지로 돌아갑니다.
function Scoring.contributionsFrom(distanceKm: number, itemKms: { [string]: number }, entries: { Entry }): { [string]: number }
	local result: { [string]: number } = {}
	local count = #entries
	if count == 0 then
		return result
	end
	local items: { [string]: number } = {}
	local itemSum = 0
	for _, entry in ipairs(entries) do
		local km = math.max(itemKms[entry.id] or 0, 0)
		if km > 0 then
			items[entry.id] = km
			itemSum += km
		end
	end
	local limit = math.max(distanceKm, 0)
	if itemSum > limit and itemSum > 0 then
		local factor = limit / itemSum
		for id, km in pairs(items) do
			items[id] = km * factor
		end
		itemSum = limit
	end
	local rest = distanceKm - itemSum
	local totalPower = 0
	local totalSuccess = 0
	for _, entry in ipairs(entries) do
		totalPower += entry.power
		totalSuccess += entry.successes
	end
	for _, entry in ipairs(entries) do
		local powerShare = if totalPower > 0 then entry.power / totalPower else 1 / count
		local missionShare = if totalSuccess > 0 then entry.successes / totalSuccess else 1 / count
		local km = rest * 0.5 * powerShare + rest * 0.5 * missionShare
		result[entry.id] = km + (items[entry.id] or 0)
	end
	return result
end

-- 부스터를 한 사람만 쓴 경우 (예전 형태)
function Scoring.contributions(
	distanceKm: number,
	itemKm: number,
	itemUserId: string?,
	entries: { Entry }
): { [string]: number }
	local itemKms: { [string]: number } = {}
	if itemUserId ~= nil then
		itemKms[itemUserId] = math.clamp(itemKm, 0, math.max(distanceKm, 0))
	end
	return Scoring.contributionsFrom(distanceKm, itemKms, entries)
end

-- 점수가 가장 높은 사람(봇 제외). 동점이면 pick 으로 무작위. 후보가 없으면 nil.
local function best(entries: { Entry }, score: (Entry) -> number, minScore: number, pick: (number) -> number): string?
	local top = -math.huge
	local tied: { string } = {}
	for _, entry in ipairs(entries) do
		if not entry.isBot then
			local value = score(entry)
			if value >= minScore then
				if value > top + 1e-9 then
					top = value
					tied = { entry.id }
				elseif math.abs(value - top) <= 1e-9 then
					table.insert(tied, entry.id)
				end
			end
		end
	end
	if #tied == 0 then
		return nil
	end
	return tied[pick(#tied)]
end

-- 영웅: 기여 거리 1위
function Scoring.hero(entries: { Entry }, contributions: { [string]: number }, pick: (number) -> number): string?
	return best(entries, function(entry: Entry): number
		return contributions[entry.id] or 0
	end, 0, pick)
end

-- 미션왕: 최고 연속 성공 1위 (한 번은 성공해야 함)
function Scoring.missionKing(entries: { Entry }, pick: (number) -> number): string?
	return best(entries, function(entry: Entry): number
		return entry.bestStreak
	end, 1, pick)
end

-- 기여 거리 순위(1위부터)와 견준 사람 수. 시상과 같은 기준으로 사람끼리만 견줍니다 (봇 제외).
function Scoring.rank(id: string, contributions: { [string]: number }, entries: { Entry }): (number, number)
	local mine = contributions[id] or 0
	local rank = 1
	local people = 0
	for _, entry in ipairs(entries) do
		if not entry.isBot then
			people += 1
			if entry.id ~= id and (contributions[entry.id] or 0) > mine + 1e-9 then
				rank += 1
			end
		end
	end
	return rank, people
end

-- 이번 판 km 당 코인: Config.Rewards.CoinsPerKm × 행성 규칙의 코인 배율 (PlanetRules Coins, 안 주면 1)
function Scoring.perKm(coinScale: number?): number
	local scale = if coinScale ~= nil and coinScale == coinScale and coinScale > 0 then coinScale else 1
	return Config.Rewards.CoinsPerKm * scale
end

-- 코인: 거리만큼. 황금 항로를 쓴 뒤로 난 거리(goldenKm)는 goldenMultiplier 배. bonus(미션 보너스 + 부스터 보너스 합)를 더하고,
-- 자리 비움이면 합계를 절반. coinScale = 이번 판 행성 규칙의 코인 배율 (안 주면 1). 보너스(bonus)는 받을 때 이미 배율이 들어 있어 그대로 더함
function Scoring.coins(distanceKm: number, afk: boolean, goldenKm: number?, goldenMultiplier: number?, bonus: number?, coinScale: number?): number
	local km = distanceKm
	if goldenKm ~= nil and goldenMultiplier ~= nil and goldenKm > 0 then
		km += math.clamp(goldenKm, 0, math.max(distanceKm, 0)) * (goldenMultiplier - 1)
	end
	local coins = math.floor(km * Scoring.perKm(coinScale))
	if bonus ~= nil and bonus > 0 then
		coins += math.floor(bonus)
	end
	if afk then
		coins = math.floor(coins * Config.Rewards.AfkCoinFactor)
	end
	return coins
end

-- 보너스 코인을 보기 좋게: 앞 두 자리만 남기고 반올림 (1,234 -> 1,200, 100 아래는 1 단위)
local function twoDigits(raw: number): number
	if raw < 100 then
		return math.floor(raw + 0.5)
	end
	local unit = 10 ^ (math.floor(math.log10(raw)) - 1)
	return math.floor(raw / unit + 0.5) * unit
end

-- 예상 거리(km) 그대로 쓰되 이상한 값(음수·NaN·숫자가 아님)은 0 km 로 봄
local function expectedOf(expectedKm: number?): number
	return if type(expectedKm) == "number" and expectedKm == expectedKm and expectedKm > 0 then expectedKm else 0
end

-- 미션 보너스: 미션 1번 성공에 받는 코인 = 이번 판 예상 코인(예상 거리 × km 당 코인)의 MissionBonusShare (Config.Rewards).
-- 보기 좋게 앞 두 자리만 남기고 반올림 (1,234 -> 1,200), 적어도 MissionBonusMin. 이상한 값(음수·NaN)은 0 km 로 봄.
-- coinScale = 이번 판 행성 규칙의 코인 배율 (안 주면 1): 거리 코인과 같은 비율로 늘거나 줄어듦
function Scoring.missionBonus(expectedKm: number?, coinScale: number?): number
	local R = Config.Rewards
	local km = expectedOf(expectedKm)
	local raw = math.min(km, 1e12) * Scoring.perKm(coinScale) * R.MissionBonusShare
	return math.max(twoDigits(raw), R.MissionBonusMin)
end

-- 부스터 보너스 (Nick 11-30 "부스터 1개당 4~5배 보상"): 누가 부스터를 하나 쓸 때마다 탄 사람 모두가 받는 코인
-- = 이번 판 예상 코인(예상 거리 × km 당 코인)의 BoosterBonusShare 배 (Config.Rewards). 미션 보너스처럼 앞 두 자리만 남기고 반올림,
-- 적어도 BoosterBonusMin, 이상한 값(음수·NaN)은 0 km. coinScale = 이번 판 행성 규칙의 코인 배율 (안 주면 1)
function Scoring.boosterBonus(expectedKm: number?, coinScale: number?): number
	local R = Config.Rewards
	local km = expectedOf(expectedKm)
	local raw = math.min(km, 1e12) * Scoring.perKm(coinScale) * R.BoosterBonusShare
	return math.max(twoDigits(raw), R.BoosterBonusMin)
end

-- 대기권 층 돌파 보너스 (Nick 12-09 "xxx 돌파! 하면서 보너스 코인 더 지급"): index 번째 층(Config.AirLayers.Layers)을 뚫을 때
-- 탄 사람 모두가 받는 코인 = 이번 판 예상 코인(예상 거리 × km 당 코인)의 그 층 Share 배와 그 층 Min × coinScale 중 큰 쪽,
-- 앞 두 자리만 남기고 반올림. coinScale = 이번 판 행성 코인 배율 × 주말 이벤트 (안 주면 1): Min 도 같이 늘어 행성·이벤트 차이가 보임.
-- 없는 층이면 0, 이상한 값(음수·NaN)은 0 km 로 봄
function Scoring.airBonus(index: number, expectedKm: number?, coinScale: number?): number
	local layer = Config.AirLayers.Layers[index]
	if layer == nil then
		return 0
	end
	local km = expectedOf(expectedKm)
	local share = math.min(km, 1e12) * Scoring.perKm(coinScale) * layer.Share
	local least = layer.Min * Scoring.perKm(coinScale) / Config.Rewards.CoinsPerKm -- Min × 이번 판 코인 배율
	return twoDigits(math.max(share, least))
end

-- 비행 중 화면에 보여 줄 이번 비행 코인 (정산의 Scoring.coins 와 같은 계산, 자리 비움 반영 전)과 그중 부스터마다의 몫.
-- km: 지금 거리. goldenFromKm: 황금 항로를 쓴 지점 (안 썼으면 nil). extraKm: 부스터 Id -> 그 부스터로 늘린 거리
-- (그 부스터 하나만 안 쓴 비행과의 차이. 서버가 Boosters.extraAttribute 로 알려 줌).
-- 황금 항로 몫은 정산의 '(황금 항로 +N)'과 같은 계산입니다. 나머지 부스터 몫은 늘린 거리의 코인이고, 그 합이 황금 항로를
-- 뺀 코인보다 크면(부스터끼리 효과가 겹칠 때) 같은 비율로 줄입니다. 거리 코인 = 총 코인 - 부스터 몫의 합.
-- coinScale = 이번 판 행성 규칙의 코인 배율 (정산과 같은 값, 안 주면 1)
function Scoring.liveCoins(km: number, goldenFromKm: number?, goldenMultiplier: number, extraKm: { [string]: number }, coinScale: number?): (number, { [string]: number })
	local goldenKm = if goldenFromKm ~= nil then math.max(0, km - goldenFromKm) else 0
	local total = Scoring.coins(km, false, goldenKm, goldenMultiplier, nil, coinScale)
	local plain = Scoring.coins(km, false, nil, nil, nil, coinScale)
	local shares: { [string]: number } = {}
	if goldenFromKm ~= nil then
		shares.Golden = total - plain
	end
	local raw: { [string]: number } = {}
	local sum = 0
	for id, extra in pairs(extraKm) do
		if id ~= "Golden" and extra > 0 then
			local coins = extra * Scoring.perKm(coinScale)
			raw[id] = coins
			sum += coins
		end
	end
	local scale = if sum > plain and sum > 0 then plain / sum else 1
	for id, coins in pairs(raw) do
		shares[id] = math.floor(coins * scale)
	end
	return total, shares
end

return Scoring
