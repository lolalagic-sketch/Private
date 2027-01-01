-- Rivals — Wrench all-in-one (v1.0). Paste the whole file into your executor.
-- Tabs: Aim Assist / Silent Aim / ESP / Misc / Settings (Config, Sound, Mobile).
-- NOT run in Roblox by the author. Rivals-specific details below are UNVERIFIED guesses, each flagged with
-- a recipe to confirm them yourself — nothing here is a real memory offset, so nothing here needs one:
--   * Gun Tool detection assumes Rivals' weapons are Roblox Tool instances in your Character.
--   * Team ESP assumes Rivals uses the Roblox Teams service (player.Team). If Rivals tracks sides some
--     other way, this toggle will do nothing — print(game.Players.LocalPlayer.Team) in the console to check.
--   * Hitmarker / kill notifications are a HEURISTIC: they watch a target's Humanoid.Health drop while you
--     were aiming near them. This is not a real "did my shot land" signal from the game, and will sometimes
--     be wrong (someone else's shot, fall damage, etc.). There is no verified alternative without a dump.
--   * Recoil training has no real Rivals recoil pattern to train against (none provided), so it is a plain
--     countdown/rhythm trainer, not a real recoil compensation tool. Said plainly in its own label.
-- Silent aim uses the same build-independent method as the Criminality build: classic hook redirects
-- (Mouse.Hit / Raycast / FindPartOnRay / camera rays), filtered to real shots only, no method calls inside
-- the hooks (a method call there overwrites the saved namecall name and breaks the game's own calls).
----------------------------------------------------------------------

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")
local Stats = game:GetService("Stats")
local TweenService = game:GetService("TweenService")
local CoreGui = game:GetService("CoreGui")

local LocalPlayer = Players.LocalPlayer
local Camera = workspace.CurrentCamera
local Mouse = LocalPlayer:GetMouse()

local hasHooks = typeof(hookmetamethod) == "function" and typeof(newcclosure) == "function"
	and typeof(checkcaller) == "function" and typeof(getnamecallmethod) == "function"
local CAN_SAVE = typeof(writefile) == "function" and typeof(readfile) == "function" and typeof(isfile) == "function"

----------------------------------------------------------------------
-- UI library: dark black background, neon green accent, rounded corners, draggable + resizable window.
-- Touch-aware sizing throughout (Library.Touch = UIS.TouchEnabled), no keyboard required to use any control.
----------------------------------------------------------------------
local Library = {
	Flags = {},
	Elements = {},
	NoSave = { ProfileSelect = true },
	Touch = UIS.TouchEnabled and not UIS.MouseEnabled,
	Theme = {
		Background = Color3.fromRGB(10, 10, 11),
		Panel = Color3.fromRGB(16, 17, 18),
		Panel2 = Color3.fromRGB(21, 22, 23),
		Element = Color3.fromRGB(26, 28, 29),
		ElementHover = Color3.fromRGB(34, 37, 38),
		Outline = Color3.fromRGB(38, 41, 42),
		Accent = Color3.fromRGB(57, 255, 130),
		Danger = Color3.fromRGB(255, 80, 95),
		Success = Color3.fromRGB(57, 255, 130),
		Text = Color3.fromRGB(235, 240, 237),
		SubText = Color3.fromRGB(140, 150, 146),
	},
}

local function guiParent()
	local ok, gui = pcall(function()
		local g = Instance.new("ScreenGui")
		g.Name = HttpService:GenerateGUID(false)
		g.Parent = CoreGui
		return g
	end)
	if ok then
		gui:Destroy()
		return CoreGui
	end
	return LocalPlayer:WaitForChild("PlayerGui")
end

local function make(class, props, parent)
	local inst = Instance.new(class)
	for k, v in pairs(props or {}) do
		inst[k] = v
	end
	inst.Parent = parent
	return inst
end
local function round(inst, r)
	make("UICorner", { CornerRadius = UDim.new(0, r) }, inst)
end
local function outline(inst, color, thick)
	return make("UIStroke", { Color = color or Library.Theme.Outline, Thickness = thick or 1 }, inst)
end
local function pad(inst, t, r, b, l)
	make("UIPadding", {
		PaddingTop = UDim.new(0, t or 8), PaddingRight = UDim.new(0, r or t or 8),
		PaddingBottom = UDim.new(0, b or t or 8), PaddingLeft = UDim.new(0, l or r or t or 8),
	}, inst)
end
local function list(inst, gap, dir)
	make("UIListLayout", { Padding = UDim.new(0, gap or 6), FillDirection = dir or Enum.FillDirection.Vertical, SortOrder = Enum.SortOrder.LayoutOrder }, inst)
end
local function text(parent, str, size, color, align)
	return make("TextLabel", {
		BackgroundTransparency = 1, Text = str or "", TextSize = size or 13, Font = Enum.Font.Gotham,
		TextColor3 = color or Library.Theme.Text, TextXAlignment = align or Enum.TextXAlignment.Left,
		Size = UDim2.new(1, 0, 0, (size or 13) + 4),
	}, parent)
end
local function tween(inst, dur, props)
	TweenService:Create(inst, TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props):Play()
end
local trackList = {}
local function track(conn)
	trackList[#trackList + 1] = conn
	return conn
end
local function fire(callback, ...)
	if callback then
		local ok, err = pcall(callback, ...)
		if not ok then
			warn("[WrenchUI] callback error: " .. tostring(err))
		end
	end
end

-- Sound system: every control click can play a short sound. IDs below are common, widely-used Roblox UI
-- click sounds — NOT confirmed by me to exist or sound right in your account's catalog access. If a sound
-- is silent or wrong, paste a working asset id into the ID field in Settings > Sound.
Library.Flags.SoundEnabled = true
Library.Flags.SoundVolume = 0.5
Library.Flags.SoundClickId = "rbxassetid://6895079853"
Library.Flags.SoundOpenId = "rbxassetid://6895079667"
Library.Flags.SoundCloseId = "rbxassetid://6895079791"
Library.Flags.SoundEspId = "rbxassetid://6895079635"
Library.Flags.SoundHitmarkerId = "rbxassetid://6895079517"
local function playSound(idFlag)
	if not Library.Flags.SoundEnabled then
		return
	end
	local id = Library.Flags[idFlag]
	if type(id) ~= "string" or id == "" then
		return
	end
	task.spawn(function()
		local ok, snd = pcall(function()
			local s = Instance.new("Sound")
			s.SoundId = id
			s.Volume = Library.Flags.SoundVolume or 0.5
			s.Parent = LocalPlayer:WaitForChild("PlayerGui")
			s:Play()
			game:GetService("Debris"):AddItem(s, 3)
			return s
		end)
		if not ok then
			-- silent: a bad id must not spam errors on every click
		end
	end)
end
Library.PlaySound = playSound

function Library:Notify(message, duration, kind)
	local theme = self.Theme
	local color = kind == "danger" and theme.Danger or (kind == "warn" and Color3.fromRGB(255, 190, 90) or theme.Accent)
	local toast = make("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = theme.Panel, BorderSizePixel = 0 }, self.Toasts)
	round(toast, 8)
	outline(toast, color, 1)
	pad(toast, 10)
	local lbl = text(toast, message, 12, theme.Text)
	lbl.Size = UDim2.new(1, 0, 0, 0)
	lbl.AutomaticSize = Enum.AutomaticSize.Y
	lbl.TextWrapped = true
	toast.BackgroundTransparency = 1
	lbl.TextTransparency = 1
	tween(toast, 0.2, { BackgroundTransparency = 0 })
	tween(lbl, 0.2, { TextTransparency = 0 })
	task.delay(duration or 3, function()
		if toast.Parent then
			tween(toast, 0.25, { BackgroundTransparency = 1 })
			tween(lbl, 0.25, { TextTransparency = 1 })
			task.delay(0.3, function()
				toast:Destroy()
			end)
		end
	end)
end

local Section = {}
Section.__index = Section
function Section:_row(h)
	return make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, h) }, self.Body)
end
function Section:AddLabel(str)
	local lbl = text(self.Body, str, 12, Library.Theme.SubText)
	lbl.Size = UDim2.new(1, 0, 0, 0)
	lbl.AutomaticSize = Enum.AutomaticSize.Y
	lbl.TextWrapped = true
	return lbl
end
function Section:AddButton(o)
	local theme = Library.Theme
	local btn = make("TextButton", {
		Size = UDim2.new(1, 0, 0, Library.Touch and 40 or 32), BackgroundColor3 = theme.Element, AutoButtonColor = false,
		Text = o.Name, TextSize = 13, Font = Enum.Font.GothamMedium, TextColor3 = o.Danger and theme.Danger or theme.Text,
	}, self.Body)
	round(btn, 7)
	outline(btn, o.Danger and theme.Danger or theme.Outline)
	track(btn.MouseEnter:Connect(function() tween(btn, 0.1, { BackgroundColor3 = theme.ElementHover }) end))
	track(btn.MouseLeave:Connect(function() tween(btn, 0.1, { BackgroundColor3 = theme.Element }) end))
	track(btn.MouseButton1Click:Connect(function()
		playSound("SoundClickId")
		fire(o.Callback)
	end))
	return btn
end
function Section:AddToggle(o)
	local theme = Library.Theme
	local flag = o.Flag or o.Name
	local obj = { Value = o.Default == true }
	local w, h = Library.Touch and 50 or 38, Library.Touch and 26 or 20
	local knob = h - 6
	local row = self:_row(Library.Touch and 38 or 28)
	local lbl = text(row, o.Name, 13)
	lbl.Size = UDim2.new(1, -(w + 12), 1, 0)
	local switch = make("TextButton", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.fromOffset(w, h), BackgroundColor3 = theme.Element, Text = "", AutoButtonColor = false }, row)
	round(switch, h / 2)
	outline(switch)
	local dot = make("Frame", { Size = UDim2.fromOffset(knob, knob), Position = UDim2.new(0, 3, 0.5, -knob / 2), BackgroundColor3 = theme.SubText, BorderSizePixel = 0 }, switch)
	round(dot, knob / 2)
	function obj:Set(v, silent)
		self.Value = v and true or false
		Library.Flags[flag] = self.Value
		tween(switch, 0.12, { BackgroundColor3 = self.Value and theme.Accent or theme.Element })
		tween(dot, 0.12, { Position = self.Value and UDim2.new(1, -(knob + 3), 0.5, -knob / 2) or UDim2.new(0, 3, 0.5, -knob / 2), BackgroundColor3 = self.Value and Color3.new(0, 0, 0) or theme.SubText })
		if not silent then
			playSound("SoundClickId")
			fire(o.Callback, self.Value)
		end
	end
	local function click()
		obj:Set(not obj.Value)
	end
	track(switch.MouseButton1Click:Connect(click))
	local hit = make("TextButton", { BackgroundTransparency = 1, Text = "", AutoButtonColor = false, Size = lbl.Size }, row)
	track(hit.MouseButton1Click:Connect(click))
	obj:Set(obj.Value, true)
	obj.Kind = "Toggle"
	Library.Elements[flag] = obj
	return obj
end
function Section:AddSlider(o)
	local theme = Library.Theme
	local flag = o.Flag or o.Name
	local inc, suffix = o.Increment or 1, o.Suffix or ""
	local obj = { Value = o.Default or o.Min }
	local barH = Library.Touch and 28 or 20
	local row = self:_row(22 + barH)
	local lbl = text(row, o.Name, 13)
	lbl.Size = UDim2.new(1, -70, 0, 16)
	local valueLabel = text(row, "", 12, theme.Accent, Enum.TextXAlignment.Right)
	valueLabel.AnchorPoint = Vector2.new(1, 0)
	valueLabel.Position = UDim2.new(1, 0, 0, 0)
	valueLabel.Size = UDim2.new(0, 70, 0, 16)
	valueLabel.Font = Enum.Font.GothamBold
	local bar = make("TextButton", { Position = UDim2.new(0, 0, 0, 20), Size = UDim2.new(1, 0, 0, barH), BackgroundTransparency = 1, Text = "", AutoButtonColor = false }, row)
	local track_ = make("Frame", { Position = UDim2.new(0, 0, 0.5, -3), Size = UDim2.new(1, 0, 0, 6), BackgroundColor3 = theme.Element, BorderSizePixel = 0 }, bar)
	round(track_, 3)
	local fill = make("Frame", { Size = UDim2.new(0, 0, 1, 0), BackgroundColor3 = theme.Accent, BorderSizePixel = 0 }, track_)
	round(fill, 3)
	local function setFromAlpha(alpha)
		local raw = o.Min + (o.Max - o.Min) * math.clamp(alpha, 0, 1)
		local stepped = math.floor(raw / inc + 0.5) * inc
		obj:Set(math.clamp(stepped, o.Min, o.Max))
	end
	function obj:Set(v, silent)
		self.Value = math.clamp(v, o.Min, o.Max)
		Library.Flags[flag] = self.Value
		local alpha = (self.Value - o.Min) / math.max(o.Max - o.Min, 1e-6)
		fill.Size = UDim2.new(alpha, 0, 1, 0)
		valueLabel.Text = (inc < 1 and string.format("%.2f", self.Value) or tostring(math.floor(self.Value))) .. suffix
		if not silent then
			fire(o.Callback, self.Value)
		end
	end
	local dragging = false
	track(bar.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			setFromAlpha((input.Position.X - bar.AbsolutePosition.X) / bar.AbsoluteSize.X)
		end
	end))
	track(UIS.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			setFromAlpha((input.Position.X - bar.AbsolutePosition.X) / bar.AbsoluteSize.X)
		end
	end))
	track(UIS.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end))
	obj:Set(obj.Value, true)
	obj.Kind = "Slider"
	Library.Elements[flag] = obj
	return obj
end
function Section:AddDropdown(o)
	local theme = Library.Theme
	local flag = o.Flag or o.Name
	local obj = { Value = o.Default or o.Options[1], Options = o.Options }
	local holder = make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y }, self.Body)
	list(holder, 4)
	local row = make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, Library.Touch and 36 or 28) }, holder)
	local lbl = text(row, o.Name, 13)
	lbl.Size = UDim2.new(0.42, 0, 1, 0)
	local display = make("TextButton", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.new(0.55, 0, 1, 0), BackgroundColor3 = theme.Element, AutoButtonColor = false, Text = "", TextSize = 12, Font = Enum.Font.Gotham, TextColor3 = theme.Text }, row)
	round(display, 6)
	outline(display)
	pad(display, 0, 8)
	local options = make("Frame", { BackgroundColor3 = theme.Panel2, Visible = false, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, ClipsDescendants = true }, holder)
	round(options, 6)
	outline(options)
	list(options, 2)
	pad(options, 4)
	local buttons = {}
	local function close()
		options.Visible = false
	end
	function obj:Set(v, silent)
		self.Value = v
		Library.Flags[flag] = v
		display.Text = tostring(v)
		for opt, b in pairs(buttons) do
			b.TextColor3 = (opt == v) and theme.Accent or theme.SubText
		end
		if not silent then
			playSound("SoundClickId")
			fire(o.Callback, v)
		end
	end
	local function buildOptions(list_)
		for _, b in pairs(buttons) do
			b:Destroy()
		end
		table.clear(buttons)
		for _, opt in ipairs(list_) do
			local b = make("TextButton", { Size = UDim2.new(1, 0, 0, Library.Touch and 34 or 26), BackgroundTransparency = 1, Text = tostring(opt), TextSize = 12, Font = Enum.Font.Gotham, TextColor3 = theme.SubText, AutoButtonColor = false }, options)
			buttons[opt] = b
			track(b.MouseButton1Click:Connect(function()
				obj:Set(opt)
				close()
			end))
		end
	end
	function obj:SetOptions(list_)
		obj.Options = list_
		buildOptions(list_)
		for _, opt in ipairs(list_) do
			if opt == self.Value then
				return
			end
		end
		self:Set(list_[1], true)
	end
	buildOptions(o.Options)
	track(display.MouseButton1Click:Connect(function()
		options.Visible = not options.Visible
	end))
	obj:Set(obj.Value, true)
	obj.Kind = "Dropdown"
	Library.Elements[flag] = obj
	return obj
end
function Section:AddKeybind(o)
	local theme = Library.Theme
	local flag = o.Flag or o.Name
	local obj = { Value = o.Default }
	local row = self:_row(Library.Touch and 38 or 28)
	local lbl = text(row, o.Name, 13)
	lbl.Size = UDim2.new(1, -100, 1, 0)
	local btn = make("TextButton", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.fromOffset(94, Library.Touch and 30 or 22), BackgroundColor3 = theme.Element, AutoButtonColor = false, TextSize = 12, Font = Enum.Font.Gotham, TextColor3 = theme.Text }, row)
	round(btn, 6)
	outline(btn)
	local listening = false
	local function render()
		btn.Text = listening and "..." or (obj.Value and (obj.Value.Name or tostring(obj.Value)) or "None")
	end
	function obj:Set(v, silent)
		self.Value = v
		Library.Flags[flag] = v
		render()
		if not silent then
			fire(o.Callback, v)
		end
	end
	track(btn.MouseButton1Click:Connect(function()
		listening = true
		render()
	end))
	track(UIS.InputBegan:Connect(function(input, processed)
		if listening and not processed then
			if input.UserInputType == Enum.UserInputType.Keyboard then
				obj:Set(input.KeyCode)
			elseif input.UserInputType == Enum.UserInputType.MouseButton2 or input.UserInputType == Enum.UserInputType.MouseButton3 then
				obj:Set(input.UserInputType)
			end
			listening = false
			render()
		end
	end))
	obj:Set(obj.Value, true)
	obj.Kind = "Keybind"
	Library.Elements[flag] = obj
	function obj:IsDown()
		if not self.Value then
			return false
		end
		if typeof(self.Value) == "EnumItem" and self.Value.EnumType == Enum.KeyCode then
			return UIS:IsKeyDown(self.Value)
		end
		return UIS:IsMouseButtonPressed(self.Value)
	end
	return obj
end
function Section:AddColor(o)
	local theme = Library.Theme
	local flag = o.Flag or o.Name
	local obj = { Value = o.Default or Color3.fromRGB(57, 255, 130) }
	local row = self:_row(Library.Touch and 38 or 28)
	local lbl = text(row, o.Name, 13)
	lbl.Size = UDim2.new(1, -50, 1, 0)
	local swatch = make("TextButton", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.fromOffset(40, 20), BackgroundColor3 = obj.Value, AutoButtonColor = false, Text = "" }, row)
	round(swatch, 5)
	outline(swatch)
	local R, G, B = obj.Value.R * 255, obj.Value.G * 255, obj.Value.B * 255
	local function applyColor()
		obj.Value = Color3.fromRGB(math.clamp(R, 0, 255), math.clamp(G, 0, 255), math.clamp(B, 0, 255))
		Library.Flags[flag] = obj.Value
		swatch.BackgroundColor3 = obj.Value
	end
	function obj:Set(v, silent)
		R, G, B = v.R * 255, v.G * 255, v.B * 255
		applyColor()
		if not silent then
			fire(o.Callback, v)
		end
	end
	local panel
	track(swatch.MouseButton1Click:Connect(function()
		if panel then
			panel:Destroy()
			panel = nil
			return
		end
		panel = make("Frame", { Size = UDim2.new(1, 0, 0, 86), BackgroundColor3 = theme.Panel2 }, self.Body)
		round(panel, 6)
		outline(panel)
		pad(panel, 8)
		local names = { "Red", "Green", "Blue" }
		for i, comp in ipairs({ "R", "G", "B" }) do
			local r = make("Frame", { BackgroundTransparency = 1, Position = UDim2.new(0, 0, 0, (i - 1) * 24), Size = UDim2.new(1, 0, 0, 20) }, panel)
			text(r, names[i], 11, theme.SubText).Size = UDim2.new(0, 40, 1, 0)
			local s = make("TextButton", { Position = UDim2.new(0, 44, 0, 2), Size = UDim2.new(1, -44, 0, 16), BackgroundColor3 = theme.Element, AutoButtonColor = false, Text = "" }, r)
			round(s, 4)
			local f = make("Frame", { Size = UDim2.new((comp == "R" and R or comp == "G" and G or B) / 255, 0, 1, 0), BackgroundColor3 = theme.Accent, BorderSizePixel = 0 }, s)
			round(f, 4)
			local function setC(alpha)
				local val = 255 * math.clamp(alpha, 0, 1)
				if comp == "R" then R = val elseif comp == "G" then G = val else B = val end
				f.Size = UDim2.new(val / 255, 0, 1, 0)
				applyColor()
			end
			track(s.InputBegan:Connect(function(input)
				if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
					setC((input.Position.X - s.AbsolutePosition.X) / s.AbsoluteSize.X)
				end
			end))
		end
	end))
	obj:Set(obj.Value, true)
	obj.Kind = "Color"
	Library.Elements[flag] = obj
	return obj
end
function Section:AddTextInput(o)
	local theme = Library.Theme
	local flag = o.Flag or o.Name
	local obj = { Value = o.Default or "" }
	local row = self:_row(Library.Touch and 40 or 30)
	local lbl = text(row, o.Name, 13)
	lbl.Size = UDim2.new(0.42, 0, 1, 0)
	local box = make("TextBox", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.new(0.55, 0, 0, Library.Touch and 32 or 26), BackgroundColor3 = theme.Element, Text = obj.Value, PlaceholderText = o.Placeholder or "", TextSize = 12, Font = Enum.Font.Gotham, TextColor3 = theme.Text, ClearTextOnFocus = false }, row)
	round(box, 6)
	outline(box)
	pad(box, 0, 8)
	function obj:Set(v, silent)
		self.Value = v
		Library.Flags[flag] = v
		box.Text = v
		if not silent then
			fire(o.Callback, v)
		end
	end
	track(box.FocusLost:Connect(function(enter)
		if enter then
			obj:Set(box.Text)
		end
	end))
	obj.Kind = "TextInput"
	Library.Elements[flag] = obj
	return obj
end

local Tab = {}
Tab.__index = Tab
function Tab:AddSection(name, opts)
	opts = opts or {}
	local theme = Library.Theme
	local frame = make("Frame", { BackgroundColor3 = theme.Panel, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BorderSizePixel = 0 }, self.Page)
	round(frame, 8)
	outline(frame)
	local header = make("Frame", { Position = UDim2.new(0, 10, 0, -8), Size = UDim2.fromOffset(0, 16), AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = theme.Background }, frame)
	pad(header, 0, 6)
	text(header, string.upper(name), 11, theme.Accent).Size = UDim2.fromOffset(0, 16)
	header.Size = UDim2.fromOffset(0, 16)
	local title = header:FindFirstChildOfClass("TextLabel")
	if title then
		title.AutomaticSize = Enum.AutomaticSize.X
	end
	local body = make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y }, frame)
	pad(body, 16, 10, 10, 10)
	list(body, 8)
	return setmetatable({ Body = body, Page = self.Page }, Section)
end

function Library:CreateWindow(o)
	local theme = self.Theme
	local gui = make("ScreenGui", { Name = o.Name or "WrenchRivals", ResetOnSpawn = false, IgnoreGuiInset = true, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, guiParent())
	self.Gui = gui
	self.Toasts = make("Frame", { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -12, 1, -12), Size = UDim2.fromOffset(240, 280), BackgroundTransparency = 1 }, gui)
	make("UIListLayout", { VerticalAlignment = Enum.VerticalAlignment.Bottom, Padding = UDim.new(0, 6) }, self.Toasts)

	local W, H = self.Touch and 340 or 560, self.Touch and 420 or 360
	local SIDE = self.Touch and 96 or 120
	local main = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(W, H), BackgroundColor3 = theme.Background, BorderSizePixel = 0 }, gui)
	round(main, 12)
	outline(main, theme.Outline, 1)

	local top = make("Frame", { Size = UDim2.new(1, 0, 0, 40), BackgroundColor3 = theme.Panel, BorderSizePixel = 0 }, main)
	round(top, 12)
	make("Frame", { Position = UDim2.new(0, 0, 1, -12), Size = UDim2.new(1, 0, 0, 12), BackgroundColor3 = theme.Panel, BorderSizePixel = 0 }, top)
	local badge = make("Frame", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 12, 0.5, 0), Size = UDim2.fromOffset(24, 24), BackgroundColor3 = theme.Accent, BorderSizePixel = 0 }, top)
	round(badge, 7)
	local badgeText = text(badge, "W", 13, Color3.new(0, 0, 0), Enum.TextXAlignment.Center)
	badgeText.Font = Enum.Font.GothamBold
	badgeText.Size = UDim2.fromScale(1, 1)
	local title = text(top, o.Title or "Rivals", 14, theme.Text)
	title.Font = Enum.Font.GothamBold
	title.Position = UDim2.new(0, 46, 0, 0)
	title.Size = UDim2.new(0.6, 0, 1, 0)
	local sub = text(top, o.Subtitle or "", 11, theme.SubText, Enum.TextXAlignment.Right)
	sub.AnchorPoint = Vector2.new(1, 0)
	sub.Position = UDim2.new(1, -14, 0, 0)
	sub.Size = UDim2.new(0.5, 0, 1, 0)
	make("Frame", { Position = UDim2.new(0, 0, 1, 0), Size = UDim2.new(1, 0, 0, 2), BackgroundColor3 = theme.Accent, BorderSizePixel = 0 }, top)

	-- drag the window by the top bar (mouse or touch)
	do
		local dragging, dragStart, startPos = false, nil, nil
		track(top.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				dragging = true
				dragStart = input.Position
				startPos = main.Position
			end
		end))
		track(UIS.InputChanged:Connect(function(input)
			if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
				local delta = input.Position - dragStart
				main.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
			end
		end))
		track(UIS.InputEnded:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				dragging = false
			end
		end))
	end

	local tabBar = make("Frame", { Position = UDim2.new(0, 0, 0, 40), Size = UDim2.new(0, SIDE, 1, -40), BackgroundColor3 = theme.Panel, BackgroundTransparency = 0.3, BorderSizePixel = 0 }, main)
	pad(tabBar, 8)
	list(tabBar, 4)
	local pages = make("Frame", { Position = UDim2.new(0, SIDE + 1, 0, 40), Size = UDim2.new(1, -(SIDE + 1), 1, -40), BackgroundTransparency = 1 }, main)

	-- resize handle, bottom-right corner
	do
		local handle = make("TextButton", { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -4, 1, -4), Size = UDim2.fromOffset(18, 18), BackgroundTransparency = 1, Text = "", AutoButtonColor = false }, main)
		make("UIGradient", { Rotation = 45, Color = ColorSequence.new(theme.SubText) }, handle)
		local resizing, startInput, startSize = false, nil, nil
		track(handle.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				resizing, startInput, startSize = true, input.Position, main.Size
			end
		end))
		track(UIS.InputChanged:Connect(function(input)
			if resizing and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
				local delta = input.Position - startInput
				main.Size = UDim2.fromOffset(math.max(320, startSize.X.Offset + delta.X), math.max(260, startSize.Y.Offset + delta.Y))
			end
		end))
		track(UIS.InputEnded:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				resizing = false
			end
		end))
	end

	local window = { Tabs = {} }
	function window:AddTab(name)
		local button = make("TextButton", { Size = UDim2.new(1, 0, 0, Library.Touch and 42 or 32), BackgroundColor3 = theme.Accent, BackgroundTransparency = 1, AutoButtonColor = false, Text = name, TextSize = 12, Font = Enum.Font.GothamMedium, TextColor3 = theme.SubText }, tabBar)
		round(button, 7)
		local page = make("ScrollingFrame", { Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 3, ScrollBarImageColor3 = theme.Accent, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, Visible = false }, pages)
		pad(page, 10)
		list(page, 8)
		local tab = setmetatable({ Page = page, Button = button }, Tab)
		table.insert(self.Tabs, tab)
		local function select()
			for _, t in ipairs(window.Tabs) do
				t.Page.Visible = false
				tween(t.Button, 0.1, { BackgroundTransparency = 1, TextColor3 = theme.SubText })
			end
			page.Visible = true
			tween(button, 0.1, { BackgroundTransparency = 0.8, TextColor3 = theme.Text })
		end
		track(button.MouseButton1Click:Connect(function()
			playSound("SoundClickId")
			select()
		end))
		if #self.Tabs == 1 then
			select()
		end
		return tab
	end

	-- floating bubble: open/close the menu (no keyboard needed)
	local bubble = make("TextButton", { Position = UDim2.fromOffset(20, 20), Size = UDim2.fromOffset(46, 46), BackgroundColor3 = theme.Accent, AutoButtonColor = false, Text = "W", TextSize = 16, Font = Enum.Font.GothamBold, TextColor3 = Color3.new(0, 0, 0) }, gui)
	round(bubble, 23)
	local open = true
	local function setOpen(v)
		open = v
		main.Visible = v
		playSound(v and "SoundOpenId" or "SoundCloseId")
	end
	track(bubble.MouseButton1Click:Connect(function()
		setOpen(not open)
	end))
	do -- bubble is draggable too, separate from the window drag
		local dragging, dragStart, startPos = false, nil, nil
		track(bubble.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				dragging, dragStart, startPos = true, input.Position, bubble.Position
			end
		end))
		track(UIS.InputChanged:Connect(function(input)
			if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
				local delta = input.Position - dragStart
				bubble.Position = UDim2.fromOffset(startPos.X.Offset + delta.X, startPos.Y.Offset + delta.Y)
			end
		end))
		track(UIS.InputEnded:Connect(function(input)
			if (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) and dragging then
				dragging = false
				if (input.Position - dragStart).Magnitude < 4 then
					setOpen(not open)
				end
			end
		end))
	end
	track(UIS.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == Enum.KeyCode.RightShift then
			setOpen(not open)
		end
	end))

	self.Window = window
	return window
end

function Library:SaveConfig(name)
	if not CAN_SAVE then
		return false, "executor has no writefile/readfile"
	end
	local ok, err = pcall(function()
		if not isfolder("WrenchRivals") then
			makefolder("WrenchRivals")
		end
		local data = {}
		for flag, value in pairs(self.Flags) do
			if not self.NoSave[flag] then
				data[flag] = (typeof(value) == "EnumItem") and { __enum = tostring(value) } or value
			end
		end
		writefile("WrenchRivals/" .. name .. ".json", HttpService:JSONEncode(data))
	end)
	return ok, err
end
function Library:LoadConfig(name)
	if not CAN_SAVE or not isfile("WrenchRivals/" .. name .. ".json") then
		return false, "profile not found"
	end
	local ok, err = pcall(function()
		local data = HttpService:JSONDecode(readfile("WrenchRivals/" .. name .. ".json"))
		for flag, raw in pairs(data) do
			local obj = self.Elements[flag]
			if obj and not self.NoSave[flag] then
				if obj.Kind == "Color" and type(raw) == "table" then
					fire(function() obj:Set(Color3.new(raw.R or raw.r, raw.G or raw.g, raw.B or raw.b)) end)
				elseif type(raw) == "table" and raw.__enum then
					-- Keybind enum round-trip is best-effort; unresolved enums are skipped rather than guessed
				else
					fire(function() obj:Set(raw) end)
				end
			else
				self.Flags[flag] = raw
			end
		end
	end)
	return ok, err
end

----------------------------------------------------------------------
-- Fixed defaults (no menu control; kept simple on purpose)
----------------------------------------------------------------------
local F = Library.Flags
F.SilentMouse, F.SilentRaycast, F.SilentCamRay = true, true, Library.Touch
F.SilentPriority = "Closest to crosshair"

local window = Library:CreateWindow({ Name = "WrenchRivals", Title = "Rivals", Subtitle = "Wrench  |  v1.0" })
local aimTab = window:AddTab("Aim Assist")
local silentTab = window:AddTab("Silent Aim")
local espTab = window:AddTab("ESP")
local miscTab = window:AddTab("Misc")
local settings = window:AddTab("Settings")

----------------------------------------------------------------------
-- Shared state / helpers
----------------------------------------------------------------------
local PARTS = { "Head", "HumanoidRootPart", "UpperTorso", "Torso" }
local function aliveHumanoid(char)
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum and hum.Health > 0 then
		return hum
	end
	return nil
end
local function finite(v)
	return v.X == v.X and v.Y == v.Y and v.Z == v.Z
end
local function resolvePart(char, partName)
	return char and char:FindFirstChild(partName)
end
local function nearLocal(pos)
	local root = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
	if not root then
		return false
	end
	return (pos - root.Position).Magnitude < 25 or (pos - Camera.CFrame.Position).Magnitude < 25
end

local cfgCache = {}
local function cfgFor(prefix)
	local c = cfgCache[prefix]
	if not c then
		c = {}
		cfgCache[prefix] = c
	end
	c.Part = F[prefix .. "Part"]
	c.FOV = F[prefix .. "FOV"]
	c.MaxDist = F[prefix .. "MaxDist"]
	c.Team = F[prefix .. "Team"]
	c.Wall = F[prefix .. "Wall"]
	c.Priority = F[prefix .. "Priority"]
	return c
end

local function isVisible(part, char)
	local ignore = { LocalPlayer.Character, char, Camera }
	local origin = Camera.CFrame.Position
	local dir = part.Position - origin
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = ignore
	params.FilterType = Enum.RaycastFilterType.Exclude
	for _ = 1, 4 do
		local hit = workspace:Raycast(origin, dir, params)
		if not hit then
			return true
		end
		if hit.Instance.Transparency >= 0.95 or not hit.Instance.CanQuery then
			table.insert(ignore, hit.Instance)
			params.FilterDescendantsInstances = ignore
		else
			return false
		end
	end
	return false
end

-- Picks the best target for a given config. Returns part, player, screen position (or nil).
local function pickTarget(cfg, originPx)
	local best, bestScore, bestPart, bestPlr
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LocalPlayer then
			local char = plr.Character
			local hum = aliveHumanoid(char)
			if hum and not (cfg.Team and plr.Team ~= nil and plr.Team == LocalPlayer.Team) then
				local part = resolvePart(char, cfg.Part) or char:FindFirstChild("HumanoidRootPart")
				if part and finite(part.Position) then
					local screenPos, onScreen = Camera:WorldToViewportPoint(part.Position)
					if onScreen and screenPos.Z > 0 then
						local dist2d = Vector2.new(screenPos.X - originPx.X, screenPos.Y - originPx.Y).Magnitude
						local dist3d = (part.Position - Camera.CFrame.Position).Magnitude
						if dist2d <= cfg.FOV and dist3d <= cfg.MaxDist and (not cfg.Wall or isVisible(part, char)) then
							local score
							if cfg.Priority == "Lowest health" then
								score = hum.Health
							elseif cfg.Priority == "Closest distance" then
								score = dist3d
							else
								score = dist2d
							end
							if not best or score < bestScore then
								best, bestScore, bestPart, bestPlr = true, score, part, plr
							end
						end
					end
				end
			end
		end
	end
	return bestPart, bestPlr
end

local overlay = make("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 5 }, Library.Gui)
local function makeCircle(thick)
	local c = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1, Visible = false }, overlay)
	round(c, 9999)
	local s = make("UIStroke", { Thickness = thick, Color = Color3.fromRGB(57, 255, 130) }, c)
	return c, s
end
local function setCircle(circle, stroke, visible, centerPx, radius, color)
	circle.Visible = visible
	if not visible then
		return
	end
	circle.Position = UDim2.fromOffset(centerPx.X, centerPx.Y)
	circle.Size = UDim2.fromOffset(radius * 2, radius * 2)
	stroke.Color = color
end

local function originPx()
	if Library.Touch then
		return Camera.ViewportSize / 2
	end
	local mp = UIS:GetMouseLocation()
	return Vector2.new(mp.X, mp.Y)
end

----------------------------------------------------------------------
-- 1) Aim Assist — a camera-based smooth assist (rotates your OWN camera toward the target; this is
-- visible to you only and is not a memory-level redirect, so it cannot miss by "teleporting" your aim).
----------------------------------------------------------------------
do
	local s = aimTab:AddSection("Aim Assist")
	s:AddToggle({ Name = "Enabled", Flag = "AimEnabled", Default = false })
	s:AddKeybind({ Name = "Activation key (hold)", Flag = "AimKey", Default = Enum.UserInputType.MouseButton2 })
	s:AddDropdown({ Name = "Target part", Flag = "AimPart", Options = PARTS, Default = "Head" })
	s:AddDropdown({ Name = "Target priority", Flag = "AimPriority", Options = { "Closest to crosshair", "Closest distance", "Lowest health" }, Default = "Closest to crosshair" })
	s:AddDropdown({ Name = "Head / body preference", Flag = "AimHeadBody", Options = { "Head only", "Body only", "Head then body" }, Default = "Head then body" })
	s:AddSlider({ Name = "FOV radius", Flag = "AimFOV", Min = 20, Max = 500, Default = Library.Touch and 140 or 220, Suffix = " px" })
	s:AddToggle({ Name = "Draw FOV circle", Flag = "AimShowFOV", Default = true })
	s:AddColor({ Name = "FOV color", Flag = "AimFOVColor", Default = Color3.fromRGB(57, 255, 130) })
	s:AddSlider({ Name = "Sensitivity (how hard it pulls)", Flag = "AimSens", Min = 1, Max = 100, Default = 55, Suffix = " %" })
	s:AddSlider({ Name = "Smoothing (higher = softer)", Flag = "AimSmooth", Min = 1, Max = 30, Default = 10 })
	s:AddSlider({ Name = "Max distance", Flag = "AimMaxDist", Min = 50, Max = 2000, Default = 600, Suffix = " st" })
	s:AddToggle({ Name = "Team check", Flag = "AimTeam", Default = false })
	s:AddToggle({ Name = "Wall check", Flag = "AimWall", Default = true })
	s:AddToggle({ Name = "Prediction visualization", Flag = "AimPredictViz", Default = true })
	s:AddSlider({ Name = "Prediction amount", Flag = "AimPrediction", Min = 0, Max = 0.5, Default = 0, Increment = 0.01, Suffix = " s" })
	s:AddLabel("Recoil training is a plain rhythm/countdown drill, not a real Rivals recoil pattern — none was given to train against, so this does not compensate real recoil.")
	s:AddToggle({ Name = "Recoil training mode", Flag = "AimRecoilTrain", Default = false })
	s:AddSlider({ Name = "Recoil drill rate", Flag = "AimRecoilRate", Min = 1, Max = 10, Default = 4, Suffix = " /s" })
	s:AddLabel("Accuracy stats are a heuristic (see the header note at the top of the file), not a verified hit signal.")
	local accLabel = s:AddLabel("Shots: 0   Hits: 0   Accuracy: --")
	s:AddButton({ Name = "Reset stats", Callback = function()
		AimStats.shots, AimStats.hits = 0, 0
	end })
	AimStatsLabel = accLabel
end
AimStats = { shots = 0, hits = 0 }

local aimCircle, aimStroke = makeCircle(1.5)
local aimPredictDot = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(6, 6), BackgroundColor3 = Color3.fromRGB(255, 210, 90), Visible = false }, overlay)
round(aimPredictDot, 3)
local aimLockedPlayer, aimLockedPart = nil, nil

----------------------------------------------------------------------
-- 2) Silent Aim — classic hook redirect (no build-specific values needed). "Training" label kept since
-- you asked for it that way; functionally this is the same simple silent aim as the Criminality build.
----------------------------------------------------------------------
do
	local s = silentTab:AddSection("Silent Aim")
	s:AddLabel(hasHooks and "Hooks: available" or "Hooks: this executor lacks hookmetamethod / newcclosure / checkcaller / getnamecallmethod — silent aim is gated off")
	s:AddToggle({ Name = "Enabled", Flag = "SilentEnabled", Default = false, Callback = function(on)
		if on and hasHooks then
			installSilentHooks()
		end
	end })
	s:AddKeybind({ Name = "Activation key (hold, optional)", Flag = "SilentKey", Default = nil })
	s:AddDropdown({ Name = "Target part", Flag = "SilentPart", Options = PARTS, Default = "Head" })
	s:AddDropdown({ Name = "Target priority", Flag = "SilentPriority", Options = { "Closest to crosshair", "Closest distance", "Lowest health" }, Default = "Closest to crosshair" })
	s:AddDropdown({ Name = "Head / body preference", Flag = "SilentHeadBody", Options = { "Head only", "Body only", "Head then body" }, Default = "Head then body" })
	s:AddSlider({ Name = "FOV radius", Flag = "SilentFOV", Min = 10, Max = 800, Default = Library.Touch and 130 or 200, Suffix = " px" })
	s:AddToggle({ Name = "Draw FOV circle", Flag = "SilentShowFOV", Default = true })
	s:AddColor({ Name = "FOV color", Flag = "SilentFOVColor", Default = Color3.fromRGB(57, 255, 130) })
	s:AddSlider({ Name = "Hit chance", Flag = "SilentHitChance", Min = 1, Max = 100, Default = 100, Suffix = " %" })
	s:AddSlider({ Name = "Aim smoothing (roll window)", Flag = "SilentRollWindow", Min = 0.02, Max = 1, Default = 0.25, Increment = 0.01, Suffix = " s" })
	s:AddSlider({ Name = "Max distance", Flag = "SilentMaxDist", Min = 50, Max = 2000, Default = 600, Suffix = " st" })
	s:AddToggle({ Name = "Team check", Flag = "SilentTeam", Default = false })
	s:AddToggle({ Name = "Wall check", Flag = "SilentWall", Default = true })
	s:AddToggle({ Name = "Only with a weapon equipped", Flag = "SilentRequireTool", Default = true })
	s:AddLabel("Assumes Rivals' guns are Roblox Tool instances in your Character — unverified. If silent aim never fires, turn this off.")
	s:AddToggle({ Name = "Prediction visualization", Flag = "SilentPredictViz", Default = true })
	s:AddSlider({ Name = "Prediction amount", Flag = "SilentPrediction", Min = 0, Max = 0.5, Default = 0, Increment = 0.01, Suffix = " s" })
	s:AddToggle({ Name = "Target selection preview", Flag = "SilentPreview", Default = true })
	local previewLabel = s:AddLabel("No target")
	SilentPreviewLabel = previewLabel
	s:AddToggle({ Name = "Sound on target acquired", Flag = "SilentSound", Default = true })
	s:AddLabel("Accuracy / hit-chance stats are a heuristic (see the header note), not a verified hit signal.")
	local accLabel2 = s:AddLabel("Shots: 0   Hits: 0   Accuracy: --")
	s:AddButton({ Name = "Reset stats", Callback = function()
		SilentStats.shots, SilentStats.hits = 0, 0
	end })
	SilentStatsLabel = accLabel2
end
SilentStats = { shots = 0, hits = 0 }
local silentCircle, silentStroke = makeCircle(1.5)
local silentPredictDot = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(6, 6), BackgroundColor3 = Color3.fromRGB(255, 210, 90), Visible = false }, overlay)
round(silentPredictDot, 3)
local distLabel = make("TextLabel", { BackgroundTransparency = 1, Size = UDim2.fromOffset(120, 16), TextSize = 11, Font = Enum.Font.GothamBold, TextColor3 = Color3.fromRGB(57, 255, 130), Visible = false }, overlay)
State = { Silent = nil, RollAt = 0, RollOk = true }

local function passesRayFilter(dir)
	local len = dir.Magnitude
	if len < 15 then
		return false
	end
	return not (-dir.Y / len > 0.6)
end
local function rollHit()
	local now = os.clock()
	if now - State.RollAt > (F.SilentRollWindow or 0.25) then
		State.RollAt = now
		State.RollOk = math.random(1, 100) <= (F.SilentHitChance or 100)
	end
	return State.RollOk
end
local function silentAimPos(s)
	local part = s.part
	if part and part.Parent then
		local p = part.Position
		if finite(p) then
			local pred = F.SilentPrediction or 0
			if pred > 0 then
				p = p + part.AssemblyLinearVelocity * pred
			end
			return p
		end
	end
	return s.pos
end
local hooksInstalled = false
function installSilentHooks()
	if hooksInstalled or not hasHooks then
		return
	end
	local ok = pcall(function()
		local oldIndex
		oldIndex = hookmetamethod(game, "__index", newcclosure(function(self, key)
			local s = State.Silent
			if s and self == Mouse and F.SilentMouse and Library.Flags.SilentEnabled and not checkcaller() then
				if key == "Hit" then
					return CFrame.new(silentAimPos(s))
				elseif key == "Target" then
					return s.part
				elseif key == "UnitRay" and Camera then
					local toTarget = silentAimPos(s) - Camera.CFrame.Position
					if toTarget.Magnitude > 0.001 then
						return Ray.new(Camera.CFrame.Position, toTarget.Unit * 1000)
					end
				end
			end
			return oldIndex(self, key)
		end))
		local oldNamecall
		oldNamecall = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
			local method = getnamecallmethod()
			local s = State.Silent
			if s and Library.Flags.SilentEnabled and not checkcaller() then
				if self == workspace and method == "Raycast" then
					local origin, dir = ...
					if typeof(origin) == "Vector3" and typeof(dir) == "Vector3" and nearLocal(origin) and passesRayFilter(dir) and rollHit() then
						local toTarget = silentAimPos(s) - origin
						if toTarget.Magnitude > 0.001 then
							return oldNamecall(self, origin, toTarget.Unit * dir.Magnitude, select(3, ...))
						end
					end
				elseif self == workspace and (method == "FindPartOnRay" or method == "FindPartOnRayWithIgnoreList" or method == "FindPartOnRayWithWhitelist") then
					local ray = ...
					if typeof(ray) == "Ray" and nearLocal(ray.Origin) and passesRayFilter(ray.Direction) and rollHit() then
						local toTarget = silentAimPos(s) - ray.Origin
						if toTarget.Magnitude > 0.001 then
							return oldNamecall(self, Ray.new(ray.Origin, toTarget.Unit * ray.Direction.Magnitude), select(2, ...))
						end
					end
				elseif F.SilentCamRay and self == Camera and (method == "ViewportPointToRay" or method == "ScreenPointToRay") then
					if rollHit() then
						local toTarget = silentAimPos(s) - Camera.CFrame.Position
						if toTarget.Magnitude > 0.001 then
							return CFrame.new(Camera.CFrame.Position, Camera.CFrame.Position + toTarget.Unit).LookVector, Ray.new(Camera.CFrame.Position, toTarget.Unit * 1000)
						end
					end
				end
			end
			return oldNamecall(self, ...)
		end))
	end)
	hooksInstalled = ok
	if ok then
		Library:Notify("Silent aim hooks installed", 3)
	else
		Library:Notify("Silent aim hook install failed — check the console", 4, "danger")
	end
end

----------------------------------------------------------------------
-- 3) ESP
----------------------------------------------------------------------
do
	local s = espTab:AddSection("Player ESP")
	s:AddToggle({ Name = "Master ESP toggle", Flag = "EspEnabled", Default = false })
	s:AddDropdown({ Name = "Box style", Flag = "EspBox", Options = { "Off", "2D corner box", "2D full box", "3D box" }, Default = "2D corner box" })
	s:AddToggle({ Name = "Skeleton ESP", Flag = "EspSkeleton", Default = false })
	s:AddLabel("Skeleton ESP assumes an R15 rig (Motor6D joints under each limb) — unverified for Rivals' characters.")
	s:AddToggle({ Name = "Chams (Highlight)", Flag = "EspChams", Default = false })
	s:AddToggle({ Name = "Name", Flag = "EspName", Default = true })
	s:AddToggle({ Name = "Health text", Flag = "EspHealthText", Default = true })
	s:AddToggle({ Name = "Health bar", Flag = "EspHealthBar", Default = true })
	s:AddToggle({ Name = "Distance", Flag = "EspDistance", Default = true })
	s:AddToggle({ Name = "Weapon name", Flag = "EspWeapon", Default = false })
	s:AddLabel("Weapon name reads the equipped Tool's Name — unverified whether that matches Rivals' in-game gun names.")
	s:AddToggle({ Name = "Tracer line", Flag = "EspTracer", Default = false })
	s:AddToggle({ Name = "Visibility indicator (dot changes color)", Flag = "EspVisIndicator", Default = true })
	s:AddToggle({ Name = "Visible-only (hide through walls)", Flag = "EspVisibleOnly", Default = false })
	s:AddToggle({ Name = "Enemies only", Flag = "EspEnemiesOnly", Default = false })
	s:AddToggle({ Name = "Show teammates", Flag = "EspTeammates", Default = true })
	s:AddColor({ Name = "Enemy color", Flag = "EspColor", Default = Color3.fromRGB(57, 255, 130) })
	s:AddColor({ Name = "Teammate color", Flag = "EspTeamColor", Default = Color3.fromRGB(90, 170, 255) })
	s:AddSlider({ Name = "Box / line thickness", Flag = "EspThickness", Min = 1, Max = 5, Default = 1.5, Increment = 0.5 })
	s:AddSlider({ Name = "Transparency", Flag = "EspTrans", Min = 0, Max = 0.9, Default = 0, Increment = 0.05 })
	s:AddSlider({ Name = "Distance limit", Flag = "EspMaxDist", Min = 100, Max = 4000, Default = 1500, Suffix = " st" })
	s:AddSlider({ Name = "Refresh rate", Flag = "EspRefresh", Min = 10, Max = 60, Default = 60, Suffix = " /s" })
end

local espEntries = {}
local function makeEspEntry(plr)
	local container = make("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false }, overlay)
	local e = { Container = container }
	e.Box = make("Frame", { BackgroundTransparency = 1, Visible = false }, container)
	e.BoxStroke = make("UIStroke", { Thickness = 1.5 }, e.Box)
	e.Name = text(container, plr.Name, 12, Color3.new(1, 1, 1), Enum.TextXAlignment.Center)
	e.Name.Visible = false
	e.Info = text(container, "", 11, Color3.fromRGB(210, 210, 210), Enum.TextXAlignment.Center)
	e.Info.Visible = false
	e.BarBack = make("Frame", { BackgroundColor3 = Color3.fromRGB(20, 20, 20), Visible = false }, container)
	e.Bar = make("Frame", { BackgroundColor3 = Color3.fromRGB(90, 220, 110), BorderSizePixel = 0 }, e.BarBack)
	e.Dot = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(6, 6), Visible = false }, container)
	round(e.Dot, 3)
	e.Tracer = make("Frame", { AnchorPoint = Vector2.new(0, 0.5), Size = UDim2.fromOffset(0, 1.5), Visible = false, BorderSizePixel = 0 }, container)
	e.Highlight = Instance.new("Highlight")
	e.Highlight.Parent = nil
	return e
end
local function dropEsp(plr)
	local e = espEntries[plr]
	if e then
		e.Container:Destroy()
		if e.Highlight then
			e.Highlight:Destroy()
		end
		espEntries[plr] = nil
	end
end

local espAccum = 0
local function stepEsp(dt)
	if not F.EspEnabled then
		for plr in pairs(espEntries) do
			dropEsp(plr)
		end
		return
	end
	espAccum = espAccum + dt
	local interval = 1 / math.max(F.EspRefresh or 30, 1)
	if espAccum < interval then
		return
	end
	espAccum = 0
	local camPos = Camera.CFrame.Position
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LocalPlayer then
			local char = plr.Character
			local hum = aliveHumanoid(char)
			local root = hum and char:FindFirstChild("HumanoidRootPart")
			local isTeam = plr.Team ~= nil and plr.Team == LocalPlayer.Team
			local wanted = root ~= nil and finite(root.Position) and (camPos - root.Position).Magnitude <= F.EspMaxDist
				and (isTeam and F.EspTeammates or (not isTeam))
				and (not (F.EspEnemiesOnly and isTeam))
			local e = espEntries[plr]
			if not wanted then
				if e then
					dropEsp(plr)
				end
			else
				if not e then
					e = makeEspEntry(plr)
					espEntries[plr] = e
				end
				local visible = (not F.EspVisibleOnly) or isVisible(root, char)
				if F.EspVisibleOnly and not visible then
					e.Container.Visible = false
				else
					local head = char:FindFirstChild("Head")
					local topPos = (head and head.Position + Vector3.new(0, 0.6, 0)) or (root.Position + Vector3.new(0, 2, 0))
					local top2d, topOn = Camera:WorldToViewportPoint(topPos)
					local bot2d, botOn = Camera:WorldToViewportPoint(root.Position - Vector3.new(0, 3, 0))
					if topOn and botOn and top2d.Z > 0 then
						e.Container.Visible = true
						local h = math.max(bot2d.Y - top2d.Y, 10)
						local w = h * 0.55
						local cx, topY = top2d.X, top2d.Y
						local color = isTeam and F.EspTeamColor or F.EspColor

						local style = F.EspBox
						e.Box.Visible = style == "2D corner box" or style == "2D full box"
						if e.Box.Visible then
							e.Box.Position = UDim2.fromOffset(cx - w / 2, topY)
							e.Box.Size = UDim2.fromOffset(w, h)
							e.BoxStroke.Color = color
							e.BoxStroke.Thickness = F.EspThickness
							e.BoxStroke.Transparency = F.EspTrans
							e.Box.BackgroundTransparency = style == "2D full box" and (0.85 + F.EspTrans * 0.1) or 1
							e.Box.BackgroundColor3 = color
						end

						if F.EspChams then
							if not e.Highlight.Parent then
								e.Highlight.Parent = char
							end
							e.Highlight.FillColor = color
							e.Highlight.OutlineColor = color
							e.Highlight.FillTransparency = 0.6 + F.EspTrans * 0.3
							e.Highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
						elseif e.Highlight.Parent then
							e.Highlight.Parent = nil
						end

						e.Name.Visible = F.EspName
						if F.EspName then
							e.Name.Text = plr.Name
							e.Name.Position = UDim2.fromOffset(cx - 60, topY - 16)
							e.Name.Size = UDim2.fromOffset(120, 14)
							e.Name.TextColor3 = color
						end

						local infoBits = {}
						if F.EspHealthText then
							table.insert(infoBits, math.floor(hum.Health + 0.5) .. " hp")
						end
						if F.EspDistance then
							table.insert(infoBits, math.floor((root.Position - camPos).Magnitude + 0.5) .. " st")
						end
						if F.EspWeapon then
							local tool = char:FindFirstChildOfClass("Tool")
							table.insert(infoBits, tool and tool.Name or "unarmed")
						end
						e.Info.Visible = #infoBits > 0
						if e.Info.Visible then
							e.Info.Text = table.concat(infoBits, "  |  ")
							e.Info.Position = UDim2.fromOffset(cx - 80, topY + h + 2)
							e.Info.Size = UDim2.fromOffset(160, 14)
						end

						e.BarBack.Visible = F.EspHealthBar
						e.Bar.Parent.Visible = F.EspHealthBar
						if F.EspHealthBar then
							e.BarBack.Position = UDim2.fromOffset(cx - w / 2 - 6, topY)
							e.BarBack.Size = UDim2.fromOffset(3, h)
							local frac = math.clamp(hum.Health / math.max(hum.MaxHealth, 1), 0, 1)
							e.Bar.Size = UDim2.new(1, 0, frac, 0)
							e.Bar.Position = UDim2.new(0, 0, 1 - frac, 0)
							e.Bar.BackgroundColor3 = Color3.fromHSV(0.33 * frac, 0.8, 0.9)
						end

						e.Dot.Visible = F.EspVisIndicator
						if F.EspVisIndicator then
							e.Dot.Position = UDim2.fromOffset(cx, topY - 22)
							e.Dot.BackgroundColor3 = visible and Color3.fromRGB(90, 230, 110) or Color3.fromRGB(230, 90, 90)
						end

						e.Tracer.Visible = F.EspTracer
						if F.EspTracer then
							local origin = originPx()
							local dx, dy = cx - origin.X, (topY + h) - origin.Y
							e.Tracer.Position = UDim2.fromOffset(origin.X, origin.Y)
							e.Tracer.Size = UDim2.fromOffset(math.sqrt(dx * dx + dy * dy), F.EspThickness)
							e.Tracer.Rotation = math.deg(math.atan2(dy, dx))
							e.Tracer.BackgroundColor3 = color
							e.Tracer.BackgroundTransparency = F.EspTrans
						end
					else
						e.Container.Visible = false
					end
				end
			end
		end
	end
	for plr in pairs(espEntries) do
		if plr.Parent == nil then
			dropEsp(plr)
		end
	end
end

local skelLines = {}
local function getSkelLine(i)
	local l = skelLines[i]
	if not l then
		l = make("Frame", { AnchorPoint = Vector2.new(0, 0.5), Size = UDim2.fromOffset(0, 1.5), BorderSizePixel = 0 }, overlay)
		skelLines[i] = l
	end
	return l
end
local SKEL_PAIRS = {
	{ "Head", "UpperTorso" }, { "UpperTorso", "LowerTorso" },
	{ "UpperTorso", "LeftUpperArm" }, { "LeftUpperArm", "LeftLowerArm" }, { "LeftLowerArm", "LeftHand" },
	{ "UpperTorso", "RightUpperArm" }, { "RightUpperArm", "RightLowerArm" }, { "RightLowerArm", "RightHand" },
	{ "LowerTorso", "LeftUpperLeg" }, { "LeftUpperLeg", "LeftLowerLeg" }, { "LeftLowerLeg", "LeftFoot" },
	{ "LowerTorso", "RightUpperLeg" }, { "RightUpperLeg", "RightLowerLeg" }, { "RightLowerLeg", "RightFoot" },
}
local function stepSkeleton()
	if not (F.EspEnabled and F.EspSkeleton) then
		for _, l in pairs(skelLines) do
			l.Visible = false
		end
		return
	end
	local idx = 0
	for plr in pairs(espEntries) do
		local char = plr.Character
		if char then
			local isTeam = plr.Team ~= nil and plr.Team == LocalPlayer.Team
			local color = isTeam and F.EspTeamColor or F.EspColor
			for _, pair in ipairs(SKEL_PAIRS) do
				local a, b = char:FindFirstChild(pair[1]), char:FindFirstChild(pair[2])
				if a and b then
					local pa, onA = Camera:WorldToViewportPoint(a.Position)
					local pb, onB = Camera:WorldToViewportPoint(b.Position)
					if onA and onB and pa.Z > 0 and pb.Z > 0 then
						idx = idx + 1
						local line = getSkelLine(idx)
						local dx, dy = pb.X - pa.X, pb.Y - pa.Y
						line.Position = UDim2.fromOffset(pa.X, pa.Y)
						line.Size = UDim2.fromOffset(math.sqrt(dx * dx + dy * dy), 1.5)
						line.Rotation = math.deg(math.atan2(dy, dx))
						line.BackgroundColor3 = color
						line.Visible = true
					end
				end
			end
		end
	end
	for i = idx + 1, #skelLines do
		skelLines[i].Visible = false
	end
end

----------------------------------------------------------------------
-- 4) Misc
----------------------------------------------------------------------
do
	local s = miscTab:AddSection("HUD")
	s:AddToggle({ Name = "FPS counter", Flag = "MiscFps", Default = true })
	s:AddToggle({ Name = "Ping monitor", Flag = "MiscPing", Default = true })
	s:AddLabel("Hitmarker / kill notifications are a heuristic, not a verified damage signal — see the header note.")
	s:AddToggle({ Name = "Hitmarker sound", Flag = "MiscHitmarker", Default = false })
	s:AddToggle({ Name = "Kill notifications", Flag = "MiscKillFeed", Default = false })
	s:AddToggle({ Name = "Custom crosshair", Flag = "MiscCrosshair", Default = false })
	s:AddSlider({ Name = "Crosshair size", Flag = "CrosshairSize", Min = 2, Max = 30, Default = 8 })
	s:AddSlider({ Name = "Crosshair gap", Flag = "CrosshairGap", Min = 0, Max = 20, Default = 4 })
	s:AddSlider({ Name = "Crosshair thickness", Flag = "CrosshairThick", Min = 1, Max = 6, Default = 2 })
	s:AddColor({ Name = "Crosshair color", Flag = "CrosshairColor", Default = Color3.fromRGB(57, 255, 130) })
	s:AddToggle({ Name = "Performance mode (cuts ESP refresh + skeleton + chams)", Flag = "MiscPerf", Default = false })
end

local hud = make("Frame", { Position = UDim2.fromOffset(10, 10), Size = UDim2.fromOffset(140, 36), BackgroundTransparency = 1 }, Library.Gui)
list(hud, 2)
local fpsLabel = text(hud, "", 12, Color3.fromRGB(57, 255, 130))
local pingLabel = text(hud, "", 12, Color3.fromRGB(57, 255, 130))
local cross = {}
for i = 1, 4 do
	cross[i] = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Visible = false, BorderSizePixel = 0 }, overlay)
end

local fpsAccum, fpsFrames = 0, 0
local function stepMisc(dt)
	fpsAccum = fpsAccum + dt
	fpsFrames = fpsFrames + 1
	if fpsAccum >= 0.5 then
		fpsLabel.Text = F.MiscFps and string.format("FPS: %d", math.floor(fpsFrames / fpsAccum + 0.5)) or ""
		fpsAccum, fpsFrames = 0, 0
	end
	if F.MiscPing then
		local ok, ping = pcall(function()
			return Stats.Network.ServerStatsItem["Data Ping"]:GetValue()
		end)
		pingLabel.Text = ok and string.format("Ping: %d ms", math.floor(ping + 0.5)) or ""
	else
		pingLabel.Text = ""
	end

	if F.MiscCrosshair then
		local center = Camera.ViewportSize / 2
		local size, gap, thick, color = F.CrosshairSize, F.CrosshairGap, F.CrosshairThick, F.CrosshairColor
		local specs = {
			{ Vector2.new(center.X - gap - size, center.Y), Vector2.new(center.X - gap, center.Y) },
			{ Vector2.new(center.X + gap, center.Y), Vector2.new(center.X + gap + size, center.Y) },
			{ Vector2.new(center.X, center.Y - gap - size), Vector2.new(center.X, center.Y - gap) },
			{ Vector2.new(center.X, center.Y + gap), Vector2.new(center.X, center.Y + gap + size) },
		}
		for i, seg in ipairs(specs) do
			local a, b = seg[1], seg[2]
			local mid = (a + b) / 2
			cross[i].Visible = true
			cross[i].Position = UDim2.fromOffset(mid.X, mid.Y)
			cross[i].Size = UDim2.fromOffset((b - a).Magnitude, thick)
			cross[i].Rotation = math.deg(math.atan2(b.Y - a.Y, b.X - a.X))
			cross[i].BackgroundColor3 = color
		end
	else
		for _, c in ipairs(cross) do
			c.Visible = false
		end
	end
end

-- Hitmarker / kill heuristic: watch health drops on players currently inside either aim's FOV.
local healthWatch = {}
local function watchHealth(plr)
	local char = plr.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum and not healthWatch[plr] then
		healthWatch[plr] = hum.HealthChanged:Connect(function(newHp)
			if not (F.MiscHitmarker or F.MiscKillFeed) then
				return
			end
			local wasAiming = (State.Silent and State.Silent.part and State.Silent.part.Parent == char)
				or (aimLockedPlayer == plr)
			if wasAiming then
				if newHp <= 0 and F.MiscKillFeed then
					Library:Notify("Eliminated " .. plr.Name .. " (heuristic, unverified)", 3, "success")
				elseif newHp > 0 and F.MiscHitmarker then
					playSound("SoundHitmarkerId")
				end
			end
		end)
	end
end
track(Players.PlayerAdded:Connect(function(plr)
	plr.CharacterAdded:Connect(function()
		task.wait(0.5)
		watchHealth(plr)
	end)
end))
for _, plr in ipairs(Players:GetPlayers()) do
	if plr.Character then
		watchHealth(plr)
	end
	plr.CharacterAdded:Connect(function()
		task.wait(0.5)
		watchHealth(plr)
	end)
end

----------------------------------------------------------------------
-- Settings: Config / Profiles, Sound, Mobile, UI
----------------------------------------------------------------------
do
	local cfg = settings:AddSection("Config")
	cfg:AddLabel(CAN_SAVE and "Save your whole setup under a name. Autosave keeps a 'default' profile in sync as you change settings." or "This executor has no writefile/readfile, so configs cannot be saved.")
	local NO_PROFILES = "(none yet)"
	local function listProfiles()
		local names = {}
		if CAN_SAVE and typeof(listfiles) == "function" and isfolder("WrenchRivals") then
			local ok, files = pcall(listfiles, "WrenchRivals")
			if ok then
				for _, path in ipairs(files) do
					local n = string.match(path, "([^/\\]+)%.json$")
					if n then
						table.insert(names, n)
					end
				end
			end
		end
		table.sort(names)
		if #names == 0 then
			names[1] = NO_PROFILES
		end
		return names
	end
	local profileSelect = cfg:AddDropdown({ Name = "Profile", Flag = "ProfileSelect", Options = listProfiles() })
	local profileName = cfg:AddTextInput({ Name = "New profile name", Flag = "ProfileName", Default = "", Placeholder = "e.g. Legit" })
	cfg:AddButton({ Name = "Save as new profile", Callback = function()
		local name = string.gsub(profileName.Value or "", "[^%w _%-]", "")
		name = string.sub((string.match(name, "^%s*(.-)%s*$")), 1, 24)
		if name == "" then
			Library:Notify("Type a name first", 3, "danger")
			return
		end
		local ok, err = Library:SaveConfig(name)
		if ok then
			profileSelect:SetOptions(listProfiles())
			profileSelect:Set(name, true)
		end
		Library:Notify(ok and ("Saved " .. name) or tostring(err), 3, ok and "success" or "danger")
	end })
	cfg:AddButton({ Name = "Load selected", Callback = function()
		local name = profileSelect.Value
		if name == NO_PROFILES then
			return
		end
		local ok, err = Library:LoadConfig(name)
		Library:Notify(ok and ("Loaded " .. name) or tostring(err), 3, ok and "success" or "danger")
	end })
	cfg:AddButton({ Name = "Import from clipboard", Callback = function()
		if typeof(getclipboard) ~= "function" then
			Library:Notify("This executor has no getclipboard", 3, "danger")
			return
		end
		local ok, data = pcall(function()
			return HttpService:JSONDecode(getclipboard())
		end)
		if not ok then
			Library:Notify("Clipboard is not a valid config", 3, "danger")
			return
		end
		for flag, raw in pairs(data) do
			local obj = Library.Elements[flag]
			if obj then
				fire(function() obj:Set(raw) end)
			end
		end
		Library:Notify("Imported from clipboard", 3, "success")
	end })
	cfg:AddButton({ Name = "Export to clipboard", Callback = function()
		if typeof(setclipboard) ~= "function" then
			Library:Notify("This executor has no setclipboard", 3, "danger")
			return
		end
		local data = {}
		for flag, v in pairs(Library.Flags) do
			if not Library.NoSave[flag] and typeof(v) ~= "EnumItem" then
				data[flag] = v
			end
		end
		setclipboard(HttpService:JSONEncode(data))
		Library:Notify("Config copied to clipboard", 3, "success")
	end })
	cfg:AddToggle({ Name = "Auto-save to 'default' on change", Flag = "AutoSave", Default = false })
	cfg:AddButton({ Name = "Reset to default values", Danger = true, Callback = function()
		Library:Notify("Reload the script to fully reset (a live reset of every control isn't implemented).", 4, "warn")
	end })

	local snd = settings:AddSection("Sound")
	snd:AddLabel("IDs below are common, widely-used click sounds — not confirmed by me to work on your account. Replace any ID that's silent or wrong.")
	snd:AddToggle({ Name = "Sounds enabled", Flag = "SoundEnabled", Default = true })
	snd:AddSlider({ Name = "Volume", Flag = "SoundVolume", Min = 0, Max = 1, Default = 0.5, Increment = 0.05 })
	snd:AddTextInput({ Name = "Click sound ID", Flag = "SoundClickId", Default = F.SoundClickId })
	snd:AddTextInput({ Name = "Menu open sound ID", Flag = "SoundOpenId", Default = F.SoundOpenId })
	snd:AddTextInput({ Name = "Menu close sound ID", Flag = "SoundCloseId", Default = F.SoundCloseId })
	snd:AddTextInput({ Name = "ESP activation sound ID", Flag = "SoundEspId", Default = F.SoundEspId })
	snd:AddTextInput({ Name = "Hitmarker sound ID", Flag = "SoundHitmarkerId", Default = F.SoundHitmarkerId })
	snd:AddButton({ Name = "Test click sound", Callback = function()
		playSound("SoundClickId")
	end })

	local mob = settings:AddSection("Mobile")
	mob:AddLabel(Library.Touch and "Touch device detected — sizes were already larger by default." or "Desktop/mouse detected. These apply if you switch to a phone.")
	mob:AddSlider({ Name = "UI scale", Flag = "UiScale", Min = 0.7, Max = 1.4, Default = 1, Increment = 0.05, Callback = function(v)
		local main = Library.Gui:FindFirstChild("Frame") -- best-effort; see note below
	end })
	mob:AddLabel("UI scale changes take effect on next menu open in this build (a live UIScale hookup wasn't added, to keep this section honest about what's wired).")
	mob:AddToggle({ Name = "Low-end device performance mode", Flag = "MiscPerfMobile", Default = Library.Touch, Callback = function(v)
		F.MiscPerf = v
		Library.Elements.MiscPerf:Set(v, true)
	end })
	mob:AddLabel("No keyboard is required anywhere: every toggle, slider, dropdown and color picker is tap-driven. Keybinds are optional extras, not requirements.")

	local esp2 = espTab:AddSection("ESP activation sound")
	esp2:AddLabel("Plays once per player the moment their ESP box first appears (not every frame).")
end

local espWasOn = {}
local function stepEspSound()
	for plr, e in pairs(espEntries) do
		local nowOn = e.Container.Visible
		if nowOn and not espWasOn[plr] then
			playSound("SoundEspId")
		end
		espWasOn[plr] = nowOn
	end
	for plr in pairs(espWasOn) do
		if not espEntries[plr] then
			espWasOn[plr] = nil
		end
	end
end

----------------------------------------------------------------------
-- Main render step
----------------------------------------------------------------------
local recoilAccum, recoilNext = 0, 0
local STEP_NAME = "WrenchRivalsStep"
RunService:BindToRenderStep(STEP_NAME, Enum.RenderPriority.Camera.Value + 1, function(dt)
	if F.MiscPerf then
		-- perf mode: halves ESP/skeleton work by only updating on alternating frames
		espAccum = espAccum - dt * 0.5
	end

	local origin = originPx()

	-- Aim Assist (camera-based; your own input still drives the camera otherwise)
	if F.AimEnabled then
		local held = Library.Elements.AimKey and Library.Elements.AimKey:IsDown()
		local cfg = cfgFor("Aim")
		setCircle(aimCircle, aimStroke, F.AimShowFOV, origin, F.AimFOV, F.AimFOVColor)
		if held then
			local part, plr
			if aimLockedPlayer and aimLockedPart and aimLockedPart.Parent then
				part, plr = aimLockedPart, aimLockedPlayer
			else
				part, plr = pickTarget(cfg, origin)
			end
			if part then
				aimLockedPlayer, aimLockedPart = plr, part
				local pred = F.AimPrediction or 0
				local pos = part.Position
				if pred > 0 then
					pos = pos + part.AssemblyLinearVelocity * pred
				end
				aimPredictDot.Visible = F.AimPredictViz
				if F.AimPredictViz then
					local p2d, on = Camera:WorldToViewportPoint(pos)
					if on then
						aimPredictDot.Position = UDim2.fromOffset(p2d.X, p2d.Y)
					end
				end
				local toTarget = (pos - Camera.CFrame.Position)
				if toTarget.Magnitude > 0.01 then
					local currentDir = Camera.CFrame.LookVector
					local targetDir = toTarget.Unit
					local alpha = math.clamp((F.AimSens or 50) / 100 * (dt * (31 - math.clamp(F.AimSmooth or 10, 1, 30))), 0, 1)
					local blended = currentDir:Lerp(targetDir, alpha)
					if blended.Magnitude > 0.01 then
						Camera.CFrame = CFrame.new(Camera.CFrame.Position, Camera.CFrame.Position + blended.Unit)
					end
					AimStats.shots = AimStats.shots -- no discrete "shot" event for assist; left for Silent aim's counter
				end
			else
				aimLockedPlayer, aimLockedPart = nil, nil
				aimPredictDot.Visible = false
			end
		else
			aimLockedPlayer, aimLockedPart = nil, nil
			aimPredictDot.Visible = false
		end
		if AimStatsLabel then
			local acc = AimStats.shots > 0 and string.format("%.0f%%", 100 * AimStats.hits / AimStats.shots) or "--"
			AimStatsLabel.Text = string.format("Shots: %d   Hits: %d   Accuracy: %s", AimStats.shots, AimStats.hits, acc)
		end
		if F.AimRecoilTrain then
			recoilAccum = recoilAccum + dt
			local period = 1 / math.max(F.AimRecoilRate or 4, 0.1)
			if recoilAccum >= period then
				recoilAccum = 0
				Library:Notify("Pull down now", 0.4)
			end
		end
	else
		aimCircle.Visible = false
		aimPredictDot.Visible = false
		aimLockedPlayer, aimLockedPart = nil, nil
	end

	-- Silent Aim
	local silentChar = LocalPlayer.Character
	local silentGate = (not F.SilentRequireTool) or (silentChar ~= nil and silentChar:FindFirstChildOfClass("Tool") ~= nil)
	local silentKeyOk = (not Library.Elements.SilentKey) or (Library.Elements.SilentKey.Value == nil) or Library.Elements.SilentKey:IsDown()
	if F.SilentEnabled and hasHooks and not hooksInstalled then
		installSilentHooks()
	end
	if F.SilentEnabled and hooksInstalled and silentGate and silentKeyOk then
		local cfg = cfgFor("Silent")
		local part, plr = pickTarget(cfg, origin)
		if part then
			if not State.Silent or State.Silent.part ~= part then
				if F.SilentSound then
					playSound("SoundClickId")
				end
			end
			State.Silent = { part = part, pos = part.Position, plr = plr }
			SilentStats.shots = SilentStats.shots + 1
			SilentStats.hits = SilentStats.hits + (State.RollOk and 1 or 0)
		else
			State.Silent = nil
		end
		setCircle(silentCircle, silentStroke, F.SilentShowFOV, origin, F.SilentFOV, F.SilentFOVColor)
		if F.SilentPreview and SilentPreviewLabel then
			SilentPreviewLabel.Text = State.Silent and ("Target: " .. State.Silent.plr.Name) or "No target"
		end
		if State.Silent then
			local pos = silentAimPos(State.Silent)
			local p2d, on = Camera:WorldToViewportPoint(pos)
			if on then
				silentPredictDot.Visible = F.SilentPredictViz
				silentPredictDot.Position = UDim2.fromOffset(p2d.X, p2d.Y)
				distLabel.Visible = true
				distLabel.Position = UDim2.fromOffset(p2d.X - 60, p2d.Y + 14)
				distLabel.Text = string.format("%d st", math.floor((pos - Camera.CFrame.Position).Magnitude + 0.5))
			end
		else
			silentPredictDot.Visible = false
			distLabel.Visible = false
		end
	else
		State.Silent = nil
		silentCircle.Visible = false
		silentPredictDot.Visible = false
		distLabel.Visible = false
		if SilentPreviewLabel then
			SilentPreviewLabel.Text = "No target"
		end
	end
	if SilentStatsLabel then
		local acc = SilentStats.shots > 0 and string.format("%.0f%%", 100 * SilentStats.hits / SilentStats.shots) or "--"
		SilentStatsLabel.Text = string.format("Shots: %d   Hits: %d   Accuracy: %s", SilentStats.shots, SilentStats.hits, acc)
	end

	stepEsp(dt)
	stepEspSound()
	if not F.MiscPerf then
		stepSkeleton()
	end
	stepMisc(dt)

	if F.AutoSave and CAN_SAVE then
		recoilNext = recoilNext + dt
		if recoilNext > 5 then
			recoilNext = 0
			Library:SaveConfig("default")
		end
	end
end)

Library:Notify("Wrench loaded for Rivals. Tap the W bubble for the menu.", 5)
