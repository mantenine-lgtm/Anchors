-- 소리. 짧은 효과음(Config.Sounds)과 비행 내내 깔리는 엔진음(Config.EngineSound).
-- 효과음은 두 가지입니다: 에셋 Id 가 있는 소리(소리마다 파일 하나)와 효과음 묶음(Config.SfxBank)의 구간.
-- 묶음은 짧은 소리를 이어 붙인 파일 하나라서, 소리마다 그 구간(At~At+Len)만 틀게 Sound.PlaybackRegion 을 씁니다.
-- (효과음 3차, Nick 12-11 부터는 엔진음·코인 소리까지 모두 묶음 구간)
-- 다른 화면 코드는 State.emit("Sound", 이름, { pitch =, volume = }) 로 한 번 틀고,
-- State.emit("SoundLoop", 이름, true/false) 로 반복 소리(뽑기 릴 등)를 켜고 끕니다. 없는 이름은 조용히 넘어갑니다.
-- 시작 화면이 떠 있는 동안은 비상 사이렌(TitleSiren), 비행 중 이 서버 최고 기록을 넘는 순간 팡파르(Fanfare) 한 번.
-- 게임 신호로 여기서 직접 트는 순간 (효과음 3차, Nick 12-11 "최대한 화려하고 크게"): 카운트다운 5·4초 삑·3·2·1초 쿵(CountHot),
-- 발사 + 발사 게이지 퍼펙트·그레이트, 부스터마다 다른 소리(Boost<Id>), 위기 시작·탈출, 폭발권 탈출, 탑승 완료,
-- 새 스테이지(층 돌파와 겹치면 층 돌파 소리만), 주말 이벤트 2배 판 시작.
-- 캐릭터 발소리·점프·착지는 CharacterSfx 가 냅니다 (Roblox 기본 캐릭터 소리 대신, 여기서 켜고 매 프레임 돌림).
-- 엔진음은 반복 소리 세 겹입니다: 굉음(추력만큼), 웅웅 소리(비행 중에는 늘 조금은 남음), 바람(대기권 안에서 빠를수록).
-- 굉음과 웅웅 소리는 같은 엔진 소리 하나를 씁니다 (용량을 줄이려고). 웅웅 소리는 낮게 틀고 시작 위치를 어긋나게 해서 다른 겹으로 들립니다.
-- 크기와 높이는 EngineMix 가 비행 구간·터보 엔진·속도로 계산하고, 여기서 매 프레임 부드럽게 따라갑니다.

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Boosters = require(Shared:WaitForChild("Boosters"))
local Config = require(Shared:WaitForChild("Config"))
local EngineMix = require(Shared:WaitForChild("EngineMix"))
local Route = require(Shared:WaitForChild("Route"))

local State = require(script.Parent:WaitForChild("State"))

local Sfx = {}

local E = Config.EngineSound
local Bank = Config.SfxBank

-- 효과음 하나: 겹쳐 울릴 수 있게 같은 소리 Sound 를 Voices 개 만들어 돌려 씀
type Voice = {
	list: { Sound },
	next: number,
	volume: number, -- Config 의 크기
	speed: number, -- Config 의 높이 (Speed, 없으면 1)
	clip: any?, -- 묶음 소리면 그 구간 { At, Len }
}
local voices: { [string]: Voice } = {}

-- 반복 효과음 (묶음의 Loop 구간: 뽑기 릴·시작 화면 사이렌). 켜면 빠르게 커지고, 끄면 줄어들다 멈춤
type Hold = {
	sound: Sound,
	clip: any,
	base: number, -- Config 의 크기
	speed: number, -- Config 의 높이 (Speed, 없으면 1)
	target: number,
	volume: number,
	on: boolean,
}
local holds: { [string]: Hold } = {}
local HOLD_ATTACK = 12 -- 반복 효과음이 커지는 빠르기 (초당)
local HOLD_RELEASE = 5 -- 작아지는 빠르기
local folder: Folder? = nil

local lastCountdownSecond = -1
local nextAlarm = 0
local titleOn = false -- 시작 화면 사이렌을 켰는지
local recordCheered = false -- 이번 비행에 최고 기록 팡파르를 울렸는지
local crackCount = 0 -- 엔딩에서 부품이 뜯긴 횟수 (번마다 소리 높이를 달리함)
local startedAt = os.clock() -- 화면이 시작된 때 (들어오자마자 이미 2배 판이면 이벤트 소리를 안 냄)
local crisisOn = false -- 위기 중인지 (시작·탈출 소리는 MomentFx 의 화면 연출과 같은 간격 규칙)
local crisisSince = 0
local crisisSoundAt = -100
local reliefSoundAt = -100
local joinedBefore = false -- 참여 확인 동안 이미 탔는지 (탄 순간 한 번 탑승 소리)
local stageSeen = 0 -- 비행 중 지금 스테이지 번호 (0 = 아직 모름: 처음 본 스테이지에는 소리 없음)
local stageDue = 0 -- 새 스테이지 소리를 낼 때 (층 돌파와 같은 순간인지 잠깐 기다렸다 봄)
local lastAirBreak = -100 -- 마지막 대기권 층 돌파 (client/AirBreak 의 신호)
local boostSeen: boolean? = nil -- 지난 프레임에 주말 이벤트 2배 판이었는지
local STAGE_WAIT = 0.4 -- 새 스테이지 소리를 이만큼(초) 기다렸다가 냄
local STAGE_QUIET = 1.5 -- 그 사이·그 전 이 시간(초) 안에 층 돌파가 있었으면 새 스테이지 소리는 안 냄 (같은 순간에 두 소리)
local EVENT_SETTLE = 5 -- 들어온 지 이 시간(초) 안의 2배 판은 '시작'이 아님 (이미 2배인 판에 들어온 것)

-- 시작 화면 (없는 코드에서는 사이렌 없음)
local titleModule = script.Parent:FindFirstChild("TitleScreen")
local TitleScreen = if titleModule then (require :: any)(titleModule) else nil
local CharacterSfx = (require :: any)(script.Parent:WaitForChild("CharacterSfx"))

-- 엔진음 한 겹
type Loop = {
	sound: Sound,
	baseVolume: number, -- Config 의 크기
	basePitch: number, -- Config 의 높이 배율 (Pitch, 없으면 1)
	offset: number, -- 켤 때 시작 위치, 소리 길이에 대한 비율 (Offset, 없으면 0)
	pitchScale: number, -- 대신 쓰는 소리(Fallback)로 바뀌면 낮춤
	clip: any?, -- 효과음 묶음의 구간이면 { At, Len } (켤 때 그 시작으로)
	volume: number, -- 지금 크기 (목표를 부드럽게 따라감)
	pitch: number,
	on: boolean, -- Play 를 불렀는지 (아직 받는 중인 소리에 Play 를 매 프레임 다시 부르지 않게)
}
local loops: { [string]: Loop } = {}
local LOOP_NAMES = { "Roar", "Hum", "Wind" }

local kick = 0 -- 미션 성공·부스터를 쓴 순간 잠깐 커지는 정도 (0~1, KickSeconds 동안 줄어듦)
local flightEnded = false -- 이번 비행이 끝났는지 (끝나면 엔진음이 줄어듦)
local caught = false -- 충격파에 잡혀 끝났는지 (엔진이 바로 끊김)

-- 엔진에 힘을 더하는 부스터 (쓰는 순간 굉음이 잠깐 커짐)
local KICK_BOOSTERS = { RescueFuel = true, Turbo = true, Wormhole = true }

-- 효과음 묶음에서 그 이름의 구간 (묶음을 아직 안 올렸거나 없는 이름이면 nil)
function Sfx.bankClip(name: string): any?
	if type(Bank) ~= "table" or type(Bank.Id) ~= "string" or Bank.Id == "" or type(Bank.Clips) ~= "table" then
		return nil
	end
	local clip = Bank.Clips[name]
	if type(clip) ~= "table" or type(clip.At) ~= "number" or type(clip.Len) ~= "number" or clip.Len <= 0 then
		return nil
	end
	return clip
end

-- 그 이름의 효과음을 틀 수 있는지 (Config.Sounds 에 있고 소리가 만들어짐)
function Sfx.has(name: string): boolean
	return voices[name] ~= nil
end

-- 따로 만든 소리(Sfx.newSound)를 처음부터 다시: 묶음 구간이면 그 구간 시작, 아니면 파일 처음 (CoinFx·MyParts 가 씀)
function Sfx.rewind(sound: Sound)
	sound.TimePosition = if sound.PlaybackRegionsEnabled then sound.PlaybackRegion.Min else 0
end

-- 묶음 소리가 그 구간만 틀게 (반복이면 그 구간을 되풀이)
local function useClip(sound: Sound, clip: any, looped: boolean)
	local region = NumberRange.new(clip.At, clip.At + clip.Len)
	sound.SoundId = Bank.Id
	sound.PlaybackRegionsEnabled = true
	sound.PlaybackRegion = region
	sound.Looped = looped
	if looped then
		sound.LoopRegion = region
	end
	sound.TimePosition = clip.At
end

-- Config.Sounds 항목이 쓰는 묶음 구간: Id 가 있으면 없음, Clip 이 있으면 그 이름(한 구간을 높이만 바꿔 여러 소리로), 없으면 같은 이름
local function clipOf(name: string, info: any): any?
	if info.Id then
		return nil
	end
	return Sfx.bankClip(if type(info.Clip) == "string" then info.Clip else name)
end

-- Config.Sounds 의 소리로 Sound 하나를 만듦 (Id 가 있으면 그 파일, 없으면 묶음 구간). 소리가 없으면 nil.
-- 캐릭터 발소리처럼 3D 로 붙일 때도 씀 (parent 에 파트를 주면 그 자리에서 들림)
function Sfx.newSound(name: string, parent: Instance?, looped: boolean?): Sound?
	local info = Config.Sounds[name]
	if type(info) ~= "table" then
		return nil
	end
	local clip = clipOf(name, info)
	if not info.Id and not clip then
		return nil
	end
	local sound = Instance.new("Sound")
	sound.Name = name
	sound.Volume = info.Volume
	sound.PlaybackSpeed = info.Speed or 1 -- 같은 소리를 높이만 바꿔 다른 효과음으로 쓸 때 (Config.Sounds 의 Speed)
	if clip then
		useClip(sound, clip, looped == true)
	else
		sound.SoundId = info.Id
		sound.Looped = looped == true
	end
	sound.Parent = parent
	return sound
end

-- 효과음 한 번. opts.pitch = 높이(빠르기) 배율, opts.volume = Config 크기에 곱하는 배율.
-- 묶음 소리는 매번 구간 시작으로 돌려 틀고, Voices 개를 돌려 써서 빨리 여러 번 울려도 앞 소리가 끊기지 않음
function Sfx.play(name: string, opts: any?)
	local voice = voices[name]
	if not voice then
		return
	end
	local sound = voice.list[voice.next]
	voice.next = voice.next % #voice.list + 1
	local pitch = if type(opts) == "table" and type(opts.pitch) == "number" then opts.pitch else 1
	local volume = if type(opts) == "table" and type(opts.volume) == "number" then opts.volume else 1
	sound.PlaybackSpeed = math.clamp(voice.speed * pitch, 0.25, 4)
	sound.Volume = voice.volume * math.clamp(volume, 0, 4)
	if voice.clip then
		sound.TimePosition = voice.clip.At
	end
	sound:Play()
end

-- 반복 효과음 켜기·끄기 (묶음에서 Loop 인 구간만). opts.volume = 크기 배율, opts.pitch = 높이 배율
function Sfx.setLoop(name: string, on: boolean, opts: any?)
	local hold = holds[name]
	if not hold then
		local info = Config.Sounds[name]
		local clip = if type(info) == "table" then clipOf(name, info) else nil
		if not on or not clip or not clip.Loop or not folder then
			return
		end
		local sound = Sfx.newSound(name, folder, true)
		if not sound then
			return
		end
		sound.Volume = 0
		hold = { sound = sound, clip = clip, base = info.Volume, speed = info.Speed or 1, target = 0, volume = 0, on = false }
		holds[name] = hold
	end
	local scale = if type(opts) == "table" and type(opts.volume) == "number" then math.clamp(opts.volume, 0, 4) else 1
	hold.target = if on then hold.base * scale else 0
	if type(opts) == "table" and type(opts.pitch) == "number" then
		hold.sound.PlaybackSpeed = math.clamp(hold.speed * opts.pitch, 0.25, 4)
	end
end

-- 반복 효과음이 켜져 있는지 (검사·디버그용)
function Sfx.loopOn(name: string): boolean
	local hold = holds[name]
	return hold ~= nil and hold.target > 0
end

local function updateHolds(dt: number)
	for _, hold in pairs(holds) do
		local rate = if hold.target > hold.volume then HOLD_ATTACK else HOLD_RELEASE
		hold.volume += (hold.target - hold.volume) * math.min(1, dt * rate)
		local sound = hold.sound
		if hold.target <= 0 and hold.volume < 0.003 then
			hold.volume = 0
			if hold.on then
				hold.on = false
				sound:Stop()
			end
		else
			sound.Volume = hold.volume
			if not hold.on then
				hold.on = true
				sound.TimePosition = hold.clip.At
				sound:Play()
			end
		end
	end
end

local function makeLoop(parent: Instance, name: string, info: any)
	local clip = if info.Clip then Sfx.bankClip(info.Clip) else nil
	if info.Clip and not clip then
		return -- 묶음 소리인데 묶음이 아직 없음: 이 겹은 조용히 뺌
	end
	local sound = Instance.new("Sound")
	sound.Name = "Engine" .. name
	if clip then
		useClip(sound, clip, true)
	else
		sound.SoundId = info.Id
		sound.Looped = true
	end
	sound.Volume = 0
	sound.Parent = parent
	loops[name] = {
		sound = sound,
		baseVolume = info.Volume,
		basePitch = info.Pitch or 1,
		offset = info.Offset or 0,
		pitchScale = 1,
		clip = clip,
		volume = 0,
		pitch = 1,
		on = false,
	}
end

-- 소리 파일을 미리 받아 둠 (에셋 ID 소리는 처음 틀 때 받느라 늦게 나거나 안 날 수 있음).
-- 엔진 소리를 못 받으면 기본 내장 소리를 낮게 늘어뜨려 대신 씀 (비행 중에 엔진음이 아예 없지 않게).
local function preload(parent: Instance)
	local ok, message = pcall(function()
		ContentProvider:PreloadAsync(parent:GetChildren(), function(contentId: string, status: Enum.AssetFetchStatus)
			if status == Enum.AssetFetchStatus.Success then
				return
			end
			local swapped = false
			for name, loop in pairs(loops) do
				if loop.sound.SoundId == contentId and contentId ~= E.Fallback and name ~= "Wind" then
					-- 굉음·웅웅 소리 (묶음 구간이었어도): 기본 내장 소리 파일 전체를 반복
					loop.sound.PlaybackRegionsEnabled = false
					loop.sound.SoundId = E.Fallback
					loop.clip = nil
					loop.pitchScale = E.FallbackPitch
					loop.on = false -- 켜져 있었으면 다음 프레임에 새 소리로 다시 틂
					swapped = true
				end
			end
			warn(string.format("[ROFLY] 소리를 불러오지 못함 (%s): %s%s", tostring(status), contentId,
				if swapped then " - 엔진음은 기본 내장 소리로 대신합니다" else ""))
		end)
	end)
	if not ok then
		warn("[ROFLY] 소리 미리 받기 실패: " .. tostring(message))
	end
end

function Sfx.init()
	local made = Instance.new("Folder")
	made.Name = "RoflySounds"
	folder = made
	for name, info in pairs(Config.Sounds) do
		local clip = clipOf(name, info)
		if info.Id or (clip and not clip.Loop) then
			local count = math.max(1, math.floor(info.Voices or (if clip then 2 else 1)))
			local list = {}
			for _ = 1, count do
				local sound = Sfx.newSound(name, made)
				if sound then
					table.insert(list, sound)
				end
			end
			if #list > 0 then
				voices[name] = { list = list, next = 1, volume = info.Volume, speed = info.Speed or 1, clip = clip }
			end
		end
	end
	for _, name in ipairs(LOOP_NAMES) do
		makeLoop(made, name, (E :: any)[name])
	end
	made.Parent = SoundService
	task.spawn(preload, made)
	if Bank.Id == "" then
		warn("[ROFLY] 효과음 묶음(Config.SfxBank)이 아직 없어 그 소리들은 나지 않습니다")
	end

	State.on("Sound", function(name: any, opts: any)
		if type(name) == "string" then
			Sfx.play(name, opts)
		end
	end)
	State.on("SoundLoop", function(name: any, on: any, opts: any)
		if type(name) == "string" then
			Sfx.setLoop(name, on == true, opts)
		end
	end)
	State.on("Launched", function(info: any)
		flightEnded = false
		caught = false
		Sfx.play("Launch")
		-- 발사 게이지 판정 (퍼펙트·그레이트): 발사 소리 위에 겹쳐 한 번 더
		local quality = if type(info) == "table" then info.quality else nil
		if quality == "perfect" then
			Sfx.play("PerfectLaunch")
		elseif quality == "good" then
			Sfx.play("GoodLaunch")
		end
	end)
	State.on("ItemUsed", function(info: any)
		-- 부스터마다 다른 소리 (Boost<부스터 Id>), 그 소리가 없는 부스터는 ItemUse
		local item = if type(info) == "table" and type(info.item) == "string" then info.item else ""
		local name = "Boost" .. item
		Sfx.play(if voices[name] then name else "ItemUse")
		if KICK_BOOSTERS[item] then
			kick = 1
		end
	end)
	State.on("AirBreak", function()
		lastAirBreak = os.clock()
	end)
	State.on("ThanksFx", function()
		Sfx.play("Thanks")
	end)
	State.on("MissionFx", function(rate: any, combo: any)
		if type(rate) == "number" and rate >= Config.Mission.ComboRule then
			local streak = if type(combo) == "number" then combo else 0
			kick = math.max(kick, math.min(1, 0.6 + 0.08 * streak))
		end
	end)
	State.on("FlightEnd", function(info: any)
		flightEnded = true
		if type(info) == "table" and info.escaped then
			Sfx.play("Escape") -- 폭발권 밖으로 탈출 (화면의 새벽빛·'탈출' 글자와 같이)
		end
		if type(info) == "table" and not info.escaped then
			caught = true
			-- 탄 사람은 엔딩에서 로켓이 터지는 순간(EndingBlast)에 폭발음. 그때까지는 엔진음이 끊긴 채 조용함
			if not State.aboard() then
				Sfx.play("Caught")
			end
		end
	end)
	State.on("EndingBlast", function()
		Sfx.play("Caught")
	end)
	-- 엔딩에서 충격파가 로켓을 집어삼키며 큰 부품이 뜯겨 나가는 순간 (Breakup.luau)
	-- 번마다 높이를 조금씩 달리하고(같은 소리가 5~6번 되풀이돼도 덜 기계적으로), 세게 뜯길수록 크게 (세기 0.3~0.55)
	State.on("EndingCrack", function(strength: any)
		local power = if type(strength) == "number" then math.clamp(strength, 0, 1) else 0.4
		crackCount += 1
		Sfx.play("Crack", { pitch = 0.9 + 0.25 * ((crackCount * 0.618) % 1), volume = 0.6 + power })
	end)
	State.on("Phase", function(phase: string)
		if phase == "Join" or phase == "Build" or phase == "Countdown" then
			flightEnded = false
			caught = false
			kick = 0
			recordCheered = false
		end
	end)
	local ok, message = pcall(CharacterSfx.init, Sfx)
	if not ok then
		warn("[ROFLY] 캐릭터 소리 시작 실패: " .. tostring(message))
	end
end

-- 엔진음 한 겹을 목표 크기·높이로 부드럽게 맞추고, 다 줄어들면 멈춤
local function drive(loop: Loop, level: number, pitch: number, dt: number)
	local target = math.max(level, 0) * loop.baseVolume
	local rate = if target > loop.volume then E.Attack elseif caught then E.CaughtRelease else E.Release
	loop.volume += (target - loop.volume) * math.min(1, dt * rate)
	local sound = loop.sound
	if target <= 0 and loop.volume < 0.003 then
		loop.volume = 0
		if loop.on then
			loop.on = false
			sound:Stop()
		end
		return
	end
	if loop.on then
		loop.pitch += (pitch - loop.pitch) * math.min(1, dt * E.PitchRate)
	else
		loop.pitch = pitch -- 조용하다가 새로 켜질 때는 높이를 바로 맞춤
	end
	sound.Volume = loop.volume
	sound.PlaybackSpeed = math.max(loop.pitch * loop.basePitch * loop.pitchScale, 0.05)
	if not loop.on then
		loop.on = true
		if loop.clip then
			sound.TimePosition = loop.clip.At + loop.offset * loop.clip.Len -- 묶음 구간 안에서, 같은 소리를 쓰는 다른 겹과 어긋나게
		elseif loop.offset > 0 and sound.TimeLength > 0 then
			sound.TimePosition = loop.offset * sound.TimeLength -- 같은 소리를 쓰는 다른 겹과 어긋나게
		end
		sound:Play()
	end
end

local function updateEngine(dt: number)
	local f = State.flight
	local mix = EngineMix.mix({
		phase = State.phase(),
		countdownLeft = State.number("LaunchAt") - State.now(),
		t = f.t,
		hot = State.number("HotTime"),
		fuel = State.number("FuelTime"),
		sail = State.number("SailTime"),
		rescueUntil = State.number("RescueUntil"),
		turboUntil = State.number(Boosters.untilAttribute("Turbo")),
		speed = f.speed,
		km = f.km,
		kick = kick,
		ended = flightEnded,
	})
	-- 비행 중에는 탄 사람과 관전자(유령) 모두 로켓 안에 있으므로 똑같이 들림
	drive(loops.Roar, mix.roar, mix.roarPitch, dt)
	drive(loops.Hum, mix.hum, mix.humPitch, dt)
	if loops.Wind then
		drive(loops.Wind, mix.wind, mix.windPitch, dt)
	end
	kick = math.max(0, kick - dt / E.KickSeconds)
end

function Sfx.update(dt: number)
	local phase = State.phase()
	if phase == "Countdown" then
		-- 마지막 5초는 1초마다: 5·4초는 삑, 3·2·1초는 쿵 (CountHot, 1초에 가까울수록 높게. 없으면 삑)
		local left = State.number("LaunchAt") - State.now()
		local second = math.ceil(left)
		if second ~= lastCountdownSecond then
			lastCountdownSecond = second
			if second >= 1 and second <= 3 and voices.CountHot then
				Sfx.play("CountHot", { pitch = 1 + 0.06 * (3 - second) })
			elseif second >= 1 and second <= 5 then
				Sfx.play("Countdown")
			end
		end
	else
		lastCountdownSecond = -1
	end
	if phase == "Flight" and State.flag("Crisis") then
		local clock = os.clock()
		if clock >= nextAlarm then
			nextAlarm = clock + 0.8
			Sfx.play("CrisisAlarm")
		end
	end
	-- 위기 시작·탈출: 화면 연출(MomentFx)과 같은 규칙 (경계에서 깜빡일 때 연달아 나지 않게 간격을 둠)
	local flying = State.flying()
	local crisis = flying and State.flag("Crisis") and not State.caught()
	if crisis ~= crisisOn then
		crisisOn = crisis
		local clock = os.clock()
		if crisis then
			crisisSince = clock
			if clock - crisisSoundAt > 4 then
				crisisSoundAt = clock
				Sfx.play("CrisisStart")
			end
		elseif flying and not State.caught() and clock - crisisSince > 2 and clock - reliefSoundAt > 8 then
			reliefSoundAt = clock
			Sfx.play("CrisisEnd")
		end
	end
	-- 새 스테이지: 비행 중 스테이지 번호가 오르면 (위쪽 제목이 바뀌는 순간). 대기권 층 돌파와 같은 순간이면 층 돌파 소리만
	local clock = os.clock()
	if phase == "Flight" and flying then
		local index = Route.progress(State.flight.km, State.rules().EscapeKm)
		if stageSeen > 0 and index > stageSeen then
			stageDue = clock + STAGE_WAIT
		end
		stageSeen = index
	else
		stageSeen = 0
		stageDue = 0
	end
	if stageDue > 0 and clock >= stageDue then
		stageDue = 0
		if clock - lastAirBreak > STAGE_QUIET then
			Sfx.play("StageUp")
		end
	end
	-- 탑승 완료: 참여 확인 동안 내가 탄 순간 한 번
	local joined = phase == "Join" and State.joined()
	if joined and not joinedBefore then
		Sfx.play("Board")
	end
	joinedBefore = joined
	-- 주말 이벤트 2배 판이 시작되는 순간 (판이 시작할 때 서버가 다 차 있었음). 이미 2배인 판에 들어온 때는 없음
	local boosted = State.flag("EventOn") and State.eventBoost() > 1 and phase ~= "Join"
	if boosted and boostSeen == false and clock - startedAt > EVENT_SETTLE then
		Sfx.play("EventStart")
	end
	boostSeen = boosted
	-- 비행 중 이 서버 최고 기록(BestKm)을 넘는 순간 팡파르 한 번 (첫 비행처럼 기록이 없으면 없음)
	if phase == "Flight" and State.flying() and not recordCheered then
		local best = State.number("BestKm")
		if best > 0 and State.flight.km >= best then
			recordCheered = true
			Sfx.play("Fanfare")
		end
	end
	-- 시작 화면 사이렌: 시작 화면이 떠 있는 동안 (넘기면 줄어들다 멈춤)
	local title = TitleScreen ~= nil and TitleScreen.active()
	if title ~= titleOn then
		titleOn = title
		Sfx.setLoop("TitleSiren", title)
	end
	updateHolds(dt)
	updateEngine(dt)
	CharacterSfx.update(dt)
end

return Sfx
