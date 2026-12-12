-- 판 진행: 참여 확인 → 빌드 → 카운트다운 → 비행 → 정산 을 계속 반복합니다.
-- 거리·속도·충격파는 숫자로만 계산하고(FlightSim), 결과를 RoundState 속성으로 클라이언트에 알립니다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AirLayers = require(Shared:WaitForChild("AirLayers"))
local Boosters = require(Shared:WaitForChild("Boosters"))
local Config = require(Shared:WaitForChild("Config"))
local Fever = require(Shared:WaitForChild("Fever"))
local FlightSim = require(Shared:WaitForChild("FlightSim"))
local Leveling = require(Shared:WaitForChild("Leveling"))
local Missions = require(Shared:WaitForChild("Missions"))
local Net = require(Shared:WaitForChild("Net"))
local Parts = require(Shared:WaitForChild("Parts"))
local PlanetRules = require(Shared:WaitForChild("PlanetRules"))
local Planets = require(Shared:WaitForChild("Planets"))
local Route = require(Shared:WaitForChild("Route"))
local Scoring = require(Shared:WaitForChild("Scoring"))
local TapMission = require(Shared:WaitForChild("TapMission"))
local Traits = require(Shared:WaitForChild("Traits"))
local WeekendEvent = require(Shared:WaitForChild("WeekendEvent"))

local Analytics = require(script.Parent.Analytics)
local Assembly = require(script.Parent.Assembly)
local Bots = require(script.Parent.Bots)
local GachaService = require(script.Parent.GachaService)
local Metrics = require(script.Parent.Metrics)
local PartProgress = require(script.Parent.PartProgress)
local RarityHalo = require(script.Parent.RarityHalo)
local Seating = require(script.Parent.Seating)
local Shop = require(script.Parent.Shop)
local World = require(script.Parent.World)

local Round = {}

-- 승무원 한 명 (사람 또는 봇)
type Member = {
	id: string,
	name: string,
	userId: number,
	player: Player?,
	isBot: boolean,
	botIndex: number,
	seat: number, -- 승무원 번호 = 탑승 자리 번호 (속성 Seat). 의자는 없지만 조립 그리드·클로즈업·하트가 이 번호로 사람을 알아봄
	isCaptain: boolean,
	loadout: { [string]: number },
	parts: Parts.PartLevels?, -- '각자 부품'일 때 사람의 부품 레어도·레벨 (조립 화면에 보임)
	levels: { [string]: number }, -- 종류별 부품 레벨 (조립이 시작할 때 정해짐. 부품 피버 확률이 레벨에 따라 오름, Fever.levelScale)
	traits: Traits.Equipped?, -- '각자 부품'일 때 사람의 부품 특성 (Config.Traits. 조립이 시작할 때의 모양에서, 그 판 동안 그대로)
	coinTrait: number, -- 수확 특성: 꽂은 수확 부품 값의 합 (발사 때 정해짐). 이 사람의 거리 코인 × (1 + 이 값)
	power: number,
	successes: number,
	attempts: number,
	streak: number,
	bestStreak: number,
	noInput: number, -- 연속 무입력 미션 수
	afk: boolean, -- 자리 비움으로 판정됨 (코인 절반)
	left: boolean, -- 판 도중에 나감
	lastResult: string,
	bonus: number, -- 이번 판에 받은 보너스 코인 합 (미션 보너스 + 부스터 보너스 + 돌파 보너스, 사람만, 정산 때 코인에 더함)
	boostBonus: number, -- 그중 부스터 보너스 (누가 부스터를 쓸 때마다 탄 사람 모두가 받음, Scoring.boosterBonus)
	airBonus: number, -- 그중 대기권 층 돌파 보너스 (로켓이 층을 뚫을 때마다 탄 사람 모두가 받음, Scoring.airBonus)
}

local RADAR_ID = "PlanetRadar" -- 행성 레이더 부스터: 다음 판 행성 슬롯에서 흔한 행성을 뺌 (Config.PlanetSlot.RadarMaxWeight)

local rng = Random.new()
local planetRng = Random.new() -- 행성 고르기 전용 (판 진행에 쓰는 rng 의 순서를 바꾸지 않게)
local feverRng = Random.new() -- 부품 피버 뽑기 전용 (같은 까닭)
local tapRng = Random.new() -- 연타 미션에서 봇이 누르는 빠르기 전용 (같은 까닭)
local state: Folder
local current: any = nil -- 진행 중인 판 (없으면 nil)
local roundNumber = 0
local skipRequested = false
local bestKm = 0
local lastKingUserId = 0
local lastCaptainUserId = 0
local lateGhosts = 0
-- 이번 참여 확인에서 '이번 판은 관전'을 고른 사람 (Join 신호 false). 화면에는 이 버튼이 없고(Nick 12-11 자동 탑승),
-- 디버그·검사가 관전자를 만들 때만 씀. 참여 확인이 시작할 때마다 비움
local sittingOut: { [Player]: boolean } = {}

-- 디버그 패널에서 바꾸는 값
local options = {
	botFillTo = Config.Bots.FillTo,
	botSkill = Config.Bots.Skill,
	gear = Config.Gear.Default,
	fever = Fever.mode(Config.Fever.Default), -- 부품 피버 시험 방식 (보통 / 전부 피버 / 끄기)
	tap = TapMission.mode(Config.Tap.Default), -- 연타 미션 시험 방식 (보통 / 전부 연타 / 끄기)
	planetRules = PlanetRules.mode(Config.PlanetRules.Default), -- 행성마다 다른 규칙 시험 방식 (보통 / 끄기)
	event = WeekendEvent.mode(Config.WeekendEvent.Default), -- 주말 이벤트 시험 방식 (자동 / 이벤트 시간 / 2배 판 / 끄기)
	airGacha = if Config.AirGacha.Default == "off" then "off" else "normal", -- 층 돌파 뽑기 시험 방식 (보통 / 끄기)
}

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function pick(n: number): number
	return rng:NextInteger(1, n)
end

local function getNumber(instance: Instance, name: string): number
	local value = instance:GetAttribute(name)
	if typeof(value) == "number" then
		return value
	end
	return 0
end

local function announce(text: string)
	Net.event("Announce"):FireAllClients(text)
end

local function setPhase(name: string, duration: number)
	state:SetAttribute("PhaseEndsAt", if duration > 0 then now() + duration else 0)
	state:SetAttribute("Phase", name)
end

-- 발사 행성을 바꿈: 종류(Planet)를 먼저, 배치 씨앗(PlanetSeed)을 나중에 씀.
-- 클라이언트는 씨앗이 바뀌면 그때의 종류로 행성을 다시 만듭니다(씨앗이 같으면 모두 같은 행성).
local function setPlanet(planet: Planets.Planet)
	local previous = getNumber(state, "PlanetSeed")
	local seed = planetRng:NextInteger(1, 999999)
	if seed == previous then
		seed = seed % 999999 + 1
	end
	state:SetAttribute("Planet", planet.Id)
	state:SetAttribute("PlanetSeed", seed)
end

local function currentPlanetId(): string
	local id = state:GetAttribute("Planet")
	return if typeof(id) == "string" then id else ""
end

-- 다음 행성 슬롯: 정산을 시작할 때 다음 판 행성을 미리 뽑고, 슬롯이 돌기 시작하는 시각·멈추는 시각을 알림.
-- 화면(PlanetSlot.luau)은 SlotFrom(뺀 행성 = 지금 행성)으로 확률표를 만들고, SlotSeed 로 칸 순서를 섞어
-- 모든 사람이 같은 슬롯을 보다가 SlotStopAt 에 NextPlanet 에서 멈춥니다. 바뀌는 것은 판이 끝날 때(cleanup)입니다.
-- 쓰는 순서: 행성·씨앗을 먼저, 시작 시각(SlotStartAt)을 맨 나중에 (화면은 시작 시각이 오면 나머지를 읽음)
-- 행성 레이더 (Nick 12-10): 이번 비행에 누가 썼으면(radarName = 쓴 사람 이름) 가중치가 Config.PlanetSlot.RadarMaxWeight 이하인
-- 행성만 후보. 화면은 SlotRadar(쓴 사람 이름, 안 썼으면 "")로 같은 확률표를 만들고 이름을 띄움
local function rollNextPlanet(resultsSeconds: number, radarName: string)
	local from = currentPlanetId()
	local maxWeight = if radarName ~= "" then Config.PlanetSlot.RadarMaxWeight else nil
	local planet = Planets.pick(from, planetRng, maxWeight)
	local spin = Config.PlanetSlot.Spin
	local startAfter = math.clamp(Config.PlanetSlot.StartAfter, 0, math.max(0, resultsSeconds - spin - 1))
	local startAt = now() + startAfter
	state:SetAttribute("NextPlanet", planet.Id)
	state:SetAttribute("SlotFrom", from)
	state:SetAttribute("SlotRadar", radarName)
	state:SetAttribute("SlotSeed", planetRng:NextInteger(1, 999999))
	state:SetAttribute("SlotStopAt", startAt + spin)
	state:SetAttribute("SlotStartAt", startAt)
end

local function clearSlot()
	state:SetAttribute("SlotStartAt", 0)
	state:SetAttribute("SlotStopAt", 0)
	state:SetAttribute("NextPlanet", "")
	state:SetAttribute("SlotFrom", "")
	state:SetAttribute("SlotRadar", "")
	state:SetAttribute("SlotSeed", 0)
end

local function consumeSkip(): boolean
	if skipRequested then
		skipRequested = false
		return true
	end
	return false
end

-- seconds 동안 기다림. 디버그 "건너뛰기"가 오면 일찍 끝남.
local function waitPhase(seconds: number)
	local endsAt = now() + seconds
	while now() < endsAt do
		if consumeSkip() then
			state:SetAttribute("PhaseEndsAt", now())
			return
		end
		task.wait(0.1)
	end
end

local function resetFlightState()
	state:SetAttribute("T", 0)
	state:SetAttribute("Km", 0)
	state:SetAttribute("Speed", 0)
	state:SetAttribute("WaveKm", 0)
	state:SetAttribute("WaveSpeed", 0)
	state:SetAttribute("Boost", 0)
	state:SetAttribute("Combo", 0)
	state:SetAttribute("LastRate", -1)
	state:SetAttribute("MissionCount", 0)
	state:SetAttribute("Eta", Config.Crisis.EtaLimit)
	state:SetAttribute("Crisis", false)
	state:SetAttribute("Stage", 1)
	state:SetAttribute("HotTime", 0)
	state:SetAttribute("FuelTime", 0)
	state:SetAttribute("SailTime", 0)
	state:SetAttribute("RescueUntil", -1)
	state:SetAttribute("ItemUsed", false) -- 이번 비행에 부스터를 하나라도 썼는지
	for _, info in ipairs(Boosters.List) do
		state:SetAttribute(Boosters.usedAttribute(info.Id), false)
		state:SetAttribute(Boosters.byAttribute(info.Id), "")
		state:SetAttribute(Boosters.untilAttribute(info.Id), -1)
		state:SetAttribute(Boosters.extraAttribute(info.Id), 0)
		state:SetAttribute(Boosters.bonusAttribute(info.Id), 0) -- 이 부스터로 탄 사람 모두가 받은 부스터 보너스 (안 썼으면 0)
	end
	state:SetAttribute("GoldenFromKm", -1) -- 황금 항로를 쓴 지점 (안 썼으면 -1)
	state:SetAttribute("Escaped", false)
	state:SetAttribute("CaughtAt", 0) -- 충격파에 잡힌 서버 시각 (잡히지 않았으면 0). 엔딩 연출이 이 시각을 기준으로 돎
	state:SetAttribute("FeverCount", 0) -- 지금 피버 중인 부품 수 (로켓 전체)
	state:SetAttribute("FeverParts", 0) -- 피버를 뽑은 부품 수 (로켓에 꽂힌 부품 전체)
	state:SetAttribute("FeverBonus", 0) -- 부품 피버로 빨라진 비율 (0.13 = 속도 +13%)
	state:SetAttribute("TapId", 0) -- 지금 진행 중인 연타 미션 번호 (없으면 0)
	state:SetAttribute("TapTotal", 0) -- 그 연타 미션의 로켓 전체 연타 합계 (ShowInterval 초마다)
	state:SetAttribute("MissionBonus", 0) -- 이번 비행의 미션 1번 성공 보너스 코인 (비행이 시작할 때 정함)
	state:SetAttribute("BoosterBonus", 0) -- 이번 비행의 부스터 1개 보너스 코인 (탄 사람 한 명마다, 비행이 시작할 때 정함)
	-- 대기권 층 돌파 (Config.AirLayers): 이번 비행에 뚫은 층 수와 층마다의 보너스 코인 (탄 사람 한 명마다, 비행이 시작할 때 정함)
	state:SetAttribute("AirBroken", 0)
	for index = 1, AirLayers.count() do
		state:SetAttribute(AirLayers.bonusAttribute(index), 0)
	end
	state:SetAttribute("MissionPauseUntil", 0) -- 층 돌파 뽑기로 미션이 멈추는 끝 (서버 시각, 멈춤이 없으면 0. Config.AirGacha)
end

local function showOptions()
	state:SetAttribute("OptBotFill", options.botFillTo)
	state:SetAttribute("OptBotSkill", options.botSkill)
	state:SetAttribute("OptGear", options.gear)
	state:SetAttribute("OptFever", options.fever)
	state:SetAttribute("OptTap", options.tap)
	state:SetAttribute("OptPlanetRules", options.planetRules)
	state:SetAttribute("OptEvent", options.event)
end

-- 조립 화면에 쓸 값: 부품 종류별 합계와 이번 판 장비 이름.
-- 긴 글자 하나로 묶지 않고 짧은 속성 여러 개로 보냅니다 (글자 속성은 길이 제한이 있을 수 있음).
local function showBuild(totals: { [string]: number }?, gearName: string)
	for _, info in ipairs(Config.Parts.Types) do
		state:SetAttribute("Total_" .. info.Id, if totals then totals[info.Id] or 0 else 0)
	end
	state:SetAttribute("GearName", gearName)
end

-- ------------------------------------------------------------ 참여 확인
-- 자동 탑승 (Nick 12-11 "서버에 들어와있는 사람들은 자동으로 탑승시키기"): 참여 확인 시간이 끝날 때 서버에 있는 사람은
-- 모두 탑니다 (광장·엘리베이터·탑승 팔 어디에 있든, 시작 화면을 아직 안 넘겼어도). 탑승 버튼을 누르거나 해치로 걸어 들어온
-- 사람은 Joined = true ('먼저 탐')이고, 모두 먼저 타면 JoinAllReady 초만 더 기다림. 취소 버튼은 없음.
-- 판 도중(조립부터)에 들어온 사람은 그 판은 선실에서 관전하고, 다음 판부터 자동으로 탐 (onPlayerAdded)
local function runJoin(): { Player }
	while true do
		for _, player in ipairs(Players:GetPlayers()) do
			player:SetAttribute("Joined", false)
		end
		Analytics.roundBegin() -- 분석: 판 진행 깔때기의 새 세션 + 서버에 있는 모두 '탑승 대기'
		table.clear(sittingOut)
		state:SetAttribute("JoinedCount", 0)
		state:SetAttribute("PlayerCount", #Players:GetPlayers())
		local endsAt = now() + Config.Phase.Join
		setPhase("Join", Config.Phase.Join)
		local shortened = false
		local skipped = false
		while now() < endsAt do
			if consumeSkip() then
				skipped = true
				break
			end
			local players = Players:GetPlayers()
			local joined = 0
			for _, player in ipairs(players) do
				if player:GetAttribute("Joined") == true then
					joined += 1
				end
			end
			state:SetAttribute("JoinedCount", joined)
			state:SetAttribute("PlayerCount", #players)
			if not shortened and #players > 0 and joined == #players and endsAt - now() > Config.Phase.JoinAllReady then
				-- 모두 탔으면 오래 기다리지 않음
				shortened = true
				endsAt = now() + Config.Phase.JoinAllReady
				state:SetAttribute("PhaseEndsAt", endsAt)
			end
			task.wait(0.1)
		end
		-- 서버에 있는 사람 모두 (관전을 고른 사람은 빼되, 그 뒤에 해치로 걸어 들어왔으면 태움)
		local list: { Player } = {}
		for _, player in ipairs(Players:GetPlayers()) do
			if skipped or player:GetAttribute("Joined") == true or not sittingOut[player] then
				table.insert(list, player)
			end
		end
		if #list > 0 then
			return list
		end
		if #Players:GetPlayers() > 0 then
			announce("아무도 타지 않아 다시 기다립니다")
		end
	end
end

-- ------------------------------------------------------------ 빌드
-- 장비 묶음이 '각자 부품'(Own)이면 사람은 조립이 시작할 때의 자기 부품 레어도·레벨로, 봇과 다른 묶음은 묶음 장비로
local function newMember(id: string, name: string, player: Player?, botIndex: number): Member
	local parts: Parts.PartLevels? = nil
	local traits: Traits.Equipped? = nil
	local loadout
	if player and Parts.preset(options.gear).Own then
		local own = PartProgress.parts(player.UserId)
		parts = own
		-- 부품 특성 (Config.Traits): 지금 고른 모양의 특성. 추진은 여기서 파워에 들어가고 나머지는 꽂은 부품만 그때그때
		traits = PartProgress.traits(own)
		loadout = Parts.ownLoadout(own, traits)
	else
		loadout = Parts.loadout(options.gear)
	end
	-- 종류별 부품 레벨: 자기 부품이면 그 레벨(없는 종류는 Lv1, Parts.ownLoadout 과 같음), 아니면 장비 묶음 레벨
	local levels: { [string]: number } = {}
	local gearLevel = Parts.preset(options.gear).Level
	for _, info in ipairs(Config.Parts.Types) do
		local part = parts and parts[info.Id]
		levels[info.Id] = if parts then (if part then part.level else 1) else gearLevel
	end
	return {
		id = id,
		name = name,
		userId = if player then player.UserId else 0,
		player = player,
		isBot = player == nil,
		botIndex = botIndex,
		seat = 0,
		isCaptain = false,
		loadout = loadout,
		parts = parts,
		levels = levels,
		traits = traits,
		coinTrait = 0,
		power = Parts.loadoutPower(loadout),
		successes = 0,
		attempts = 0,
		streak = 0,
		bestStreak = 0,
		noInput = 0,
		afk = false,
		left = false,
		lastResult = "none",
		bonus = 0,
		boostBonus = 0,
		airBonus = 0,
	}
end

-- 선장: 지난 판 미션왕. 2판 연속은 안 되고, 기록이 없으면 무작위. 봇은 선장이 되지 않음.
local function pickCaptain(crew: { Member }): Member?
	local humans: { Member } = {}
	for _, member in ipairs(crew) do
		if not member.isBot then
			table.insert(humans, member)
		end
	end
	if #humans == 0 then
		return nil
	end
	local candidates: { Member } = {}
	for _, member in ipairs(humans) do
		if member.userId ~= lastCaptainUserId then
			table.insert(candidates, member)
		end
	end
	if #candidates == 0 then
		candidates = humans -- 혼자면 계속 선장
	end
	for _, member in ipairs(candidates) do
		if member.userId == lastKingUserId then
			return member
		end
	end
	return candidates[pick(#candidates)]
end

-- 이번 판 행성 규칙 (Config.PlanetRules, PlanetRules.luau): 조립이 시작할 때의 발사 행성으로 정하고 정산이 끝날 때까지 그대로.
-- RoundState 의 RulesPlanet 에 그 행성 Id 를 적어 화면(코인 연출·전광판·위쪽 제목)도 같은 규칙을 씀 (규칙 '끄기'면 빈 글자 = 기본 규칙).
-- 규칙 숫자는 화면에 보여 주지 않음 (Nick 11-29)
local function lockRules(round: any)
	round.planetId = currentPlanetId()
	local id = PlanetRules.activeId(round.planetId, options.planetRules)
	round.rulesId = id
	round.rules = PlanetRules.get(id)
	state:SetAttribute("RulesPlanet", id)
end

-- 서버 최대 인원 (Roblox 장소 설정 Server Size. 못 읽으면 nil)
local function maxPlayers(): number?
	local ok, value = pcall(function()
		return Players.MaxPlayers
	end)
	return if ok and typeof(value) == "number" then value else nil
end

-- 주말 이벤트 (Nick 12-09, Config.WeekendEvent): 이벤트 시간인지(EventOn), 끝나는 시각(EventEndsAt, 유닉스 시각. 모르면 0),
-- '다 참' 사람 수(EventNeed)를 RoundState 에 알림. 화면(client/EventBanner)은 이 값과 서버의 사람 수로 안내를 띄움
local function updateEvent()
	local on, edge = WeekendEvent.active(os.time(), options.event)
	state:SetAttribute("EventNeed", WeekendEvent.need(maxPlayers()))
	state:SetAttribute("EventEndsAt", if on then edge else 0)
	state:SetAttribute("EventOn", on)
end

-- 이번 판 주말 이벤트 배율: 판이 시작할 때(조립 시작) 이벤트 시간이고 서버에 사람(봇 제외)이 다 차 있으면 Config.WeekendEvent.Multiplier.
-- 정산까지 그대로 (나가도 그대로, 도중에 다 차도 다음 판부터). RoundState 의 EventBoost (판이 없으면 1)로 화면도 같은 값을 씀
local function lockEvent(round: any)
	updateEvent()
	round.eventBoost = WeekendEvent.boost(os.time(), #Players:GetPlayers(), maxPlayers(), options.event)
	state:SetAttribute("EventBoost", round.eventBoost)
end

-- 이번 판 코인 배율: 행성 규칙의 코인 배율 × 주말 이벤트 배율 (화면의 이번 비행 코인도 같은 값으로 셈: CoinFx)
local function roundCoinScale(round: any): number
	return round.rules.Coins * round.eventBoost
end

-- 조립 중 수치: 꽂힌 부품만으로 종류별 합계와 예상 거리를 계산해 알림 (기획서 '장착 연출': 꽂으면 예상 거리가 오름).
-- 꽂힌 부품이 바뀌었을 때만, RecalcInterval 보다 자주는 하지 않음 (force 면 바로).
local function refreshAssembly(round: any, force: boolean)
	local session = round.assembly
	if not force and (not session.dirty or now() - round.lastRecalc < Config.Build.RecalcInterval) then
		return
	end
	session.dirty = false
	round.lastRecalc = now()
	local totals = Parts.totals(Assembly.loadouts(session))
	round.totals = totals
	local rate = Config.Rewards.ExpectedRate
	round.expectedTap = TapMission.expected(#round.crew, options.tap) -- 연타 미션 평균 배율 (승무원 × 한 사람 평균 횟수)
	local rules = round.rules
	-- 부품 피버 평균은 꽂힌 부품들의 레벨로 (레벨이 높을수록 피버가 잘 걸림)
	local levels: { number } = {}
	for _, member: Member in ipairs(round.crew) do
		for _, info in ipairs(Config.Parts.Types) do
			if Assembly.hasPart(session, member, info.Id) then
				table.insert(levels, member.levels[info.Id])
			end
		end
	end
	round.expectedKm = FlightSim.predict(totals, 0, rate, Fever.expected(rate, options.fever, rules.Fever, levels), round.expectedTap, options.tap, rules)
	state:SetAttribute("ExpectedKm", round.expectedKm)
	showBuild(totals :: any, round.gearName)
end

-- 조립 시간: 사람은 조립 화면에서(PlacePart), 봇은 시간을 두고 하나씩 꽂음. 탄 사람이 모두 다 꽂으면 BuildAllPlaced 초만
-- 더 기다리고(그동안 남은 봇 부품도 서둘러 꽂음), 시간이 끝나면 못 꽂은 부품을 빈 칸에 자동으로 꽂습니다.
local function runAssembly(round: any)
	local session = round.assembly
	local endsAt = now() + Config.Phase.Build
	local hurried = false
	while now() < endsAt do
		if consumeSkip() then
			state:SetAttribute("PhaseEndsAt", now())
			break
		end
		Assembly.runBots(session, now())
		if not hurried and Assembly.allHumansDone(session) then
			hurried = true
			if endsAt - now() > Config.Phase.BuildAllPlaced then
				endsAt = now() + Config.Phase.BuildAllPlaced
				state:SetAttribute("PhaseEndsAt", endsAt)
			end
			Assembly.hurryBots(session, now(), endsAt - Config.Build.BotHurryMargin)
		end
		refreshAssembly(round, false)
		task.wait(0.1)
	end
	for member, count in pairs(Assembly.finish(session)) do
		local player = member.player
		if player and player.Parent == Players then
			Net.event("Announce"):FireClient(player, "못 꽂은 부품 %d개를 빈 칸에 자동으로 꽂았습니다", count) -- 틀 + 값 (화면이 번역)
		end
	end
	refreshAssembly(round, true)
end

local function runBuild(joined: { Player }): any
	local crew: { Member } = {}
	local byPlayer: { [Player]: Member } = {}
	for _, player in ipairs(joined) do
		if player.Parent == Players then
			local member = newMember("p" .. tostring(player.UserId), player.DisplayName, player, 0)
			table.insert(crew, member)
			byPlayer[player] = member
			player:SetAttribute("Afk", false) -- 자리 비움(코인 절반)은 판마다 새로 판정
		end
	end
	if #crew == 0 then
		return nil
	end
	roundNumber += 1
	local botCount = math.max(0, options.botFillTo - #crew)
	for i = 1, botCount do
		table.insert(crew, newMember("b" .. tostring(i), Bots.name(i), nil, i))
	end

	-- 탑승 자리(= 승무원 번호 member.seat): 선장은 선실 가운데, 나머지는 가운데에서 가까운 자리부터 (사람 먼저, 그다음 봇).
	-- 탑승한 뒤로는 선실 안을 자유롭게 걸어다닙니다(의자 없음).
	local captain = pickCaptain(crew)
	local order = World.buildSpots(#crew)
	local nextSeat = 1
	if captain then
		captain.isCaptain = true
		captain.seat = order[1]
		nextSeat = 2
	end
	for _, member in ipairs(crew) do
		if member ~= captain then
			member.seat = order[nextSeat]
			nextSeat += 1
		end
	end

	Bots.clear()
	for _, member in ipairs(crew) do
		local player = member.player
		if player then
			Seating.board(player, member.seat, member.isCaptain)
			Analytics.roundStep(player, "Boarded")
			Analytics.onboard(player, "Boarded")
		else
			Bots.place(member.botIndex, member.seat)
		end
	end
	-- 타지 않은 사람은 유령으로 선실에서 관전
	lateGhosts = 0
	for _, player in ipairs(Players:GetPlayers()) do
		if not byPlayer[player] then
			lateGhosts += 1
			Seating.ghost(player, lateGhosts)
		end
	end

	-- 부품 조립: 종류마다 그리드를 열고, 꽂힌 부품만으로 합계와 예상 거리를 셈 (처음에는 아무것도 안 꽂힘)
	local preset = Parts.preset(options.gear)
	local assembly = Assembly.begin(state, roundNumber, crew, preset.Rarity, preset.Level, rng, now())

	state:SetAttribute("Round", roundNumber)
	state:SetAttribute("CrewCount", #crew)
	state:SetAttribute("CaptainUserId", if captain then captain.userId else 0)
	state:SetAttribute("CaptainName", if captain then captain.name else "")
	state:SetAttribute("CaptainSeat", if captain then captain.seat else 0)
	state:SetAttribute("BestKm", bestKm)
	resetFlightState()

	local round = {
		number = roundNumber,
		crew = crew,
		byPlayer = byPlayer,
		captain = captain,
		totals = nil, -- 조립이 끝나면 꽂힌 부품 전체의 종류별 합계 (refreshAssembly)
		expectedKm = 0,
		assembly = assembly,
		gearName = preset.Name,
		lastRecalc = 0,
		launchPress = nil,
		launchQuality = "auto",
		captainBonus = 0,
		sim = nil,
		mission = nil,
		items = {}, -- 이번 비행에 쓴 부스터 (쓴 순서)
		used = {}, -- 부스터 Id -> 쓴 기록 (종류마다 한 번)
		lastItem = nil, -- 감사 버튼이 가리키는 마지막 부스터
		goldenFromKm = nil, -- 황금 항로를 쓴 지점 (km)
		missionCount = 0,
		missionBonus = 0, -- 미션 1번 성공에 받는 코인 (비행이 시작할 때 예상 거리로 정함, Scoring.missionBonus)
		boosterBonus = 0, -- 부스터 1개를 쓸 때마다 탄 사람 모두가 받는 코인 (비행이 시작할 때 예상 거리로 정함, Scoring.boosterBonus)
		airBonus = {}, -- 대기권 층마다 뚫을 때 탄 사람 모두가 받는 코인 (비행이 시작할 때 예상 거리로 정함, Scoring.airBonus)
		airBroken = 0, -- 이번 비행에 뚫은 층 수 (Config.AirLayers)
		airGachaUntil = 0, -- 층 돌파 뽑기로 미션이 멈추는 끝 (서버 시각, Config.AirGacha)
		pauseUntil = -1, -- 같은 끝 (비행 시각): 이때까지 미션을 띄우지도 판정하지도 않음
		expectedTap = 1, -- 연타 미션 평균 배율 (refreshAssembly). 디버그 빨리 감기 때 건너뛴 연타 미션에 씀
		planetId = "", -- 이번 판 발사 행성 Id (lockRules)
		rulesId = "", -- 이번 판 규칙을 정한 행성 Id (lockRules. 규칙 '끄기'면 빈 글자)
		rules = PlanetRules.default(), -- 이번 판 행성 규칙 (lockRules)
		eventBoost = 1, -- 이번 판 주말 이벤트 배율 (lockEvent. 이벤트가 아니면 1): 코인·부품 경험치에 곱함
		rateSum = 0,
		humanAttempts = 0,
		humanSuccesses = 0,
		ticketsUsed = 0,
		ended = false,
		fastForward = false, -- 디버그: 위기 구간 직전으로 건너뛰기
	}
	lockRules(round)
	lockEvent(round)
	refreshAssembly(round, true)
	current = round
	setPhase("Build", Config.Phase.Build)
	runAssembly(round)
	return round
end

-- 분석: 이번 판에 탄 사람 중 아직 서버에 있는 사람마다 (봇 빼고)
local function eachRider(round: any, fn: (Player) -> ())
	for _, member: Member in ipairs(round.crew) do
		local player = member.player
		if player and not member.left and player.Parent == Players then
			fn(player)
		end
	end
end

-- ------------------------------------------------------------ 카운트다운
local function runCountdown(round: any)
	eachRider(round, function(player: Player)
		Analytics.roundStep(player, "Countdown")
	end)
	local launchAt = now() + Config.Phase.Countdown
	state:SetAttribute("LaunchAt", launchAt)
	setPhase("Countdown", Config.Phase.Countdown)
	while true do
		if round.launchPress ~= nil then
			break
		end
		if now() >= launchAt + Config.Captain.AutoDelay then
			break
		end
		if consumeSkip() then
			break
		end
		RunService.Heartbeat:Wait()
	end
	local quality = "auto"
	local bonus = 0
	local press = round.launchPress
	if press ~= nil then
		local diff = math.abs(press - launchAt)
		if diff <= Config.Captain.PerfectWindow then
			quality = "perfect"
			bonus = Config.Captain.PerfectBonus
		elseif diff <= Config.Captain.GoodWindow then
			quality = "good"
			bonus = Config.Captain.GoodBonus
		elseif press < launchAt then
			quality = "early"
		else
			quality = "late"
		end
	end
	round.launchQuality = quality
	round.captainBonus = bonus
end

-- ------------------------------------------------------------ 비행
local function syncFlight(round: any)
	local sim = round.sim
	state:SetAttribute("T", sim.t)
	state:SetAttribute("Km", sim.x)
	state:SetAttribute("Speed", FlightSim.speed(sim))
	state:SetAttribute("WaveKm", sim.s)
	state:SetAttribute("WaveSpeed", sim.w)
	state:SetAttribute("Boost", sim.boost)
	state:SetAttribute("Stage", Route.stageIndex(sim.x))
	-- 부스터마다 지금까지 늘린 거리 (그 부스터 하나만 안 쓴 비행과의 차이). 화면의 코인 연출이 부스터로 더 번 코인을 나눠 보여 줌
	for _, item in ipairs(round.items) do
		local shadow = item.shadow
		if shadow then
			state:SetAttribute(Boosters.extraAttribute(item.id), math.max(0, sim.x - shadow.x))
		end
	end
end

local function updateCrisis(round: any)
	local sim = round.sim
	local eta = FlightSim.eta(sim, Config.Crisis.EtaLimit)
	state:SetAttribute("Eta", eta)
	local crisis = state:GetAttribute("Crisis") == true
	if not crisis and eta <= Config.Crisis.EnterEta and sim.t >= Config.Crisis.MinFlightTime then
		state:SetAttribute("Crisis", true)
	elseif crisis and eta >= Config.Crisis.ExitEta then
		state:SetAttribute("Crisis", false)
	end
end

-- index 번째 미션의 입력 시간(초): 연타 미션이면 Config.Tap.Seconds, 아니면 지금 거리(km)의 방향 미션 시간
-- (멀리 갈수록 입력이 많아 시간도 조금 김, Config.Mission.ByStage)
local function missionLimit(index: number, km: number): number
	if TapMission.isTap(index, options.tap) then
		return Config.Tap.Seconds
	end
	return Missions.params(km).Limit
end

-- 연타 미션을 띄움. 한 사람 성공 기준(need)은 지금 거리의 Config.Mission.ByStage Taps (멀리 갈수록 많음).
-- 봇은 방향 미션과 같은 확률로 성공하고, 성공하는 봇은 1초에 BotRateMin~Max 번(기준을 시간 안에 넘길 만큼은 빠르게),
-- 실패하는 봇은 천천히 눌러 기준에 못 미침 (updateTap 이 시간에 맞춰 늘림)
local function startTapMission(round: any, index: number, secondsLeft: number, chapter: number)
	local T = Config.Tap
	local t = now()
	local need = Missions.params(round.sim.x).Taps
	local mission = {
		id = index,
		kind = "tap",
		limit = T.Seconds,
		need = need,
		chapter = chapter,
		startedAt = t,
		closeAt = t + secondsLeft - Config.Mission.InputGrace,
		done = {}, -- 봇 id -> 성공하는 봇인지 (사람은 판정 때 횟수로 정함)
		touched = {}, -- 승무원 id -> 한 번이라도 눌렀는지
		taps = {}, -- 승무원 id -> 누른 횟수 (사람은 클라이언트가 보낸 누적 횟수, 봇은 시간에 맞춰 늘림)
		bots = {}, -- 봇 id -> { rate = 1초에 누르는 횟수, cap = 최대 횟수 }
		total = 0, -- 로켓 전체 연타 합계
		shownAt = -math.huge,
	}
	local botRate = Bots.rate(options.botSkill, chapter)
	for _, member in ipairs(round.crew) do
		if member.isBot then
			local ok = rng:NextNumber() < botRate
			mission.done[member.id] = ok
			if ok then
				local rate = T.BotRateMin + tapRng:NextNumber() * (T.BotRateMax - T.BotRateMin)
				rate = math.max(rate, (need + 1) / T.Seconds)
				mission.bots[member.id] = { rate = rate, cap = math.max(need, math.floor(rate * T.Seconds)) }
			else
				mission.bots[member.id] = { rate = (need - 1) / T.Seconds * tapRng:NextNumber(), cap = need - 1 }
			end
		end
	end
	round.mission = mission
	state:SetAttribute("TapTotal", 0)
	state:SetAttribute("TapId", index)
	Net.event("MissionStart"):FireAllClients({
		id = index,
		kind = "tap",
		limit = T.Seconds,
		closeAt = mission.closeAt,
		minTaps = need,
	})
end

-- 미션을 띄움. secondsLeft = 판정까지 남은 시간.
-- 방향 미션의 입력 수·제한 시간은 지금 거리(스테이지)의 Config.Mission.ByStage 줄 (멀리 갈수록 입력이 많음, Nick 11-29).
-- 뜨기 직전에 스테이지가 바뀌어 새 줄의 제한 시간이 남은 시간보다 길면, 시간이 들어가는 앞 스테이지 줄을 씀
-- (입력 수와 제한 시간이 늘 표의 한 줄로 짝이 맞게. 그 미션 바로 다음 미션부터 새 줄)
local function startMission(round: any, index: number, secondsLeft: number)
	local chapter = Route.chapterIndex(round.sim.x)
	if TapMission.isTap(index, options.tap) then
		startTapMission(round, index, secondsLeft, chapter)
		return
	end
	local stage = Route.stageIndex(round.sim.x)
	local params = Missions.row(stage)
	while stage > 1 and params.Limit > secondsLeft - Config.Mission.InputGrace + Config.Flight.Dt do
		stage -= 1
		params = Missions.row(stage)
	end
	local mission = {
		id = index,
		kind = "direction",
		sequence = Missions.generate(params.Inputs, pick),
		limit = params.Limit,
		chapter = chapter,
		done = {}, -- 승무원 id -> 성공 여부
		touched = {}, -- 승무원 id -> 한 번이라도 눌렀는지
	}
	local botRate = Bots.rate(options.botSkill, chapter)
	for _, member in ipairs(round.crew) do
		if member.isBot then
			mission.done[member.id] = rng:NextNumber() < botRate
		end
	end
	round.mission = mission
	Net.event("MissionStart"):FireAllClients({
		id = index,
		kind = "direction",
		sequence = mission.sequence,
		limit = params.Limit,
		closeAt = now() + secondsLeft - Config.Mission.InputGrace,
	})
end

-- 연타 미션 진행 (비행 루프에서 매 프레임): 봇 횟수를 시간에 맞춰 늘리고, 합계를 ShowInterval 초마다 알림.
-- final 이면 봇은 정한 최대 횟수까지 채우고 합계를 바로 알림 (판정 직전)
local function updateTap(round: any, final: boolean)
	local mission = round.mission
	if mission == nil or mission.kind ~= "tap" then
		return
	end
	local elapsed = math.clamp(now() - mission.startedAt, 0, mission.limit)
	for id, plan in pairs(mission.bots) do
		local count = if final then plan.cap else math.min(plan.cap, math.floor(plan.rate * elapsed))
		local old = mission.taps[id] or 0
		if count > old then
			mission.taps[id] = count
			mission.total += count - old
		end
	end
	if final or now() - mission.shownAt >= Config.Tap.ShowInterval then
		mission.shownAt = now()
		if getNumber(state, "TapTotal") ~= mission.total then
			state:SetAttribute("TapTotal", mission.total)
		end
	end
end

-- 미션 판정. 팀 성공률(0~1)과 그 미션의 가속 배율(연타 미션이면 연타 합계로, 아니면 1)을 돌려줌.
-- 연타 미션은 사람마다 누른 횟수가 그 미션의 기준(need, 뜰 때 거리로 정함) 이상이면 성공 (봇은 띄울 때 정함)
local function resolveMission(round: any, mission: any): (number, number)
	local tap = mission.kind == "tap"
	if tap then
		updateTap(round, true)
	end
	local participants = 0
	local successes = 0
	for _, member: Member in ipairs(round.crew) do
		if member.left then
			member.lastResult = "none"
			continue
		end
		local ok = mission.done[member.id] == true
		if tap and not member.isBot then
			ok = TapMission.success(mission.taps[member.id] or 0, mission.need)
		end
		if not member.isBot then
			if ok or mission.touched[member.id] then
				member.noInput = 0
			else
				member.noInput += 1
			end
			if member.noInput >= Config.Mission.AfkMissions then
				member.afk = true
				local player = member.player
				if player then
					player:SetAttribute("Afk", true) -- 화면의 이번 비행 코인도 절반으로
				end
			end
			if member.noInput >= Config.Mission.AfkMissions then
				-- 자리 비움: 판정에서 빠짐
				member.lastResult = "excluded"
				member.streak = 0
				continue
			end
		end
		participants += 1
		member.attempts += 1
		if ok then
			successes += 1
			member.successes += 1
			member.streak += 1
			member.bestStreak = math.max(member.bestStreak, member.streak)
			member.lastResult = "success"
		else
			member.streak = 0
			member.lastResult = "fail"
		end
		if not member.isBot then
			round.humanAttempts += 1
			if ok then
				round.humanSuccesses += 1
				member.bonus += round.missionBonus -- 미션 보너스 (정산 때 코인에 더함)
			end
		end
	end
	local rate = if participants > 0 then successes / participants else 0
	round.missionCount += 1
	round.rateSum += rate
	if tap then
		mission.factor = TapMission.factor(mission.total)
		state:SetAttribute("TapId", 0)
		return rate, mission.factor
	end
	return rate, 1
end

-- 부품 피버 속도 배율을 로켓과 부스터 그림자 비행(그 부스터 하나만 안 쓴 비행)에 똑같이 넣고 화면에 알림.
-- 그림자도 같은 피버를 받아야 부스터로 늘린 거리에 피버 몫이 섞이지 않음
local function applyFever(round: any, multiplier: number, count: number, placed: number)
	FlightSim.setFever(round.sim, multiplier)
	for _, item in ipairs(round.items) do
		local shadow = item.shadow
		if shadow then
			FlightSim.setFever(shadow, multiplier)
		end
	end
	state:SetAttribute("FeverParts", placed)
	state:SetAttribute("FeverCount", count)
	state:SetAttribute("FeverBonus", multiplier - 1)
end

-- 부품 피버 (Config.Fever, Fever.luau): 미션 판정 직후 로켓에 꽂힌 부품 하나하나가 따로 피버를 뽑음.
-- 부품 주인이 이번 미션에 성공했으면 SuccessChance, 아니면 FailChance. 부품 레벨이 높을수록 그 확률에 배율 (Fever.levelScale).
-- 다음 미션 판정까지 이어지고 그때 다시 뽑음. 승무원마다 자기 부품 중 피버에 들어간 수를 돌려줌 (미션 결과에 '내 부품 피버 N개')
local function rollFever(round: any): { [Member]: number }
	local session = round.assembly
	local mine: { [Member]: number } = {}
	local fevered, placed = 0, 0
	for _, member: Member in ipairs(round.crew) do
		local success = member.lastResult == "success"
		local count = 0
		for _, info in ipairs(Config.Parts.Types) do
			if Assembly.hasPart(session, member, info.Id) then
				placed += 1
				-- 열기 특성: 그 부품의 피버 확률 × (1 + 값), 1 을 넘지 않음 (Traits.feverChance)
				local chance = Traits.feverChance(Fever.chance(success, options.fever, round.rules.Fever, member.levels[info.Id]), member.traits, info.Id)
				local on = feverRng:NextNumber() < chance
				Assembly.setFever(session, member, info.Id, on)
				if on then
					count += 1
				end
			end
		end
		fevered += count
		mine[member] = count
	end
	applyFever(round, Fever.multiplier(fevered, placed), fevered, placed)
	return mine
end

-- 피버 표시를 모두 끔 (비행이 끝날 때). 끝난 비행의 속도 배율과 부스터 그림자는 그대로 둠 (정산 때 그림자를 끝까지 이어 감)
local function hideFever(round: any)
	Assembly.clearFever(round.assembly)
	state:SetAttribute("FeverCount", 0)
	state:SetAttribute("FeverParts", 0)
	state:SetAttribute("FeverBonus", 0)
end

-- 결과는 팀 전체 수치만 알리고, 각자에게는 자기 결과만 따로 보냄 (부품 피버는 로켓 전체 수와 내 부품 수).
-- 연타 미션이면 로켓 전체 연타 합계·단계·가속 배율과 내 횟수도 (누가 몇 번 눌렀는지는 알리지 않음)
local function broadcastMissionResult(round: any, mission: any, rate: number, feverMine: { [Member]: number })
	local sim = round.sim
	state:SetAttribute("Combo", sim.combo)
	state:SetAttribute("LastRate", rate)
	state:SetAttribute("MissionCount", round.missionCount)
	local feverCount = getNumber(state, "FeverCount")
	local feverParts = getNumber(state, "FeverParts")
	local feverBonus = getNumber(state, "FeverBonus")
	local tap = mission.kind == "tap"
	for _, player in ipairs(Players:GetPlayers()) do
		local member = round.byPlayer[player]
		Net.event("MissionResult"):FireClient(player, {
			id = mission.id,
			kind = if tap then "tap" else "direction",
			rate = rate,
			combo = sim.combo,
			perfect = rate >= 1 - 1e-9,
			own = if member then member.lastResult else "none",
			fever = feverCount,
			feverParts = feverParts,
			feverBonus = feverBonus,
			feverMine = if member then feverMine[member] or 0 else 0,
			tapTotal = if tap then mission.total else nil,
			tapLevel = if tap then TapMission.level(mission.total) else nil,
			tapFactor = if tap then mission.factor else nil,
			tapMine = if tap and member then mission.taps[member.id] or 0 else nil,
			-- 이번 판정으로 받은 미션 보너스 코인 (내가 성공했을 때만. 화면에서 미션 판의 코인이 내 캐릭터로 모임)
			bonus = if member and member.lastResult == "success" then round.missionBonus else 0,
			-- 충격파 밀어내기 (Config.Push): 이번 판정으로 벌린 충격파와의 거리(km)·늘린 도달 예상(초)·이번 비행에 밀어낸 횟수. 안 밀었으면 0
			push = sim.pushKm,
			pushSeconds = sim.pushSeconds,
			pushCount = sim.pushCount,
		})
	end
end

-- 부스터마다 '그 부스터 하나만 안 쓴' 비행을 같이 진행 (정산 때 부스터로 늘린 거리를 알기 위해).
-- 연타 미션의 가속 배율도 똑같이 넣어야 부스터로 늘린 거리에 연타 몫이 섞이지 않음
local function stepShadows(round: any, rate: number?, factor: number?)
	for _, item in ipairs(round.items) do
		local shadow = item.shadow
		if shadow and not shadow.ended then
			FlightSim.step(shadow, rate, factor)
		end
	end
end

-- 비행 중 부품 경험치 (밸런스 스레드 11-27: 거리 말고 시간 기준, Nick 11-29: 멀리 갈수록 1초에 더 많이).
-- 비행 계산 한 칸(Dt)마다 그 칸 끝에 로켓이 있는 스테이지의 배율(Config.Progress.ExpStageMultiplier)만큼 모아 둠 (위기 당기기로 건너뛴 칸도)
local function earnPartExp(round: any)
	round.expSeconds += Config.Flight.Dt * Leveling.stageMultiplier(Route.stageIndex(round.sim.x))
end

-- 지난번에 준 뒤로 모인 (비행 시간 × 스테이지 배율) × ExpPerSecond 를 탄 사람(나가지 않은 사람)의 부품 6개에 주고
-- 그 사람에게 알림. 봇·관전자는 없음. force 가 아니면 SendInterval 초마다 한 번만.
local function awardPartExp(round: any, force: boolean)
	local sim = round.sim
	if not force and sim.t - round.expAt < Config.Progress.SendInterval - 1e-6 then -- 1e-6: 비행 시각을 더해 가며 생기는 오차
		return
	end
	local gain = round.expSeconds * Config.Progress.ExpPerSecond
	round.expSeconds = 0
	round.expAt = sim.t
	if not (gain > 0) then
		return
	end
	gain *= round.rules.Exp -- 행성 규칙의 경험치 배율
	gain *= round.eventBoost -- 주말 이벤트 배율 (Config.WeekendEvent)
	for _, member in ipairs(round.crew) do
		local player = member.player
		if player and not member.left and player.Parent == Players then
			-- 숙련 특성: 그 부품이 얻는 경험치 × (1 + 값). 로켓에 꽂은 부품만
			local bonus: { [string]: number }? = nil
			if member.traits then
				for typeId, trait in pairs(member.traits) do
					if trait.id == "exp" and Assembly.hasPart(round.assembly, member, typeId) then
						bonus = bonus or {}
						(bonus :: { [string]: number })[typeId] = trait.value
					end
				end
			end
			PartProgress.send(player, PartProgress.award(player.UserId, gain, bonus))
		end
	end
end

-- 대기권 층 돌파 (Nick 12-09 "대기권을 각 층으로 나누고 xxx 돌파! 하면서 보너스 코인 더 지급할것", Config.AirLayers):
-- 로켓이 층의 꼭대기를 넘을 때마다 탄 사람(봇·나간 사람 빼고, 자리 비움은 정산에서 절반) 모두가 그 층 보너스를 받음.
-- 화면은 AirBroken 이 늘면 'OO 돌파!'를 띄우고 AirBonus_<층> 만큼 코인을 터뜨림 (client/AirBreak, CoinFx).
-- 층 돌파 뽑기 (Nick 12-11, Config.AirGacha): 탄 사람마다(봇·나간 사람 빼고) 부품 6종을 한 번씩 무료로 뽑아 내 부품에 넣고
-- 그 사람 화면에 'AirGacha' (뚫은 층, 미션이 멈추는 서버 시각 startAt~untilAt, 결과)를 보냄 → client/AirGacha 가 투명한 슬롯 6개.
-- 멈추는 시간은 그때 뽑힌 가장 높은 레어도(탄 사람 모두 중)로 정함: 전설의 LUCKY 사다리까지 끝까지 보이게.
-- 앞 뽑기의 멈춤이 아직이면 그 끝에 이어 붙임. 미션이 멈추는 끝을 RoundState MissionPauseUntil 로 알리고 (미션 판이 숨음)
-- 비행 루프에 '지금부터 미션을 멈출 시간(초)'을 돌려줌. 탄 사람이 없거나 '끄기'면 0
local function airGacha(round: any, layer: number): number
	local A = Config.AirGacha
	if options.airGacha == "off" or not table.find(A.Layers, layer) then
		return 0
	end
	local grants = {}
	local best = 1
	for _, member: Member in ipairs(round.crew) do
		local player = member.player
		if player and not member.isBot and not member.left and player.Parent == Players then
			local results, top, topType = GachaService.grantSet(player)
			if #results > 0 then
				table.insert(grants, { player = player, results = results, top = top, topType = topType })
				if top then
					best = math.max(best, top.rarity)
				end
			end
		end
	end
	if #grants == 0 then
		return 0
	end
	local t = now()
	local startAt = math.max(t, round.airGachaUntil)
	local untilAt = startAt + A.Seconds[math.clamp(best, 1, #A.Seconds)]
	round.airGachaUntil = untilAt
	state:SetAttribute("MissionPauseUntil", untilAt)
	for _, grant in ipairs(grants) do
		Net.event("AirGacha"):FireClient(grant.player, {
			layer = layer,
			startAt = startAt,
			untilAt = untilAt,
			results = grant.results,
		})
		GachaService.announceLater(grant.player, grant.topType, grant.top, untilAt - t)
	end
	return untilAt - t
end

-- 웜홀·새총·디버그 빨리 감기로 한 번에 여러 층을 넘으면 넘은 층을 모두 차례로 줌. 비행 계산 한 칸마다 부름.
-- 뽑기를 주는 층이면(Config.AirGacha) 미션을 멈출 시간(초)을 돌려줌 (없으면 0)
local function breakLayers(round: any): number
	local broken = AirLayers.broken(round.sim.x)
	if broken <= round.airBroken then
		return 0
	end
	local from = round.airBroken + 1
	for index = from, broken do
		local bonus = round.airBonus[index] or 0
		for _, member: Member in ipairs(round.crew) do
			if not member.isBot and not member.left then
				member.bonus += bonus
				member.airBonus += bonus
			end
		end
	end
	round.airBroken = broken
	state:SetAttribute("AirBroken", broken)
	local pause = 0
	for index = from, broken do
		pause = math.max(pause, airGacha(round, index))
	end
	return pause
end

local function runFlight(round: any)
	local sim = FlightSim.new(round.totals, round.captainBonus, round.rules)
	round.sim = sim
	-- 수확 특성 (Config.Traits): 로켓에 꽂은 수확 부품 값의 합을 사람마다 정해 그 사람 화면에 알림
	-- (화면의 이번 비행 코인이 정산과 같은 값으로 오르게. 탄 사람이 아니면 0)
	for _, member: Member in ipairs(round.crew) do
		member.coinTrait = Traits.sum(member.traits, "coin", function(typeId: string): boolean
			return Assembly.hasPart(round.assembly, member, typeId)
		end)
	end
	for _, player in ipairs(Players:GetPlayers()) do
		local member: Member? = round.byPlayer[player]
		player:SetAttribute("CoinTrait", if member then member.coinTrait else 0)
	end
	-- 미션 보너스: 이번 판 예상 코인으로 한 번 정해서 이 비행의 미션은 모두 같은 값 (Config.Rewards.MissionBonusShare, 행성 코인 배율 포함)
	round.missionBonus = Scoring.missionBonus(round.expectedKm, roundCoinScale(round))
	state:SetAttribute("MissionBonus", round.missionBonus)
	-- 부스터 보너스 (Nick 11-30 "부스터 1개당 4~5배 보상"): 이번 판 예상 코인 × BoosterBonusShare 로 한 번 정해서 이 비행의 부스터는 모두 같은 값
	round.boosterBonus = Scoring.boosterBonus(round.expectedKm, roundCoinScale(round))
	state:SetAttribute("BoosterBonus", round.boosterBonus)
	-- 대기권 층 돌파 보너스 (Nick 12-09): 층마다 이번 판 예상 코인으로 한 번 정해서 알림 (화면이 'OO 돌파!' 때 이 값만큼 코인을 터뜨림)
	round.airBroken = 0
	for index = 1, AirLayers.count() do
		local bonus = Scoring.airBonus(index, round.expectedKm, roundCoinScale(round))
		round.airBonus[index] = bonus
		state:SetAttribute(AirLayers.bonusAttribute(index), bonus)
	end
	state:SetAttribute("AirBroken", 0)
	state:SetAttribute("HotTime", sim.stats.hot)
	state:SetAttribute("FuelTime", sim.stats.fuel)
	state:SetAttribute("SailTime", sim.stats.sail)
	syncFlight(round)
	setPhase("Flight", 0)
	eachRider(round, function(player: Player)
		Analytics.roundStep(player, "Launched")
		Analytics.onboard(player, "Launched")
	end)
	Net.event("Launched"):FireAllClients({
		quality = round.launchQuality,
		bonus = round.captainBonus,
		captainName = if round.captain then round.captain.name else "",
	})

	local dt = Config.Flight.Dt
	local missionIndex = 1
	round.expAt = sim.t -- 부품 경험치를 마지막으로 준 비행 시각
	round.expSeconds = 0 -- 그 뒤로 모인 (비행 초 × 스테이지 배율)
	local resolveAt = Missions.resolveTime(1)
	local missionShift = 0 -- 층 돌파 뽑기로 미션을 멈춘 만큼 뒤로 민 시간 (그 뒤 판정 시각 = Missions.resolveTime + 이 값)
	local accumulator = 0
	local lastSync = 0
	local lastEtaCheck = 0
	round.pauseUntil = -1

	-- 층 돌파 뽑기 (Config.AirGacha): 지금부터 seconds 초 동안 미션을 멈춤. 떠 있던 미션은 판정 없이 거두고(같은 번호로 다시 띄움)
	-- 멈춤이 끝나면 제한 시간을 온전히 주고 띄움. 다음 판정 시각들은 멈춘 만큼 뒤로. 미션 가속(부스트)은 멈춘 동안 줄지 않음
	-- (부스터마다 함께 도는 '안 쓴 비행'도 같게: 부스터로 늘린 거리에 섞이지 않게)
	local function pauseMissions(seconds: number)
		if seconds <= 0 then
			return
		end
		local before = math.max(round.pauseUntil, sim.t)
		round.pauseUntil = math.max(round.pauseUntil, sim.t + seconds)
		local extend = round.pauseUntil - before
		sim.holdUntil = round.pauseUntil
		for _, item in ipairs(round.items) do
			if item.shadow then
				item.shadow.holdUntil = round.pauseUntil
			end
		end
		local fresh = round.pauseUntil + missionLimit(missionIndex, sim.x) + Config.Mission.InputGrace
		local target = math.max(resolveAt + extend, fresh)
		if round.mission ~= nil then
			if round.mission.kind == "tap" then
				state:SetAttribute("TapId", 0)
				state:SetAttribute("TapTotal", 0)
			end
			round.mission = nil
			target = fresh
		end
		if target > resolveAt then
			missionShift += target - resolveAt
			resolveAt = target
		end
	end

	while not sim.ended do
		accumulator = math.min(accumulator + RunService.Heartbeat:Wait(), 0.25)
		if round.fastForward then
			-- 디버그: 위기 구간 직전까지 빨리 감기. 그 사이 미션은 예상 성공률로 자동 처리합니다 (부품 피버는 끔).
			round.fastForward = false
			round.mission = nil
			state:SetAttribute("TapId", 0)
			hideFever(round)
			applyFever(round, 1, 0, 0)
			-- 빨리 감는 동안은 충격파를 밀어내지 않음 (위기 직전에 멈춰서 밀어내기를 바로 시험할 수 있게, Config.Push)
			local function setPushOff(off: boolean)
				sim.pushOff = off
				for _, item in ipairs(round.items) do
					if item.shadow then
						item.shadow.pushOff = off
					end
				end
			end
			setPushOff(true)
			local steps = 0
			while not sim.ended and steps < 12000 do
				if steps % 5 == 0
					and sim.t >= Config.Crisis.MinFlightTime
					and FlightSim.eta(sim, Config.Crisis.EtaLimit) <= Config.Crisis.EnterEta - 0.5
				then
					break
				end
				local autoRate: number? = nil
				local autoFactor: number? = nil
				if sim.t >= resolveAt then
					autoRate = Config.Rewards.ExpectedRate
					if TapMission.isTap(missionIndex, options.tap) then
						autoFactor = round.expectedTap -- 건너뛴 연타 미션은 평균 배율로
					end
					missionIndex += 1
					resolveAt = Missions.resolveTime(missionIndex) + missionShift
				end
				FlightSim.step(sim, autoRate, autoFactor)
				earnPartExp(round)
				stepShadows(round, autoRate, autoFactor)
				steps += 1
			end
			setPushOff(false)
			local paused = breakLayers(round) -- 빨리 감는 동안 넘은 층도 보너스 (뽑기를 주는 층이면 미션 멈춤)
			-- 다음 미션은 제한 시간을 온전히 주고 시작
			local nextLimit = missionLimit(missionIndex, sim.x)
			resolveAt = math.max(resolveAt, sim.t + nextLimit + Config.Mission.InputGrace)
			pauseMissions(paused)
			accumulator = 0
			lastSync = -1
			lastEtaCheck = -1
			state:SetAttribute("Combo", sim.combo)
		end
		while accumulator >= dt and not sim.ended do
			accumulator -= dt
			-- 미션은 판정 시각보다 (제한 시간 + 여유)만큼 먼저 띄움. 층 돌파 뽑기로 멈춘 동안은 안 띄움
			if round.mission == nil and sim.t >= round.pauseUntil then
				local limit = missionLimit(missionIndex, sim.x)
				if sim.t >= resolveAt - limit - Config.Mission.InputGrace then
					startMission(round, missionIndex, resolveAt - sim.t)
				end
			end
			local rate: number? = nil
			local factor: number? = nil
			local resolved: any = nil
			local feverMine: { [Member]: number }? = nil
			if sim.t >= resolveAt and round.mission ~= nil then
				resolved = round.mission
				local tapFactor
				rate, tapFactor = resolveMission(round, resolved)
				if resolved.kind == "tap" then
					factor = tapFactor
				end
				feverMine = rollFever(round) -- 이 칸의 이동부터 새 피버 배율
				round.mission = nil
				missionIndex += 1
				resolveAt = Missions.resolveTime(missionIndex) + missionShift
			end
			FlightSim.step(sim, rate, factor)
			earnPartExp(round)
			stepShadows(round, rate, factor)
			pauseMissions(breakLayers(round))
			if resolved ~= nil and rate ~= nil then
				broadcastMissionResult(round, resolved, rate, feverMine or {})
				if sim.pushSeconds > 0 then
					-- 충격파를 밀어냄: 거리·충격파 거리·도달 예상을 이 프레임에 바로 알려 화면이 결과와 같이 움직이게
					lastSync = -1
					lastEtaCheck = -1
				end
			end
		end
		updateTap(round, false)
		if sim.t - lastEtaCheck >= Config.Crisis.CheckInterval then
			lastEtaCheck = sim.t
			updateCrisis(round)
		end
		if sim.t - lastSync >= 0.1 then
			lastSync = sim.t
			syncFlight(round)
		end
		awardPartExp(round, false)
		if consumeSkip() or sim.t >= Config.Phase.FlightMax then
			sim.ended = true
		end
	end

	round.ended = true
	round.mission = nil
	state:SetAttribute("TapId", 0)
	state:SetAttribute("MissionPauseUntil", 0)
	syncFlight(round)
	awardPartExp(round, true)
	hideFever(round)
	state:SetAttribute("Crisis", false)
	state:SetAttribute("Escaped", sim.escaped)
	eachRider(round, function(player: Player)
		Analytics.flightReach(player, sim.x, sim.escaped) -- 분석: 이번 비행이 닿은 가장 먼 이정표
	end)
	-- 탈출이 아니면 충격파에 잡힘 (디버그 건너뛰기·시간 한도도 같음): 엔딩이 시작된 시각
	local caughtAt = if sim.escaped then 0 else now()
	state:SetAttribute("CaughtAt", caughtAt)
	if caughtAt > 0 then
		-- 둥둥: 로켓이 터지는 순간부터 탄 사람과 봇이 우주로 떠서 퍼져 나감 (서버는 그 자리에 고정만, 움직임은 client/Drift.luau)
		local driftAt = caughtAt + Config.Ending.BlastAt
		Seating.drift(driftAt)
		Bots.drift(driftAt)
	end
	Net.event("FlightEnd"):FireAllClients({
		escaped = sim.escaped,
		km = sim.x,
		seconds = sim.t,
	})
end

-- 부스터 효과가 끝나는 비행 시각 (시간이 정해진 것만, 아니면 -1)
local function boosterUntil(sim: any, boosterId: string): number
	if boosterId == "RescueFuel" then
		return sim.rescueUntil
	elseif boosterId == "Turbo" then
		return sim.turboUntil
	elseif boosterId == "Resonance" then
		return sim.resonanceUntil
	end
	return -1
end

-- 부스터 사용. 종류마다 한 비행에 로켓 전체로 한 번 (먼저 누른 사람). 구원 연료는 위기 구간에서만.
-- 쓰면 true. 못 쓰면 false 와 까닭 (사람에게 알려 줄 글, 알릴 것이 없으면 nil).
-- 못 쓰면 false 와 알림 { 한국어 틀, 값... } (받는 화면이 각자 언어로: shared/Lang)
local function useBooster(round: any, member: Member, boosterId: string): (boolean, { any }?)
	local info = Boosters.get(boosterId)
	local sim = round.sim
	if info == nil or sim == nil or sim.ended or round.ended then
		return false, nil
	end
	if state:GetAttribute("Phase") ~= "Flight" then
		return false, nil
	end
	local usedBefore = round.used[boosterId]
	if usedBefore ~= nil then
		return false, { "%s: %s 님이 이미 썼습니다", info.Name, usedBefore.member.name }
	end
	local crisis = state:GetAttribute("Crisis") == true
	if boosterId == "RescueFuel" and not crisis then
		return false, { "구원 연료는 위기 때만 쓸 수 있습니다" }
	end
	local player = member.player
	if player then
		-- 티켓은 상점(Shop)이 계정마다 저장함. 모자라면 화면이 구매 창을 띄우므로 여기까지 오는 일은 드묾
		if not Shop.spend(player, info.Cost) then
			return false, { "티켓이 없습니다" }
		end
		round.ticketsUsed += info.Cost
		Analytics.tickets(player, false, info.Cost, Shop.tickets(player), "Gameplay", boosterId)
	end

	-- 이 부스터 하나만 안 썼을 때의 비행을 따로 이어 감 (황금 항로·행성 레이더는 거리를 바꾸지 않아 필요 없음).
	-- 먼저 쓴 부스터들의 그림자에는 이 부스터를 넣어서, 그림자마다 '그 부스터 하나만 뺀' 비행이 되게 함.
	local flightEffect = boosterId ~= "Golden" and boosterId ~= RADAR_ID
	local shadow = if flightEffect then FlightSim.clone(sim) else nil
	for _, other in ipairs(round.items) do
		local otherShadow = other.shadow
		if otherShadow and not otherShadow.ended then
			FlightSim.applyBooster(otherShadow, boosterId)
		end
	end
	FlightSim.applyBooster(sim, boosterId)
	if boosterId == "Golden" then
		round.goldenFromKm = sim.x
		state:SetAttribute("GoldenFromKm", sim.x) -- 화면의 이번 비행 코인도 정산과 같이 계산하도록
	end
	local item = {
		id = boosterId,
		name = info.Name,
		member = member,
		at = sim.t,
		inCrisis = crisis and boosterId ~= RADAR_ID, -- 행성 레이더는 로켓을 살리지 않으니 구원자 기록에 안 넣음
		shadow = shadow,
		km = 0, -- 정산 때 계산: 이 부스터로 늘린 거리
		thanks = {}, -- UserId -> 눌렀는지
		thanksCount = 0, -- 하트 수 (봇 포함)
		humanThanks = 0,
		thanksUntil = now() + Config.Rescue.ThanksWindow + Config.Rescue.ThanksGrace,
	}
	table.insert(round.items, item)
	round.used[boosterId] = item
	round.lastItem = item
	-- 부스터 보너스 (Nick 11-30 "부스터 1개당 4~5배 보상"): 쓴 사람만이 아니라 탄 사람 모두(봇 빼고)가 받음. 정산 코인에 더하고,
	-- 화면은 Bonus_<Id> 를 보고 그 부스터 색 코인으로 크게 터뜨려 이번 비행 코인('+N')에 넣음 (CoinFx)
	for _, other: Member in ipairs(round.crew) do
		if not other.isBot and not other.left then
			other.bonus += round.boosterBonus
			other.boostBonus += round.boosterBonus
		end
	end
	state:SetAttribute(Boosters.bonusAttribute(boosterId), round.boosterBonus)
	state:SetAttribute("ItemUsed", true)
	state:SetAttribute(Boosters.usedAttribute(boosterId), true)
	state:SetAttribute(Boosters.byAttribute(boosterId), member.name)
	state:SetAttribute(Boosters.untilAttribute(boosterId), boosterUntil(sim, boosterId))
	state:SetAttribute("RescueUntil", sim.rescueUntil)
	syncFlight(round) -- 웜홀은 거리가 바로 바뀜
	updateCrisis(round)
	Net.event("ItemUsed"):FireAllClients({
		item = boosterId,
		itemName = info.Name,
		name = member.name,
		userId = member.userId,
		seat = member.seat,
		isBot = member.isBot,
		thanksSeconds = Config.Rescue.ThanksWindow,
		bonus = round.boosterBonus, -- 탄 사람 한 명마다 받은 부스터 보너스 코인
	})

	-- 봇도 하트를 보냄 (연출용, 지표에는 세지 않음). 다음 부스터가 쓰이면 그쪽으로 넘어감
	for _, other: Member in ipairs(round.crew) do
		if other.isBot and other ~= member and rng:NextNumber() < Config.Bots.ThanksChance then
			local delaySeconds = 0.4 + rng:NextNumber() * (Config.Rescue.ThanksWindow - 1)
			task.delay(delaySeconds, function()
				if current == round and round.lastItem == item and not round.ended then
					item.thanksCount += 1
					Net.event("ThanksFx"):FireAllClients({
						fromSeat = other.seat,
						toSeat = member.seat,
						count = item.thanksCount,
					})
				end
			end)
		end
	end
	return true, nil
end

-- ------------------------------------------------------------ 정산
local function runResults(round: any)
	local sim = round.sim
	local distance: number = sim.x

	-- 부스터마다 늘린 거리 = 실제 거리 - 그 부스터 하나만 안 썼을 때의 거리
	local itemKm = 0
	local itemKms: { [string]: number } = {}
	local humanThanks = 0
	for _, item in ipairs(round.items) do
		local shadow = item.shadow
		if shadow then
			FlightSim.runToEnd(shadow)
			item.km = math.max(0, distance - shadow.x)
		end
		itemKm += item.km
		itemKms[item.member.id] = (itemKms[item.member.id] or 0) + item.km
		humanThanks += item.humanThanks
	end

	local entries = {}
	local memberById: { [string]: Member } = {}
	for _, member: Member in ipairs(round.crew) do
		memberById[member.id] = member
		if not member.left then
			table.insert(entries, {
				id = member.id,
				isBot = member.isBot,
				power = member.power,
				successes = member.successes,
				bestStreak = member.bestStreak,
			})
		end
	end
	local contributions = Scoring.contributionsFrom(distance, itemKms, entries)

	-- 시상 3종 (사람만)
	local heroId: string? = nil
	if distance > 0 then
		heroId = Scoring.hero(entries, contributions, pick)
	end
	local kingId = Scoring.missionKing(entries, pick)

	-- 구원자: 위기 구간에서 부스터를 쓴 사람 중 늘린 거리가 가장 큰 사람 (같으면 감사를 더 받은 사람, 그래도 같으면 먼저 쓴 사람).
	-- 봇은 시상에서 빠지고, 봇이 위기에 쓴 부스터는 따로 알림
	local saves: { [string]: any } = {}
	local saveOrder: { any } = {}
	local botSaveKm = 0
	local botSaveNames: { string } = {}
	for _, item in ipairs(round.items) do
		local member: Member = item.member
		if item.inCrisis then
			if member.isBot then
				botSaveKm += item.km
				table.insert(botSaveNames, item.name)
			elseif not member.left then
				local save = saves[member.id]
				if save == nil then
					save = { id = member.id, km = 0, thanks = 0, names = {} }
					saves[member.id] = save
					table.insert(saveOrder, save)
				end
				save.km += item.km
				save.thanks += item.thanksCount
				table.insert(save.names, item.name)
			end
		end
	end
	local save: any = nil
	for _, candidate in ipairs(saveOrder) do
		if save == nil
			or candidate.km > save.km + 1e-9
			or (math.abs(candidate.km - save.km) <= 1e-9 and candidate.thanks > save.thanks)
		then
			save = candidate
		end
	end
	local saviorId: string? = if save then save.id else nil
	local function itemLabel(names: { string }): string
		if #names == 1 then
			return names[1]
		end
		return string.format("부스터 %d개", #names)
	end
	local awardTickets: { [string]: number } = {}
	for _, id in ipairs({ heroId or "", kingId or "", saviorId or "" }) do
		if id ~= "" then
			awardTickets[id] = (awardTickets[id] or 0) + Config.Rewards.AwardTickets
		end
	end

	local previousBest = bestKm
	local newServerBest = distance > bestKm
	if newServerBest then
		bestKm = distance
	end

	local function awardInfo(id: string?, value: number, extra: number): any
		if id == nil then
			return nil
		end
		local member = memberById[id]
		-- gear: 받은 사람이 후광에 띄우는 부품 6개 (시상대 캐릭터 둘레에 그림, Nick 12-09)
		local gear = if member.player then RarityHalo.gear(member.player) else nil
		return { name = member.name, userId = member.userId, seat = member.seat, value = value, extra = extra, gear = gear }
	end

	local stageIndex = Route.stageIndex(distance)
	local teamRate = if round.missionCount > 0 then round.rateSum / round.missionCount else 0
	local common = {
		round = round.number,
		km = distance,
		seconds = sim.t,
		escaped = sim.escaped,
		stage = stageIndex,
		stageName = Route.arrivalName(distance, sim.escaped),
		previousBest = previousBest,
		newServerBest = newServerBest,
		expectedKm = round.expectedKm,
		missions = round.missionCount,
		teamRate = teamRate,
		launch = round.launchQuality,
		itemKm = itemKm,
		hero = awardInfo(heroId, if heroId then contributions[heroId] or 0 else 0, 0),
		king = awardInfo(kingId, if kingId then memberById[kingId].bestStreak else 0, 0),
		savior = awardInfo(saviorId, if save then save.thanks else 0, if save then save.km else 0),
		saviorItem = if save then itemLabel(save.names) else "", -- 구원자가 위기에 쓴 부스터 이름
		botSave = if #botSaveNames > 0 then { km = botSaveKm, item = itemLabel(botSaveNames) } else nil,
		eventBoost = round.eventBoost, -- 주말 이벤트 배율 (1 이 아니면 정산 보상 줄에 '주말 이벤트 ×2')
	}

	local humans = 0
	local bots = 0
	for _, member: Member in ipairs(round.crew) do
		if member.isBot then
			bots += 1
		else
			humans += 1
		end
	end

	-- 황금 항로: 쓴 뒤로 난 거리의 코인이 배로 (탄 사람 모두)
	local goldenKm = if round.goldenFromKm ~= nil then math.max(0, distance - round.goldenFromKm) else 0
	local goldenInfo = Boosters.get("Golden")
	local goldenMultiplier = if goldenInfo then goldenInfo.Value else 1
	local coinScale = roundCoinScale(round) -- 행성 규칙의 코인 배율 × 주말 이벤트 배율 (화면의 이번 비행 코인도 같은 값으로 셈)

	for _, player in ipairs(Players:GetPlayers()) do
		local member: Member? = round.byPlayer[player]
		local me: any = nil
		if member and not member.left then
			-- 수확 특성: 이 사람의 거리 코인(황금 항로 몫 포함)만 (1 + 값) 배. 보너스 코인(member.bonus)은 그대로
			local memberScale = coinScale * (1 + member.coinTrait)
			local coins = Scoring.coins(distance, member.afk, goldenKm, goldenMultiplier, member.bonus, memberScale)
			local traitCoins = coins - Scoring.coins(distance, member.afk, goldenKm, goldenMultiplier, member.bonus, coinScale)
			local goldenCoins = coins - Scoring.coins(distance, member.afk, nil, nil, member.bonus, memberScale)
			-- member.bonus = 미션 보너스 + 부스터 보너스 + 돌파 보너스. 정산 줄에 따로 적도록 하나씩 뺀 코인과의 차이로 나눔
			local bonusCoins = coins - Scoring.coins(distance, member.afk, goldenKm, goldenMultiplier, member.boostBonus + member.airBonus, memberScale)
			local boosterCoins = coins - Scoring.coins(distance, member.afk, goldenKm, goldenMultiplier, member.bonus - member.boostBonus, memberScale)
			local airCoins = coins - Scoring.coins(distance, member.afk, goldenKm, goldenMultiplier, member.bonus - member.airBonus, memberScale)
			local tickets = awardTickets[member.id] or 0
			local newBest = distance > getNumber(player, "BestKm")
			if newBest then
				player:SetAttribute("BestKm", distance)
			end
			player:SetAttribute("Coins", getNumber(player, "Coins") + coins)
			if tickets > 0 and Shop.add(player, tickets) then
				Analytics.tickets(player, true, tickets, Shop.tickets(player), "Gameplay", "Award")
			end
			-- 분석: 판 진행·온보딩 '정산', 최고 기록 이정표, 정산 코인
			Analytics.roundStep(player, "Results")
			Analytics.onboard(player, "Results")
			Analytics.bestReach(player, getNumber(player, "BestKm"), sim.escaped)
			Analytics.coins(player, true, coins, getNumber(player, "Coins"), "Gameplay", "Flight Reward")
			local rank, people = Scoring.rank(member.id, contributions, entries)
			me = {
				coins = coins,
				goldenCoins = goldenCoins, -- 코인 중 황금 항로로 더 받은 몫
				bonusCoins = bonusCoins, -- 코인 중 미션 보너스 (미션에 성공할 때마다 받은 몫)
				boosterCoins = boosterCoins, -- 코인 중 부스터 보너스 (누가 부스터를 쓸 때마다 탄 사람 모두가 받은 몫)
				airCoins = airCoins, -- 코인 중 대기권 층 돌파 보너스 (로켓이 층을 뚫을 때마다 탄 사람 모두가 받은 몫)
				traitCoins = traitCoins, -- 코인 중 수확 특성으로 더 받은 몫 (꽂은 수확 부품, Config.Traits)
				airLayers = round.airBroken, -- 이번 비행에 뚫은 대기권 층 수
				wallet = getNumber(player, "Coins"), -- 정산 코인을 더한 보유 코인 (화면의 보유 코인이 두 번 세지 않게)
				tickets = tickets,
				contributionKm = contributions[member.id] or 0,
				rank = rank, -- 사람끼리의 순위 (영웅 시상과 같은 기준)
				crew = people,
				successes = member.successes,
				attempts = member.attempts,
				bestStreak = member.bestStreak,
				newBest = newBest,
				afk = member.afk,
				isHero = heroId == member.id,
				isKing = kingId == member.id,
				isSavior = saviorId == member.id,
			}
		end
		Net.event("Results"):FireClient(player, { common = common, me = me })
	end

	Metrics.endRound({
		round = round.number,
		km = distance,
		seconds = sim.t,
		humans = humans,
		bots = bots,
		escaped = sim.escaped,
		missions = round.missionCount,
		teamRate = teamRate,
		humanAttempts = round.humanAttempts,
		humanSuccesses = round.humanSuccesses,
		ticketsUsed = round.ticketsUsed,
		thanks = humanThanks,
		launch = round.launchQuality,
		planet = Planets.get(round.planetId).Name,
		rules = round.rulesId ~= "", -- 행성 규칙이 켜진 판인지 (디버그 '끄기'면 false)
	})

	lastKingUserId = if kingId then memberById[kingId].userId else 0
	lastCaptainUserId = if round.captain then round.captain.userId else 0

	local radarItem = round.used[RADAR_ID]
	rollNextPlanet(Config.Phase.Results, if radarItem then radarItem.member.name else "")
	setPhase("Results", Config.Phase.Results)
	waitPhase(Config.Phase.Results)
end

-- 엔딩: 충격파에 잡혔으면 모두가 로켓이 터지는 장면(client/Ending.luau)을 보도록 정산을 Config.Ending.Seconds 만큼 늦춤.
-- 페이즈는 비행 그대로 두고(미션·부스터는 이미 끝남), 탈출했으면 바로 정산. 디버그 "건너뛰기"로 일찍 끝낼 수 있음
local function runEnding(round: any)
	if round.sim == nil or round.sim.escaped then
		return
	end
	waitPhase(Config.Ending.Seconds)
end

-- 판 정리: 탑승 자리·봇을 치우고 모두 발사장으로
local function cleanup()
	current = nil
	Bots.clear()
	World.clearSpots()
	Assembly.clear(state)
	showBuild(nil, "")
	state:SetAttribute("CrewCount", 0)
	state:SetAttribute("CaptainUserId", 0)
	state:SetAttribute("CaptainName", "")
	state:SetAttribute("CaptainSeat", 0)
	state:SetAttribute("RulesPlanet", "")
	state:SetAttribute("EventBoost", 1)
	resetFlightState()
	Seating.releaseAll()
	-- 다음 판은 정산 때 슬롯으로 뽑은 행성에서 (모두 발사장으로 돌아간 뒤에 바꿈).
	-- 비행 전에 끝난 판(아무도 안 탐)은 슬롯이 없었으므로 행성을 그대로 둠.
	local nextId = state:GetAttribute("NextPlanet")
	if typeof(nextId) == "string" and nextId ~= "" then
		local planet = Planets.get(nextId)
		if planet.Id == currentPlanetId() then
			-- 그사이 디버그로 같은 행성이 됐으면 다시 뽑음 (행성 레이더를 쓴 판이면 같은 후보에서)
			local radar = state:GetAttribute("SlotRadar")
			local maxWeight = if typeof(radar) == "string" and radar ~= "" then Config.PlanetSlot.RadarMaxWeight else nil
			planet = Planets.pick(currentPlanetId(), planetRng, maxWeight)
		end
		setPlanet(planet)
	end
	clearSlot()
end

local function runRound()
	local joined = runJoin()
	local round = runBuild(joined)
	if round == nil then
		cleanup()
		return
	end
	runCountdown(round)
	runFlight(round)
	runEnding(round)
	runResults(round)
	cleanup()
end

-- ------------------------------------------------------------ 플레이어
local function onPlayerAdded(player: Player)
	-- 티켓(속성 Tickets)은 상점(Shop)이, 코인(Coins)·최고 기록(BestKm)은 계정 저장(Profile)이 저장소에서 읽어 넣음
	player:SetAttribute("Joined", false)
	player:SetAttribute("Seat", 0)
	player:SetAttribute("Captain", false)
	player:SetAttribute("Afk", false)
	player:SetAttribute("SpawnIndex", #Players:GetPlayers())
	-- 시프트 락을 켜면 마우스가 화면 가운데에 묶여 탑승 버튼을 누를 수 없으므로 끔 (이 값은 서버에서만 바꿀 수 있음)
	pcall(function()
		player.DevEnableMouseLock = false
	end)
	if state:GetAttribute("Phase") == "Join" then
		player:SetAttribute("Role", "Lobby")
		Analytics.roundStep(player, "Waiting") -- 분석: 탑승 대기 중에 들어옴
	else
		-- 판 도중에 들어온 사람은 유령으로 관전
		lateGhosts += 1
		player:SetAttribute("GhostIndex", lateGhosts)
		player:SetAttribute("Role", "Ghost")
	end
	player.CharacterAdded:Connect(function(character: Model)
		Seating.onCharacterAdded(player, character)
	end)
	local character = player.Character
	if character then
		task.spawn(Seating.onCharacterAdded, player, character)
	end
end

local function onPlayerRemoving(player: Player)
	sittingOut[player] = nil
	local round = current
	if round then
		local member = round.byPlayer[player]
		if member then
			member.left = true
		end
	end
end

local function connectRemotes()
	-- 탑승 버튼 (true): 먼저 탐. false 는 '이번 판은 관전' (화면에 버튼은 없음, 디버그·검사용)
	Net.event("Join").OnServerEvent:Connect(function(player: Player, wantJoin: any)
		if state:GetAttribute("Phase") == "Join" then
			local join = wantJoin == true
			player:SetAttribute("Joined", join)
			sittingOut[player] = if join then nil else true
		end
	end)

	Net.event("Launch").OnServerEvent:Connect(function(player: Player, pressedAt: any)
		local round = current
		if round == nil or state:GetAttribute("Phase") ~= "Countdown" or round.launchPress ~= nil then
			return
		end
		if round.captain == nil or round.captain.player ~= player then
			return
		end
		-- 누른 시각은 클라이언트가 잰 서버 시각. 터무니없는 값은 받은 시각으로 고침.
		local t = now()
		local reported = t
		if typeof(pressedAt) == "number" and pressedAt == pressedAt then
			reported = math.clamp(pressedAt, t - 0.5, t)
		end
		if reported < getNumber(state, "LaunchAt") - Config.Captain.EarlyLimit then
			return -- 너무 일찍 누른 것은 무시
		end
		round.launchPress = reported
	end)

	Net.event("MissionInput").OnServerEvent:Connect(function(player: Player, missionId: any, kind: any, inputs: any)
		local round = current
		if round == nil then
			return
		end
		local mission = round.mission
		local member = round.byPlayer[player]
		if mission == nil or member == nil or mission.id ~= missionId then
			return
		end
		if mission.kind == "tap" then
			-- 연타 미션: 누적 횟수를 SendInterval 초마다 받음. 줄어든 값·이상한 값은 무시하고, 너무 빠른 만큼은 잘라냄
			if kind ~= "tap" then
				return
			end
			local old = mission.taps[member.id] or 0
			local value = TapMission.accept(old, inputs, now() - mission.startedAt)
			if value > old then
				mission.taps[member.id] = value
				mission.total += value - old
				mission.touched[member.id] = true
			end
			return
		end
		mission.touched[member.id] = true
		if kind == "done" and mission.done[member.id] ~= true and Missions.check(mission.sequence, inputs) then
			mission.done[member.id] = true
		end
	end)

	-- 조립 화면에서 칸을 누름 / 남은 부품 자동으로 꽂기 (조립 단계에서 탄 사람만)
	Net.event("PlacePart").OnServerEvent:Connect(function(player: Player, typeId: any, cell: any)
		local round = current
		if round == nil or round.assembly == nil or state:GetAttribute("Phase") ~= "Build" then
			return
		end
		local member = round.byPlayer[player]
		if member then
			Assembly.place(round.assembly, member, typeId, cell)
		end
	end)

	Net.event("AutoPlace").OnServerEvent:Connect(function(player: Player)
		local round = current
		if round == nil or round.assembly == nil or state:GetAttribute("Phase") ~= "Build" then
			return
		end
		local member = round.byPlayer[player]
		if member then
			Assembly.autoPlace(round.assembly, member)
		end
	end)

	-- 내 부품 레벨·경험치를 다시 보내 달라 (화면이 처음 뜰 때, 도감까지). 너무 자주 오면 무시
	local progressAsked: { [Player]: number } = {}
	Net.event("PartProgress").OnServerEvent:Connect(function(player: Player)
		local t = now()
		if t - (progressAsked[player] or -math.huge) < 0.5 then
			return
		end
		progressAsked[player] = t
		PartProgress.send(player, nil, true)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		progressAsked[player] = nil
	end)

	Net.event("UseItem").OnServerEvent:Connect(function(player: Player, itemId: any)
		local round = current
		local info = Boosters.get(itemId)
		if round == nil or info == nil then
			return
		end
		local member = round.byPlayer[player]
		if member and not member.left then
			local ok, reason = useBooster(round, member, info.Id)
			if not ok and reason then
				Net.event("Announce"):FireClient(player, table.unpack(reason))
			end
		end
	end)

	Net.event("Thanks").OnServerEvent:Connect(function(player: Player)
		local round = current
		if round == nil or round.lastItem == nil or round.ended then
			return
		end
		local item = round.lastItem
		if now() > item.thanksUntil or item.member.player == player or item.thanks[player.UserId] then
			return
		end
		item.thanks[player.UserId] = true
		item.thanksCount += 1
		item.humanThanks += 1
		player:SetAttribute("Coins", getNumber(player, "Coins") + Config.Rescue.ThanksCoins)
		local member = round.byPlayer[player]
		Net.event("ThanksFx"):FireAllClients({
			fromSeat = if member then member.seat else 0,
			toSeat = item.member.seat,
			count = item.thanksCount,
		})
	end)
end

-- ------------------------------------------------------------ 시작과 디버그
function Round.start()
	state = Instance.new("Folder")
	state.Name = Net.StateName
	state:SetAttribute("Phase", "Join")
	state:SetAttribute("PhaseEndsAt", 0)
	state:SetAttribute("Round", 0)
	state:SetAttribute("JoinedCount", 0)
	state:SetAttribute("PlayerCount", 0)
	state:SetAttribute("CrewCount", 0)
	state:SetAttribute("CaptainUserId", 0)
	state:SetAttribute("CaptainName", "")
	state:SetAttribute("CaptainSeat", 0)
	state:SetAttribute("ExpectedKm", 0)
	state:SetAttribute("BestKm", 0)
	state:SetAttribute("LaunchAt", 0)
	state:SetAttribute("RulesPlanet", "") -- 이번 판 규칙을 정한 행성 (판이 없으면 빈 글자)
	state:SetAttribute("EventBoost", 1) -- 이번 판 주말 이벤트 배율 (판이 없으면 1)
	updateEvent()
	showBuild(nil, "")
	resetFlightState()
	showOptions()
	setPlanet(Planets.pick("", planetRng))
	clearSlot()
	state.Parent = ReplicatedStorage

	connectRemotes()
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in ipairs(Players:GetPlayers()) do
		task.spawn(onPlayerAdded, player)
	end

	-- 주말 이벤트 시간·'다 참' 사람 수를 CheckInterval 초마다 다시 봄
	task.spawn(function()
		while true do
			task.wait(Config.WeekendEvent.CheckInterval)
			updateEvent()
		end
	end)

	task.spawn(function()
		while true do
			local ok, message = xpcall(runRound, debug.traceback)
			if not ok then
				warn("[ROFLY] 판 진행 중 오류가 나서 대기 상태로 돌아갑니다:\n" .. tostring(message))
				pcall(cleanup)
				task.wait(3)
			end
		end
	end)
end

function Round.skip()
	skipRequested = true
end

-- 발사 전(조립·카운트다운)이면 지금 행성·규칙 방식으로 이번 판 규칙을 다시 정하고 예상 거리도 다시 셈 (디버그로 바꿨을 때).
-- 비행이 시작된 뒤에는 그 판 규칙을 그대로 둠 (다음 판부터)
local function relockRules()
	local round = current
	if round == nil or round.sim ~= nil then
		return
	end
	lockRules(round)
	refreshAssembly(round, true)
end

-- 목록 순서대로 다음 행성으로 바꾸고 그 이름을 돌려줌 (디버그 패널에서 행성을 하나씩 넘겨 볼 때)
function Round.nextPlanet(): string
	local planet = Planets.after(currentPlanetId())
	setPlanet(planet)
	relockRules()
	return planet.Name
end

-- 행성 규칙 시험 방식 (보통 / 끄기). 발사 전이면 이번 판부터, 비행 중이면 다음 판부터
function Round.setPlanetRules(id: string)
	options.planetRules = PlanetRules.mode(id)
	showOptions()
	relockRules()
end

-- 주말 이벤트 시험 방식 (자동 / 이벤트 시간 / 2배 판 / 끄기). 발사 전이면 이번 판부터, 비행 중이면 다음 판부터
function Round.setEventMode(id: string)
	options.event = WeekendEvent.mode(id)
	showOptions()
	local round = current
	if round ~= nil and round.sim == nil then
		lockEvent(round)
	else
		updateEvent()
	end
end

function Round.setBotFill(count: number)
	options.botFillTo = math.clamp(math.floor(count), 1, 50)
	showOptions()
end

function Round.setBotSkill(id: string)
	for _, skill in ipairs(Config.Bots.Skills) do
		if skill.Id == id then
			options.botSkill = id
		end
	end
	showOptions()
end

function Round.setGear(id: string)
	options.gear = Parts.preset(id).Id
	showOptions()
end

-- 부품 피버 시험 방식 (보통 / 전부 피버 / 끄기). 다음 미션 판정부터
function Round.setFever(id: string)
	options.fever = Fever.mode(id)
	showOptions()
end

-- 연타 미션 시험 방식 (보통 / 전부 연타 / 끄기). 다음에 띄우는 미션부터
function Round.setTapMode(id: string)
	options.tap = TapMission.mode(id)
	showOptions()
end

-- 층 돌파 뽑기 시험 방식 ("normal" 보통 / "off" 끄기: 뽑기·미션 멈춤 없음). 다음에 뚫는 층부터
function Round.setAirGacha(id: string)
	options.airGacha = if id == "off" then "off" else "normal"
end

-- 봇 하나가 구원 연료를 쓰게 함 (감사 버튼 시험용)
function Round.botUseRescue(): boolean
	local round = current
	if round == nil then
		return false
	end
	local bots: { Member } = {}
	for _, member: Member in ipairs(round.crew) do
		if member.isBot then
			table.insert(bots, member)
		end
	end
	if #bots == 0 then
		return false
	end
	local ok = useBooster(round, bots[pick(#bots)], "RescueFuel")
	return ok
end

-- 위기 구간 직전으로 건너뜀 (구원 연료·감사 버튼 시험용). 실제 건너뛰기는 비행 루프가 합니다.
function Round.forceCrisis(): boolean
	local round = current
	if round == nil or round.sim == nil or round.sim.ended or state:GetAttribute("Phase") ~= "Flight" then
		return false
	end
	round.fastForward = true
	return true
end

return Round
