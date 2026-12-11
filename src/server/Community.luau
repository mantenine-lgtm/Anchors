-- 커뮤니티 가입 보상 (서버). Nick 12-11 "AnchorWorks 커뮤니티 생성하고 커뮤니티 가입하면 부스터권 주기",
-- "부스터권 주는건 탑승장 옆에 NPC/게시판 배치해서", "커뮤니티 가입하면 부스터권 3개 주게".
-- 값은 Config.Community, 게시판 화면과 가입 창은 client/CommunityBoard.
--
--   · 게시판: 리스폰 광장(탑승 팔 아래) 옆에 기둥 2개 + 판 + 위 빛 띠 (파트 4개). 판(CommunityBoard)에 받기 버튼(ProximityPrompt).
--     발사장 모델(Pad) 안에 Spawn 보다 먼저 넣음: 화면은 Spawn 이 오면 발사장 파트를 모두 기억했다가 비행 중에 행성과 같이 옮김.
--     커뮤니티 번호(GroupId)가 0 이면 게시판을 만들지 않고 신호도 받지 않음 (커뮤니티를 만들기 전에 병합·게시해도 아무 일 없음).
--   · 받기: 화면이 Roblox 가입 창(GroupService:PromptJoinAsync, 화면에서만 됨)을 띄우고, 가입했거나 이미 회원이면
--     CommunityClaim 을 보냄. 서버는 화면 말을 믿지 않고 직접 확인한 뒤(GroupService:GetGroupsAsync) Shop.claim 으로
--     티켓과 '받음'을 저장소의 같은 키에 한 번에 적음 → 계정마다 한 번만 (다른 서버·다시 들어와도).
--     Player:IsInGroupAsync 는 서버가 그 사람의 첫 답을 접속 내내 쓰므로(Roblox 문서) 쓰지 않음: 가입 전에 한 번 물으면
--     가입한 뒤에도 '아님'이 남음.
--   · 좋아요는 코드로 알 수 없어 확인하지 않음 (게시판은 부탁만, 보상은 가입에만: Nick 12-11 카드).
--   · 답은 CommunityResult (상태, 티켓 수): Granted | Already | NotMember | NotReady | Wait | Busy | Failed.

local GroupService = game:GetService("GroupService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))

local Shop = require(script.Parent.Shop)

local Community = {}

local C = Config.Community

local POST = Color3.fromRGB(36, 46, 53)
local PANEL = Color3.fromRGB(14, 17, 26)
local TRIM = Color3.fromRGB(255, 214, 74)

local checking: { [Player]: boolean } = {}
local lastCheck: { [Player]: number } = {}

function Community.enabled(): boolean
	return type(C.GroupId) == "number" and C.GroupId > 0
end

local function part(parent: Instance, name: string, size: Vector3, frame: CFrame, color: Color3, material: Enum.Material, solid: boolean): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = solid
	p.CanQuery = solid
	p.CanTouch = false
	p.CastShadow = solid
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Color = color
	p.Material = material
	p.Size = size
	p.CFrame = frame
	p.Parent = parent
	return p
end

-- 게시판 (World.buildPad 가 Spawn 을 넣기 전에 부름). 앞면(-Z, SurfaceGui Front)이 리스폰 판을 바라봄
function Community.buildBoard(pad: Instance)
	if not Community.enabled() then
		return
	end
	local width, height = C.BoardSize[1], C.BoardSize[2]
	local bottom = C.BoardBottom
	local center = Vector3.new(C.Board[1], bottom + height / 2, C.Board[2])
	local facing = CFrame.lookAt(center, Vector3.new(C.BoardFace[1], center.Y, C.BoardFace[2]))
	local postHeight = bottom + height + 0.4
	for _, side in ipairs({ -1, 1 }) do
		part(pad, "CommunityPost", Vector3.new(0.8, postHeight, 0.8),
			CFrame.new(facing:PointToWorldSpace(Vector3.new(side * (width / 2 + 0.4), 0, 0.2)) - Vector3.new(0, center.Y - postHeight / 2, 0)) * facing.Rotation,
			POST, Enum.Material.Metal, true)
	end
	local board = part(pad, "CommunityBoard", Vector3.new(width, height, 0.5), facing, PANEL, Enum.Material.SmoothPlastic, true)
	part(pad, "CommunityTrim", Vector3.new(width + 1.6, 0.35, 0.6),
		facing * CFrame.new(0, height / 2 + 0.2, 0), TRIM, Enum.Material.Neon, false)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "CommunityPrompt"
	prompt.ObjectText = "커뮤니티 보상" -- 각자 화면에서 번역 (Locale)
	prompt.ActionText = "받기"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = C.PromptDistance
	prompt.RequiresLineOfSight = false
	prompt.Parent = board
end

local function reply(player: Player, status: string)
	if player.Parent == Players then
		Net.event("CommunityResult"):FireClient(player, status, C.Tickets)
	end
end

-- 그 사람이 커뮤니티 회원인지 Roblox 에 직접 물음. 묻지 못하면 nil
local function isMember(userId: number): boolean?
	local ok, groups = pcall(function()
		return GroupService:GetGroupsAsync(userId)
	end)
	if not ok or type(groups) ~= "table" then
		warn("[ROFLY] 커뮤니티 가입 확인 실패: " .. tostring(groups))
		return nil
	end
	for _, info in ipairs(groups) do
		if type(info) == "table" and info.Id == C.GroupId then
			return true
		end
	end
	return false
end

local function onClaim(player: Player)
	if checking[player] then
		reply(player, "Busy")
		return
	end
	if Shop.claimed(player, C.ClaimId) then
		reply(player, "Already")
		return
	end
	local now = os.clock()
	local last = lastCheck[player]
	if last ~= nil and now - last < C.CheckCooldown then
		reply(player, "Wait")
		return
	end
	checking[player] = true
	lastCheck[player] = now
	local ok, status = pcall(function(): string
		local member = isMember(player.UserId)
		if member == nil then
			return "Failed"
		elseif not member then
			return "NotMember"
		end
		return Shop.claim(player, C.ClaimId, C.Tickets)
	end)
	checking[player] = nil
	if not ok then
		warn("[ROFLY] 커뮤니티 보상 처리 중 오류: " .. tostring(status))
		status = "Failed"
	end
	if status == "Granted" then
		print(string.format("[ROFLY] 커뮤니티 가입 보상: 티켓 %d장 (u%d)", C.Tickets, player.UserId))
	end
	reply(player, status)
end

-- 서버 시작 때 한 번 (Shop.start 뒤)
function Community.start()
	if not Community.enabled() then
		return
	end
	Net.event("CommunityClaim").OnServerEvent:Connect(onClaim)
	Players.PlayerRemoving:Connect(function(player: Player)
		checking[player] = nil
		lastCheck[player] = nil
	end)
end

return Community
