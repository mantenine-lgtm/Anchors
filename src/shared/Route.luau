--!strict
-- 루트: 거리(km)가 어느 스테이지·챕터인지 알려 줍니다.

local Config = require(script.Parent.Config)

local Route = {}

export type Stage = { Name: string, EndKm: number, Chapter: number }

local stages = Config.Route.Stages
local chapters = Config.Route.Chapters

function Route.stageCount(): number
	return #stages
end

-- 거리(km)가 속한 스테이지 번호 (1부터). 루트 끝을 넘으면 마지막 스테이지.
function Route.stageIndex(km: number): number
	for i, stage in ipairs(stages) do
		if km < stage.EndKm then
			return i
		end
	end
	return #stages
end

function Route.stage(index: number): Stage
	local i = math.clamp(index, 1, #stages)
	return stages[i]
end

-- 정산에 적는 도착 지점 이름. 루트 끝에 닿아 탈출했으면 마지막 스테이지 이름 대신 '폭발권 밖'.
function Route.arrivalName(km: number, escaped: boolean): string
	if escaped then
		return Config.Route.EscapeName
	end
	return Route.stage(Route.stageIndex(km)).Name
end

function Route.stageStartKm(index: number): number
	if index <= 1 then
		return 0
	end
	return Route.stage(index - 1).EndKm
end

-- 챕터 번호 (1 대기권, 2 지구 궤도, 3 달, 4 태양계)
function Route.chapterIndex(km: number): number
	for i, chapter in ipairs(chapters) do
		if km < chapter.EndKm then
			return i
		end
	end
	return #chapters
end

function Route.chapterName(index: number): string
	local i = math.clamp(index, 1, #chapters)
	return chapters[i].Name
end

-- 대기권(첫 챕터)이 끝나는 거리(km). 여기를 넘으면 '대기권 돌파'
function Route.atmosphereEndKm(): number
	return chapters[1].EndKm
end

-- 대기권 마찰로 달아오르는 정도(0~1). 빠를수록 세지고, 대기권 끝에 가까워지면 공기가 옅어져 줄다가
-- 대기권을 벗어나면 0. speedKmPerSecond 는 km/s.
function Route.heat(km: number, speedKmPerSecond: number): number
	local A = Config.Atmosphere
	local endKm = chapters[1].EndKm
	if km >= endKm then
		return 0
	end
	local metersPerSecond = speedKmPerSecond * 1000
	local fast = math.clamp((metersPerSecond - A.HeatStartSpeed) / (A.HeatFullSpeed - A.HeatStartSpeed), 0, 1)
	local air = math.clamp((endKm - km) / (endKm - A.ThinAirKm), 0, 1)
	return fast * air
end

-- 스테이지 번호, 그 스테이지 안에서의 진행(0~1), 다음 스테이지까지 남은 km.
-- routeEnd = 이번 판 탈출 지점(폭발권 밖, 행성 규칙 EscapeKm. 안 주면 Config.Flight.RouteEnd): 그 스테이지가 탈출 지점 너머에서
-- 끝나면 탈출 지점까지, 마지막 스테이지는 탈출 지점이 더 멀면 거기까지 (폭발권 밖이 마지막 도착 지점)
function Route.progress(km: number, routeEnd: number?): (number, number, number)
	if routeEnd ~= nil and km >= routeEnd then
		-- 이미 탈출함: 탈출 지점에서 끝나는 스테이지 (탈출 지점이 스테이지 경계여도 다음 스테이지로 넘기지 않음)
		for i, stage in ipairs(stages) do
			if routeEnd <= stage.EndKm then
				return i, 1, 0
			end
		end
		return #stages, 1, 0
	end
	local index = Route.stageIndex(km)
	local startKm = Route.stageStartKm(index)
	local endKm = Route.stage(index).EndKm
	if routeEnd ~= nil and routeEnd > startKm then
		endKm = if index >= #stages then math.max(endKm, routeEnd) else math.min(endKm, routeEnd)
	end
	local span = math.max(endKm - startKm, 1e-9)
	local fraction = math.clamp((km - startKm) / span, 0, 1)
	return index, fraction, math.max(endKm - km, 0)
end

-- 전광판 추격 화면의 가로 위치: 0 (출발) ~ 1 (루트 끝 = 폭발권 밖). 로그 눈금이라 초반 스테이지도 보임.
-- LOG_REF_KM(50 m)보다 짧은 거리는 거의 고른 눈금이라, 발사 직후부터 로켓이 움직여 보입니다.
-- routeEnd = 이번 판 탈출 지점 (행성 규칙 EscapeKm, 안 주면 Config.Flight.RouteEnd): 탈출하는 순간 결승선에 닿음
local LOG_REF_KM = 0.05
function Route.logPosition(km: number, routeEnd: number?): number
	local finish = if routeEnd ~= nil and routeEnd > 0 then routeEnd else Config.Flight.RouteEnd
	local total = math.log10(1 + finish / LOG_REF_KM)
	return math.clamp(math.log10(1 + math.max(km, 0) / LOG_REF_KM) / total, 0, 1)
end

return Route
