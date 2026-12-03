--[[
	Shared/Tests/FlairGlassPlaque.lua
	The Flair page fixes seen live: the mirror reads as a framed mirror (brass arch, inset gradient glass, highlight streak, all drawn in code),
	the plaque labels sit centred with 6 px or more above and below, the card name keeps 8 px clear above the buttons. The live page is built on
	the fake Roblox (Tests/TomeRoomFallback), so the tests use the same layout functions as the live UI, at 1920x1080, 1404x1080, 1280x720,
	844x390, 390x844 and 360x640 (painted and plain). Also: 8 px gaps, 44 px taps, 15 px text, nothing under the 104x44 top-left HUD zone or
	the Go tab, and Calm mode builds no tween.
]]

local TestRunner = require(script.Parent.TestRunner)
local Sweep = require(script.Parent.LayoutSweep)
local Fallback = require(script.Parent.TomeRoomFallback)
local Engine = script.Parent.Parent.Engine
local expectTrue, expectEqual = TestRunner.expectTrue, TestRunner.expectEqual

local tests = {}
local SIZES = { { 1920, 1080 }, { 1404, 1080 }, { 1280, 720 }, { 844, 390 }, { 390, 844 }, { 360, 640 } }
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
local function apart(a, b, gap)
	gap = gap or 0
	return a.x >= b.x + b.w + gap - 0.01 or b.x >= a.x + a.w + gap - 0.01 or a.y >= b.y + b.h + gap - 0.01 or b.y >= a.y + a.h + gap - 0.01
end

table.insert(tests, { name = "FlairSceneLayout.glass: the brass arch holds the inset glass and the highlight streak at every mirror size, the two glass pieces share one gradient ramp", fn = function()
	local Scene = require(Engine.FlairSceneLayout)
	for _, m in ipairs({ { w = 155, h = 455 }, { w = 108, h = 316 }, { w = 80, h = 160 }, { w = 200, h = 130 } }) do
		local G = Scene.glass(m)
		local t = m.w .. "x" .. m.h
		expectTrue(G.inset >= 3, "the glass is inset by 3 px or more at " .. t)
		expectTrue(G.glass.top.x >= G.inset and G.glass.top.x + G.glass.top.w <= m.w - G.inset, "the glass circle sits inside the frame at " .. t)
		expectTrue(G.glass.body.x + G.glass.body.w <= m.w - G.inset and G.glass.body.y + G.glass.body.h <= m.h - G.inset + 0.5, "the glass body sits inside the frame at " .. t)
		expectTrue(G.streak.x >= G.glass.top.x and G.streak.x + G.streak.w <= G.glass.top.x + G.glass.top.w, "the streak is inside the glass width at " .. t)
		expectTrue(G.streak.y + G.streak.h <= G.glass.body.y + G.glass.body.h, "the streak ends above the glass bottom at " .. t)
		expectTrue(G.streak.w >= 4 and G.streak.w <= G.glass.top.w * 0.12, "the streak is a small highlight at " .. t)
		-- one ramp: where the circle ends its span and the body starts, the fractions agree with the shared line
		expectTrue(G.topSpan[1] == 0 and G.bodySpan[2] == 1 and G.bodySpan[1] < G.topSpan[2], "the pieces overlap on one 0 to 1 ramp at " .. t)
	end
end })

table.insert(tests, { name = "FlairRoomLayout.plaqueParts: labels are centred with 6 px or more above and below, 15 px text, never overlapping, at every plaque height from 30 px", fn = function()
	local FL = require(Engine.FlairRoomLayout)
	for h = 30, 90 do
		for _, two in ipairs({ false, true }) do
			local p = FL.plaqueParts(300, h, two)
			expectTrue(p.textSize >= 15, "text is 15 px or more at h " .. h)
			local lo, hi = math.huge, -math.huge
			local rects = {}
			for _, r in ipairs({ p.live or false, p.previewing or false }) do
				if r then
					rects[#rects + 1] = r
					lo, hi = math.min(lo, r.y), math.max(hi, r.y + r.h)
					expectTrue(r.h >= 18, "a label box is 18 px or more at h " .. h)
				end
			end
			expectTrue(#rects >= 1, "one label at least at h " .. h)
			expectTrue(lo >= 6 and h - hi >= 6, "6 px above and below at h " .. h .. " (" .. lo .. ", " .. (h - hi) .. ")")
			expectTrue(math.abs(lo - (h - hi)) <= 1, "centred at h " .. h)
			if #rects == 2 then expectTrue(rects[1].y + rects[1].h <= rects[2].y, "two labels stack without overlap at h " .. h) end
		end
	end
end })

table.insert(tests, { name = "FlairRoomLayout.detailParts: the card name keeps 8 px clear above the buttons on every card height from 101 px", fn = function()
	local FL = require(Engine.FlairRoomLayout)
	for h = 101, 200 do
		for count = 1, 3 do
			local p = FL.detailParts({ w = 400, h = h }, true, count)
			expectTrue(p.buttons[1].y - (p.name.y + p.name.h) >= 8 - 0.01, "the name is 8 px or more above the buttons at h " .. h)
			expectTrue(p.nameSize >= 15 and p.name.h >= 18, "name text stays 15 px or more at h " .. h)
			expectTrue(p.buttons[1].y + p.buttons[1].h <= h - 6, "buttons end inside the card at h " .. h)
			expectTrue(p.buttons[1].h >= 44, "buttons are 44 px tall at h " .. h)
		end
	end
end })

table.insert(tests, { name = "FlairSceneLayout.place: tab, Coming soon and plaque rects sit on the painted plates (art centre plus artDy, scaled) and tap rects are 44 px, at the six sizes", fn = function()
	local Scene = require(Engine.FlairSceneLayout)
	local FL = require(Engine.FlairRoomLayout)
	for _, size in ipairs(SIZES) do
		local R = FL.rects(size[1], size[2] - 83, nil, 4)
		local S = Scene.place(size[1], size[2] - 83 - R.topH - R.bottomH)
		if S.ok then
			local t = tag(size)
			local s, iy = S.scale, S.image.y
			for i, pt in ipairs(Scene.PICTURE.tabs) do
				local want = iy + (pt.y + Scene.artDy(pt.y + pt.h / 2) + pt.h / 2) * s
				expectTrue(math.abs(S.tabs[i].y + S.tabs[i].h / 2 - want) <= 1.5, "tab " .. i .. " rect is centred on its painted plate at " .. t)
				expectEqual(S.tabs[i].x, math.floor(S.image.x + pt.x * s), "tab " .. i .. " has the art's left edge at " .. t)
				local tap = Scene.tapRect(S.tabs[i])
				expectTrue(tap.h >= 44 and math.abs(tap.y + tap.h / 2 - (S.tabs[i].y + S.tabs[i].h / 2)) <= 1, "tab " .. i .. " tap is 44 px and centred on the plate at " .. t)
			end
			local pp = Scene.PICTURE.plaque
			expectTrue(math.abs(S.plaque.y + S.plaque.h / 2 - (iy + (pp.y + Scene.artDy(pp.y + pp.h / 2) + pp.h / 2) * s)) <= 1.5, "the plaque rect is centred on the painted plaque at " .. t)
		end
	end
end })

-- the live page: painted and plain, at the six sizes
local function pageFindings(size, forced)
	local found = {}
	local run = function()
		local o = Fallback.open("flair", size, false, { tweens = 0 })
		local t = tag(size) .. (forced and " plain" or " painted")
		local function note(msg) found[#found + 1] = t .. ": " .. msg end
		local pr = Sweep.realRect(o.panel)
		local goRight = math.max(104, require(Engine.TomeFallback).GO_CLEAR)
		local card = named(o.panel, "DetailCard")[1]
		local c = card and Sweep.realRect(card)
		if card and os.getenv and os.getenv("FLAIR_DEBUG") then print(t, "card", c.w, c.h) end
		local plaqueNode = named(o.panel, "ScenePlaque")[1]
		local sceneOn = plaqueNode ~= nil and shown(plaqueNode) -- the painted room is on (small windows keep the plain layout)
		-- the framed mirror pieces
		local mirror = named(o.panel, "Mirror")[1]
		if not mirror then note("no Mirror") else
			if sceneOn then
				for _, n in ipairs({ "FrameTop", "FrameBody", "GlassTop", "GlassBody", "GlassStreak" }) do
					local p = named(mirror, n)[1]
					if not p or (not shown(p) and not (n == "GlassStreak" and mirror.AbsoluteSize.Y < 110)) then note(n .. " is missing or hidden") end
				end
				local gt = named(mirror, "GlassTop")[1]
				if gt and #gt:GetChildren() > 0 then
					local hasGrad = false
					for _, ch in ipairs(gt:GetChildren()) do if ch.ClassName == "UIGradient" then hasGrad = true end end
					if not hasGrad then note("the glass has no gradient") end
				end
			else
				local inner = named(mirror, "InnerFrame")[1]
				if not inner or not shown(inner) then note("plain mirror has no inner frame") end
			end
		end
		-- the plaque labels
		local plaque = named(o.panel, "ScenePlaque")[1]
		if plaque and shown(plaque) then
			local pq = Sweep.realRect(plaque)
			for _, ch in ipairs(plaque:GetChildren()) do
				if ch.ClassName == "TextLabel" and ch.Text ~= "" and shown(ch) then
					local r = Sweep.realRect(ch)
					if r.y - pq.y < 6 - 0.5 or (pq.y + pq.h) - (r.y + r.h) < 6 - 0.5 then note("plaque label '" .. ch.Text:sub(1, 14) .. "' has under 6 px of padding") end
					if ch.TextSize < 15 then note("plaque label text is " .. ch.TextSize .. " px") end
				end
			end
		end
		-- the card name against the buttons
		if card and shown(card) then
			local nameL, top = nil, nil
			for _, ch in ipairs(card:GetChildren()) do
				if ch.Name == "CardName" and shown(ch) then nameL = ch end
			end
			for _, ch in ipairs(card:GetChildren()) do
				if (ch.ClassName == "TextButton" or ch.Name == "StatusLabel") and shown(ch) and ch.AbsoluteSize.X > 0 then
					local r = Sweep.realRect(ch)
					if nameL then
						local n = Sweep.realRect(nameL)
						if r.y - (n.y + n.h) < 8 - 0.5 then note("the card name is only " .. math.floor(r.y - (n.y + n.h)) .. " px above " .. ch.Name) end
					end
					if ch.ClassName == "TextButton" and r.h < 44 - 0.5 then note(ch.Name .. " is " .. math.floor(r.h) .. " px tall") end
				end
			end
		end
		-- painted room: words on the category plates and the spare plates are centred with 6 px or more above and below
		if sceneOn then
			for _, tab in ipairs(o.panel:GetDescendants()) do
				if tab.ClassName == "TextButton" and tab.Name:sub(1, 4) == "Tab_" and shown(tab) then
					local pr2, lo, hi = Sweep.realRect(tab), math.huge, -math.huge
					for _, ch in ipairs(tab:GetChildren()) do
						if ch.ClassName == "TextLabel" and shown(ch) and ch.Text ~= "" then
							local r = Sweep.realRect(ch)
							lo, hi = math.min(lo, r.y - pr2.y), math.max(hi, r.y + r.h - pr2.y)
						end
					end
					if lo < 6 - 0.5 or pr2.h - hi < 6 - 0.5 then note(tab.Name .. " words have " .. math.floor(lo) .. " px above and " .. math.floor(pr2.h - hi) .. " below") end
					if math.abs(lo - (pr2.h - hi)) > 1.5 then note(tab.Name .. " words are not centred (" .. math.floor(lo) .. " above, " .. math.floor(pr2.h - hi) .. " below)") end
				end
			end
			for _, soon in ipairs(o.panel:GetDescendants()) do
				if soon.Name:sub(1, 9) == "SoonPlate" and shown(soon) then
					local r = Sweep.realRect(soon)
					local pw0, ph0 = Sweep.realRect(o.panel).w, Sweep.realRect(o.panel).h
					local RR = require(Engine.FlairRoomLayout).rects(pw0, ph0, nil, 4)
					local S = require(Engine.FlairSceneLayout).place(pw0, ph0 - RR.topH - RR.bottomH)
					local idx = tonumber(soon.Name:sub(10))
					local pl = S.tabs[idx]
					local pnl = Sweep.realRect(o.panel)
					if pl and math.abs((r.y + r.h / 2) - (pnl.y + RR.topH + pl.y + pl.h / 2)) > 3 then note(soon.Name .. " is off its plate's vertical centre") end
					if r.h < 18 - 0.5 then note(soon.Name .. " box is under 18 px") end
				end
			end
			-- the plaque label sits inside the plaque, centred
			if plaqueNode then
				local pq = Sweep.realRect(plaqueNode)
				local lbl = nil
				for _, ch in ipairs(plaqueNode:GetChildren()) do if ch.ClassName == "TextLabel" and ch.Text == "Live preview" then lbl = ch end end
				if not lbl or not shown(lbl) then note("the Live preview label is not on the plaque") else
					local r = Sweep.realRect(lbl)
					if r.y < pq.y or r.y + r.h > pq.y + pq.h then note("the Live preview label is outside the plaque") end
				end
			end
		end
		-- the card: name and buttons stay 24 px inside the parchment's paper, buttons centred under the name
		if card and shown(card) and c then
			local pr3 = require(Engine.StatsSceneLayout).parchmentRect(c.w, c.h)
			local paper = { x = c.x + pr3.x, w = pr3.w }
			local nameL = card:FindFirstChild("CardName")
			local nr = nameL and Sweep.realRect(nameL)
			local lo, hi = math.huge, -math.huge
			for _, ch in ipairs(card:GetChildren()) do
				if (ch.ClassName == "TextButton" or ch.Name == "StatusLabel") and shown(ch) and ch.AbsoluteSize.X > 0 then
					local r = Sweep.realRect(ch)
					lo, hi = math.min(lo, r.x), math.max(hi, r.x + r.w)
					if r.x < paper.x + 24 - 0.5 or r.x + r.w > paper.x + paper.w - 24 + 0.5 then note(ch.Name .. " is within 24 px of the parchment's curl") end
				end
			end
			if nr and (nr.x < paper.x + 24 - 0.5 or nr.x + nr.w > paper.x + paper.w - 24 + 0.5) then note("the card name box is within 24 px of the parchment's curl") end
			if nr and hi > lo and math.abs((lo + hi) / 2 - (nr.x + nr.w / 2)) > 1.5 then note("the buttons are not centred under the name") end
		end
		-- taps, text, HUD zone, Go tab for everything interactive
		for _, i in ipairs(o.panel:GetDescendants()) do
			local isText = i.ClassName == "TextButton" or i.ClassName == "TextLabel"
			if isText and shown(i) and i.AbsoluteSize.X > 0 and i.ClassName == "TextButton" then
				local r = Sweep.realRect(i)
				if r.h < 44 - 0.5 or r.w < 44 - 0.5 then
					-- close X and Bundle are measured by their own tests; list anything else under 44 px
					note(i.Name .. " is a " .. math.floor(r.w) .. "x" .. math.floor(r.h) .. " tap")
				end
				if r.x < 104 and r.y < 44 then note(i.Name .. " sits under the 104x44 HUD zone") end
			end
			if isText and shown(i) and i.AbsoluteSize.X > 0 and (i.Text or "") ~= "" and i.TextSize < 15 then
				note(i.Name .. " text is " .. i.TextSize .. " px")
			end
		end
		return found
	end
	if forced then return Fallback.forced("flair", run) end
	return run()
end

table.insert(tests, { name = "Flair page (live, painted and plain): framed mirror pieces exist, plaque labels keep 6 px, the card name keeps 8 px above its buttons, taps are 44 px, text is 15 px, nothing sits under the HUD zone, at the six sizes", fn = function()
	if not (io and io.open) then return end
	local all = {}
	for _, size in ipairs(SIZES) do
		for _, forced in ipairs({ false, true }) do
			for _, f in ipairs(pageFindings(size, forced)) do all[#all + 1] = f end
		end
	end
	if #all > 0 then print("Flair page findings (" .. #all .. "):\n" .. table.concat(all, "\n")) end
	expectEqual(#all, 0, "Flair page has " .. #all .. " findings")
end })

table.insert(tests, { name = "Flair page in Calm mode builds no tween while the framed mirror and plaque are laid out", fn = function()
	if not (io and io.open) then return end
	local calls = { tweens = 0 }
	for _, size in ipairs({ { 1920, 1080 }, { 1280, 720 }, { 360, 640 } }) do
		local o = Fallback.open("flair", size, true, calls)
		expectTrue(o.panel ~= nil, "Flair opens in Calm mode at " .. tag(size))
	end
	expectEqual(calls.tweens, 0, "no tween was created in Calm mode")
end })

return tests
