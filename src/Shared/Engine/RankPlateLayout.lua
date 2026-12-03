-- Rows of the Menu Rank plate for a given text size. The board raises text sizes so they read at least 14 px after its scale
-- (24 px at a 0.59 scale), so the rows must follow the size: Rank line, 4 px, bar with the XP line on it, 4 px, Next line, 12 px bottom padding.
local M = {}

M.TOP, M.GAP, M.BOTTOM = 10, 4, 12

function M.rows(textSize)
	local ts = math.max(14, math.floor(textSize or 16))
	local lineH = ts + 2
	local textY = M.TOP
	local barH = ts + 6 -- the bar carries the "90 / 260 XP" line, so it is as tall as a line of text
	local barY = textY + lineH + M.GAP
	local rewardY = barY + barH + M.GAP
	return { textY = textY, textH = lineH, barY = barY, barH = barH, rewardY = rewardY, rewardH = lineH, h = rewardY + lineH + M.BOTTOM }
end


-- The XP count is drawn over the bar, over the filled part AND the empty track, so both must hold the cream text at 4.5:1 or better (a pale gold
-- fill under cream words was unreadable). RGB 0 to 255.
M.COLORS = { track = { 92, 68, 42 }, fill = { 140, 92, 28 }, text = { 250, 235, 200 } }
local function lin(c) c = c / 255 return c <= 0.03928 and c / 12.92 or ((c + 0.055) / 1.055) ^ 2.4 end
local function lum(c) return 0.2126 * lin(c[1]) + 0.7152 * lin(c[2]) + 0.0722 * lin(c[3]) end
function M.contrast(a, b)
	local la, lb = lum(a), lum(b)
	if la < lb then la, lb = lb, la end
	return (la + 0.05) / (lb + 0.05)
end

return M
