--[[
	StudioMinigameUI - the recording-booth rhythm minigame (client half).

	A marker sweeps across a track and crosses the center hit zone exactly
	on each server-scheduled beat. The player taps SPACE (or clicks the
	track) as close to center as possible.

	SECURITY NOTE: this script only COLLECTS raw press timestamps (on the
	server-synced clock) and ships them via SubmitRecording. The score shown
	afterwards comes from RecordingResult — the server's own calculation.
]]

local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local StudioMinigameUI = {}

local appRef
local panel, marker, hitZone, statusLabel, resultLabel
local session = nil -- { StartTime, HitInterval, Hits, HitWindow, EndTime }
local presses = {}
local renderConn = nil

local function stopRender()
	if renderConn then
		renderConn:Disconnect()
		renderConn = nil
	end
end

local function endSession(submit)
	if session and submit then
		-- Raw timestamps only; the server recomputes the score itself.
		appRef.Remotes.Events.SubmitRecording:FireServer(presses)
		statusLabel.Text = "Mixing... waiting on the engineer (server)."
	end
	session = nil
	stopRender()
end

local function onPress()
	if not session then
		return
	end
	if #presses >= session.Hits then
		return
	end
	table.insert(presses, Workspace:GetServerTimeNow())
	statusLabel.Text = ("Takes: %d/%d"):format(#presses, session.Hits)
end

function StudioMinigameUI.Open()
	appRef.CloseAllPanels()
	panel.Visible = true
	resultLabel.Text = ""
	statusLabel.Text = "Requesting booth time..."
	-- Server responds with RecordingSession (the beat schedule) or a Notify.
	appRef.Remotes.Events.StartRecording:FireServer()
end

local function startSession(info)
	appRef.CloseAllPanels()
	panel.Visible = true
	resultLabel.Text = ""
	session = info
	session.EndTime = info.StartTime + (info.Hits - 1) * info.HitInterval + info.HitWindow + 0.5
	presses = {}
	statusLabel.Text = ("Takes: 0/%d — hit SPACE when the marker is centered!"):format(info.Hits)

	-- Hit zone width mirrors the server's HitWindow as a fraction of one
	-- beat sweep (visual aid only; server judges the real timing).
	local zoneScale = math.min(0.9, 2 * info.HitWindow / info.HitInterval)
	hitZone.Size = UDim2.new(zoneScale, 0, 1, 0)

	stopRender()
	renderConn = RunService.RenderStepped:Connect(function()
		if not session then
			return
		end
		local now = Workspace:GetServerTimeNow()
		if now > session.EndTime then
			endSession(true)
			return
		end
		-- Phase 0 = exactly on a beat; offset by 0.5 so the marker is at
		-- the center of the bar on each beat.
		local phase = ((now - session.StartTime) / session.HitInterval + 0.5) % 1
		marker.Position = UDim2.new(phase, 0, 0, 0)
	end)
end

function StudioMinigameUI.Init(app)
	appRef = app
	local UIKit = app.UIKit
	local gui = UIKit.screenGui("StudioMinigame")

	panel = UIKit.panel(gui, "Recording Booth", UDim2.fromOffset(460, 220), function()
		endSession(false)
	end)
	app.RegisterPanel(panel)

	local track = UIKit.new("Frame", {
		Size = UDim2.new(1, -40, 0, 46),
		Position = UDim2.new(0, 20, 0, 60),
		BackgroundColor3 = Color3.fromRGB(50, 50, 60),
	}, panel)
	hitZone = UIKit.new("Frame", {
		Size = UDim2.new(0.2, 0, 1, 0),
		Position = UDim2.fromScale(0.5, 0),
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundColor3 = UIKit.Colors.Good,
		BackgroundTransparency = 0.5,
	}, track)
	marker = UIKit.new("Frame", {
		Size = UDim2.new(0, 6, 1, 0),
		BackgroundColor3 = UIKit.Colors.Accent,
	}, track)

	statusLabel = UIKit.new("TextLabel", {
		Text = "",
		Size = UDim2.new(1, -40, 0, 24),
		Position = UDim2.new(0, 20, 0, 120),
		TextXAlignment = Enum.TextXAlignment.Left,
	}, panel)
	resultLabel = UIKit.new("TextLabel", {
		Text = "",
		Size = UDim2.new(1, -40, 0, 48),
		Position = UDim2.new(0, 20, 0, 150),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true,
		TextColor3 = UIKit.Colors.Good,
	}, panel)

	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed or not panel.Visible then
			return
		end
		if input.KeyCode == Enum.KeyCode.Space or input.UserInputType == Enum.UserInputType.Touch then
			onPress()
		end
	end)
	track.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			onPress()
		end
	end)

	app.Remotes.Events.RecordingSession.OnClientEvent:Connect(startSession)

	app.Remotes.Events.RecordingResult.OnClientEvent:Connect(function(result)
		panel.Visible = true
		local pct = math.floor(result.Quality * 100 + 0.5)
		resultLabel.Text = ("%s%s dropped! Quality %d%%  |  +$%d  +%d Clout"):format(
			result.IsCollab and "[COLLAB] " or "",
			result.TrackName,
			pct,
			result.Cash,
			result.Clout
		)
		statusLabel.Text = "Press Record Track to lay another one."
	end)
end

return StudioMinigameUI
