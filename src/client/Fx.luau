-- 2D 화면 이펙트 도구 (Nick 12-10 "효과들이나 이펙트는 화려하게 … 창의적으로 구성할것"):
-- 고리·빛줄기·햇살·불티·색종이·빛무리·가장자리 빛·끝 물결·빛 훑기·띠·도장 글자. 순간 연출(MomentFx)과 화면들이 씁니다.
-- 그림 없이 Frame·UIStroke·UIGradient·UIShadow 로만 그려서 받을 그림이 없고 어느 화질에서도 또렷합니다.
-- 폰 사양:
--   · 물체는 처음 쓸 때 만들어 두고 돌려 씀 (종류마다 한도. 한도를 넘는 요청은 그냥 안 뜸)
--   · 움직임은 Fx.update(dt) 한 곳에서 "지난 시간에 대한 식"으로 계산 (트윈 객체 없음, 프레임마다 새로 만드는 것 없음)
--   · 아무것도 안 떠 있으면 Fx.update 는 바로 돌아옴
-- 자리는 층(Layer)에 대한 비율 at = Vector2(0~1, 0~1) + 기준 화면 픽셀(1280x720) 거리. 층은 Fx.layer(판) 으로 어느 판 위에나 만들 수 있고
-- (조립 창 안, 미리보기 칸), 게임 화면용으로 Fx.back(화면 글자 뒤) · Fx.front(화면 글자 앞, 창보다는 뒤) 두 개를 둡니다.
-- 시간은 Fx.clock (update 가 dt 만큼 올림): 검사·미리보기가 dt 를 직접 넣어 한 장면씩 넘겨 볼 수 있습니다.

local Ui = require(script.Parent:WaitForChild("Ui"))

local Fx = {}

Fx.clock = 0

local C = Ui.Colors
local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)

local SHADOWS = pcall(function()
	Instance.new("UIShadow"):Destroy()
end)

-- 종류마다 한 층에 만들어 두는 한도
local CAPS = {
	ring = 14,
	ray = 60,
	dot = 72,
	box = 44,
	glow = 8,
	veil = 3,
	wash = 6,
	sweep = 2,
	band = 4,
	stamp = 5,
	flash = 2,
}

-- 층 안에서 겹치는 순서
local Z = { flash = 1, veil = 1, wash = 2, sweep = 2, band = 3, glow = 4, ray = 5, ring = 6, box = 6, dot = 7, stamp = 9 }

-- ------------------------------------------------------------ 움직임 곡선
local Ease = {}
function Ease.linear(u: number): number
	return u
end
function Ease.outQuad(u: number): number
	return 1 - (1 - u) * (1 - u)
end
function Ease.outCubic(u: number): number
	local v = 1 - u
	return 1 - v * v * v
end
function Ease.outExpo(u: number): number
	return if u >= 1 then 1 else 1 - 2 ^ (-10 * u)
end
function Ease.inQuad(u: number): number
	return u * u
end
function Ease.inCubic(u: number): number
	return u * u * u
end
-- 목표를 살짝 지나쳤다 돌아옴 (톡 튀어나오는 느낌)
function Ease.outBack(u: number): number
	local c1 = 1.70158
	local c3 = c1 + 1
	local v = u - 1
	return 1 + c3 * v * v * v + c1 * v * v
end
Fx.Ease = Ease

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local function rand(a: number, b: number): number
	return a + (b - a) * math.random()
end

-- 값 하나 또는 { 작은 값, 큰 값 } 에서 하나 뽑음
local function pick(value: any, default: number): number
	if type(value) == "table" then
		return rand(value[1], value[2])
	elseif type(value) == "number" then
		return value
	end
	return default
end

-- ------------------------------------------------------------ 진행 중인 이펙트
type Item = {
	start: number,
	stop: number,
	step: (u: number) -> (),
	finish: () -> (),
	begun: boolean,
	dead: boolean, -- 시작할 때 물체를 못 얻음 (한도): 다음 프레임에 치움
	begin: (() -> any)?,
}

local active: { Item } = {}

-- delay 뒤 seconds 동안 step(0~1). begin 은 시작하는 순간 한 번 (false 를 돌려주면 그만둠), finish 는 끝날 때 늘 한 번.
-- 돌려 쓰는 물체는 begin 에서 얻음: 늦게 시작하는 이펙트(delay)가 기다리는 동안 물체를 붙잡고 있지 않게
local function run(delay: number, seconds: number, begin: (() -> any)?, step: (u: number) -> (), finish: () -> ())
	local start = Fx.clock + delay
	local item: Item = {
		start = start,
		stop = start + math.max(seconds, 0.01),
		step = step,
		finish = finish,
		begun = false,
		dead = false,
		begin = begin,
	}
	table.insert(active, item)
	if delay <= 0 then
		item.begun = true
		if begin and begin() == false then
			item.dead = true
		else
			step(0)
		end
	end
end

-- 풀에 없는 물체(화면 코드가 만든 그림 등)를 같은 시계로 움직일 때: delay 뒤 seconds 동안 step(0~1), 끝나면 finish
Fx.run = run

function Fx.update(dt: number)
	Fx.clock += dt
	if #active == 0 then
		return
	end
	local now = Fx.clock
	local index = 1
	-- 목록 길이는 그때그때 다시 읽음: begin·step·finish 안에서 새 이펙트를 걸어도(이어지는 연출) 되게
	while index <= #active do
		local item = active[index]
		if item.dead or now >= item.stop then
			item.finish()
			local last = #active -- finish 가 건 새 이펙트까지 센 길이 (finish 보다 먼저 읽으면 목록 가운데에 빈 칸이 생김)
			active[index] = active[last]
			active[last] = nil
		else
			if now >= item.start then
				if not item.begun then
					item.begun = true
					if item.begin and item.begin() == false then
						item.dead = true
					end
				end
				if not item.dead then
					item.step((now - item.start) / (item.stop - item.start))
				end
			end
			index += 1
		end
	end
end

-- 떠 있는 이펙트 수 (검사·디버그)
function Fx.count(): number
	return #active
end

-- 떠 있는 이펙트를 모두 끝냄 (판이 바뀔 때)
function Fx.clear()
	for _, item in ipairs(active) do
		item.finish()
	end
	table.clear(active)
end

-- ------------------------------------------------------------ 층
local Layer = {}
Layer.__index = Layer

-- 층 하나: { root = 판, free = 종류마다 쉬는 물체, made = 종류마다 만든 수 } + 아래 함수들 (layer:ring{…} 처럼 부름)
export type Layer = any

function Fx.layer(parent: Instance, name: string?, zIndex: number?): Layer
	local root = Ui.frame(parent, name or "Fx", {
		Size = UDim2.fromScale(1, 1),
		ZIndex = zIndex or 1,
		Active = false,
	})
	return setmetatable({ root = root, free = {}, made = {} }, Layer)
end

-- 화면의 판 하나(가운데)가 이 층의 어디인지 (비율). 못 구하면 nil
function Layer.pointOf(self: Layer, gui: GuiObject?): Vector2?
	if gui == nil then
		return nil
	end
	local size = self.root.AbsoluteSize
	if size.X <= 0 or size.Y <= 0 then
		return nil
	end
	local center = gui.AbsolutePosition + gui.AbsoluteSize / 2 - self.root.AbsolutePosition
	return Vector2.new(center.X / size.X, center.Y / size.Y)
end

local function take(self: Layer, kind: string, make: (root: Frame) -> any): any
	local free = self.free[kind]
	if free == nil then
		free = {}
		self.free[kind] = free
	end
	local count = #free
	if count > 0 then
		local object = free[count]
		free[count] = nil
		return object
	end
	local made = self.made[kind] or 0
	if made >= CAPS[kind] then
		return nil
	end
	self.made[kind] = made + 1
	return make(self.root)
end

local function give(self: Layer, kind: string, object: any)
	object.frame.Visible = false
	table.insert(self.free[kind], object)
end

local function place(frame: GuiObject, at: Vector2, x: number, y: number)
	frame.Position = UDim2.new(at.X, x, at.Y, y)
end

-- ------------------------------------------------------------ 고리: 퍼지며 사라지는 원 테두리
local function makeRing(root: Frame)
	local frame = Ui.frame(root, "Ring", { AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = Z.ring, Visible = false })
	Ui.make("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = frame })
	local stroke = Ui.stroke(frame, WHITE, 4, 0)
	return { frame = frame, stroke = stroke }
end

-- p: at, x·y(픽셀), from·to(반지름), thick·thickTo(선 굵기), color, alpha(처음 진하기 0~1), time, delay, ease,
--    fadeFrom(이 비율까지는 그대로 진하고 그 뒤로 옅어짐. 없으면 처음부터 서서히 옅어짐)
function Layer.ring(self: Layer, p: any)
	local ring: any = nil
	local from, to = p.from or 10, p.to or 120
	local thick, thickTo = p.thick or 6, p.thickTo or 1
	local alpha = p.alpha or 1
	local ease = p.ease or Ease.outCubic
	local fadeFrom: number? = p.fadeFrom
	run(p.delay or 0, p.time or 0.5, function()
		ring = take(self, "ring", makeRing)
		if ring == nil then
			return false
		end
		ring.stroke.Color = p.color or WHITE
		place(ring.frame, p.at or Vector2.new(0.5, 0.5), p.x or 0, p.y or 0)
		ring.frame.Visible = true
		return true
	end, function(u)
		local frame: Frame, stroke: UIStroke = ring.frame, ring.stroke
		local e = ease(u)
		local radius = lerp(from, to, e)
		frame.Size = UDim2.fromOffset(radius * 2, radius * 2)
		stroke.Thickness = lerp(thick, thickTo, e)
		local fade
		if fadeFrom == nil then
			fade = (1 - u) * (1 - u)
		elseif u < fadeFrom then
			fade = 1
		else
			fade = 1 - (u - fadeFrom) / (1 - fadeFrom)
		end
		stroke.Transparency = 1 - alpha * fade
	end, function()
		if ring then
			give(self, "ring", ring)
		end
	end)
end

-- ------------------------------------------------------------ 빛줄기: 가운데에서 바깥으로 뻗는 가는 막대 (끝이 옅어짐)
local RAY_FADE = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(0.25, 0.25),
	NumberSequenceKeypoint.new(0.6, 0),
	NumberSequenceKeypoint.new(1, 1),
})

-- 반짝임(십자 빛)처럼 양 끝이 똑같이 옅어지는 막대
local RAY_EVEN = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(0.5, 0),
	NumberSequenceKeypoint.new(1, 1),
})

-- 햇살처럼 안쪽 끝이 진하고 바깥으로 갈수록 옅어지는 막대
local RAY_OUT = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0.1),
	NumberSequenceKeypoint.new(0.5, 0.55),
	NumberSequenceKeypoint.new(1, 1),
})

local function makeRay(root: Frame)
	local frame = Ui.frame(root, "Ray", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundTransparency = 0,
		ZIndex = Z.ray,
		Visible = false,
	})
	local gradient = Ui.make("UIGradient", { Transparency = RAY_FADE, Parent = frame })
	return { frame = frame, gradient = gradient }
end

-- p: at, x·y, angle(도, 0 = 오른쪽·시계 방향), from·to(가운데에서 막대 가운데까지 거리), length·lengthTo, width·widthTo,
--    color, alpha, time, delay, ease, even(양 끝이 똑같이 옅어짐), out(안쪽 끝이 진하고 바깥으로 옅어짐), z,
--    inner(막대 안쪽 끝을 가운데에서 이 거리에 고정: from·to 대신), spin(도/초: 가운데 둘레로 돎),
--    hold(이 비율까지는 그대로 밝고 그 뒤로 옅어짐. 없으면 처음 15% 동안 밝아지고 바로 옅어짐)
function Layer.ray(self: Layer, p: any)
	local ray: any = nil
	local at = p.at or Vector2.new(0.5, 0.5)
	local x0, y0 = p.x or 0, p.y or 0
	local angle = p.angle or 0
	local dx, dy = math.cos(math.rad(angle)), math.sin(math.rad(angle))
	local from, to = p.from or 0, p.to or 200
	local length, lengthTo = p.length or 120, p.lengthTo or p.length or 120
	local width, widthTo = p.width or 4, p.widthTo or p.width or 4
	local alpha = p.alpha or 1
	local ease = p.ease or Ease.outCubic
	local inner: number? = p.inner
	local spin: number = p.spin or 0
	local hold: number? = p.hold
	local seconds = p.time or 0.5
	run(p.delay or 0, seconds, function()
		ray = take(self, "ray", makeRay)
		if ray == nil then
			return false
		end
		local frame: Frame = ray.frame
		frame.BackgroundColor3 = p.color or WHITE
		frame.Rotation = angle
		frame.ZIndex = p.z or Z.ray
		ray.gradient.Transparency = if p.even then RAY_EVEN elseif p.out then RAY_OUT else RAY_FADE
		frame.Visible = true
		return true
	end, function(u)
		local frame: Frame = ray.frame
		local e = ease(u)
		local long = lerp(length, lengthTo, e)
		local distance = if inner then inner + long / 2 else lerp(from, to, e)
		if spin ~= 0 then
			local turned = angle + spin * u * seconds
			dx, dy = math.cos(math.rad(turned)), math.sin(math.rad(turned))
			frame.Rotation = turned
		end
		place(frame, at, x0 + dx * distance, y0 + dy * distance)
		frame.Size = UDim2.fromOffset(long, math.max(1, lerp(width, widthTo, e)))
		local envelope
		if hold then
			-- 빠르게 밝아져 머물다가 옅어짐
			envelope = if u < 0.1 then u / 0.1 elseif u < hold then 1 else 1 - (u - hold) / (1 - hold)
		else
			-- 처음 15% 동안 밝아지고 그 뒤로 옅어짐
			envelope = if u < 0.15 then u / 0.15 else 1 - (u - 0.15) / 0.85
		end
		frame.BackgroundTransparency = 1 - alpha * envelope
	end, function()
		if ray then
			give(self, "ray", ray)
		end
	end)
end

-- 빛줄기 여러 개를 둥글게. p: count, spread(도, 기본 360), turn(시작 각), jitter(각 흔들림 도), 그 밖은 Layer.ray 와 같고
-- 값에 { 작은 값, 큰 값 } 을 주면 줄기마다 그 사이에서 뽑음 (from, to, length, lengthTo, width, time, delay)
function Layer.rays(self: Layer, p: any)
	local count = p.count or 12
	local spread = p.spread or 360
	local turn = p.turn or 0
	local jitter = p.jitter or 0
	local colors = p.colors
	for index = 1, count do
		local angle = turn + spread * (index - 0.5) / count + rand(-jitter, jitter)
		self:ray({
			at = p.at,
			x = p.x,
			y = p.y,
			angle = angle,
			from = pick(p.from, 0),
			to = pick(p.to, 200),
			length = pick(p.length, 120),
			lengthTo = if p.lengthTo ~= nil then pick(p.lengthTo, 120) else nil,
			width = pick(p.width, 4),
			widthTo = if p.widthTo ~= nil then pick(p.widthTo, 1) else nil,
			color = if colors then colors[(index - 1) % #colors + 1] else p.color,
			alpha = p.alpha,
			time = pick(p.time, 0.5),
			delay = pick(p.delay, 0),
			ease = p.ease,
			even = p.even,
			out = p.out,
			hold = p.hold,
			z = p.z,
		})
	end
end

-- 햇살: 한 점 둘레에서 천천히 도는 굵은 빛살 (도장 글자·얼굴·보상 뒤). 안쪽 끝은 제자리, 바깥으로 자라며 옅어짐
-- p: at, x·y, count, inner(안쪽 끝 반지름), length·lengthTo, width·widthTo, color 또는 colors, alpha, time, delay, spin(도/초), turn, hold, z
function Layer.burst(self: Layer, p: any)
	local count = p.count or 10
	local colors = p.colors
	for index = 1, count do
		self:ray({
			at = p.at,
			x = p.x,
			y = p.y,
			angle = (p.turn or 0) + 360 * (index - 1) / count,
			inner = p.inner or 30,
			length = p.length or 60,
			lengthTo = p.lengthTo or 220,
			width = p.width or 18,
			widthTo = p.widthTo or p.width or 18,
			color = if colors then colors[(index - 1) % #colors + 1] else p.color,
			alpha = p.alpha or 0.5,
			time = p.time or 0.9,
			delay = p.delay,
			spin = p.spin or 40,
			hold = p.hold or 0.55,
			out = true,
			z = p.z,
		})
	end
end

-- 반짝임: 한 점에서 십자로 번쩍였다 사라지는 작은 빛. p: at, x·y, size(길이), color, time, delay, turn(기울기 도)
function Layer.glint(self: Layer, p: any)
	local size = p.size or 40
	for _, angle in ipairs({ 0, 90 }) do
		self:ray({
			at = p.at,
			x = p.x,
			y = p.y,
			angle = angle + (p.turn or 0),
			from = 0,
			to = 0,
			length = size * 0.2,
			lengthTo = size * (if angle == 0 then 1 else 0.7),
			width = math.max(2, size * 0.09),
			widthTo = 1,
			color = p.color,
			alpha = p.alpha or 1,
			time = p.time or 0.45,
			delay = p.delay,
			even = true,
			z = p.z or Z.dot,
		})
	end
end

-- ------------------------------------------------------------ 점: 불티·색종이·동전 (날아가다 떨어지며 사라짐)
local function makeDot(root: Frame)
	local frame = Ui.frame(root, "Dot", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundTransparency = 0,
		ZIndex = Z.dot,
		Visible = false,
	})
	local corner = Ui.make("UICorner", { CornerRadius = UDim.new(0, 0), Parent = frame })
	return { frame = frame, corner = corner }
end

-- p: at, x·y, vx·vy(픽셀/초), gravity(픽셀/초²), size·sizeTo, wide(가로/세로 비, 기본 1), round(true 면 원),
--    spin(도/초), turn(처음 각), flip(초당 뒤집는 횟수: 색종이·동전이 팔랑이듯 가로 폭이 접혔다 펴짐), sway(좌우 흔들림 픽셀),
--    color, alpha, time, delay, fadeFrom(이 비율부터 옅어짐, 기본 0.5)
function Layer.dot(self: Layer, p: any)
	local dot: any = nil
	local at = p.at or Vector2.new(0.5, 0.5)
	local x0, y0 = p.x or 0, p.y or 0
	local vx, vy = p.vx or 0, p.vy or 0
	local gravity = p.gravity or 0
	local size, sizeTo = p.size or 8, p.sizeTo or p.size or 8
	local wide = p.wide or 1
	local spin, turn = p.spin or 0, p.turn or 0
	local flip, sway = p.flip or 0, p.sway or 0
	local phase = math.random() * math.pi * 2
	local alpha = p.alpha or 1
	local seconds = p.time or 0.6
	local fadeFrom = p.fadeFrom or 0.5
	run(p.delay or 0, seconds, function()
		dot = take(self, "dot", makeDot)
		if dot == nil then
			return false
		end
		dot.frame.BackgroundColor3 = p.color or WHITE
		dot.corner.CornerRadius = if p.round then UDim.new(0.5, 0) else UDim.new(0, 1)
		dot.frame.Visible = true
		return true
	end, function(u)
		local frame: Frame = dot.frame
		local t = u * seconds
		local x = x0 + vx * t + (if sway ~= 0 then math.sin(t * 5 + phase) * sway else 0)
		local y = y0 + vy * t + 0.5 * gravity * t * t
		place(frame, at, x, y)
		local s = lerp(size, sizeTo, u)
		local fold = if flip ~= 0 then math.max(0.12, math.abs(math.cos(t * flip * math.pi + phase))) else 1
		frame.Size = UDim2.fromOffset(math.max(1, s * wide * fold), math.max(1, s))
		if spin ~= 0 or turn ~= 0 then
			frame.Rotation = turn + spin * t
		end
		frame.BackgroundTransparency = if u < fadeFrom then 1 - alpha else 1 - alpha * (1 - (u - fadeFrom) / (1 - fadeFrom))
	end, function()
		if dot then
			dot.frame.Rotation = 0
			give(self, "dot", dot)
		end
	end)
end

-- 불티: 한 점에서 사방으로 튀었다가 떨어짐. p: at, x·y, count, speed{}, angle{}(도, 기본 사방), gravity, size{}, colors, time{}, round, spin
function Layer.sparks(self: Layer, p: any)
	local colors = p.colors or { WHITE }
	local angle = p.angle or { 0, 360 }
	for index = 1, p.count or 12 do
		local direction = math.rad(rand(angle[1], angle[2]))
		local speed = pick(p.speed, 300)
		local size = pick(p.size, 8)
		self:dot({
			at = p.at,
			x = p.x,
			y = p.y,
			vx = math.cos(direction) * speed,
			vy = math.sin(direction) * speed,
			gravity = p.gravity or 500,
			size = size,
			sizeTo = size * (p.shrink or 0.2),
			round = p.round,
			turn = if p.round then 0 else 45, -- 네모는 마름모로
			spin = if p.spin then rand(-p.spin, p.spin) else 0,
			color = colors[(index - 1) % #colors + 1],
			alpha = p.alpha,
			time = pick(p.time, 0.6),
			delay = pick(p.delay, 0),
		})
	end
end

-- 색종이·동전 비: 화면 위에서 팔랑이며 떨어짐. p: count, colors, time{}, fall{}(픽셀/초), size{}, round(동전), from·to(가로 비율 범위), delay{}
function Layer.confetti(self: Layer, p: any)
	local colors = p.colors or { C.Yellow, C.Pink, C.Cyan, C.Green, C.Purple, WHITE }
	local left, right = p.from or 0, p.to or 1
	for index = 1, p.count or 24 do
		local size = pick(p.size, 10)
		self:dot({
			at = Vector2.new(rand(left, right), p.top or 0),
			y = -20,
			vx = rand(-40, 40),
			vy = pick(p.fall, 420),
			gravity = p.gravity or 220,
			size = size,
			wide = if p.round then 1 else 0.6,
			round = p.round,
			spin = if p.round then 0 else rand(-260, 260),
			turn = rand(0, 180),
			flip = rand(1.5, 3.5),
			sway = rand(8, 26),
			color = colors[(index - 1) % #colors + 1],
			alpha = p.alpha,
			time = pick(p.time, 1.6),
			delay = pick(p.delay, 0),
			fadeFrom = 0.75,
		})
	end
end

-- ------------------------------------------------------------ 네모: 화면 코드가 매 프레임 직접 움직이는 막대·조각
local function makeBox(root: Frame)
	local frame = Ui.frame(root, "Box", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundTransparency = 0,
		ZIndex = Z.box,
		Visible = false,
	})
	local corner = Ui.make("UICorner", { CornerRadius = UDim.new(0, 0), Parent = frame })
	return { frame = frame, corner = corner }
end

-- p: time, delay, color, radius(모서리), round, z. step(u, frame) 이 자리·크기·투명도를 정함
function Layer.box(self: Layer, p: any, step: (u: number, frame: Frame) -> ())
	local box: any = nil
	run(p.delay or 0, p.time or 0.5, function()
		box = take(self, "box", makeBox)
		if box == nil then
			return false
		end
		local frame: Frame, corner: UICorner = box.frame, box.corner
		frame.BackgroundColor3 = p.color or WHITE
		frame.BackgroundTransparency = 0
		frame.Rotation = 0
		frame.AnchorPoint = p.anchor or Vector2.new(0.5, 0.5)
		frame.ZIndex = p.z or Z.box
		corner.CornerRadius = if p.round then UDim.new(0.5, 0) else UDim.new(0, p.radius or 0)
		frame.Visible = true
		return true
	end, function(u)
		step(u, box.frame)
	end, function()
		if box then
			give(self, "box", box)
		end
	end)
end

-- ------------------------------------------------------------ 빛무리: 한 점에서 부드럽게 번지는 둥근 빛
local function makeGlow(root: Frame)
	local frame = Ui.frame(root, "Glow", { AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = Z.glow, Visible = false })
	Ui.make("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = frame })
	local shadow: any = Instance.new("UIShadow")
	shadow.Name = "Light"
	shadow.Parent = frame
	return { frame = frame, shadow = shadow }
end

-- p: at, x·y, from·to(반지름), color, alpha, time, delay, ease, hold(이 비율까지는 그대로 밝음)
function Layer.glow(self: Layer, p: any)
	if not SHADOWS then
		return
	end
	local glow: any = nil
	local from, to = p.from or 20, p.to or 160
	local alpha = p.alpha or 0.8
	local ease = p.ease or Ease.outCubic
	local hold = p.hold or 0
	run(p.delay or 0, p.time or 0.6, function()
		glow = take(self, "glow", makeGlow)
		if glow == nil then
			return false
		end
		glow.shadow.Color = p.color or WHITE
		place(glow.frame, p.at or Vector2.new(0.5, 0.5), p.x or 0, p.y or 0)
		glow.frame.Visible = true
		return true
	end, function(u)
		local frame: Frame, shadow: any = glow.frame, glow.shadow
		local radius = lerp(from, to, ease(u))
		-- 가운데 원(반지름의 0.55) 둘레로 나머지만큼 번지게: 원이 너무 작으면 번진 빛이 거의 안 보임
		local core = radius * 0.55
		frame.Size = UDim2.fromOffset(core * 2, core * 2)
		shadow.BlurRadius = UDim.new(0, radius - core)
		local fade = if u <= hold then 1 else 1 - (u - hold) / (1 - hold)
		shadow.Transparency = 1 - alpha * fade
	end, function()
		if glow then
			give(self, "glow", glow)
		end
	end)
end

-- ------------------------------------------------------------ 가장자리 빛: 화면 테두리 안쪽에서 번지는 색 (위기·부스터)
local function makeVeil(root: Frame)
	local frame = Ui.frame(root, "Veil", { Size = UDim2.fromScale(1, 1), ZIndex = Z.veil, Visible = false })
	local shadow: any = Instance.new("UIShadow")
	shadow.Name = "Edge"
	shadow.Inset = true
	shadow.Parent = frame
	return { frame = frame, shadow = shadow }
end

-- p: color, alpha, blur(안쪽으로 번지는 거리), time, delay, beats(이 횟수만큼 두근거림, 기본 1), swell(커지며 사라짐)
function Layer.veil(self: Layer, p: any)
	if not SHADOWS then
		return
	end
	local veil: any = nil
	local alpha = p.alpha or 0.7
	local blur = p.blur or 150
	local beats = p.beats or 1
	run(p.delay or 0, p.time or 0.8, function()
		veil = take(self, "veil", makeVeil)
		if veil == nil then
			return false
		end
		veil.shadow.Color = p.color or C.Red
		veil.frame.Visible = true
		return true
	end, function(u)
		local shadow: any = veil.shadow
		-- 두근거림: 박자마다 확 밝아졌다가 옅어짐 (여러 번 뛰면 박자 사이에도 조금 남음). 전체로는 끝으로 갈수록 옅어짐
		local beat = (u * beats) % 1
		local pulse = (1 - beat) * (1 - beat)
		if beats > 1 then
			pulse = (0.35 + 0.65 * pulse) * math.min(1, (1 - u) * 4)
		end
		shadow.Transparency = 1 - alpha * pulse * (1 - u * 0.5)
		shadow.BlurRadius = UDim.new(0, blur * (0.75 + 0.25 * pulse))
	end, function()
		if veil then
			give(self, "veil", veil)
		end
	end)
end

-- ------------------------------------------------------------ 끝 물결: 화면 한쪽 끝에서 안쪽으로 옅어지는 색 (엔진 불빛·차오르는 연료·새벽빛)
local WASH_FADE = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(0.45, 0.8),
	NumberSequenceKeypoint.new(0.8, 0.35),
	NumberSequenceKeypoint.new(1, 0),
})

-- 끝마다: 붙는 자리(AnchorPoint = Position 비율), 그라데이션 방향(끝 쪽이 진하게), 세로로 자라는지
local WASH_EDGES: { [string]: { any } } = {
	bottom = { Vector2.new(0, 1), 90, true },
	top = { Vector2.new(0, 0), 270, true },
	left = { Vector2.new(0, 0), 180, false },
	right = { Vector2.new(1, 0), 0, false },
}

local function makeWash(root: Frame)
	local frame = Ui.frame(root, "Wash", { BackgroundTransparency = 0, ZIndex = Z.wash, Visible = false })
	local gradient = Ui.make("UIGradient", { Transparency = WASH_FADE, Parent = frame })
	return { frame = frame, gradient = gradient }
end

-- p: edge("bottom"·"top"·"left"·"right"), size·sizeTo(안쪽으로 뻗는 길이), color(끝 쪽 색), color2(안쪽 색, 없으면 한 색), alpha,
--    time, delay, ease, hold(이 비율까지 밝게 머묾, 기본 0.3), beats(이 횟수만큼 두근거림)
function Layer.wash(self: Layer, p: any)
	local wash: any = nil
	local edge = WASH_EDGES[p.edge or "bottom"] or WASH_EDGES.bottom
	local size, sizeTo = p.size or 200, p.sizeTo or p.size or 200
	local alpha = p.alpha or 0.7
	local ease = p.ease or Ease.outCubic
	local hold = p.hold or 0.3
	local beats = p.beats or 0
	run(p.delay or 0, p.time or 1, function()
		wash = take(self, "wash", makeWash)
		if wash == nil then
			return false
		end
		local frame: Frame, gradient: UIGradient = wash.frame, wash.gradient
		local color = p.color or WHITE
		frame.BackgroundColor3 = WHITE
		frame.AnchorPoint = edge[1]
		frame.Position = UDim2.fromScale(edge[1].X, edge[1].Y)
		gradient.Rotation = edge[2]
		gradient.Color = ColorSequence.new(p.color2 or color, color)
		frame.Visible = true
		return true
	end, function(u)
		local frame: Frame = wash.frame
		local reach = lerp(size, sizeTo, ease(u))
		frame.Size = if edge[3] then UDim2.new(1, 0, 0, reach) else UDim2.new(0, reach, 1, 0)
		local envelope = if u < 0.1 then u / 0.1 elseif u < hold then 1 else 1 - (u - hold) / (1 - hold)
		if beats > 0 then
			local beat = (u * beats) % 1
			envelope *= 0.55 + 0.45 * (1 - beat) * (1 - beat)
		end
		frame.BackgroundTransparency = 1 - alpha * envelope
	end, function()
		if wash then
			give(self, "wash", wash)
		end
	end)
end

-- ------------------------------------------------------------ 번쩍: 화면 전체가 한 색으로 번쩍였다 사라짐
local function makeFlash(root: Frame)
	local frame = Ui.frame(root, "Flash", { Size = UDim2.fromScale(1, 1), ZIndex = Z.flash, Visible = false })
	return { frame = frame }
end

-- p: color, alpha, time, delay
function Layer.flash(self: Layer, p: any)
	local flash: any = nil
	local alpha = p.alpha or 0.5
	run(p.delay or 0, p.time or 0.4, function()
		flash = take(self, "flash", makeFlash)
		if flash == nil then
			return false
		end
		flash.frame.BackgroundColor3 = p.color or WHITE
		flash.frame.Visible = true
		return true
	end, function(u)
		flash.frame.BackgroundTransparency = 1 - alpha * (1 - u) * (1 - u)
	end, function()
		if flash then
			flash.frame.BackgroundTransparency = 1
			give(self, "flash", flash)
		end
	end)
end

-- ------------------------------------------------------------ 빛 훑기: 비스듬한 빛 띠가 화면을 한 번 훑고 지나감
local function makeSweep(root: Frame)
	local frame = Ui.frame(root, "Sweep", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 0,
		ZIndex = Z.sweep,
		Visible = false,
	})
	local gradient = Ui.make("UIGradient", { Parent = frame })
	return { frame = frame, gradient = gradient }
end

-- p: color, alpha, time, delay, angle(도), width(띠 너비, 화면 너비에 대한 비율), back(true 면 오른쪽에서 왼쪽으로)
function Layer.sweep(self: Layer, p: any)
	local sweep: any = nil
	local alpha = p.alpha or 0.35
	local half = (p.width or 0.18) / 2
	local direction = if p.back then -1 else 1
	run(p.delay or 0, p.time or 0.6, function()
		sweep = take(self, "sweep", makeSweep)
		if sweep == nil then
			return false
		end
		local frame: Frame, gradient: UIGradient = sweep.frame, sweep.gradient
		frame.BackgroundColor3 = p.color or WHITE
		gradient.Rotation = p.angle or 20
		gradient.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.5 - half, 1),
			NumberSequenceKeypoint.new(0.5, 1 - alpha),
			NumberSequenceKeypoint.new(0.5 + half, 1),
			NumberSequenceKeypoint.new(1, 1),
		})
		frame.Visible = true
		return true
	end, function(u)
		sweep.gradient.Offset = Vector2.new(direction * lerp(-0.75, 0.75, Ease.outQuad(u)), 0)
	end, function()
		if sweep then
			give(self, "sweep", sweep)
		end
	end)
end

-- ------------------------------------------------------------ 띠: 양옆이 옅어지는 가로 빛 띠 (글자 뒤, 알림 뒤)
local BAND_FADE = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(0.3, 0.15),
	NumberSequenceKeypoint.new(0.5, 0),
	NumberSequenceKeypoint.new(0.7, 0.15),
	NumberSequenceKeypoint.new(1, 1),
})

local function makeBand(root: Frame)
	local frame = Ui.frame(root, "Band", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundTransparency = 0,
		ZIndex = Z.band,
		Visible = false,
	})
	Ui.make("UIGradient", { Transparency = BAND_FADE, Parent = frame })
	return { frame = frame }
end

-- p: at, x·y, width, height, color, alpha, time, delay, hold(가운데 머무는 비율 0~1, 기본 0.6)
-- 가운데에서 가로로 쫙 펴졌다가(높이도 같이) 머문 뒤 얇아지며 사라짐
function Layer.band(self: Layer, p: any)
	local band: any = nil
	local width, height = p.width or 700, p.height or 44
	local alpha = p.alpha or 0.75
	local hold = p.hold or 0.6
	local open = (1 - hold) * 0.4 -- 펴지는 구간
	local close = 1 - (1 - hold) * 0.6 -- 이때부터 닫힘
	run(p.delay or 0, p.time or 1, function()
		band = take(self, "band", makeBand)
		if band == nil then
			return false
		end
		band.frame.BackgroundColor3 = p.color or WHITE
		place(band.frame, p.at or Vector2.new(0.5, 0.5), p.x or 0, p.y or 0)
		band.frame.Visible = true
		return true
	end, function(u)
		local frame: Frame = band.frame
		local w, h, a
		if u < open then
			local e = Ease.outCubic(u / open)
			w, h, a = lerp(0.2, 1, e), lerp(0.2, 1, e), e
		elseif u < close then
			w, h, a = 1, 1, 1
		else
			local e = (u - close) / (1 - close)
			w, h, a = 1 + 0.08 * e, 1 - e, 1 - e
		end
		frame.Size = UDim2.fromOffset(width * w, math.max(1, height * h))
		frame.BackgroundTransparency = 1 - alpha * a
	end, function()
		if band then
			give(self, "band", band)
		end
	end)
end

-- ------------------------------------------------------------ 도장 글자: 크게 쾅 찍혔다가 살짝 떠오르며 사라지는 글자
local STAMP_WIDTH = 900

local function makeStamp(root: Frame)
	local frame = Ui.frame(root, "Stamp", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(STAMP_WIDTH, 110),
		ZIndex = Z.stamp,
		Visible = false,
	})
	local scale = Ui.make("UIScale", { Parent = frame })
	local label = Ui.label(frame, "Text", "", 60, {
		TextStrokeTransparency = 1,
		ZIndex = Z.stamp,
	})
	local stroke = Ui.make("UIStroke", {
		Color = BLACK,
		Thickness = 4,
		Parent = label,
	})
	local gradient = Ui.make("UIGradient", { Rotation = 90, Parent = label })
	local shadow: any = nil
	if SHADOWS then
		shadow = Instance.new("UIShadow")
		shadow.Name = "Depth"
		shadow.Mode = Enum.ApplyShadowMode.Text
		shadow.Color = BLACK
		shadow.Offset = UDim2.fromOffset(0, 5)
		shadow.BlurRadius = UDim.new(0, 2)
		shadow.Parent = label
	end
	return { frame = frame, scale = scale, label = label, stroke = stroke, gradient = gradient, shadow = shadow }
end

-- p: text, at, x·y, size(글자 크기), color(위 색), color2(아래 색, 없으면 한 색), outline(외곽선 색), tilt(기울기 도),
--    time(전체), delay, from(처음 배율, 기본 2.1), rise(사라지며 떠오르는 픽셀), width(이 너비에 들어가게 글자를 줄임),
--    echo(true 면 잔상: 제 크기에서 from 배까지 커지며 옅게 사라짐. 카운트다운 숫자 뒤)
function Layer.stamp(self: Layer, p: any)
	local stamp: any = nil
	local text: string = p.text or ""
	local at = p.at or Vector2.new(0.5, 0.5)
	local x0, y0 = p.x or 0, p.y or 0
	local wanted = p.size or 60
	local size = Ui.fitAny(text, wanted, math.min(wanted, 20), p.width or STAMP_WIDTH - 40)
	-- 글자 크기(TextSize)는 100 까지라 그보다 크면 UIScale 로 키움
	local base = math.max(size / 100, 1)
	local from = p.from or 2.1
	local rise = p.rise or 16
	local seconds = p.time or 1.2
	local slam = math.min(0.22 / seconds, 0.4) -- 쾅 찍히는 구간
	local out = math.max(1 - 0.32 / seconds, slam + 0.05) -- 이때부터 사라짐
	local tilt = p.tilt or 0
	run(p.delay or 0, seconds, function()
		stamp = take(self, "stamp", makeStamp)
		if stamp == nil then
			return false
		end
		local label: TextLabel, stroke: UIStroke = stamp.label, stamp.stroke
		label.Text = text
		label.TextSize = size / base
		label.TextColor3 = WHITE
		stamp.gradient.Color = ColorSequence.new(p.color or WHITE, p.color2 or p.color or WHITE)
		stroke.Color = p.outline or BLACK
		stroke.Thickness = math.clamp(size / base * 0.07, 2, 5)
		stamp.frame.Rotation = tilt
		stamp.frame.Visible = true
		return true
	end, function(u)
		local frame: Frame, scale: UIScale, label: TextLabel = stamp.frame, stamp.scale, stamp.label
		local stroke: UIStroke, shadow: any = stamp.stroke, stamp.shadow
		local s, a, lift
		if p.echo then
			s = lerp(1, from, Ease.outCubic(u))
			a = 0.5 * (1 - u)
			lift = 0
		elseif u < slam then
			local k = u / slam
			s = lerp(from, 1, Ease.outBack(k))
			a = math.min(1, k * 3)
			lift = 0
		elseif u < out then
			s, a, lift = 1, 1, 0
		else
			local k = (u - out) / (1 - out)
			s = 1 + 0.06 * k
			a = 1 - k
			lift = -rise * Ease.outQuad(k)
		end
		scale.Scale = base * s
		place(frame, at, x0, y0 + lift)
		label.TextTransparency = 1 - a
		-- 잔상은 외곽선·그림자 없이 옅은 글자만 (아래 글자가 지저분해 보이지 않게)
		stroke.Transparency = if p.echo then 1 else 1 - a
		if shadow then
			shadow.Transparency = if p.echo then 1 else 1 - 0.55 * a
		end
	end, function()
		if stamp then
			give(self, "stamp", stamp)
		end
	end)
end

-- ------------------------------------------------------------ 게임 화면 층
Fx.back = nil :: Layer? -- 화면 글자(HUD) 뒤: 번쩍·가장자리 빛·띠·빛줄기
Fx.front = nil :: Layer? -- 화면 글자 앞, 조립·뽑기·상점 창보다는 뒤: 도장 글자·불티·색종이

function Fx.init()
	local _, backRoot = Ui.screen("RoflyFxBack", 8)
	Fx.back = Fx.layer(backRoot, "Layer")
	local _, frontRoot = Ui.screen("RoflyFx", 14)
	Fx.front = Fx.layer(frontRoot, "Layer")
end

return Fx
