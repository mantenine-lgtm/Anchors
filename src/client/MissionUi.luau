-- 방향 미션: 화면에 뜬 순서대로 방향 버튼(+점프)을 누릅니다. 멀리 갈수록 입력이 많아지고(Config.Mission.ByStage, 3 → 8개),
-- 입력 칸은 미션 판 너비에 맞춰 줄어듭니다. 연타 미션의 성공 기준(10 → 20번)은 서버가 정하고 판정합니다(화면에는 안 보임).
-- 입력: 화면 버튼(터치·마우스), 키보드(방향키·WASD·스페이스), 게임패드(십자키·A).
-- 결과는 팀 전체 성공률만 보여 주고, 내 결과는 나에게만 보입니다.
-- 승무원은 선실을 걸어다니다가, 미션이 뜨면 입력을 끝낼 때까지(또는 시간이 끝날 때까지) 그 자리에 멈춥니다
-- (State.missionInput → CameraRig 가 걷기·점프를 잠금). 터치 기기는 그동안만 이동 스틱 대신 미션 버튼이 뜹니다.
--
-- 연타 미션(Config.Tap, Nick 11-28): 화면 양옆에 ← · → 화살표가 그려진 큰 '연타!' 버튼 두 개가 뜨고(양손 엄지용), 정해진
-- 시간 동안 그 버튼이나 키보드 ← → 키(A·D, 게임패드 십자키 좌우도 됨. 스페이스는 안 셈)를 빠르게 누릅니다. ← 는 왼쪽 버튼,
-- → 는 오른쪽 버튼을 누른 것과 같습니다. 왼쪽·오른쪽을 번갈아 눌러야 셉니다(Config.Tap.AlternateSides, Nick 11-29): 같은 쪽을
-- 연달아 누르면 안 세고 그 버튼이 빨갛게 번쩍이며, 다음에 누를 쪽 버튼이 밝게(방금 누른 쪽은 흐리게) 보입니다.
-- 내가 누르면 그 버튼이 눌려 들어가며 금빛 고리가 퍼지고, 다른 사람이 누른 만큼
-- (서버가 알리는 합계가 오른 만큼)은 두 버튼 위에 하늘색 작은 고리가 톡톡 터지며 버튼이 들썩입니다.
-- 미션 입력 중에는 ← → 키가 기본 카메라를 돌리지 않게 막습니다(연타로 마구 누르면 화면이 흔들리므로).
-- 누른 횟수는 서버에 모아서 SendInterval 초마다 누적 횟수만 보냅니다(원격 호출이 몰리지 않게).
-- 아래 미션 판에는 채워지는 게이지 하나만 있습니다(Nick 12-09: 전원의 클릭 수 같은 숫자는 안 보여 주고 바만). 게이지는 로켓 전체
-- 연타 합계의 단계(합계가 두 배가 될 때마다 1단계)이고, 단계가 높을수록 그 미션의 가속이 커집니다. 합계·내 횟수·단계·가속 숫자는
-- 미션 중에도, 결과 줄에도 안 띄웁니다(결과는 방향 미션과 같은 팀 성공률·콤보·내 성공/실패). 계산은 서버가 예전 그대로 합니다.
-- 이펙트는 고리 Frame 몇 개를 돌려 쓰고 트윈 없이 매 프레임 크기만 바꿔서 폰에서도 가볍습니다.

local ContextActionService = game:GetService("ContextActionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Fmt = require(Shared:WaitForChild("Fmt"))
local Lang = require(Shared:WaitForChild("Lang"))
local Net = require(Shared:WaitForChild("Net"))
local TapMission = require(Shared:WaitForChild("TapMission"))

local State = require(script.Parent:WaitForChild("State"))
local Ui = require(script.Parent:WaitForChild("Ui"))

local MissionUi = {}

local C = Ui.Colors

local KEY_MAP: { [Enum.KeyCode]: string } = {
	[Enum.KeyCode.Up] = "Up",
	[Enum.KeyCode.W] = "Up",
	[Enum.KeyCode.DPadUp] = "Up",
	[Enum.KeyCode.Left] = "Left",
	[Enum.KeyCode.A] = "Left",
	[Enum.KeyCode.DPadLeft] = "Left",
	[Enum.KeyCode.Right] = "Right",
	[Enum.KeyCode.D] = "Right",
	[Enum.KeyCode.DPadRight] = "Right",
	[Enum.KeyCode.Down] = "Down",
	[Enum.KeyCode.S] = "Down",
	[Enum.KeyCode.DPadDown] = "Down",
	[Enum.KeyCode.Space] = "Jump",
	[Enum.KeyCode.ButtonA] = "Jump",
}

type Mission = {
	id: number,
	sequence: { string },
	limit: number,
	closeAt: number,
	index: number, -- 다음에 눌러야 할 칸
	touched: boolean,
	finished: boolean, -- 입력이 끝났거나 시간이 지남
	success: boolean,
	slots: { Frame },
}

-- 연타 미션 (내 화면)
type Tap = {
	id: number,
	limit: number,
	closeAt: number,
	count: number, -- 내가 누른 횟수 (누르면 바로 늘어남. 화면에는 안 띄우고 서버에만 보냄)
	sent: number, -- 서버에 마지막으로 보낸 누적 횟수
	sentAt: number, -- 마지막으로 보낸 때 (os.clock)
	finished: boolean, -- 시간이 끝남
	shown: number, -- 화면에 보이는 로켓 전체 합계 (줄어들지 않음)
	level: number, -- 화면에 보이는 단계 (정수)
	others: number, -- 지금까지 본 다른 사람들의 횟수 (서버 합계 − 내가 보낸 횟수, 줄어들지 않음)
	lastSide: number, -- 마지막으로 센 버튼 (0 아직 없음, 1 왼쪽, 2 오른쪽). AlternateSides 면 다음에는 반대쪽만 셈
}

-- 연타 버튼 위에 퍼지는 고리 하나 (돌려 씀)
type Ring = {
	frame: Frame,
	stroke: UIStroke,
	born: number, -- 생긴 때 (os.clock)
	life: number, -- 사라지기까지 초
	from: number, -- 처음 지름 (버튼 지름에 대한 비율)
	to: number, -- 마지막 지름
}

local root: Frame
local panel: Frame
local titleLabel: TextLabel
local slotRow: Frame
local timerBack: Frame
local timerFill: Frame
local resultLabel: TextLabel
local ownLabel: TextLabel
local padFrame: Frame
local jumpButton: TextButton
local tapBox: Frame
local tapFill: Frame
local tapGaugeStroke: UIStroke
-- 연타 버튼 하나 (양옆에 두 개)
type TapPad = {
	button: TextButton,
	scale: UIScale,
	stroke: UIStroke,
	arrow: Frame,
	word: TextLabel,
	hint: TextLabel,
	rings: { Ring },
	ringNext: number,
	myDepth: number, -- 내가 누르면 1, 곧 0 으로 (버튼이 눌려 들어가고 금빛으로 번쩍)
	otherDepth: number, -- 다른 사람이 누르면 OTHER_DEPTH, 곧 0 으로 (버튼이 살짝 들썩)
	lastMyRing: number,
	wrong: number, -- 같은 쪽을 연달아 누르면 1, 곧 0 으로 (안 세고 테두리·화살표가 빨갛게 번쩍)
	look: string, -- 지금 칠한 화살표 색: "next" 다음에 누를 쪽(노랑), "wait" 방금 누른 쪽(흐림), "wrong" (빨강)
}
local tapPads: { TapPad } = {} -- 1 = 왼쪽(TapLeft), 2 = 오른쪽(TapRight)
local TAP_KEY_SIDE: { [string]: number } = { Left = 1, Right = 2 } -- 연타 미션에서 세는 키(KEY_MAP 의 이름) -> 누른 버튼
local TAP_KEY_HINT = { "또는 ← 키", "또는 → 키" }
local SINK_ACTION = "RoflyMissionArrowKeys"
local sinkingKeys = false

local mission: Mission? = nil
local tap: Tap? = nil
local pauseSeen = 0 -- 마지막으로 미션 판을 거둔 층 돌파 뽑기 멈춤 (RoundState.MissionPauseUntil 값)
local hideAt = 0 -- 이 시각(os.clock)이 지나면 판을 숨김
local lastCombo = 0
local usedTouch = false -- 화면을 한 번이라도 터치했는지
local appear = 1 -- 버튼이 뜰 때 0 에서 1 로 (작게 시작해 커지며 나타남)
local otherQueue = 0 -- 다른 사람이 누른 횟수 중 아직 이펙트로 안 보여 준 것
local otherFrac = 0
local tapFlash = 0 -- 단계가 오를 때 1, 곧 0 으로 (게이지 테두리가 번쩍)
local lastTapSound = 0
local lastLevelSound = 0
local lastOtherRing = 0
local TAP_SOUND_GAP = 0.08 -- 누르는 소리는 이 간격보다 자주 내지 않음
local LEVEL_SOUND_GAP = 0.5
local RING_COUNT = 7 -- 버튼마다 돌려 쓰는 고리 수
local MY_RING_GAP = 0.03 -- 내 고리는 이 간격보다 자주 만들지 않음
local OTHER_RING_GAP = 0.05 -- 다른 사람 고리는 1초에 20개까지 (나머지는 버튼 들썩임으로만)
local OTHER_DEPTH = 0.55
local WRONG_SECONDS = 0.25 -- 같은 쪽을 연달아 눌렀을 때 빨갛게 번쩍이는 시간

-- 화면 버튼(방향·점프)은 터치 기기에서만 보여 줌. 키보드가 있으면 화면을 가리지 않게 숨김.
local function wantsPad(): boolean
	return usedTouch or UserInputService.TouchEnabled or not UserInputService.KeyboardEnabled
end

local function promptText(): string
	if wantsPad() then
		return Lang.t("순서대로 누르세요!")
	end
	return Lang.t("순서대로 누르세요! (방향키 · 점프는 스페이스)")
end

-- 크기·자리 (기준 화면 픽셀). Nick 12-09 "UI가 너무 난잡해, 화면 잘 보이도록 크기나 배치 변경": 미션 판(Ui.Bottom 480x128)·
-- 입력 칸·연타 버튼·방향 버튼·점프 버튼을 줄여 화면 아래쪽 3D 화면이 더 보이게
local TOUCH_ONLY = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local SLOT = 62 -- 입력 칸 크기
local GAP = 9
local SLOT_MARGIN = 14 -- 입력이 많으면 칸 줄이 미션 판 양옆에서 이만큼 안쪽에 들어가게 칸을 줄임 (8개면 칸 50·틈 7)
local SLOT_Y = 32 -- 입력 칸 줄의 위 끝 (미션 판 위 끝에서): 제목 줄(아래 끝 28) 아래
local TITLE_SIZE = 18
local TIMER_HEIGHT = 10
local TIMER_BOTTOM = 8 -- 미션 판 아래 끝 ~ 남은 시간 막대 아래 끝
-- 양옆 연타 버튼 지름: 손가락 기기는 엄지로 누르기 좋게 150, 키보드 기기(← → 키로 누름)는 124. 화면 구석에서 TAP_EDGE 띄움
local TAP_BUTTON = if TOUCH_ONLY then 150 else 124
local TAP_EDGE = 24
local TAP_GAUGE_HEIGHT = 34 -- 연타 게이지 높이 (미션 판 안)
local TAP_GAUGE_Y = 69 -- 연타 게이지 가운데의 높이 (미션 판 위 끝에서): 제목 줄(아래 끝 28)과 남은 시간 막대(위 끝 110) 사이 가운데
local PAD_SIZE = 216 -- 방향 버튼 네 개를 담는 칸 (손가락 기기, 왼쪽 아래)
local PAD_BUTTON = 68
local JUMP_SIZE = 120 -- 점프 버튼 (손가락 기기, 오른쪽 아래)
local TAP_BASE = Color3.fromRGB(44, 36, 16) -- 연타 버튼 바탕 (어두운 금색)

local function slotColor(slot: Frame, color: Color3, mark: Color3)
	slot.BackgroundColor3 = color
	local arrow = slot:FindFirstChild("Arrow")
	if arrow then
		Ui.tint(arrow, mark)
	end
	local text = slot:FindFirstChild("Text")
	if text and text:IsA("TextLabel") then
		text.TextColor3 = mark
	end
end

local function resetSlots(m: Mission)
	for _, slot in ipairs(m.slots) do
		slotColor(slot, C.PanelLight, C.Text)
		Ui.raise(slot, true) -- 눌렸던 칸이 다시 올라옴
	end
end

-- 입력 칸 줄: 멀리 가서 입력이 많아지면(Config.Mission.ByStage) 미션 판 안에 들어가게 칸과 틈을 같은 비율로 줄임.
-- 칸 줄 높이는 그대로(SLOT)라 판의 다른 줄 자리는 안 바뀌고, 줄인 칸은 그 줄 가운데에 놓임
local function buildSlots(sequence: { string }): { Frame }
	slotRow:ClearAllChildren()
	local count = #sequence
	local room = panel.Size.X.Offset - SLOT_MARGIN * 2
	local fit = math.min(1, (room + GAP) / math.max(count * (SLOT + GAP), 1))
	local size = math.floor(SLOT * fit)
	local gap = math.floor(GAP * fit)
	local width = count * size + (count - 1) * gap
	slotRow.Size = UDim2.fromOffset(width, SLOT)
	local slots: { Frame } = {}
	for i, key in ipairs(sequence) do
		local slot = Ui.frame(slotRow, "Slot" .. i, {
			Position = UDim2.fromOffset((i - 1) * (size + gap), math.floor((SLOT - size) / 2)),
			Size = UDim2.fromOffset(size, size),
			BackgroundColor3 = C.PanelLight,
			BackgroundTransparency = 0,
		})
		Ui.corner(slot, math.floor(12 * fit))
		Ui.emboss(slot, "Key") -- 자판 키처럼 볼록하게. 맞게 누르면 눌린 키처럼 들어감 (press)
		if key == "Jump" then
			Ui.label(slot, "Text", Lang.t("점프"), math.floor(SLOT * 0.33 * fit), {})
		else
			Ui.arrow(slot, key, C.Text)
		end
		slots[i] = slot
	end
	return slots
end

local function showPanel(seconds: number)
	if not panel.Visible then
		Ui.pop(panel, 0.94) -- 판이 나타날 때 살짝 커지며 톡
	end
	panel.Visible = true
	hideAt = os.clock() + seconds
end

-- ------------------------------------------------------------ 연타 미션
local function tapPrompt(): string
	local alternate = Config.Tap.AlternateSides
	if wantsPad() then
		return if alternate then Lang.t("연타! 양옆 버튼을 번갈아 빠르게!") else Lang.t("연타! 양옆 버튼을 다 같이 빠르게!")
	end
	return if alternate then Lang.t("연타! ← → 키나 양옆 버튼을 번갈아 빠르게!") else Lang.t("연타! ← → 키나 양옆 버튼을 빠르게!")
end

-- 고리 하나를 띄움. mine 이면 버튼 둘레에서 크게 퍼지는 금빛 고리, 아니면 버튼 위 아무 데서나 톡 터지는 하늘색 작은 고리
local function ring(pad: TapPad, mine: boolean)
	local r = pad.rings[pad.ringNext]
	if r == nil then
		return
	end
	pad.ringNext = pad.ringNext % #pad.rings + 1
	r.born = os.clock()
	if mine then
		r.frame.Position = UDim2.fromScale(0.5, 0.5)
		r.life, r.from, r.to = 0.35, 1.0, 1.5
		r.stroke.Color = C.Yellow
		r.stroke.Thickness = 5
	else
		local angle = math.random() * math.pi * 2
		local distance = math.random() * 0.32
		r.frame.Position = UDim2.fromScale(0.5 + math.cos(angle) * distance, 0.5 + math.sin(angle) * distance)
		r.life, r.from, r.to = 0.4, 0.16, 0.42
		r.stroke.Color = C.Cyan
		r.stroke.Thickness = 3
	end
	r.frame.Size = UDim2.fromScale(r.from, r.from)
	r.stroke.Transparency = 0
	r.frame.Visible = true
end

local function updateRings()
	local clock = os.clock()
	for _, pad in ipairs(tapPads) do
		for _, r in ipairs(pad.rings) do
			if r.frame.Visible then
				local k = (clock - r.born) / r.life
				if k >= 1 then
					r.frame.Visible = false
				else
					local eased = 1 - (1 - k) * (1 - k)
					local d = r.from + (r.to - r.from) * eased
					r.frame.Size = UDim2.fromScale(d, d)
					r.stroke.Transparency = k
				end
			end
		end
	end
end

-- 서버에 누적 횟수를 보냄 (바뀐 것이 있을 때만)
local function sendTaps(t: Tap)
	if t.count == t.sent then
		return
	end
	t.sent = t.count
	t.sentAt = os.clock()
	Net.event("MissionInput"):FireServer(t.id, "tap", t.count)
end

-- 로켓 전체 합계: 서버가 알린 합계(내가 보낸 횟수까지 들어 있음) + 아직 안 보낸 내 횟수. 화면에서는 줄어들지 않게.
-- 다른 사람들의 횟수(서버 합계 − 내가 보낸 횟수)가 오르면 그만큼을 '다른 사람 누름' 이펙트로 보여 줄 몫에 더함
local function tapTotal(t: Tap): number
	local server = if State.number("TapId") == t.id then State.number("TapTotal") else 0
	local others = server - t.sent
	if others > t.others then
		otherQueue += others - t.others
		t.others = others
	end
	t.shown = math.max(t.shown, server + (t.count - t.sent))
	return t.shown
end

-- 게이지만 채움 (숫자 글자 없음): 로켓 전체 합계의 단계 / 최대 단계. 단계가 오르면 테두리가 번쩍이고 소리
local function refreshTap(t: Tap)
	local level = TapMission.level(tapTotal(t))
	tapFill.Size = UDim2.fromScale(math.clamp(level / Config.Tap.MaxLevel, 0, 1), 1)
	local whole = math.floor(level)
	if whole > t.level then
		t.level = whole
		tapFlash = 1
		if os.clock() - lastLevelSound >= LEVEL_SOUND_GAP then
			lastLevelSound = os.clock()
			State.emit("Sound", "TapLevel")
		end
	end
end

-- side = 누른 버튼 (1 왼쪽, 2 오른쪽. 키보드 ← 는 왼쪽, → 는 오른쪽).
-- Config.Tap.AlternateSides 면 왼쪽·오른쪽을 번갈아 눌러야 셈: 같은 쪽을 연달아 누르면 안 세고 그 버튼만 빨갛게 번쩍
local function pressTap(side: number)
	local t = tap
	if not t or t.finished or State.role() ~= "Crew" then
		return
	end
	if State.now() > t.closeAt then
		return
	end
	local pad = tapPads[side]
	if Config.Tap.AlternateSides and t.lastSide == side then
		if pad then
			pad.wrong = 1
		end
		return
	end
	t.lastSide = side
	t.count += 1
	local clock = os.clock()
	if pad then
		pad.myDepth = 1
		if clock - pad.lastMyRing >= MY_RING_GAP then
			pad.lastMyRing = clock
			ring(pad, true)
		end
	end
	if clock - lastTapSound >= TAP_SOUND_GAP then
		lastTapSound = clock
		-- 게이지 단계가 오를수록 조금씩 높게 (효과음 3차)
		State.emit("Sound", "TapHit", { pitch = 1 + 0.04 * math.clamp(t.level, 0, Config.Tap.MaxLevel) })
	end
	refreshTap(t)
end

local function press(key: string)
	if tap then
		-- 연타 미션: 키보드·게임패드는 왼쪽·오른쪽 키만 셈 (누른 쪽 버튼이 눌림). 스페이스·위·아래는 안 셈
		local side = TAP_KEY_SIDE[key]
		if side then
			pressTap(side)
		end
		return
	end
	local m = mission
	if not m or m.finished or State.role() ~= "Crew" then
		return
	end
	if State.now() > m.closeAt then
		return
	end
	if not m.touched then
		m.touched = true
		Net.event("MissionInput"):FireServer(m.id, "touch")
	end
	if m.sequence[m.index] == key then
		slotColor(m.slots[m.index], C.Green, C.Black)
		Ui.raise(m.slots[m.index], false) -- 눌린 키처럼 들어감
		m.index += 1
		-- 맞힌 칸마다 조금씩 높게 (효과음 3차: 차례로 오르는 음)
		State.emit("Sound", "KeyHit", { pitch = 1 + 0.06 * math.min(m.index - 2, 8) })
		if m.index > #m.sequence then
			m.finished = true
			m.success = true
			State.missionInput = false -- 다 눌렀으면 바로 다시 걸을 수 있게
			Net.event("MissionInput"):FireServer(m.id, "done", m.sequence)
			titleLabel.Text = Lang.t("입력 완료! 판정을 기다립니다")
			titleLabel.TextColor3 = C.Green
		end
	else
		State.emit("Sound", "Wrong")
		if Config.Mission.WrongInputResets then
			m.index = 1
			resetSlots(m)
			titleLabel.Text = Lang.t("틀렸습니다! 처음부터 다시")
			titleLabel.TextColor3 = C.Orange
		end
	end
end

local function startTap(info: any)
	if type(info.id) ~= "number" or type(info.limit) ~= "number" or type(info.closeAt) ~= "number" then
		return
	end
	local t: Tap = {
		id = info.id,
		limit = info.limit,
		closeAt = info.closeAt,
		count = 0,
		sent = 0,
		sentAt = os.clock(),
		finished = false,
		shown = 0,
		level = 0,
		others = 0,
		lastSide = 0,
	}
	tap = t
	otherQueue = 0
	otherFrac = 0
	appear = 0
	for side, pad in ipairs(tapPads) do
		pad.myDepth = 0
		pad.otherDepth = 0
		pad.wrong = 0
		pad.look = "" -- 다음 프레임에 화살표 색을 다시 칠함
		pad.hint.Text = if wantsPad() then "" else Lang.t(TAP_KEY_HINT[side])
	end
	State.missionInput = true
	titleLabel.Text = tapPrompt()
	titleLabel.TextColor3 = C.Yellow
	slotRow.Visible = false
	tapBox.Visible = true
	resultLabel.Visible = false
	ownLabel.Visible = false
	timerBack.Visible = true
	tapFlash = 0
	refreshTap(t)
	showPanel(info.limit + 3)
	State.emit("Sound", "MissionStart")
end

local function onMissionStart(info: any)
	if type(info) ~= "table" then
		return
	end
	if info.kind ~= "tap" and type(info.sequence) ~= "table" then
		return
	end
	lastCombo = State.number("Combo")
	tap = nil
	if State.role() ~= "Crew" then
		mission = nil
		return
	end
	if info.kind == "tap" then
		mission = nil
		startTap(info)
		return
	end
	local sequence: { string } = {}
	for i, key in ipairs(info.sequence) do
		sequence[i] = tostring(key)
	end
	mission = {
		id = info.id,
		sequence = sequence,
		limit = info.limit,
		closeAt = info.closeAt,
		index = 1,
		touched = false,
		finished = false,
		success = false,
		slots = buildSlots(sequence),
	}
	State.missionInput = true
	titleLabel.Text = promptText()
	titleLabel.TextColor3 = C.Yellow
	slotRow.Visible = true
	tapBox.Visible = false
	resultLabel.Visible = false
	ownLabel.Visible = false
	timerBack.Visible = true
	showPanel(info.limit + 3)
	State.emit("Sound", "MissionStart")
end

local function onMissionResult(info: any)
	if type(info) ~= "table" then
		return
	end
	local rate: number = info.rate
	local combo: number = info.combo
	mission = nil
	tap = nil
	slotRow.Visible = false
	tapBox.Visible = false
	timerBack.Visible = false

	local text = Lang.f("팀 성공률 %s", Fmt.percent(rate))
	if info.perfect then
		text = Lang.f("전원 성공! %s", text)
	end
	if combo > 0 then
		text ..= Lang.f(" · 콤보 x%d", combo)
	elseif lastCombo > 0 then
		text ..= Lang.t(" · 콤보 끊김")
	end
	-- 연타 미션도 방향 미션과 같은 결과 줄 (Nick 12-09: 연타 합계·내 횟수·단계·가속 숫자는 안 띄움)
	titleLabel.Text = Lang.t("미션 결과")
	titleLabel.TextColor3 = C.Dim
	resultLabel.Text = text
	resultLabel.TextColor3 = if rate >= Config.Mission.ComboRule then C.Green else C.Orange
	resultLabel.Visible = true

	local own = info.own
	if own == "success" then
		ownLabel.Text = Lang.t("나: 성공")
		ownLabel.TextColor3 = C.Green
	elseif own == "fail" then
		ownLabel.Text = Lang.t("나: 실패")
		ownLabel.TextColor3 = C.Red
	elseif own == "excluded" then
		ownLabel.Text = Lang.t("입력이 없어 판정에서 빠졌습니다 (코인 절반)")
		ownLabel.TextColor3 = C.Orange
	else
		ownLabel.Text = ""
	end
	-- 부품 피버 (Nick 11-28): 이번 판정으로 피버에 들어간 내 부품 수
	local feverMine = if type(info.feverMine) == "number" then info.feverMine else 0
	if feverMine > 0 and (own == "success" or own == "fail") then
		ownLabel.Text ..= Lang.f(" · 내 부품 %d개 피버!", feverMine)
	end
	ownLabel.Visible = ownLabel.Text ~= ""
	showPanel(Config.Mission.ResultShowSeconds)

	State.emit("MissionFx", rate, combo, info.perfect == true)
	if rate >= Config.Mission.ComboRule then
		-- 콤보는 클수록 조금씩 높게 (효과음 3차)
		State.emit("Sound", if combo >= 2 then "Combo" else "MissionSuccess", { pitch = 1 + 0.04 * math.clamp(combo - 2, 0, 5) })
	else
		State.emit("Sound", "MissionFail")
	end
end

-- 연타 버튼 하나: 둥글고 큼. 여러 손가락이 따로 눌러도 하나하나 세도록 버튼의 InputBegan(누를 때마다 따로 옴)을 씀.
-- 화살표·글자·고리는 모두 버튼의 자식이라 누르는 것을 막지 않음. 누른 횟수 숫자는 안 띄움 (Nick 12-09)
local function buildTapPad(name: string, side: number, direction: string, position: UDim2): TapPad
	local button = Ui.button(root, name, "", 20, TAP_BASE, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = position,
		Size = UDim2.fromOffset(TAP_BUTTON, TAP_BUTTON),
		BackgroundTransparency = 0.08,
		AutoButtonColor = false,
		Visible = false,
	})
	Ui.make("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = button })
	local stroke = Ui.stroke(button, C.Yellow, 4, 0)
	local scale = Ui.make("UIScale", { Parent = button })
	-- 큰 화살표(왼쪽 버튼 ←, 오른쪽 버튼 →: 키보드 ← → 키와 같은 쪽), 그 아래 '연타!'·키 안내(PC 만)
	local arrow = Ui.arrow(button, direction, C.Yellow)
	arrow.Position = UDim2.fromScale(0.5, 0.36)
	arrow.Size = UDim2.fromScale(0.38, 0.38)
	local word = Ui.label(button, "Word", Lang.t("연타!"), math.floor(TAP_BUTTON * 0.16), {
		Position = UDim2.fromScale(0, 0.56),
		Size = UDim2.fromScale(1, 0.18),
		TextColor3 = C.Yellow,
		TextStrokeTransparency = 0.3,
	})
	local hint = Ui.label(button, "Hint", "", math.max(11, math.floor(TAP_BUTTON * 0.1)), {
		Position = UDim2.fromScale(0, 0.75),
		Size = UDim2.fromScale(1, 0.09),
		TextColor3 = C.Dim,
	})
	local pad: TapPad = {
		button = button,
		scale = scale,
		stroke = stroke,
		arrow = arrow,
		word = word,
		hint = hint,
		rings = {},
		ringNext = 1,
		myDepth = 0,
		otherDepth = 0,
		lastMyRing = 0,
		wrong = 0,
		look = "next",
	}
	for i = 1, RING_COUNT do
		local frame = Ui.frame(button, "Ring" .. i, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(1, 1),
			ZIndex = 3,
			Visible = false,
		})
		Ui.make("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = frame })
		local ringStroke = Ui.stroke(frame, C.Yellow, 4, 0)
		table.insert(pad.rings, { frame = frame, stroke = ringStroke, born = 0, life = 1, from = 1, to = 1 })
	end
	button.InputBegan:Connect(function(input: InputObject)
		local kind = input.UserInputType
		if kind == Enum.UserInputType.Touch or kind == Enum.UserInputType.MouseButton1 then
			if kind == Enum.UserInputType.Touch then
				usedTouch = true
			end
			pressTap(side)
		end
	end)
	return pad
end

local function padButton(name: string, direction: string, position: UDim2)
	local button = Ui.button(padFrame, name, "", 20, C.PanelLight, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = position,
		Size = UDim2.fromOffset(PAD_BUTTON, PAD_BUTTON),
		BackgroundTransparency = 0.15,
	})
	Ui.stroke(button, C.Line, 2, 0)
	Ui.arrow(button, direction, C.Text)
	button.MouseButton1Down:Connect(function()
		press(direction)
	end)
end

function MissionUi.init()
	local _, base = Ui.screen("RoflyMission", 12)
	root = base

	-- 미션 판(커맨드)은 아래 가운데 거리 판(Hud: 비행 거리·충격파와의 거리) 바로 위 (Ui.Bottom)
	panel = Ui.panel(root, "MissionPanel", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -Ui.Bottom.Mission),
		Size = UDim2.fromOffset(Ui.Bottom.Width, Ui.Bottom.MissionHeight),
		BackgroundTransparency = 0.2,
		Visible = false,
	})
	Ui.stroke(panel, C.Line, 2, 0)
	titleLabel = Ui.label(panel, "Title", "", TITLE_SIZE, {
		Position = UDim2.fromOffset(0, 5),
		Size = UDim2.new(1, 0, 0, 23),
		TextColor3 = C.Yellow,
	})
	slotRow = Ui.frame(panel, "Slots", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, SLOT_Y),
		Size = UDim2.fromOffset(0, SLOT),
	})
	local back, fill = Ui.bar(panel, "Timer", C.Yellow, {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -TIMER_BOTTOM),
		Size = UDim2.new(1, -32, 0, TIMER_HEIGHT),
	})
	back.Visible = false
	timerBack = back
	timerFill = fill
	resultLabel = Ui.label(panel, "Result", "", 28, {
		Position = UDim2.fromOffset(0, 32),
		Size = UDim2.new(1, 0, 0, 36),
		Visible = false,
	})
	ownLabel = Ui.label(panel, "Own", "", 20, {
		Position = UDim2.fromOffset(0, 72),
		Size = UDim2.new(1, 0, 0, 26),
		Visible = false,
	})

	-- 연타 미션: 로켓 전체 합계의 단계 게이지(눈금 = 단계) 하나만, 제목 줄과 남은 시간 막대 사이 가운데에 크게.
	-- 합계·내 횟수·단계·가속 숫자는 안 띄움 (Nick 12-09 "채워지는 바만")
	tapBox = Ui.frame(panel, "TapBox", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, TAP_GAUGE_Y),
		Size = UDim2.new(1, -32, 0, TAP_GAUGE_HEIGHT),
		Visible = false,
	})
	local gauge, gaugeFill = Ui.bar(tapBox, "TapGauge", C.Yellow, {
		Position = UDim2.fromOffset(0, 0),
		Size = UDim2.fromScale(1, 1),
	})
	tapFill = gaugeFill
	tapGaugeStroke = Ui.stroke(gauge, C.Yellow, 2, 0.4)
	for level = 1, Config.Tap.MaxLevel - 1 do
		Ui.frame(gauge, "Tick" .. level, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(level / Config.Tap.MaxLevel, 0.5),
			Size = UDim2.new(0, 2, 1, -6),
			BackgroundColor3 = C.White,
			BackgroundTransparency = 0.55,
			ZIndex = 2,
		})
	end

	-- 방향 버튼 (왼쪽 아래)과 점프 버튼 (오른쪽 아래)
	padFrame = Ui.frame(root, "Pad", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 24, 1, -20),
		Size = UDim2.fromOffset(PAD_SIZE, PAD_SIZE),
		Visible = false,
	})
	padButton("Key_Up", "Up", UDim2.fromScale(0.5, 0.17))
	padButton("Key_Left", "Left", UDim2.fromScale(0.17, 0.5))
	padButton("Key_Right", "Right", UDim2.fromScale(0.83, 0.5))
	padButton("Key_Down", "Down", UDim2.fromScale(0.5, 0.83))

	jumpButton = Ui.button(root, "Key_Jump", Lang.t("점프"), 26, C.PanelLight, {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -36, 1, -44),
		Size = UDim2.fromOffset(JUMP_SIZE, JUMP_SIZE),
		BackgroundTransparency = 0.15,
		Visible = false,
	})
	Ui.make("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = jumpButton })
	Ui.stroke(jumpButton, C.Line, 2, 0)
	jumpButton.MouseButton1Down:Connect(function()
		press("Jump")
	end)

	-- 연타 버튼 두 개: 양손 엄지 자리(이동 스틱 자리와 점프 버튼 자리), 화면 아래 두 구석에서 TAP_EDGE 띄움.
	-- 위 끝이 546(손가락 기기)·572(키보드) 라서 디버그 패널(아래 끝 487)·부스터 메뉴(왼쪽 가운데)와 겹치지 않고,
	-- 가운데 미션 판·그 아래 거리 판(너비 480, 1280 화면에서 400~880)과도 떨어져 있음
	local tapCenter = TAP_EDGE + TAP_BUTTON / 2
	tapPads[1] = buildTapPad("TapLeft", 1, "Left", UDim2.new(0, tapCenter, 1, -tapCenter))
	tapPads[2] = buildTapPad("TapRight", 2, "Right", UDim2.new(1, -tapCenter, 1, -tapCenter))

	UserInputService.InputBegan:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.Touch then
			usedTouch = true
		end
		local key = KEY_MAP[input.KeyCode]
		if key and not State.typing() then
			press(key)
		end
	end)

	State.on("MissionStart", onMissionStart)
	State.on("MissionResult", onMissionResult)
	State.on("Phase", function(phase: string)
		if phase ~= "Flight" then
			mission = nil
			tap = nil
			panel.Visible = false
		end
	end)
end

-- 미션 입력 중에는 ← → 키를 기본 카메라(키보드로 화면 돌리기)에 넘기지 않음: 미션 키로만 쓰고, 연타로 마구 눌러도
-- 화면이 흔들리지 않게. 키 자체는 위의 UserInputService.InputBegan 으로 그대로 받음 (ContextActionService 가 가로챈 키도 옴)
local function setArrowSink(on: boolean)
	if sinkingKeys == on then
		return
	end
	sinkingKeys = on
	if on then
		ContextActionService:BindActionAtPriority(SINK_ACTION, function()
			return Enum.ContextActionResult.Sink
		end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.Left, Enum.KeyCode.Right)
	else
		ContextActionService:UnbindAction(SINK_ACTION)
	end
end

-- 다른 사람 누름: 서버 합계가 오른 만큼을 다음 ShowInterval 동안 고르게 나눠, 버튼을 들썩이고 작은 고리를 띄움
local function updateOthers(dt: number)
	if otherQueue <= 0 then
		return
	end
	otherFrac += otherQueue * math.min(1, dt / Config.Tap.ShowInterval)
	local n = math.min(math.floor(otherFrac), otherQueue)
	if n <= 0 then
		return
	end
	otherFrac -= n
	otherQueue -= n
	local pad = tapPads[math.random(1, #tapPads)]
	if pad == nil then
		return
	end
	pad.otherDepth = math.max(pad.otherDepth, OTHER_DEPTH)
	local clock = os.clock()
	if clock - lastOtherRing >= OTHER_RING_GAP then
		lastOtherRing = clock
		ring(pad, false)
	end
end

-- 연타 미션 진행: 버튼 이펙트, 모아 둔 횟수를 SendInterval 초마다 보내고, 시간이 끝나면 남은 것을 마지막으로 보냄
local function updateTap(dt: number)
	local fade = math.exp(-dt * 16)
	tapFlash = math.max(0, tapFlash - dt * 3)
	appear = math.min(1, appear + dt / 0.2)
	updateRings()
	local t = tap
	for _, pad in ipairs(tapPads) do
		pad.myDepth *= fade
		pad.otherDepth *= fade
		pad.wrong = math.max(0, pad.wrong - dt / WRONG_SECONDS)
	end
	if not t then
		return
	end
	updateOthers(dt)
	local pop = 1 - (1 - appear) ^ 3
	for side, pad in ipairs(tapPads) do
		local depth = math.max(pad.myDepth, pad.otherDepth)
		pad.scale.Scale = (0.6 + 0.4 * pop) * (1 - 0.08 * depth)
		local glow = TAP_BASE:Lerp(C.Cyan, 0.3 * pad.otherDepth)
		pad.button.BackgroundColor3 = glow:Lerp(C.Yellow, 0.55 * pad.myDepth)
		-- 번갈아 누르기: 다음에 누를 쪽은 밝게(노란 화살표·글자·테두리), 방금 누른 쪽은 흐리게. 처음에는 둘 다 밝음
		local isNext = not Config.Tap.AlternateSides or t.lastSide ~= side
		local tint = if isNext then C.Yellow else C.Dim
		local look = if pad.wrong > 0.3 then "wrong" elseif isNext then "next" else "wait"
		if pad.look ~= look then
			pad.look = look
			Ui.tint(pad.arrow, if look == "wrong" then C.Red elseif isNext then C.Yellow else C.Dim)
		end
		pad.word.TextColor3 = tint:Lerp(C.White, pad.myDepth)
		pad.stroke.Color = tint:Lerp(C.Red, pad.wrong)
		pad.stroke.Thickness = 4 + 4 * math.max(pad.myDepth, pad.otherDepth * 0.6, pad.wrong)
	end
	if not t.finished and State.now() > t.closeAt then
		t.finished = true
		sendTaps(t)
		titleLabel.Text = Lang.t("연타 끝! 판정을 기다립니다")
		titleLabel.TextColor3 = C.Green
	elseif not t.finished and os.clock() - t.sentAt >= Config.Tap.SendInterval then
		sendTaps(t)
	end
	refreshTap(t)
	tapGaugeStroke.Color = if tapFlash > 0 then C.White else C.Yellow
	tapGaugeStroke.Thickness = 2 + 3 * tapFlash
	tapGaugeStroke.Transparency = 0.4 * (1 - tapFlash)
	tapFill.BackgroundColor3 = if t.level >= Config.Tap.MaxLevel then C.Green else C.Yellow
end

function MissionUi.update(_dt: number)
	local flying = State.flying() -- 충격파에 잡히면(엔딩) 남은 미션 판을 바로 닫음
	local crew = State.role() == "Crew"

	-- 층 돌파 뽑기 (Config.AirGacha): 서버가 미션을 멈추면 떠 있던 미션 판(결과 글자도)을 거둠. 그 미션은 멈춤이 끝나면
	-- 제한 시간을 온전히 받아 처음부터 다시 옴. 멈춤마다 한 번만 거둠 (끝날 무렵 다시 온 미션은 시계가 조금 어긋나도 그대로)
	local pause = State.number("MissionPauseUntil")
	if pause > 0 and pause ~= pauseSeen and State.now() < pause then
		pauseSeen = pause
		mission = nil
		tap = nil
		panel.Visible = false
	end

	local m = mission
	if m then
		local left = m.closeAt - State.now()
		timerFill.Size = UDim2.fromScale(math.clamp(left / m.limit, 0, 1), 1)
		timerFill.BackgroundColor3 = if left < m.limit * 0.3 then C.Red else C.Yellow
		if left <= 0 and not m.finished then
			m.finished = true
			titleLabel.Text = Lang.t("시간 초과")
			titleLabel.TextColor3 = C.Red
		end
	end
	local t = tap
	if t then
		local left = t.closeAt - State.now()
		timerFill.Size = UDim2.fromScale(math.clamp(left / t.limit, 0, 1), 1)
		timerFill.BackgroundColor3 = if left < t.limit * 0.3 then C.Red else C.Yellow
	end
	updateTap(_dt)
	if panel.Visible and (os.clock() > hideAt or not flying) then
		panel.Visible = false
		mission = nil
		tap = nil
	end

	-- 내 입력을 받는 동안만 걷기를 잠그고(CameraRig) 화면 버튼을 보여 줌
	local directionActive = mission ~= nil and not (mission :: Mission).finished and flying and crew
	local tapActive = tap ~= nil and not (tap :: Tap).finished and flying and crew
	State.missionInput = directionActive or tapActive
	setArrowSink(directionActive or tapActive)
	local showPad = directionActive and wantsPad()
	padFrame.Visible = showPad
	jumpButton.Visible = showPad
	-- 양옆 연타 버튼 (모든 기기. PC 는 마우스로도, ← → 키로도)
	for _, pad in ipairs(tapPads) do
		pad.button.Visible = tapActive
	end
end

return MissionUi
