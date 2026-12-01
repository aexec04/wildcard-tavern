--[[
	Shared/Tests/UiLeftoverTests.lua
	Tests for the UI leftovers of the Nov 28 Studio sweep: Tavern Map name plates (Engine/MapFitRules plateMax), the tab ribbon widths of the
	account panels (Engine/PanelTabFit, Client/PanelTabs) and the Menu props staying on screen (Engine/MenuRoomLayout). Every rect is built from
	the same layout function the live screen calls. Registered by one line near the end of EngineTests.lua. Returns a list of { name, fn }.
]]

local Engine = script.Parent.Parent.Engine
local tests = {}

local function ok(c, msg) if not c then error(msg or "expected true", 2) end end

-- the native Studio viewports of the sweep plus the sizes the map is checked at elsewhere
local SIZES = { { 756, 679 }, { 834, 679 }, { 800, 360 }, { 640, 360 }, { 1024, 768 }, { 1280, 720 }, { 1920, 957 } }

table.insert(tests, { name = "Tavern Map: the name plates drawn at their real width (wrapped to the gap between two stops) never overlap, and stay inside the canvas, at the native viewports and every current Night", fn = function()
	local Fit = require(Engine.MapFitRules)
	local Route = require(Engine.MapRouteRules)
	local JM = require(Engine.JourneyMap)
	local names = {}
	for i, n in ipairs(JM.allNodes()) do names[i] = n.info.name end
	for _, sz in ipairs(SIZES) do
		for current = 1, JM.NightCap do
			local tag = sz[1] .. "x" .. sz[2] .. " Night " .. current
			local res = Fit.layout(sz[1], sz[2], names, JM.NightCap, nil, current)
			ok(res.plateMax and res.plateMax <= Route.PLATE_MAX and res.plateMax >= 120, "plateMax in range at " .. tag)
			-- the plate the live view draws: Route.plate with the same cap, centred on the node x, below the node
			local plates = {}
			for i = 1, #names do
				local p = Route.plate(names[i], 17, res.plateMax)
				plates[i] = { x0 = res.posX[i] - p.w / 2, x1 = res.posX[i] + p.w / 2, y0 = res.posY[i], y1 = res.posY[i] + 400 }
				ok(plates[i].x0 >= 0 and plates[i].x1 <= res.canvasW, "plate " .. i .. " is inside the canvas at " .. tag)
			end
			for i = 1, #names - 1 do
				ok(plates[i + 1].x0 - plates[i].x1 >= (res.spacing >= 128 and Fit.PLATE_GAP or 0), "plates " .. i .. " and " .. (i + 1) .. " do not touch at " .. tag .. " (" .. plates[i].x1 .. " vs " .. plates[i + 1].x0 .. ")")
			end
			ok(Fit.clear(res, names, JM.NightCap), "no node or plate touches another at " .. tag)
		end
	end
end })

table.insert(tests, { name = "PanelTabFit: every ribbon of every account panel group fits the tab row at 756 px wide (Stats is not clipped), 15 px words keep their room, and a phone row falls back to scrolling", fn = function()
	local Fit = require(Engine.PanelTabFit)
	local Groups = require(Engine.PanelGroups)
	local Layout = require(Engine.PanelLayout)
	for _, size in ipairs({ { 756, 679 }, { 834, 679 }, { 1024, 768 }, { 1280, 720 } }) do
		-- the strip is 0.9 of the window up to 1100 px, and the row starts BACK_ROW_X in
		local avail = math.min(1100, size[1] * 0.9) - Layout.BACK_ROW_X
		for _, group in ipairs(Groups.GROUPS) do
			local texts = {}
			for i, page in ipairs(group.pages) do texts[i] = page.text end
			local widths = Fit.widths(texts, avail)
			ok(Fit.total(widths) <= avail, group.id .. " ribbons fit " .. avail .. " px at " .. size[1] .. " (" .. Fit.total(widths) .. ")")
			for i, w in ipairs(widths) do
				ok(w >= #texts[i] * Fit.CHAR_W + Fit.PAD_MIN, "ribbon '" .. texts[i] .. "' keeps its word room")
				ok(w >= 44, "ribbon '" .. texts[i] .. "' is a 44 px wide touch target")
			end
		end
	end
	local tome = {}
	for i, page in ipairs(Groups.GROUPS[1].pages) do tome[i] = page.text end
	local phone = Fit.widths(tome, 200)
	ok(Fit.total(phone) > 200 and phone[1] == #tome[1] * Fit.CHAR_W + Fit.PAD_MIN, "a phone row keeps the minimum padding and scrolls")
	local roomy = Fit.widths(tome, 2000)
	ok(roomy[1] == #tome[1] * Fit.CHAR_W + Fit.PAD_MAX, "a wide window keeps the full padding")
end })

table.insert(tests, { name = "Menu: every prop hotspot, its name plate and the strip buttons stay inside the screen at tall and wide windows (phone widths under 480 px excepted)", fn = function()
	local R = require(Engine.MenuRoomLayout)
	for w = 480, 2000, 37 do
		for h = 320, 1400, 41 do
			local out = R.layout(w, h)
			for id, o in pairs(out) do
				local tag = id .. " at " .. w .. "x" .. h
				ok(o.l >= -0.5 and o.t >= -0.5 and o.r <= w + 0.5 and o.b <= h + 0.5, tag .. " hit rect is on screen")
				if o.pt then ok(o.pt >= -0.5 and o.pb <= h + 0.5, tag .. " name plate is on screen") end
				if o.strip then ok(o.b <= h - 8 + 0.5, tag .. " strip button keeps 8 px above the bottom edge") end
			end
		end
	end
end })

table.insert(tests, { name = "Menu: New Run (the foot of the Deal Me In frame) never sits on a bottom strip button or its name plate at any window size", fn = function()
	local R = require(Engine.MenuRoomLayout)
	local checked = 0
	for w = 480, 2000, 37 do
		for h = 320, 1400, 41 do
			local out = R.layout(w, h)
			local limit = R.playBottomLimit(w, h)
			ok(limit <= h - 24 + 0.5, "the limit keeps the 24 px bottom margin at " .. w .. "x" .. h)
			for id, o in pairs(out) do
				if id ~= "play" and o.strip then
					checked = checked + 1
					ok(limit <= o.t - 34 + 0.5, "New Run ends above the " .. id .. " strip name plate at " .. w .. "x" .. h .. " (limit " .. math.floor(limit) .. ", strip top " .. math.floor(o.t) .. ")")
				end
			end
		end
	end
	ok(checked > 0, "some window sizes really have strip buttons")
end })

table.insert(tests, { name = "Counter top: the Tips plate, the tab row, the corner icons and the Next boss plate never touch one another at phone, tablet and wide windows, and the offers start below the Next boss plate", fn = function()
	local SL = require(Engine.ShopSceneLayout)
	for _, sz in ipairs({ { 320, 568 }, { 360, 640 }, { 390, 844 }, { 430, 932 }, { 600, 800 }, { 668, 679 }, { 756, 679 }, { 834, 679 }, { 844, 390 }, { 1024, 768 }, { 1280, 720 }, { 1920, 957 } }) do
		local W, H = sz[1], sz[2]
		local tag = W .. "x" .. H
		local r = SL.rects(W, H, { offers = 3, packs = 2 })
		ok(r.purse and r.icons and r.tabs and r.nextBoss, "rects exist at " .. tag)
		ok(r.purse.x >= 0 and r.purse.x + r.purse.w <= W, "the Tips plate is on screen at " .. tag)
		ok(not SL.touches(r.purse, r.tabs, 0), "Tips plate clears the tab row at " .. tag)
		ok(not SL.touches(r.purse, r.icons, 0), "Tips plate clears the corner icons at " .. tag)
		ok(not SL.touches(r.nextBoss, r.icons, 0), "Next boss plate clears the corner icons at " .. tag)
		if not (r.short and H < SL.TIGHT_BELOW) then
			ok(not SL.touches(r.purse, r.nextBoss, 0), "Tips plate clears the Next boss plate at " .. tag)
			for i, o in ipairs(r.offers) do
				ok(o.y >= r.nextBoss.y + r.nextBoss.h or o.x + o.w <= r.nextBoss.x or o.x >= r.nextBoss.x + r.nextBoss.w, "offer " .. i .. " starts below the Next boss plate at " .. tag)
			end
		end
	end
end })

-- Play Hand and Discard floated over the Counter (DebugGoto shop:6:classic_tavern, near x 1090 y 797 and x 1325 y 810 at 1920x1080): their
-- words are drawn at a high ZIndex by the buttons' own labels, above the Shop picture. The row now belongs to the round only.
table.insert(tests, { name = "Play Hand and Discard words are hidden on the Counter and Run Over, shown in the round, at 1920x1080, 1280x720, 844x390 and 390x844", fn = function()
	if not (io and io.open and load) then return end
	local probe = io.open("src/Client/ActionRowGate.lua", "r")
	if not probe then return end
	probe:close()
	local FakeGui = require(script.Parent.FakeGui)
	local L = require(Engine.Gameplay2Layout)
	ok(L.actionRowShown("playing") and L.actionRowShown(nil), "the round (and no phase yet) shows the row")
	ok(not L.actionRowShown("shop") and not L.actionRowShown("gameover"), "the Counter and Run Over do not")
	local env, st = FakeGui.env({})
	st.services.ReplicatedStorage = { WaitForChild = function()
		return { WaitForChild = function() return FakeGui.folder({ Gameplay2Layout = L }) end }
	end }
	local Gate = FakeGui.load("src/Client/ActionRowGate.lua", env)
	local function shown(inst) -- visible on screen: itself and every ancestor
		while inst do
			if inst.Visible == false then return false end
			inst = inst.Parent
		end
		return true
	end
	for _, sz in ipairs({ { 1920, 1080 }, { 1280, 720 }, { 844, 390 }, { 390, 844 } }) do
		local tag = sz[1] .. "x" .. sz[2]
		local r = L.rects(sz[1], sz[2])
		local root = FakeGui.new("Frame")
		local actions = FakeGui.new("Frame")
		actions.Name = "Actions"
		actions.Parent = root
		local words = {}
		for i, def in ipairs({ { "Play Hand", r.play }, { "Discard", r.discard } }) do
			local b = FakeGui.new("TextButton")
			b.Name = def[1]
			b.Parent = actions
			b.ZIndex = 40
			b.Position = env.UDim2.fromOffset(def[2].x, def[2].y)
			b.Size = env.UDim2.fromOffset(def[2].w, def[2].h)
			for _, n in ipairs({ "KitLabel", "PlateLabel", "FXLabel" }) do
				local l = FakeGui.new("TextLabel")
				l.Name = n
				l.Text = def[1]
				l.TextSize = 24
				l.ZIndex = 44
				l.Parent = b
				words[#words + 1] = l
			end
		end
		Gate.sync(actions, "playing")
		for _, w in ipairs(words) do ok(shown(w), tag .. ": " .. w.Parent.Name .. " " .. w.Name .. " shows in the round") end
		Gate.sync(actions, "shop")
		for _, w in ipairs(words) do ok(not shown(w), tag .. ": " .. w.Parent.Name .. " " .. w.Name .. " is hidden on the Counter") end
		actions.Visible = true -- another module turns it back on while the Counter is up
		for _, w in ipairs(words) do ok(not shown(w), tag .. ": " .. w.Name .. " stays hidden when something shows the row off the table") end
		Gate.sync(actions, "playing")
		for _, w in ipairs(words) do ok(shown(w), tag .. ": " .. w.Name .. " is back for the next round") end
		-- Run Over has the row parked: the gate never un-parks it
		actions.Visible = false
		actions:SetAttribute("RunOverParked", true)
		Gate.sync(actions, "playing")
		ok(actions.Visible == false, tag .. ": a parked row stays hidden")
		actions:SetAttribute("RunOverParked", nil)
		actions.Visible = true
		Gate.sync(actions, "gameover")
		ok(not shown(words[1]), tag .. ": Run Over hides the words")
	end
	local f = io.open("src/Client/Gameplay2.lua", "r")
	local src = f:read("a"); f:close()
	ok(src:find("ActionRowGate", 1, true) ~= nil and src:find("lastState and lastState.phase) end)", 1, true) ~= nil, "Gameplay2.update runs the gate on every state push")
end })

return tests
