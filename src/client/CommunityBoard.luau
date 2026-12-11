-- 커뮤니티 가입 보상 게시판 (화면). Nick 12-11 "부스터권 주는건 탑승장 옆에 NPC/게시판 배치해서",
-- "1. 좋아요 클릭하기 2. 커뮤니티 가입하기", 카드: 좋아요는 부탁만, 보상 문장은 가입에만.
-- 게시판 파트(서버 Community.buildBoard 가 발사장 Pad 안에 만듦) 앞면에 글자를 붙이고, 받기 버튼(ProximityPrompt)을 누르면
-- Roblox 커뮤니티 가입 창을 띄움 → 가입했거나 이미 회원이면 서버에 CommunityClaim (가입 확인·한 번만 주기는 서버).
-- 받았으면(속성 Claimed_<ClaimId>, Shop) 판에 '받음 완료'를 쓰고 내 화면의 받기 버튼을 끔.
-- 폰 사양: SurfaceGui 하나에 글자 4줄, 멀면 안 그림(MaxDistance), 로켓 안에 있는 동안은 끔.

local GroupService = game:GetService("GroupService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Lang = require(Shared:WaitForChild("Lang"))
local Net = require(Shared:WaitForChild("Net"))

local State = require(script.Parent:WaitForChild("State"))
local Ui = require(script.Parent:WaitForChild("Ui"))

local CommunityBoard = {}

local C = Config.Community
local UC = Ui.Colors
local PIXELS_PER_STUD = 50
local MAX_DISTANCE = 160 -- 이보다 멀면 판 글자를 안 그림 (스터드)

local player = Players.LocalPlayer
local claimedName = "Claimed_" .. tostring(C.ClaimId)

local gui: SurfaceGui? = nil
local prompt: ProximityPrompt? = nil
local titleLabel: TextLabel? = nil
local likeLabel: TextLabel? = nil
local joinLabel: TextLabel? = nil
local statusLabel: TextLabel? = nil
local waitingUntil = 0 -- 서버 답을 기다리는 중 (os.clock 기준 끝). 그동안 다시 눌러도 무시
local prompting = false -- 가입 창을 띄운 중

local function claimed(): boolean
	return player:GetAttribute(claimedName) == true
end

-- 글자가 판 칸을 넘지 않게 크기를 줄임 (칸 크기는 판 픽셀로 정해져 있음: 판 너비 × 비율 + 오프셋)
local function fit(label: TextLabel?, size: number, minSize: number)
	if label == nil then
		return
	end
	local width = C.BoardSize[1] * PIXELS_PER_STUD * label.Size.X.Scale + label.Size.X.Offset
	local height = label.Size.Y.Offset
	label.TextSize = Ui.fitAny(label.Text, size, minSize, width, height, label.Font)
end

-- 판 글자를 지금 언어·상태로 (숫자가 든 글자라 언어가 바뀌면 직접 다시 씀)
local function refresh()
	if titleLabel == nil or likeLabel == nil or joinLabel == nil or statusLabel == nil then
		return
	end
	local done = claimed()
	titleLabel.Text = Lang.f("부스터권 %d장 증정!", C.Tickets)
	likeLabel.Text = Lang.t("1. 좋아요 눌러 주세요!")
	joinLabel.Text = Lang.f("2. 커뮤니티 가입하면 부스터권 %d장!", C.Tickets)
	if done then
		statusLabel.Text = Lang.t("받음 완료! 고마워요")
		statusLabel.TextColor3 = UC.Green
	else
		statusLabel.Text = Lang.t("가까이 와서 받기 버튼을 눌러요")
		statusLabel.TextColor3 = UC.Dim
	end
	fit(titleLabel, 58, 30)
	fit(likeLabel, 38, 20)
	fit(joinLabel, 38, 20)
	fit(statusLabel, 30, 16)
	if prompt then
		prompt.Enabled = not done -- 내 화면에서만 (서버 버튼은 그대로)
	end
end

local function build(board: BasePart)
	local playerGui = player:WaitForChild("PlayerGui")
	local height = C.BoardSize[2] * PIXELS_PER_STUD
	local surface = Ui.make("SurfaceGui", {
		Name = "RoflyCommunityBoard",
		Adornee = board,
		Face = Enum.NormalId.Front,
		SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud,
		PixelsPerStud = PIXELS_PER_STUD,
		LightInfluence = 0,
		Brightness = 1.4,
		MaxDistance = MAX_DISTANCE,
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = playerGui,
	})
	gui = surface
	local back = Ui.frame(surface, "Back", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(10, 13, 22),
		BackgroundTransparency = 0,
	})
	Ui.stroke(back, UC.Yellow, 6, 0.1)
	local pad = 24
	titleLabel = Ui.label(back, "Title", "", 58, {
		Position = UDim2.fromOffset(pad, 18),
		Size = UDim2.new(1, -pad * 2, 0, 82),
		TextColor3 = UC.Yellow,
		TextStrokeTransparency = 0.2,
	})
	Ui.frame(back, "Rule", {
		Position = UDim2.fromOffset(pad, 112),
		Size = UDim2.new(1, -pad * 2, 0, 3),
		BackgroundColor3 = UC.Line,
		BackgroundTransparency = 0,
	})
	likeLabel = Ui.label(back, "Like", "", 38, {
		Position = UDim2.fromOffset(pad + 8, 132),
		Size = UDim2.new(1, -(pad + 8) * 2, 0, 56),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = UC.Pink,
	})
	joinLabel = Ui.label(back, "Join", "", 38, {
		Position = UDim2.fromOffset(pad + 8, 196),
		Size = UDim2.new(1, -(pad + 8) * 2, 0, 56),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = UC.Cyan,
	})
	statusLabel = Ui.label(back, "Status", "", 30, {
		Position = UDim2.fromOffset(pad, height - 78),
		Size = UDim2.new(1, -pad * 2, 0, 52),
		TextColor3 = UC.Dim,
	})
	refresh()
end

local function toast(text: string)
	State.emit("Toast", text)
end

-- 받기 버튼: 회원이 아니면 Roblox 가입 창 → 가입했거나 이미 회원이면 서버에 받기 요청
local function onTriggered()
	if claimed() then
		toast(Lang.t("이미 받았어요"))
		return
	end
	if prompting or os.clock() < waitingUntil then
		return
	end
	if player:GetAttribute("TicketsReady") ~= true then
		toast(Lang.t("티켓을 불러오는 중이에요. 잠시 뒤에 다시 눌러 주세요"))
		return
	end
	prompting = true
	-- 내 화면의 가입 여부 (가입 창으로 가입하면 Roblox 가 내 화면의 이 값을 새로 고침)
	local okMember, member = pcall(function()
		return player:IsInGroupAsync(C.GroupId)
	end)
	local joined = okMember and member == true
	if not joined then
		local okPrompt, status = pcall(function()
			return GroupService:PromptJoinAsync(C.GroupId)
		end)
		if okPrompt and (status == Enum.GroupMembershipStatus.Joined or status == Enum.GroupMembershipStatus.AlreadyMember) then
			joined = true
		elseif okPrompt and status == Enum.GroupMembershipStatus.JoinRequestPending then
			toast(Lang.t("가입 승인이 끝나면 다시 눌러 주세요"))
		elseif okPrompt then
			toast(Lang.f("커뮤니티에 가입하면 부스터권 %d장을 받아요", C.Tickets))
		else
			warn("[ROFLY] 커뮤니티 가입 창 실패: " .. tostring(status))
			toast(Lang.t("지금은 받을 수 없어요. 잠시 뒤에 다시 눌러 주세요"))
		end
	end
	prompting = false
	if joined and not claimed() then
		waitingUntil = os.clock() + C.ReplySeconds
		Net.event("CommunityClaim"):FireServer()
	end
end

local function onResult(status: any, tickets: any)
	waitingUntil = 0
	local count = if type(tickets) == "number" then tickets else C.Tickets
	if status == "Granted" then
		State.emit("Sound", "Purchase") -- 티켓 들어옴 (구매 성공과 같은 소리)
		toast(Lang.f("부스터권 %d장을 받았어요!", count))
	elseif status == "Already" then
		toast(Lang.t("이미 받았어요"))
	elseif status == "NotMember" then
		toast(Lang.t("아직 가입이 확인되지 않았어요. 잠시 뒤에 다시 눌러 주세요"))
	elseif status == "NotReady" then
		toast(Lang.t("티켓을 불러오는 중이에요. 잠시 뒤에 다시 눌러 주세요"))
	elseif status == "Wait" or status == "Busy" then
		toast(Lang.t("잠시 뒤에 다시 눌러 주세요"))
	else
		toast(Lang.t("지금은 받을 수 없어요. 잠시 뒤에 다시 눌러 주세요"))
	end
	refresh()
end

local function findBoard()
	local rofly = Workspace:WaitForChild("Rofly")
	local pad = rofly:WaitForChild("Pad")
	local board = pad:WaitForChild("CommunityBoard", 30)
	if board == nil or not board:IsA("BasePart") then
		return
	end
	build(board)
	local found = board:WaitForChild("CommunityPrompt", 10)
	if found and found:IsA("ProximityPrompt") then
		prompt = found
		found.Triggered:Connect(function(who: Player)
			if who == player then
				task.spawn(onTriggered)
			end
		end)
	end
	refresh()
end

function CommunityBoard.init()
	if type(C.GroupId) ~= "number" or C.GroupId <= 0 then
		return -- 커뮤니티를 아직 안 만듦: 서버도 게시판을 안 만듦
	end
	Net.event("CommunityResult").OnClientEvent:Connect(onResult)
	State.onMyChange(claimedName, refresh)
	Lang.onChanged(refresh)
	task.spawn(findBoard)
end

function CommunityBoard.update(_dt: number)
	local surface = gui
	if surface then
		local show = not State.aboard() -- 로켓 안(조립·비행·정산)에서는 끔: 광장이 멀어짐
		if surface.Enabled ~= show then
			surface.Enabled = show
		end
	end
end

return CommunityBoard
