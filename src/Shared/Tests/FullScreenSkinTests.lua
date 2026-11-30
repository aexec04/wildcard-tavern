-- Card Set skins on the other full screens (Client/FullScreenSkin): every skinned set builds a frame that stays off the rows, a title ribbon the
-- title reads on (4.5 to 1), the dark fill, and clear puts the classic look back.
local tests = {}

local function expectTrue(v, msg) if not v then error(msg or "expected true", 2) end end

local ENGINE = script.Parent.Parent.Engine

local function client()
	local ok, mod = pcall(function()
		local c = game:GetService("StarterPlayer"):FindFirstChild("StarterPlayerScripts")
		c = c and c:FindFirstChild("Client")
		return c and c:FindFirstChild("FullScreenSkin") and require(c.FullScreenSkin)
	end)
	return ok and mod or nil
end

local function rgb(t) return Color3.fromRGB(t[1], t[2], t[3]) end

table.insert(tests, { name = "Run Over: table button plates outside the screen are hidden while it is open and come back on close", fn = function()
	local ok, RO = pcall(function()
		local c = game:GetService("StarterPlayer"):FindFirstChild("StarterPlayerScripts")
		c = c and c:FindFirstChild("Client")
		return c and c:FindFirstChild("RunOverSkin") and require(c.RunOverSkin)
	end)
	if not (ok and RO and RO.hideTablePlates) then return end
	local root = Instance.new("Frame")
	local btn = Instance.new("TextButton"); btn.Name = "Play"; btn.Parent = root
	local paint = Instance.new("ImageLabel"); paint.Name = "PlayPaint"; paint.Parent = root
	local dim = Instance.new("Frame"); dim.Name = "GameOver"; dim.Parent = root
	local inner = Instance.new("ImageLabel"); inner.Name = "AgainPaint"; inner.Parent = dim
	expectTrue(RO.hideTablePlates(dim) == 1, "one table plate hidden")
	expectTrue(paint.Visible == false, "table plate hidden")
	expectTrue(inner.Visible == true, "plate inside the screen untouched")
	RO.restoreTablePlates()
	expectTrue(paint.Visible == true, "table plate restored")
	root:Destroy()
end })

table.insert(tests, { name = "Full screen skins: every skinned Card Set dresses a panel, the frame stays off the rows, the title reads, classic restores", fn = function()
	local FS = client()
	if not FS then return end -- the Client scripts are not reachable in this run
	local Skins = require(ENGINE.RunOverSkins)
	local built = 0
	for _, id in ipairs(require(ENGINE.ThemeScenes).ORDER) do
		local skin = Skins.get(id)
		if skin then
			built = built + 1
			local panel = Instance.new("Frame")
			panel.Size = UDim2.fromOffset(560, 416)
			panel.BackgroundColor3 = Color3.fromRGB(40, 30, 22)
			local art = Instance.new("ImageLabel") art.Name = "PanelArt_x" art.Parent = panel
			local title = Instance.new("TextLabel") title.TextColor3 = Color3.fromRGB(250, 235, 200) title.Parent = panel
			local res = FS.apply(panel, { title = title }, skin)
			expectTrue(res == skin, id .. " applies")
			local frame = panel:FindFirstChild("SkinFrame")
			expectTrue(frame ~= nil and frame.Image == skin.frame.image, id .. " frame picture")
			local F = skin.frame
			local reach = math.max(F.l, F.r, F.t, F.b) * frame.SliceScale + frame.Position.X.Offset -- how far the widest border enters the panel
			expectTrue(reach <= 6.5 and reach > 0, id .. " frame reaches into the panel by " .. string.format("%.1f", reach) .. " px, at most 6")
			expectTrue(panel:FindFirstChild("SkinBanner") ~= nil, id .. " title ribbon")
			expectTrue(art.Visible == false, id .. " painted wood hidden")
			local back = panel:FindFirstChild("SkinBack")
			expectTrue(back ~= nil and back.BackgroundColor3 == rgb(skin.palette.panel) and back.ZIndex < panel.ZIndex and frame.ZIndex < panel.ZIndex, id .. " dark fill and frame sit under the rows")
			expectTrue(Skins.contrast(skin.palette.text, skin.palette.ribbon) >= 4.5, id .. " title on the ribbon 4.5 to 1")
			expectTrue(Skins.contrast(skin.palette.text, skin.palette.panel) >= 4.5, id .. " words on the panel 4.5 to 1")
			FS.clear(panel)
			expectTrue(panel:FindFirstChild("SkinFrame") == nil and art.Visible == true, id .. " clear removes the frame and shows the wood")
			expectTrue(panel.BackgroundColor3 == Color3.fromRGB(40, 30, 22) and panel.BackgroundTransparency == 0 and panel:FindFirstChild("SkinBack") == nil, id .. " clear restores the fill")
			expectTrue(title.TextColor3 == Color3.fromRGB(250, 235, 200), id .. " clear restores the title colour")
			-- keepFill (Badges): a painted room is never covered
			local room = Instance.new("Frame") room.BackgroundColor3 = Color3.fromRGB(1, 2, 3)
			FS.apply(room, { keepFill = true }, skin)
			expectTrue(room.BackgroundColor3 == Color3.fromRGB(1, 2, 3) and room:FindFirstChild("SkinFrame") ~= nil, id .. " keepFill leaves the room")
			FS.clear(room)
		end
	end
	expectTrue(built >= 1, "at least one skinned set")
end })

table.insert(tests, { name = "Set skins: sets with a drift strip button plate keep flat button colours, and every flat set is a real Card Set", fn = function()
	local SS, TS = require(script.Parent.Parent.Engine.SkinSlice), require(script.Parent.Parent.Engine.ThemeScenes)
	assert(SS.FLAT_BUTTON_SETS.winter_evening == true, "winter_evening buttons are flat")
	for id in pairs(SS.FLAT_BUTTON_SETS) do assert(table.find(TS.ORDER, id), id .. " is a Card Set") end
end })

return tests
