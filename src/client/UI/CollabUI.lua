--[[
	CollabUI - feature-session invites (client half).
	Hosts pick other players and send invites; invitees get a 30-second
	accept/decline prompt. All validation (who was invited, timeouts, pair
	cooldowns, payouts) is in CollabService on the server.
]]

local Players = game:GetService("Players")

local CollabUI = {}

local appRef
local invitePanel, inviteList, promptFrame, promptLabel
local selected = {} -- [userId] = true
local activePromptToken = 0

function CollabUI.Open()
	appRef.CloseAllPanels()
	invitePanel.Visible = true
	selected = {}

	for _, child in inviteList:GetChildren() do
		if child.Name == "PlayerRow" then
			child:Destroy()
		end
	end

	local order = 2
	local others = 0
	for _, player in Players:GetPlayers() do
		if player ~= Players.LocalPlayer then
			others += 1
			order += 1
			local row = appRef.UIKit.new("TextButton", {
				Name = "PlayerRow",
				Text = "[ ] " .. player.Name,
				Size = UDim2.new(1, 0, 0, 28),
				LayoutOrder = order,
			}, inviteList)
			row.MouseButton1Click:Connect(function()
				if selected[player.UserId] then
					selected[player.UserId] = nil
					row.Text = "[ ] " .. player.Name
				else
					selected[player.UserId] = true
					row.Text = "[X] " .. player.Name
				end
			end)
		end
	end
	if others == 0 then
		appRef.UIKit.new("TextLabel", {
			Name = "PlayerRow",
			Text = "Nobody else is in the session. (Test with 2+ players in Studio.)",
			Size = UDim2.new(1, 0, 0, 40),
			LayoutOrder = 3,
			TextWrapped = true,
		}, inviteList)
	end
end

function CollabUI.Init(app)
	appRef = app
	local UIKit = app.UIKit
	local gui = UIKit.screenGui("CollabUI")

	-- Host: pick collaborators -------------------------------------------
	invitePanel, inviteList = UIKit.panel(gui, "Start a Collab", UDim2.fromOffset(360, 300))
	app.RegisterPanel(invitePanel)
	UIKit.listLayout(inviteList, 4)

	local send = UIKit.new("TextButton", {
		Text = "Send Feature Invites",
		Size = UDim2.new(1, 0, 0, 32),
		LayoutOrder = 100,
		BackgroundColor3 = UIKit.Colors.Accent,
		TextColor3 = Color3.new(0, 0, 0),
	}, inviteList)
	send.MouseButton1Click:Connect(function()
		local ids = {}
		for userId in selected do
			table.insert(ids, userId)
		end
		if #ids > 0 then
			app.Remotes.Events.CollabInvite:FireServer(ids)
			invitePanel.Visible = false
		end
	end)

	-- Invitee: accept/decline prompt --------------------------------------
	promptFrame = UIKit.new("Frame", {
		Size = UDim2.fromOffset(340, 120),
		Position = UDim2.fromScale(0.5, 0.2),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = UIKit.Colors.Background,
		Visible = false,
	}, gui)
	promptLabel = UIKit.new("TextLabel", {
		Text = "",
		Size = UDim2.new(1, -20, 0, 50),
		Position = UDim2.fromOffset(10, 8),
		TextWrapped = true,
	}, promptFrame)
	local accept = UIKit.new("TextButton", {
		Text = "Accept",
		Size = UDim2.fromOffset(140, 34),
		Position = UDim2.new(0, 16, 1, -44),
		BackgroundColor3 = UIKit.Colors.Good,
	}, promptFrame)
	local decline = UIKit.new("TextButton", {
		Text = "Decline",
		Size = UDim2.fromOffset(140, 34),
		Position = UDim2.new(1, -156, 1, -44),
		BackgroundColor3 = UIKit.Colors.Bad,
	}, promptFrame)

	local currentInviteId = nil
	local function respond(accepted)
		if currentInviteId then
			app.Remotes.Events.CollabResponse:FireServer(currentInviteId, accepted)
			currentInviteId = nil
		end
		promptFrame.Visible = false
	end
	accept.MouseButton1Click:Connect(function()
		respond(true)
	end)
	decline.MouseButton1Click:Connect(function()
		respond(false)
	end)

	app.Remotes.Events.CollabInvite.OnClientEvent:Connect(function(invite)
		currentInviteId = invite.InviteId
		promptFrame.Visible = true
		activePromptToken += 1
		local token = activePromptToken

		-- Countdown display; the REAL 30s timeout is enforced server-side.
		task.spawn(function()
			for remaining = invite.Timeout, 1, -1 do
				if activePromptToken ~= token or not promptFrame.Visible then
					return
				end
				promptLabel.Text = ("%s wants you on a track! (%ds)"):format(invite.HostName, remaining)
				task.wait(1)
			end
			if activePromptToken == token then
				currentInviteId = nil
				promptFrame.Visible = false
			end
		end)
	end)

	app.Remotes.Events.CollabStatus.OnClientEvent:Connect(function(message)
		app.HUD.Toast(message)
	end)
end

return CollabUI
