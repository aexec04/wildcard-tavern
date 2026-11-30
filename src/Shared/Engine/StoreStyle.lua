-- StoreStyle: the look numbers of the Store, Season and pass cards (Client/StorePanel, Client/SeasonPanel), as plain data so a test can
-- check them without a screen. Techniques only: heavy dark outline on labels that sit over art, a colour tint per offer type, a row of reward
-- chips (icon plus count), small pill tags, one primary Buy plate. All colours are rgb triples; every pair that holds text is tested at 4.5 to 1.
local StoreStyle = {}

-- Outline for text over art or tinted paper: a heavy dark stroke around cream or ink letters, 15 px or larger (Client/LabelOutline draws it).
StoreStyle.STROKE = { color = { 30, 18, 8 }, thickness = 2.5, minSize = 15 }
StoreStyle.CREAM = { 250, 235, 200 }
StoreStyle.INK = { 60, 40, 22 }

StoreStyle.WASH_TRANSPARENCY = 0.3 -- how much of the paper shows through the tint

-- Card tint by offer type: top and bottom of a soft gradient over the paper. Dark ink (INK) reads on both stops at 4.5 to 1 or better.
StoreStyle.TINTS = {
	starter = { top = { 244, 212, 128 }, bottom = { 220, 170, 80 } }, -- warm gold: the Starter Pack
	bundle = { top = { 238, 176, 150 }, bottom = { 214, 130, 104 } }, -- tavern rose: Card Set Bundle
	pass = { top = { 214, 190, 232 }, bottom = { 176, 146, 206 } }, -- plum: VIP and season passes
	convenience = { top = { 186, 220, 160 }, bottom = { 146, 188, 118 } }, -- sage: One More Round
}

local BY_ID = { starter_pack = "starter", card_set_bundle = "bundle" }
function StoreStyle.tintKey(row)
	if type(row) ~= "table" then return "starter" end
	if BY_ID[row.id] then return BY_ID[row.id] end
	if row.kind == "pass" or row.seasonPremium or row.section == "season" then return "pass" end
	if row.category == "convenience" or row.listOnly then return "convenience" end
	return "bundle"
end
function StoreStyle.tint(row) return StoreStyle.TINTS[StoreStyle.tintKey(row)] end

-- Pill tags: small rounded chips with a dark fill so cream 15 px words hold 4.5 to 1. Owned wins over everything.
StoreStyle.TAGS = {
	owned = { text = "Owned", fill = { 40, 96, 48 } },
	best = { text = "Best Value", fill = { 124, 80, 22 } },
	limited = { text = "Limited", fill = { 130, 40, 40 } },
	once = { text = "One time", fill = { 70, 50, 100 } },
	soon = { text = "Soon", fill = { 70, 56, 44 } },
}
-- Honest tags only: "Limited" is the per season premium pass (it ends with the season), "One time" is a one purchase item, "Best Value" is the
-- Starter Pack. No countdowns and no made up scarcity.
function StoreStyle.tagFor(row, item)
	if type(row) ~= "table" then return nil end
	if row.owned then return StoreStyle.TAGS.owned end
	if (item and item.seasonPremium) or row.section == "season" then return StoreStyle.TAGS.limited end
	if row.id == "starter_pack" then return StoreStyle.TAGS.best end
	if row.comingSoon then return StoreStyle.TAGS.soon end
	if (item and item.oneTime) or row.id == "card_set_bundle" or row.kind == "pass" then return StoreStyle.TAGS.once end
	return nil
end

-- Reward chips: an icon and a count for what the offer holds, three at most so they fit one row of a card. Reads `contents` of the Store item
-- (card backs, Card Sets, titles, flair); an offer without contents (VIP, One More Round) shows one chip with its own icon and its perk count.
StoreStyle.KINDS = {
	{ key = "cardBacks", icon = "🃏", name = "Card Back" },
	{ key = "sets", icon = "🎴", name = "Card Set" },
	{ key = "titles", icon = "📜", name = "Title" },
	{ key = "flair", icon = "✨", name = "Flair" },
}
StoreStyle.MAX_CHIPS = 3
function StoreStyle.chips(row, contents)
	local out = {}
	if type(contents) == "table" then
		for _, k in ipairs(StoreStyle.KINDS) do
			local list = contents[k.key]
			if type(list) == "table" and #list > 0 and #out < StoreStyle.MAX_CHIPS then
				out[#out + 1] = { icon = k.icon, count = #list, name = k.name }
			end
		end
	end
	if #out == 0 and type(row) == "table" then
		local n = type(row.perks) == "table" and #row.perks or 0
		if n > 0 then out[1] = { icon = row.icon or "🎁", count = n, name = "Perk" } end
	end
	return out
end
function StoreStyle.chipText(chip) return "x" .. tostring(chip.count) end

-- The Buy plate words: the verb and the real price on the plate itself ("Buy  R$ 99"), the verb alone when there is no real price.
function StoreStyle.buyText(verb, priceLine)
	if type(priceLine) == "string" and priceLine:sub(1, 2) == "R$" then return verb .. "  " .. priceLine end
	return verb
end

-- WCAG contrast of two rgb triples
local function channel(v)
	v = v / 255
	if v <= 0.03928 then return v / 12.92 end
	return ((v + 0.055) / 1.055) ^ 2.4
end
local function lum(c) return 0.2126 * channel(c[1]) + 0.7152 * channel(c[2]) + 0.0722 * channel(c[3]) end
function StoreStyle.contrast(a, b)
	local la, lb = lum(a), lum(b)
	if la < lb then la, lb = lb, la end
	return (la + 0.05) / (lb + 0.05)
end

return StoreStyle
