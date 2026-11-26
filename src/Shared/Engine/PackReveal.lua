--[[
	Shared/Engine/PackReveal.lua
	Pure numbers and state (tested) for opening a Patron pack. Client/PackRevealFX plays them. Calm mode and Reduce motion pass
	calm = true: the pack opens at once, every card is face up, no tween runs and no cue is delayed.

	PackReveal.plan(rarities, calm) -> nil | { shake, flash, flips = { { index, at, dur, cue, ring } ... } }
	    rarities = rarity id per card in order ("common" .. "mythical", nil allowed). Cards flip one at a time, 0.25 s each,
	    after the 0.4 s shake and the gold flash. Rare and above add a sparkle ring and the stronger patron_trigger cue.
	PackReveal.new(count, calm) -> state: open(), reveal(i), revealAll(), isOpen(), isRevealed(i), allRevealed(), canKeep(i)
	    A card can be kept (picked) only once it is face up. Skip all reveals everything at once.
	One by one (the kid friendly toggle on the pack screen, default off): PackReveal.new(count, calm, true) keeps every card face down after
	    the pack opens, plan(rarities, calm, true) has no automatic flips, and flip(i) turns one card on the player's own click (flipOf(rarity,
	    calm) gives its length, cue and ring; calm mode flips at once with no tween). Calm mode without the toggle still shows every card face up.
	PackReveal.oneByOneWord(on) -> "Reveal one by one: Off" / "Reveal one by one: On"
	PackReveal.keepWord(category, kept) -> "Seat" / "Seated" for Patrons, "Keep" / "Kept" for everything else
]]

local CosmeticSets = require(script.Parent.CosmeticSets)

local M = {}

M.SHAKE_SECONDS = 0.4
M.FLASH_SECONDS = 0.3
M.FLIP_SECONDS = 0.25
M.TAKE_ALL_HEIGHT = 44
M.SHAKE_PIXELS = 6
M.FLASH_ALPHA = 0.55 -- peak opacity of the gold flash
M.TAP_WORD = "Tap to open"
M.SKIP_WORD = "Take all"
M.REVEAL_WORD = "Reveal all"

local STRONG = { rare = true, epic = true, legendary = true, mythical = true }

function M.isStrong(rarity)
	return STRONG[rarity] == true
end

function M.cueFor(rarity)
	return M.isStrong(rarity) and "patron_trigger" or "card_flip"
end

-- How one card turns over on its own click (one by one): calm mode and Reduce motion flip at once, no tween.
function M.flipOf(rarity, calm)
	return { dur = calm and 0 or M.FLIP_SECONDS, cue = M.cueFor(rarity), ring = (not calm) and M.isStrong(rarity) }
end

-- The top row of the pack screen (panel coordinates): the Recipes plate at the left, the "Pick n of m" sign in the middle, the Reveal all
-- pill at the right (only while cards are face down), and the hint sign under the sign. They never overlap, down to a 370 px phone panel.
M.TITLE_W, M.TITLE_H, M.TITLE_Y = 150, 36, 14
M.REVEAL_W, M.REVEAL_MARGIN = 100, 6
M.HINT_Y, M.HINT_H, M.HINT_MAX_W = 50, 38, 520
function M.topRects(panelW)
	local RecipeTray = require(script.Parent.RecipeTray)
	local b = RecipeTray.BUTTON
	return {
		recipes = { x = b.x, y = b.y, w = b.w, h = b.h },
		title = { x = panelW / 2 - M.TITLE_W / 2, y = M.TITLE_Y, w = M.TITLE_W, h = M.TITLE_H },
		revealAll = { x = panelW - M.REVEAL_MARGIN - M.REVEAL_W, y = 6, w = M.REVEAL_W, h = M.TAKE_ALL_HEIGHT },
		hint = { x = panelW / 2 - math.min(M.HINT_MAX_W, panelW - 16) / 2, y = M.HINT_Y, w = math.min(M.HINT_MAX_W, panelW - 16), h = M.HINT_H },
	}
end

function M.oneByOneWord(on)
	return on and "Reveal one by one: On" or "Reveal one by one: Off"
end
M.ONE_HINT = "Click a card to turn it over."

function M.plan(rarities, calm, oneByOne)
	if calm and not oneByOne then return nil end
	if oneByOne then
		return { shake = calm and 0 or M.SHAKE_SECONDS, flash = calm and 0 or M.FLASH_SECONDS, flips = {}, oneByOne = true }
	end
	local flips = {}
	local t = M.SHAKE_SECONDS + M.FLASH_SECONDS
	for i = 1, #rarities do
		local r = rarities[i]
		flips[i] = { index = i, at = t + (i - 1) * M.FLIP_SECONDS, dur = M.FLIP_SECONDS, cue = M.cueFor(r), ring = M.isStrong(r) }
	end
	return { shake = M.SHAKE_SECONDS, flash = M.FLASH_SECONDS, flips = flips }
end

function M.new(count, calm, oneByOne)
	count = math.max(0, math.floor(tonumber(count) or 0))
	local self = { count = count, opened = false, face = {} }
	function self.open()
		self.opened = true
		if calm and not oneByOne then self.revealAll() end
	end
	function self.flip(i) -- one by one: the player turned this card over (opens the pack if it was still shut)
		self.opened = true
		self.reveal(i)
	end
	function self.reveal(i)
		if i >= 1 and i <= count then self.face[i] = true end
	end
	function self.revealAll()
		self.opened = true
		for i = 1, count do self.face[i] = true end
	end
	function self.isOpen() return self.opened end
	function self.isRevealed(i) return self.face[i] == true end
	function self.allRevealed()
		for i = 1, count do if not self.face[i] then return false end end
		return true
	end
	function self.canKeep(i) return self.opened and self.face[i] == true end
	if calm and not oneByOne then self.revealAll() end
	return self
end

-- Take all picks every card, so it only exists when the pack lets you keep them all; otherwise the button just turns every card face up.
function M.takeAllWord(pickCount, count)
	if (tonumber(pickCount) or 0) >= (tonumber(count) or 0) and (tonumber(count) or 0) > 0 then return M.SKIP_WORD end
	return M.REVEAL_WORD
end

-- The mark under a face-up card: Owned when you already hold it this run, New when you do not.
function M.markWord(owned)
	return owned and "Owned" or "New"
end

-- The set look of the reveal: the plate edge (pill, face down back, Tap plate) takes the equipped Card Set accent, and a card of
-- Rare or above gets a soft accent glow when it turns face up. Calm mode and Reduce motion get the edge and never a glow.
-- The accent is lightened until it keeps 3:1 on the dark wood, gold for classic or an unknown set.
function M.look(setId, rarity, calm)
	local look = { edge = CosmeticSets.focusRingOf(setId) }
	if not calm and M.isStrong(rarity) then
		look.glow = { color = look.edge, seconds = 0.5 }
	end
	return look
end

function M.keepWord(category, kept)
	if category == "patron" then return kept and "Seated" or "Seat" end
	return kept and "Kept" or "Keep"
end

return M
