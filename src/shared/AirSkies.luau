--!strict
-- 대기권 하늘 그림 표 (Nick 12-09 "대기권 돌파 때 배경 하늘이 너무 밋밋함, 다양한 이미지들로 각 거리마다 대기권 배경이
-- 서서히 자연스럽게 바뀌게", "행성별로 이미지가 달라야함").
-- 행성(Planets.luau 의 Id)마다 대기권 4단계(Config.Route 스테이지 1~4) 하늘 상자(Sky) 그림:
--   1 붕괴하는 고향 행성(0~3 km) · 2 폭풍 구름층(3~10) · 3 화산재 하늘(10~30) · 4 오로라 하늘(30~100)
-- 그림 한 벌 = GPT 앱으로 그린 하늘 그림 한 장(왼쪽·오른쪽 끝이 이어지게 그린 것)을 docs/sky/make_faces.py 가
-- 하늘 상자 여섯 면으로 나눈 것 (Bk·Ft·Lf·Rt 옆면, Up 천장, Dn 바닥). 그림 한 장이 반 바퀴(180도)이고 같은 그림을
-- 한 번 더 이어 한 바퀴가 됩니다. 그래서 Ft 와 Bk, Lf 와 Rt 는 같은 그림(Id)이고 올린 그림은 하늘마다 4장
-- (옆 2 + 천장 + 바닥, 옆 512x512 · 천장·바닥 256x256). 천장·바닥은 그림 위·아래 끝 빛깔을 이어 칠함.
-- 그림에는 해를 그리지 않았고, 그림 하늘인 동안 엔진 해·달·별은 숨깁니다 (client/PlanetMood.luau).
-- Id 가 하나라도 비어 있으면 그 단계는 예전 하늘(맵의 하늘 그림) 그대로입니다. 씌우고 바꾸는 것은 client/AirSky.luau.

local AirSkies = {}

export type Faces = { Bk: string, Dn: string, Ft: string, Lf: string, Rt: string, Up: string }

local STAGES = 4
local FACE_NAMES = { "Bk", "Dn", "Ft", "Lf", "Rt", "Up" }

local function empty(): Faces
	return { Bk = "", Dn = "", Ft = "", Lf = "", Rt = "", Up = "" }
end

-- 행성 Id -> 단계 1~4 그림 (Roblox 에 올린 뒤 docs/sky/ids.json 에서 옮겨 적음)
local SKIES: { [string]: { Faces } } = {
	lava = { empty(), empty(), empty(), empty() },
	ice = { empty(), empty(), empty(), empty() },
	jungle = { empty(), empty(), empty(), empty() },
	desert = { empty(), empty(), empty(), empty() },
	crystal = { empty(), empty(), empty(), empty() },
	ocean = { empty(), empty(), empty(), empty() },
}

local function complete(faces: Faces): boolean
	for _, name in ipairs(FACE_NAMES) do
		local id = (faces :: any)[name]
		if type(id) ~= "string" or id == "" then
			return false
		end
	end
	return true
end

-- 그림 하늘이 있는 단계 수 (스테이지 1부터 이만큼. 그 뒤는 우주라 예전 하늘)
function AirSkies.stages(): number
	return STAGES
end

-- 하늘 상자 면 이름 (Sky 의 Skybox<이름> 속성)
function AirSkies.faceNames(): { string }
	return FACE_NAMES
end

-- 행성 planetId 의 단계 stage 하늘 그림. 없거나 다 채워지지 않았으면 nil (예전 하늘)
function AirSkies.get(planetId: string, stage: number): Faces?
	local list = SKIES[planetId]
	if list == nil or stage < 1 or stage > STAGES then
		return nil
	end
	local faces = list[stage]
	if faces == nil or not complete(faces) then
		return nil
	end
	return faces
end

-- 검사용
AirSkies._internal = {
	skies = SKIES,
}

return AirSkies
