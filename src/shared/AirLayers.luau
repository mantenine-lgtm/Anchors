--!strict
-- 대기권 층 (Nick 12-09 "대기권을 각 층으로 나누고 xxx 돌파! 하면서 보너스 코인 더 지급할것"): 표는 Config.AirLayers.
-- 거리(km)로 몇 층을 뚫었는지, 층마다 화면에 쓰는 이름, 서버가 알리는 속성 이름. 순수 계산이라 서버·클라이언트 어디서나 씀.
-- 보너스 코인 계산은 Scoring.airBonus.

local Config = require(script.Parent.Config)

local AirLayers = {}

export type Layer = {
	Name: string, -- 층 이름 (대류권 …)
	TopKm: number, -- 이 거리를 넘으면 '이름 돌파!'
	Share: number, -- 보너스 = 이번 판 예상 코인의 이 배
	Min: number, -- 보너스는 적어도 이만큼 (× 행성 코인 배율 × 주말 이벤트)
	Color: { number }, -- 글자·코인 빛 색 { R, G, B } (0~255)
	BreakName: string?, -- 돌파 글자에 층 이름 대신 쓰는 이름 (마지막 층: 대기권)
	NextName: string?, -- 'OO 진입'에 다음 층 이름 대신 쓰는 이름 (마지막 층: 우주)
}

local layers: { Layer } = Config.AirLayers.Layers

function AirLayers.count(): number
	return #layers
end

function AirLayers.get(index: number): Layer?
	return layers[index]
end

-- 거리 km 까지 뚫은 층 수 (꼭대기가 km 이하인 층). 층은 낮은 것부터 차례로
function AirLayers.broken(km: number): number
	local count = 0
	for _, layer in ipairs(layers) do
		if km >= layer.TopKm then
			count += 1
		else
			break
		end
	end
	return count
end

-- 'OO 돌파!'의 이름 (한국어 원문. 화면은 Lang.t 로 바꿔 씀)
function AirLayers.breakName(index: number): string
	local layer = layers[index]
	if layer == nil then
		return ""
	end
	return layer.BreakName or layer.Name
end

-- 돌파한 뒤 들어가는 곳 'OO 진입'의 이름: 다음 층, 마지막 층이면 NextName
function AirLayers.nextName(index: number): string
	local layer = layers[index]
	if layer == nil then
		return ""
	end
	if layer.NextName then
		return layer.NextName
	end
	local nextLayer = layers[index + 1]
	return if nextLayer then nextLayer.Name else ""
end

-- 서버가 이번 비행의 층마다 보너스(탄 사람 한 명마다)를 알리는 RoundState 속성. 뚫은 층 수는 "AirBroken"
function AirLayers.bonusAttribute(index: number): string
	return "AirBonus_" .. tostring(index)
end

-- 코인 연출(CoinFx)에서 그 층 보너스 무더기를 가리키는 이름 (부스터 Id·"Mission" 과 겹치지 않게)
function AirLayers.burstId(index: number): string
	return "Air" .. tostring(index)
end

-- burstId 의 거꾸로: 층 번호 (층 무더기가 아니면 nil)
function AirLayers.fromBurstId(id: string?): number?
	if type(id) ~= "string" or string.sub(id, 1, 3) ~= "Air" then
		return nil
	end
	local index = tonumber(string.sub(id, 4))
	if index == nil or layers[index] == nil then
		return nil
	end
	return index
end

return AirLayers
