-- Daily Rewards page: the permanent 7-day ladder, drawn AS PART OF the painted bar calendar wall (art strongbox_scenes.strongbox_daily): each day is a
-- flat parchment tag (no scroll art) hanging from its own iron hook and filling its own slot of the brass board (geometry Engine/DailyBoardLayout, placed through the same
-- picture transform the room draws with), a wood plate above the board carries the title and streak, a plate on the shelf carries the next reward and
-- the countdown. There is no panel: no fill, border, brackets or drop shadow. Opened from the Menu tile and from Settings, readable any
-- time (not only when a reward is ready): claimed days wear a gold seal, today a gold glow ring, then the next
-- reward, the streak and a live countdown to the next claim (UTC midnight, same clock as Engine/LoginStreak).
-- Display only: the server decides streaks and claims; the claim itself stays in the popup (LoginStreakUI).
--
-- init(deps): { screenGui, polishPanel, polishButton, roundCorner, playClickSfx, popIn, popOut, getLatestState }.
-- open() is safe to call before init (it does nothing). update(state) is called from render in a pcall.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local LoginStreak = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("LoginStreak"))
local TweenService = game:GetService("TweenService")
local DailyStamps = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("DailyStamps"))
local QuestsPanel = require(script.Parent.QuestsPanel) -- timeLeftText

local OverlayManager = require(script.Parent.OverlayManager)
local DailyPlateLayout = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("DailyPlateLayout")) -- the retired plain plate, kept for its tests
local DailyBoardLayout = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("DailyBoardLayout"))

local DailyRewardsPanel = {}

local TAG = DailyBoardLayout.TAG
local function rgb(c) return Color3.fromRGB(c[1], c[2], c[3]) end
local INK = rgb(TAG.ink) -- dark ink on the light tag (7:1 or better, tested)
local PAPER = Color3.fromRGB(238, 222, 186) -- neutral parchment: the room's warm paper, not the Card Set's hue
local SERIF = (Font and Font.new) and Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold) or nil -- nil only in the test rig
local PLATE = Color3.fromRGB(58, 40, 26) -- the wood plates' flat stand-in (the painted wood plate covers it)
local GOLD = Color3.fromRGB(222, 182, 104)
local CREAM = Color3.fromRGB(250, 235, 200)

local ui
local texts = { next = "", streak = "" } -- the live lines: their lengths size the two plates
local current -- the layout the page is placed with now (DailyBoardLayout.layout)

local function label(parent, props)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.GothamBold
	l.TextColor3 = CREAM
	l.TextTransparency = 0
	l.TextStrokeTransparency = 1
	l.ZIndex = 36
	for k, v in pairs(props) do
		l[k] = v
	end
	l.Parent = parent
	return l
end

local function rectProps(r, dx, dy)
	return UDim2.fromOffset(r.x - (dx or 0), r.y - (dy or 0)), UDim2.fromOffset(r.w, r.h)
end

-- Painted art for a reward row: the shared resolver (Tips coin purse, card back); the festival ribbon is the day 7 back.
local RewardArt = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("RewardArt"))
local function artFor(row)
	if row.kind == "cardBack" then return "card_backs", "festival_ribbon" end
	local category, key = RewardArt.resolve(row)
	return category, key
end

DailyRewardsPanel.PANEL_H = DailyPlateLayout.PANEL_H -- the retired plain plate's height; the page is now the board, see DailyBoardLayout

function DailyRewardsPanel.countdownText(seconds)
	return QuestsPanel.timeLeftText(seconds)
end

local function secondsLeft()
	return LoginStreak.secondsToNextDay(os.time())
end

-- a wood plate (flat dark stand-in under the painted wood plate); words go on it as children
local function woodPlate(parent, name)
	local f = Instance.new("Frame")
	f.Name = name
	f.BackgroundColor3 = PLATE
	f.BorderSizePixel = 0
	f.ZIndex = 33
	f.Active = false
	f.Parent = parent
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 10)
	c.Parent = f
	pcall(function() require(script.Parent.TavernKit).painted(f, "wood_plate") end)
	return f
end

local function lines()
	local state = ui.getLatestState and ui.getLatestState()
	local login = state and state.login
	if not (login and login.rewards) then return login, nil, "Join a run to see your streak.", "" end
	local nextRow
	for _, r in ipairs(login.rewards) do
		if r.claimable then nextRow = r end
	end
	for _, r in ipairs(login.rewards) do
		if not nextRow and r.day == ((login.today % #login.rewards) + 1) then nextRow = r end
	end
	local nextText = nextRow and ((nextRow.claimable and "Ready now: " or "Next reward: ") .. (nextRow.label or "")) or ""
	return login, nextRow, DailyStamps.streakLine(login), nextText
end

local function refresh()
	if not ui then return end
	local login, _, streakText, nextText = lines()
	if texts.next ~= nextText or texts.streak ~= streakText then -- the plates follow their words
		texts.next, texts.streak = nextText, streakText
		ui.fit()
	end
	for _, child in ipairs(ui.row:GetChildren()) do
		if child:IsA("Frame") then child:Destroy() end
	end
	ui.streak.Text = current.streakText
	ui.next.Text = current.nextText -- the full line, or the short one when the window is too small for it
	if not (login and login.rewards) then
		ui.countdown.Text = ""
		return
	end
	local P, TavernKit = current.panel, require(script.Parent.TavernKit)
	local calm = require(script.Parent.ClientSettings).get("reduceShake") == true
	for i, r in ipairs(login.rewards) do
		local t = current.tags[i]
		if not t then break end
		local rect, parts = t.rect, t.parts
		local pos, size = rectProps(rect, P.x, P.y)
		local tag = Instance.new("Frame") -- a parchment tag hanging in its slot under its hook
		tag.Name = "Day" .. i
		tag.LayoutOrder = i
		tag.Position, tag.Size = pos, size
		tag.BackgroundColor3 = PAPER
		tag.BorderSizePixel = 0
		tag.ZIndex = 34
		tag.Parent = ui.row
		tag:SetAttribute("NeutralTint", PAPER)
		ui.roundCorner(tag, 8)
		-- a clean flat hanging tag: parchment fill, thin brown outline, soft top-to-bottom shade; no picture frame art on it
		local outline = Instance.new("UIStroke")
		outline.Color = rgb(TAG.outline)
		outline.Thickness = TAG.outlineW
		outline.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		outline.Parent = tag
		local shade = Instance.new("UIGradient")
		shade.Rotation = 90
		shade.Color = ColorSequence.new(rgb(TAG.shadeTop), rgb(TAG.shadeBottom))
		shade.Parent = tag
		local ring, halo
		if r.today then -- a gold glow ring and a soft halo behind the tag
			halo = Instance.new("Frame")
			halo.Name = "Halo"
			halo.Position, halo.Size = UDim2.fromOffset(pos.X.Offset - 7, pos.Y.Offset - 7), UDim2.fromOffset(rect.w + 14, rect.h + 14)
			halo.BackgroundColor3 = GOLD
			halo.BackgroundTransparency = 0.78
			halo.BorderSizePixel = 0
			halo.ZIndex = 31
			halo.Parent = ui.row
			ui.roundCorner(halo, 14)
			ring = Instance.new("Frame")
			ring.Name = "Glow"
			ring.Position, ring.Size = UDim2.fromOffset(pos.X.Offset - 3, pos.Y.Offset - 3), UDim2.fromOffset(rect.w + 6, rect.h + 6)
			ring.BackgroundTransparency = 1
			ring.BorderSizePixel = 0
			ring.ZIndex = 32
			ring.Parent = ui.row
			ui.roundCorner(ring, 10)
			local s = Instance.new("UIStroke")
			s.Color = TavernKit.ringColor(GOLD) -- the equipped Card Set's accent ring for today; classic keeps gold
			s.Thickness = 3.5
			s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			s.Parent = ring
		end
		local eye = Instance.new("Frame") -- the eyelet the hook ring passes through, at the tag's top centre
		eye.Name = "Eyelet"
		eye.Position, eye.Size = rectProps(parts.eyelet)
		eye.BackgroundColor3 = Color3.fromRGB(176, 138, 66)
		eye.BorderSizePixel = 0
		eye.ZIndex = 38
		eye.Parent = tag
		ui.roundCorner(eye, 5)
		local es = Instance.new("UIStroke")
		es.Color = Color3.fromRGB(60, 40, 22)
		es.Thickness = 1.5
		es.Parent = eye
		local dayPos, daySize = rectProps(parts.day)
		label(tag, { Name = "DayLabel", Position = dayPos, Size = daySize, Text = "Day " .. r.day, TextSize = parts.textSize, TextColor3 = INK, FontFace = SERIF })
		local ip, isz = rectProps(parts.icon)
		local icon = label(tag, { Name = "Icon", Position = ip, Size = isz, Text = r.icon or "\u{1F381}", TextSize = math.max(15, math.floor(parts.icon.h * 0.6)), TextColor3 = INK, ZIndex = 37 })
		local cat, key = artFor(r)
		if cat then
			require(script.Parent.ArtIcon).apply(tag, cat, key, icon, {
				zIndex = 38, cornerRadius = 8, size = isz, position = ip,
			})
		end
		local tp, tsz = rectProps(parts.text)
		label(tag, { Name = "Reward", Position = tp, Size = tsz, Text = DailyBoardLayout.tagText(r.label, rect.w), TextSize = parts.textSize, TextColor3 = INK, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, FontFace = SERIF })
		if r.claimed then -- the day's stamp: a round gold seal on the tag
			local sp, ssz = rectProps(parts.seal)
			local colors = DailyStamps.stampColors(TavernKit.plateSetId()) -- gold on classic, the equipped Card Set's accent on a set
			local tick = label(tag, { Name = "Tick", Position = sp, Size = ssz, Text = "\u{2714}", TextSize = 15, TextColor3 = Color3.fromRGB(colors.ink[1], colors.ink[2], colors.ink[3]),
				BackgroundTransparency = 0, BackgroundColor3 = Color3.fromRGB(colors.fill[1], colors.fill[2], colors.fill[3]), ZIndex = 40 })
			ui.roundCorner(tick, 14)
			local ss = Instance.new("UIStroke")
			ss.Color = Color3.fromRGB(150, 104, 30)
			ss.Thickness = 1.5
			ss.Parent = tick
		end
		-- today's ring breathes and the tag lifts a few pixels while its reward waits; Calm mode and Reduce motion keep everything still
		local pulse = DailyStamps.pulse(calm, r.claimable)
		if pulse and ring then
			local info = TweenInfo.new(pulse.seconds, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
			TweenService:Create(ring:FindFirstChildOfClass("UIStroke"), info, { Transparency = 0.6 }):Play()
			for _, o in ipairs({ tag, ring, halo }) do
				TweenService:Create(o, info, { Position = UDim2.fromOffset(o.Position.X.Offset, o.Position.Y.Offset - 4) }):Play()
			end
		end
	end
	DailyRewardsPanel.tick()
end

-- Called every second while the panel is open.
function DailyRewardsPanel.tick()
	if not ui then return end
	local state = ui.getLatestState and ui.getLatestState()
	local login = state and state.login
	if not (login and login.rewards) then return end
	local waiting = false
	for _, r in ipairs(login.rewards) do
		if r.claimable then waiting = true end
	end
	-- the real clock either way: time left to claim today's reward, or the wait for the next one
	ui.countdown.Text = (waiting and "Time left today: " or "Next reward in ") .. DailyRewardsPanel.countdownText(secondsLeft())
end

function DailyRewardsPanel.init(deps)
	local screenGui = deps.screenGui
	local backdrop = Instance.new("Frame")
	backdrop.Name = "DailyRewardsBackdrop" -- a "...Backdrop": locks the gameplay hit areas while open
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	backdrop.BackgroundTransparency = 0.4
	backdrop.Visible = false
	backdrop.ZIndex = 30
	backdrop.Parent = screenGui
	require(script.Parent.MenuTitleHider).bind(screenGui, backdrop)

	-- the page container: fully transparent, no border, no shadow, no corner brackets; it only holds the plates and tags and sinks clicks
	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(0, 0)
	panel.Position = UDim2.fromOffset(0, 0)
	panel.Size = UDim2.fromOffset(100, 100)
	panel.BackgroundColor3 = Color3.fromRGB(40, 30, 22)
	panel.BackgroundTransparency = 1
	panel.BorderSizePixel = 0
	panel.ZIndex = 31
	panel.Active = true -- the page body sinks clicks: nothing reaches the game behind
	panel.Parent = backdrop
	panel:SetAttribute("FullScreenPanel", true) -- it never pops or slides: the tags stay on their hooks while it opens

	-- the painted bar calendar wall: the picture and the page container are placed by the same layout, so the tags stay attached at every window shape
	local room = require(script.Parent.StrongboxRoom).attach(backdrop, panel, "daily", { centered = true, view = function() return { image = current.image, panel = current.panel } end })

	local titlePlate = woodPlate(panel, "TitlePlate")
	local titleLabel = label(titlePlate, { Name = "Title", Text = "Daily Rewards", TextSize = 24 })
	local streak = label(titlePlate, { Name = "Streak", Text = "", TextSize = 17, TextColor3 = GOLD, TextWrapped = true })

	local row = Instance.new("Frame") -- the seven day tags (rebuilt by refresh)
	row.Name = "Ladder"
	row.Size = UDim2.fromScale(1, 1)
	row.BackgroundTransparency = 1
	row.BorderSizePixel = 0
	row.ZIndex = 31
	row.Active = false
	row.Parent = panel

	local lowerPlate = woodPlate(panel, "NextPlate")
	local nextLabel = label(lowerPlate, { Name = "Next", Text = "", TextSize = 18, TextWrapped = true })
	local countdown = label(lowerPlate, { Name = "Countdown", Text = "", TextSize = 16, TextColor3 = GOLD })

	-- fit to the window: the picture, the container, the two plates and the seven tag rects all come from one layout
	local function fit()
		local sz = screenGui.AbsoluteSize
		local vw, vh = sz.X > 0 and sz.X or 1280, sz.Y > 0 and sz.Y or 720
		current = DailyBoardLayout.plan(vw, vh, texts.next, texts.streak)
		local placed = room.fit(vw, vh) -- places the picture and the container (nil before the page opens, or with no art)
		if not placed then
			panel.AnchorPoint = Vector2.new(0, 0)
			panel.Position, panel.Size = rectProps(current.panel)
		end
		local P, T, Lw = current.panel, current.title, current.lower
		titlePlate.Position, titlePlate.Size = rectProps(T.rect, P.x, P.y)
		titleLabel.Position, titleLabel.Size = rectProps(T.name)
		streak.Position, streak.Size = rectProps(T.streak)
		lowerPlate.Position, lowerPlate.Size = rectProps(Lw.rect, P.x, P.y)
		nextLabel.Position, nextLabel.Size = rectProps(Lw.next)
		countdown.Position, countdown.Size = rectProps(Lw.count)
		local compact = current.compactPlates
		titleLabel.TextXAlignment = compact and Enum.TextXAlignment.Left or Enum.TextXAlignment.Center
		streak.TextXAlignment = compact and Enum.TextXAlignment.Right or Enum.TextXAlignment.Center
		nextLabel.TextXAlignment = compact and Enum.TextXAlignment.Left or Enum.TextXAlignment.Center
		countdown.TextXAlignment = compact and Enum.TextXAlignment.Right or Enum.TextXAlignment.Center
	end
	fit()
	screenGui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		fit()
		if backdrop.Visible then refresh() end -- the tags follow the board
	end)

	ui = {
		backdrop = backdrop, panel = panel, room = room, fit = fit, title = titleLabel, row = row, streak = streak, next = nextLabel, countdown = countdown,
		getLatestState = deps.getLatestState, roundCorner = deps.roundCorner, playClickSfx = deps.playClickSfx,
		popIn = deps.popIn, popOut = deps.popOut,
	}
	-- the shared round X sits at the page corner (top right, under the tab strip), not on the board
	require(script.Parent.CloseX).attach(backdrop, function()
		deps.playClickSfx()
		deps.popOut(backdrop, panel)
	end, { top = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("PanelLayout")).STRIP_BOTTOM + 4 })
	-- a click on the dim area and Escape close it through Client/PopupDismiss (registered by PanelTabs.attach below)
	require(script.Parent.PanelTabs).attach(backdrop, "dailyRewards", deps.playClickSfx, panel) -- shared tab strip + Back
	OverlayManager.register("dailyRewards", function() deps.popOut(backdrop, panel) end)
	OverlayManager.registerOpener("dailyRewards", DailyRewardsPanel.open)
	task.spawn(function() -- live countdown, only while visible
		while backdrop.Parent do
			if backdrop.Visible then pcall(DailyRewardsPanel.tick) end
			task.wait(1)
		end
	end)
end

function DailyRewardsPanel.open()
	if not ui and DailyRewardsPanel.lazyBuild then DailyRewardsPanel.lazyBuild() end -- built on the first open (Client/LazyPanel)
	if not ui then return end
	ui.playClickSfx()
	OverlayManager.closeAllExcept("dailyRewards")
	ui.room.arm()
	ui.fit() -- the painted room and the hooks place the page before it shows
	refresh()
	ui.popIn(ui.backdrop, ui.panel)
end

function DailyRewardsPanel.update(_state)
	if ui and ui.backdrop.Visible then refresh() end
end

return DailyRewardsPanel
