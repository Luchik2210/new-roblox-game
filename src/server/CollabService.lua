--[[
	CollabService - 2-4 player feature sessions ("collab tracks").

	FLOW:
	1. Host fires CollabInvite with up to 3 target UserIds.
	2. Each target gets an invite prompt; ALL must accept within
	   Config.Collab.InviteTimeout seconds or the whole invite expires.
	3. On full acceptance, every participant plays the studio minigame
	   (StudioService sessions tagged with a collab id).
	4. When everyone submits (or SubmitTimeout passes), all submitters get
	   the SAME track quality (the group average) and an even SPLIT of one
	   boosted pot.

	ANTI-FARM MEASURES:
	- Payout is a single pot divided by participant count — never
	  per-player-stacked, so a collab can't out-earn N solo tracks by much.
	- A per-PAIR cooldown (Config.Collab.PairCooldown) is stamped for every
	  pair in the group when the session starts, so two accounts (e.g. a
	  player and their alt) can't chain-collab for the boosted pot.
	- Invitees are resolved server-side from UserIds to live Player objects;
	  you can't invite yourself, duplicates are collapsed, and only invited
	  players may respond to an invite.
]]

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CloutService = require(Shared.CloutService)
local Config = require(Shared.Config)
local Remotes = require(Shared.Remotes)

local StudioService = require(script.Parent.StudioService)

local CollabService = {}

local invites = {} -- [inviteId] = invite
local inviteByPlayer = {} -- [Player] = inviteId (host or invitee, one at a time)
local collabs = {} -- [collabId] = { Players, Scores, Expected, Done }
local pairCooldowns = {} -- ["minUserId_maxUserId"] = os.clock()

local function pairKey(userIdA, userIdB)
	return math.min(userIdA, userIdB) .. "_" .. math.max(userIdA, userIdB)
end

local function statusToAll(playersList, message)
	for _, member in playersList do
		if member:IsDescendantOf(Players) then
			Remotes.Events.CollabStatus:FireClient(member, message)
		end
	end
end

local function cancelInvite(inviteId, reason)
	local invite = invites[inviteId]
	if not invite then
		return
	end
	invites[inviteId] = nil
	local everyone = { invite.Host }
	for member in invite.Members do
		table.insert(everyone, member)
	end
	for _, member in everyone do
		if inviteByPlayer[member] == inviteId then
			inviteByPlayer[member] = nil
		end
	end
	statusToAll(everyone, reason)
end

local function finalizeCollab(collabId)
	local collab = collabs[collabId]
	if not collab or collab.Done then
		return
	end
	collab.Done = true
	collabs[collabId] = nil

	-- Only players who actually submitted (and are still here) get paid.
	-- No-shows contribute nothing and receive nothing.
	local submitters = {}
	local totalQuality = 0
	for _, member in collab.Players do
		local quality = collab.Scores[member]
		if quality and member:IsDescendantOf(Players) then
			table.insert(submitters, member)
			totalQuality += quality
		end
	end
	if #submitters == 0 then
		return
	end

	-- Everyone shares one quality score (the group average)...
	local quality = totalQuality / #submitters
	-- ...and one boosted pot, SPLIT evenly — not granted per head.
	local cashPot = Config.Studio.BaseCashPerTrack * quality * Config.Collab.PayoutBonus
	local cloutPot = Config.Studio.BaseCloutPerTrack * quality * Config.Collab.PayoutBonus
	local cashShare = math.floor(cashPot / #submitters + 0.5)
	local cloutShare = math.floor(cloutPot / #submitters + 0.5)

	for _, member in submitters do
		local track = CloutService.AddTrack(member, quality, "Collab")
		local cash = cashShare > 0 and CloutService.AwardCash(member, cashShare) or 0
		local clout = cloutShare > 0 and CloutService.AwardClout(member, cloutShare) or 0
		Remotes.Events.RecordingResult:FireClient(member, {
			Quality = quality,
			Cash = cash,
			Clout = clout,
			TrackName = track and track.Name or "Collab",
			IsCollab = true,
		})
	end
end

local function startCollab(invite)
	local participants = { invite.Host }
	for member in invite.Members do
		table.insert(participants, member)
	end

	-- Drop anyone who left between accepting and starting.
	local present = {}
	for _, member in participants do
		if member:IsDescendantOf(Players) then
			table.insert(present, member)
		end
		inviteByPlayer[member] = nil
	end
	if #present < 2 then
		statusToAll(present, "Collab cancelled — not enough artists in the building.")
		return
	end

	-- Stamp the pair cooldown for EVERY pair in the group (anti-farm).
	for i = 1, #present do
		for j = i + 1, #present do
			pairCooldowns[pairKey(present[i].UserId, present[j].UserId)] = os.clock()
		end
	end

	local collabId = HttpService:GenerateGUID(false)
	collabs[collabId] = { Players = present, Scores = {}, Expected = #present, Done = false }

	statusToAll(present, "Everyone's in — booth is live!")
	for _, member in present do
		StudioService.BeginSession(member, collabId)
	end

	-- Safety net: finalize with whoever submitted if someone stalls.
	task.delay(Config.Collab.SubmitTimeout, finalizeCollab, collabId)
end

local function onCollabInvite(player, targetUserIds)
	if type(targetUserIds) ~= "table" or inviteByPlayer[player] then
		return
	end
	if not CloutService.Get(player) then
		return
	end

	-- Resolve to live players, server-side. De-dupe, no self-invites.
	local targets, seen = {}, { [player.UserId] = true }
	for _, userId in targetUserIds do
		if type(userId) == "number" and not seen[userId] then
			seen[userId] = true
			local target = Players:GetPlayerByUserId(userId)
			if target and not inviteByPlayer[target] then
				table.insert(targets, target)
			end
		end
	end
	if #targets == 0 or #targets > Config.Collab.MaxParticipants - 1 then
		Remotes.Events.CollabStatus:FireClient(player, "Couldn't send invites — check your feature list.")
		return
	end

	-- Per-pair cooldown check across the whole group.
	local group = { player }
	for _, target in targets do
		table.insert(group, target)
	end
	for i = 1, #group do
		for j = i + 1, #group do
			local last = pairCooldowns[pairKey(group[i].UserId, group[j].UserId)]
			if last and os.clock() - last < Config.Collab.PairCooldown then
				Remotes.Events.CollabStatus:FireClient(
					player,
					("%s and %s collabed too recently — the fans want something fresh."):format(
						group[i].Name,
						group[j].Name
					)
				)
				return
			end
		end
	end

	local inviteId = HttpService:GenerateGUID(false)
	local invite = {
		Id = inviteId,
		Host = player,
		Members = {}, -- [Player] = "pending" | "accepted"
	}
	for _, target in targets do
		invite.Members[target] = "pending"
		inviteByPlayer[target] = inviteId
	end
	inviteByPlayer[player] = inviteId
	invites[inviteId] = invite

	for _, target in targets do
		Remotes.Events.CollabInvite:FireClient(target, {
			InviteId = inviteId,
			HostName = player.Name,
			Timeout = Config.Collab.InviteTimeout,
		})
	end
	Remotes.Events.CollabStatus:FireClient(player, "Feature invites sent — waiting on replies...")

	task.delay(Config.Collab.InviteTimeout, function()
		if invites[inviteId] then
			cancelInvite(inviteId, "Collab invite expired.")
		end
	end)
end

local function onCollabResponse(player, inviteId, accepted)
	if type(inviteId) ~= "string" then
		return
	end
	local invite = invites[inviteId]
	-- Only players actually named on the invite may respond to it.
	if not invite or invite.Members[player] ~= "pending" then
		return
	end

	if not accepted then
		cancelInvite(inviteId, player.Name .. " passed on the feature.")
		return
	end

	invite.Members[player] = "accepted"
	statusToAll({ invite.Host }, player.Name .. " is in!")

	for _, state in invite.Members do
		if state ~= "accepted" then
			return -- still waiting on someone
		end
	end
	invites[inviteId] = nil
	startCollab(invite)
end

-- StudioService calls back here when a collab participant finishes recording.
local function onMemberScore(collabId, player, quality)
	local collab = collabs[collabId]
	if not collab or collab.Done or collab.Scores[player] then
		return
	end
	collab.Scores[player] = quality

	local count = 0
	for _ in collab.Scores do
		count += 1
	end
	if count >= collab.Expected then
		finalizeCollab(collabId)
	end
end

function CollabService.Init()
	StudioService.SetCollabHandler(onMemberScore)

	Remotes.Events.CollabInvite.OnServerEvent:Connect(onCollabInvite)
	Remotes.Events.CollabResponse.OnServerEvent:Connect(onCollabResponse)

	Players.PlayerRemoving:Connect(function(player)
		local inviteId = inviteByPlayer[player]
		if inviteId and invites[inviteId] then
			cancelInvite(inviteId, player.Name .. " left — collab cancelled.")
		end
		inviteByPlayer[player] = nil
	end)
end

return CollabService
