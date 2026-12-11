--!strict
-- 부품 특성 계산 (Config.Traits, Nick 12-11 "아이템간 특성을 추가할것"). 순수 계산만 합니다:
-- 어떤 부품에 어떤 특성이 붙었는지는 도감(Catalog 의 Trait)이 알고, 서버(Round)가 조립이 시작할 때 각자의 부품 모양에서
-- 특성을 읽어 그 판 동안 씁니다 (레벨·파워와 같음). 화면은 특성 이름과 값 글자를 보여 줄 때 씁니다.

local Config = require(script.Parent.Config)

local T = Config.Traits

local Traits = {}

export type Info = { Id: string, Name: string, Effect: string, Color: { number }, Values: { number } }
-- 한 사람이 낀 특성: 종류 Id -> { id = 특성 Id, value = 값 }. 특성이 없는 종류는 없음
export type Equipped = { [string]: { id: string, value: number } }

Traits.List = T.List :: { Info }

local byId: { [string]: Info } = {}
for _, info in ipairs(Traits.List) do
	byId[info.Id] = info
end

function Traits.get(id: any): Info?
	if type(id) ~= "string" then
		return nil
	end
	return byId[id]
end

-- 그 특성의 그 희귀도 값 (0.05 = +5%). 없는 특성이면 0
function Traits.value(id: any, rarity: number): number
	local info = Traits.get(id)
	if info == nil or rarity ~= rarity then
		return 0
	end
	return info.Values[math.clamp(math.floor(rarity), 1, #info.Values)] or 0
end

-- 값 글자의 숫자: 0.05 -> "5", 0.005 -> "0.5", 0.0075 -> "0.75" (끝의 0 은 지움)
function Traits.percentText(value: number): string
	local text = string.format("%.2f", value * 100)
	while string.sub(text, -1) == "0" do
		text = string.sub(text, 1, -2)
	end
	if string.sub(text, -1) == "." then
		text = string.sub(text, 1, -2)
	end
	return text
end

-- 한 사람이 낀 특성 중 id 인 것의 값 합. has(종류 Id) 를 주면 그것이 참인 종류(로켓에 꽂은 부품)만
function Traits.sum(equipped: Equipped?, id: string, has: ((string) -> boolean)?): number
	local sum = 0
	if equipped then
		for typeId, trait in pairs(equipped) do
			if trait.id == id and (has == nil or has(typeId)) then
				sum += trait.value
			end
		end
	end
	return sum
end

-- 열기: 종류 typeId 부품의 피버 확률 chance 에 그 부품의 열기 특성을 곱함 (× (1 + 값), 1 을 넘지 않음). 열기가 아니면 그대로
function Traits.feverChance(chance: number, equipped: Equipped?, typeId: string): number
	local trait = equipped and equipped[typeId]
	if trait and trait.id == "fever" and trait.value > 0 then
		return math.min(1, chance * (1 + trait.value))
	end
	return chance
end

-- 연비: 사람마다의 연비 합(sums)을 큰 순서로 줄 세워 k번째 사람은 1/k 만 더함 (부품 파워 합계와 같은 방식), FuelCap 까지
function Traits.fuelBonus(sums: { number }): number
	local list: { number } = {}
	for _, value in ipairs(sums) do
		if value == value and value > 0 then
			table.insert(list, value)
		end
	end
	table.sort(list, function(a: number, b: number): boolean
		return a > b
	end)
	local total = 0
	for k, value in ipairs(list) do
		total += value / k
	end
	return math.min(total, T.FuelCap)
end

return Traits
