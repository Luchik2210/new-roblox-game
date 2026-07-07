--[[
	Main - server bootstrap. Initializes every system in dependency order.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")

-- Require Remotes FIRST: this creates every RemoteEvent/RemoteFunction so
-- clients (and other services) never race against their existence.
require(Shared.Remotes)

local DataService = require(script.Parent.DataService)
local StudioService = require(script.Parent.StudioService)
local PerformanceService = require(script.Parent.PerformanceService)
local RivalBeefService = require(script.Parent.RivalBeefService)
local CollabService = require(script.Parent.CollabService)
local ShopService = require(script.Parent.ShopService)
local RebirthService = require(script.Parent.RebirthService)

DataService.Init() -- loads profiles; everything else assumes profiles exist
StudioService.Init()
PerformanceService.Init()
RivalBeefService.Init()
CollabService.Init() -- registers its collab handler with StudioService
ShopService.Init()
RebirthService.Init()

print("[RapEmpire] Server systems initialized")
