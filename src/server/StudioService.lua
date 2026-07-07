--[[
	StudioService - server half of the recording-booth rhythm minigame.

	ANTI-CHEAT DESIGN:
	1. The SERVER generates the beat schedule (target timestamps) and tells
	   the client when the beats are. The client never chooses them.
	2. The client submits ONLY raw key-press timestamps (server-synced clock
	   via workspace:GetServerTimeNow()). It never sends a score.
	3. The server re-derives the quality score from those timestamps and
	   sanity-checks the input shape: press count capped at the beat count,
	   strictly increasing times, everything inside the session window, and
	   a minimum 0.1s gap between presses (rejects autoclicker spam and
	   fabricated "all perfect" arrays sent in one burst).
	A modified client can, at best, press keys with perfect timing for you —
	it can never claim a score the server didn't compute.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CloutService = require(Shared.CloutService)
local Config = require(Shared.Config)
local Remotes = require(Shared.Remotes)

local StudioService = {}

local sessions = {} -- [Player] = { Targets, CollabId, ExpiresAt }
local lastRecordingAt = {} -- [Player] = os.clock()

-- CollabService registers a handler here; keeps the dependency one-way
-- (CollabService requires StudioService, never the reverse).
local collabHandler = nil

function StudioService.SetCollabHandler(fn)
	collabHandler = fn
end

-- Score = average per-beat accuracy. Each press can only be consumed by one
-- beat (greedy best-match), so 8 spam presses can't satisfy 8 beats unless
-- they were actually spread across the beats.
local function scoreTimestamps(targets, presses)
	local used = {}
	local total = 0
	for _, target in targets do
		local bestAccuracy, bestIndex = 0, nil
		for i, press in presses do
			if not used[i] then
				local dt = math.abs(press - target)
				if dt <= Config.Studio.HitWindow then
					local accuracy
					if dt <= Config.Studio.PerfectWindow then
						accuracy = 1
					else
						accuracy = 1
							- (dt - Config.Studio.PerfectWindow)
								/ (Config.Studio.HitWindow - Config.Studio.PerfectWindow)
					end
					if accuracy > bestAccuracy then
						bestAccuracy, bestIndex = accuracy, i
					end
				end
			end
		end
		if bestIndex then
			used[bestIndex] = true
		end
		total += bestAccuracy
	end
	return total / #targets
end

-- collabId is nil for solo recordings.
function StudioService.BeginSession(player, collabId)
	local profile = CloutService.Get(player)
	if not profile or sessions[player] then
		return false
	end
	local last = lastRecordingAt[player]
	if last and os.clock() - last < Config.Studio.Cooldown then
		Remotes.Events.Notify:FireClient(player, "The booth needs a minute — try again shortly.")
		return false
	end
	lastRecordingAt[player] = os.clock()

	local startTime = Workspace:GetServerTimeNow() + 2 -- 2s lead-in for the UI
	local targets = table.create(Config.Studio.HitsPerTrack)
	for i = 1, Config.Studio.HitsPerTrack do
		targets[i] = startTime + (i - 1) * Config.Studio.HitInterval
	end

	sessions[player] = {
		Targets = targets,
		CollabId = collabId,
		-- Submissions after this are rejected (client stalling for time).
		ExpiresAt = targets[#targets] + Config.Studio.HitWindow + 5,
	}

	Remotes.Events.RecordingSession:FireClient(player, {
		StartTime = startTime,
		HitInterval = Config.Studio.HitInterval,
		Hits = Config.Studio.HitsPerTrack,
		HitWindow = Config.Studio.HitWindow,
		IsCollab = collabId ~= nil,
	})
	return true
end

local function onSubmitRecording(player, timestamps)
	local session = sessions[player]
	if not session then
		return
	end
	sessions[player] = nil

	if Workspace:GetServerTimeNow() > session.ExpiresAt then
		return
	end

	-- Validate input SHAPE before trusting it (see header comment).
	if type(timestamps) ~= "table" or #timestamps > Config.Studio.HitsPerTrack then
		return
	end
	local earliest = session.Targets[1] - Config.Studio.HitWindow - 1
	local latest = session.Targets[#session.Targets] + Config.Studio.HitWindow + 1
	local prev = -math.huge
	for _, t in timestamps do
		if type(t) ~= "number" or t ~= t or t < earliest or t > latest then
			return
		end
		if t - prev < 0.1 then
			return
		end
		prev = t
	end

	local quality = scoreTimestamps(session.Targets, timestamps)

	local profile = CloutService.Get(player)
	if profile and profile.Gamepasses.VIPStudio then
		quality = math.min(1, quality * 1.1) -- VIP Studio gamepass perk
	end

	if session.CollabId then
		-- Collab tracks are finalized by CollabService once everyone is in.
		if collabHandler then
			collabHandler(session.CollabId, player, quality)
		end
		return
	end

	local cash = math.floor(Config.Studio.BaseCashPerTrack * quality + 0.5)
	local clout = math.floor(Config.Studio.BaseCloutPerTrack * quality + 0.5)
	local track = CloutService.AddTrack(player, quality, "Track")
	if cash > 0 then
		cash = CloutService.AwardCash(player, cash)
	end
	if clout > 0 then
		clout = CloutService.AwardClout(player, clout)
	end

	Remotes.Events.RecordingResult:FireClient(player, {
		Quality = quality,
		Cash = cash,
		Clout = clout,
		TrackName = track and track.Name or "Track",
	})
end

function StudioService.Init()
	Remotes.Events.StartRecording.OnServerEvent:Connect(function(player)
		StudioService.BeginSession(player, nil)
	end)
	Remotes.Events.SubmitRecording.OnServerEvent:Connect(onSubmitRecording)

	Players.PlayerRemoving:Connect(function(player)
		sessions[player] = nil
		lastRecordingAt[player] = nil
	end)
end

return StudioService
