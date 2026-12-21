--!nocheck
--[[
	Lumen UI
	Usage (LocalScript):
		local Lumen = require(ReplicatedStorage.Lumen)
		local Window = Lumen:CreateWindow({ Title = "Lumen", Sidebar = true })
		local Tab = Window:AddTab({ Name = "Players", Icon = "rbxassetid://..." })
		local Section = Tab:AddSection({ Title = "Player" })
		Section:AddToggle({ Name = "Enabled", Default = true, Callback = print })

	See README.md for the full API.
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local HttpService = game:GetService("HttpService")
local TextService = game:GetService("TextService")

local LocalPlayer = Players.LocalPlayer

local Lumen = {
	Version = "1.0.0",
	Flags = {},
	Options = {},
	Windows = {},
}

--------------------------------------------------------------------------------
-- Theme
--------------------------------------------------------------------------------

local onHoverEnter, onHoverLeave

local Theme = {
	-- Inter from the Creator Store. Swap for "rbxasset://fonts/families/GothamSSm.json"
	-- or "rbxasset://fonts/families/BuilderSans.json" if you prefer a built-in family.
	FontFamily = "rbxassetid://12187365364",

	Accent = Color3.fromRGB(111, 125, 255),
	Background = Color3.fromRGB(11, 11, 12),
	BackgroundTransparency = 0.13,
	-- Match the composited card over the page, including the scene showing through.
	Sidebar = Color3.fromRGB(21, 21, 22),
	SidebarTransparency = 0.11,
	Card = Color3.fromRGB(44, 44, 46),
	CardTransparency = 0.68,
	CardStrokeTransparency = 0.95, -- section outline (top edge; sides/bottom a little softer)
	CardShadow = true, -- Iridium-style soft drop shadow pulled down under each card
	ControlShadowStrength = 0.4, -- scales the opacity of shadows on toggles, dropdowns, segmented, picker
	Control = Color3.fromRGB(28, 28, 29),
	ControlHover = Color3.fromRGB(38, 38, 40),
	Segmented = Color3.fromRGB(22, 22, 23),
	Popup = Color3.fromRGB(23, 23, 24),
	PopupTransparency = 0.12, -- slightly see-through; UIBlur doesn't blur GUI underneath, so higher values show rows behind
	Notification = Color3.fromRGB(17, 17, 18), -- toasts: popup-toned pill, squircle outline, soft dark glow
	NotificationTransparency = 0.14,
	NotificationIndicator = Color3.fromRGB(152, 164, 184), -- left bar (Recurrence colour); Notify{Color} overrides
	Widget = Color3.fromRGB(18, 18, 20), -- HUD widgets (Hotkeys header pill)
	WidgetTransparency = 0.14,
	WidgetChip = Color3.fromRGB(30, 30, 32), -- Hotkeys key/name chips

	Squircle = true, -- continuous corners via generated 9-slice images
	Blur = true, -- UIBlur behind the window, popups, tooltips and notifications
	BlurStrength = Enum.UIBlurStrength.Light,
	PopupBlurStrength = Enum.UIBlurStrength.Medium,
	Stroke = Color3.fromRGB(255, 255, 255),
	StrokeTransparency = 0.925,
	Divider = Color3.fromRGB(255, 255, 255),
	DividerTransparency = 0.97,
	Text = Color3.fromRGB(236, 237, 243),
	SubText = Color3.fromRGB(177, 178, 182),
	Muted = Color3.fromRGB(126, 126, 131),
	ToggleOff = Color3.fromRGB(43, 45, 49),
	Knob = Color3.fromRGB(255, 255, 255),
	KnobOff = Color3.fromRGB(255, 255, 255),
	Success = Color3.fromRGB(52, 199, 123),
	Warning = Color3.fromRGB(245, 166, 35),

	Dividers = true,
	RowHeight = 36,
	WindowCorner = 14,
	SidebarWidth = 196,
}
Lumen.Theme = Theme

local themed = setmetatable({}, { __mode = "k" }) -- Instance -> { Property = ThemeKey }
local refreshers = {} -- functions re-run on theme change

local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)
local AVATAR_BG = Color3.fromRGB(36, 36, 38) -- not a theme colour, so recolouring skips it

local function F(weight)
	return Font.new(Theme.FontFamily, weight or Enum.FontWeight.Regular)
end
local W = Enum.FontWeight

local function accentText()
	return Theme.Accent:Lerp(WHITE, 0.4)
end

--------------------------------------------------------------------------------
-- Helpers
--------------------------------------------------------------------------------

local function create(class, props, children)
	local inst = Instance.new(class)
	local parent
	if props then
		for k, v in pairs(props) do
			if k == "Parent" then
				parent = v
			elseif k == "Theme" then
				themed[inst] = v
				for prop, key in pairs(v) do
					inst[prop] = Theme[key]
				end
			else
				inst[k] = v
			end
		end
	end
	if children then
		for _, c in ipairs(children) do
			c.Parent = inst
		end
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end

local function tween(inst, t, props, style, dir)
	local tw = TweenService:Create(
		inst,
		TweenInfo.new(t or 0.18, style or Enum.EasingStyle.Quint, dir or Enum.EasingDirection.Out),
		props
	)
	tw:Play()
	return tw
end

local function corner(r)
	return create("UICorner", { CornerRadius = r == "full" and UDim.new(1, 0) or UDim.new(0, r or 8) })
end

local function stroke(transparency, color, thickness)
	if transparency == nil and color == nil then
		return create("UIStroke", {
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Thickness = thickness or 1,
			Theme = { Color = "Stroke", Transparency = "StrokeTransparency" },
		})
	end
	return create("UIStroke", {
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Thickness = thickness or 1,
		Color = color or Theme.Stroke,
		Transparency = transparency or Theme.StrokeTransparency,
	})
end

local function padding(l, t, r, b)
	return create("UIPadding", {
		PaddingLeft = UDim.new(0, l or 0),
		PaddingTop = UDim.new(0, t or l or 0),
		PaddingRight = UDim.new(0, r or l or 0),
		PaddingBottom = UDim.new(0, b or t or l or 0),
	})
end

local function list(dir, pad, halign, valign)
	return create("UIListLayout", {
		FillDirection = dir or Enum.FillDirection.Vertical,
		Padding = UDim.new(0, pad or 0),
		HorizontalAlignment = halign or Enum.HorizontalAlignment.Left,
		VerticalAlignment = valign or Enum.VerticalAlignment.Top,
		SortOrder = Enum.SortOrder.LayoutOrder,
	})
end

local function txt(props)
	props.BackgroundTransparency = 1
	props.FontFace = props.FontFace or F()
	props.TextSize = props.TextSize or 13
	if props.TextColor3 == nil and props.Theme == nil then
		props.Theme = { TextColor3 = "Text" }
	end
	return create("TextLabel", props)
end

local function isPress(input)
	return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

local function isMove(input)
	return input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch
end

-- Pointer position in the same space as GuiObject.AbsolutePosition.
-- AbsolutePosition is measured from below the top-bar inset (even when the
-- ScreenGui ignores it), while GetMouseLocation() includes the inset, so it is
-- subtracted here. InputObject.Position is already in AbsolutePosition space.
local function pointer(input)
	if input and (isMove(input) or isPress(input)) then
		return Vector2.new(input.Position.X, input.Position.Y)
	end
	local inset = GuiService:GetGuiInset()
	return UserInputService:GetMouseLocation() - inset
end

local function inside(gui, p)
	if not gui or not gui.Parent then
		return false
	end
	local a, s = gui.AbsolutePosition, gui.AbsoluteSize
	return p.X >= a.X and p.X <= a.X + s.X and p.Y >= a.Y and p.Y <= a.Y + s.Y
end


--------------------------------------------------------------------------------
-- Hover routing
-- Roblox fires MouseEnter on everything under the cursor, even GUI covered by an
-- open popup. Every hover handler goes through here instead: an element only
-- counts as hovered while no popup stacked above it covers the pointer, and
-- elements a popup slides over get their leave handler called.
--------------------------------------------------------------------------------

local hoverRecords = setmetatable({}, { __mode = "k" }) -- gui -> record
local hoverInside = {} -- gui -> record, only while the real cursor is over it

local function popupLayers(gui)
	-- popups that sit above `gui`: everything stacked above the popup holding it
	local out = {}
	for _, w in ipairs(Lumen.Windows) do
		local pops = w._popups
		if pops then
			local own = 0
			for i = #pops, 1, -1 do
				local f = pops[i].Frame
				if gui == f or gui:IsDescendantOf(f) then
					own = i
					break
				end
			end
			for i = own + 1, #pops do
				table.insert(out, pops[i].Frame)
			end
		end
	end
	return out
end

local function hoverBlocked(gui)
	if not gui.Parent then
		return false
	end
	local p = pointer()
	for _, f in ipairs(popupLayers(gui)) do
		if f.Visible and f.GroupTransparency < 0.6 and inside(f, p) then
			return true
		end
	end
	return false
end

local function hoverRecord(gui)
	local r = hoverRecords[gui]
	if r then
		return r
	end
	r = { Enter = {}, Leave = {}, Inside = false, Active = false }
	hoverRecords[gui] = r
	local function setActive(on)
		if r.Active == on then
			return
		end
		r.Active = on
		for _, fn in ipairs(on and r.Enter or r.Leave) do
			task.spawn(fn)
		end
	end
	r.Set = setActive
	gui.MouseEnter:Connect(function()
		r.Inside = true
		hoverInside[gui] = r
		setActive(not hoverBlocked(gui))
	end)
	gui.MouseLeave:Connect(function()
		r.Inside = false
		hoverInside[gui] = nil
		setActive(false)
	end)
	gui.Destroying:Connect(function()
		hoverInside[gui] = nil
	end)
	return r
end

onHoverEnter = function(gui, fn)
	table.insert(hoverRecord(gui).Enter, fn)
end

onHoverLeave = function(gui, fn)
	table.insert(hoverRecord(gui).Leave, fn)
end

-- re-check hovered elements when the pointer moves or a popup opens/closes
local function refreshHover()
	for gui, r in pairs(hoverInside) do
		if not gui.Parent or not gui.Visible then
			hoverInside[gui] = nil
			r.Inside = false
			r.Set(false)
		else
			r.Set(not hoverBlocked(gui))
		end
	end
end
UserInputService.InputChanged:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseMovement and next(hoverInside) then
		refreshHover()
	end
end)

local widthCache = {}
local function textWidth(str, size, weight)
	local key = str .. "|" .. size .. "|" .. tostring(weight)
	if widthCache[key] then
		return widthCache[key]
	end
	local ok, res = pcall(function()
		local p = Instance.new("GetTextBoundsParams")
		p.Text = str
		p.Size = size
		p.Font = F(weight)
		p.Width = 10000
		return TextService:GetTextBoundsAsync(p).X
	end)
	local w = (ok and res) or (#str * size * 0.55)
	widthCache[key] = w
	return w
end

local function round(n, step)
	step = step or 1
	return math.floor(n / step + 0.5) * step
end

local function decimalsOf(step)
	local s = tostring(step)
	local dot = s:find("%.")
	return dot and (#s - dot) or 0
end

local function safeCall(fn, ...)
	if not fn then
		return
	end
	local args = table.pack(...)
	task.spawn(function()
		local ok, err = pcall(fn, table.unpack(args, 1, args.n))
		if not ok then
			warn("[Lumen] callback error: " .. tostring(err))
		end
	end)
end

-- Hover / press state tracking for buttons. Feedback is always colour or
-- transparency: nothing in Lumen animates Size or UIScale (it makes text and
-- squircle edges re-rasterize and jitter).
local function buttonStates(button, render)
	local st = { hover = false, press = false }
	onHoverEnter(button, function()
		st.hover = true
		render(st)
	end)
	onHoverLeave(button, function()
		st.hover, st.press = false, false
		render(st)
	end)
	button.MouseButton1Down:Connect(function()
		st.press = true
		render(st)
	end)
	button.MouseButton1Up:Connect(function()
		st.press = false
		render(st)
	end)
	return st
end

--------------------------------------------------------------------------------
-- Squircles
-- Roblox's UICorner only draws circular arcs. Squircles (continuous, iOS-style
-- corners) are generated once per radius as 9-slice EditableImages and laid
-- under the frame; a matching UICorner stays on the frame so clipping,
-- UIBlur and input keep a rounded shape. Falls back to UICorner + UIStroke
-- when EditableImage is unavailable or Theme.Squircle is false.
--------------------------------------------------------------------------------

local AssetService = game:GetService("AssetService")

local SQ_EXP = 2.95 -- 22px card corner, roughly 5px inset at the diagonal
local SQ_EXTENT = 1.55 -- curve length relative to the nominal corner radius
local SQ_RES = 2 -- texture pixels per UI pixel
local squircleCache = {}
local squircleWarned = false

-- Filter in UI pixels. Bilinear downsampling alone only sees four texels,
-- which misses most of the coverage of a curve on a high-resolution mask.
local function edgeCoverage(depth, width)
	return math.clamp(0.5 + depth / width, 0, 1)
end

local function squircleImage(radius, thickness, inset)
	local key = radius .. ":" .. tostring(thickness or 0) .. (inset and ":inset" or "")
	local cached = squircleCache[key]
	if cached ~= nil then
		return cached or nil
	end
	local ok, result = pcall(function()
		local R = math.max(2, math.floor(radius * SQ_EXTENT + 0.5)) * SQ_RES
		local T = thickness and thickness * SQ_RES or nil
		local S = 2 * R + 2
		local half = S / 2
		local straight = half - R
		local buf = buffer.create(S * S * 4)
		for y = 0, S - 1 do
			local dy = math.max(0, math.abs(y + 0.5 - half) - straight)
			for x = 0, S - 1 do
				local dx = math.max(0, math.abs(x + 0.5 - half) - straight)
				local depth = (R - (dx ^ SQ_EXP + dy ^ SQ_EXP) ^ (1 / SQ_EXP)) / SQ_RES
				-- Narrow the filter continuously into the straight 1px rim.
				local filterWidth = 0.5 + 0.5 * math.min(1, 2 * math.min(dx, dy) / R)
				local alpha = edgeCoverage(depth, filterWidth)
				if T then
					depth -= thickness
					local inner = edgeCoverage(depth, filterWidth)
					alpha -= inner
					if inset then
						local width = math.min(6, (R - T) / SQ_RES)
						alpha += inner * 0.4 * math.clamp(1 - depth / width, 0, 1) ^ 2
					end
				end
				local i = (y * S + x) * 4
				buffer.writeu8(buf, i, 255)
				buffer.writeu8(buf, i + 1, 255)
				buffer.writeu8(buf, i + 2, 255)
				buffer.writeu8(buf, i + 3, math.floor(alpha * 255 + 0.5))
			end
		end
		local img = AssetService:CreateEditableImage({ Size = Vector2.new(S, S) })
		img:WritePixelsBuffer(Vector2.zero, Vector2.new(S, S), buf)
		return { Content = Content.fromObject(img), Slice = Rect.new(R, R, R + 2, R + 2), Image = img }
	end)
	if not ok then
		if not squircleWarned then
			squircleWarned = true
			warn("[Lumen] squircles unavailable, falling back to UICorner: " .. tostring(result))
		end
		squircleCache[key] = false
		return nil
	end
	squircleCache[key] = result
	return result
end

local function sliceImage(name, data, zindex, parent)
	return create("ImageLabel", {
		Name = name,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ImageContent = data.Content,
		ScaleType = Enum.ScaleType.Slice,
		SliceCenter = data.Slice,
		SliceScale = 1 / SQ_RES,
		ZIndex = zindex,
		Parent = parent,
	})
end

-- A whole squircle (superellipse |x|^n + |y|^n <= 1) filling a square, for
-- small round things like colour dots. `ring` is the outline thickness in UI
-- pixels for a shape `size` pixels wide (nil = filled).
local SHAPE_EXP = 3 -- preserve the colour swatch silhouette
local SHAPE_RES = 4
local function squircleShape(size, ring)
	local key = "shape:" .. size .. ":" .. tostring(ring or 0)
	local cached = squircleCache[key]
	if cached ~= nil then
		return cached or nil
	end
	local ok, result = pcall(function()
		local S = size * SHAPE_RES
		local half = S / 2
		local inner = ring and (half - ring * SHAPE_RES) or nil
		local buf = buffer.create(S * S * 4)
		for y = 0, S - 1 do
			local dy = math.abs(y + 0.5 - half)
			for x = 0, S - 1 do
				local dx = math.abs(x + 0.5 - half)
				local dist = (dx ^ SHAPE_EXP + dy ^ SHAPE_EXP) ^ (1 / SHAPE_EXP)
				local alpha = edgeCoverage((half - 0.5 - dist) / SHAPE_RES, 1.25)
				if inner then
					alpha -= edgeCoverage((inner - dist) / SHAPE_RES, 1.25)
				end
				local i = (y * S + x) * 4
				buffer.writeu8(buf, i, 255)
				buffer.writeu8(buf, i + 1, 255)
				buffer.writeu8(buf, i + 2, 255)
				buffer.writeu8(buf, i + 3, math.floor(alpha * 255 + 0.5))
			end
		end
		local img = AssetService:CreateEditableImage({ Size = Vector2.new(S, S) })
		img:WritePixelsBuffer(Vector2.zero, Vector2.new(S, S), buf)
		return Content.fromObject(img)
	end)
	if not ok then
		squircleCache[key] = false
		return nil
	end
	squircleCache[key] = result
	return result
end

-- A w x h image clipped to a squircle-cornered rectangle, with every pixel's
-- colour from fn(u, v) -> r, g, b, a (all 0..1; u, v across the shape). Only
-- pixels near the corners are supersampled. Used for checkerboard backgrounds.
local SHAPED_RES = 2
local function shapedImage(key, w, h, radius, fn, exponent)
	exponent = exponent or 2
	key = "shaped:" .. key .. ":" .. w .. "x" .. h .. ":" .. radius .. ":" .. exponent
	local cached = squircleCache[key]
	if cached ~= nil then
		return cached or nil
	end
	local ok, result = pcall(function()
		local W, H = w * SHAPED_RES, h * SHAPED_RES
		local ext = math.min(radius * SQ_EXTENT * SHAPED_RES, W / 2, H / 2)
		local SS = 4
		local function inside(px, py)
			local dx = math.max(0, math.max(ext - px, px - (W - ext))) / ext
			local dy = math.max(0, math.max(ext - py, py - (H - ext))) / ext
			return dx ^ exponent + dy ^ exponent <= 1
		end
		local buf = buffer.create(W * H * 4)
		for y = 0, H - 1 do
			local nearY = y < ext or y >= H - ext
			for x = 0, W - 1 do
				local cov = 1
				if nearY and (x < ext or x >= W - ext) then
					local n = 0
					for sy = 0, SS - 1 do
						for sx = 0, SS - 1 do
							if inside(x + (sx + 0.5) / SS, y + (sy + 0.5) / SS) then
								n += 1
							end
						end
					end
					cov = n / (SS * SS)
				end
				local r, g, b, a = fn((x + 0.5) / W, (y + 0.5) / H)
				local i = (y * W + x) * 4
				buffer.writeu8(buf, i, math.floor(r * 255 + 0.5))
				buffer.writeu8(buf, i + 1, math.floor(g * 255 + 0.5))
				buffer.writeu8(buf, i + 2, math.floor(b * 255 + 0.5))
				buffer.writeu8(buf, i + 3, math.floor(a * cov * 255 + 0.5))
			end
		end
		local img = AssetService:CreateEditableImage({ Size = Vector2.new(W, H) })
		img:WritePixelsBuffer(Vector2.zero, Vector2.new(W, H), buf)
		return Content.fromObject(img)
	end)
	if not ok then
		squircleCache[key] = false
		return nil
	end
	squircleCache[key] = result
	return result
end

local function edgeLighting(edge, fade)
	create("UIGradient", {
		Rotation = 90,
		Transparency = NumberSequence.new(0, fade),
		Parent = edge,
	})
end

-- Gives `frame` a squircle background (its current BackgroundColor3 /
-- BackgroundTransparency and theme bindings move onto the fill image) and,
-- optionally, a squircle 1px stroke. "Inset" adds a soft inner highlight.
-- Returns the frame content should be parented to: when `frame` carries a
-- UIListLayout / UIPadding they move into an inner "Body" frame so they don't
-- lay out or pad the background images.
local function surface(frame, radius, withStroke)
	local inset = withStroke == "Inset"
	local fillData = Theme.Squircle and squircleImage(radius)
	if not fillData then
		corner(radius).Parent = frame
		if withStroke then
			local edge = stroke()
			edge.Parent = frame
			if inset then
				edgeLighting(edge, 0.35)
				pcall(function()
					local glow = create("UIShadow", {
						Inset = true,
						BlurRadius = UDim.new(0, 6),
						Offset = UDim2.fromOffset(0, 1),
						Theme = { Color = "Stroke", Transparency = "StrokeTransparency" },
						Parent = frame,
					})
					edgeLighting(glow, 0.35)
				end)
			end
		end
		return frame
	end
	local body = frame
	local layouts = {}
	for _, c in ipairs(frame:GetChildren()) do
		if c:IsA("UIListLayout") or c:IsA("UIPadding") or c:IsA("UIGridLayout") then
			table.insert(layouts, c)
		end
	end
	if #layouts > 0 then
		local auto = frame.AutomaticSize
		body = create("Frame", {
			Name = "Body",
			BackgroundTransparency = 1,
			Size = auto == Enum.AutomaticSize.Y and UDim2.fromScale(1, 0)
				or auto == Enum.AutomaticSize.X and UDim2.fromScale(0, 1)
				or auto == Enum.AutomaticSize.XY and UDim2.new()
				or UDim2.fromScale(1, 1),
			AutomaticSize = auto,
			ZIndex = 1,
			Parent = frame,
		})
		for _, c in ipairs(layouts) do
			c.Parent = body
		end
	end
	corner(math.floor(radius * 1.1 + 0.5)).Parent = frame
	local fill = sliceImage("SquircleFill", fillData, 0, frame)
	fill.ImageColor3 = frame.BackgroundColor3
	fill.ImageTransparency = frame.BackgroundTransparency
	local props = themed[frame]
	if props then
		local moved = {}
		if props.BackgroundColor3 then
			moved.ImageColor3 = props.BackgroundColor3
			props.BackgroundColor3 = nil
		end
		if props.BackgroundTransparency then
			moved.ImageTransparency = props.BackgroundTransparency
			props.BackgroundTransparency = nil
		end
		themed[fill] = moved
	end
	frame.BackgroundTransparency = 1
	if withStroke then
		local ringData = squircleImage(radius, 1, inset)
		if ringData then
			local ring = sliceImage("SquircleStroke", ringData, 0, frame)
			themed[ring] = { ImageColor3 = "Stroke", ImageTransparency = "StrokeTransparency" }
			ring.ImageColor3 = Theme.Stroke
			ring.ImageTransparency = Theme.StrokeTransparency
			if inset then
				edgeLighting(ring, 0.35)
			end
		else
			stroke().Parent = frame
		end
	end
	return body
end

local blurTokens = setmetatable({}, { __mode = "k" })
local revealTokens = setmetatable({}, { __mode = "k" })

-- UIBlur ignores GroupTransparency, so it can't fade along with its panel and
-- would hang around (full strength) while the panel fades out, or show up
-- before it fades in. Switch it off the moment a panel starts hiding, and on
-- once the panel is mostly opaque.
local function setBlur(frame, on, delay)
	local b = frame:FindFirstChildOfClass("UIBlur")
	if not b then
		return
	end
	local token = {}
	blurTokens[b] = token
	if not on then
		b.Enabled = false
		return
	end
	task.delay(delay or 0.08, function()
		if blurTokens[b] == token and frame.Visible then
			b.Enabled = Theme.Blur == true
		end
	end)
end

-- Tween a surface's background whether it is a squircle image or a plain frame.
local function tweenBg(frame, t, color, transparency)
	local fill = frame:FindFirstChild("SquircleFill")
	local p = {}
	if fill then
		p.ImageColor3, p.ImageTransparency = color, transparency
		return tween(fill, t, p)
	end
	p.BackgroundColor3, p.BackgroundTransparency = color, transparency
	return tween(frame, t, p)
end

-- Tween a surface's stroke (squircle ring or UIStroke).
local function tweenStroke(frame, t, color, transparency)
	local ring = frame:FindFirstChild("SquircleStroke")
	if ring then
		return tween(ring, t, { ImageColor3 = color, ImageTransparency = transparency })
	end
	local st = frame:FindFirstChildOfClass("UIStroke")
	if st then
		return tween(st, t, { Color = color, Transparency = transparency })
	end
end

-- Floating panels turn their blur on through setBlur as they fade in.
local function blur(frame, floating)
	local ok = Theme.Blur and pcall(function()
		create("UIBlur", {
			Theme = { Strength = floating and "PopupBlurStrength" or "BlurStrength" },
			Enabled = not floating,
			Parent = frame,
		})
		-- UIBlur renders nothing behind a fully transparent parent; squircle
		-- surfaces paint their fill as an image, so keep the frame at 0.99
		if frame.BackgroundTransparency >= 1 then
			frame.BackgroundTransparency = 0.99
		end
	end)
	if floating and not ok then
		-- Keep text behind menus from showing through on clients without blur.
		local fill = frame:FindFirstChild("SquircleFill")
		local target = fill or frame
		local prop = fill and "ImageTransparency" or "BackgroundTransparency"
		if themed[target] then
			themed[target][prop] = nil
		end
		target[prop] = 0.04
	end
end

-- Shadows on small controls: same as surfaceShadow, opacity scaled by
-- Theme.ControlShadowStrength so they stay a hint, not an outline.
local surfaceShadow
local function controlShadow(parent, color, transparency, radius, y, inset)
	local k = Theme.ControlShadowStrength or 1
	surfaceShadow(parent, color, 1 - (1 - transparency) * k, radius, y, inset)
end

function surfaceShadow(parent, color, transparency, radius, y, inset)
	pcall(function()
		create("UIShadow", {
			Color = color,
			Transparency = transparency,
			BlurRadius = UDim.new(0, radius),
			Offset = UDim2.fromOffset(0, y),
			Inset = inset == true,
			ShowBehindParent = false,
			Parent = parent,
		})
	end)
end

-- AutomaticCanvasSize ignores UIScale: under a scaled window it makes the
-- canvas Scale x too tall (scrollbars on short lists, empty space under
-- pages). For scaled windows, size the canvas manually from the content.
-- measure() returns on-screen px; extra is in layout units (e.g. padding).
local function scaledCanvas(scroller, k, measure, extra, signalSource, signalName)
	if not k or k == 1 then
		return
	end
	scroller.AutomaticCanvasSize = Enum.AutomaticSize.None
	local function update()
		scroller.CanvasSize = UDim2.fromOffset(0, measure() / k + (extra or 0))
	end
	signalSource:GetPropertyChangedSignal(signalName):Connect(update)
	task.defer(update)
end

--------------------------------------------------------------------------------
-- Built-in icons: Font Awesome Free vector paths, rasterized at runtime into one
-- EditableImage sheet (64 px sprites, drawn the first time each icon is used).
-- Without EditableImage they fall back to the uploaded assets/LumenIcons.png.
--------------------------------------------------------------------------------

-- Font Awesome Free 6.7.2 solid icons (https://fontawesome.com, CC BY 4.0).
-- { viewBox width, viewBox height, path, scale }
local FA_ICONS = {
	["chevron-down"] = { 512, 512, "M233.4 406.6c12.5 12.5 32.8 12.5 45.3 0l192-192c12.5-12.5 12.5-32.8 0-45.3s-32.8-12.5-45.3 0L256 338.7 86.6 169.4c-12.5-12.5-32.8-12.5-45.3 0s-12.5 32.8 0 45.3l192 192z", 1 },
	["chevron-up"] = { 512, 512, "M233.4 105.4c12.5-12.5 32.8-12.5 45.3 0l192 192c12.5 12.5 12.5 32.8 0 45.3s-32.8 12.5-45.3 0L256 173.3 86.6 342.6c-12.5 12.5-32.8 12.5-45.3 0s-12.5-32.8 0-45.3l192-192z", 1 },
	["chevron-left"] = { 320, 512, "M9.4 233.4c-12.5 12.5-12.5 32.8 0 45.3l192 192c12.5 12.5 32.8 12.5 45.3 0s12.5-32.8 0-45.3L77.3 256 246.6 86.6c12.5-12.5 12.5-32.8 0-45.3s-32.8-12.5-45.3 0l-192 192z", 1 },
	["chevron-right"] = { 320, 512, "M310.6 233.4c12.5 12.5 12.5 32.8 0 45.3l-192 192c-12.5 12.5-32.8 12.5-45.3 0s-12.5-32.8 0-45.3L242.7 256 73.4 86.6c-12.5-12.5-12.5-32.8 0-45.3s32.8-12.5 45.3 0l192 192z", 1 },
	["updown"] = { 320, 512, "M137.4 41.4c12.5-12.5 32.8-12.5 45.3 0l128 128c9.2 9.2 11.9 22.9 6.9 34.9s-16.6 19.8-29.6 19.8L32 224c-12.9 0-24.6-7.8-29.6-19.8s-2.2-25.7 6.9-34.9l128-128zm0 429.3l-128-128c-9.2-9.2-11.9-22.9-6.9-34.9s16.6-19.8 29.6-19.8l256 0c12.9 0 24.6 7.8 29.6 19.8s2.2 25.7-6.9 34.9l-128 128c-12.5 12.5-32.8 12.5-45.3 0z", 1 },
	["dots"] = { 448, 512, "M8 256a56 56 0 1 1 112 0A56 56 0 1 1 8 256zm160 0a56 56 0 1 1 112 0 56 56 0 1 1 -112 0zm216-56a56 56 0 1 1 0 112 56 56 0 1 1 0-112z", 1 },
	["check"] = { 448, 512, "M438.6 105.4c12.5 12.5 12.5 32.8 0 45.3l-256 256c-12.5 12.5-32.8 12.5-45.3 0l-128-128c-12.5-12.5-12.5-32.8 0-45.3s32.8-12.5 45.3 0L160 338.7 393.4 105.4c12.5-12.5 32.8-12.5 45.3 0z", 1 },
	["plus"] = { 448, 512, "M256 80c0-17.7-14.3-32-32-32s-32 14.3-32 32l0 144L48 224c-17.7 0-32 14.3-32 32s14.3 32 32 32l144 0 0 144c0 17.7 14.3 32 32 32s32-14.3 32-32l0-144 144 0c17.7 0 32-14.3 32-32s-14.3-32-32-32l-144 0 0-144z", 1 },
	["x"] = { 384, 512, "M342.6 150.6c12.5-12.5 12.5-32.8 0-45.3s-32.8-12.5-45.3 0L192 210.7 86.6 105.4c-12.5-12.5-32.8-12.5-45.3 0s-12.5 32.8 0 45.3L146.7 256 41.4 361.4c-12.5 12.5-12.5 32.8 0 45.3s32.8 12.5 45.3 0L192 301.3 297.4 406.6c12.5 12.5 32.8 12.5 45.3 0s12.5-32.8 0-45.3L237.3 256 342.6 150.6z", 1 },
	["search"] = { 512, 512, "M416 208c0 45.9-14.9 88.3-40 122.7L502.6 457.4c12.5 12.5 12.5 32.8 0 45.3s-32.8 12.5-45.3 0L330.7 376c-34.4 25.2-76.8 40-122.7 40C93.1 416 0 322.9 0 208S93.1 0 208 0S416 93.1 416 208zM208 352a144 144 0 1 0 0-288 144 144 0 1 0 0 288z", 1 },
	["grid"] = { 512, 512, "M448 96l0 128-160 0 0-128 160 0zm0 192l0 128-160 0 0-128 160 0zM224 224L64 224 64 96l160 0 0 128zM64 288l160 0 0 128L64 416l0-128zM64 32C28.7 32 0 60.7 0 96L0 416c0 35.3 28.7 64 64 64l384 0c35.3 0 64-28.7 64-64l0-320c0-35.3-28.7-64-64-64L64 32z", 1 },
	["dot"] = { 512, 512, "M256 512A256 256 0 1 0 256 0a256 256 0 1 0 0 512z", 0.42 },
	["bell"] = { 448, 512, "M224 0c-17.7 0-32 14.3-32 32l0 19.2C119 66 64 130.6 64 208l0 18.8c0 47-17.3 92.4-48.5 127.6l-7.4 8.3c-8.4 9.4-10.4 22.9-5.3 34.4S19.4 416 32 416l384 0c12.6 0 24-7.4 29.2-18.9s3.1-25-5.3-34.4l-7.4-8.3C401.3 319.2 384 273.9 384 226.8l0-18.8c0-77.4-55-142-128-156.8L256 32c0-17.7-14.3-32-32-32zm45.3 493.3c12-12 18.7-28.3 18.7-45.3l-64 0-64 0c0 17 6.7 33.3 18.7 45.3s28.3 18.7 45.3 18.7s33.3-6.7 45.3-18.7z", 1 },
	["keyboard"] = { 576, 512, "M64 64C28.7 64 0 92.7 0 128L0 384c0 35.3 28.7 64 64 64l448 0c35.3 0 64-28.7 64-64l0-256c0-35.3-28.7-64-64-64L64 64zm16 64l32 0c8.8 0 16 7.2 16 16l0 32c0 8.8-7.2 16-16 16l-32 0c-8.8 0-16-7.2-16-16l0-32c0-8.8 7.2-16 16-16zM64 240c0-8.8 7.2-16 16-16l32 0c8.8 0 16 7.2 16 16l0 32c0 8.8-7.2 16-16 16l-32 0c-8.8 0-16-7.2-16-16l0-32zm16 80l32 0c8.8 0 16 7.2 16 16l0 32c0 8.8-7.2 16-16 16l-32 0c-8.8 0-16-7.2-16-16l0-32c0-8.8 7.2-16 16-16zm80-176c0-8.8 7.2-16 16-16l32 0c8.8 0 16 7.2 16 16l0 32c0 8.8-7.2 16-16 16l-32 0c-8.8 0-16-7.2-16-16l0-32zm16 80l32 0c8.8 0 16 7.2 16 16l0 32c0 8.8-7.2 16-16 16l-32 0c-8.8 0-16-7.2-16-16l0-32c0-8.8 7.2-16 16-16zM160 336c0-8.8 7.2-16 16-16l224 0c8.8 0 16 7.2 16 16l0 32c0 8.8-7.2 16-16 16l-224 0c-8.8 0-16-7.2-16-16l0-32zM272 128l32 0c8.8 0 16 7.2 16 16l0 32c0 8.8-7.2 16-16 16l-32 0c-8.8 0-16-7.2-16-16l0-32c0-8.8 7.2-16 16-16zM256 240c0-8.8 7.2-16 16-16l32 0c8.8 0 16 7.2 16 16l0 32c0 8.8-7.2 16-16 16l-32 0c-8.8 0-16-7.2-16-16l0-32zM368 128l32 0c8.8 0 16 7.2 16 16l0 32c0 8.8-7.2 16-16 16l-32 0c-8.8 0-16-7.2-16-16l0-32c0-8.8 7.2-16 16-16zM352 240c0-8.8 7.2-16 16-16l32 0c8.8 0 16 7.2 16 16l0 32c0 8.8-7.2 16-16 16l-32 0c-8.8 0-16-7.2-16-16l0-32zM464 128l32 0c8.8 0 16 7.2 16 16l0 32c0 8.8-7.2 16-16 16l-32 0c-8.8 0-16-7.2-16-16l0-32c0-8.8 7.2-16 16-16zM448 240c0-8.8 7.2-16 16-16l32 0c8.8 0 16 7.2 16 16l0 32c0 8.8-7.2 16-16 16l-32 0c-8.8 0-16-7.2-16-16l0-32zm16 80l32 0c8.8 0 16 7.2 16 16l0 32c0 8.8-7.2 16-16 16l-32 0c-8.8 0-16-7.2-16-16l0-32c0-8.8 7.2-16 16-16z", 1 },
	["trash"] = { 448, 512, "M135.2 17.7C140.6 6.8 151.7 0 163.8 0L284.2 0c12.1 0 23.2 6.8 28.6 17.7L320 32l96 0c17.7 0 32 14.3 32 32s-14.3 32-32 32L32 96C14.3 96 0 81.7 0 64S14.3 32 32 32l96 0 7.2-14.3zM32 128l384 0 0 320c0 35.3-28.7 64-64 64L96 512c-35.3 0-64-28.7-64-64l0-320zm96 64c-8.8 0-16 7.2-16 16l0 224c0 8.8 7.2 16 16 16s16-7.2 16-16l0-224c0-8.8-7.2-16-16-16zm96 0c-8.8 0-16 7.2-16 16l0 224c0 8.8 7.2 16 16 16s16-7.2 16-16l0-224c0-8.8-7.2-16-16-16zm96 0c-8.8 0-16 7.2-16 16l0 224c0 8.8 7.2 16 16 16s16-7.2 16-16l0-224c0-8.8-7.2-16-16-16z", 1 },
	["reset"] = { 512, 512, "M48.5 224L40 224c-13.3 0-24-10.7-24-24L16 72c0-9.7 5.8-18.5 14.8-22.2s19.3-1.7 26.2 5.2L98.6 96.6c87.6-86.5 228.7-86.2 315.8 1c87.5 87.5 87.5 229.3 0 316.8s-229.3 87.5-316.8 0c-12.5-12.5-12.5-32.8 0-45.3s32.8-12.5 45.3 0c62.5 62.5 163.8 62.5 226.3 0s62.5-163.8 0-226.3c-62.2-62.2-162.7-62.5-225.3-1L185 183c6.9 6.9 8.9 17.2 5.2 26.2s-12.5 14.8-22.2 14.8L48.5 224z", 1 },
	["edit"] = { 512, 512, "M362.7 19.3L314.3 67.7 444.3 197.7l48.4-48.4c25-25 25-65.5 0-90.5L453.3 19.3c-25-25-65.5-25-90.5 0zm-71 71L58.6 323.5c-10.4 10.4-18 23.3-22.2 37.4L1 481.2C-1.5 489.7 .8 498.8 7 505s15.3 8.5 23.7 6.1l120.3-35.4c14.1-4.2 27-11.8 37.4-22.2L421.7 220.3 291.7 90.3z", 1 },
	["palette"] = { 512, 512, "M512 256c0 .9 0 1.8 0 2.7c-.4 36.5-33.6 61.3-70.1 61.3L344 320c-26.5 0-48 21.5-48 48c0 3.4 .4 6.7 1 9.9c2.1 10.2 6.5 20 10.8 29.9c6.1 13.8 12.1 27.5 12.1 42c0 31.8-21.6 60.7-53.4 62c-3.5 .1-7 .2-10.6 .2C114.6 512 0 397.4 0 256S114.6 0 256 0S512 114.6 512 256zM128 288a32 32 0 1 0 -64 0 32 32 0 1 0 64 0zm0-96a32 32 0 1 0 0-64 32 32 0 1 0 0 64zM288 96a32 32 0 1 0 -64 0 32 32 0 1 0 64 0zm96 96a32 32 0 1 0 0-64 32 32 0 1 0 0 64z", 1 },
	["gear"] = { 512, 512, "M495.9 166.6c3.2 8.7 .5 18.4-6.4 24.6l-43.3 39.4c1.1 8.3 1.7 16.8 1.7 25.4s-.6 17.1-1.7 25.4l43.3 39.4c6.9 6.2 9.6 15.9 6.4 24.6c-4.4 11.9-9.7 23.3-15.8 34.3l-4.7 8.1c-6.6 11-14 21.4-22.1 31.2c-5.9 7.2-15.7 9.6-24.5 6.8l-55.7-17.7c-13.4 10.3-28.2 18.9-44 25.4l-12.5 57.1c-2 9.1-9 16.3-18.2 17.8c-13.8 2.3-28 3.5-42.5 3.5s-28.7-1.2-42.5-3.5c-9.2-1.5-16.2-8.7-18.2-17.8l-12.5-57.1c-15.8-6.5-30.6-15.1-44-25.4L83.1 425.9c-8.8 2.8-18.6 .3-24.5-6.8c-8.1-9.8-15.5-20.2-22.1-31.2l-4.7-8.1c-6.1-11-11.4-22.4-15.8-34.3c-3.2-8.7-.5-18.4 6.4-24.6l43.3-39.4C64.6 273.1 64 264.6 64 256s.6-17.1 1.7-25.4L22.4 191.2c-6.9-6.2-9.6-15.9-6.4-24.6c4.4-11.9 9.7-23.3 15.8-34.3l4.7-8.1c6.6-11 14-21.4 22.1-31.2c5.9-7.2 15.7-9.6 24.5-6.8l55.7 17.7c13.4-10.3 28.2-18.9 44-25.4l12.5-57.1c2-9.1 9-16.3 18.2-17.8C227.3 1.2 241.5 0 256 0s28.7 1.2 42.5 3.5c9.2 1.5 16.2 8.7 18.2 17.8l12.5 57.1c15.8 6.5 30.6 15.1 44 25.4l55.7-17.7c8.8-2.8 18.6-.3 24.5 6.8c8.1 9.8 15.5 20.2 22.1 31.2l4.7 8.1c6.1 11 11.4 22.4 15.8 34.3zM256 336a80 80 0 1 0 0-160 80 80 0 1 0 0 160z", 1 },
	["eye"] = { 576, 512, "M288 32c-80.8 0-145.5 36.8-192.6 80.6C48.6 156 17.3 208 2.5 243.7c-3.3 7.9-3.3 16.7 0 24.6C17.3 304 48.6 356 95.4 399.4C142.5 443.2 207.2 480 288 480s145.5-36.8 192.6-80.6c46.8-43.5 78.1-95.4 93-131.1c3.3-7.9 3.3-16.7 0-24.6c-14.9-35.7-46.2-87.7-93-131.1C433.5 68.8 368.8 32 288 32zM144 256a144 144 0 1 1 288 0 144 144 0 1 1 -288 0zm144-64c0 35.3-28.7 64-64 64c-7.1 0-13.9-1.2-20.3-3.3c-5.5-1.8-11.9 1.6-11.7 7.4c.3 6.9 1.3 13.8 3.2 20.7c13.7 51.2 66.4 81.6 117.6 67.9s81.6-66.4 67.9-117.6c-11.1-41.5-47.8-69.4-88.6-71.1c-5.8-.2-9.2 6.1-7.4 11.7c2.1 6.4 3.3 13.2 3.3 20.3z", 1 },
	["save"] = { 448, 512, "M64 32C28.7 32 0 60.7 0 96L0 416c0 35.3 28.7 64 64 64l320 0c35.3 0 64-28.7 64-64l0-242.7c0-17-6.7-33.3-18.7-45.3L352 50.7C340 38.7 323.7 32 306.7 32L64 32zm0 96c0-17.7 14.3-32 32-32l192 0c17.7 0 32 14.3 32 32l0 64c0 17.7-14.3 32-32 32L96 224c-17.7 0-32-14.3-32-32l0-64zM224 288a64 64 0 1 1 0 128 64 64 0 1 1 0-128z", 1 },
	["star"] = { 576, 512, "M316.9 18C311.6 7 300.4 0 288.1 0s-23.4 7-28.8 18L195 150.3 51.4 171.5c-12 1.8-22 10.2-25.7 21.7s-.7 24.2 7.9 32.7L137.8 329 113.2 474.7c-2 12 3 24.2 12.9 31.3s23 8 33.8 2.3l128.3-68.5 128.3 68.5c10.8 5.7 23.9 4.9 33.8-2.3s14.9-19.3 12.9-31.3L438.5 329 542.7 225.9c8.6-8.5 11.7-21.2 7.9-32.7s-13.7-19.9-25.7-21.7L381.2 150.3 316.9 18z", 1 },
	["info"] = { 512, 512, "M256 512A256 256 0 1 0 256 0a256 256 0 1 0 0 512zM216 336l24 0 0-64-24 0c-13.3 0-24-10.7-24-24s10.7-24 24-24l48 0c13.3 0 24 10.7 24 24l0 88 8 0c13.3 0 24 10.7 24 24s-10.7 24-24 24l-80 0c-13.3 0-24-10.7-24-24s10.7-24 24-24zm40-208a32 32 0 1 1 0 64 32 32 0 1 1 0-64z", 1 },
	["copy"] = { 448, 512, "M208 0L332.1 0c12.7 0 24.9 5.1 33.9 14.1l67.9 67.9c9 9 14.1 21.2 14.1 33.9L448 336c0 26.5-21.5 48-48 48l-192 0c-26.5 0-48-21.5-48-48l0-288c0-26.5 21.5-48 48-48zM48 128l80 0 0 64-64 0 0 256 192 0 0-32 64 0 0 48c0 26.5-21.5 48-48 48L48 512c-26.5 0-48-21.5-48-48L0 176c0-26.5 21.5-48 48-48z", 1 },
}

local ICON_ORDER = {
	"chevron-down", "chevron-up", "chevron-left", "chevron-right", "updown",
	"dots", "check", "plus", "x", "search",
	"grid", "dot", "bell", "keyboard", "trash",
	"reset", "edit", "palette", "gear", "eye",
	"save", "star", "info", "copy",
}
local ICON_SPRITE, ICON_CELL, ICON_COLS = 64, 80, 6

-- legacy uploaded sheet (13 icons), used when EditableImage isn't available
local ICON_ATLAS = "rbxassetid://126708391077669"
local legacyOffsets = {
	["chevron-down"] = Vector2.new(8, 8),
	["chevron-up"] = Vector2.new(88, 8),
	["chevron-left"] = Vector2.new(168, 8),
	["chevron-right"] = Vector2.new(248, 8),
	["updown"] = Vector2.new(8, 88),
	["dots"] = Vector2.new(88, 88),
	["check"] = Vector2.new(168, 88),
	["plus"] = Vector2.new(248, 88),
	["x"] = Vector2.new(8, 168),
	["search"] = Vector2.new(88, 168),
	["grid"] = Vector2.new(168, 168),
	["dot"] = Vector2.new(248, 168),
	["bell"] = Vector2.new(8, 248),
}

-- SVG path -> closed polylines in viewBox units (M L H V C S Q T A Z, abs + rel)
local function parseSvgPath(d)
	local i, n = 1, #d
	local polys, poly = {}, nil
	local cx, cy, sx, sy = 0, 0, 0, 0
	local pcx, pcy -- previous control point (for S / T)
	local cmd, prevCmd
	local function skip()
		while i <= n do
			local ch = string.byte(d, i)
			if ch == 32 or ch == 44 or ch == 10 or ch == 13 or ch == 9 then
				i += 1
			else
				break
			end
		end
	end
	local function num()
		skip()
		local _, e = string.find(d, "^[+-]?%d*%.?%d*", i)
		local str = string.sub(d, i, e)
		i = e + 1
		local _, e2 = string.find(d, "^[eE][+-]?%d+", i)
		if e2 then
			str ..= string.sub(d, i, e2)
			i = e2 + 1
		end
		return tonumber(str) or 0
	end
	local function flag()
		skip()
		local ch = string.sub(d, i, i)
		i += 1
		return ch == "1"
	end
	local function lineTo(x, y)
		if not poly then
			poly = { cx, cy }
			table.insert(polys, poly)
		end
		table.insert(poly, x)
		table.insert(poly, y)
		cx, cy = x, y
	end
	local function cubic(x1, y1, x2, y2, x, y)
		local x0, y0 = cx, cy
		for k = 1, 10 do
			local t = k / 10
			local u = 1 - t
			lineTo(
				u * u * u * x0 + 3 * u * u * t * x1 + 3 * u * t * t * x2 + t * t * t * x,
				u * u * u * y0 + 3 * u * u * t * y1 + 3 * u * t * t * y2 + t * t * t * y
			)
		end
		pcx, pcy = x2, y2
	end
	local function quad(x1, y1, x, y)
		local x0, y0 = cx, cy
		for k = 1, 8 do
			local t = k / 8
			local u = 1 - t
			lineTo(u * u * x0 + 2 * u * t * x1 + t * t * x, u * u * y0 + 2 * u * t * y1 + t * t * y)
		end
		pcx, pcy = x1, y1
	end
	local function arc(rx, ry, phi, large, sweep, x, y)
		local x1, y1 = cx, cy
		if rx == 0 or ry == 0 then
			lineTo(x, y)
			return
		end
		rx, ry = math.abs(rx), math.abs(ry)
		local cp, sp = math.cos(math.rad(phi)), math.sin(math.rad(phi))
		local dx, dy = (x1 - x) / 2, (y1 - y) / 2
		local x1p, y1p = cp * dx + sp * dy, -sp * dx + cp * dy
		local lam = (x1p * x1p) / (rx * rx) + (y1p * y1p) / (ry * ry)
		if lam > 1 then
			rx, ry = rx * math.sqrt(lam), ry * math.sqrt(lam)
		end
		local num_ = rx * rx * ry * ry - rx * rx * y1p * y1p - ry * ry * x1p * x1p
		local den = rx * rx * y1p * y1p + ry * ry * x1p * x1p
		local coef = math.sqrt(math.max(0, num_ / den)) * ((large == sweep) and -1 or 1)
		local cxp, cyp = coef * rx * y1p / ry, -coef * ry * x1p / rx
		local ccx, ccy = cp * cxp - sp * cyp + (x1 + x) / 2, sp * cxp + cp * cyp + (y1 + y) / 2
		local function ang(ux, uy, vx, vy)
			local a = math.atan2(ux * vy - uy * vx, ux * vx + uy * vy)
			return a
		end
		local t1 = ang(1, 0, (x1p - cxp) / rx, (y1p - cyp) / ry)
		local dt = ang((x1p - cxp) / rx, (y1p - cyp) / ry, (-x1p - cxp) / rx, (-y1p - cyp) / ry)
		if not sweep and dt > 0 then
			dt -= 2 * math.pi
		elseif sweep and dt < 0 then
			dt += 2 * math.pi
		end
		local segs = math.max(4, math.ceil(math.abs(dt) / (math.pi / 16)))
		for k = 1, segs do
			local t = t1 + dt * k / segs
			local ex, ey = rx * math.cos(t), ry * math.sin(t)
			lineTo(cp * ex - sp * ey + ccx, sp * ex + cp * ey + ccy)
		end
	end
	while true do
		skip()
		if i > n then
			break
		end
		local ch = string.sub(d, i, i)
		if string.find(ch, "%a") then
			cmd = ch
			i += 1
		elseif cmd == "M" then
			cmd = "L"
		elseif cmd == "m" then
			cmd = "l"
		end
		local rel = cmd == string.lower(cmd)
		local C = string.upper(cmd)
		local ox, oy = rel and cx or 0, rel and cy or 0
		if C == "M" then
			local x, y = num() + ox, num() + oy
			poly = nil
			cx, cy, sx, sy = x, y, x, y
		elseif C == "L" then
			lineTo(num() + ox, num() + oy)
		elseif C == "H" then
			lineTo(num() + ox, cy)
		elseif C == "V" then
			lineTo(cx, num() + oy)
		elseif C == "C" then
			local x1, y1, x2, y2 = num() + ox, num() + oy, num() + ox, num() + oy
			cubic(x1, y1, x2, y2, num() + ox, num() + oy)
		elseif C == "S" then
			local x1, y1 = cx, cy
			if prevCmd == "C" or prevCmd == "S" then
				x1, y1 = 2 * cx - pcx, 2 * cy - pcy
			end
			local x2, y2 = num() + ox, num() + oy
			cubic(x1, y1, x2, y2, num() + ox, num() + oy)
		elseif C == "Q" then
			local x1, y1 = num() + ox, num() + oy
			quad(x1, y1, num() + ox, num() + oy)
		elseif C == "T" then
			local x1, y1 = cx, cy
			if prevCmd == "Q" or prevCmd == "T" then
				x1, y1 = 2 * cx - pcx, 2 * cy - pcy
			end
			quad(x1, y1, num() + ox, num() + oy)
		elseif C == "A" then
			local rx, ry, phi = num(), num(), num()
			local large, sweep = flag(), flag()
			arc(rx, ry, phi, large, sweep, num() + ox, num() + oy)
		elseif C == "Z" then
			if poly then
				lineTo(sx, sy)
			end
			poly = nil
			cx, cy = sx, sy
		else
			-- unknown command: skip a character
			i += 1
		end
		prevCmd = C
	end
	return polys
end

-- Nonzero fill of polylines into a size x size alpha buffer: 4 sub-scanlines per
-- row, exact horizontal coverage per pixel.
local function rasterizeIcon(def, size)
	local vw, vh, d, scale = def[1], def[2], def[3], def[4] or 1
	local s = size * 0.8 / 512 * scale
	local offX, offY = (size - vw * s) / 2, (size - vh * s) / 2
	local edges = {}
	for _, poly in ipairs(parseSvgPath(d)) do
		for k = 1, #poly - 3, 2 do
			local x0, y0 = poly[k] * s + offX, poly[k + 1] * s + offY
			local x1, y1 = poly[k + 2] * s + offX, poly[k + 3] * s + offY
			if y0 ~= y1 then
				if y0 < y1 then
					table.insert(edges, { x0, y0, x1, y1, 1 })
				else
					table.insert(edges, { x1, y1, x0, y0, -1 })
				end
			end
		end
	end
	local cov = table.create(size * size, 0)
	local SS = 4
	local xs, ds = {}, {}
	for sub = 0, size * SS - 1 do
		local yc = (sub + 0.5) / SS
		local row = math.floor(yc)
		local m = 0
		for _, e in ipairs(edges) do
			if yc >= e[2] and yc < e[4] then
				m += 1
				local x = e[1] + (yc - e[2]) * (e[3] - e[1]) / (e[4] - e[2])
				-- insertion sort by x
				local j = m
				while j > 1 and xs[j - 1] > x do
					xs[j], ds[j] = xs[j - 1], ds[j - 1]
					j -= 1
				end
				xs[j], ds[j] = x, e[5]
			end
		end
		local wind, spanStart = 0, 0
		for k = 1, m do
			local prev = wind
			wind += ds[k]
			if prev == 0 and wind ~= 0 then
				spanStart = xs[k]
			elseif prev ~= 0 and wind == 0 then
				local a, b = math.max(0, spanStart), math.min(size, xs[k])
				if b > a then
					local base = row * size
					for px = math.floor(a), math.min(size - 1, math.floor(b)) do
						local o = math.min(b, px + 1) - math.max(a, px)
						if o > 0 then
							cov[base + px + 1] = cov[base + px + 1] + o / SS
						end
					end
				end
			end
		end
	end
	local buf = buffer.create(size * size * 4)
	for k = 0, size * size - 1 do
		local a = math.min(1, cov[k + 1])
		buffer.writeu8(buf, k * 4, 255)
		buffer.writeu8(buf, k * 4 + 1, 255)
		buffer.writeu8(buf, k * 4 + 2, 255)
		buffer.writeu8(buf, k * 4 + 3, math.floor(a * 255 + 0.5))
	end
	return buf
end

local iconSheet -- { Image, Content, Slots = { name -> Vector2 }, Drawn = { name -> true } }
local iconSheetFailed = false
local function iconSlot(name)
	if iconSheetFailed or not FA_ICONS[name] then
		return nil
	end
	if not iconSheet then
		local ok, res = pcall(function()
			local count = #ICON_ORDER + 24 -- room for icons added with Lumen.AddIcon
			local rows = math.ceil(count / ICON_COLS)
			local img = AssetService:CreateEditableImage({ Size = Vector2.new(ICON_COLS * ICON_CELL, rows * ICON_CELL) })
			return { Image = img, Content = Content.fromObject(img), Slots = {}, Drawn = {}, Next = 0, Capacity = ICON_COLS * rows }
		end)
		if not ok then
			iconSheetFailed = true
			warn("[Lumen] vector icons unavailable, using the uploaded icon sheet: " .. tostring(res))
			return nil
		end
		iconSheet = res
	end
	local slot = iconSheet.Slots[name]
	if not slot then
		if iconSheet.Next >= iconSheet.Capacity then
			return nil
		end
		local k = iconSheet.Next
		iconSheet.Next += 1
		local gutter = (ICON_CELL - ICON_SPRITE) / 2
		slot = Vector2.new((k % ICON_COLS) * ICON_CELL + gutter, math.floor(k / ICON_COLS) * ICON_CELL + gutter)
		iconSheet.Slots[name] = slot
	end
	if not iconSheet.Drawn[name] then
		local ok, err = pcall(function()
			local buf = rasterizeIcon(FA_ICONS[name], ICON_SPRITE)
			iconSheet.Image:WritePixelsBuffer(slot, Vector2.new(ICON_SPRITE, ICON_SPRITE), buf)
		end)
		if not ok then
			warn("[Lumen] icon '" .. name .. "' failed to draw: " .. tostring(err))
			return nil
		end
		iconSheet.Drawn[name] = true
	end
	return slot
end

-- Register a vector icon (SVG path in a viewBox; 512 units = full icon height).
function Lumen.AddIcon(name, viewBoxWidth, viewBoxHeight, path, scale)
	FA_ICONS[name] = { viewBoxWidth, viewBoxHeight, path, scale or 1 }
	if iconSheet then
		iconSheet.Drawn[name] = nil
	end
end

local function isAsset(v)
	return type(v) == "number"
		or (type(v) == "string" and (v:find("^rbxasset") or v:find("^http") or v:find("^rbxthumb")))
end

local function Icon(name, size, color, parent)
	local custom = isAsset(name)
	local props = {
		Name = "Icon",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(size, size),
		ImageColor3 = color,
		ScaleType = Enum.ScaleType.Fit,
		Parent = parent,
	}
	if custom then
		props.Image = type(name) == "number" and "rbxassetid://" .. name or name
	else
		local slot = iconSlot(name) or iconSlot("dot")
		if slot then
			props.ImageContent = iconSheet.Content
			props.ImageRectOffset = slot
			props.ImageRectSize = Vector2.new(ICON_SPRITE, ICON_SPRITE)
		else
			props.Image = ICON_ATLAS
			props.ImageRectOffset = legacyOffsets[name] or legacyOffsets.dot
			props.ImageRectSize = Vector2.new(64, 64)
		end
	end
	return create("ImageLabel", props)
end

local function paintIcon(icon, color, t)
	tween(icon, t or 0.15, { ImageColor3 = color })
end

local function fadeIcon(icon, transparency, t)
	tween(icon, t or 0.15, { ImageTransparency = transparency })
end

Lumen.Icon = Icon

--------------------------------------------------------------------------------
-- Element base
--------------------------------------------------------------------------------

local Element = {}
Element.__index = Element

function Element.new(container, kind, o)
	return setmetatable({
		Kind = kind,
		Options = o,
		Container = container,
		Window = container.Window,
		Flag = o.Flag,
		Callback = o.Callback,
		_changed = {},
	}, Element)
end

function Element:_fire(v, ...)
	if self.Flag then
		Lumen.Flags[self.Flag] = v
	end
	for _, f in ipairs(self._changed) do
		safeCall(f, v, ...)
	end
	safeCall(self.Callback, v, ...)
end

function Element:_register()
	if self.Flag then
		Lumen.Flags[self.Flag] = self.Value
		Lumen.Options[self.Flag] = self
	end
end

function Element:Get()
	return self.Value
end

-- Buttons: change the custom fill / text colour at runtime (nil restores the style's).
function Element:SetColor(color, textColor)
	if not self._colorOpts then
		return self
	end
	self._colorOpts.Color, self._colorOpts.TextColor = color, textColor
	self._render(0.18)
	return self
end

function Element:OnChanged(fn)
	table.insert(self._changed, fn)
	return self
end

-- Animated hide / show for anything inside a list layout (rows, sections): the
-- object rides in a clipping CanvasGroup "slot" that fades while its height
-- closes (or opens), so whatever is below slides up to fill the gap instead of
-- jumping. Only the slot's height animates; the content itself never resizes.
local collapseSlots = setmetatable({}, { __mode = "k" })
local COLLAPSE_TIME = 0.24
local function setShown(gui, show, window, instant)
	local parent = gui.Parent
	local slot = collapseSlots[gui]
	local layoutParent = slot and slot.Parent or parent
	local animated = not instant
		and layoutParent
		and (layoutParent:FindFirstChildOfClass("UIListLayout") or layoutParent:FindFirstChildOfClass("UIGridLayout"))
		and layoutParent:IsDescendantOf(game)
	if not animated then
		if slot then
			collapseSlots[gui] = nil
			gui.Parent = slot.Parent
			slot:Destroy()
		end
		gui.Visible = show
		return
	end
	if not slot and gui.Visible == show then
		return
	end
	local k = (window and window.Scale) or 1
	if not slot then
		slot = create("CanvasGroup", {
			Name = gui.Name,
			BackgroundTransparency = 1,
			Size = UDim2.new(gui.Size.X.Scale, gui.Size.X.Offset, 0, show and 0 or gui.AbsoluteSize.Y / k),
			LayoutOrder = gui.LayoutOrder,
			GroupTransparency = show and 1 or 0,
			Parent = layoutParent,
		})
		slot:SetAttribute("LumenCollapseSlot", true)
		collapseSlots[gui] = slot
		gui.Parent = slot
	end
	gui.Visible = true
	local token = {}
	slot:SetAttribute("Token", tostring(token))
	task.spawn(function()
		local target = 0
		if show then
			if gui.AutomaticSize == Enum.AutomaticSize.None and gui.Size.Y.Scale == 0 then
				target = gui.Size.Y.Offset
			else
				RunService.Heartbeat:Wait() -- automatic sizes settle a frame later
				target = gui.AbsoluteSize.Y / k
			end
		end
		if slot:GetAttribute("Token") ~= tostring(token) then
			return
		end
		tween(slot, COLLAPSE_TIME, {
			Size = UDim2.new(slot.Size.X.Scale, slot.Size.X.Offset, 0, target),
			GroupTransparency = show and 0 or 1,
		}, Enum.EasingStyle.Quint)
		task.wait(COLLAPSE_TIME)
		if collapseSlots[gui] ~= slot or slot:GetAttribute("Token") ~= tostring(token) then
			return
		end
		collapseSlots[gui] = nil
		gui.Parent = slot.Parent
		gui.Visible = show
		slot:Destroy()
	end)
end
Lumen._setShown = setShown

-- SetVisible(false) / Hide() fade the row out and close its space; pass
-- instant = true to skip the animation.
function Element:SetVisible(visible, instant)
	visible = visible ~= false
	self.Hidden = not visible
	local row = self.Row
	if row and self.Button and row.Name == "Buttons" then
		-- one button of a shared AddButtons row: only that button
		self.Button.Visible = visible
		return self
	end
	if not row then
		local own = self.Pill or self.Swatch
		if own then
			own.Visible = visible
		end
		return self
	end
	row:SetAttribute("Hidden", not visible)
	setShown(row, visible, self.Window, instant)
	return self
end

function Element:Hide(instant)
	return self:SetVisible(false, instant)
end

function Element:Show(instant)
	return self:SetVisible(true, instant)
end

function Element:SetText(text)
	if self.Label then
		self.Label.Text = text
	end
end

function Element:Destroy()
	if self.Row then
		self.Row:Destroy()
	end
	if self.Flag and Lumen.Options[self.Flag] == self then
		Lumen.Options[self.Flag] = nil
	end
end

--------------------------------------------------------------------------------
-- Container (sections, popovers)
--------------------------------------------------------------------------------

local Container = {}
Container.__index = Container

function Container.new(window, frame, tab, holder)
	return setmetatable({
		Window = window,
		Frame = frame,
		Tab = tab,
		Holder = holder,
		_count = 0,
	}, Container)
end

-- Builds a standard row: [icon] label ............ [controls]
function Container:_row(o, height, clickable)
	self._count += 1
	local rh = self.RowHeight or Theme.RowHeight
	local h = height or rh
	local row = create("Frame", {
		Name = o.Name or "Row",
		Size = UDim2.new(1, 0, 0, h),
		BackgroundColor3 = WHITE,
		BackgroundTransparency = 1,
		LayoutOrder = self._count,
		Parent = self.Frame,
	})
	surface(row, 9)

	if Theme.Dividers and self._count > 1 then
		create("Frame", {
			Name = "Divider",
			Position = UDim2.fromOffset(10, 0),
			Size = UDim2.new(1, -20, 0, 1),
			BorderSizePixel = 0,
			Theme = { BackgroundColor3 = "Divider", BackgroundTransparency = "DividerTransparency" },
			Parent = row,
		})
	end

	local hit
	if clickable then
		hit = create("TextButton", {
			Name = "Hit",
			Text = "",
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 1,
			Parent = row,
		})
	end

	local x = 12
	if o.Icon then
		local ic = Icon(o.Icon, 15, Theme.SubText, row)
		ic.AnchorPoint = Vector2.new(0, 0.5)
		ic.Position = UDim2.new(0, 12, 0, math.min(h, rh) / 2)
		ic.ZIndex = 2
		x = 36
	end

	local label
	if o.Name then
		label = txt({
			Name = "Label",
			Text = o.Name,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Position = UDim2.fromOffset(x, 0),
			Size = UDim2.new(1, -x - 12, 0, math.min(h, rh)),
			ZIndex = 2,
			Parent = row,
		})
		if o.Description then
			label.Size = UDim2.new(1, -x - 12, 0, 22)
			label.Position = UDim2.fromOffset(x, 5)
			txt({
				Name = "Description",
				Text = o.Description,
				TextSize = 11,
				Theme = { TextColor3 = "SubText" },
				TextXAlignment = Enum.TextXAlignment.Left,
				TextTruncate = Enum.TextTruncate.AtEnd,
				Position = UDim2.fromOffset(x, 23),
				Size = UDim2.new(1, -x - 12, 0, 14),
				ZIndex = 2,
				Parent = row,
			})
		end
	end

	local controls = create("Frame", {
		Name = "Controls",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -10, 0, math.min(h, o.Description and 46 or rh) / 2),
		Size = UDim2.fromOffset(0, 26),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		ZIndex = 3,
		Parent = row,
	}, { list(Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center) })

	onHoverEnter(row, function()
		tweenBg(row, 0.15, nil, 0.975)
	end)
	onHoverLeave(row, function()
		tweenBg(row, 0.2, nil, 1)
	end)

	if o.Tooltip then
		self.Window:_tooltip(row, o.Tooltip)
	end

	if self.Tab then
		table.insert(self.Tab._rows, { Row = row, Text = string.lower((o.Name or "") .. " " .. (o.Search or "")), Holder = self.Holder })
	end

	-- Keep the label clear of the controls.
	if label then
		local k = self.Window.Scale or 1
		local function fit()
			-- AbsoluteSize is on-screen px (includes UIScale); sizes are layout units.
			-- Never negative: a label with negative width spills out to the left.
			local rw, cw = row.AbsoluteSize.X / k, controls.AbsoluteSize.X / k
			if rw <= 0 then
				return
			end
			label.Size = UDim2.new(0, math.max(0, rw - x - 18 - cw), 0, label.Size.Y.Offset)
		end
		controls:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
		row:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
		task.defer(fit)
	end

	return row, label, controls, hit
end

--------------------------------------------------------------------------------
-- Toggle (switch)
--------------------------------------------------------------------------------

local attachBindMenu -- defined after the keybind section (needs Container rows + key helpers)

function Container:AddToggle(o)
	o = o or {}
	local el = Element.new(self, "Toggle", o)
	local row, label, controls, hit = self:_row(o, o.Description and 46 or nil, true)
	el.Row, el.Label, el.Controls = row, label, controls

	local tsz = o.TrackSize or Vector2.new(34, 20)
	local knobSize = math.max(1, math.min(16, tsz.Y - 4))
	local ksz = o.KnobSize or Vector2.new(knobSize, knobSize)
	local pad = (tsz.Y - ksz.Y) / 2
	local stretch = o.Stretch or 0 -- opt-in: >0 widens the knob while pressed

	local track = create("TextButton", {
		Name = "Switch",
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.fromOffset(tsz.X, tsz.Y),
		BackgroundColor3 = Theme.ToggleOff,
		LayoutOrder = 10,
		Parent = controls,
	}, { corner(o.TrackCorner or "full") })
	local knob = create("Frame", {
		Name = "Knob",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, pad, 0.5, 0),
		Size = UDim2.fromOffset(ksz.X, ksz.Y),
		BackgroundColor3 = Theme.KnobOff,
		Parent = track,
	}, { corner(o.KnobCorner or "full") })
	controlShadow(track, BLACK, 0.8, 4, 1, true)
	controlShadow(track, WHITE, 0.95, 2, -1, true)
	controlShadow(knob, BLACK, 0.76, 4, 1)

	local pressed = false
	local function render(instant)
		local on = el.Value
		local kw = ksz.X + (pressed and stretch or 0)
		local t = instant and 0 or 0.25
		tween(track, t, { BackgroundColor3 = on and Theme.Accent or Theme.ToggleOff })
		tween(knob, t, {
			Position = UDim2.new(0, on and (tsz.X - kw - pad) or pad, 0.5, 0),
			Size = UDim2.fromOffset(kw, ksz.Y),
			BackgroundColor3 = on and Theme.Knob or Theme.KnobOff,
		})
	end
	table.insert(refreshers, function()
		render(true)
	end)

	function el:Set(v, silent)
		v = not not v
		local changed = v ~= self.Value
		self.Value = v
		render()
		if changed and not silent then
			self:_fire(v)
		end
	end

	local function down()
		pressed = true
		render()
	end
	local function up()
		if pressed then
			pressed = false
			render()
		end
	end
	track.MouseButton1Down:Connect(down)
	hit.MouseButton1Down:Connect(down)
	track.MouseButton1Up:Connect(up)
	hit.MouseButton1Up:Connect(up)
	track.MouseLeave:Connect(up)
	hit.MouseLeave:Connect(up)
	track.Activated:Connect(function()
		pressed = false
		el:Set(not el.Value)
	end)
	hit.Activated:Connect(function()
		pressed = false
		el:Set(not el.Value)
	end)

	el.Value = o.Default == true
	render(true)
	if o.Binds ~= false then
		attachBindMenu(self, el, { hit, track })
	end
	el:_register()
	return el
end

--------------------------------------------------------------------------------
-- Settings popover ("...")
--------------------------------------------------------------------------------

local function makePopover(window, o)
	local frame = create("CanvasGroup", {
		Name = "Popover",
		Size = UDim2.fromOffset(o.Width or 250, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Theme = { BackgroundColor3 = "Popup", BackgroundTransparency = "PopupTransparency" },
		Visible = false,
		Parent = window.Overlay,
	}, { padding(5, 5, 5, 5) })
	local inner = surface(frame, 14, true)
	blur(frame, true)
	local body = create("Frame", {
		Name = "Items",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = inner,
	}, { list(Enum.FillDirection.Vertical, 0) })
	if o.Title then
		txt({
			Name = "Title",
			Text = string.upper(o.Title),
			TextSize = 11,
			FontFace = F(W.SemiBold),
			Theme = { TextColor3 = "Muted" },
			TextXAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, 0, 0, 24),
			LayoutOrder = -1,
			Parent = body,
		}).Parent = body
		create("UIPadding", { PaddingLeft = UDim.new(0, 10), Parent = body.Title })
	end
	return frame, body
end

local function addDotsButton(window, controls, o, onClick)
	local btn = create("TextButton", {
		Name = "Settings",
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.fromOffset(22, 20),
		BackgroundColor3 = WHITE,
		BackgroundTransparency = 1,
		LayoutOrder = o.LayoutOrder or 2,
		Parent = controls,
	})
	-- backgroundless at rest; a squircle backdrop fades in on hover
	surface(btn, 6)
	local icon = Icon("dots", 16, Theme.SubText, btn)
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.fromScale(0.5, 0.5)
	icon.ZIndex = 2
	local active = false
	local st
	local function render()
		local hover, press = st and st.hover, st and st.press
		if active then
			tweenBg(btn, 0.15, Theme.Accent, press and 0.65 or (hover and 0.72 or 0.8))
			paintIcon(icon, accentText())
		else
			tweenBg(btn, press and 0.06 or 0.15, WHITE, press and 0.86 or (hover and 0.91 or 1))
			paintIcon(icon, hover and Theme.Text or Theme.SubText)
		end
	end
	st = buttonStates(btn, render)
	btn.Activated:Connect(onClick)
	window:_tooltip(btn, o.Tooltip or "Settings")
	return btn, function(v)
		active = v
		render()
	end
end

function Element:AddSettings(o)
	o = o or {}
	local window = self.Window
	local frame, body = makePopover(window, { Width = o.Width, Title = o.Title or self.Options.Name })
	local setActive
	local btn
	btn, setActive = addDotsButton(window, self.Controls, o, function()
		local idx = window:_popupIndexOf(frame)
		if idx then
			window:_closePopupAt(idx)
		else
			setActive(true)
			window:_openPopup(frame, btn, "side", function()
				setActive(false)
			end)
		end
	end)
	return Container.new(window, body, nil, nil)
end

--------------------------------------------------------------------------------
-- Slider
--------------------------------------------------------------------------------

function Container:AddSlider(o)
	o = o or {}
	local el = Element.new(self, "Slider", o)
	local min, max = o.Min or 0, o.Max or 100
	local step = o.Increment or o.Step or 1
	local decimals = o.Decimals or decimalsOf(step)
	local suffix = o.Suffix or ""
	local stacked = (o.Layout or "Stacked") == "Stacked"
	local thumb = o.ThumbSize or Vector2.new(12, 12)
	local trackH = o.TrackHeight or 4

	local row, label, controls = self:_row(o, stacked and (o.Description and 66 or 54) or nil)
	el.Row, el.Label, el.Controls = row, label, controls

	-- the squircle background lives on a wrapper: a TextBox's own text would
	-- render underneath its child images
	local valueFrame = create("Frame", {
		Name = "ValueBox",
		Theme = { BackgroundColor3 = "Control" },
		BackgroundTransparency = stacked and 1 or 0,
		Size = UDim2.fromOffset(stacked and 60 or 44, 20),
		AutomaticSize = stacked and Enum.AutomaticSize.X or Enum.AutomaticSize.None,
		LayoutOrder = 20,
		Parent = controls,
	})
	surface(valueFrame, 7, not stacked and "Inset")
	local valueBox = create("TextBox", {
		Name = "Value",
		Text = "",
		ClearTextOnFocus = false,
		FontFace = F(W.Medium),
		TextSize = 12,
		Theme = { TextColor3 = stacked and "SubText" or "Text" },
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(stacked and 0 or 1, 1),
		AutomaticSize = stacked and Enum.AutomaticSize.X or Enum.AutomaticSize.None,
		TextXAlignment = stacked and Enum.TextXAlignment.Right or Enum.TextXAlignment.Center,
		ZIndex = 2,
		Parent = valueFrame,
	})
	if stacked then
		valueBox.Size = UDim2.new(0, 60, 1, 0)
	end

	local trackHolder = create("Frame", {
		Name = "TrackHolder",
		BackgroundTransparency = 1,
		Size = stacked and UDim2.new(1, -24, 0, math.max(thumb.Y, trackH) + 10)
			or UDim2.fromOffset(o.Width or 110, math.max(thumb.Y, trackH) + 10),
		Position = stacked and UDim2.new(0, 12, 0, (o.Description and 42 or 30)) or UDim2.new(),
		LayoutOrder = 10,
		Parent = stacked and row or controls,
		ZIndex = 3,
	})
	local track = create("Frame", {
		Name = "Track",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, thumb.X / 2, 0.5, 0),
		Size = UDim2.new(1, -thumb.X, 0, trackH),
		Theme = { BackgroundColor3 = "ToggleOff" },
		Parent = trackHolder,
	}, { corner("full") })
	local fill = create("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(0, 1),
		Theme = { BackgroundColor3 = "Accent" },
		Parent = track,
	}, { corner("full") })
	local knob = create("Frame", {
		Name = "Thumb",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.fromOffset(thumb.X, thumb.Y),
		Theme = { BackgroundColor3 = "Knob" },
		Parent = track,
	}, { corner(o.ThumbCorner or "full"), stroke(0.75, BLACK, 1) })
	local hit = create("TextButton", {
		Name = "Hit",
		Text = "",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 4,
		Parent = trackHolder,
	})

	local function fmt(v)
		local s = decimals > 0 and string.format("%." .. decimals .. "f", v) or tostring(math.floor(v + 0.5))
		return s .. suffix
	end
	if not stacked then
		-- inline value box: wide enough for the longest value ("5000 studs")
		local longest = math.max(textWidth(fmt(max), 12, W.Medium), textWidth(fmt(min), 12, W.Medium))
		valueFrame.Size = UDim2.fromOffset(math.max(44, math.ceil(longest) + 14), 20)
	end

	local function render(t)
		local pct = (max == min) and 0 or (el.Value - min) / (max - min)
		tween(fill, t or 0.12, { Size = UDim2.fromScale(pct, 1) })
		tween(knob, t or 0.12, { Position = UDim2.fromScale(pct, 0.5) })
		if not valueBox:IsFocused() then
			valueBox.Text = fmt(el.Value)
		end
	end

	function el:Set(v, silent)
		v = math.clamp(round(tonumber(v) or min, step), min, max)
		v = tonumber(string.format("%." .. decimals .. "f", v))
		local changed = v ~= self.Value
		self.Value = v
		render()
		if changed and not silent then
			self:_fire(v)
		end
	end

	local dragging, hovering = false, false
	local function setFromPointer(p)
		local a, s = track.AbsolutePosition, track.AbsoluteSize
		local pct = math.clamp((p.X - a.X) / math.max(s.X, 1), 0, 1)
		el:Set(min + (max - min) * pct)
	end
	-- accent glow: a blurred UIShadow behind the thumb whose edge fades out
	-- (only its transparency animates; nothing changes size)
	local glow, glowProp
	pcall(function()
		glow = create("UIShadow", {
			Name = "Glow",
			Theme = { Color = "Accent" },
			Transparency = 1,
			BlurRadius = UDim.new(0, 10),
			Spread = UDim2.fromOffset(2, 2),
			Offset = UDim2.new(),
			ShowBehindParent = false,
			Parent = knob,
		})
		glowProp = "Transparency"
	end)
	if not glow then
		glow = create("Frame", {
			Name = "Halo",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.new(1, 8, 1, 8),
			Theme = { BackgroundColor3 = "Accent" },
			BackgroundTransparency = 1,
			ZIndex = 0,
			Parent = knob,
		}, { corner(o.ThumbCorner or "full") })
		glowProp = "BackgroundTransparency"
	end
	local function knobState()
		-- faint halo: barely there on hover, a touch more while dragging
		tween(glow, 0.25, { [glowProp] = (dragging and 0.45) or (hovering and 0.62) or 1 })
	end
	onHoverEnter(hit, function()
		hovering = true
		knobState()
	end)
	onHoverLeave(hit, function()
		hovering = false
		knobState()
	end)
	hit.InputBegan:Connect(function(input)
		if isPress(input) then
			dragging = true
			knobState()
			setFromPointer(pointer(input))
		end
	end)
	self.Window:_conn(UserInputService.InputChanged:Connect(function(input)
		if dragging and isMove(input) then
			setFromPointer(pointer(input))
		end
	end))
	self.Window:_conn(UserInputService.InputEnded:Connect(function(input)
		if dragging and isPress(input) then
			dragging = false
			knobState()
		end
	end))

	valueBox.Focused:Connect(function()
		valueBox.Text = tostring(el.Value)
	end)
	valueBox.FocusLost:Connect(function()
		local n = tonumber((valueBox.Text:gsub("[^%d%.%-]", "")))
		if n then
			el:Set(n)
		end
		valueBox.Text = fmt(el.Value)
	end)

	el.Value = math.clamp(o.Default or min, min, max)
	render(0)
	if o.Binds ~= false then
		attachBindMenu(self, el, { row, hit })
	end
	el:_register()
	return el
end

--------------------------------------------------------------------------------
-- Dropdown (Apple-style popup)
--------------------------------------------------------------------------------

local ITEM_H = 28

local function optText(opt)
	if type(opt) == "table" then
		return tostring(opt.Text or opt.Name or opt[1])
	end
	return tostring(opt)
end
local function optIcon(opt)
	return type(opt) == "table" and opt.Icon or nil
end

function Container:AddDropdown(o)
	o = o or {}
	local el = Element.new(self, "Dropdown", o)
	local window = self.Window
	local multi = o.Multi == true
	local options = o.Options or o.Values or {}
	local width = o.Width or 140

	local row, label, controls = self:_row(o, o.Description and 46 or nil)
	el.Row, el.Label, el.Controls = row, label, controls

	local control = create("TextButton", {
		Name = "Dropdown",
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.fromOffset(width, 26),
		Theme = { BackgroundColor3 = "Control" },
		LayoutOrder = 10,
		Parent = controls,
	})
	surface(control, 8, "Inset")
	local valueLabel = txt({
		Name = "Value",
		Text = "",
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(10, 0),
		Size = UDim2.new(1, -30, 1, 0),
		ClipsDescendants = true,
		Parent = control,
	})
	create("UIGradient", { -- fade long values out instead of hard-cutting them
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.82, 0),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Parent = valueLabel,
	})
	local glyph = Icon(o.Chevron and "chevron-down" or "updown", 12, Theme.SubText, control)
	glyph.AnchorPoint = Vector2.new(1, 0.5)
	glyph.Position = UDim2.new(1, -9, 0.5, 0)
	local glyphUp -- Chevron mode crossfades down -> up (children don't inherit Rotation)
	if o.Chevron then
		glyphUp = Icon("chevron-up", 12, Theme.SubText, control)
		glyphUp.AnchorPoint = Vector2.new(1, 0.5)
		glyphUp.Position = UDim2.new(1, -9, 0.5, 0)
		fadeIcon(glyphUp, 1, 0)
	end
	local function flipGlyph(open)
		if glyphUp then
			fadeIcon(glyph, open and 1 or 0, 0.15)
			fadeIcon(glyphUp, open and 0 or 1, 0.15)
		end
	end

	onHoverEnter(control, function()
		tweenBg(control, 0.15, Theme.ControlHover)
		paintIcon(glyph, Theme.Text)
		if glyphUp then
			paintIcon(glyphUp, Theme.Text)
		end
	end)
	onHoverLeave(control, function()
		tweenBg(control, 0.2, Theme.Control)
		paintIcon(glyph, Theme.SubText)
		if glyphUp then
			paintIcon(glyphUp, Theme.SubText)
		end
	end)

	-- Popup
	local popup = create("CanvasGroup", {
		Name = "DropdownPopup",
		Theme = { BackgroundColor3 = "Popup", BackgroundTransparency = "PopupTransparency" },
		Size = UDim2.fromOffset(width, 0),
		Visible = false,
		Parent = window.Overlay,
	}, { padding(5, 5, 5, 5) })
	local popupBody = surface(popup, 12, "Inset")
	controlShadow(popup, BLACK, 0.76, 6, -1, true)
	blur(popup, true)
	local scroller = create("ScrollingFrame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 2,
		ScrollBarImageColor3 = WHITE,
		ScrollBarImageTransparency = 0.8,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		Parent = popupBody,
	}, { list(Enum.FillDirection.Vertical, 0) })

	local items = {}

	local function isSelected(opt)
		local t = optText(opt)
		if multi then
			return el.Value[t] == true
		end
		return el.Value ~= nil and optText(el.Value) == t
	end

	local function display()
		if multi then
			local parts = {}
			for _, opt in ipairs(options) do
				if el.Value[optText(opt)] then
					table.insert(parts, optText(opt))
				end
			end
			valueLabel.Text = #parts > 0 and table.concat(parts, ", ") or (o.Placeholder or "None")
			valueLabel.TextColor3 = #parts > 0 and Theme.Text or Theme.SubText
		else
			valueLabel.Text = el.Value ~= nil and optText(el.Value) or (o.Placeholder or "Select")
			valueLabel.TextColor3 = el.Value ~= nil and Theme.Text or Theme.SubText
		end
	end

	local function renderItem(it, hovered)
		local sel = isSelected(it.Option)
		it.Check.Visible = sel
		tweenBg(it.Button, 0.12, Theme.Accent, hovered and 0 or 1)
		tween(it.Text, 0.12, { TextColor3 = hovered and WHITE or Theme.Text })
		paintIcon(it.Check, hovered and WHITE or (multi and accentText() or Theme.Text), 0.12)
		if it.Icon then
			paintIcon(it.Icon, hovered and WHITE or Theme.SubText, 0.12)
		end
	end

	local function popupWidth()
		local w = width
		for _, opt in ipairs(options) do
			w = math.max(w, textWidth(optText(opt), 12, W.Regular) + (optIcon(opt) and 64 or 44))
		end
		return math.min(w, o.MaxPopupWidth or 320)
	end

	local function build()
		for _, it in ipairs(items) do
			it.Button:Destroy()
		end
		table.clear(items)
		for i, opt in ipairs(options) do
			local b = create("TextButton", {
				Name = optText(opt),
				Text = "",
				AutoButtonColor = false,
				Size = UDim2.new(1, 0, 0, ITEM_H),
				Theme = { BackgroundColor3 = "Accent" },
				BackgroundTransparency = 1,
				LayoutOrder = i,
				Parent = scroller,
			})
			surface(b, 7)
			local check = Icon("check", 11, Theme.Text, b)
			check.AnchorPoint = Vector2.new(0, 0.5)
			check.Position = UDim2.new(0, 9, 0.5, 0)
			local x = 27
			local ic
			if optIcon(opt) then
				ic = Icon(optIcon(opt), 14, Theme.SubText, b)
				ic.AnchorPoint = Vector2.new(0, 0.5)
				ic.Position = UDim2.new(0, 27, 0.5, 0)
				x = 48
			end
			local t = txt({
				Text = optText(opt),
				TextSize = 12,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextTruncate = Enum.TextTruncate.AtEnd,
				Position = UDim2.fromOffset(x, 0),
				Size = UDim2.new(1, -x - 8, 1, 0),
				Parent = b,
			})
			local it = { Button = b, Check = check, Text = t, Icon = ic, Option = opt }
			table.insert(items, it)
			onHoverEnter(b, function()
				renderItem(it, true)
			end)
			onHoverLeave(b, function()
				renderItem(it, false)
			end)
			b.Activated:Connect(function()
				if multi then
					local key = optText(opt)
					local new = table.clone(el.Value)
					new[key] = not new[key] or nil
					el:Set(new)
					renderItem(it, true)
				else
					if not window:_popupIndexOf(popup) or not popup.Interactable then
						return
					end
					popup.Interactable = false -- locked from the pick until it's gone
					el:Set(opt)
					-- macOS-style confirmation blink, then close
					tweenBg(b, 0.06, nil, 1)
					task.delay(0.07, function()
						tweenBg(b, 0.06, nil, 0)
						task.delay(0.08, function()
							local idx = window:_popupIndexOf(popup)
							if idx then
								window:_closePopupAt(idx)
							end
						end)
					end)
				end
			end)
			renderItem(it, false)
		end
		local maxItems = o.MaxVisible or 8
		local h = math.min(#options, maxItems) * ITEM_H + 10
		popup.Size = UDim2.fromOffset(popupWidth(), math.max(h, 10 + ITEM_H))
		-- explicit canvas: AutomaticCanvasSize is wrong under a scaled window
		scroller.AutomaticCanvasSize = Enum.AutomaticSize.None
		scroller.CanvasSize = UDim2.fromOffset(0, #options * ITEM_H)
	end

	function el:Set(v, silent)
		if multi then
			local set = {}
			if type(v) == "table" then
				for k, val in pairs(v) do
					if type(k) == "number" then
						set[optText(val)] = true
					elseif val then
						set[k] = true
					end
				end
			end
			self.Value = set
		else
			self.Value = v
		end
		display()
		for _, it in ipairs(items) do
			renderItem(it, false)
		end
		if not silent then
			self:_fire(self:Get())
		end
	end

	function el:Get()
		if multi then
			local out = {}
			for _, opt in ipairs(options) do
				if self.Value[optText(opt)] then
					table.insert(out, optText(opt))
				end
			end
			return out
		end
		return self.Value
	end

	function el:SetOptions(newOptions)
		options = newOptions
		build()
		display()
	end
	el.Refresh = el.SetOptions

	control.Activated:Connect(function()
		local idx = window:_popupIndexOf(popup)
		if idx then
			window:_closePopupAt(idx)
			return
		end
		local placement = "below"
		if not multi and el.Value ~= nil then
			local selIndex = 1
			for i, opt in ipairs(options) do
				if optText(opt) == optText(el.Value) then
					selIndex = i
				end
			end
			local maxItems = o.MaxVisible or 8
			local visibleIndex = math.min(selIndex, maxItems)
			scroller.CanvasPosition = Vector2.new(0, math.max(0, (selIndex - visibleIndex) * ITEM_H))
			placement = { Over = true, X = -5 - 17, Y = 5 + (visibleIndex - 0.5) * ITEM_H }
		end
		flipGlyph(true)
		for _, it in ipairs(items) do
			renderItem(it, false)
		end
		local center = 0
		if type(placement) == "table" then
			local h = popup.Size.Y.Offset
			if h > 0 then
				center = math.clamp(placement.Y / h, 0, 1)
			end
		end
		window:_openPopup(popup, control, placement, function()
			flipGlyph(false)
		end, { Reveal = center, NoSlide = type(placement) == "table" })
	end)

	el.Value = multi and {} or nil
	build()
	if multi then
		el:Set(o.Default or {}, true)
	else
		el.Value = o.Default
		if el.Value == nil and o.AllowNull ~= true then
			el.Value = options[1]
		end
		display()
		for _, it in ipairs(items) do
			renderItem(it, false)
		end
	end
	table.insert(refreshers, function()
		display()
	end)
	el._getOptions = function()
		return options
	end
	if not multi and o.Binds ~= false then
		attachBindMenu(self, el, { row, control })
	end
	el:_register()
	if el.Flag then
		Lumen.Flags[el.Flag] = el:Get()
	end
	return el
end

--------------------------------------------------------------------------------
-- Buttons
--------------------------------------------------------------------------------

local function luminance(c)
	return 0.2126 * c.R + 0.7152 * c.G + 0.0722 * c.B
end

local function styleColors(style, on)
	if style == "Primary" or on then
		return Theme.Accent, WHITE, 0
	elseif style == "Ghost" then
		return WHITE, Theme.Text, 1
	end
	return Theme.Control, Theme.Text, 0
end

-- Creates a button instance (used by AddButton / AddButtons / topbar).
-- Inset look for full-round pills (buttons, chips): same edge lighting + inner
-- glow as "Inset" squircle surfaces, on a plain UICorner + UIStroke.
local function pillInset(frame, edge)
	edgeLighting(edge, 0.35)
	pcall(function()
		local glow = create("UIShadow", {
			Name = "InsetGlow",
			Inset = true,
			BlurRadius = UDim.new(0, 6),
			Offset = UDim2.fromOffset(0, 1),
			Theme = { Color = "Stroke", Transparency = "StrokeTransparency" },
			Parent = frame,
		})
		edgeLighting(glow, 0.35)
	end)
end

local function makeButton(window, parent, o)
	local style = o.Style or "Secondary"
	local h = o.Height or 30
	local iconOnly = o.Name == nil and o.Icon ~= nil
	local btn = create("TextButton", {
		Name = o.Name or "Button",
		Text = "",
		AutoButtonColor = false,
		Size = o.Size or (iconOnly and UDim2.fromOffset(h, h) or UDim2.new(1, 0, 0, h)),
		BackgroundColor3 = WHITE,
		LayoutOrder = o.LayoutOrder or 0,
		Parent = parent,
	})
	if o.Pill then
		-- pills keep a true round corner (squircle slices don't stretch to full),
		-- but get the same inset treatment as square Secondary buttons
		corner("full").Parent = btn
		local edge = stroke()
		edge.Parent = btn
		if style == "Secondary" then
			pillInset(btn, edge)
		end
	else
		surface(btn, o.Corner or 9, style == "Secondary" and "Inset" or true)
	end

	local content = create("Frame", {
		BackgroundTransparency = 1,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromScale(0, 1),
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Parent = btn,
	}, { list(Enum.FillDirection.Horizontal, 7, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Center) })
	local icon
	if o.Icon then
		icon = Icon(o.Icon, o.IconSize or 15, Theme.Text, content)
		icon.LayoutOrder = o.IconRight and 2 or 0
	end
	local label
	if o.Name then
		label = txt({
			Text = o.Name,
			TextSize = 13,
			FontFace = F(W.Medium),
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
			LayoutOrder = 1,
			Parent = content,
		})
	end

	local state = { On = o.Default == true, Hover = false, Pressed = false }
	local function render(t)
		t = t or 0.18
		local bg, fg, bgT = styleColors(style, o.Toggle and state.On)
		local off = o.Toggle and not state.On
		if off then
			bg, fg, bgT = Theme.Control, Theme.SubText, 0
		end
		-- custom colours: Color fills the button (toggles: while on), TextColor
		-- tints label + icon; without TextColor the label picks black/white for contrast
		local custom = o.Color ~= nil and not off
		if custom then
			bg, bgT = o.Color, 0
			fg = o.TextColor or (luminance(o.Color) > 0.72 and Color3.fromRGB(16, 16, 18) or WHITE)
		elseif o.TextColor then
			fg = o.TextColor
		end
		if state.Hover then
			if bgT == 1 then
				bgT = 0.94
			else
				bg = bg:Lerp(WHITE, 0.08)
			end
			if fg ~= WHITE and not custom and not o.TextColor then
				fg = Theme.Text
			end
		end
		if state.Pressed then
			-- press feedback without scaling the text
			if bgT == 1 or bgT == 0.94 then
				bgT = 0.9
			else
				bg = bg:Lerp(BLACK, 0.18)
			end
		end
		tweenBg(btn, state.Pressed and 0.06 or t, bg, bgT)
		local showStroke = not custom and (style == "Secondary" or off)
		tweenStroke(btn, t, Theme.Stroke, showStroke and Theme.StrokeTransparency or 1)
		if label then
			tween(label, t, { TextColor3 = fg })
		end
		if icon then
			paintIcon(icon, fg, t)
		end
	end
	onHoverEnter(btn, function()
		state.Hover = true
		render()
	end)
	onHoverLeave(btn, function()
		state.Hover = false
		state.Pressed = false
		render()
	end)
	btn.MouseButton1Down:Connect(function()
		state.Pressed = true
		render()
	end)
	btn.MouseButton1Up:Connect(function()
		state.Pressed = false
		render()
	end)
	table.insert(refreshers, function()
		render(0)
	end)
	render(0)
	if o.Tooltip then
		window:_tooltip(btn, o.Tooltip)
	end
	return btn, state, render, label, icon
end

local function wireButton(el, btn, state, render, o)
	el.Value = o.Toggle and state.On or nil
	function el:Set(v, silent)
		if not o.Toggle then
			return
		end
		state.On = not not v
		self.Value = state.On
		render()
		if not silent then
			self:_fire(state.On)
		end
	end
	function el:Fire()
		btn:Activate()
	end
	btn.Activated:Connect(function()
		if o.Toggle then
			el:Set(not state.On)
		else
			el:_fire(true)
		end
	end)
end

function Container:AddButton(o)
	o = o or {}
	local el = Element.new(self, o.Toggle and "ToggleButton" or "Button", o)
	local h = o.Height or 32
	self._count += 1
	local row = create("Frame", {
		Name = o.Name or "Button",
		Size = UDim2.new(1, 0, 0, h + 12),
		BackgroundTransparency = 1,
		LayoutOrder = self._count,
		Parent = self.Frame,
	}, { padding(10, 6, 10, 6) })
	el.Row = row
	local btnOpts
	btnOpts = {
		Name = o.Name,
		Icon = o.Icon,
		IconRight = o.IconRight,
		Style = o.Style or "Secondary",
		Toggle = o.Toggle,
		Default = o.Default,
		Height = h,
		Pill = o.Pill,
		Tooltip = o.Tooltip,
		Color = o.Color,
		TextColor = o.TextColor,
		Size = (o.Name == nil and o.Icon) and UDim2.fromOffset(h, h) or nil,
	}
	local btn, state, render, label = makeButton(self.Window, row, btnOpts)
	el.Button, el.Label = btn, label
	wireButton(el, btn, state, render, o)
	el._colorOpts, el._render = btnOpts, render
	if self.Tab then
		table.insert(self.Tab._rows, { Row = row, Text = string.lower(o.Name or ""), Holder = self.Holder })
	end
	el:_register()
	return el
end
Container.AddToggleButton = function(self, o)
	o = o or {}
	o.Toggle = true
	return self:AddButton(o)
end

-- Several buttons in one row, sharing the width. Returns the button elements.
function Container:AddButtons(defs)
	self._count += 1
	local h = 32
	local row = create("Frame", {
		Name = "Buttons",
		Size = UDim2.new(1, 0, 0, h + 12),
		BackgroundTransparency = 1,
		LayoutOrder = self._count,
		Parent = self.Frame,
	}, { padding(10, 6, 10, 6), list(Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center) })
	local nText, fixed = 0, 8 * (#defs - 1)
	for _, o in ipairs(defs) do
		if o.Name then
			nText += 1
		else
			fixed += h
		end
	end
	local out = {}
	for i, o in ipairs(defs) do
		local el = Element.new(self, o.Toggle and "ToggleButton" or "Button", o)
		el.Row = row
		local iconOnly = o.Name == nil
		local size = iconOnly and UDim2.fromOffset(h, h) or UDim2.new(1 / nText, -fixed / nText, 0, h)
		local btnOpts = {
			Name = o.Name,
			Icon = o.Icon,
			Style = o.Style or "Secondary",
			Toggle = o.Toggle,
			Default = o.Default,
			Height = h,
			Size = size,
			Pill = o.Pill,
			Tooltip = o.Tooltip,
			Color = o.Color,
			TextColor = o.TextColor,
			LayoutOrder = i,
		}
		local btn, state, render, label = makeButton(self.Window, row, btnOpts)
		el.Button, el.Label = btn, label
		wireButton(el, btn, state, render, o)
		el._colorOpts, el._render = btnOpts, render
		el:_register()
		out[i] = el
	end
	return out
end

function Container:AddImageButton(o)
	o = o or {}
	local el = Element.new(self, "ImageButton", o)
	self._count += 1
	local h = o.Height or 96
	local row = create("Frame", {
		Name = o.Name or "ImageButton",
		Size = UDim2.new(1, 0, 0, h + 12),
		BackgroundTransparency = 1,
		LayoutOrder = self._count,
		Parent = self.Frame,
	}, { padding(10, 6, 10, 6) })
	el.Row = row
	local btn = create("ImageButton", {
		Name = "Image",
		AutoButtonColor = false,
		Size = o.Width and UDim2.fromOffset(o.Width, h) or UDim2.fromScale(1, 1),
		Theme = { BackgroundColor3 = "Control" },
		ClipsDescendants = true,
		Parent = row,
	}, { corner(o.Corner or 10) })
	local st = stroke()
	st.Parent = btn
	local img = create("ImageLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Image = isAsset(o.Image) and (type(o.Image) == "number" and "rbxassetid://" .. o.Image or o.Image) or "",
		ScaleType = o.ScaleType or Enum.ScaleType.Crop,
		ImageColor3 = Color3.fromRGB(205, 205, 212),
		Parent = btn,
	}, { corner(o.Corner or 10) })
	if o.Name then
		local shade = create("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = BLACK,
			BackgroundTransparency = 0,
			Parent = btn,
		}, {
			corner(o.Corner or 10),
			create("UIGradient", {
				Rotation = 90,
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1),
					NumberSequenceKeypoint.new(0.5, 0.9),
					NumberSequenceKeypoint.new(1, 0.25),
				}),
			}),
		})
		shade.ZIndex = 2
		txt({
			Text = o.Name,
			FontFace = F(W.SemiBold),
			TextSize = 13,
			TextColor3 = WHITE,
			TextXAlignment = Enum.TextXAlignment.Left,
			Position = UDim2.new(0, 10, 1, -26),
			Size = UDim2.new(1, -20, 0, 18),
			ZIndex = 3,
			Parent = btn,
		})
	end
	onHoverEnter(btn, function()
		tween(img, 0.25, { ImageColor3 = Color3.fromRGB(235, 235, 240) })
		tween(st, 0.2, { Color = Theme.Accent, Transparency = 0.4 })
	end)
	onHoverLeave(btn, function()
		tween(img, 0.25, { ImageColor3 = Color3.fromRGB(205, 205, 212) })
		tween(st, 0.2, { Color = Theme.Stroke, Transparency = Theme.StrokeTransparency })
	end)
	btn.Activated:Connect(function()
		el:_fire(true)
	end)
	if o.Tooltip then
		self.Window:_tooltip(btn, o.Tooltip)
	end
	el.Button = btn
	function el:SetImage(image)
		img.Image = type(image) == "number" and "rbxassetid://" .. image or image
	end
	return el
end

--------------------------------------------------------------------------------
-- Segmented control (single select, sliding pill, icon -> icon+label swap)
--------------------------------------------------------------------------------

local function Segmented(window, parent, o, onSelect)
	local S = { Options = {}, Index = nil }
	local h = o.Height or 30
	local fill = o.Fill == true
	local bg = create("Frame", {
		Name = "Segmented",
		Size = fill and UDim2.new(1, 0, 0, h) or UDim2.fromOffset(60, h),
		Theme = { BackgroundColor3 = "Segmented" },
		LayoutOrder = o.LayoutOrder or 10,
		Parent = parent,
	})
	surface(bg, math.round(h * 0.26), "Inset")
	controlShadow(bg, BLACK, 0.84, 5, 1)
	local gap = 2
	local inner = create("Frame", {
		Position = UDim2.fromOffset(gap, gap),
		Size = UDim2.new(1, -2 * gap, 1, -2 * gap),
		BackgroundTransparency = 1,
		Parent = bg,
	})
	local pill = create("Frame", {
		Name = "Pill",
		Size = UDim2.fromOffset(0, h - 2 * gap),
		BackgroundColor3 = Theme.Accent,
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 1,
		Parent = inner,
	})
	surface(pill, math.round(h * 0.2), true)
	-- The selected segment catches light along the top, with a dimmer blue
	-- edge on the sides and bottom. Only the border receives this gradient.
	create("UIGradient", {
		Rotation = 90,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.2, 0.54),
			NumberSequenceKeypoint.new(1, 0.66),
		}),
		Parent = pill:FindFirstChild("SquircleStroke") or pill:FindFirstChildOfClass("UIStroke"),
	})
	controlShadow(pill, WHITE, 0.94, 3, 1, true)
	controlShadow(pill, BLACK, 0.78, 4, 1)
	local holder = create("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = 2,
		Parent = inner,
	}, { list(Enum.FillDirection.Horizontal, 0, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center) })

	local PAD = 11
	local function widthOf(opt, selected)
		local iconW = opt.Icon and 15 or 0
		local textW = opt.Text and textWidth(opt.Text, 12, W.Medium) or 0
		if opt.Icon and opt.Text and opt.Swap then
			return PAD * 2 + iconW + (selected and (textW + 6) or 0)
		end
		return PAD * 2 + iconW + textW + ((opt.Icon and opt.Text) and 6 or 0)
	end

	function S:_layout(animate)
		local t = animate and 0.32 or 0
		local n = #self.Options
		local x = 0
		for i, opt in ipairs(self.Options) do
			local selected = i == self.Index
			local w = widthOf(opt, selected)
			if fill then
				tween(opt.Button, t, { Size = UDim2.new(1 / n, 0, 1, 0) })
				if selected then
					tween(pill, t, { Position = UDim2.new((i - 1) / n, 0, 0, 0), Size = UDim2.new(1 / n, 0, 1, 0) })
				end
			else
				tween(opt.Button, t, { Size = UDim2.new(0, w, 1, 0) })
				if selected then
					tween(pill, t, { Position = UDim2.fromOffset(x, 0), Size = UDim2.new(0, w, 1, 0) })
				end
				x += w
			end
			local color = selected and Theme.Accent or (opt.Hover and Theme.Text or Theme.SubText)
			if opt.Label then
				tween(opt.Label, t, { TextColor3 = color })
				if opt.Swap then
					local tw = textWidth(opt.Text, 12, W.Medium)
					tween(opt.Clip, t, { Size = UDim2.new(0, selected and (tw + 6) or 0, 1, 0) })
					tween(opt.Label, t, { TextTransparency = selected and 0 or 1 })
				end
			end
			if opt.IconInst then
				paintIcon(opt.IconInst, color, t)
			end
		end
		if not fill then
			tween(bg, t, { Size = UDim2.fromOffset(x + 2 * gap, h) })
		end
		pill.Visible = self.Index ~= nil
		tweenBg(pill, t, Theme.Accent, self.Index and 0.8 or 1)
		tweenStroke(pill, t, Theme.Accent:Lerp(WHITE, 0.22), self.Index and 0.55 or 1)
	end

	function S:AddOption(def)
		if type(def) ~= "table" then
			def = { Text = tostring(def) }
		end
		local opt = { Text = def.Text or def.Name, Icon = def.Icon, Value = def.Value or def.Text or def.Name }
		opt.Swap = (o.Swap ~= false) and opt.Icon ~= nil and opt.Text ~= nil
		local i = #self.Options + 1
		local b = create("TextButton", {
			Name = opt.Text or ("Option" .. i),
			Text = "",
			AutoButtonColor = false,
			BackgroundTransparency = 1,
			Size = UDim2.new(0, widthOf(opt, false), 1, 0),
			LayoutOrder = i,
			ClipsDescendants = true,
			Parent = holder,
		})
		local content = create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0),
			Size = UDim2.fromScale(0, 1),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundTransparency = 1,
			Parent = b,
		}, { list(Enum.FillDirection.Horizontal, 0, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Center) })
		if opt.Icon then
			opt.IconInst = Icon(opt.Icon, 15, Theme.SubText, content)
			opt.IconInst.LayoutOrder = o.IconAfterText and 2 or 0
		end
		if opt.Text then
			local tw = textWidth(opt.Text, 12, W.Medium)
			local clip = create("Frame", {
				Size = UDim2.new(0, tw + ((opt.Icon) and 6 or 0), 1, 0),
				BackgroundTransparency = 1,
				ClipsDescendants = true,
				LayoutOrder = 1,
				Parent = content,
			})
			opt.Clip = clip
			opt.Label = txt({
				Text = opt.Text,
				TextSize = 12,
				FontFace = F(W.Medium),
				Theme = { TextColor3 = "SubText" },
				Position = UDim2.fromOffset((opt.Icon and not o.IconAfterText) and 6 or 0, 0),
				Size = UDim2.new(0, tw, 1, 0),
				TextXAlignment = Enum.TextXAlignment.Left,
				Parent = clip,
			})
			if opt.Swap then
				clip.Size = UDim2.new(0, 0, 1, 0)
				opt.Label.TextTransparency = 1
			end
		end
		opt.Button = b
		onHoverEnter(b, function()
			opt.Hover = true
			S:_layout(true)
		end)
		onHoverLeave(b, function()
			opt.Hover = false
			S:_layout(true)
		end)
		b.Activated:Connect(function()
			S:Select(table.find(S.Options, opt))
		end)
		if def.Tooltip or (opt.Swap and opt.Text) then
			window:_tooltip(b, def.Tooltip or opt.Text)
		end
		table.insert(self.Options, opt)
		self:_layout(false)
		return opt
	end

	function S:Select(i, silent)
		if not self.Options[i] then
			return
		end
		local changed = self.Index ~= i
		self.Index = i
		self:_layout(true)
		if changed and not silent and onSelect then
			onSelect(i, self.Options[i])
		end
	end

	for _, def in ipairs(o.Options or {}) do
		S:AddOption(def)
	end
	table.insert(refreshers, function()
		S:_layout(false)
	end)
	S.Frame = bg
	return S
end

function Container:AddSegmented(o)
	o = o or {}
	local el = Element.new(self, "Segmented", o)
	local header = o.Header and self.Holder and self.Holder:FindFirstChild("Header")
	local fullRow = not header and o.Name == nil
	local height = o.Height or (header and 22 or 24)
	if header then
		header.Size = UDim2.new(1, 0, 0, math.max(14, height))
	else
		el.Row, el.Label, el.Controls = self:_row(o, fullRow and 42 or nil)
		if fullRow then
			local controls = el.Controls
			controls.AutomaticSize = Enum.AutomaticSize.None
			controls.AnchorPoint = Vector2.new(0.5, 0.5)
			controls.Position = UDim2.fromScale(0.5, 0.5)
			controls.Size = UDim2.new(1, -20, 0, 30)
			local l = controls:FindFirstChildOfClass("UIListLayout")
			l.HorizontalAlignment = o.Fill == false and Enum.HorizontalAlignment.Left or Enum.HorizontalAlignment.Center
		end
	end
	local seg = Segmented(self.Window, header or el.Controls, {
		Options = o.Options,
		Height = height,
		Fill = fullRow and o.Fill ~= false,
		Swap = o.Swap,
		IconAfterText = o.IconAfterText,
	}, function(_, opt)
		el.Value = opt.Value
		el:_fire(opt.Value)
	end)
	el.Segmented = seg
	if header then
		local title = header:FindFirstChildOfClass("TextLabel")
		local titleSize = title.Size
		title.TextTruncate = Enum.TextTruncate.AtEnd
		local function fitTitle()
			local space = seg.Frame.Parent and seg.Frame.Visible and seg.Frame.Size.X.Offset + 8 or 0
			title.Size = titleSize - UDim2.fromOffset(space, 0)
		end
		el.Row = seg.Frame
		seg.Frame.AnchorPoint = Vector2.new(1, 0.5)
		seg.Frame.Position = UDim2.fromScale(1, 0.5)
		seg.Frame:GetPropertyChangedSignal("Size"):Connect(fitTitle)
		seg.Frame:GetPropertyChangedSignal("Visible"):Connect(fitTitle)
		seg.Frame.Destroying:Connect(function()
			title.Size = titleSize
			header.Size = UDim2.new(1, 0, 0, 14)
		end)
		fitTitle()
	end

	function el:Set(v, silent)
		for i, opt in ipairs(seg.Options) do
			if opt.Value == v or opt.Text == v or i == v then
				self.Value = opt.Value
				seg:Select(i, true)
				if not silent then
					self:_fire(opt.Value)
				end
				return
			end
		end
	end

	el:Set(o.Default or 1, true)
	el:_register()
	return el
end

--------------------------------------------------------------------------------
-- Chips (multi select with icon -> check swap)
--------------------------------------------------------------------------------

function Container:AddChips(o)
	o = o or {}
	local el = Element.new(self, "Chips", o)
	local multi = o.Multi ~= false
	self._count += 1
	local row = create("Frame", {
		Name = o.Name or "Chips",
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = self._count,
		Parent = self.Frame,
	}, { padding(10, 8, 10, 8), list(Enum.FillDirection.Vertical, 8) })
	el.Row = row
	if o.Name then
		el.Label = txt({
			Text = o.Name,
			TextXAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, 0, 0, 16),
			Position = UDim2.fromOffset(2, 0),
			Parent = row,
		})
		create("UIPadding", { PaddingLeft = UDim.new(0, 2), Parent = el.Label })
	end
	local wrap = create("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = 2,
		Parent = row,
	})
	local l = list(Enum.FillDirection.Horizontal, 6)
	l.Wraps = true
	l.Parent = wrap
	pcall(function()
		l.VerticalFlex = Enum.UIFlexAlignment.None
	end)
	create("UIPadding", { PaddingBottom = UDim.new(0, 0), Parent = wrap })

	local chips = {}
	local function renderChip(c, t)
		t = t or 0.22
		local on = el.Value[c.Key] == true
		tween(c.Button, t, {
			BackgroundColor3 = on and Theme.Accent or Theme.Control,
			BackgroundTransparency = on and 0.8 or 0,
		})
		tween(c.Stroke, t, {
			Color = on and Theme.Accent or Theme.Stroke,
			Transparency = on and 0.45 or Theme.StrokeTransparency,
		})
		local fg = on and accentText() or (c.Hover and Theme.Text or Theme.SubText)
		tween(c.Text, t, { TextColor3 = fg })
		paintIcon(c.Check, fg, t)
		if c.Icon then
			-- icon rotates/fades out while the check rotates/fades in
			paintIcon(c.Icon, fg, t)
			fadeIcon(c.Icon, on and 1 or 0, t)
			tween(c.Icon, t, { Rotation = on and 90 or 0 }, Enum.EasingStyle.Back)
			fadeIcon(c.Check, on and 0 or 1, t)
			tween(c.Check, t, { Rotation = on and 0 or -90 }, Enum.EasingStyle.Back)
		else
			tween(c.Slot, t, { Size = UDim2.fromOffset(on and 18 or 0, 14) })
			fadeIcon(c.Check, on and 0 or 1, t)
		end
	end

	for i, def in ipairs(o.Options or {}) do
		if type(def) ~= "table" then
			def = { Text = tostring(def) }
		end
		local key = def.Value or def.Text
		local b = create("TextButton", {
			Name = tostring(key),
			Text = "",
			AutoButtonColor = false,
			Size = UDim2.fromOffset(0, 28),
			AutomaticSize = Enum.AutomaticSize.X,
			Theme = { BackgroundColor3 = "Control" },
			LayoutOrder = i,
			Parent = wrap,
		}, {
			corner("full"),
			padding(11, 0, 12, 0),
			list(Enum.FillDirection.Horizontal, 0, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center),
		})
		local st = stroke()
		st.Parent = b
		pillInset(b, st)
		local slot = create("Frame", {
			Name = "Slot",
			Size = UDim2.fromOffset(def.Icon and 20 or 0, 14),
			BackgroundTransparency = 1,
			ClipsDescendants = def.Icon == nil,
			LayoutOrder = 0,
			Parent = b,
		})
		local check = Icon("check", 12, Theme.SubText, slot)
		check.AnchorPoint = Vector2.new(0, 0.5)
		check.Position = UDim2.new(0, 0, 0.5, 0)
		local ic
		if def.Icon then
			ic = Icon(def.Icon, 14, Theme.SubText, slot)
			ic.AnchorPoint = Vector2.new(0, 0.5)
			ic.Position = UDim2.new(0, 0, 0.5, 0)
			check.Size = UDim2.fromOffset(12, 12)
		end
		local t = txt({
			Text = def.Text or tostring(key),
			TextSize = 12,
			FontFace = F(W.Medium),
			Theme = { TextColor3 = "SubText" },
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
			LayoutOrder = 1,
			Parent = b,
		})
		local c = { Button = b, Stroke = st, Text = t, Check = check, Icon = ic, Slot = slot, Key = key }
		table.insert(chips, c)
		onHoverEnter(b, function()
			c.Hover = true
			renderChip(c, 0.15)
		end)
		onHoverLeave(b, function()
			c.Hover = false
			renderChip(c, 0.15)
		end)
		b.Activated:Connect(function()
			local new = multi and table.clone(el.Value) or {}
			new[key] = not el.Value[key] or nil
			el:Set(new)
		end)
		if def.Tooltip then
			self.Window:_tooltip(b, def.Tooltip)
		end
	end

	function el:Set(v, silent)
		local set = {}
		if type(v) == "table" then
			for k, val in pairs(v) do
				if type(k) == "number" then
					set[val] = true
				elseif val then
					set[k] = true
				end
			end
		elseif v ~= nil then
			set[v] = true
		end
		self.Value = set
		for _, c in ipairs(chips) do
			renderChip(c)
		end
		if not silent then
			self:_fire(self:Get())
		end
	end
	function el:Get()
		local out = {}
		for _, c in ipairs(chips) do
			if self.Value[c.Key] then
				table.insert(out, c.Key)
			end
		end
		if not multi then
			return out[1]
		end
		return out
	end

	el.Value = {}
	el:Set(o.Default or {}, true)
	for _, c in ipairs(chips) do
		renderChip(c, 0)
	end
	table.insert(refreshers, function()
		for _, c in ipairs(chips) do
			renderChip(c, 0)
		end
	end)
	if self.Tab then
		table.insert(self.Tab._rows, { Row = row, Text = string.lower(o.Name or ""), Holder = self.Holder })
	end
	el:_register()
	if el.Flag then
		Lumen.Flags[el.Flag] = el:Get()
	end
	return el
end

--------------------------------------------------------------------------------
-- Color picker
--------------------------------------------------------------------------------

-- assets/LumenPicker.png at 4x. Each strip has an 8-texel gutter.
local PICKER_ATLAS = "rbxassetid://92340444609974"
local pickerReady = false
local pendingRamps = {}

local function preloadPicker(image)
	-- Preload the ImageLabel so the texture loads even inside a hidden popup.
	-- IsLoaded can change without a property signal when the popup first draws.
	pcall(function()
		game:GetService("ContentProvider"):PreloadAsync({ image }, function(_, status)
			pickerReady = status == Enum.AssetFetchStatus.Success
		end)
	end)
	if pickerReady then
		for _, show in ipairs(pendingRamps) do
			show()
		end
	end
	table.clear(pendingRamps)
end

local function pickerTexture(parent, name, top, height, gradient)
	local image
	if Theme.Squircle then
		image = create("ImageLabel", {
			Name = name,
			Image = PICKER_ATLAS,
			ImageRectOffset = Vector2.new(8, top),
			ImageRectSize = Vector2.new(800, height * 4),
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			Visible = pickerReady,
			ZIndex = 2,
			Parent = parent,
		})
		if pickerReady then
			if gradient then
				gradient.Parent = image
			end
			return
		end
	end

	-- Keep the picker usable during loading or if the experience lacks access.
	-- Clip the completed fallback once, including the black end of the value ramp.
	local square = name == "ValueRamp"
	local fallback = create(square and "CanvasGroup" or "Frame", {
		Name = "Fallback",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = WHITE,
		ZIndex = 2,
		Parent = parent,
	}, { corner(square and 9 or "full") })
	if square then
		gradient.Parent = create("Frame", {
			BackgroundColor3 = WHITE,
			Size = UDim2.fromScale(1, 1),
			Parent = fallback,
		})
		create("Frame", {
			BackgroundColor3 = BLACK,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 2,
			Parent = fallback,
		}, { create("UIGradient", { Rotation = 90, Transparency = NumberSequence.new(1, 0) }) })
	elseif gradient then
		gradient.Parent = fallback
	else
		local keys = {}
		for i = 0, 6 do
			table.insert(keys, ColorSequenceKeypoint.new(i / 6, Color3.fromHSV((i / 6) % 1, 1, 1)))
		end
		create("UIGradient", { Color = ColorSequence.new(keys), Parent = fallback })
	end
	if image then
		table.insert(pendingRamps, function()
			if not image.Parent then
				return
			end
			if gradient then
				gradient.Parent = image
			end
			image.Visible = true
			fallback:Destroy()
		end)
		if #pendingRamps == 1 then
			task.defer(preloadPicker, image)
		end
	end
end

-- Render the board independently of the colour. At full transparency the
-- colour layer disappears completely, leaving the same pattern as the rail.
local function checkerboard(parent, w, h, radius, exponent)
	local cell = w > h and h / 2 or math.clamp(math.floor(h / 5), 2, 4)
	local light, dark = 0.42, 0.26
	local function isLight(x, y)
		return (math.floor(x / cell) + math.floor(y / cell)) % 2 == 0
	end
	local r = radius == "full" and h / 2 or radius
	local board = Theme.Squircle and shapedImage("checker", w, h, r, function(u, v)
		local g = isLight(u * w, v * h) and light or dark
		return g, g, g, 1
	end, exponent)
	if board then
		return create("ImageLabel", {
			Name = "Checkerboard",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			ImageContent = board,
			Parent = parent,
		})
	end
	-- CanvasGroup clips the tiles to the rounded boundary without image access.
	local fallback = create("CanvasGroup", {
		Name = "Checkerboard",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(dark, dark, dark),
		Parent = parent,
	}, { corner(radius) })
	for y = 0, h - 1, cell do
		for x = 0, w - 1, cell do
			if isLight(x, y) then
				create("Frame", {
					Position = UDim2.fromOffset(x, y),
					Size = UDim2.fromOffset(cell, cell),
					BackgroundColor3 = Color3.new(light, light, light),
					BorderSizePixel = 0,
					Parent = fallback,
				})
			end
		end
	end
	return fallback
end

-- One palette per Lumen session. Only open pickers need live GUI updates.
local sharedPresets, openPalettes = {}, {}
local copiedColor, copiedAlpha

local function refreshPalettes()
	for _, sync in pairs(openPalettes) do
		sync()
	end
end

local function buildColorPicker(container, controls, o, layoutOrder)
	local window = container.Window
	local el = Element.new(container, "ColorPicker", o)
	local hasAlpha = o.Transparency ~= nil
	local h, s, v = (o.Default or Theme.Accent):ToHSV()
	el.Value = o.Default or Theme.Accent
	el.Transparency = math.clamp(o.Transparency or 0, 0, 1)

	-- colour dot (Iridium style): a whole squircle in the picked colour with a
	-- thin outline that lights up on hover / while the picker is open
	local ss = o.SwatchSize or 20
	if typeof(ss) == "Vector2" then
		ss = ss.Y
	end
	local fillShape = Theme.Squircle and squircleShape(ss)
	local ringShape = fillShape and squircleShape(ss, 1)
	local well = create("ImageButton", {
		Name = "Swatch",
		AutoButtonColor = false,
		Size = UDim2.fromOffset(ss, ss),
		BackgroundTransparency = 1,
		LayoutOrder = layoutOrder or 1,
		Parent = controls,
	})
	local function swatchLayer(parent, size, radius, shape)
		local board = hasAlpha and checkerboard(parent, size, size, radius, shape and SHAPE_EXP or 2)
		local color
		if shape then
			color = create("ImageLabel", {
				Name = "Color",
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				ImageContent = shape,
				ZIndex = 2,
				Parent = parent,
			})
		else
			color = create("Frame", {
				Name = "Color",
				Size = UDim2.fromScale(1, 1),
				ZIndex = 2,
				Parent = parent,
			}, { corner(radius) })
		end
		return function()
			local transparency = hasAlpha and el.Transparency or 0
			if board then
				board.Visible = transparency > 0
			end
			if shape then
				color.ImageColor3 = el.Value
				color.ImageTransparency = transparency
			else
				color.BackgroundColor3 = el.Value
				color.BackgroundTransparency = transparency
			end
		end
	end
	local paintSwatch = swatchLayer(well, ss, "full", fillShape)
	local ring
	if ringShape then
		ring = create("ImageLabel", {
			Name = "Ring",
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			ImageContent = ringShape,
			ImageColor3 = WHITE,
			ImageTransparency = 0.8,
			ZIndex = 3,
			Parent = well,
		})
	else
		corner("full").Parent = well
		ring = stroke(0.8, WHITE, 1)
		ring.Parent = well
	end
	local wellOpen = false
	local wst
	local function renderWell()
		local hover, press = wst and wst.hover, wst and wst.press
		local color, tr
		if wellOpen then
			color, tr = Theme.Accent, 0
		else
			color, tr = WHITE, press and 0.25 or (hover and 0.45 or 0.8)
		end
		if ring:IsA("UIStroke") then
			tween(ring, 0.15, { Color = color, Transparency = tr })
		else
			tween(ring, 0.15, { ImageColor3 = color, ImageTransparency = tr })
		end
	end
	wst = buttonStates(well, renderWell)
	window:_tooltip(well, o.Tooltip or (o.Name and (o.Name .. " color")) or "Color")

	-- popup
	local PW = 220
	local popup = create("CanvasGroup", {
		Name = "ColorPicker",
		Size = UDim2.fromOffset(PW, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Theme = { BackgroundColor3 = "Popup", BackgroundTransparency = "PopupTransparency" },
		Visible = false,
		Parent = window.Overlay,
	}, { padding(10, 10, 10, 10), list(Enum.FillDirection.Vertical, 10) })
	-- same surface as the dropdown popup: inset edge lighting + soft inner shadow
	local panel = surface(popup, 14, "Inset")
	controlShadow(popup, BLACK, 0.76, 6, -1, true)
	blur(popup, true)

	local IW, SVH, BARH = PW - 20, 140, 6

	local sv = create("TextButton", {
		Name = "SV",
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.fromOffset(IW, SVH),
		BackgroundTransparency = 1,
		LayoutOrder = 1,
		Parent = panel,
	})
	-- One alpha mask for the entire square. Multiplying its grayscale value
	-- by a white-to-hue gradient gives HSV without a coloured corner fringe.
	local svTint = create("UIGradient")
	pickerTexture(sv, "ValueRamp", 8, SVH, svTint)
	local lastHue
	local svCursor = create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(10, 10),
		BackgroundColor3 = el.Value,
		ZIndex = 5,
		Parent = sv,
	}, { corner("full"), stroke(0, WHITE, 1.5) })

	local function bar(name, order)
		local b = create("TextButton", {
			Name = name,
			Text = "",
			AutoButtonColor = false,
			Size = UDim2.fromOffset(IW, 10),
			BackgroundTransparency = 1,
			LayoutOrder = order,
			Parent = panel,
		})
		-- Keep the hit target and spacing independent of the thinner rail.
		local rail = create("Frame", {
			Name = "Rail",
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.fromScale(0, 0.5),
			Size = UDim2.fromOffset(IW, BARH),
			BackgroundTransparency = 1,
			Parent = b,
		})
		local thumb = create("Frame", {
			Name = "Thumb",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0, 0.5),
			Size = UDim2.fromOffset(6, 13),
			BackgroundColor3 = WHITE,
			ZIndex = 5,
			Parent = b,
		}, { corner("full"), stroke(0, WHITE, 1.5) })
		controlShadow(thumb, BLACK, 0.56, 4, 1)
		return b, thumb, rail
	end

	local hue, hueThumb, hueRail = bar("Hue", 2)
	pickerTexture(hueRail, "HueRamp", 584, BARH)

	local alpha, alphaThumb, alphaTint
	if hasAlpha then
		local rail
		alpha, alphaThumb, rail = bar("Alpha", 3)
		checkerboard(rail, IW, BARH, "full")
		alphaTint = create("UIGradient", { Transparency = NumberSequence.new(1, 0) })
		pickerTexture(rail, "AlphaRamp", 624, BARH, alphaTint)
	end

	-- bottom row: [v HEX] [swatch #E94141] [grid]
	local bottom = create("Frame", {
		Size = UDim2.new(1, 0, 0, 26),
		BackgroundTransparency = 1,
		LayoutOrder = 4,
		Parent = panel,
	}, { list(Enum.FillDirection.Horizontal, 6, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center) })
	local formats = { "HEX", "RGB" }
	local fmtIndex = 1
	local fmtBtn = create("TextButton", {
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.fromOffset(52, 26),
		BackgroundColor3 = WHITE,
		BackgroundTransparency = 1,
		LayoutOrder = 1,
		Parent = bottom,
	})
	list(Enum.FillDirection.Horizontal, 4, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Center).Parent = fmtBtn
	local fmtBody = surface(fmtBtn, 7)
	Icon("chevron-down", 12, Theme.SubText, fmtBody).LayoutOrder = 1
	local fmtLabel = txt({
		Text = "HEX",
		TextSize = 11,
		FontFace = F(W.SemiBold),
		Theme = { TextColor3 = "SubText" },
		LayoutOrder = 2,
		Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X,
		Parent = fmtBody,
	})
	-- Inter's capitals sit one pixel below the line centre at 11px.
	create("UIPadding", { PaddingBottom = UDim.new(0, 2), Parent = fmtLabel })
	onHoverEnter(fmtBtn, function()
		tweenBg(fmtBtn, 0.15, nil, 0.94)
	end)
	onHoverLeave(fmtBtn, function()
		tweenBg(fmtBtn, 0.2, nil, 1)
	end)

	local inputBox = create("Frame", {
		Size = UDim2.new(1, -52 - 6, 0, 26),
		Theme = { BackgroundColor3 = "Control" },
		LayoutOrder = 2,
		Parent = bottom,
	})
	surface(inputBox, 8, "Inset")
	local miniSwatch = create("Frame", {
		Name = "Preview",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 7, 0.5, 0),
		Size = UDim2.fromOffset(12, 12),
		BackgroundTransparency = 1,
		Parent = inputBox,
	})
	local paintMini = swatchLayer(miniSwatch, 12, 3)
	local input = create("TextBox", {
		Text = "",
		ClearTextOnFocus = false,
		BackgroundTransparency = 1,
		FontFace = F(W.Medium),
		TextSize = 12,
		Theme = { TextColor3 = "Text" },
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(25, 0),
		Size = UDim2.new(1, -30, 1, 0),
		Parent = inputBox,
	})

	-- presets: start empty with a "+" that saves the current colour;
	-- click a preset to apply it, right-click to remove it
	local palette = create("Frame", {
		Name = "Presets",
		Size = UDim2.fromOffset(IW, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = 5,
		Parent = panel,
	})
	local pl = list(Enum.FillDirection.Horizontal, 6, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)
	pl.Wraps = true
	pl.Parent = palette
	el.Presets = sharedPresets
	local MAX_PRESETS = o.MaxPresets or 15
	local PS = 20

	local dragTarget
	local function update(fire, instant)
		el.Value = Color3.fromHSV(h, s, v)
		local pure = Color3.fromHSV(h, 1, 1)
		if lastHue ~= h then
			-- UIGradient interpolates in linear light. Sample HSV more densely
			-- near full saturation to keep the displayed colour under the cursor.
			local keys = {}
			for i = 0, 8 do
				local sat = 1 - (1 - i / 8) ^ 2
				keys[i + 1] = ColorSequenceKeypoint.new(sat, WHITE:Lerp(pure, sat))
			end
			svTint.Color = ColorSequence.new(keys)
			lastHue = h
		end
		-- thumbs glide to their target: fast while dragging, softer on clicks / Set
		local t = instant and 0 or (dragTarget and 0.07 or 0.2)
		tween(svCursor, t, { Position = UDim2.fromScale(s, 1 - v) })
		svCursor.BackgroundColor3 = el.Value
		tween(hueThumb, t, { Position = UDim2.fromScale(h, 0.5) })
		hueThumb.BackgroundColor3 = pure
		paintSwatch()
		paintMini()
		if hasAlpha then
			if alphaThumb.BackgroundColor3 ~= el.Value then
				alphaTint.Color = ColorSequence.new(el.Value)
			end
			alphaThumb.BackgroundColor3 = el.Value
			tween(alphaThumb, t, { Position = UDim2.fromScale(1 - el.Transparency, 0.5) })
		end
		if not input:IsFocused() then
			if formats[fmtIndex] == "HEX" then
				input.Text = "#" .. string.upper(el.Value:ToHex())
			else
				input.Text = string.format(
					"%d, %d, %d",
					math.floor(el.Value.R * 255 + 0.5),
					math.floor(el.Value.G * 255 + 0.5),
					math.floor(el.Value.B * 255 + 0.5)
				)
			end
		end
		if fire then
			if hasAlpha then
				el:_fire(el.Value, el.Transparency)
			else
				el:_fire(el.Value)
			end
		end
	end

	local dotShape = Theme.Squircle and squircleShape(PS)
	local dotRing = dotShape and squircleShape(PS, 1.5)
	local addBtn
	local function presetDot(c, index)
		local b = create("ImageButton", {
			Name = "Preset",
			AutoButtonColor = false,
			Size = UDim2.fromOffset(PS, PS),
			BackgroundTransparency = 1,
			ImageColor3 = c,
			ImageTransparency = 1,
			LayoutOrder = index + 1,
			Parent = palette,
		})
		local ring
		if dotShape then
			b.ImageContent = dotShape
			ring = create("ImageLabel", {
				BackgroundTransparency = 1,
				Size = UDim2.fromScale(1, 1),
				ImageContent = dotRing,
				ImageColor3 = WHITE,
				ImageTransparency = 1,
				ZIndex = 2,
				Parent = b,
			})
		else
			b.BackgroundColor3 = c
			b.BackgroundTransparency = 1
			corner("full").Parent = b
		end
		-- fade in (no size pop)
		tween(b, 0.2, dotShape and { ImageTransparency = 0 } or { BackgroundTransparency = 0 })
		if ring then
			tween(ring, 0.2, { ImageTransparency = 0.82 })
			buttonStates(b, function(bs)
				tween(ring, 0.12, { ImageTransparency = bs.press and 0.2 or (bs.hover and 0.45 or 0.82) })
			end)
		end
		b.Activated:Connect(function()
			h, s, v = c:ToHSV()
			update(true)
		end)
		b.MouseButton2Click:Connect(function()
			local i = table.find(el.Presets, c)
			if i then
				table.remove(el.Presets, i)
				refreshPalettes()
			end
		end)
		window:_tooltip(b, "#" .. string.upper(c:ToHex()) .. "  Â·  right-click to remove")
		return b
	end
	addBtn = create("TextButton", {
		Name = "AddPreset",
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.fromOffset(PS, PS),
		Theme = { BackgroundColor3 = "Control" },
		LayoutOrder = 1,
		Parent = palette,
	})
	surface(addBtn, 6, "Inset")
	local plus = Icon("plus", 10, Theme.SubText, addBtn)
	plus.AnchorPoint = Vector2.new(0.5, 0.5)
	plus.Position = UDim2.fromScale(0.5, 0.5)
	plus.ZIndex = 2
	buttonStates(addBtn, function(bs)
		tweenBg(addBtn, 0.12, bs.press and Theme.Control or (bs.hover and Theme.ControlHover or Theme.Control))
		paintIcon(plus, bs.hover and Theme.Text or Theme.SubText)
	end)
	window:_tooltip(addBtn, "Save colour as preset")
	local dots = {}
	local function syncPresets()
		for color, button in pairs(dots) do
			if not table.find(sharedPresets, color) then
				dots[color] = nil
				button:Destroy()
			end
		end
		for i, color in ipairs(sharedPresets) do
			local button = dots[color] or presetDot(color, i)
			button.LayoutOrder = i + 1
			dots[color] = button
		end
		addBtn.Visible = #sharedPresets < MAX_PRESETS
	end
	well.Destroying:Connect(function()
		openPalettes[well] = nil
	end)
	function el:AddPreset(c)
		if #self.Presets >= MAX_PRESETS then
			return
		end
		for _, e in ipairs(self.Presets) do
			if e:ToHex() == c:ToHex() then
				return
			end
		end
		table.insert(self.Presets, c)
		refreshPalettes()
	end
	addBtn.Activated:Connect(function()
		el:AddPreset(el.Value)
	end)
	for _, c in ipairs(o.Presets or {}) do
		el:AddPreset(c)
	end

	fmtBtn.Activated:Connect(function()
		fmtIndex = fmtIndex % #formats + 1
		fmtLabel.Text = formats[fmtIndex]
		update(false)
	end)
	input.FocusLost:Connect(function()
		local str = input.Text
		local ok, col = pcall(function()
			if str:find(",") then
				local r, g, b = str:match("(%d+)%D+(%d+)%D+(%d+)")
				return Color3.fromRGB(tonumber(r), tonumber(g), tonumber(b))
			end
			return Color3.fromHex((str:gsub("#", "")))
		end)
		if ok and col then
			h, s, v = col:ToHSV()
			update(true)
		else
			update(false)
		end
	end)

	local function apply(p)
		if dragTarget == sv then
			local a, z = sv.AbsolutePosition, sv.AbsoluteSize
			s = math.clamp((p.X - a.X) / z.X, 0, 1)
			v = 1 - math.clamp((p.Y - a.Y) / z.Y, 0, 1)
		elseif dragTarget == hue then
			local a, z = hue.AbsolutePosition, hue.AbsoluteSize
			h = math.clamp((p.X - a.X) / z.X, 0, 1)
		elseif dragTarget == alpha then
			local a, z = alpha.AbsolutePosition, alpha.AbsoluteSize
			el.Transparency = 1 - math.clamp((p.X - a.X) / z.X, 0, 1)
		end
		update(true)
	end
	for _, target in ipairs({ sv, hue, alpha }) do
		if target then
			target.InputBegan:Connect(function(input2)
				if isPress(input2) then
					dragTarget = target
					apply(pointer(input2))
				end
			end)
		end
	end
	window:_conn(UserInputService.InputChanged:Connect(function(input2)
		if dragTarget and isMove(input2) then
			apply(pointer(input2))
		end
	end))
	window:_conn(UserInputService.InputEnded:Connect(function(input2)
		if dragTarget and isPress(input2) then
			dragTarget = nil
		end
	end))

	well.Activated:Connect(function()
		local idx = window:_popupIndexOf(popup)
		if idx then
			window:_closePopupAt(idx)
		else
			openPalettes[well] = syncPresets
			syncPresets()
			wellOpen = true
			renderWell()
			window:_openPopup(popup, well, "below-right", function()
				openPalettes[well] = nil
				wellOpen = false
				renderWell()
			end)
		end
	end)

	well.MouseButton2Click:Connect(function()
		window:ContextMenu({
			Width = 132, Compact = true, Temporary = true,
			Items = {
				{ Text = "Copy", Callback = function()
					copiedColor = el.Value
					copiedAlpha = hasAlpha and el.Transparency or nil
				end },
				{ Text = "Paste", Muted = copiedColor == nil, Callback = function()
					if copiedColor then
						el:Set(copiedColor, hasAlpha and copiedAlpha or nil)
					else
						window:Notify({ Title = "Paste", Content = "Copy a colour first." })
					end
				end },
			},
		}, well, "below-right")
	end)

	function el:Set(color, transparency, silent)
		if typeof(color) == "table" then
			transparency = color.Transparency or color[2]
			color = color.Color or color[1]
		end
		if typeof(color) == "string" then
			color = Color3.fromHex((color:gsub("#", "")))
		end
		if typeof(color) == "Color3" then
			h, s, v = color:ToHSV()
		end
		if transparency ~= nil then
			self.Transparency = math.clamp(transparency, 0, 1)
		end
		update(not silent)
	end
	function el:Get()
		return self.Value, self.Transparency
	end
	update(false, true)
	el.Swatch = well
	return el
end

function Container:AddColorPicker(o)
	o = o or {}
	local row, label, controls = self:_row(o)
	local el = buildColorPicker(self, controls, o, 10)
	el.Row, el.Label, el.Controls = row, label, controls
	el:_register()
	return el
end

function Element:AddColorPicker(o)
	o = o or {}
	o.Name = o.Name or self.Options.Name
	local el = buildColorPicker(self.Container, self.Controls, o, 1)
	el.Row = nil
	el:_register()
	return el
end

--------------------------------------------------------------------------------
-- Keybind
--------------------------------------------------------------------------------

local SHORT_KEYS = {
	MouseButton1 = "MB1",
	MouseButton2 = "MB2",
	MouseButton3 = "MB3",
	LeftShift = "LSHIFT",
	RightShift = "RSHIFT",
	LeftControl = "LCTRL",
	RightControl = "RCTRL",
	LeftAlt = "LALT",
	RightAlt = "RALT",
	Return = "ENTER",
	Backspace = "BACK",
}

local function keyName(key)
	if key == nil then
		return "NONE"
	end
	local n = key.Name
	return SHORT_KEYS[n] or string.upper(n)
end

local function toKey(v)
	if typeof(v) == "EnumItem" then
		return v
	end
	if type(v) == "string" then
		local ok, k = pcall(function()
			return Enum.KeyCode[v]
		end)
		if ok and k then
			return k
		end
		ok, k = pcall(function()
			return Enum.UserInputType[v]
		end)
		if ok and k then
			return k
		end
	end
	return nil
end

-- Hotkey sources feed the Hotkeys widget. Each returns a list of
-- { Id, Name, Key = KeyCode/UserInputType or nil, Mode, Active } entries.
local function addHotkeysource(window, fn)
	window._Hotkeysources = window._Hotkeysources or {}
	table.insert(window._Hotkeysources, fn)
end

local function buildKeybind(container, controls, o, layoutOrder)
	local window = container.Window
	local el = Element.new(container, "Keybind", o)
	el.Value = toKey(o.Default)
	el.Mode = o.Mode or "Toggle" -- Toggle | Hold | Always
	el.State = el.Mode == "Always"

	local pill = create("TextButton", {
		Name = "Keybind",
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.fromOffset(0, 22),
		AutomaticSize = Enum.AutomaticSize.X,
		Theme = { BackgroundColor3 = "Control" },
		LayoutOrder = layoutOrder or 3,
		Parent = controls,
	}, {
		padding(8, 0, 8, 0),
		list(Enum.FillDirection.Horizontal, 0, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Center),
	})
	local pillBody = surface(pill, 7, "Inset")
	
	local label = txt({
		Text = keyName(el.Value),
		TextSize = 11,
		FontFace = F(W.SemiBold),
		Theme = { TextColor3 = "SubText" },
		-- The layout centres the fitted label. Centring the text again shifts
		-- odd-width labels one pixel to the right.
		TextXAlignment = Enum.TextXAlignment.Left,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromScale(0, 1),
		Parent = pillBody,
	})
	-- Centre the capitals like the format selector. Periods sit on the
	-- baseline, so use the symmetric dots icon while capturing a key.
	padding(0, 0, 0, 2).Parent = label
	local dots = Icon("dots", 16, accentText(), pillBody)
	local listening = false
	local function setListening(v)
		if v and Lumen._cancelCapture then
			Lumen._cancelCapture()
		end
		if v == listening then
			return
		end
		listening = v
		Lumen._listening = (Lumen._listening or 0) + (v and 1 or -1)
	end
	local function render()
		label.Visible = not listening
		dots.Visible = listening
		if listening then
			dots.ImageColor3 = accentText()
			tweenStroke(pill, 0.15, Theme.Accent, 0.2)
		else
			label.Text = keyName(el.Value)
			tweenStroke(pill, 0.2, Theme.Stroke, Theme.StrokeTransparency)
			tween(label, 0.2, { TextColor3 = el.State and accentText() or Theme.SubText })
		end
	end
	onHoverEnter(pill, function()
		if not listening then
			tweenBg(pill, 0.15, Theme.ControlHover)
		end
	end)
	onHoverLeave(pill, function()
		tweenBg(pill, 0.2, Theme.Control)
	end)
	
	local function cancelCapture()
		setListening(false)
		if Lumen._cancelCapture == cancelCapture then
			Lumen._cancelCapture = nil
		end
		render()
	end
	pill.Destroying:Connect(function()
		setListening(false)
		if Lumen._cancelCapture == cancelCapture then
			Lumen._cancelCapture = nil
		end
	end)
	pill.Activated:Connect(function()
		setListening(true)
		Lumen._cancelCapture = cancelCapture
		render()
	end)
	pill.MouseButton2Click:Connect(function()
		if o.CaptureOnly or listening then
			return
		end
		-- right click cycles the mode
		local modes = { "Toggle", "Hold", "Always" }
		el.Mode = modes[(table.find(modes, el.Mode) or 1) % 3 + 1]
		el.State = el.Mode == "Always"
		if el._syncMode then
			el._syncMode()
		else
			el:_fire(el.State)
		end
		window:Notify({ Title = "Keybind mode", Content = (o.Name or "Keybind") .. ": " .. el.Mode, Duration = 1.5 })
		render()
	end)
	window:_tooltip(pill, o.Tooltip or (o.CaptureOnly and "Click, then press a key Â· Esc clears" or "Click to rebind Â· right-click for mode"))

	function el:Set(key, silent)
		if self.Mode == "Hold" and self.State then
			self.State = false
			self:_fire(false)
		end
		self.Value = toKey(key)
		render()
		if not silent and o.ChangedCallback then
			safeCall(o.ChangedCallback, self.Value)
		end
		if self.Flag then
			Lumen.Flags[self.Flag] = self.Value
		end
	end
	function el:GetState()
		return self.State
	end

	local function matches(input)
		if el.Value == nil then
			return false
		end
		if el.Value.EnumType == Enum.KeyCode then
			return input.KeyCode == el.Value
		end
		return input.UserInputType == el.Value
	end

	window:_conn(UserInputService.InputBegan:Connect(function(input)
		if listening then
			Lumen._lastCapture = input
			local key
			if input.UserInputType == Enum.UserInputType.Keyboard then
				key = input.KeyCode
				if key == Enum.KeyCode.Escape or key == Enum.KeyCode.Backspace then
					key = nil
				end
			elseif
				input.UserInputType == Enum.UserInputType.MouseButton2
				or input.UserInputType == Enum.UserInputType.MouseButton3
			then
				key = input.UserInputType
			elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
				if not inside(pill, pointer(input)) then
					-- clicking elsewhere cancels without changing the bind
					setListening(false)
					render()
				end
				return
			else
				return
			end
			setListening(false)
			-- the key that was just captured must not also trigger a bind
			Lumen._lastCapture = input
			el:Set(key)
			return
		end
		-- Capture handlers must finish before any bind consumes this input.
		task.defer(function()
			if o.CaptureOnly or (Lumen._listening or 0) > 0 or input == Lumen._lastCapture
				or not pill.Parent or UserInputService:GetFocusedTextBox() then
				return
			end
			if matches(input) then
				if el.Mode == "Toggle" then
					el.State = not el.State
				elseif el.Mode == "Hold" then
					el.State = true
				end
				render()
				el:_fire(el.State)
			end
		end)
	end))
	window:_conn(UserInputService.InputEnded:Connect(function(input)
		if el.Mode == "Hold" and matches(input) and el.State then
			el.State = false
			render()
			el:_fire(false)
		end
	end))

	window:_conn(UserInputService.WindowFocusReleased:Connect(function()
		cancelCapture()
		if el.Mode == "Hold" and el.State then
			el.State = false
			render()
			el:_fire(false)
		end
	end))

	el.Pill = pill
	render()
	return el
end

function Container:AddKeybind(o)
	o = o or {}
	local row, label, controls = self:_row(o)
	local el = buildKeybind(self, controls, o, 10)
	el.Row, el.Label, el.Controls = row, label, controls
	el:_register()
	-- capture-only fields (e.g. the Key row inside a switch's bind panel) aren't Hotkeys
	if o.Hotkeys ~= false and not o.CaptureOnly then
		addHotkeysource(self.Window, function()
			if el.Value == nil or not el.Row.Parent then
				return {}
			end
			return { { Id = el, Name = o.Name or "Keybind", Key = el.Value, Mode = el.Mode, Active = el.State == true } }
		end)
	end
	return el
end

-- Attach a keybind to a toggle: pressing the key flips the toggle.
function Element:AddKeybind(o)
	o = o or {}
	o.Name = o.Name or self.Options.Name
	local target = self
	local userCb = o.Callback
	local el
	o.Callback = function(state)
		if target.Kind == "Toggle" then
			if el and el.Mode ~= "Toggle" then
				target:Set(state)
			else
				target:Set(not target.Value)
			end
		end
		if userCb then
			userCb(state)
		end
	end
	el = buildKeybind(self.Container, self.Controls, o, 3)
	el._syncMode = function()
		if target.Kind == "Toggle" then
			target:Set(el.State)
		end
		if userCb then safeCall(userCb, el.State) end
	end
	el:_register()
	if o.Hotkeys ~= false then
		addHotkeysource(self.Container.Window, function()
			if el.Value == nil or (target.Row and not target.Row.Parent) then
				return {}
			end
			-- a key on a switch is "on" when the switch is, whatever the key's own state
			local active
			if target.Kind == "Toggle" then
				active = target.Value == true
			else
				active = el.State == true
			end
			return { { Id = el, Name = o.Name or "Keybind", Key = el.Value, Mode = el.Mode, Active = active } }
		end)
	end
	return el
end

--------------------------------------------------------------------------------
-- Options menu (right-click on a switch, slider or dropdown): key binds + Reset
-- A bind sets the element to its Value when its key is pressed:
--   Toggle mode - each press flips between Value and the opposite (switches) or
--                 the value it had before the bind kicked in (sliders, dropdowns)
--   Hold mode   - Value while the key is held, the previous value on release
--------------------------------------------------------------------------------

local function keyMatches(key, input)
	if key == nil then
		return false
	end
	if key.EnumType == Enum.KeyCode then
		return input.KeyCode == key
	end
	return input.UserInputType == key
end

local BIND_ROW = Theme.RowHeight -- same rows as every other settings popover

attachBindMenu = function(container, el, triggers)
	local window = container.Window
	local o = el.Options
	local kind = el.Kind -- "Toggle" | "Slider" | "Dropdown"
	el.Binds = {}
	local function same(a, b)
		if kind == "Dropdown" then
			return a ~= nil and b ~= nil and optText(a) == optText(b)
		elseif kind == "Slider" then
			return type(a) == "number" and type(b) == "number" and math.abs(a - b) < 1e-6
		end
		return a == b
	end
	local function resetValue()
		if kind == "Toggle" then
			return o.Default == true
		elseif kind == "Slider" then
			return math.clamp(o.Default or o.Min or 0, o.Min or 0, o.Max or 100)
		end
		local opts = el._getOptions and el._getOptions() or o.Options or o.Values or {}
		if o.Default ~= nil then
			return o.Default
		end
		return opts[1]
	end
	-- what a Toggle-mode bind goes back to on its second press
	local function offValue(b)
		if kind == "Toggle" then
			return not b.Value
		end
		if b._prev ~= nil and not same(b._prev, b.Value) then
			return b._prev
		end
		return resetValue()
	end
	local function valueText(v)
		if kind == "Slider" then
			return tostring(v) .. (o.Suffix or "")
		elseif kind == "Dropdown" then
			return v ~= nil and optText(v) or "-"
		end
		return v and "on" or "off"
	end
	addHotkeysource(window, function()
		local out = {}
		if el.Row and not el.Row.Parent then
			return out
		end
		for _, b in ipairs(el.Binds) do
			if b.Key then
				local name = o.Name or kind
				local active = el.Value == true
				if kind ~= "Toggle" then
					-- "Max distance 500 studs": on while the element sits at the bind's value
					name = name .. " " .. valueText(b.Value)
					active = same(el.Value, b.Value)
				end
				table.insert(out, { Id = b, Name = name, Key = b.Key, Mode = b.Mode, Active = active })
			end
		end
		return out
	end)
	local menuAt

	local function bindPanel(b)
		if b._panel and b._panel.Parent then
			return b._panel
		end
		local frame, body = makePopover(window, { Width = kind == "Slider" and 268 or 224 })
		local c = Container.new(window, body, nil, nil)
		c.RowHeight = BIND_ROW
		c:AddKeybind({
			Name = "Key",
			Default = b.Key,
			CaptureOnly = true,
			ChangedCallback = function(k)
				b.Key = k
				if b._valueLabel and b._valueLabel.Parent then
					b._valueLabel.Text = k and keyName(k) or "-"
				end
			end,
		})
		c:AddSegmented({
			Name = "Mode",
			Options = { "Toggle", "Hold" },
			Default = b.Mode,
			Callback = function(v)
				b.Mode = v
			end,
		})
		if kind == "Slider" then
			c:AddSlider({
				Name = "Value",
				Min = o.Min or 0,
				Max = o.Max or 100,
				Increment = o.Increment or o.Step or 1,
				Decimals = o.Decimals,
				Suffix = o.Suffix,
				Default = b.Value,
				Layout = "Inline",
				Width = 92,
				Binds = false,
				Tooltip = "Value the slider is set to while the bind is active",
				Callback = function(v)
					b.Value = v
				end,
			})
		elseif kind == "Dropdown" then
			c:AddDropdown({
				Name = "Value",
				Options = el._getOptions and el._getOptions() or o.Options or o.Values or {},
				Default = b.Value,
				Width = 116,
				Binds = false,
				Tooltip = "Option picked while the bind is active",
				Callback = function(v)
					b.Value = v
				end,
			})
		else
			c:AddToggle({
				Name = "Value",
				Default = b.Value,
				Binds = false,
				Tooltip = "State the switch is set to while the bind is active",
				Callback = function(v)
					b.Value = v
				end,
			})
		end
		c:AddButton({
			Name = "Remove bind",
			Icon = "x",
			Style = "Ghost",
			Height = 30,
			Callback = function()
				el:RemoveBind(b)
			end,
		})
		b._panel = frame
		return frame
	end

	local function openMenu(at, openBind)
		menuAt = at
		local items = {}
		for i, b in ipairs(el.Binds) do
			table.insert(items, {
				Text = #el.Binds > 1 and ("Bind " .. i) or "Bind",
				Icon = "dot",
				Value = b.Key and keyName(b.Key) or "-",
				-- Key row (first row, 5px panel padding) centred on this item
				PanelPlacement = { Side = true, Y = 5 + BIND_ROW / 2 },
				Panel = function()
					return bindPanel(b)
				end,
			})
		end
		table.insert(items, {
			Text = "New Bind",
			Icon = "plus",
			Muted = true,
			KeepOpen = true,
			Callback = function()
				local b = el:AddBind({ Mode = "Toggle", Value = kind == "Toggle" or el.Value })
				window:CloseAllPopups()
				task.delay(0.14, function()
					openMenu(menuAt, table.find(el.Binds, b))
				end)
			end,
		})
		table.insert(items, "-")
		table.insert(items, {
			Text = "Reset",
			Icon = "x",
			Callback = function()
				el:Set(resetValue())
			end,
		})
		local menu = window:ContextMenu({ Items = items, Width = 172, Compact = true, Temporary = true, OpenIndex = openBind }, at)
		for i, b in ipairs(el.Binds) do
			local item = menu:FindFirstChild(#el.Binds > 1 and ("Bind " .. i) or "Bind", true)
			b._valueLabel = item and item:FindFirstChild("Value", true)
		end
	end

	function el:AddBind(def)
		def = def or {}
		local b = {
			Key = toKey(def.Key),
			Mode = def.Mode == "Hold" and "Hold" or "Toggle",
			Value = def.Value,
		}
		if kind == "Toggle" then
			b.Value = def.Value ~= false
		elseif b.Value == nil then
			b.Value = el.Value
		end
		table.insert(self.Binds, b)
		return b
	end
	function el:RemoveBind(b)
		local i = table.find(self.Binds, b)
		if i then
			table.remove(self.Binds, i)
		end
		window:CloseAllPopups()
		if b._panel then
			task.delay(0.2, function()
				b._panel:Destroy()
			end)
		end
		if menuAt then
			task.delay(0.14, function()
				openMenu(menuAt)
			end)
		end
	end
	function el:SetBinds(list)
		for _, b in ipairs(self.Binds) do
			if b._panel then
				b._panel:Destroy()
			end
		end
		self.Binds = {}
		for _, def in ipairs(list or {}) do
			self:AddBind(def)
		end
	end
	function el:OpenOptions(at)
		openMenu(at or pointer())
	end

	-- buttons use their right-click; plain frames (slider / dropdown rows) watch MB2
	local lastOpen = 0
	local function trigger()
		local at = pointer()
		for _, child in ipairs(el.Controls:GetChildren()) do
			if child.Name == "Swatch" and child.Visible and inside(child, at) then
				return
			end
		end
		if os.clock() - lastOpen < 0.2 then
			return -- a row and the control on it both saw the same click
		end
		lastOpen = os.clock()
		openMenu(at)
	end
	for _, t in ipairs(triggers) do
		if t:IsA("GuiButton") then
			t.MouseButton2Click:Connect(trigger)
		else
			t.InputBegan:Connect(function(input)
				if input.UserInputType == Enum.UserInputType.MouseButton2 then
					trigger()
				end
			end)
		end
	end

	window:_conn(UserInputService.InputBegan:Connect(function(input)
		task.defer(function()
			if (el.Row and not el.Row.Parent) or #el.Binds == 0 or (Lumen._listening or 0) > 0 or input == Lumen._lastCapture then
				return
			end
			if UserInputService:GetFocusedTextBox() then
				return
			end
			for _, b in ipairs(el.Binds) do
				if keyMatches(b.Key, input) then
					if b.Mode == "Hold" then
						if not b._held then
							b._held, b._holdPrev = true, el.Value
							el:Set(b.Value)
						end
					elseif same(el.Value, b.Value) then
						el:Set(offValue(b))
					else
						b._prev = el.Value
						el:Set(b.Value)
					end
				end
			end
		end)
	end))
	window:_conn(UserInputService.WindowFocusReleased:Connect(function()
		for i = #el.Binds, 1, -1 do
			local b = el.Binds[i]
			if b._held then
				b._held = false
				el:Set(b._holdPrev)
			end
		end
	end))
	window:_conn(UserInputService.InputEnded:Connect(function(input)
		for _, b in ipairs(el.Binds) do
			if b._held and keyMatches(b.Key, input) then
				b._held = false
				el:Set(b._holdPrev)
			end
		end
	end))
end

--------------------------------------------------------------------------------
-- Textbox, labels, dividers
--------------------------------------------------------------------------------

function Container:AddTextbox(o)
	o = o or {}
	local el = Element.new(self, "Textbox", o)
	local full = o.Name == nil or o.Full
	local row, label, controls = self:_row(o, full and o.Name and 64 or nil)
	el.Row, el.Label, el.Controls = row, label, controls
	local box = create("Frame", {
		Name = "Textbox",
		Size = full and UDim2.new(1, -24, 0, 28) or UDim2.fromOffset(o.Width or 150, 26),
		Position = full and UDim2.new(0, 12, 0, o.Name and 30 or 4) or UDim2.new(),
		Theme = { BackgroundColor3 = "Control" },
		LayoutOrder = 10,
		Parent = full and row or controls,
	})
	surface(box, 8, "Inset")
	
	local x = 10
	if o.BoxIcon then
		local ic = Icon(o.BoxIcon, 13, Theme.SubText, box)
		ic.AnchorPoint = Vector2.new(0, 0.5)
		ic.Position = UDim2.new(0, 9, 0.5, 0)
		x = 28
	end
	local input = create("TextBox", {
		Text = o.Default or "",
		PlaceholderText = o.Placeholder or "",
		ClearTextOnFocus = o.ClearOnFocus == true,
		BackgroundTransparency = 1,
		FontFace = F(),
		TextSize = 12,
		Theme = { TextColor3 = "Text", PlaceholderColor3 = "Muted" },
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(x, 0),
		Size = UDim2.new(1, -x - 8, 1, 0),
		Parent = box,
	})
	input.Focused:Connect(function()
		tweenStroke(box, 0.15, Theme.Accent, 0.3)
	end)
	input.FocusLost:Connect(function(enter)
		tweenStroke(box, 0.2, Theme.Stroke, Theme.StrokeTransparency)
		local t = input.Text
		if o.Numeric then
			t = tonumber(t) or el.Value
			input.Text = tostring(t)
		end
		el.Value = t
		if enter or not o.EnterOnly then
			el:_fire(t)
		end
	end)
	if o.Live then
		input:GetPropertyChangedSignal("Text"):Connect(function()
			el.Value = input.Text
			el:_fire(input.Text)
		end)
	end
	function el:Set(v, silent)
		self.Value = v
		input.Text = tostring(v)
		if not silent then
			self:_fire(v)
		end
	end
	el.Value = o.Default or ""
	el.Input = input
	el:_register()
	return el
end
Container.AddInput = Container.AddTextbox

function Container:AddLabel(o)
	if type(o) == "string" then
		o = { Text = o }
	end
	local el = Element.new(self, "Label", o)
	local row, label = self:_row({ Name = o.Text, Icon = o.Icon, Tooltip = o.Tooltip }, o.Height or 30)
	themed[label] = o.Color == nil and { TextColor3 = "SubText" } or nil
	label.TextColor3 = o.Color or Theme.SubText
	label.TextSize = o.TextSize or 12
	label.RichText = true
	el.Row, el.Label = row, label
	return el
end

function Container:AddParagraph(o)
	o = o or {}
	local el = Element.new(self, "Paragraph", o)
	self._count += 1
	local row = create("Frame", {
		Name = "Paragraph",
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = self._count,
		Parent = self.Frame,
	}, { padding(12, 10, 12, 10), list(Enum.FillDirection.Vertical, 4) })
	if o.Title then
		el.Title = txt({
			Text = o.Title,
			FontFace = F(W.SemiBold),
			TextSize = 13,
			TextXAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, 0, 0, 16),
			Parent = row,
		})
	end
	el.Label = txt({
		Text = o.Content or o.Text or "",
		TextSize = 12,
		Theme = { TextColor3 = "SubText" },
		TextWrapped = true,
		RichText = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.new(1, 0, 0, 0),
		LayoutOrder = 2,
		Parent = row,
	})
	el.Row = row
	function el:Set(title, content)
		if content == nil then
			content, title = title, nil
		end
		if title and self.Title then
			self.Title.Text = title
		end
		self.Label.Text = content
	end
	return el
end

function Container:AddDivider()
	self._count += 1
	create("Frame", {
		Name = "Divider",
		Size = UDim2.new(1, -20, 0, 1),
		BorderSizePixel = 0,
		Theme = { BackgroundColor3 = "Divider" },
		BackgroundTransparency = 0.9,
		LayoutOrder = self._count,
		Parent = self.Frame,
	})
end

--------------------------------------------------------------------------------
-- Tabs & sections
--------------------------------------------------------------------------------

local Tab = {}
Tab.__index = Tab

function Tab:AddSection(o)
	if type(o) == "string" then
		o = { Title = o }
	end
	o = o or {}
	local side = o.Side
	local col
	if self.Columns == 1 then
		col = self._cols[1]
	elseif side == "Right" or side == 2 then
		col = self._cols[2]
	elseif side == "Left" or side == 1 then
		col = self._cols[1]
	else
		-- auto: alternate left / right
		self._autoSide = ((self._autoSide or 0) % 2) + 1
		col = self._cols[self._autoSide]
	end
	self._sections += 1
	local holder = create("Frame", {
		Name = o.Title or "Section",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = self._sections,
		Parent = col,
	}, { list(Enum.FillDirection.Vertical, 7) })
	if o.Title then
		local header = create("Frame", {
			Name = "Header",
			Size = UDim2.new(1, 0, 0, 14),
			BackgroundTransparency = 1,
			Parent = holder,
		})
		txt({
			Text = string.upper(o.Title),
			TextSize = 11,
			FontFace = F(W.SemiBold),
			Theme = { TextColor3 = "Muted" },
			TextXAlignment = Enum.TextXAlignment.Left,
			Position = UDim2.fromOffset(4, 0),
			Size = UDim2.new(1, -4, 1, 0),
			Parent = header,
		})
	end
	local card = create("Frame", {
		Name = "Card",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Theme = { BackgroundColor3 = "Card", BackgroundTransparency = "CardTransparency" },
		LayoutOrder = 2,
		Parent = holder,
	}, { padding(4, 4, 4, 4), list(Enum.FillDirection.Vertical, 0) })
	local body = surface(card, 14, true)
	-- The window already blurs the scene. A second blur here can sample
	-- past the window edge and brighten the outside column.
	-- Outline like Iridium's: a crisp 1px squircle stroke on all four sides
	-- (about +10 over the card at the top, +7 at the sides and bottom), drawn
	-- above the fill and the inset shading so it never gets covered.
	local ring = card:FindFirstChild("SquircleStroke")
	if ring then
		themed[ring] = { ImageColor3 = "Stroke", ImageTransparency = "CardStrokeTransparency" }
		ring.ImageTransparency = Theme.CardStrokeTransparency
		ring.ZIndex = 2
	else
		ring = card:FindFirstChildOfClass("UIStroke")
		themed[ring] = { Color = "Stroke", Transparency = "CardStrokeTransparency" }
		ring.Transparency = Theme.CardStrokeTransparency
	end
	create("UIGradient", {
		Rotation = 90,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.25, 0.2),
			NumberSequenceKeypoint.new(1, 0.3),
		}),
		Parent = ring,
	})
	if Theme.CardShadow then
		surfaceShadow(card, BLACK, 0.8, 8, -2, true)
		-- drop shadow, pulled in at the sides and pushed down
		pcall(function()
			create("UIShadow", {
				Name = "DropShadow",
				Color = BLACK,
				Transparency = 0.7,
				BlurRadius = UDim.new(0, 22),
				Spread = UDim2.fromOffset(-12, -10),
				Offset = UDim2.fromOffset(0, 14),
				ShowBehindParent = false,
				Parent = card,
			})
		end)
	end
	local c = Container.new(self.Window, body, self, holder)
	c.SectionFrame = holder
	function c:SetVisible(v, instant)
		v = v ~= false
		self.Hidden = not v
		setShown(holder, v, self.Window, instant)
		return self
	end
	function c:Hide(instant)
		return self:SetVisible(false, instant)
	end
	function c:Show(instant)
		return self:SetVisible(true, instant)
	end
	return c
end

--------------------------------------------------------------------------------
-- Window
--------------------------------------------------------------------------------

local Window = {}
Window.__index = Window

function Window:_conn(c)
	table.insert(self._conns, c)
	return c
end

-- Popups -----------------------------------------------------------------------

function Window:_popupIndexOf(frame)
	for i, p in ipairs(self._popups) do
		if p.Frame == frame then
			return i
		end
	end
	return nil
end

function Window:_closePopupAt(i)
	local p = table.remove(self._popups, i)
	if not p then
		return
	end
	-- close anything stacked above first
	while #self._popups >= i do
		self:_closePopupAt(#self._popups)
	end
	if p.Conn then
		p.Conn:Disconnect()
	end
	local f = p.Frame
	f.Interactable = false -- no clicks (and no hover states) while it fades out
	setBlur(f, false)
	-- fade + short slide; no UIScale so text never re-rasterizes mid-animation
	revealTokens[f] = nil
	local reveal = f:FindFirstChild("Reveal")
	if reveal then
		reveal.Enabled = false
	end
	if p.NoSlide then
		-- menus over their control just fade out, like macOS
		tween(f, 0.16, { GroupTransparency = 1 }, Enum.EasingStyle.Quad)
	elseif p.Fast then
		-- submenus being switched: a quick fade so the next one isn't waiting on it
		tween(f, 0.07, { GroupTransparency = 1 })
	else
		tween(f, 0.12, { GroupTransparency = 1 })
		tween(f, 0.12, { Position = f.Position - UDim2.fromOffset(0, 4) })
	end
	task.delay(p.NoSlide and 0.17 or (p.Fast and 0.08 or 0.13), function()
		if not self:_popupIndexOf(f) then
			f.Visible = false
		end
	end)
	if p.OnClose then
		safeCall(p.OnClose)
	end
	task.defer(refreshHover)
end

function Window:_closeAbove(index)
	for i = #self._popups, index + 1, -1 do
		self:_closePopupAt(i)
	end
end

function Window:CloseAllPopups()
	self:_closeAbove(0)
end

-- Everything here is in on-screen pixels (AbsolutePosition space); the result
-- is converted into the overlay's units, which are scaled by Window.Scale.
function Window:_place(frame, anchor, placement)
	local k = self.Scale or 1
	local vp = self.Gui.AbsoluteSize
	local origin = self.Overlay.AbsolutePosition -- (0, -inset) when the gui ignores the inset
	local size = frame.AbsoluteSize
	local x, y
	if typeof(anchor) == "Vector2" then
		x, y = anchor.X, anchor.Y
	else
		local ap, as = anchor.AbsolutePosition, anchor.AbsoluteSize
		if placement == "below" then
			x, y = ap.X, ap.Y + as.Y + 6 * k
			if y + size.Y > vp.Y - 8 then
				y = ap.Y - size.Y - 6 * k
			end
		elseif placement == "below-right" then
			x, y = ap.X + as.X - size.X, ap.Y + as.Y + 8 * k
			if y + size.Y > vp.Y - 8 then
				y = ap.Y - size.Y - 8 * k
			end
		elseif placement == "side" then
			x, y = ap.X + as.X + 10 * k, ap.Y - 8 * k
			if x + size.X > vp.X - 8 then
				x = ap.X - size.X - 10 * k
			end
		elseif placement == "side-up" then
			x, y = ap.X + as.X + 10 * k, ap.Y + as.Y - size.Y
		elseif placement == "above" then
			x, y = ap.X, ap.Y - size.Y - 8 * k
		elseif type(placement) == "table" and placement.Side then
			x, y = ap.X + as.X + 8 * k, ap.Y + as.Y / 2 - placement.Y * k
			if x + size.X > vp.X - 8 then
				x = ap.X - size.X - 8 * k
			end
		elseif type(placement) == "table" and placement.Over then
			x, y = ap.X + placement.X * k, ap.Y + as.Y / 2 - placement.Y * k
		else
			x, y = ap.X, ap.Y + as.Y + 6 * k
		end
	end
	x = math.clamp(x - origin.X, 8, math.max(8, vp.X - size.X - 8))
	y = math.clamp(y - origin.Y, 8, math.max(8, vp.Y - size.Y - 8))
	return UDim2.fromOffset(math.floor(x / k), math.floor(y / k))
end

-- Unfolds a CanvasGroup from `center` (0 = top, 0.5 = middle) with a soft edge by
-- animating a transparency mask; nothing is resized, so text stays crisp.
local function revealGroup(frame, center, duration)
	local g = frame:FindFirstChild("Reveal")
	if not g then
		g = create("UIGradient", { Name = "Reveal", Rotation = 90, Parent = frame })
	end
	local token = {}
	revealTokens[frame] = token
	local soft = 0.28
	local reach = math.max(center, 1 - center) + soft
	local N = 20 -- NumberSequence keypoint limit
	local t0 = os.clock()
	local function step()
		local a = math.clamp((os.clock() - t0) / duration, 0, 1)
		local e = 1 - (1 - a) ^ 4
		local r = e * reach
		local pts = table.create(N)
		for i = 0, N - 1 do
			local x = i / (N - 1)
			local d = math.abs(x - center)
			-- 0 inside r - soft, 1 beyond r, linear in between
			local v = math.clamp((d - (r - soft)) / soft, 0, 1)
			pts[i + 1] = NumberSequenceKeypoint.new(x, v)
		end
		g.Transparency = NumberSequence.new(pts)
		g.Enabled = true
		return a >= 1
	end
	step()
	local conn
	conn = RunService.RenderStepped:Connect(function()
		if revealTokens[frame] ~= token or step() then
			conn:Disconnect()
			if revealTokens[frame] == token then
				g.Enabled = false
			end
		end
	end)
end

function Window:_openPopup(frame, anchor, placement, onClose, opts)
	if self:_popupIndexOf(frame) then
		return
	end
	local parentIdx = 0
	if typeof(anchor) == "Instance" then
		for i = #self._popups, 1, -1 do
			if anchor:IsDescendantOf(self._popups[i].Frame) then
				parentIdx = i
				break
			end
		end
	end
	self:_closeAbove(parentIdx)
	frame.ZIndex = 10 + #self._popups
	frame.AnchorPoint = Vector2.new(0, 0)
	frame.Visible = true
	frame.Interactable = true
	frame.GroupTransparency = 1
	opts = opts or {}
	local revealing = opts.Reveal ~= nil
	-- blur fills the whole rect, so wait until the reveal has mostly finished
	setBlur(frame, true, revealing and 0.2 or 0.08)
	if revealing then
		revealGroup(frame, opts.Reveal, opts.RevealTime or 0.32)
	end
	local entry = { Frame = frame, Anchor = anchor, OnClose = onClose, NoSlide = opts.NoSlide, Fast = opts.Fast }
	table.insert(self._popups, entry)
	local function place(animate)
		if not self:_popupIndexOf(frame) then
			return
		end
		local target = self:_place(frame, anchor, placement)
		if animate then
			-- slide in from a few pixels above while fading
			-- (menus: a quick fade in place, no movement)
			frame.Position = target - UDim2.fromOffset(0, (entry.NoSlide or entry.Fast) and 0 or (revealing and 3 or 6))
			tween(frame, 0.3, { Position = target })
		elseif target ~= entry.Target then
			tween(frame, 0.12, { Position = target })
		end
		entry.Target = target
	end
	place(true)
	task.defer(place)
	entry.Conn = frame:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		place(false)
	end)
	tween(frame, (revealing or opts.Fast) and (opts.Fast and 0.12 or 0.16) or 0.18, { GroupTransparency = 0 }, revealing and Enum.EasingStyle.Quad or nil)
	-- anything the popup now covers stops looking hovered once it is solid enough
	task.delay(0.07, refreshHover)
end

-- Tooltips ---------------------------------------------------------------------

function Window:_tooltip(gui, text)
	if not text then
		return
	end
	local hovering = false
	onHoverEnter(gui, function()
		hovering = true
		local token = {}
		self._tipToken = token
		task.delay(0.45, function()
			if hovering and self._tipToken == token then
				self:_showTip(gui, type(text) == "function" and text() or text)
			end
		end)
	end)
	onHoverLeave(gui, function()
		hovering = false
		self._tipToken = nil
		self:_hideTip()
	end)
	gui.Destroying:Connect(function()
		hovering = false
		self:_hideTip()
	end)
end

function Window:_showTip(gui, text)
	local tip = self._tip
	self._tipLabel.Text = text
	local k = self.Scale or 1
	local w = textWidth(text, 12, W.Medium) + 22
	tip.Size = UDim2.fromOffset(w, 28)
	local sw, sh = w * k, 28 * k -- on-screen size (the tooltip carries the window's UIScale)
	local origin = self.Gui.AbsolutePosition
	local ap, as = gui.AbsolutePosition - origin, gui.AbsoluteSize
	local vp = self.Gui.AbsoluteSize
	local x, y = ap.X + as.X + 8 * k, ap.Y + as.Y / 2 - sh / 2
	if as.X > 140 * k or x + sw > vp.X - 8 then
		-- wide rows: show above, near the cursor
		local m = pointer() - origin
		x, y = m.X - sw / 2, ap.Y - sh - 6 * k
		if y < 8 then
			y = ap.Y + as.Y + 6 * k
		end
	end
	local target = UDim2.fromOffset(math.floor(math.clamp(x, 8, vp.X - sw - 8)), math.floor(math.clamp(y, 8, vp.Y - sh - 8)))
	tip.Position = target + UDim2.fromOffset(0, 4)
	tip.Visible = true
	setBlur(tip, true, 0.07)
	tween(tip, 0.15, { GroupTransparency = 0 })
	tween(tip, 0.2, { Position = target })
end

function Window:_hideTip()
	local tip = self._tip
	if not tip then
		return
	end
	setBlur(tip, false)
	tween(tip, 0.1, { GroupTransparency = 1 })
	task.delay(0.11, function()
		if tip.GroupTransparency >= 0.99 then
			tip.Visible = false
		end
	end)
end

-- Tabs -------------------------------------------------------------------------

function Window:AddCategory(name)
	if not self.SidebarEnabled then
		return
	end
	self._tabOrder += 1
	local label = txt({
		Name = "Category",
		Text = string.upper(name),
		TextSize = 11,
		FontFace = F(W.SemiBold),
		Theme = { TextColor3 = "Muted" },
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Bottom,
		Size = UDim2.new(1, 0, 0, self._tabOrder > 1 and 32 or 20),
		LayoutOrder = self._tabOrder,
		Parent = self._tabList,
	})
	create("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingBottom = UDim.new(0, 6), Parent = label })
end

function Window:AddTab(o)
	if type(o) == "string" then
		o = { Name = o }
	end
	o = o or {}
	if o.Category and o.Category ~= self._lastCategory then
		self._lastCategory = o.Category
		self:AddCategory(o.Category)
	end
	local tab = setmetatable({
		Window = self,
		Name = o.Name or "Tab",
		Columns = o.Columns or 2,
		_rows = {},
		_sections = 0,
	}, Tab)

	-- page
	local page = create("ScrollingFrame", {
		Name = tab.Name,
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = WHITE,
		ScrollBarImageTransparency = 0.85,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		Visible = false,
		Parent = self._pages,
	}, { padding(0, 14, 0, 30) }) -- room for the last card's drop shadow
	-- side padding lives on the column holder: UIPadding inside a ScrollingFrame
	-- does not shrink scale-sized children horizontally
	local cols = create("Frame", {
		Name = "Columns",
		Position = UDim2.fromOffset(16, 0),
		Size = UDim2.new(1, -32, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = page,
	}, { list(Enum.FillDirection.Horizontal, 14) })
	scaledCanvas(page, self.Scale, function()
		return cols.AbsoluteSize.Y
	end, 14 + 30, cols, "AbsoluteSize")
	tab._cols = {}
	for i = 1, tab.Columns do
		tab._cols[i] = create("Frame", {
			Name = "Column" .. i,
			Size = UDim2.new(1 / tab.Columns, -14 * (tab.Columns - 1) / tab.Columns, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			LayoutOrder = i,
			Parent = cols,
		}, { list(Enum.FillDirection.Vertical, 14) })
	end
	tab.Page = page

	-- button
	if self.SidebarEnabled then
		self._tabOrder += 1
		local btn = create("TextButton", {
			Name = tab.Name,
			Text = "",
			AutoButtonColor = false,
			Size = UDim2.new(1, 0, 0, 34),
			BackgroundColor3 = WHITE,
			BackgroundTransparency = 1,
			LayoutOrder = self._tabOrder,
			Parent = self._tabList,
		})
		surface(btn, 10)
		local x = 12
		if o.Icon then
			tab.IconInst = Icon(o.Icon, 16, Theme.SubText, btn)
			tab.IconInst.AnchorPoint = Vector2.new(0, 0.5)
			tab.IconInst.Position = UDim2.new(0, 12, 0.5, 0)
			x = 38
		end
		tab.Label = txt({
			Text = tab.Name,
			TextSize = 13,
			FontFace = F(W.Medium),
			Theme = { TextColor3 = "SubText" },
			TextXAlignment = Enum.TextXAlignment.Left,
			Position = UDim2.fromOffset(x, 0),
			Size = UDim2.new(1, -x - 8, 1, 0),
			Parent = btn,
		})
		tab.Button = btn
		onHoverEnter(btn, function()
			if self.ActiveTab ~= tab then
				tweenBg(btn, 0.15, nil, 0.986)
				tween(tab.Label, 0.15, { TextColor3 = Theme.Text })
			end
		end)
		onHoverLeave(btn, function()
			if self.ActiveTab ~= tab then
				tweenBg(btn, 0.2, nil, 1)
				tween(tab.Label, 0.2, { TextColor3 = Theme.SubText })
			end
		end)
		btn.Activated:Connect(function()
			self:SelectTab(tab)
		end)
	else
		local opt = self._topTabs:AddOption({ Text = tab.Name, Icon = o.Icon })
		tab._segIndex = #self._topTabs.Options
		opt.Tab = tab
		self._topTabs.Frame.Visible = #self._topTabs.Options > 1
	end

	table.insert(self.Tabs, tab)
	if not self.ActiveTab then
		self:SelectTab(tab, true)
	end
	return tab
end

function Window:SelectTab(tab, instant)
	if type(tab) == "number" then
		tab = self.Tabs[tab]
	end
	if not tab or self.ActiveTab == tab then
		return
	end
	local prev = self.ActiveTab
	self.ActiveTab = tab
	self:CloseAllPopups()
	if prev then
		prev.Page.Visible = false
		if prev.Button then
			tweenBg(prev.Button, 0.2, nil, 1)
			tween(prev.Label, 0.2, { TextColor3 = Theme.SubText })
			if prev.IconInst then
				paintIcon(prev.IconInst, Theme.SubText)
			end
		end
	end
	tab.Page.Visible = true
	if tab.Button then
		tweenBg(tab.Button, 0.2, nil, 0.978)
		tween(tab.Label, 0.2, { TextColor3 = Theme.Text })
		if tab.IconInst then
			paintIcon(tab.IconInst, Theme.Accent)
		end
	end
	if tab._segIndex then
		self._topTabs:Select(tab._segIndex, true)
	end
	if self._titleLabel and self.SidebarEnabled then
		self._titleLabel.Text = tab.Name
	end
	if self._searchBox and self._searchBox.Text ~= "" then
		self:_filter(self._searchBox.Text)
	end
	if not instant then
		tab.Page.Position = UDim2.fromOffset(0, 10)
		tween(tab.Page, 0.35, { Position = UDim2.fromOffset(0, 0) })
		self._cover.BackgroundTransparency = 0
		tween(self._cover, 0.3, { BackgroundTransparency = 1 })
	end
end

function Window:_filter(query)
	local tab = self.ActiveTab
	if not tab then
		return
	end
	query = string.lower(query or "")
	local holders = {}
	for _, r in ipairs(tab._rows) do
		if r.Row.Parent then
			local show = query == "" or (string.find(r.Text, query, 1, true) ~= nil)
			if r.Row:GetAttribute("Hidden") then
				show = false
			end
			r.Row.Visible = show
			if r.Holder then
				holders[r.Holder] = holders[r.Holder] or show
			end
		end
	end
	for holder, any in pairs(holders) do
		holder.Visible = any
	end
end

-- Top bar buttons --------------------------------------------------------------

function Window:AddTopbarButton(o)
	o = o or {}
	local btn = create("TextButton", {
		Name = o.Name or "TopbarButton",
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.fromOffset(30, 30),
		Theme = { BackgroundColor3 = "Control" },
		LayoutOrder = o.LayoutOrder or 5,
		Parent = self._actions,
	})
	surface(btn, 9, "Inset")
	local icon = Icon(o.Icon or "dot", o.IconSize or 15, Theme.SubText, btn)
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.fromScale(0.5, 0.5)
	buttonStates(btn, function(bs)
		tweenBg(btn, bs.press and 0.06 or 0.15, bs.press and Theme.Background or (bs.hover and Theme.ControlHover or Theme.Control))
		paintIcon(icon, bs.hover and Theme.Text or Theme.SubText)
	end)
	if o.Tooltip then
		self:_tooltip(btn, o.Tooltip)
	end
	btn.Activated:Connect(function()
		safeCall(o.Callback, btn)
	end)
	return btn
end

-- Context menu (profile menu) --------------------------------------------------

function Window:ContextMenu(def, anchor, placement)
	def = def or {}
	local frame = create("CanvasGroup", {
		Name = "ContextMenu",
		Size = UDim2.fromOffset(def.Width or 250, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Theme = { BackgroundColor3 = "Popup", BackgroundTransparency = "PopupTransparency" },
		Visible = false,
		Parent = self.Overlay,
	}, { def.Compact and padding(4, 7, 4, 7) or padding(6), list(Enum.FillDirection.Vertical, def.Compact and 1 or 2) })
	local itemH, iconS, textS = def.Compact and 28 or 34, def.Compact and 14 or 16, def.Compact and 12 or 13
	local menuBody = surface(frame, 16, true)
	blur(frame, true)

	if def.Header then
		local hd = def.Header
		local header = create("Frame", {
			Size = UDim2.new(1, 0, 0, 64),
			BackgroundTransparency = 1,
			LayoutOrder = 0,
			Parent = menuBody,
		})
		local x = 10
		if hd.Image then
			create("ImageLabel", {
				AnchorPoint = Vector2.new(0, 0.5),
				Position = UDim2.new(0, 8, 0.5, 0),
				Size = UDim2.fromOffset(42, 42),
				BackgroundColor3 = AVATAR_BG, -- neutral: themes never tint the picture
				Image = hd.Image,
				Parent = header,
			}, { corner("full") }):SetAttribute("LumenKeepColor", true)
			x = 62
		end
		txt({
			Text = hd.Title or "",
			FontFace = F(W.SemiBold),
			TextSize = 14,
			TextXAlignment = Enum.TextXAlignment.Left,
			Position = UDim2.fromOffset(x, 8),
			Size = UDim2.new(1, -x - 8, 0, 16),
			Parent = header,
		})
		if hd.Subtitle then
			txt({
				Text = hd.Subtitle,
				TextSize = 12,
				Theme = { TextColor3 = "SubText" },
				TextXAlignment = Enum.TextXAlignment.Left,
				Position = UDim2.fromOffset(x, 25),
				Size = UDim2.new(1, -x - 8, 0, 14),
				Parent = header,
			})
		end
		if hd.Link then
			local link = create("TextButton", {
				Text = hd.Link.Text or "Open",
				FontFace = F(W.Medium),
				TextSize = 12,
				TextColor3 = accentText(),
				BackgroundTransparency = 1,
				AutomaticSize = Enum.AutomaticSize.X,
				TextXAlignment = Enum.TextXAlignment.Left,
				Position = UDim2.fromOffset(x, 41),
				Size = UDim2.fromOffset(0, 14),
				Parent = header,
			})
			onHoverEnter(link, function()
				tween(link, 0.15, { TextColor3 = WHITE })
			end)
			onHoverLeave(link, function()
				tween(link, 0.2, { TextColor3 = accentText() })
			end)
			link.Activated:Connect(function()
				self:_closeAbove(0)
				safeCall(hd.Link.Callback)
			end)
		end
	end

	local subMenus = {}
	local openers = {}
	local builtSubs = {}
	for i, item in ipairs(def.Items or {}) do
		if item.Separator or item == "-" then
			create("Frame", {
				Size = UDim2.new(1, -12, 0, 1),
				BorderSizePixel = 0,
				BackgroundColor3 = WHITE,
				BackgroundTransparency = 0.94,
				LayoutOrder = i,
				Parent = menuBody,
			})
			continue
		end
		local b = create("TextButton", {
			Name = item.Text or "Item",
			Text = "",
			AutoButtonColor = false,
			Size = UDim2.new(1, 0, 0, itemH),
			BackgroundColor3 = WHITE,
			BackgroundTransparency = 1,
			LayoutOrder = i,
			Parent = menuBody,
		})
		surface(b, def.Compact and 8 or 10)
		local x = def.Compact and 10 or 12
		if item.Icon then
			local ic = Icon(item.Icon, iconS, item.Color or Theme.SubText, b)
			ic.AnchorPoint = Vector2.new(0, 0.5)
			ic.Position = UDim2.new(0, x, 0.5, 0)
			x += iconS + 12
		end
		txt({
			Text = item.Text or "",
			TextSize = textS,
			TextColor3 = item.Color or (item.Muted and Theme.SubText) or nil,
			TextXAlignment = Enum.TextXAlignment.Left,
			Position = UDim2.fromOffset(x, 0),
			Size = UDim2.new(1, -x - 10, 1, 0),
			Parent = b,
		})
		local right = create("Frame", {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -10, 0.5, 0),
			Size = UDim2.fromOffset(0, 20),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundTransparency = 1,
			Parent = b,
		}, { list(Enum.FillDirection.Horizontal, 6, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center) })
		if item.Value then
			txt({
				Name = "Value",
				Text = tostring(item.Value),
				TextSize = 12,
				Theme = { TextColor3 = "SubText" },
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromScale(0, 1),
				Parent = right,
			})
		end
		local hasSub = item.Submenu or item.Panel
		if hasSub then
			Icon("chevron-right", 9, Theme.SubText, right).LayoutOrder = 2
		end

		local sub
		local function openSub()
			if item.Panel then
				-- caller-built panel (any popup frame), opened beside the item
				sub = item.Panel()
				if sub and not self:_popupIndexOf(sub) then
					self:_openPopup(sub, b, item.PanelPlacement or "side", item.OnPanelClose, { Fast = true })
				end
				return
			end
			if not item.Submenu then
				return
			end
			if not sub then
				sub = self:ContextMenu({ Items = item.Submenu, Width = item.SubmenuWidth or 200 }, nil, nil)
				table.insert(builtSubs, sub)
			end
			if not self:_popupIndexOf(sub) then
				self:_openPopup(sub, b, "side", nil, { Fast = true })
			end
		end
		openers[i] = openSub
		subMenus[b] = true
		local hovered = false
		local function switchTo()
			-- hovering a sibling closes other submenus of this menu
			local idx = self:_popupIndexOf(frame)
			if not idx then
				return
			end
			local above = self._popups[idx + 1]
			if above and above.Anchor ~= b then
				self:_closeAbove(idx)
			end
			if hasSub then
				openSub()
			end
		end
		onHoverEnter(b, function()
			hovered = true
			tweenBg(b, 0.12, nil, 0.95)
			local idx = self:_popupIndexOf(frame)
			local above = idx and self._popups[idx + 1]
			-- hover intent: with another item's submenu open, only switch once the
			-- cursor rests here, so a diagonal move into that submenu doesn't close it
			local delay = (above and above.Anchor ~= b) and 0.1 or 0.03
			task.delay(delay, function()
				if not hovered or not b.Parent or not self:_popupIndexOf(frame) then
					return
				end
				local cur = self._popups[(self:_popupIndexOf(frame) or 0) + 1]
				if cur and cur.Anchor ~= b and inside(cur.Frame, pointer()) then
					return -- made it into the open submenu
				end
				switchTo()
			end)
		end)
		onHoverLeave(b, function()
			hovered = false
			tweenBg(b, 0.2, nil, 1)
		end)
		b.Activated:Connect(function()
			if hasSub then
				openSub()
				return
			end
			if not item.KeepOpen then
				self:_closeAbove(0)
			end
			safeCall(item.Callback)
		end)
	end

	if anchor then
		self:_openPopup(frame, anchor, placement or "below", function()
			safeCall(def.OnClose)
			if def.Temporary then
				-- one-off menus (rebuilt on every open) clean up after fading out
				task.delay(0.2, function()
					if not self:_popupIndexOf(frame) then
						frame:Destroy()
						for _, sm in ipairs(builtSubs) do
							sm:Destroy()
						end
					end
				end)
			end
		end)
		if def.OpenIndex and openers[def.OpenIndex] then
			task.delay(0.05, openers[def.OpenIndex])
		end
	end
	return frame
end

-- Theme editor -------------------------------------------------------------------

-- { key, label, has transparency }
-- Executor file system ---------------------------------------------------------
-- Configs, custom themes and the autoload choice are kept as files under
-- Lumen.Folder (default "Lumen") in the executor's workspace:
--   <Folder>/configs/<name>.json    Lumen:SaveConfig() output
--   <Folder>/themes/<name>.json     one custom theme each
--   <Folder>/theme.txt              the selected theme
--   <Folder>/autoload.txt           config to load on start
-- Without writefile & co. (plain Roblox) everything here is a no-op.
local function fsGlobal(name)
	local ok, v = pcall(function()
		return (getgenv and getgenv()[name]) or getfenv(0)[name]
	end)
	return ok and type(v) == "function" and v or nil
end
local FS = {
	write = fsGlobal("writefile"),
	read = fsGlobal("readfile"),
	isfile = fsGlobal("isfile"),
	isfolder = fsGlobal("isfolder"),
	makefolder = fsGlobal("makefolder"),
	list = fsGlobal("listfiles"),
	delete = fsGlobal("delfile"),
}
Lumen.FileSystem = FS.write and FS.read and FS.isfile and FS.isfolder and FS.makefolder and FS.list and true or false
Lumen.Folder = "Lumen"

local function fsCall(fn, ...)
	if not fn then
		return false
	end
	local args = table.pack(...)
	local ok, res = pcall(function()
		return fn(table.unpack(args, 1, args.n))
	end)
	if not ok then
		warn("[Lumen] file system: " .. tostring(res))
		return false
	end
	return true, res
end
-- file names: letters, digits, space, - and _ only (no dots, so no "..", no other extensions)
local function fsName(name)
	name = tostring(name or ""):gsub("[^%w%-_ ]", ""):gsub("^%s+", ""):gsub("%s+$", "")
	return string.sub(name, 1, 60)
end
local function fsPath(sub, name)
	local path = Lumen.Folder
	if sub then
		path ..= "/" .. sub
	end
	if name then
		path ..= "/" .. name
	end
	return path
end
local function fsEnsure(sub)
	if not Lumen.FileSystem then
		return false
	end
	local path = ""
	for part in string.gmatch(fsPath(sub), "[^/]+") do
		path = path == "" and part or path .. "/" .. part
		local ok, exists = fsCall(FS.isfolder, path)
		if not (ok and exists) then
			fsCall(FS.makefolder, path)
		end
	end
	return true
end
local function fsWrite(sub, file, text)
	if not fsEnsure(sub) then
		return false
	end
	return (fsCall(FS.write, fsPath(sub, file), text))
end
local function fsRead(sub, file)
	if not Lumen.FileSystem then
		return nil
	end
	local path = fsPath(sub, file)
	local ok, exists = fsCall(FS.isfile, path)
	if not (ok and exists) then
		return nil
	end
	local ok2, text = fsCall(FS.read, path)
	return ok2 and text or nil
end
local function fsDelete(sub, file)
	if not Lumen.FileSystem then
		return false
	end
	local path = fsPath(sub, file)
	local ok, exists = fsCall(FS.isfile, path)
	if ok and exists then
		return (fsCall(FS.delete, path))
	end
	return false
end
-- names (without .json) of the files in a subfolder, sorted
local function fsList(sub)
	local out = {}
	if not fsEnsure(sub) then
		return out
	end
	local ok, files = fsCall(FS.list, fsPath(sub))
	if ok and type(files) == "table" then
		for _, f in ipairs(files) do
			local n = tostring(f):match("([^/\\]+)%.json$")
			if n then
				table.insert(out, n)
			end
		end
	end
	table.sort(out, function(a, b)
		return a:lower() < b:lower()
	end)
	return out
end

-- Changes where the files go (a path inside the executor workspace, e.g. "MyHub/Lumen").
function Lumen:SetFolder(folder)
	folder = tostring(folder or ""):gsub("\\", "/"):gsub("%.%.", ""):gsub("^/+", ""):gsub("/+$", "")
	if folder ~= "" then
		self.Folder = folder
	end
end

local THEME_EDITABLE = {
	{ "Accent", "Accent" },
	{ "Background", "Background", true },
	{ "Sidebar", "Sidebar", true },
	{ "Card", "Sections", true },
	{ "Control", "Controls" },
	{ "ControlHover", "Controls (hover)" },
	{ "Segmented", "Segmented" },
	{ "Popup", "Popups", true },
	{ "Notification", "Notifications", true },
	{ "Widget", "Hotkeys", true },
	{ "WidgetChip", "Hotkeys chips" },
	{ "Text", "Text" },
	{ "SubText", "Secondary text" },
	{ "Muted", "Muted text" },
	{ "Stroke", "Outlines", true },
	{ "ToggleOff", "Switch (off)" },
	{ "Knob", "Switch knob" },
}
Lumen._themeEdits = {}

-- Applies theme patches at most once per frame (colour picker drags fire a lot).
local pendingTheme, themeFlushQueued = {}, false
local function queueTheme(patch)
	for k, v in pairs(patch) do
		pendingTheme[k] = v
		Lumen._themeEdits[k] = v
	end
	if themeFlushQueued then
		return
	end
	themeFlushQueued = true
	RunService.Heartbeat:Once(function()
		themeFlushQueued = false
		local p = pendingTheme
		pendingTheme = {}
		Lumen:SetTheme(p)
	end)
end

-- Themes: built-in presets plus custom ones the user makes in the panel. A theme is
-- a full set of the editable colours (and their transparencies) applied with
-- Lumen:SetTheme, so everything recolours live.
local themeKeys = {}
for _, def in ipairs(THEME_EDITABLE) do
	table.insert(themeKeys, def[1])
	if def[3] then
		table.insert(themeKeys, def[1] .. "Transparency")
	end
end
local function themeSnapshot()
	local t = {}
	for _, key in ipairs(themeKeys) do
		t[key] = Theme[key]
	end
	return t
end
local THEME_PRESETS = {
	{ "Lumen", {} },
	{ "Midnight", {
		Widget = Color3.fromRGB(16, 18, 24),
		WidgetChip = Color3.fromRGB(27, 30, 39),
		Accent = Color3.fromRGB(82, 140, 255),
		Background = Color3.fromRGB(9, 11, 17),
		Sidebar = Color3.fromRGB(15, 18, 26),
		Card = Color3.fromRGB(40, 46, 62),
		Control = Color3.fromRGB(24, 27, 36),
		ControlHover = Color3.fromRGB(33, 37, 49),
		Segmented = Color3.fromRGB(18, 21, 29),
		Popup = Color3.fromRGB(19, 22, 30),
		Notification = Color3.fromRGB(14, 16, 22),
		SubText = Color3.fromRGB(170, 178, 195),
		Muted = Color3.fromRGB(118, 126, 145),
		ToggleOff = Color3.fromRGB(38, 43, 55),
	} },
	{ "Rose", {
		Widget = Color3.fromRGB(22, 17, 19),
		WidgetChip = Color3.fromRGB(34, 28, 31),
		Accent = Color3.fromRGB(255, 107, 157),
		Background = Color3.fromRGB(14, 10, 12),
		Sidebar = Color3.fromRGB(24, 18, 21),
		Card = Color3.fromRGB(50, 40, 45),
		Control = Color3.fromRGB(31, 25, 28),
		ControlHover = Color3.fromRGB(42, 34, 38),
		Segmented = Color3.fromRGB(25, 20, 22),
		Popup = Color3.fromRGB(27, 21, 24),
		Notification = Color3.fromRGB(20, 15, 17),
		SubText = Color3.fromRGB(190, 176, 182),
		Muted = Color3.fromRGB(138, 122, 129),
		ToggleOff = Color3.fromRGB(53, 42, 47),
	} },
	{ "Mint", {
		Widget = Color3.fromRGB(16, 20, 19),
		WidgetChip = Color3.fromRGB(27, 33, 32),
		Accent = Color3.fromRGB(52, 199, 145),
		Background = Color3.fromRGB(9, 13, 12),
		Sidebar = Color3.fromRGB(17, 22, 21),
		Card = Color3.fromRGB(40, 48, 46),
		Control = Color3.fromRGB(24, 30, 29),
		ControlHover = Color3.fromRGB(33, 41, 39),
		Segmented = Color3.fromRGB(19, 24, 23),
		Popup = Color3.fromRGB(20, 25, 24),
		Notification = Color3.fromRGB(14, 18, 17),
		SubText = Color3.fromRGB(172, 186, 181),
		Muted = Color3.fromRGB(118, 133, 128),
		ToggleOff = Color3.fromRGB(38, 47, 45),
	} },
	{ "Amber", {
		Widget = Color3.fromRGB(22, 20, 16),
		WidgetChip = Color3.fromRGB(34, 31, 26),
		Accent = Color3.fromRGB(245, 158, 52),
		Background = Color3.fromRGB(14, 12, 9),
		Sidebar = Color3.fromRGB(24, 21, 17),
		Card = Color3.fromRGB(50, 45, 39),
		Control = Color3.fromRGB(31, 28, 23),
		ControlHover = Color3.fromRGB(42, 38, 32),
		Segmented = Color3.fromRGB(25, 22, 18),
		Popup = Color3.fromRGB(27, 24, 20),
		Notification = Color3.fromRGB(20, 18, 14),
		SubText = Color3.fromRGB(190, 182, 170),
		Muted = Color3.fromRGB(138, 129, 117),
		ToggleOff = Color3.fromRGB(52, 46, 39),
	} },
}
Lumen.Themes = {} -- { { Name, Colors, Custom } } in display order
Lumen.ThemeName = nil
local themeBase -- the colours Lumen had when the first window opened
local themeListeners = {}
local themesLoaded = false -- don't write the theme files back while reading them
local persistQueued = false
local function persistThemes()
	if not Lumen.FileSystem or not themesLoaded or persistQueued then
		return
	end
	persistQueued = true
	task.delay(0.4, function() -- picker drags change colours many times a second
		persistQueued = false
		local keep = {}
		for _, t in ipairs(Lumen.Themes) do
			if t.Custom then
				local file = fsName(t.Name)
				if file ~= "" then
					keep[file:lower()] = true
					local colors = {}
					for key, v in pairs(t.Colors) do
						colors[key] = typeof(v) == "Color3" and ("#" .. v:ToHex()) or v
					end
					fsWrite("themes", file .. ".json", HttpService:JSONEncode({ Name = t.Name, Colors = colors }))
				end
			end
		end
		for _, n in ipairs(fsList("themes")) do
			if not keep[n:lower()] then
				fsDelete("themes", n .. ".json")
			end
		end
		if Lumen.ThemeName then
			fsWrite(nil, "theme.txt", Lumen.ThemeName)
		end
	end)
end
local function themesChanged()
	for _, fn in ipairs(themeListeners) do
		task.spawn(fn)
	end
	persistThemes()
end
local function findTheme(name)
	for i, t in ipairs(Lumen.Themes) do
		if t.Name == name then
			return t, i
		end
	end
	return nil
end
local function syncThemePickers()
	for _, w in ipairs(Lumen.Windows) do
		for key, pk in pairs(w._themePickers or {}) do
			pk.El:Set(Theme[key], pk.TKey and Theme[pk.TKey] or nil, true)
		end
	end
end

-- Adds (or replaces) a theme. `colors` only needs the keys that differ from Lumen's
-- defaults. Custom themes can be edited, renamed and deleted in the panel.
function Lumen:AddTheme(name, colors, custom)
	local full = table.clone(themeBase or themeSnapshot())
	for key, v in pairs(colors or {}) do
		full[key] = v
	end
	local t = findTheme(name)
	if t then
		t.Colors, t.Custom = full, custom == true
	else
		t = { Name = name, Colors = full, Custom = custom == true }
		table.insert(self.Themes, t)
	end
	themesChanged()
	return t
end

local function seedThemes()
	if themeBase then
		return
	end
	themeBase = themeSnapshot()
	local existing = Lumen.Themes
	Lumen.Themes = {}
	for _, preset in ipairs(THEME_PRESETS) do
		Lumen:AddTheme(preset[1], preset[2])
	end
	for _, t in ipairs(existing) do -- themes added before the first window
		if not findTheme(t.Name) then
			table.insert(Lumen.Themes, t)
		end
	end
	Lumen.ThemeName = Lumen.ThemeName or "Lumen"
	-- custom themes saved by earlier sessions, then the theme that was selected
	for _, file in ipairs(fsList("themes")) do
		local text = fsRead("themes", file .. ".json")
		local ok, data = pcall(function()
			return HttpService:JSONDecode(text)
		end)
		if ok and type(data) == "table" and type(data.Colors) == "table" then
			local colors = {}
			for key, v in pairs(data.Colors) do
				if type(v) == "string" and v:sub(1, 1) == "#" then
					local okc, c = pcall(Color3.fromHex, v:sub(2))
					colors[key] = okc and c or nil
				elseif type(v) == "number" then
					colors[key] = v
				end
			end
			Lumen:AddTheme(type(data.Name) == "string" and data.Name or file, colors, true)
		end
	end
	themesLoaded = true
	local selected = fsRead(nil, "theme.txt")
	if selected and selected ~= Lumen.ThemeName and findTheme(selected) then
		task.defer(function()
				Lumen:ApplyTheme(selected)
		end)
	end
end

function Lumen:ApplyTheme(name)
	seedThemes()
	local t = findTheme(name)
	if not t then
		warn("[Lumen] ApplyTheme: no theme named " .. tostring(name))
		return false
	end
	self.ThemeName = t.Name
	table.clear(self._themeEdits)
	for key, v in pairs(t.Colors) do
		self._themeEdits[key] = v
	end
	self:SetTheme(table.clone(t.Colors))
	syncThemePickers()
	themesChanged()
	return true
end

function Lumen:RemoveTheme(name)
	local t, i = findTheme(name)
	if not t or not t.Custom then
		return false
	end
	table.remove(self.Themes, i)
	if self.ThemeName == name then
		self:ApplyTheme(self.Themes[1].Name)
	end
	themesChanged()
	return true
end

function Lumen:GetThemes()
	local out = {}
	for _, t in ipairs(self.Themes) do
		table.insert(out, t.Name)
	end
	return out
end

function Window:_themePanel()
	if self._themeFrame and self._themeFrame.Parent then
		return self._themeFrame
	end
	seedThemes()
	local window = self
	local frame, body = makePopover(self, { Width = 268, Title = "Theme" })
	frame.Name = "ThemeEditor"
	local k = self.Scale or 1
	local titleLabel = body:FindFirstChild("Title")
	local editing -- the custom theme open in the editor page

	local function page(name, order)
		return create("CanvasGroup", {
			Name = name,
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			LayoutOrder = order,
			Visible = order == 1,
			Parent = body,
		}, { list(Enum.FillDirection.Vertical, 0) })
	end
	local listPage, editPage = page("Themes", 1), page("Editor", 2)
	local function showPage(which)
		-- the button under the cursor may be on the page going away
		window._tipToken = nil
		window:_hideTip()
		for _, pg in ipairs({ listPage, editPage }) do
			local on = pg == which
			if on and not pg.Visible then
				pg.GroupTransparency = 1
				tween(pg, 0.18, { GroupTransparency = 0 })
			end
			pg.Visible = on
		end
		if titleLabel then
			titleLabel.Text = which == editPage and "EDIT THEME" or "THEME"
		end
	end

	local function iconButton(parent, icon, tip, onClick)
		local b = create("TextButton", {
			Name = icon,
			Text = "",
			AutoButtonColor = false,
			Size = UDim2.fromOffset(24, 24),
			BackgroundColor3 = WHITE,
			BackgroundTransparency = 1,
			ZIndex = 3,
			Parent = parent,
		})
		surface(b, 6)
		local ic = Icon(icon, 12, Theme.SubText, b)
		ic.AnchorPoint = Vector2.new(0.5, 0.5)
		ic.Position = UDim2.fromScale(0.5, 0.5)
		ic.ZIndex = 4
		buttonStates(b, function(st)
			tweenBg(b, 0.12, WHITE, st.press and 0.86 or (st.hover and 0.92 or 1))
			paintIcon(ic, st.hover and Theme.Text or Theme.SubText)
		end)
		b.Activated:Connect(onClick)
		window:_tooltip(b, tip)
		return b
	end

	-- list page -------------------------------------------------------------
	local rows = create("Frame", {
		Name = "List",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = 1,
		Parent = listPage,
	}, { list(Enum.FillDirection.Vertical, 1) })
	local openEditor

	local function buildRow(t, i)
		local selected = Lumen.ThemeName == t.Name
		local row = create("TextButton", {
			Name = t.Name,
			Text = "",
			AutoButtonColor = false,
			Size = UDim2.new(1, 0, 0, 34),
			BackgroundColor3 = WHITE,
			BackgroundTransparency = selected and 0.955 or 1,
			LayoutOrder = i,
			Parent = rows,
		})
		surface(row, 8)
		if selected then
			tweenBg(row, 0, WHITE, 0.955)
		end
		-- palette preview: background, sections, accent
		local prev = create("Frame", {
			Name = "Preview",
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 10, 0.5, 0),
			Size = UDim2.fromOffset(32, 14),
			BackgroundTransparency = 1,
			ZIndex = 2,
			Parent = row,
		})
		for j, key in ipairs({ "Background", "Card", "Accent" }) do
			create("Frame", {
				Position = UDim2.fromOffset((j - 1) * 9, 0),
				Size = UDim2.fromOffset(14, 14),
				BackgroundColor3 = t.Colors[key],
				ZIndex = 2 + j,
				Parent = prev,
			}, {
				create("UICorner", { CornerRadius = UDim.new(1, 0) }),
				create("UIStroke", { Color = WHITE, Transparency = 0.82, Thickness = 1 }),
			})
		end
		txt({
			Name = "Label",
			Text = t.Name,
			TextSize = 12,
			FontFace = F(selected and W.Medium or W.Regular),
			Theme = { TextColor3 = selected and "Text" or "SubText" },
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Position = UDim2.fromOffset(52, 0),
			Size = UDim2.new(1, -52 - (t.Custom and 86 or 36), 1, 0),
			ZIndex = 2,
			Parent = row,
		})
		local right = create("Frame", {
			Name = "Actions",
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -6, 0.5, 0),
			Size = UDim2.fromOffset(0, 24),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundTransparency = 1,
			ZIndex = 2,
			Parent = row,
		}, { list(Enum.FillDirection.Horizontal, 2, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center) })
		if t.Custom then
			iconButton(right, "edit", "Edit", function()
				openEditor(t)
			end).LayoutOrder = 1
			iconButton(right, "trash", "Delete", function()
				Lumen:RemoveTheme(t.Name)
			end).LayoutOrder = 2
		end
		local mark = create("Frame", {
			Name = "Selected",
			Size = UDim2.fromOffset(24, 24),
			BackgroundTransparency = 1,
			LayoutOrder = 3,
			ZIndex = 2,
			Parent = right,
		})
		if selected then
			local ic = Icon("check", 12, Theme.Accent, mark)
			ic.AnchorPoint = Vector2.new(0.5, 0.5)
			ic.Position = UDim2.fromScale(0.5, 0.5)
			ic.ZIndex = 3
			themed[ic] = { ImageColor3 = "Accent" }
		end
		buttonStates(row, function(st)
			local rest = selected and 0.955 or 1
			tweenBg(row, st.press and 0.06 or 0.15, WHITE, st.press and 0.9 or (st.hover and 0.94 or rest))
		end)
		row.Activated:Connect(function()
			if Lumen.ThemeName ~= t.Name then
				Lumen:ApplyTheme(t.Name)
			end
		end)
	end
	local function rebuild()
		for _, c in ipairs(rows:GetChildren()) do
			if c:IsA("GuiObject") then
				c:Destroy()
			end
		end
		for i, t in ipairs(Lumen.Themes) do
			buildRow(t, i)
		end
		if editing and not findTheme(editing.Name) then
			editing = nil
			showPage(listPage)
		end
	end
	table.insert(themeListeners, function()
		if frame.Parent then
			rebuild()
		end
	end)
	rebuild()

	local listFooter = Container.new(self, listPage, nil, nil)
	listFooter._count = 10
	listFooter:AddButton({
		Name = "New theme",
		Icon = "plus",
		Style = "Ghost",
		Height = 30,
		Callback = function()
			local n = 1
			while findTheme("Custom " .. n) do
				n += 1
			end
			local t = Lumen:AddTheme("Custom " .. n, themeSnapshot(), true)
			Lumen:ApplyTheme(t.Name)
			openEditor(t)
		end,
	})

	-- editor page -----------------------------------------------------------
	local head = create("Frame", {
		Name = "Head",
		Size = UDim2.new(1, 0, 0, 32),
		BackgroundTransparency = 1,
		LayoutOrder = 1,
		Parent = editPage,
	})
	local back = iconButton(head, "chevron-left", "Back", function()
		editing = nil
		showPage(listPage)
	end)
	back.AnchorPoint = Vector2.new(0, 0.5)
	back.Position = UDim2.new(0, 4, 0.5, 0)
	local field = create("Frame", {
		Name = "NameField",
		Theme = { BackgroundColor3 = "Control" },
		BackgroundTransparency = 0.35,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 34, 0.5, 0),
		Size = UDim2.new(1, -40, 0, 26),
		Parent = head,
	})
	local fieldBody = surface(field, 7, true)
	local nameBox = create("TextBox", {
		Name = "ThemeName",
		Text = "",
		PlaceholderText = "Theme name",
		ClearTextOnFocus = false,
		TextSize = 12,
		FontFace = F(W.Medium),
		Theme = { TextColor3 = "Text", PlaceholderColor3 = "Muted" },
		BackgroundTransparency = 1,
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 3,
		Parent = fieldBody,
	}, { padding(8, 0, 8, 0) })
	nameBox.FocusLost:Connect(function()
		if not editing then
			return
		end
		local new = (nameBox.Text:gsub("^%s+", ""):gsub("%s+$", ""))
		if new ~= "" and new ~= editing.Name and not findTheme(new) then
			if Lumen.ThemeName == editing.Name then
				Lumen.ThemeName = new
			end
			editing.Name = new
			themesChanged()
		end
		nameBox.Text = editing.Name
	end)

	local scroller = create("ScrollingFrame", {
		Name = "List",
		Size = UDim2.new(1, 0, 0, 300),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 2,
		ScrollBarImageColor3 = WHITE,
		ScrollBarImageTransparency = 0.8,
		CanvasSize = UDim2.new(),
		ScrollingDirection = Enum.ScrollingDirection.Y,
		LayoutOrder = 2,
		Parent = editPage,
	}, { list(Enum.FillDirection.Vertical, 0), padding(0, 0, 6, 0) })
	local layout = scroller:FindFirstChildOfClass("UIListLayout")
	local function fitCanvas()
		-- AutomaticCanvasSize ignores UIScale, so size the canvas from the layout
		local h = layout.AbsoluteContentSize.Y / k
		scroller.CanvasSize = UDim2.fromOffset(0, h)
		scroller.Size = UDim2.new(1, 0, 0, math.min(h, 300))
	end
	layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(fitCanvas)
	task.defer(fitCanvas)

	local c = Container.new(self, scroller, nil, nil)
	local pickers = {}
	for _, def in ipairs(THEME_EDITABLE) do
		local key, label, alpha = def[1], def[2], def[3]
		local tKey = key .. "Transparency"
		local el = c:AddColorPicker({
			Name = label,
			Default = Theme[key],
			Transparency = alpha and (Theme[tKey] or 0) or nil,
			Tooltip = key,
			Callback = function(color, t)
				local patch = { [key] = color }
				if alpha and t ~= nil then
					patch[tKey] = t
				end
				if editing then
					for pk, pv in pairs(patch) do
						editing.Colors[pk] = pv
					end
					persistThemes()
					if Lumen.ThemeName ~= editing.Name then
						Lumen.ThemeName = editing.Name
					end
				end
				queueTheme(patch)
				-- keep the preview dots in step (once a frame at most)
				if not window._themeRowsQueued then
					window._themeRowsQueued = true
					task.delay(0.15, function()
						window._themeRowsQueued = false
						rebuild()
					end)
				end
			end,
		})
		pickers[key] = { El = el, TKey = alpha and tKey }
	end

	local editFooter = Container.new(self, editPage, nil, nil)
	editFooter._count = 10
	editFooter:AddButton({
		Name = "Delete theme",
		Icon = "trash",
		Style = "Ghost",
		Height = 30,
		Callback = function()
			if editing then
				local name = editing.Name
				editing = nil
				showPage(listPage)
				Lumen:RemoveTheme(name)
			end
		end,
	})

	openEditor = function(t)
		editing = t
		if Lumen.ThemeName ~= t.Name then
			Lumen:ApplyTheme(t.Name)
		end
		nameBox.Text = t.Name
		for key, pk in pairs(pickers) do
			pk.El:Set(t.Colors[key], pk.TKey and t.Colors[pk.TKey] or nil, true)
		end
		scroller.CanvasPosition = Vector2.zero
		showPage(editPage)
	end
	frame:GetPropertyChangedSignal("Visible"):Connect(function()
		if not frame.Visible and editing then
			editing = nil
			showPage(listPage)
		end
	end)

	-- keep the swatches in sync when the theme changes from code / LoadConfig
	self._themePickers = pickers
	self._themeFrame = frame
	return frame
end

-- Opens the theme editor next to `anchor` (a GuiObject or screen position).
function Window:OpenThemeEditor(anchor)
	local f = self:_themePanel()
	self:_openPopup(f, anchor or pointer(), typeof(anchor) == "Instance" and "side" or "below")
	return f
end

-- Hotkeys widget -------------------------------------------------------------------
-- A HUD list of the keybinds in this window (Recurrence "Hotkeys" in Lumen's theme):
-- a header pill, then one row per bind with a key chip and a name chip. While the
-- menu is closed it lists the binds whose feature is on; while it's open it lists
-- every bind (inactive ones dimmed) and can be dragged. Dragging shows a faint grid
-- and accent guide lines, and snaps to screen edges/centres, the window and the grid.

local HUD_GRID, HUD_SNAP, HUD_MARGIN = 20, 7, 16

function Window:_hud()
	if self._hudGui and self._hudGui.Parent then
		return self._hudGui
	end
	local gui = create("ScreenGui", {
		Name = (self.Gui.Name or "Lumen") .. "HUD",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = self.Gui.DisplayOrder - 1, -- under the click GUI
		Parent = self.Gui.Parent,
	})
	pcall(function()
		gui.ScreenInsets = Enum.ScreenInsets.None
	end)
	-- guides layer (grid + snap lines), shown only while dragging
	local guides = create("CanvasGroup", {
		Name = "Guides",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		GroupTransparency = 1,
		Visible = false,
		ZIndex = 1,
		Parent = gui,
	})
	self._hudGui, self._hudGuides = gui, guides
	table.insert(Lumen._guis, gui)
	return gui
end

local function guideLine(parent, vertical, name)
	return create("Frame", {
		Name = name,
		Size = vertical and UDim2.new(0, 1, 1, 0) or UDim2.new(1, 0, 0, 1),
		Theme = { BackgroundColor3 = "Accent" },
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 3,
		Parent = parent,
	})
end

function Window:AddHotkeys(o)
	o = o or {}
	local window = self
	local gui = self:_hud()
	local guides = self._hudGuides
	local widget = { Name = o.Name or "Hotkeys" }
	-- Starstruck's keybind list in its backgroundless mode, in Lumen's chip style:
	-- only the title has a box (the header pill); the rows run under it from one
	-- edge of the header to the other, name chip on the left, key chip on the right.
	-- The header is as wide as the widest row (gliding to it), so a longer bind
	-- widens the header and the gap between the chips; nothing stretches. Rows ease
	-- in/out over DURATION, arriving ones slide in from the left.
	local M = 10 -- canvas margin so the glow isn't clipped
	local ROW, CHIP_H, HEADER_H, MIN_W, DURATION, SLIDE = 24, 20, 26, 120, 0.1, 12
	local function smooth(t)
		return t * t * (3 - 2 * t)
	end

	local start = o.Position or UDim2.fromOffset(HUD_MARGIN, 300)
	local frame = create("CanvasGroup", {
		Name = widget.Name,
		Position = start - UDim2.fromOffset(M, M),
		Size = UDim2.fromOffset(MIN_W + M * 2, HEADER_H + M * 2),
		BackgroundTransparency = 1,
		GroupTransparency = 1,
		Visible = false,
		ZIndex = 5,
		Parent = gui,
	})
	widget.Frame = frame
	local holder = create("TextButton", {
		Name = "Header",
		Text = "",
		AutoButtonColor = false,
		Position = UDim2.fromOffset(M, M),
		Size = UDim2.fromOffset(MIN_W, HEADER_H),
		Theme = { BackgroundColor3 = "Widget", BackgroundTransparency = "WidgetTransparency" },
		ZIndex = 2,
		Parent = frame,
	})
	local body = surface(holder, 9, true)
	pcall(function()
		create("UIShadow", {
			Name = "Glow",
			Color = BLACK,
			Transparency = 0.5,
			BlurRadius = UDim.new(0, 8),
			Spread = UDim2.fromOffset(1, 1),
			Offset = UDim2.fromOffset(0, 2),
			Parent = holder,
		})
	end)
	local title = create("Frame", {
		Name = "Title",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 0),
		Size = UDim2.fromOffset(0, HEADER_H),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		ZIndex = 3,
		Parent = body,
	}, { list(Enum.FillDirection.Horizontal, 7, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Center) })
	local titleLabel = txt({
		Text = o.Title or "Hotkeys",
		TextSize = 12,
		FontFace = F(W.SemiBold),
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, HEADER_H),
		LayoutOrder = 2,
		Parent = title,
	})

	local function chip(parent, name, weight, anchorRight)
		local c = create("Frame", {
			Name = name,
			AnchorPoint = Vector2.new(anchorRight and 1 or 0, 0),
			Position = UDim2.new(anchorRight and 1 or 0, 0, 0, 0),
			Size = UDim2.fromOffset(0, CHIP_H),
			AutomaticSize = Enum.AutomaticSize.X,
			Theme = { BackgroundColor3 = "WidgetChip", BackgroundTransparency = "WidgetTransparency" },
			Parent = parent,
		}, { padding(7, 0, 7, 0) })
		local b = surface(c, 6, true)
		local l = txt({
			Text = "",
			TextSize = 11,
			FontFace = F(weight),
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, CHIP_H),
			Parent = b,
		})
		return c, l
	end
	local function newRowUi()
		local row = create("CanvasGroup", {
			Name = "Bind",
			Size = UDim2.fromOffset(MIN_W, CHIP_H),
			BackgroundTransparency = 1,
			GroupTransparency = 1,
			Parent = frame,
		})
		local _, name = chip(row, "Name", W.Regular, true)
		local _, tag = chip(row, "Key", W.SemiBold, false)
		return { Row = row, Name = name, Tag = tag }
	end
	-- the header has to fit its own title too
	local function headerNeed()
		return textWidth(o.Title or "Hotkeys", 12, W.SemiBold) + 30
	end

	local entries = {} -- in order of arrival
	local byId = {}
	local progress, wanted, withMenu = 0, false, false
	local width, targetWidth = MIN_W, MIN_W
	local headW

	-- per frame: advance (starstruck's advance/smooth/glide), then lay out
	local animConn
	local function advance(p, target, dt)
		local d = dt / DURATION
		if p < target then
			return math.min(target, p + d)
		end
		return math.max(target, p - d)
	end
	local function step(dt)
		local moving = false
		for i = #entries, 1, -1 do
			local en = entries[i]
			local np = advance(en.Progress, en.Live and 1 or 0, dt)
			moving = moving or np ~= en.Progress
			en.Progress = np
			if not en.Live and en.Progress == 0 then
				en.Ui.Row:Destroy()
				byId[en.Id] = nil
				table.remove(entries, i)
			end
		end
		local np = advance(progress, wanted and 1 or 0, dt)
		moving = moving or np ~= progress
		progress = np
		if progress == 0 then
			for _, en in ipairs(entries) do
				en.Ui.Row:Destroy()
			end
			table.clear(entries)
			table.clear(byId)
		end

		-- rows on their way out no longer hold the header open
		targetWidth = MIN_W
		local total = 0
		for _, en in ipairs(entries) do
			total += smooth(en.Progress)
			if en.Live then
				targetWidth = math.max(targetWidth, en.Need)
			end
		end
		targetWidth = math.max(targetWidth, headW)
		local nw = width + (targetWidth - width) * math.min(1, dt * 16)
		if math.abs(targetWidth - nw) < 0.5 then
			nw = targetWidth
		end
		moving = moving or nw ~= width
		width = nw
		local w = math.floor(width + 0.5)
		local h = math.floor(HEADER_H + total * ROW + 0.5)
		holder.Size = UDim2.fromOffset(w, HEADER_H)
		frame.Size = UDim2.fromOffset(w + M * 2, h + M * 2)
		-- following the menu means its straight fade; on its own it eases
		frame.GroupTransparency = 1 - (withMenu and progress or smooth(progress))
		frame.Visible = progress > 0

		-- rows run from one edge of the header to the other
		local offset = 0
		for _, en in ipairs(entries) do
			local here = smooth(en.Progress)
			local sliding = en.Live and wanted
			local left = sliding and math.floor((1 - here) * SLIDE) or 0
			en.Ui.Row.Position = UDim2.fromOffset(M - left, M + HEADER_H + (ROW - CHIP_H) + math.floor(offset))
			en.Ui.Row.Size = UDim2.fromOffset(w, CHIP_H)
			en.Ui.Row.GroupTransparency = 1 - here
			offset += ROW * here
		end
		if not moving and animConn then
			animConn:Disconnect()
			animConn = nil
		end
	end
	local function kick()
		if not animConn then
			animConn = RunService.Heartbeat:Connect(step)
		end
	end

	local function gather()
		local out = {}
		for _, src in ipairs(window._Hotkeysources or {}) do
			local ok, list_ = pcall(src)
			if ok then
				for _, e in ipairs(list_) do
					table.insert(out, e)
				end
			end
		end
		return out
	end

	local function refresh()
		local editing = window.Visible and o.ShowAllWhileOpen ~= false
		local shown = {}
		for _, e in ipairs(gather()) do
			if e.Active or editing then
				table.insert(shown, e)
			end
		end
		local hideEmpty = o.HideWhenEmpty ~= false
		wanted = widget.Visible ~= false and (#shown > 0 or window.Visible or not hideEmpty)
		-- an empty list is only there for the menu, and comes and goes with it
		withMenu = #shown == 0 and window.Visible
		-- a list that is only now appearing arrives as one piece
		local appearing = progress == 0
		local live = {}
		for _, e in ipairs(shown) do
			local en = byId[e.Id]
			if not en then
				en = { Id = e.Id, Progress = appearing and 1 or 0, Ui = newRowUi() }
				table.insert(entries, en)
				byId[e.Id] = en
			end
			en.Live = true
			live[e.Id] = true
			local tag = e.Key and keyName(e.Key) or "-"
			if e.Mode == "Hold" then
				tag ..= " Â· hold"
			end
			if en.Tag ~= tag or en.NameText ~= e.Name then
				en.Tag, en.NameText = tag, e.Name
				en.Ui.Tag.Text = tag
				en.Ui.Name.Text = e.Name
				-- name + key chip + insets + breathing room (starstruck: name + tag + inset*2 + 18)
				-- name chip + key chip + breathing room (starstruck: name + tag + 18)
				en.Need = textWidth(e.Name, 11, W.Regular) + 14 + textWidth(tag, 11, W.SemiBold) + 14 + 18
			end
			if en.Active ~= e.Active then
				en.Active = e.Active
				local t = e.Active and 0 or 0.55
				tween(en.Ui.Name, 0.2, { TextTransparency = t })
				tween(en.Ui.Tag, 0.2, { TextTransparency = t, TextColor3 = e.Active and Theme.Text or Theme.SubText })
			end
		end
		for _, en in ipairs(entries) do
			if not live[en.Id] then
				en.Live = false
			end
		end
		headW = headW or headerNeed()
		if appearing and wanted then
			-- appearing: take the full width at once instead of gliding open
			local tw = math.max(MIN_W, headW)
			for _, en in ipairs(entries) do
				tw = math.max(tw, en.Need or MIN_W)
			end
			width = tw
		end
		kick()
	end
	widget.Refresh = refresh
	task.spawn(function()
		while frame.Parent do
			refresh()
			task.wait(0.1)
		end
	end)

	-- dragging + guides -------------------------------------------------------
	local grid
	local function buildGrid()
		if grid then
			return
		end
		grid = create("Frame", { Name = "Grid", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Parent = guides })
		local vp = gui.AbsoluteSize
		for x = HUD_GRID, vp.X, HUD_GRID do
			create("Frame", {
				Position = UDim2.fromOffset(x, 0),
				Size = UDim2.new(0, 1, 1, 0),
				BackgroundColor3 = WHITE,
				BackgroundTransparency = (x % (HUD_GRID * 5) == 0) and 0.9 or 0.965,
				BorderSizePixel = 0,
				Parent = grid,
			})
		end
		for y = HUD_GRID, vp.Y, HUD_GRID do
			create("Frame", {
				Position = UDim2.fromOffset(0, y),
				Size = UDim2.new(1, 0, 0, 1),
				BackgroundColor3 = WHITE,
				BackgroundTransparency = (y % (HUD_GRID * 5) == 0) and 0.9 or 0.965,
				BorderSizePixel = 0,
				Parent = grid,
			})
		end
	end
	local vLine = guideLine(guides, true, "GuideX")
	local hLine = guideLine(guides, false, "GuideY")

	local dragging, startPointer, startPos
	local function local_(v)
		return v - gui.AbsolutePosition
	end
	-- visible box (inside the margin), in HUD-local pixels
	local function box()
		return local_(frame.AbsolutePosition) + Vector2.new(M, M), frame.AbsoluteSize - Vector2.new(M * 2, M * 2)
	end
	local function snapAxis(pos, size, extent, others)
		local best, bestD, guide
		local function try(target, at)
			local d = math.abs(pos - target)
			if d <= HUD_SNAP and (not bestD or d < bestD) then
				best, bestD, guide = target, d, at
			end
		end
		try(HUD_MARGIN, HUD_MARGIN)
		try(extent - HUD_MARGIN - size, extent - HUD_MARGIN)
		try(math.floor(extent / 2 - size / 2), math.floor(extent / 2))
		for _, e in ipairs(others) do
			try(e - size, e)
			try(e, e)
		end
		if best then
			return best, guide
		end
		local g = math.floor(pos / HUD_GRID + 0.5) * HUD_GRID
		if math.abs(pos - g) <= HUD_SNAP - 2 then
			return g, nil
		end
		return pos, nil
	end
	local function showGuides(on)
		gui.DisplayOrder = on and window.Gui.DisplayOrder + 1 or window.Gui.DisplayOrder - 1
		if on then
			buildGrid()
			guides.Visible = true
			tween(guides, 0.18, { GroupTransparency = 0 })
		else
			tween(guides, 0.2, { GroupTransparency = 1 })
			task.delay(0.21, function()
				if not dragging then
					guides.Visible = false
				end
			end)
		end
	end
	local function setBox(x, y)
		frame.Position = UDim2.fromOffset(x - M, y - M)
	end
	local function onDrag(p)
		local vp = gui.AbsoluteSize
		local _, size = box()
		local x = startPos.X + (p.X - startPointer.X)
		local y = startPos.Y + (p.Y - startPointer.Y)
		x = math.clamp(x, 0, math.max(0, vp.X - size.X))
		y = math.clamp(y, 0, math.max(0, vp.Y - size.Y))
		local root = window.Root
		local rp, rs = local_(root.AbsolutePosition), root.AbsoluteSize
		local sx, gx = snapAxis(x, size.X, vp.X, { rp.X - 8, rp.X + rs.X + 8, rp.X, rp.X + rs.X })
		local sy, gy = snapAxis(y, size.Y, vp.Y, { rp.Y, rp.Y + rs.Y })
		setBox(sx, sy)
		vLine.Position = UDim2.fromOffset(gx or 0, 0)
		hLine.Position = UDim2.fromOffset(0, gy or 0)
		tween(vLine, 0.12, { BackgroundTransparency = gx and 0.25 or 1 })
		tween(hLine, 0.12, { BackgroundTransparency = gy and 0.25 or 1 })
	end
	local function beginDrag(input)
		if not window.Visible or not isPress(input) then
			return
		end
		dragging = true
		startPointer = pointer(input)
		startPos = box()
		showGuides(true)
	end
	holder.InputBegan:Connect(beginDrag)
	self:_conn(UserInputService.InputChanged:Connect(function(input)
		if dragging and isMove(input) then
			onDrag(pointer(input))
		end
	end))
	self:_conn(UserInputService.InputEnded:Connect(function(input)
		if dragging and isPress(input) then
			dragging = false
			vLine.BackgroundTransparency, hLine.BackgroundTransparency = 1, 1
			showGuides(false)
			if o.Moved then
				safeCall(o.Moved, widget:GetPosition())
			end
		end
	end))
	local function editState()
		holder.Active = window.Visible
		if not window.Visible and dragging then
			dragging = false
			showGuides(false)
		end
		refresh()
	end
	window._hudEditStates = window._hudEditStates or {}
	table.insert(window._hudEditStates, editState)
	editState()

	function widget:SetVisible(v)
		widget.Visible = v
		refresh()
	end
	function widget:SetPosition(pos)
		if typeof(pos) == "UDim2" then
			frame.Position = pos - UDim2.fromOffset(M, M)
		else
			setBox(pos.X, pos.Y)
		end
	end
	function widget:GetPosition()
		local p = box()
		return Vector2.new(p.X, p.Y)
	end
	function widget:Destroy()
		if animConn then
			animConn:Disconnect()
		end
		frame:Destroy()
	end
	window._widgets = window._widgets or {}
	window._widgets[widget.Name] = widget
	return widget
end

-- Notifications ----------------------------------------------------------------

local NOTIF_H, NOTIF_GAP, NOTIF_MAX_W = 30, 6, 440

function Window:Notify(o)
	-- compact one-line toast (Neverlose "Nontification" look in Lumen's theme):
	-- faded accent bar, icon, optional bold title, message. Stacks bottom-left.
	o = o or {}
	local duration = o.Duration or 4
	local left = self._notifsLeft
	local slide = left and -24 or 24
	self._notifCount = (self._notifCount or 0) + 1
	local wrap = create("Frame", {
		Name = "Notification",
		Size = UDim2.new(1, 0, 0, NOTIF_H),
		BackgroundTransparency = 1,
		LayoutOrder = self._notifCount, -- bottom-aligned list: newest sits at the bottom
		Parent = self._notifs,
	})
	-- the CanvasGroup carries an 8px margin so the glow around the pill isn't clipped
	local M = 8
	local card = create("CanvasGroup", {
		AnchorPoint = Vector2.new(left and 0 or 1, 0),
		Position = UDim2.new(left and 0 or 1, slide + (left and -M or M), 0, -M),
		Size = UDim2.fromOffset(0, NOTIF_H + M * 2),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		GroupTransparency = 1,
		Parent = wrap,
	}, { padding(M) })
	local pill = create("Frame", {
		Name = "Pill",
		Size = UDim2.fromOffset(0, NOTIF_H),
		AutomaticSize = Enum.AutomaticSize.X,
		Theme = { BackgroundColor3 = "Notification", BackgroundTransparency = "NotificationTransparency" },
		Parent = card,
	}, {
		padding(12, 0, 14, 0),
		list(Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center),
	})
	local body = surface(pill, 9, true)
	pcall(function()
		create("UIShadow", {
			Name = "Glow",
			Color = BLACK,
			Transparency = 0.45,
			BlurRadius = UDim.new(0, 10),
			Spread = UDim2.fromOffset(2, 2),
			Offset = UDim2.fromOffset(0, 2),
			Parent = pill,
		})
	end)
	create("Frame", {
		Name = "Indicator",
		AnchorPoint = Vector2.new(0, 0.5),
		-- 1:1 with the Recurrence "Color Indicator": 2x21, grey-blue, same gradient stops
		Position = UDim2.new(0, 0, 0.5, 0),
		Size = UDim2.fromOffset(2, 21),
		BackgroundColor3 = o.Color or Theme.NotificationIndicator,
		BorderSizePixel = 0,
		ZIndex = 3,
		Parent = pill,
	}, {
		corner(1),
		create("UIGradient", {
			Rotation = 90,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.1, 1),
				NumberSequenceKeypoint.new(0.42308, 0),
				NumberSequenceKeypoint.new(0.60096, 0),
				NumberSequenceKeypoint.new(0.9, 1),
				NumberSequenceKeypoint.new(1, 1),
			}),
		}),
	})
	if o.Icon ~= false then
		local ic = Icon(o.Icon or "bell", 14, o.Color or Theme.Text, body)
		ic.LayoutOrder = 1
	end
	local function label(text, order, props)
		local l = txt({
			Text = text,
			TextSize = 12,
			RichText = true,
			TextWrapped = false,
			TextTruncate = Enum.TextTruncate.AtEnd,
			TextXAlignment = Enum.TextXAlignment.Left,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, NOTIF_H),
			LayoutOrder = order,
			Parent = body,
		})
		for k, v in pairs(props) do
			l[k] = v
		end
		create("UISizeConstraint", { MaxSize = Vector2.new(NOTIF_MAX_W, math.huge), Parent = l })
		return l
	end
	local message = o.Content or o.Text
	if o.Title then
		label(o.Title, 2, { FontFace = F(W.SemiBold) })
	end
	if message then
		local l = label(message, 3, {})
		if o.Title then
			l.TextColor3 = Theme.SubText
			themed[l] = { TextColor3 = "SubText" }
		end
	end

	tween(card, 0.4, { Position = UDim2.new(left and 0 or 1, left and -M or M, 0, -M), GroupTransparency = 0 })
	local closed = false
	local function close()
		if closed then
			return
		end
		closed = true
		tween(card, 0.25, { Position = UDim2.new(left and 0 or 1, slide + (left and -M or M), 0, -M), GroupTransparency = 1 }, Enum.EasingStyle.Quint, Enum.EasingDirection.In)
		task.delay(0.25, function()
			-- collapse the slot so the stack glides down; no size tween on the card itself
			tween(wrap, 0.22, { Size = UDim2.new(1, 0, 0, -NOTIF_GAP) })
			task.delay(0.23, function()
				wrap:Destroy()
			end)
		end)
	end
	task.delay(duration, close)
	card.InputBegan:Connect(function(input)
		if isPress(input) then
			close()
		end
	end)
	return { Close = close, Frame = card }
end

-- Visibility -------------------------------------------------------------------

function Window:SetVisible(visible)
	if visible == self.Visible then
		return
	end
	self.Visible = visible
	for _, fn in ipairs(self._hudEditStates or {}) do
		task.spawn(fn)
	end
	self:CloseAllPopups()
	self:_hideTip()
	-- Fade the whole window as one: Root is a plain Frame (a permanent CanvasGroup
	-- would clip its shadow and soften the text), so for the length of the fade it
	-- sits in a screen-sized CanvasGroup and goes back afterwards. No scaling.
	local root = self.Root
	local fader = self._fader
	if not fader then
		fader = create("CanvasGroup", {
			Name = "Fader",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			GroupTransparency = 1,
			Visible = false,
			ZIndex = root.ZIndex,
			Parent = self.Gui,
		})
		self._fader = fader
	end
	local token = {}
	self._fadeToken = token
	local rest = self._restPos or root.Position
	fader.Visible = true
	root.Parent = fader
	local function done()
		if self._fadeToken ~= token then
			return
		end
		root.Parent = self.Gui
		fader.Visible = false
		if not visible then
			root.Visible = false
			root.Position = rest
		end
	end
	if visible then
		fader.GroupTransparency = 1
		root.Position = rest + UDim2.fromOffset(0, 8)
		root.Visible = true
		tween(fader, 0.22, { GroupTransparency = 0 }, Enum.EasingStyle.Quad)
		tween(root, 0.35, { Position = rest })
		task.delay(0.36, done)
	else
		-- fade out in place
		tween(fader, 0.18, { GroupTransparency = 1 }, Enum.EasingStyle.Quad)
		task.delay(0.19, done)
	end
end

function Window:Toggle()
	self:SetVisible(not self.Visible)
end

function Window:Destroy()
	for _, c in ipairs(self._conns) do
		c:Disconnect()
	end
	self.Gui:Destroy()
	if self._hudGui then
		self._hudGui:Destroy()
	end
	if self._notifGui then
		self._notifGui:Destroy()
	end
	local i = table.find(Lumen.Windows, self)
	if i then
		table.remove(Lumen.Windows, i)
	end
end

function Window:SetTitle(title, subtitle)
	if self._brandTitle then
		self._brandTitle.Text = title
	end
	if subtitle and self._brandSub then
		self._brandSub.Text = subtitle
	end
end

-- A shallow, centered shadow gives structural dividers a recessed edge.
local function separator(parent, position, size)
	local line = create("Frame", {
		Name = "Separator",
		Position = position,
		Size = size,
		BorderSizePixel = 0,
		Theme = { BackgroundColor3 = "Divider" },
		BackgroundTransparency = 0.955,
		Parent = parent,
	})
	pcall(function()
		create("UIShadow", {
			BlurRadius = UDim.new(0, 4),
			Spread = UDim2.fromOffset(1, 1),
			Color = BLACK,
			Transparency = 0.87,
			Offset = UDim2.new(),
			ShowBehindParent = false,
			Parent = line,
		})
	end)
end

-- Construction -----------------------------------------------------------------

function Lumen:CreateWindow(o)
	o = o or {}
	if o.ConfigFolder then
		Lumen:SetFolder(o.ConfigFolder)
	end
	local self = setmetatable({
		Tabs = {},
		Visible = true,
		SidebarEnabled = o.Sidebar ~= false,
		_conns = {},
		_popups = {},
		_tabOrder = 0,
	}, Window)
	if o.Theme then
		Lumen:SetTheme(o.Theme)
	end
	if o.Font then
		Theme.FontFamily = o.Font
	end

	local sidebarW = self.SidebarEnabled and (o.SidebarWidth or Theme.SidebarWidth) or 0
	local size = o.Size or (self.SidebarEnabled and UDim2.fromOffset(780, 540) or UDim2.fromOffset(600, 520))

	local gui = create("ScreenGui", {
		Name = o.Name or "Lumen",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = o.DisplayOrder or 100,
	})
	-- Cover the whole screen (top bar and device notches included) so
	-- AbsolutePosition matches UserInputService:GetMouseLocation() everywhere.
	pcall(function()
		gui.ScreenInsets = Enum.ScreenInsets.None
		gui.ClipToDeviceSafeArea = false
	end)
	self.Gui = gui

	local root = create("Frame", {
		Name = "Root",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = o.Position or UDim2.fromScale(0.5, 0.5),
		Size = size,
		BackgroundTransparency = 1,
		Parent = gui,
	})
	self.Root = root
	self._restPos = root.Position
	self.Scale = o.Scale or 1
	if self.Scale ~= 1 then
		-- static only (never animated): scaled text animations jitter.
		-- Overlay, tooltip and notifications get the same scale further down.
		create("UIScale", { Scale = self.Scale, Parent = root })
	end

	local main = create("Frame", {
		Name = "Main",
		Size = UDim2.fromScale(1, 1),
		Theme = { BackgroundColor3 = "Background", BackgroundTransparency = "BackgroundTransparency" },
		ClipsDescendants = true,
		ZIndex = 1,
		Parent = root,
	})
	surface(main, Theme.WindowCorner + 2, true)
	local rim = main:FindFirstChild("SquircleStroke")
	if rim then
		-- The split sidebar/page fills otherwise cover the window edge.
		rim.ZIndex = 2
		edgeLighting(rim, 0.45)
	end
	blur(main)
	surfaceShadow(main, BLACK, 0.72, 24, 0)
	self.Main = main

	-- Sidebar ------------------------------------------------------------------
	if self.SidebarEnabled then
		local sidebar = create("Frame", {
			Name = "Sidebar",
			Size = UDim2.new(0, sidebarW, 1, 0),
			BackgroundTransparency = 1,
			Parent = main,
		})
		-- Crop two independent fills at the divider. Stacking translucent fills
		-- would make the sidebar darker than the page on bright backgrounds.
		local sideBg = create("Frame", {
			Name = "SidebarBackground",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			ClipsDescendants = true,
			ZIndex = 0,
			Parent = sidebar,
		})
		local pageBg = create("Frame", {
			Name = "PageBackground",
			Position = UDim2.fromOffset(sidebarW, 0),
			Size = UDim2.new(1, -sidebarW, 1, 0),
			BackgroundTransparency = 1,
			ClipsDescendants = true,
			ZIndex = 0,
			Parent = main,
		})
		local mainFill = main:FindFirstChild("SquircleFill")
		local sideFill
		if mainFill then
			sideFill = sliceImage("Tone", squircleImage(Theme.WindowCorner + 2), 0, sideBg)
			sideFill.ImageColor3 = Theme.Sidebar
			sideFill.ImageTransparency = Theme.SidebarTransparency
			themed[sideFill] = { ImageColor3 = "Sidebar", ImageTransparency = "SidebarTransparency" }
		else
			themed[main] = nil
			main.BackgroundTransparency = Theme.Blur and 0.99 or 1
			mainFill = create("Frame", {
				Theme = { BackgroundColor3 = "Background", BackgroundTransparency = "BackgroundTransparency" },
			}, { corner(Theme.WindowCorner + 2) })
			sideFill = create("Frame", {
				Name = "Tone",
				Theme = { BackgroundColor3 = "Sidebar", BackgroundTransparency = "SidebarTransparency" },
				Parent = sideBg,
			}, { corner(Theme.WindowCorner + 2) })
		end
		sideFill.Size = UDim2.new(1, (Theme.WindowCorner + 2) * 3, 1, 0)
		mainFill.Name = "Tone"
		mainFill.Position = UDim2.fromOffset(-sidebarW, 0)
		mainFill.Size = UDim2.new(1, sidebarW, 1, 0)
		mainFill.Parent = pageBg
		separator(sidebar, UDim2.new(1, 0, 0, 0), UDim2.new(0, 1, 1, 0))
		local brand = create("Frame", {
			Name = "Brand",
			Size = UDim2.new(1, 0, 0, 64),
			BackgroundTransparency = 1,
			Parent = sidebar,
		})
		local bx = 18
		if o.Icon then
			local ic = Icon(o.Icon, 26, Theme.Accent, brand)
			ic.AnchorPoint = Vector2.new(0, 0.5)
			ic.Position = UDim2.new(0, 16, 0.5, 0)
			bx = 52
		end
		self._brandTitle = txt({
			Text = o.Title or "Lumen",
			FontFace = F(W.Bold),
			TextSize = 18,
			TextXAlignment = Enum.TextXAlignment.Left,
			Position = UDim2.fromOffset(bx, o.Subtitle and 15 or 0),
			Size = UDim2.new(1, -bx - 10, 0, o.Subtitle and 20 or 64),
			Parent = brand,
		})
		if o.Subtitle then
			self._brandSub = txt({
				Text = o.Subtitle,
				TextSize = 11,
				Theme = { TextColor3 = "Muted" },
				TextXAlignment = Enum.TextXAlignment.Left,
				Position = UDim2.fromOffset(bx, 35),
				Size = UDim2.new(1, -bx - 10, 0, 14),
				Parent = brand,
			})
		end
		self._dragHandles = { brand }

		local footerH = o.Profile and 60 or 0
		local tabList = create("ScrollingFrame", {
			Name = "Tabs",
			Position = UDim2.fromOffset(0, 66),
			Size = UDim2.new(1, 0, 1, -66 - footerH),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ScrollBarThickness = 0,
			CanvasSize = UDim2.new(),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			Parent = sidebar,
		}, { padding(10, 2, 10, 10), list(Enum.FillDirection.Vertical, 2) })
		self._tabList = tabList
		local tabLayout = tabList:FindFirstChildOfClass("UIListLayout")
		scaledCanvas(tabList, self.Scale, function()
			return tabLayout.AbsoluteContentSize.Y
		end, 2 + 10, tabLayout, "AbsoluteContentSize")

		if o.Profile then
			local pf = o.Profile
			local footer = create("TextButton", {
				Name = "Profile",
				Text = "",
				AutoButtonColor = false,
				AnchorPoint = Vector2.new(0, 1),
				Position = UDim2.new(0, 8, 1, -8),
				Size = UDim2.new(1, -16, 0, 46),
				BackgroundColor3 = WHITE,
				BackgroundTransparency = 1,
				Parent = sidebar,
			})
			surface(footer, 11)
			separator(footer, UDim2.fromOffset(4, -8), UDim2.new(1, -8, 0, 1))
			local avatar = pf.Avatar
			if avatar == nil or avatar == "player" then
				avatar = "rbxthumb://type=AvatarHeadShot&id=" .. (LocalPlayer and LocalPlayer.UserId or 1) .. "&w=150&h=150"
			end
			create("ImageLabel", {
				AnchorPoint = Vector2.new(0, 0.5),
				Position = UDim2.new(0, 8, 0.5, 0),
				Size = UDim2.fromOffset(30, 30),
				BackgroundColor3 = AVATAR_BG,
				Image = avatar,
				Parent = footer,
			}, { corner("full") }):SetAttribute("LumenKeepColor", true)
			txt({
				Text = pf.Name or (LocalPlayer and LocalPlayer.DisplayName) or "Player",
				FontFace = F(W.SemiBold),
				TextSize = 13,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextTruncate = Enum.TextTruncate.AtEnd,
				Position = UDim2.fromOffset(46, 7),
				Size = UDim2.new(1, -72, 0, 16),
				Parent = footer,
			})
			txt({
				Text = pf.Status or "",
				TextSize = 11,
				Theme = { TextColor3 = "Muted" },
				TextXAlignment = Enum.TextXAlignment.Left,
				Position = UDim2.fromOffset(46, 24),
				Size = UDim2.new(1, -72, 0, 14),
				Parent = footer,
			})
			local chev = Icon("chevron-right", 9, Theme.SubText, footer)
			chev.AnchorPoint = Vector2.new(1, 0.5)
			chev.Position = UDim2.new(1, -12, 0.5, 0)
			onHoverEnter(footer, function()
				tweenBg(footer, 0.15, nil, 0.96)
			end)
			onHoverLeave(footer, function()
				tweenBg(footer, 0.2, nil, 1)
			end)
			local menuFrame
			footer.Activated:Connect(function()
				if pf.Callback then
					safeCall(pf.Callback)
				end
				if pf.Menu then
					local idx = menuFrame and self:_popupIndexOf(menuFrame)
					if idx then
						self:_closePopupAt(idx)
						return
					end
					local menu = table.clone(pf.Menu)
					if o.ThemeEditor ~= false then
						local items = table.clone(menu.Items or {})
						local at = #items + 1
						for i, it in ipairs(items) do
							if it == "-" then
								at = i
								break
							end
						end
						table.insert(items, at, {
							Text = "Theme",
							Icon = "palette",
							Panel = function()
								return self:_themePanel()
							end,
						})
						menu.Items = items
					end
					if menu.Header and menu.Header.Image == nil then
						menu.Header = table.clone(menu.Header)
						menu.Header.Image = avatar
					end
					menuFrame = menuFrame or self:ContextMenu(menu)
					self:_openPopup(menuFrame, footer, "side-up", nil, { Fast = true })
				end
			end)
		end
	end

	-- Content ------------------------------------------------------------------
	local content = create("Frame", {
		Name = "Content",
		Position = UDim2.fromOffset(sidebarW + (self.SidebarEnabled and 1 or 0), 0),
		Size = UDim2.new(1, -sidebarW - (self.SidebarEnabled and 1 or 0), 1, 0),
		BackgroundTransparency = 1,
		Parent = main,
	})
	local topbar = create("Frame", {
		Name = "Topbar",
		Size = UDim2.new(1, 0, 0, 54),
		BackgroundTransparency = 1,
		Parent = content,
	})
	separator(topbar, UDim2.new(0, 0, 1, -1), UDim2.new(1, 0, 0, 1))
	self._dragHandles = self._dragHandles or {}
	table.insert(self._dragHandles, topbar)

	local left = create("Frame", {
		Name = "Left",
		Position = UDim2.fromOffset(18, 0),
		Size = UDim2.new(1, -36, 1, 0),
		BackgroundTransparency = 1,
		Parent = topbar,
	}, { list(Enum.FillDirection.Horizontal, 12, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center) })
	if self.SidebarEnabled then
		self._titleLabel = txt({
			Text = "",
			FontFace = F(W.SemiBold),
			TextSize = 15,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
			Parent = left,
		})
	else
		if o.Icon then
			Icon(o.Icon, 22, Theme.Accent, left).LayoutOrder = 0
		end
		self._brandTitle = txt({
			Text = o.Title or "Lumen",
			FontFace = F(W.Bold),
			TextSize = 16,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
			LayoutOrder = 1,
			Parent = left,
		})
		self._topTabs = Segmented(self, left, { Height = 30, LayoutOrder = 3, Swap = o.TabSwap }, function(_, opt)
			self:SelectTab(opt.Tab)
		end)
		self._topTabs.Frame.Visible = false
		local spacer = create("Frame", { Size = UDim2.fromOffset(4, 1), BackgroundTransparency = 1, LayoutOrder = 2, Parent = left })
		spacer.Name = "Spacer"
	end

	local actions = create("Frame", {
		Name = "Actions",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -14, 0.5, 0),
		Size = UDim2.fromOffset(0, 30),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		Parent = topbar,
	}, { list(Enum.FillDirection.Horizontal, 4, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center) })
	self._actions = actions

	-- search
	if o.Search ~= false then
		local searchHolder = create("Frame", {
			Name = "Search",
			Size = UDim2.fromOffset(30, 30),
			Theme = { BackgroundColor3 = "Control" },
			ClipsDescendants = true,
			LayoutOrder = 100,
			Parent = actions,
		})
		surface(searchHolder, 9, "Inset")
		local sBtn = create("TextButton", {
			Text = "",
			AutoButtonColor = false,
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.fromScale(1, 0),
			Size = UDim2.fromOffset(30, 30),
			BackgroundTransparency = 1,
			Parent = searchHolder,
		})
		local sIcon = Icon("search", 15, Theme.SubText, sBtn)
		sIcon.AnchorPoint = Vector2.new(0.5, 0.5)
		sIcon.Position = UDim2.fromScale(0.5, 0.5)
		local box = create("TextBox", {
			Text = "",
			PlaceholderText = "Search",
			ClearTextOnFocus = false,
			BackgroundTransparency = 1,
			FontFace = F(),
			TextSize = 12,
			Theme = { TextColor3 = "Text", PlaceholderColor3 = "Muted" },
			TextXAlignment = Enum.TextXAlignment.Left,
			Position = UDim2.fromOffset(10, 0),
			Size = UDim2.new(1, -40, 1, 0),
			Visible = false,
			Parent = searchHolder,
		})
		self._searchBox = box
		local open = false
		local function setOpen(v)
			open = v
			tween(searchHolder, 0.3, { Size = UDim2.fromOffset(v and 190 or 30, 30) })
			tweenBg(searchHolder, 0.3, Theme.Control)
			paintIcon(sIcon, v and Theme.Text or Theme.SubText)
			if v then
				box.Visible = true
				box:CaptureFocus()
			else
				box.Text = ""
				task.delay(0.3, function()
					if not open then
						box.Visible = false
					end
				end)
			end
		end
		onHoverEnter(sBtn, function()
			if not open then
				tweenBg(searchHolder, 0.15, Theme.ControlHover)
				paintIcon(sIcon, Theme.Text)
			end
		end)
		onHoverLeave(sBtn, function()
			if not open then
				tweenBg(searchHolder, 0.2, Theme.Control)
				paintIcon(sIcon, Theme.SubText)
			end
		end)
		sBtn.Activated:Connect(function()
			setOpen(not open)
		end)
		box.FocusLost:Connect(function()
			if box.Text == "" then
				setOpen(false)
			end
		end)
		box:GetPropertyChangedSignal("Text"):Connect(function()
			self:_filter(box.Text)
		end)
		self:_tooltip(sBtn, "Search")
	end

	local pages = create("Frame", {
		Name = "Pages",
		Position = UDim2.fromOffset(0, 54),
		Size = UDim2.new(1, 0, 1, -54),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Parent = content,
	})
	self._pages = pages
	self._cover = create("Frame", {
		Name = "Cover",
		Size = UDim2.fromScale(1, 1),
		Theme = { BackgroundColor3 = "Background" },
		BackgroundTransparency = 1,
		ZIndex = 50,
		Active = false,
		Parent = pages,
	})

	-- Overlay (popups, tooltips) --------------------------------------------------
	local overlay = create("Frame", {
		Name = "Overlay",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = 100,
		Parent = gui,
	})
	self.Overlay = overlay
	if self.Scale ~= 1 then
		create("UIScale", { Scale = self.Scale, Parent = overlay })
	end

	local tip = create("CanvasGroup", {
		Name = "Tooltip",
		Size = UDim2.fromOffset(80, 28),
		Theme = { BackgroundColor3 = "Popup", BackgroundTransparency = "PopupTransparency" },
		GroupTransparency = 1,
		Visible = false,
		ZIndex = 1000,
		Parent = gui,
	})
	surface(tip, 9, true)
	blur(tip, true)
	if self.Scale ~= 1 then
		create("UIScale", { Scale = self.Scale, Parent = tip })
	end
	self._tip = tip
	self._tipLabel = txt({
		Name = "Label",
		Text = "",
		TextSize = 12,
		FontFace = F(W.Medium),
		Size = UDim2.fromScale(1, 1),
		Parent = tip,
	})

	-- notifications stack from the bottom-left by default (o.NotificationPosition = "BottomRight" to flip)
	local notifLeft = (o.NotificationPosition or "BottomLeft") ~= "BottomRight"
	self._notifsLeft = notifLeft
	-- own ScreenGui under the click GUI (and the HUD widgets), so the menu always
	-- draws over toasts
	local notifGui = create("ScreenGui", {
		Name = gui.Name .. "Notifications",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = gui.DisplayOrder - 2,
	})
	pcall(function()
		notifGui.ScreenInsets = Enum.ScreenInsets.None
		notifGui.ClipToDeviceSafeArea = false
	end)
	self._notifGui = notifGui
	table.insert(Lumen._guis, notifGui)
	self._notifs = create("Frame", {
		Name = "Notifications",
		AnchorPoint = Vector2.new(notifLeft and 0 or 1, 1),
		Position = UDim2.new(notifLeft and 0 or 1, notifLeft and 16 or -16, 1, -16),
		Size = UDim2.new(0, NOTIF_MAX_W + 80, 1, -32),
		BackgroundTransparency = 1,
		ZIndex = 900,
		Parent = notifGui,
	}, { list(Enum.FillDirection.Vertical, NOTIF_GAP, notifLeft and Enum.HorizontalAlignment.Left or Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Bottom) })
	if self.Scale ~= 1 then
		-- scales around the bottom anchor; height is divided back so the stack still fits
		self._notifs.Size = UDim2.new(0, NOTIF_MAX_W + 80, 1 / self.Scale, -32 / self.Scale)
		create("UIScale", { Scale = self.Scale, Parent = self._notifs })
	end

	-- Dragging -------------------------------------------------------------------
	local dragging, dragStart, startPos
	for _, handle in ipairs(self._dragHandles) do
		handle.Active = true
		handle.InputBegan:Connect(function(input)
			if isPress(input) then
				dragging = true
				dragStart = pointer(input)
				startPos = self._restPos
			end
		end)
	end
	self:_conn(UserInputService.InputChanged:Connect(function(input)
		if dragging and isMove(input) then
			local d = pointer(input) - dragStart
			self._restPos = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
			root.Position = self._restPos -- follows the cursor 1:1, no easing
			if #self._popups > 0 then
				self:CloseAllPopups()
			end
		end
	end))
	self:_conn(UserInputService.InputEnded:Connect(function(input)
		if isPress(input) then
			dragging = false
		end
	end))

	-- Outside click closes popups ---------------------------------------------------
	self:_conn(UserInputService.InputBegan:Connect(function(input)
		if not isPress(input) or #self._popups == 0 then
			return
		end
		local p = pointer(input)
		local keep = 0
		for i = #self._popups, 1, -1 do
			local e = self._popups[i]
			if inside(e.Frame, p) or (typeof(e.Anchor) == "Instance" and inside(e.Anchor, p)) then
				keep = i
				break
			end
		end
		self:_closeAbove(keep)
	end))

	-- Toggle key -----------------------------------------------------------------
	self.ToggleKey = o.ToggleKey or Enum.KeyCode.RightShift
	self:_conn(UserInputService.InputBegan:Connect(function(input)
		if
			input.KeyCode == self.ToggleKey
			and not UserInputService:GetFocusedTextBox()
			and (Lumen._listening or 0) <= 0
			and input ~= Lumen._lastCapture
		then
			task.defer(function()
				if (Lumen._listening or 0) <= 0 and input ~= Lumen._lastCapture and gui.Parent then
					self:Toggle()
				end
			end)
		end
	end))

	gui.Parent = o.Parent or (LocalPlayer and LocalPlayer:WaitForChild("PlayerGui"))
	notifGui.Parent = gui.Parent
	table.insert(Lumen.Windows, self)
	self._themeBase = table.clone(Theme)
	seedThemes()
	Lumen._lastWindow = self

	-- open animation
	self.Visible = false
	root.Visible = false
	self:SetVisible(true)
	return self
end

--------------------------------------------------------------------------------
-- Library-level API
--------------------------------------------------------------------------------

function Lumen:Notify(o)
	local w = self._lastWindow
	if w then
		return w:Notify(o)
	end
	warn("[Lumen] Notify called before any window was created")
end

-- Colour properties that a theme recolour pass looks at.
local COLOR_PROPS = {
	GuiObject = { "BackgroundColor3" },
	TextLabel = { "TextColor3" },
	TextButton = { "TextColor3" },
	TextBox = { "TextColor3", "PlaceholderColor3" },
	ImageLabel = { "ImageColor3" },
	ImageButton = { "ImageColor3" },
	ScrollingFrame = { "ScrollBarImageColor3" },
	UIStroke = { "Color" },
	UIShadow = { "Color" },
}
Lumen._guis = {} -- extra ScreenGuis (HUD widgets) the recolour pass should cover

-- Many controls paint Theme colours once when built or rendered (icons, labels,
-- hover states). After a theme change, anything still showing an old theme
-- colour is moved to the new one, so the whole GUI follows live. Colours shared
-- by several keys (white strokes vs white knobs) are skipped: those are themed.
local function recolor(before, changed)
	-- how many theme keys used each colour before the change
	local count = {}
	for _, v in pairs(before) do
		if typeof(v) == "Color3" then
			local hex = v:ToHex()
			count[hex] = (count[hex] or 0) + 1
		end
	end
	local remap = {}
	for key in pairs(changed) do
		local v = before[key]
		if typeof(v) == "Color3" and typeof(Theme[key]) == "Color3" and v ~= Theme[key] then
			local hex = v:ToHex()
			if count[hex] == 1 and hex ~= "ffffff" and hex ~= "000000" then
				remap[hex] = Theme[key]
			end
		end
	end
	-- derived accent text (selected chips, multi-select checks); a very light accent
	-- can land on pure white, which pictures and knobs use, so never remap that
	if changed.Accent and before.Accent ~= Theme.Accent then
		local hex = before.Accent:Lerp(WHITE, 0.4):ToHex()
		if hex ~= "ffffff" and hex ~= "000000" then
			remap[hex] = accentText()
		end
	end
	if not next(remap) then
		return
	end
	local roots = {}
	for _, w in ipairs(Lumen.Windows) do
		table.insert(roots, w.Gui)
	end
	for _, g in ipairs(Lumen._guis) do
		table.insert(roots, g)
	end
	for _, root in ipairs(roots) do
		if root and root.Parent then
			for _, d in ipairs(root:GetDescendants()) do
				-- pictures (avatars, uploaded images) are content, not theme: never tint them
				local picture = (d:IsA("ImageLabel") or d:IsA("ImageButton"))
					and d.Image ~= ""
					and d.Image ~= ICON_ATLAS
					and d.Image ~= PICKER_ATLAS
				if d:GetAttribute("LumenKeepColor") then
					continue
				end
				for class, props in pairs(COLOR_PROPS) do
					if d:IsA(class) then
						for _, prop in ipairs(props) do
							if picture and prop == "ImageColor3" then
								continue
							end
							local new = remap[d[prop]:ToHex()]
							if new then
								d[prop] = new
							end
						end
					end
				end
			end
		end
	end
end

function Lumen:SetTheme(patch)
	local before = table.clone(Theme)
	local changed = {}
	for k, v in pairs(patch or {}) do
		Theme[k] = v
		changed[k] = true
	end
	recolor(before, changed)
	for inst, props in pairs(themed) do
		if inst.Parent then
			for prop, key in pairs(props) do
				pcall(function()
					inst[prop] = Theme[key]
				end)
			end
		end
	end
	for _, fn in ipairs(refreshers) do
		pcall(fn)
	end
end

function Lumen:SetAccent(color)
	self:SetTheme({ Accent = color })
end

local function encode(v)
	local t = typeof(v)
	if t == "Color3" then
		return { __t = "Color3", v = v:ToHex() }
	elseif t == "EnumItem" then
		return { __t = "Enum", e = tostring(v.EnumType), v = v.Name }
	end
	return v
end

local function decode(v)
	if type(v) == "table" and v.__t == "Color3" then
		return Color3.fromHex(v.v)
	elseif type(v) == "table" and v.__t == "Enum" then
		local ok, r = pcall(function()
			return Enum[v.e][v.v]
		end)
		return ok and r or nil
	end
	return v
end

function Lumen:SaveConfig()
	local data = {}
	local binds = {}
	for flag, el in pairs(self.Options) do
		if el.Kind == "ColorPicker" then
			data[flag] = { encode(el.Value), el.Transparency }
		elseif el.Kind ~= "Button" and el.Kind ~= "ImageButton" then
			data[flag] = encode(el:Get())
		end
		if el.Binds and #el.Binds > 0 then
			local list = {}
			for _, b in ipairs(el.Binds) do
				table.insert(list, { Key = b.Key and b.Key.Name or nil, Mode = b.Mode, Value = b.Value })
			end
			binds[flag] = list
		end
	end
	if next(binds) then
		data.__binds = binds
	end
	local widgets = {}
	for _, w in ipairs(self.Windows) do
		for name, wd in pairs(w._widgets or {}) do
			local p = wd:GetPosition()
			widgets[name] = { math.floor(p.X), math.floor(p.Y) }
		end
	end
	if next(widgets) then
		data.__widgets = widgets
	end
	if next(self._themeEdits) then
		local t = {}
		for key, v in pairs(self._themeEdits) do
			t[key] = encode(v)
		end
		data.__theme = t
	end
	local custom = {}
	for _, t in ipairs(self.Themes) do
		if t.Custom then
			local colors = {}
			for key, v in pairs(t.Colors) do
				colors[key] = encode(v)
			end
			table.insert(custom, { Name = t.Name, Colors = colors })
		end
	end
	if self.ThemeName or #custom > 0 then
		data.__themes = { Selected = self.ThemeName, Custom = custom }
	end
	return HttpService:JSONEncode(data)
end

function Lumen:LoadConfig(json)
	local ok, data = pcall(function()
		return HttpService:JSONDecode(json)
	end)
	if not ok or type(data) ~= "table" then
		warn("[Lumen] LoadConfig: invalid JSON")
		return false
	end
	local themeApplied = false
	if type(data.__themes) == "table" then
		for _, ct in ipairs(type(data.__themes.Custom) == "table" and data.__themes.Custom or {}) do
			if type(ct) == "table" and type(ct.Name) == "string" and type(ct.Colors) == "table" then
				local colors = {}
				for key, v in pairs(ct.Colors) do
					colors[key] = decode(v)
				end
				self:AddTheme(ct.Name, colors, true)
			end
		end
		local sel = data.__themes.Selected
		if type(sel) == "string" and findTheme(sel) then
			themeApplied = self:ApplyTheme(sel)
		end
	end
	if not themeApplied and type(data.__theme) == "table" then
		local patch = {}
		for key, v in pairs(data.__theme) do
			patch[key] = decode(v)
			self._themeEdits[key] = patch[key]
		end
		self:SetTheme(patch)
		syncThemePickers()
	end
	if type(data.__widgets) == "table" then
		for _, w in ipairs(self.Windows) do
			for name, pos in pairs(data.__widgets) do
				local wd = w._widgets and w._widgets[name]
				if wd and type(pos) == "table" then
					wd:SetPosition(Vector2.new(pos[1], pos[2]))
				end
			end
		end
	end
	for flag, list in pairs(data.__binds or {}) do
		local el = self.Options[flag]
		if el and el.SetBinds then
			el:SetBinds(list)
		end
	end
	for flag, raw in pairs(data) do
		local el = flag ~= "__binds" and flag ~= "__theme" and flag ~= "__themes" and flag ~= "__widgets" and self.Options[flag]
		if el and el.Set then
			if el.Kind == "ColorPicker" then
				el:Set(decode(raw[1]), raw[2])
			else
				el:Set(decode(raw))
			end
		end
	end
	return true
end

-- Config files ----------------------------------------------------------------

function Lumen:SaveConfigFile(name)
	name = fsName(name)
	if name == "" then
		return false, "invalid name"
	end
	if not self.FileSystem then
		return false, "no file system"
	end
	local ok = fsWrite("configs", name .. ".json", self:SaveConfig())
	return ok, not ok and "write failed" or nil
end

function Lumen:LoadConfigFile(name)
	name = fsName(name)
	local text = name ~= "" and fsRead("configs", name .. ".json")
	if not text then
		return false, "not found"
	end
	return self:LoadConfig(text)
end

function Lumen:DeleteConfigFile(name)
	name = fsName(name)
	if name ~= "" and self:GetAutoLoad() == name then
		self:SetAutoLoad(nil)
	end
	return name ~= "" and fsDelete("configs", name .. ".json")
end

function Lumen:ListConfigs()
	return fsList("configs")
end

-- The config to load on start (nil clears it).
function Lumen:SetAutoLoad(name)
	name = name and fsName(name) or ""
	if name == "" then
		return fsDelete(nil, "autoload.txt")
	end
	return fsWrite(nil, "autoload.txt", name)
end

function Lumen:GetAutoLoad()
	local name = fsRead(nil, "autoload.txt")
	name = name and fsName(name)
	return name ~= "" and name or nil
end

-- Call once every element exists (end of your script). Returns the loaded name.
function Lumen:LoadAutoLoad()
	local name = self:GetAutoLoad()
	if name and self:LoadConfigFile(name) then
		return name
	end
	return nil
end

-- Config manager rows in a section: name box, config list, save / load / delete,
-- refresh, and "load on start". None of these rows have flags, so they never end
-- up inside the configs themselves.
function Container:AddConfigManager(o)
	o = o or {}
	local window = self.Window
	local function notify(title, content, icon)
		if o.Notify ~= false then
			window:Notify({ Title = title, Content = content, Icon = icon or "save" })
		end
	end
	if not Lumen.FileSystem then
		return self:AddParagraph({
			Title = "Configs",
			Content = "This environment has no file system (writefile / readfile), so configs can't be saved.",
		})
	end
	local selected
	local nameBox = self:AddTextbox({ Name = "Config name", Placeholder = "my config", Width = 150 })
	local list = self:AddDropdown({
		Name = "Configs",
		Options = Lumen:ListConfigs(),
		Width = 150,
		Callback = function(v)
			selected = v
			if v then
				nameBox:Set(v, true)
			end
		end,
	})
	local autoload
	local function refresh(pick)
		local names = Lumen:ListConfigs()
		list:SetOptions(names)
		if pick and table.find(names, pick) then
			list:Set(pick, true)
			selected = pick
		elseif selected and not table.find(names, selected) then
			selected = nil
		end
		if autoload then
			autoload:Set(selected ~= nil and Lumen:GetAutoLoad() == selected, true)
		end
	end
	local function target()
		local n = fsName(nameBox.Value)
		if n == "" then
			n = selected or ""
		end
		return n
	end
	self:AddButtons({
		{ Name = "Save", Icon = "save", Callback = function()
			local n = target()
			if n == "" then
				notify("Config", "Type a name first.", "info")
				return
			end
			local ok = Lumen:SaveConfigFile(n)
			notify(ok and "Config saved" or "Save failed", ok and (n .. ".json") or n, ok and "save" or "x")
			refresh(n)
		end },
		{ Name = "Load", Icon = "reset", Callback = function()
			local n = selected or target()
			local ok = n ~= "" and Lumen:LoadConfigFile(n)
			notify(ok and "Config loaded" or "Load failed", n ~= "" and n or "Pick a config first.", ok and "check" or "x")
		end },
		{ Icon = "trash", Tooltip = "Delete", Callback = function()
			local n = selected or target()
			if n ~= "" and Lumen:DeleteConfigFile(n) then
				notify("Config deleted", n, "trash")
				selected = nil
				nameBox:Set("", true)
			end
			refresh()
		end },
		{ Icon = "reset", Tooltip = "Refresh list", Callback = function()
			refresh(selected)
		end },
	})
	autoload = self:AddToggle({
		Name = "Load on start",
		Description = "Loaded when the script starts",
		Default = false,
		Callback = function(on)
			if not selected then
				if on then
					notify("Config", "Pick a config first.", "info")
					task.defer(function()
						autoload:Set(false, true)
					end)
				end
				return
			end
			if on then
				Lumen:SetAutoLoad(selected)
			elseif Lumen:GetAutoLoad() == selected then
				Lumen:SetAutoLoad(nil)
			end
		end,
	})
	local auto = Lumen:GetAutoLoad()
	if auto then
		refresh(auto)
		nameBox:Set(auto, true)
	end
	return { Refresh = refresh, Name = nameBox, List = list, AutoLoad = autoload }
end

function Lumen:Destroy()
	for i = #self.Windows, 1, -1 do
		self.Windows[i]:Destroy()
	end
end

return Lumen
