--[[
	PerformanceUI - venue picker + crowd hype minigame (client half).

	The hype bar rendered here is a client-side ESTIMATE mirroring the
	server's constants so the player gets smooth feedback; the authoritative
	meter, average, and payout all live in PerformanceService. Locked venues
	are greyed out for UX only — the server re-checks rank on StartPerformance.
]]

local RunService = game:GetService("RunService")

local PerformanceUI = {}

local appRef
local venuePanel, venueList, stagePanel, hypeBar, hypeFill, timerLabel, stageArea, resultLabel
local sim = nil -- { Hype, Decay, Max, EndsAt }
local renderConn = nil

local function stopStage()
	sim = nil
	if renderConn then
		renderConn:Disconnect()
		renderConn = nil
	end
end

function PerformanceUI.Open()
	appRef.CloseAllPanels()
	venuePanel.Visible = true

	-- Rebuild venue list with current lock states.
	for _, child in venueList:GetChildren() do
		if child:IsA("TextButton") and child.Name == "VenueButton" then
			child:Destroy()
		end
	end
	local rank = appRef.Stats and appRef.Stats.Rank or 1
	for order, venue in appRef.Config.Venues do
		local locked = rank < venue.MinRank
		local button = appRef.UIKit.new("TextButton", {
			Name = "VenueButton",
			Text = ("%s  ($%d base)%s"):format(
				venue.Name,
				venue.BaseCash,
				locked and ("  [LOCKED: %s]"):format(appRef.RankSystem.GetRankName(venue.MinRank)) or ""
			),
			Size = UDim2.new(1, 0, 0, 30),
			LayoutOrder = order,
			TextColor3 = locked and appRef.UIKit.Colors.TextDim or appRef.UIKit.Colors.Text,
		}, venueList)
		button.MouseButton1Click:Connect(function()
			-- Locked venues still fire; the server politely refuses.
			appRef.Remotes.Events.StartPerformance:FireServer(venue.Id)
		end)
	end
end

local function startStage(info)
	appRef.CloseAllPanels()
	stagePanel.Visible = true
	resultLabel.Text = ""
	for _, child in stageArea:GetChildren() do
		if child:IsA("TextButton") then
			child:Destroy()
		end
	end

	sim = {
		Hype = info.StartingHype,
		Decay = info.HypeDecayPerSecond,
		PerHit = info.HypePerHit,
		Max = info.MaxHype,
		EndsAt = os.clock() + info.Duration,
	}
	renderConn = RunService.RenderStepped:Connect(function(dt)
		if not sim then
			return
		end
		sim.Hype = math.clamp(sim.Hype - sim.Decay * dt, 0, sim.Max)
		hypeFill.Size = UDim2.new(sim.Hype / sim.Max, 0, 1, 0)
		local remaining = math.max(0, sim.EndsAt - os.clock())
		timerLabel.Text = ("%s — %.0fs left"):format(info.VenueName, remaining)
	end)
end

local function spawnPrompt(prompt)
	if not sim then
		return
	end
	local button = appRef.UIKit.new("TextButton", {
		Text = "HYPE!",
		Size = UDim2.fromOffset(70, 34),
		Position = UDim2.fromScale(0.08 + math.random() * 0.7, 0.1 + math.random() * 0.7),
		BackgroundColor3 = appRef.UIKit.Colors.Accent,
		TextColor3 = Color3.new(0, 0, 0),
	}, stageArea)
	button.MouseButton1Click:Connect(function()
		button:Destroy()
		-- Only the server-issued prompt id goes up; hype math is serverside.
		appRef.Remotes.Events.HypeHit:FireServer(prompt.Id)
		if sim then
			sim.Hype = math.min(sim.Max, sim.Hype + sim.PerHit) -- visual estimate
		end
	end)
	task.delay(prompt.Lifetime, function()
		if button.Parent then
			button:Destroy()
		end
	end)
end

function PerformanceUI.Init(app)
	appRef = app
	local UIKit = app.UIKit
	local gui = UIKit.screenGui("PerformanceUI")

	venuePanel, venueList = UIKit.panel(gui, "Book a Show", UDim2.fromOffset(420, 280))
	app.RegisterPanel(venuePanel)
	UIKit.listLayout(venueList, 4)

	stagePanel = UIKit.panel(gui, "On Stage", UDim2.fromOffset(520, 340), stopStage)
	app.RegisterPanel(stagePanel)

	timerLabel = UIKit.new("TextLabel", {
		Text = "",
		Size = UDim2.new(1, -40, 0, 22),
		Position = UDim2.new(0, 20, 0, 40),
		TextXAlignment = Enum.TextXAlignment.Left,
	}, stagePanel)

	hypeBar = UIKit.new("Frame", {
		Size = UDim2.new(1, -40, 0, 20),
		Position = UDim2.new(0, 20, 0, 66),
		BackgroundColor3 = Color3.fromRGB(50, 50, 60),
	}, stagePanel)
	hypeFill = UIKit.new("Frame", {
		Size = UDim2.fromScale(0.6, 1),
		BackgroundColor3 = UIKit.Colors.Good,
	}, hypeBar)

	stageArea = UIKit.new("Frame", {
		Size = UDim2.new(1, -40, 1, -140),
		Position = UDim2.new(0, 20, 0, 94),
		BackgroundColor3 = Color3.fromRGB(30, 30, 36),
	}, stagePanel)

	resultLabel = UIKit.new("TextLabel", {
		Text = "",
		Size = UDim2.new(1, -40, 0, 36),
		Position = UDim2.new(0, 20, 1, -42),
		TextWrapped = true,
	}, stagePanel)

	app.Remotes.Events.PerformanceSession.OnClientEvent:Connect(startStage)
	app.Remotes.Events.PerformancePrompt.OnClientEvent:Connect(spawnPrompt)

	app.Remotes.Events.PerformanceResult.OnClientEvent:Connect(function(result)
		stopStage()
		stagePanel.Visible = true
		if result.Success then
			resultLabel.TextColor3 = UIKit.Colors.Good
			resultLabel.Text = ("%s: crowd rating %d%%  |  +$%d  +%d Clout"):format(
				result.VenueName,
				math.floor(result.Quality * 100 + 0.5),
				result.Cash,
				result.Clout
			)
		else
			resultLabel.TextColor3 = UIKit.Colors.Bad
			resultLabel.Text = ("The crowd walked out of %s... consolation pay: $%d"):format(
				result.VenueName,
				result.Cash
			)
		end
	end)
end

return PerformanceUI
