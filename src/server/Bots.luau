-- 봇 승무원 (데모 전용): 모자란 인원을 채우는 회색 블록 인형. 선실 바닥의 탑승 자리에 서서 가까운 외창을 바라봅니다.
-- 봇은 기본 부품을 꽂고 미션을 정해진 확률로 성공합니다. 시상·지표에서는 빠집니다.
-- 로켓이 터지면 탄 사람처럼 앉은 자세로 우주에 떠감 (Bots.drift, client/Drift.luau)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local World = require(script.Parent.World)

local Bots = {}

local BODY = Color3.fromRGB(150, 154, 162)
local LIMB = Color3.fromRGB(118, 122, 132)
local HEAD = Color3.fromRGB(205, 208, 214)

local folder: Folder? = nil

local function piece(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	p.Color = color
	p.Size = size
	p.CFrame = cframe
	p.Parent = parent
	return p
end

function Bots.name(index: number): string
	return "봇 " .. index
end

-- 봇의 챕터별 미션 성공 확률
function Bots.rate(skillId: string, chapter: number): number
	local skills = Config.Bots.Skills
	local chosen = skills[1]
	for _, skill in ipairs(skills) do
		if skill.Id == skillId then
			chosen = skill
		end
	end
	local rates = chosen.Rates
	return rates[math.clamp(chapter, 1, #rates)]
end

-- 탑승 자리에 선 블록 인형을 만듦. 속성 Seat = 탑승 자리 번호 (클로즈업·하트가 이 번호로 봇을 찾음)
function Bots.place(index: number, spotIndex: number)
	if not folder then
		local created = Instance.new("Folder")
		created.Name = "Bots"
		created.Parent = World.rocket()
		folder = created
	end
	local spot = World.spotCFrame(spotIndex) -- 발밑(선실 바닥)
	local model = Instance.new("Model")
	model.Name = "Bot" .. index
	model:SetAttribute("Seat", spotIndex)

	local torso = piece(model, "Torso", Vector3.new(2, 2, 1), spot * CFrame.new(0, 3, 0), BODY)
	model.PrimaryPart = torso
	local head = piece(model, "Head", Vector3.new(1.2, 1.2, 1.2), spot * CFrame.new(0, 4.6, 0), HEAD)
	piece(model, "LeftArm", Vector3.new(0.8, 1.9, 0.8), spot * CFrame.new(-1.45, 3, 0), LIMB)
	piece(model, "RightArm", Vector3.new(0.8, 1.9, 0.8), spot * CFrame.new(1.45, 3, 0), LIMB)
	piece(model, "LeftLeg", Vector3.new(0.9, 2, 0.9), spot * CFrame.new(-0.5, 1, 0), LIMB)
	piece(model, "RightLeg", Vector3.new(0.9, 2, 0.9), spot * CFrame.new(0.5, 1, 0), LIMB)

	local tag = Instance.new("BillboardGui")
	tag.Name = "NameTag"
	-- 크기를 스터드로 잡아서, 멀리서 볼 때 옆자리 이름표와 겹치지 않게 함
	tag.Size = UDim2.fromScale(5, 1.5)
	tag.StudsOffset = Vector3.new(0, 1.6, 0)
	tag.MaxDistance = 90
	tag.AlwaysOnTop = true -- 다른 승무원 몸에 가려지지 않게 (바깥 시점에서는 MaxDistance 때문에 안 보임)
	tag.Adornee = head
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = Bots.name(index)
	label.TextColor3 = Color3.fromRGB(210, 214, 222)
	label.TextStrokeTransparency = 0.5
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.Parent = tag
	tag.Parent = head

	model.Parent = folder
end

-- 둥둥 (Nick 11-29): 로켓이 터지면 봇도 탄 사람처럼 우주로 떠감. 서버는 봇을 옮기지 않고 언제(DriftAt = 터지는 서버 시각)·
-- 어디서(DriftFrom = 몸통 자리)·몇 번째(DriftOrder = 탑승 자리 번호)인지만 알림. 길과 앉은 자세는 각자 화면(client/Drift.luau)
function Bots.drift(at: number)
	if not folder then
		return
	end
	for _, model in ipairs(folder:GetChildren()) do
		local torso = model:FindFirstChild("Torso")
		if model:IsA("Model") and torso and torso:IsA("BasePart") then
			model:SetAttribute("DriftFrom", torso.CFrame)
			model:SetAttribute("DriftOrder", model:GetAttribute("Seat"))
			model:SetAttribute("DriftAt", at) -- 마지막에 (각자 화면은 이 속성을 보고 나머지를 읽음)
		end
	end
end

function Bots.clear()
	if folder then
		folder:Destroy()
		folder = nil
	end
end

return Bots
