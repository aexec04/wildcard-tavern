-- Rank and Suit plates (Engine/SortPlateRules, Client/SortToggle, Client/SortPlateChrome, Client/SortPlateGroup): each is one clean plate with
-- the icon and the word side by side, no divider bar, no second frame, in the loading state and the loaded state, at desktop and phone sizes.
-- The live Client files are built on FakeGui; the sizes come from Gameplay2Layout.rects, the same function the table uses.
local tests = {}

local function expectTrue(v, msg) if not v then error(msg or "expected true", 2) end end
local function expectEqual(a, b, msg) if a ~= b then error((msg or "expected equal") .. ": got " .. tostring(a) .. ", wanted " .. tostring(b), 2) end end

local ENGINE = script.Parent.Parent.Engine
local Rules = require(ENGINE.SortPlateRules)

local SIZES = { { 1920, 1080 }, { 1280, 720 }, { 1024, 768 }, { 844, 390 }, { 800, 450 }, { 667, 375 }, { 390, 844 } }

table.insert(tests, { name = "SortPlateRules: the pill chrome is only for the unplated, unsplit chip; a plate shows the flat stand-in only until its picture has loaded", fn = function()
	local c = Rules.chip({})
	expectTrue(c.track and c.ring and c.divider, "the plain hub chip keeps its track, ring and divider")
	c = Rules.chip({ flat = true })
	expectTrue(c.track and not c.ring and not c.divider, "the flat pill has no ring or divider")
	c = Rules.chip({ split = true })
	expectTrue(not c.track and not c.ring and not c.divider, "split plates have no shared pill and no divider")
	c = Rules.chip({ plated = true })
	expectTrue(not c.track and not c.ring and not c.divider, "a plate behind the toggle has no pill and no divider")
	c = Rules.chip({ split = true, flat = true, plated = true })
	expectTrue(not c.divider and not c.ring and not c.track, "any plated mode kills the bar")
	for _, state in ipairs({ "loading", "failed", false }) do
		local p = Rules.plate(true, state or nil, false)
		expectTrue(p.flatFill and p.goldFrame and p.pickLine, tostring(state) .. ": one flat plate with its gold edge")
	end
	local p = Rules.plate(true, "loaded", true)
	expectTrue(not p.flatFill and not p.goldFrame and not p.pickLine, "loaded: the picture alone, no second frame, no extra stroke")
	expectTrue(p.wordGold and not Rules.plate(true, "loaded", false).wordGold, "the picked word is gold")
	local a, b = Rules.wordColor(false), Rules.wordColor(true)
	expectTrue(a[1] == 250 and b[1] == 240, "cream idle, gold picked")
end })

table.insert(tests, { name = "Sort plates: from the live table layout, Rank and Suit are two separate plates and the glyph then word group sits inside each, never overlapping, at desktop and phone sizes", fn = function()
	if not (io and io.open) then return end
	local I = require(ENGINE.IconLabelLayout)
	local L = require(ENGINE.Gameplay2Layout)
	local f = io.open("src/Client/SortPlateGroup.lua", "r")
	if not f then return end
	local G = assert(load(f:read("*a"), "SortPlateGroup"))(); f:close()
	for _, sz in ipairs(SIZES) do
		local r = L.rects(sz[1], sz[2])
		local tag = sz[1] .. "x" .. sz[2]
		expectTrue(r.sortRank.x + r.sortRank.w <= r.sortSuit.x, tag .. ": Rank and Suit are separate plates with a gap, not two halves of one")
		for _, k in ipairs({ "sortRank", "sortSuit" }) do
			local w, h = math.floor(r[k].w), math.floor(r[k].h)
			expectTrue(h >= 44 and w >= 44, tag .. " " .. k .. ": a 44 px touch plate")
			for _, size in ipairs({ 14, 18, 22 }) do
				local g = G.layout(w, h, 4 * size * 0.56, size, I)
				expectTrue(I.inside(w, h, g), tag .. " " .. k .. " " .. size .. ": icon and word inside the plate")
				expectTrue(g.label.x >= g.icon.x + g.icon.w, tag .. " " .. k .. " " .. size .. ": the word starts right of the icon")
			end
		end
	end
end })

-- the live SortToggle (the file the game runs) beside the live SortPlateChrome, a stub kit that behaves like TavernKit.painted (PaintState)
local function live(mode)
	local FakeGui = require(script.Parent.FakeGui)
	local stubs = {}
	local env, st = FakeGui.env({ stubs = stubs })
	local baseRGB = env.Color3.fromRGB -- the fake Color3 has no Lerp: SortToggle mixes the picked tone with it
	env.Color3.fromRGB = function(r, g, b)
		local c = baseRGB(r, g, b)
		c.Lerp = function(a, o, k) return baseRGB((a.R + (o.R - a.R) * k) * 255, (a.G + (o.G - a.G) * k) * 255, (a.B + (o.B - a.B) * k) * 255) end
		return c
	end
	local Colors = { fill = { 70, 48, 28 }, hover = { 90, 62, 36 }, inner = { 200, 160, 80 }, outer = { 20, 12, 6 }, text = { 240, 230, 210 } }
	local folder = FakeGui.folder({
		HudStyle = { buttonPalette = function() return Colors end, velvetPlate = function() return nil end },
		SortPlateRules = Rules,
	})
	st.services.ReplicatedStorage = { WaitForChild = function() return { WaitForChild = function() return folder end } end }
	stubs.HudTheme = { skin = function() return { colors = {} } end, setId = function() return "classic" end, onSkin = function() end }
	local labelTop = {}
	stubs.ButtonLabelTop = { attach = function(b)
		local kl = FakeGui.new("TextLabel"); kl.Name = "KitLabel"; kl.Text = b.Text; kl.Parent = b
		b.TextTransparency, b.TextStrokeTransparency = 1, 1 -- what the real helper does: the button's own copy is hidden
		labelTop[#labelTop + 1] = b
		return kl
	end }
	local kit = {}
	function kit.paintedButton(b)
		b:SetAttribute("PaintState", "loading")
		local img = FakeGui.new("ImageLabel"); img.Name = b.Name .. "Paint"; img.Parent = b.Parent
		b.BackgroundTransparency = 1
		return img
	end
	function kit.icon(b, name)
		local ic = FakeGui.new("ImageLabel"); ic.Name = "KitIcon"; ic.Parent = b
		return ic
	end
	local SortToggle = FakeGui.load("src/Client/SortToggle.lua", env)
	local Chrome = FakeGui.load("src/Client/SortPlateChrome.lua", env)
	local host = FakeGui.new("Frame")
	local picks = {}
	local t = SortToggle.build(host, function(m) picks[#picks + 1] = m end)
	if mode == "split" then
		t.frame:SetAttribute("Flat", true)
		t.frame:SetAttribute("Split", true)
		for _, nm in ipairs({ "SortRank", "SortSuit" }) do
			local b = t.frame:FindFirstChild(nm)
			Chrome.dress(b, nm, 6, kit, nil)
		end
		Chrome.show(t.frame:FindFirstChild("SortRank"), true)
		Chrome.show(t.frame:FindFirstChild("SortSuit"), true)
	elseif mode == "plated" then
		t.frame:SetAttribute("Plated", true)
	end
	return { toggle = t, frame = t.frame, Chrome = Chrome, labelTop = labelTop, kit = kit }
end

table.insert(tests, { name = "Sort plates, loading state (live SortToggle and SortPlateChrome): no divider, one flat plate with one gold edge, the word drawn once", fn = function()
	if not (io and io.open) then return end
	local s = live("split")
	local div = s.frame:FindFirstChild("Divider")
	expectTrue(div and div.Visible == false, "the divider bar is off")
	expectTrue(s.frame:FindFirstChild("ToggleOuter").Visible == false, "the outer ring is off")
	expectEqual(s.frame.BackgroundTransparency, 1, "no shared track behind the two plates")
	for _, nm in ipairs({ "SortRank", "SortSuit" }) do
		local b = s.frame:FindFirstChild(nm)
		expectEqual(b:GetAttribute("PaintState"), "loading", nm .. " is loading")
		expectTrue(b:FindFirstChild("LoadFill").Visible, nm .. ": the flat plate stands in while the picture loads")
		expectTrue(b:FindFirstChild("GoldFrame").Visible, nm .. ": with its gold edge")
		expectTrue(b:FindFirstChild("GoldInner") == nil and b:FindFirstChild("GoldDiamond") == nil, nm .. ": no inner line or diamonds to cross the word")
		expectEqual(b.TextTransparency, 1, nm .. ": the button's own copy of the word is hidden, only KitLabel draws it")
		expectTrue(b:FindFirstChild("KitLabel") ~= nil and b:FindFirstChild("KitIcon") ~= nil, nm .. ": one icon and one word")
		local n = 0
		for _, c in ipairs(b:GetChildren()) do if c.Name == "KitLabel" then n = n + 1 end end
		expectEqual(n, 1, nm .. ": the word exists once")
	end
end })

table.insert(tests, { name = "Sort plates, loaded state: the painted picture alone (no LoadFill, no gold frame, no pick stroke), picked word gold, the failed picture falls back to the flat plate", fn = function()
	if not (io and io.open) then return end
	local s = live("split")
	local rank, suit = s.frame:FindFirstChild("SortRank"), s.frame:FindFirstChild("SortSuit")
	rank:SetAttribute("PaintState", "loaded")
	suit:SetAttribute("PaintState", "loaded")
	s.toggle.setMode("rank")
	for _, b in ipairs({ rank, suit }) do
		expectEqual(b:FindFirstChild("LoadFill").Visible, false, b.Name .. ": the stand-in is gone once the picture is up")
		expectEqual(b:FindFirstChild("GoldFrame").Visible, false, b.Name .. ": so is the second frame")
		expectEqual(b:FindFirstChild("PickLine").Enabled, false, b.Name .. ": and the extra stroke")
		expectEqual(b.BackgroundTransparency, 1, b.Name .. ": the button itself draws no fill over the picture")
	end
	expectEqual(rank.TextColor3.R, 240 / 255, "the picked word is gold") -- FakeGui Color3 keeps r, g, b as 0 to 1
	expectEqual(suit.TextColor3.R, 250 / 255, "the idle word is cream")
	expectEqual(s.frame:FindFirstChild("Divider").Visible, false, "still no divider")
	suit:SetAttribute("PaintState", "failed")
	expectTrue(suit:FindFirstChild("LoadFill").Visible and suit:FindFirstChild("GoldFrame").Visible, "a picture that failed leaves the flat plate, never bare text")
	-- leaving the table phase hides everything the plates draw themselves
	s.Chrome.show(rank, false)
	expectTrue(rank:FindFirstChild("KitLabel").Visible == false and rank:FindFirstChild("KitIcon").Visible == false and rank:FindFirstChild("LoadFill").Visible == false, "off the table nothing of the plate chrome stays")
end })

table.insert(tests, { name = "Sort toggle: the plain hub chip keeps its divider, but a plate behind the toggle (PlayPlates) draws no divider, ring or track over it", fn = function()
	if not (io and io.open) then return end
	local chip = live("chip")
	expectTrue(chip.frame:FindFirstChild("Divider").Visible, "the unplated chip has its divider between Rank and Suit")
	local plated = live("plated")
	expectEqual(plated.frame:FindFirstChild("Divider").Visible, false, "no bar through the painted plate")
	expectEqual(plated.frame:FindFirstChild("ToggleOuter").Visible, false, "no ring")
	expectEqual(plated.frame.BackgroundTransparency, 1, "no track")
	plated.frame:SetAttribute("Plated", nil)
	expectTrue(plated.frame:FindFirstChild("Divider").Visible, "the divider returns with the flat fallback")
end })

table.insert(tests, { name = "Sort plates: Gameplay2 hands the dressing to SortPlateChrome, TavernKit reports PaintState, PlayPlates marks the toggle plated", fn = function()
	if not (io and io.open) then return end
	local function read(p) local f = assert(io.open(p, "r")); local s = f:read("*a"); f:close(); return s end
	local g2, kit, pp = read("src/Client/Gameplay2.lua"), read("src/Client/TavernKit.lua"), read("src/Client/PlayPlates.lua")
	expectTrue(g2:find("SortChrome.dress", 1, true) ~= nil and g2:find('Instance.new("UIStroke"); gs', 1, true) == nil, "Gameplay2 no longer draws its own gold frame over the painted plate")
	expectTrue(kit:find('SetAttribute("PaintState"', 1, true) ~= nil, "TavernKit.painted reports loading, loaded or failed")
	expectTrue(pp:find('SetAttribute("Plated"', 1, true) ~= nil, "PlayPlates tells the toggle a plate sits behind it")
end })

return tests
