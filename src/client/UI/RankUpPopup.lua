--[[
	RankUpPopup - celebratory popup fired by the server's RankUp remote
	(sent from CloutService when a Clout threshold is crossed).
]]

local TweenService = game:GetService("TweenService")

local RankUpPopup = {}

function RankUpPopup.Init(app)
	local UIKit = app.UIKit
	local gui = UIKit.screenGui("RankUpPopup")

	local frame = UIKit.new("Frame", {
		Size = UDim2.fromOffset(380, 110),
		Position = UDim2.fromScale(0.5, 0.35),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = UIKit.Colors.Background,
		Visible = false,
	}, gui)
	UIKit.new("TextLabel", {
		Text = "RANK UP!",
		Size = UDim2.new(1, 0, 0, 40),
		Position = UDim2.fromOffset(0, 12),
		TextSize = 28,
		TextColor3 = UIKit.Colors.Accent,
	}, frame)
	local nameLabel = UIKit.new("TextLabel", {
		Text = "",
		Size = UDim2.new(1, 0, 0, 30),
		Position = UDim2.fromOffset(0, 56),
		TextSize = 20,
	}, frame)

	local showToken = 0
	app.Remotes.Events.RankUp.OnClientEvent:Connect(function(info)
		showToken += 1
		local token = showToken
		nameLabel.Text = "You are now: " .. info.RankName
		frame.Visible = true
		frame.Size = UDim2.fromOffset(10, 10)
		TweenService:Create(frame, TweenInfo.new(0.35, Enum.EasingStyle.Back), {
			Size = UDim2.fromOffset(380, 110),
		}):Play()
		task.delay(3.5, function()
			if showToken == token then
				frame.Visible = false
			end
		end)
	end)
end

return RankUpPopup
