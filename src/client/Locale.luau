-- 화면 언어 정하기 (Nick 11-30 "사용 언어에 따라 맞게 UI 번역해서 보여줄것"). 번역 자체는 shared/Lang.
--
-- 1. 언어 고르기 (Nick 12-05 "로블럭스 영문버전으로 접속하면 영어가, 한글버전으로 접속하면 한글이 뜨게"):
--    내 Roblox 앱 언어(LocalizationService.RobloxLocaleId)가 한국어면 한국어, 그 밖에는 모두 영어.
--    Player.LocaleId(게임 언어)만 믿지 않는 까닭: Roblox 는 게임이 지원하지 않는 언어(스페인어 등)로 들어온 플레이어의
--    게임 언어를 게임의 원본 언어(대시보드 설정)로 바꿔 줌 → 원본 언어가 한국어이던 때에는 그 밖 언어 플레이어에게 한국어가 떴음.
--    원본 언어는 12-05 에 영어로 바꿨지만(Nick), 대시보드 설정이 어떻든 맞게 뜨도록 앱 언어를 기준으로 함.
--    앱 언어를 못 읽을 때만 게임 언어를 봄. 앱은 다른 언어인데 기기 언어(SystemLocaleId)와 게임 언어가 둘 다 한국어여도 한국어.
--    게임 도중에 Roblox 설정 메뉴에서 게임 언어를 바꾸면 그 언어를 따름 (본인이 고른 것). 들어오자마자(SWITCH_SETTLE 초 안)
--    바뀌는 것은 위의 '원본 언어로 돌리기'일 수 있어 따르지 않음. 떠 있는 글자도 다시 번역함 (숫자가 든 글자는 다음 갱신 때).
-- 2. 한국어·영어가 아닌 언어: 영어 그대로 (Nick 12-05 "영어만 넣자"). ROBLOX_TRANSLATE 를 켜면 로블록스 번역기로 영어 글자를
--    그 언어로 한 번 더 바꿈 (게임의 번역 표에 그 글자가 있을 때만, 없으면 영어 그대로. 대시보드 번역 표가 준비된 뒤에 켤 것).
-- 3. 로블록스 자동 번역(AutoLocalize)은 우리 화면에서 끔: 우리가 직접 번역한 글자를 다시 건드리거나, 자동 글자 수집(ATC)이
--    숫자가 든 글자를 잔뜩 모으지 않게.
-- 4. 서버가 만든 글자: 엘리베이터 버튼(ProximityPrompt)과 봇 이름표는 각자 화면에서 번역.
-- 폰 사양: 글자를 새로 그리지 않고 Text 만 바꿈. 화면 전체를 도는 일은 언어가 바뀔 때만.

local LocalizationService = game:GetService("LocalizationService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Lang = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Lang"))

local Locale = {}

local ROBLOX_TRANSLATE = false -- 한국어·영어가 아닌 언어를 로블록스 번역 표로 한 번 더 번역할지 (지금은 영어 그대로)
local SWITCH_SETTLE = 20 -- 초. 시작하고 이 시간이 지난 뒤에 게임 언어가 바뀌면 플레이어가 설정 메뉴에서 고른 것으로 봄

local player = Players.LocalPlayer
local started = false
local startClock = 0
local gameLocale = "" -- 게임 언어 (Player.LocaleId 나 번역기 LocaleId 가 마지막으로 알려 준 값, 소문자)
local picked: string? = nil -- 게임 도중에 설정 메뉴에서 고른 게임 언어
local translator: Translator? = nil -- 내 번역기: 게임 언어가 바뀌면 알려 줌 (Roblox 가 권하는 방법)
local translatorFor = "" -- 번역 함수를 넣어 둔 언어 (ROBLOX_TRANSLATE)
local prompts: { [ProximityPrompt]: { action: string, object: string } } = setmetatable({}, { __mode = "k" }) :: any

local function isText(instance: Instance): boolean
	return instance:IsA("TextLabel") or instance:IsA("TextButton") or instance:IsA("TextBox")
end

-- 우리 화면 글자에 로블록스 자동 번역을 끔
local function noAuto(instance: Instance)
	if instance:IsA("GuiBase2d") then
		(instance :: any).AutoLocalize = false
	end
end

-- 떠 있는 글자 하나를 지금 언어로 다시 (원문을 아는 글자만)
local function relabel(instance: Instance)
	if not isText(instance) or instance:IsA("TextBox") then
		return
	end
	-- 화면이 언어가 바뀔 때 직접 다시 쓰는 글자(OwnLang)는 건너뜀: 짧은 이름("Resonance")을 원문으로 되돌려
	-- 다시 번역하면 긴 이름("Resonance Core")이 되어 좁은 칸을 넘침 (부스터 칸 아이콘 아래 이름, 12-09)
	if instance:GetAttribute("OwnLang") then
		return
	end
	local label = instance :: TextLabel
	local source = Lang.source(label.Text)
	if source then
		local text = Lang.t(source)
		if text ~= label.Text then
			label.Text = text
		end
	end
end

-- 봇 이름표 (서버가 만든 BillboardGui "NameTag" 안의 글자)
local function nameTag(instance: Instance)
	if instance:IsA("TextLabel") and instance.Parent and instance.Parent.Name == "NameTag" then
		local label = instance :: TextLabel
		local text = Lang.t(Lang.source(label.Text) or label.Text)
		if text ~= label.Text then
			label.Text = text
		end
	end
end

-- 엘리베이터 버튼 글자. 서버가 글자를 바꾸면(올라가기 ↔ 내려가기) 다시 번역
local function localizePrompt(prompt: ProximityPrompt)
	prompt.AutoLocalize = false
	local known = prompts[prompt]
	if known == nil then
		known = { action = "", object = "" }
		prompts[prompt] = known
		prompt:GetPropertyChangedSignal("ActionText"):Connect(function()
			localizePrompt(prompt)
		end)
		prompt:GetPropertyChangedSignal("ObjectText"):Connect(function()
			localizePrompt(prompt)
		end)
	end
	local action = Lang.t(Lang.source(prompt.ActionText) or prompt.ActionText)
	if action ~= prompt.ActionText then
		prompt.ActionText = action
	end
	local object = Lang.t(Lang.source(prompt.ObjectText) or prompt.ObjectText)
	if object ~= prompt.ObjectText then
		prompt.ObjectText = object
	end
end

-- 언어가 바뀌면 떠 있는 글자를 모두 다시 (내 화면들 + 봇 이름표 + 엘리베이터 버튼)
local function refreshAll()
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	if playerGui then
		for _, instance in ipairs(playerGui:GetDescendants()) do
			relabel(instance)
		end
	end
	for _, instance in ipairs(Workspace:GetDescendants()) do
		if instance:IsA("ProximityPrompt") then
			localizePrompt(instance)
		elseif instance:IsA("TextLabel") then
			nameTag(instance)
		end
	end
end

local function lower(value: any): string
	return if type(value) == "string" then string.lower(value) else ""
end

local function isKorean(locale: string): boolean
	return string.sub(locale, 1, 2) == "ko"
end

-- Roblox 앱 언어와 기기 언어 (못 읽으면 "")
local function appLocales(): (string, string)
	local okRoblox, roblox = pcall(function()
		return LocalizationService.RobloxLocaleId
	end)
	local okSystem, system = pcall(function()
		return LocalizationService.SystemLocaleId
	end)
	return lower(if okRoblox then roblox else nil), lower(if okSystem then system else nil)
end

-- 화면 언어로 쓸 언어 (ko… 면 한국어, 그 밖에는 영어). 머리말 1번.
-- roblox = 앱 언어, system = 기기 언어, playing = 게임 언어 (모두 소문자, 모르면 ""), chosen = 게임 도중에 고른 언어
function Locale.decide(roblox: string, system: string, playing: string, chosen: string?): string?
	if chosen then
		return chosen
	end
	if roblox == "" then
		-- 앱 언어를 못 읽음: 게임 언어를 믿음 (그것도 없으면 기기 언어, 다 없으면 nil → Lang 기본값)
		if playing ~= "" then
			return playing
		end
		return if system ~= "" then system else nil
	end
	if isKorean(roblox) then
		return roblox
	end
	if isKorean(system) and isKorean(playing) then
		return playing -- 앱은 다른 언어지만 기기와 게임 언어가 한국어
	end
	return roblox
end

-- 한국어·영어가 아닌 언어이고 ROBLOX_TRANSLATE 가 켜져 있으면 번역기로 영어 글자를 그 언어로 (한 번만 넣음)
local function useTranslator()
	local locale = Lang.Locale
	local base = string.sub(locale, 1, 2)
	local source = translator
	if not ROBLOX_TRANSLATE or source == nil or base == "ko" or base == "en" then
		if translatorFor ~= "" then
			translatorFor = ""
			Lang.setTranslator(nil)
		end
		return
	end
	if translatorFor == locale then
		return
	end
	translatorFor = locale
	Lang.setTranslator(function(text: string): string?
		return source:Translate(game, text)
	end)
end

local function apply()
	local roblox, system = appLocales()
	Lang.setLocale(Locale.decide(roblox, system, gameLocale, picked))
	useTranslator()
end

-- 게임 언어가 바뀜. switched = 도중에 바뀐 것 (시작할 때 읽은 값이 아님)
local function setGameLocale(value: any, switched: boolean)
	local locale = lower(value)
	if locale == "" or locale == gameLocale then
		return
	end
	gameLocale = locale
	if switched and os.clock() - startClock > SWITCH_SETTLE then
		picked = locale
	end
	apply()
end

local function readLocale(switched: boolean)
	local ok, localeId = pcall(function()
		return player.LocaleId
	end)
	if ok then
		setGameLocale(localeId, switched)
	end
end

-- 내 번역기를 받아 둠 (오래 걸려도 화면은 먼저 뜸). 받을 때의 언어는 쓰지 않고, 그 뒤에 바뀌는 것만 따름
local function fetchTranslator()
	task.spawn(function()
		local ok, result = pcall(function()
			return LocalizationService:GetTranslatorForPlayerAsync(player)
		end)
		if not ok or typeof(result) ~= "Instance" then
			return
		end
		local mine = result :: Translator
		translator = mine
		pcall(function()
			mine:GetPropertyChangedSignal("LocaleId"):Connect(function()
				setGameLocale(mine.LocaleId, true)
			end)
		end)
		useTranslator()
	end)
end

-- 다른 화면 모듈보다 먼저 (Main): 처음 만드는 글자부터 내 언어로
function Locale.start()
	if started then
		return
	end
	started = true
	startClock = os.clock()
	readLocale(false)
	apply() -- 게임 언어를 못 읽었어도 앱 언어로 정함
	Lang.onChanged(refreshAll)
	pcall(function()
		player:GetPropertyChangedSignal("LocaleId"):Connect(function()
			readLocale(true)
		end)
	end)
	pcall(function()
		LocalizationService:GetPropertyChangedSignal("RobloxLocaleId"):Connect(apply)
	end)
	fetchTranslator()

	-- 우리 화면(PlayerGui 아래 ScreenGui·SurfaceGui)은 로블록스 자동 번역을 끔
	task.spawn(function()
		local playerGui = player:WaitForChild("PlayerGui")
		for _, instance in ipairs(playerGui:GetDescendants()) do
			noAuto(instance)
		end
		playerGui.DescendantAdded:Connect(noAuto)
	end)

	-- 서버가 만든 글자 (봇 이름표·엘리베이터 버튼)
	ProximityPromptService.PromptShown:Connect(function(prompt: ProximityPrompt)
		localizePrompt(prompt)
	end)
	Workspace.DescendantAdded:Connect(function(instance: Instance)
		if instance.ClassName == "TextLabel" then
			task.defer(nameTag, instance) -- 글자가 다 들어온 뒤에
		elseif instance.ClassName == "ProximityPrompt" then
			task.defer(localizePrompt, instance :: ProximityPrompt)
		end
	end)
	task.defer(refreshAll)
end

return Locale
