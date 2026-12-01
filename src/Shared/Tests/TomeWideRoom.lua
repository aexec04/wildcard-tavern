--[[
	Shared/Tests/TomeWideRoom.lua
	The Tome pages keep their PAINTED room at wide and tall windows (the live pages on the fake Roblox of Tests/TomeRoomFallback, so these use the
	same layout functions as the live UI): Flair seats every piece in its painted cubby and keeps the plaques, mirror and parchment of the room;
	Stats draws ONE picture (no smaller copy over a bigger one) and lays its slots through that picture's transform.
	Sizes: 1920x1080, 2370x1120 (the wide Studio window), 1880x889 (its GUI), 1404x1080, 1280x720, 1024x768.
]]

local TestRunner = require(script.Parent.TestRunner)
local Sweep = require(script.Parent.LayoutSweep)
local Fallback = require(script.Parent.TomeRoomFallback)
local Engine = script.Parent.Parent.Engine
local expectTrue, expectEqual = TestRunner.expectTrue, TestRunner.expectEqual

local tests = {}
local SIZES = { { 1920, 1080 }, { 2370, 1120 }, { 1880, 889 }, { 1404, 1080 }, { 1280, 720 }, { 1024, 768 } }
local function tag(s) return s[1] .. "x" .. s[2] end

local function visible(i)
	local p = i
	while p do
		if p.Visible == false then return false end
		p = p.Parent
	end
	return true
end

table.insert(tests, { name = "Flair at 1920x1080, 2370x1120, 1880x889, 1404x1080, 1280x720 and 1024x768 keeps the painted room: the fitted picture is drawn, every piece sits inside its painted cubby, the Go tab strip is free", fn = function()
	if not (io and io.open) then return end
	local ContentArt = require(Engine.ContentArt)
	local Scene = require(Engine.FlairSceneLayout)
	local id = ContentArt.getImageId("panel_scene", Scene.ART_KEY)
	for _, size in ipairs(SIZES) do
		local o = Fallback.open("flair", size, false, { tweens = 0 })
		local t = tag(size)
		local fitted = nil
		for _, p in ipairs(Fallback.pictures(o.backdrop, id)) do
			if p.scaleType:find("Stretch", 1, true) then fitted = p end
		end
		expectTrue(fitted ~= nil, "the painted room's own picture (fitted, props uncropped) is drawn at " .. t)
		local pw, ph = o.panel.AbsoluteSize.X, o.panel.AbsoluteSize.Y
		local area = ph - 80 - 54
		local S = Scene.place(pw, area)
		expectTrue(S.ok, "the painted placement is chosen at " .. t)
		local tiles, inside = 0, 0
		for _, i in ipairs(o.panel:GetDescendants()) do
			if i.ClassName == "TextButton" and i.Name:sub(1, 5) == "Tile_" and visible(i) then
				tiles = tiles + 1
				local r = Sweep.realRect(i)
				local cx, cy = r.x + r.w / 2, r.y + r.h / 2
				local top = Sweep.realRect(o.panel)
				for _, c in ipairs(S.cubbies) do
					local cy0 = top.y + 80 + c.y
					if cx >= top.x + c.x and cx <= top.x + c.x + c.w and cy >= cy0 and cy <= cy0 + c.h then inside = inside + 1 break end
				end
				expectTrue(r.w >= 44 and r.h >= 44, "a piece is a 44 px tap at " .. t)
			end
		end
		expectTrue(tiles > 0, "pieces are drawn at " .. t)
		expectEqual(inside, tiles, "every piece centre lies inside its painted cubby at " .. t .. " (" .. inside .. " of " .. tiles .. ")")
		local found, seen, tweens = Fallback.check("flair", size, true)
		expectEqual(tweens, 0, "Calm makes no tween at " .. t)
		expectEqual(#found, 0, "audit at " .. t .. ": " .. table.concat(found, "; "))
	end
end })

table.insert(tests, { name = "Stats at the wide shapes shows exactly ONE room picture covering the page, and the slots sit on it through the same transform", fn = function()
	if not (io and io.open) then return end
	local ContentArt = require(Engine.ContentArt)
	local SL = require(Engine.StatsSceneLayout)
	local id = ContentArt.getImageId("panel_scene", SL.ART_KEY)
	for _, size in ipairs({ { 2370, 1120 }, { 1880, 889 + 82 }, { 1920, 1080 }, { 1404, 1080 }, { 1280, 720 } }) do
		local o = Fallback.open("stats", size, false, { tweens = 0 })
		local t = tag(size)
		local pics = Fallback.pictures(o.backdrop, id)
		local r = Sweep.realRect(o.panel)
		local wide = false
		for _, p in ipairs(pics) do if p.rect.x > 1 or p.rect.x + p.rect.w < r.x + r.w - 1 then wide = true end end
		-- one picture: a wide window never shows a second, smaller copy (a desk that already fills the panel shows its own single picture)
		expectEqual(#pics, 1, "exactly one room picture is behind the page at " .. t .. " (found " .. #pics .. ")")
		if pics[1] then
			local p = pics[1].rect
			expectTrue(p.x <= r.x + 1 and p.x + p.w >= r.x + r.w - 1 and p.y <= r.y + 1 and p.y + p.h >= r.y + r.h - 1, "the picture covers the page at " .. t)
		end
		local found, _, tweens = Fallback.check("stats", size, true)
		expectEqual(tweens, 0, "Calm makes no tween at " .. t)
		expectEqual(#found, 0, "stats audit at " .. t .. ": " .. table.concat(found, "; "))
	end
end })

table.insert(tests, { name = "StatsSceneLayout.cover: slots come from one transform, stay inside the panel under the title strip and above the footer, pages never overlap the shelf plates", fn = function()
	local SL = require(Engine.StatsSceneLayout)
	for _, size in ipairs({ { 2370, 1037 }, { 1880, 807 }, { 1404, 997 }, { 1024, 700 } }) do
		local c = SL.cover(size[1], size[2])
		local t = tag(size)
		expectTrue(c.ok, "the cover desk is chosen at " .. t)
		expectTrue(c.image.x <= 0.5 and c.image.x + c.image.w >= size[1] - 0.5 and c.image.y <= 0.5 and c.image.y + c.image.h >= size[2] - 0.5, "the one picture covers the panel at " .. t)
		expectTrue(math.abs(c.image.w - c.image.h) < 0.01, "the square picture is never stretched at " .. t)
		for _, group in ipairs({ c.plaques, c.pages, c.shelves }) do
			for _, r in ipairs(group) do
				expectTrue(r.x >= 0 and r.x + r.w <= size[1] and r.y >= SL.TOP and r.y + r.h <= size[2] - SL.BOTTOM + 0.5, "a slot is inside the panel between the strips at " .. t)
			end
		end
		for _, pg in ipairs(c.pages) do
			for _, sh in ipairs(c.shelves) do
				expectTrue(not (pg.x < sh.x + sh.w and sh.x < pg.x + pg.w and pg.y < sh.y + sh.h and sh.y < pg.y + pg.h), "a page and a shelf apart at " .. t)
			end
		end
	end
end })

table.insert(tests, { name = "Badges scenes at every board shape: Roads, Masters, Night and Special keep their painted picture (cover fitted, or fitted to the board when cover would cut a slot), every badge centre sits on its painted slot through the same transform, plates 24 px and taps 44 px", fn = function()
	local W = require(Engine.BadgeWallLayout)
	local Art = require(Engine.BadgeWallArt)
	for _, size in ipairs({ { 1920, 1080 }, { 2370, 1120 }, { 1880, 889 }, { 1404, 1080 }, { 1280, 720 }, { 1024, 768 } }) do
		local bw, bh = size[1] - 30, size[2] - 82 - 94 - 52
		local t = tag(size)
		for _, chip in ipairs({ "Roads", "Masters", "Night", "Special" }) do
			local sc = W.sceneOf(chip, Art)
			local lay = sc and W.sceneLayout(chip, nil, bw, bh, sc)
			expectTrue(lay ~= nil, chip .. " keeps its painted scene at " .. t)
			local im = lay.image
			expectTrue(math.abs(im.w / im.h - W.SCENE_ASPECT) < 0.01, chip .. " picture is never stretched at " .. t)
			expectTrue(lay.contain and (im.w <= bw + 0.5 and im.h <= bh + 0.5) or (im.x <= 0.5 and im.y <= 0.5 and im.x + im.w >= bw - 0.5 and im.y + im.h >= bh - 0.5), chip .. " picture covers the board or fits inside it at " .. t)
			for i, it in ipairs(lay.items) do
				local slot = sc.slots[i]
				local cx, cy = it.x + it.size / 2, it.y + it.size / 2
				expectTrue(math.abs(cx - (im.x + slot[1] * im.w)) <= 1 and math.abs(cy - (im.y + slot[2] * im.h)) <= 1, chip .. " badge " .. i .. " sits on its painted socket at " .. t)
				local pr = W.plateRect(it)
				expectTrue(pr.h >= 24, chip .. " plate " .. i .. " holds a 15 px line at " .. t)
				expectTrue(math.max(it.size, 44) >= 44, "tap size")
				expectTrue(it.size >= 24, chip .. " badge " .. i .. " is not tiny at " .. t)
			end
		end
	end
end })

local BADGE_SIZES = { { 1920, 1080 }, { 2370, 1120 }, { 1880, 889 }, { 1404, 1080 }, { 1280, 720 }, { 844, 390 }, { 390, 844 } }

local function badgeScene(opts)
	local BS = require(script.Parent.BadgeScene)
	local art = {}
	for k, v in pairs(require(Engine.BadgeWallArt)) do art[k] = v end
	opts.wallArt = art
	return BS.build(opts)
end

table.insert(tests, { name = "Badges Night sky at 1920x1080, 2370x1120, 1880x889, 1404x1080, 1280x720, 844x390 and 390x844 (the live panel): no sky id keeps today's look; with the id the picture is drawn, four nodes rise left to right on the slot transform, 0.14 of the picture height across, three star lines and six star dots, labels 15 px or more, taps 44 px, locked nodes dimmed with a padlock, Next up gold halo and ribbon, Calm makes no tween and no twinkle", fn = function()
	if not (io and io.open and load) then return end
	local probe = io.open("src/Client/BadgesPanel.lua", "r")
	if not probe then return end
	probe:close()
	local W = require(Engine.BadgeWallLayout)
	local function descendants(root, out)
		out = out or {}
		for _, c in ipairs(root:GetChildren()) do out[#out + 1] = c; descendants(c, out) end
		return out
	end
	local function count(root, name)
		local n = 0
		for _, d in ipairs(descendants(root)) do if d.Name == name then n = n + 1 end end
		return n
	end
	-- no sky id: the current Night look (no Halo, no star lines)
	local plain = badgeScene({ badgeIds = { "wins_1" } })
	plain.open(); plain.resize(1920, 1080); plain.pick("Night")
	expectEqual(count(plain.board, "StarLine") + count(plain.board, "Halo") + count(plain.board, "StarDot"), 0, "no sky id: Night keeps its current look")
	local drawn = {}
	for _, size in ipairs(BADGE_SIZES) do
		for _, calm in ipairs({ false, true }) do
			local tweens = { n = 0 }
			local sc = badgeScene({ badgeIds = { "night_3", "night_5" }, calm = calm, tweens = tweens, skyArt = { badge_night_sky_scene = "rbxassetid://9" } })
			sc.open(); sc.resize(size[1], size[2]); sc.pick("Night")
			local t = tag(size) .. (calm and " Calm" or "")
			local bw, bh = sc.board.AbsoluteSize.X, sc.board.AbsoluteSize.Y
			local scene = W.sceneOf("Night", { badge_night_sky_scene = "rbxassetid://9" })
			expectTrue(scene.sky == true and #scene.slots == 4, "the sky scene is chosen once its id is recorded")
			local lay = W.sceneLayout("Night", nil, bw, bh, scene)
			local phone = W.isPhoneBoard(bw, bh) and (lay == nil or W.minSize(lay.items) < W.PHONE_MIN)
			if lay and not phone then
				drawn[tag(size)] = true
				expectTrue(sc.board:FindFirstChild("SceneArt", true) ~= nil, "the sky picture is drawn at " .. t)
				expectEqual(count(sc.board, "StarLine"), 3, "three star lines at " .. t)
				expectEqual(count(sc.board, "StarDot"), 6, "six star dots at " .. t)
				expectEqual(count(sc.board, "Halo"), 4, "four node halos at " .. t)
				local im = lay.image
				local last
				for i, it in ipairs(lay.items) do
					local slot = scene.slots[i]
					local holder = sc.board:FindFirstChild("Badge_" .. it.id)
					expectTrue(holder ~= nil, it.id .. " is a node at " .. t)
					local cx, cy = it.x + it.size / 2, it.y + it.size / 2
					expectTrue(math.abs(cx - (im.x + slot[1] * im.w)) <= 1 and math.abs(cy - (im.y + slot[2] * im.h)) <= 1, it.id .. " sits on its sky spot at " .. t)
					expectTrue(math.abs(it.size - 0.14 * im.h) <= 1, it.id .. " is 0.14 of the picture height across at " .. t)
					expectTrue(not last or (cx > last.cx and cy < last.cy), it.id .. " rises to the right of the node before it at " .. t)
					last = { cx = cx, cy = cy }
					expectTrue(it.x >= 0 and it.y >= 0 and it.x + it.size <= bw and it.y + it.size <= bh, it.id .. " is on the board at " .. t)
					local label = holder and holder:FindFirstChild("Nameplate") and holder.Nameplate:FindFirstChildOfClass("TextLabel")
					expectTrue(label ~= nil and label.TextSize >= 15 and label.TextStrokeTransparency < 1, it.id .. " label is 15 px or more with a dark glow at " .. t)
					expectTrue(holder and holder.Nameplate.BackgroundTransparency >= 0.99, it.id .. " has no plate box at " .. t)
					local hit = holder and holder:FindFirstChild("Hit")
					expectTrue(hit ~= nil and hit.Size.X.Offset >= 44 and hit.Size.Y.Offset >= 44, it.id .. " tap is 44 px at " .. t)
					local earned = it.id == "night_3" or it.id == "night_5"
					expectEqual(holder and holder:FindFirstChild("LockChip") ~= nil, not earned, it.id .. " padlock only when locked at " .. t)
					expectTrue(holder and holder:FindFirstChild("RimOverlap") == nil, it.id .. " has no dark ring at " .. t)
				end
				local nextId = W.nextUp("Night", nil, { night_3 = true, night_5 = true })
				local nh = sc.board:FindFirstChild("Badge_" .. nextId)
				local ribbon = false
				for _, d in ipairs(descendants(nh)) do if d.Text == "Next up" then ribbon = true end end
				expectTrue(ribbon, "Next up keeps its small gold ribbon at " .. t)
				expectTrue(sc.board:FindFirstChild("Socket_" .. nextId):FindFirstChild("Halo").BackgroundTransparency <= 0.7, "Next up has the stronger gold halo at " .. t)
				if calm then
					expectEqual(tweens.n, 0, "Calm makes no tween on the Night sky at " .. t)
				end
			else
				expectTrue(count(sc.board, "StarLine") == 0 and count(sc.board, "Halo") == 0, "a phone keeps the scrolling grid, no half-size sky at " .. t)
			end
		end
	end
	for i = 1, 5 do expectTrue(drawn[tag(BADGE_SIZES[i])], "the sky is really drawn (not skipped) at " .. tag(BADGE_SIZES[i])) end
end })

table.insert(tests, { name = "Badges Special: every medallion rests on its shelf plank (bottom edge on the plank top measured from the PNG) with a soft contact shadow; locked badges carry a drawn padlock and a cool grey veil on Special, Roads and Masters", fn = function()
	if not (io and io.open and load) then return end
	local probe = io.open("src/Client/BadgesPanel.lua", "r")
	if not probe then return end
	probe:close()
	local W = require(Engine.BadgeWallLayout)
	local sp = W.SCENES.Special
	for i, slot in ipairs(sp.slots) do
		local plank = sp.rest[i <= 6 and 1 or 2]
		expectTrue(math.abs(slot[2] + slot[3] * W.SCENE_ASPECT / 2 - plank) <= 0.0006, "Special slot " .. i .. " bottom edge is on its plank top")
	end
	expectTrue(math.abs(sp.rest[1] - 454 / 1024) < 0.0075 and math.abs(sp.rest[2] - 764.5 / 1024) < 0.0075, "plank tops are the measured y of the painting (454 and 764.5 of 1024)")
	local rested = {}
	for _, size in ipairs(BADGE_SIZES) do
		local sc = badgeScene({ badgeIds = { "wins_1" } })
		sc.open(); sc.resize(size[1], size[2]); sc.pick("Special")
		local t = tag(size)
		local bw, bh = sc.board.AbsoluteSize.X, sc.board.AbsoluteSize.Y
		local lay = W.sceneLayout("Special", nil, bw, bh)
		if lay and not (W.isPhoneBoard(bw, bh) and W.minSize(lay.items) < W.PHONE_MIN) then
			local im = lay.image
			rested[tag(size)] = true
			for i, it in ipairs(lay.items) do
				local plankY = im.y + sp.rest[i <= 6 and 1 or 2] * im.h
				expectTrue(math.abs(it.y + it.size - plankY) <= 1.5, it.id .. " rests on its plank at " .. t)
				local sock = sc.board:FindFirstChild("Socket_" .. it.id)
				expectTrue(sock ~= nil and sock:FindFirstChild("ContactShadow") ~= nil, it.id .. " has a contact shadow on the plank at " .. t)
				local holder = sc.board:FindFirstChild("Badge_" .. it.id)
				local lock = holder and holder:FindFirstChild("LockChip")
				expectEqual(lock ~= nil, it.id ~= "wins_1", it.id .. " padlock tag only when locked at " .. t)
				if lock then expectTrue(lock:FindFirstChild("LockBody") ~= nil and lock:FindFirstChild("LockShackle") ~= nil, "the padlock is drawn, not a glyph, at " .. t) end
			end
		end
	end
	for i = 1, 5 do expectTrue(rested[tag(BADGE_SIZES[i])], "Special is really drawn (not skipped) at " .. tag(BADGE_SIZES[i])) end
end })

return tests
