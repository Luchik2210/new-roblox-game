--[[
	Remotes - single source of truth for every RemoteEvent/RemoteFunction.

	The server creates all remotes when this module is first required (Main
	server script requires it before anything else); the client waits for
	them. Using one registry avoids typo'd WaitForChild strings all over the
	codebase.

	Convention (per game design):
	- RemoteEvents for client -> server triggers and server -> client UI pushes
	- RemoteFunctions ONLY for one-off read-only queries (see GetShopInfo)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local EVENT_NAMES = {
	-- HUD / general
	"StatsChanged", -- S->C: full stats snapshot
	"RankUp", -- S->C: rank promotion popup
	"Notify", -- S->C: toast messages

	-- Studio minigame
	"StartRecording", -- C->S: request a session
	"RecordingSession", -- S->C: server-generated beat schedule
	"SubmitRecording", -- C->S: raw press timestamps ONLY
	"RecordingResult", -- S->C: server-computed score + payout

	-- Performance / crowd hype
	"StartPerformance", -- C->S: venue choice
	"PerformanceSession", -- S->C: session started
	"PerformancePrompt", -- S->C: a hype prompt appeared
	"HypeHit", -- C->S: player hit prompt <id>
	"PerformanceResult", -- S->C: server-computed payout

	-- Rival beef
	"StartBeef", -- C->S: pick a rival
	"BeefRound", -- S->C: round state / last round outcome
	"BeefChoice", -- C->S: bar category choice
	"BeefResult", -- S->C: final outcome

	-- Collabs
	"CollabInvite", -- C->S: invite user ids | S->C: incoming invite
	"CollabResponse", -- C->S: accept/decline
	"CollabStatus", -- S->C: progress messages

	-- Shop / rebirth
	"PurchaseCashItem", -- C->S: buy an in-game-Cash item
	"RequestRebirth", -- C->S
	"RebirthResult", -- S->C
}

local FUNCTION_NAMES = {
	"GetShopInfo", -- one-off read-only shop snapshot (cash + owned passes)
}

local Remotes = {
	Events = {},
	Functions = {},
}

if RunService:IsServer() then
	local folder = Instance.new("Folder")
	folder.Name = "Remotes"

	for _, name in EVENT_NAMES do
		local remote = Instance.new("RemoteEvent")
		remote.Name = name
		remote.Parent = folder
		Remotes.Events[name] = remote
	end
	for _, name in FUNCTION_NAMES do
		local remote = Instance.new("RemoteFunction")
		remote.Name = name
		remote.Parent = folder
		Remotes.Functions[name] = remote
	end

	folder.Parent = ReplicatedStorage
else
	local folder = ReplicatedStorage:WaitForChild("Remotes")
	for _, name in EVENT_NAMES do
		Remotes.Events[name] = folder:WaitForChild(name)
	end
	for _, name in FUNCTION_NAMES do
		Remotes.Functions[name] = folder:WaitForChild(name)
	end
end

return Remotes
