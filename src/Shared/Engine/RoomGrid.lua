--[[
	Shared/Engine/RoomGrid.lua
	Pure geometry for a "room with hotspots" (the Collection's gallery room, the Badges trophy room): the sections sit in a grid, each
	one an object with a carved name plate under it. Hotspots never overlap and always lie inside the room. Wording of the plates too.

	RoomGrid.rects(sections, w, h, cols) -> { spots = { [id] = { object, plate, hit } }, order, cols, rows }
	    sections = { { id, aspect } }: aspect = the object's width over its height. Rects are in the room's pixels.
	RoomGrid.plateText(label, found, total)  "Recipes 3/24"
	RoomGrid.plateTextSize(plateW)           16, or 15 on a narrow plate (never below 15)
	RoomGrid.inside(r, w, h) / RoomGrid.intersects(a, b)
]]

local M = {}

M.MARGIN = 10 -- between the room's edge and the outer objects
M.GAP = 10 -- between two cells
M.PLATE_H = 28
M.PLATE_GAP = 4 -- object bottom to plate top
M.PLATE_MIN_W = 150 -- "House Passes 12/12" at 16 px bold fits in 150
M.MIN_OBJECT_H = 8

function M.plateText(label, found, total)
	return string.format("%s %d/%d", tostring(label), math.floor(found or 0), math.floor(total or 0))
end

function M.plateTextSize(plateW)
	return plateW >= 180 and 16 or 15
end

local function union(a, b)
	local x0, y0 = math.min(a.x, b.x), math.min(a.y, b.y)
	local x1, y1 = math.max(a.x + a.w, b.x + b.w), math.max(a.y + a.h, b.y + b.h)
	return { x = x0, y = y0, w = x1 - x0, h = y1 - y0 }
end

function M.rects(sections, w, h, cols)
	local n = #sections
	local rows = math.ceil(n / cols)
	local cellW = math.floor((w - 2 * M.MARGIN - (cols - 1) * M.GAP) / cols)
	local cellH = math.floor((h - 2 * M.MARGIN - (rows - 1) * M.GAP) / rows)
	local usedW = cols * cellW + (cols - 1) * M.GAP
	local usedH = rows * cellH + (rows - 1) * M.GAP
	local x0, y0 = math.floor((w - usedW) / 2), math.floor((h - usedH) / 2) -- slack from the integer division is split evenly
	local spots, order = {}, {}
	for i, s in ipairs(sections) do
		local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
		local cx, cy = x0 + col * (cellW + M.GAP), y0 + row * (cellH + M.GAP)
		local objH = math.max(M.MIN_OBJECT_H, cellH - M.PLATE_H - M.PLATE_GAP)
		local objW = math.min(cellW, math.floor(objH * s.aspect))
		local object = { x = cx + math.floor((cellW - objW) / 2), y = cy, w = objW, h = objH }
		local plateW = math.min(cellW, math.max(objW, M.PLATE_MIN_W))
		local plate = { x = cx + math.floor((cellW - plateW) / 2), y = cy + objH + M.PLATE_GAP, w = plateW, h = M.PLATE_H }
		spots[s.id] = { object = object, plate = plate, hit = union(object, plate) }
		order[i] = s.id
	end
	return { spots = spots, order = order, cols = cols, rows = rows }
end

-- ===== a painted room: ONE picture cover-fitted into the room (cropped, never stretched), each object a rectangle of it =====
-- spec = { aspect = picture width over height, order = { id }, rects = { [id] = { x0, y0, x1, y1 } as fractions 0..1 of the picture } }
-- Returns { image = { x, y, w, h } (the whole picture in the room's pixels, parts outside the room are clipped), spots, order, ok }.
-- Each spot is { object = the object's rect clipped to the room, plate = the hover name plate (under the object, above it when there
-- is no room below, always inside the room), hit = object }. ok is false when a crop would cut an object (less than M.PAINTED_VISIBLE of
-- it shows) or one is smaller than M.PAINTED_MIN_HIT, and the caller then keeps the drawn room.
M.PAINTED_VISIBLE = 0.8
M.PAINTED_MIN_HIT = 44
M.PAINTED_RADIUS = 0.008 -- highlight corner radius as a share of the picture width

-- top / bottom (optional): header and footer bands of the page the picture still runs under; the objects, hotspots and plates live in the
-- band between them, so the painting reaches the page top with no flat strip above the room.
local function paintedFit(spec, w, h, contain, top, bottom)
	top, bottom = top or 0, bottom or 0
	local rh = h - top - bottom
	local fitH = contain and rh or h
	local iw, ih
	local wide = w / fitH > spec.aspect
	if wide ~= (contain == true) then iw, ih = w, w / spec.aspect else iw, ih = fitH * spec.aspect, fitH end
	local ix, iy = (w - iw) / 2, top + (rh - ih) / 2
	if not contain then iy = (h - ih) / 2 end
	if not contain then
		-- cover: slide the picture so the objects' bounding box is centred (the crop falls on the empty wall, not on an object),
		-- never so far that the picture stops covering the room
		local bx0, by0, bx1, by1 = 1, 1, 0, 0
		for _, id in ipairs(spec.order) do
			local f = spec.rects[id]
			bx0, by0, bx1, by1 = math.min(bx0, f[1]), math.min(by0, f[2]), math.max(bx1, f[3]), math.max(by1, f[4])
		end
		if iw > w + 0.5 then ix = math.max(w - iw, math.min(0, w / 2 - (bx0 + bx1) / 2 * iw)) end
		if ih > h + 0.5 then iy = math.max(h - ih, math.min(0, top + rh / 2 - (by0 + by1) / 2 * ih)) end
	end
	local spots, ok = {}, true
	for _, id in ipairs(spec.order) do
		local f = spec.rects[id]
		local x0, y0 = ix + f[1] * iw, iy + f[2] * ih
		local x1, y1 = ix + f[3] * iw, iy + f[4] * ih
		local full = (x1 - x0) * (y1 - y0)
		local cx0, cy0, cx1, cy1 = math.max(0, x0), math.max(top, y0), math.min(w, x1), math.min(h - bottom, y1)
		local obj = { x = math.floor(cx0), y = math.floor(cy0), w = math.floor(cx1 - cx0), h = math.floor(cy1 - cy0) }
		if cx1 <= cx0 or cy1 <= cy0 or (cx1 - cx0) * (cy1 - cy0) < M.PAINTED_VISIBLE * full
			or obj.w < M.PAINTED_MIN_HIT or obj.h < M.PAINTED_MIN_HIT then
			ok = false
		end
		local plateW = math.min(w - 2 * M.MARGIN, math.max(obj.w, M.PLATE_MIN_W))
		local px = math.max(M.MARGIN, math.min(w - M.MARGIN - plateW, obj.x + math.floor((obj.w - plateW) / 2)))
		local py = obj.y + obj.h + M.PLATE_GAP
		local ymin, ymax = top + 8, h - bottom - 8 - M.PLATE_H -- every plate stays fully inside the visible page with an 8 px margin
		if py > ymax then py = obj.y - M.PLATE_H - M.PLATE_GAP end
		py = math.max(ymin, math.min(ymax, py))
		-- rad: corner radius of the hover highlight (the highlight is exactly `object`; `hit` is the same rect, never below 44 px here)
		local rad = math.max(0, math.min(M.PAINTED_RADIUS * iw, obj.w / 2, obj.h / 2))
		spots[id] = { object = obj, plate = { x = px, y = py, w = plateW, h = M.PLATE_H }, hit = obj, rad = rad }
	end
	-- two name plates never overlap: when a plate collides with another, the plate of the higher object moves up onto the bottom edge of
	-- its own object (inside it), so the pair reads as two separate signs
	local ids = spec.order
	for pass = 1, 2 do
		for i = 1, #ids do
			for j = i + 1, #ids do
				local a, b = spots[ids[i]], spots[ids[j]]
				local pa, pb = a.plate, b.plate
				if pa.x < pb.x + pb.w and pb.x < pa.x + pa.w and pa.y < pb.y + pb.h + 4 and pb.y < pa.y + pa.h + 4 then
					local hi, lo = a, b
					if b.object.y < a.object.y then hi, lo = b, a end
					local function inside(sp) local o = sp.object sp.plate.y = math.max(top + 8, math.min(h - bottom - 8 - M.PLATE_H, o.y + o.h - M.PLATE_H - 4)) end
					inside(lo) -- the lower object's plate goes onto its own bottom edge first
					pa, pb = a.plate, b.plate
					if pa.x < pb.x + pb.w and pb.x < pa.x + pa.w and pa.y < pb.y + pb.h + 4 and pb.y < pa.y + pa.h + 4 then inside(hi) end
				end
			end
		end
	end
	-- spec.cols: the plates of one row of objects share ONE height (the lowest one in the row), so the names line up like shelf labels
	if spec.cols and spec.cols > 0 then
		for r0 = 1, #spec.order, spec.cols do
			local lowest = 0
			for i = r0, math.min(#spec.order, r0 + spec.cols - 1) do
				local sp = spots[spec.order[i]]
				if sp.plate.y >= sp.object.y + sp.object.h then lowest = math.max(lowest, sp.plate.y) else lowest = nil break end
			end
			if lowest and lowest + M.PLATE_H <= h - bottom - 8 then
				for i = r0, math.min(#spec.order, r0 + spec.cols - 1) do spots[spec.order[i]].plate.y = lowest end
			end
		end
	end
	return { image = { x = ix, y = iy, w = iw, h = ih }, spots = spots, order = spec.order, ok = ok, contained = contain == true }
end

-- Cover-fit first (the picture fills the room, cropped). A wide, short room would cut the top and bottom objects, so then the whole
-- picture is shown instead (contain-fit: centred, nothing cropped, the room's wall colour fills the bars at the sides) and the painted
-- room stays. Only when even that is too small for the 44 px hotspots is ok false and the drawn room kept.
function M.painted(spec, w, h, top, bottom)
	local cover = paintedFit(spec, w, h, false, top, bottom)
	if cover.ok then return cover end
	local contain = paintedFit(spec, w, h, true, top, bottom)
	if contain.ok then
		-- never black bars: the cover-fitted picture (dimmed by the caller) fills the room behind the whole contained one
		contain.backdrop = cover.image
		return contain
	end
	return cover
end

function M.inside(r, w, h)
	return r.x >= 0 and r.y >= 0 and r.x + r.w <= w and r.y + r.h <= h
end

function M.intersects(a, b)
	return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

return M
