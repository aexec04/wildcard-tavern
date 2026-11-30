-- Run Over per Card Set skins (Engine/RunOverSkins + Client/RunOverSkin): every set id resolves or falls back to classic, the palettes keep text readable
-- (4.5 to 1), the frame slices are sane, and the shared layout leaves no overlap at 1920x1080, 1280x720 and a phone with every skin's reserved space.
local tests = {}

local function expectTrue(v, msg) if not v then error(msg or "expected true", 2) end end

local ENGINE = script.Parent.Parent.Engine
local function order() return require(ENGINE.ThemeScenes).ORDER end

table.insert(tests, { name = "Run Over skins: every Card Set id builds a full skin or keeps the classic look", fn = function()
	local Skins = require(ENGINE.RunOverSkins)
	local skinned = 0
	for _, id in ipairs(order()) do
		local s = Skins.get(id)
		if id == "classic_tavern" or id == "winter_table" then
			expectTrue(s == nil, id .. " keeps the classic Run Over look")
		elseif Skins.SETS[id] then
			expectTrue(s ~= nil, id .. " has a Run Over skin")
			if s then
				skinned = skinned + 1
				expectTrue(s.frame.image ~= "" and s.banner.image ~= "", id .. " frame and banner ids")
				for kind in pairs(Skins.ICONS) do expectTrue(s.icons[kind] ~= nil, id .. " icon " .. kind) end
			end
		end
	end
	expectTrue(skinned >= 1, "Ice is skinned")
	expectTrue(Skins.get("no_such_set") == nil and Skins.get(nil) == nil, "an unknown set is the classic look")
end })

table.insert(tests, { name = "Run Over skins: text on every plate, inset, ribbon and pill is 4.5 to 1 or better", fn = function()
	local Skins = require(ENGINE.RunOverSkins)
	for _, id in ipairs(order()) do
		local s = Skins.get(id)
		if s then
			local p = s.palette
			local function ok(a, b, what) expectTrue(Skins.contrast(a, b) >= 4.5, id .. ": " .. what .. " contrast " .. string.format("%.2f", Skins.contrast(a, b))) end
			ok(p.text, p.plate, "text on the facts plate"); ok(p.gold, p.plate, "gold on the facts plate")
			ok(p.text, p.inset, "text on the inset"); ok(p.gold, p.inset, "gold on the inset")
			ok(p.text, p.panel, "text on the panel"); ok(p.gold, p.panel, "gold on the panel")
			ok(p.text, p.ribbon, "text on the ribbon"); ok(p.gold, p.ribbon, "gold on the ribbon")
			ok(p.pillText, p.pill, "pill text on the pill")
		end
	end
end })

table.insert(tests, { name = "Run Over skins: frame slices sit inside the picture and leave a centre", fn = function()
	local Skins = require(ENGINE.RunOverSkins)
	for _, id in ipairs(order()) do
		local s = Skins.get(id)
		if s then
			local f, b = s.frame, s.banner
			expectTrue(f.l > 0 and f.r > 0 and f.t > 0 and f.b > 0, id .. " frame borders are positive")
			expectTrue(f.l + f.r < f.w - 20 and f.t + f.b < f.h - 20, id .. " frame keeps a stretchable centre")
			expectTrue(f.w <= 1023 and f.h <= 1023 and b.w <= 1023 and b.h <= 1023, id .. " sizes are the uploaded pixels")
			expectTrue(b.cap > 0 and b.cap * 2 < b.w, id .. " banner caps leave a middle")
		end
	end
end })

table.insert(tests, { name = "Run Over skins: layout has no overlap and fits 1920x1080, 1280x720 and a phone for every skinned set", fn = function()
	local Skins = require(ENGINE.RunOverSkins)
	local L = require(ENGINE.RunOverLayout)
	local saved = { L.ICON_GUTTER, L.OUTER, L.MAX_BTN_ASPECT }
	local function overlap(a, b) return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h end
	local function restore() L.ICON_GUTTER, L.OUTER, L.MAX_BTN_ASPECT = saved[1], saved[2], saved[3] end
	local okAll, err = pcall(function()
		for _, id in ipairs(order()) do
			if Skins.get(id) then
				L.ICON_GUTTER, L.OUTER, L.MAX_BTN_ASPECT = Skins.ICON_GUTTER, Skins.OUTER, Skins.MAX_ASPECT
				for _, size in ipairs({ { 1920, 1080 }, { 1280, 720 }, { 390, 844 } }) do
					for _, spec in ipairs({ { factsH = 230, patrons = 3, primary = 3, more = 5, boons = 0, bigPrimary = true, pills = true, cardSeats = true },
						{ factsH = 260, patrons = 5, primary = 3, more = 5, boons = 4, bigPrimary = true, pills = true, cardSeats = true } }) do
						local r = L.compute(size[1], size[2], spec)
						local tag = id .. " " .. size[1] .. "x" .. size[2]
						local items = { { "title", r.title }, { "facts", r.facts }, { "patronsLabel", r.patronsLabel }, { "patrons", r.patrons } }
						if r.boons then items[#items + 1] = { "boonsLabel", r.boonsLabel }; items[#items + 1] = { "boons", r.boons } end
						for i, c in ipairs(r.primary) do items[#items + 1] = { "primary" .. i, c }; expectTrue(c.w <= Skins.MAX_ASPECT * c.h + 1, tag .. " primary " .. i .. " stays under the whole plate aspect") end
						for i, c in ipairs(r.more) do items[#items + 1] = { "more" .. i, c } end
						for i = 1, #items do
							expectTrue(items[i][2].w > 0 and items[i][2].h > 0, tag .. " " .. items[i][1] .. " has a size")
							for j = i + 1, #items do expectTrue(not overlap(items[i][2], items[j][2]), tag .. ": " .. items[i][1] .. " overlaps " .. items[j][1]) end
						end
						local rw, rh = (r.panel.w + 2 * Skins.OUTER) * r.scale, (r.panel.h + 2 * Skins.OUTER) * r.scale
						if r.scale > 0.4 then expectTrue(rw <= size[1] and rh <= size[2], tag .. " panel plus frame fits the screen (" .. math.floor(rw) .. "x" .. math.floor(rh) .. ")") end
						expectTrue(L.factWidth(r.facts.w) >= 120, tag .. " the fact text keeps room beside the icon")
					end
				end
			end
		end
	end)
	restore()
	if not okAll then error(err, 0) end
end })

-- the Play Again words follow the plate the set wears: navy only on a bright plate (Ice), cream on the dark green ones (Golden Gala was navy on dark green)
table.insert(tests, { name = "Run Over skins: the Play Again word colour reads on the set's own plate in every skinned set", fn = function()
	local Skins = require(ENGINE.RunOverSkins)
	local Style = require(ENGINE.TavernStyle)
	local dark, cream = 0, 0
	for _, id in ipairs(order()) do
		if Skins.get(id) then
			local look = Style.labelLook("play", id)
			expectTrue(look.contrast >= 4.5, id .. ": Play Again word contrast " .. string.format("%.2f", look.contrast))
			if look.dark then dark = dark + 1 else cream = cream + 1 end
		end
	end
	expectTrue(Style.labelLook("play", "golden_gala").dark == false, "Golden Gala's dark green plate takes cream words, not navy")
	expectTrue(Style.labelLook("play", "winter_evening").dark == true, "Ice's bright cyan plate takes dark words")
	expectTrue(dark >= 1 and cream >= 1, "both word colours are in use")
end })

table.insert(tests, { name = "Run Over: the table's Play Hand and Discard row is parked hidden while the Run Over is up and comes back as it was", fn = function()
	local L = require(ENGINE.RunOverLayout)
	local vis, parked = L.parkActions(true, true, nil)
	expectTrue(vis == false and parked == true, "parks a visible row")
	vis, parked = L.parkActions(true, false, parked)
	expectTrue(vis == false and parked == true, "stays parked and remembers the first value")
	vis, parked = L.parkActions(false, false, parked)
	expectTrue(vis == true and parked == nil, "returns the remembered visibility")
	vis, parked = L.parkActions(true, false, nil)
	vis, parked = L.parkActions(false, false, parked)
	expectTrue(vis == false and parked == nil, "a row that was hidden stays hidden")
	vis, parked = L.parkActions(false, true, nil)
	expectTrue(vis == true and parked == nil, "no Run Over, no change")
end })

table.insert(tests, { name = "Run Over music: a finished run (runOver or the gameover phase) gets the Run Over bed, whose track differs from the menu and table tracks", fn = function()
	local MM = require(ENGINE.MusicMix)
	local SoundIds = require(ENGINE.SoundIds)
	expectTrue(MM.screenOf({ runOver = true }, false) == "runover", "runOver flag")
	expectTrue(MM.screenOf({ phase = "gameover" }, false) == "runover", "gameover phase")
	expectTrue(SoundIds.Music.runover ~= SoundIds.Music.menu and SoundIds.Music.runover ~= SoundIds.Music.gameplay, "own track")
end })

return tests
