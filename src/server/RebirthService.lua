--[[
	RebirthService - "Go Independent Again" prestige reset.

	Requirements and the reset itself are entirely server-side: the client
	button just fires RequestRebirth with no arguments. Reaching max rank is
	verified against the server profile, the wipe happens in
	CloutService.ResetForRebirth, and RebirthCount lives in the same
	persisted profile but is never touched by the wipe — so the permanent
	multiplier (+10% Cash & Clout per rebirth) can't be lost or forged.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CloutService = require(Shared.CloutService)
local Config = require(Shared.Config)
local RankSystem = require(Shared.RankSystem)
local Remotes = require(Shared.Remotes)

local RebirthService = {}

local function onRequestRebirth(player)
	local profile = CloutService.Get(player)
	if not profile then
		return
	end
	-- Server-side gate: only Legends can go independent again.
	if profile.CurrentRank < RankSystem.MaxRank then
		Remotes.Events.Notify:FireClient(player, "Reach " .. RankSystem.GetRankName(RankSystem.MaxRank) .. " before going independent again.")
		return
	end

	local rebirthCount = CloutService.ResetForRebirth(player)
	Remotes.Events.RebirthResult:FireClient(player, {
		RebirthCount = rebirthCount,
		Multiplier = 1 + rebirthCount * Config.Rebirth.MultiplierPerRebirth,
	})
	Remotes.Events.Notify:FireClient(
		player,
		("Back to the underground. Permanent earnings bonus: +%d%%"):format(
			math.floor(rebirthCount * Config.Rebirth.MultiplierPerRebirth * 100 + 0.5)
		)
	)
end

function RebirthService.Init()
	Remotes.Events.RequestRebirth.OnServerEvent:Connect(onRequestRebirth)
end

return RebirthService
