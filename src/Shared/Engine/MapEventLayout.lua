--[[
	MapEventLayout.lua
	Where the Night Market window and the Shrine button stand at any window size (pure Lua; Client/MapEventPanel places its pieces from
	these rects, and Tests/CounterPhonePassTests checks them at the phone sizes).
	  window(w, h)                 -> { x, y, w, h }  the parchment window: 520 x 420 at most, 8 px inside the screen, below the Roblox menu and chat icons
	  market(w, h)                 -> { window, title, line, body, note, leave, markCell, cardCell, pad } (window-relative rects, except window)
	  cardGrid(bodyW)              -> columns of the 70 x 44 rank and suit buttons, 8 px apart
	  shrine(w, h)                 -> { w, h } of the shrine holder: 420 wide at most, 8 px inside the screen
	Every button is 44 px or taller, 8 px from its neighbour. The card list scrolls inside the body (a deck can list 52 cards).
]]

local M = {}

M.MIN_TAP, M.GAP, M.PAD = 44, 8, 12
M.HUD = { x = 0, y = 0, w = 104, h = 44 } -- Roblox's menu and chat icons
M.MAX_W, M.MAX_H = 520, 420
M.SHRINE_W, M.SHRINE_H = 420, 84
M.CARD_W = 70

function M.window(w, h)
	local ww, wh = math.min(M.MAX_W, w - 16), math.min(M.MAX_H, h - 16)
	local x, y = math.floor((w - ww) / 2), math.floor((h - wh) / 2)
	if x < M.HUD.x + M.HUD.w + M.GAP and y < M.HUD.y + M.HUD.h + M.GAP then -- a narrow, short window: slide under the HUD icons
		y = M.HUD.y + M.HUD.h + M.GAP
		wh = math.min(wh, h - y - 8)
	end
	return { x = x, y = y, w = ww, h = wh }
end

function M.cardGrid(bodyW)
	return math.max(1, math.floor((bodyW + M.GAP) / (M.CARD_W + M.GAP)))
end

function M.market(w, h)
	local win = M.window(w, h)
	local narrow = win.w < 480
	local innerW = win.w - 2 * M.PAD
	local lineH = narrow and 62 or 44 -- three lines of 16 px text on a phone
	local out = { window = win, pad = M.PAD }
	out.title = { x = M.PAD, y = 10, w = innerW, h = 30 }
	out.line = { x = M.PAD, y = 44, w = innerW, h = lineH }
	local leaveW = math.min(180, innerW)
	out.leave = { x = math.floor((win.w - leaveW) / 2), y = win.h - 10 - M.MIN_TAP, w = leaveW, h = M.MIN_TAP }
	out.note = { x = M.PAD, y = out.leave.y - M.GAP - 22, w = innerW, h = 22 }
	local top = out.line.y + lineH + 6
	out.body = { x = M.PAD, y = top, w = innerW, h = out.note.y - M.GAP - top }
	out.markCell = { w = innerW, h = narrow and 64 or 56 }
	out.cardCell = { w = M.CARD_W, h = M.MIN_TAP }
	return out
end

function M.shrine(w, h)
	return { w = math.min(M.SHRINE_W, w - 16), h = M.SHRINE_H }
end

return M
