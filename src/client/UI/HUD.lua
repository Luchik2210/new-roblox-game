--[[
	HUD - main heads-up display: Cash / Clout / Rank / Rebirths, the menu
	buttons that open every other screen, and the shared toast line.
	Purely presentational: everything shown comes from server StatsChanged
	pushes; nothing here grants or computes rewards.
]]

local HUD = {}

local statLabels = {}
local toastLabel = nil
local toastToken = 0

function HUD.Toast(message)
	if not toastLabel then
		return
	end
	toastToken += 1
	local token = toastToken
	toastLabel.Text = tostring(message)
	toastLabel.Visible = true
	task.delay(3.5, function()
		if toastToken == token then
			toastLabel.Visible = false
		end
	end)
end

function HUD.Init(app)
	local UIKit = app.UIKit
	local gui = UIKit.screenGui("RapEmpireHUD")

	-- Stats block (top-left) -------------------------------------------
	local stats = UIKit.new("Frame", {
		Size = UDim2.fromOffset(210, 118),
		Position = UDim2.fromOffset(10, 10),
		BackgroundColor3 = UIKit.Colors.Background,
		BackgroundTransparency = 0.25,
	}, gui)
	UIKit.listLayout(stats, 2)
	for order, key in { "Cash", "Clout", "Rank", "Rebirths", "Lyricism" } do
		statLabels[key] = UIKit.new("TextLabel", {
			Text = key .. ": ...",
			Size = UDim2.new(1, -12, 0, 20),
			Position = UDim2.fromOffset(6, 0),
			TextXAlignment = Enum.TextXAlignment.Left,
			LayoutOrder = order,
		}, stats)
	end

	-- Menu buttons (left edge) ------------------------------------------
	local menu = UIKit.new("Frame", {
		Size = UDim2.fromOffset(150, 240),
		Position = UDim2.fromOffset(10, 140),
		BackgroundTransparency = 1,
	}, gui)
	UIKit.listLayout(menu, 6)

	local buttons = {
		{ "Record Track", function() app.StudioUI.Open() end },
		{ "Perform", function() app.PerformanceUI.Open() end },
		{ "Rival Beef", function() app.BeefUI.Open() end },
		{ "Collab", function() app.CollabUI.Open() end },
		{ "Shop", function() app.ShopUI.Open() end },
		{ "Go Independent", function() app.Remotes.Events.RequestRebirth:FireServer() end },
	}
	for order, entry in buttons do
		local button = UIKit.new("TextButton", {
			Text = entry[1],
			Size = UDim2.new(1, 0, 0, 32),
			LayoutOrder = order,
			BackgroundColor3 = UIKit.Colors.Panel,
		}, menu)
		button.MouseButton1Click:Connect(entry[2])
	end

	-- Toast line (bottom-center) ----------------------------------------
	toastLabel = UIKit.new("TextLabel", {
		Text = "",
		Size = UDim2.new(0.5, 0, 0, 28),
		Position = UDim2.fromScale(0.5, 0.9),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundTransparency = 0.3,
		BackgroundColor3 = UIKit.Colors.Background,
		Visible = false,
	}, gui)

	-- Server pushes -------------------------------------------------------
	app.Remotes.Events.StatsChanged.OnClientEvent:Connect(function(snapshot)
		app.Stats = snapshot
		statLabels.Cash.Text = ("Cash: $%d"):format(snapshot.Cash)
		if snapshot.NextRankClout then
			statLabels.Clout.Text = ("Clout: %d / %d"):format(snapshot.Clout, snapshot.NextRankClout)
		else
			statLabels.Clout.Text = ("Clout: %d (MAX)"):format(snapshot.Clout)
		end
		statLabels.Rank.Text = "Rank: " .. snapshot.RankName
		statLabels.Rebirths.Text = ("Rebirths: %d"):format(snapshot.RebirthCount)
		statLabels.Lyricism.Text = ("Lyricism: %d"):format(snapshot.Lyricism)
	end)

	app.Remotes.Events.Notify.OnClientEvent:Connect(HUD.Toast)

	app.Remotes.Events.RebirthResult.OnClientEvent:Connect(function(result)
		HUD.Toast(("Rebirth #%d! Permanent x%.1f earnings."):format(result.RebirthCount, result.Multiplier))
	end)
end

return HUD
