--[[
	ShopService - gamepasses, dev products, and in-game Cash items.

	PURCHASE SECURITY:
	- Dev products are granted ONLY inside MarketplaceService.ProcessReceipt,
	  Roblox's authoritative purchase callback. There is no RemoteEvent a
	  client could fire to claim a product.
	- Receipts are idempotent: granted PurchaseIds are stored in the profile
	  (RedeemedReceipts) so a retried receipt is acknowledged without paying
	  out twice.
	- Gamepass perks come from UserOwnsGamePassAsync, re-verified even after
	  PromptGamePassPurchaseFinished says wasPurchased — the perk flag is
	  never set from anything a client could spoof.
	- Cash items are validated + debited server-side via
	  CloutService.SpendCash (returns false if unaffordable).
	- GetShopInfo is the project's one RemoteFunction: a read-only snapshot
	  for the shop UI. It mutates nothing, so there's nothing to exploit.
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CloutService = require(Shared.CloutService)
local Config = require(Shared.Config)
local Remotes = require(Shared.Remotes)

local ShopService = {}

local MAX_STORED_RECEIPTS = 50

local function ownsGamePass(userId, gamePassId)
	local ok, owns = pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, userId, gamePassId)
	return ok and owns == true
end

-- Populate session-only gamepass flags on join. Ownership is re-checked
-- every join (never persisted) because it can change outside the game.
local function refreshGamepasses(player)
	local profile = CloutService.Get(player)
	if not profile then
		return
	end
	for passKey, pass in Config.Shop.Gamepasses do
		-- Id == 0 means "not created yet" (see Config TODO); skip the check.
		if pass.Id ~= 0 and ownsGamePass(player.UserId, pass.Id) then
			profile.Gamepasses[passKey] = true
		end
	end
end

local function findDevProduct(productId)
	for key, product in Config.Shop.DevProducts do
		if product.Id == productId then
			return key, product
		end
	end
	return nil
end

local function processReceipt(receiptInfo)
	local player = Players:GetPlayerByUserId(receiptInfo.PlayerId)
	local profile = player and CloutService.Get(player)
	if not profile then
		-- Player gone or data not loaded: tell Roblox to retry later. The
		-- receipt will be re-delivered next time they join.
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	-- Idempotency: Roblox may deliver the same receipt more than once.
	for _, purchaseId in profile.RedeemedReceipts do
		if purchaseId == receiptInfo.PurchaseId then
			return Enum.ProductPurchaseDecision.PurchaseGranted
		end
	end

	local key, product = findDevProduct(receiptInfo.ProductId)
	if not product then
		warn("[ShopService] Receipt for unknown ProductId: " .. tostring(receiptInfo.ProductId))
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	-- Robux purchases grant FLAT amounts (NoMultiplier): what you paid for
	-- is what you get, regardless of rebirth/gamepass multipliers.
	if product.Cash then
		CloutService.AwardCash(player, product.Cash, { NoMultiplier = true })
	end
	if product.Clout then
		CloutService.AwardClout(player, product.Clout, { NoMultiplier = true })
	end

	table.insert(profile.RedeemedReceipts, receiptInfo.PurchaseId)
	while #profile.RedeemedReceipts > MAX_STORED_RECEIPTS do
		table.remove(profile.RedeemedReceipts, 1)
	end

	Remotes.Events.Notify:FireClient(player, ("Purchased: %s!"):format(product.Name))
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

local function onGamePassPurchaseFinished(player, gamePassId, wasPurchased)
	if not wasPurchased then
		return
	end
	local profile = CloutService.Get(player)
	if not profile then
		return
	end
	for passKey, pass in Config.Shop.Gamepasses do
		if pass.Id == gamePassId then
			-- Re-verify with Roblox before enabling the perk; the purchase
			-- prompt result alone is not proof of ownership.
			if ownsGamePass(player.UserId, gamePassId) then
				profile.Gamepasses[passKey] = true
				Remotes.Events.Notify:FireClient(player, ("Unlocked: %s!"):format(pass.Name))
			end
			return
		end
	end
end

local function onPurchaseCashItem(player, itemKey)
	if type(itemKey) ~= "string" then
		return
	end
	-- Whitelist lookup: the client sends a key, never a price or an effect.
	local item = Config.Shop.CashItems[itemKey]
	local profile = CloutService.Get(player)
	if not item or not profile then
		return
	end
	if not CloutService.SpendCash(player, item.Cost) then
		Remotes.Events.Notify:FireClient(player, "Not enough Cash for " .. item.Name .. ".")
		return
	end
	if item.LyricismGain then
		profile.Lyricism += item.LyricismGain
	end
	CloutService.PushStats(player)
	Remotes.Events.Notify:FireClient(player, ("Bought %s!"):format(item.Name))
end

function ShopService.Init()
	MarketplaceService.ProcessReceipt = processReceipt
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(onGamePassPurchaseFinished)
	Remotes.Events.PurchaseCashItem.OnServerEvent:Connect(onPurchaseCashItem)

	-- Read-only snapshot for the shop UI (the one sanctioned RemoteFunction).
	Remotes.Functions.GetShopInfo.OnServerInvoke = function(player)
		local profile = CloutService.Get(player)
		if not profile then
			return nil
		end
		return {
			Cash = profile.Cash,
			Gamepasses = profile.Gamepasses,
		}
	end

	local function onPlayerAdded(player)
		-- Wait briefly for DataService to finish loading the profile.
		task.spawn(function()
			for _ = 1, 30 do
				if CloutService.Get(player) then
					refreshGamepasses(player)
					return
				end
				task.wait(1)
			end
		end)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
end

return ShopService
