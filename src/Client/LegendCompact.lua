--[[
	Client/LegendCompact.lua
	The Legend page on a phone (Engine/LegendCompactLayout): one scrolling column under the title with the info line, the Legend level, the
	Show off card and the ten rewards as rows. LegendPanel hands over its own Show off card and card back preview, so the column reuses the
	live labels; release() puts them back for the wide plain hall. No tweens at all (the next reward gets a thicker ring instead of a pulse).

	LegendCompact.new({ panel, deps, label, colors, show, showParts = { heading, title, aura, back }, showBack, ArtIcon })
	  -> { frame, apply(view, w, h, hintText), release(), layout = last layout }
]]

local Layout = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Engine"):WaitForChild("LegendCompactLayout"))

local M = {}

local KEEP = { "Position", "Size", "TextSize", "TextWrapped", "TextTruncate", "AnchorPoint" }

function M.new(env)
	local deps, panel, label, C = env.deps, env.panel, env.label, env.colors
	local self = {}
	local frame = Instance.new("ScrollingFrame")
	frame.Name = "CompactColumn"
	frame.BackgroundTransparency = 1
	frame.BorderSizePixel = 0
	frame.ScrollBarThickness = 6
	frame.ScrollBarImageColor3 = C.GOLD
	frame.ScrollingDirection = Enum.ScrollingDirection.Y
	frame.ZIndex = 42
	frame.Visible = false
	frame.Parent = panel
	self.frame = frame

	local saved = {}
	local function save(inst)
		if saved[inst] then return end
		local s = {}
		for _, k in ipairs(KEEP) do
			local ok, v = pcall(function() return inst[k] end)
			if ok and v ~= nil then s[k] = v end
		end
		saved[inst] = s
	end
	local function rect(inst, r)
		inst.Position, inst.Size = UDim2.fromOffset(r.x, r.y), UDim2.fromOffset(r.w, r.h)
	end
	local parts = env.showParts

	function self.release()
		frame.Visible = false
		env.show.Parent = panel
		for inst, s in pairs(saved) do
			for k, v in pairs(s) do inst[k] = v end
		end
		for _, ch in ipairs(frame:GetChildren()) do
			if ch ~= env.show then ch:Destroy() end
		end
	end

	function self.apply(view, w, h, hintText)
		local L = Layout.layout(w, h, { hint = hintText, rewards = #view.rewards })
		self.layout = L
		env.show.Parent = panel -- keep the live Show off card out of the clear below
		for _, ch in ipairs(frame:GetChildren()) do
			if ch ~= env.show then ch:Destroy() end
		end
		frame.Visible = true
		rect(frame, L.scroll)
		frame.CanvasSize = UDim2.fromOffset(0, L.canvasH)
		if L.hint.h > 0 then
			label(frame, { Name = "Hint", Position = UDim2.fromOffset(L.hint.x, L.hint.y), Size = UDim2.fromOffset(L.hint.w, L.hint.h), TextSize = Layout.TEXT,
				Font = Enum.Font.GothamMedium, TextWrapped = true, TextColor3 = C.CREAM_DIM, Text = hintText })
		end
		label(frame, { Name = "LevelBanner", Position = UDim2.fromOffset(L.banner.x, L.banner.y), Size = UDim2.fromOffset(L.banner.w, L.banner.h), TextSize = 22,
			TextColor3 = C.BRIGHT, Text = "👑 Legend level " .. tostring(view.level) })
		-- the live Show off card, restyled for the column
		for _, inst in ipairs({ env.show, parts.heading, parts.title, parts.aura, parts.back, env.showBack }) do save(inst) end
		local S = L.showParts
		env.show.Parent = frame
		rect(env.show, L.show)
		rect(parts.heading, S.heading)
		for _, k in ipairs({ "title", "aura", "back" }) do
			local lab = parts[k]
			rect(lab, S[k])
			lab.TextSize, lab.TextWrapped, lab.TextTruncate = 16, true, Enum.TextTruncate.None
		end
		env.showBack.AnchorPoint = Vector2.new(0, 0)
		rect(env.showBack, S.preview)
		-- the rewards, one row each
		local nextLevel = view.level < view.max and (view.level + 1) or nil
		for i, row in ipairs(view.rewards) do
			local R = L.rows[i]
			local isNext = row.level == nextLevel
			local m = Instance.new("Frame")
			m.Name = "Level_" .. row.level
			rect(m, R.medal)
			m.BackgroundColor3 = row.reached and C.BURGUNDY_DEEP or C.DIM
			m.BorderSizePixel = 0
			m.ZIndex = 44
			m.Parent = frame
			deps.roundCorner(m, R.medal.w / 2)
			local ring = Instance.new("UIStroke")
			ring.Color = (row.reached or isNext) and C.BRIGHT or Color3.fromRGB(70, 56, 48)
			ring.Thickness = isNext and 5 or (row.reached and 3 or 2)
			ring.Parent = m
			local glyph = label(m, { Size = UDim2.fromScale(1, 1), TextSize = 30, Text = row.icon or (row.kind == "cardBack" and "🂠" or "🏷️"), ZIndex = 46 })
			local category = (row.kind == "cardBack" and "card_backs") or (row.kind == "title" and "titles") or (row.kind == "trinket" and "legend") or nil
			if category then
				pcall(env.ArtIcon.apply, m, category, row.id, glyph, { cornerRadius = R.medal.w / 2, zIndex = 47, dim = not row.reached })
			end
			if not row.reached then
				glyph.TextTransparency = 0.5
				label(m, { Size = UDim2.fromOffset(22, 22), AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, 2, 1, 2), TextSize = 16, Text = "🔒", ZIndex = 50 })
			else
				local check = label(m, { Size = UDim2.fromOffset(22, 22), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 3, 0, -3), TextSize = 16,
					Text = "✓", TextColor3 = C.BURGUNDY_DEEP, BackgroundTransparency = 0, BackgroundColor3 = C.BRIGHT, ZIndex = 50 })
				deps.roundCorner(check, 11)
			end
			label(frame, { Name = "LegendNo" .. row.level, Position = UDim2.fromOffset(R.level.x, R.level.y), Size = UDim2.fromOffset(R.level.w, R.level.h), TextSize = Layout.TEXT,
				TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = (row.reached or isNext) and C.BRIGHT or C.CREAM_DIM, Text = "Legend " .. row.level })
			label(frame, { Name = "Reward" .. row.level, Position = UDim2.fromOffset(R.text.x, R.text.y), Size = UDim2.fromOffset(R.text.w, R.text.h), TextSize = Layout.TEXT,
				Font = Enum.Font.GothamMedium, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top,
				TextColor3 = row.reached and C.CREAM or C.CREAM_DIM, Text = row.text })
			deps.addTooltip(m, row.text .. (row.reached and "" or (" at Legend level " .. row.level)))
			if env.makeTappable then env.makeTappable(m, row) end
		end
		return L
	end

	return self
end

return M
