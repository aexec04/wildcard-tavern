--[[
	Engine/LegendDetail.lua
	The words on the small detail card that opens when a Legend reward medallion is tapped. Pure: the client draws it inside the
	Legend panel and never leaves the panel.

	LegendDetail.describe(row, playerLevel) -> {
	  name        the reward name line (the row text without its "Title:" style prefix)
	  kind        "Title", "Card back", "Gold aura" or "Table trinket"
	  need        "Legend level N"
	  status      "Unlocked" or "Locked"
	  how         one plain sentence: what it is, or how to earn it
	  preview     "title" | "cardBack" | "aura" | "trinket" (what the client previews)
	}
]]

local LegendDetail = {}

local KIND = { title = "Title", cardBack = "Card back", aura = "Gold aura", trinket = "Table trinket" }

function LegendDetail.describe(row, playerLevel)
	row = type(row) == "table" and row or {}
	local level = math.floor(tonumber(row.level) or 0)
	local reached = row.reached == true or (tonumber(playerLevel) or 0) >= level and level > 0
	local kindKey = KIND[row.kind] and row.kind or "trinket"
	local text = tostring(row.text or "")
	local name = text:match("^[%w ]+:%s*(.+)$") or text
	if name == "" then name = "Legend reward" end
	local how
	if reached then
		if kindKey == "title" then how = "A title shown under your name. Pick it in the Flair room."
		elseif kindKey == "cardBack" then how = "A card back for your deck. Pick it in Card Sets."
		elseif kindKey == "aura" then how = "A gold glow on your name. It is on while you are Legend level 2 or more."
		else how = "A trinket that sits on your table." end
	else
		how = string.format("Reach Legend level %d to earn it. Clear stake 8 again to level up.", level)
	end
	return {
		name = name, kind = KIND[kindKey], need = "Legend level " .. level,
		status = reached and "Unlocked" or "Locked", how = how, preview = kindKey, reached = reached,
	}
end

return LegendDetail
