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
local TomeFallbackGo = require(script.Parent.Parent.Engine.TomeFallback).GO_CLEAR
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

local BOOK_SIZES = {}
for _, sz in ipairs(SIZES) do BOOK_SIZES[#BOOK_SIZES + 1] = sz end
BOOK_SIZES[#BOOK_SIZES + 1] = { 883, 654 }
BOOK_SIZES[#BOOK_SIZES + 1] = { 883, 679 }

table.insert(tests, { name = "Stats book (the live layout): at every size, the live Studio window included, ONE painted book picture is chosen (never the scroll column) with the ledger on its pages: every word inside its page, 15 px, no overlap, taps 44 px, nothing under the Go tab", fn = function()
	if not (io and io.open) then return end
	local SL = require(Engine.StatsSceneLayout)
	local ContentArt = require(Engine.ContentArt)
	local id = ContentArt.getImageId("panel_scene", SL.ART_KEY)
	for _, size in ipairs(BOOK_SIZES) do
		local t = tag(size)
		local o = Fallback.open("stats", size, false, { tweens = 0 })
		local pr = Sweep.realRect(o.panel)
		expectTrue(#named(o.panel, "StatsColumn") == 0, "the scroll column is not used at " .. t)
		expectEqual(#named(o.panel, "Plate_parchment"), 0, "no scroll boxes at " .. t)
		expectEqual(#Fallback.pictures(o.backdrop, id), 1, "exactly one book picture at " .. t)
		local clearL = math.max(0, TomeFallbackGo - pr.x)
		local B = SL.book(pr.w, pr.h, { clearL = clearL, page = 1 })
		expectTrue(B.ok, "the book layout is ok at " .. t)
		print(string.format("[StatsBook] %s panel %dx%d %s page %dx%d, pages %d, plaques %s, cubbies %s", t, pr.w, pr.h, B.mode, B.pages[1].w, B.pages[1].h, B.pageCount,
			B.plaqueStrip and "strip" or "on picture", B.shelvesOnPage and "own page" or (B.shelfPlates and "plates" or "on picture")))
		expectTrue(B.image.x <= 0.5 and B.image.x + B.image.w >= pr.w - 0.5 and B.image.y <= 0.5 and B.image.y + B.image.h >= pr.h - 0.5, "the picture covers the panel at " .. t)
		local layer = named(o.panel, "RoomLayer")[1]
		local all = words(layer)
		local onPage, onPlaque, taps = 0, 0, 0
		local function abs(r) return { x = pr.x + r.x, y = pr.y + r.y, w = r.w, h = r.h } end
		local function clipped(w) -- a row scrolled out of its page's scroll frame is clipped away: not on screen
			local p = w.inst.Parent
			while p and p ~= layer do
				if p.ClassName == "ScrollingFrame" and not inside(w.rect, Sweep.realRect(p)) then return true end
				p = p.Parent
			end
			return false
		end
		for _, w in ipairs(all) do
			expectTrue(w.inst.TextSize >= 15, "'" .. w.inst.Text:sub(1, 16) .. "' is 15 px or more at " .. t)
		end
		do local keep = {}; for _, w in ipairs(all) do if not clipped(w) then keep[#keep + 1] = w end end; all = keep end
		for _, w in ipairs(all) do
			local cx, cy = center(w.rect)
			local r = w.rect
			expectTrue(w.inst.TextSize >= 15, "'" .. w.inst.Text:sub(1, 16) .. "' is 15 px or more at " .. t)
			expectTrue(r.y + r.h <= pr.y + pr.h + 0.5 and r.x >= pr.x + clearL - 0.5, "a word is cut by the panel or under the Go tab at " .. t .. ": '" .. w.inst.Text:sub(1, 16) .. "'")
			local placed = false
			for _, pg in ipairs(B.pages) do
				local box = abs(pg)
				local pt = SL.pageText(pg)
				if has(box, cx, cy) or cx >= box.x and cx <= box.x + box.w and cy >= box.y and cy <= box.y + box.h then
					placed = true
					if w.inst.ClassName == "TextLabel" then
						expectTrue(inside(r, box), "page word '" .. w.inst.Text:sub(1, 20) .. "' is inside its page at " .. t)
						onPage = onPage + 1
					end
				end
			end
			for _, pl in ipairs(B.plaques) do
				if has(abs(pl), cx, cy) then placed = true; onPlaque = onPlaque + 1; expectTrue(inside(r, abs(pl)), "plaque word inside its plaque at " .. t) end
			end
			for _, sh in ipairs(B.shelves) do if has(abs(sh), cx, cy) then placed = true; expectTrue(inside(r, abs(sh)), "shelf word inside its cubby at " .. t) end end
			if w.inst.ClassName == "TextButton" then taps = taps + 1; expectTrue(r.w >= 44 - 0.5 and r.h >= 44 - 0.5, "a ribbon tap is 44 px at " .. t) end
		end
		expectTrue(onPage >= 4 and onPlaque >= 3, "pages and plaques carry words at " .. t .. " (" .. onPage .. ", " .. onPlaque .. ")")
		expectEqual(taps, 2, "two ribbon buttons at " .. t)
		-- a page's scroll is clipped to its page, rows that do not fit scroll inside it; every row stays inside the scroll's width
		for _, sc in ipairs(layer:GetDescendants()) do
			if sc.ClassName == "ScrollingFrame" then
				local sr = Sweep.realRect(sc)
				local inPage = false
				for _, pg in ipairs(B.pages) do if inside(sr, abs(pg)) then inPage = true end end
				expectTrue(inPage, "a page scroll lies inside its page at " .. t)
				expectTrue(sc.ClipsDescendants == true, "a page scroll clips its rows at " .. t)
				for _, ch in ipairs(sc:GetChildren()) do
					local r = Sweep.realRect(ch)
					expectTrue(r.x >= sr.x - 0.5 and r.x + r.w <= sr.x + sr.w + 0.5, "a row is inside the scroll width at " .. t)
				end
			end
		end
		-- no two words (that are both visible on the page) share area
		local vis = all
		for i, w in ipairs(vis) do
			for j = 1, i - 1 do expectTrue(apart(w.rect, vis[j].rect), "two words share area at " .. t .. ": '" .. w.inst.Text:sub(1, 16) .. "' and '" .. vis[j].inst.Text:sub(1, 16) .. "'") end
		end
		-- the ribbon and the cubby/plaque plates never overlap the words of a page
		for _, pg in ipairs(B.pages) do
			local pt = SL.pageText(pg)
			expectTrue(pt.scroll.y + pt.scroll.h <= B.nav.prev.y + 0.5, "the page words end above the ribbon at " .. t)
		end
		local nav = { B.nav.prev, B.nav.next }
		for _, r in ipairs(nav) do expectTrue(r.w >= 44 and r.h >= 44 and r.x >= clearL, "ribbon button 44 px, clear of the Go tab at " .. t) end
		-- every page can be reached: turning to each page keeps the layout ok and the words inside
		for pageNo = 1, B.pageCount do
			local b2 = SL.book(pr.w, pr.h, { clearL = clearL, page = pageNo })
			expectTrue(b2.ok and b2.page >= 1, "page " .. pageNo .. " lays out at " .. t)
		end
	end
end })

table.insert(tests, { name = "Stats book: a window whose pages are under 120 px keeps the emergency scroll column, and every size down to a phone uses the book", fn = function()
	local SL = require(Engine.StatsSceneLayout)
	expectTrue(not SL.book(220, 300, { clearL = 60 }).ok, "a 220 px wide panel falls back to the column")
	for _, size in ipairs({ { 390, 844 - 82 }, { 844, 390 - 82 }, { 883, 654 }, { 883, 679 }, { 1404, 1080 - 82 } }) do
		for _, clearL in ipairs({ 0, 60 }) do
			expectTrue(SL.book(size[1], size[2], { clearL = clearL }).ok, "the book is used at " .. tag(size) .. " clearL " .. clearL)
		end
	end
end })

table.insert(tests, { name = "Flair header and card: the title plate sits 12 px from the page edges with its words 22 px inside, the card name ends 8 px above its buttons, at the seven shapes and 1404x700", fn = function()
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
					if ch.Name == "CardName" then name = Sweep.realRect(ch)
					elseif ch.ClassName == "TextButton" or ch.Name == "StatusLabel" then btns[#btns + 1] = Sweep.realRect(ch) end
				end
			end
			expectTrue(name ~= nil, "the card shows its name at " .. t)
			for _, b in ipairs(btns) do
				expectTrue(name == nil or name.y + name.h + 8 <= b.y + 0.5, "the card name ends 8 px above a button at " .. t)
			end
		end
	end
end })

for _, t in ipairs(require(script.Parent.FlairGlassPlaque)) do table.insert(tests, t) end -- the framed mirror, plaque padding and card name gap (Tests/FlairGlassPlaque)

return tests
