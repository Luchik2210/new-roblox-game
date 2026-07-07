--[[
	ShopUI - placeholder shop menu.

	- Gamepasses / dev products: the client only PROMPTS the Roblox purchase
	  dialog. Granting happens server-side in ShopService (ProcessReceipt /
	  ownership checks) — clicking here can never award anything by itself.
	- Cash items: fires PurchaseCashItem with an item KEY; price and effect
	  are looked up and debited on the server.
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")

local ShopUI = {}

local appRef
local panel, content, cashLabel

local function addSection(title, order)
	appRef.UIKit.new("TextLabel", {
		Text = "— " .. title .. " —",
		Size = UDim2.new(1, 0, 0, 22),
		LayoutOrder = order,
		TextColor3 = appRef.UIKit.Colors.TextDim,
	}, content)
end

local function addButton(text, order, onClick)
	local button = appRef.UIKit.new("TextButton", {
		Text = text,
		Size = UDim2.new(1, 0, 0, 30),
		LayoutOrder = order,
	}, content)
	button.MouseButton1Click:Connect(onClick)
	return button
end

function ShopUI.Open()
	appRef.CloseAllPanels()
	panel.Visible = true

	-- One-off read-only query (the project's single RemoteFunction use).
	task.spawn(function()
		local ok, info = pcall(function()
			return appRef.Remotes.Functions.GetShopInfo:InvokeServer()
		end)
		if ok and info and panel.Visible then
			cashLabel.Text = ("Your Cash: $%d"):format(info.Cash)
			for _, child in content:GetChildren() do
				if child:IsA("TextButton") and child:GetAttribute("PassKey") then
					local owned = info.Gamepasses[child:GetAttribute("PassKey")]
					if owned then
						child.Text = child:GetAttribute("BaseText") .. "  [OWNED]"
					end
				end
			end
		end
	end)
end

function ShopUI.Init(app)
	appRef = app
	local UIKit = app.UIKit
	local gui = UIKit.screenGui("ShopUI")
	local Shop = app.Config.Shop

	panel, content = UIKit.panel(gui, "Shop", UDim2.fromOffset(420, 430))
	app.RegisterPanel(panel)
	UIKit.listLayout(content, 4)

	cashLabel = UIKit.new("TextLabel", {
		Text = "Your Cash: ...",
		Size = UDim2.new(1, 0, 0, 22),
		LayoutOrder = 2,
	}, content)

	local order = 10
	addSection("Gamepasses", order)
	for passKey, pass in Shop.Gamepasses do
		order += 1
		local text = ("%s — %s"):format(pass.Name, pass.Description)
		local button = addButton(text, order, function()
			if pass.Id == 0 then
				app.HUD.Toast("TODO: create this gamepass on the website and set its Id in Config.Shop.")
				return
			end
			MarketplaceService:PromptGamePassPurchase(Players.LocalPlayer, pass.Id)
		end)
		button:SetAttribute("PassKey", passKey)
		button:SetAttribute("BaseText", text)
	end

	order += 10
	addSection("Boosts (Robux)", order)
	for _, product in Shop.DevProducts do
		order += 1
		addButton(
			("%s — %s"):format(product.Name, product.Cash and ("+$" .. product.Cash) or ("+" .. product.Clout .. " Clout")),
			order,
			function()
				if product.Id == 0 then
					app.HUD.Toast("TODO: create this dev product on the website and set its Id in Config.Shop.")
					return
				end
				MarketplaceService:PromptProductPurchase(Players.LocalPlayer, product.Id)
			end
		)
	end

	order += 10
	addSection("Upgrades (Cash)", order)
	for itemKey, item in Shop.CashItems do
		order += 1
		addButton(("%s ($%d) — %s"):format(item.Name, item.Cost, item.Description), order, function()
			app.Remotes.Events.PurchaseCashItem:FireServer(itemKey)
		end)
	end
end

return ShopUI
