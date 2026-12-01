-- Daily Quests panel: three parchment quest cards (icon, name, one line, progress bar, reward chip) and a
-- "new quests in 5h 20m" footer. Opened from the Quests tile on the main menu. Display only: the server picks
-- the quests (Engine/Quests.lua, same three for everyone each UTC day) and pays them when they complete.
--
-- init(deps): { screenGui, openButton, polishPanel, polishButton, roundCorner, playClickSfx, popIn, popOut,
--               getLatestState }.  update(state) is called from render in a pcall to keep an open panel live.
local OverlayManager = require(script.Parent.OverlayManager)
local QuestRules = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("Quests"))

local QuestsPanel = {}

local INK = Color3.fromRGB(60, 40, 22)
local PARCHMENT = Color3.fromRGB(222, 198, 150)
local PARCHMENT_DONE = Color3.fromRGB(176, 190, 140)
local GOLD = Color3.fromRGB(222, 182, 104)
local CREAM = Color3.fromRGB(250, 235, 200)
local WOOD = Color3.fromRGB(86, 58, 34)
local GREEN = Color3.fromRGB(86, 140, 80)

local ui

-- Card geometry (tested): the reward plate is 104 wide at 12 px from the right edge; the bar and text stop 12 px before it.
QuestsPanel.CARD_H, QuestsPanel.REWARD_W, QuestsPanel.REWARD_RIGHT, QuestsPanel.BAR_X = 96, 104, 12, 86
QuestsPanel.BAR_RIGHT = QuestsPanel.BAR_X + QuestsPanel.REWARD_W + QuestsPanel.REWARD_RIGHT + 12 -- the words start at BAR_X, so this keeps them 12 px left of the reward plate
QuestsPanel.PANEL_H = 416
QuestsPanel.PANEL_W = 560
QuestsPanel.NARROW_W = 480 -- a list narrower than this (a phone) stacks the card: words on top, bar, then the reward on its own line
QuestsPanel.NARROW_CARD_H = 118
QuestsPanel.MIN_TEXT = 15

-- Short screens scale the whole panel to fit with 6 px above and below (never under 0.8). Kept for callers that ask; the live panel no
-- longer scales (that shrank 15 px words to 12 px): it takes panelSize and its list scrolls.
function QuestsPanel.scale(viewW, viewH)
	return math.clamp(((viewH or 0) - 12) / QuestsPanel.PANEL_H, 0.8, 1)
end

-- The panel as big as the window allows (8 px clear each side), text always full size; what does not fit scrolls in the list.
function QuestsPanel.panelSize(viewW, viewH)
	return math.min(QuestsPanel.PANEL_W, (viewW or QuestsPanel.PANEL_W) - 16), math.min(QuestsPanel.PANEL_H, (viewH or QuestsPanel.PANEL_H) - 16)
end

-- "5h 20m", "42m", "less than a minute"
function QuestsPanel.timeLeftText(seconds)
	seconds = math.max(0, math.floor(seconds or 0))
	local h = math.floor(seconds / 3600)
	local m = math.floor((seconds % 3600) / 60)
	if h > 0 then
		return string.format("%dh %dm", h, m)
	elseif m > 0 then
		return string.format("%dm", m)
	end
	return "less than a minute"
end

local function label(parent, props)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.GothamBold
	l.TextColor3 = INK
	l.TextTransparency = 0
	l.TextStrokeTransparency = 1
	l.ZIndex = 32
	for k, v in pairs(props) do
		l[k] = v
	end
	l.Parent = parent
	return l
end

local function buildCard(parent, row, order, roundCorner, narrow)
	local skin = require(script.Parent.RowSkin).get() -- the equipped Card Set's row plate, ink and chip; nil keeps the parchment
	local card = Instance.new("Frame")
	card.Name = "Quest_" .. row.id
	card.Size = UDim2.new(1, 0, 0, 96)
	card.LayoutOrder = order
	card.BackgroundColor3 = skin and (row.done and skin.hot or skin.row) or (row.done and PARCHMENT_DONE or PARCHMENT)
	card.ZIndex = 31
	card.Parent = parent
	roundCorner(card, 10)
	local stroke = Instance.new("UIStroke")
	stroke.Color = row.done and GREEN or (skin and skin.edge or INK)
	stroke.Thickness = row.done and 2.5 or 1.5
	stroke.Parent = card

	local well = Instance.new("Frame")
	well.Size = UDim2.fromOffset(60, 60)
	well.Position = UDim2.fromOffset(12, 18)
	well.BackgroundColor3 = WOOD
	well.ZIndex = 32
	well.Parent = card
	roundCorner(well, 30)
	local ring = Instance.new("UIStroke")
	ring.Color = GOLD
	ring.Thickness = 2
	ring.Parent = well
	if row.done then well.BackgroundColor3 = GREEN end -- a finished quest: cream check on a green disc
	local wellIcon = label(well, { Size = UDim2.fromScale(1, 1), Text = row.done and "✔" or row.icon, TextSize = 30, TextColor3 = CREAM, ZIndex = 33 })
	if not row.done then -- a finished quest keeps its check mark
		require(script.Parent.ArtIcon).apply(well, "quests", row.id, wellIcon, { zIndex = 34, cornerRadius = 30 })
	end

	-- Words never shrink under 15 px: a long line wraps to a second line (the Count sits on the name row, so nothing shares a rect)
	local nameL = label(card, {
		Name = "Name", Size = UDim2.new(1, -QuestsPanel.BAR_RIGHT - 72, 0, 22), Position = UDim2.fromOffset(86, 8), Text = row.name, TextSize = math.max(QuestsPanel.MIN_TEXT, QuestRules.fitSize(row.name, 18)), TextColor3 = skin and skin.ink or INK,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	local descL = label(card, {
		Name = "Desc", Size = UDim2.new(1, -QuestsPanel.BAR_RIGHT, 0, 34), Position = UDim2.fromOffset(86, 30), Text = row.desc, TextSize = math.max(QuestsPanel.MIN_TEXT, QuestRules.fitSize(row.desc, 15)), TextColor3 = skin and skin.sub or INK,
		Font = Enum.Font.GothamMedium, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, TextWrapped = true,
	})
	local track = Instance.new("Frame")
	track.Name = "Track"
	track.Size = UDim2.new(1, -QuestsPanel.BAR_RIGHT, 0, 14) -- stops 12 px before the reward plate
	track.Position = UDim2.fromOffset(86, 70)
	track.BackgroundColor3 = Color3.fromRGB(120, 96, 66)
	track.ZIndex = 32
	track.Parent = card
	roundCorner(track, 7)
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(math.clamp(row.progress / math.max(1, row.goal), 0, 1), 1)
	fill.BackgroundColor3 = row.done and GREEN or GOLD
	fill.BorderSizePixel = 0
	fill.ZIndex = 33
	fill.Parent = track
	roundCorner(fill, 7)
	local countL = label(card, {
		Name = "Count", Size = UDim2.fromOffset(72, 22), Position = UDim2.new(1, -(QuestsPanel.REWARD_W + QuestsPanel.REWARD_RIGHT + 12 + 72), 0, 8), Text = QuestRules.progressText(row),
		TextSize = 15, TextColor3 = skin and skin.sub or INK, TextXAlignment = Enum.TextXAlignment.Right, -- on the name row, right aligned, clear of the reward plate
	})

	local reward = Instance.new("Frame")
	reward.Name = "Reward"
	reward.Size = UDim2.fromOffset(104, 56)
	reward.Position = UDim2.new(1, -116, 0, 20)
	reward.BackgroundColor3 = WOOD
	reward.ZIndex = 32
	reward.Parent = card
	roundCorner(reward, 8)
	local rewardStroke = Instance.new("UIStroke")
	rewardStroke.Color = GOLD
	rewardStroke.Thickness = 1.5
	rewardStroke.Parent = reward
	local function stack() -- a phone: the reward plate is one line under the bar, the words use the whole card width
		card.Size = UDim2.new(1, 0, 0, QuestsPanel.NARROW_CARD_H)
		well.Size, well.Position = UDim2.fromOffset(44, 44), UDim2.fromOffset(8, 8)
		nameL.Position, nameL.Size = UDim2.fromOffset(60, 6), UDim2.new(1, -60 - 8 - 72, 0, 22)
		countL.Position, countL.Size = UDim2.new(1, -80, 0, 6), UDim2.fromOffset(72, 22)
		descL.Position, descL.Size = UDim2.fromOffset(60, 30), UDim2.new(1, -68, 0, 34)
		track.Position, track.Size = UDim2.fromOffset(8, 72), UDim2.new(1, -16, 0, 12)
		reward.Position, reward.Size = UDim2.new(0, 8, 0, 88), UDim2.new(1, -16, 0, 26)
		for _, c in ipairs(reward:GetChildren()) do
			if c:IsA("TextLabel") then c.Visible = false end
		end
	end
	if row.done then -- rewards are paid by the server when the quest completes: a gold "Claimed" plate shows it is in your pocket
		reward.BackgroundColor3 = GOLD
		rewardStroke.Color = INK
		reward.Name = "RewardClaimed"
		label(reward, { Size = UDim2.new(1, 0, 0.5, 0), Text = "Claimed", TextSize = 18, TextColor3 = INK, ZIndex = 33 })
		label(reward, { Size = UDim2.new(1, 0, 0.5, 0), Position = UDim2.fromScale(0, 0.5), Text = "+" .. row.tips .. " Tips", TextSize = 15, TextColor3 = INK, ZIndex = 33 })
		if narrow then
			stack()
			label(reward, { Name = "OneLine", Size = UDim2.fromScale(1, 1), Text = "Claimed  +" .. row.tips .. " Tips", TextSize = 16, TextColor3 = INK, ZIndex = 33 })
		end
		return card
	end
	if skin then -- the reward chip takes the set control accent with white text at 4.5:1
		reward.BackgroundColor3 = skin.chip
		rewardStroke.Color = skin.edge
	end
	label(reward, { Size = UDim2.new(1, 0, 0.5, 0), Text = "+" .. row.xp .. " XP", TextSize = 16, TextColor3 = skin and skin.chipInk or CREAM, ZIndex = 33 })
	label(reward, { Size = UDim2.new(1, 0, 0.5, 0), Position = UDim2.fromScale(0, 0.5), Text = "+" .. row.tips .. " Tips", TextSize = 15, TextColor3 = skin and skin.chipInk or GOLD, ZIndex = 33 })
	if narrow then
		stack()
		label(reward, { Name = "OneLine", Size = UDim2.fromScale(1, 1), Text = "+" .. row.xp .. " XP   +" .. row.tips .. " Tips", TextSize = 16, TextColor3 = skin and skin.chipInk or CREAM, ZIndex = 33 })
	end
	return card
end

local function refresh()
	if not ui then
		return
	end
	local state = ui.getLatestState and ui.getLatestState()
	local view = state and state.dailyQuests
	for _, child in ipairs(ui.list:GetChildren()) do
		if child:IsA("Frame") or child.Name == "EmptyNote" then
			child:Destroy()
		end
	end
	local function note(key) -- a short friendly line in the painted serif instead of a blank list (Engine/EmptyStates)
		local ES = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("EmptyStates"))
		label(ui.list, { Name = "EmptyNote", Size = UDim2.new(1, 0, 0, 120), Text = ES.screenLine(key), TextSize = 18, TextWrapped = true,
			Font = Enum.Font.Merriweather, TextColor3 = CREAM, LayoutOrder = 1 })
	end
	if not view then
		note("questsLoading")
		ui.footer.Text = "Quests load when you join a run."
		return
	end
	if #view.quests == 0 then
		note("quests")
	end
	for i, row in ipairs(view.quests) do
		buildCard(ui.list, row, i, ui.roundCorner, ui.narrow)
	end
	ui.header.Text = string.format("Daily Quests   %d / %d done", view.doneCount or 0, #view.quests)
	ui.footer.Text = "New quests in " .. QuestsPanel.timeLeftText(view.secondsLeft)
end

function QuestsPanel.init(deps)
	local screenGui = deps.screenGui
	local roundCorner = deps.roundCorner

	local backdrop = Instance.new("Frame")
	backdrop.Name = "QuestsBackdrop"
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	backdrop.BackgroundTransparency = 0.4
	backdrop.Visible = false
	backdrop.ZIndex = 30
	backdrop.Parent = screenGui
	require(script.Parent.MenuTitleHider).bind(screenGui, backdrop)

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromOffset(QuestsPanel.PANEL_W, QuestsPanel.PANEL_H)
	panel.BackgroundColor3 = Color3.fromRGB(40, 30, 22)
	panel.ZIndex = 31
	panel.Active = true -- the panel body sinks clicks: nothing reaches the game behind
	panel.Parent = backdrop
	deps.polishPanel(panel, 16, "wood")
	require(script.Parent.TitleBand).attach(panel)
	local constraint = Instance.new("UISizeConstraint")
	constraint.MaxSize = Vector2.new(QuestsPanel.PANEL_W, QuestsPanel.PANEL_H)
	constraint.Parent = panel
	local room = require(script.Parent.StrongboxRoom).attach(backdrop, panel, "quests", { centered = true, limit = constraint }) -- the painted notice board wall (art strongbox_scenes); no art keeps the plain panel
	local function resize() -- the panel is as big as the window allows at full size text; the list scrolls what does not fit
		local size = screenGui.AbsoluteSize
		local vw = size.X > 0 and size.X or QuestsPanel.PANEL_W + 16
		local vh = size.Y > 0 and size.Y or QuestsPanel.PANEL_H + 16
		local pw, ph = QuestsPanel.panelSize(vw, vh)
		local onBoard = room.fit(vw, vh) -- the notice board's rect when the page sits on it (the room placed the panel), else nil
		if onBoard then pw, ph = onBoard.w, onBoard.h end
		panel.Size = UDim2.fromOffset(pw, ph)
		if ui then
			local narrow = pw - 40 < QuestsPanel.NARROW_W
			if ui.narrow ~= narrow then
				ui.narrow = narrow
				refresh()
			end
		end
	end

	local header = label(panel, {
		Name = "Header", Size = UDim2.new(1, -112, 0, 44), Position = UDim2.fromOffset(56, 6), Text = "Daily Quests", TextSize = 22, TextColor3 = CREAM, TextWrapped = true,
	})

	local list = Instance.new("ScrollingFrame") -- three cards are 308 px tall: a short window scrolls them
	list.Name = "List"
	list.Size = UDim2.new(1, -40, 1, -(56 + 48))
	list.Position = UDim2.fromOffset(20, 56)
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 6
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.CanvasSize = UDim2.new(0, 0, 0, 0)
	list.ZIndex = 31
	list.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 10)
	layout.Parent = list

	local footer = label(panel, {
		Name = "Footer", Size = UDim2.new(1, -40, 0, 30), Position = UDim2.new(0, 20, 1, -44), Text = "", TextSize = 16, TextColor3 = CREAM,
		TextXAlignment = Enum.TextXAlignment.Left,
	})

	local close = Instance.new("TextButton")
	close.Name = "Close"
	close.Size = UDim2.fromOffset(120, 38)
	close.Position = UDim2.new(1, -140, 1, -48)
	close.Font = Enum.Font.GothamBold
	close.TextSize = 17
	close.Text = "Close"
	close.BackgroundColor3 = Color3.fromRGB(90, 60, 30)
	close.TextColor3 = CREAM
	close.ZIndex = 33
	close.Parent = panel
	deps.polishButton(close, 10)

	ui = {
		backdrop = backdrop, panel = panel, list = list, footer = footer, header = header, room = room, resize = resize,
		getLatestState = deps.getLatestState, roundCorner = roundCorner,
	}

	local function open()
		deps.playClickSfx()
		OverlayManager.closeAllExcept("quests")
		room.arm()
		resize() -- the painted room and the notice board place the panel before it shows
		refresh()
		deps.popIn(backdrop, panel)
		if room.mode() ~= "prop" then -- on the painted board the page keeps the room, not a Card Set plate
			pcall(function() require(script.Parent.FullScreenSkin).apply(panel, { title = header }) end) -- the Card Set's plate (classic keeps the wood)
		end
	end
	local function closePanel()
		deps.playClickSfx()
		deps.popOut(backdrop, panel)
	end
	require(script.Parent.PanelTabs).attach(backdrop, "quests", deps.playClickSfx, panel) -- shared tab strip + Back
	OverlayManager.register("quests", function() deps.popOut(backdrop, panel) end)
	OverlayManager.registerOpener("quests", open)
	deps.openButton.MouseButton1Click:Connect(open)
	require(script.Parent.CloseX).retire(close)
	require(script.Parent.CloseX).attach(panel, closePanel)
	resize()
	screenGui:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize)
	-- a click on the dim area and Escape close it through Client/PopupDismiss (registered by PanelTabs.attach above)
end

-- Called from render() with every state push: keeps an open panel current (a quest just finished).
function QuestsPanel.update(_state)
	if ui and ui.backdrop.Visible then
		refresh()
	end
end

return QuestsPanel
