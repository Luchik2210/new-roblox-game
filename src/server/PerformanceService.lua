--[[
	PerformanceService - server half of the crowd-hype performance minigame.

	FLOW: client picks a venue -> server verifies rank (the real gate; the
	client UI greying out locked venues is purely cosmetic) -> server runs
	the whole hype simulation itself, spawning prompts on its own schedule.
	The client only reports "I hit prompt <id>".

	ANTI-CHEAT:
	- Venue access is enforced here with profile.CurrentRank >= MinRank.
	  (Physical venue areas in the map should additionally be tagged
	  Rank_<n>Plus and checked via RankSystem.CanAccess — see RankSystem.)
	- Prompt ids are issued by the server, each usable exactly once, and
	  only while alive (+ a small latency grace). The client can't invent
	  prompts, replay them, or bank hits.
	- The hype meter, its decay, the running average and the final payout
	  are all computed server-side. Any meter the client renders is just a
	  visual estimate.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CloutService = require(Shared.CloutService)
local Config = require(Shared.Config)
local Remotes = require(Shared.Remotes)

local PerformanceService = {}

local HIT_LATENCY_GRACE = 0.35 -- extra seconds allowed on prompt hits for network delay

local sessions = {} -- [Player] = session
local lastPerformanceAt = {} -- [Player] = os.clock()

local function getVenue(venueId)
	for _, venue in Config.Venues do
		if venue.Id == venueId then
			return venue
		end
	end
	return nil
end

local function finishSession(player, session)
	sessions[player] = nil
	lastPerformanceAt[player] = os.clock()

	local venue = session.Venue
	local result
	if session.Failed then
		-- Crowd walked out: consolation cash only, no Clout.
		local cash = math.floor(venue.BaseCash * 0.1)
		if cash > 0 then
			cash = CloutService.AwardCash(player, cash)
		end
		result = { Success = false, Quality = 0, Cash = cash, Clout = 0, VenueName = venue.Name }
	else
		local avgHype = session.HypeSum / math.max(session.SimTime, 0.1)
		local quality = math.clamp(avgHype / Config.Performance.MaxHype, 0, 1)
		-- Payout scales 30%..100% of base with average hype.
		local cash = math.floor(venue.BaseCash * (0.3 + 0.7 * quality) + 0.5)
		local clout = math.floor(venue.BaseClout * (0.3 + 0.7 * quality) + 0.5)
		if cash > 0 then
			cash = CloutService.AwardCash(player, cash)
		end
		if clout > 0 then
			clout = CloutService.AwardClout(player, clout)
		end
		result = { Success = true, Quality = quality, Cash = cash, Clout = clout, VenueName = venue.Name }
	end
	Remotes.Events.PerformanceResult:FireClient(player, result)
end

local function runSession(player, session)
	local decay = Config.Performance.HypeDecayPerSecond
	local profile = CloutService.Get(player)
	if profile and profile.Gamepasses.AutoHype then
		decay *= 0.75 -- Auto-Hype Assist gamepass perk
	end

	local nextPromptAt = os.clock() + 1
	while sessions[player] == session do
		local dt = task.wait(0.1)
		if not player:IsDescendantOf(Players) then
			sessions[player] = nil
			return
		end
		local now = os.clock()

		session.Hype = math.max(0, session.Hype - decay * dt)
		session.HypeSum += session.Hype * dt
		session.SimTime += dt

		if session.Hype <= 0 then
			session.Failed = true
			break
		end
		if now >= session.EndsAt then
			break
		end

		-- Spawn prompts on a jittered server-side schedule; never so late
		-- that the prompt would outlive the performance.
		if now >= nextPromptAt and now < session.EndsAt - Config.Performance.PromptLifetime then
			local id = session.NextPromptId
			session.NextPromptId += 1
			session.Prompts[id] = { SpawnedAt = now, Hit = false }
			Remotes.Events.PerformancePrompt:FireClient(player, {
				Id = id,
				Lifetime = Config.Performance.PromptLifetime,
			})
			nextPromptAt = now + Config.Performance.PromptInterval * (0.75 + math.random() * 0.5)
		end
	end

	if sessions[player] == session then
		finishSession(player, session)
	end
end

local function onStartPerformance(player, venueId)
	local profile = CloutService.Get(player)
	if not profile or sessions[player] then
		return
	end
	local last = lastPerformanceAt[player]
	if last and os.clock() - last < Config.Performance.Cooldown then
		Remotes.Events.Notify:FireClient(player, "You just got off stage — catch your breath first.")
		return
	end
	local venue = getVenue(venueId) -- whitelist: unknown ids are rejected
	if not venue then
		return
	end
	-- THE real venue gate. Hiding locked venues in the client UI is
	-- cosmetic; an exploiter can fire this remote with any venue id.
	if profile.CurrentRank < venue.MinRank then
		Remotes.Events.Notify:FireClient(player, "Your name isn't big enough for that venue yet.")
		return
	end

	local session = {
		Venue = venue,
		EndsAt = os.clock() + venue.Duration,
		Hype = Config.Performance.StartingHype,
		HypeSum = 0,
		SimTime = 0,
		Prompts = {},
		NextPromptId = 1,
		Failed = false,
	}
	sessions[player] = session

	Remotes.Events.PerformanceSession:FireClient(player, {
		VenueId = venue.Id,
		VenueName = venue.Name,
		Duration = venue.Duration,
		StartingHype = Config.Performance.StartingHype,
		MaxHype = Config.Performance.MaxHype,
		HypeDecayPerSecond = Config.Performance.HypeDecayPerSecond,
		HypePerHit = Config.Performance.HypePerHit,
	})

	task.spawn(runSession, player, session)
end

local function onHypeHit(player, promptId)
	local session = sessions[player]
	if not session or type(promptId) ~= "number" then
		return
	end
	local prompt = session.Prompts[promptId]
	-- Server-issued ids only, single-use, and only while alive.
	if not prompt or prompt.Hit then
		return
	end
	if os.clock() - prompt.SpawnedAt > Config.Performance.PromptLifetime + HIT_LATENCY_GRACE then
		return
	end
	prompt.Hit = true
	session.Hype = math.min(Config.Performance.MaxHype, session.Hype + Config.Performance.HypePerHit)
end

function PerformanceService.Init()
	Remotes.Events.StartPerformance.OnServerEvent:Connect(onStartPerformance)
	Remotes.Events.HypeHit.OnServerEvent:Connect(onHypeHit)

	Players.PlayerRemoving:Connect(function(player)
		sessions[player] = nil
		lastPerformanceAt[player] = nil
	end)
end

return PerformanceService
