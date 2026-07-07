--[[
	Main - client bootstrap. Builds the app context and initializes UI
	modules. `app` is a lightweight service locator shared by all UI code:
	  app.Remotes / app.Config - shared modules
	  app.Stats - last StatsChanged snapshot from the server
	  app.Panels - list of exclusive panels (only one open at a time)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")

local app = {
	Remotes = require(Shared.Remotes),
	Config = require(Shared.Config),
	RankSystem = require(Shared.RankSystem),
	Stats = nil,
	Panels = {},
}

function app.RegisterPanel(frame)
	table.insert(app.Panels, frame)
end

-- Only one main panel open at a time; call before opening any panel.
function app.CloseAllPanels()
	for _, panel in app.Panels do
		panel.Visible = false
	end
end

local UI = script.Parent:WaitForChild("UI")
app.UIKit = require(UI.UIKit)

app.HUD = require(UI.HUD)
app.StudioUI = require(UI.StudioMinigameUI)
app.PerformanceUI = require(UI.PerformanceUI)
app.RankUpPopup = require(UI.RankUpPopup)
app.ShopUI = require(UI.ShopUI)
app.BeefUI = require(UI.BeefUI)
app.CollabUI = require(UI.CollabUI)

-- HUD first so app.HUD.Toast is available to everyone else.
app.HUD.Init(app)
app.StudioUI.Init(app)
app.PerformanceUI.Init(app)
app.RankUpPopup.Init(app)
app.ShopUI.Init(app)
app.BeefUI.Init(app)
app.CollabUI.Init(app)

print("[RapEmpire] Client UI initialized")
