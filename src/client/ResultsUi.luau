-- 정산 화면 (시상식). Nick 11-29: "정산 결과 너무 결과만 딱 보여줌, 시상되는 케릭터들은 케릭터 외형 띄워주고
-- 좀 더 보기 이쁘게". Hud 가 바탕(RoflyHud)에 만들고(init) 매 프레임 부릅니다(update).
--
-- 정산 신호를 받고 Config.Results.ShowDelay 초 뒤(비행 끝 문구를 먼저 보여 줌) 판이 나와 차례로 펼쳐집니다.
-- 시각은 판이 나온 뒤 초 (Config.Results):
--   0         판이 살짝 커지며 나타나고 거리 숫자가 0 에서 올라감(CountSeconds). 서버 신기록이면 끝에 도장
--   AwardAt   시상대: 미션왕(왼쪽) → 구원자(오른쪽) → 영웅(가운데·가장 높은 단) 차례로 AwardGap 간격.
--             단이 올라오고 받은 사람의 아바타 전신이 튀어나오고 머리 위에 표(왕관·과녁·하트).
--             영웅은 뒤에 도는 빛줄기·빛 고리·색종이. 내가 받은 상에는 '나' 딱지
--   MineAt    내 보상·기여·기록 줄이 MineGap 간격으로
-- 다음 행성 슬롯이 나오는 순간(PlanetSlot 과 같은 조건) 사라집니다. 슬롯 판(760x520)이 이 판(756x516)을 다 덮음.
--
-- 아바타는 Roblox 가 그려 두는 전신 썸네일(rbxthumb, 투명 배경 352px)이라 3D 모델·뷰포트가 없어 가볍습니다(폰 사양).
-- 불러오기 전이거나 불러올 수 없으면(Studio 의 가상 플레이어는 UserId 가 0 이하) 그 자리에 실루엣을 그립니다.

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Fmt = require(Shared:WaitForChild("Fmt"))
local Lang = require(Shared:WaitForChild("Lang"))

local State = require(script.Parent:WaitForChild("State"))
local Ui = require(script.Parent:WaitForChild("Ui"))
local UiIcons = require(script.Parent:WaitForChild("UiIcons"))

local ResultsUi = {}

local C = Ui.Colors
local R = Config.Results
local player = Players.LocalPlayer

-- 판 크기 (기준 단위). 다음 행성 슬롯 판(760x520, 같은 가운데)이 다 덮는 크기
local W = 756
local H = 516
ResultsUi.Width = W
ResultsUi.Height = H

-- 위쪽: 'N판 결과' · 거리 · 둘째 줄
local HEAD_Y = 8
local DISTANCE_Y = 26
local DISTANCE_SIZE = 50
local DISTANCE_MIN_SIZE = 30
local DISTANCE_WIDTH = W - 2 * 176 -- 거리 글자가 들어갈 너비 (오른쪽 위 신기록 도장과 겹치지 않게)
local LINE_Y = 84

-- 시상대: 단 아래 끝을 맞추고 가운데(영웅) 단이 더 높고 넓음
local PODIUM_BOTTOM = 370
local PODIUM_GAP = 8
local HERO_BLOCK = Vector2.new(236, 96)
local SIDE_BLOCK = Vector2.new(214, 76)
local HERO_AVATAR = 150
local SIDE_AVATAR = 124
local FEET_SINK = 20 -- 아바타 발이 단 뒤로 살짝 묻힘 (썸네일 아래 여백만큼. 아바타는 단 뒤에 그려서 떠 보이지 않게)
local NAME_MIN_SIZE = 12

-- 아래쪽: 내 줄
local DIVIDER_Y = 378
local ROW_TITLE_X = 56
local ROW_TEXT_LEFT = 176
local ROW_TEXT_WIDTH = W - ROW_TEXT_LEFT - 56
local ROW_MIN_SIZE = 14
local ROW_MIN_SIZE_EN = 11 -- 영어는 같은 줄이 더 길어서 (보상 줄의 코인 내역) 14 로도 넘치면 여기까지 줄임

-- 영웅 색종이: 아바타 가운데에서 위로 터져 나풀나풀 떨어짐 (기준 단위/초)
local CONFETTI_GRAVITY = 900
local CONFETTI_FALL = 220 -- 떨어지는 빠르기 한도 (공기 저항)
local CONFETTI_COLORS = { C.Yellow, C.Cyan, C.Pink, C.Green, C.Purple, C.Orange, C.White }

local AVATAR_URL = "rbxthumb://type=Avatar&id=%d&w=352&h=352"

local LAUNCH_TEXT = {
	perfect = "완벽한 발사",
	good = "좋은 발사",
	early = "이른 발사",
	late = "늦은 발사",
	auto = "자동 발사",
}

-- 시상 3종. order: 나오는 차례(0 부터), side: -1 왼쪽 · 0 가운데 · 1 오른쪽
type Spec = { key: string, title: string, color: Color3, order: number, side: number }
local SPECS: { Spec } = {
	{ key = "King", title = "미션왕", color = C.Cyan, order = 0, side = -1 },
	{ key = "Savior", title = "구원자", color = C.Pink, order = 1, side = 1 },
	{ key = "Hero", title = "영웅", color = C.Yellow, order = 2, side = 0 },
}
ResultsUi.Specs = SPECS

type Podium = {
	spec: Spec,
	at: number, -- 나오는 시각 (판이 나온 뒤 초)
	winner: boolean,
	mine: boolean,
	x: number,
	centerY: number, -- 아바타 가운데 높이
	block: Frame,
	blockSize: Vector2,
	avatar: Frame,
	avatarScale: UIScale,
	image: ImageLabel?,
	silhouette: Frame,
	glows: { Frame },
	badge: Frame?,
	badgeScale: UIScale?,
	badgeY: number,
	meTag: Frame?,
	meScale: UIScale?,
	sounded: boolean,
}

type Piece = { frame: Frame, x: number, y: number, vx: number, vy: number, rot: number, spin: number, sway: number, born: number }

type Row = { title: TextLabel?, text: TextLabel, x: number, y: number, at: number, stroke: number }

type View = {
	prefix: string,
	km: number,
	record: boolean,
	counted: boolean,
	distance: TextLabel,
	line: TextLabel,
	stamp: Frame?,
	stampScale: UIScale?,
	stampSounded: boolean,
	podiums: { Podium },
	hero: Podium?,
	rays: { Frame },
	ring: Frame?,
	ringStroke: UIStroke?,
	confetti: { Piece },
	confettiDone: boolean,
	rng: Random,
	badges: TextLabel?,
	badgesScale: UIScale?,
	badgesSounded: boolean,
	rows: { Row },
}

local panel: Frame
local panelScale: UIScale
local pending: any = nil -- 받은 정산 자료
local showAt = 0 -- 판을 보일 시각 (os.clock)
local shownAt = 0 -- 판이 처음 보인 시각 (os.clock)
local view: View? = nil -- 지금 판에 만든 것들

-- ------------------------------------------------------------ 도우미
local function clamp01(x: number): number
	return math.clamp(x, 0, 1)
end

local function easeOut(x: number): number
	local u = 1 - clamp01(x)
	return 1 - u * u * u
end

-- 살짝 넘쳤다가 돌아옴 (0 → 약 1.1 → 1)
local function easeBack(x: number): number
	local u = clamp01(x) - 1
	return 1 + 2.70158 * u * u * u + 1.70158 * u * u
end

local function mix(a: Color3, b: Color3, t: number): Color3
	return a:Lerp(b, t)
end

-- 아바타 전신 썸네일 주소. 진짜 계정이 아니면(UserId 0 이하) nil
function ResultsUi.avatarUrl(userId: any): string?
	if type(userId) ~= "number" or userId <= 0 then
		return nil
	end
	return string.format(AVATAR_URL, userId)
end

-- 글자가 width 안에 한 줄로 들어가는 가장 큰 크기: size 에서 2씩 줄여 minSize 까지.
-- TextScaled 와 UITextSizeConstraint 는 화면 전체를 줄이는 UIScale 아래에서 어떻게 되는지 문서로 확인되지
-- 않아 쓰지 않고, 글자 너비를 직접 잽니다 (너비는 글자 크기에 비례하므로 기준 단위 그대로 견줌).
local function fitSize(text: string, size: number, width: number, minSize: number): number
	local fit = size
	while fit > minSize do
		local ok, bounds = pcall(function()
			return TextService:GetTextSize(text, fit, Ui.Font, Vector2.new(100000, 1000))
		end)
		if not ok or bounds.X <= width then
			break
		end
		fit = math.max(fit - 2, minSize)
	end
	return fit
end
ResultsUi.fitSize = fitSize

local function rowTextSize(text: string, size: number): number
	local fit = fitSize(text, size, ROW_TEXT_WIDTH, ROW_MIN_SIZE)
	return math.min(fit, Ui.fitText(text, fit, ROW_MIN_SIZE_EN, ROW_TEXT_WIDTH)) -- 한국어는 fit 그대로
end

-- 이름 첫 글자 (실루엣 머리에)
local function initialOf(name: string): string
	local ok, first = pcall(function(): string?
		for _, code in utf8.codes(name) do
			return utf8.char(code)
		end
		return nil
	end)
	if ok and first then
		return string.upper(first)
	end
	return "?"
end

local function circle(parent: Instance, name: string, props: { [string]: any }): Frame
	local frame = Ui.frame(parent, name, props)
	Ui.make("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = frame })
	return frame
end

local function gradient(parent: Instance, top: Color3, bottom: Color3)
	Ui.make("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new(top, bottom),
		Parent = parent,
	})
end

-- ------------------------------------------------------------ 머리 위 표 (왕관·과녁·하트)
local function crown(parent: Frame, color: Color3)
	local base = Ui.frame(parent, "Base", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.new(0.9, 0, 0.3, 0),
		BackgroundColor3 = color,
		BackgroundTransparency = 0,
		ZIndex = 9,
	})
	Ui.corner(base, 2)
	for i, spot in ipairs({ { 0.2, 0.42 }, { 0.5, 0.28 }, { 0.8, 0.42 } }) do
		local tip = Ui.frame(parent, "Tip" .. i, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(spot[1], spot[2]),
			Size = UDim2.fromScale(0.36, 0.42),
			Rotation = 45,
			BackgroundColor3 = color,
			BackgroundTransparency = 0,
			ZIndex = 9,
		})
		Ui.make("UIAspectRatioConstraint", { AspectRatio = 1, Parent = tip })
		Ui.corner(tip, 2)
	end
	Ui.stroke(base, Color3.fromRGB(120, 80, 0), 1.5, 0.2)
end

local function target(parent: Frame, color: Color3)
	local ring = circle(parent, "Ring", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.86, 0.86),
		BackgroundTransparency = 1,
		ZIndex = 9,
	})
	Ui.make("UIAspectRatioConstraint", { AspectRatio = 1, Parent = ring })
	Ui.stroke(ring, color, 3, 0)
	local dot = circle(parent, "Dot", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.32, 0.32),
		BackgroundColor3 = color,
		BackgroundTransparency = 0,
		ZIndex = 9,
	})
	Ui.make("UIAspectRatioConstraint", { AspectRatio = 1, Parent = dot })
end

local BADGE_ICON = 48 -- GPT 그림(UiIcons, Nick 12-09)이 있을 때 머리 위 표 크기

local function buildBadge(spec: Spec, x: number, y: number): (Frame, UIScale)
	local icon = UiIcons.has(spec.key)
	local badge = Ui.frame(panel, "Badge_" .. spec.key, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		-- 그림 표는 커서 아래 끝이 예전 표와 같은 높이가 되게 올림 (아바타 머리를 덜 가림)
		Position = UDim2.fromOffset(x, if icon then y - 11 else y),
		Size = if icon then UDim2.fromOffset(BADGE_ICON, BADGE_ICON) else UDim2.fromOffset(30, 26),
		ZIndex = 9,
		Visible = false,
	})
	local scale = Ui.make("UIScale", { Scale = 0, Parent = badge })
	if icon then
		UiIcons.make(badge, spec.key, BADGE_ICON, { Size = UDim2.fromScale(1, 1), ZIndex = 9 })
	elseif spec.key == "Hero" then
		crown(badge, spec.color)
	elseif spec.key == "King" then
		target(badge, spec.color)
	else
		local heart = Ui.heart(badge, 26, spec.color)
		heart.Position = UDim2.fromScale(0.5, 0.5)
		heart.ZIndex = 9
		for _, piece in ipairs(heart:GetChildren()) do
			if piece:IsA("GuiObject") then
				piece.ZIndex = 9
			end
		end
	end
	return badge, scale
end

-- ------------------------------------------------------------ 시상 내용
-- 구원자 줄의 부스터 이름. 한국어는 "터보 엔진으로". 영어는 짧은 이름 (Rescue Fuel → Rescue, 영어 표의 "short|…"):
-- 시상 칸이 좁아서 긴 이름이면 줄이 가장 작은 글자가 되고, 'Resonance Core +123.4K km · Thanks 49' 는 그러고도 끝이 잘림
local function itemText(item: string): string
	return if Lang.Code == "ko" then Fmt.josa(item, "으로", "로") else Lang.t(item, "short")
end

-- 받은 사람(없으면 nil), 이름 줄, 내용 줄
local function awardText(spec: Spec, common: any): (any, string, string)
	if spec.key == "Hero" then
		local hero = common.hero
		if type(hero) == "table" then
			return hero, Lang.name(hero.name), Lang.f("기여 %s", Fmt.km(hero.value))
		end
	elseif spec.key == "King" then
		local king = common.king
		if type(king) == "table" then
			return king, Lang.name(king.name), Lang.f("%d연속 성공", king.value)
		end
	else
		local savior = common.savior
		if type(savior) == "table" then
			local item = if type(common.saviorItem) == "string" and common.saviorItem ~= "" then common.saviorItem else "부스터"
			return savior, Lang.name(savior.name), Lang.f("%s +%s · 감사 %d", itemText(item), Fmt.km(savior.extra), savior.value)
		end
		local botSave = common.botSave
		if type(botSave) == "table" and type(botSave.km) == "number" and botSave.km > 0 then
			return nil, Lang.t("없음"), Lang.f("봇의 %s +%s", itemText(tostring(botSave.item)), Fmt.km(botSave.km))
		end
	end
	return nil, Lang.t("없음"), ""
end

local function buildPodium(spec: Spec, common: any): Podium
	local hero = spec.side == 0
	local winnerInfo, nameText, statText = awardText(spec, common)
	local winner = winnerInfo ~= nil
	local mine = winner and winnerInfo.userId == player.UserId
	local size = if hero then HERO_BLOCK else SIDE_BLOCK
	local x = W / 2 + spec.side * ((HERO_BLOCK.X + SIDE_BLOCK.X) / 2 + PODIUM_GAP)
	local blockTop = PODIUM_BOTTOM - size.Y
	local avatarSize = if hero then HERO_AVATAR else SIDE_AVATAR
	local avatarTop = blockTop + FEET_SINK - avatarSize
	local centerY = avatarTop + avatarSize * 0.5
	local accent = if winner then spec.color else C.Line

	-- 뒤 빛무리 (겹친 원 3개)
	local glows = {}
	if winner then
		for i, k in ipairs({ 0.8, 1.08, 1.36 }) do
			local d = avatarSize * k
			glows[i] = circle(panel, "Glow", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromOffset(x, centerY),
				Size = UDim2.fromOffset(d, d),
				BackgroundColor3 = spec.color,
				BackgroundTransparency = 1,
				ZIndex = 3,
			})
		end
	end

	-- 단: 위가 상 색으로 살짝 물든 판, 윗면에 상 색 띠, 안에 상 이름·받은 사람·내용
	local block = Ui.frame(panel, "Podium_" .. spec.key, {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromOffset(x, PODIUM_BOTTOM),
		Size = UDim2.fromOffset(size.X, size.Y),
		BackgroundColor3 = C.White,
		BackgroundTransparency = 0,
		ClipsDescendants = true,
		ZIndex = 5,
		Visible = false,
	})
	Ui.corner(block, 10)
	gradient(block, mix(C.PanelLight, accent, if winner then 0.22 else 0.05), mix(C.Panel, accent, if winner then 0.06 else 0))
	Ui.stroke(block, if mine then C.Pink else accent, if mine then 3 else 1.5, if mine then 0 elseif winner then 0.25 else 0.55)
	local band = Ui.frame(block, "Band", {
		Position = UDim2.fromOffset(10, 0),
		Size = UDim2.new(1, -20, 0, 4),
		BackgroundColor3 = accent,
		BackgroundTransparency = if winner then 0 else 0.4,
		ZIndex = 5,
	})
	Ui.corner(band, 2)
	-- 폰에서는 화면 전체가 0.5배쯤 줄어드므로 작은 글자도 16 이상
	local titleSize = if hero then 18 else 16
	local nameSize = if hero then 24 else 20
	local statSize = if hero then 18 else 16
	local inner = size.X - 16
	local nameY = if hero then 30 else 24
	local statY = if hero then 61 else 50
	Ui.label(block, "AwardTitle", Lang.t(spec.title, "award"), titleSize, {
		Position = UDim2.fromOffset(0, 8),
		Size = UDim2.new(1, 0, 0, titleSize + 4),
		TextColor3 = if winner then spec.color else C.Dim,
		ZIndex = 5,
	})
	Ui.label(block, "AwardName", nameText, fitSize(nameText, nameSize, inner, NAME_MIN_SIZE), {
		Position = UDim2.fromOffset(8, nameY),
		Size = UDim2.fromOffset(inner, nameSize + 6),
		TextColor3 = if winner then C.Text else C.Dim,
		TextTruncate = Enum.TextTruncate.AtEnd, -- 가장 작게 해도 넘치면 끝을 줄임
		ZIndex = 5,
	})
	if statText ~= "" then
		Ui.label(block, "AwardStat", statText, fitSize(statText, statSize, inner, NAME_MIN_SIZE), {
			Position = UDim2.fromOffset(8, statY),
			Size = UDim2.fromOffset(inner, statSize + 4),
			TextColor3 = if winner then spec.color else C.Dim,
			TextTruncate = Enum.TextTruncate.AtEnd,
			ZIndex = 5,
		})
	end

	-- 아바타: 발이 단 뒤에 살짝 묻혀 서고, 발 쪽을 축으로 커지며 단 뒤에서 솟아오름
	local avatar = Ui.frame(panel, "Avatar_" .. spec.key, {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromOffset(x, blockTop + FEET_SINK),
		Size = UDim2.fromOffset(avatarSize, avatarSize),
		ZIndex = 4, -- 빛무리(3) 위, 단(5) 뒤
		Visible = false,
	})
	local avatarScale = Ui.make("UIScale", { Scale = 0, Parent = avatar })
	-- 실루엣 (썸네일이 오기 전·못 불러올 때. 받은 사람이 없으면 흐린 물음표)
	local silhouette = Ui.frame(avatar, "Silhouette", { Size = UDim2.fromScale(1, 1), ZIndex = 6 })
	local tint = if winner then spec.color else C.Line
	local headPart = circle(silhouette, "Head", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.08),
		Size = UDim2.fromScale(0.32, 0.32),
		BackgroundColor3 = tint,
		BackgroundTransparency = if winner then 0.35 else 0.55,
		ZIndex = 6,
	})
	local body = Ui.frame(silhouette, "Body", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.43),
		Size = UDim2.fromScale(0.48, 0.5),
		BackgroundColor3 = tint,
		BackgroundTransparency = if winner then 0.35 else 0.55,
		ZIndex = 6,
	})
	Ui.make("UICorner", { CornerRadius = UDim.new(0.3, 0), Parent = body })
	Ui.label(headPart, "Initial", if winner then initialOf(nameText) else "?", math.floor(avatarSize * 0.2), {
		TextColor3 = if winner then C.White else C.Dim,
		ZIndex = 7,
	})
	local image: ImageLabel? = nil
	local url = if winner then ResultsUi.avatarUrl(winnerInfo.userId) else nil
	if url then
		image = Ui.make("ImageLabel", {
			Name = "AvatarImage",
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Size = UDim2.fromScale(1, 1),
			Image = url,
			ScaleType = Enum.ScaleType.Fit,
			ZIndex = 7,
			Parent = avatar,
		})
	end

	-- 머리 위 표 (받은 사람이 있을 때)
	local badge, badgeScale = nil, nil
	local badgeY = avatarTop - 4
	if winner then
		badge, badgeScale = buildBadge(spec, x, badgeY)
	end

	-- 내가 받은 상: 분홍 '나' 딱지 (다른 화면의 내 칸 표시와 같은 색)
	local meTag, meScale = nil, nil
	if mine then
		meTag = Ui.frame(panel, "MeTag", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(x + avatarSize * 0.36, avatarTop + avatarSize * 0.3),
			Size = UDim2.fromOffset(36, 24),
			BackgroundColor3 = C.Pink,
			BackgroundTransparency = 0,
			ZIndex = 10,
			Visible = false,
		})
		Ui.corner(meTag :: Frame, 12)
		Ui.stroke(meTag :: Frame, C.White, 2, 0)
		Ui.label(meTag :: Frame, "Text", Lang.t("나"), 16, { ZIndex = 11, TextStrokeTransparency = 1 })
		meScale = Ui.make("UIScale", { Scale = 0, Parent = meTag })
	end

	return {
		spec = spec,
		at = R.AwardAt + spec.order * R.AwardGap,
		winner = winner,
		mine = mine,
		x = x,
		centerY = centerY,
		block = block,
		blockSize = size,
		avatar = avatar,
		avatarScale = avatarScale,
		image = image,
		silhouette = silhouette,
		glows = glows,
		badge = badge,
		badgeScale = badgeScale,
		badgeY = badgeY,
		meTag = meTag,
		meScale = meScale,
		sounded = false,
	}
end

-- 영웅 뒤 빛줄기 (막대 6개가 가운데에서 겹쳐 12갈래)
local function buildRays(x: number, y: number): { Frame }
	local rays = {}
	for i = 1, 6 do
		local bar = Ui.frame(panel, "Ray", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(x, y),
			Size = UDim2.fromOffset(22, 250),
			Rotation = (i - 1) * 30,
			BackgroundColor3 = C.Yellow,
			BackgroundTransparency = 1,
			ZIndex = 2,
		})
		Ui.make("UIGradient", {
			Rotation = 90,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.5, 0.2),
				NumberSequenceKeypoint.new(1, 1),
			}),
			Parent = bar,
		})
		rays[i] = bar
	end
	return rays
end

-- ------------------------------------------------------------ 만들기
local function resultRow(rows: { Row }, y: number, at: number, title: string, text: string, color: Color3, size: number)
	local titleLabel = Ui.label(panel, "RowTitle", title, 18, {
		Position = UDim2.fromOffset(ROW_TITLE_X, y),
		Size = UDim2.fromOffset(ROW_TEXT_LEFT - ROW_TITLE_X - 8, size + 8),
		TextColor3 = C.Dim,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTransparency = 1,
		TextStrokeTransparency = 1,
		ZIndex = 5,
		Visible = false,
	})
	-- 이름이 길면 판 밖으로 나가는 대신 글자를 줄여 한 줄에 맞춤 (가장 클 때가 size, 뒤쪽 숫자가 잘리지 않음)
	local textLabel = Ui.label(panel, "RowText", text, rowTextSize(text, size), {
		Position = UDim2.fromOffset(ROW_TEXT_LEFT, y),
		Size = UDim2.fromOffset(ROW_TEXT_WIDTH, size + 8),
		TextColor3 = color,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd, -- 가장 작게 해도 넘치면 끝을 줄임
		TextTransparency = 1,
		TextStrokeTransparency = 1,
		ZIndex = 5,
		Visible = false,
	})
	table.insert(rows, { title = titleLabel, text = textLabel, x = ROW_TEXT_LEFT, y = y, at = at, stroke = 0.6 })
end

local function build(data: any): View
	panel:ClearAllChildren()
	local common = data.common
	local me = data.me
	local record = common.newServerBest == true

	Ui.corner(panel, 14)
	-- 판 바탕: 위가 살짝 밝은 남색. 서버 신기록이면 금색 테두리
	Ui.make("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(32, 36, 66)),
			ColorSequenceKeypoint.new(0.55, Color3.fromRGB(17, 20, 35)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(12, 14, 24)),
		}),
		Parent = panel,
	})
	Ui.stroke(panel, if record then C.Yellow else C.Line, 2, 0)
	panelScale = Ui.make("UIScale", { Scale = 0.9, Parent = panel })

	-- 위쪽
	Ui.label(panel, "Head", Lang.f("%d판 결과", common.round), 18, {
		Position = UDim2.fromOffset(0, HEAD_Y),
		Size = UDim2.new(1, 0, 0, 22),
		TextColor3 = C.Dim,
		ZIndex = 5,
	})
	local prefix = if common.escaped then Lang.t("탈출 성공! ") else ""
	local final = prefix .. Fmt.km(common.km)
	local distance = Ui.label(panel, "Distance", prefix .. Fmt.km(0), fitSize(final, DISTANCE_SIZE, DISTANCE_WIDTH, DISTANCE_MIN_SIZE), {
		Position = UDim2.fromOffset(0, DISTANCE_Y),
		Size = UDim2.new(1, 0, 0, DISTANCE_SIZE + 8),
		TextColor3 = C.Text,
		TextStrokeTransparency = 0.4,
		ZIndex = 5,
	})
	local lineText = Lang.f("%s · 비행 %d초 · 팀 성공률 %s · %s", common.stageName, math.floor(common.seconds + 0.5), Fmt.percent(common.teamRate), LAUNCH_TEXT[common.launch] or "")
	local line = Ui.label(panel, "Line", lineText, 18, {
		Position = UDim2.fromOffset(0, LINE_Y),
		Size = UDim2.new(1, 0, 0, 22),
		TextColor3 = C.Dim,
		TextTransparency = 1,
		TextStrokeTransparency = 1,
		ZIndex = 5,
	})
	local stamp, stampScale = nil, nil
	if record then
		-- 서버 신기록 도장 (오른쪽 위, 거리 숫자가 다 오른 뒤 쾅)
		stamp = Ui.frame(panel, "RecordStamp", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(W - 96, 40),
			Size = UDim2.fromOffset(142, 34),
			Rotation = 8,
			BackgroundColor3 = C.Yellow,
			BackgroundTransparency = 0,
			ZIndex = 8,
			Visible = false,
		})
		Ui.corner(stamp :: Frame, 17)
		Ui.stroke(stamp :: Frame, C.White, 2, 0.15)
		Ui.label(stamp :: Frame, "Text", Lang.t("서버 신기록!"), 19, {
			TextColor3 = Color3.fromRGB(70, 40, 0),
			TextStrokeTransparency = 1,
			ZIndex = 9,
		})
		stampScale = Ui.make("UIScale", { Scale = 1, Parent = stamp })
	end

	-- 시상대
	local podiums = {}
	local heroPodium: Podium? = nil
	for _, spec in ipairs(SPECS) do
		local podium = buildPodium(spec, common)
		table.insert(podiums, podium)
		if spec.key == "Hero" and podium.winner then
			heroPodium = podium
		end
	end
	local rays = {}
	local ring, ringStroke = nil, nil
	if heroPodium then
		rays = buildRays(heroPodium.x, heroPodium.centerY)
		ring = circle(panel, "FlashRing", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(heroPodium.x, heroPodium.centerY),
			Size = UDim2.fromOffset(40, 40),
			BackgroundTransparency = 1,
			ZIndex = 7,
			Visible = false,
		})
		ringStroke = Ui.stroke(ring :: Frame, C.Yellow, 5, 0)
	end

	-- 아래쪽: 내 줄
	local divider = Ui.frame(panel, "Divider", {
		Position = UDim2.fromOffset(34, DIVIDER_Y),
		Size = UDim2.new(1, -68, 0, 2),
		BackgroundColor3 = C.Line,
		BackgroundTransparency = 0,
		ZIndex = 4,
	})
	local rows: { Row } = {}
	local badgesLabel, badgesScale = nil, nil
	local y = DIVIDER_Y + 8
	local at = R.MineAt
	if me then
		local badges = {}
		if me.isHero then
			table.insert(badges, Lang.t("이번 비행의 영웅"))
		end
		if me.isKing then
			table.insert(badges, Lang.t("미션왕"))
		end
		if me.isSavior then
			table.insert(badges, Lang.t("구원자"))
		end
		if #badges > 0 then
			badgesLabel = Ui.label(panel, "Badges", table.concat(badges, " · ") .. "!", 24, {
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.fromOffset(W / 2, y),
				Size = UDim2.fromOffset(W - 68, 30),
				TextColor3 = C.Yellow,
				TextStrokeTransparency = 0.3,
				ZIndex = 6,
				Visible = false,
			})
			badgesScale = Ui.make("UIScale", { Scale = 0, Parent = badgesLabel })
			y += 32
			at += R.MineGap
		end
		local reward = Lang.f("코인 +%s", Fmt.comma(me.coins))
		local parts = {}
		-- 부스터 보너스 (Nick 11-30): 가장 큰 몫이라 맨 앞 (줄이 길어 끝이 줄어도 보이게)
		if type(me.boosterCoins) == "number" and me.boosterCoins > 0 then
			table.insert(parts, Lang.f("부스터 +%s", Fmt.comma(me.boosterCoins)))
		end
		if type(me.goldenCoins) == "number" and me.goldenCoins > 0 then
			table.insert(parts, Lang.f("황금 항로 +%s", Fmt.comma(me.goldenCoins)))
		end
		if type(me.bonusCoins) == "number" and me.bonusCoins > 0 then
			table.insert(parts, Lang.f("미션 보너스 +%s", Fmt.comma(me.bonusCoins)))
		end
		-- 대기권 층 돌파 보너스 (Nick 12-09, Config.AirLayers)
		if type(me.airCoins) == "number" and me.airCoins > 0 then
			table.insert(parts, Lang.f("돌파 보너스 +%s", Fmt.comma(me.airCoins)))
		end
		if #parts > 0 then
			reward ..= string.format(" (%s)", table.concat(parts, " · "))
		end
		-- 주말 이벤트 2배 판 (Nick 12-09, Config.WeekendEvent): 코인(괄호 안 몫 포함)과 부품 경험치가 이미 그 배율로 들어 있음
		local boost = if type(common.eventBoost) == "number" then common.eventBoost else 1
		if boost > 1 then
			reward ..= Lang.f(" · 주말 이벤트 ×%d", math.floor(boost + 0.5))
		end
		if me.tickets > 0 then
			reward ..= Lang.f(" · 티켓 +%d", me.tickets)
		end
		if me.afk then
			reward ..= Lang.t(" (자리 비움: 코인 절반)")
		end
		resultRow(rows, y, at, Lang.t("보상"), reward, C.Green, 24)
		y += 31
		at += R.MineGap
		-- 순위는 사람끼리만 견줌 (봇은 시상에서 빠지므로). 혼자면 순위를 적지 않음
		local mine = Fmt.km(me.contributionKm)
		if me.crew >= 2 then
			mine ..= Lang.f(" · 사람 %d명 중 %d위", me.crew, me.rank)
		end
		mine ..= Lang.f(" · 미션 %d/%d", me.successes, me.attempts)
		resultRow(rows, y, at, Lang.t("내 기여"), mine, C.Text, 22)
		y += 29
		at += R.MineGap
		if me.newBest then
			resultRow(rows, y, at, Lang.t("내 기록"), Lang.t("개인 최고 기록 갱신!"), C.Yellow, 22)
		end
	else
		local note = Ui.label(panel, "Spectator", Lang.t("관전했습니다. 다음 판에 탑승하면 보상을 받습니다."), 22, {
			Position = UDim2.fromOffset(0, y + 14),
			Size = UDim2.new(1, 0, 0, 30),
			TextColor3 = C.Dim,
			TextTransparency = 1,
			TextStrokeTransparency = 1,
			ZIndex = 5,
			Visible = false,
		})
		table.insert(rows, { title = nil, text = note, x = 0, y = y + 14, at = at, stroke = 0.6 })
	end

	return {
		prefix = prefix,
		km = if type(common.km) == "number" then common.km else 0,
		record = record,
		counted = false,
		distance = distance,
		line = line,
		stamp = stamp,
		stampScale = stampScale,
		stampSounded = false,
		podiums = podiums,
		hero = heroPodium,
		rays = rays,
		ring = ring,
		ringStroke = ringStroke,
		confetti = {},
		confettiDone = false,
		rng = Random.new(math.floor((tonumber(common.round) or 0) * 7919 + 17)),
		badges = badgesLabel,
		badgesScale = badgesScale,
		badgesSounded = false,
		rows = rows,
	}
end

-- ------------------------------------------------------------ 움직임
local GLOW_ALPHA = { 0.2, 0.13, 0.08 } -- 빛무리 원 3개의 진하기 (1 - 투명도)

local function spawnConfetti(v: View, x: number, y: number, t: number)
	for _ = 1, R.Confetti do
		local rng = v.rng
		local frame = Ui.frame(panel, "Confetti", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(x, y),
			Size = UDim2.fromOffset(rng:NextInteger(6, 9), rng:NextInteger(10, 14)),
			BackgroundColor3 = CONFETTI_COLORS[rng:NextInteger(1, #CONFETTI_COLORS)],
			BackgroundTransparency = 0,
			ZIndex = 12,
		})
		table.insert(v.confetti, {
			frame = frame,
			x = x,
			y = y,
			vx = rng:NextNumber(-300, 300),
			vy = rng:NextNumber(-460, -200),
			rot = rng:NextNumber(0, 360),
			spin = rng:NextNumber(-420, 420),
			sway = rng:NextNumber(0, 6.28),
			born = t,
		})
	end
end

local function updateConfetti(v: View, t: number, dt: number)
	local life = R.ConfettiSeconds
	for i = #v.confetti, 1, -1 do
		local piece = v.confetti[i]
		local age = t - piece.born
		if age >= life then
			piece.frame:Destroy()
			table.remove(v.confetti, i)
		else
			piece.vy = math.min(piece.vy + CONFETTI_GRAVITY * dt, CONFETTI_FALL)
			piece.vx *= math.max(0, 1 - 1.6 * dt)
			piece.x += (piece.vx + math.sin(age * 6 + piece.sway) * 40) * dt
			piece.y += piece.vy * dt
			piece.rot += piece.spin * dt
			piece.frame.Position = UDim2.fromOffset(piece.x, piece.y)
			piece.frame.Rotation = piece.rot
			piece.frame.BackgroundTransparency = clamp01((age - (life - 0.5)) / 0.5)
		end
	end
end

local function animatePodium(v: View, p: Podium, t: number)
	local s = t - p.at
	local shown = s >= 0
	p.block.Visible = shown
	p.avatar.Visible = s >= 0.12
	for _, glow in ipairs(p.glows) do
		glow.Visible = s >= 0.12
	end
	if not shown then
		if p.badge then
			p.badge.Visible = false
		end
		if p.meTag then
			p.meTag.Visible = false
		end
		return
	end
	if not p.sounded then
		p.sounded = true
		if p.winner then
			State.emit("Sound", if p.spec.key == "Hero" or p.mine then "Combo" else "LevelUp")
		end
	end
	-- 단이 올라옴 (아래 끝 고정)
	local size = p.blockSize
	p.block.Size = UDim2.fromOffset(size.X, math.max(1, math.floor(size.Y * easeBack(s / 0.32) + 0.5)))
	-- 아바타가 발을 축으로 튀어나옴
	p.avatarScale.Scale = math.max(0, easeBack((s - 0.12) / 0.36))
	-- 빛무리: 나온 뒤 천천히 숨쉬듯
	local glowIn = clamp01((s - 0.12) / 0.4)
	local breathe = 1 + 0.25 * math.sin(t * 2.6 + p.spec.order)
	for i, glow in ipairs(p.glows) do
		glow.BackgroundTransparency = 1 - GLOW_ALPHA[i] * glowIn * breathe
	end
	-- 머리 위 표: 톡 튀어나와 살짝 둥둥
	if p.badge and p.badgeScale then
		local b = (s - 0.32) / 0.28
		p.badge.Visible = b >= 0
		p.badgeScale.Scale = math.max(0, easeBack(b))
		p.badge.Position = UDim2.fromOffset(p.x, p.badgeY + math.sin(t * 2.4 + p.spec.order * 1.7) * 3)
	end
	-- '나' 딱지
	if p.meTag and p.meScale then
		local m = (s - 0.45) / 0.25
		p.meTag.Visible = m >= 0
		p.meScale.Scale = math.max(0, easeBack(m)) * (1 + 0.06 * math.sin(t * 5))
	end
	-- 썸네일이 오면 실루엣을 숨김
	local image = p.image
	if image and p.silhouette.Visible and image.IsLoaded then
		p.silhouette.Visible = false
	end
end

local function animateHero(v: View, t: number, dt: number)
	local p = v.hero
	if p == nil then
		return
	end
	local s = t - p.at
	-- 빛줄기: 천천히 돎
	local raysIn = clamp01((s - 0.1) / 0.5)
	for i, bar in ipairs(v.rays) do
		bar.Visible = s >= 0.1
		bar.BackgroundTransparency = 1 - 0.5 * raysIn
		bar.Rotation = (i - 1) * 30 + t * 12
	end
	-- 빛 고리: 아바타가 튀어나올 때 한 번 퍼짐
	local ring, ringStroke = v.ring, v.ringStroke
	if ring and ringStroke then
		local r = (s - 0.1) / 0.5
		ring.Visible = r >= 0 and r < 1
		if ring.Visible then
			local d = 40 + 260 * easeOut(r)
			ring.Size = UDim2.fromOffset(d, d)
			ringStroke.Transparency = clamp01(r)
		end
	end
	-- 색종이: 한 번 터짐
	if not v.confettiDone and s >= 0.15 then
		v.confettiDone = true
		spawnConfetti(v, p.x, p.centerY, t)
	end
	updateConfetti(v, t, dt)
end

local function animate(v: View, t: number, dt: number)
	-- 판이 살짝 커지며 나타남
	panelScale.Scale = 0.9 + 0.1 * easeBack(t / 0.3)

	-- 거리 숫자가 0 에서 올라감
	if not v.counted then
		local u = clamp01(t / R.CountSeconds)
		v.distance.Text = v.prefix .. Fmt.km(v.km * easeOut(u))
		if u >= 1 then
			v.counted = true
			v.distance.Text = v.prefix .. Fmt.km(v.km)
			v.distance.TextColor3 = if v.record then C.Yellow else C.Text
		end
	end
	local lineIn = clamp01((t - 0.5) / 0.35)
	v.line.TextTransparency = 1 - lineIn
	v.line.TextStrokeTransparency = 1 - 0.4 * lineIn

	-- 서버 신기록 도장: 크게 찍혔다가 제자리로
	local stamp, stampScale = v.stamp, v.stampScale
	if stamp and stampScale then
		local s = t - R.CountSeconds
		stamp.Visible = s >= 0
		if s >= 0 then
			stampScale.Scale = 1 + 0.8 * (1 - easeOut(s / 0.3))
			if not v.stampSounded then
				v.stampSounded = true
				State.emit("Sound", "LevelUp")
			end
		end
	end

	-- 시상대
	for _, podium in ipairs(v.podiums) do
		animatePodium(v, podium, t)
	end
	animateHero(v, t, dt)

	-- 내 줄: 오른쪽에서 살짝 밀려 들어오며 나타남
	local badges, badgesScale = v.badges, v.badgesScale
	if badges and badgesScale then
		local s = t - R.MineAt
		badges.Visible = s >= 0
		badgesScale.Scale = math.max(0, easeBack(s / 0.3))
		if s >= 0 and not v.badgesSounded then
			v.badgesSounded = true
			State.emit("Sound", "MissionSuccess")
		end
	end
	for _, row in ipairs(v.rows) do
		local s = t - row.at
		local a = clamp01(s / 0.25)
		local shift = 24 * (1 - easeOut(a))
		row.text.Visible = s >= 0
		row.text.TextTransparency = 1 - a
		row.text.TextStrokeTransparency = 1 - (1 - row.stroke) * a
		row.text.Position = UDim2.fromOffset(row.x + shift, row.y)
		local title = row.title
		if title then
			title.Visible = s >= 0
			title.TextTransparency = 1 - a
			title.TextStrokeTransparency = 1 - (1 - row.stroke) * a
		end
	end
end

-- 다음 행성 슬롯 판이 나와 있는지 (PlanetSlot.update 와 같은 조건)
local function slotShowing(): boolean
	local startAt = State.number("SlotStartAt")
	return startAt > 0
		and State.number("SlotStopAt") > startAt
		and State.text("NextPlanet") ~= ""
		and State.now() >= startAt - Config.PlanetSlot.Intro
end

local function clearConfetti()
	local v = view
	if v then
		for _, piece in ipairs(v.confetti) do
			piece.frame:Destroy()
		end
		v.confetti = {}
	end
end

-- ------------------------------------------------------------ 바깥에서 부름
function ResultsUi.update(dt: number)
	local data = pending
	if data == nil or State.phase() ~= "Results" then
		panel.Visible = false
		return
	end
	local clock = os.clock()
	if clock < showAt or slotShowing() then
		if panel.Visible then
			panel.Visible = false
			clearConfetti()
		end
		return
	end
	if view == nil then
		view = build(data)
		shownAt = clock
		State.emit("Sound", "MissionSuccess")
	end
	panel.Visible = true
	animate(view :: View, clock - shownAt, dt)
end

-- 정산 자료를 받음: ShowDelay 뒤에 판을 만들어 보임. 아바타 썸네일은 지금부터 미리 불러 둠
local function onResults(data: any)
	if type(data) ~= "table" or type(data.common) ~= "table" then
		return
	end
	clearConfetti()
	pending = data
	view = nil
	showAt = os.clock() + R.ShowDelay
	local urls = {}
	for _, key in ipairs({ "hero", "king", "savior" }) do
		local award = data.common[key]
		local url = if type(award) == "table" then ResultsUi.avatarUrl(award.userId) else nil
		if url then
			table.insert(urls, url)
		end
	end
	if #urls > 0 then
		task.spawn(function()
			pcall(function()
				ContentProvider:PreloadAsync(urls)
			end)
		end)
	end
end

function ResultsUi.init(root: Frame)
	panel = Ui.frame(root, "Results", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.53),
		Size = UDim2.fromOffset(W, H),
		BackgroundColor3 = C.White, -- 색은 UIGradient 가 정함
		BackgroundTransparency = 0.03,
		Visible = false,
	})
	panelScale = Ui.make("UIScale", { Scale = 1, Parent = panel })

	State.on("Results", onResults)
	State.on("Phase", function(phase: string)
		if phase ~= "Results" then
			clearConfetti()
			pending = nil
			view = nil
			panel.Visible = false
		end
	end)
end

-- 검사용
ResultsUi._internal = {
	view = function(): any
		return view
	end,
	shownAt = function(): number
		return shownAt
	end,
}

return ResultsUi
