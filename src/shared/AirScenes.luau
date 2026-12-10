--!strict
-- 대기권 풍경 표 (Nick 12-10 "하늘 더 다양하게 구성할것, 대기 움직이는건 오브젝트들을 스튜디오상에서 넣어서 자연스럽게 구성").
-- 대기권(스테이지 1~4, 100 km까지)에서 하늘 그림(AirSkies) 앞에 흐르는 움직이는 물체를 행성·단계마다 정합니다:
--   1 붕괴하는 고향 행성(0~3 km) · 2 폭풍 구름층(3~10) · 3 화산재 하늘(10~30) · 4 오로라 하늘(30~100)
--  · 구름: 종류(뭉게구름 puff, 탑구름 tower, 폭풍 구름 둑 bank, 연기 기둥 plume, 새털구름 wisp)와 개수
--  · 부스러기: 그 행성의 것이 구름 사이로 떨어져 지나감 (무거운 것: 용암 돌·얼음 조각·나뭇잎·사암·수정·물방울,
--    가벼운 것: 불티·눈송이·포자·모래알·수정 가루·물보라)
--  · 번개(폭풍 구름층): 폭풍 구름 속이 번쩍이고 번개 줄기가 내려침 (치는 때와 소리는 client/Backdrop.luau)
--  · 오로라(오로라 하늘): 창 위쪽에 일렁이는 빛 장막
--  · 색: 그 행성·단계 하늘 그림에서 뽑은 색 (Top 구름의 밝은 쪽, Shade 어두운 쪽, Glow 번개·빛나는 것)
-- 값은 숫자뿐입니다 (색은 0~255 { R, G, B }). 만들고 움직이는 것은 client/AirScene.luau, 크기·빠르기는 Config.AirScene.
-- 행성 Id 는 Planets.luau 와 같고, 목록에 없는 Id 는 DEFAULT (흰 구름).

local AirScenes = {}

export type Rgb = { number }
-- Kind = 종류 이름, Count = 한 번에 떠 있는 개수
export type Layer = { Kind: string, Count: number }
export type Scene = {
	Clouds: { Layer }, -- 합계는 Config.AirScene.MaxClouds 이하
	Debris: { Layer }, -- 합계는 Config.AirScene.MaxDebris 이하
	Lightning: boolean,
	Aurora: number, -- 오로라 장막의 진하기 (0 = 없음, 1 = 가장 진함)
	Top: Rgb,
	Shade: Rgb,
	Glow: Rgb,
}
-- Aurora = 오로라 장막 색 (장막마다 앞의 두 색·뒤의 두 색이 번갈아 섞임)
export type Planet = { Aurora: { Rgb }, Stages: { Scene } }

local STAGES = 4
local CLOUD_KINDS = { "puff", "tower", "bank", "plume", "wisp" }
local DEBRIS_KINDS = {
	"cinder", "ember", -- 용암: 식은 용암 돌(속이 빨갛게 빛남), 불티
	"icicle", "flake", -- 얼음: 얼음 조각, 눈송이
	"leaf", "spore", -- 정글: 큰 나뭇잎, 빛나는 포자
	"sandrock", "grit", -- 사막: 사암 덩이, 모래알
	"shard", "glint", -- 수정: 수정 조각, 수정 가루
	"drop", "spray", -- 바다: 물방울, 물보라
	"chunk", "mote", -- 그 밖의 행성: 돌 조각, 먼지
}

local function layer(kind: string, count: number): Layer
	return { Kind = kind, Count = count }
end

local SCENES: { [string]: Planet } = {
	-- 용암: 붉은 하늘에 연기 기둥이 솟고 식은 용암 돌이 떨어짐. 폭풍 구름은 검붉고, 재 하늘에는 불티
	lava = {
		Aurora = { { 255, 96, 60 }, { 255, 176, 72 }, { 255, 72, 132 } },
		Stages = {
			{
				Clouds = { layer("plume", 6), layer("puff", 3) }, Debris = { layer("cinder", 5) }, Lightning = false, Aurora = 0,
				Top = { 236, 160, 140 }, Shade = { 150, 40, 44 }, Glow = { 255, 150, 90 },
			},
			{
				Clouds = { layer("bank", 9), layer("tower", 3) }, Debris = { layer("cinder", 2), layer("ember", 3) }, Lightning = true, Aurora = 0,
				Top = { 190, 70, 66 }, Shade = { 64, 16, 29 }, Glow = { 255, 190, 150 },
			},
			{
				Clouds = { layer("plume", 8), layer("bank", 2) }, Debris = { layer("ember", 8) }, Lightning = false, Aurora = 0,
				Top = { 128, 52, 52 }, Shade = { 44, 14, 22 }, Glow = { 255, 140, 70 },
			},
			{
				Clouds = { layer("wisp", 7) }, Debris = { layer("ember", 3) }, Lightning = false, Aurora = 0.8,
				Top = { 244, 172, 166 }, Shade = { 188, 82, 92 }, Glow = { 255, 130, 110 },
			},
		},
	},
	-- 얼음: 맑고 찬 하늘에 흰 구름과 얼음 조각. 폭풍은 짙푸르고, 높이 올라가면 눈송이와 진한 오로라
	ice = {
		Aurora = { { 90, 255, 190 }, { 70, 220, 255 }, { 150, 140, 255 } },
		Stages = {
			{
				Clouds = { layer("puff", 7), layer("wisp", 3) }, Debris = { layer("icicle", 4) }, Lightning = false, Aurora = 0,
				Top = { 222, 236, 252 }, Shade = { 104, 164, 234 }, Glow = { 200, 235, 255 },
			},
			{
				Clouds = { layer("bank", 8), layer("tower", 4) }, Debris = { layer("flake", 5) }, Lightning = true, Aurora = 0,
				Top = { 126, 196, 232 }, Shade = { 30, 54, 116 }, Glow = { 215, 246, 255 },
			},
			{
				Clouds = { layer("puff", 6), layer("plume", 2), layer("wisp", 2) }, Debris = { layer("flake", 8) }, Lightning = false, Aurora = 0.35,
				Top = { 96, 140, 190 }, Shade = { 24, 46, 92 }, Glow = { 170, 220, 250 },
			},
			{
				Clouds = { layer("wisp", 8) }, Debris = { layer("icicle", 2), layer("flake", 3) }, Lightning = false, Aurora = 1,
				Top = { 190, 246, 240 }, Shade = { 110, 190, 234 }, Glow = { 130, 246, 230 },
			},
		},
	},
	-- 정글: 노을빛 뭉게구름 사이로 큰 나뭇잎이 날림. 폭풍은 짙은 풀빛에 분홍 번개, 그 위로 빛나는 포자
	jungle = {
		Aurora = { { 120, 255, 110 }, { 255, 230, 90 }, { 80, 230, 200 } },
		Stages = {
			{
				Clouds = { layer("puff", 8), layer("tower", 2) }, Debris = { layer("leaf", 6) }, Lightning = false, Aurora = 0,
				Top = { 252, 226, 180 }, Shade = { 150, 170, 84 }, Glow = { 255, 214, 150 },
			},
			{
				Clouds = { layer("tower", 6), layer("bank", 6) }, Debris = { layer("leaf", 3) }, Lightning = true, Aurora = 0,
				Top = { 182, 160, 100 }, Shade = { 36, 72, 46 }, Glow = { 255, 170, 200 },
			},
			{
				Clouds = { layer("plume", 4), layer("puff", 5) }, Debris = { layer("spore", 8) }, Lightning = false, Aurora = 0,
				Top = { 120, 128, 70 }, Shade = { 18, 38, 24 }, Glow = { 230, 220, 120 },
			},
			{
				Clouds = { layer("wisp", 7) }, Debris = { layer("spore", 4) }, Lightning = false, Aurora = 0.9,
				Top = { 214, 224, 190 }, Shade = { 120, 170, 130 }, Glow = { 190, 240, 150 },
			},
		},
	},
	-- 사막: 뿌연 모래 먼지 구름과 사암 덩이. 폭풍은 마른번개가 치는 모래 폭풍, 그 위는 붉은 먼지 기둥
	desert = {
		Aurora = { { 255, 150, 70 }, { 255, 90, 110 }, { 255, 210, 120 } },
		Stages = {
			{
				Clouds = { layer("puff", 4), layer("wisp", 4) }, Debris = { layer("sandrock", 5) }, Lightning = false, Aurora = 0,
				Top = { 254, 220, 190 }, Shade = { 240, 150, 104 }, Glow = { 255, 210, 160 },
			},
			{
				Clouds = { layer("bank", 10), layer("plume", 2) }, Debris = { layer("sandrock", 2), layer("grit", 4) }, Lightning = true, Aurora = 0,
				Top = { 246, 156, 116 }, Shade = { 140, 62, 60 }, Glow = { 255, 224, 180 },
			},
			{
				Clouds = { layer("plume", 7), layer("wisp", 3) }, Debris = { layer("grit", 7) }, Lightning = false, Aurora = 0,
				Top = { 156, 80, 64 }, Shade = { 66, 26, 26 }, Glow = { 240, 160, 120 },
			},
			{
				Clouds = { layer("wisp", 8) }, Debris = { layer("grit", 2) }, Lightning = false, Aurora = 0.7,
				Top = { 240, 200, 188 }, Shade = { 196, 124, 134 }, Glow = { 240, 170, 140 },
			},
		},
	},
	-- 수정: 보랏빛 구름 사이로 수정 조각이 반짝이며 떨어짐. 폭풍은 자줏빛 번개, 그 위는 수정 가루
	crystal = {
		Aurora = { { 190, 110, 255 }, { 255, 120, 220 }, { 110, 210, 255 } },
		Stages = {
			{
				Clouds = { layer("puff", 6), layer("wisp", 2) }, Debris = { layer("shard", 7) }, Lightning = false, Aurora = 0,
				Top = { 210, 190, 242 }, Shade = { 124, 60, 194 }, Glow = { 200, 160, 250 },
			},
			{
				Clouds = { layer("bank", 8), layer("tower", 4) }, Debris = { layer("shard", 4) }, Lightning = true, Aurora = 0,
				Top = { 160, 90, 210 }, Shade = { 42, 16, 92 }, Glow = { 240, 180, 255 },
			},
			{
				Clouds = { layer("plume", 4), layer("puff", 4) }, Debris = { layer("glint", 8) }, Lightning = false, Aurora = 0.3,
				Top = { 110, 60, 160 }, Shade = { 26, 14, 64 }, Glow = { 210, 150, 250 },
			},
			{
				Clouds = { layer("wisp", 7) }, Debris = { layer("shard", 3), layer("glint", 3) }, Lightning = false, Aurora = 1,
				Top = { 210, 204, 246 }, Shade = { 160, 118, 228 }, Glow = { 180, 170, 250 },
			},
		},
	},
	-- 바다: 흰 뭉게구름이 많은 맑은 하늘. 폭풍은 비구름 탑과 굵은 물방울, 그 위는 물보라
	ocean = {
		Aurora = { { 70, 255, 210 }, { 60, 170, 255 }, { 150, 255, 240 } },
		Stages = {
			{
				Clouds = { layer("puff", 10) }, Debris = { layer("spray", 4) }, Lightning = false, Aurora = 0,
				Top = { 240, 246, 252 }, Shade = { 110, 196, 246 }, Glow = { 230, 244, 255 },
			},
			{
				Clouds = { layer("tower", 6), layer("bank", 6) }, Debris = { layer("drop", 7) }, Lightning = true, Aurora = 0,
				Top = { 100, 214, 244 }, Shade = { 12, 92, 160 }, Glow = { 215, 248, 255 },
			},
			{
				Clouds = { layer("puff", 7), layer("wisp", 3) }, Debris = { layer("spray", 6) }, Lightning = false, Aurora = 0,
				Top = { 60, 150, 190 }, Shade = { 8, 40, 84 }, Glow = { 180, 240, 255 },
			},
			{
				Clouds = { layer("wisp", 8) }, Debris = { layer("drop", 2) }, Lightning = false, Aurora = 0.9,
				Top = { 228, 246, 252 }, Shade = { 104, 206, 246 }, Glow = { 215, 244, 255 },
			},
		},
	},
}

-- 목록에 없는 행성: 흰 구름과 돌 조각 (색은 예전 비행 하늘빛에 맞춤)
local DEFAULT: Planet = {
	Aurora = { { 90, 255, 170 }, { 70, 220, 255 }, { 170, 120, 255 } },
	Stages = {
		{
			Clouds = { layer("puff", 7) }, Debris = { layer("chunk", 4) }, Lightning = false, Aurora = 0,
			Top = { 236, 226, 214 }, Shade = { 170, 130, 110 }, Glow = { 255, 230, 200 },
		},
		{
			Clouds = { layer("bank", 8), layer("tower", 4) }, Debris = { layer("mote", 3) }, Lightning = true, Aurora = 0,
			Top = { 120, 128, 150 }, Shade = { 44, 48, 66 }, Glow = { 225, 235, 255 },
		},
		{
			Clouds = { layer("plume", 7) }, Debris = { layer("mote", 6) }, Lightning = false, Aurora = 0,
			Top = { 150, 96, 80 }, Shade = { 60, 30, 28 }, Glow = { 255, 180, 120 },
		},
		{
			Clouds = { layer("wisp", 7) }, Debris = { layer("mote", 2) }, Lightning = false, Aurora = 0.8,
			Top = { 200, 240, 230 }, Shade = { 110, 180, 190 }, Glow = { 200, 255, 230 },
		},
	},
}

-- 대기권 풍경이 있는 단계 수 (스테이지 1부터 이만큼. 그 뒤는 우주 풍경 Cosmos)
function AirScenes.stages(): number
	return STAGES
end

function AirScenes.cloudKinds(): { string }
	return CLOUD_KINDS
end

function AirScenes.debrisKinds(): { string }
	return DEBRIS_KINDS
end

-- 행성 planetId 의 오로라 색과 단계별 풍경 (없는 Id 는 DEFAULT)
function AirScenes.planet(planetId: string): Planet
	return SCENES[planetId] or DEFAULT
end

-- 행성 planetId 의 단계 stage 풍경. 대기권 밖 단계면 nil
function AirScenes.get(planetId: string, stage: number): Scene?
	if stage < 1 or stage > STAGES then
		return nil
	end
	return AirScenes.planet(planetId).Stages[stage]
end

-- 겹(종류·개수 목록)에서 칸 번호 slot (1부터)의 종류. 개수를 넘는 칸은 "" (그 칸은 쉼)
function AirScenes.kindAt(layers: { Layer }, slot: number): string
	local last = 0
	for _, entry in ipairs(layers) do
		last += entry.Count
		if slot <= last then
			return entry.Kind
		end
	end
	return ""
end

function AirScenes.total(layers: { Layer }): number
	local sum = 0
	for _, entry in ipairs(layers) do
		sum += entry.Count
	end
	return sum
end

-- 검사용
AirScenes._internal = {
	scenes = SCENES,
	default = DEFAULT,
}

return AirScenes
