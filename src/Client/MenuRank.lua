-- Tavern Rank bar for the main menu: "Rank 7" on a wood plaque, an XP bar and the next reward in a hover tooltip.
-- Display only (state.rank from Engine/TavernRank.view). Menu.lua calls attach(parent, layoutOrder) once;
-- the hub calls update(state) from render in a pcall.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Engine = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine")
local TavernRank = require(Engine:WaitForChild("TavernRank"))
local CardBacks = require(Engine:WaitForChild("CardBacks"))
local CosmeticSets = require(Engine:WaitForChild("CosmeticSets"))
local Achievements = require(Engine:WaitForChild("Achievements"))
local NoteText = require(Engine:WaitForChild("MenuNoteText"))
local PlateLayout = require(Engine:WaitForChild("RankPlateLayout"))
local function rgb(c) return Color3.fromRGB(c[1], c[2], c[3]) end

local MenuRank = {}

local GOLD = Color3.fromRGB(222, 182, 104)
local CREAM = Color3.fromRGB(250, 235, 200)
local WOOD = Color3.fromRGB(86, 58, 34)
local INK = Color3.fromRGB(60, 40, 22)

local ui -- built pieces
local shown = { rank = nil, ratio = nil }

local LOOKUP = {
	cardBackName = function(id) local d = CardBacks.getById(id) return d and d.name end,
	setName = function(id) local d = CosmeticSets.getById(id) return d and d.name end,
	titleName = function(id) local d = Achievements.getById(id) return d and d.title end,
}

-- "Rank 7  120 / 220 XP" or "Rank 30  Max rank"
local SHORT_REWARD = { tips = "Tips", title = "Title", cardBack = "Card back", set = "Card Set" }

function MenuRank.textFor(view)
	return NoteText.rankLines(view).title -- "Rank 1"; the XP count is on the bar (XpText) and the reward has its own line
end

function MenuRank.tipFor(view)
	if view.maxed or not view.nextReward then
		return "You reached the top of the tavern."
	end
	return string.format("Rank %d reward\n%s", view.nextRank, TavernRank.rewardText(view.nextReward, LOOKUP))
end

function MenuRank.attach(parent, layoutOrder, addTooltip)
	local frame = Instance.new("Frame")
	frame.Name = "RankBar"
	frame.Size = UDim2.fromOffset(460, 88) -- the board gives every note one width; 12 px top, XP line, the bar, then the reward line, all inside the painted plate (30 px clear of its gold ends)
	frame.LayoutOrder = layoutOrder
	frame.BackgroundColor3 = WOOD
	frame.ZIndex = 10
	frame.Parent = parent
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = frame
	local stroke = Instance.new("UIStroke")
	stroke.Color = GOLD
	stroke.Thickness = 2
	stroke.Parent = frame

	local badge = Instance.new("TextLabel")
	badge.Name = "Badge"
	badge.Size = UDim2.fromOffset(32, 32)
	badge.Position = UDim2.fromOffset(24, 19)
	badge.BackgroundColor3 = GOLD
	badge.Font = Enum.Font.GothamBold
	badge.TextSize = 18
	badge.TextColor3 = INK
	badge.Text = ""
	badge.ZIndex = 11
	badge.Parent = frame
	local badgeCorner = Instance.new("UICorner")
	badgeCorner.CornerRadius = UDim.new(0, 16)
	badgeCorner.Parent = badge
	-- Painted tier medal over the gold disc (art keyed by TavernRank.medalKey); the number sits above it.
	-- No art id yet: nothing is added and the plain gold badge shows as before.
	local medalHolder = Instance.new("Frame")
	medalHolder.Name = "MedalHolder"
	medalHolder.Size = badge.Size
	medalHolder.Position = badge.Position
	medalHolder.BackgroundTransparency = 1
	medalHolder.ZIndex = 12
	medalHolder.Parent = frame
	local num = Instance.new("TextLabel")
	num.Name = "Number"
	num.Size = badge.Size
	num.Position = badge.Position
	num.BackgroundTransparency = 1
	num.Font = Enum.Font.GothamBold
	num.TextSize = 18
	num.TextColor3 = INK
	num.TextStrokeColor3 = Color3.fromRGB(255, 235, 190)
	num.TextStrokeTransparency = 0.8
	num.Text = "1"
	num.ZIndex = 13
	num.Parent = frame

	local track = Instance.new("Frame")
	track.Name = "Track"
	track.Size = UDim2.new(1, -(66 + 30), 0, 22)
	track.Position = UDim2.fromOffset(66, 32)
	track.BackgroundColor3 = rgb(PlateLayout.COLORS.track) -- a lit wood track so the empty bar still reads at 0 percent
	track.ZIndex = 11
	track.Parent = frame
	local trackCorner = Instance.new("UICorner")
	trackCorner.CornerRadius = UDim.new(0, 6)
	trackCorner.Parent = track
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = rgb(PlateLayout.COLORS.fill) -- deep amber: the cream XP words on it read at 4.5:1 (RankPlateLayout.COLORS)
	fill.BorderSizePixel = 0
	fill.ZIndex = 12
	fill.Parent = track
	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(0, 6)
	fillCorner.Parent = fill

	local text = Instance.new("TextLabel")
	text.Name = "Text"
	text.Size = UDim2.new(1, -(66 + 30), 0, 18)
	text.Position = UDim2.fromOffset(66, 10)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.GothamBold
	text.TextSize = 16
	text.TextXAlignment = Enum.TextXAlignment.Left
	text.TextYAlignment = Enum.TextYAlignment.Top -- if the board ever gives the label a taller box, the line stays on top, clear of the XP bar
	text.TextTruncate = Enum.TextTruncate.AtEnd
	text.TextColor3 = CREAM
	pcall(function() -- equipped Card Set plate, edge and ink at 7:1, classic unchanged
		require(script.Parent.HintSkin).bind(frame, stroke, { text }, { plate = WOOD, edge = GOLD, ink = CREAM })
	end)
	text.TextTransparency = 0
	text.TextStrokeTransparency = 1
	text.Text = "Rank 1"
	text.ZIndex = 11
	text.Parent = frame

	local xp = Instance.new("TextLabel") -- "90 / 260 XP" drawn on the bar, same size as the Rank line
	xp.Name = "XpText"
	xp.Size = UDim2.new(1, -(66 + 30), 0, 22)
	xp.Position = UDim2.fromOffset(66, 32)
	xp.BackgroundTransparency = 1
	xp.Font = Enum.Font.GothamBold
	xp.TextSize = 16
	xp.TextXAlignment = Enum.TextXAlignment.Center
	xp.TextYAlignment = Enum.TextYAlignment.Center
	xp.TextColor3 = CREAM
	xp.TextTransparency = 0
	xp.TextStrokeColor3 = Color3.fromRGB(40, 26, 16)
	xp.TextStrokeTransparency = 0.7
	xp.Text = ""
	xp.ZIndex = 14
	xp.Parent = frame

	local reward = Instance.new("TextLabel") -- "Next: +3 Tips" on its own small line between the XP line and the bar
	reward.Name = "Reward"
	reward.Size = UDim2.new(1, -(66 + 30), 0, 18)
	reward.Position = UDim2.fromOffset(66, 58)
	reward.BackgroundTransparency = 1
	reward.Font = Enum.Font.GothamBold
	reward.TextSize = 16
	reward.TextXAlignment = Enum.TextXAlignment.Left
	reward.TextColor3 = GOLD
	reward.TextTransparency = 0
	reward.TextStrokeTransparency = 1
	reward.Text = ""
	reward.ZIndex = 11
	reward.Parent = frame

	ui = { xp = xp, reward = reward, frame = frame, badge = badge, num = num, medalHolder = medalHolder, medalKey = nil, fill = fill, text = text, view = nil }
	if addTooltip then
		addTooltip(frame, function()
			return ui.view and MenuRank.tipFor(ui.view) or "Play to earn XP."
		end)
	end
	return frame
end

function MenuRank.update(state)
	if not ui or type(state) ~= "table" or type(state.rank) ~= "table" then
		return
	end
	local view = state.rank
	ui.view = view
	ui.num.Text = tostring(math.floor(view.rank))
	local key = TavernRank.medalKey(view.rank)
	if ui.medalKey ~= key then -- only when the tier changes (every 5 ranks)
		ui.medalKey = key
		for _, c in ipairs(ui.medalHolder:GetChildren()) do c:Destroy() end
		require(script.Parent.ArtIcon).apply(ui.medalHolder, "rank_medals", key, nil, { zIndex = 12, cornerRadius = 16 })
	end
	ui.text.Text = MenuRank.textFor(view) -- the board places the plate again when a label's text changes and fits each line there
	ui.xp.Text = NoteText.rankLines(view).xp
	ui.reward.Text = NoteText.rankLines(view).reward or ""
	local ratio = view.maxed and 1 or math.clamp(view.need > 0 and view.into / view.need or 0, 0, 1)
	if shown.ratio ~= ratio or shown.rank ~= view.rank then
		shown.ratio, shown.rank = ratio, view.rank
		if require(script.Parent.ClientSettings).motionAllowed() then
			TweenService:Create(ui.fill, TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = UDim2.fromScale(ratio, 1) }):Play()
		else
			ui.fill.Size = UDim2.fromScale(ratio, 1) -- Calm and Reduce motion: the bar jumps
		end
	end
end

return MenuRank
