--[[
	Shared/Engine/ShopSceneLayout.lua
	Pure layout maths for the Counter v2 scene (the Shop overlay as a tavern counter with Marlo behind it). No Roblox
	calls, so it is unit tested. Rects are { x, y, w, h } in the play area's local pixels (the shop frame, right of the
	sidebar). Look only: nothing here knows about prices, offers or remotes.

	rects(W, H, counts) -> {
	  phone, area, wall, counter, surfaceY,          surfaceY = the counter's worn top surface line (items rest on it)
	  marlo,                                         painted Marlo (3:4), feet hidden behind the counter
	  offers = { rect... },                          Patron cards lying on the table in one row (a card is turned by cardTilt)
	  shadows = { rect... },                         soft oval contact shadow per offer, under its lower edge
	  packs = { rect... },                           smaller packs lying on the table under the Patrons
	  props = { bell, ledger, mug, candle },         bell = Reroll, ledger = Haggle; mug and candle are decor (nil on phones)
	  table, felt, fitted,                           the oval card table (its wood rim) and the felt inside it; every card, turned by its
	                                                 tilt, is inside the felt with TABLE_MARGIN to spare, which `fitted` says (false only
	                                                 when many cards crowd a small window). All nil on phones.
	  light,                                         warm light pool on the counter
	  tabs, nextBoss, leave, bubble                  controls and Marlo's speech plate
	}
	counts = { offers = n, packs = m } (defaults 3 and 2).
]]

local ShopSceneLayout = {}

ShopSceneLayout.HOVER_PX = 14        -- offers float this far above the counter surface
ShopSceneLayout.LIFT_PX = 6          -- extra lift on hover
ShopSceneLayout.BOB_PX = 5           -- gentle bob amplitude
ShopSceneLayout.BOB_PERIOD = 3.5     -- seconds
ShopSceneLayout.KEEPER_RATIO = 2 / 3   -- width / height of the painted innkeeper and courtier (1024 x 1536)
ShopSceneLayout.KEEPER_BASE = 0.82     -- the plank baked into the keeper art starts here (share of his height)
ShopSceneLayout.KEEPER_TOP = 0.08      -- the top of his head (the art has this much empty space above it)
ShopSceneLayout.MARLO_RATIO = 0.75   -- width / height of shop_marlo_behind (3:4)
ShopSceneLayout.ROW_GAP, ShopSceneLayout.ROW_PAD = 16, 14 -- Client/ShopCards row: gap between cards, padding at each end
ShopSceneLayout.CARD_RATIO = 0.72    -- width / height of an offer card
ShopSceneLayout.MAX_AMBIENT = 14     -- cap on ambient objects (motes, glow, sway)
ShopSceneLayout.HOVER_OVERLAP = 0.15 -- offers may overlap Marlo by this share of his width
ShopSceneLayout.MIN_W, ShopSceneLayout.MIN_H = 320, 400
ShopSceneLayout.FLOOR_W, ShopSceneLayout.FLOOR_H = 320, 300 -- a minimised or tiny window lays out as this size at least: no negative card sizes, the controls keep their 44 px
ShopSceneLayout.TIGHT_BELOW = 300 -- under this height the Next boss plate shares the tabs' row (below the 300 floor: phone landscape 360 and 390 high now stacks, because the corner icons (fixed by GearMenu at y 60 to 104) lay over the first card when the cards started at y 73)
ShopSceneLayout.SHORT_BELOW = 420 -- under this height a wide window uses the one row layout (800x360: the table cards were 77 px wide, the packs ran off the bottom)
ShopSceneLayout.FACE_X0, ShopSceneLayout.FACE_X1, ShopSceneLayout.FACE_H = 0.25, 0.75, 0.35 -- Marlo's face: middle half of his rect, top 35 percent
ShopSceneLayout.BOSS_MAX_W = 620
ShopSceneLayout.BOSS_PAD = 28 -- text keeps this far inside the ornate gold ends
ShopSceneLayout.BOSS_H = 44 -- the Next boss plate: tall enough for 18 px text inside the painted gold frame
ShopSceneLayout.BUBBLE_H = 58 -- Marlo's parchment speech plate: two lines of 16 px
ShopSceneLayout.TAB_GAP = 12 -- clear space between the tab row and the Next boss line
ShopSceneLayout.HUD_CLEAR_X = 108 -- the phone landscape tabs start here, clear of Roblox's menu and chat icons (104 px)
ShopSceneLayout.MIN_TOUCH = 44 -- smallest height of a tappable control (tabs, Next Round)
ShopSceneLayout.PHONE_GAP = 8 -- clear space between the Next boss plate, the corner icons, the tabs and the offer cards on a phone
ShopSceneLayout.TAB_GAP_X = 8 -- clear space between two tabs (ShopPaint.tabs)
ShopSceneLayout.TAB_TEXT_PHONE = 15 -- tab label size on a phone (the labels are shortened there so three fit right of the Roblox HUD)
local TAB_LABELS = { buy = { "Shop", "Shop" }, mypatrons = { "My Patrons", "Patrons" }, myrecipes = { "My Recipes", "Recipes" } }
-- tabLabel(key, phone) -> text, size : the phone tab bar is only 244 px wide at 360, so each slot is about 73 px: short words at 15 px
function ShopSceneLayout.tabLabel(key, phone)
	local l = TAB_LABELS[key] or { key, key }
	if phone then return l[2], ShopSceneLayout.TAB_TEXT_PHONE end
	return l[1], 16
end

-- The round card table: a wide oval (a rounded rectangle with half-circle ends, the same shape as the Menu room's felt table) with a
-- wood rim; every card lies on the felt, TABLE_MARGIN clear of the rim.
ShopSceneLayout.TABLE_RIM = 14       -- width of the wood rim around the felt (px; 12 to 16)
ShopSceneLayout.TABLE_MARGIN = 18    -- clear felt between a card and the rim (px)
ShopSceneLayout.TABLE_ASPECT = 1.5   -- table width over height: wide, never a square
ShopSceneLayout.TABLE_EDGE = 8       -- gap between the table and the foot of the screen
ShopSceneLayout.TABLE_FOOT = 30      -- the table's lower edge stays at least this far above the Next Round sign
ShopSceneLayout.TABLE_WIDTH = 0.88   -- the table takes this share of the room between Marlo and the bell (it was too big, over the shelves)
ShopSceneLayout.PACK_RATIO = 0.8     -- width / height of a pack's rect
ShopSceneLayout.PACK_SHARE_MIN = 0.4 -- the smallest share a pack may lie at to keep Patron cards at OFFER_GOAL_W
ShopSceneLayout.PACK_SHARE = 0.75    -- a pack is this share of a Patron card's width: packs lie smaller
ShopSceneLayout.DEAL_GAP = 8         -- between the Patron row and the pack row
ShopSceneLayout.OFFER_GOAL_W = 190  -- a normal offer card is at least this wide (230 tall) when the room can hold it: packs go beside the Patrons before the Patrons shrink
ShopSceneLayout.OFFER_MAX_W = 250    -- a lone offer never grows past this wide (about 250 x 320 at 1920 x 957)
ShopSceneLayout.READABLE_SCALE = 0.5-- the table grows taller on a small window until its Patron cards reach this card scale

-- A hand-dealt look: every card lies at its own visible, fixed angle (degrees), the same every visit: -5, +4, -3, +4 by slot. Offers
-- use slot 1 to n, packs go on from n + 1, so neighbours never lean the same way.
local TILTS = { -1.5, 1, -1, 1.5 } -- at most 1.5 degrees: names stay readable
function ShopSceneLayout.cardTilt(index)
	return TILTS[((math.max(1, math.floor(index)) - 1) % #TILTS) + 1]
end

-- The felt placemat (shop_card_mat, a wooden tray with a felt bed) every offer card rests on. The painted tray fills 0.918 of the picture's
-- width and 0.72 of its height, centred; the picture is stretched so the tray sticks out a few pixels past the card (4 percent, 3 to 5 px
-- sideways so neighbouring trays keep a gap inside ROW_GAP, 5 percent and 4 to 9 px vertically so the row's bottom padding shows it all).
ShopSceneLayout.MAT_FILL_X, ShopSceneLayout.MAT_FILL_Y = 0.918, 0.72
-- x, y (card-local, y counted from the card's top) and w, h of the picture for a card of w x h
function ShopSceneLayout.cardMat(w, h)
	local ox = math.min(5, math.max(3, w * 0.04))
	local oy = math.min(9, math.max(4, h * 0.05))
	local tw, th = w + 2 * ox, h + 2 * oy
	local iw, ih = tw / ShopSceneLayout.MAT_FILL_X, th / ShopSceneLayout.MAT_FILL_Y
	return { x = math.floor(w / 2 - iw / 2 + 0.5), y = math.floor(h / 2 - ih / 2 + 0.5), w = math.floor(iw + 0.5), h = math.floor(ih + 0.5),
		trayW = tw, trayH = th }
end

-- Crop rects (fractions of the generated 3:2 picture) for the pieces the model drew with empty margin.
-- shop_counter_props is one image with four props in a row; ImageRectOffset/Size are in the picture's pixels.
ShopSceneLayout.PROP_CROP = {
	bell = { 0.02, 0.36, 0.20, 0.38 },
	ledger = { 0.24, 0.35, 0.25, 0.37 },
	mug = { 0.55, 0.36, 0.21, 0.37 },
	candle = { 0.79, 0.29, 0.19, 0.45 },
}
-- shop_counter_top: the counter sits in the lower part of its picture.
ShopSceneLayout.COUNTER_CROP = { 0.0, 0.36, 1.0, 0.50 }

local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end
local function rect(x, y, w, h) return { x = math.floor(x + 0.5), y = math.floor(y + 0.5), w = math.floor(w + 0.5), h = math.floor(h + 0.5) } end

-- The Haggle control is the ledger book AND its name plate: one hit area as wide as the plate (at least HAGGLE_MIN_W) and as tall
-- as the book plus the plate (tag height 28 plus 12 gap, Client/ShopStage). Nothing else may be drawn over it.
ShopSceneLayout.HAGGLE_MIN_W = 84
ShopSceneLayout.HAGGLE_TAG = 40
-- frameH (optional): on a very short window the plate would hang below the screen, so the hit area stops 4 px above the foot and
-- the plate (which sits at the foot of the hit area) lies over the lower part of the book instead of being cut off.
function ShopSceneLayout.haggleHit(l, frameH)
	local w = math.max(l.w, ShopSceneLayout.HAGGLE_MIN_W)
	local h = l.h + ShopSceneLayout.HAGGLE_TAG
	if frameH and l.y + h > frameH - 4 then
		h = math.max(l.h, frameH - 4 - l.y)
	end
	return { x = l.x - (w - l.w) / 2, y = l.y, w = w, h = h }
end

-- The Reroll bell is a control like the ledger: its hit area is as wide as its name plate (REROLL_TAG_W) and as tall as the bell plus the
-- plate. On a very short window the plate would hang below the screen, so the hit area stops 4 px above the foot (plate over the bell).
ShopSceneLayout.REROLL_TAG_W, ShopSceneLayout.REROLL_TAG = 120, 40
ShopSceneLayout.SHORT_PILL = 30 -- a price plate hangs about this far under a card: the card rows keep it clear of the strip below
function ShopSceneLayout.bellHit(b, frameH)
	local w = math.max(b.w, ShopSceneLayout.REROLL_TAG_W)
	local h = b.h + ShopSceneLayout.REROLL_TAG
	if frameH and b.y + h > frameH - 4 then h = math.max(b.h, frameH - 4 - b.y) end
	return { x = b.x - (w - b.w) / 2, y = b.y, w = w, h = h }
end

-- The compact name plate under a prop: ONE rule for Reroll (the bell) and Haggle (the ledger), so the two always match. It shrinks to fit its
-- words (PLATE_CHAR_W px per letter, an upper bound for the 16 px bold face, plus PLATE_PAD each side), never narrower than PLATE_MIN_W or
-- wider than PLATE_MAX_W (a longer line, "Reroll 3, 2 short", is scaled down to fit, 11 px at the least), PLATE_H tall, centred under the prop with PLATE_GAP between them.
ShopSceneLayout.PLATE_H, ShopSceneLayout.PLATE_GAP, ShopSceneLayout.PLATE_PAD = 28, 12, 12
ShopSceneLayout.PLATE_MIN_W, ShopSceneLayout.PLATE_MAX_W, ShopSceneLayout.PLATE_CHAR_W = 72, 120, 9 -- 120 = REROLL_TAG_W: the phone layouts keep room for that much
function ShopSceneLayout.plateWidth(text)
	return clamp(#tostring(text or "") * ShopSceneLayout.PLATE_CHAR_W + 2 * ShopSceneLayout.PLATE_PAD, ShopSceneLayout.PLATE_MIN_W, ShopSceneLayout.PLATE_MAX_W)
end

-- Where the plate stands, in the same pixels as `prop` ({ x, y, w, h }). frameW and frameH (optional) keep it on screen: on a very short window the
-- plate would hang below the screen, so it lies over the lower part of the prop instead (4 px above the foot), never cut off.
function ShopSceneLayout.platePlace(prop, text, frameW, frameH, avoid)
	local w, h = ShopSceneLayout.plateWidth(text), ShopSceneLayout.PLATE_H
	local x = prop.x + (prop.w - w) / 2
	local y = prop.y + prop.h + ShopSceneLayout.PLATE_GAP
	if frameW then x = clamp(x, 4, math.max(4, frameW - w - 4)) end
	if frameH and y + h > frameH - 4 then y = math.max(0, frameH - 4 - h) end
	local below = rect(x, y, w, h)
	if not avoid or #avoid == 0 then return below end
	local function clear(r)
		if r.y < 0 or (frameH and r.y + r.h > frameH - 4) or (frameW and (r.x < 4 or r.x + r.w > frameW - 4)) then return false end
		for _, c in ipairs(avoid) do
			if ShopSceneLayout.intersects(r, c) then return false end
		end
		return true
	end
	-- under the prop; else just above it (the wall or shelf behind the counter), else beside it: the plate never lies over a card
	local gap = ShopSceneLayout.PLATE_GAP
	local tries = {
		below,
		rect(x, prop.y - gap - h, w, h),
		rect(prop.x + prop.w + gap, prop.y + (prop.h - h) / 2, w, h),
		rect(prop.x - gap - w, prop.y + (prop.h - h) / 2, w, h),
	}
	for _, r in ipairs(tries) do
		if clear(r) then return r end
	end
	return below
end

-- The smallest rect holding both a and b: the hit area of a control that is a prop AND its plate (the plate is only a label).
function ShopSceneLayout.union(a, b)
	local x0, y0 = math.min(a.x, b.x), math.min(a.y, b.y)
	local x1, y1 = math.max(a.x + a.w, b.x + b.w), math.max(a.y + a.h, b.y + b.h)
	return { x = x0, y = y0, w = x1 - x0, h = y1 - y0 }
end

function ShopSceneLayout.intersects(a, b)
	return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

function ShopSceneLayout.overlapArea(a, b)
	local w = math.min(a.x + a.w, b.x + b.w) - math.max(a.x, b.x)
	local h = math.min(a.y + a.h, b.y + b.h) - math.max(a.y, b.y)
	if w <= 0 or h <= 0 then return 0 end
	return w * h
end

function ShopSceneLayout.inside(r, area)
	return r.x >= area.x and r.y >= area.y and r.x + r.w <= area.x + area.w and r.y + r.h <= area.y + area.h
end

-- True when rect a comes within pad px of rect b (or lies over it).
function ShopSceneLayout.touches(a, b, pad)
	pad = pad or 0
	return a.x < b.x + b.w + pad and b.x < a.x + a.w + pad and a.y < b.y + b.h + pad and b.y < a.y + a.h + pad
end

-- Phones: portrait or very narrow play areas.
function ShopSceneLayout.isPhone(W, H)
	return W < 600 or W < H
end

-- The four corners of rect r turned by deg degrees about its centre (how a tilted card sits).
function ShopSceneLayout.corners(r, deg)
	local cx, cy = r.x + r.w / 2, r.y + r.h / 2
	local t = math.rad(deg or 0)
	local c, s = math.cos(t), math.sin(t)
	local out = {}
	for i, d in ipairs({ { -1, -1 }, { 1, -1 }, { 1, 1 }, { -1, 1 } }) do
		local dx, dy = d[1] * r.w / 2, d[2] * r.h / 2
		out[i] = { x = cx + dx * c - dy * s, y = cy + dx * s + dy * c }
	end
	return out
end

-- Is the point inside the table (a rounded rectangle whose ends are half circles of radius h / 2), shrunk by `inset` px all round?
-- inset = TABLE_RIM gives the felt, TABLE_RIM + TABLE_MARGIN the area a card may use.
-- Is the point inside the ellipse that fills rect `t` (the round platform's top seen from the front), shrunk by `inset` px all round?
function ShopSceneLayout.insideEllipse(t, inset, x, y)
	local a, b = t.w / 2 - inset, t.h / 2 - inset
	if a <= 0 or b <= 0 then return false end
	local dx, dy = (x - (t.x + t.w / 2)) / a, (y - (t.y + t.h / 2)) / b
	return dx * dx + dy * dy <= 1 + 1e-9
end

function ShopSceneLayout.insideTable(t, inset, x, y)
	local w, h = t.w - 2 * inset, t.h - 2 * inset
	if w <= 0 or h <= 0 then return false end
	local r = math.min(w, h) / 2
	local cx, cy = t.x + t.w / 2, t.y + t.h / 2
	local dx = math.max(math.abs(x - cx) - (w / 2 - r), 0)
	local dy = math.max(math.abs(y - cy) - (h / 2 - r), 0)
	return dx * dx + dy * dy <= r * r + 1e-6
end

-- True when all four corners of rect r, turned by deg, lie inside the table shrunk by `inset`.
function ShopSceneLayout.cardOnTable(t, r, deg, inset)
	for _, pt in ipairs(ShopSceneLayout.corners(r, deg)) do
		if not ShopSceneLayout.insideTable(t, inset, pt.x, pt.y) then return false end
	end
	return true
end

-- Deals the spread onto the table: one row of Patron cards and, under it, a row of smaller packs, both centred on the table. It takes
-- the biggest cards (width up to wMax) for which every corner of every card, turned by its own tilt, lies on the felt with
-- TABLE_MARGIN to spare, then the vertical spot that keeps the wide Patron row nearest the middle of the table. Returns two lists of
-- rounded rects (offers, packs).
local function dealOnTable(tbl, nOffers, nPacks, wMax)
	local gap, gapV = ShopSceneLayout.ROW_GAP, ShopSceneLayout.DEAL_GAP
	local inset = ShopSceneLayout.TABLE_RIM + ShopSceneLayout.TABLE_MARGIN + 1 -- one spare pixel for the rounding below
	local cx, cy = tbl.x + tbl.w / 2, tbl.y + tbl.h / 2
	-- The rects are the real cards (Engine/CardShape: 220 wide, the art 250 or 210 tall at scale 1, plus a 36 px name ribbon that does not
	-- scale). Client/ShopCards never draws a card below SCALE_MIN (see cardScales), so the layout never plans one smaller than that.
	local minW = ShopSceneLayout.SCALE_MIN * 220
	local function offerH(w) return 250 * w / 220 + 36 end
	local function packH(w) return 210 * w / 220 + 36 end
	local function build(w, yTop)
		local ho = offerH(w)
		local wp = math.max(w * ShopSceneLayout.PACK_SHARE, minW)
		local hp = packH(wp)
		local offers, packs = {}, {}
		local rowW = w * nOffers + gap * math.max(nOffers - 1, 0)
		for i = 1, nOffers do
			offers[i] = { x = cx - rowW / 2 + (i - 1) * (w + gap), y = yTop, w = w, h = ho }
		end
		local py = yTop + (nOffers > 0 and ho + gapV or 0)
		local packW = wp * nPacks + gap * math.max(nPacks - 1, 0)
		for i = 1, nPacks do
			packs[i] = { x = cx - packW / 2 + (i - 1) * (wp + gap), y = py, w = wp, h = hp }
		end
		local total = (nOffers > 0 and ho or 0) + ((nOffers > 0 and nPacks > 0) and gapV or 0) + (nPacks > 0 and hp or 0)
		return offers, packs, total, (nOffers > 0 and ho or 0)
	end
	local function fits(offers, packs)
		local index = 0
		for _, list in ipairs({ offers, packs }) do
			for _, r in ipairs(list) do
				index = index + 1
				if not ShopSceneLayout.cardOnTable(tbl, r, ShopSceneLayout.cardTilt(index), inset) then return false end
			end
		end
		return true
	end
	local function attempt(w)
		local _, _, total, ho = build(w, 0)
		local free = tbl.h - 2 * inset - total
		if free < 0 then return nil end
		local best, bestScore
		for k = 0, 12 do
			local yTop = tbl.y + inset + free * (k / 12)
			local offers, packs = build(w, yTop)
			if fits(offers, packs) then
				local score = math.abs(yTop + ho / 2 - cy)
				if not bestScore or score < bestScore then best, bestScore = { offers, packs }, score end
			end
		end
		return best
	end
	local top = math.floor(wMax)
	local w, found = top, nil
	while w >= minW and not found do
		found = attempt(w)
		if not found then w = w - 8 end
	end
	if found and w < top then -- the coarse step went past the best fit: climb back in 2 px steps
		for up = math.min(w + 6, top), w + 2, -2 do
			local better = attempt(up)
			if better then
				found = better
				break
			end
		end
	end
	local fitted = found ~= nil
	if not found then -- nothing fits even at the smallest size (a tiny window): centre the smallest spread anyway
		local _, _, total = build(minW, 0)
		found = { build(minW, math.max(cy - total / 2, tbl.y + ShopSceneLayout.TABLE_RIM)) } -- never above the felt (Marlo's speech plate is there)
	end
	local function rounded(list)
		local out = {}
		for i, r in ipairs(list) do out[i] = rect(r.x, r.y, r.w, r.h) end
		return out
	end
	return rounded(found[1]), rounded(found[2]), fitted
end


-- ONE painted room (shop_room_a, 1536 x 1024): the room image is cover-cropped (Roblox ScaleType Crop, centred) over the play area and
-- every rect below is a fraction of that picture, mapped through the crop. Fractions are x from the left, y from the top.
ShopSceneLayout.ROOM = {
	w = 1536, h = 1024,
	felt = { 0.38, 0.61, 0.85, 0.77 },        -- the green felt of the round table
	rim = { 0.35, 0.585, 0.875, 0.83 },       -- the wood rim around the felt
	counterTop = 0.47,                        -- the counter's back edge (where its top surface starts)
	surface = 0.53,                           -- the front edge of the counter top: Patron cards may rise to here, no higher
	counterFront = 716 / 1024,                -- foot of the counter's front panel (measured: the floor's dark line is row 716)
	counterBack = 486 / 1024,                 -- the counter's back edge: row 485 is the dark shadow line, row 486 the first bright top row
	waist = 0.04,                             -- Marlo's waist stands this share of the picture height BELOW the back edge (about 40 px)
	counterX = { 0.03, 0.85 },
	rail = 0.56,                              -- the brass rail
	ledger = { 0.14, 0.462, 0.18, 0.1125 },   -- centre x, centre y, width, height (the open book with the quill; 1.5x, same base on the counter)
	bell = { 0.73, 0.47, 0.05, 0.065 },       -- the brass service bell
	arch = { 0.84, 0.10, 1.0, 0.64 },         -- the stone archway: the way out
	shopkeeper = { 0.20, 0.10, 0.45, 0.50 },  -- the clear wall behind the counter where Marlo stands
	clipY = 0.49,                             -- Marlo's feet are hidden at this line (the counter top)
	marloH = 0.42, marloX = 0.325,            -- Marlo's height (share of the picture's height) and centre x
	deal = { 0.395, 0.455, 0.835, 0.82 },     -- the region the dealt cards lie in: x0, top, x1, bottom
}

-- The picture's cover-crop mapping: scale, offset and size of the 1536 x 1024 picture over a W x H play area (centred, may overflow).
-- The largest centred square inside a rect: the ledger crop of the props sheet is about 1 to 1, so the book is drawn at this size
-- (the hit area for Haggle stays the whole rect).
function ShopSceneLayout.squareIn(r)
	local s = math.floor(math.min(r.w, r.h))
	return rect(math.floor(r.x + (r.w - s) / 2), math.floor(r.y + (r.h - s) / 2), s, s)
end

function ShopSceneLayout.pic(W, H)
	local R = ShopSceneLayout.ROOM
	local s = math.max(W / R.w, H / R.h)
	local pw, ph = R.w * s, R.h * s
	return { x = (W - pw) / 2, y = (H - ph) / 2, w = pw, h = ph, scale = s }
end

-- A fraction rect (x0, y0, x1, y1 of the picture) in the play area's local pixels.
function ShopSceneLayout.picRect(W, H, x0, y0, x1, y1)
	local p = ShopSceneLayout.pic(W, H)
	return rect(p.x + x0 * p.w, p.y + y0 * p.h, (x1 - x0) * p.w, (y1 - y0) * p.h)
end

-- Rect around a centre point: cx, cy, w, h are fractions of the picture's width and height.
local function picCentred(W, H, c)
	local p = ShopSceneLayout.pic(W, H)
	local w, h = c[3] * p.w, c[4] * p.h
	return rect(p.x + c[1] * p.w - w / 2, p.y + c[2] * p.h - h / 2, w, h)
end

local function boundsOf(r, deg)
	local lo, hi = { x = math.huge, y = math.huge }, { x = -math.huge, y = -math.huge }
	for _, pt in ipairs(ShopSceneLayout.corners(r, deg)) do
		lo.x, lo.y = math.min(lo.x, pt.x), math.min(lo.y, pt.y)
		hi.x, hi.y = math.max(hi.x, pt.x), math.max(hi.y, pt.y)
	end
	return { x = lo.x, y = lo.y, w = hi.x - lo.x, h = hi.y - lo.y }
end

-- The real height of an offer or pack card of width w (Engine/CardShape: the art is 250 tall at scale 1 for both, plus 64 px of ribbon and
-- price strip that do not scale). Packs are as tall as Patron cards now, so one function serves both.
function ShopSceneLayout.cardH(w)
	return math.floor(250 * (w / 220)) + 64
end

ShopSceneLayout.FELT_INSET = 4   -- a card's lower corners stay this far inside the felt's edge
ShopSceneLayout.SHADOW_DROP = 8  -- the soft contact shadow reaches this far under a card's lower edge: it lies on the felt too
ShopSceneLayout.GROUP_GAP = 20   -- between the last Patron and the first pack in the row

-- Deals the spread on the painted table as ONE even row (the Patrons, then the packs, all the same size and on one baseline). The row rests
-- on the felt: every card's lower corners, turned by its tilt, and the contact shadow under them stay inside the felt's ellipse (FELT_INSET to
-- spare), so nothing hangs over the platform's round front edge. The upper part of a card rises over
-- the counter front, never above `minTop` (the counter top surface). The biggest cards (width up to wMax) for which every card stays inside
-- the region, on the table and clear of every keep-out rect win. Returns offers, packs, fitted, sideBySide (always true: one row), the row gap.
local function dealInRoom(region, keepFull, nOffers, nPacks, wMax, felt, minTop, rim, keepLoose)
	local base = felt or region
	local cx = base.x + base.w / 2
	local minW = ShopSceneLayout.SCALE_MIN * 220
	local inset, drop = ShopSceneLayout.FELT_INSET, ShopSceneLayout.SHADOW_DROP
	-- Client/ShopCards lays the row out with this gap: it grows a little with the card height (a tilt swings the corners sideways)
	local function gapFor(h) return math.max(ShopSceneLayout.ROW_GAP, math.ceil(0.03 * h + 12)) end
	local ell = base -- the ellipse the lower corners stay inside: the felt, or on a small window the whole table top (felt and rim)
	local half = ell.h / 2
	local function build(w, f) -- f: where the baseline stands, as a share of the felt's half height below its centre (the ellipse narrows toward the front)
		local h = ShopSceneLayout.cardH(w)
		local gap = gapFor(h)
		local between = (nOffers > 0 and nPacks > 0) and ShopSceneLayout.GROUP_GAP or 0
		local offW = w * nOffers + gap * math.max(nOffers - 1, 0)
		local pkW = w * nPacks + gap * math.max(nPacks - 1, 0)
		local x0 = cx - (offW + pkW + between) / 2
		-- the baseline: the lower edge rests on the felt, a hand width above its bottom (room for the shadow and the tilt)
		local bottom = ell.y + half + f * half
		local offers, packs = {}, {}
		for i = 1, nOffers do offers[i] = { x = x0 + (i - 1) * (w + gap), y = bottom - h, w = w, h = h } end
		for i = 1, nPacks do packs[i] = { x = x0 + offW + between + (i - 1) * (w + gap), y = bottom - h, w = w, h = h } end
		return offers, packs
	end
	local function fits(offers, packs, keep)
		local index, boxes = 0, {}
		for li, list in ipairs({ offers, packs }) do
			for _, r in ipairs(list) do
				index = index + 1
				local deg = ShopSceneLayout.cardTilt(index)
				local b = boundsOf(r, deg)
				if b.x < region.x or b.y < region.y or b.x + b.w > region.x + region.w or b.y + b.h > region.y + region.h then return false end
				if minTop and b.y < minTop then return false end
				for _, k in ipairs(keep) do -- (3 px of slack: the rects are rounded after this check)
					if ShopSceneLayout.intersects(b, { x = k.x - 3, y = k.y - 3, w = k.w + 6, h = k.h + 6 }) then return false end
				end
				if felt then
					local table_ = rim or felt
					if b.x < table_.x + inset or b.x + b.w > table_.x + table_.w - inset then return false end
					for _, c in ipairs({ 3, 4 }) do -- the lower corners, and the shadow under them, stay inside the platform's round front edge
						local pt = ShopSceneLayout.corners(r, deg)[c]
						if not ShopSceneLayout.insideEllipse(ell, inset, pt.x, pt.y + drop) then return false end
					end
				end
				for _, o in ipairs(boxes) do
					if ShopSceneLayout.intersects({ x = b.x - 2, y = b.y, w = b.w + 4, h = b.h }, o) then return false end
				end
				boxes[#boxes + 1] = { x = b.x, y = b.y, w = b.w, h = b.h }
			end
		end
		return true
	end
	local function done(w, f, fitted)
		local offers, packs = build(w, f)
		local function rounded(list)
			local out = {}
			for i, r in ipairs(list) do out[i] = rect(r.x, r.y, r.w, r.h) end
			return out
		end
		return rounded(offers), rounded(packs), fitted, true, gapFor(ShopSceneLayout.cardH(w))
	end
	local BASELINES = { 0.7, 0.6, 0.5, 0.4, 0.3, 0.2, 0.1, 0 } -- lowest first: the row sits as far toward the front as the ellipse lets it
	local function search(keep) -- the widest cards (and the baseline they stand on) that fit
		local bestW, bestF
		for _, f in ipairs(BASELINES) do
			for w = math.floor(wMax), minW, -2 do
				if bestW and w <= bestW then break end
				local offers, packs = build(w, f)
				if fits(offers, packs, keep) then bestW, bestF = w, f break end
			end
		end
		return bestW, bestF
	end
	-- keepFull also keeps the cards clear of the Reroll plate under the bell; on a small window that would make the cards tiny, so when the
	-- looser list (the bell itself only) gives clearly bigger cards that list wins (the plate is drawn above the cards, still readable)
	local wFull, fFull = search(keepFull)
	local wLoose, fLoose
	if keepLoose then wLoose, fLoose = search(keepLoose) end
	local best, bestF = wFull, fFull
	if wLoose and (not wFull or (wFull < ShopSceneLayout.READABLE_SCALE * 220 and wLoose > wFull + 4)) then best, bestF = wLoose, fLoose end
	if not best and felt and rim and rim ~= felt then -- a small window: the cards may rest on the rim too, still inside the platform's round edge
		ell, half = rim, rim.h / 2
		wFull, fFull = search(keepFull)
		if keepLoose then wLoose, fLoose = search(keepLoose) end
		best, bestF = wFull, fFull
		if wLoose and (not wFull or (wFull < ShopSceneLayout.READABLE_SCALE * 220 and wLoose > wFull + 4)) then best, bestF = wLoose, fLoose end
	end
	if best then return done(best, bestF, true) end
	return done(minW, 0, false) -- nothing fits (a tiny window): the smallest row on the felt's middle line anyway
end

local function roomRects(W, H, out, nOffers, nPacks)
	local R = ShopSceneLayout.ROOM
	local p = ShopSceneLayout.pic(W, H)
	out.room = true
	out.pic = rect(p.x, p.y, p.w, p.h)
	out.table = ShopSceneLayout.picRect(W, H, R.rim[1], R.rim[2], R.rim[3], R.rim[4])
	out.felt = ShopSceneLayout.picRect(W, H, R.felt[1], R.felt[2], R.felt[3], R.felt[4])
	out.counter = ShopSceneLayout.picRect(W, H, R.counterX[1], R.counterTop, R.counterX[2], R.counterFront)
	out.surfaceY = math.floor(p.y + R.surface * p.h + 0.5)
	out.clipY = math.floor(p.y + R.clipY * p.h + 0.5)
	out.arch = ShopSceneLayout.picRect(W, H, R.arch[1], R.arch[2], R.arch[3], R.arch[4])
	out.shopkeeper = ShopSceneLayout.picRect(W, H, R.shopkeeper[1], R.shopkeeper[2], R.shopkeeper[3], R.shopkeeper[4])
	out.light = rect(0, 0, 0, 0)
	out.props = { ledger = picCentred(W, H, R.ledger), bell = picCentred(W, H, R.bell) }
	-- the picture is cover-cropped, so on a 4:3 window the bigger ledger's edge can fall off screen: keep its hit area on screen
	do
		local l = out.props.ledger
		out.props.ledger = rect(clamp(l.x, 4, math.max(4, W - l.w - 4)), l.y, l.w, l.h)
	end

	-- The keeper (the flat painted innkeeper, 2:3, plank baked in below y = KEEPER_BASE): the counter band's top edge lines up with the
	-- plank's top so the band hides the plank and his hands rest on the counter. His height follows the picture but is capped so the top of
	-- his head (KEEPER_TOP of his rect) stays below the tab row and the Next boss strip.
	local bandTopY = p.y + R.counterBack * p.h
	local headRoom = bandTopY - (out.nextBoss.y + out.nextBoss.h) - 8
	local marloH = math.min(R.marloH * p.h * 1.1, headRoom / (ShopSceneLayout.KEEPER_BASE - ShopSceneLayout.KEEPER_TOP))
	marloH = math.max(marloH, 60)
	local marloW = marloH * ShopSceneLayout.KEEPER_RATIO
	out.marlo = rect(p.x + R.marloX * p.w - marloW / 2, bandTopY - ShopSceneLayout.KEEPER_BASE * marloH, marloW, marloH)
	-- the counter band: the same picture cropped from the back edge to the foot of the front, at the same scale and place as the room
	out.counterBand = ShopSceneLayout.picRect(W, H, R.counterX[1], R.counterBack, R.counterX[2], R.counterFront)

	-- Next Round: the plate sits on the stone doorway itself, bottom centre of the arch opening, clamped on screen
	local leaveW, leaveH = clamp(W * 0.11, 104, 220), 64
	local archMid = out.arch.x + out.arch.w / 2
	local leaveY = out.arch.y + out.arch.h - leaveH - 10
	out.leave = rect(clamp(archMid - leaveW / 2, 8, W - leaveW - 8), clamp(leaveY, 8, H - leaveH - 12), leaveW, leaveH)

	-- Marlo's face is the top of his middle half (FACE_*): the Next boss strip slides right of it when the centred strip would cover
	-- it, and his speech plate starts right of the face, never over it
	local faceRight = out.marlo.x + out.marlo.w * ShopSceneLayout.FACE_X1
	local faceBottom = out.marlo.y + out.marlo.h * ShopSceneLayout.FACE_H
	local nb = out.nextBoss
	if nb.y < faceBottom and nb.y + nb.h > out.marlo.y + out.marlo.h * ShopSceneLayout.KEEPER_TOP and nb.x < faceRight and nb.x + nb.w > out.marlo.x + out.marlo.w * ShopSceneLayout.FACE_X0 then
		nb.x = clamp(faceRight + 8, 8, math.max(8, W - nb.w - 8))
	end
	local bubbleW, bubbleH = clamp(W * 0.22, 180, 320), ShopSceneLayout.BUBBLE_H
	local tabsBottom = nb.y + nb.h
	out.bubble = rect(clamp(faceRight + 8, 8, W - bubbleW - 8), tabsBottom + 10, bubbleW, bubbleH)

	-- the dealt cards: inside the region, clear of the bell and ledger (with their name plates), the arch, Marlo's wall and Next Round
	local tagH = 28 + 12 + 4 -- the plate under a prop: ShopStage TAG_H + TAG_GAP + 4
	local function withTag(r, padX) return { x = r.x - padX, y = r.y, w = r.w + 2 * padX, h = r.h + tagH } end
	out.keepOut = {
		-- the bell and its Reroll name plate under it (the plate may be wider than the bell: "Reroll 3, 2 short")
		{ x = out.props.bell.x + out.props.bell.w / 2 - 100, y = out.props.bell.y, w = 200, h = out.props.bell.h + tagH },
		withTag(out.props.ledger, 0), out.arch, out.marlo, -- (Marlo himself, not his whole wall: the cards stand right of him)
		out.leave, out.tabs, out.nextBoss,
	}
	local keepLoose = {}
	for i, k in ipairs(out.keepOut) do keepLoose[i] = k end
	keepLoose[1] = { x = out.props.bell.x - 30, y = out.props.bell.y, w = out.props.bell.w + 60, h = out.props.bell.h } -- the bell alone
	local region = ShopSceneLayout.picRect(W, H, R.deal[1], R.deal[2], R.deal[3], R.deal[4])
	local pad = ShopSceneLayout.ROW_PAD
	local n = math.max(nOffers, 1)
	local wMax = math.min((region.w - 2 * pad - ShopSceneLayout.ROW_GAP * (n - 1)) / n, H * 0.42 * ShopSceneLayout.CARD_RATIO, ShopSceneLayout.OFFER_MAX_W)
	out.offers, out.packs, out.fitted, out.sideBySide, out.cardGap = dealInRoom(region, out.keepOut, nOffers, nPacks, wMax, out.felt, out.surfaceY, out.table, keepLoose)
	out.deal = region
	-- on a small screen an unfitted row can graze the Next Round plate: slide the plate down just clear of the cards it touches
	for _, list in ipairs({ out.offers, out.packs }) do -- the pack row too: on a 4:3 window House Recipe Pack sat under the plate
		for _, o in ipairs(list) do
			if ShopSceneLayout.intersects(o, out.leave) then
				out.leave = rect(out.leave.x, math.min(o.y + o.h + 4, H - leaveH - 8), out.leave.w, leaveH)
			end
		end
	end
	out.bandX0, out.bandX1 = region.x, region.x + region.w
	if out.sideBySide then -- each row is only as wide as its own cards, so it centres them where they were dealt
		local function band(list)
			if not list[1] then return nil end
			local last = list[#list]
			return { x0 = list[1].x - pad, x1 = last.x + last.w + pad }
		end
		out.patronBand, out.packBand = band(out.offers), band(out.packs)
	end
	for i, r in ipairs(out.offers) do
		out.shadows[i] = rect(r.x + r.w * 0.1, r.y + r.h - 6, r.w * 0.8, 12)
	end
	return out
end

function ShopSceneLayout.rects(W, H, counts)
	W, H = math.max(W, ShopSceneLayout.FLOOR_W), math.max(H, ShopSceneLayout.FLOOR_H)
	local nOffers = (counts and counts.offers) or 3
	local nPacks = (counts and counts.packs) or 2
	local short = H < ShopSceneLayout.SHORT_BELOW and not ShopSceneLayout.isPhone(W, H) -- a wide but short window (phone landscape)
	local phone = ShopSceneLayout.isPhone(W, H) or short
	local out = { phone = phone, short = short, area = rect(0, 0, W, H), wall = rect(0, 0, W, H) }

	-- controls along the top
	local tabsW = phone and (W - 16) or clamp(W * 0.5, 300, 560)
	local tabsX = (W - tabsW) / 2
	if phone then tabsX, tabsW = ShopSceneLayout.HUD_CLEAR_X, W - 8 - ShopSceneLayout.HUD_CLEAR_X end -- right of Roblox's menu and chat icons
	out.tabs = rect(tabsX, 2, tabsW, ShopSceneLayout.MIN_TOUCH) -- a touch target: at least 44 px tall
	local bossW = clamp(W * 0.32, 240, ShopSceneLayout.BOSS_MAX_W) -- 614 at 1920, narrower on small screens so it stays clear of the corner toast stack
	out.nextBoss = rect((W - bossW) / 2, 2 +ShopSceneLayout.MIN_TOUCH + ShopSceneLayout.TAB_GAP, bossW, ShopSceneLayout.BOSS_H) -- BOSS_H is the painted plate's height (ShopStage draws it at this rect, so nothing sticks out into the offers)
	-- The Tips plate (Client/ShopPurse) and the three corner icons (Engine/GearMenu quick rects) share the top with the tabs and the Next
	-- boss plate: the plate stays top right, drops under the tabs when the tab row reaches it, and the Next boss plate steps below
	-- whatever row it would touch, so a narrow window stacks them instead of laying them over each other.
	local tight = short and H < ShopSceneLayout.TIGHT_BELOW
	local purseW, purseH = phone and 150 or 170, 44
	local qr = require(script.Parent:WaitForChild("GearMenu")).quickRects(W, H)
	out.icons = rect(qr.speaker.x, qr.speaker.y, qr.tome.x + qr.tome.w - qr.speaker.x, qr.speaker.h)
	out.purse = rect(W - 16 - purseW, 6, purseW, purseH)
	if short and not tight then
		-- phone landscape: row one holds the tabs (300 to 420 wide) and the Tips plate at the right end; row two holds the Next boss plate
		-- right of the corner icons (which GearMenu fixes at y 60 to 104, x 10 to 166), so a Patron card never starts under an icon
		local T, gapX = ShopSceneLayout.MIN_TOUCH, 8
		local tabsW = clamp(math.floor((W - 16 - gapX) * 0.5), 300, 420)
		tabsX = ShopSceneLayout.HUD_CLEAR_X -- Roblox's menu and chat icons cover the top left: the tabs start right of them
		out.tabs = rect(tabsX, 2, tabsW, T)
		local rowTwoY = 2 + T + ShopSceneLayout.TAB_GAP
		local room = W - 8 - (tabsX + tabsW + gapX)
		local purseRowTwo = room < 110
		purseW = purseRowTwo and 110 or math.min(purseW, room)
		out.purse = rect(W - 8 - purseW, purseRowTwo and rowTwoY or 2, purseW, purseH)
		local x0 = out.icons.x + out.icons.w + gapX
		local x1 = purseRowTwo and (out.purse.x - gapX) or (W - 8)
		if x1 - x0 >= 200 then
			local bw = math.min(x1 - x0, ShopSceneLayout.BOSS_MAX_W)
			out.nextBoss = rect(x0 + (x1 - x0 - bw) / 2, rowTwoY, bw, ShopSceneLayout.BOSS_H)
		else -- a sliver beside the icons: the plate takes its own row under them
			local bw = math.min(W - 16, ShopSceneLayout.BOSS_MAX_W)
			out.nextBoss = rect((W - bw) / 2, out.icons.y + out.icons.h + ShopSceneLayout.PHONE_GAP, bw, ShopSceneLayout.BOSS_H)
		end
	elseif not tight and ShopSceneLayout.touches(out.purse, out.tabs, 8) then
		local room = W - 8 - (out.icons.x + out.icons.w + 6) -- beside the corner icons on that row
		purseW = math.max(110, math.min(purseW, room))
		out.purse = rect(W - 8 - purseW, out.nextBoss.y, purseW, purseH)
	end
	if not tight and not short then
		local clearY = 0
		if ShopSceneLayout.touches(out.nextBoss, out.purse, 8) then clearY = math.max(clearY, out.purse.y + out.purse.h) end
		if ShopSceneLayout.touches(out.nextBoss, out.icons, 8) then clearY = math.max(clearY, out.icons.y + out.icons.h) end
		if clearY > 0 then -- its own row now: the whole width, so a long boss rule reads in two lines
			local bw = math.min(W - 16, ShopSceneLayout.BOSS_MAX_W)
			out.nextBoss = rect((W - bw) / 2, clearY + ShopSceneLayout.PHONE_GAP, bw, out.nextBoss.h)
		end
	end
	local tabsBottom = out.nextBoss.y + out.nextBoss.h

	local leaveW, leaveH = clamp(W * 0.14, 110, 220), 64
	out.leave = rect(W - leaveW - 12, H - leaveH - 12, leaveW, leaveH)

	local counterH = H * (short and 0.42 or (phone and 0.50 or 0.34))
	local counterY = H - counterH
	out.counter = rect(0, counterY, W, counterH)
	out.surfaceY = math.floor(counterY + counterH * (phone and 0.12 or 0.32) + 0.5)

	local p = clamp(H * 0.08, 40, 100) -- prop size
	out.offers, out.shadows, out.packs = {}, {}, {}

	if counts and counts.room and not phone then return roomRects(W, H, out, nOffers, nPacks) end

	if not phone then
		local marloH = H * 0.62
		local marloW = marloH * ShopSceneLayout.MARLO_RATIO
		-- Marlo stands BEHIND the counter: his frame is clipped at the counter's back lip, so his waist and legs are hidden
		out.clipY = math.floor(counterY + counterH * 0.02 + 0.5)
		out.marlo = rect(W * 0.03, out.clipY + marloH * 0.30 - marloH, marloW, marloH)

		-- props: ledger and mug at the left end, bell and candle at the far right, resting on the surface
		local propY = out.surfaceY + counterH * 0.08
		local lw = p * 1.25
		out.props = {
			ledger = rect(W * 0.02, propY - p * 0.7, lw, p * 0.8),
			mug = rect(W * 0.02 + lw + 8, propY - p * 0.85, p * 0.9, p * 0.95),
			bell = rect(W * 0.875, propY - p * 0.8, p, p * 0.85),
			candle = rect(W * 0.875 + p + 6, propY - p * 1.05, p * 0.7, p * 1.1),
		}

		-- The round card table: a wide oval lying on the counter, right of Marlo (his hand reaches the edge of his rect, never over him)
		-- and left of the bell, under the tabs and the Next boss strip, down to just above the foot of the screen, so its upper part
		-- overlaps the counter's back edge. The brass rail, the bell and the ledger stay clear of it.
		local noMarlo = counts and counts.noMarlo
		local leftLimit = noMarlo and 4 or (out.marlo.x + out.marlo.w + 2)
		local rightLimit = out.props.bell.x - 6
		-- the foot of the table stays at least TABLE_FOOT above the Next Round sign (and always above the bottom of the screen)
		local bottomLimit = math.min(H - ShopSceneLayout.TABLE_EDGE, out.leave.y - ShopSceneLayout.TABLE_FOOT)
		-- Marlo's speech plate sits near his shoulder under the tabs, above the offers: the table starts below it
		local bubbleW, bubbleH = clamp(W * 0.22, 180, 320), ShopSceneLayout.BUBBLE_H
		out.bubble = rect(out.marlo.x + out.marlo.w * 0.7, tabsBottom + 10, bubbleW, bubbleH)
		local topLimit = out.bubble.y + out.bubble.h + 6
		local avail = math.max(rightLimit - leftLimit, 80)
		local tw = math.min(avail, W * 0.62) * ShopSceneLayout.TABLE_WIDTH
		local tx = leftLimit + (avail - tw) / 2
		if noMarlo then tx = clamp(W / 2 - tw / 2, leftLimit, math.max(leftLimit, rightLimit - tw)) end -- no painted Marlo: centred on the stage
		-- Client/ShopCards lists cards with 16 px between them and 14 px padding at each end of the row
		local gap, pad = ShopSceneLayout.ROW_GAP, ShopSceneLayout.ROW_PAD
		local n = math.max(nOffers, 1)
		local wMax = math.min((tw - 2 * pad - gap * (n - 1)) / n, H * 0.42 * ShopSceneLayout.CARD_RATIO)
		-- A wide oval. On a small window the cards would be tiny inside it, so it grows a little taller (never rounder than 1.25 wide to
		-- 1 tall): the most oval shape whose cards reach READABLE_SCALE wins, else the shape that gives the biggest cards.
		local best
		for _, aspect in ipairs({ ShopSceneLayout.TABLE_ASPECT, 1.4, 1.3, 1.25 }) do
			local th = math.min(tw / aspect, bottomLimit - topLimit)
			local t = rect(tx, bottomLimit - th, tw, th)
			local offers, packs, fitted = dealOnTable(t, nOffers, nPacks, wMax)
			local w = (offers[1] or packs[1] or { w = 0 }).w
			if not best or (fitted and (not best.fitted or w > best.w)) then
				best = { table = t, offers = offers, packs = packs, fitted = fitted, w = w }
			end
			if fitted and w >= ShopSceneLayout.READABLE_SCALE * 220 then break end
		end
		out.table, out.offers, out.packs = best.table, best.offers, best.packs
		out.fitted = best.fitted -- false only when too many cards crowd a small window (they still lie on the table, centred, over the margin)
		local rim = ShopSceneLayout.TABLE_RIM
		out.felt = rect(out.table.x + rim, out.table.y + rim, out.table.w - 2 * rim, out.table.h - 2 * rim)
		-- the card rows are centred on the table (Client/ShopCards centres its cards in the row), so the band IS the table's width
		out.bandX0, out.bandX1 = out.table.x, out.table.x + out.table.w
		out.light = rect(out.table.x, out.surfaceY - counterH * 0.1, out.table.w, counterH * 0.55)
		for i, r in ipairs(out.offers) do
			out.shadows[i] = rect(r.x + r.w * 0.1, r.y + r.h - 6, r.w * 0.8, 12) -- a soft oval under each Patron card
		end
	elseif short then
		-- SHORT window (phone landscape, a minimised window): the tabs and the Next boss plate share the top row, ONE row of every
		-- Patron and pack fills the middle (its price plates hang SHORT_PILL under the cards), and the bottom strip holds Marlo, his
		-- speech plate, Reroll (the bell with its name plate), Haggle (the ledger with its plate) and Next Round, every control at
		-- least 44 px, none over another.
		local T, S = ShopSceneLayout.MIN_TOUCH, 56
		-- (under TIGHT_BELOW high the Next boss plate stands beside the tabs; above it, under them with TAB_GAP between, as on a tablet)
		if H < ShopSceneLayout.TIGHT_BELOW then
			local gapTop = 8
			local tabsW = clamp(math.floor((W - 16 - gapTop) * 0.5), 300, 420)
			out.tabs = rect(8, 2, tabsW, T)
			local bossX = 8 + tabsW + gapTop
			out.nextBoss = rect(bossX, 2, math.max(W - 8 - bossX, 120), ShopSceneLayout.BOSS_H)
		end
		tabsBottom = math.max(out.nextBoss.y + out.nextBoss.h, out.icons.y + out.icons.h)
		local stripY = H - 8 - S
		out.leave = rect(W - leaveW - 8, stripY, leaveW, S)
		local total = nOffers + nPacks
		local gap = 8
		out.bandX0, out.bandX1 = 8, math.floor(W - 8)
		local top = tabsBottom + ShopSceneLayout.PHONE_GAP -- 8 px clear under the Next boss plate and the corner icons
		-- the price plates (display only, not tappable) end 7 px above the 44 px strip controls, which stand 6 px inside the 56 px strip; the 1 px keeps 800x360 cards 110 px wide
		local bottom = stripY + (S - T) / 2 - (ShopSceneLayout.PHONE_GAP - 1) - ShopSceneLayout.SHORT_PILL
		local cardH = math.min(bottom - top, ((W - 16 - gap * (total - 1)) / total) / ShopSceneLayout.CARD_RATIO)
		cardH = math.floor(cardH) -- whole pixels: the 8 px gaps stay 8 after rect() rounds each card
		local cardW = math.floor(cardH * ShopSceneLayout.CARD_RATIO)
		local x0 = math.floor((W - (cardW * total + gap * (total - 1))) / 2)
		for k = 1, total do
			local r = rect(x0 + (k - 1) * (cardW + gap), top + (bottom - top - cardH) / 2, cardW, cardH)
			if k <= nOffers then
				out.offers[k] = r
				out.shadows[k] = rect(r.x + r.w * 0.1, r.y + r.h - 6, r.w * 0.8, 8)
			else
				out.packs[k - nOffers] = r
			end
		end
		-- ONE row of both kinds: Client/ShopCards centres each kind in its own band, so each band is only as wide as its own cards (without
		-- these the Patron row and the pack row both centred over the whole width and lay on one another at 756 x 390)
		local function bandOf(list)
			if not list[1] then return nil end
			local last = list[#list]
			return { x0 = list[1].x - ShopSceneLayout.ROW_PAD, x1 = last.x + last.w + ShopSceneLayout.ROW_PAD }
		end
		out.patronBand, out.packBand = bandOf(out.offers), bandOf(out.packs)
		out.marlo = rect(8, stripY, S * ShopSceneLayout.MARLO_RATIO, S)
		local by = stripY + (S - T) / 2
		local ledger = rect(out.leave.x - 8 - 10 - 64, by, 64, T) -- the Haggle hit area reaches 10 px past the book each side
		local hitLeft = ShopSceneLayout.haggleHit(ledger).x
		local extra = (ShopSceneLayout.REROLL_TAG_W - 48) / 2
		local bell = rect(hitLeft - 8 - extra - 48, by, 48, T) -- the Reroll hit area reaches `extra` past the bell each side
		out.props = { bell = bell, ledger = ledger }
		out.light = rect(8, out.surfaceY, W - 16, counterH * 0.4)
		local bx = out.marlo.x + out.marlo.w + 8
		local bellLeft = ShopSceneLayout.bellHit(bell).x
		out.bubble = rect(bx, stripY + (S - ShopSceneLayout.BUBBLE_H) / 2, math.max(80, bellLeft - 8 - bx), ShopSceneLayout.BUBBLE_H)
	else
		local marloH = H * 0.24
		local marloW = marloH * ShopSceneLayout.MARLO_RATIO
		out.marlo = rect(8, counterY + counterH * 0.04 - marloH, marloW, marloH)
		-- Two rows on the counter: the Patrons, then the packs under them. Client/ShopCards centres each kind in its own row frame, so a
		-- row never mixes Patrons and packs (a mixed row had both kinds centred over each other). A card is never drawn smaller than
		-- SCALE_MIN (cardScales), so a row is never planned shorter than that card: when the counter is too low for two rows the top of
		-- the rows rises over the wall (never above Marlo's speech plate) and, failing that, the rows run on down the screen rather than
		-- lie on one another.
		out.bandX0, out.bandX1 = 8, math.floor(W - 8)
		local nRows = (nOffers > 0 and 1 or 0) + (nPacks > 0 and 1 or 0)
		local widest = math.max(nOffers, nPacks, 1)
		local top = out.surfaceY + 4
		local bottom = out.leave.y - 8 - ShopSceneLayout.SHORT_PILL -- the packs' price plates hang under them, clear of Next Round
		local gap = 8
		local minH = ShopSceneLayout.cardH(ShopSceneLayout.SCALE_MIN * 220)
		local function rowHeight(t, g) return (bottom - t - g * (math.max(nRows, 1) - 1)) / math.max(nRows, 1) end
		if nRows > 1 and rowHeight(top, 8 + ShopSceneLayout.SHORT_PILL) >= 110 then
			gap = 8 + ShopSceneLayout.SHORT_PILL -- the price plates hang clear of the row under them (when the rows stay big enough)
		end
		if rowHeight(top, gap) < minH then
			local floorY = out.marlo.y + ShopSceneLayout.BUBBLE_H + 6 -- under Marlo's speech plate
			local need = nRows * minH + gap * (nRows - 1)
			top = math.min(top, math.max(floorY, bottom - need))
		end
		local rowH = math.max(rowHeight(top, gap), minH)
		local cardH = math.max(math.min(rowH, ((W - 16 - 8 * (widest - 1)) / widest) / ShopSceneLayout.CARD_RATIO), minH)
		local cardW = math.floor(cardH * ShopSceneLayout.CARD_RATIO) -- whole pixels, so the 8 px gaps stay 8 after rect() rounds each card
		cardH = math.floor(cardH)
		local y = top
		for k = 1, nOffers do
			local x = math.floor((W - (cardW * nOffers + 8 * (nOffers - 1))) / 2) + (k - 1) * (cardW + 8)
			out.offers[k] = rect(x, y, cardW, cardH)
			out.shadows[k] = rect(x + cardW * 0.1, y + cardH - 6, cardW * 0.8, 8)
		end
		if nOffers > 0 then y = y + cardH + gap end
		-- the pack row ends with its price plates SHORT_PILL under the cards: on the tightest phone window (360 x 640) that reaches Next Round,
		-- so the pack row is centred in the space left of Next Round instead of the whole width (Client/ShopCards centres in packBand)
		local packX0, packX1 = out.bandX0, out.bandX1
		if nPacks > 0 and y + cardH + ShopSceneLayout.SHORT_PILL > out.leave.y then
			packX1 = math.max(packX0 + 1, math.floor(out.leave.x - 4))
			out.packBand = { x0 = packX0, x1 = packX1 }
		end
		for k = 1, nPacks do
			local x = packX0 + math.max(0, math.floor(((packX1 - packX0) - (cardW * nPacks + 8 * (nPacks - 1))) / 2)) + (k - 1) * (cardW + 8) -- a row wider than its band starts at the band's left edge and scrolls
			out.packs[k] = rect(x, y, cardW, cardH)
		end
		-- bell and ledger sit on the counter's back edge, right of Marlo
		-- (each control's hit area is wider than its prop: the bell's as wide as its name plate, the ledger's HAGGLE_MIN_W: they sit
		-- side by side 8 px apart and inside the screen)
		local by = counterY - p * 0.9
		local extra = math.max(0, (ShopSceneLayout.REROLL_TAG_W - p) / 2)
		local bellX = W - 8 - extra - p
		local lw = p * 1.25
		local hitW = math.max(lw, ShopSceneLayout.HAGGLE_MIN_W)
		out.props = {
			bell = rect(bellX, by, p, p * 0.85),
			ledger = rect(bellX - extra - 8 - lw - (hitW - lw) / 2, by, lw, p * 0.8),
		}
		-- When the card rows rose over the wall (the counter is too low for two rows at SCALE_MIN) they would lie over the bell and the
		-- ledger, whose hit areas (with their name plates) must stay clickable: the two controls then move to the bottom strip, left of
		-- Next Round, as on the short window layout.
		local function propsHitCards()
			local hits = { ShopSceneLayout.bellHit(out.props.bell, H), ShopSceneLayout.haggleHit(out.props.ledger, H) }
			for _, list in ipairs({ out.offers, out.packs }) do
				for _, c in ipairs(list) do
					for _, hr in ipairs(hits) do
						if ShopSceneLayout.intersects(hr, c) then return true end
					end
				end
			end
			return false
		end
		if propsHitCards() then
			local T = ShopSceneLayout.MIN_TOUCH
			local cardsLow = 0
			for _, list in ipairs({ out.offers, out.packs }) do
				for _, c in ipairs(list) do cardsLow = math.max(cardsLow, c.y + c.h + ShopSceneLayout.SHORT_PILL + 2) end -- a price plate hangs under each card
			end
			local sy = math.min(math.max(out.leave.y + (out.leave.h - T) / 2, cardsLow), H - 4 - T)
			local ledger = rect(out.leave.x - 8 - 10 - 64, sy, 64, T) -- the Haggle hit area reaches 10 px past the book each side
			local hitLeft = ShopSceneLayout.haggleHit(ledger).x
			local bellExtra = (ShopSceneLayout.REROLL_TAG_W - 48) / 2
			out.props = { bell = rect(hitLeft - 8 - bellExtra - 48, sy, 48, T), ledger = ledger }
		end
		out.light = rect(8, out.surfaceY, W - 16, counterH * 0.4)
		local bx = out.marlo.x + out.marlo.w + 8
		out.bubble = rect(bx, out.marlo.y, W - bx - 8, ShopSceneLayout.BUBBLE_H)
	end
	return out
end

-- Overlays on an offer card, in the card body's local pixels (Client/ShopCards uses these). The badge (MEGA, JUMBO) sits
-- top left of the art, synergy chips stack under it, and the price tag sits at the lower right of the art just above the
-- name ribbon, so no tag covers a ribbon or chip. chipWidths = pixel width of each synergy chip.
ShopSceneLayout.TAG_W, ShopSceneLayout.TAG_H = 64, 28
function ShopSceneLayout.cardOverlays(W, artTop, artH, bannerTop, badgeW, chipWidths)
	local out = { chips = {} }
	local y = artTop + 6
	-- a tag never runs past the card: at most the art width less a 12 px margin each side (its text is scaled to fit, 12 px at least)
	local maxW = math.max(W - 24, 40)
	if badgeW and badgeW > 0 then
		out.badge = { x = 12, y = y, w = math.min(badgeW, maxW), h = 22 }
		y = y + 28
	end
	for i, cw in ipairs(chipWidths or {}) do
		out.chips[i] = { x = 12, y = y, w = math.min(cw, maxW), h = 24 }
		y = y + 28
	end
	-- the price plate hangs from the card under the name ribbon, never over the art (inside the body's price strip, 4 px margin)
	out.price = { x = math.floor((W - ShopSceneLayout.TAG_W) / 2), y = bannerTop + require(script.Parent.CardShape).BANNER_H + require(script.Parent.CardShape).PRICE_GAP,
		w = ShopSceneLayout.TAG_W, h = ShopSceneLayout.TAG_H }
	return out
end

-- Width of a chip or badge pill for a word at 15 px (a safe upper bound; the real text is never wider).
function ShopSceneLayout.pillWidth(word)
	return #word * 9 + 28
end

-- Fallback scene colours used when the painted wall art is missing: warm wall gradient above a wood counter band.
ShopSceneLayout.FALLBACK = {
	wallTop = { 70, 44, 28 }, wallBottom = { 150, 98, 52 }, counter = { 168, 118, 66 }, counterEdge = { 226, 184, 110 },
}

-- Card sizes (Engine/CardShape numbers at scale 1: patron 220 x (250 + 36), pack 220 x (210 + 36)) that fit the
-- offer and pack rects. Patrons and packs get their own scale because packs rest smaller on the counter.
ShopSceneLayout.SCALE_MIN, ShopSceneLayout.SCALE_MAX = 0.35, 1.35
function ShopSceneLayout.cardScales(r)
	local function fit(rc, baseW, baseArt)
		if not rc then return nil end
		local s = math.min(rc.w / baseW, (rc.h - 64) / baseArt) -- card h = art + 64 (ribbon 40 + price strip 36 - 12)
		return clamp(s, ShopSceneLayout.SCALE_MIN, ShopSceneLayout.SCALE_MAX)
	end
	local patron = fit(r.offers[1], 220, 250) or 1
	local pack = fit(r.packs[1], 220, 250) or patron -- packs are as tall as Patron cards
	return { patron = patron, pack = pack, gap = r.cardGap }
end

-- Moves a Reroll plate (x, y, w, h) clear of the pack cards and their price pills. `packs` are card rects (planned by rects() or
-- measured live from the drawn slots), `o` the first Patron rect, `limit` the lowest y the plate may reach, areaWidth the play area
-- width. Returns x, y, w. A pack's price pill hangs PACK_PILL_DROP below its card and the card tilts.
function ShopSceneLayout.clearOfPacks(x, y, w, h, packs, o, limit, areaWidth)
	local k = packs and packs[1]
	if not k then return x, y, w end
-- A pack's price pill hangs PACK_PILL_DROP below its card and the card tilts: the plate keeps clear of that footprint.
	local function clash(px, py, pw)
		pw = pw or w
		for _, p in ipairs(packs) do
			local x0, x1 = p.x - ShopSceneLayout.REROLL_SIDE, p.x + p.w + ShopSceneLayout.REROLL_SIDE
			local y0, y1 = p.y - 10, p.y + p.h + ShopSceneLayout.PACK_PILL_DROP
			if px < x1 and px + pw > x0 and py < y1 and py + h > y0 then return true end
		end
		return false
	end
	if clash(x, y) then
		local firstX = k.x
		for _, p in ipairs(packs) do firstX = math.min(firstX, p.x) end
		local left = firstX - ShopSceneLayout.REROLL_SIDE - w
		local below = y
		for _, p in ipairs(packs) do below = math.max(below, p.y + p.h + ShopSceneLayout.PACK_PILL_DROP + 8) end
		local minX = math.max(8, o.x) -- stays inside the Patron row's span
		if left >= minX and not clash(left, y) then x = left
		elseif limit and below + h <= limit - 4 then y = below
		else
			-- No room under the packs (a short window): try the right margin, then a narrower plate in either margin, and only
			-- then give up. Never leave the plate on a price pill (the old fall through did, once the area limit pulled it up).
			local lastRight = k.x + k.w
			for _, p in ipairs(packs) do lastRight = math.max(lastRight, p.x + p.w) end
			local rightX = lastRight + ShopSceneLayout.REROLL_SIDE
			local areaW = (areaWidth) or math.huge
			local MINW = 132
			local placed = false
			local tries = {
				{ left, w }, { rightX, w },
				{ minX, firstX - ShopSceneLayout.REROLL_SIDE - minX }, { rightX, areaW - 8 - rightX },
			}
			for _, t in ipairs(tries) do
				local tx, tw = t[1], math.min(w, t[2])
				if tx >= minX and tw >= MINW and tx + tw <= areaW - 8 and not clash(tx, y, tw) then
					x, w, placed = tx, tw, true
					break
				end
			end
			if not placed and left >= minX then x = left end
		end
	end
	return x, y, w
end

-- The Reroll plate (44 px tall, cream text): left aligned with the Patron row, directly under it. When the pack row under the Patrons
-- starts far enough to the right it stands in that row's left margin (so it never sits under a pack), else under the last row. Rects
-- are the dealt (untilted) card rects plus a 10 px allowance for the tilt.
ShopSceneLayout.REROLL_W, ShopSceneLayout.REROLL_H, ShopSceneLayout.REROLL_AIR = 190, 44, 24
ShopSceneLayout.PACK_PILL_DROP, ShopSceneLayout.REROLL_SIDE = 36, 12 -- how far a pack price pill hangs under its card; side clearance
function ShopSceneLayout.rerollPlate(r)
	local o, k = r.offers and r.offers[1], r.packs and r.packs[1]
	if not o then return nil end
	local w, h, air = ShopSceneLayout.REROLL_W, ShopSceneLayout.REROLL_H, ShopSceneLayout.REROLL_AIR
	local y = o.y + o.h + air
	if k then
		if k.y < o.y + o.h then y = math.max(o.y + o.h, k.y + k.h) + air -- packs beside the Patrons (one row): under the whole row
		elseif k.x - o.x - 8 >= w then y = k.y else y = k.y + k.h + air end
	end
	local limit = r.area and r.area.h
	if limit then y = math.min(y, limit - h - 12) end
	-- centred under the Patron row, so the plate and its dice never touch a card name
	local last = r.offers[#r.offers]
	local x = o.x
	if not k then x = math.floor(o.x + (last.x + last.w - o.x - w) / 2) end
	x = math.max(x, o.x)
	if k then x, y, w = ShopSceneLayout.clearOfPacks(x, y, w, h, r.packs, o, limit, r.area and r.area.w) end
	return rect(x, y, w, h)
end

-- Rects of the two scrolling card rows (transparent containers; the cards inside are centred). A row is the cards
-- plus 16 px headroom above and 12 below (Client/ShopCards). Patron cards float HOVER_PX above the surface.
-- hP and hK are the row heights ShopCards.rowHeight reports.
function ShopSceneLayout.rows(r, hP, hK)
	local out = {}
	local x0, x1 = r.bandX0 or 8, r.bandX1 or (r.area.w - 8)
	if r.offers[1] then
		local y = r.offers[1].y - 16 -- the row's 16 px of headroom sits above the card
		local b = r.patronBand or { x0 = x0, x1 = x1 }
		out.patron = rect(b.x0, y, b.x1 - b.x0, hP)
	end
	if r.packs[1] then
		local b = r.packBand or { x0 = x0, x1 = x1 }
		out.pack = rect(b.x0, r.packs[1].y - 16, b.x1 - b.x0, hK)
	end
	return out
end

-- The "Patron seats: n of 5 filled" plate (tap opens My Patrons) (Client/ShopStage places it, the overlap test reads the same function): 44 px tall (touch target), left on the
-- counter front under Marlo. It goes to the first spot that touches no card (a card's footprint is its rect plus 16 px of headroom and the
-- 30 px price plate under it), no prop with its name plate, no control; nil when no spot is clear (the plate is then hidden).
ShopSceneLayout.TABLE_LABEL_H = 44
function ShopSceneLayout.tableLabelRect(r, W, H)
	local w, h = math.min(420, math.floor(W * 0.4)), ShopSceneLayout.TABLE_LABEL_H
	local avoid = {}
	for _, list in ipairs({ r.offers or {}, r.packs or {} }) do
		for _, c in ipairs(list) do avoid[#avoid + 1] = { x = c.x - 12, y = c.y - 16, w = c.w + 24, h = c.h + 16 + 30 } end
	end
	for _, k in ipairs({ r.leave, r.tabs, r.nextBoss, r.marlo }) do if k then avoid[#avoid + 1] = k end end
	for _, k in pairs(r.props or {}) do avoid[#avoid + 1] = { x = k.x - 30, y = k.y, w = k.w + 60, h = k.h + 40 } end
	local x = math.floor(W * 0.02)
	local cy = (r.counter and r.counter.y or r.surfaceY) + ((r.counter and r.counter.h or 0) * 0.3)
	local tries = { r.surfaceY + math.floor((r.counter and r.counter.h or 0) * 0.3), cy, H - h - 12, H - h - 56 }
	for _, y in ipairs(tries) do
		local c = rect(x, y, w, h)
		if c.y >= 0 and c.y + c.h <= H then
			local clear = true
			for _, a in ipairs(avoid) do
				if ShopSceneLayout.intersects(c, a) then clear = false break end
			end
			if clear then return c end
		end
	end
	return nil
end

-- Everything the Stranger's scroll (Client/ShopHaggle) must keep clear of, in shop frame pixels: the offer cards and packs with their headroom and price plates,
-- the tab row, the Next boss plate, Next Round, the props with their name plates (Haggle, Reroll), the Reroll plate, the Patron seats bar, and the
-- Studio Go tab strip (left 60 px). Marlo and his speech plate may be covered.
ShopSceneLayout.GO_STRIP_W = 60
-- Client/ShopStage notes the rects it really laid the shop out with (live card counts, room, Marlo), so the scroll avoids what is on screen.
function ShopSceneLayout.noteLive(W, H, r) ShopSceneLayout.live = { W = W, H = H, r = r } end
function ShopSceneLayout.scrollAvoid(W, H, counts)
	local live = ShopSceneLayout.live
	local r = (not counts and live and live.W == W and live.H == H) and live.r or ShopSceneLayout.rects(W, H, counts or { offers = 3, packs = 2 })
	local out = { rect(0, 0, ShopSceneLayout.GO_STRIP_W, H) }
	for _, list in ipairs({ r.offers or {}, r.packs or {} }) do
		for _, c in ipairs(list) do out[#out + 1] = { x = c.x - 12, y = c.y - 16, w = c.w + 24, h = c.h + 16 + 30 } end
	end
	for _, k in ipairs({ r.leave, r.tabs, r.nextBoss }) do if k then out[#out + 1] = k end end
	for _, k in pairs(r.props or {}) do out[#out + 1] = { x = k.x - 30, y = k.y, w = k.w + 60, h = k.h + 40 } end
	local rp = ShopSceneLayout.rerollPlate(r)
	if rp then out[#out + 1] = rp end
	local tl = ShopSceneLayout.tableLabelRect(r, W, H)
	if tl then out[#out + 1] = tl end
	return out, r
end

-- Free zone for the My Patrons / My Recipes tabs: right of Marlo, below the tab bar, above Next Round.
-- Coordinates are in shopFrame space; the lists live in a content area at (10, 84).
ShopSceneLayout.TAB_TOP, ShopSceneLayout.TAB_BOTTOM_RESERVE = 102, 80 -- 102: under the 40 px Next boss strip (ends at 94)
function ShopSceneLayout.tabZone(W, H, noMarlo, room)
	local r = ShopSceneLayout.rects(W, H, { offers = 1, packs = 0, noMarlo = noMarlo, room = room })
	local x0 = 10
	if r.marlo and not noMarlo then x0 = r.marlo.x + r.marlo.w + 32 end
	local x1 = W - 10
	local y0 = ShopSceneLayout.TAB_TOP
	return rect(x0, y0, math.max(x1 - x0, 1), math.max(H - ShopSceneLayout.TAB_BOTTOM_RESERVE - y0, 1)), r
end

-- Stacks rows (heights) top down inside the zone with a gap; returns one rect per row.
function ShopSceneLayout.stackRows(zone, heights, gap)
	local out, y = {}, zone.y
	for i, h in ipairs(heights) do
		out[i] = rect(zone.x, y, zone.w, h)
		y = y + h + (gap or 8)
	end
	return out
end

-- Soft oval contact shadow under an offer as it bobs: farther up means smaller, fainter and narrower.
-- phase is the bob offset in px (0 = rest, BOB_PX = highest). Returns { scale, transparency }.
function ShopSceneLayout.shadowFor(phase)
	local t = clamp((phase or 0) / ShopSceneLayout.BOB_PX, 0, 1)
	return { scale = 1 - 0.15 * t, transparency = 0.55 + 0.25 * t }
end

-- Bob offset in px for card i at time t (seconds), staggered; 0 when calm.
function ShopSceneLayout.bob(i, t, calm)
	if calm then return 0 end
	local s = math.sin((t / ShopSceneLayout.BOB_PERIOD) * 2 * math.pi + (i or 1) * 0.9)
	return (s * 0.5 + 0.5) * ShopSceneLayout.BOB_PX
end

return ShopSceneLayout
