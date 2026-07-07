--[[
	Config - central balance/tuning table for Rap Empire.
	Every system reads its numbers from here, so game balance lives in one
	file instead of being scattered across services.
]]

local Config = {}

-- Career ranks, in order. CloutRequired is the (current) Clout needed to
-- promote INTO that rank. Rank never demotes once earned.
Config.Ranks = {
	{ Name = "SoundCloud Nobody", CloutRequired = 0 },
	{ Name = "Local Buzz", CloutRequired = 100 },
	{ Name = "Regional Known", CloutRequired = 500 },
	{ Name = "Viral Moment", CloutRequired = 2000 },
	{ Name = "Signed Artist", CloutRequired = 8000 },
	{ Name = "Platinum", CloutRequired = 25000 },
	{ Name = "Mainstream Icon", CloutRequired = 75000 },
	{ Name = "Legend", CloutRequired = 200000 },
}

-- Studio (recording) minigame
Config.Studio = {
	HitsPerTrack = 8, -- number of beats the player must hit per track
	HitInterval = 1.5, -- seconds between beats
	HitWindow = 0.35, -- +/- seconds around a beat that counts at all
	PerfectWindow = 0.08, -- +/- seconds that counts as 100% accuracy
	BaseCashPerTrack = 50,
	BaseCloutPerTrack = 10,
	Cooldown = 5, -- seconds between recording sessions per player
}

-- Performance venues. MinRank indexes into Config.Ranks (server-enforced).
Config.Venues = {
	{ Id = "OpenMic", Name = "Open Mic Night", MinRank = 1, Duration = 20, BaseCash = 40, BaseClout = 15 },
	{ Id = "Club", Name = "Underground Club", MinRank = 2, Duration = 25, BaseCash = 120, BaseClout = 45 },
	{ Id = "Theater", Name = "City Theater", MinRank = 3, Duration = 30, BaseCash = 350, BaseClout = 130 },
	{ Id = "FestSlot", Name = "Festival Side Stage", MinRank = 4, Duration = 35, BaseCash = 900, BaseClout = 320 },
	{ Id = "Arena", Name = "Arena Headliner", MinRank = 6, Duration = 40, BaseCash = 2500, BaseClout = 900 },
	{ Id = "Stadium", Name = "Stadium World Tour", MinRank = 7, Duration = 45, BaseCash = 7000, BaseClout = 2400 },
}

-- Crowd hype minigame
Config.Performance = {
	PromptInterval = 2.0, -- average seconds between hype prompts
	PromptLifetime = 1.2, -- seconds a prompt stays hittable
	HypePerHit = 18,
	HypeDecayPerSecond = 8,
	StartingHype = 60,
	MaxHype = 100,
	Cooldown = 10, -- seconds between performances per player
}

-- NPC rivals for the beef system
Config.Rivals = {
	{ Id = "MCStatic", Name = "MC Static", Clout = 800, Lyricism = 12 },
	{ Id = "LilVenom", Name = "Lil Venom", Clout = 5000, Lyricism = 25 },
	{ Id = "QueenCipher", Name = "Queen Cipher", Clout = 30000, Lyricism = 45 },
	{ Id = "GhostwriterX", Name = "Ghostwriter X", Clout = 120000, Lyricism = 70 },
}

Config.Beef = {
	Categories = { "Wordplay", "Flow", "Delivery" },
	WinsNeeded = 2, -- best-of-3 rounds
	CloutStealPercent = 0.05, -- share of the rival's Clout stolen on a win
	LossCloutPenalty = 25, -- flat Clout lost on a defeat
	Cooldown = 60, -- seconds before rematching the same rival
}

Config.Collab = {
	MaxParticipants = 4, -- host + up to 3 invitees
	InviteTimeout = 30, -- seconds to accept before the invite expires
	SubmitTimeout = 60, -- seconds to finish the minigame before finalizing
	PairCooldown = 600, -- seconds before the same two players can collab again
	PayoutBonus = 1.25, -- pot multiplier (pot is then SPLIT, never stacked)
}

Config.Rebirth = {
	MultiplierPerRebirth = 0.10, -- +10% Cash & Clout gain per rebirth, additive
}

Config.Shop = {
	-- TODO: replace Id = 0 with real gamepass/product ids once created on the
	-- Roblox website. ShopService skips ownership checks while Id == 0.
	Gamepasses = {
		DoubleCash = { Id = 0, Name = "2x Cash", Description = "Double all Cash earnings, forever." },
		AutoHype = { Id = 0, Name = "Auto-Hype Assist", Description = "Crowd hype drains 25% slower." },
		VIPStudio = { Id = 0, Name = "VIP Studio", Description = "+10% track quality in the booth." },
	},
	DevProducts = {
		CashSmall = { Id = 0, Name = "Cash Stack", Cash = 500 },
		CashLarge = { Id = 0, Name = "Cash Vault", Cash = 5000 },
		CloutBoost = { Id = 0, Name = "PR Campaign", Clout = 250 },
	},
	-- In-game Cash purchases (no Robux involved)
	CashItems = {
		LyricismLesson = { Name = "Writing Session", Cost = 250, LyricismGain = 5, Description = "+5 Lyricism for rap beefs." },
	},
}

Config.AutosaveInterval = 120 -- seconds between autosaves

return Config
