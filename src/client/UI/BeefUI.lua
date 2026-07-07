--[[
	BeefUI - rival diss-track battles (client half).
	Shows rivals, relays the player's bar-category picks, and renders round
	results. All outcomes arrive from RivalBeefService — nothing is rolled
	locally.
]]

local BeefUI = {}

local appRef
local rivalPanel, battlePanel, battleLabel, scoreLabel
local categoryButtons = {}

local function setChoicesEnabled(enabled)
	for _, button in categoryButtons do
		button.Visible = enabled
	end
end

function BeefUI.Open()
	appRef.CloseAllPanels()
	rivalPanel.Visible = true
end

function BeefUI.Init(app)
	appRef = app
	local UIKit = app.UIKit
	local gui = UIKit.screenGui("BeefUI")

	-- Rival picker ------------------------------------------------------
	local rivalList
	rivalPanel, rivalList = UIKit.panel(gui, "Start Beef", UDim2.fromOffset(380, 260))
	app.RegisterPanel(rivalPanel)
	UIKit.listLayout(rivalList, 4)
	for order, rival in app.Config.Rivals do
		local button = UIKit.new("TextButton", {
			Text = ("%s  (Lyricism %d)"):format(rival.Name, rival.Lyricism),
			Size = UDim2.new(1, 0, 0, 30),
			LayoutOrder = order,
		}, rivalList)
		button.MouseButton1Click:Connect(function()
			app.Remotes.Events.StartBeef:FireServer(rival.Id)
		end)
	end

	-- Battle screen -----------------------------------------------------
	battlePanel = UIKit.panel(gui, "Diss Battle", UDim2.fromOffset(420, 250))
	app.RegisterPanel(battlePanel)

	battleLabel = UIKit.new("TextLabel", {
		Text = "",
		Size = UDim2.new(1, -40, 0, 70),
		Position = UDim2.new(0, 20, 0, 40),
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
	}, battlePanel)
	scoreLabel = UIKit.new("TextLabel", {
		Text = "",
		Size = UDim2.new(1, -40, 0, 22),
		Position = UDim2.new(0, 20, 0, 112),
		TextColor3 = UIKit.Colors.Accent,
	}, battlePanel)

	local row = UIKit.new("Frame", {
		Size = UDim2.new(1, -40, 0, 40),
		Position = UDim2.new(0, 20, 1, -60),
		BackgroundTransparency = 1,
	}, battlePanel)
	local rowLayout = UIKit.listLayout(row, 8)
	rowLayout.FillDirection = Enum.FillDirection.Horizontal
	for order, category in app.Config.Beef.Categories do
		local button = UIKit.new("TextButton", {
			Text = category,
			Size = UDim2.fromOffset(115, 36),
			LayoutOrder = order,
		}, row)
		button.MouseButton1Click:Connect(function()
			setChoicesEnabled(false)
			app.Remotes.Events.BeefChoice:FireServer(category)
		end)
		table.insert(categoryButtons, button)
	end

	app.Remotes.Events.BeefRound.OnClientEvent:Connect(function(round)
		appRef.CloseAllPanels()
		battlePanel.Visible = true
		setChoicesEnabled(true)
		if round.PlayerCategory then
			battleLabel.Text = ("Round %d: your %s vs their %s — %s\nPick your next angle:"):format(
				round.Round,
				round.PlayerCategory,
				round.RivalCategory,
				round.PlayerWonRound and "the crowd went WILD for you!" or (round.RivalName .. " took that one...")
			)
		else
			battleLabel.Text = ("You stepped to %s (Clout: %d). Pick your angle:"):format(
				round.RivalName,
				round.RivalClout or 0
			)
		end
		scoreLabel.Text = ("You %d — %d Them"):format(round.PlayerWins or 0, round.RivalWins or 0)
	end)

	app.Remotes.Events.BeefResult.OnClientEvent:Connect(function(result)
		battlePanel.Visible = true
		setChoicesEnabled(false)
		if result.Won then
			battleLabel.Text = ("You BODIED %s! Stolen Clout: +%d"):format(result.RivalName, result.CloutDelta)
			battleLabel.TextColor3 = appRef.UIKit.Colors.Good
		else
			battleLabel.Text = ("%s ended you... Clout lost: %d"):format(result.RivalName, -result.CloutDelta)
			battleLabel.TextColor3 = appRef.UIKit.Colors.Bad
		end
		scoreLabel.Text = ("Final: You %d — %d Them"):format(
			result.FinalRound.PlayerWins,
			result.FinalRound.RivalWins
		)
		task.delay(4, function()
			battleLabel.TextColor3 = appRef.UIKit.Colors.Text
		end)
	end)
end

return BeefUI
