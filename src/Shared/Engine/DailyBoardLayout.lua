--[[
	Shared/Engine/DailyBoardLayout.lua
	The Daily Rewards page as part of the painted bar calendar wall (art strongbox_daily, 1536x1024; Client/DailyRewardsPanel reads this).
	There is no panel: each of the seven day rewards is a parchment tag that hangs from ITS OWN iron hook and fills ITS OWN slot of the brass
	trimmed board, a small wood plate above the board carries the title and streak, and a plate on the shelf below carries the next reward and the
	countdown. Pure Lua; every rect is in window pixels and comes through ONE picture transform (ox, oy, s):

	  cover (the usual case)  the picture's Crop rect (StrongboxSceneLayout.crop), so the tags stay on the hooks exactly as the room draws them
	  fitted (phones, short windows)  the whole board, tags and plates are scaled down together (the picture is drawn smaller than the window,
	        the wall colour fills the rest) until the page fits: every tag at least 44 px wide, nothing clipped or under the Go tab or the round X

	Measured on the painted picture (px of 1536 x 1024): hook rings x 450 557 664 771 880 986 1094 (ring bottom y 356); the seven dark slots
	x 402..498, 510..604, 616..711, 723..818, 831..926, 937..1034, 1045..1141, all y 362..632; the brass board frame x 360..1176, y 280..680;
	the crossbeam above the board y 222..262; the shelf top y 752..835.

	DailyBoardLayout.layout(W, H, opts) -> {
	  ok, fitted, scale, image = { x, y, w, h } (the picture in window px),
	  tags = { { day, rect, slot, hook, parts = { day, icon, seal, text, eyelet, textSize }, textSize, compact } x7 },
	  title = { rect, name, streak, size, streakSize }, lower = { rect, next, count, nextSize, countSize } (name/streak/next/count are plate-local),
	  panel = union rect of everything the page draws, close = rect of the round X, goBand = rect of the Studio Go tab }
	  opts = { nextChars, streakChars }  the lengths of the two live lines (sets the plates' height)
	DailyBoardLayout.tagText(label, w) -> the reward words for a tag w px wide (short two-line form on a narrow tag)
	DailyBoardLayout.tagSize(w) -> 15, 16 or 18
]]

local SceneLayout = require(script.Parent.StrongboxSceneLayout)
local PanelLayout = require(script.Parent.PanelLayout)

local M = {}

M.IMG_W, M.IMG_H = 1536, 1024
M.HOOK_X = { 450, 557, 664, 771, 880, 986, 1094 }
M.HOOK_Y = 356
M.SLOT_X0 = { 402, 510, 616, 723, 831, 937, 1045 }
M.SLOT_X1 = { 498, 604, 711, 818, 926, 1034, 1141 }
M.SLOT_Y0, M.SLOT_Y1 = 362, 632
M.BOARD = { 360, 280, 1176, 680 }
M.CENTER_X = 771.5 -- the middle of the seven slots
M.TITLE_BOTTOM = 276 -- the title plate sits on the crossbeam, its bottom edge just above the board frame (y 280)
M.SHELF_TOP = 756 -- the lower plate lies on the shelf top
M.MIN_TAG_W = 44
M.CLOSE = 44
M.GO_CLEAR = 60 -- the Studio Go tab covers the left 60 px over the window's middle
M.GO_TAB_H = 88
M.MARGIN = 8

-- fractions of the picture, for the tests and the notes
function M.hookFrac(i) return { M.HOOK_X[i] / M.IMG_W, M.HOOK_Y / M.IMG_H } end
function M.slotFrac(i) return { M.SLOT_X0[i] / M.IMG_W, M.SLOT_Y0 / M.IMG_H, M.SLOT_X1[i] / M.IMG_W, M.SLOT_Y1 / M.IMG_H } end

function M.tagSize(w)
	if w < 80 then return 15 end
	if w < 130 then return 16 end
	return 18
end

-- "3 Tips" is "3" over "Tips" on a narrow tag; the Card back reward is "Card" over "back" (the plate under the board names it in full)
function M.tagText(label, w)
	label = label or ""
	if w >= 96 then return label end
	if label:find("^Card back") then return "Card\nback" end
	local a, b = label:match("^(%S+)%s+(.+)$")
	if a then return a .. "\n" .. b end
	return label
end

-- the hanging tag's look (the panel reads these; a test checks the ink against the darkest shade of the fill): a flat light parchment, dark ink,
-- a thin brown outline and a top-to-bottom shade (a UIGradient multiplies the fill, so the darkest point is fill x shadeBottom)
M.TAG = {
	fill = { 238, 222, 186 }, ink = { 50, 35, 20 }, outline = { 120, 85, 45 }, outlineW = 2,
	shadeTop = { 255, 255, 255 }, shadeBottom = { 232, 224, 208 }, iconFrac = 0.55,
}

local function lin(c) c = c / 255 return c <= 0.03928 and c / 12.92 or ((c + 0.055) / 1.055) ^ 2.4 end
local function lum(c) return 0.2126 * lin(c[1]) + 0.7152 * lin(c[2]) + 0.0722 * lin(c[3]) end
function M.contrast(a, b)
	local la, lb = lum(a), lum(b)
	if la < lb then la, lb = lb, la end
	return (la + 0.05) / (lb + 0.05)
end
-- the ink against the darkest shade of the tag fill
function M.tagContrast()
	local T = M.TAG
	local dark = {}
	for k = 1, 3 do dark[k] = T.fill[k] * T.shadeBottom[k] / 255 end
	return M.contrast(T.ink, dark)
end

-- where the words and icon sit inside a tag of w x h (tag-local px): "Day N" on top under the eyelet, the icon centred in the middle (about 55
-- percent of the tag width), the reward words under it, the claimed seal in the bottom right corner. A tag too short for a seal row lets the seal
-- overhang the icon's lower right corner instead (it never covers a word).
function M.tagParts(w, h)
	local ts = M.tagSize(w)
	local dayH = ts + 5
	local lines = w >= 96 and 3 or 2
	local textH = lines * (ts + 3)
	local top = 12 -- the eyelet where the hook ring meets the tag sits above this
	local seal = w >= 60 and 24 or 22
	local want = math.min(math.floor(w * M.TAG.iconFrac + 0.5), 80, w - 8)
	local sealRow = seal + 3
	local textBottom = h - sealRow - 2
	local space = textBottom - textH - (top + dayH + 3) - 3
	local withRow = true
	if space < 24 then -- no room for a seal row: words sit low and the seal overhangs the icon
		withRow = false
		textBottom = h - 6
		space = textBottom - textH - (top + dayH + 3) - 3
	end
	local iconS = math.max(24, math.min(want, space))
	local day = { x = 2, y = top, w = w - 4, h = dayH }
	local midY = top + dayH + 3 + math.floor((math.max(space, iconS) - iconS) / 2)
	local icon = { x = math.floor((w - iconS) / 2), y = midY, w = iconS, h = iconS }
	local text = { x = 2, y = textBottom - textH, w = w - 4, h = textH }
	local sealRect
	if withRow then
		sealRect = { x = w - seal - 3, y = h - seal - 3, w = seal, h = seal }
	else
		sealRect = { x = math.min(w - seal - 1, icon.x + icon.w - seal + 6), y = icon.y + icon.h - seal + 4, w = seal, h = seal }
	end
	return { day = day, icon = icon, text = text, seal = sealRect, textSize = ts, sealInRow = withRow, eyelet = { x = math.floor(w / 2) - 5, y = 2, w = 10, h = 10 } }
end

local function est(chars, size, width) -- lines a run of text needs at this size in width px (GothamBold averages about 0.6 em a character)
	return math.max(1, math.ceil((chars or 1) * 0.6 * size / math.max(40, width)))
end

local function rectsOverlap(a, b) return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h end
M.rectsOverlap = rectsOverlap

-- plate modes: roomy (the title over the crossbeam, the lower plate on the shelf), hug (the lower plate right under the board's bottom rail) and
-- compact: each plate is one 40 px row (title and streak side by side, next reward and countdown side by side) and the lower one hugs the
-- board's bottom rail, for windows too short for the roomy two-row plates
local function build(W, H, s, ox, oy, opts, mode)
	local compact = mode == "compact"
	local function px(ix) return ox + ix * s end
	local function py(iy) return oy + iy * s end
	local L = { scale = s, image = { x = ox, y = oy, w = M.IMG_W * s, h = M.IMG_H * s }, tags = {}, compactPlates = compact == true }
	for i = 1, 7 do
		local x0, x1 = math.ceil(px(M.SLOT_X0[i])), math.floor(px(M.SLOT_X1[i]))
		local y0, y1 = math.ceil(py(M.SLOT_Y0)), math.floor(py(M.SLOT_Y1))
		local rect = { x = x0, y = y0, w = x1 - x0, h = y1 - y0 }
		L.tags[i] = {
			day = i, rect = rect, slot = { x = px(M.SLOT_X0[i]), y = py(M.SLOT_Y0), w = (M.SLOT_X1[i] - M.SLOT_X0[i]) * s, h = (M.SLOT_Y1 - M.SLOT_Y0) * s },
			hook = { x = px(M.HOOK_X[i]), y = py(M.HOOK_Y) }, parts = M.tagParts(rect.w, rect.h), textSize = M.tagSize(rect.w), compact = rect.w < 96,
		}
	end
	local cx = px(M.CENTER_X)
	L.close = { x = W - M.MARGIN - M.CLOSE, y = PanelLayout.STRIP_BOTTOM + 4, w = M.CLOSE, h = M.CLOSE }
	local pad = 24
	local maxTitleW = W - 2 * (M.MARGIN + M.CLOSE + M.MARGIN) -- the title plate stays clear of the round X
	local sc, nc = opts.streakChars or 16, opts.nextChars or 24
	if compact then
		local nameW, streakW = 190, math.ceil(sc * 0.6 * 17) + 8
		local tw = pad + nameW + 16 + streakW + pad
		if tw > maxTitleW then L.tooWide = true end
		tw = math.min(tw, maxTitleW)
		L.title = { rect = { x = math.floor(cx - tw / 2), y = math.floor(py(M.TITLE_BOTTOM)) - 40, w = tw, h = 40 }, name = { x = pad, y = 6, w = nameW, h = 28 },
			streak = { x = pad + nameW + 16, y = 6, w = tw - pad - nameW - 16 - pad, h = 28 }, size = 24, streakSize = 17 }
		local nextW, countW = math.ceil(nc * 0.6 * 18) + 8, 214
		local lw = pad + nextW + 16 + countW + pad
		if lw > W - 2 * M.MARGIN then L.tooWide = true end
		lw = math.min(lw, W - 2 * M.MARGIN)
		L.lower = { rect = { x = math.floor(cx - lw / 2), y = math.floor(py(644)), w = lw, h = 40 }, next = { x = pad, y = 6, w = lw - pad - 16 - countW - pad, h = 28 },
			count = { x = lw - pad - countW, y = 6, w = countW, h = 28 }, nextSize = 18, countSize = 16 }
	else
		local tw = math.floor(math.min(math.max(400, 560 * s), maxTitleW))
		local streakLines = est(sc, 17, tw - 2 * pad)
		local th = 8 + 28 + streakLines * 22 + 8
		L.title = { rect = { x = math.floor(cx - tw / 2), y = math.floor(py(M.TITLE_BOTTOM) - th), w = tw, h = th }, name = { x = pad, y = 8, w = tw - 2 * pad, h = 28 },
			streak = { x = pad, y = 36, w = tw - 2 * pad, h = streakLines * 22 }, size = 24, streakSize = 17 }
		local lw = math.floor(math.min(math.max(440, 620 * s), W - 2 * M.MARGIN))
		local nextLines = est(nc, 18, lw - 2 * pad)
		local lh = 10 + nextLines * 24 + 22 + 10
		L.lower = { rect = { x = math.floor(cx - lw / 2), y = math.floor(py(mode == "hug" and 690 or M.SHELF_TOP)), w = lw, h = lh }, next = { x = pad, y = 10, w = lw - 2 * pad, h = nextLines * 24 },
			count = { x = pad, y = 10 + nextLines * 24, w = lw - 2 * pad, h = 22 }, nextSize = 18, countSize = 16 }
	end
	-- the page container: everything the page draws
	local x0, y0, x1, y1 = math.huge, math.huge, -math.huge, -math.huge
	local function grow(r) x0, y0, x1, y1 = math.min(x0, r.x), math.min(y0, r.y), math.max(x1, r.x + r.w), math.max(y1, r.y + r.h) end
	for _, t in ipairs(L.tags) do grow(t.rect) end
	grow(L.title.rect)
	grow(L.lower.rect)
	L.panel = { x = x0, y = y0, w = x1 - x0, h = y1 - y0 }
	L.goBand = { x = 0, y = math.floor(H / 2 - M.GO_TAB_H / 2), w = M.GO_CLEAR, h = M.GO_TAB_H }
	return L
end

local function accept(L, W, H, side)
	if L.tooWide then return false end
	local safe = SceneLayout.safe(W, H)
	local x0, x1 = side, W - side
	local function inside(r) return r.x >= x0 and r.y >= safe.y and r.x + r.w <= x1 and r.y + r.h <= safe.y + safe.h end
	local list = { L.title.rect, L.lower.rect }
	for _, t in ipairs(L.tags) do
		if t.rect.w < M.MIN_TAG_W then return false end
		list[#list + 1] = t.rect
	end
	for _, r in ipairs(list) do
		if not inside(r) or rectsOverlap(r, L.goBand) or rectsOverlap(r, L.close) then return false end
	end
	return true
end

-- the scales to try, best first: the plain Crop scale, then smaller (the whole board shrinks; wall colour fills the rest), or, on a window so small
-- that the Crop scale leaves tags under 44 px, a little larger (the picture overflows the window, still covering it)
local function scales(cover)
	local list = { cover }
	if cover < 0.5 then
		for k = 0, 20 do list[#list + 1] = 0.5 + 0.02 * k end
	else
		local s = cover
		for _ = 1, 300 do
			s = s * 0.985
			if s < 0.3 then break end
			list[#list + 1] = s
		end
	end
	return list
end

function M.layout(W, H, opts)
	opts = opts or {}
	W, H = math.max(1, W), math.max(1, H)
	local c = SceneLayout.crop(W, H)
	local cover = c.w / M.IMG_W
	local safe = SceneLayout.safe(W, H)
	local best
	for _, side in ipairs({ M.MARGIN, 2 }) do -- the 8 px side margin first; a 360 px phone gets 2 px so seven tags can still be 44 px
		for step, s in ipairs(scales(cover)) do
			local plain = step == 1
			local covers = s >= cover - 1e-9 -- at or above the Crop scale the picture still covers the whole window
			local iw, ih = M.IMG_W * s, M.IMG_H * s
			local ox = plain and c.x or (W / 2 - M.CENTER_X * s)
			if covers then ox = math.max(W - iw, math.min(0, ox)) end
			for _, compact in ipairs({ "roomy", "hug", "compact" }) do
				local L0 = build(W, H, s, ox, 0, opts, compact)
				local top, bot = L0.panel.y, L0.panel.y + L0.panel.h
				local band = L0.goBand
				local cand = {}
				if plain then cand[#cand + 1] = c.y end
				cand[#cand + 1] = safe.y + (safe.h - (bot - top)) / 2 - top -- centred in the free area
				cand[#cand + 1] = band.y + band.h + 4 - M.SLOT_Y0 * s -- slots just below the Go tab
				cand[#cand + 1] = band.y - 4 - M.SLOT_Y1 * s -- or just above it
				cand[#cand + 1] = safe.y - top -- or hard against the tab strip
				for _, oy in ipairs(cand) do
					oy = math.floor(oy)
					if covers then oy = math.max(math.ceil(H - ih), math.min(0, oy)) end -- the picture keeps covering the window: shift only within the crop's slack
					local F = build(W, H, s, ox, oy, opts, compact)
					best = best or F
					if accept(F, W, H, side) then
						F.ok, F.fitted, F.shifted = true, not covers, covers and not (plain and oy == math.floor(c.y))
						return F
					end
				end
			end
		end
	end
	best = best or build(W, H, cover, c.x, c.y, opts, "roomy")
	best.ok, best.fitted = false, true
	return best
end

-- the shorter way to say the same next reward, for a window where the long line cannot fit its plate ("Next: Festival Ribbon")
function M.shortNext(text)
	text = text or ""
	text = text:gsub("^Next reward: Card back: ", "Next: "):gsub("^Next reward: ", "Next: "):gsub("^Ready now: Card back: ", "Ready now: ")
	return text
end

-- the short streak line after a missed day ("Best streak: 12 days")
function M.shortStreak(text)
	text = text or ""
	local n = text:match("^Fresh start! Your best streak is (%d+) days%.$")
	return n and ("Best streak: " .. n .. " days") or text
end

-- layout for the live words: the full lines first, then the short next line, then both short lines, when the full ones cannot fit their plates.
-- Returns the layout (L.nextText and L.streakText are the words to show).
function M.plan(W, H, nextText, streakText)
	nextText, streakText = nextText or "", streakText or ""
	local L
	for _, v in ipairs({ { nextText, streakText }, { M.shortNext(nextText), streakText }, { M.shortNext(nextText), M.shortStreak(streakText) } }) do
		L = M.layout(W, H, { nextChars = math.max(1, #v[1]), streakChars = math.max(1, #v[2]) })
		L.nextText, L.streakText = v[1], v[2]
		if L.ok then return L end
	end
	return L
end

return M
