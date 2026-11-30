--[[
	Client/CollectionLazyGrid.lua
	The Collection's scrolling grid builds a tile only for the rows near the visible window. Every entry keeps an empty shell button in
	its grid cell (so the layout, the canvas height and the scroll bar are the same as with every tile built), and the real tile is built
	INTO that shell (Collection.makeTile) when its row comes within CollectionTileWindow.OVERSCAN rows of the window. Built tiles stay.
	The range maths is Engine/CollectionTileWindow (tested).
	  new({ scroll, grid, gridPadding, window (Engine/CollectionTileWindow), sidePad = fn, build = fn(item, i, view, shell) }) -> api
	  api.reset(items, view)   a new grid: forget the old shells (the caller destroyed them)
	  api.shells(from, to)     make empty shells for entries from..to, then fill the rows near the window
	  api.fill()               build the missing tiles near the window (also runs on scroll and on a window size change)
]]

local CollectionLazyGrid = {}

function CollectionLazyGrid.new(o)
	local W = o.window
	local api = {}
	local shells, built, items, view = {}, {}, {}, nil

	function api.reset(newItems, newView)
		shells, built, items, view = {}, {}, newItems, newView
	end

	function api.fill()
		if #items == 0 or not view then return end
		local ok, err = pcall(function()
			local win = o.scroll.AbsoluteWindowSize
			local first, last = W.range({
				canvasY = o.scroll.CanvasPosition.Y, windowH = win.Y, cellH = o.grid.CellSize.Y.Offset, gapY = o.grid.CellPadding.Y.Offset,
				padTop = o.gridPadding.PaddingTop.Offset, count = #items,
				cols = W.cols(win.X, o.grid.CellSize.X.Offset, o.grid.CellPadding.X.Offset, o.sidePad()),
			})
			for _, i in ipairs(W.missing(built, first, last)) do
				built[i] = true
				if shells[i] and shells[i].Parent then o.build(items[i], i, view, shells[i]) end
			end
		end)
		if not ok then warn("[Collection] lazy tiles: " .. tostring(err)) end
	end

	function api.shells(from, to)
		for j = from, to do
			local sh = Instance.new("TextButton")
			sh.Text, sh.LayoutOrder, sh.BackgroundTransparency, sh.Active, sh.ZIndex = "", j, 1, false, 21
			sh.Parent = o.scroll
			shells[j] = sh
		end
		api.fill()
	end

	pcall(function() o.scroll:GetPropertyChangedSignal("CanvasPosition"):Connect(api.fill) end)
	pcall(function() o.scroll:GetPropertyChangedSignal("AbsoluteWindowSize"):Connect(api.fill) end)
	return api
end

return CollectionLazyGrid
