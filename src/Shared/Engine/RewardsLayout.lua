--[[
	Engine/RewardsLayout.lua
	Pure layout for the Collection Rewards rows (Client/CollectionRewardsPanel). A row holds the category emblem on the left
	(with its percent on a brass plate under it and a progress ring of dots around it), the group name, and the four milestone
	tiles. The tiles are spread evenly across the rest of the row (no dead space on the right); on a narrow row they drop
	under the emblem instead of overflowing. Rects are { x, y, w, h } in row pixels.

	  RewardsLayout.row(rowW)          { rowH, emblem, plate, name, count, chips = { rect x4 }, stacked }
	  RewardsLayout.header(panelW)     { title, claim, close, scrollY, stacked }  the page header: title plate, Claim All and the round X, never overlapping
	  RewardsLayout.ribbon(chipW)      { x, y, w, h }  the Claim ribbon / check row at the bottom of a milestone tile
	  RewardsLayout.ringDots(n, cx, cy, r)   n dot centres around the emblem
	  RewardsLayout.litDots(percent, n)      how many of the n ring dots are lit
	  RewardsLayout.emblemKey(groupId)       art key in RewardsEmblemArt for a group (nil when it has none)
	  RewardsLayout.pouchKey(reward)         "rewards_pouch_small" | "rewards_pouch_full" for a Tips reward, else nil
]]

local RewardsLayout = {}

RewardsLayout.PAD = 12
RewardsLayout.EMBLEM = 84
RewardsLayout.NAME_W = 150
RewardsLayout.CHIP_W, RewardsLayout.CHIP_H = 118, 128 -- 128 tall: 24 px label row, 46 px well, two 15 px lines, then a 20 px ribbon row (Claim / check) that never covers a word
RewardsLayout.MIN_CHIP, RewardsLayout.MIN_GAP = 80, 8
RewardsLayout.ROW_H = 144

local EMBLEMS = {
	patrons = "rewards_emblem_patrons", recipes = "rewards_emblem_recipes", bosses = "rewards_emblem_bosses",
	sets = "rewards_emblem_cardsets", titles = "rewards_emblem_titles", bonds = "rewards_emblem_bonds", passes = "rewards_emblem_passes",
}

function RewardsLayout.emblemKey(groupId)
	return EMBLEMS[groupId]
end

function RewardsLayout.pouchKey(reward)
	if type(reward) ~= "table" or reward.kind ~= "tips" then return nil end
	return (reward.amount or 0) >= 3 and "rewards_pouch_full" or "rewards_pouch_small"
end

-- n evenly spaced rects in [x0, x0 + avail] with equal gaps, chips at most CHIP_W wide
local function spread(x0, avail, n, y, h)
	local P = RewardsLayout
	local w = P.CHIP_W
	local gap = n > 1 and (avail - n * w) / (n - 1) or 0
	if gap < P.MIN_GAP then
		w = math.max(P.MIN_CHIP, math.floor((avail - (n - 1) * P.MIN_GAP) / n))
		gap = n > 1 and (avail - n * w) / (n - 1) or 0
	end
	local out = {}
	for i = 1, n do
		out[i] = { x = math.floor(x0 + (i - 1) * (w + gap) + 0.5), y = y, w = w, h = h }
	end
	return out
end

function RewardsLayout.row(rowW, n)
	local P = RewardsLayout
	n = n or 4
	local emblem = { x = P.PAD, y = 6, w = P.EMBLEM, h = P.EMBLEM }
	local plate = { x = P.PAD + math.floor((P.EMBLEM - 58) / 2), y = 6 + P.EMBLEM + 2, w = 58, h = 22 }
	local name = { x = P.PAD + P.EMBLEM + P.PAD, y = 8, w = P.NAME_W, h = 20 }
	local count = { x = name.x, y = 30, w = P.NAME_W, h = 20 }
	local x0 = name.x + P.NAME_W + P.PAD
	local avail = rowW - P.PAD - x0
	local need = n * P.MIN_CHIP + (n - 1) * P.MIN_GAP
	if avail >= need then
		return { rowH = P.ROW_H, emblem = emblem, plate = plate, name = name, count = count, stacked = false,
			chips = spread(x0, avail, n, 8, P.CHIP_H) }
	end
	local top = plate.y + plate.h + 8 -- narrow: the tiles drop under the emblem, the full width of the row
	local fullW = rowW - 2 * P.PAD
	local perRow = fullW >= need and n or math.max(1, math.floor((fullW + P.MIN_GAP) / (P.MIN_CHIP + P.MIN_GAP)))
	local chips, rows = {}, math.ceil(n / perRow)
	for r = 1, rows do
		local count = math.min(perRow, n - (r - 1) * perRow)
		for _, rect in ipairs(spread(P.PAD, fullW, count, top + (r - 1) * (P.CHIP_H + 8), P.CHIP_H)) do
			chips[#chips + 1] = rect
		end
	end
	return { rowH = top + rows * (P.CHIP_H + 8), emblem = emblem, plate = plate, name = name, count = count, stacked = true, chips = chips }
end

RewardsLayout.HEAD_TOP = 6
RewardsLayout.CLAIM_W, RewardsLayout.CLAIM_H = 170, 44
RewardsLayout.TITLE_W, RewardsLayout.TITLE_H = 280, 36
RewardsLayout.CLOSE = 44 -- the round X's hit area (Engine/CloseXRules.HIT) and its 8 px inset
RewardsLayout.CLOSE_INSET = 8
RewardsLayout.HEAD_GAP = 8

-- The header on a panel `panelW` wide. Wide: one row, the title plate centred, Claim All right of it and left of the X (8 px gaps). Narrow (the
-- plates would touch): the title plate centred between 56 px side clears, Claim All on its own row below it, centred. All rects { x, y, w, h }.
function RewardsLayout.header(panelW)
	local P = RewardsLayout
	local clear = P.CLOSE + P.CLOSE_INSET + P.HEAD_GAP -- 60: the X column
	local mid = panelW / 2
	local titleW = math.min(P.TITLE_W, math.max(120, panelW - 2 * clear))
	local title = { x = math.floor(mid - titleW / 2), y = P.HEAD_TOP + 4, w = titleW, h = P.TITLE_H }
	local claimW = P.CLAIM_W
	local claimX = panelW - clear - claimW
	if claimX >= title.x + title.w + P.HEAD_GAP then
		return { title = title, claim = { x = claimX, y = P.HEAD_TOP, w = claimW, h = P.CLAIM_H }, scrollY = 56, stacked = false,
			close = { x = panelW - P.CLOSE_INSET - P.CLOSE, y = P.CLOSE_INSET, w = P.CLOSE, h = P.CLOSE } }
	end
	claimW = math.min(claimW, panelW - 2 * P.CLOSE_INSET)
	local y2 = title.y + title.h + P.HEAD_GAP
	return { title = title, claim = { x = math.floor(mid - claimW / 2), y = y2, w = claimW, h = P.CLAIM_H }, scrollY = y2 + P.CLAIM_H + P.HEAD_GAP, stacked = true,
		close = { x = panelW - P.CLOSE_INSET - P.CLOSE, y = P.CLOSE_INSET, w = P.CLOSE, h = P.CLOSE } }
end

-- the bottom row of a milestone tile: the "Claim" ribbon or the check, centred, clear of the percent, the picture and the reward words
function RewardsLayout.ribbon(chipW)
	local P = RewardsLayout
	local w = math.min(84, math.max(56, chipW - 16))
	return { x = math.floor((chipW - w) / 2), y = P.CHIP_H - 22, w = w, h = 20 }
end

function RewardsLayout.ringDots(n, cx, cy, r)
	local out = {}
	for i = 0, n - 1 do
		local a = -math.pi / 2 + i * 2 * math.pi / n -- starts at the top, runs clockwise
		out[#out + 1] = { x = cx + math.cos(a) * r, y = cy + math.sin(a) * r }
	end
	return out
end

function RewardsLayout.litDots(percent, n)
	return math.max(0, math.min(n, math.floor((percent or 0) / 100 * n + 0.5)))
end

return RewardsLayout
