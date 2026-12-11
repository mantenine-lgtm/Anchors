--!strict
-- 우주 풍경 표 (Nick 12-05): 대기권(100 km)을 벗어난 뒤 창밖에 무엇이 보이는지를 거리(km)로 정합니다.
--  · 구역: 거리마다 빛깔(선실·선체에 닿는 빛, 별빛 줄기 색)과 떠내려가는 물체가 다름
--  · 큰 천체: 정해진 거리에서 나타나 커지며 지나감 (정거장, 오로라, 혜성, 달, 고리 행성)
--  · 안정권: 폭발권 밖(이번 판 탈출 지점, 행성 규칙 EscapeKm)에 다가가는 구간. 위에서 빛의 막이 내려오고 빛깔이 새벽빛으로 바뀜.
--    탈출하면 그 막을 뚫고 올라온 것이라, 막은 발아래 빛의 바다가 되고 새벽별이 뜸
-- 값은 숫자뿐입니다 (색은 0~255 { R, G, B }). 그리는 것은 client/Cosmos.luau, 하늘빛·별빛 줄기 색은 client/Backdrop.luau.
-- 방위(도)는 카메라에서 본 방향: 0 = +Z 외창(고향 행성이 보이는 쪽), 180 = -Z 외창(바깥 시점 카메라가 비추는 쪽), 90 = +X.
-- 높이각(도)은 위가 +. 선실 가운데에서 외창으로 보이는 범위는 방위 ±40, 높이각 -9 ~ +36 쯤입니다.
-- 하늘의 것(성운·은하·별·큰 천체)은 아주 멀리 있는 것이라 카메라를 따라다니므로, 선실 어디에 서 있든 바깥 시점이든 같은 방향에 보입니다.
-- 바깥 시점 카메라는 방위 212 쪽의 로켓을 비추므로(좌우 161~263), 하늘의 것은 로켓이 있는 방위 203~222 를 비켜 둡니다.

local Config = require(script.Parent.Config)

local SpaceZones = {}

export type Rgb = { number }

-- 구역의 빛깔. Outdoor = 바깥(선체)에 닿는 빛, Ambient = 선실 안의 빛, Streak = 별빛 줄기 색, Color = 먼 곳이 흐려지는 색.
-- 바깥이 아주 어두우므로 Ambient 는 가장 밝은 색 성분이 40 이 되게 (Backdrop 의 우주 하늘과 같은 규칙)
export type Tint = { Brightness: number, Ambient: Rgb, Outdoor: Rgb, Color: Rgb, Streak: Rgb }

-- Drift = 그 구역에서 떠내려가는 물체 종류 (Cosmos 의 DRIFT_KINDS), Count = 한 번에 떠 있는 개수 (Config.Space.Drifters 이하)
export type Zone = { Id: string, StartKm: number, Tint: Tint, Drift: string, Count: number }

-- 큰 천체가 지나가는 길: U = 그 천체 구간(FromKm~ToKm)의 진행(0~1, 로그 눈금), Az·El = 방위·높이각(도),
-- Size = 보이는 크기(각반지름, 도. 혜성은 머리 크기)
export type Key = { U: number, Az: number, El: number, Size: number }
-- FadeIn·FadeOut = 진행의 이 비율 동안 서서히 나타나고 사라짐 (0 이면 그쪽은 흐려지지 않음. 구간 끝을 지나도 마지막 자리에 남음)
export type Body = { Id: string, FromKm: number, ToKm: number, FadeIn: number, FadeOut: number, Path: { Key } }

local ZONES: { Zone } = {
	{ -- 궤도 고철 지대: 부서진 선체 조각과 패널이 떠내려감
		Id = "junk", StartKm = 100, Drift = "junk", Count = 12,
		Tint = { Brightness = 0.7, Ambient = { 26, 27, 40 }, Outdoor = { 36, 38, 56 }, Color = { 20, 22, 40 }, Streak = { 215, 235, 255 } },
	},
	{ -- 버려진 궤도 정거장 곁을 지남
		Id = "station", StartKm = 400, Drift = "sat", Count = 8,
		Tint = { Brightness = 0.7, Ambient = { 24, 29, 40 }, Outdoor = { 34, 42, 58 }, Color = { 18, 24, 42 }, Streak = { 205, 238, 255 } },
	},
	{ -- 빛의 띠: 초록·보랏빛 오로라 장막 사이를 지남
		Id = "aurora", StartKm = 2000, Drift = "mote", Count = 10,
		Tint = { Brightness = 0.7, Ambient = { 24, 40, 37 }, Outdoor = { 32, 54, 50 }, Color = { 16, 34, 34 }, Streak = { 190, 255, 225 } },
	},
	{ -- 얼음 조각 지대: 얼음 파편이 반짝이고 혜성이 가로지름
		Id = "ice", StartKm = 10000, Drift = "ice", Count = 12,
		Tint = { Brightness = 0.7, Ambient = { 23, 30, 40 }, Outdoor = { 36, 46, 62 }, Color = { 18, 26, 44 }, Streak = { 200, 232, 255 } },
	},
	{ -- 달 가는 길: 달이 점점 커짐
		Id = "moonway", StartKm = 36000, Drift = "rock", Count = 5,
		Tint = { Brightness = 0.75, Ambient = { 30, 30, 40 }, Outdoor = { 44, 44, 58 }, Color = { 22, 22, 38 }, Streak = { 232, 232, 255 } },
	},
	{ -- 달을 스쳐 지나감: 달빛으로 조금 밝아짐
		Id = "moon", StartKm = 180000, Drift = "rock", Count = 7,
		Tint = { Brightness = 0.85, Ambient = { 34, 33, 40 }, Outdoor = { 54, 52, 64 }, Color = { 26, 24, 38 }, Streak = { 242, 238, 250 } },
	},
	{ -- 소행성대: 바위가 많이 떠내려가고 고리 행성이 나타남
		Id = "belt", StartKm = 400000, Drift = "rock", Count = 16,
		Tint = { Brightness = 0.7, Ambient = { 31, 25, 40 }, Outdoor = { 48, 38, 62 }, Color = { 26, 18, 40 }, Streak = { 236, 214, 255 } },
	},
	{ -- 깊은 우주: 빛나는 수정 파편
		Id = "deep", StartKm = 600000, Drift = "shard", Count = 12,
		Tint = { Brightness = 0.7, Ambient = { 36, 25, 40 }, Outdoor = { 54, 38, 60 }, Color = { 30, 16, 38 }, Streak = { 255, 214, 244 } },
	},
}

-- 안정권의 빛깔 (새벽빛): 다가갈수록 구역 빛깔에서 이쪽으로 섞임. 선실은 바깥의 38% 쯤
local SAFE_TINT: Tint = {
	Brightness = 1.1, Ambient = { 43, 49, 50 }, Outdoor = { 112, 128, 132 }, Color = { 40, 70, 80 }, Streak = { 255, 240, 200 },
}
local SAFE_DRIFT = "light" -- 안정권에서 떠다니는 빛 알갱이: 진입 정도만큼 늘어 구역 물체 자리를 차지함
local SAFE_DRIFT_COUNT = 14 -- 탈출 지점에서의 개수 (Config.Space.Drifters 이하)

local BODIES: { Body } = {
	{ -- 버려진 궤도 정거장 (-Z 쪽, 바깥 시점에서는 로켓 오른쪽): 위에서 나타나 커지며 아래로 지나감
		Id = "station", FromKm = 400, ToKm = 2000, FadeIn = 0.1, FadeOut = 0.12,
		Path = {
			{ U = 0, Az = 190, El = 31, Size = 2.5 },
			{ U = 0.5, Az = 187, El = 14, Size = 7 },
			{ U = 1, Az = 182, El = -14, Size = 5.5 },
		},
	},
	{ -- 오로라 장막 (양쪽 외창 위): Az 는 쓰지 않음. El = 빛살 아래 끝의 높이각: 위에서 내려와 창 가운데 높이를 지나 사라짐. Size = 높이 배율
		Id = "aurora", FromKm = 2000, ToKm = 10000, FadeIn = 0.12, FadeOut = 0.15,
		Path = {
			{ U = 0, Az = 0, El = 26, Size = 0.8 },
			{ U = 0.6, Az = 0, El = 13, Size = 1 },
			{ U = 1, Az = 0, El = 1, Size = 1.1 },
		},
	},
	{ -- 혜성 (+Z 쪽, 고향 행성 위): 긴 꼬리를 끌며 창을 가로지름
		Id = "comet", FromKm = 10000, ToKm = 36000, FadeIn = 0.1, FadeOut = 0.1,
		Path = {
			{ U = 0, Az = -30, El = 34, Size = 1 },
			{ U = 0.5, Az = -4, El = 25, Size = 1.25 },
			{ U = 1, Az = 26, El = 13, Size = 1 },
		},
	},
	{ -- 달 (-Z 쪽): 작은 점에서 점점 커지다가 창을 가득 채우며 아래로 스쳐 지나감
		Id = "moon", FromKm = 36000, ToKm = 420000, FadeIn = 0.06, FadeOut = 0.05,
		Path = {
			{ U = 0, Az = 186, El = 30, Size = 1 },
			{ U = 0.35, Az = 185, El = 26, Size = 2.6 },
			{ U = 0.65, Az = 183, El = 20, Size = 6.5 },
			{ U = 0.88, Az = 180, El = 9, Size = 15 },
			{ U = 0.96, Az = 176, El = -4, Size = 19 },
			{ U = 1, Az = 172, El = -24, Size = 16 },
		},
	},
	{ -- 고리 행성 (+Z 쪽 위): 태양계에 들어서며 나타나 폭발권 밖까지 계속 커짐
		Id = "giant", FromKm = 400000, ToKm = 1000000, FadeIn = 0.1, FadeOut = 0,
		Path = {
			{ U = 0, Az = 24, El = 30, Size = 2 },
			{ U = 0.45, Az = 23, El = 23, Size = 6.5 },
			{ U = 0.75, Az = 21, El = 17, Size = 10 },
			{ U = 1, Az = 18, El = 11, Size = 12 },
		},
	},
}

local START_KM: number = Config.Route.Chapters[1].EndKm

local function smooth(x: number): number
	local t = math.clamp(x, 0, 1)
	return t * t * (3 - 2 * t)
end

function SpaceZones.zones(): { Zone }
	return ZONES
end

function SpaceZones.bodies(): { Body }
	return BODIES
end

function SpaceZones.body(id: string): Body
	for _, body in ipairs(BODIES) do
		if body.Id == id then
			return body
		end
	end
	error("SpaceZones: 없는 천체 " .. tostring(id))
end

function SpaceZones.safeTint(): Tint
	return SAFE_TINT
end

-- 우주 풍경이 시작되는 거리 (대기권 끝)
function SpaceZones.startKm(): number
	return START_KM
end

-- 우주 배경이 보이는 정도(0~1): 대기권 끝에서 Config.Space.FadeKm 만큼 가는 동안 서서히 나타남.
-- seconds = 대기권 끝을 넘은 뒤 흐른 시간(초, 화면이 셈). 주면 늦어도 Config.Space.FadeSeconds 안에 다 나타남
-- (Nick 12-12 "대기권 끝쪽에서 계속 멈춰있는것같이 됨": 로켓이 느려져 대기권 끝 근처에 머물러도 우주로 바뀌게)
function SpaceZones.shown(km: number, seconds: number?): number
	if km < START_KM then
		return 0
	end
	local byKm = smooth((km - START_KM) / Config.Space.FadeKm)
	if seconds ~= nil and seconds > 0 then
		return math.max(byKm, smooth(seconds / Config.Space.FadeSeconds))
	end
	return byKm
end

-- 거리(km)가 속한 구역 번호 (1부터). 아직 대기권 안이면 0
function SpaceZones.zoneIndex(km: number): number
	if km < START_KM then
		return 0
	end
	local index = 1
	for i, zone in ipairs(ZONES) do
		if km >= zone.StartKm then
			index = i
		end
	end
	return index
end

function SpaceZones.zone(index: number): Zone
	return ZONES[math.clamp(index, 1, #ZONES)]
end

-- 안정권 진입 정도(0~1). escapeKm = 이번 판 탈출 지점(폭발권 밖).
-- 탈출 지점까지의 거리 가운데 Config.Space.SafeEnterRatio 를 지나면서 0 에서 오르기 시작해, 탈출 지점에서 1
function SpaceZones.safety(km: number, escapeKm: number): number
	if escapeKm <= 0 then
		return 0
	end
	local enter = Config.Space.SafeEnterRatio
	return math.clamp((km / escapeKm - enter) / (1 - enter), 0, 1)
end

-- 안정권 빛깔이 섞이는 정도(0~1): 진입 정도를 부드럽게 (처음과 끝이 천천히)
function SpaceZones.safeGlow(km: number, escapeKm: number): number
	return smooth(SpaceZones.safety(km, escapeKm))
end

-- 빛의 막(안정권 경계)의 높이(스터드): 진입이 시작될 때 Config.Space.VeilFarY 에서 내려오기 시작해,
-- 탈출 지점에 닿는 순간 선실 천장 바로 위(VeilNearY). 막 가장자리는 진입이 시작될 때부터 외창 위쪽에 걸쳐 보이고 점점 아래로 넓어짐.
-- (막은 여러 겹이고 이 값은 맨 아래 겹의 높이)
function SpaceZones.veilY(safety: number): number
	local S = Config.Space
	return S.VeilFarY + (S.VeilNearY - S.VeilFarY) * math.clamp(safety, 0, 1)
end

-- 그 거리에서 떠내려가는 물체: 구역 물체의 종류와 개수, 그리고 안정권 빛 알갱이 개수.
-- 안정권에 들어서면 빛 알갱이가 진입 정도만큼 늘고(탈출 지점에서 SAFE_DRIFT_COUNT 개), 구역 물체는 남은 칸만큼만 뜸
function SpaceZones.drift(km: number, escapeKm: number): (string, number, number)
	local index = SpaceZones.zoneIndex(km)
	if index == 0 then
		return "", 0, 0
	end
	local zone = ZONES[index]
	local lights = math.floor(SAFE_DRIFT_COUNT * SpaceZones.safety(km, escapeKm) + 0.5)
	return zone.Drift, math.min(zone.Count, Config.Space.Drifters - lights), lights
end

-- 물체 칸(1부터)마다 그 거리에서 무엇이 뜨는지: 앞 칸부터 빛 알갱이, 그다음 구역 물체, 남는 칸은 쉼("")
function SpaceZones.driftKind(slot: number, km: number, escapeKm: number): string
	local kind, count, lights = SpaceZones.drift(km, escapeKm)
	if slot <= lights then
		return SAFE_DRIFT
	elseif slot <= lights + count then
		return kind
	end
	return ""
end

-- 큰 천체의 지금 모습: 보이는 정도(0~1), 방위(도), 높이각(도), 크기.
-- 보이는 정도가 0 이면 나머지 값은 구간 처음(또는 끝)의 값
function SpaceZones.pose(body: Body, km: number): (number, number, number, number)
	local path = body.Path
	local first = path[1]
	if km <= body.FromKm then
		return 0, first.Az, first.El, first.Size
	end
	local u = math.log(km / body.FromKm) / math.log(body.ToKm / body.FromKm)
	local last = path[#path]
	if u >= 1 then
		return if body.FadeOut > 0 then 0 else 1, last.Az, last.El, last.Size
	end
	local fade = 1
	if body.FadeIn > 0 then
		fade = math.min(fade, u / body.FadeIn)
	end
	if body.FadeOut > 0 then
		fade = math.min(fade, (1 - u) / body.FadeOut)
	end
	for i = 2, #path do
		local a, b = path[i - 1], path[i]
		if u <= b.U then
			local t = (u - a.U) / math.max(b.U - a.U, 1e-9)
			return fade, a.Az + (b.Az - a.Az) * t, a.El + (b.El - a.El) * t, a.Size + (b.Size - a.Size) * t
		end
	end
	return fade, last.Az, last.El, last.Size
end

return SpaceZones
