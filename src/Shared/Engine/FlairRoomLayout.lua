--[[
	Shared/Engine/FlairRoomLayout.lua
	Pure data mapping and layout maths for the Flair dressing room (Client/FlairDressingRoom.lua). No Roblox calls, so
	it is unit tested. Rects are { x, y, w, h } in the panel's local pixels.

	Data (from Flair.view, never a hardcoded list):
	  drawers(view)          one category per Flair slot: id, name, icon, ownedCount, total, items
	                         item.state = "equipped" | "owned" | "locked"; locked items carry tag (brass tag text) and ratio
	  equippedSlots(view)    one entry per slot: the equipped option (or the slot default)
	  detail(item)           what the detail card says and which of Equip / Preview / Buy it offers
	Layout:
	  rects(W, H)            title, bundle, stage, mirror, curtains, detail card, equipped slots, cabinet, close
	  drawerRects(cab, n, openIndex)   closed drawer fronts plus the open tray (a drawer's tray sits under its own front)
	  cell(compact), grid(trayW, count, cell)   medallion cells inside a tray
	  placeTooltip(anchor, size, screen, avoid)   one tooltip, clamped on screen and clear of the live preview
]]

local FlairRoomLayout = {}

local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end

FlairRoomLayout.TAG_LABEL = {
	rank = "Rank", stake = "Stake", quests = "Quests", legend = "Legend", achievement = "Achievement", store = "Store",
}

-- ===== data mapping =====

local function tagText(option)
	if option.store then return "Tavern Store" end
	local label = FlairRoomLayout.TAG_LABEL[option.unlockKind or ""]
	if option.goal and label then
		return string.format("%s %d of %d", label, math.floor(option.progress or 0), math.floor(option.goal))
	end
	return label or "Locked"
end
FlairRoomLayout.tagText = tagText

function FlairRoomLayout.drawers(view)
	local out = {}
	if not view or not view.slots then return out end
	for _, slot in ipairs(view.slots) do
		local items, owned = {}, 0
		for _, option in ipairs(slot.options) do
			local state = option.equipped and "equipped" or (option.owned and "owned" or "locked")
			if option.owned then owned = owned + 1 end
			local ratio = nil
			if state == "locked" and option.goal and option.goal > 0 and not option.store then
				ratio = clamp((option.progress or 0) / option.goal, 0, 1)
			end
			items[#items + 1] = {
				id = option.id, slotId = slot.id, name = option.name, icon = option.icon, rarity = option.rarity or "common",
				state = state, hint = option.hint or "", store = option.store == true, default = option.default == true,
				tag = state == "locked" and tagText(option) or nil, ratio = ratio, option = option,
			}
		end
		out[#out + 1] = { id = slot.id, name = slot.name, icon = slot.icon, ownedCount = owned, total = #items, items = items }
	end
	return out
end

function FlairRoomLayout.equippedSlots(view)
	local out = {}
	if not view or not view.slots then return out end
	for _, slot in ipairs(view.slots) do
		local pick = nil
		for _, option in ipairs(slot.options) do
			if option.equipped then pick = option break end
		end
		out[#out + 1] = {
			slotId = slot.id, slotName = slot.name, slotIcon = slot.icon,
			optionId = pick and pick.id or nil, optionName = pick and pick.name or "Nothing", optionIcon = pick and pick.icon or slot.icon,
			option = pick,
		}
	end
	return out
end

function FlairRoomLayout.detail(item)
	if not item then
		return { title = "Pick a piece", how = "Open a drawer and tap a piece to see how to get it.", canEquip = false, canUnequip = false, canPreview = false, canBuy = false, status = nil }
	end
	local how, status
	if item.state == "equipped" then how, status = "Equipped right now.", "Equipped"
	elseif item.state == "owned" then how = "Unlocked. Tap Equip to wear it."
	else
		status = "Locked"
		local line = item.hint ~= "" and item.hint or "Keep playing to unlock it."
		if item.store then line = "Sold in the Tavern Store." end
		how = (item.tag and (item.tag .. ". ") or "") .. line
	end
	return {
		title = item.name, how = how, status = status,
		canEquip = item.state == "owned", canUnequip = item.state == "equipped" and not item.default,
		canPreview = true, -- preview is cosmetic only, so locked pieces can be tried too
		canBuy = item.state == "locked" and item.store,
	}
end

-- The Flair panel sits right of the HUD sidebar (240 px plus a gap), like the Tavern Ledger desk.
function FlairRoomLayout.panelRect(vpX, vpY)
	local compact = vpX < 900
	local left = compact and 12 or 260
	local right = compact and 12 or 20
	local h = vpY * 0.9
	return { x = left, y = (vpY - h) / 2, w = math.max(200, vpX - left - right), h = h }
end

-- ===== layout =====
-- Three calm columns: category tabs (left), a grid of flair tiles (centre), a preview plate (right) holding the live
-- preview and the detail card with Equip, Unequip, Preview and Buy. On narrow panels (phones) the tabs become a row
-- on top, the grid sits in the middle and the preview plate sits at the bottom. Nothing overlaps anything else.

local NARROW_W = 760
FlairRoomLayout.PLATE_EDGE = 12 -- clear px between the title plate and the page edge (left and top)
FlairRoomLayout.TITLE_PAD = 22 -- the title words sit this far inside their carved plate, clear of its border
FlairRoomLayout.TITLE_Y = 15 -- the title box top; its plate (3 px bigger each side) starts at PLATE_EDGE px under the panel top, which also clears the Tome tab strip
FlairRoomLayout.COL_BOTTOM = 10 -- clear px between the columns' bottom (plate, detail card) and the footer line

function FlairRoomLayout.isCompact(W, H)
	return W < 1100 or H < 640
end

function FlairRoomLayout.isNarrow(W)
	return W < NARROW_W
end

-- The category tabs on a narrow panel: one row when every tab keeps TAB_MIN_W px, else two rows (a phone's four tabs are 150 px each, not 48).
FlairRoomLayout.TAB_MIN_W = 110
FlairRoomLayout.TAB_H = 44
function FlairRoomLayout.tabGrid(w, n, narrow)
	n = math.max(1, n or 1)
	if not narrow then return { cols = 1, rows = n } end
	local g = 6
	local one = (w - (n - 1) * g) / n
	if one >= FlairRoomLayout.TAB_MIN_W or n < 3 then return { cols = n, rows = 1 } end
	local cols = math.ceil(n / 2)
	return { cols = cols, rows = math.ceil(n / cols) }
end

-- goClear (px, optional): the plain layout keeps this much of the panel's left edge free (the Studio Go tab covers it over the window's middle),
-- so the tabs, grid and preview plate start right of it. nTabs: how many category tabs there are (a narrow panel stacks them in rows).
function FlairRoomLayout.rects(W, H, goClear, nTabs)
	local compact = FlairRoomLayout.isCompact(W, H)
	local narrow = FlairRoomLayout.isNarrow(W)
	local m = compact and 10 or 16
	local left = math.max(m, goClear or 0)
	local gap = compact and 8 or 12
	-- a portrait phone stacks the header: the title, the info line wrapped under it, then the Flair Bundle plate (the title had 90 px beside the plate)
	local stacked = narrow and W < 500
	-- the header height: when the info line must wrap on a short landscape phone (a 592 px window) the title and two info lines need 60 px of box
	local xClear = 52 + 8
	local btnW = stacked and (W - 2 * m - xClear) or (narrow and 180 or 240) -- short landscape phones: the title keeps about 370 px
	local subWraps = not stacked and (W - 2 * m - xClear - btnW - 10) < #FlairRoomLayout.SUB_TEXT * 0.58 * 15
	-- the title plate starts TITLE_Y px under the panel top (the plate hugs the words with 3 px of its own), which is 8 px or more under the Tome tab strip
	local TITLE_Y = FlairRoomLayout.TITLE_Y
	local topH = stacked and 138 or (subWraps and 84 or (compact and 72 or 82))
	local bottomH = compact and 40 or 54
	-- the columns end COL_BOTTOM px above the footer line, so the detail card keeps a clear bottom margin inside the page
	local cy, ch, cw = topH, H - topH - bottomH - (compact and 0 or FlairRoomLayout.COL_BOTTOM), W - left - m
	local pad = compact and 8 or 10
	local tabs, grid, plate
	if narrow then
		local tg = FlairRoomLayout.tabGrid(cw, nTabs or 4, true)
		local tabsH = tg.rows * FlairRoomLayout.TAB_H + (tg.rows - 1) * 6
		local plateH = math.max(200, math.floor(ch * 0.42))
		tabs = { x = left, y = cy, w = cw, h = tabsH }
		plate = { x = left, y = cy + ch - plateH, w = cw, h = plateH }
		grid = { x = left, y = cy + tabsH + gap, w = cw, h = math.max(40, plate.y - gap - (cy + tabsH + gap)) }
	else
		local tabsW = compact and 140 or 190
		local plateW = math.max(260, math.min(460, math.floor(cw * 0.34)))
		tabs = { x = left, y = cy, w = tabsW, h = ch }
		plate = { x = W - m - plateW, y = cy, w = plateW, h = ch }
		grid = { x = left + tabsW + gap, y = cy, w = plate.x - gap - (left + tabsW + gap), h = ch }
	end
	-- preview plate: live preview on top, detail card below it. A short plate (a landscape phone) shrinks the card to 108 px and the glass to
	-- 70 px so both stay inside it (the card used to run past the plate and the bottom of the window).
	local avail = plate.h - 2 * pad - gap
	local detailH = narrow and 108 or 168
	local mirrorFloor = narrow and 70 or 120
	if avail < detailH + mirrorFloor then detailH, mirrorFloor = math.min(detailH, 108), 70 end
	local mirrorH = math.max(mirrorFloor, avail - detailH)
	if mirrorH + detailH > avail then detailH = math.max(60, avail - mirrorH) end
	local mirror = { x = plate.x + pad, y = plate.y + pad, w = plate.w - 2 * pad, h = mirrorH }
	local detail = { x = plate.x + pad, y = mirror.y + mirror.h + gap, w = plate.w - 2 * pad, h = plate.y + plate.h - pad - (mirror.y + mirror.h + gap) }
	-- the Flair Bundle button ends left of the round Close X (44 px disc, 8 px in from the corner) and is wide enough for "Flair Bundle: Free in Studio"
	local btnH = narrow and math.min(44, topH - 20) or 34
	local tx = FlairRoomLayout.PLATE_EDGE + FlairRoomLayout.TITLE_PAD -- the plate starts PLATE_EDGE px in; the words start TITLE_PAD px inside it
	local titleR = { x = tx, y = TITLE_Y, w = (W - m - xClear - btnW - 10) - tx, h = topH - TITLE_Y - 4 }
	local bundleR = { x = W - xClear - btnW, y = math.max(TITLE_Y, math.floor((topH - btnH) / 2)), w = btnW, h = btnH }
	if stacked then
		titleR = { x = tx, y = TITLE_Y, w = (W - m - xClear) - tx, h = 64 }
		bundleR = { x = m, y = TITLE_Y + 68, w = btnW, h = btnH }
	end
	return {
		compact = compact, narrow = narrow, stacked = stacked, margin = m, left = left, gap = gap, pad = pad, topH = topH, bottomH = bottomH,
		title = titleR,
		bundle = bundleR,
		tabs = tabs, grid = grid, plate = plate, mirror = mirror, detail = detail,
		close = { x = math.floor((W - 110) / 2), y = H - bottomH + math.floor((bottomH - 34) / 2), w = 110, h = 34 },
	}
end

-- Title and info line sizes for the title rect (w px wide). Wide: one line each. Stacked (portrait phone): the info line wraps to two 15 px lines.
-- Text widths use 0.58 em per character, a little wider than Gotham.
FlairRoomLayout.TITLE_TEXT, FlairRoomLayout.SUB_TEXT = "Flair: the Dressing Room", "Looks only. Flair never changes your score."
function FlairRoomLayout.titleParts(titleW, stacked)
	local tSize = math.max(15, math.min(28, math.floor(titleW / (#FlairRoomLayout.TITLE_TEXT * 0.58))))
	local oneLine = titleW >= #FlairRoomLayout.SUB_TEXT * 0.58 * 16
	local sSize = oneLine and 16 or 15
	local wrapped = stacked or not (titleW >= #FlairRoomLayout.SUB_TEXT * 0.58 * sSize)
	-- a wrapped info line gets two 15 px lines (34 px); a title over a wrapped line on a landscape phone is 26 px so both fit the 60 px box
	local titleH = stacked and 30 or (wrapped and 26 or 29)
	return { titleSize = tSize, titleH = titleH, subSize = sSize, subWrapped = wrapped, subY = titleH, subH = wrapped and 34 or 18 }
end

-- The live preview glass (w x h px): a caption row on top, the sample score and the "You" name under it. A short glass (a phone's 70 px) stacks
-- them with no overlap; a tall one keeps the old proportions. Returns { short, score = { y, h }, name = { y, h }, scoreMax }.
function FlairRoomLayout.mirrorParts(w, h)
	if h >= 110 then
		return { short = false, score = { y = 0.25 * h, h = 0.3 * h }, name = { y = 0.74 * h - 0.07 * h, h = 0.14 * h } }
	end
	local capH, nameH = 24, 20
	local scoreH = math.max(18, h - capH - nameH - 6)
	return { short = true, score = { y = capH, h = scoreH }, name = { y = capH + scoreH + 2, h = nameH }, scoreMax = scoreH - 2 }
end

-- The brass plaque under the mirror holds "Live preview" and, once a piece is tried, "Previewing: name". Labels are centred with PLAQUE_PAD (6 px)
-- or more above and below. Two stacked labels need 2 x 18 + 2 x 6 = 48 px; a shorter plaque shows one line (the previewing name when there is one,
-- else the caption) so text never touches the plaque edge. Returns { mode = "one"|"two", live = rect|nil, previewing = rect|nil, textSize } (plaque-local).
FlairRoomLayout.PLAQUE_PAD = 6
FlairRoomLayout.PLAQUE_LINE = 18 -- a 15 px line of Gotham
function FlairRoomLayout.plaqueParts(w, h, hasPreview)
	local pad, line = FlairRoomLayout.PLAQUE_PAD, FlairRoomLayout.PLAQUE_LINE
	local sx = 14
	if hasPreview and h >= 2 * line + 2 * pad then
		local inner = h - 2 * pad
		local each = math.floor(inner / 2)
		local top = pad + math.floor((inner - 2 * each) / 2)
		return { mode = "two", textSize = 15,
			live = { x = sx, y = top, w = w - 2 * sx, h = each }, previewing = { x = sx, y = top + each, w = w - 2 * sx, h = each } }
	end
	local box = { x = sx, y = pad, w = w - 2 * sx, h = math.max(line, h - 2 * pad) }
	if hasPreview then return { mode = "one", textSize = 15, previewing = box } end
	return { mode = "one", textSize = 15, live = box }
end

-- Words on a painted category plate (h px tall): the name (22 px box) and, when the plate has room, the "n of m unlocked" line (18 px) under it
-- form one group centred on the plate with TAB_PAD (6 px) or more above and below. Returns { sub = bool, name = { y, h }, subY, subH }.
FlairRoomLayout.TAB_PAD = 6
function FlairRoomLayout.tabLabelParts(h)
	local pad = FlairRoomLayout.TAB_PAD
	local sub = h >= 22 + 2 + 18 + 2 * pad
	local total = sub and 42 or 22
	local top = math.floor((h - total) / 2)
	return { sub = sub, name = { y = top, h = 22 }, subY = top + 24, subH = 18 }
end

-- The "Coming soon" words on a spare plate: one 18 px line centred with 6 px or more above and below.
function FlairRoomLayout.soonParts(w, h)
	local lh = math.max(18, math.min(h - 2 * FlairRoomLayout.TAB_PAD, 22))
	return { x = 14, y = math.floor((h - lh) / 2), w = math.max(10, w - 28), h = lh }
end

-- n category tabs inside the tabs rect: stacked in a column, or side by side in a row (two rows on a phone, see tabGrid) when narrow.
function FlairRoomLayout.tabRects(tabs, n, narrow)
	local out = {}
	if n < 1 then return out end
	local g = 6
	if narrow then
		local tg = FlairRoomLayout.tabGrid(tabs.w, n, true)
		local w = math.floor((tabs.w - (tg.cols - 1) * g) / tg.cols)
		local h = tg.rows == 1 and tabs.h or FlairRoomLayout.TAB_H
		for i = 1, n do
			local c, r = (i - 1) % tg.cols, math.floor((i - 1) / tg.cols)
			out[i] = { x = tabs.x + c * (w + g), y = tabs.y + r * (h + g), w = w, h = h }
		end
	else
		local h = math.min(64, math.floor((tabs.h - (n - 1) * g) / n))
		for i = 1, n do out[i] = { x = tabs.x, y = tabs.y + (i - 1) * (h + g), w = tabs.w, h = h } end
	end
	return out
end

-- Inner layout of the detail card: name, how-to line and one row of buttons that share the width.
-- safe = true on the painted parchment: everything sits inside its safe area (about 12 percent in from the sides, 26 percent down from
-- the top where the scroll curls, 10 percent up from the bottom). When the stacked rows would not fit (a short card), the words take the
-- left share and the buttons the right, so the name, the line and the buttons never overlap.
FlairRoomLayout.CURL_INSET = 24 -- clear px between the parchment's flat paper edge and the card's words and buttons
FlairRoomLayout.NAME_GAP = 8 -- clear px between the card name box and the row of buttons
function FlairRoomLayout.detailParts(card, safe, count)
	local pad, bgap = 10, 8
	count = math.max(1, math.min(3, count or 3))
	-- the flat paper of the painted parchment (its nine-slice, Engine/StatsSceneLayout.parchmentRect) less CURL_INSET px each side, so the name and
	-- the buttons never touch the scroll's curled ends
	local sx, sxR = pad, pad
	if safe then
		sx, sxR = math.max(pad, math.floor(card.w * 0.12)), math.max(pad, math.floor(card.w * 0.12))
		local okp, pr = pcall(function() return require(script.Parent.StatsSceneLayout).parchmentRect(card.w, card.h) end)
		if okp and pr then
			sx = math.max(sx, pr.x + FlairRoomLayout.CURL_INSET)
			sxR = math.max(sxR, card.w - (pr.x + pr.w) + FlairRoomLayout.CURL_INSET)
		end
	end
	local top = safe and math.floor(card.h * 0.25) or 6 -- the parchment's top curl is about a quarter of its height
	local bottom = safe and math.max(6, math.floor(card.h * 0.08)) or 8
	local innerW = math.max(40, card.w - sx - sxR)
	local btnH = card.h >= 90 and 44 or math.min(44, math.max(30, card.h - top - bottom - 26)) -- every button is a 44 px tap when the card has the room
	-- the card name keeps NAME_GAP clear px above the buttons (the Equipped chip sat 4 px under it): a short card sinks the buttons toward the
	-- bottom edge first (6 px floor), then shrinks the name box and its text (20 px down to 15 px) so the buttons stay 44 px tall
	local nameH, nameSize = 22, 20
	if safe and card.h - btnH - bottom < top + nameH + FlairRoomLayout.NAME_GAP then
		bottom = math.max(6, card.h - btnH - (top + nameH + FlairRoomLayout.NAME_GAP))
		local room = card.h - btnH - bottom - top - FlairRoomLayout.NAME_GAP
		if room < nameH then
			nameH = math.max(18, room)
			nameSize = nameH >= 20 and 17 or 15
		end
	end
	local by = card.h - btnH - bottom
	local howY = top + nameH + 2
	local howH = by - howY - 4
	-- the buttons are as wide as the row allows (never narrower than 140 px when the card has the room), left to right under the text
	local bw = math.min(190, math.floor((innerW - (count - 1) * bgap) / count))
	local buttons = {}
	local rowW = count * bw + (count - 1) * bgap
	local bx = sx + math.floor((innerW - rowW) / 2) -- the row of buttons is centred under the (centred) name
	for i = 1, 3 do buttons[i] = { x = bx + (i - 1) * (bw + bgap), y = by, w = bw, h = btnH } end
	-- the how-to line may run 12 px nearer the paper's edge than the name and buttons (still inside the flat paper) so it keeps two lines
	local hx, hw = math.max(pad, sx - 12), math.max(40, card.w - math.max(pad, sx - 12) - math.max(pad, sxR - 12))
	local how = howH >= 34 and { x = hx, y = howY, w = hw, h = howH } or { x = hx, y = howY, w = hw, h = 0 } -- no room for two lines: it is hidden, never under a button
	return { name = { x = sx, y = top, w = innerW, h = nameH }, nameSize = nameSize, how = how, buttons = buttons } -- the name box ends NAME_GAP (8) px or more above the buttons
end

-- Flair tile: a solid plate with a round icon on top and the name plus a status line on the plate below it.
function FlairRoomLayout.cell(compact)
	local med = compact and 56 or 68
	return { med = med, w = compact and 108 or 128, h = 6 + med + 4 + 34 + 2 + 18 + 6, nameH = 34, tagH = 18 }
end

-- Tiles share the grid width evenly: as many columns as fit at the base width, then every tile grows to the same
-- width so the row fills the grid, left aligned to the grid padding.
function FlairRoomLayout.grid(areaW, count, cell)
	local gap, pad = 8, 8
	local usable = areaW - 2 * pad
	local cols = math.max(1, math.floor((usable + gap) / (cell.w + gap)))
	local w = math.floor((usable - (cols - 1) * gap) / cols)
	local out = {}
	for i = 1, count do
		local c, r = (i - 1) % cols, math.floor((i - 1) / cols)
		out[i] = { x = pad + c * (w + gap), y = 8 + r * (cell.h + gap), w = w, h = cell.h }
	end
	local rows = math.ceil(count / cols)
	return { cells = out, cols = cols, canvasH = 8 + rows * (cell.h + gap) }
end

local function hit(a, b)
	return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end
FlairRoomLayout.intersects = hit

-- The single tooltip: try above, below, right and left of the anchor; the first spot fully on screen and clear of
-- `avoid` (the live preview) wins; otherwise clamp the best candidate on screen.
function FlairRoomLayout.placeTooltip(anchor, size, screen, avoid)
	local mg = 8
	local function fit(x, y)
		return clamp(x, mg, math.max(mg, screen.w - size.w - mg)), clamp(y, mg, math.max(mg, screen.h - size.h - mg))
	end
	local cx = anchor.x + anchor.w / 2 - size.w / 2
	local cy = anchor.y + anchor.h / 2 - size.h / 2
	local ys = { anchor.y - size.h - 6, anchor.y + anchor.h + 6 }
	local xs = { cx, anchor.x, anchor.x + anchor.w - size.w }
	local candidates = {}
	for _, y in ipairs(ys) do
		for _, x in ipairs(xs) do candidates[#candidates + 1] = { x, y } end
	end
	candidates[#candidates + 1] = { anchor.x + anchor.w + 6, cy }
	candidates[#candidates + 1] = { anchor.x - size.w - 6, cy }
	if avoid then -- last resorts: just right of the preview, then just below it
		candidates[#candidates + 1] = { avoid.x + avoid.w + mg, anchor.y - size.h - 6 }
		candidates[#candidates + 1] = { avoid.x + avoid.w + mg, anchor.y + anchor.h + 6 }
		candidates[#candidates + 1] = { anchor.x, avoid.y + avoid.h + mg }
	end
	local first = nil
	for _, cand in ipairs(candidates) do
		local x, y = fit(cand[1], cand[2])
		local rect = { x = x, y = y, w = size.w, h = size.h }
		first = first or rect
		if not (avoid and hit(rect, avoid)) and not hit(rect, anchor) then
			return x, y
		end
	end
	return first.x, first.y
end

return FlairRoomLayout
