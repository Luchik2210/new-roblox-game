--[[
	DataService - persistence for Rap Empire.

	- Wraps DataStoreService with retry + exponential backoff (2s/4s, max 3
	  attempts).
	- SESSION LOCKING: each profile stores { SessionId, Time }. A server may
	  only load a profile whose lock is free, its own, or stale. This stops
	  the classic dupe/rollback exploit where a player joins two servers and
	  the stale one overwrites the fresh one's save.
	- Autosaves every Config.AutosaveInterval seconds (autosaves also refresh
	  the lock, acting as a heartbeat), saves on leave, and on server
	  shutdown via BindToClose.
	- FAILS CLOSED: if the DataStore can't be reached after retries, the
	  player is kicked with a clear message instead of playing on default
	  data that would later overwrite their real save.
]]

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CloutService = require(Shared.CloutService)
local Config = require(Shared.Config)

local DataService = {}

local STORE_NAME = "RapEmpirePlayerData_v1"
local MAX_ATTEMPTS = 3
-- A lock older than this is considered abandoned (crashed server). Must be
-- comfortably larger than the autosave interval that refreshes live locks.
local LOCK_TIMEOUT = 5 * 60
-- JobId is empty in Studio, so fall back to a GUID there.
local SESSION_ID = game.JobId ~= "" and game.JobId or HttpService:GenerateGUID(false)

local DEFAULT_DATA = {
	Clout = 0,
	Cash = 0,
	CurrentRank = 1,
	Tracks = {},
	RebirthCount = 0,
	Lyricism = 10,
	RedeemedReceipts = {}, -- dev product PurchaseIds already granted (idempotency)
}

-- GetDataStore itself throws on an unpublished place ("You must publish this
-- place to the web to access DataStore"), which would crash the whole server
-- bootstrap before any retry logic runs. pcall it so that failure just leaves
-- `store` nil and flows into the graceful "no DataStore" path below.
local store
do
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(STORE_NAME)
	end)
	if ok then
		store = result
	else
		warn("[DataService] DataStore unavailable at startup: " .. tostring(result))
	end
end

-- Only players in this set ever get saved. A player who never successfully
-- loaded (or is on Studio fallback data) must never overwrite their store.
local loaded = {}

local function deepCopy(source)
	local copy = {}
	for key, value in source do
		copy[key] = type(value) == "table" and deepCopy(value) or value
	end
	return copy
end

-- Fill any keys missing from an old save with current defaults.
local function reconcile(data, template)
	for key, value in template do
		if data[key] == nil then
			data[key] = type(value) == "table" and deepCopy(value) or value
		end
	end
end

local function keyFor(player)
	return "Player_" .. player.UserId
end

-- Runs fn up to MAX_ATTEMPTS times with exponential backoff (2s, 4s).
local function retryAsync(label, fn)
	local backoff = 2
	for attempt = 1, MAX_ATTEMPTS do
		local ok, err = pcall(fn)
		if ok then
			return true
		end
		warn(("[DataService] %s failed (attempt %d/%d): %s"):format(label, attempt, MAX_ATTEMPTS, tostring(err)))
		if attempt < MAX_ATTEMPTS then
			task.wait(backoff)
			backoff *= 2
		end
	end
	return false
end

-- Only these fields persist; runtime-only state (Gamepasses) is rebuilt on
-- each join by ShopService.
local function serialize(profile)
	return {
		Clout = profile.Clout,
		Cash = profile.Cash,
		CurrentRank = profile.CurrentRank,
		Tracks = profile.Tracks,
		RebirthCount = profile.RebirthCount,
		Lyricism = profile.Lyricism,
		RedeemedReceipts = profile.RedeemedReceipts,
	}
end

-- Returns "ok" + data, "locked", or "error".
local function loadData(player)
	-- No DataStore (unpublished place / API access off): skip the retries and
	-- report an error so the caller falls back to in-memory data in Studio.
	if not store then
		return "error"
	end
	local outcome, loadedData
	local ok = retryAsync("load " .. keyFor(player), function()
		store:UpdateAsync(keyFor(player), function(stored)
			stored = stored or deepCopy(DEFAULT_DATA)
			local lock = stored.SessionLock
			-- Another live server still owns this profile: refuse to load.
			if lock and lock.SessionId ~= SESSION_ID and (os.time() - (lock.Time or 0)) < LOCK_TIMEOUT then
				outcome = "locked"
				return nil -- returning nil aborts the write
			end
			stored.SessionLock = { SessionId = SESSION_ID, Time = os.time() }
			outcome = "ok"
			loadedData = stored
			return stored
		end)
	end)
	if not ok then
		return "error"
	end
	return outcome, loadedData
end

local function saveData(player, releaseLock)
	local profile = CloutService.Get(player)
	if not profile or not loaded[player] then
		return false
	end
	local payload = serialize(profile)
	return retryAsync("save " .. keyFor(player), function()
		store:UpdateAsync(keyFor(player), function()
			-- Refresh (or drop) the lock alongside the save so autosaves
			-- double as lock heartbeats.
			payload.SessionLock = if releaseLock then nil else { SessionId = SESSION_ID, Time = os.time() }
			return payload
		end)
	end)
end

local function releaseLockOnly(player)
	retryAsync("unlock " .. keyFor(player), function()
		store:UpdateAsync(keyFor(player), function(stored)
			if stored and stored.SessionLock and stored.SessionLock.SessionId == SESSION_ID then
				stored.SessionLock = nil
			end
			return stored
		end)
	end)
end

local function onPlayerAdded(player)
	local outcome, data = loadData(player)

	-- Player quit while we were retrying: just clean up our lock.
	if not player:IsDescendantOf(Players) then
		if outcome == "ok" then
			releaseLockOnly(player)
		end
		return
	end

	if outcome == "locked" then
		player:Kick(
			"Your save is still open on another server (did you just leave a game?). "
				.. "Please wait a minute and rejoin — your progress is safe."
		)
		return
	elseif outcome == "error" then
		if RunService:IsStudio() then
			-- Studio-only convenience: DataStores are often disabled there
			-- ("Enable Studio Access to API Services" in Game Settings).
			-- Play on throwaway defaults, but NEVER mark as loaded, so this
			-- session can't overwrite the real save.
			warn("[DataService] Studio: DataStore unavailable, using in-memory defaults (progress will NOT save).")
			data = deepCopy(DEFAULT_DATA)
		else
			-- Fail closed on live servers: playing on defaults would later
			-- overwrite the player's real data.
			player:Kick("Roblox data services are having issues right now. Please rejoin in a few minutes — your progress is safe.")
			return
		end
	end

	data.SessionLock = nil -- runtime copy doesn't carry the lock
	reconcile(data, DEFAULT_DATA)
	CloutService.Init(player, data)
	loaded[player] = (outcome == "ok") or nil
	CloutService.PushStats(player)
end

local function onPlayerRemoving(player)
	if loaded[player] then
		saveData(player, true) -- final save releases the session lock
	end
	loaded[player] = nil
	CloutService.Remove(player)
end

function DataService.Init()
	Players.PlayerAdded:Connect(function(player)
		task.spawn(onPlayerAdded, player)
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		task.spawn(onPlayerRemoving, player)
	end)

	-- Autosave loop
	task.spawn(function()
		while true do
			task.wait(Config.AutosaveInterval)
			for _, player in Players:GetPlayers() do
				if loaded[player] then
					task.spawn(saveData, player, false)
				end
			end
		end
	end)

	-- Server shutdown: flush every profile before the process dies.
	game:BindToClose(function()
		local pending = 0
		for _, player in Players:GetPlayers() do
			if loaded[player] then
				pending += 1
				task.spawn(function()
					saveData(player, true)
					pending -= 1
				end)
			end
		end
		local deadline = os.clock() + 25 -- BindToClose hard-caps at 30s
		while pending > 0 and os.clock() < deadline do
			task.wait(0.2)
		end
	end)
end

return DataService
