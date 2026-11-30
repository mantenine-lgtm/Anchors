--!strict
-- 행성마다 다른 규칙 (Nick 11-29, 수치는 Config.PlanetRules). Roblox 기능을 쓰지 않는 순수 계산이라 서버·클라이언트가 같은 값을 씁니다.
-- 서버(Round)는 조립이 시작할 때의 발사 행성으로 이번 판 규칙을 정하고 RoundState 의 RulesPlanet 에 그 행성 Id 를 적습니다
-- (규칙 '끄기'이거나 판이 없으면 빈 글자 = 기본 규칙). 화면(코인 연출·전광판·위쪽 제목)은 RulesPlanet 으로 같은 규칙을 찾아 씁니다.
-- 규칙 숫자는 화면에 보여 주지 않습니다 (Nick: "수치적으로 그걸 보여주지는 말것").

local Config = require(script.Parent.Config)

local R = Config.PlanetRules

local PlanetRules = {}

export type Rules = {
	Coins: number, -- 코인 배율 (거리 코인·황금 항로·미션 보너스)
	Wave: number, -- 충격파가 빨라지는 빠르기 배율
	EscapeKm: number, -- 폭발권 밖 = 탈출 지점 (km)
	Launch: number, -- 발사 속도 배율
	Fever: number, -- 부품 피버 확률 배율
	Exp: number, -- 부품 경험치 배율
}

-- 0 보다 큰 보통 숫자면 그 값, 아니면(빠짐·0 이하·NaN·무한) default
local function positive(value: any, default: number): number
	if type(value) == "number" and value == value and value > 0 and value < math.huge then
		return value
	end
	return default
end

-- 기본 규칙: 모두 1, 탈출 지점은 Config.Flight.RouteEnd (규칙이 없던 때와 같은 비행·보상)
function PlanetRules.default(): Rules
	return {
		Coins = 1,
		Wave = 1,
		EscapeKm = Config.Flight.RouteEnd,
		Launch = 1,
		Fever = 1,
		Exp = 1,
	}
end

-- 행성 Id 의 규칙. 모르는 Id 나 빈 글자면 기본 규칙. 빠진 칸·이상한 값(0 이하·NaN)은 그 칸만 기본값
function PlanetRules.get(id: any): Rules
	local rules = PlanetRules.default()
	local list: any = R.List
	local row = if type(id) == "string" then list[id] else nil
	if type(row) ~= "table" then
		return rules
	end
	rules.Coins = positive(row.Coins, rules.Coins)
	rules.Wave = positive(row.Wave, rules.Wave)
	rules.EscapeKm = positive(row.EscapeKm, rules.EscapeKm)
	rules.Launch = positive(row.Launch, rules.Launch)
	rules.Fever = positive(row.Fever, rules.Fever)
	rules.Exp = positive(row.Exp, rules.Exp)
	return rules
end

-- 시험 방식 Id 가 맞으면 그 Id, 아니면 기본 ("normal" | "off")
function PlanetRules.mode(id: any): string
	for _, mode in ipairs(R.Modes) do
		if mode.Id == id then
			return mode.Id
		end
	end
	return R.Default
end

function PlanetRules.modeName(id: any): string
	local mode = PlanetRules.mode(id)
	for _, info in ipairs(R.Modes) do
		if info.Id == mode then
			return info.Name
		end
	end
	return mode
end

-- 이번 판 규칙을 정하는 행성 Id (RoundState 의 RulesPlanet 에 적는 값): 규칙 '끄기'면 빈 글자 (기본 규칙)
function PlanetRules.activeId(planetId: any, mode: string?): string
	if PlanetRules.mode(mode) == "off" or type(planetId) ~= "string" then
		return ""
	end
	return planetId
end

return PlanetRules
