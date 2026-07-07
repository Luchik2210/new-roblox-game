--[[
	UIKit - tiny helpers for building placeholder UI in code.
	Everything visual in this project is functional-placeholder styling;
	replace freely with real art/layout in Studio later.
]]

local Players = game:GetService("Players")

local UIKit = {}

UIKit.Colors = {
	Background = Color3.fromRGB(24, 24, 28),
	Panel = Color3.fromRGB(36, 36, 44),
	Accent = Color3.fromRGB(255, 170, 40),
	Good = Color3.fromRGB(80, 200, 120),
	Bad = Color3.fromRGB(220, 80, 80),
	Text = Color3.fromRGB(235, 235, 235),
	TextDim = Color3.fromRGB(160, 160, 170),
}

function UIKit.new(className, props, parent)
	local instance = Instance.new(className)
	if className == "TextLabel" or className == "TextButton" or className == "TextBox" then
		instance.Font = Enum.Font.GothamBold
		instance.TextColor3 = UIKit.Colors.Text
		instance.TextSize = 16
		instance.BackgroundColor3 = UIKit.Colors.Panel
		instance.BorderSizePixel = 0
		if className == "TextLabel" then
			instance.BackgroundTransparency = 1
		end
	elseif className == "Frame" or className == "ScrollingFrame" then
		instance.BackgroundColor3 = UIKit.Colors.Panel
		instance.BorderSizePixel = 0
	end
	for key, value in props do
		instance[key] = value
	end
	if parent then
		instance.Parent = parent
	end
	return instance
end

function UIKit.screenGui(name)
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	return gui
end

-- Standard centered panel with a title bar and close button.
function UIKit.panel(gui, title, size, onClose)
	local frame = UIKit.new("Frame", {
		Name = title .. "Panel",
		Size = size,
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = UIKit.Colors.Background,
		Visible = false,
	}, gui)
	UIKit.new("TextLabel", {
		Text = title,
		Size = UDim2.new(1, -40, 0, 32),
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(12, 0),
		TextColor3 = UIKit.Colors.Accent,
	}, frame)
	local close = UIKit.new("TextButton", {
		Text = "X",
		Size = UDim2.fromOffset(28, 28),
		Position = UDim2.new(1, -32, 0, 4),
		BackgroundColor3 = UIKit.Colors.Bad,
	}, frame)
	close.MouseButton1Click:Connect(function()
		frame.Visible = false
		if onClose then
			onClose()
		end
	end)
	-- Content frame keeps list layouts away from the title bar / close button.
	local content = UIKit.new("Frame", {
		Name = "Content",
		Size = UDim2.new(1, -24, 1, -48),
		Position = UDim2.fromOffset(12, 40),
		BackgroundTransparency = 1,
	}, frame)
	return frame, content
end

function UIKit.listLayout(parent, padding)
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, padding or 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = parent
	return layout
end

return UIKit
