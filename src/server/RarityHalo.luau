-- 희귀도 후광 (Nick 11-28 구 → 12-09 "어깨 위에 보이는 아이템 희귀도를 아이템 이미지로 변경하고 주변 글로우 효과는 아이템 형태대로"):
-- 캐릭터마다 머리 살짝 뒤에 후광처럼 장착 부품 6종을 띄웁니다. 다른 사람이 그 캐릭터의 부품(그림·희귀도)을 볼 수 있게. 수치는 Config.Halo.
--  · 자리: 머리 가운데를 둘러싼 후광에서 아래(목·어깨)만 비운 모양. 앞에서 볼 때 왼쪽 어깨 살짝 위(엔진)에서 머리 위를 지나
--    오른쪽 어깨 살짝 위까지 종류 순서. 머리 살짝 뒤라 앞에서도 뒤에서도 6개가 다 보이고, 자리만 보고도 어느 종류인지 압니다
--  · 서버는 종류마다 작은 Neon 구(알맹이) 하나만 만들고 속성으로 무엇을 그릴지 알려 줌: PartType·Rarity·Look(끼고 있는 모양,
--    Catalog Id)·Scale(머리 크기 배율)·Ghost. 부품 그림·아이템 모양 빛·맥박·반짝이는 각자 화면(client/HaloFx)이 카메라에 가까운
--    구에만 붙이고 그 구는 내 화면에서 숨김. 먼 캐릭터는 이 작은 구(희귀도 색 점)만 보임 (폰 사양)
--  · 알맹이는 등급이 높을수록 조금 크고 가운데가 하얗게 달아오름 (Config.Halo.Looks)
--  · 사람: 장비 묶음이 '각자 부품'이면 자기 부품(PartProgress.parts)의 희귀도·모양, 시험용 묶음이면 그 묶음 희귀도
--    (모양은 그 희귀도 부품 중 사람마다 하나)
--  · 봇: 묶음 희귀도 (봇이 꽂는 장비와 같음. '각자 부품'이면 일반), 모양은 그 희귀도 부품 중 봇마다 하나
--  · 관전자(유령): 몸과 같은 투명도 (빛 없음)
-- 서버가 만들어 머리에 붙이므로 모두에게 복제되고 캐릭터와 함께 움직입니다(Massless, 충돌·조회·그림자 없음).
-- 서버가 Config.Halo.Interval 초마다 희귀도·모양을 다시 봐서 희귀도가 바뀐 구만 새로 만들고(크기·색이 다름), 모양만 바뀌면
-- 속성 Look 만 고칩니다. 그래서 뽑기·'이 모양으로 바꾸기' 등 어떤 길로 바뀌어도, 캐릭터가 새로 생기거나(판 끝 교체·리스폰)
-- 아바타 머리가 바뀌어도 따로 알려 줄 필요가 없습니다.
-- 폰 사양: 캐릭터마다 작은 Neon 구 6개 + Weld 6개뿐. 빛(PointLight)·파티클·화면 그림은 서버에서 만들지 않음.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Catalog = require(Shared:WaitForChild("Catalog"))
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))
local Parts = require(Shared:WaitForChild("Parts"))

local PartProgress = require(script.Parent.PartProgress)
local World = require(script.Parent.World)

local RarityHalo = {}

RarityHalo.FolderName = "RarityHalo"

local H = Config.Halo
local TYPES = Config.Parts.Types
local WHITE = Color3.new(1, 1, 1)

-- 희귀도 색 (Config 에는 0~255 RGB 숫자로 있음)
local COLORS: { Color3 } = {}
for index, rgb in ipairs(Config.Parts.RarityColors) do
	COLORS[index] = Color3.fromRGB(rgb[1], rgb[2], rgb[3])
end

-- 캐릭터(또는 봇 모델) 하나의 구
type Halo = {
	head: BasePart,
	folder: Folder,
	orbs: { BasePart },
	rarities: { number },
	looks: { string },
	ghost: boolean,
}

local halos: { [Model]: Halo } = {}
local started = false

local function rarityIndex(rarity: any): number
	local r = if type(rarity) == "number" and rarity == rarity then math.floor(rarity) else 1
	return math.clamp(r, 1, #COLORS)
end

function RarityHalo.color(rarity: number): Color3
	return COLORS[rarityIndex(rarity)]
end

-- 그 등급의 모습 (Config.Halo.Looks)
function RarityHalo.look(rarity: number): any
	return H.Looks[rarityIndex(rarity)] or H.Looks[1]
end

-- 그 종류·희귀도 부품 중 seed 번째 모양 (Catalog Id). 시험용 묶음·봇처럼 자기 부품이 없을 때 (같은 seed 면 늘 같은 모양)
function RarityHalo.pickLook(typeId: string, rarity: number, seed: number): string
	local list = Catalog.ofRarity(typeId, rarityIndex(rarity))
	if #list == 0 then
		return ""
	end
	local n = if seed == seed then math.floor(math.abs(seed)) else 0
	return list[n % #list + 1].Id
end

-- 끼고 있는 모양이 그 종류·희귀도 부품이 맞으면 그대로, 아니면 그 희귀도의 첫 부품
local function validLook(typeId: string, rarity: number, look: any): string
	local variant = Catalog.get(look)
	if variant and variant.Type == typeId and variant.Rarity == rarity then
		return variant.Id
	end
	return RarityHalo.pickLook(typeId, rarity, 0)
end

-- 이름으로 정하는 seed (봇마다 다른 모양)
local function nameSeed(name: string): number
	local seed = 0
	for index = 1, #name do
		seed = (seed * 31 + string.byte(name, index)) % 1000003
	end
	return seed
end

-- 머리 크기에 맞춘 배율 (기준 Config.Halo.HeadSize)
local function headScale(head: BasePart): number
	return math.clamp(head.Size.Y / H.HeadSize, 0.75, 1.6)
end

-- index 번째 종류 구의 자리 (머리 기준). 후광 원 위에서 앞에서 볼 때 왼쪽(캐릭터의 오른쪽 +X) = 0도, 위 = 90도.
-- 종류 순서대로 ArcFrom 에서 ArcTo 까지 같은 간격 (0도보다 아래면 어깨 쪽)
function RarityHalo.offset(index: number, scale: number): CFrame
	local count = #TYPES
	local t = if count > 1 then (index - 1) / (count - 1) else 0.5
	local angle = math.rad(H.ArcFrom + (H.ArcTo - H.ArcFrom) * t)
	local x = math.cos(angle) * H.Radius
	local y = H.Lift + math.sin(angle) * H.Radius
	return CFrame.new(x * scale, y * scale, H.Behind * scale)
end

-- 관전자면 몸과 같은 비율로 옅게 (불투명한 알맹이는 GhostTransparency 가 됨)
function RarityHalo.fade(transparency: number, ghost: boolean): number
	if not ghost then
		return transparency
	end
	return 1 - (1 - transparency) * (1 - H.GhostTransparency)
end

local function ball(name: string, size: number, color: Color3, material: Enum.Material, transparency: number): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.one * size
	part.Material = material
	part.Color = color
	part.Transparency = transparency
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Massless = true
	part.Anchored = false
	return part
end

-- part1 을 part0 에 붙임 (C0 를 직접 정해서, 붙이는 순간 어디 있든 자리가 같음)
local function weld(part0: BasePart, part1: BasePart, c0: CFrame)
	local w = Instance.new("Weld")
	w.Name = "HaloWeld"
	w.Part0 = part0
	w.Part1 = part1
	w.C0 = c0
	w.C1 = CFrame.identity
	w.Parent = part1
end

-- 종류 하나의 구: 머리에 붙은 알맹이(Orb_<종류>, Neon). 부품 그림·빛 등은 각자 화면이 이 구의 속성을 보고 붙임
local function buildOrb(halo: Halo, index: number, rarity: number, look: string): BasePart
	local info = TYPES[index]
	local style = RarityHalo.look(rarity)
	local scale = headScale(halo.head)
	local offset = RarityHalo.offset(index, scale)
	local color = COLORS[rarity]
	local size = H.OrbSize * (style.Core or 1) * scale
	local orb = ball("Orb_" .. info.Id, size, color:Lerp(WHITE, style.CoreWhite or 0), Enum.Material.Neon, RarityHalo.fade(0, halo.ghost))
	orb.CFrame = halo.head.CFrame * offset
	orb:SetAttribute("PartType", info.Id)
	orb:SetAttribute("Rarity", rarity)
	orb:SetAttribute("Look", look)
	orb:SetAttribute("Scale", scale)
	orb:SetAttribute("Ghost", halo.ghost)
	weld(halo.head, orb, offset)
	orb.Parent = halo.folder
	return orb
end

local function build(model: Model, head: BasePart, rarities: { number }, looks: { string }, ghost: boolean): Halo
	local folder = Instance.new("Folder")
	folder.Name = RarityHalo.FolderName
	local halo: Halo = { head = head, folder = folder, orbs = {}, rarities = {}, looks = {}, ghost = ghost }
	for index = 1, #TYPES do
		local rarity = rarityIndex(rarities[index])
		halo.rarities[index] = rarity
		halo.looks[index] = looks[index]
		halo.orbs[index] = buildOrb(halo, index, rarity, looks[index])
	end
	folder.Parent = model
	return halo
end

-- 구가 있으면 바뀐 구만 새로 만들고, 없거나 망가졌으면(머리가 바뀜·누가 지움) 또는 관전자가 되거나 풀리면 통째로 새로 만듦
local function ensure(model: Model, head: BasePart, rarities: { number }, looks: { string }, ghost: boolean)
	local halo = halos[model]
	if halo then
		local broken = halo.head ~= head or halo.folder.Parent ~= model or halo.ghost ~= ghost
		if not broken then
			for _, orb in ipairs(halo.orbs) do
				if orb.Parent ~= halo.folder then
					broken = true
					break
				end
			end
		end
		if broken then
			halo.folder:Destroy()
			halos[model] = nil
			halo = nil
		end
	end
	if not halo then
		halos[model] = build(model, head, rarities, looks, ghost)
		return
	end
	-- 등급마다 크기·색이 달라서 그 구를 새로 만듦 (다른 구는 그대로. 각자 화면은 새 구에 그림·빛을 다시 붙임).
	-- 모양만 바뀌면 속성 Look 만 고침 (각자 화면이 보고 그림을 바꿈)
	for index, orb in ipairs(halo.orbs) do
		local rarity = rarityIndex(rarities[index])
		local look = looks[index]
		if halo.rarities[index] ~= rarity then
			halo.rarities[index] = rarity
			halo.looks[index] = look
			orb:Destroy()
			halo.orbs[index] = buildOrb(halo, index, rarity, look)
		elseif halo.looks[index] ~= look then
			halo.looks[index] = look
			orb:SetAttribute("Look", look)
		end
	end
end

-- 지금 장비 묶음 (디버그 패널에서 바꾸면 RoundState 속성 OptGear 가 바뀜)
local function gearPreset(): Parts.GearPreset
	local state = ReplicatedStorage:FindFirstChild(Net.StateName)
	local id = if state then state:GetAttribute("OptGear") else nil
	return Parts.preset(if type(id) == "string" then id else Config.Gear.Default)
end

local function headOf(model: Model): BasePart?
	local head = model:FindFirstChild("Head")
	if head and head:IsA("BasePart") then
		return head
	end
	return nil
end

-- 종류 순서대로 희귀도·모양 (rarities·looks 에 채움)
local function playerRarities(player: Player, preset: Parts.GearPreset, rarities: { number }, looks: { string })
	local own = if preset.Own then PartProgress.parts(player.UserId) else nil
	for index, info in ipairs(TYPES) do
		local part = if own then own[info.Id] else nil
		local rarity = rarityIndex(if part then part.rarity else preset.Rarity)
		rarities[index] = rarity
		looks[index] = if part then validLook(info.Id, rarity, part.look) else RarityHalo.pickLook(info.Id, rarity, player.UserId + index * 7)
	end
end

local scratch: { number } = {}
local scratchLooks: { string } = {}

-- 그 사람이 지금 후광에 띄우는 부품 6개 (종류 순서, { r = 희귀도, l = 모양 Catalog Id }). 정산 시상대(client/ResultsUi)가
-- 받은 사람 캐릭터 둘레에 같은 그림을 띄우도록 정산 자료에 넣음 (Nick 12-09 "시상대에 케릭터도 부품 보여주고")
function RarityHalo.gear(player: Player): { { r: number, l: string } }
	local rarities: { number } = {}
	local looks: { string } = {}
	playerRarities(player, gearPreset(), rarities, looks)
	local out = {}
	for index = 1, #TYPES do
		out[index] = { r = rarities[index], l = looks[index] }
	end
	return out
end

-- 한 번 훑기: 모든 사람 캐릭터와 봇의 구를 맞추고, 없어진 캐릭터의 기록을 지움
function RarityHalo.step()
	local preset = gearPreset()
	local seen: { [Model]: boolean } = {}
	for _, player in ipairs(Players:GetPlayers()) do
		local character = player.Character
		-- 아바타를 다 불러와 Workspace 에 들어온 뒤에만 (불러오는 중에는 머리가 바뀔 수 있음)
		if character and character:IsDescendantOf(Workspace) then
			local head = headOf(character)
			if head then
				playerRarities(player, preset, scratch, scratchLooks)
				ensure(character, head, scratch, scratchLooks, player:GetAttribute("Role") == "Ghost")
				seen[character] = true
			end
		end
	end
	local rocket = World.rocket()
	local bots = if rocket then rocket:FindFirstChild("Bots") else nil
	if bots then
		local rarity = rarityIndex(preset.Rarity)
		for _, model in ipairs(bots:GetChildren()) do
			local head = if model:IsA("Model") then headOf(model) else nil
			if head then
				local seed = nameSeed(model.Name)
				for index, info in ipairs(TYPES) do
					scratch[index] = rarity
					scratchLooks[index] = RarityHalo.pickLook(info.Id, rarity, seed + index * 7)
				end
				ensure(model :: Model, head, scratch, scratchLooks, false)
				seen[model :: Model] = true
			end
		end
	end
	for model, halo in pairs(halos) do
		if not seen[model] then
			halo.folder:Destroy()
			halos[model] = nil
		end
	end
end

-- 지금 구를 띄운 캐릭터·봇 수 (검사·디버그용)
function RarityHalo.tracked(): number
	local count = 0
	for _ in pairs(halos) do
		count += 1
	end
	return count
end

function RarityHalo.start()
	if started then
		return
	end
	started = true
	task.spawn(function()
		local warned = false
		while true do
			local ok, message = pcall(RarityHalo.step)
			if not ok and not warned then
				warned = true
				warn("[ROFLY] 희귀도 구 오류: " .. tostring(message))
			end
			task.wait(H.Interval)
		end
	end)
end

return RarityHalo
