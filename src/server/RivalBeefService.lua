--[[
	RivalBeefService - turn-based diss-track battles against NPC rivals.

	Best-of-3 rounds. Each round the player picks a bar category
	(Wordplay / Flow / Delivery); the rival picks one at random. The round
	winner is a weighted random roll of the player's Lyricism stat against
	the rival's, with a rock-paper-scissors style style-matchup bonus
	(Wordplay beats Flow beats Delivery beats Wordplay).

	ANTI-CHEAT: the category string is the ONLY thing the client
	contributes, and it's validated against a whitelist. The dice roll, the
	win tally, the Clout steal/penalty — all server-side. Firing BeefChoice
	with garbage or out of turn is simply ignored.

	NOTE: rival Clout pools are per-server (they reset when the server
	restarts). TODO if you want rivals drained globally across all servers,
	persist rivalClout in its own DataStore / MemoryStore.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CloutService = require(Shared.CloutService)
local Config = require(Shared.Config)
local Remotes = require(Shared.Remotes)

local RivalBeefService = {}

-- Wordplay beats Flow, Flow beats Delivery, Delivery beats Wordplay.
local CATEGORY_BEATS = {
	Wordplay = "Flow",
	Flow = "Delivery",
	Delivery = "Wordplay",
}

local rivalDefs = {} -- [rivalId] = Config entry
local rivalClout = {} -- [rivalId] = live per-server Clout pool
for _, rival in Config.Rivals do
	rivalDefs[rival.Id] = rival
	rivalClout[rival.Id] = rival.Clout
end

local battles = {} -- [Player] = { Rival, Round, PlayerWins, RivalWins }
local cooldowns = {} -- ["userId_rivalId"] = os.clock()

local function cooldownKey(player, rivalId)
	return player.UserId .. "_" .. rivalId
end

local function onStartBeef(player, rivalId)
	local profile = CloutService.Get(player)
	if not profile or battles[player] then
		return
	end
	local rival = type(rivalId) == "string" and rivalDefs[rivalId] or nil
	if not rival then
		return
	end
	local last = cooldowns[cooldownKey(player, rivalId)]
	if last and os.clock() - last < Config.Beef.Cooldown then
		Remotes.Events.Notify:FireClient(player, rival.Name .. " is ignoring you. Come back later.")
		return
	end

	battles[player] = { Rival = rival, Round = 1, PlayerWins = 0, RivalWins = 0 }
	Remotes.Events.BeefRound:FireClient(player, {
		Round = 1,
		RivalName = rival.Name,
		RivalClout = rivalClout[rival.Id],
		PlayerWins = 0,
		RivalWins = 0,
	})
end

local function resolveBattle(player, battle, lastRound)
	battles[player] = nil
	cooldowns[cooldownKey(player, battle.Rival.Id)] = os.clock()

	local won = battle.PlayerWins > battle.RivalWins
	local cloutDelta = 0
	if won then
		-- Steal a cut of the rival's (per-server) Clout pool. The pool
		-- shrinks each time, so farming the same rival has diminishing
		-- returns. NoMultiplier: stolen Clout shouldn't compound with
		-- rebirth bonuses.
		local stolen = math.floor(rivalClout[battle.Rival.Id] * Config.Beef.CloutStealPercent)
		if stolen > 0 then
			rivalClout[battle.Rival.Id] -= stolen
			cloutDelta = CloutService.AwardClout(player, stolen, { NoMultiplier = true })
		end
	else
		cloutDelta = -CloutService.TakeClout(player, Config.Beef.LossCloutPenalty)
	end

	Remotes.Events.BeefResult:FireClient(player, {
		Won = won,
		CloutDelta = cloutDelta,
		RivalName = battle.Rival.Name,
		FinalRound = lastRound,
	})
end

local function onBeefChoice(player, category)
	local battle = battles[player]
	-- Whitelist the one thing the client controls.
	if not battle or type(category) ~= "string" or CATEGORY_BEATS[category] == nil then
		return
	end
	local profile = CloutService.Get(player)
	if not profile then
		battles[player] = nil
		return
	end

	local rivalCategory = Config.Beef.Categories[math.random(#Config.Beef.Categories)]

	local playerWeight = math.max(profile.Lyricism, 1)
	if CATEGORY_BEATS[category] == rivalCategory then
		playerWeight *= 1.25 -- style advantage
	elseif CATEGORY_BEATS[rivalCategory] == category then
		playerWeight *= 0.8 -- style disadvantage
	end
	local rivalWeight = battle.Rival.Lyricism

	local playerWonRound = math.random() < playerWeight / (playerWeight + rivalWeight)
	if playerWonRound then
		battle.PlayerWins += 1
	else
		battle.RivalWins += 1
	end

	local roundInfo = {
		Round = battle.Round,
		PlayerCategory = category,
		RivalCategory = rivalCategory,
		PlayerWonRound = playerWonRound,
		PlayerWins = battle.PlayerWins,
		RivalWins = battle.RivalWins,
		RivalName = battle.Rival.Name,
	}
	battle.Round += 1

	if battle.PlayerWins >= Config.Beef.WinsNeeded or battle.RivalWins >= Config.Beef.WinsNeeded then
		resolveBattle(player, battle, roundInfo)
	else
		roundInfo.NextRound = battle.Round
		Remotes.Events.BeefRound:FireClient(player, roundInfo)
	end
end

function RivalBeefService.Init()
	Remotes.Events.StartBeef.OnServerEvent:Connect(onStartBeef)
	Remotes.Events.BeefChoice.OnServerEvent:Connect(onBeefChoice)

	Players.PlayerRemoving:Connect(function(player)
		battles[player] = nil
	end)
end

return RivalBeefService
