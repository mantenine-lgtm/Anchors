-- 서버 시작점 (ServerScriptService > Server > Main)
-- ROFLY 데모 1: 월드를 코드로 만들고 판 진행을 시작합니다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))

-- 신호(RemoteEvent)를 먼저 만들어야 다른 모듈이 연결할 수 있음
Net.setupServer()

local Analytics = require(script.Parent.Analytics)
local World = require(script.Parent.World)
local Shop = require(script.Parent.Shop)
local Profile = require(script.Parent.Profile)
local Round = require(script.Parent.Round)
local Lift = require(script.Parent.Lift)
local Hatch = require(script.Parent.Hatch)
local DebugCommands = require(script.Parent.DebugCommands)
local GachaService = require(script.Parent.GachaService)
local RarityHalo = require(script.Parent.RarityHalo)
local Community = require(script.Parent.Community)

World.build()
Analytics.start() -- 분석 이벤트 (Creator Hub 유입 경로·경제 활동): 들어온 사람의 온보딩 첫 단계, 화면 알림(Funnel) 받기
Shop.start() -- 티켓 지갑·구매 처리 (판이 돌기 전에: 들어온 사람의 티켓을 먼저 읽기 시작)
Profile.start() -- 계정 저장: 코인·최고 기록·부품 (들어온 사람의 속성 Coins·BestKm 도 여기서 넣음)
Round.start()
Lift.start() -- 발사탑 엘리베이터 (발사장에 있으면)
Hatch.start() -- 탑승 해치: 참여 확인 동안 열리고, 걸어서 선실에 들어오면 탑승
DebugCommands.init()
GachaService.init()
RarityHalo.start() -- 머리 뒤 희귀도 후광 (부품 그림은 각자 화면의 HaloFx)
Community.start() -- 커뮤니티 가입 보상: 게시판 받기 버튼 → 가입 확인 → 계정마다 한 번 티켓 (Nick 12-11)

print("[ROFLY] 데모 1 서버 시작")
