--!strict
-- 부품 뽑기 규칙 (Nick 11-28 "부품 뽑기도 추가"). 수치·규칙 설명은 Config.Gacha.
-- 서버(GachaService)가 뽑고, 화면(GachaUi)은 값·확률·뽑을 수 있는 단계를 보여 줄 때 씁니다.

local Catalog = require(script.Parent.Catalog)
local Config = require(script.Parent.Config)
local Fmt = require(script.Parent.Fmt)

local Gacha = {}

local G = Config.Gacha

-- 확률표 (레어도별 합, 일반부터 전설까지 일곱 단계). 뽑기는 하나 (Nick 11-28 "일반 고급 최고급 넣지 말고 뽑기 일괄").
-- 12-09 부터 부품마다 확률 1/N (Config.Gacha.OneIn, Nick "각 제품별 희귀도를 재조정"): 레어도 합은 그 표에서 나옴
Gacha.Odds = G.Odds :: { number }

-- 같은 레어도 안에서 그 부품이 몇 번째인지 (도감 번호 차례, 여섯 종류 모두 같은 표를 씀)
local indexOf: { [string]: number } = {}
for _, info in ipairs(Config.Parts.Types) do
	for rarity = 1, #Catalog.PerRarity do
		for index, variant in ipairs(Catalog.ofRarity(info.Id, rarity)) do
			indexOf[variant.Id] = index
		end
	end
end

-- 같은 레어도 안에서 index 번째 부품의 무게 (1/N). 표보다 부품이 많으면 마지막 값
local function weight(rarity: number, index: number): number
	local list = G.OneIn[rarity]
	if list == nil or #list == 0 then
		return 1
	end
	return 1 / list[math.clamp(index, 1, #list)]
end

local function weightSum(rarity: number, count: number): number
	local sum = 0
	for index = 1, count do
		sum += weight(rarity, index)
	end
	return sum
end

-- 표대로의 확률: 일반 밖의 단계는 1/N, 일반은 남은 확률을 1/N 비율로 (화면에 보이는 숫자는 늘 이 표에서. 검사가 확률표를
-- 그 자리에서 바꿔 레어도를 정해도 화면 숫자는 그대로)
local function designed(rarity: number, index: number, count: number): number
	if rarity >= 2 then
		return weight(rarity, index)
	end
	local rest = 1
	for r = 2, #G.OneIn do
		rest -= weightSum(r, #G.OneIn[r])
	end
	return math.max(rest, 0) * weight(1, index) / math.max(weightSum(1, count), 1e-12)
end

-- 그 부품이 1회에 나올 확률
function Gacha.chance(variant: Catalog.Variant): number
	local count = #Catalog.ofRarity(variant.Type, variant.Rarity)
	return designed(variant.Rarity, indexOf[variant.Id] or 1, math.max(count, 1))
end

-- 1/N 의 N (반올림한 정수)
function Gacha.oneIn(variant: Catalog.Variant): number
	local p = Gacha.chance(variant)
	if p <= 0 then
		return 0
	end
	return math.max(1, math.floor(1 / p + 0.5))
end

-- 그 레어도 부품들의 1/N 중 가장 작은 N 과 가장 큰 N (공개 때 LUCKY 사다리: 레어도마다 이 사이에서 숫자가 오름)
function Gacha.oneInRange(rarity: number): (number, number)
	local pool = Catalog.ofRarity(Config.Parts.Types[1].Id, rarity)
	local lo, hi = math.huge, 0
	for _, variant in ipairs(pool) do
		local n = Gacha.oneIn(variant)
		lo = math.min(lo, n)
		hi = math.max(hi, n)
	end
	if hi == 0 then
		return 1, 1
	end
	return lo, hi
end

-- "1/1,000,000"
function Gacha.oneInText(n: number): string
	return "1/" .. Fmt.comma(math.max(1, math.floor(n + 0.5)))
end

-- 뽑을 수 있는 단계 (카운트다운·비행 중에는 막힘)
local OPEN_PHASES: { [string]: boolean } = { Join = true, Build = true, Results = true }

function Gacha.isType(typeId: any): boolean
	for _, info in ipairs(Config.Parts.Types) do
		if info.Id == typeId then
			return true
		end
	end
	return false
end

function Gacha.typeName(typeId: string): string
	for _, info in ipairs(Config.Parts.Types) do
		if info.Id == typeId then
			return info.Name
		end
	end
	return typeId
end

function Gacha.open(phase: string): boolean
	return OPEN_PHASES[phase] == true
end

-- 앞 세 자리만 남기고 반올림 (217,615 -> 218,000)
local function round3(x: number): number
	if x < 1000 then
		return math.floor(x + 0.5)
	end
	local unit = 10 ^ (math.floor(math.log10(x)) - 2)
	return math.floor(x / unit + 0.5) * unit
end

-- 1회 값: 내 최고 기록(km) × PricePerKm, 적어도 BasePrice (코인을 km 만큼 받으므로 늘 한 판에 5번쯤)
function Gacha.unitPrice(bestKm: number?): number
	local km = if type(bestKm) == "number" and bestKm == bestKm and bestKm > 0 then bestKm else 0
	return math.max(G.BasePrice, round3(km * G.PricePerKm))
end

-- 값: 10회 뽑기는 1회 값 × TenPrice
function Gacha.price(bestKm: number?, ten: boolean): number
	return Gacha.unitPrice(bestKm) * (if ten then G.TenPrice else 1)
end

-- 받는 개수: 1 또는 TenCount
function Gacha.count(ten: boolean): number
	return if ten then G.TenCount else 1
end

-- 0~1 사이 수 u 로 레어도를 고름 (확률표를 차례로 더해 u 가 들어가는 칸). 확률이 0 인 레어도는 나오지 않음
function Gacha.rarityAt(u: number, odds: { number }?): number
	local list = odds or Gacha.Odds
	local total = 0
	for _, p in ipairs(list) do
		total += p
	end
	local x = math.clamp(u, 0, 1) * total
	local top = 1
	for rarity, p in ipairs(list) do
		if p > 0 then
			top = rarity
			if x < p then
				return rarity
			end
			x -= p
		end
	end
	return top -- 끝자리 오차: 확률이 있는 가장 높은 레어도
end

-- 한 번 뽑기: 레어도를 고르고(확률표), 그 레어도 부품 중 하나를 부품마다의 1/N 무게로 고름
-- (레어도 합 × 무게 비율 = 표대로의 부품 확률)
function Gacha.roll(typeId: string, rng: Random): Catalog.Variant?
	local rarity = Gacha.rarityAt(rng:NextNumber())
	local pool = Catalog.ofRarity(typeId, rarity)
	if #pool == 0 then
		return nil
	end
	local x = rng:NextNumber() * weightSum(rarity, #pool)
	for index, variant in ipairs(pool) do
		x -= weight(rarity, index)
		if x < 0 then
			return variant
		end
	end
	return pool[#pool]
end

-- 지금 부품(레어도·★)에 레어도 rarity 결과가 오면 어떻게 되는지: "new" 바꿔 낌 / "star" 돌파 / "exp" 경험치
function Gacha.outcome(currentRarity: number, currentStar: number, rarity: number): string
	if rarity > currentRarity then
		return "new"
	elseif rarity == currentRarity and currentStar < Config.Progress.MaxStars then
		return "star"
	end
	return "exp"
end

-- 확률 글자: 0.78 -> "78%", 0.0395 -> "3.95%", 0.0005 -> "0.05%", 0.000011 -> "0.0011%", 0.000001 -> "0.0001%"
-- (0.01% 보다 작으면 0 이 아닌 숫자 두 자리까지)
function Gacha.percent(p: number): string
	local value = p * 100
	local digits = 2
	if value > 0 and value < 0.01 then
		digits = math.min(-math.floor(math.log10(value)) + 1, 8)
	end
	local text = string.format("%." .. digits .. "f", value)
	-- 끝의 0 과 소수점 지우기 (10.00 -> 10, 0.50 -> 0.5)
	while string.sub(text, -1) == "0" and string.find(text, ".", 1, true) ~= nil do
		text = string.sub(text, 1, -2)
	end
	if string.sub(text, -1) == "." then
		text = string.sub(text, 1, -2)
	end
	return text .. "%"
end

return Gacha
