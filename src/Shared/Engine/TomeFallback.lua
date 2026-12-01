--[[
	Shared/Engine/TomeFallback.lua
	The rule that keeps every Tome page (Collection, Card Sets, Badges, Legend, Flair, Stats) one painted room at EVERY window shape. Where
	a page's picture cannot be placed with its props under the widgets, the same room picture is still drawn full-bleed behind the page
	(cover fitted, dimmed 0.35 at most) and the page's content sits over it on painted plates. Pure numbers; Client/PanelScene.lua draws
	the backdrop and each page lays its content out with the helpers below.

	M.GO_CLEAR                     the left strip (px) the Studio Go tab covers: no label or button may sit in it over the window's middle
	M.goTab(w, h)                  { x, y, w, h } of that strip in window pixels (h is the window height)
	M.DIM, M.IMAGE_COLOR           the backdrop dim (transparency) and the equal ImageColor3 (r, g, b)
	M.cover(imgW, imgH, w, h)      the cover-fitted picture rect { x, y, w, h } (centred, never stretched) inside an area w x h
]]

local M = {}

M.GO_CLEAR = 60
M.GO_TAB_H = 100 -- the Go tab is 88 px tall at the window's middle, plus a little air
M.DIM = 0.31
M.IMAGE_COLOR = { 184, 176, 168 }

function M.goTab(w, h)
	return { x = 0, y = math.floor(h / 2 - M.GO_TAB_H / 2), w = M.GO_CLEAR, h = M.GO_TAB_H }
end

function M.cover(imgW, imgH, w, h)
	local s = math.max(w / imgW, h / imgH)
	local iw, ih = imgW * s, imgH * s
	return { x = (w - iw) / 2, y = (h - ih) / 2, w = iw, h = ih }
end

return M
