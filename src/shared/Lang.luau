--!strict
-- 화면 글자 번역 (Nick 11-30 "사용 언어에 따라 맞게 UI 번역해서 보여줄것").
--
-- 코드에는 한국어 원문을 그대로 쓰고 감쌉니다:
--   Lang.t("탑승")                         -- 글자 하나
--   Lang.t("영웅", "award")                -- 같은 원문을 뜻에 따라 다르게 (영어 표 키 "award|영웅", 없으면 "영웅")
--   Lang.f("감사 %d", count)               -- string.format 과 같은 틀 (%s %d %.1f %%). 영어 틀은 %2$s 처럼 차례를 바꿀 수 있음
--   Lang.msg(text, ...)                    -- 서버가 보낸 안내 (틀 + 값. 값이 없으면 글자 하나)
-- 영어는 LangEn(화면 글자)·LangCatalogEn(부품 도감 180종)에 '원문 → 영어'로 적습니다. 원문을 바꾸면 영어도 같이 바꿔야
-- 영어 화면에 한글이 안 남습니다 (검사기 lang 묶음이 찾아냄).
--
-- 언어: client/Locale 이 정해서 넣음 (Lang.setLocale. 내 Roblox 앱 언어가 한국어(ko-…)면 한국어, 그 밖에는 영어. Nick 12-05).
-- 한국어면 원문 그대로(예전과 똑같이 string.format), 그 밖의 언어는 영어. 번역기(Lang.setTranslator)를 넣어 주면
-- 한국어·영어가 아닌 언어(일본어·스페인어 등)는 영어 글자를 로블록스 번역기로 한 번 더 바꾸고, 번역이 없으면 영어 그대로
-- (지금은 Locale 이 번역기를 넣지 않음: 영어 그대로. Nick 12-05 "영어만 넣자").
-- 틀(%s 등)은 번역기에 {1} {2} 꼴로 넘기고, 번역 결과에 {n} 이 모두 남아 있을 때만 씁니다 (깨진 번역은 영어로).
-- 서버(그리고 Roblox 없이 도는 검사)는 늘 한국어. 서버는 한국어 틀 + 값을 보내고, 받는 화면이 각자 번역합니다.
-- 값 중 글자(부품·부스터·행성 이름, 봇 이름 등)도 원문이면 같이 번역합니다 (Lang.arg).
-- 폰 사양: 표 찾기만 하고, 틀은 한 번 풀어 둔 것을 다시 씀. Lua 글자 패턴은 쓰지 않음 (검사기 실행기가 못 돌림).

local LangCatalogEn = require(script.Parent.LangCatalogEn)
local LangEn = require(script.Parent.LangEn)

local Lang = {}

Lang.Code = "ko" -- 화면 글자 언어: "ko" 한국어(원문) | "en" 영어 (그 밖의 언어도 영어 + 번역기)
Lang.Locale = "ko-kr" -- 플레이어 언어 그대로 (소문자)

-- 원문 → 영어 (화면 글자 + 부품 도감)
local EN: { [string]: string } = {}
for source, text in pairs(LangEn) do
	EN[source] = text
end
for source, text in pairs(LangCatalogEn) do
	EN[source] = text
end
Lang.En = EN

-- 숫자를 넣어 만든 이름 (표에 그대로 없을 때만 봄): 원문 앞·뒤, 영어 앞·뒤 (가운데는 숫자)
Lang.Numbered = {
	{ "봇 ", "", "Bot ", "" }, -- 봇 이름 (서버 Bots.name)
	{ "부스터 ", "개", "", " boosters" }, -- 구원자가 쓴 부스터 여러 개 (서버 Round 정산)
}

local function isDigits(text: string): boolean
	if text == "" then
		return false
	end
	for i = 1, #text do
		local b = string.byte(text, i)
		if b < 48 or b > 57 then
			return false
		end
	end
	return true
end

-- text 가 앞 + 숫자 + 뒤 꼴이면 그 숫자 글자
local function numbered(text: string, front: string, back: string): string?
	if #text <= #front + #back or string.sub(text, 1, #front) ~= front then
		return nil
	end
	if back ~= "" and string.sub(text, -#back) ~= back then
		return nil
	end
	local middle = string.sub(text, #front + 1, #text - #back)
	return if isDigits(middle) then middle else nil
end

-- 뜻 구분 키 ("award|영웅") → 원문 ("영웅"): 앞이 영문자이고 | 가 있으면 그 뒤
local function plainKey(source: string): string
	for i = 1, #source do
		local b = string.byte(source, i)
		if b == 124 then -- |
			return if i > 1 then string.sub(source, i + 1) else source
		end
		if not ((b >= 65 and b <= 90) or (b >= 97 and b <= 122)) then
			return source
		end
	end
	return source
end

-- 영어(또는 번역한 글자) → 원문. 언어가 바뀔 때 이미 떠 있는 글자를 다시 번역하는 데 씀 (Lang.source)
local reverse: { [string]: string } = {}
for source, text in pairs(EN) do
	if reverse[text] == nil then
		reverse[text] = plainKey(source)
	end
end

-- 한국어·영어가 아닌 언어의 번역기 (client/Locale 이 넣음): 영어 글자 → 그 언어 (없으면 nil)
local translator: ((string) -> string?)? = nil
local translated: { [string]: string | false } = {} -- 번역기 결과 (영어 틀 → 번역, 못 쓰면 false)

type Listener = () -> ()
local listeners: { Listener } = {}

local function notify()
	for _, listener in ipairs(listeners) do
		local ok, message = pcall(listener)
		if not ok then
			warn("[ROFLY] 언어 바꾸기 오류: " .. tostring(message))
		end
	end
end

-- 플레이어 언어로 화면 언어를 정함. 바뀌었으면 true (듣는 쪽들을 부름)
function Lang.setLocale(localeId: string?): boolean
	local locale = string.lower(if type(localeId) == "string" and localeId ~= "" then localeId else "ko-kr")
	local code = if string.sub(locale, 1, 2) == "ko" then "ko" else "en"
	local changed = code ~= Lang.Code or locale ~= Lang.Locale
	Lang.Code = code
	Lang.Locale = locale
	if changed then
		table.clear(translated)
		notify()
	end
	return changed
end

-- 한국어·영어가 아닌 언어일 때 영어 글자를 그 언어로 바꾸는 함수 (nil 이면 영어 그대로)
function Lang.setTranslator(fn: ((string) -> string?)?)
	translator = fn
	table.clear(translated)
	notify()
end

-- 영어 위에 번역기를 한 번 더 쓰는지 (한국어·영어가 아닌 언어 + 번역기 있음)
function Lang.usesTranslator(): boolean
	return translator ~= nil and Lang.Code == "en" and string.sub(Lang.Locale, 1, 2) ~= "en"
end

-- 언어나 번역기가 바뀌면 부름 (화면을 다시 번역)
function Lang.onChanged(listener: Listener)
	table.insert(listeners, listener)
end

-- ------------------------------------------------------------ 틀 (%s %d %.1f %% / %2$s)
-- 틀을 글자 조각과 자리 조각으로 한 번 풀어 둠: { 글자 } 또는 { index, flags, conv }
type Piece = { text: string?, index: number, flags: string, conv: string }
local parsed: { [string]: { Piece } } = {}

local function isLetter(b: number?): boolean
	return b ~= nil and ((b >= 65 and b <= 90) or (b >= 97 and b <= 122))
end

local PERCENT, DOLLAR, DOT = 37, 36, 46

local function isDigitByte(b: number?): boolean
	return b ~= nil and b >= 48 and b <= 57
end

local function isFlagByte(b: number?): boolean
	-- - + 공백 # 0~9 .
	return b ~= nil and (b == 45 or b == 43 or b == 32 or b == 35 or b == DOT or isDigitByte(b))
end

-- 글자 단위가 아니라 바이트로 훑음 (한글이 섞여도 string.sub 과 자리가 맞게)
local function parse(template: string): { Piece }
	local cached = parsed[template]
	if cached then
		return cached
	end
	local pieces: { Piece } = {}
	local seq = 0
	local n = #template
	local runFrom = 1 -- 아직 조각으로 안 넣은 글자의 시작
	local buffer: { string } = {}
	local function flush()
		if #buffer > 0 then
			table.insert(pieces, { text = table.concat(buffer), index = 0, flags = "", conv = "" })
			table.clear(buffer)
		end
	end
	local i = 1
	while i <= n do
		if string.byte(template, i) ~= PERCENT then
			i += 1
		else
			if i > runFrom then
				table.insert(buffer, string.sub(template, runFrom, i - 1))
			end
			if string.byte(template, i + 1) == PERCENT then
				table.insert(buffer, "%")
				i += 2
			else
				-- %[번호$][flags][width][.precision]conv
				local j = i + 1
				while isDigitByte(string.byte(template, j)) do
					j += 1
				end
				local index: number? = nil
				if j > i + 1 and string.byte(template, j) == DOLLAR then
					index = tonumber(string.sub(template, i + 1, j - 1))
					j += 1
				else
					j = i + 1
				end
				local flagsFrom = j
				while isFlagByte(string.byte(template, j)) do
					j += 1
				end
				if isLetter(string.byte(template, j)) then
					if index == nil then
						seq += 1
						index = seq
					end
					flush()
					table.insert(pieces, {
						index = index :: number,
						flags = string.sub(template, flagsFrom, j - 1),
						conv = string.sub(template, j, j),
					})
					i = j + 1
				else
					table.insert(buffer, "%") -- 자리가 아닌 % 는 그대로
					i += 1
				end
			end
			runFrom = i
		end
	end
	if runFrom <= n then
		table.insert(buffer, string.sub(template, runFrom))
	end
	flush()
	parsed[template] = pieces
	return pieces
end

local function formatOne(flags: string, conv: string, value: any): string
	if conv == "s" then
		return string.format("%" .. flags .. "s", tostring(value))
	end
	local number = if type(value) == "number" then value else tonumber(value) or 0
	local ok, text = pcall(string.format, "%" .. flags .. conv, number)
	return if ok then text else tostring(value)
end

-- string.format 과 같지만 %2$s 처럼 차례를 바꿀 수 있음
function Lang.format(template: string, args: { any }): string
	local out = {}
	for _, piece in ipairs(parse(template)) do
		table.insert(out, if piece.text then piece.text else formatOne(piece.flags, piece.conv, args[piece.index]))
	end
	return table.concat(out)
end

-- 틀의 자리들 (차례대로): { index, flags, conv }
function Lang.specs(template: string): { Piece }
	local found = {}
	for _, piece in ipairs(parse(template)) do
		if piece.text == nil then
			table.insert(found, piece)
		end
	end
	return found
end

-- 영어 틀 → 번역기용 {1} {2} 꼴 (자리 수도 돌려줌)
function Lang.toBraces(template: string): (string, number)
	local out = {}
	local slots = 0
	for _, piece in ipairs(parse(template)) do
		if piece.text then
			table.insert(out, piece.text)
		else
			table.insert(out, "{" .. piece.index .. "}")
			slots = math.max(slots, piece.index)
		end
	end
	return table.concat(out), slots
end

-- 번역 결과의 {n} 을 값으로. 번역 글자는 한 번 풀어 둠: { 글자 } 또는 { index = n }
local OPEN, CLOSE = 123, 125
local braced: { [string]: { Piece } } = {}

local function parseBraces(text: string): { Piece }
	local cached = braced[text]
	if cached then
		return cached
	end
	local pieces: { Piece } = {}
	local n = #text
	local runFrom = 1
	local i = 1
	while i <= n do
		local j = i + 1
		if string.byte(text, i) == OPEN then
			while isDigitByte(string.byte(text, j)) do
				j += 1
			end
		end
		if string.byte(text, i) == OPEN and j > i + 1 and string.byte(text, j) == CLOSE then
			if i > runFrom then
				table.insert(pieces, { text = string.sub(text, runFrom, i - 1), index = 0, flags = "", conv = "" })
			end
			table.insert(pieces, { index = tonumber(string.sub(text, i + 1, j - 1)) :: number, flags = "", conv = "" })
			i = j + 1
			runFrom = i
		else
			i += 1
		end
	end
	if runFrom <= n then
		table.insert(pieces, { text = string.sub(text, runFrom), index = 0, flags = "", conv = "" })
	end
	braced[text] = pieces
	return pieces
end

local function fillBraces(text: string, bySlot: { [number]: Piece }, args: { any }): string
	local out = {}
	for _, piece in ipairs(parseBraces(text)) do
		local spec = if piece.text == nil then bySlot[piece.index] else nil
		if piece.text then
			table.insert(out, piece.text)
		elseif spec then
			table.insert(out, formatOne(spec.flags, spec.conv, args[spec.index]))
		else
			table.insert(out, "{" .. piece.index .. "}")
		end
	end
	return table.concat(out)
end

-- 번역기로 영어 글자 하나(틀이면 {n} 꼴)를 그 언어로. 못 쓰면 nil
local function viaTranslator(english: string, slots: number): string?
	local cached = translated[english]
	if cached ~= nil then
		return if cached == false then nil else cached
	end
	local result: string? = nil
	local fn = translator
	if fn then
		local ok, out = pcall(fn, english)
		if ok and type(out) == "string" and out ~= "" and out ~= english then
			result = out
			for index = 1, slots do
				if string.find(out, "{" .. index .. "}", 1, true) == nil then
					result = nil -- 자리가 빠진 번역은 안 씀
					break
				end
			end
		end
	end
	translated[english] = if result then result else false
	if result and reverse[result] == nil then
		reverse[result] = reverse[english] or english
	end
	return result
end

-- ------------------------------------------------------------ 번역
-- 원문 → 지금 언어 (영어가 없으면 원문 그대로). context 는 같은 원문이 뜻에 따라 다를 때 (영어 표 키 "context|원문")
function Lang.t(source: string, context: string?): string
	if Lang.Code == "ko" or type(source) ~= "string" then
		return source
	end
	local english = if context then EN[context .. "|" .. source] or EN[source] else EN[source]
	if english == nil then
		for _, rule in ipairs(Lang.Numbered) do
			local digits = numbered(source, rule[1], rule[2])
			if digits then
				english = rule[3] .. digits .. rule[4]
				break
			end
		end
	end
	if english == nil then
		return source
	end
	if Lang.usesTranslator() then
		return viaTranslator(english, 0) or english
	end
	return english
end

-- 값으로 들어온 글자: 원문이면 번역 (이름·숫자 글자는 그대로)
function Lang.arg(value: any): any
	if Lang.Code == "ko" or type(value) ~= "string" then
		return value
	end
	return Lang.t(value)
end

-- 사람 이름 ("봇 3" → "Bot 3", 사람은 그대로)
function Lang.name(name: any): string
	return tostring(Lang.arg(tostring(name)))
end

-- 틀 + 값. 한국어는 string.format 그대로
function Lang.f(template: string, ...: any): string
	if Lang.Code == "ko" then
		return string.format(template, ...)
	end
	local args = table.pack(...)
	for index = 1, args.n do
		args[index] = Lang.arg(args[index])
	end
	local english = EN[template] or template
	if Lang.usesTranslator() then
		local braces, slots = Lang.toBraces(english)
		local other = viaTranslator(braces, slots)
		if other then
			local bySlot: { [number]: Piece } = {}
			for _, piece in ipairs(Lang.specs(english)) do
				bySlot[piece.index] = piece
			end
			return fillBraces(other, bySlot, args)
		end
	end
	return Lang.format(english, args)
end

-- 서버가 보낸 안내: 틀 + 값 (값이 없으면 글자 하나)
function Lang.msg(text: any, ...: any): string
	if type(text) ~= "string" then
		return tostring(text)
	end
	if select("#", ...) == 0 then
		return Lang.t(text)
	end
	return Lang.f(text, ...)
end

-- 지금 언어로 보이는 글자 → 원문 (모르면 nil). 언어가 바뀔 때 떠 있는 글자를 다시 번역하는 데 씀
function Lang.source(shown: string): string?
	if EN[shown] ~= nil then
		return shown -- 이미 원문
	end
	local found = reverse[shown]
	if found then
		return found
	end
	for _, rule in ipairs(Lang.Numbered) do
		if numbered(shown, rule[1], rule[2]) then
			return shown -- 이미 원문 ("봇 3")
		end
		local digits = numbered(shown, rule[3], rule[4])
		if digits then
			return rule[1] .. digits .. rule[2]
		end
	end
	return nil
end

-- 원문에 영어가 있는지 (검사용)
function Lang.has(source: string): boolean
	return EN[source] ~= nil
end

return Lang
