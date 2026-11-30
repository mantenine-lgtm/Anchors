-- 화면 언어 정하기 (Nick 11-30 "사용 언어에 따라 맞게 UI 번역해서 보여줄것"). 번역 자체는 shared/Lang.
--
-- 1. 내 언어(Player.LocaleId)로 Lang 언어를 정함: 한국어면 한국어, 그 밖에는 영어.
--    게임 안 설정에서 언어를 바꾸면(LocaleId 가 바뀜) 떠 있는 글자도 다시 번역함 (숫자가 든 글자는 다음 갱신 때).
-- 2. 한국어·영어가 아닌 언어: 로블록스 번역기(GetTranslatorForPlayerAsync)를 받아 영어 글자를 그 언어로 한 번 더 바꿈.
--    번역기는 게임의 번역 표(Creator Dashboard › Localization, 자동 번역)에 그 글자가 있을 때만 바꾸고, 없으면 영어 그대로.
-- 3. 로블록스 자동 번역(AutoLocalize)은 우리 화면에서 끔: 우리가 직접 번역한 글자를 다시 건드리거나, 자동 글자 수집(ATC)이
--    숫자가 든 글자를 잔뜩 모으지 않게. 대신 2번처럼 영어 틀({1} 꼴)로 번역기를 씀.
-- 4. 서버가 만든 글자: 엘리베이터 버튼(ProximityPrompt)과 봇 이름표는 각자 화면에서 번역.
-- 폰 사양: 글자를 새로 그리지 않고 Text 만 바꿈. 화면 전체를 도는 일은 언어가 바뀔 때만.

local LocalizationService = game:GetService("LocalizationService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Lang = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Lang"))

local Locale = {}

local player = Players.LocalPlayer
local started = false
local translatorFor = "" -- 번역기를 받은 언어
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

-- 한국어·영어가 아닌 언어면 로블록스 번역기를 받아 둠 (한 번만, 오래 걸려도 화면은 영어로 먼저 뜸)
local function fetchTranslator()
	local locale = Lang.Locale
	local base = string.sub(locale, 1, 2)
	if base == "ko" or base == "en" then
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
	task.spawn(function()
		local ok, translator = pcall(function()
			return LocalizationService:GetTranslatorForPlayerAsync(player)
		end)
		if not ok or translator == nil or translatorFor ~= locale then
			return
		end
		Lang.setTranslator(function(text: string): string?
			return (translator :: Translator):Translate(game, text)
		end)
	end)
end

local function readLocale()
	local ok, localeId = pcall(function()
		return player.LocaleId
	end)
	Lang.setLocale(if ok and type(localeId) == "string" then localeId else nil)
	fetchTranslator()
end

-- 다른 화면 모듈보다 먼저 (Main): 처음 만드는 글자부터 내 언어로
function Locale.start()
	if started then
		return
	end
	started = true
	readLocale()
	Lang.onChanged(refreshAll)
	pcall(function()
		player:GetPropertyChangedSignal("LocaleId"):Connect(readLocale)
	end)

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
