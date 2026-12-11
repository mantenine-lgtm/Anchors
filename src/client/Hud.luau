-- 비행 화면(HUD): 위쪽 안내, 탑승 버튼, 아래 가운데 거리 판(비행 거리·충격파와의 거리), 최고 기록,
-- 위기 경고, 부스터 사용 알림, 감사 버튼, 선장 발사 버튼, 비행 끝 문구, 한 줄 안내. 부스터 버튼(왼쪽 메뉴)은 BoosterMenu 가,
-- 미션 판(커맨드, 거리 판 바로 위)은 MissionUi 가, 정산 화면(시상식)은 ResultsUi 가 이 바탕에 그립니다.
-- 아래 가운데에 쌓는 높이는 Ui.Bottom.
-- 비행 중 왼쪽 정보 판(속도·피버·연료·콤보·지난 미션 성공률)은 없앰 (Nick 12-09 "이건 없어도 될듯"):
-- 속도·콤보는 선실 전광판, 피버는 장착판 제목 줄에 그대로 나옵니다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Boosters = require(Shared:WaitForChild("Boosters"))
local Config = require(Shared:WaitForChild("Config"))
local Fmt = require(Shared:WaitForChild("Fmt"))
local Lang = require(Shared:WaitForChild("Lang"))
local Net = require(Shared:WaitForChild("Net"))
local Route = require(Shared:WaitForChild("Route"))

local BoosterMenu = require(script.Parent:WaitForChild("BoosterMenu"))
local ResultsUi = require(script.Parent:WaitForChild("ResultsUi"))
local State = require(script.Parent:WaitForChild("State"))
local Ui = require(script.Parent:WaitForChild("Ui"))
local UiSkin = require(script.Parent:WaitForChild("UiSkin"))
local UiIcons = require(script.Parent:WaitForChild("UiIcons"))

local Hud = {}

local C = Ui.Colors
local player = Players.LocalPlayer

local root: Frame
local flashRoot: Frame

-- 위쪽 안내
local bannerTitle: TextLabel
local bannerSub: TextLabel
local toastLabel: TextLabel
local toastUntil = 0

-- 지갑
local walletLabel: TextLabel

-- 탑승
local joinButton: TextButton

-- 비행
local rightPanel: Frame
local recordLabel: TextLabel
local recordSub: TextLabel
local ghostNote: TextLabel

-- 아래 가운데 거리 판 (Nick 11-29): 비행 거리와 충격파와의 거리를 같이. 미션 판(커맨드)은 그 바로 위
local distanceBar: Frame
local distanceStroke: UIStroke
local flightKmLabel: TextLabel
local waveTitle: TextLabel -- '충격파와의 거리' + 도달 예상 시간
local waveKmLabel: TextLabel
-- 충격파 밀어내기 (Config.Push): 밀어낸 뒤 FxSeconds 동안 제목 줄에 '충격파 밀어냄! +N초', 숫자·테두리는 하늘색
-- (벌어진 km 가 숫자에서 튀어 오르는 글자는 MomentFx)
local pushAt = -100 -- 밀어낸 시각 (os.clock)
local pushSeconds = 0

-- 위기
local crisisBorder: Frame
local crisisEdges: { Frame } = {}
local crisisGlow: any = nil -- 가장자리 안쪽으로 번지는 붉은 빛 (UIShadow)
local crisisLabel: TextLabel

-- 아이템 알림과 감사
local itemBanner: TextLabel
local itemBannerUntil = 0
local thanksButton: TextButton
local thanksUntil = 0
local thanksCount: TextLabel
local heartLayer: Frame

-- 선장 발사
local countdownLabel: TextLabel
local launchPanel: Frame
local launchMarker: Frame
local launchButton: TextButton
local launchHint: TextLabel
local launchSent = false

-- 비행 끝 문구 (정산 화면은 ResultsUi)
local endLabel: TextLabel
local ENDING_LABEL_Y = 0.15 -- 엔딩(충격파에 잡혀 바깥에서 로켓이 터지는 장면)에서 '따라잡혔습니다' 글자 높이 (화면 높이 비율, 위쪽 제목 아래)
local endUntil = 0

-- 화면 번쩍임
local flashFrame: Frame

-- 한 줄 안내·위기 경고·아이템 알림을 두는 높이 (화면 높이에 대한 비율). State.boardBottom(예전 고정 선실 카메라에서
-- 전광판 아래 끝이 오던 자리) 바로 아래, 틈은 화면 높이의 2%.
local UNDER_BOARD_GAP = 0.02
-- 감사 버튼은 미션 판 바로 위(틈 12), '감사 N' 은 그 위(틈 6). 기준 단위, 화면 아래 끝에서 잰 아래 끝 높이 (Ui.Bottom)
-- Nick 12-09 "UI가 너무 난잡해": 버튼 320x68 → 240x50
local THANKS_BUTTON_BOTTOM = Ui.Bottom.MissionTop + 12
local THANKS_BUTTON_WIDTH = 240
local THANKS_BUTTON_HEIGHT = 50
local THANKS_COUNT_BOTTOM = THANKS_BUTTON_BOTTOM + THANKS_BUTTON_HEIGHT + 6
local THANKS_COUNT_HEIGHT = 26
-- 한 줄 안내 아래 위기 경고(+CRISIS_Y)·아이템 알림(+ITEM_Y). 기준 단위
local CRISIS_Y = 30
local ITEM_Y = 62
local ITEM_HEIGHT = 36
-- 승무원이 많아 전광판이 화면 아래쪽까지 보이면, 아이템 알림(안내에서 +ITEM_Y, 높이 ITEM_HEIGHT)이 그 아래 '감사 N'
-- (THANKS_COUNT_BOTTOM)에 닿기 직전에서 멈춤. 한도는 화면 높이(기준 단위)로 계산합니다.
local BANNER_BOTTOM = ITEM_Y + ITEM_HEIGHT
local THANKS_TOP = THANKS_COUNT_BOTTOM + THANKS_COUNT_HEIGHT
local underBoard = State.BoardBottomDefault + UNDER_BOARD_GAP

-- 바탕(root)의 높이를 기준 단위로 (화면 전체를 줄이는 UIScale 을 되돌림)
local function rootHeight(): number
	local height = root.AbsoluteSize.Y
	local scale = root:FindFirstChildOfClass("UIScale")
	if scale and scale.Scale > 0 then
		height /= scale.Scale
	end
	return if height > 0 then height else Ui.RefHeight
end

-- 전광판 아래 끝(3D 화면 전체에 대한 비율)을 이 화면 글자 판(ScreenGui)에 대한 비율로 바꿈.
-- 휴대폰은 3D 화면이 전체 화면에 그려지고 화면 글자는 안전 영역(노치·홈 막대를 뺀 곳) 안에만 그려져서
-- 두 비율이 조금 다릅니다.
local function boardBottomOnGui(): number
	local camera = Workspace.CurrentCamera
	local gui = root.Parent
	if camera and gui and gui:IsA("ScreenGui") then
		local full = camera.ViewportSize.Y
		local top = gui.AbsolutePosition.Y
		local height = gui.AbsoluteSize.Y
		if full > 0 and height > 0 then
			return (State.boardBottom * full - top) / height
		end
	end
	return State.boardBottom
end

-- 기준 높이(State.boardBottom)가 바뀌면 그 아래 글자도 따라 옮김 (화면 크기·휴대폰 안전 영역이 바뀔 때도)
local function placeUnderBoard()
	local height = rootHeight()
	local lowest = (height - THANKS_TOP - BANNER_BOTTOM) / height
	local top = math.min(boardBottomOnGui() + UNDER_BOARD_GAP, lowest)
	if math.abs(top - underBoard) < 0.0005 then
		return
	end
	underBoard = top
	toastLabel.Position = UDim2.new(0.5, 0, top, 0)
	crisisLabel.Position = UDim2.new(0.5, 0, top, CRISIS_Y)
	itemBanner.Position = UDim2.new(0.5, 0, top, ITEM_Y)
end

local function toast(text: string, seconds: number?)
	toastLabel.Text = text
	toastLabel.Visible = true
	toastLabel.TextTransparency = 0
	toastUntil = os.clock() + (seconds or 3)
end

local function flash(color: Color3, strength: number, seconds: number)
	flashFrame.BackgroundColor3 = color
	flashFrame.BackgroundTransparency = 1 - strength
	Ui.tween(flashFrame, seconds, { BackgroundTransparency = 1 })
end

-- ------------------------------------------------------------ 만들기
local function buildBanner()
	-- 위쪽 가운데는 위에서부터: 안내 두 줄(0~76) → 빈 자리(화면 높이의 약 14~31%, 선실이 보임) → 한 줄 안내 → 위기 경고 → 아이템 알림
	-- 그 아래 글자는 높이 비율로 자리를 잡습니다. 비율은 매 프레임 placeUnderBoard 가 State.boardBottom 에 맞춥니다.
	-- 제목 글자는 38 → 32 (Nick 12-09 "UI가 너무 난잡해"). 아래 줄은 그대로: 오른쪽 위 보유 코인 칸(아래 끝 48)보다 아래에 있어야
	-- 조립 단계의 긴 안내 줄이 좁은 화면에서 그 칸 밑으로 지나가도 안 겹침
	local banner = Ui.frame(root, "Banner", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 4),
		Size = UDim2.fromOffset(760, 74),
	})
	bannerTitle = Ui.label(banner, "Title", "", 32, {
		Size = UDim2.new(1, 0, 0, 44),
		TextStrokeTransparency = 0.3,
	})
	bannerSub = Ui.label(banner, "Sub", "", 19, {
		Position = UDim2.fromOffset(0, 46),
		Size = UDim2.new(1, 0, 0, 26),
		TextColor3 = C.Dim,
		TextStrokeTransparency = 0.4,
	})
	toastLabel = Ui.label(root, "Toast", "", 21, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, underBoard, 0),
		Size = UDim2.fromOffset(760, 28),
		TextColor3 = C.Yellow,
		TextStrokeTransparency = 0.3,
		ZIndex = 5,
		Visible = false,
	})
	crisisLabel = Ui.label(root, "CrisisLabel", "", 26, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, underBoard, CRISIS_Y),
		Size = UDim2.fromOffset(640, 32),
		TextColor3 = C.Red,
		TextStrokeTransparency = 0.2,
		Visible = false,
	})
end

-- 티켓 (보유 코인은 이 칸 왼쪽의 '보유 코인' 칸, CoinFx.luau). 누르면 상점 창이 열림 (ShopUi, Nick 12-04): 오른쪽 끝에 초록 +
local function buildWallet()
	local wallet = Ui.button(root, "Wallet", "", 19, C.Panel, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -Ui.Side.Right, 0, Ui.Side.TicketTop), -- 오른쪽 위 칸 줄 맨 위 (보유 코인 칸과 같은 높이)
		Size = UDim2.fromOffset(130, Ui.Side.TicketHeight),
		BackgroundTransparency = 0.25,
	})
	-- 티켓 그림이 있으면(UiIcons, Nick 12-09) 칸 왼쪽 끝에 그림, 글자는 그 오른쪽
	local ticketIcon = UiIcons.make(wallet, "Ticket", 30, {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 4, 0.5, 0),
		ZIndex = wallet.ZIndex,
	})
	local textLeft = if ticketIcon then 36 else 6
	-- 글자는 + 왼쪽까지만: 길어지면(티켓 수가 많거나 다른 언어) 줄여서 + 를 가리지 않게
	walletLabel = Ui.label(wallet, "Text", "", 19, {
		Position = UDim2.fromOffset(textLeft, 0),
		Size = UDim2.new(1, -(textLeft + 36), 1, 0),
		TextScaled = true,
	})
	Ui.make("UITextSizeConstraint", { MaxTextSize = 19, MinTextSize = 11, Parent = walletLabel })
	local plus = Ui.label(wallet, "Plus", "+", 22, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -6, 0.5, 0),
		Size = UDim2.fromOffset(28, 28),
		BackgroundColor3 = C.Green:Lerp(C.Panel, 0.35),
		BackgroundTransparency = 0,
		TextStrokeTransparency = 1,
	})
	Ui.corner(plus, 8)
	wallet.Activated:Connect(function()
		State.emit("Sound", "Press")
		State.emit("ShopOpen")
	end)
end

local function buildJoin()
	joinButton = Ui.button(root, "JoinButton", Lang.t("탑승"), 40, C.Green, {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -44),
		Size = UDim2.fromOffset(320, 92),
		Modal = true, -- 이 버튼이 보이는 동안에는 1인칭·시프트 락이어도 마우스가 풀려서 누를 수 있음
		Visible = false,
	})
	Ui.stroke(joinButton, C.White, 3, 0.4)
	UiIcons.beside(joinButton, "Rocket", 56) -- 그림이 있으면 글자 왼쪽에 로켓 (UiIcons)
	Ui.shine(joinButton) -- UI 틀 그림이 있으면 몇 초마다 은은한 빛 띠 (주 버튼)
	joinButton.Activated:Connect(function()
		if State.phase() == "Join" then
			State.emit("Sound", "Press")
			Net.event("Join"):FireServer(not State.joined())
		end
	end)
end

-- 이 서버 최고 기록 판 (충격파와의 거리는 아래 가운데 거리 판으로 옮김, Nick 11-29). Nick 12-09 "UI가 너무 난잡해":
-- 화면 가운데 오른쪽에 떠 있던 236x92 판을 오른쪽 위 칸 줄 맨 아래(Ui.Side)로 올리고 작게. 자리(디버그 버튼 아래인지)는 Hud.update.
-- 글자: 제목(흐림) / 기록 / 아래 줄(기록까지·신기록 갱신 중). 기록·아래 줄은 길어지면(큰 숫자·영어) 칸에 맞춰 줄임 (fitFlightTexts)
local RECORD_PAD = 10 -- 판 왼쪽 끝 ~ 글자
local RECORD_ICON = 32 -- 트로피 그림 (판 오른쪽 위, UiIcons)
local RECORD_SIZE = 22
local RECORD_MIN = 13
local RECORD_SUB_SIZE = 14
local RECORD_SUB_MIN = 10
local recordWidth = Ui.Side.RecordWidth - 2 * RECORD_PAD -- 기록 글자 칸 너비 (그림이 있으면 그림 몫을 뺌)
local recordSubWidth = Ui.Side.RecordWidth - 2 * RECORD_PAD

local function buildFlightPanels()
	local S = Ui.Side
	rightPanel = Ui.panel(root, "FlightRight", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -S.Right, 0, S.RecordTop),
		Size = UDim2.fromOffset(S.RecordWidth, S.RecordHeight),
		Visible = false,
	})
	local recordTitle = Ui.label(rightPanel, "RecordTitle", Lang.t("이 서버 최고 기록"), 14, {
		Position = UDim2.fromOffset(RECORD_PAD, 5),
		Size = UDim2.new(1, -2 * RECORD_PAD, 0, 16),
		TextColor3 = C.Dim,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	recordLabel = Ui.label(rightPanel, "Record", "", RECORD_SIZE, {
		Position = UDim2.fromOffset(RECORD_PAD, 20),
		Size = UDim2.new(1, -2 * RECORD_PAD, 0, 26),
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	-- 트로피 그림이 있으면(UiIcons) 판 오른쪽 위에, 제목·기록 글자는 그 왼쪽까지
	if UiIcons.make(rightPanel, "Trophy", RECORD_ICON, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -8, 0, 6),
	}) then
		local cut = -2 * RECORD_PAD - RECORD_ICON - 4
		recordLabel.Size = UDim2.new(1, cut, 0, 26)
		recordTitle.Size = UDim2.new(1, cut, 0, 16)
		recordWidth += cut + 2 * RECORD_PAD
	end
	recordSub = Ui.label(rightPanel, "RecordSub", "", RECORD_SUB_SIZE, {
		Position = UDim2.fromOffset(RECORD_PAD, 46),
		Size = UDim2.new(1, -2 * RECORD_PAD, 0, 16),
		TextColor3 = C.Dim,
		TextXAlignment = Enum.TextXAlignment.Left,
	})

	-- 관전 안내는 방향 버튼이 없는 왼쪽 아래 자리에
	ghostNote = Ui.label(root, "GhostNote", Lang.t("이번 비행은 관전 중입니다. 다음 판에 탑승하세요."), 22, {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 24, 1, -24),
		-- 가운데 아래의 미션 판·거리 판(1280 화면에서 왼쪽 끝 400)에 가리지 않게 좁게 두 줄로
		Size = UDim2.fromOffset(300, 60),
		TextColor3 = C.Dim,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Bottom,
		TextWrapped = true,
		TextStrokeTransparency = 0.4,
		Visible = false,
	})
end

-- 아래 가운데 거리 판: 왼쪽 비행 거리, 오른쪽 충격파와의 거리(제목 줄에 도달 예상 시간). 양옆 연타 버튼 사이 너비,
-- 미션 판(커맨드)과 같은 너비로 그 바로 아래에 붙음 (Ui.Bottom)
local DISTANCE_PAD = 8 -- 반쪽 칸 양옆 여백
local DISTANCE_TITLE_SIZE = 14
local DISTANCE_TITLE_MIN = 10 -- 제목 줄이 길면(영어 'Gap to shockwave · hits in ~12s') 여기까지 줄임
local function distanceTitleWidth(): number
	return Ui.Bottom.Width / 2 - 2 * DISTANCE_PAD
end

local function buildDistanceBar()
	local B = Ui.Bottom
	distanceBar = Ui.panel(root, "DistanceBar", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -B.DistanceGap),
		Size = UDim2.fromOffset(B.Width, B.DistanceHeight),
		Visible = false,
	})
	distanceStroke = Ui.stroke(distanceBar, C.Line, 2, 0)
	Ui.frame(distanceBar, "Divider", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(0, 2, 1, -14),
		BackgroundColor3 = C.Line,
		BackgroundTransparency = 0,
	})
	-- 반쪽 하나: 위에 작은 제목, 아래 큰 숫자 (가운데 맞춤). Nick 12-09 "UI가 너무 난잡해": 제목 16 → 14, 숫자 30 → 26
	local function half(name: string, x: number, title: string): (TextLabel, TextLabel)
		local titleLabel = Ui.label(distanceBar, name .. "Title", title, DISTANCE_TITLE_SIZE, {
			Position = UDim2.new(x, DISTANCE_PAD, 0, 3),
			Size = UDim2.new(0.5, -2 * DISTANCE_PAD, 0, 17),
			TextColor3 = C.Dim,
		})
		local value = Ui.label(distanceBar, name, "", 26, {
			Position = UDim2.new(x, DISTANCE_PAD, 0, 18),
			Size = UDim2.new(0.5, -2 * DISTANCE_PAD, 0, 27),
			TextStrokeTransparency = 0.4,
		})
		return titleLabel, value
	end
	local _, km = half("FlightKm", 0, Lang.t("비행 거리"))
	flightKmLabel = km
	waveTitle, waveKmLabel = half("WaveKm", 0.5, Lang.t("충격파와의 거리"))
end

-- 비행 중 매 프레임 바뀌는 글자(최고 기록·그 아래 줄·충격파 제목 줄)의 크기: 언어마다 한 번, 그 칸에 나올 수 있는 가장 긴 글자에
-- 맞춤 (Ui.fitAny. 한국어도 큰 숫자면 줄임). 프레임마다 재지 않고, 글자가 바뀔 때마다 크기가 들쭉날쭉하지 않음. 언어가 바뀌면 다시
local function fitFlightTexts()
	local function fitAll(texts: { string }, size: number, minSize: number, width: number): number
		local best = size
		for _, text in ipairs(texts) do
			best = math.min(best, Ui.fitAny(text, size, minSize, width))
		end
		return best
	end
	local far = "8,888 km" -- 기록·남은 거리에 나오는 가장 넓은 꼴 (Fmt.km: 1만 km 부터는 '88.8만 km'·'88.8K km')
	recordLabel.TextSize = fitAll({ Lang.t("첫 비행"), far, Fmt.km(888888) }, RECORD_SIZE, RECORD_MIN, recordWidth)
	recordSub.TextSize = fitAll({ Lang.t("이번 거리가 첫 기록"), Lang.t("신기록 갱신 중!"), Lang.f("기록까지 %s", far) },
		RECORD_SUB_SIZE, RECORD_SUB_MIN, recordSubWidth)
	waveTitle.TextSize = fitAll({ Lang.t("충격파와의 거리 · 아직 멀리"), Lang.f("충격파와의 거리 · 약 %d초 뒤 도달", 88), Lang.f("충격파 밀어냄! +%d초", 88) },
		DISTANCE_TITLE_SIZE, DISTANCE_TITLE_MIN, distanceTitleWidth())
end

local function buildCrisis()
	-- 화면 가장자리의 붉은 테두리. 테두리 효과(UIStroke)는 틀 바깥에 그려져 화면 밖으로 나가므로 막대 4개로 그림.
	-- 가는 선 + 안쪽으로 번지는 붉은 빛 (UIShadow 를 모르는 Roblox 면 예전처럼 굵은 막대만)
	crisisBorder = Ui.frame(flashRoot, "CrisisBorder", {
		Size = UDim2.fromScale(1, 1),
		Visible = false,
	})
	local thickness = 22
	local glowOk, glow = pcall(function()
		local shadow: any = Instance.new("UIShadow")
		shadow.Name = "CrisisGlow"
		shadow.Inset = true
		shadow.Color = C.Red
		shadow.BlurRadius = UDim.new(0, 110)
		shadow.Transparency = 0.4
		shadow.Parent = crisisBorder
		return shadow
	end)
	if glowOk then
		crisisGlow = glow
		thickness = 5
	end
	local function edge(name: string, anchor: Vector2, position: UDim2, size: UDim2)
		local bar = Ui.frame(crisisBorder, name, {
			AnchorPoint = anchor,
			Position = position,
			Size = size,
			BackgroundColor3 = C.Red,
			BackgroundTransparency = 0.3,
		})
		table.insert(crisisEdges, bar)
	end
	edge("Top", Vector2.new(0, 0), UDim2.fromScale(0, 0), UDim2.new(1, 0, 0, thickness))
	edge("Bottom", Vector2.new(0, 1), UDim2.fromScale(0, 1), UDim2.new(1, 0, 0, thickness))
	edge("Left", Vector2.new(0, 0), UDim2.fromOffset(0, thickness), UDim2.new(0, thickness, 1, -thickness * 2))
	edge("Right", Vector2.new(1, 0), UDim2.new(1, 0, 0, thickness), UDim2.new(0, thickness, 1, -thickness * 2))
end

local function buildItem()
	itemBanner = Ui.label(root, "ItemBanner", "", 26, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, underBoard, ITEM_Y),
		Size = UDim2.fromOffset(820, ITEM_HEIGHT),
		TextColor3 = C.Yellow,
		TextStrokeTransparency = 0.2,
		Visible = false,
	})
	-- 감사 버튼은 미션 판 바로 위에 뜸
	thanksButton = Ui.button(root, "ThanksButton", Lang.t("고마워요!"), 24, C.Pink, {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -THANKS_BUTTON_BOTTOM),
		Size = UDim2.fromOffset(THANKS_BUTTON_WIDTH, THANKS_BUTTON_HEIGHT),
		Visible = false,
	})
	Ui.stroke(thanksButton, C.White, 3, 0.3)
	UiIcons.beside(thanksButton, "Thanks", 34)
	thanksCount = Ui.label(root, "ThanksCount", "", 20, {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -THANKS_COUNT_BOTTOM),
		Size = UDim2.fromOffset(400, THANKS_COUNT_HEIGHT),
		TextColor3 = C.Pink,
		TextStrokeTransparency = 0.3,
		Visible = false,
	})
	heartLayer = Ui.frame(root, "Hearts", { Size = UDim2.fromScale(1, 1) })
	thanksButton.Activated:Connect(function()
		if not thanksButton.Visible then
			return
		end
		thanksButton.Visible = false
		thanksUntil = 0
		State.emit("Sound", "Thanks")
		Net.event("Thanks"):FireServer()
	end)
end

-- 발사 게이지 칸 빗금 (Nick 12-10 "발사 버튼 타이밍 바에서 퍼펙트와 그레이트 쪽은 빗금으로 강조"):
-- 좋음(그레이트)·완벽(퍼펙트) 칸 안에 그림 없이 45도로 기운 가는 막대("/")를 늘어놓음.
-- 칸의 ClipsDescendants 는 네모로만 잘라 둥근 모서리는 못 막고, 기운(Rotation) 물체를 안 자른다는 옛 보고도 있어서
-- (Studio 0.749 에선 잘림, 12-11 실측) 자르기에 기대지 않음: 막대마다 칸 안(가장자리에서 HATCH_MARGIN 안쪽)에
-- 네 모서리가 다 들어가는 길이를 계산해서 놓음 (칸 밖·둥근 모서리 밖으로 안 삐져나감). 빗금 자리는 게이지 왼쪽 끝 기준이라
-- 좋음·완벽 칸의 빗금이 같은 줄로 이어져 보임. 칸마다 막대 3~10개, 한 번 만들고 끝 (프레임마다 도는 코드 없음, 폰 사양).
local HATCH_PERIOD = 11 -- 빗금 간격 (가로로 잰 거리, 기준 px)
local HATCH_WIDTH = 4 -- 빗금 굵기
local HATCH_MARGIN = 3 -- 칸 가장자리와 빗금 사이 틈 (칸의 둥근 모서리 4 밖으로도 안 나감)
local GAUGE_HEIGHT = 30 -- 발사 게이지 높이 (기준 px)

-- zone 안에 빗금. left·width = 게이지 왼쪽 끝에서 잰 칸의 왼쪽 끝·너비, height = 칸 높이 (모두 기준 px)
local function hatch(zone: GuiObject, left: number, width: number, height: number, color: Color3, transparency: number): Frame
	local holder = Ui.frame(zone, "Hatch", { Size = UDim2.fromScale(1, 1) })
	local x0, x1 = left + HATCH_MARGIN, left + width - HATCH_MARGIN
	local y0, y1 = HATCH_MARGIN, height - HATCH_MARGIN
	-- k 번째 빗금 = 게이지 좌표에서 x + y = k × 간격 인 선 (오른쪽으로 갈수록 올라감)
	for k = math.ceil((x0 + y0) / HATCH_PERIOD), math.floor((x1 + y1) / HATCH_PERIOD) do
		local c = k * HATCH_PERIOD
		local top = math.max(y0, c - x1) -- 칸 안에 든 선의 오른쪽 위 끝 y
		local bottom = math.min(y1, c - x0) -- 왼쪽 아래 끝 y
		-- 막대 양 끝을 굵기 절반씩 줄이면 네 모서리가 모두 칸 안에 듦. 굵기 두 배보다 짧은 모서리 조각은 점처럼 보여서 안 그림
		local length = (bottom - top) * math.sqrt(2) - HATCH_WIDTH
		if length >= HATCH_WIDTH * 2 then
			local y = (top + bottom) / 2
			Ui.frame(holder, "Stripe", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromOffset(c - y - left, y),
				Size = UDim2.fromOffset(HATCH_WIDTH, length),
				Rotation = 45,
				BackgroundColor3 = color,
				BackgroundTransparency = transparency,
			})
		end
	end
	return holder
end

local function buildLaunch()
	-- 큰 숫자는 전광판 아래, 선장 머리 위(외창 자리)에
	countdownLabel = Ui.bigLabel(root, "Countdown", "", 130, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.42),
		Size = UDim2.fromOffset(600, 150), -- 영어 "Launch!" (약 450) 도 칸 안에
		TextStrokeTransparency = 0.1,
		Visible = false,
	})
	launchPanel = Ui.frame(root, "LaunchPanel", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -36),
		Size = UDim2.fromOffset(560, 190),
		Visible = false,
	})
	launchHint = Ui.label(launchPanel, "Hint", "", 22, {
		Size = UDim2.new(1, 0, 0, 30),
		TextColor3 = C.Yellow,
	})
	-- 게이지: 표시가 왼쪽에서 오른쪽으로 움직이고, 밝은 칸에 왔을 때 누르면 완벽
	local total = Config.Captain.GaugeSeconds + Config.Captain.AutoDelay
	local target = Config.Captain.GaugeSeconds / total
	local gauge = Ui.frame(launchPanel, "Gauge", {
		Position = UDim2.fromOffset(0, 38),
		Size = UDim2.new(1, 0, 0, GAUGE_HEIGHT),
		BackgroundColor3 = C.Black,
		BackgroundTransparency = 0.4,
	})
	Ui.corner(gauge, 8)
	UiSkin.overlay(gauge, "Track") -- UI 틀 그림 (게이지 홈). 그림이 없으면 아무것도 안 함
	local goodHalf = Config.Captain.GoodWindow / total
	local good = Ui.frame(gauge, "Good", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(target, 0),
		Size = UDim2.fromScale(goodHalf * 2, 1),
		BackgroundColor3 = C.Green,
		BackgroundTransparency = 0.55,
	})
	local perfectHalf = Config.Captain.PerfectWindow / total
	local perfect = Ui.frame(gauge, "Perfect", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(target, 0),
		Size = UDim2.fromScale(perfectHalf * 2, 1),
		BackgroundColor3 = C.Yellow,
		BackgroundTransparency = 0,
	})
	if UiSkin.has() then
		-- 좋음·완벽 칸도 채움 그림 (위쪽 얇은 빛)
		for _, zone in ipairs({ good, perfect }) do
			Ui.corner(zone, 4)
			UiSkin.overlay(zone, "Fill")
		end
	end
	-- 좋음·완벽 칸 빗금: 좋음은 옅은 초록 바탕에 밝은 초록 줄, 완벽은 노랑 바탕에 주황 줄 (흰 바늘이 잘 보이는 색)
	local gaugeWidth = launchPanel.Size.X.Offset -- 게이지 너비 = 발사 판 너비
	hatch(good, gaugeWidth * (target - goodHalf), gaugeWidth * goodHalf * 2, GAUGE_HEIGHT, C.Green, 0.15)
	hatch(perfect, gaugeWidth * (target - perfectHalf), gaugeWidth * perfectHalf * 2, GAUGE_HEIGHT, C.Orange, 0.2)
	launchMarker = Ui.frame(gauge, "Marker", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.new(0, 8, 1, 14),
		BackgroundColor3 = C.White,
		BackgroundTransparency = 0,
	})
	Ui.corner(launchMarker, 4)
	UiSkin.needle(launchMarker) -- UI 틀 그림이 있으면 가는 막대 + 위·아래 끝 촉
	launchButton = Ui.button(launchPanel, "LaunchButton", Lang.t("발사!"), 44, C.Red, {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.fromOffset(320, 104),
	})
	Ui.stroke(launchButton, C.White, 3, 0.3)
	UiIcons.beside(launchButton, "Rocket", 64)
	Ui.shine(launchButton, 2.5)
end

local function pressLaunch()
	if launchSent or State.phase() ~= "Countdown" or not State.isCaptain() then
		return
	end
	local now = State.now()
	if now < State.number("LaunchAt") - Config.Captain.EarlyLimit then
		return -- 아직 누를 수 없음
	end
	launchSent = true
	State.emit("Sound", "Press")
	Net.event("Launch"):FireServer(now)
end

local function buildResults()
	endLabel = Ui.label(root, "EndLabel", "", 58, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.4),
		Size = UDim2.fromOffset(1000, 80),
		TextStrokeTransparency = 0.1,
		Visible = false,
	})
	ResultsUi.init(root)
end

-- ------------------------------------------------------------ 하트
-- 승무원 번호 seat 인 사람(봇) 머리 위가 화면의 어디인지 (화면 글자 판에 대한 비율). 화면 밖이면 nil
local function memberScreenPoint(seat: number): Vector2?
	local camera = workspace.CurrentCamera
	local head = State.memberPart(seat)
	if camera and head then
		local point, onScreen = camera:WorldToViewportPoint(head.Position + Vector3.new(0, 1.5, 0))
		if onScreen then
			local gui = root.Parent :: ScreenGui
			local size = gui.AbsoluteSize
			if size.X > 0 and size.Y > 0 then
				return Vector2.new(point.X / size.X, point.Y / size.Y)
			end
		end
	end
	return nil
end

local function flyHeart(fromSeat: number, toSeat: number)
	local from = memberScreenPoint(fromSeat) or Vector2.new(0.5 + (math.random() - 0.5) * 0.5, 0.8)
	local to = memberScreenPoint(toSeat) or Vector2.new(0.5, 0.42)
	-- 하트 그림이 있으면(UiIcons) 그 그림, 없으면 도형 하트
	local heart: GuiObject = UiIcons.make(heartLayer, "Thanks", 40, { Name = "Heart", AnchorPoint = Vector2.new(0.5, 0.5) })
		or Ui.heart(heartLayer, 34, C.Pink)
	heart.Position = UDim2.fromScale(from.X, from.Y)
	local tween = Ui.tween(heart, 0.9, { Position = UDim2.fromScale(to.X, to.Y) }, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)
	tween.Completed:Connect(function()
		heart:Destroy()
	end)
	task.delay(2, function()
		if heart.Parent then
			heart:Destroy()
		end
	end)
end

-- ------------------------------------------------------------ 신호 처리
local function onLaunched(info: any)
	local quality = info.quality
	if quality == "perfect" then
		toast(Lang.f("완벽한 발사! 초반 속도 +%d%%", math.floor(info.bonus * 100 + 0.5)), 4)
	elseif quality == "good" then
		toast(Lang.f("좋은 발사! 초반 속도 +%d%%", math.floor(info.bonus * 100 + 0.5)), 4)
	elseif quality == "early" then
		toast(Lang.t("발사! 조금 빨랐습니다"), 3)
	elseif quality == "late" then
		toast(Lang.t("발사! 조금 늦었습니다"), 3)
	else
		toast(Lang.t("자동 발사!"), 3)
	end
	flash(C.White, 0.45, 0.6) -- 속도선·고리·도장 글자는 MomentFx 가 그림: 화면 전체 번쩍임은 약하게
end

local function onItemUsed(info: any)
	if type(info) ~= "table" then
		return
	end
	local booster = Boosters.get(info.item)
	local itemName = if booster then booster.Name else "부스터"
	itemBanner.Text = Lang.f("%s 님이 %s 썼습니다!", tostring(info.name), Fmt.josa(itemName, "을", "를"))
	itemBanner.Visible = true
	itemBannerUntil = os.clock() + info.thanksSeconds + 1
	thanksCount.Text = ""
	thanksCount.Visible = true
	if booster then
		toast(string.format("%s: %s", Lang.t(booster.Name), Lang.t(booster.Desc)), 4)
	end
	-- 부스터마다 다른 연출은 MomentFx 가 그림: 화면 전체 번쩍임은 약하게 (웜홀만 조금 길게)
	if info.item == "Wormhole" then
		flash(C.Purple, 0.4, 1.0)
	else
		flash(if booster then BoosterMenu.colorOf(booster.Id) else C.Orange, 0.25, 0.6)
	end
	if info.userId ~= player.UserId or info.isBot then
		thanksButton.Visible = true
		thanksUntil = os.clock() + info.thanksSeconds
	end
end

local function onThanksFx(info: any)
	thanksCount.Text = Lang.f("감사 %d", info.count)
	flyHeart(info.fromSeat, info.toSeat)
end

local function onFlightEnd(info: any)
	endLabel.Position = UDim2.fromScale(0.5, 0.4)
	if info.escaped then
		endLabel.Text = Lang.t("폭발권 밖으로 탈출했습니다!")
		endLabel.TextColor3 = C.Yellow
		flash(C.White, 0.8, 1.2)
	elseif State.aboard() then
		-- 엔딩: 바깥 시점으로 바뀌는 순간은 짧게만 번쩍임 (터지는 순간에 크게 번쩍임: EndingBlast).
		-- 글자는 위쪽(위쪽 제목 아래)에 띄워 가운데에서 터지는 로켓을 가리지 않게
		endLabel.Text = Lang.t("충격파에 따라잡혔습니다")
		endLabel.TextColor3 = C.Red
		endLabel.Position = UDim2.fromScale(0.5, ENDING_LABEL_Y)
		flash(C.Orange, 0.35, 0.3)
	else
		endLabel.Text = Lang.t("충격파에 따라잡혔습니다")
		endLabel.TextColor3 = C.Red
		flash(C.Orange, 0.9, 1.4)
	end
	endLabel.Visible = true
	-- 엔딩(탄 사람): 충격파가 로켓을 집어삼키는 동안 띄우고 로켓이 터지는 순간 지움 (불덩이 기둥이 화면 위쪽까지 올라옴)
	endUntil = os.clock() + (if not info.escaped and State.aboard() then Config.Ending.BlastAt else 2.2)
end

-- ------------------------------------------------------------ 매 프레임
local function updateBanner(phase: string)
	if phase == "Join" then
		local left = State.phaseLeft()
		bannerTitle.Text = Lang.f("행성 붕괴까지 %s", Fmt.clock(left))
		bannerTitle.TextColor3 = if left <= 10 then C.Orange else C.Text
		local joined = State.number("JoinedCount")
		local total = State.number("PlayerCount")
		if State.joined() then
			bannerSub.Text = Lang.f("탑승 완료 · %d/%d명 탑승 · 곧 로켓을 조립합니다", joined, total)
		else
			bannerSub.Text = Lang.f("탑승 버튼을 누르거나 엘리베이터로 올라가 로켓에 타세요 · %d/%d명 탑승", joined, total)
		end
	elseif phase == "Build" then
		bannerTitle.Text = Lang.f("로켓 조립 중 %s", Fmt.clock(State.phaseLeft()))
		bannerTitle.TextColor3 = C.Text
		local gear = State.gearName()
		local captain = State.text("CaptainName")
		if State.isCaptain() then
			bannerSub.Text = Lang.t("당신이 선장입니다! 카운트다운이 0이 될 때 발사 버튼을 누르세요")
			bannerSub.TextColor3 = C.Yellow
		else
			bannerSub.Text = Lang.f("승무원 %d명 · 장비 %s · 예상 거리 %s · 선장 %s", State.number("CrewCount"), gear, Fmt.km(State.number("ExpectedKm")), if captain ~= "" then captain else Lang.t("없음"))
			bannerSub.TextColor3 = C.Dim
		end
	elseif phase == "Countdown" then
		bannerTitle.Text = Lang.t("발사 카운트다운")
		bannerTitle.TextColor3 = C.Text
		local captain = State.text("CaptainName")
		if State.isCaptain() then
			bannerSub.Text = Lang.t("0이 되는 순간에 발사 버튼!")
			bannerSub.TextColor3 = C.Yellow
		else
			bannerSub.Text = if captain ~= "" then Lang.f("선장 %s 님이 발사 버튼을 누릅니다", captain) else Lang.t("자동으로 발사됩니다")
			bannerSub.TextColor3 = C.Dim
		end
	elseif phase == "Flight" then
		-- 비행 거리는 아래 가운데 거리 판에 (Nick 11-29). 위쪽은 지금 스테이지와 다음 스테이지까지
		-- (탈출 지점 = 이번 판 행성 규칙의 폭발권 밖이 그 스테이지 안에 있으면 거기까지)
		local index, _, toNext = Route.progress(State.flight.km, State.rules().EscapeKm)
		bannerTitle.Text = Lang.t(Route.stage(index).Name)
		bannerTitle.TextColor3 = C.Text
		bannerSub.Text = Lang.f("다음 스테이지까지 %s", Fmt.km(toNext))
		bannerSub.TextColor3 = C.Dim
	else
		bannerTitle.Text = Lang.t("정산")
		bannerTitle.TextColor3 = C.Text
		bannerSub.Text = Lang.f("다음 판까지 %s", Fmt.clock(State.phaseLeft()))
		bannerSub.TextColor3 = C.Dim
	end
end

local function updateFlight()
	local f = State.flight

	-- 아래 가운데 거리 판: 비행 거리, 충격파와의 거리 (제목 줄에 도달 예상 시간. 다가오면 주황, 위기면 빨강)
	flightKmLabel.Text = Fmt.km(f.km)
	local gap = math.max(f.km - f.waveKm, 0)
	waveKmLabel.Text = Fmt.km(gap)
	local eta = State.number("Eta")
	local crisis = State.flag("Crisis")
	if eta >= Config.Crisis.EtaLimit then
		waveTitle.Text = Lang.t("충격파와의 거리 · 아직 멀리")
		waveTitle.TextColor3 = C.Dim
	else
		waveTitle.Text = Lang.f("충격파와의 거리 · 약 %d초 뒤 도달", math.ceil(eta))
		waveTitle.TextColor3 = if crisis then C.Red else C.Orange
	end
	waveKmLabel.TextColor3 = if crisis then C.Red else C.Text
	distanceStroke.Color = if crisis then C.Red else C.Line
	-- 충격파를 밀어낸 직후: 제목 줄은 늘린 초, 숫자·테두리는 하늘색 (숫자 자체는 서버 값을 따라 커짐)
	local pushed = (os.clock() - pushAt) / Config.Push.FxSeconds
	if pushed >= 0 and pushed < 1 then
		waveTitle.Text = Lang.f("충격파 밀어냄! +%d초", pushSeconds)
		waveTitle.TextColor3 = C.Cyan
		waveKmLabel.TextColor3 = C.Cyan
		distanceStroke.Color = C.Cyan
	end

	local best = State.number("BestKm")
	if best <= 0 then
		recordLabel.Text = Lang.t("첫 비행")
		recordSub.Text = Lang.t("이번 거리가 첫 기록")
		recordSub.TextColor3 = C.Dim
	else
		recordLabel.Text = Fmt.km(best)
		if f.km >= best then
			recordSub.Text = Lang.t("신기록 갱신 중!")
			recordSub.TextColor3 = C.Yellow
		else
			recordSub.Text = Lang.f("기록까지 %s", Fmt.km(best - f.km))
			recordSub.TextColor3 = C.Dim
		end
	end

	-- 위기
	crisisBorder.Visible = crisis
	crisisLabel.Visible = crisis
	if crisis then
		local pulse = 0.5 + 0.5 * math.sin(os.clock() * 9)
		for _, bar in ipairs(crisisEdges) do
			bar.BackgroundTransparency = 0.15 + 0.5 * pulse
		end
		if crisisGlow then
			crisisGlow.Transparency = 0.3 + 0.45 * pulse
		end
		crisisLabel.Text = Lang.f("충격파 접근! 약 %d초 뒤 도달", math.ceil(eta))
	end
end

local function updateLaunch()
	local launchAt = State.number("LaunchAt")
	local left = launchAt - State.now()
	countdownLabel.Visible = true
	if left > 0 then
		countdownLabel.Text = tostring(math.ceil(left))
		countdownLabel.TextColor3 = if left <= 3 then C.Yellow else C.Text
	else
		countdownLabel.Text = Lang.t("발사!")
		countdownLabel.TextColor3 = C.Orange
	end
	local captain = State.isCaptain()
	launchPanel.Visible = captain
	if captain then
		local total = Config.Captain.GaugeSeconds + Config.Captain.AutoDelay
		local x = math.clamp((Config.Captain.GaugeSeconds - left) / total, 0, 1)
		launchMarker.Position = UDim2.fromScale(x, 0.5)
		if launchSent then
			launchHint.Text = Lang.t("발사 신호를 보냈습니다")
			launchButton.BackgroundColor3 = C.PanelLight
		elseif left > Config.Captain.EarlyLimit then
			launchHint.Text = Lang.t("표시가 밝은 칸에 올 때 누르세요")
			launchButton.BackgroundColor3 = C.PanelLight
		else
			launchHint.Text = Lang.t("지금!")
			launchButton.BackgroundColor3 = C.Red
		end
	end
end

function Hud.update(dt: number)
	local phase = State.phase()
	local clock = os.clock()
	updateBanner(phase)

	-- 서버가 내 티켓을 저장소에서 읽기 전에는 수를 적지 않음 (0 장으로 보이지 않게)
	walletLabel.Text = if player:GetAttribute("TicketsReady") == false then Lang.t("티켓 …") else Lang.f("티켓 %d", State.myNumber("Tickets"))

	placeUnderBoard()

	-- 탑승 버튼
	local showJoin = phase == "Join"
	joinButton.Visible = showJoin
	if showJoin then
		if State.joined() then
			joinButton.Text = Lang.t("탑승 취소")
			joinButton.BackgroundColor3 = C.PanelLight
		else
			joinButton.Text = Lang.t("탑승")
			joinButton.BackgroundColor3 = C.Green
		end
	end

	-- 비행 (충격파에 잡히면 엔딩 동안 비행 판을 숨겨 터지는 장면만 보이게)
	local flying = State.flying()
	rightPanel.Visible = flying
	-- 최고 기록 판은 오른쪽 위 칸 줄 맨 아래: Studio 테스트(디버그 버튼이 보임)면 그 버튼 아래, 아니면 시점 버튼 바로 아래 (Ui.Side)
	local recordTop = if State.canDebug() then Ui.Side.RecordTopDebug else Ui.Side.RecordTop
	if rightPanel.Position.Y.Offset ~= recordTop then
		rightPanel.Position = UDim2.new(1, -Ui.Side.Right, 0, recordTop)
	end
	distanceBar.Visible = flying
	if flying then
		updateFlight()
	else
		crisisBorder.Visible = false
		crisisLabel.Visible = false
	end
	ghostNote.Visible = State.role() == "Ghost" and (phase == "Build" or phase == "Countdown" or phase == "Flight")

	-- 카운트다운과 선장 발사
	if phase == "Countdown" then
		updateLaunch()
	else
		countdownLabel.Visible = false
		launchPanel.Visible = false
	end

	-- 아이템 알림, 감사 버튼
	if itemBanner.Visible and (clock > itemBannerUntil or not flying) then
		itemBanner.Visible = false
		thanksCount.Visible = false
	end
	if thanksButton.Visible then
		if clock > thanksUntil or not flying then
			thanksButton.Visible = false
		else
			thanksButton.Text = Lang.f("고마워요! (%d)", math.ceil(thanksUntil - clock))
		end
	end

	-- 한 줄 안내
	if toastLabel.Visible and clock > toastUntil then
		toastLabel.Visible = false
	end

	-- 비행 끝 문구와 정산
	if endLabel.Visible and clock > endUntil then
		endLabel.Visible = false
	end
	ResultsUi.update(dt)
end

function Hud.init()
	local _, flashBase = Ui.screen("RoflyFlash", 5)
	flashRoot = flashBase
	flashFrame = Ui.frame(flashRoot, "Flash", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = C.White,
		BackgroundTransparency = 1,
	})
	local _, base = Ui.screen("RoflyHud", 10)
	root = base

	buildBanner()
	buildWallet()
	buildJoin()
	buildFlightPanels()
	buildDistanceBar()
	fitFlightTexts()
	Lang.onChanged(fitFlightTexts)
	buildCrisis()
	buildItem()
	buildLaunch()
	buildResults()

	launchButton.MouseButton1Down:Connect(pressLaunch)
	-- 스페이스는 기본 조작(점프)에 묶여 있으면 "이미 처리된 입력"으로 오기도 해서, 그 표시는 보지 않고
	-- 채팅 등 글자를 치는 중인지만 확인합니다. (엔터는 채팅을 보내는 키라서 발사 키로 쓰지 않음)
	UserInputService.InputBegan:Connect(function(input: InputObject)
		if State.typing() then
			return
		end
		local key = input.KeyCode
		if key == Enum.KeyCode.Space or key == Enum.KeyCode.ButtonA then
			pressLaunch()
		end
	end)

	State.on("Launched", onLaunched)
	State.on("MissionResult", function(info: any)
		if type(info) == "table" and type(info.pushSeconds) == "number" and info.pushSeconds > 0 then
			pushAt = os.clock()
			pushSeconds = math.max(1, math.floor(info.pushSeconds + 0.5))
		end
	end)
	State.on("ItemUsed", onItemUsed)
	State.on("ThanksFx", onThanksFx)
	State.on("FlightEnd", onFlightEnd)
	State.on("EndingBlast", function()
		flash(C.White, 0.85, 0.9) -- 엔딩에서 로켓이 터지는 순간
	end)
	State.on("Announce", function(text: any, ...: any)
		if type(text) == "string" then
			toast(Lang.msg(text, ...), 4) -- 서버는 한국어 틀 + 값을 보냄: 내 언어로
		end
	end)
	State.on("Toast", function(text: any)
		if type(text) == "string" then
			toast(text, 3)
		end
	end)
	State.on("Phase", function(phase: string)
		if phase == "Countdown" then
			launchSent = false
		elseif phase == "Join" then
			itemBanner.Visible = false
			thanksButton.Visible = false
			thanksCount.Visible = false
			heartLayer:ClearAllChildren()
		end
	end)
end

return Hud
