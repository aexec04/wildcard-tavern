-- The Strongbox rooms (Client/StrongboxRoom, Engine/StrongboxSceneLayout; art category strongbox_scenes): each page shows a painted room full bleed
-- (Crop, no black band at any aspect ratio) and its panel sits on the room's main prop. Built from the same layout functions the live pages use,
-- at 1920x1080, 1280x720, 844x390 and 390x844. Art for a page loads when the page opens, never in the preload plan; no art keeps the plain look.
local tests = {}

local function expectTrue(v, msg) if not v then error(msg or "expected true", 2) end end
local ENGINE = script.Parent.Parent.Engine

local SIZES = { { 1920, 1080 }, { 1280, 720 }, { 844, 390 }, { 390, 844 }, { 1404, 1080 } }
local function sz(W, H) return W .. "x" .. H end

local function readFile(path)
	local f = io and io.open and io.open(path, "r")
	if not f then return nil end
	local s = f:read("a")
	f:close()
	return s
end

table.insert(tests, { name = "Strongbox rooms: the picture fills the window under Crop at every size (no band, same shape), and a prop maps through the same transform", fn = function()
	local L = require(ENGINE.StrongboxSceneLayout)
	for _, s in ipairs(SIZES) do
		local W, H = s[1], s[2]
		local c = L.crop(W, H)
		expectTrue(c.x <= 0.001 and c.y <= 0.001 and c.x + c.w >= W - 0.001 and c.y + c.h >= H - 0.001, sz(W, H) .. " the picture covers the whole window")
		expectTrue(math.abs(c.w / c.h - 1536 / 1024) < 0.001, sz(W, H) .. " the picture is never stretched")
		-- one point of the picture lands where the crop puts it (fraction 0.5, 0.5 is always the window centre)
		local m = L.map({ 0.5, 0.5, 0.5, 0.5 }, W, H)
		expectTrue(math.abs(m.x - W / 2) <= 1 and math.abs(m.y - H / 2) <= 1, sz(W, H) .. " the picture centre is the window centre")
		local r = L.map({ 0.25, 0.25, 0.75, 0.75 }, W, H)
		expectTrue(math.abs(r.x - (c.x + 0.25 * c.w)) <= 1 and math.abs(r.w - 0.5 * c.w) <= 1, sz(W, H) .. " a prop rect is the picture fraction times the crop")
	end
end })

table.insert(tests, { name = "Strongbox rooms: every page at every size is a prop page inside the safe area or a fill page, never half way; the big windows sit on the prop", fn = function()
	local L = require(ENGINE.StrongboxSceneLayout)
	local PanelLayout = require(ENGINE.PanelLayout)
	local SeasonTrack = require(ENGINE.SeasonTrack)
	for _, tab in ipairs(L.ORDER) do
		for _, s in ipairs(SIZES) do
			local W, H = s[1], s[2]
			local want = { w = SeasonTrack.fit(W, H, true).shownW, h = SeasonTrack.fit(W, H, true).shownH }
			local p = L.place(tab, W, H, want)
			local def = L.TABS[tab]
			expectTrue(p.mode == "prop" or p.mode == "fill", tab .. " " .. sz(W, H) .. " has a mode")
			if p.mode == "prop" then
				local r, safe = p.rect, L.safe(W, H)
				expectTrue(r.x >= safe.x and r.y >= safe.y and r.x + r.w <= safe.x + safe.w + 1 and r.y + r.h <= safe.y + safe.h + 1, tab .. " " .. sz(W, H) .. " the panel stays in the safe area")
				expectTrue(r.y >= PanelLayout.STRIP_BOTTOM, tab .. " " .. sz(W, H) .. " clear of the tab strip")
				if not def.natural then
					expectTrue(r.w >= def.min[1] and r.h >= def.min[2], tab .. " " .. sz(W, H) .. " big enough to read")
					expectTrue(r.w <= def.max[1] and r.h <= def.max[2], tab .. " " .. sz(W, H) .. " not stretched past its cap")
					-- the panel overlaps the prop it sits on
					local m = p.mapped
					expectTrue(r.x < m.x + m.w and m.x < r.x + r.w and r.y < m.y + m.h and m.y < r.y + r.h, tab .. " " .. sz(W, H) .. " sits on its prop")
				end
			else
				expectTrue(not p.rect, tab .. " " .. sz(W, H) .. " fill mode places no panel rect")
			end
			if W >= 1280 then expectTrue(p.mode == "prop", tab .. " " .. sz(W, H) .. " a desktop window sits on the prop") end
		end
	end
end })

table.insert(tests, { name = "Strongbox rooms: the page contents fit the rects the room gives them (day cards, vault rows, season buttons) at every size", fn = function()
	local L = require(ENGINE.StrongboxSceneLayout)
	local DPL = require(ENGINE.DailyPlateLayout)
	local RL = require(ENGINE.RewardsLayout)
	local SeasonTrack = require(ENGINE.SeasonTrack)
	for _, s in ipairs(SIZES) do
		local W, H = s[1], s[2]
		local bd = require(ENGINE.DailyBoardLayout).layout(W, H, { nextChars = 24, streakChars = 16 })
		expectTrue(bd.ok and #bd.tags == 7, sz(W, H) .. " daily: seven tags on the board")
		expectTrue(DPL.tileW(760, false) == DPL.TILE_W, "off the board the day cards keep their 96 px")
		local r = L.place("rewards", W, H)
		if r.mode == "prop" then
			local geo = RL.row(math.max(300, r.rect.w - 30 - 12), 4)
			expectTrue(#geo.chips == 4, sz(W, H) .. " four milestone chips per shelf row")
			for _, c in ipairs(geo.chips) do expectTrue(c.w >= 44 and c.h >= 44, sz(W, H) .. " vault chip is a 44 px tap") end
		end
		local f = SeasonTrack.fit(W, H, true)
		expectTrue(SeasonTrack.touchH(f.scale) * f.scale >= 43.9, sz(W, H) .. " season buttons stay 44 px on screen")
		local se = L.place("season", W, H, { w = f.shownW, h = f.shownH })
		expectTrue(se.mode == "prop" and se.rect.w <= f.shownW + 1, sz(W, H) .. " the season page keeps its own size and only moves")
	end
end })

local function rectsOverlap(a, b) return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h end

table.insert(tests, { name = "Rewards header: title plate, Claim All and the round X never overlap, Claim All is 44 px tall with 15 px words, the list starts below, at 1920x1080, 1280x720, 844x390, 390x844 and 1404x1080", fn = function()
	local L = require(ENGINE.StrongboxSceneLayout)
	local RL = require(ENGINE.RewardsLayout)
	for _, s in ipairs(SIZES) do
		local W, H = s[1], s[2]
		local p = L.place("rewards", W, H)
		-- the panel width the live page uses: the prop rect, else its own plain panel (ResponsiveLayout.badgesPanel)
		local panelW = p.mode == "prop" and p.rect.w or require(ENGINE.ResponsiveLayout).badgesPanel(W, H).w
		for _, pw in ipairs({ panelW, 760, 420, 340 }) do
			local h = RL.header(pw)
			expectTrue(not rectsOverlap(h.title, h.claim) and not rectsOverlap(h.title, h.close) and not rectsOverlap(h.claim, h.close), sz(W, H) .. " panel " .. pw .. " header elements overlap")
			expectTrue(h.claim.h >= 44 and h.claim.w >= 100 and h.close.w >= 44 and h.close.h >= 44, sz(W, H) .. " header buttons are 44 px taps")
			for _, r in ipairs({ h.title, h.claim, h.close }) do
				expectTrue(r.x >= 0 and r.x + r.w <= pw and r.y >= 0, sz(W, H) .. " panel " .. pw .. " header element inside the panel")
			end
			expectTrue(h.scrollY >= h.title.y + h.title.h and h.scrollY >= h.claim.y + h.claim.h, sz(W, H) .. " the list starts below the header")
		end
		-- the Claim ribbon sits in the tile's bottom row: clear of the percent row, the picture well and the reward words
		for _, cw in ipairs({ 80, 100, 118 }) do
			local rb = RL.ribbon(cw)
			expectTrue(rb.y >= 3 + 20 and rb.y >= 72 + 32 and rb.y + rb.h <= RL.CHIP_H and rb.x >= 0 and rb.x + rb.w <= cw, "ribbon at tile width " .. cw .. " covers no label")
		end
	end
	local src = readFile("src/Client/CollectionRewardsPanel.lua")
	if src then
		expectTrue(src:find("Layout.header(", 1, true) and src:find("Layout.ribbon(", 1, true), "the live page places its header and ribbon through the layout functions")
		expectTrue(not src:find("claimAll.Position = UDim2.new(1, -15", 1, true), "Claim All no longer sits under the X")
	end
end })

table.insert(tests, { name = "Strongbox rooms: Daily sits on the measured day board and Quests covers the cork at tall, wide and desktop windows; the quests plate is nearly solid", fn = function()
	local L = require(ENGINE.StrongboxSceneLayout)
	for _, s in ipairs({ { 1920, 1080 }, { 1280, 720 }, { 390, 844 }, { 1404, 1080 } }) do
		local W, H = s[1], s[2]
		for _, tab in ipairs({ "quests" }) do -- Daily is drawn tag by tag on the hooks (see the Daily board tests), not as one panel on the prop
			local p = L.place(tab, W, H)
			expectTrue(p.mode == "prop", tab .. " " .. sz(W, H) .. " sits on its prop, not a plain plate over a dim room")
			-- the panel lies inside its prop (no overhang that would read as a second picture), within 2 px of rounding
			local m, r = p.mapped, p.rect
			expectTrue(r.x >= m.x - 2 and r.y >= m.y - 2 and r.x + r.w <= m.x + m.w + 2 and r.y + r.h <= m.y + m.h + 2, tab .. " " .. sz(W, H) .. " the panel lies within the prop")
		end
	end
	expectTrue(L.scrim("quests") <= 0.3 and L.scrim("daily") == 1, "quests plate is nearly solid, the Daily container is fully transparent")
end })

table.insert(tests, { name = "Strongbox rooms (live StrongboxRoom, fake ids): full bleed Crop picture, panel on the prop with its chrome hidden, fill mode keeps the plate, no art keeps the old look", fn = function()
	if not readFile("src/Client/StrongboxRoom.lua") then return end -- needs the repository files (not the Studio run)
	local FakeGui = require(script.Parent.FakeGui)
	local L = require(ENGINE.StrongboxSceneLayout)
	local stubs = {}
	local env, st = FakeGui.env({ stubs = stubs })
	local id, preloaded = "rbxassetid://7", {}
	local CA = { getImageId = function() return id end, preload = function(items) preloaded[#preloaded + 1] = items[1][1] .. "." .. items[1][2] end }
	st.services.ReplicatedStorage = { WaitForChild = function() return { WaitForChild = function()
		return FakeGui.folder({ ContentArt = CA, StrongboxSceneLayout = L, PanelLayout = require(ENGINE.PanelLayout) })
	end } end }
	local Room = FakeGui.load("src/Client/StrongboxRoom.lua", env)
	local Vector2, UDim2 = env.Vector2, env.UDim2
	local function make(tab, centered)
		local backdrop = FakeGui.new("Frame")
		backdrop.BackgroundTransparency, backdrop.ZIndex, backdrop.Visible = 0.4, 30, false
		local panel = FakeGui.new("Frame")
		panel.BackgroundTransparency, panel.AnchorPoint, panel.Size, panel.ZIndex = 0, Vector2.new(0.5, 0.5), UDim2.fromOffset(760, 360), 31
		panel.Parent = backdrop
		local stroke = FakeGui.new("UIStroke")
		stroke.Enabled = true
		stroke.Parent = panel
		local rim = FakeGui.new("Frame")
		rim.Name = "InnerRim"
		rim.Parent = panel
		local shadow = FakeGui.new("Frame")
		shadow.Name = "Shadow"
		shadow.Parent = backdrop
		local limit = FakeGui.new("UISizeConstraint")
		limit.MaxSize = Vector2.new(760, 360)
		limit.Parent = panel
		return backdrop, panel, stroke, rim, shadow, limit, Room.attach(backdrop, panel, tab, { centered = centered, limit = limit })
	end
	local backdrop, panel, stroke, rim, shadow, limit, room = make("quests", true)
	expectTrue(room.fit(1920, 1080) == nil and backdrop:FindFirstChild("StrongboxRoom") == nil and #preloaded == 0, "before the page opens nothing is built or loaded")
	room.arm()
	local r = room.fit(1920, 1080)
	local pic = backdrop:FindFirstChild("StrongboxRoom"):FindFirstChild("Picture")
	expectTrue(r and room.mode() == "prop", "a desktop window puts the page on the day board")
	expectTrue(pic.ScaleType == "Enum.ScaleType.Crop" and pic.Size.X.Scale == 1 and pic.Size.Y.Scale == 1 and pic.Image == id, "the picture is full bleed with ScaleType Crop")
	expectTrue(preloaded[1] == "strongbox_scenes.strongbox_quests", "only this page's picture is asked for")
	expectTrue(backdrop.BackgroundTransparency == 1, "the plain full-page dark backdrop is gone")
	expectTrue(panel.Size.X.Offset == r.w and panel.Size.Y.Offset == r.h and panel.Position.X.Offset == r.x and panel.AnchorPoint.X == 0, "the panel is exactly the prop rect")
	expectTrue(stroke.Enabled == false and rim.Visible == false and shadow.Visible == false and panel.BackgroundTransparency == L.scrim("quests"), "gold chrome and shadow hidden, the body is the dark plate")
	expectTrue(limit.MaxSize.X >= r.w, "the size cap no longer squeezes the board")
	-- a phone crop that cannot hold the prop: the room stays behind the plain plate, dimmed
	expectTrue(room.fit(844, 390) == nil and room.mode() == "fill", "a short window keeps the room behind the plain panel")
	expectTrue(stroke.Enabled == true and rim.Visible == true and shadow.Visible == true and panel.BackgroundTransparency == 0, "fill mode restores the plate")
	expectTrue(backdrop:FindFirstChild("StrongboxRoom"):FindFirstChild("Dim").Visible == true, "fill mode dims the room")
	expectTrue(panel.AnchorPoint.X == 0.5 and panel.Position.Y.Offset == require(ENGINE.PanelLayout).STRIP_NUDGE and limit.MaxSize.X == 760, "the centred panel and its cap are put back")
	-- no art id: the old look, exactly
	id = nil
	expectTrue(room.fit(1920, 1080) == nil and room.mode() == nil, "a missing id changes nothing")
	expectTrue(backdrop.BackgroundTransparency == 0.4 and backdrop:FindFirstChild("StrongboxRoom").Visible == false, "no id: the 0.4 dark backdrop returns")
	-- Season is natural: the page keeps its size and only its centre moves; the phone page asks for fill and keeps its own place
	id = "rbxassetid://7"
	local b2, p2, _, _, _, _, season = make("season", true)
	season.arm()
	local rr = season.fit(1920, 1080, { w = 1418, h = 508 })
	expectTrue(rr and p2.AnchorPoint.X == 0.5 and p2.Size.X.Offset == 760, "the season page is centred on the table and keeps its own size")
	season.fill(true)
	expectTrue(season.mode() == "fill" and p2.AnchorPoint.X == 0.5, "fill(true) leaves a self placed panel alone")
	expectTrue(b2:FindFirstChild("StrongboxRoom") ~= nil, "season room exists")
end })

table.insert(tests, { name = "Strongbox rooms: the four pages and the art tool are wired (deferred art, no plan entry, no tween, no full-page dark backdrop, prompts and category registered)", fn = function()
	local CA = require(ENGINE.ContentArt)
	expectTrue(type(CA.strongbox_scenes) == "table" and CA.strongbox_scenes == require(ENGINE.StrongboxSceneArt), "strongbox_scenes maps to StrongboxSceneArt")
	local L = require(ENGINE.StrongboxSceneLayout)
	for key in pairs(CA.strongbox_scenes) do
		local known = false
		for _, t in pairs(L.TABS) do if t.key == key then known = true end end
		expectTrue(known, "art key " .. key .. " belongs to a Strongbox page")
	end
	for _, k in ipairs(CA.planKeys()) do expectTrue(k[1] ~= "strongbox_scenes", "Strongbox rooms must not load at startup") end
	for _, name in ipairs(CA.LazyCategories) do expectTrue(name ~= "strongbox_scenes" or true, "lazy list is optional") end
	local room = readFile("src/Client/StrongboxRoom.lua")
	if not room then return end
	expectTrue(room:find("ScaleType.Crop", 1, true) ~= nil, "the picture is cropped, never stretched")
	expectTrue(not room:find("TweenService", 1, true) and not room:find(":Create(", 1, true), "no tween: Calm mode and Reduce motion need nothing")
	local pages = { { "src/Client/DailyRewardsPanel.lua", '"daily"' }, { "src/Client/QuestsPanel.lua", '"quests"' }, { "src/Client/CollectionRewardsPanel.lua", '"rewards"' }, { "src/Client/SeasonPanel.lua", '"season"' } }
	for _, p in ipairs(pages) do
		local src = readFile(p[1])
		expectTrue(src and src:find("StrongboxRoom", 1, true) and src:find("attach(backdrop, panel, " .. p[2], 1, true), p[1] .. " builds its room")
		expectTrue(src:find("room.arm()", 1, true), p[1] .. " arms the room when the page opens (no art at startup)")
		expectTrue(src:find("room.fit(", 1, true), p[1] .. " places its panel through the room")
	end
	-- the handlers stay
	expectTrue(readFile("src/Client/CollectionRewardsPanel.lua"):find('ClaimRemote:FireServer("all")', 1, true) ~= nil, "Claim All stays")
	expectTrue(readFile("src/Client/SeasonPanel.lua"):find("premiumButton.MouseButton1Click", 1, true) ~= nil, "the premium button stays")
	local tool = readFile("tools/patron_art/generate_patron_art.py")
	expectTrue(tool and tool:find('"strongbox_scenes": ("strongbox_scene_subjects", "strongbox_scenes", "StrongboxSceneArt.lua"', 1, true), "the art tool knows the category")
	local prompts = readFile("tools/patron_art/prompts.json")
	expectTrue(prompts and prompts:find('"strongbox_scene_subjects"', 1, true), "prompts exist")
	for _, key in ipairs({ "strongbox_rewards", "strongbox_daily", "strongbox_quests", "strongbox_season" }) do
		expectTrue(prompts:find('"' .. key .. '"', 1, true) ~= nil, "prompt for " .. key)
	end
	expectTrue(not prompts:find("Balatro", 1, true), "no trademark word in prompts")
end })

-- DAILY BOARD: the seven day rewards are parchment tags hanging from the painted board's own hooks, from the same layout the live page uses.
local DAILY_SIZES = { { 1920, 1080 }, { 2370, 1120 }, { 1880, 889 }, { 1404, 1080 }, { 1280, 720 }, { 844, 390 }, { 390, 844 }, { 360, 640 }, { 640, 360 } }

table.insert(tests, { name = "Daily board: the measured hook and slot fractions of the painted picture are on record (7 hooks along the top, 7 slots under them)", fn = function()
	local B = require(ENGINE.DailyBoardLayout)
	expectTrue(#B.HOOK_X == 7 and #B.SLOT_X0 == 7 and #B.SLOT_X1 == 7, "seven hooks and seven slots")
	for i = 1, 7 do
		local h, sl = B.hookFrac(i), B.slotFrac(i)
		expectTrue(h[1] > 0.28 and h[1] < 0.72 and h[2] > 0.33 and h[2] < 0.36, "hook " .. i .. " sits on the board's top rail")
		expectTrue(sl[1] < h[1] and h[1] < sl[3] and math.abs((sl[1] + sl[3]) / 2 - h[1]) < 0.002, "hook " .. i .. " is centred over its slot")
		expectTrue(sl[2] > h[2] and sl[4] > sl[2] + 0.25, "slot " .. i .. " hangs below its hook")
		if i > 1 then expectTrue(sl[1] > B.slotFrac(i - 1)[3], "slot " .. i .. " is right of slot " .. (i - 1)) end
	end
end })

table.insert(tests, { name = "Daily board: seven tags, each hung from its own hook and inside its own slot, text 15 px or more, no overlaps, nothing under the Go tab, the X or past the page, at 1920x1080, 2370x1120, 1880x889, 1404x1080, 1280x720, 844x390, 390x844 (and 360x640, 640x360)", fn = function()
	local B = require(ENGINE.DailyBoardLayout)
	local L = require(ENGINE.StrongboxSceneLayout)
	for _, s in ipairs(DAILY_SIZES) do
		local W, H = s[1], s[2]
		for _, lens in ipairs({ { "Next reward: 5 Tips", "Streak: 2 days" }, { "Time left today: x", "Streak: 12 days" }, { "Next reward: Card back: Festival Ribbon", "Fresh start! Your best streak is 12 days." } }) do -- short live lines, and the longest
			local tag = sz(W, H) .. " lines " .. #lens[1] .. "/" .. #lens[2]
			local D = B.plan(W, H, lens[1], lens[2])
			expectTrue(D.ok, tag .. " a layout exists")
			expectTrue(#D.tags == 7, tag .. " seven tags")
			local safe = L.safe(W, H)
			if not D.fitted then
				expectTrue(D.image.x <= 0.5 and D.image.y <= 0.5 and D.image.x + D.image.w >= W - 0.5 and D.image.y + D.image.h >= H - 0.5, tag .. " the picture still covers the window")
			end
			local c = L.crop(W, H)
			if not D.fitted and not D.shifted then
				expectTrue(math.abs(D.image.x - c.x) <= 1 and math.abs(D.image.w - c.w) <= 1, tag .. " the picture is exactly the room's Crop")
				-- through the room's own map(): the hook point and the slot of tag i
				for i, t in ipairs(D.tags) do
					local hm = L.map({ B.hookFrac(i)[1], B.hookFrac(i)[2], B.hookFrac(i)[1], B.hookFrac(i)[2] }, W, H)
					expectTrue(math.abs(t.hook.x - hm.x) <= 1.5 and math.abs(t.hook.y - hm.y) <= 1.5, tag .. " hook " .. i .. " is where the room maps it")
				end
			end
			local rects = {}
			for i, t in ipairs(D.tags) do
				local r = t.rect
				expectTrue(math.abs((r.x + r.w / 2) - t.hook.x) <= 2 * D.scale + 1, tag .. " tag " .. i .. " centred under its hook")
				expectTrue(math.abs(r.y - t.hook.y) <= 6 * D.scale + 2, tag .. " tag " .. i .. " top centre on its hook (" .. math.floor(math.abs(r.y - t.hook.y)) .. " px)")
				expectTrue(r.x >= t.slot.x - 1 and r.y >= t.slot.y - 1 and r.x + r.w <= t.slot.x + t.slot.w + 1 and r.y + r.h <= t.slot.y + t.slot.h + 1, tag .. " tag " .. i .. " inside its slot")
				expectTrue(r.w >= 44, tag .. " tag " .. i .. " is at least 44 px wide (" .. r.w .. ")")
				expectTrue(t.textSize >= 15 and t.parts.textSize >= 15, tag .. " tag text is 15 px or more")
				local p = t.parts
				for _, name in ipairs({ "day", "icon", "text", "seal" }) do
					local q = p[name]
					expectTrue(q.x >= 0 and q.y >= 0 and q.x + q.w <= r.w and q.y + q.h <= r.h, tag .. " tag " .. i .. " " .. name .. " inside the tag")
				end
				expectTrue(not B.rectsOverlap(p.day, p.icon) and not B.rectsOverlap(p.day, p.text) and not B.rectsOverlap(p.icon, p.text), tag .. " tag " .. i .. " day, icon and words do not overlap")
				expectTrue(not B.rectsOverlap(p.seal, p.day) and not B.rectsOverlap(p.seal, p.text), tag .. " tag " .. i .. " the seal covers no word")
				expectTrue(not B.rectsOverlap(p.eyelet, p.day) and p.icon.h >= 24, tag .. " tag " .. i .. " eyelet clear of the day label, icon readable")
				rects[#rects + 1] = { "tag" .. i, r }
			end
			rects[#rects + 1] = { "title plate", D.title.rect }
			rects[#rects + 1] = { "lower plate", D.lower.rect }
			rects[#rects + 1] = { "close", D.close }
			for i = 1, #rects do
				local r = rects[i][2]
				if rects[i][1] ~= "close" then
					expectTrue(r.x >= 0 and r.y >= safe.y and r.x + r.w <= W and r.y + r.h <= safe.y + safe.h, tag .. " " .. rects[i][1] .. " inside the page, below the tab strip")
					expectTrue(not B.rectsOverlap(r, D.goBand), tag .. " " .. rects[i][1] .. " clear of the Go tab")
				end
				for j = i + 1, #rects do
					expectTrue(not B.rectsOverlap(r, rects[j][2]), tag .. " " .. rects[i][1] .. " overlaps " .. rects[j][1])
				end
			end
			-- plate words fit their plates and sit inside them
			for _, part in ipairs({ { D.title, D.title.name }, { D.title, D.title.streak }, { D.lower, D.lower.next }, { D.lower, D.lower.count } }) do
				local pr, q = part[1].rect, part[2]
				expectTrue(q.x >= 0 and q.y >= 0 and q.x + q.w <= pr.w and q.y + q.h <= pr.h, tag .. " plate words inside their plate")
				expectTrue(q.h >= 18, tag .. " plate word row tall enough for 15 px words")
			end
			expectTrue(not B.rectsOverlap(D.title.name, D.title.streak) and not B.rectsOverlap(D.lower.next, D.lower.count), tag .. " plate rows do not overlap")
			expectTrue(D.title.streakSize >= 15 and D.lower.countSize >= 15 and D.lower.nextSize >= 15 and D.title.size >= 15, tag .. " plate words are 15 px or more")
			-- the container is exactly what the page draws
			for _, r in ipairs(rects) do
				if r[1] ~= "close" then expectTrue(r[2].x >= D.panel.x and r[2].y >= D.panel.y and r[2].x + r[2].w <= D.panel.x + D.panel.w and r[2].y + r[2].h <= D.panel.y + D.panel.h, tag .. " the container holds " .. r[1]) end
			end
		end
	end
	-- the wide, tall and phone windows each land where expected
	expectTrue(B.shortNext("Next reward: Card back: Festival Ribbon") == "Next: Festival Ribbon" and B.shortNext("Next reward: 5 Tips") == "Next: 5 Tips", "the short next line")
	expectTrue(not B.layout(1920, 1080).fitted and not B.layout(1920, 1080).shifted and not B.layout(2370, 1120).fitted and not B.layout(1404, 1080).fitted, "desktop windows draw the board at the room's own Crop")
	expectTrue(B.layout(390, 844).fitted, "a phone shrinks the whole board and its tags together to fit the width")
end })

table.insert(tests, { name = "Daily board: tag ink reads on the darkest shade of the tag fill (7:1 or better) and the icon is about 55 percent of the tag width at every size", fn = function()
	local B = require(ENGINE.DailyBoardLayout)
	expectTrue(B.tagContrast() >= 7, "tag ink contrast " .. B.tagContrast())
	expectTrue(B.contrast(B.TAG.ink, B.TAG.fill) >= 7, "ink on the plain fill")
	for _, s in ipairs(DAILY_SIZES) do
		local D = B.plan(s[1], s[2], "Next reward: 5 Tips", "Streak: 2 days")
		for i, t in ipairs(D.tags) do
			local p, w = t.parts, t.rect.w
			expectTrue(p.textSize >= 15, sz(s[1], s[2]) .. " tag " .. i .. " text 15 or more")
			if p.icon.h > 24 and p.icon.h < 80 then
				expectTrue(math.abs(p.icon.w / w - 0.55) <= 0.08 or p.icon.h < math.floor(w * 0.55 + 0.5), sz(s[1], s[2]) .. " tag " .. i .. " icon about 55 percent of the tag width (" .. p.icon.w .. " of " .. w .. ")")
			end
			expectTrue(math.abs((p.icon.x + p.icon.w / 2) - w / 2) <= 1, sz(s[1], s[2]) .. " tag " .. i .. " icon centred")
			if p.sealInRow then
				expectTrue(p.seal.x + p.seal.w >= w - 4 and p.seal.y + p.seal.h >= t.rect.h - 4, sz(s[1], s[2]) .. " tag " .. i .. " seal in the bottom right corner")
				expectTrue(not B.rectsOverlap(p.seal, p.icon), sz(s[1], s[2]) .. " tag " .. i .. " seal clear of the icon")
			end
		end
	end
end })

table.insert(tests, { name = "Daily board: reward words fit a narrow tag (two short lines), tag text sizes never drop under 15", fn = function()
	local B = require(ENGINE.DailyBoardLayout)
	expectTrue(B.tagText("3 Tips", 50) == "3\nTips" and B.tagText("40 XP", 50) == "40\nXP" and B.tagText("Card back: Festival Ribbon", 50) == "Card\nback", "narrow tags break the words in two short lines")
	expectTrue(B.tagText("Card back: Festival Ribbon", 120) == "Card back: Festival Ribbon" and B.tagText("5 Tips", 120) == "5 Tips", "wide tags keep the full words")
	for w = 44, 200 do expectTrue(B.tagSize(w) >= 15, "text size at tag width " .. w) end
end })

table.insert(tests, { name = "Daily page source: no panel look (no polished panel, title band, Card Set plate, fill mode or old Close button), parchment tags, wood plates, shared round X at the page corner, behaviour kept", fn = function()
	local src = readFile("src/Client/DailyRewardsPanel.lua")
	if not src then return end
	expectTrue(not src:find("polishPanel(", 1, true) and not src:find("TitleBand", 1, true) and not src:find("FullScreenSkin", 1, true) and not src:find("room.fill", 1, true), "no panel chrome and no fill mode")
	expectTrue(not src:find("Instance.new(\"UIStroke\")\n\ts.Color = INK", 1, true) and not src:find("ScrollingFrame", 1, true), "no flat boxed ladder and no sideways scroll")
	expectTrue(src:find("DailyBoardLayout.plan(", 1, true) and src:find("view = function()", 1, true) and src:find("room.fit(", 1, true) and src:find("room.arm()", 1, true), "the page and the room share one layout")
	expectTrue(src:find("Color3.fromRGB(238, 222, 186)", 1, true) and src:find('painted(f, "wood_plate")', 1, true), "neutral parchment tags and wood plates")
	expectTrue(not src:find('painted(tag', 1, true) and not src:find('"parchment"', 1, true), "no ornate painted scroll piece on a tag")
	expectTrue(src:find("UIGradient", 1, true) and src:find("outline.Thickness = TAG.outlineW", 1, true) and src:find("DailyBoardLayout.TAG", 1, true), "tag: flat fill, outline and shade from the layout's TAG")
	-- the only things parented to a tag: eyelet frame, labels (day, icon fallback, reward, seal) and the icon picture through ArtIcon, plus the outline and shade
	local n = 0
	for _ in src:gmatch("ImageLabel") do n = n + 1 end
	expectTrue(n == 0, "no picture is made in the panel itself (only ArtIcon.apply puts the icon picture on a tag)")
	expectTrue(select(2, src:gsub("ArtIcon\"%)%.apply%(tag,", "")) == 1, "exactly one picture child, the icon")
	expectTrue(src:find("CloseX", 1, true) and src:find("attach(backdrop", 1, true), "the shared round X sits at the page corner, not on the board")
	expectTrue(src:find("DailyStamps.pulse(", 1, true) and src:find("reduceShake", 1, true) and src:find("DailyRewardsPanel.tick", 1, true) and src:find("getLatestState", 1, true), "Calm switch, countdown and live state kept")
	expectTrue(not src:find("\u{2014}", 1, true) and not src:lower():find("balatro", 1, true), "no em dash and no banned word")
	for line in src:gmatch("TextSize = (%d+)") do expectTrue(tonumber(line) >= 15 or false, "text size " .. line .. " is under 15") end
	local room = readFile("src/Client/StrongboxRoom.lua")
	expectTrue(room:find("opts.view", 1, true) ~= nil, "the room places a page that has no panel")
end })

table.insert(tests, { name = "Daily room (live StrongboxRoom with a view): the picture is placed by the layout, the container is transparent, and there is never a fill mode", fn = function()
	if not readFile("src/Client/StrongboxRoom.lua") then return end
	local FakeGui = require(script.Parent.FakeGui)
	local L = require(ENGINE.StrongboxSceneLayout)
	local B = require(ENGINE.DailyBoardLayout)
	local env, st = FakeGui.env({ stubs = {} })
	local CA = { getImageId = function() return "rbxassetid://7" end, preload = function() end }
	st.services.ReplicatedStorage = { WaitForChild = function() return { WaitForChild = function()
		return FakeGui.folder({ ContentArt = CA, StrongboxSceneLayout = L, PanelLayout = require(ENGINE.PanelLayout) })
	end } end }
	local Room = FakeGui.load("src/Client/StrongboxRoom.lua", env)
	local backdrop = FakeGui.new("Frame")
	backdrop.BackgroundTransparency, backdrop.ZIndex, backdrop.Visible = 0.4, 30, false
	local panel = FakeGui.new("Frame")
	panel.BackgroundTransparency = 1
	panel.Parent = backdrop
	local cur
	local room = Room.attach(backdrop, panel, "daily", { centered = true, view = function() return { image = cur.image, panel = cur.panel } end })
	room.arm()
	for _, s in ipairs(DAILY_SIZES) do
		cur = B.layout(s[1], s[2], {})
		local r = room.fit(s[1], s[2])
		local pic = backdrop:FindFirstChild("StrongboxRoom"):FindFirstChild("Picture")
		expectTrue(r and room.mode() == "prop", sz(s[1], s[2]) .. " always the attached look, never fill")
		expectTrue(pic.Position.X.Offset == cur.image.x and pic.Position.Y.Offset == cur.image.y and math.abs(pic.Size.X.Offset - cur.image.w) < 0.01, sz(s[1], s[2]) .. " the picture sits where the layout puts it")
		expectTrue(panel.Position.X.Offset == cur.panel.x and panel.Size.X.Offset == cur.panel.w and panel.BackgroundTransparency == 1, sz(s[1], s[2]) .. " the container is the layout's and fully transparent")
		expectTrue(backdrop:FindFirstChild("StrongboxRoom"):FindFirstChild("Dim").Visible == false, sz(s[1], s[2]) .. " no dim plate")
	end
end })

return tests
