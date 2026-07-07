--[[
	CloutService - authoritative per-player progression state.

	Tracks per player: Clout, Cash, CurrentRank, Tracks released,
	RebirthCount, Lyricism (beef skill), plus session-only gamepass flags.

	SECURITY MODEL:
	- This ModuleScript lives in ReplicatedStorage so the client can share
	  balance helpers (multiplier math etc.), but every MUTATING function is
	  guarded with RunService:IsServer(). On the client, the profiles table
	  is simply always empty — real state never leaves the server except via
	  the StatsChanged snapshot.
	- The client NEVER submits amounts. Server systems compute rewards
	  themselves and call AwardClout/AwardCash with server-derived numbers.
	- Amounts are validated (type / NaN / positive / hard cap) as defense in
	  depth, so a bug in one system can't silently mint absurd currency.
]]

local RunService = game:GetService("RunService")

local Config = require(script.Parent.Config)
local RankSystem = require(script.Parent.RankSystem)
local Remotes = require(script.Parent.Remotes)

local CloutService = {}

-- Hard ceiling on any single award. Nothing legitimate grants more than
-- this at once; anything bigger is a bug or an exploit attempt and gets
-- rejected loudly.
local MAX_SINGLE_AWARD = 250000

local profiles = {} -- [Player] = profile table

local function assertServer(fnName)
	if not RunService:IsServer() then
		error(("CloutService.%s may only be called on the server"):format(fnName), 3)
	end
end

local function isValidAmount(amount)
	return type(amount) == "number"
		and amount == amount -- rejects NaN
		and amount > 0
		and amount < math.huge
		and amount <= MAX_SINGLE_AWARD
end

-- Rank only ever goes up; losing Clout in a beef never demotes you.
local function checkRankUp(player, profile)
	while profile.CurrentRank < RankSystem.MaxRank
		and profile.Clout >= Config.Ranks[profile.CurrentRank + 1].CloutRequired do
		profile.CurrentRank += 1
		Remotes.Events.RankUp:FireClient(player, {
			Rank = profile.CurrentRank,
			RankName = RankSystem.GetRankName(profile.CurrentRank),
		})
	end
end

--------------------------------------------------------------------------
-- Lifecycle (called by DataService)
--------------------------------------------------------------------------

function CloutService.Init(player, data)
	assertServer("Init")
	data.Gamepasses = data.Gamepasses or {} -- session-only, set by ShopService
	profiles[player] = data
end

function CloutService.Get(player)
	return profiles[player]
end

function CloutService.Remove(player)
	assertServer("Remove")
	profiles[player] = nil
end

--------------------------------------------------------------------------
-- Multipliers
--------------------------------------------------------------------------

function CloutService.GetCloutMultiplier(profile)
	return 1 + profile.RebirthCount * Config.Rebirth.MultiplierPerRebirth
end

function CloutService.GetCashMultiplier(profile)
	local mult = 1 + profile.RebirthCount * Config.Rebirth.MultiplierPerRebirth
	if profile.Gamepasses and profile.Gamepasses.DoubleCash then
		mult *= 2
	end
	return mult
end

--------------------------------------------------------------------------
-- Awards / spending (server only)
--------------------------------------------------------------------------

-- opts.NoMultiplier: grant the flat amount (used for Robux product grants
-- and Clout stolen in beefs, which shouldn't compound with rebirths).
function CloutService.AwardClout(player, amount, opts)
	assertServer("AwardClout")
	local profile = profiles[player]
	if not profile then
		return 0
	end
	if not isValidAmount(amount) then
		warn(("[CloutService] Rejected invalid Clout award for %s: %s"):format(player.Name, tostring(amount)))
		return 0
	end
	if not (opts and opts.NoMultiplier) then
		amount *= CloutService.GetCloutMultiplier(profile)
	end
	amount = math.floor(amount + 0.5)
	profile.Clout += amount
	checkRankUp(player, profile)
	CloutService.PushStats(player)
	return amount
end

function CloutService.AwardCash(player, amount, opts)
	assertServer("AwardCash")
	local profile = profiles[player]
	if not profile then
		return 0
	end
	if not isValidAmount(amount) then
		warn(("[CloutService] Rejected invalid Cash award for %s: %s"):format(player.Name, tostring(amount)))
		return 0
	end
	if not (opts and opts.NoMultiplier) then
		amount *= CloutService.GetCashMultiplier(profile)
	end
	amount = math.floor(amount + 0.5)
	profile.Cash += amount
	CloutService.PushStats(player)
	return amount
end

-- Beef losses etc. Floors at 0, never demotes rank.
function CloutService.TakeClout(player, amount)
	assertServer("TakeClout")
	local profile = profiles[player]
	if not profile or not isValidAmount(amount) then
		return 0
	end
	local taken = math.min(profile.Clout, math.floor(amount + 0.5))
	profile.Clout -= taken
	CloutService.PushStats(player)
	return taken
end

-- Returns true only if the player could afford it. All shop purchases go
-- through here so Cash can never go negative.
function CloutService.SpendCash(player, amount)
	assertServer("SpendCash")
	local profile = profiles[player]
	if not profile or not isValidAmount(amount) then
		return false
	end
	amount = math.floor(amount + 0.5)
	if profile.Cash < amount then
		return false
	end
	profile.Cash -= amount
	CloutService.PushStats(player)
	return true
end

--------------------------------------------------------------------------
-- Tracks / rebirth
--------------------------------------------------------------------------

function CloutService.AddTrack(player, quality, label)
	assertServer("AddTrack")
	local profile = profiles[player]
	if not profile then
		return nil
	end
	local track = {
		Name = ("%s #%d"):format(label or "Track", #profile.Tracks + 1),
		Quality = math.floor(math.clamp(quality, 0, 1) * 100),
		CreatedAt = os.time(),
	}
	table.insert(profile.Tracks, track)
	-- Keep the persisted discography bounded (DataStore entry size).
	while #profile.Tracks > 50 do
		table.remove(profile.Tracks, 1)
	end
	-- Recording makes you a better writer: Lyricism feeds the beef system.
	profile.Lyricism += 1
	CloutService.PushStats(player)
	return track
end

-- "Go Independent Again": wipes progression, keeps RebirthCount (and
-- Lyricism — skill survives the reset). RebirthService gates who may call.
function CloutService.ResetForRebirth(player)
	assertServer("ResetForRebirth")
	local profile = profiles[player]
	if not profile then
		return nil
	end
	profile.Clout = 0
	profile.Cash = 0
	profile.CurrentRank = 1
	profile.Tracks = {}
	profile.RebirthCount += 1
	CloutService.PushStats(player)
	return profile.RebirthCount
end

--------------------------------------------------------------------------
-- Replication
--------------------------------------------------------------------------

function CloutService.PushStats(player)
	assertServer("PushStats")
	local profile = profiles[player]
	if not profile then
		return
	end
	Remotes.Events.StatsChanged:FireClient(player, {
		Clout = profile.Clout,
		Cash = profile.Cash,
		Rank = profile.CurrentRank,
		RankName = RankSystem.GetRankName(profile.CurrentRank),
		NextRankClout = RankSystem.GetNextThreshold(profile.CurrentRank),
		RebirthCount = profile.RebirthCount,
		Lyricism = profile.Lyricism,
		TrackCount = #profile.Tracks,
	})
end

return CloutService
