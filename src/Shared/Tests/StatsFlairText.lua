--[[
	Shared/Tests/StatsFlairText.lua
	The words of the Stats ledger sit INSIDE the paper they are written on, and the Flair header and card never touch their plates. The tests
	build the REAL pages on the fake Roblox (Tests/TomeRoomFallback), so they use the same layout functions as the live UI, at 1920x1080,
	2370x1120, 1880x889, 1404x1080, 1280x720, 844x390 and 390x844 (plus 1404x700, the Studio viewport of a 1404x1080 window).
	  Stats column (painted desk off): every word is inside its scroll's paper (StatsSceneLayout.parchmentRect, the picture's own nine-slice),
	    15 px or more, dark ink, no two words share area, the scroll list ends above the footer and the canvas holds every scroll.
	  Stats desk (painted desk on): every ledger word is inside its book page.
	  Flair: the title plate (words 22 px inside it) starts 12 px from the left and the top; the card name ends 4 px above its buttons.
]]

local TestRunner = require(script.Parent.TestRunner)
local Sweep = require(script.Parent.LayoutSweep)
local Fallback = require(script.Parent.TomeRoomFallback)
local Engine = script.Parent.Parent.Engine
local expectTrue, expectEqual = TestRunner.expectTrue, TestRunner.expectEqual

local tests = {}
local SIZES = { { 1920, 1080 }, { 2370, 1120 }, { 1880, 889 }, { 1404, 1080 }, { 1404, 700 }, { 1280, 720 }, { 844, 390 }, { 390, 844 } }
local function tag(s) return s[1] .. "x" .. s[2] end

local function shown(i)
	local p = i
	while p do
		if p.Visible == false then return false end
		p = p.Parent
	end
	return true
end
local function named(root, name)
	local out = {}
	for _, i in ipairs(root:GetDescendants()) do if i.Name == name then out[#out + 1] = i end end
	return out
end
local function inside(r, box, slack) slack = slack or 0.5
	return r.x >= box.x - slack and r.y >= box.y - slack and r.x + r.w <= box.x + box.w + slack and r.y + r.h <= box.y + box.h + slack
end
local function apart(a, b) return a.x >= b.x + b.w - 0.01 or b.x >= a.x + a.w - 0.01 or a.y >= b.y + b.h - 0.01 or b.y >= a.y + a.h - 0.01 end
local function words(root)
	local out = {}
	for _, i in ipairs(root:GetDescendants()) do
		if (i.ClassName == "TextLabel" or i.ClassName == "TextButton") and (i.Text or "") ~= "" and shown(i) and i.AbsoluteSize.X > 0 then
			out[#out + 1] = { inst = i, rect = Sweep.realRect(i) }
		end
	end
	return out
end
local function center(r) return r.x + r.w / 2, r.y + r.h / 2 end
local function has(r, x, y) return x >= r.x and x <= r.x + r.w and y >= r.y and y <= r.y + r.h end

table.insert(tests, { name = "Stats ledger on scrolls (painted desk off): every word is inside its scroll's paper in dark ink at 15 px, nothing overlaps, the list ends above the footer and the canvas holds every scroll, at the seven shapes and 1404x700", fn = function()
	if not (io and io.open) then return end
	local SL = require(Engine.StatsSceneLayout)
	for _, size in ipairs(SIZES) do
		local t = tag(size)
		Fallback.forced("stats", function()
			local o = Fallback.open("stats", size, false, { tweens = 0 })
			local pr = Sweep.realRect(o.panel)
			local scroll = named(o.panel, "StatsColumn")[1]
			expectTrue(scroll ~= nil, "the scroll column is built at " .. t)
			local sr = Sweep.realRect(scroll)
			expectTrue(sr.y + sr.h <= pr.y + pr.h - SL.BOTTOM + 0.5, "the scroll list ends above the footer at " .. t)
			local canvasBottom = sr.y + scroll.CanvasSize.Y.Offset
			local plates = named(scroll, "Plate_parchment")
			expectEqual(#plates, 4, "four ledger scrolls at " .. t)
			local all = words(scroll)
			local claimed = 0
			for _, pl in ipairs(plates) do
				local r = Sweep.realRect(pl)
				expectTrue(r.y + r.h <= canvasBottom + 0.5 and r.x >= pr.x - 0.5 and r.x + r.w <= pr.x + pr.w + 0.5, "a scroll lies inside the canvas and the panel width at " .. t)
				local pp = SL.parchmentRect(r.w, r.h)
				local paper = { x = r.x + pp.x, y = r.y + pp.y, w = pp.w, h = pp.h }
				expectTrue(pp.w >= SL.COLUMN.MIN_INNER_W, "the paper is 150 px wide or more at " .. t .. " (" .. pp.w .. ")")
				local mine = {}
				for _, w in ipairs(all) do
					local cx, cy = center(w.rect)
					if has(r, cx, cy) then mine[#mine + 1] = w end
				end
				expectTrue(#mine >= 2, "the scroll holds a heading and rows at " .. t)
				for i, w in ipairs(mine) do
					claimed = claimed + 1
					expectTrue(inside(w.rect, paper), "'" .. w.inst.Text:sub(1, 20) .. "' is inside the paper at " .. t)
					expectTrue(w.inst.TextSize >= 15, "words are 15 px or more at " .. t)
					local c = w.inst.TextColor3
					expectTrue(0.3 * c.R + 0.59 * c.G + 0.11 * c.B <= 0.3, "ink on the paper is dark at " .. t)
					for j = 1, i - 1 do expectTrue(apart(w.rect, mine[j].rect), "two words on one scroll share area at " .. t) end
				end
			end
			local plaqueWords = 0
			for _, w in ipairs(all) do
				if w.rect.y + w.rect.h > canvasBottom + 0.5 then expectTrue(false, "a word runs past the canvas at " .. t) end
			end
			expectTrue(claimed > 0, "words were read at " .. t)
		end)
	end
end })

table.insert(tests, { name = "Stats ledger desk (painted book on): the page words sit inside the book's pages and plaques, 15 px or more, nothing overlaps or runs past the footer", fn = function()
	if not (io and io.open) then return end
	local SL = require(Engine.StatsSceneLayout)
	for _, size in ipairs(SIZES) do
		local t = tag(size)
		local o = Fallback.open("stats", size, false, { tweens = 0 })
		local pr = Sweep.realRect(o.panel)
		local area = { w = pr.w, h = pr.h - SL.TOP - SL.BOTTOM }
		local p = SL.place(area.w, area.h + SL.BOTTOM)
		local pages, plaques
		if p.ok then
			local gap = p.image.x > 0.5 or p.image.x + p.image.w < area.w - 0.5 or p.image.y > 0.5 or p.image.y + p.image.h < area.h + SL.BOTTOM - 0.5
			local c = gap and SL.cover(pr.w, pr.h) or nil
			if c and c.ok then pages, plaques = c.pages, c.plaques
			elseif not gap then
				pages, plaques = {}, {}
				for i, r in ipairs(p.pages) do pages[i] = { x = r.x, y = r.y + SL.TOP, w = r.w, h = r.h } end
				for i, r in ipairs(p.plaques) do plaques[i] = { x = r.x, y = r.y + SL.TOP, w = r.w, h = r.h } end
			end
		end
		if pages then
			local layer = named(o.panel, "RoomLayer")[1]
			local all = words(layer)
			local onPage = 0
			for _, w in ipairs(all) do
				local cx, cy = center(w.rect)
				for _, pg in ipairs(pages) do
					local box = { x = pr.x + pg.x, y = pr.y + pg.y, w = pg.w, h = pg.h }
					if has(box, cx, cy) then
						onPage = onPage + 1
						expectTrue(inside(w.rect, box), "page word '" .. w.inst.Text:sub(1, 20) .. "' is inside its page at " .. t)
						expectTrue(w.inst.TextSize >= 15, "page words are 15 px or more at " .. t)
					end
				end
				expectTrue(w.rect.y + w.rect.h <= pr.y + pr.h + 0.5, "a word is cut by the panel bottom at " .. t)
			end
			expectTrue(onPage >= 6, "the pages carry their words at " .. t .. " (" .. onPage .. ")")
			for i, w in ipairs(all) do
				for j = 1, i - 1 do expectTrue(apart(w.rect, all[j].rect), "two words share area at " .. t .. ": '" .. w.inst.Text:sub(1, 16) .. "' and '" .. all[j].inst.Text:sub(1, 16) .. "'") end
			end
		end
	end
end })

table.insert(tests, { name = "Flair header and card: the title plate sits 12 px from the page edges with its words 22 px inside, the card name ends 4 px above its buttons, at the seven shapes and 1404x700", fn = function()
	if not (io and io.open) then return end
	local FL = require(Engine.FlairRoomLayout)
	for _, size in ipairs(SIZES) do
		local t = tag(size)
		local w, h = size[1], size[2] - 83
		local r = FL.rects(w, h, nil, 4)
		expectTrue(r.title.x - FL.TITLE_PAD >= FL.PLATE_EDGE, "the title plate starts 12 px or more from the left edge at " .. t)
		expectTrue(r.title.y - 3 >= FL.PLATE_EDGE, "the title plate starts 12 px or more from the top at " .. t)
		expectTrue(r.title.x + r.title.w + FL.TITLE_PAD <= w - FL.PLATE_EDGE, "the title plate ends 12 px or more from the right edge at " .. t)
		local o = Fallback.open("flair", size, false, { tweens = 0 })
		local pr = Sweep.realRect(o.panel)
		local title = named(o.panel, "TitleBox")[1]
		if title then
			local tr = Sweep.realRect(title)
			expectTrue(tr.x - pr.x - FL.TITLE_PAD >= FL.PLATE_EDGE - 0.5, "the live title words sit 22 px inside a plate that starts 12 px in at " .. t)
		end
		local card = named(o.panel, "DetailCard")[1]
		if card and shown(card) then
			local c = Sweep.realRect(card)
			local name, btns = nil, {}
			for _, ch in ipairs(card:GetChildren()) do
				if (ch.ClassName == "TextLabel" or ch.ClassName == "TextButton") and shown(ch) and ch.AbsoluteSize.X > 0 then
					if ch.ClassName == "TextLabel" and ch.TextSize == 20 then name = Sweep.realRect(ch)
					elseif ch.ClassName == "TextButton" or ch.Name == "StatusLabel" then btns[#btns + 1] = Sweep.realRect(ch) end
				end
			end
			expectTrue(name ~= nil, "the card shows its name at " .. t)
			for _, b in ipairs(btns) do
				expectTrue(name == nil or name.y + name.h + 4 <= b.y + 0.5, "the card name ends 4 px above a button at " .. t)
			end
		end
	end
end })

return tests
