--[[
	RankSystem - rank lookups plus CollectionService-tag access checks.

	Gating physical areas: in Studio, tag any venue door/area/model with
	"Rank_<n>Plus" (e.g. "Rank_3Plus" = Regional Known or higher). Server code
	then calls RankSystem.CanAccess(playerRank, instance) instead of
	hardcoding venue-by-venue logic. Add new gated areas by tagging them —
	no code changes needed.
]]

local CollectionService = game:GetService("CollectionService")

local Config = require(script.Parent.Config)

local RankSystem = {}

RankSystem.MaxRank = #Config.Ranks

local TAG_PATTERN = "^Rank_(%d+)Plus$"

function RankSystem.GetRankName(rankIndex)
	local rank = Config.Ranks[rankIndex]
	return rank and rank.Name or "Unknown"
end

-- Highest rank index whose threshold is met by the given Clout.
function RankSystem.GetRankForClout(clout)
	local result = 1
	for index, rank in Config.Ranks do
		if clout >= rank.CloutRequired then
			result = index
		else
			break
		end
	end
	return result
end

-- Clout needed for the next rank, or nil at max rank.
function RankSystem.GetNextThreshold(rankIndex)
	local nextRank = Config.Ranks[rankIndex + 1]
	return nextRank and nextRank.CloutRequired or nil
end

-- Reads Rank_<n>Plus tags off an instance; returns the highest requirement
-- found, or nil if the instance is untagged (= unrestricted).
function RankSystem.GetRequiredRank(instance)
	local highest = nil
	for _, tag in CollectionService:GetTags(instance) do
		local n = tag:match(TAG_PATTERN)
		if n then
			n = tonumber(n)
			if not highest or n > highest then
				highest = n
			end
		end
	end
	return highest
end

-- The single access check the server should use for any tagged venue/area.
function RankSystem.CanAccess(playerRank, instance)
	local required = RankSystem.GetRequiredRank(instance)
	return required == nil or playerRank >= required
end

-- All instances gated at exactly Rank_<rankIndex>Plus (e.g. to unlock doors
-- visually when a player ranks up).
function RankSystem.GetTaggedInstances(rankIndex)
	return CollectionService:GetTagged(("Rank_%dPlus"):format(rankIndex))
end

return RankSystem
