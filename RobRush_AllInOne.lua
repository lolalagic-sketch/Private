-- Rob Rush — single-file build (WrenchUI v3 + combat + ESP). Paste the whole file into your executor.
-- Tabs: Combat (aimbot, silent aim) / ESP / Visuals (chams, radar) / Settings.
--
-- HONEST FLAGS, read before you trust this on your build:
--  1) I have no dump, screenshot or file from Rob Rush itself — nothing here assumes anything
--     game-specific (no bounty, no item names, no gun-hook reverse engineering). Everything below is
--     generic Roblox client stuff: camera-based aimbot, hookmetamethod-based silent aim, GUI-frame ESP
--     (no Drawing API, so this should run even on executors that lack it), Highlight-based chams, a
--     2D radar. None of it needs to know Rob Rush's internals to work, which is exactly why it's safe
--     to ship without a dump — but it also means there's no bounty/economy ESP here; say the word once
--     you know what Rob Rush actually calls that value and I'll wire it up the same way Criminality's was.
--  2) Silent aim redirects Mouse.Hit/Target and Raycast/FindPartOnRay — the simple approach, not a
--     game-specific gun hook (no upvalue index guessing, no console reading required). If Rob Rush's
--     hit detection doesn't go through either of those, this won't do anything; tell me and I'll look
--     into what it does use once there's something to go on.
--  3) NOT run in Roblox by the author of this revision: nothing here has been seen working in-game.

local env = (typeof(getgenv) == "function" and getgenv()) or _G
if env.WrenchRobRush and type(env.WrenchRobRush.Unload) == "function" then
	pcall(function() env.WrenchRobRush:Unload() end) -- re-executing replaces the previous instance
end

----------------------------------------------------------------------
-- WrenchUI v3 — small Luau UI library, Linoria-style layout
----------------------------------------------------------------------
local UIS = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local CoreGui = game:GetService("CoreGui")
local RunService = game:GetService("RunService")

local Library = {
	Touch = UIS.TouchEnabled and not UIS.MouseEnabled, -- phone / tablet with no mouse: bigger hit targets
	Flags = {},
	Alive = true,
	Gui = nil,
	Theme = {
		Background = Color3.fromRGB(20, 20, 20),
		Panel = Color3.fromRGB(28, 28, 28),
		Panel2 = Color3.fromRGB(24, 24, 24),
		Element = Color3.fromRGB(36, 36, 36),
		ElementHover = Color3.fromRGB(48, 48, 48),
		Outline = Color3.fromRGB(50, 50, 50),
		Accent = Color3.fromRGB(0, 85, 255),
		Success = Color3.fromRGB(80, 220, 150),
		Danger = Color3.fromRGB(255, 90, 95),
		Text = Color3.fromRGB(255, 255, 255),
		SubText = Color3.fromRGB(150, 150, 150),
	},
}
env.WrenchRobRush = Library

local connections = {}
local unloadCallbacks = {}
local accentBinds = {}
local openDropdowns = {}

local function track(conn)
	table.insert(connections, conn)
	return conn
end

local function make(class, props, parent)
	local inst = Instance.new(class)
	for k, v in pairs(props) do
		inst[k] = v
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end

local function round(parent, radius)
	if not radius or radius < 22 then
		return nil
	end
	return make("UICorner", { CornerRadius = UDim.new(0, radius or 6) }, parent)
end

local function outline(parent, color, thickness)
	return make("UIStroke", {
		Color = color or Library.Theme.Outline,
		Thickness = thickness or 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, parent)
end

local function pad(parent, top, right, bottom, left)
	right = right or top
	bottom = bottom or top
	left = left or right
	return make("UIPadding", {
		PaddingTop = UDim.new(0, top), PaddingRight = UDim.new(0, right),
		PaddingBottom = UDim.new(0, bottom), PaddingLeft = UDim.new(0, left),
	}, parent)
end

local function list(parent, gap)
	return make("UIListLayout", { Padding = UDim.new(0, gap or 6), SortOrder = Enum.SortOrder.LayoutOrder }, parent)
end

local function tween(obj, seconds, props)
	TweenService:Create(obj, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props):Play()
end

local function text(parent, str, size, color, alignment)
	return make("TextLabel", {
		BackgroundTransparency = 1,
		Text = str,
		TextSize = size or 13,
		Font = Enum.Font.Code,
		TextColor3 = color or Library.Theme.Text,
		TextXAlignment = alignment or Enum.TextXAlignment.Left,
	}, parent)
end

local function fire(callback, ...)
	if callback then
		local ok, err = pcall(callback, ...)
		if not ok then
			warn("[WrenchUI] callback error: " .. tostring(err))
		end
	end
end

local function guiParent()
	local ok, hidden = pcall(function()
		return gethui()
	end)
	if ok and hidden then
		return hidden
	end
	return CoreGui
end

local function isPress(input)
	return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

local function isMove(input)
	return input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch
end

-- Registers a function that repaints something with the current accent color.
local function bindAccent(fn)
	table.insert(accentBinds, fn)
	fire(fn, Library.Theme.Accent)
end

function Library:SetAccent(color)
	self.Theme.Accent = color
	for _, fn in ipairs(accentBinds) do
		fire(fn, color)
	end
end

local function closeOtherDropdowns(except)
	for _, close in ipairs(openDropdowns) do
		if close ~= except then
			close()
		end
	end
end

----------------------------------------------------------------------
-- Section (element factory)
----------------------------------------------------------------------
local Section = {}
Section.__index = Section

function Section:_row(height)
	return make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, height) }, self.Body)
end

function Section:AddLabel(str)
	local lbl = text(self.Body, str, 12, Library.Theme.SubText)
	lbl.Size = UDim2.new(1, 0, 0, 0)
	lbl.AutomaticSize = Enum.AutomaticSize.Y
	lbl.TextWrapped = true
	return { SetText = function(_, s) lbl.Text = s end }
end

function Section:AddDivider()
	make("Frame", { Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = Library.Theme.Outline, BorderSizePixel = 0 }, self.Body)
end

function Section:AddButton(o)
	local theme = Library.Theme
	local btn = make("TextButton", {
		Size = UDim2.new(1, 0, 0, 34),
		BackgroundColor3 = theme.Element,
		AutoButtonColor = false,
		Text = o.Name,
		TextSize = 13,
		Font = Enum.Font.Code,
		TextColor3 = o.Danger and theme.Danger or theme.Text,
	}, self.Body)
	round(btn, 6)
	outline(btn, o.Danger and theme.Danger or theme.Outline)
	track(btn.MouseEnter:Connect(function() tween(btn, 0.12, { BackgroundColor3 = theme.ElementHover }) end))
	track(btn.MouseLeave:Connect(function() tween(btn, 0.12, { BackgroundColor3 = theme.Element }) end))
	track(btn.MouseButton1Click:Connect(function() fire(o.Callback) end))
end

function Section:AddToggle(o)
	local theme = Library.Theme
	local flag = o.Flag or o.Name
	local obj = { Value = o.Default == true }
	local boxSize = Library.Touch and 20 or 13
	local row = self:_row(Library.Touch and 32 or 18)

	local box = make("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 1, 0.5, 0),
		Size = UDim2.fromOffset(boxSize, boxSize),
		BackgroundColor3 = theme.Element,
		BorderSizePixel = 0,
	}, row)
	outline(box)
	local lbl = text(row, o.Name, 13, theme.SubText)
	lbl.Position = UDim2.new(0, boxSize + 8, 0, 0)
	lbl.Size = UDim2.new(1, -(boxSize + 8), 1, 0)
	lbl.TextTruncate = Enum.TextTruncate.AtEnd
	-- one click target over box and label; a click button, so a scroll gesture does not flip it
	local hit = make("TextButton", { BackgroundTransparency = 1, Text = "", AutoButtonColor = false, Size = UDim2.fromScale(1, 1) }, row)

	local function paint()
		box.BackgroundColor3 = obj.Value and Library.Theme.Accent or Library.Theme.Element
		lbl.TextColor3 = obj.Value and Library.Theme.Text or Library.Theme.SubText
	end

	function obj:Set(value, silent)
		self.Value = value and true or false
		Library.Flags[flag] = self.Value
		paint()
		if not silent then
			fire(o.Callback, self.Value)
		end
	end

	bindAccent(paint)
	track(hit.MouseButton1Click:Connect(function() obj:Set(not obj.Value) end))
	obj:Set(obj.Value, true)
	return obj
end

function Section:AddSlider(o)
	local theme = Library.Theme
	local flag = o.Flag or o.Name
	local inc = o.Increment or 1
	local suffix = o.Suffix or ""
	local obj = { Value = o.Default or o.Min }
	local barH = Library.Touch and 26 or 15
	local row = self:_row(17 + barH)

	local lbl = text(row, o.Name, 13)
	lbl.Size = UDim2.new(1, 0, 0, 14)

	local bar = make("TextButton", {
		Position = UDim2.new(0, 0, 0, 16),
		Size = UDim2.new(1, 0, 0, barH),
		BackgroundColor3 = theme.Element,
		BorderSizePixel = 0,
		Text = "",
		AutoButtonColor = false,
	}, row)
	outline(bar)
	local track_ = bar
	local fill = make("Frame", { Size = UDim2.new(0, 0, 1, 0), BackgroundColor3 = theme.Accent, BorderSizePixel = 0 }, bar)
	local valueLabel = text(bar, "", 12, theme.Text, Enum.TextXAlignment.Center)
	valueLabel.Size = UDim2.fromScale(1, 1)
	valueLabel.ZIndex = 2
	valueLabel.TextStrokeTransparency = 0.5

	bindAccent(function(color) fill.BackgroundColor3 = color end)

	function obj:Set(value, silent)
		value = math.clamp(value, o.Min, o.Max)
		value = math.floor(value / inc + 0.5) * inc
		value = tonumber(string.format("%.4f", value))
		self.Value = value
		Library.Flags[flag] = value
		fill.Size = UDim2.new((value - o.Min) / (o.Max - o.Min), 0, 1, 0)
		valueLabel.Text = tostring(value) .. suffix .. "/" .. tostring(o.Max) .. suffix
		if not silent then
			fire(o.Callback, value)
		end
	end

	local section = self
	local dragging = false
	local function fromX(x)
		local alpha = math.clamp((x - track_.AbsolutePosition.X) / math.max(track_.AbsoluteSize.X, 1), 0, 1)
		obj:Set(o.Min + (o.Max - o.Min) * alpha)
	end
	track(bar.InputBegan:Connect(function(input)
		if isPress(input) then
			dragging = true
			if section.Page then
				section.Page.ScrollingEnabled = false -- stop the page scrolling while a finger drags the slider
			end
			fromX(input.Position.X)
		end
	end))
	track(UIS.InputChanged:Connect(function(input)
		if dragging and isMove(input) then
			fromX(input.Position.X)
		end
	end))
	track(UIS.InputEnded:Connect(function(input)
		if isPress(input) and dragging then
			dragging = false
			if section.Page then
				section.Page.ScrollingEnabled = true
			end
		end
	end))

	obj:Set(obj.Value, true)
	return obj
end

function Section:AddDropdown(o)
	local theme = Library.Theme
	local flag = o.Flag or o.Name
	local obj = { Value = o.Default or o.Options[1] }

	local holder = make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y }, self.Body)
	list(holder, 3)

	local title = text(holder, o.Name, 13)
	title.Size = UDim2.new(1, 0, 0, 14)
	local header = make("TextButton", {
		Size = UDim2.new(1, 0, 0, Library.Touch and 30 or 20),
		BackgroundColor3 = theme.Element,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Text = "",
	}, holder)
	local headerStroke = outline(header)
	local valueLabel = text(header, "", 13, theme.Text)
	valueLabel.Position = UDim2.new(0, 6, 0, 0)
	valueLabel.Size = UDim2.new(1, -22, 1, 0)
	local arrow = text(header, "v", 12, theme.SubText, Enum.TextXAlignment.Right)
	arrow.Size = UDim2.new(1, -6, 1, 0)

	local options = make("Frame", {
		BackgroundColor3 = theme.Panel2,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Visible = false,
	}, holder)
	round(options, 6)
	outline(options)
	pad(options, 3)
	list(options, 0)

	local buttons = {}
	local function close()
		options.Visible = false
		headerStroke.Color = Library.Theme.Outline
	end
	table.insert(openDropdowns, close)

	local function paint()
		for opt, btn in pairs(buttons) do
			local selected = opt == obj.Value
			btn.TextColor3 = selected and Library.Theme.Accent or Library.Theme.SubText
		end
	end

	function obj:Set(value, silent)
		self.Value = value
		Library.Flags[flag] = value
		valueLabel.Text = tostring(value)
		paint()
		if not silent then
			fire(o.Callback, value)
		end
	end

	for _, option in ipairs(o.Options) do
		local btn = make("TextButton", {
			Size = UDim2.new(1, 0, 0, Library.Touch and 30 or 18),
			BackgroundTransparency = 1,
			Text = tostring(option),
			TextSize = 12,
			Font = Enum.Font.Code,
			TextColor3 = theme.SubText,
			AutoButtonColor = false,
		}, options)
		buttons[option] = btn
		track(btn.MouseButton1Click:Connect(function()
			obj:Set(option)
			close()
		end))
	end
	track(header.MouseButton1Click:Connect(function()
		local opening = not options.Visible
		closeOtherDropdowns(close)
		options.Visible = opening
		headerStroke.Color = opening and Library.Theme.Accent or Library.Theme.Outline
	end))
	bindAccent(paint)

	obj:Set(obj.Value, true)
	return obj
end

function Section:AddKeybind(o)
	local theme = Library.Theme
	local flag = o.Flag or o.Name
	local obj = { Value = o.Default } -- Enum.KeyCode, Enum.UserInputType.MouseButton2/3, or nil
	local row = self:_row(Library.Touch and 40 or 30)
	local lbl = text(row, o.Name, 13)
	lbl.Size = UDim2.new(1, -110, 1, 0)

	local btn = make("TextButton", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.fromOffset(104, Library.Touch and 32 or 24),
		BackgroundColor3 = theme.Element,
		AutoButtonColor = false,
		TextSize = 12,
		Font = Enum.Font.Code,
		TextColor3 = theme.Accent,
		Text = "",
	}, row)
	round(btn, 6)
	outline(btn)
	bindAccent(function(color) btn.TextColor3 = color end)

	local listening = false
	local function render()
		btn.Text = listening and "press a key..." or (obj.Value and obj.Value.Name or "None")
	end

	function obj:Set(value)
		self.Value = value
		Library.Flags[flag] = value
		render()
	end

	function obj:IsDown()
		local v = self.Value
		if not v then
			return false
		end
		if v.EnumType == Enum.KeyCode then
			return UIS:IsKeyDown(v)
		end
		return UIS:IsMouseButtonPressed(v)
	end

	track(btn.MouseButton1Click:Connect(function()
		listening = true
		render()
	end))
	track(UIS.InputBegan:Connect(function(input)
		if not listening then
			return
		end
		local picked
		if input.UserInputType == Enum.UserInputType.Keyboard then
			picked = input.KeyCode ~= Enum.KeyCode.Escape and input.KeyCode or false -- Escape clears the bind
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 or input.UserInputType == Enum.UserInputType.MouseButton3 then
			picked = input.UserInputType
		end
		if picked ~= nil then
			listening = false
			obj:Set(picked or nil)
		end
	end))

	obj:Set(obj.Value)
	return obj
end

-- No pink / magenta in the palette.
local PALETTE = {
	Color3.fromRGB(255, 80, 80), Color3.fromRGB(255, 140, 50), Color3.fromRGB(255, 200, 60),
	Color3.fromRGB(255, 240, 100), Color3.fromRGB(170, 230, 80), Color3.fromRGB(80, 220, 120),
	Color3.fromRGB(60, 215, 190), Color3.fromRGB(80, 220, 255), Color3.fromRGB(64, 156, 255),
	Color3.fromRGB(100, 110, 255), Color3.fromRGB(150, 120, 255), Color3.fromRGB(255, 255, 255),
}

function Section:AddColor(o)
	local theme = Library.Theme
	local flag = o.Flag or o.Name
	local obj = { Value = o.Default or PALETTE[9] }

	local holder = make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y }, self.Body)
	list(holder, 6)

	local row = make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 26) }, holder)
	local lbl = text(row, o.Name, 13)
	lbl.Size = UDim2.new(1, -50, 1, 0)
	local swatch = make("TextButton", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.fromOffset(40, 20),
		Text = "",
		AutoButtonColor = false,
	}, row)
	round(swatch, 6)
	outline(swatch, theme.Outline, 1)

	local palette = make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Visible = false }, holder)
	make("UIGridLayout", { CellSize = UDim2.fromOffset(24, 24), CellPadding = UDim2.fromOffset(6, 6) }, palette)

	function obj:Set(value, silent)
		self.Value = value
		Library.Flags[flag] = value
		swatch.BackgroundColor3 = value
		if not silent then
			fire(o.Callback, value)
		end
	end

	for _, color in ipairs(PALETTE) do
		local chip = make("TextButton", { BackgroundColor3 = color, Text = "", AutoButtonColor = false }, palette)
		round(chip, 6)
		track(chip.MouseButton1Click:Connect(function()
			obj:Set(color)
			palette.Visible = false
		end))
	end
	track(swatch.MouseButton1Click:Connect(function() palette.Visible = not palette.Visible end))

	obj:Set(obj.Value, true)
	return obj
end

----------------------------------------------------------------------
-- Element registry + config files (needs writefile / readfile in the executor)
----------------------------------------------------------------------
Library.Elements = {}

for _, kind in ipairs({ "Toggle", "Slider", "Dropdown", "Keybind", "Color" }) do
	local original = Section["Add" .. kind]
	Section["Add" .. kind] = function(self, o)
		local obj = original(self, o)
		obj.Kind = kind
		Library.Elements[o.Flag or o.Name] = obj
		return obj
	end
end

local HttpService = game:GetService("HttpService")
local CONFIG_DIR = "WrenchRobRush"

local function encodeValue(obj)
	local v = obj.Value
	if obj.Kind == "Color" then
		return { r = math.floor(v.R * 255 + 0.5), g = math.floor(v.G * 255 + 0.5), b = math.floor(v.B * 255 + 0.5) }
	elseif obj.Kind == "Keybind" then
		if not v then
			return { none = true }
		end
		return { enum = v.EnumType == Enum.KeyCode and "KeyCode" or "UserInputType", name = v.Name }
	end
	return v -- Toggle: bool, Slider: number, Dropdown: string
end

local function decodeValue(obj, raw)
	if obj.Kind == "Color" and type(raw) == "table" then
		return Color3.fromRGB(raw.r or 255, raw.g or 255, raw.b or 255)
	elseif obj.Kind == "Keybind" and type(raw) == "table" then
		if raw.none then
			return nil
		end
		local ok, enumItem = pcall(function() return Enum[raw.enum][raw.name] end)
		return ok and enumItem or nil
	end
	return raw
end

function Library:CanSaveConfig()
	return typeof(writefile) == "function" and typeof(readfile) == "function" and typeof(isfile) == "function"
end

function Library:SaveConfig(name)
	if not self:CanSaveConfig() then
		return false, "this executor has no writefile / readfile / isfile"
	end
	local data = {}
	for flag, obj in pairs(self.Elements) do
		data[flag] = encodeValue(obj)
	end
	local ok, err = pcall(function()
		if typeof(isfolder) == "function" and typeof(makefolder) == "function" and not isfolder(CONFIG_DIR) then
			makefolder(CONFIG_DIR)
		end
		writefile(CONFIG_DIR .. "/" .. name .. ".json", HttpService:JSONEncode(data))
	end)
	return ok, err
end

function Library:LoadConfig(name)
	if not self:CanSaveConfig() then
		return false, "this executor has no writefile / readfile / isfile"
	end
	local path = CONFIG_DIR .. "/" .. name .. ".json"
	if not isfile(path) then
		return false, "no saved config yet"
	end
	local ok, data = pcall(function() return HttpService:JSONDecode(readfile(path)) end)
	if not ok or type(data) ~= "table" then
		return false, "config file is not valid JSON"
	end
	for flag, raw in pairs(data) do
		local obj = self.Elements[flag]
		if obj then
			fire(function() obj:Set(decodeValue(obj, raw)) end)
		end
	end
	return true
end

----------------------------------------------------------------------
-- Tab
----------------------------------------------------------------------
local Tab = {}
Tab.__index = Tab

-- opts.Collapsed = true starts the groupbox folded. Tapping the header folds / unfolds it.
function Tab:AddSection(name, opts)
	local theme = Library.Theme
	opts = opts or {}
	local frame = make("Frame", {
		BackgroundColor3 = theme.Panel,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BorderSizePixel = 0,
	}, self.Left)
	outline(frame)
	list(frame, 0)

	local accentBar = make("Frame", { Size = UDim2.new(1, 0, 0, 2), BackgroundColor3 = theme.Accent, BorderSizePixel = 0, LayoutOrder = 0 }, frame)
	bindAccent(function(color) accentBar.BackgroundColor3 = color end)
	local header = make("TextButton", {
		Size = UDim2.new(1, 0, 0, Library.Touch and 28 or 20),
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
		LayoutOrder = 1,
	}, frame)
	local title = text(header, name, 13)
	title.Position = UDim2.new(0, 6, 0, 0)
	title.Size = UDim2.new(1, -28, 1, 0)
	local glyph = text(header, "-", 13, theme.SubText, Enum.TextXAlignment.Right)
	glyph.Size = UDim2.new(1, -7, 1, 0)

	local body = make("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 2,
	}, frame)
	pad(body, 2, 7, 8, 7)
	list(body, 5)

	local collapsed = opts.Collapsed == true
	local function applyCollapse()
		body.Visible = not collapsed
		glyph.Text = collapsed and "+" or "-"
	end
	applyCollapse()
	track(header.MouseButton1Click:Connect(function()
		collapsed = not collapsed
		applyCollapse()
	end))

	table.insert(self.Boxes, frame)
	frame.LayoutOrder = #self.Boxes
	self.Reflow()

	return setmetatable({ Body = body, Page = self.Page }, Section)
end

----------------------------------------------------------------------
-- Window
----------------------------------------------------------------------
function Library:OnUnload(callback)
	table.insert(unloadCallbacks, callback)
end

function Library:Unload()
	if not self.Alive then
		return
	end
	self.Alive = false
	for _, callback in ipairs(unloadCallbacks) do
		fire(callback)
	end
	for _, conn in ipairs(connections) do
		conn:Disconnect()
	end
	table.clear(connections)
	if self.Gui then
		self.Gui:Destroy()
		self.Gui = nil
	end
end

-- kind: nil (accent), "success", "danger" or "warn"
function Library:Notify(message, seconds, kind)
	if not self.Gui or not self._toasts then
		return
	end
	local theme = self.Theme
	local barColor = theme.Accent
	if kind == "success" then
		barColor = theme.Success
	elseif kind == "danger" then
		barColor = theme.Danger
	elseif kind == "warn" then
		barColor = Color3.fromRGB(255, 190, 60)
	end
	local toast = make("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = theme.Panel,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
	}, self._toasts)
	round(toast, 8)
	local stroke = make("UIStroke", { Color = theme.Outline, Thickness = 1, Transparency = 1 }, toast)
	local bar = make("Frame", {
		Position = UDim2.new(0, 6, 0, 8),
		Size = UDim2.new(0, 3, 1, -16),
		BackgroundColor3 = barColor,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
	}, toast)
	round(bar, 2)
	local lbl = text(toast, message, 13)
	lbl.Position = UDim2.new(0, 18, 0, 0)
	lbl.Size = UDim2.new(1, -26, 0, 0)
	lbl.AutomaticSize = Enum.AutomaticSize.Y
	lbl.TextWrapped = true
	lbl.TextTransparency = 1
	pad(lbl, 9, 0, 9, 0)

	tween(toast, 0.2, { BackgroundTransparency = 0 })
	tween(stroke, 0.2, { Transparency = 0 })
	tween(bar, 0.2, { BackgroundTransparency = 0 })
	tween(lbl, 0.2, { TextTransparency = 0 })
	task.delay(seconds or 3, function()
		if toast.Parent then
			tween(toast, 0.25, { BackgroundTransparency = 1 })
			tween(stroke, 0.25, { Transparency = 1 })
			tween(bar, 0.25, { BackgroundTransparency = 1 })
			tween(lbl, 0.25, { TextTransparency = 1 })
			task.wait(0.3)
			toast:Destroy()
		end
	end)
end

-- On-screen hold button for touch devices. Returns { IsDown(), SetVisible(bool) }.
function Library:AddHoldButton(o)
	local theme = self.Theme
	local btn = make("TextButton", {
		Position = o.Position or UDim2.new(1, -96, 0.5, -34),
		Size = UDim2.fromOffset(68, 68),
		BackgroundColor3 = theme.Panel,
		BackgroundTransparency = 0.1,
		Text = o.Text or "HOLD",
		TextSize = 14,
		Font = Enum.Font.Code,
		TextColor3 = theme.Text,
		AutoButtonColor = false,
		ZIndex = 5,
		Visible = false,
	}, self.Gui)
	round(btn, 34)
	local stroke = make("UIStroke", { Color = theme.Accent, Thickness = 2 }, btn)
	bindAccent(function(color) stroke.Color = color end)

	local held = false
	track(btn.InputBegan:Connect(function(input)
		if isPress(input) then
			held = true
			tween(btn, 0.08, { BackgroundColor3 = Library.Theme.Accent })
		end
	end))
	track(UIS.InputEnded:Connect(function(input)
		if held and isPress(input) then
			held = false
			tween(btn, 0.12, { BackgroundColor3 = Library.Theme.Panel })
		end
	end))

	return {
		IsDown = function() return held end,
		SetVisible = function(_, visible)
			btn.Visible = visible
			if not visible then
				held = false
			end
		end,
	}
end

function Library:CreateWindow(o)
	local theme = self.Theme
	local gui = make("ScreenGui", {
		Name = o.Name or "WrenchUI",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, guiParent())
	self.Gui = gui

	local toasts = make("Frame", {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -12, 1, -12),
		Size = UDim2.fromOffset(250, 300),
		BackgroundTransparency = 1,
	}, gui)
	make("UIListLayout", { VerticalAlignment = Enum.VerticalAlignment.Bottom, Padding = UDim.new(0, 6) }, toasts)
	self._toasts = toasts

	local cam = workspace.CurrentCamera
	local vp = cam and cam.ViewportSize or Vector2.new(800, 400)
	local main = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = o.Size or UDim2.fromOffset(math.min(560, vp.X - (Library.Touch and 16 or 24)), math.min(370, vp.Y - (Library.Touch and 100 or 24))),
		BackgroundColor3 = theme.Background,
		BorderSizePixel = 0,
		ClipsDescendants = true,
	}, gui)
	round(main, 12)
	outline(main)
	local scale = make("UIScale", { Scale = 1 }, main)

	-- title bar
	local TOP = Library.Touch and 36 or 24
	local TABS = Library.Touch and 34 or 22
	local top = make("Frame", { Size = UDim2.new(1, 0, 0, TOP), BackgroundColor3 = theme.Panel, BackgroundTransparency = 0.2, BorderSizePixel = 0 }, main)
	local title = text(top, o.Title or "Wrench", 14, theme.Text)
	title.Font = Enum.Font.Code
	title.Position = UDim2.new(0, 14, 0, 0)
	title.Size = UDim2.new(0.6, 0, 1, 0)
	local subtitle = text(top, o.Subtitle or "", 11, theme.SubText, Enum.TextXAlignment.Right)
	subtitle.AnchorPoint = Vector2.new(1, 0)
	subtitle.Position = UDim2.new(1, -52, 0, 0)
	subtitle.Size = UDim2.new(0.35, 0, 1, 0)
	local closeBtn = make("TextButton", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -8, 0.5, 0),
		Size = UDim2.fromOffset(Library.Touch and 32 or 20, Library.Touch and 32 or 20),
		BackgroundColor3 = theme.Element,
		Text = "X",
		TextSize = 12,
		Font = Enum.Font.Code,
		TextColor3 = theme.SubText,
		AutoButtonColor = false,
	}, top)
	round(closeBtn, 7)
	track(closeBtn.MouseEnter:Connect(function() tween(closeBtn, 0.12, { TextColor3 = theme.Danger }) end))
	track(closeBtn.MouseLeave:Connect(function() tween(closeBtn, 0.12, { TextColor3 = theme.SubText }) end))
	local accentLine = make("Frame", {
		Position = UDim2.new(0, 0, 0, 0),
		Size = UDim2.new(1, 0, 0, 2),
		BackgroundColor3 = theme.Accent,
		BorderSizePixel = 0,
	}, top)
	bindAccent(function(color) accentLine.BackgroundColor3 = color end)

	-- tab strip + pages
	local tabBar = make("Frame", { Position = UDim2.new(0, 6, 0, TOP), Size = UDim2.new(1, -12, 0, TABS), BackgroundColor3 = theme.Panel, BorderSizePixel = 0 }, main)
	outline(tabBar)
	make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, SortOrder = Enum.SortOrder.LayoutOrder }, tabBar)
	local pages = make("Frame", { Position = UDim2.new(0, 0, 0, TOP + TABS + 2), Size = UDim2.new(1, 0, 1, -(TOP + TABS + 2)), BackgroundTransparency = 1 }, main)

	local function setOpen(open)
		if open then
			scale.Scale = 0.94
			main.Visible = true
			tween(scale, 0.16, { Scale = 1 })
		else
			main.Visible = false
		end
	end
	track(closeBtn.MouseButton1Click:Connect(function() setOpen(false) end))

	-- dragging (title bar)
	local dragging, dragStart, startPos = false, nil, nil
	track(top.InputBegan:Connect(function(input)
		if isPress(input) then
			dragging, dragStart, startPos = true, input.Position, main.Position
		end
	end))
	track(UIS.InputChanged:Connect(function(input)
		if dragging and isMove(input) then
			local d = input.Position - dragStart
			main.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
		end
	end))
	track(UIS.InputEnded:Connect(function(input)
		if isPress(input) then
			dragging = false
		end
	end))

	-- resize grip (bottom-right corner)
	local grip = make("TextButton", {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -2, 1, -2),
		Size = UDim2.fromOffset(Library.Touch and 34 or 24, Library.Touch and 34 or 24),
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
		ZIndex = 6,
	}, main)
	for _, def in ipairs({ { 17, 0.5, 0.5 }, { 8.5, 0.72, 0.72 } }) do
		make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(def[2], 0, def[3], 0),
			Size = UDim2.fromOffset(def[1], 2),
			Rotation = -45,
			BackgroundColor3 = theme.SubText,
			BorderSizePixel = 0,
			ZIndex = 6,
		}, grip)
	end
	local resizing, rzStart, rzSize, rzPos = false, nil, nil, nil
	track(grip.InputBegan:Connect(function(input)
		if isPress(input) then
			resizing, rzStart, rzSize, rzPos = true, input.Position, main.AbsoluteSize, main.Position
		end
	end))
	track(UIS.InputChanged:Connect(function(input)
		if resizing and isMove(input) then
			local screen = gui.AbsoluteSize
			local d = input.Position - rzStart
			local w = math.clamp(rzSize.X + d.X, 380, math.max(380, screen.X - 16))
			local h = math.clamp(rzSize.Y + d.Y, 260, math.max(260, screen.Y - 16))
			main.Size = UDim2.fromOffset(w, h)
			-- keep the top-left corner where it was (main is centre-anchored)
			main.Position = UDim2.new(rzPos.X.Scale, rzPos.X.Offset + (w - rzSize.X) / 2, rzPos.Y.Scale, rzPos.Y.Offset + (h - rzSize.Y) / 2)
		end
	end))
	track(UIS.InputEnded:Connect(function(input)
		if isPress(input) then
			resizing = false
		end
	end))

	-- keyboard toggle (harmless on mobile)
	local toggleKey = o.ToggleKey or Enum.KeyCode.RightShift
	track(UIS.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == toggleKey then
			setOpen(not main.Visible)
		end
	end))

	-- floating bubble: tap toggles the menu, drag moves it
	local fabSize = Library.Touch and 54 or 44
	local fab = make("TextButton", {
		Position = UDim2.new(0, 10, 0.5, -fabSize / 2),
		Size = UDim2.fromOffset(fabSize, fabSize),
		BackgroundColor3 = theme.Accent,
		Text = "W",
		TextSize = 18,
		Font = Enum.Font.Code,
		TextColor3 = Color3.new(1, 1, 1),
		AutoButtonColor = false,
		ZIndex = 10,
	}, gui)
	round(fab, fabSize / 2)
	local fabStroke = outline(fab, Color3.new(1, 1, 1), 2)
	fabStroke.Transparency = 0.7
	bindAccent(function(color) fab.BackgroundColor3 = color end)
	local fabDown, fabStart, fabPos, fabMoved = false, nil, nil, false
	track(fab.InputBegan:Connect(function(input)
		if isPress(input) then
			fabDown, fabStart, fabPos, fabMoved = true, input.Position, fab.Position, false
		end
	end))
	track(UIS.InputChanged:Connect(function(input)
		if fabDown and isMove(input) then
			local d = input.Position - fabStart
			if d.Magnitude > 8 then
				fabMoved = true
			end
			if fabMoved then
				fab.Position = UDim2.new(fabPos.X.Scale, fabPos.X.Offset + d.X, fabPos.Y.Scale, fabPos.Y.Offset + d.Y)
			end
		end
	end))
	track(UIS.InputEnded:Connect(function(input)
		if fabDown and isPress(input) then
			fabDown = false
			if not fabMoved then
				setOpen(not main.Visible)
			end
		end
	end))

	local window = { Tabs = {}, SetOpen = setOpen }

	function window:AddTab(name)
		local button = make("TextButton", {
			Size = UDim2.new(1, 0, 1, 0),
			BackgroundColor3 = theme.Element,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			AutoButtonColor = false,
			Text = name,
			TextSize = 13,
			Font = Enum.Font.Code,
			TextColor3 = theme.SubText,
			TextTruncate = Enum.TextTruncate.AtEnd,
			LayoutOrder = #self.Tabs + 1,
		}, tabBar)
		local indicator = make("Frame", {
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, 0, 1, 0),
			Size = UDim2.new(1, 0, 0, 2),
			BackgroundColor3 = theme.Accent,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
		}, button)

		local page = make("ScrollingFrame", {
			Size = UDim2.new(1, 0, 1, 0),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ScrollBarThickness = 2,
			ScrollBarImageColor3 = theme.Accent,
			CanvasSize = UDim2.new(),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			ScrollingDirection = Enum.ScrollingDirection.Y,
			Visible = false,
		}, pages)
		pad(page, 6)
		local function column()
			local c = make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y }, page)
			list(c, 8)
			return c
		end
		local left, right = column(), column()
		bindAccent(function(color)
			page.ScrollBarImageColor3 = color
			indicator.BackgroundColor3 = color
		end)

		local tab = setmetatable({ Page = page, Button = button, Indicator = indicator, Left = left, Boxes = {} }, Tab)

		-- two columns when there is room, one column on narrow screens
		function tab.Reflow()
			local two = main.AbsoluteSize.X >= 440
			left.Size = two and UDim2.new(0.5, -4, 0, 0) or UDim2.new(1, 0, 0, 0)
			right.Size = UDim2.new(0.5, -4, 0, 0)
			right.Position = UDim2.new(0.5, 4, 0, 0)
			right.Visible = two
			for index, box in ipairs(tab.Boxes) do
				box.Parent = (two and index % 2 == 0) and right or left
			end
		end
		track(main:GetPropertyChangedSignal("AbsoluteSize"):Connect(tab.Reflow))
		tab.Reflow()

		table.insert(self.Tabs, tab)
		for _, t in ipairs(self.Tabs) do
			t.Button.Size = UDim2.new(1 / #self.Tabs, 0, 1, 0)
		end

		local function select()
			for _, t in ipairs(window.Tabs) do
				t.Page.Visible = false
				t.Button.BackgroundTransparency = 1
				t.Button.TextColor3 = Library.Theme.SubText
				t.Indicator.BackgroundTransparency = 1
			end
			page.Visible = true
			button.BackgroundTransparency = 0
			button.TextColor3 = Library.Theme.Text
			indicator.BackgroundTransparency = 0
		end
		track(button.MouseButton1Click:Connect(select))
		if #self.Tabs == 1 then
			select()
		end
		return tab
	end

	return window
end

----------------------------------------------------------------------
-- Rob Rush script
----------------------------------------------------------------------
local Players = game:GetService("Players")
local GuiService = game:GetService("GuiService")

local LocalPlayer = Players.LocalPlayer
local Camera = workspace.CurrentCamera
local Mouse = LocalPlayer:GetMouse()
local new = make

-- Untuned constant: silent aim redirects only calls whose ray origin is this close to the camera or local root.
local ORIGIN_RADIUS = 25

local hasHooks = typeof(hookmetamethod) == "function"
	and typeof(newcclosure) == "function"
	and typeof(checkcaller) == "function"
	and typeof(getnamecallmethod) == "function"

----------------------------------------------------------------------
-- UI
----------------------------------------------------------------------
local window = Library:CreateWindow({ Name = "WrenchRobRush", Title = "Wrench", Subtitle = "Rob Rush  |  v1" })
local combat = window:AddTab("Combat")
local espTab = window:AddTab("ESP")
local visuals = window:AddTab("Visuals")
local settings = window:AddTab("Settings")

local PARTS = { "Head", "UpperTorso", "Torso", "HumanoidRootPart" }
local PRIORITIES = { "Closest to crosshair", "Closest distance", "Lowest health" }

-- Combat: aimbot
local aim = combat:AddSection("Aimbot")
aim:AddToggle({ Name = "Enabled", Flag = "AimEnabled", Default = false })
aim:AddDropdown({ Name = "Activation", Flag = "AimMode", Options = { "Hold button", "Always on" }, Default = "Hold button" })
local aimKey = aim:AddKeybind({ Name = "Aim key (PC)", Flag = "AimKey", Default = Enum.UserInputType.MouseButton2 })
aim:AddDropdown({ Name = "Aim origin", Flag = "AimOrigin", Options = { "Screen center", "Last touch" }, Default = "Screen center" })
aim:AddDropdown({ Name = "Target part", Flag = "AimPart", Options = PARTS, Default = "UpperTorso" })
aim:AddDropdown({ Name = "Priority", Flag = "AimPriority", Options = PRIORITIES, Default = "Closest to crosshair" })
aim:AddToggle({ Name = "Sticky target", Flag = "AimSticky", Default = true })
aim:AddSlider({ Name = "FOV radius", Flag = "AimFOV", Min = 10, Max = 600, Default = 80, Suffix = " px" })
aim:AddSlider({ Name = "Strength", Flag = "AimStrength", Min = 1, Max = 100, Default = 12, Suffix = "%" })
aim:AddSlider({ Name = "Max turn speed", Flag = "AimMaxSpeed", Min = 20, Max = 720, Default = 90, Increment = 5, Suffix = " deg/s" })
aim:AddSlider({ Name = "Prediction", Flag = "AimPrediction", Min = 0, Max = 0.3, Default = 0, Increment = 0.01, Suffix = " s" })
aim:AddSlider({ Name = "Max distance", Flag = "AimMaxDist", Min = 50, Max = 2000, Default = 600, Suffix = " st" })
aim:AddToggle({ Name = "Team check", Flag = "AimTeam", Default = false })
aim:AddToggle({ Name = "Wall check", Flag = "AimWall", Default = true })
aim:AddToggle({ Name = "Draw FOV circle", Flag = "AimShowFOV", Default = true })
aim:AddColor({ Name = "FOV color", Flag = "AimFOVColor", Default = Color3.fromRGB(64, 156, 255) })

-- Combat: silent aim — the simple approach (redirect Mouse.Hit/Target + Raycast/FindPartOnRay), no
-- game-specific gun hook, since there's nothing to reverse-engineer it against yet.
local installLegacyHooks
local silent = combat:AddSection("Silent aim")
silent:AddLabel(hasHooks and "Hooks: available" or "Hooks: this executor lacks hookmetamethod / newcclosure / checkcaller / getnamecallmethod")
silent:AddToggle({ Name = "Enabled", Flag = "SilentEnabled", Default = false, Callback = function(on)
	if on then
		installLegacyHooks()
	end
end })
silent:AddDropdown({ Name = "Target part", Flag = "SilentPart", Options = PARTS, Default = "Head" })
silent:AddDropdown({ Name = "Priority", Flag = "SilentPriority", Options = PRIORITIES, Default = "Closest to crosshair" })
silent:AddSlider({ Name = "FOV radius", Flag = "SilentFOV", Min = 10, Max = 800, Default = 200, Suffix = " px" })
silent:AddSlider({ Name = "Hit chance", Flag = "SilentHitChance", Min = 1, Max = 100, Default = 100, Suffix = "%" })
silent:AddSlider({ Name = "Prediction", Flag = "SilentPrediction", Min = 0, Max = 0.3, Default = 0, Increment = 0.01, Suffix = " s" })
silent:AddSlider({ Name = "Max distance", Flag = "SilentMaxDist", Min = 50, Max = 2000, Default = 600, Suffix = " st" })
silent:AddToggle({ Name = "Team check", Flag = "SilentTeam", Default = false })
silent:AddToggle({ Name = "Wall check", Flag = "SilentWall", Default = true })
silent:AddToggle({ Name = "Draw FOV circle", Flag = "SilentShowFOV", Default = true })
silent:AddColor({ Name = "FOV color", Flag = "SilentFOVColor", Default = Color3.fromRGB(150, 120, 255) })

local silentAdv = combat:AddSection("Silent aim (advanced, optional)", { Collapsed = true })
silentAdv:AddLabel("Off by default. The simple hooks above already redirect Mouse.Hit/Target and Raycast/FindPartOnRay, which is real silent aim on its own.")
silentAdv:AddToggle({ Name = "Redirect camera rays", Flag = "SilentCamRay", Default = false, Callback = function(on)
	if on then
		installLegacyHooks()
	end
end })
silentAdv:AddLabel("Camera-ray redirect is the broadest hook: it can also catch the game's own tap/click targeting (menus, NPCs). Leave it off unless the two above aren't enough, and turn it off again before interacting with anything.")

-- ESP tab
local esp = espTab:AddSection("Player ESP")
esp:AddToggle({ Name = "Enabled", Flag = "EspEnabled", Default = false })
esp:AddDropdown({ Name = "Box style", Flag = "EspBoxStyle", Options = { "Corner", "Full", "Off" }, Default = "Corner" })
esp:AddToggle({ Name = "Box fill", Flag = "EspFill", Default = true })
esp:AddSlider({ Name = "Max distance", Flag = "EspMaxDist", Min = 100, Max = 3000, Default = 1500, Suffix = " st" })
esp:AddToggle({ Name = "Skeleton", Flag = "EspSkeleton", Default = false })
esp:AddToggle({ Name = "Tracers", Flag = "EspTracer", Default = false })
esp:AddDropdown({ Name = "Tracer origin", Flag = "EspTracerOrigin", Options = { "Bottom", "Center", "Top" }, Default = "Bottom" })
esp:AddToggle({ Name = "Off-screen arrows", Flag = "EspArrows", Default = true })

local info = espTab:AddSection("Info")
info:AddToggle({ Name = "Name", Flag = "EspName", Default = true })
info:AddToggle({ Name = "Weapon", Flag = "EspWeapon", Default = true })
info:AddToggle({ Name = "Health bar", Flag = "EspHealth", Default = true })
info:AddToggle({ Name = "Health text", Flag = "EspHealthText", Default = false })
info:AddToggle({ Name = "Distance", Flag = "EspDistance", Default = true })

local colors = espTab:AddSection("Colors")
colors:AddColor({ Name = "ESP color", Flag = "EspColor", Default = Color3.fromRGB(80, 220, 255) })
colors:AddColor({ Name = "Low health color", Flag = "EspLowColor", Default = Color3.fromRGB(255, 80, 90) })

-- Visuals tab
local chams = visuals:AddSection("Chams")
chams:AddToggle({ Name = "Player chams", Flag = "ChamsEnabled", Default = false })
chams:AddToggle({ Name = "Tool chams (their weapon)", Flag = "ToolChamsEnabled", Default = false })
chams:AddLabel("Roblox caps concurrent Highlights around 31. With both on in a full server, some may silently stop glowing — that's the engine's limit, not a bug here.")
chams:AddSlider({ Name = "Fill transparency", Flag = "ChamsFill", Min = 0, Max = 1, Default = 0.6, Increment = 0.05 })
chams:AddColor({ Name = "Fill color", Flag = "ChamsFillColor", Default = Color3.fromRGB(64, 156, 255) })
chams:AddColor({ Name = "Outline color", Flag = "ChamsOutlineColor", Default = Color3.fromRGB(255, 255, 255) })

local radar = visuals:AddSection("Radar")
radar:AddToggle({ Name = "Enabled", Flag = "RadarEnabled", Default = false })
radar:AddSlider({ Name = "Range", Flag = "RadarRange", Min = 100, Max = 3000, Default = 1000, Suffix = " st" })
radar:AddSlider({ Name = "Size", Flag = "RadarSize", Min = 100, Max = 260, Default = 160, Suffix = " px" })

-- Settings tab
local ACCENTS = {
	Blue = Color3.fromRGB(64, 156, 255),
	Cyan = Color3.fromRGB(40, 205, 225),
	Emerald = Color3.fromRGB(60, 210, 130),
	Amber = Color3.fromRGB(255, 170, 50),
	Crimson = Color3.fromRGB(240, 70, 80),
	Violet = Color3.fromRGB(140, 115, 255),
}
local menu = settings:AddSection("Menu")
menu:AddLabel("Tap the W bubble to open or close. Drag it to move. RightShift toggles on PC.")
menu:AddDropdown({
	Name = "Accent",
	Flag = "MenuAccent",
	Options = { "Blue", "Cyan", "Emerald", "Amber", "Crimson", "Violet" },
	Default = "Blue",
	Callback = function(name) Library:SetAccent(ACCENTS[name]) end,
})
local configSection = settings:AddSection("Config")
configSection:AddLabel(Library:CanSaveConfig() and "Saves every setting to WrenchRobRush/default.json in your executor's workspace folder." or "This executor has no writefile / readfile, so configs cannot be saved.")
configSection:AddButton({ Name = "Save config", Callback = function()
	local ok, err = Library:SaveConfig("default")
	Library:Notify(ok and "Config saved" or ("Save failed: " .. tostring(err)), 3, ok and "success" or "danger")
end })
configSection:AddButton({ Name = "Load config", Callback = function()
	local ok, err = Library:LoadConfig("default")
	Library:Notify(ok and "Config loaded" or ("Load failed: " .. tostring(err)), 3, ok and "success" or "danger")
end })
menu:AddButton({ Name = "Unload", Danger = true, Callback = function() Library:Unload() end })

local aimHold = Library:AddHoldButton({ Text = "AIM", Position = UDim2.new(1, -96, 0.5, -34) })

local F = Library.Flags

----------------------------------------------------------------------
-- Aim origin (touch: screen center by default, or the last touch)
----------------------------------------------------------------------
local lastTouch = nil
local touchConns = {}
local function rememberTouch(touch, processed)
	if not processed then
		local inset = GuiService:GetGuiInset() -- touch positions exclude the inset, viewport coordinates include it
		lastTouch = Vector2.new(touch.Position.X + inset.X, touch.Position.Y + inset.Y)
	end
end
table.insert(touchConns, UIS.TouchStarted:Connect(rememberTouch))
table.insert(touchConns, UIS.TouchMoved:Connect(rememberTouch))

local function aimOrigin()
	if F.AimOrigin == "Last touch" and lastTouch then
		return lastTouch
	end
	return Camera.ViewportSize / 2
end

----------------------------------------------------------------------
-- Targeting
----------------------------------------------------------------------
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function aliveHumanoid(char)
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum and hum.Health > 0 then
		return hum
	end
	return nil
end

local function finite(v)
	return v.X == v.X and v.Y == v.Y and v.Z == v.Z
		and math.abs(v.X) < 1e6 and math.abs(v.Y) < 1e6 and math.abs(v.Z) < 1e6
end

-- Line of sight from the camera. Nearly invisible / non-queryable parts do not block (uncalibrated:
-- Rob Rush's own bullet rules are unknown, so this is a best guess at "would a shot get through").
local visCache = setmetatable({}, { __mode = "k" }) -- [part] = { ok, t }; raycasts are the main per-frame cost

local function isVisible(part, char)
	local cached = visCache[part]
	local now = os.clock()
	if cached and now - cached.t < 0.1 then -- re-check 10x/s per target, not 60-200x/s
		return cached.ok
	end
	local ignore = { LocalPlayer.Character, char, Camera }
	local origin = Camera.CFrame.Position
	local dir = part.Position - origin
	local ok = false
	for _ = 1, 5 do
		rayParams.FilterDescendantsInstances = ignore
		local hit = workspace:Raycast(origin, dir, rayParams)
		if not hit then
			ok = true
			break
		end
		local inst = hit.Instance
		if inst.Transparency >= 0.95 or not inst.CanQuery then
			table.insert(ignore, inst)
		else
			break
		end
	end
	visCache[part] = { ok = ok, t = now }
	return ok
end

local PART_FALLBACK = { UpperTorso = "Torso", Torso = "UpperTorso" } -- R15 <-> R6 names

local function resolvePart(char, name)
	return char:FindFirstChild(name)
		or (PART_FALLBACK[name] and char:FindFirstChild(PART_FALLBACK[name]))
		or char:FindFirstChild("HumanoidRootPart")
end

-- cfg: { Part, FOV, Team, Wall, MaxDist, Priority }  ->  part, score  (nil when not a valid target)
local function evaluate(plr, cfg, origin, camPos)
	if plr == LocalPlayer then
		return nil
	end
	local char = plr.Character
	local hum = aliveHumanoid(char)
	if not hum then
		return nil
	end
	if cfg.Team and plr.Team ~= nil and plr.Team == LocalPlayer.Team then
		return nil
	end
	local part = resolvePart(char, cfg.Part)
	if not part then
		return nil
	end
	local pos = part.Position
	if not finite(pos) then
		return nil
	end
	local dist = (pos - camPos).Magnitude
	if dist > cfg.MaxDist then
		return nil
	end
	local screen, onScreen = Camera:WorldToViewportPoint(pos)
	if not onScreen or screen.Z <= 0 then
		return nil
	end
	local d2 = (Vector2.new(screen.X, screen.Y) - origin).Magnitude
	if d2 > cfg.FOV then
		return nil
	end
	if cfg.Wall and not isVisible(part, char) then
		return nil
	end
	local score = d2
	if cfg.Priority == "Closest distance" then
		score = dist
	elseif cfg.Priority == "Lowest health" then
		score = hum.Health
	end
	return part, score
end

local function pickTarget(cfg, origin)
	local camPos = Camera.CFrame.Position
	local bestPart, bestPlr, bestScore
	for _, plr in ipairs(Players:GetPlayers()) do
		local part, score = evaluate(plr, cfg, origin, camPos)
		if part and (not bestScore or score < bestScore) then
			bestPart, bestPlr, bestScore = part, plr, score
		end
	end
	return bestPart, bestPlr
end

local function predicted(part, seconds)
	local v = part.AssemblyLinearVelocity
	if v.X ~= v.X or v.Y ~= v.Y or v.Z ~= v.Z then -- NaN guard
		v = Vector3.zero
	end
	return part.Position + v * seconds
end

local function cfgFor(prefix)
	return {
		Part = F[prefix .. "Part"],
		FOV = F[prefix .. "FOV"],
		Team = F[prefix .. "Team"],
		Wall = F[prefix .. "Wall"],
		MaxDist = F[prefix .. "MaxDist"],
		Priority = F[prefix .. "Priority"],
	}
end

-- Written once per frame by the render step; the hooks only READ these. The hooks must not call any
-- Instance method (FindFirstChild, GetPlayers, ...) because that overwrites the executor's saved
-- namecall method and breaks the pass-through call to the original __namecall.
local State = {
	Silent = nil, -- { part, pos }
	Cam = nil,
	CamPos = nil,
	RootPos = nil,
	RollAt = 0,
	RollOk = true,
}

----------------------------------------------------------------------
-- Silent aim hooks
----------------------------------------------------------------------
local function nearLocal(origin)
	if State.CamPos and (State.CamPos - origin).Magnitude <= ORIGIN_RADIUS then
		return true
	end
	return State.RootPos ~= nil and (State.RootPos - origin).Magnitude <= ORIGIN_RADIUS
end

-- Hit chance is rolled once per short window, not once per call, so one shot cannot half-redirect.
local function rollHit()
	local now = os.clock()
	if now - State.RollAt > 0.25 then
		State.RollAt = now
		State.RollOk = math.random(1, 100) <= (F.SilentHitChance or 100)
	end
	return State.RollOk
end

local hooksInstalled = false
installLegacyHooks = function()
	if hooksInstalled or not hasHooks then
		return
	end
	local ok, err = pcall(function()
		local oldIndex
		oldIndex = hookmetamethod(game, "__index", newcclosure(function(self, key)
			local s = State.Silent
			if s and self == Mouse and Library.Alive and not checkcaller() then -- Mouse.Hit/Target redirect is always part of the simple silent aim
				if key == "Hit" or key == "Target" or key == "UnitRay" then
					if rollHit() then
						if key == "Hit" then
							return CFrame.new(s.pos)
						elseif key == "Target" then
							return s.part
						elseif State.CamPos then
							local toTarget = s.pos - State.CamPos
							if toTarget.Magnitude > 0.001 then
								return Ray.new(State.CamPos, toTarget.Unit)
							end
						end
					end
				end
			end
			return oldIndex(self, key)
		end))

		local oldNamecall
		oldNamecall = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
			local method = getnamecallmethod()
			local s = State.Silent
			if s and Library.Alive and not checkcaller() then
				if self == workspace then -- Raycast/FindPartOnRay redirect is always part of the simple silent aim
					if method == "Raycast" then
						local args = table.pack(...)
						local origin, dir = args[1], args[2]
						if typeof(origin) == "Vector3" and typeof(dir) == "Vector3" and nearLocal(origin) and rollHit() then
							local toTarget = s.pos - origin
							if toTarget.Magnitude > 0.001 then
								-- length: long enough to actually reach the target
								args[2] = toTarget.Unit * math.max(dir.Magnitude, toTarget.Magnitude + 5)
								return oldNamecall(self, table.unpack(args, 1, args.n))
							end
						end
					elseif method == "FindPartOnRay" or method == "FindPartOnRayWithIgnoreList" or method == "FindPartOnRayWithWhitelist" then
						local args = table.pack(...)
						local ray = args[1]
						if typeof(ray) == "Ray" and nearLocal(ray.Origin) and rollHit() then
							local toTarget = s.pos - ray.Origin
							if toTarget.Magnitude > 0.001 then
								args[1] = Ray.new(ray.Origin, toTarget.Unit * math.max(ray.Direction.Magnitude, toTarget.Magnitude + 5))
								return oldNamecall(self, table.unpack(args, 1, args.n))
							end
						end
					end
				elseif self == State.Cam and F.SilentCamRay and (method == "ViewportPointToRay" or method == "ScreenPointToRay") then
					local ray = oldNamecall(self, ...)
					if typeof(ray) == "Ray" and rollHit() then
						local toTarget = s.pos - ray.Origin
						if toTarget.Magnitude > 0.001 then
							return Ray.new(ray.Origin, toTarget.Unit * ray.Direction.Magnitude)
						end
					end
					return ray
				end
			end
			return oldNamecall(self, ...)
		end))
	end)
	hooksInstalled = ok
	if not ok then
		Library:Notify("Hook install failed: " .. tostring(err), 6)
	end
end

----------------------------------------------------------------------
-- Overlay (ESP + FOV circles + radar as GUI frames, no Drawing API)
-- Sits at ZIndex 0 so the menu (ZIndex 1) renders above it.
----------------------------------------------------------------------
local overlay = new("Frame", {
	Name = "Overlay",
	BackgroundTransparency = 1,
	Size = UDim2.fromScale(1, 1),
	ZIndex = 0,
	Active = false,
}, Library.Gui)

local function makeCircle(thickness)
	local frame = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundTransparency = 1,
		Visible = false,
	}, overlay)
	new("UICorner", { CornerRadius = UDim.new(1, 0) }, frame)
	local stroke = new("UIStroke", { Thickness = thickness }, frame)
	return frame, stroke
end

local aimCircle, aimStroke = makeCircle(1.5)
local silentCircle, silentStroke = makeCircle(1.5)

local function setCircle(frame, stroke, visible, center, radius, color)
	frame.Visible = visible
	if visible then
		frame.Position = UDim2.fromOffset(center.X, center.Y)
		frame.Size = UDim2.fromOffset(radius * 2, radius * 2)
		stroke.Color = color
	end
end

local BLACK = Color3.new(0, 0, 0)
local WHITE = Color3.new(1, 1, 1)
local espEntries = {}

local function outlineFrame(parent, thickness, color, z)
	local frame = new("Frame", { BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = z or 1 }, parent)
	local stroke = new("UIStroke", { Thickness = thickness, Color = color or BLACK }, frame)
	return frame, stroke
end

local function solidFrame(parent, color, z)
	return new("Frame", { BackgroundColor3 = color, BorderSizePixel = 0, ZIndex = z or 1 }, parent)
end

-- One L-shaped corner: a horizontal and a vertical bar inside a small frame.
-- (A UIStroke on a transparent frame draws a full square, not an L.)
local function corner(parent, atRight, atBottom)
	local f = new("Frame", { BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromOffset(10, 10) }, parent)
	local h = solidFrame(f, WHITE, 3)
	h.Size = UDim2.new(1, 0, 0, 2)
	h.AnchorPoint = Vector2.new(0, atBottom and 1 or 0)
	h.Position = UDim2.new(0, 0, atBottom and 1 or 0, 0)
	local v = solidFrame(f, WHITE, 3)
	v.Size = UDim2.new(0, 2, 1, 0)
	v.AnchorPoint = Vector2.new(atRight and 1 or 0, 0)
	v.Position = UDim2.new(atRight and 1 or 0, 0, 0, 0)
	return f, h, v
end

local function label(parent, size, bold)
	return new("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(220, size + 2),
		TextSize = size,
		Font = bold and Enum.Font.GothamBold or Enum.Font.GothamMedium,
		TextStrokeTransparency = 0,
		TextColor3 = WHITE,
	}, parent)
end

-- Generic R15 / R6 skeletons as part-name pairs. Rob Rush's rig may not match 1:1 — verify in game
-- before trusting it at range.
local SKELETON_R15 = {
	{ "Head", "UpperTorso" }, { "UpperTorso", "LowerTorso" },
	{ "UpperTorso", "LeftUpperArm" }, { "LeftUpperArm", "LeftLowerArm" }, { "LeftLowerArm", "LeftHand" },
	{ "UpperTorso", "RightUpperArm" }, { "RightUpperArm", "RightLowerArm" }, { "RightLowerArm", "RightHand" },
	{ "LowerTorso", "LeftUpperLeg" }, { "LeftUpperLeg", "LeftLowerLeg" }, { "LeftLowerLeg", "LeftFoot" },
	{ "LowerTorso", "RightUpperLeg" }, { "RightUpperLeg", "RightLowerLeg" }, { "RightLowerLeg", "RightFoot" },
}
local SKELETON_R6 = {
	{ "Head", "Torso" }, { "Torso", "Left Arm" }, { "Torso", "Right Arm" },
	{ "Torso", "Left Leg" }, { "Torso", "Right Leg" },
}

local function makeEsp(plr)
	if espEntries[plr] or plr == LocalPlayer then
		return
	end
	local container = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false }, overlay)
	local e = { Container = container, SkeletonLines = {} }

	e.Fill = solidFrame(container, WHITE, 1)
	e.Fill.BackgroundTransparency = 0.88
	e.BoxOutline = outlineFrame(container, 3, nil, 2)
	e.Box, e.BoxStroke = outlineFrame(container, 1, WHITE, 2)

	local tlH, tlV, trH, trV, blH, blV, brH, brV
	e.TL, tlH, tlV = corner(container, false, false)
	e.TR, trH, trV = corner(container, true, false)
	e.BL, blH, blV = corner(container, false, true)
	e.BR, brH, brV = corner(container, true, true)
	e.CornerBars = { tlH, tlV, trH, trV, blH, blV, brH, brV }
	for _, bar in ipairs(e.CornerBars) do
		new("UIStroke", { Thickness = 1, Color = BLACK }, bar) -- dark edge so the corners read on bright maps
	end

	e.Name = label(container, 13, true)
	e.Name.AnchorPoint = Vector2.new(0.5, 1)
	e.Weapon = label(container, 11)
	e.Weapon.AnchorPoint = Vector2.new(0.5, 0)
	e.Dist = label(container, 11)
	e.Dist.AnchorPoint = Vector2.new(0.5, 0)
	e.HealthText = label(container, 11)
	e.HealthText.AnchorPoint = Vector2.new(0, 0.5)
	e.HealthText.TextXAlignment = Enum.TextXAlignment.Left

	e.HealthBack = solidFrame(container, BLACK, 2)
	e.Health = solidFrame(container, Color3.fromRGB(80, 255, 100), 3)
	e.Health.AnchorPoint = Vector2.new(0, 1)
	e.Tracer = solidFrame(container, WHITE, 1)
	e.Tracer.AnchorPoint = Vector2.new(0.5, 0.5)

	-- off-screen marker: a small bar placed on a ring and rotated radially (no external asset needed)
	e.Arrow = new("Frame", {
		BackgroundColor3 = WHITE,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(20, 7),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Visible = false,
	}, overlay)
	new("UICorner", { CornerRadius = UDim.new(0, 3) }, e.Arrow)
	new("UIStroke", { Thickness = 1, Color = BLACK }, e.Arrow)

	-- Roblox caps concurrent Highlights (~31)
	e.Highlight = new("Highlight", { DepthMode = Enum.HighlightDepthMode.AlwaysOnTop, Enabled = false }, Library.Gui)
	e.ToolHighlight = new("Highlight", { DepthMode = Enum.HighlightDepthMode.AlwaysOnTop, Enabled = false }, Library.Gui)

	espEntries[plr] = e
end

local function removeEsp(plr)
	local e = espEntries[plr]
	if e then
		e.Container:Destroy()
		e.Highlight:Destroy()
		e.ToolHighlight:Destroy()
		e.Arrow:Destroy()
		if e.RadarDot then
			e.RadarDot:Destroy()
		end
		espEntries[plr] = nil
	end
end

----------------------------------------------------------------------
-- Radar (2D top-down, forward-up — rotates with the camera's yaw)
----------------------------------------------------------------------
local radarFrame = new("Frame", {
	AnchorPoint = Vector2.new(0, 1),
	Position = UDim2.new(0, 12, 1, -12),
	BackgroundColor3 = Color3.fromRGB(14, 16, 22),
	BackgroundTransparency = 0.2,
	Visible = false,
}, Library.Gui)
new("UICorner", { CornerRadius = UDim.new(1, 0) }, radarFrame)
local radarStroke = new("UIStroke", { Color = Library.Theme.Accent, Thickness = 1.5 }, radarFrame)
bindAccent(function(color) radarStroke.Color = color end)
local radarSelf = new("Frame", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Size = UDim2.fromOffset(6, 6),
	BackgroundColor3 = WHITE,
}, radarFrame)
new("UICorner", { CornerRadius = UDim.new(1, 0) }, radarSelf)

local function updateRadar()
	local size = F.RadarSize
	radarFrame.Visible = F.RadarEnabled
	if not F.RadarEnabled then
		return
	end
	radarFrame.Size = UDim2.fromOffset(size, size)
	radarSelf.Position = UDim2.fromOffset(size / 2, size / 2)

	local camCf = Camera.CFrame
	local range = F.RadarRange
	for plr, e in pairs(espEntries) do
		local char = plr.Character
		local hum = aliveHumanoid(char)
		local root = hum and char:FindFirstChild("HumanoidRootPart")
		if not e.RadarDot then
			e.RadarDot = new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Size = UDim2.fromOffset(6, 6),
				BackgroundColor3 = F.EspColor,
			}, radarFrame)
			new("UICorner", { CornerRadius = UDim.new(1, 0) }, e.RadarDot)
		end
		if root then
			local rel = camCf:PointToObjectSpace(root.Position) -- X = right, Z = back
			local dist2d = Vector2.new(rel.X, rel.Z).Magnitude
			if dist2d <= range then
				local alpha = (size / 2 - 4) / range
				e.RadarDot.Position = UDim2.fromOffset(size / 2 + rel.X * alpha, size / 2 + rel.Z * alpha)
				e.RadarDot.Visible = true
				e.RadarDot.BackgroundColor3 = F.EspColor
			else
				e.RadarDot.Visible = false
			end
		else
			e.RadarDot.Visible = false
		end
	end
end

----------------------------------------------------------------------
-- ESP update
----------------------------------------------------------------------
local function hideEsp(e)
	e.Container.Visible = false
	e.Arrow.Visible = false
end

local function updateEsp(plr, e)
	local char = plr.Character
	local hum = aliveHumanoid(char)
	local root = hum and char:FindFirstChild("HumanoidRootPart")

	if not root or not finite(root.Position) then
		hideEsp(e)
		e.Highlight.Enabled = false
		return
	end

	local dist = (Camera.CFrame.Position - root.Position).Magnitude

	-- Chams
	local hl = e.Highlight
	hl.Enabled = F.ChamsEnabled and dist <= F.EspMaxDist
	if hl.Enabled then
		hl.Adornee = char
		hl.FillColor = F.ChamsFillColor
		hl.OutlineColor = F.ChamsOutlineColor
		hl.FillTransparency = F.ChamsFill
	end

	-- Tool chams: their equipped weapon, same color rules, counts separately against Roblox's
	-- concurrent-Highlight cap (see label in the Chams section).
	local tool = char:FindFirstChildOfClass("Tool")
	local thl = e.ToolHighlight
	thl.Enabled = F.ToolChamsEnabled and tool ~= nil and dist <= F.EspMaxDist
	if thl.Enabled then
		thl.Adornee = tool
		thl.FillColor = F.ChamsFillColor
		thl.OutlineColor = F.ChamsOutlineColor
		thl.FillTransparency = F.ChamsFill
	end

	local showThisOne = F.EspEnabled and dist <= F.EspMaxDist
	if not showThisOne then
		hideEsp(e)
		return
	end

	-- Box extents approximated from root position (default-avatar proportions, not measured per rig).
	local top = Camera:WorldToViewportPoint(root.Position + Vector3.new(0, 2.8, 0))
	local bottom = Camera:WorldToViewportPoint(root.Position - Vector3.new(0, 3.2, 0))
	local vp = Camera.ViewportSize
	local inFront = top.Z > 0 and bottom.Z > 0
	local h = math.abs(bottom.Y - top.Y)
	local w = h * 0.55
	local y = math.min(top.Y, bottom.Y)
	local x = top.X - w / 2
	local onScreen = inFront
		and top.X == top.X and y == y
		and (x + w >= 0) and (x <= vp.X)
		and (y + h >= 0) and (y <= vp.Y) -- any overlap with the viewport counts, not just the head point

	local healthFrac = math.clamp(hum.Health / math.max(hum.MaxHealth, 1), 0, 1)
	local color = (healthFrac < 0.3) and F.EspLowColor or F.EspColor

	-- off-screen marker on a ring around the screen center, pointing toward the target
	if F.EspArrows and not onScreen then
		local rel = Camera.CFrame:VectorToObjectSpace(root.Position - Camera.CFrame.Position) -- X right, Y up, Z back
		local screenDir = Vector2.new(rel.X, -rel.Y)
		if screenDir.Magnitude < 0.001 then
			screenDir = Vector2.new(0, rel.Z > 0 and 1 or -1) -- dead behind / dead ahead
		end
		screenDir = screenDir.Unit
		local center = vp / 2
		local ringRadius = math.min(vp.X, vp.Y) / 2 - 40
		e.Arrow.Position = UDim2.fromOffset(center.X + screenDir.X * ringRadius, center.Y + screenDir.Y * ringRadius)
		e.Arrow.Rotation = math.deg(math.atan2(screenDir.Y, screenDir.X))
		e.Arrow.BackgroundColor3 = color
		e.Arrow.Visible = true
	else
		e.Arrow.Visible = false
	end

	if not onScreen then
		e.Container.Visible = false
		return
	end
	e.Container.Visible = true

	local style = F.EspBoxStyle
	local showBox = F.EspEnabled and style ~= "Off"
	local full, corners = showBox and style == "Full", showBox and style == "Corner"
	e.Box.Visible, e.BoxOutline.Visible = full, full
	e.TL.Visible, e.TR.Visible, e.BL.Visible, e.BR.Visible = corners, corners, corners, corners

	e.Fill.Visible = F.EspFill and showBox
	if e.Fill.Visible then
		e.Fill.Position, e.Fill.Size = UDim2.fromOffset(x, y), UDim2.fromOffset(w, h)
		e.Fill.BackgroundColor3 = color
	end

	if full then
		local pos, size = UDim2.fromOffset(x, y), UDim2.fromOffset(w, h)
		e.Box.Position, e.Box.Size, e.BoxStroke.Color = pos, size, color
		e.BoxOutline.Position, e.BoxOutline.Size = pos, size
	elseif corners then
		local cs = math.clamp(w * 0.3, 6, 16)
		e.TL.Position, e.TL.Size = UDim2.fromOffset(x, y), UDim2.fromOffset(cs, cs)
		e.TR.Position, e.TR.Size = UDim2.fromOffset(x + w - cs, y), UDim2.fromOffset(cs, cs)
		e.BL.Position, e.BL.Size = UDim2.fromOffset(x, y + h - cs), UDim2.fromOffset(cs, cs)
		e.BR.Position, e.BR.Size = UDim2.fromOffset(x + w - cs, y + h - cs), UDim2.fromOffset(cs, cs)
		for _, bar in ipairs(e.CornerBars) do
			bar.BackgroundColor3 = color
		end
	end

	e.Name.Visible = F.EspName
	if F.EspName then
		e.Name.Text, e.Name.TextColor3 = plr.DisplayName, WHITE
		e.Name.Position = UDim2.fromOffset(top.X, y - 4)
	end

	local lineY = y + h + 3
	e.Weapon.Visible = F.EspWeapon
	if F.EspWeapon then
		e.Weapon.Text = tool and tool.Name or "Unarmed"
		e.Weapon.TextColor3 = tool and Color3.fromRGB(235, 235, 245) or Color3.fromRGB(150, 156, 170)
		e.Weapon.Position = UDim2.fromOffset(top.X, lineY)
		lineY = lineY + 13
	end

	e.Dist.Visible = F.EspDistance
	if F.EspDistance then
		e.Dist.Text = string.format("%d st", math.floor(dist + 0.5))
		e.Dist.TextColor3 = Color3.fromRGB(170, 178, 195)
		e.Dist.Position = UDim2.fromOffset(top.X, lineY)
	end

	e.HealthBack.Visible, e.Health.Visible = F.EspHealth, F.EspHealth
	if F.EspHealth then
		e.HealthBack.Position, e.HealthBack.Size = UDim2.fromOffset(x - 7, y - 1), UDim2.fromOffset(4, h + 2)
		e.Health.Position, e.Health.Size = UDim2.fromOffset(x - 6, y + h), UDim2.fromOffset(2, math.max(h * healthFrac, 1))
		e.Health.BackgroundColor3 = F.EspLowColor:Lerp(Color3.fromRGB(80, 255, 100), healthFrac)
	end

	e.HealthText.Visible = F.EspHealthText
	if F.EspHealthText then
		e.HealthText.Text = tostring(math.ceil(hum.Health)) .. " hp"
		e.HealthText.Position = UDim2.fromOffset(x + w + 4, y + h * (1 - healthFrac))
	end

	-- skeleton (generic rig; best-effort only — see SKELETON_R15/R6 note above)
	if F.EspSkeleton and F.EspEnabled then
		local isR15 = char:FindFirstChild("UpperTorso") ~= nil
		local chain = isR15 and SKELETON_R15 or SKELETON_R6
		for i, pair in ipairs(chain) do
			local a, b = char:FindFirstChild(pair[1]), char:FindFirstChild(pair[2])
			local line = e.SkeletonLines[i]
			if not line then
				line = solidFrame(e.Container, WHITE, 2)
				line.AnchorPoint = Vector2.new(0.5, 0.5)
				e.SkeletonLines[i] = line
			end
			if a and b then
				local pa = Camera:WorldToViewportPoint(a.Position)
				local pb = Camera:WorldToViewportPoint(b.Position)
				if pa.Z > 0 and pb.Z > 0 then
					local va, vb = Vector2.new(pa.X, pa.Y), Vector2.new(pb.X, pb.Y)
					local mid, delta = (va + vb) / 2, vb - va
					line.Visible = true
					line.Position = UDim2.fromOffset(mid.X, mid.Y)
					line.Size = UDim2.fromOffset(delta.Magnitude, 1)
					line.Rotation = math.deg(math.atan2(delta.Y, delta.X))
					line.BackgroundColor3 = color
				else
					line.Visible = false
				end
			else
				line.Visible = false
			end
		end
	else
		for _, line in ipairs(e.SkeletonLines) do
			line.Visible = false
		end
	end

	e.Tracer.Visible = F.EspTracer and F.EspEnabled
	if e.Tracer.Visible then
		local originY = vp.Y
		if F.EspTracerOrigin == "Center" then
			originY = vp.Y / 2
		elseif F.EspTracerOrigin == "Top" then
			originY = 0
		end
		local a, b = Vector2.new(vp.X / 2, originY), Vector2.new(top.X, y + h)
		local mid, delta = (a + b) / 2, b - a
		e.Tracer.Position = UDim2.fromOffset(mid.X, mid.Y)
		e.Tracer.Size = UDim2.fromOffset(delta.Magnitude, 1)
		e.Tracer.Rotation = math.deg(math.atan2(delta.Y, delta.X))
		e.Tracer.BackgroundColor3 = color
	end
end

for _, plr in ipairs(Players:GetPlayers()) do
	makeEsp(plr)
end
local addedConn = Players.PlayerAdded:Connect(makeEsp)
local removingConn = Players.PlayerRemoving:Connect(removeEsp)

----------------------------------------------------------------------
-- Main loop
----------------------------------------------------------------------
local STEP_NAME = "WrenchRobRushStep"
local lockedPlayer = nil -- aimbot sticky target

pcall(function() RunService:UnbindFromRenderStep(STEP_NAME) end) -- clear a leftover bind from a previous run

RunService:BindToRenderStep(STEP_NAME, Enum.RenderPriority.Camera.Value + 1, function(dt)
	if not Library.Alive then
		return
	end
	Camera = workspace.CurrentCamera
	if not Camera then
		return
	end

	-- cached for the hooks (they must not query instances themselves)
	State.Cam = Camera
	State.CamPos = Camera.CFrame.Position
	local myChar = LocalPlayer.Character
	local myRoot = myChar and myChar:FindFirstChild("HumanoidRootPart")
	State.RootPos = myRoot and myRoot.Position or nil

	local origin = aimOrigin()
	local holdMode = F.AimMode == "Hold button"
	aimHold:SetVisible(F.AimEnabled and holdMode)

	setCircle(aimCircle, aimStroke, F.AimEnabled and F.AimShowFOV, origin, F.AimFOV, F.AimFOVColor)
	setCircle(silentCircle, silentStroke, F.SilentEnabled and F.SilentShowFOV, origin, F.SilentFOV, F.SilentFOVColor)

	-- aimbot (camera lerp, frame-rate independent)
	local aimActive = F.AimEnabled and (not holdMode or aimHold:IsDown() or aimKey:IsDown())
	if aimActive then
		local cfg = cfgFor("Aim")
		local part, plr
		if F.AimSticky and lockedPlayer then
			local relaxed = cfgFor("Aim")
			relaxed.FOV = relaxed.FOV * 1.5 -- hysteresis: a locked target survives a slightly wider circle
			part = evaluate(lockedPlayer, relaxed, origin, State.CamPos)
			plr = part and lockedPlayer or nil
		end
		if not part then
			part, plr = pickTarget(cfg, origin)
		end
		lockedPlayer = F.AimSticky and plr or nil

		if part then
			local camPos = State.CamPos
			local aimPos = predicted(part, F.AimPrediction)
			local dir = aimPos - camPos
			-- lookAt degenerates when the target is straight above / below the camera
			if dir.Magnitude > 0.001 and math.abs(dir.Unit.Y) < 0.995 then
				local goal = CFrame.lookAt(camPos, aimPos)
				-- Strength: fraction of the remaining angle closed per 1/60 s (frame-rate independent).
				-- Max turn speed: hard cap in degrees per second, so it can never snap.
				local angle = math.acos(math.clamp(Camera.CFrame.LookVector:Dot(dir.Unit), -1, 1))
				if angle > 1e-4 then
					local wanted = angle * (1 - (1 - F.AimStrength / 100) ^ (dt * 60))
					local capped = math.min(wanted, math.rad(F.AimMaxSpeed) * dt)
					Camera.CFrame = Camera.CFrame:Lerp(goal, math.clamp(capped / angle, 0, 1))
				end
			end
		end
	else
		lockedPlayer = nil
	end

	-- silent aim target (cached for the hooks)
	if F.SilentEnabled and hooksInstalled then
		local part = pickTarget(cfgFor("Silent"), origin)
		State.Silent = part and { part = part, pos = predicted(part, F.SilentPrediction) } or nil
	else
		State.Silent = nil
	end

	for plr, e in pairs(espEntries) do
		updateEsp(plr, e)
	end
	updateRadar()
end)

Library:OnUnload(function()
	RunService:UnbindFromRenderStep(STEP_NAME)
	State.Silent = nil -- hooks stay installed but pass everything through (Library.Alive == false)
	addedConn:Disconnect()
	removingConn:Disconnect()
	for _, conn in ipairs(touchConns) do
		conn:Disconnect()
	end
	for plr in pairs(espEntries) do
		removeEsp(plr)
	end
	radarFrame:Destroy()
end)

Library:Notify("Wrench loaded (Rob Rush). Tap the W bubble for the menu.", 4)
