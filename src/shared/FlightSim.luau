--!strict
-- 비행 계산. Roblox 기능을 쓰지 않는 순수 계산이라 서버·클라이언트 어디서나 같은 결과가 나옵니다.
-- 식과 계산 순서는 기획서 '수치 밸런스' 탭의 시뮬레이터(v8)와 같습니다.
-- 로켓도 충격파도 실제로 움직이지 않고, 숫자(거리·속도)만 계산합니다.
-- 행성마다 다른 규칙(PlanetRules: 발사 속도·충격파 빠르기·탈출 지점)은 FlightSim.new·predict 에 rules 로 넘기고,
-- 안 넘기면 기본 규칙(규칙이 없던 때와 같은 계산)입니다.

local Boosters = require(script.Parent.Boosters)
local Config = require(script.Parent.Config)
local PlanetRules = require(script.Parent.PlanetRules)
local TapMission = require(script.Parent.TapMission)

local F = Config.Flight

local FlightSim = {}

-- 종류별 파워 합계 (Parts.totals 가 만듦)
export type Totals = {
	engine: number,
	heat: number,
	fuel: number,
	sail: number,
	nav: number,
	core: number,
	fuelBonus: number?, -- 연비 특성 (Config.Traits): 연료 시간 × (1 + 이 값). 없으면 0
}

-- 파워 합계에서 나온 비행 성능
export type Stats = {
	v0: number, -- 발사 속도 (km/s)
	hot: number, -- 최대 출력이 끝나는 시각(초)
	fuel: number, -- 연료가 끝나는 시각(초)
	sail: number, -- 세일이 버티는 시간(초)
	kick: number, -- 미션 성공 가속
	step: number, -- 콤보 1단계당 가속 증가
}

export type Sim = {
	stats: Stats,
	t: number, -- 비행 시간(초)
	vb: number, -- 기본 속도 (km/s)
	boost: number, -- 미션 가속 (속도에 1 + boost 를 곱함)
	x: number, -- 로켓 거리 (km)
	w: number, -- 충격파 속도 (km/s)
	s: number, -- 충격파 거리 (km)
	combo: number,
	ended: boolean,
	escaped: boolean,
	rescueUntil: number, -- 구원 연료가 끝나는 시각 (안 썼으면 -1)
	rescueExtra: number,
	turboUntil: number, -- 터보 엔진이 끝나는 시각 (안 썼으면 -1)
	turboMultiplier: number, -- 터보 엔진이 켜져 있는 동안의 속도 배율
	resonanceUntil: number, -- 공명 코어가 끝나는 시각 (안 썼으면 -1)
	resonanceMultiplier: number, -- 공명 코어가 켜져 있는 동안의 미션 가속 배율
	fever: number, -- 부품 피버 속도 배율 (1 = 피버 없음). 미션 판정 때 서버가 정함 (Fever.luau)
	waveScale: number, -- 충격파가 빨라지는 빠르기 배율 (행성 규칙 Wave, 1 = 기본)
	routeEnd: number, -- 탈출 지점 = 폭발권 밖 (km, 행성 규칙 EscapeKm)
	holdUntil: number, -- 이 비행 시각까지 미션 가속(boost)이 줄지 않음 (층 돌파 뽑기로 미션이 멈춘 동안, Config.AirGacha. 없으면 -1)
	-- 충격파 밀어내기 (Config.Push)
	pushCount: number, -- 이번 비행에 밀어낸 횟수
	pushStreak: number, -- 연속으로 밀어낸 횟수 (미션 실패면 0)
	pushOff: boolean, -- true 면 밀어내지 않음 (디버그 위기 당기기로 빨리 감는 동안)
	pushKm: number, -- 마지막 미션 판정에서 벌린 충격파와의 거리 (km, 안 밀었으면 0)
	pushSeconds: number, -- 마지막 미션 판정에서 늘린 도달 예상 시간 (초, 안 밀었으면 0)
}

-- 파워 자릿수: 파워가 10배가 되면 1씩 늘어남
local function digits(total: number): number
	return math.log10(1 + math.max(total, 0) / F.RefPower)
end

function FlightSim.computeStats(totals: Totals): Stats
	local gEngine = digits(totals.engine)
	local gHeat = digits(totals.heat)
	local gFuel = digits(totals.fuel)
	local gSail = digits(totals.sail)
	local gNav = digits(totals.nav)
	local gCore = digits(totals.core)
	local fuelBonus = totals.fuelBonus
	local fuelTime = (F.FuelBase + F.FuelPerDigit * gFuel) * (1 + (if fuelBonus ~= nil and fuelBonus > 0 then fuelBonus else 0))
	return {
		v0 = F.BaseSpeed * 10 ^ (gEngine * F.EngineExp),
		hot = math.min(F.HotBase + F.HotPerDigit * gHeat, fuelTime),
		fuel = fuelTime,
		sail = F.SailBase + F.SailPerDigit * gSail,
		kick = F.KickBase * 10 ^ (gNav * F.NavExp),
		step = F.ComboStepBase * 10 ^ (gCore * F.CoreExp),
	}
end

-- captainBonus: 선장 발사 타이밍 보너스 (0, 0.05, 0.10)
-- rules: 이번 판 행성 규칙 (PlanetRules.get). 발사 속도만 Launch 배로(충격파 처음 속도는 그대로), 충격파가 빨라지는 빠르기는 Wave 배,
-- 탈출 지점은 EscapeKm. 안 주면 기본 규칙
function FlightSim.new(totals: Totals, captainBonus: number, rules: PlanetRules.Rules?): Sim
	local stats = FlightSim.computeStats(totals)
	local planet = rules or PlanetRules.default()
	return {
		stats = stats,
		t = 0,
		vb = stats.v0 * planet.Launch * (1 + captainBonus),
		boost = 0,
		x = 0,
		w = F.WaveStartRatio * stats.v0,
		s = 0,
		combo = 0,
		ended = false,
		escaped = false,
		rescueUntil = -1,
		rescueExtra = 0,
		turboUntil = -1,
		turboMultiplier = 1,
		resonanceUntil = -1,
		resonanceMultiplier = 1,
		fever = 1,
		waveScale = planet.Wave,
		routeEnd = planet.EscapeKm,
		holdUntil = -1,
		pushCount = 0,
		pushStreak = 0,
		pushOff = false,
		pushKm = 0,
		pushSeconds = 0,
	}
end

function FlightSim.clone(sim: Sim): Sim
	return table.clone(sim)
end

-- 지금 구간의 초당 속도 증가율
function FlightSim.rate(sim: Sim): number
	local st = sim.stats
	local t = sim.t
	if t < sim.rescueUntil then
		-- 구원 연료: 충격파와 같은 비율로 가속 (행성 규칙으로 충격파가 빠르면 그만큼)
		return (F.WaveRate + F.WaveRateGrowth * t) * sim.waveScale + sim.rescueExtra
	end
	if t < st.hot then
		return F.HotRate
	elseif t < st.fuel then
		return F.CruiseRate
	elseif t < st.fuel + st.sail then
		return F.SailRate
	end
	return -F.DecayRate
end

-- 화면 표시용 구간 이름: "rescue" | "hot" | "cruise" | "sail" | "coast"
function FlightSim.phaseAt(t: number, hot: number, fuel: number, sail: number, rescueUntil: number): string
	if t < rescueUntil then
		return "rescue"
	elseif t < hot then
		return "hot"
	elseif t < fuel then
		return "cruise"
	elseif t < fuel + sail then
		return "sail"
	end
	return "coast"
end

-- 터보 엔진이 켜져 있으면 그 배율, 아니면 1
local function turboFactor(sim: Sim): number
	if sim.t < sim.turboUntil then
		return sim.turboMultiplier
	end
	return 1
end

function FlightSim.speed(sim: Sim): number
	return sim.vb * (1 + sim.boost) * turboFactor(sim) * sim.fever
end

-- 부품 피버 속도 배율을 바꿈 (다음 미션 판정까지 그대로)
function FlightSim.setFever(sim: Sim, multiplier: number)
	sim.fever = if multiplier > 0 then multiplier else 1
end

local pushReady: (Sim) -> boolean -- 아래에서 정의 (충격파 밀어내기)
local pushIfClose: (Sim, number, number) -> () -- 아래에서 정의 (충격파 밀어내기)

-- 미션 판정 반영. r = 팀 성공률(0~1). factor = 그 미션의 가속 배율 (연타 미션이면 TapMission.factor, 안 주면 1).
-- 충격파가 가까우면 밀어냄 (Config.Push: sim.pushKm·pushSeconds 에 이번에 벌린 거리·늘린 초, 안 밀었으면 0)
function FlightSim.applyMission(sim: Sim, r: number, factor: number?)
	if r >= Config.Mission.ComboRule - 1e-9 then
		sim.combo = math.min(sim.combo + 1, F.ComboMax)
	else
		sim.combo = 0
	end
	local perfect = if r >= 1 - 1e-9 then F.PerfectMultiplier else 1
	-- 충격파가 가까운지는 이번 미션 가속 전에 봄 (전원 성공 가속만으로 Window 를 넘어 밀어내기를 놓치지 않게)
	local close = r >= Config.Mission.ComboRule - 1e-9 and pushReady(sim)
	local resonance = if sim.t < sim.resonanceUntil then sim.resonanceMultiplier else 1
	local gain = sim.stats.kick * r * (1 + sim.stats.step * sim.combo) * perfect * resonance
	if factor ~= nil then
		gain *= factor
	end
	sim.boost += gain
	sim.pushKm = 0
	sim.pushSeconds = 0
	if close then
		pushIfClose(sim, r, perfect)
	elseif r < Config.Mission.ComboRule - 1e-9 then
		sim.pushStreak = 0
	end
end

-- 한 칸(Dt) 진행. 이 칸에서 미션이 판정되면 missionRate 에 팀 성공률을, 연타 미션이면 missionFactor 에 가속 배율을 넘깁니다.
function FlightSim.step(sim: Sim, missionRate: number?, missionFactor: number?)
	if sim.ended then
		return
	end
	local dt = F.Dt
	sim.vb *= math.exp(FlightSim.rate(sim) * dt)
	if sim.t >= sim.holdUntil then -- 층 돌파 뽑기로 미션이 멈춘 동안은 줄지 않음
		sim.boost *= math.exp(-dt / F.BoostDecayTime)
	end
	if missionRate ~= nil then
		FlightSim.applyMission(sim, missionRate, missionFactor)
	end
	local v = sim.vb * (1 + sim.boost) * turboFactor(sim) * sim.fever
	sim.x += v * dt
	sim.w *= math.exp((F.WaveRate + F.WaveRateGrowth * sim.t) * sim.waveScale * dt)
	sim.s += sim.w * dt
	sim.t += dt
	if sim.x >= sim.routeEnd then
		sim.x = sim.routeEnd
		sim.ended = true
		sim.escaped = true
	elseif sim.s >= sim.x and sim.t > F.WaveGraceTime then
		sim.ended = true
	end
end

-- 앞으로 미션이 없다고 보고, 충격파에 따라잡힐 때까지 남은 시간(초). limit 보다 멀면 limit.
function FlightSim.eta(sim: Sim, limit: number): number
	local c = FlightSim.clone(sim)
	local t0 = c.t
	while not c.ended and c.t - t0 < limit do
		FlightSim.step(c)
	end
	if c.ended and not c.escaped then
		return c.t - t0
	end
	return limit
end

-- ------------------------------------------------------------ 충격파 밀어내기 (Config.Push)
-- 충격파를 자기가 지나온 길을 따라 d 초 전 자리로 되돌림: 속도도 그때 속도로 (가속률은 지금 비행 시각 기준이라 되돌린 뒤에도
-- 그대로 거세짐). 행성 표면(0 km)보다 뒤로는 안 감
local function rewindWave(sim: Sim, d: number)
	if not (d > 0) then
		return
	end
	-- d 초 동안의 평균 가속률 (가속률 = (WaveRate + WaveRateGrowth × t) × 행성 배율 이 시간에 따라 곧게 늘어서 가운데 값이 평균)
	local rate = (F.WaveRate + F.WaveRateGrowth * (sim.t - d / 2)) * sim.waveScale
	local w0 = sim.w
	local back: number
	if rate > 1e-6 then
		sim.w = w0 * math.exp(-rate * d)
		back = w0 * (1 - math.exp(-rate * d)) / rate
	else
		back = w0 * d
	end
	sim.s = math.max(0, sim.s - back)
end

-- 충격파를 d 초 되돌렸을 때의 도달 예상 (limit 까지)
local function etaAfter(sim: Sim, d: number, limit: number): number
	local c = FlightSim.clone(sim)
	rewindWave(c, d)
	return FlightSim.eta(c, limit)
end

-- 도달 예상이 from + gain 초(Config.Push.MaxEta 까지)가 되도록 충격파를 되돌림. 실제로 늘어난 초를 돌려줌.
-- 되돌리는 시간을 넓혀 가며 찾은 뒤 좁혀서 맞춤 (도달 예상 계산 한 번 = 비행 계산 최대 600칸, 모두 해서 많아야 열몇 번)
function FlightSim.pushWave(sim: Sim, from: number, gain: number): number
	local P = Config.Push
	local limit = P.MaxEta
	local target = math.min(from + gain, limit)
	local lo, elo = 0, FlightSim.eta(sim, limit)
	if elo >= target then
		return elo - from
	end
	local hi = math.max(gain, 0.5)
	local ehi = etaAfter(sim, hi, limit)
	while ehi < target and hi < P.MaxRewind do
		lo, elo = hi, ehi
		hi = math.min(hi * 2, P.MaxRewind)
		ehi = etaAfter(sim, hi, limit)
	end
	for _ = 1, 8 do
		if ehi < target or hi - lo <= 0.05 then
			break
		end
		local share = math.clamp((target - elo) / math.max(ehi - elo, 1e-6), 0.1, 0.9)
		local mid = lo + (hi - lo) * share
		local emid = etaAfter(sim, mid, limit)
		if emid >= target then
			hi, ehi = mid, emid
		else
			lo, elo = mid, emid
		end
	end
	rewindWave(sim, hi)
	return math.max(0, ehi - from)
end

-- 미션에 성공(팀 성공률 80% 이상)했을 때: 충격파가 가까이(미션 전 도달 예상 Window 초 이하) 와 있고 이번 비행에 밀어낼 횟수가 남았으면
-- 로켓 기본 속도를 올리고 충격파를 밀어냄 (도달 예상 max(지금, Floor) + 몫). 연속으로 밀어낼수록 더 멀리. perfect = 전원 성공 배율 (아니면 1)
pushReady = function(sim: Sim): boolean
	local P = Config.Push
	if not P.Enabled or sim.pushOff or sim.ended or sim.pushCount >= P.Max then
		return false
	end
	return FlightSim.eta(sim, P.MaxEta) <= P.Window
end

-- pushReady 가 미션 가속 전에 참이었을 때 부름. from = 미션 가속까지 들어간 도달 예상, 여기에 더 벌림
pushIfClose = function(sim: Sim, r: number, perfect: number)
	local P = Config.Push
	local from = FlightSim.eta(sim, P.MaxEta)
	if from >= P.MaxEta - 0.05 then
		return -- 미션 가속만으로 이미 상한까지 벌어짐
	end
	local gain = P.Seconds * r * (1 + P.StreakStep * sim.pushStreak) * perfect
	local waveBefore = sim.s
	sim.vb *= 1 + P.Thrust * r
	-- 거의 닿았으면 Floor 초에서부터 더함 (늘어난 초 = 목표 - 지금)
	sim.pushSeconds = FlightSim.pushWave(sim, from, math.max(from, P.Floor) - from + gain)
	sim.pushKm = math.max(0, waveBefore - sim.s)
	sim.pushCount += 1
	sim.pushStreak += 1
end

-- 구원 연료: 로켓 속도를 충격파 속도까지 끌어올리고 잠깐 같이 가속
function FlightSim.rescue(sim: Sim)
	local R = Config.Rescue
	local need = sim.w * R.Match / ((1 + sim.boost) * turboFactor(sim) * sim.fever)
	if sim.vb < need then
		sim.vb = need
	end
	sim.rescueUntil = sim.t + R.Hold
	sim.rescueExtra = R.Extra
end

-- 부스터 효과를 비행 계산에 넣음. 황금 항로는 보상만, 행성 레이더는 다음 판 행성 슬롯만 바꾸므로 여기서는 하는 일이 없습니다.
-- 효과를 넣을 수 있으면 true (이미 끝난 비행이거나 모르는 Id 면 false)
function FlightSim.applyBooster(sim: Sim, id: string): boolean
	local info = Boosters.get(id)
	if info == nil or sim.ended then
		return false
	end
	if id == "RescueFuel" then
		FlightSim.rescue(sim)
	elseif id == "Turbo" then
		sim.turboUntil = sim.t + info.Seconds
		sim.turboMultiplier = info.Value
	elseif id == "Wormhole" then
		-- 충격파는 그대로 두고 로켓만 앞으로. 탈출 지점(폭발권 밖)을 넘으면 탈출
		sim.x += FlightSim.speed(sim) * info.Seconds
		if sim.x >= sim.routeEnd then
			sim.x = sim.routeEnd
			sim.ended = true
			sim.escaped = true
		end
	elseif id == "Resonance" then
		sim.resonanceUntil = sim.t + info.Seconds
		sim.resonanceMultiplier = info.Value
	end
	return true
end

-- 미션 없이 끝까지 진행 (부스터를 안 썼을 때의 거리 계산용)
function FlightSim.runToEnd(sim: Sim)
	local guard = 0
	local maxSteps = Config.Phase.FlightMax / F.Dt
	while not sim.ended and guard < maxSteps do
		FlightSim.step(sim)
		guard += 1
	end
end

-- 미션 성공률이 계속 missionRate 라고 보고 처음부터 끝까지 계산. 거리(km)와 시간(초)을 돌려줌.
-- fever 를 주면 첫 미션 판정부터 그 속도 배율로 봄 (부품 피버의 평균, Fever.expected). 안 주면 피버 없음.
-- tapFactor 를 주면 연타 미션(TapMission.isTap(번호, tapMode))의 가속에 그 배율을 곱함 (TapMission.expected). 안 주면 연타 없음.
-- rules 를 주면 그 행성 규칙으로 날림 (FlightSim.new). 안 주면 기본 규칙.
function FlightSim.predict(
	totals: Totals,
	captainBonus: number,
	missionRate: number,
	fever: number?,
	tapFactor: number?,
	tapMode: string?,
	rules: PlanetRules.Rules?
): (number, number)
	local sim = FlightSim.new(totals, captainBonus, rules)
	local nextMission = Config.Mission.FirstAt
	local index = 0
	while not sim.ended and sim.t < Config.Phase.FlightMax do
		if sim.t >= nextMission then
			index += 1
			if fever ~= nil then
				FlightSim.setFever(sim, fever)
			end
			local factor: number? = nil
			if tapFactor ~= nil and TapMission.isTap(index, tapMode) then
				factor = tapFactor
			end
			FlightSim.step(sim, missionRate, factor)
			nextMission += Config.Mission.Interval
		else
			FlightSim.step(sim)
		end
	end
	return sim.x, sim.t
end

return FlightSim
