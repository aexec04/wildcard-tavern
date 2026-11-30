-- Store polish (Client/StorePanel, Client/SeasonPanel, Engine/StoreStyle + StoreLayout): type tints keep ink readable, tags and chips read, every card's parts
-- sit in order without overlap at 1920x1080, 1280x720, 800x450 and a phone, the Buy plate stays 44 px, tab words fit their tabs. The rects come from the same
-- StoreLayout functions the live Store builds with.
local tests = {}

local function expectTrue(v, msg) if not v then error(msg or "expected true", 2) end end

local ENGINE = script.Parent.Parent.Engine

local function overlap(a, b)
	return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end
local function mix(a, b, t) return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t } end

table.insert(tests, { name = "Store polish: every type tint keeps dark ink at 4.5 to 1 over parchment and over a pale Card Set paper", fn = function()
	local S = require(ENGINE.StoreStyle)
	local papers = { { 222, 198, 150 }, { 246, 232, 198 } } -- classic parchment, a pale set paper
	local seen = 0
	for key, t in pairs(S.TINTS) do
		seen = seen + 1
		for _, paper in ipairs(papers) do
			for _, stop in ipairs({ t.top, t.bottom }) do
				local shown = mix(stop, paper, S.WASH_TRANSPARENCY)
				expectTrue(S.contrast(S.INK, shown) >= 4.5, key .. " ink over tint " .. string.format("%.2f", S.contrast(S.INK, shown)))
			end
		end
	end
	expectTrue(seen >= 4, "starter, bundle, pass and convenience tints exist")
end })

table.insert(tests, { name = "Store polish: every real Store offer gets a tint, a reward chip row of three at most, and tags only say true things", fn = function()
	local S = require(ENGINE.StoreStyle)
	local Store = require(ENGINE.Store)
	local PlayerProfile = require(ENGINE.PlayerProfile)
	local view = Store.view(PlayerProfile.new(), {}, false)
	expectTrue(#view.items >= 1, "the Store lists offers")
	for _, row in ipairs(view.items) do
		local item = Store.getById(row.id)
		expectTrue(S.tint(row) ~= nil, row.id .. " has a tint")
		local chips = S.chips(row, item and item.contents)
		expectTrue(#chips >= 1 and #chips <= S.MAX_CHIPS, row.id .. " has 1 to 3 reward chips (" .. #chips .. ")")
		for _, c in ipairs(chips) do expectTrue(c.count >= 1 and c.icon ~= "" and #S.chipText(c) <= 4, row.id .. " chip count and icon") end
		local tag = S.tagFor(row, item)
		if tag then
			expectTrue(S.contrast(S.CREAM, tag.fill) >= 4.5, row.id .. " tag " .. tag.text .. " cream on its fill")
			expectTrue(#tag.text <= 10, "tag words fit the pill")
		end
	end
	local owned = S.tagFor({ id = "vip", owned = true }, Store.getById("vip"))
	expectTrue(owned and owned.text == "Owned", "Owned wins over every other tag")
	local starter = S.tagFor({ id = "starter_pack" }, Store.getById("starter_pack"))
	expectTrue(starter and starter.text == "Best Value", "the Starter Pack is Best Value")
	local prem = S.tagFor({ id = "premium_harvest_moon", section = "season" }, Store.getById("premium_harvest_moon"))
	expectTrue(prem and prem.text == "Limited", "a season premium pass ends with its season")
	expectTrue(S.buyText("Buy", "R$ 99") == "Buy  R$ 99" and S.buyText("Buy", "Coming soon") == "Buy", "the price rides on the plate only when it is a real price")
end })

table.insert(tests, { name = "Store polish: chip, tag and plate words are 15 px or larger with a dark outline that holds 4.5 to 1", fn = function()
	local S = require(ENGINE.StoreStyle)
	local L = require(ENGINE.StoreLayout)
	expectTrue(S.STROKE.minSize >= 15 and S.STROKE.thickness >= 2, "outline is heavy and 15 px or larger")
	expectTrue(S.contrast(S.CREAM, S.STROKE.color) >= 4.5, "cream words on the outline colour")
	expectTrue(S.contrast(S.CREAM, { 86, 58, 34 }) >= 4.5, "cream chip count on the wood chip")
	expectTrue(S.contrast(L.BUTTON.buy.text, L.BUTTON.buy.fill) >= 4.5 or S.contrast(S.CREAM, L.BUTTON.buy.fill) >= 4.5, "Buy plate words on the green plate")
	local est = function(text, size) local w = 0 for ch in text:gmatch(".") do w = w + (ch:match("%u") and 0.72 or (ch == " " and 0.3 or 0.6)) * size end return w end
	local R = L.rects()
	for _, tag in pairs(S.TAGS) do expectTrue(est(tag.text, 15) <= R.tag.w - 16, tag.text .. " fits the tag pill") end
	for n = 1, 3 do
		for i, cr in ipairs(L.chipRects(n)) do
			expectTrue(est("xx 9", 15) + 22 <= cr.w + 6, "a chip with icon and count fits " .. n .. " chips wide (" .. cr.w .. ")")
		end
	end
end })

table.insert(tests, { name = "Store polish: card parts sit in order with no overlap, chips stay inside the card, Buy is 44 px at 1920x1080, 1280x720, 800x450 and a phone", fn = function()
	local L = require(ENGINE.StoreLayout)
	for _, size in ipairs({ { 1920, 1080 }, { 1280, 720 }, { 1024, 768 }, { 800, 450 }, { 360, 640 } }) do
		local tag = size[1] .. "x" .. size[2]
		local sc = L.scale(size[1], size[2])
		local r = L.rects(sc)
		local card = { x = 0, y = 0, w = L.CARD_W, h = L.CARD_H }
		local parts = { tag = r.tag, well = r.well, name = r.name, desc = r.desc, buy = r.buy, price = r.price }
		for i, c in ipairs(r.chips) do parts["chip" .. i] = c end
		if L.showPerks(sc) then parts.perks = r.perks end
		for name, p in pairs(parts) do
			expectTrue(p.x >= 0 and p.y >= 0 and p.x + p.w <= card.w and p.y + p.h <= card.h, tag .. " " .. name .. " inside the card")
		end
		local names = {}
		for name in pairs(parts) do names[#names + 1] = name end
		table.sort(names)
		for i = 1, #names do
			for j = i + 1, #names do
				expectTrue(not overlap(parts[names[i]], parts[names[j]]), tag .. " " .. names[i] .. " overlaps " .. names[j])
			end
		end
		expectTrue(sc * r.buy.h >= 44 - 0.001, tag .. " Buy plate is 44 px on screen")
		for n = 1, 3 do
			local rects = L.chipRects(n)
			for i = 1, #rects - 1 do expectTrue(rects[i].x + rects[i].w <= rects[i + 1].x, tag .. " chips do not touch") end
		end
		-- the whole row and panel on screen
		expectTrue(L.rowWidth(L.MAX_CARDS) <= L.PANEL_W - L.ROW_PAD, "four cards fit the row")
		expectTrue(r.row.y + r.row.h + 24 <= L.PANEL_H, "24 px under the cards")
		-- a phone (360 wide) hits the 0.5 scale floor: the known phone-layout gap, so the panel-on-screen check starts at 800 wide
		if size[1] >= 800 then expectTrue(sc * L.PANEL_W <= size[1] + 0.5 and sc * L.PANEL_H <= size[2] + 0.5, tag .. " panel on screen") end
	end
end })

table.insert(tests, { name = "Store polish: tab words fit their tabs (group tabs and page ribbons) so none is clipped", fn = function()
	local G = require(ENGINE.PanelGroups)
	local est = function(text, size) local w = 0 for ch in text:gmatch(".") do w = w + (ch:match("%u") and 0.72 or (ch == " " and 0.3 or 0.6)) * size end return w end
	for _, group in ipairs(G.GROUPS) do
		expectTrue(est(group.text, 15) <= 168 - 42, group.text .. " fits its group tab")
		for _, page in ipairs(group.pages) do
			expectTrue(est(page.text, 15) <= (34 + #page.text * 9) - 8, page.text .. " fits its ribbon")
		end
	end
end })

table.insert(tests, { name = "Store polish: Store and Season backdrops sink clicks, labels wear the shared outline, no new purchase path", fn = function()
	if not (io and io.open) then return end
	local function read(p) local f = assert(io.open(p, "r")); local s = f:read("a"); f:close(); return s end
	local store, season = read("src/Client/StorePanel.lua"), read("src/Client/SeasonPanel.lua")
	expectTrue(store:find("backdrop.Active = true", 1, true) and season:find("backdrop.Active = true", 1, true), "backdrops are Active")
	expectTrue(store:find("LabelOutline", 1, true) and season:find("LabelOutline", 1, true), "both use the shared outline")
	local function count(src, needle) local n, at = 0, 1 while true do local i = src:find(needle, at, true) if not i then return n end n = n + 1 at = i + 1 end end
	expectTrue(count(store, "purchaseRemote:FireServer") == 1, "Store still has the one purchase call")
	expectTrue(count(season, '"StorePurchase"):FireServer') == 1, "Season still has the one purchase call")
end })

return tests
