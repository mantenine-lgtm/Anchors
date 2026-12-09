-- 주말 이벤트 안내 (Nick 12-09, Config.WeekendEvent): 이벤트 시간(한국 시각 금요일 저녁 ~ 일요일 24시) 동안 화면 위쪽 가운데
-- 안내 두 줄 바로 아래에 작은 띠를 띄웁니다.
-- - 이번 판이 2배면 (판이 시작할 때 서버가 다 차 있었음, RoundState 의 EventBoost) "주말 이벤트 2배 적용 중! 이번 판 코인·경험치 ×2"
-- - 아니면 서버 사람 수 / '다 참' 사람 수 (RoundState 의 EventNeed, 25명): 다 찬 채로 판이 시작하면 그 판이 2배
-- 이벤트 시간이 아니면 아무것도 안 보임. 조립 단계의 승무원은 조립 화면(BuildUi, 위 끝 82)이 이 자리를 덮으므로 숨김.
-- 충격파에 잡힌 뒤 엔딩(정산 전 약 3.5초)에도 숨김: '충격파에 따라잡혔습니다' 글자(Hud 의 EndLabel, 화면 높이 15% 자리)와 겹침.
-- 띠 하나 + 글자 하나라 가볍고(폰), 글자는 바뀔 때만 다시 씀.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Lang = require(Shared:WaitForChild("Lang"))

local State = require(script.Parent:WaitForChild("State"))
local Ui = require(script.Parent:WaitForChild("Ui"))

local EventBanner = {}

local C = Ui.Colors
-- 자리 (기준 화면 1280x720 단위): 위쪽 가운데 안내 두 줄(Hud, 4 ~ 78) 바로 아래. 아래 끝 102 는 정산 판 위 끝((720 - 516) / 2)과 같음.
-- 너비 540 이면 오른쪽 끝(가운데 + 270)이 오른쪽 위 이번 비행 '+N' 줄(화면 오른쪽 끝에서 350 안쪽부터)에 닿지 않음 (가로 1280 에서 20 띄움)
EventBanner.Top = 80
EventBanner.Width = 540
EventBanner.Height = 22
local TEXT_SIZE = 18
local TEXT_MIN = 11
local TEXT_PAD = 10 -- 글자와 띠 양옆 끝 사이

local holder: Frame
local label: TextLabel
local stroke: UIStroke
local shownText = ""
local shownBoost = false

-- 서버에 있는 사람 수 (봇은 Players 에 없음)
local function humans(): number
	return #Players:GetPlayers()
end

-- 지금 띄울 글자와 이번 판이 2배인지. 이벤트 시간이 아니면 nil
function EventBanner.text(): (string?, boolean)
	if not State.flag("EventOn") then
		return nil, false
	end
	local boost = State.eventBoost()
	if boost > 1 and State.phase() ~= "Join" then
		local times = math.floor(boost + 0.5)
		return Lang.f("주말 이벤트 %d배 적용 중! 이번 판 코인·경험치 ×%d", times, times), true
	end
	local need = State.number("EventNeed")
	if need < 1 then
		need = Config.WeekendEvent.FullPlayers
	end
	local count = math.min(humans(), need)
	local times = Config.WeekendEvent.Multiplier
	if State.phase() == "Join" then
		return Lang.f("주말 이벤트 · 서버 %d/%d명이 다 차면 코인·경험치 %d배", count, need, times), false
	end
	-- 판이 이미 시작됨: 지금 다 차도 2배는 다음 판부터 (판이 시작할 때 정함)
	return Lang.f("주말 이벤트 · 서버 %d/%d명이 다 차면 다음 판 코인·경험치 %d배", count, need, times), false
end

function EventBanner.init()
	local _, root = Ui.screen("RoflyEvent", 9)
	holder = Ui.frame(root, "EventBanner", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, EventBanner.Top),
		Size = UDim2.fromOffset(EventBanner.Width, EventBanner.Height),
		BackgroundTransparency = 0.3,
		Visible = false,
	})
	Ui.corner(holder, 11) -- 높이 22 의 절반: 양 끝이 둥근 띠
	stroke = Ui.stroke(holder, C.Yellow, 1.5, 0.35)
	label = Ui.label(holder, "Text", "", TEXT_SIZE, {
		Position = UDim2.fromOffset(TEXT_PAD, 0),
		Size = UDim2.new(1, -2 * TEXT_PAD, 1, 0),
		TextColor3 = C.Yellow,
		TextStrokeTransparency = 0.45,
	})
	Lang.onChanged(function()
		shownText = "" -- 언어가 바뀌면 다음 프레임에 다시 씀
	end)
end

function EventBanner.update(_dt: number)
	local text, boosted = EventBanner.text()
	local phase = State.phase()
	local covered = (phase == "Build" and State.role() == "Crew") -- 조립 화면이 이 자리를 덮음
		or (phase == "Flight" and not State.flying()) -- 엔딩: 위쪽의 '따라잡혔습니다' 글자 자리
	local visible = text ~= nil and not covered
	holder.Visible = visible
	if not visible or text == nil then
		return
	end
	if text ~= shownText then
		shownText = text
		label.Text = text
		-- 칸 너비에 맞춰 글자를 줄임 (한국어도: 사람 수 숫자가 길어질 수 있음)
		label.TextSize = Ui.fitAny(text, TEXT_SIZE, TEXT_MIN, EventBanner.Width - 2 * TEXT_PAD, EventBanner.Height)
	end
	if boosted ~= shownBoost then
		shownBoost = boosted
		-- 2배 판: 금빛 띠에 흰 글자 (멀리서도 '지금 2배'로 보이게). 아니면 어두운 띠에 노란 글자
		holder.BackgroundColor3 = if boosted then Color3.fromRGB(150, 98, 10) else C.Panel
		holder.BackgroundTransparency = if boosted then 0.15 else 0.3
		label.TextColor3 = if boosted then C.White else C.Yellow
		stroke.Transparency = if boosted then 0 else 0.35
	end
end

return EventBanner
