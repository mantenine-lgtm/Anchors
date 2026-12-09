--!strict
-- 주말 이벤트 (Nick 12-09, 수치는 Config.WeekendEvent): 금요일 저녁부터 일요일 24시까지(한국 시각), 판이 시작할 때 서버에 사람이
-- 다 차 있으면(25명) 그 판 코인·부품 경험치 2배. Roblox 기능을 쓰지 않는 순수 계산이라 서버·화면·검사기가 같은 식을 씁니다.
-- 시각은 모두 유닉스 시각(초, UTC 기준: 서버 os.time() / Workspace:GetServerTimeNow()). 요일·시각은 한국 시각으로 바꿔서 셈.

local Config = require(script.Parent.Config)

local E = Config.WeekendEvent

local WeekendEvent = {}

local DAY = 86400
local WEEK = 7 * DAY

-- 한 주 안의 자리(초): 월요일 0시 = 0. day 는 월 1 ~ 일 7, hour 는 0 ~ 24 (24 = 다음 날 0시)
local function weekPoint(day: number, hour: number): number
	return (day - 1) * DAY + hour * 3600
end

-- epoch 의 한국 시각이 월요일 0시에서 몇 초 지났는지 (0 이상 WEEK 미만). 1970-01-01 은 목요일(월요일에서 3일째)
function WeekendEvent.weekSeconds(epoch: number): number
	local localTime = epoch + E.UtcOffsetHours * 3600
	return (localTime + 3 * DAY) % WEEK
end

-- 이벤트 시간인지와 그 경계 시각 (유닉스 시각): 이벤트 중이면 끝나는 시각, 아니면 다음에 시작하는 시각.
-- 시작이 끝보다 늦은 요일이면(예: 일요일 → 화요일) 주 끝을 넘어가는 구간으로 봄. 꺼져 있거나 길이가 0 이면 (false, 0)
function WeekendEvent.window(epoch: number): (boolean, number)
	local valid = type(epoch) == "number" and epoch == epoch -- NaN 은 자기 자신과 같지 않음
	if not E.Enabled or not valid then
		return false, 0
	end
	local startAt = weekPoint(E.StartDay, E.StartHour)
	local length = (weekPoint(E.EndDay, E.EndHour) - startAt) % WEEK
	if length <= 0 then
		return false, 0
	end
	local into = (WeekendEvent.weekSeconds(epoch) - startAt) % WEEK
	if into < length then
		return true, epoch + (length - into)
	end
	return false, epoch + (WEEK - into)
end

-- '서버가 다 참'으로 보는 사람 수: Config 의 FullPlayers. 서버 최대 인원(Players.MaxPlayers)이 그보다 적게 설정돼 있으면 그 최대 인원
-- (최대 인원을 모르거나 2 보다 작으면 FullPlayers 그대로: 혼자 하는 Studio 시험이 늘 '다 참'이 되지 않게)
function WeekendEvent.need(maxPlayers: number?): number
	local full = math.max(1, math.floor(E.FullPlayers))
	if type(maxPlayers) == "number" and maxPlayers == maxPlayers and maxPlayers >= 2 then
		full = math.min(full, math.floor(maxPlayers))
	end
	return full
end

-- 시험 방식 Id 가 맞으면 그 Id, 아니면 기본 ("auto" | "window" | "double" | "off")
function WeekendEvent.mode(id: any): string
	for _, mode in ipairs(E.Modes) do
		if mode.Id == id then
			return mode.Id
		end
	end
	return E.Default
end

function WeekendEvent.modeName(id: any): string
	local mode = WeekendEvent.mode(id)
	for _, info in ipairs(E.Modes) do
		if info.Id == mode then
			return info.Name
		end
	end
	return mode
end

-- 지금 이벤트 시간으로 볼지와 경계 시각 (시험 방식 반영: '이벤트 시간'·'2배 판'은 늘 켜짐(경계 0), '끄기'는 늘 꺼짐)
function WeekendEvent.active(epoch: number, mode: string?): (boolean, number)
	local m = WeekendEvent.mode(mode)
	if m == "off" then
		return false, 0
	elseif m == "window" or m == "double" then
		return true, 0
	end
	return WeekendEvent.window(epoch)
end

-- 판이 시작할 때 정하는 이번 판 배율: 이벤트 시간이고 사람 humans 명이 need 명 이상이면 Multiplier, 아니면 1
function WeekendEvent.boost(epoch: number, humans: number, maxPlayers: number?, mode: string?): number
	local m = WeekendEvent.mode(mode)
	local multiplier = math.max(1, E.Multiplier)
	if m == "double" then
		return multiplier
	end
	local on = WeekendEvent.active(epoch, m)
	if on and type(humans) == "number" and humans >= WeekendEvent.need(maxPlayers) then
		return multiplier
	end
	return 1
end

return WeekendEvent
