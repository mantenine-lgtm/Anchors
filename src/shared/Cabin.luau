--!strict
-- 선실 배치 (순수 계산). 서버(World·Seating·Bots)와 클라이언트(CameraRig·DaisFx)가 같이 씁니다.
-- 선실은 승무원이 걸어다니는 둥근 방이고 4면으로 나뉩니다:
--   +Z·-Z: 외창 (둥근 벽)   +X: 진행도 전광판   -X: 부품 장착판
-- 전광판 두 개는 둥근 벽 앞에 세운 평평한 벽(x = ±PanelWallX)에 붙어 있어서, 방 바닥은 양옆이 잘린 원입니다.
-- 방 가운데에는 선장 단상(Nick 12-10, server/CaptainDais.luau)이 있습니다: 반지름 DaisRadius, 바닥보다 DaisHeight 높고,
-- 앞(+Z)에 조종 패널, 뒤(-Z)에 계단. 선장(탑승 자리 1번)은 단상 위 가운데, 나머지는 단상·계단을 비킨 고리에 섭니다.

local Config = require(script.Parent.Config)

local W = Config.World

local Cabin = {}

local GOLDEN_ANGLE = math.pi * (3 - math.sqrt(5)) -- 해바라기 씨 배치 각도 (약 137.5도)

-- 단상 모양 (서버 CaptainDais 가 파트를 만들고, 각 화면 DaisFx 가 계단 문·울타리를 같은 자리에 만듦). 각도는 0도 = +Z, 90도 = +X
Cabin.Dais = {
	Deck = 0.2, -- 보이는 윗면은 daisTopY() 보다 이만큼 위 (선실 바닥 판처럼)
	RailInset = 0.35, -- 난간·조종 패널 바깥 면은 단상 가장자리에서 이만큼 안쪽
	RailHeight = 2.6, -- 난간 높이 (윗면에서, 선장 허리쯤. 막는 것은 울타리가 맡음)
	ConsoleHalfDeg = 50, -- 조종 패널이 덮는 각도의 절반 (+Z 가운데)
	GateHalfDeg = 24, -- 계단 문이 덮는 각도의 절반 (-Z 가운데)
	StairWidth = 5, -- 계단 너비 (= 문 너비)
	StairRun = 1.2, -- 계단 한 단의 깊이. 단 높이는 단상 높이 / 4
	FenceHeight = 8, -- 보이지 않는 울타리 높이 (윗면에서. 뛰어도 못 넘는 높이)
}

-- 단상 윗면(서는 곳)의 높이. 탑승 자리 높이(CabinFloorY)처럼 바닥 판 두께는 빼고 잼
function Cabin.daisTopY(): number
	return W.CabinFloorY + W.DaisHeight
end

-- 단상 둘레의 한 점 (angleDeg: 0도 = +Z, 90도 = +X, 180도 = -Z)
function Cabin.daisPoint(angleDeg: number, radius: number, y: number): Vector3
	local theta = math.rad(angleDeg)
	return Vector3.new(math.sin(theta) * radius, y, math.cos(theta) * radius)
end

-- 승무원 count 명 중 index 번의 탑승 자리 (바닥 위 한 점). 1번은 선장 자리 = 단상 위 가운데.
-- 2번부터는 단상과 계단을 비킨 고리(DaisClear ~ SpotRadius) 안에 해바라기 씨처럼 고르게 퍼뜨림 (번호가 클수록 바깥쪽,
-- 10명이면 약 13 스터드, 100명이면 약 4 스터드 간격). 사람이 앞 번호를 먼저 받으므로 봇은 바깥쪽에 섭니다.
function Cabin.spotPosition(index: number, count: number): Vector3
	local n = math.max(count, 1)
	local i = math.clamp(index, 1, n)
	if i == 1 then
		return Vector3.new(0, Cabin.daisTopY(), 0)
	end
	local k = i - 2 -- 고리 안 번호 (0부터)
	local inner, outer = W.DaisClear, W.SpotRadius
	local radius = math.sqrt(inner * inner + (outer * outer - inner * inner) * (k + 0.5) / (n - 1))
	local theta = k * GOLDEN_ANGLE
	return Vector3.new(math.sin(theta) * radius, W.CabinFloorY, math.cos(theta) * radius)
end

-- 탑승 자리의 방향: 가까운 외창을 바라봄 (z 가 0 이상이면 +Z 외창, 아니면 -Z 외창). 선장 자리(가운데)는 +Z = 조종 패널 쪽
function Cabin.spotCFrame(index: number, count: number): CFrame
	local position = Cabin.spotPosition(index, count)
	local facing = if position.Z >= 0 then Vector3.new(0, 0, 1) else Vector3.new(0, 0, -1)
	return CFrame.lookAt(position, position + facing)
end

-- 점이 선실 안인지. margin 만큼 넉넉하게 봄 (음수면 그만큼 벽에서 떨어진 안쪽만).
function Cabin.contains(position: Vector3, margin: number?): boolean
	local m = margin or 0
	if position.Y < W.CabinFloorY - 1 - m or position.Y > W.CabinCeilY + m then
		return false
	end
	local flat = math.sqrt(position.X * position.X + position.Z * position.Z)
	return flat <= W.CabinRadius + m and math.abs(position.X) <= W.PanelWallX + m
end

-- 캐릭터 중심(HumanoidRootPart)이 단상 위에 올라가 있는지. margin 만큼 단상 가장자리를 넓혀 봄 (음수면 안쪽만).
-- 중심이 단상 윗면보다 1 넘게 높으면 위에 선 것 (바닥에 선 사람의 중심은 단상 윗면보다 낮음)
function Cabin.onDais(position: Vector3, margin: number?): boolean
	local m = margin or 0
	if position.Y < Cabin.daisTopY() + 1 or position.Y > W.CabinCeilY then
		return false
	end
	return math.sqrt(position.X * position.X + position.Z * position.Z) <= W.DaisRadius + m
end

return Cabin
