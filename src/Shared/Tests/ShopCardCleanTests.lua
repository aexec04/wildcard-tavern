-- A shop card reads clean: ONE 2 px rarity border, a portrait that fills the card, a plain name ribbon, one coin chip and at most one
-- tag. Built with the live Client/ShopCards, Client/RarityFrame and Client/HoverGlowFX (FakeGui, local runner only), at the four phone
-- to desktop window sizes. A "border layer" is a UIStroke or a RarityOrnaments holder anywhere in the card's Body; the budget is two:
-- the rarity frame plus the one highlight rim (hover, pick, first buy).
local tests = {}

local function expectTrue(v, msg) if not v then error(msg or "expected true", 2) end end
local ENGINE = script.Parent.Parent.Engine

local SIZES = { { 390, 844 }, { 844, 390 }, { 1280, 720 }, { 1920, 1080 } }

local function overlap(a, b)
	return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

local function rect(inst)
	local p, s = inst.Position, inst.Size
	return { x = p.X.Offset, y = p.Y.Offset, w = s.X.Offset, h = s.Y.Offset }
end

-- Border layers inside a card body: every UIStroke (visible or not) plus every RarityOrnaments holder.
local function borderLayers(body)
	local n, names = 0, {}
	for _, d in ipairs(body:GetDescendants()) do
		if d.ClassName == "UIStroke" or d.Name == "RarityOrnaments" then
			n = n + 1
			names[#names + 1] = d.Name .. "@" .. tostring(d.Parent and d.Parent.Name)
		end
	end
	return n, names
end

-- Builds the live ShopCards for a viewport and returns a function that makes a card of a spec. `path` lets the "before" count run the
-- older file from a scratch copy.
local function builder(vp, path, rarityPath)
	local FakeGui = require(script.Parent.FakeGui)
	local CardShape = require(ENGINE.CardShape)
	local settings = { get = function() return false end }
	local function load(file, stubs, st)
		local e = FakeGui.env({ stubs = stubs })
		e.workspace = { CurrentCamera = { ViewportSize = { X = vp[1], Y = vp[2] } } }
		return FakeGui.load(file, e), e
	end
	local folder = FakeGui.folder({ CollectionBook = require(ENGINE.CollectionBook), ContentArt = require(ENGINE.ContentArt),
		CardShape = CardShape, ShopSceneLayout = require(ENGINE.ShopSceneLayout), ChoiceRarity = require(ENGINE.ChoiceRarity),
		PatronCardSpec = require(ENGINE.PatronCardSpec), AbilityText = require(ENGINE.AbilityText),
		Gameplay2Synergy = require(ENGINE.Gameplay2Synergy), Packs = require(ENGINE.Packs), HoverGlow = require(ENGINE.HoverGlow) })
	local rfEnv = FakeGui.env({ stubs = { ClientSettings = settings } })
	rfEnv.game.GetService(nil, "ReplicatedStorage") -- ensure services exist
	local function wire(env) -- the same ReplicatedStorage chain the live modules walk
		local services = env.game.GetService(nil, "TweenService") and nil
		return services
	end
	local RarityFrame, HoverGlowFX
	do
		local e1, st1 = FakeGui.env({ stubs = { ClientSettings = settings } })
		st1.services.ReplicatedStorage = { WaitForChild = function() return { WaitForChild = function() return folder end } end }
		RarityFrame = FakeGui.load(rarityPath or "src/Client/RarityFrame.lua", e1)
		local e2, st2 = FakeGui.env({ stubs = { ClientSettings = settings } })
		st2.services.ReplicatedStorage = { WaitForChild = function() return { WaitForChild = function() return folder end } end }
		HoverGlowFX = FakeGui.load("src/Client/HoverGlowFX.lua", e2)
	end
	local env, st = FakeGui.env({ stubs = {
		RarityFrame = RarityFrame, HoverGlowFX = HoverGlowFX,
		PatronPlaque = { applyById = function() return nil end },
		ClientSettings = settings,
		ModalStage = { blocks = function() return false end },
		ConceptTSkin = { pricePill = function() end, plateButton = function() end },
		TavernKit = { setPlateButton = function() return false end },
		SetInk = { get = function() return nil end },
		AnimPassFX = { cardFlip = function() end },
	} })
	env.workspace = { CurrentCamera = { ViewportSize = { X = vp[1], Y = vp[2] } } }
	st.services.ReplicatedStorage = { WaitForChild = function() return { WaitForChild = function() return folder end } end }
	local ShopCards = FakeGui.load(path or "src/Client/ShopCards.lua", env)
	ShopCards.setScale(CardShape.scaleFor(vp[1], vp[2]))
	local cards = ShopCards.new({ playClickSfx = function() end, addTooltip = function() end })
	local row = cards.row(FakeGui.new("Frame"), 1, 340)
	return function(spec) return cards.card(row, spec) end, CardShape.scaleFor(vp[1], vp[2])
end

local function offerSpec()
	return { kind = "patron", name = "Pair Bonds", rarity = "rare", price = 6, affordable = true, actionText = "Buy", enabled = true,
		emoji = "P", description = "Pairs score more.", onAction = function() return true end,
		synergy = { { tag = "pairs", word = "Pairs", line = "Pairs theme.", reason = "Works with a Patron you own." },
			{ tag = "scaling", word = "Scaling", line = "Scaling theme.", reason = "" } },
		shield = { line = "Helps against the Boss.", ruleIcon = "S" } }
end

local function io_ok() return io and io.open and load end

table.insert(tests, { name = "Shop card clean: a Patron offer has one rarity border plus one highlight rim (at most 2 border layers), no corner brackets, at 390x844, 844x390, 1280x720 and 1920x1080", fn = function()
	if not io_ok() then return end
	for _, vp in ipairs(SIZES) do
		local make = builder(vp)
		local tag = vp[1] .. "x" .. vp[2]
		local specs = { patron = offerSpec(), owned = { kind = "owned", name = "Pair Bonds", rarity = "legendary", emoji = "P", noAction = false,
			enabled = true, actionText = "Sell", onAction = function() return true end }, pack = { kind = "pack", name = "Grab Bag", rarity = "epic", price = 4,
			affordable = true, holds = "Patrons", badge = "JUMBO", emoji = "G", actionText = "Buy", enabled = true, onAction = function() return true end } }
		for kind, spec in pairs(specs) do
			local card = make(spec)
			local n, names = borderLayers(card.body)
			expectTrue(n <= 2, tag .. " " .. kind .. ": " .. n .. " border layers (" .. table.concat(names, ", ") .. "), budget is 2")
			expectTrue(card.body:FindFirstChild("RarityStroke") ~= nil, tag .. " " .. kind .. ": the card has its rarity stroke")
			local rs = card.body:FindFirstChild("RarityStroke")
			expectTrue(rs.Thickness == 2, tag .. " " .. kind .. ": the rarity border is 2 px, not " .. tostring(rs.Thickness))
			expectTrue(card.body:FindFirstChild("RarityOrnaments") == nil, tag .. " " .. kind .. ": no corner brackets or ornaments")
			-- hover, pick and the first-buy glow reuse the one rim
			card.hit.MouseEnter:Fire()
			card.setSelected(true)
			card.setSelected(false)
			card.hit.MouseLeave:Fire()
			local after = borderLayers(card.body)
			expectTrue(after <= 2, tag .. " " .. kind .. ": still " .. after .. " border layers after hover and pick")
			-- every painted layer that is a button must carry no UIStroke (it draws nothing on a TextButton)
			for _, d in ipairs(card.body:GetDescendants()) do
				if d.ClassName == "TextButton" then
					expectTrue(d:FindFirstChildOfClass("UIStroke") == nil, tag .. " " .. kind .. ": the " .. d.Name .. " button has a stroke that draws nothing")
				end
			end
		end
	end
end })

table.insert(tests, { name = "Shop card clean: portrait fills the card, the name is 15 px or more on a plain ribbon, the price is one stroke-free coin chip, and at most one tag shows (tag, name and price never overlap)", fn = function()
	if not io_ok() then return end
	local Spec = require(ENGINE.PatronCardSpec)
	local SL = require(ENGINE.ShopSceneLayout)
	for _, vp in ipairs(SIZES) do
		local make, scale = builder(vp)
		local tag = vp[1] .. "x" .. vp[2]
		for _, kind in ipairs({ "patron", "pack" }) do
			local spec = kind == "patron" and offerSpec() or { kind = "pack", name = "Grab Bag", rarity = "epic", price = 4, affordable = true,
				holds = "Patrons", badge = "JUMBO", emoji = "G", actionText = "Buy", enabled = true, onAction = function() return true end }
			local card = make(spec)
			local body = card.body
			local shape = require(ENGINE.CardShape).shape(kind, scale)
			local bodyRect = { x = 0, y = 0, w = shape.w, h = shape.h }
			-- portrait fills the card: no inner frame inset
			local art = body:FindFirstChild("ArtFrame")
			expectTrue(art ~= nil and art.Position.X.Offset == 0 and art.Position.Y.Offset == 0 and art.Size.X.Offset == shape.w, tag .. " " .. kind .. ": the portrait spans the card width with no inset")
			expectTrue(art:FindFirstChildOfClass("UIStroke") == nil, tag .. " " .. kind .. ": no second frame on the portrait")
			-- name ribbon: plain, readable
			local banner = body:FindFirstChild("Banner")
			expectTrue(banner ~= nil and banner:FindFirstChildOfClass("UIStroke") == nil, tag .. " " .. kind .. ": the name ribbon has no stroke")
			local nameLabel = banner:FindFirstChildOfClass("TextLabel")
			expectTrue(nameLabel.TextSize >= 15, tag .. " " .. kind .. ": name text " .. nameLabel.TextSize .. " px, minimum is 15")
			expectTrue(nameLabel.TextSize >= Spec.NAME.min, tag .. " " .. kind .. ": name respects the shared floor")
			-- price: one chip, no stroke anywhere inside
			local price = body:FindFirstChild("PriceTag")
			expectTrue(price ~= nil, tag .. " " .. kind .. ": the price chip exists")
			expectTrue(price:FindFirstChildOfClass("UIStroke") == nil, tag .. " " .. kind .. ": the price chip has no stroke")
			for _, d in ipairs(price:GetDescendants()) do
				expectTrue(d.ClassName ~= "UIStroke", tag .. " " .. kind .. ": no stroke inside the price chip (" .. d.Name .. ")")
			end
			-- at most one tag
			local tags = {}
			for _, d in ipairs(body:GetDescendants()) do
				if d.Name == "CardTag" or d.Name:find("^Synergy_") or d.Name == "HoldsPill" or d.Name == "BadgePill" then tags[#tags + 1] = d end
			end
			expectTrue(#tags <= 1, tag .. " " .. kind .. ": " .. #tags .. " tags on the card, the limit is 1")
			expectTrue(#tags == 1, tag .. " " .. kind .. ": the one tag shows")
			local t = tags[1]
			expectTrue(t:FindFirstChildOfClass("UIStroke") == nil, tag .. " " .. kind .. ": the tag has no border")
			expectTrue(t.TextSize >= 15, tag .. " " .. kind .. ": tag text is 15 px or more")
			-- rects in body pixels: the tag is inside the art (artClip starts at 0 now), the shield is the other art overlay
			local tagRect = rect(t)
			local nameRect = rect(banner)
			local priceRect = rect(price)
			expectTrue(tagRect.x >= 0 and tagRect.x + tagRect.w <= shape.w, tag .. " " .. kind .. ": the tag stays inside the card width")
			expectTrue(not overlap(tagRect, nameRect), tag .. " " .. kind .. ": the tag clears the name ribbon")
			expectTrue(not overlap(tagRect, priceRect), tag .. " " .. kind .. ": the tag clears the price chip")
			expectTrue(not overlap(nameRect, priceRect), tag .. " " .. kind .. ": the name ribbon clears the price chip")
			local shield = body:FindFirstChild("BossShield", true)
			if shield then
				local sr = rect(shield)
				local top = sr.y - sr.h -- anchored at its bottom edge
				expectTrue(not overlap(tagRect, { x = sr.x, y = top, w = sr.w, h = sr.h }), tag .. " " .. kind .. ": the Boss badge clears the tag")
				expectTrue(sr.y <= nameRect.y, tag .. " " .. kind .. ": the Boss badge sits above the ribbon")
				expectTrue(shield:FindFirstChildOfClass("UIStroke") == nil, tag .. " " .. kind .. ": the Boss badge has no border")
			end
			expectTrue(nameRect.y + nameRect.h <= bodyRect.h and priceRect.y + priceRect.h <= bodyRect.h + 22, tag .. " " .. kind .. ": ribbon and chip stay on the card")
		end
	end
	local _ = SL
end })

table.insert(tests, { name = "Shop card clean: the rest of the synergy tags live in the hover detail, not on the card", fn = function()
	if not io_ok() then return end
	local tips
	local FakeGui = require(script.Parent.FakeGui)
	local _ = FakeGui
	local make = builder({ 1280, 720 })
	local card = make(offerSpec())
	local count = 0
	for _, d in ipairs(card.body:GetDescendants()) do if d.Name == "CardTag" then count = count + 1 end end
	expectTrue(count == 1, "one tag on the card")
	local f = io.open("src/Client/ShopCards.lua", "r")
	local src = f:read("*a"); f:close()
	expectTrue(src:find("table.concat(detail", 1, true) ~= nil, "every synergy line goes into the tooltip text")
	expectTrue(src:find("SynergyGlow", 1, true) == nil and src:find("PickedStroke", 1, true) == nil and src:find("pickedStroke", 1, true) == nil, "no extra glow or pick outline frames")
	local _t = tips
end })

return tests
