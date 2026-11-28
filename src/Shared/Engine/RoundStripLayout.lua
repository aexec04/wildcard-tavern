--[[
	Shared/Engine/RoundStripLayout.lua
	The ONE slim strip under the Round Select subtitle, as pure numbers (Client/MapStrip builds the live Instances from these rects,
	Tests/RoundStripTests checks them at every window size). Pure Lua, no Roblox APIs. Kid safe, no em dashes.

	spec(state)                      -> what the strip shows: stop name and art, the next event stop, rule badges, event plates
	layout(w, h, spec)               -> rects in screen px (see below); a short or narrow window collapses to one 44 px map button
	tipRect(w, h, lay, subject, text) -> where the single tooltip stands: in the header row beside the subtitle, never over the title,
	                                    the subtitle, the Tips plate, the strip, the cards or their tags

	Full strip (windows 800 px high or more and 1400 px wide or more), left to right inside one 48 px plate centred under the subtitle:
	  rule badges (icon + 2 word label, at most 3, the rest fold into "+N")  |  stop icon + stop name  |  tiny road (hero dot, next event
	  icon)  |  event icon plates (Night Market, side stops, Shrine; only on the Nights they exist)  |  map button
	Collapsed (everything else): one 44 px map button beside the title (beside the Tips plate on a phone) with a count badge; a tap opens a modal.
]]

local RoundSelectLayout = require(script.Parent.RoundSelectLayout)

local M = {}

M.STRIP_H, M.STRIP_TOP = 48, 84 -- the subtitle ends at 84
M.PLATE = 44 -- badges, event plates and the map button: 44 px targets
M.TEXT = 15
M.CHAR = 10 -- generous px per character at 15 px bold serif
M.PAD, M.GAP = 10, 6
M.ICON = 28
M.MAX_BADGES = 3
M.FULL_W, M.FULL_H = 1400, 800 -- under either, the strip collapses to the map button
M.MARGIN = 20
M.TOPBAR_W = 200 -- the Roblox menu, chat and mic icons cover the top left, so the tooltip stays right of them
M.TIP_W, M.TIP_LINE, M.TIP_MAX_LINES, M.TIP_TOP = 300, 18, 3, 8
M.TITLE_TOP, M.TITLE_H, M.TITLE_CHAR = 14, 44, 20 -- 34 px bold title
M.SUB_TOP, M.SUB_H, M.SUB_CHAR = 58, 26, 10 -- 18 px subtitle
M.TAG_W, M.TAG_H, M.TAG_X, M.TAG_UP = 144, 24, 10, 12 -- the "You are here" chip rides the card top edge (Client/RoundSelect statusChip)
M.ROAD_W = 120

local function rect(x, y, w, h) return { x = x, y = y, w = w, h = h } end
M.rect = rect

function M.overlaps(a, b)
	return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

function M.textW(s, perChar)
	return math.ceil(#tostring(s or "") * (perChar or M.CHAR))
end

-- ===== what the strip shows =====

local function trimThe(name)
	return (tostring(name or ""):gsub("^The ", ""))
end

-- state -> { stopName, stopArt, night, hasNext, nextLine, badges = { {id,label,text,art,artKey,emoji} }, events = { {id,kind,label,text} } }
function M.spec(state)
	local WorldMap = require(script.Parent.WorldMap)
	local MapEvents = require(script.Parent.MapEvents)
	local NightBoons = require(script.Parent.NightBoons)
	local Rules = require(script.Parent.MapStripRules)
	state = type(state) == "table" and state or {}
	local night = math.max(1, math.floor(tonumber(state.night) or 1))
	local out = { night = night, badges = {}, events = {} }
	local strip = Rules.strip(state)
	local stopId = WorldMap.currentStop(state)
	local stop = stopId and WorldMap.Stops[stopId]
	out.stopName = stop and trimThe(stop.name) or trimThe(Rules.regionName(night))
	out.stopArt = stop and stop.art or nil
	out.hereLine = strip.here
	out.nextLine = strip.next
	out.eventNight = strip.eventNight
	out.hasNext = strip.eventNight ~= nil
	-- Night rule badges: the Night boon, then the Crowd Rules of Endless Mode, then the welcome note on a new profile
	local view = NightBoons.view(state)
	if view then
		out.badges[#out.badges + 1] = { id = view.id, label = view.name, text = view.name .. ": " .. view.text, art = "boon_icons", artKey = view.id, emoji = view.icon }
	end
	for _, rule in ipairs(type(state.crowdRules) == "table" and state.crowdRules or {}) do
		if type(rule) == "table" and rule.name then
			out.badges[#out.badges + 1] = { id = rule.id or rule.name, label = rule.name, text = rule.name .. ": " .. tostring(rule.text or ""), art = "endless_rules", artKey = rule.id, emoji = rule.icon }
		end
	end
	if state.welcomeEase == true then
		out.badges[#out.badges + 1] = { id = "welcome", label = "Welcome Bonus", text = require(script.Parent.WelcomeEase).LINE, art = "menu_icons", artKey = "tutorial" }
	end
	-- event plates: Night Market (opens its window), side stops (open theirs), the Shrine (a note, it lives on the boon pick)
	local mapEvents = type(state.mapEvents) == "table" and state.mapEvents or {}
	if state.phase == "roundSelect" and mapEvents.market then
		out.events[#out.events + 1] = { id = "market", kind = "market", label = "Night Market", text = "Night Market: pay " .. MapEvents.MARKET_PRICE .. " Tips to put a Mark on one card." }
	end
	for _, s in ipairs(type(state.sideStops) == "table" and state.sideStops or {}) do
		out.events[#out.events + 1] = { id = s.id, kind = "side", label = s.name, text = tostring(s.name) }
	end
	if MapEvents.isEventNight(night) and state.round == 1 then
		out.events[#out.events + 1] = { id = "shrine", kind = "shrine", label = "Shrine", text = "Shrine: pay " .. MapEvents.SHRINE_COST .. " Tips for a new set of boons when a Night opens." }
	end
	return out
end

-- ===== header rects the strip must stay clear of =====

function M.header(w, h, titleChars, subChars)
	local out = {}
	local tw = (titleChars or 9) * M.TITLE_CHAR
	local sw = (subChars or 52) * M.SUB_CHAR
	out.title = rect(math.floor(w / 2 - tw / 2), M.TITLE_TOP, tw, M.TITLE_H)
	out.subtitle = rect(math.floor(w / 2 - sw / 2), M.SUB_TOP, sw, M.SUB_H)
	out.tips = RoundSelectLayout.rects(w, h, false).tips
	return out
end

-- the three "You are here" / "Up next" chips that ride the card tops
function M.tags(w, h)
	local r = RoundSelectLayout.rects(w, h, true)
	local out = {}
	for i, c in ipairs(r.cards) do
		out[i] = rect(c.panel.x + M.TAG_X * r.scale, c.panel.y - M.TAG_UP * r.scale, M.TAG_W * r.scale, M.TAG_H * r.scale)
	end
	return out, r
end

function M.mode(w, h)
	if h < RoundSelectLayout.PHONE_BELOW then return "phone" end
	if h < M.FULL_H or w < M.FULL_W then return "compact" end
	return "full"
end

-- ===== layout =====

-- spec: { badges = { { label } }, stopName, hasNext, events = count, count = total shown on the collapsed button, titleChars, subChars }
function M.layout(w, h, spec)
	spec = spec or {}
	local head = M.header(w, h, spec.titleChars, spec.subChars)
	local out = { mode = M.mode(w, h), title = head.title, subtitle = head.subtitle, tips = head.tips, badges = {}, events = {} }
	local nBadges = #(spec.badges or {})
	local nEvents = math.max(0, math.floor(spec.events or 0))
	out.count = spec.count or (nBadges + nEvents)
	if out.mode == "full" then
		local x = M.PAD
		local y = 2
		local shown = math.min(nBadges, M.MAX_BADGES)
		local more = nBadges - shown
		for i = 1, shown do
			local label = spec.badges[i].label
			if i == M.MAX_BADGES and more > 0 then label = "+" .. (more + 1) end
			local bw = math.min(170, 8 + M.ICON + 6 + M.textW(label) + 10)
			out.badges[i] = rect(x, y, bw, M.PLATE)
			x = x + bw + M.GAP
		end
		out.overflow = more > 0 and (more + 1) or 0
		if shown > 0 then x = x + M.PAD - M.GAP end
		local nameW = math.min(200, M.textW(spec.stopName or ""))
		out.here = { icon = rect(x, 8, 32, 32), text = rect(x + 40, 0, nameW, M.STRIP_H) }
		x = x + 40 + nameW + 16
		out.road = rect(x, 2, M.ROAD_W, M.PLATE)
		x = x + M.ROAD_W + 10
		for i = 1, nEvents do
			out.events[i] = rect(x, 2, M.PLATE, M.PLATE)
			x = x + M.PLATE + M.GAP
		end
		x = x + (nEvents > 0 and (M.PAD - M.GAP) or 0)
		out.map = rect(x, 2, M.PLATE, M.PLATE)
		local sw = x + M.PLATE + M.PAD
		if sw <= w - 2 * M.MARGIN then
			local sx = math.floor((w - sw) / 2)
			out.strip = rect(sx, M.STRIP_TOP, sw, M.STRIP_H)
			-- children are strip relative; give screen copies too
			local function abs(r) return r and rect(sx + r.x, M.STRIP_TOP + r.y, r.w, r.h) or nil end
			out.abs = { badges = {}, events = {} }
			for i, r in ipairs(out.badges) do out.abs.badges[i] = abs(r) end
			for i, r in ipairs(out.events) do out.abs.events[i] = abs(r) end
			out.abs.here = { icon = abs(out.here.icon), text = abs(out.here.text) }
			out.abs.road, out.abs.map = abs(out.road), abs(out.map)
			return out
		end
		out.mode = "compact" -- too wide for this window: collapse
		out.badges, out.events, out.here, out.road, out.map, out.overflow = {}, {}, nil, nil, nil, nil
	end
	-- collapsed: one 44 px map button with a count badge
	if out.mode == "phone" then out.title, out.subtitle = rect(0, 0, 0, 0), rect(0, 0, 0, 0) end -- a phone hides the title and subtitle (Client/RoundSelect applyCompact)
	if out.mode == "phone" then
		-- beside the Tips plate (the title and subtitle are hidden on a phone), moved left until it is clear of every card tag
		local tags = M.tags(w, h)
		local x = head.tips.x - 8 - M.PLATE
		while x > M.TOPBAR_W do
			local r = rect(x, 0, M.PLATE, M.PLATE)
			local hit = false
			for _, t in ipairs(tags) do if M.overlaps(r, t) then hit = true end end
			if not hit then break end
			x = x - 10
		end
		out.button = rect(x, 0, M.PLATE, M.PLATE)
	else
		out.button = rect(head.title.x - 12 - M.PLATE, M.TITLE_TOP, M.PLATE, M.PLATE) -- beside the title
	end
	return out
end

-- ===== the single tooltip =====

function M.tipSize(slotW, text)
	local width = math.min(M.TIP_W, slotW)
	local perLine = math.max(1, math.floor((width - 20) / 9))
	local lines = math.min(M.TIP_MAX_LINES, math.max(1, math.ceil(#tostring(text or "") / perLine)))
	return width, 12 + lines * M.TIP_LINE
end

-- subject: the rect of the badge or plate being pointed at (screen px). Returns a rect, or nil when no clear spot exists (collapsed mode).
function M.tipRect(w, h, lay, subject, text)
	if not (lay and lay.strip) then return nil end
	local leftEdge, rightEdge = M.TOPBAR_W, lay.subtitle.x - 12 -- left slot: the header row left of the subtitle
	local rLeft, rRight = lay.subtitle.x + lay.subtitle.w + 12, lay.tips.x - 12 -- right slot: between the subtitle and the Tips plate
	local cx = subject.x + subject.w / 2
	local slots = {}
	local left = { x = leftEdge, w = rightEdge - leftEdge }
	local right = { x = rLeft, w = rRight - rLeft }
	if cx < w / 2 then slots = { left, right } else slots = { right, left } end
	for _, s in ipairs(slots) do
		if s.w >= 220 then
			local tw, th = M.tipSize(s.w, text)
			local x = math.max(s.x, math.min(s.x + s.w - tw, math.floor(cx - tw / 2)))
			return rect(x, M.TIP_TOP, tw, th)
		end
	end
	return nil
end

return M
