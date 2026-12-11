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
-- 그림은 게임 주인 계정에 올린 96장 (Nick 12-10 "이대로 적용 (512 크기)"). 12-11 행성을 반지름 3000 으로 키우며
-- (client/Planet.luau) 그림 지평선을 단계 1~4 에서 4·6·9·12도 내려 편 그림으로 다시 올림 (Nick "4도로 하자",
-- make_faces.py --dip). Id 는 docs/sky/ids.json 에 적고
-- docs/sky/fill_ids.py 가 아래 표로 옮깁니다 (손으로 옮겨 적지 않음).
-- 표에 없는 행성이거나 Id 가 하나라도 비어 있으면 그 단계는 예전 하늘(맵의 하늘 그림) 그대로입니다. 씌우고 바꾸는 것은 client/AirSky.luau.
-- 대기권 밖(스테이지 5부터)은 모든 행성이 같은 우주 하늘 (아래 SPACE, AirSkies.space).

local AirSkies = {}

export type Faces = { Bk: string, Dn: string, Ft: string, Lf: string, Rt: string, Up: string }

local STAGES = 4
local FACE_NAMES = { "Bk", "Dn", "Ft", "Lf", "Rt", "Up" }

-- 올린 그림 한 벌(옆 A · 옆 B · 천장 · 바닥의 그림 Id) -> 여섯 면. 옆 A 는 앞·뒤(Ft·Bk), 옆 B 는 왼쪽·오른쪽(Lf·Rt) 면
local function faces(sideA: string, sideB: string, up: string, dn: string): Faces
	local a, b = "rbxassetid://" .. sideA, "rbxassetid://" .. sideB
	return { Bk = a, Dn = "rbxassetid://" .. dn, Ft = a, Lf = b, Rt = b, Up = "rbxassetid://" .. up }
end

-- 행성 Id -> 단계 1~4 그림 (faces 의 인자 = 옆 A, 옆 B, 천장, 바닥)
-- BEGIN SKIES (docs/sky/fill_ids.py 가 이 사이를 다시 씀)
local SKIES: { [string]: { Faces } } = {
	lava = {
		faces("120508415783115", "72519465006398", "109686656884879", "83722066826033"),
		faces("121933535049506", "73202582285796", "133718829668459", "88504251263017"),
		faces("111969083632304", "85365042657358", "105554667359583", "95711880874527"),
		faces("126836722941121", "116875464676757", "75827240004641", "71440147859487"),
	},
	ice = {
		faces("122359006896164", "123945919068804", "71105284177832", "139386966097029"),
		faces("118139703657023", "76311732892996", "86357882584490", "134429386353445"),
		faces("76043357498667", "131080717236012", "84142318737023", "80648866931098"),
		faces("92381648552508", "138999454102279", "116227439291464", "139465898316545"),
	},
	jungle = {
		faces("136022173597081", "78468951756640", "74419792520314", "83833045318286"),
		faces("113003729485177", "92653258569653", "117961912741870", "82666310815930"),
		faces("130486560863352", "139937334885669", "94841031515749", "74311997948256"),
		faces("109468723476023", "81318649589801", "110117423054115", "120133796044987"),
	},
	desert = {
		faces("101304623254853", "100375333040869", "117071737681771", "119000050216022"),
		faces("138546992371031", "130380804672595", "110826184587496", "129670824397127"),
		faces("97083016215407", "134611892651679", "94060810656407", "104029324039124"),
		faces("119646273183421", "128961322131830", "120402894875216", "112599375433547"),
	},
	crystal = {
		faces("89443060055766", "111690757182201", "116810327373679", "132170829622245"),
		faces("83647382389600", "82286047548914", "98784206170814", "91343235038488"),
		faces("74173275460262", "72112752912575", "94904289529098", "103942699974972"),
		faces("71288746589986", "97239030559925", "100617726386863", "103745172974938"),
	},
	ocean = {
		faces("107293653599361", "111202599462747", "110767127470307", "118759171044321"),
		faces("72796595150339", "108619547523190", "110411314933678", "140330829725264"),
		faces("87793426909505", "99330122216198", "140174111514673", "72318853763400"),
		faces("139418511041979", "118890252717677", "115789335793135", "128066850956071"),
	},
}
-- END SKIES

local function complete(faces: Faces): boolean
	for _, name in ipairs(FACE_NAMES) do
		local id = (faces :: any)[name]
		if type(id) ~= "string" or id == "" then
			return false
		end
	end
	return true
end

-- 우주 하늘 (Nick 12-12 "배경도 우주배경으로 서서히 바뀌어야함", "배경 이미지도 필요하면 만들어줘"): 대기권 끝(스테이지 5)부터
-- 모든 행성이 같은 우주 하늘 상자 그림. 짙은 남색 바탕·기울어진 은하수 띠·자홍·청록·보라·주황 성운·별 (네온 은하 톤).
-- 하늘 방향마다 계산해 그린 그림이라 여섯 면이 모두 다르고 이음매 없이 이어짐 (docs/sky/space/make_space.py, 면마다 512x512).
-- Id 는 docs/sky/space/ids.json 과 같아야 함. 대기권 그림 → 우주 그림은 client/AirSky.luau 가 덮개로 Config.AirSky.SpaceFadeSeconds 동안 서서히
local SPACE: Faces = {
	Bk = "rbxassetid://97628140701823",
	Dn = "rbxassetid://122455834980998",
	Ft = "rbxassetid://122983178884810",
	Lf = "rbxassetid://73763942375736",
	Rt = "rbxassetid://102930774156072",
	Up = "rbxassetid://122398339841595",
}

-- 대기권 밖(스테이지 STAGES + 1 부터) 우주 하늘 그림. 다 채워지지 않았으면 nil (예전 하늘)
function AirSkies.space(): Faces?
	if not complete(SPACE) then
		return nil
	end
	return SPACE
end

-- 그림 하늘이 있는 대기권 단계 수 (스테이지 1부터 이만큼. 그 뒤는 우주 하늘 AirSkies.space)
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
	space = SPACE,
}

return AirSkies
