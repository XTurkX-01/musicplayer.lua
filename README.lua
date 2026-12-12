--[[
  SCRIPT HUB v0.2  (Parti 1 + 180 sarki kutuphanesi)
  Calistirma: executor'da loadstring ile ya da Studio'da StarterPlayerScripts icine LocalScript olarak.
  Sadece standart Roblox API'si kullanir. Executor'a ozel olanlar (VirtualInputManager, writefile,
  gethui, setfpscap) pcall/typeof ile korunur; yoksa ilgili ozellik kendini devre disi birakir.

  MIMARI
    Hub.add{...}  -> her ozellik tek bir kayit (id, cat, name, kind, default, onChange)
    Hub.set(id,v) -> degeri yazar, UI'yi gunceller, onChange'i cagirir, ayari kaydeder
    UI kayit listesinden otomatik uretilir: yeni ozellik = yeni Hub.add blogu.
]]

-- AYAR: true = menu gethui() icine kurulur (gizli ama bazi executorlarda dokunmatik girisi calismaz). false = PlayerGui (guvenilir).
local USE_GETHUI = false

local __ok, __err = xpcall(function()

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local Stats = game:GetService("Stats")
local HttpService = game:GetService("HttpService")
local LP = Players.LocalPlayer
local VIM
pcall(function() VIM = game:GetService("VirtualInputManager") end)

local genv = (typeof(getgenv) == "function") and getgenv() or nil
if genv and genv.__SCRIPTHUB then pcall(genv.__SCRIPTHUB.Destroy) end

------------------------------------------------------------------ CORE
local Hub = { Features = {}, Order = {}, Conns = {}, State = {}, CatList = {}, Cleanups = {} }
if genv then genv.__SCRIPTHUB = Hub end
local S = Hub.State
Hub.notify = function() end

local function connect(sig, fn)
	local c = sig:Connect(fn)
	table.insert(Hub.Conns, c)
	return c
end

local FILE = "ScriptHub_v1.json"
local canFS = typeof(writefile) == "function" and typeof(readfile) == "function" and typeof(isfile) == "function"
local saved = {}
if canFS then
	local ok, d = pcall(function()
		if isfile(FILE) then return HttpService:JSONDecode(readfile(FILE)) end
	end)
	if ok and type(d) == "table" then saved = d end
end
S.hud_pos = type(saved.hud_pos) == "table" and saved.hud_pos or {}

local saveQueued = false
function Hub.save()
	if not canFS or saveQueued then return end
	saveQueued = true
	task.delay(1, function()
		saveQueued = false
		pcall(writefile, FILE, HttpService:JSONEncode(S))
	end)
end

function Hub.add(def)
	local v = saved[def.id]
	if def.kind == "button" then
		v = nil
	elseif v == nil or type(v) ~= type(def.default) then
		v = def.default
	end
	if def.kind == "slider" and type(v) == "number" then v = math.clamp(v, def.min, def.max) end
	def.value = v
	S[def.id] = v
	Hub.Features[def.id] = def
	table.insert(Hub.Order, def)
	local found = false
	for _, c in ipairs(Hub.CatList) do if c == def.cat then found = true end end
	if not found then table.insert(Hub.CatList, def.cat) end
end

function Hub.set(id, v, silent)
	local d = Hub.Features[id]
	if not d then return end
	if d.kind == "slider" then v = math.clamp(v, d.min, d.max) end
	d.value = v
	S[id] = v
	if d._ref then pcall(d._ref) end
	if not silent and d.onChange then
		local ok, e = pcall(d.onChange, v)
		if not ok then warn("[Hub] " .. id .. ": " .. tostring(e)) end
	end
	Hub.save()
end

function Hub.Destroy()
	for _, f in ipairs(Hub.Cleanups) do pcall(f) end
	for _, c in ipairs(Hub.Conns) do pcall(function() c:Disconnect() end) end
	if Hub.Gui then pcall(function() Hub.Gui:Destroy() end) end
end

local function hum()
	local c = LP.Character
	return c and c:FindFirstChildOfClass("Humanoid")
end
local function hrp()
	local c = LP.Character
	return c and c:FindFirstChild("HumanoidRootPart")
end

------------------------------------------------------------------ THEMES
local function mkTheme(acc)
	local black, white = Color3.new(0, 0, 0), Color3.new(1, 1, 1)
	return {
		acc = acc, bg = acc:Lerp(black, 0.93), bg2 = acc:Lerp(black, 0.8), bgAcc = acc:Lerp(black, 0.6),
		line = acc:Lerp(black, 0.65), text = Color3.fromRGB(255, 244, 244), sub = acc:Lerp(white, 0.6),
	}
end
local THEMES = {
	["Kırmızı"] = mkTheme(Color3.fromRGB(235, 40, 55)),
	["Mavi"] = mkTheme(Color3.fromRGB(50, 130, 255)),
	["Yeşil"] = mkTheme(Color3.fromRGB(40, 200, 110)),
	["Mor"] = mkTheme(Color3.fromRGB(165, 85, 255)),
}
local THEMENAMES = { "Kırmızı", "Mavi", "Yeşil", "Mor" }
local Theme = THEMES["Kırmızı"]
local ORBRED = Color3.fromRGB(235, 40, 55)

------------------------------------------------------------------ GUI HELPERS
local function new(class, props)
	local i = Instance.new(class)
	for k, v in pairs(props) do if k ~= "Parent" then i[k] = v end end
	if props.Parent then i.Parent = props.Parent end
	return i
end
local function corner(p, r) return new("UICorner", { Parent = p, CornerRadius = UDim.new(0, r) }) end

local gui = new("ScreenGui", { Name = "ScriptHub", ResetOnSpawn = false, IgnoreGuiInset = true,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 999 })
do
	local ok = pcall(function()
		if USE_GETHUI and typeof(gethui) == "function" then gui.Parent = gethui() else gui.Parent = LP:WaitForChild("PlayerGui", 10) end
	end)
	if not ok or not gui.Parent then gui.Parent = LP:WaitForChild("PlayerGui") end
end
Hub.Gui = gui

local binds = {}
local function bind(inst, prop, key)
	table.insert(binds, { inst, prop, key })
	inst[prop] = Theme[key]
	return inst
end
local function stroke(p, th, key)
	local s = new("UIStroke", { Parent = p, Thickness = th, ApplyStrokeMode = Enum.ApplyStrokeMode.Border })
	bind(s, "Color", key)
	return s
end

local function camera() return workspace.CurrentCamera end
local function vpSize()
	local c = camera()
	return c and c.ViewportSize or Vector2.new(800, 600)
end

local dragFn = nil

------------------------------------------------------------------ HUD LAYER
local hudLayer = new("Frame", { Name = "HUD", Parent = gui, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 1 })
local hudItems = {}
local hudDefaults = { fps = { 0.01, 0.02 }, ping = { 0.01, 0.07 }, players = { 0.01, 0.12 }, clock = { 0.78, 0.02 }, dbg = { 0.01, 0.2 } }

local function mkHud(name)
	local dp = hudDefaults[name]
	local p = S.hud_pos[name] or dp
	local f = new("Frame", { Name = name, Parent = hudLayer, Position = UDim2.fromScale(p[1], p[2]),
		AutomaticSize = Enum.AutomaticSize.XY, Size = UDim2.fromOffset(0, 0),
		BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.45, BorderSizePixel = 0, Visible = false })
	corner(f, 8)
	new("UIPadding", { Parent = f, PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4) })
	local l = new("TextLabel", { Parent = f, BackgroundTransparency = 1, AutomaticSize = Enum.AutomaticSize.XY,
		Size = UDim2.fromOffset(0, 0), Font = Enum.Font.GothamBold, TextSize = 14,
		TextColor3 = Color3.new(1, 1, 1), Text = name, TextXAlignment = Enum.TextXAlignment.Left })
	local st = new("UIStroke", { Parent = f, Thickness = 1.5, Enabled = false })
	bind(st, "Color", "acc")
	f.InputBegan:Connect(function(i)
		if not S.hud_edit then return end
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
			local off = Vector2.new(i.Position.X, i.Position.Y) - f.AbsolutePosition
			dragFn = function(pos)
				local vp = gui.AbsoluteSize
				local np = pos - off
				local sx = math.clamp(np.X / math.max(1, vp.X), 0, 0.95)
				local sy = math.clamp(np.Y / math.max(1, vp.Y), 0, 0.95)
				f.Position = UDim2.fromScale(sx, sy)
				S.hud_pos[name] = { sx, sy }
				Hub.save()
			end
		end
	end)
	hudItems[name] = { frame = f, label = l, stroke = st }
end
for n in pairs(hudDefaults) do mkHud(n) end

local function applyHudVis()
	for n, it in pairs(hudItems) do
		it.frame.Visible = S["hud_" .. n] == true
		it.stroke.Enabled = S.hud_edit == true
	end
end

local function updateHud(fps)
	if hudItems.fps.frame.Visible then hudItems.fps.label.Text = "FPS " .. fps end
	if hudItems.ping.frame.Visible then
		local ok, v = pcall(function() return Stats.Network.ServerStatsItem["Data Ping"]:GetValue() end)
		hudItems.ping.label.Text = "Ping " .. (ok and math.floor(v + 0.5) or "?") .. " ms"
	end
	if hudItems.players.frame.Visible then
		hudItems.players.label.Text = "Oyuncu " .. #Players:GetPlayers() .. "/" .. Players.MaxPlayers
	end
	if hudItems.clock.frame.Visible then hudItems.clock.label.Text = os.date("%H:%M:%S   %d.%m.%Y") end
	if hudItems.dbg.frame.Visible then
		local r, h = hrp(), hum()
		if r and h then
			hudItems.dbg.label.Text = string.format("DEBUG (sadece sen)\nPos %.0f, %.0f, %.0f\nHiz %.1f\nDurum %s\nCan %.0f/%.0f",
				r.Position.X, r.Position.Y, r.Position.Z, r.AssemblyLinearVelocity.Magnitude, h:GetState().Name, h.Health, h.MaxHealth)
		else
			hudItems.dbg.label.Text = "DEBUG: karakter yok"
		end
	end
end

-- crosshair
local xhFrame = new("Frame", { Name = "Crosshair", Parent = hudLayer, AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(0, 0), BackgroundTransparency = 1 })
local XCOL = {
	["Kırmızı"] = Color3.fromRGB(255, 50, 50), ["Beyaz"] = Color3.new(1, 1, 1), ["Yeşil"] = Color3.fromRGB(60, 255, 100),
	["Camgöbeği"] = Color3.fromRGB(60, 240, 255), ["Sarı"] = Color3.fromRGB(255, 230, 60),
}
local XCOLNAMES = { "Kırmızı", "Beyaz", "Yeşil", "Camgöbeği", "Sarı" }
local function rebuildCross()
	xhFrame:ClearAllChildren()
	if not S.xh_on then return end
	local s, t, g = S.xh_size, S.xh_thick, S.xh_gap
	local col = XCOL[S.xh_color] or XCOL["Kırmızı"]
	local function bar(x, y, w, h)
		new("Frame", { Parent = xhFrame, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(x, y),
			Size = UDim2.fromOffset(w, h), BackgroundColor3 = col, BorderSizePixel = 0 })
	end
	bar(0, -(g + s / 2), t, s)
	bar(0, g + s / 2, t, s)
	bar(-(g + s / 2), 0, s, t)
	bar(g + s / 2, 0, s, t)
	if S.xh_dot then bar(0, 0, t + 1, t + 1) end
end

------------------------------------------------------------------ MENU SHELL
local main = new("Frame", { Name = "Main", Parent = gui, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(580, 380), BorderSizePixel = 0, ClipsDescendants = true, Visible = false, ZIndex = 10 })
bind(main, "BackgroundColor3", "bg")
local uiscale = new("UIScale", { Parent = main })
corner(main, 14)
local mainStroke = stroke(main, 2, "acc")

local bgGrad = new("Frame", { Name = "BG", Parent = main, Size = UDim2.fromScale(1, 1), BorderSizePixel = 0, BackgroundColor3 = Color3.new(1, 1, 1), ZIndex = 1 })
local grad = new("UIGradient", { Parent = bgGrad, Rotation = 35 })
local function refreshGradient()
	grad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Theme.bg), ColorSequenceKeypoint.new(0.55, Theme.bg2), ColorSequenceKeypoint.new(1, Theme.bgAcc),
	})
end
local function makeGlow(size, z)
	local g = new("Frame", { Parent = main, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(size, size),
		BackgroundTransparency = 0.88, BorderSizePixel = 0, ZIndex = z })
	bind(g, "BackgroundColor3", "acc")
	corner(g, size)
	return g
end
local glow1, glow2 = makeGlow(260, 2), makeGlow(180, 2)

local header = new("Frame", { Parent = main, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 44), ZIndex = 5 })
local title = new("TextLabel", { Parent = header, BackgroundTransparency = 1, Position = UDim2.fromOffset(14, 0), Size = UDim2.new(0, 200, 1, 0),
	Font = Enum.Font.GothamBlack, TextSize = 18, TextXAlignment = Enum.TextXAlignment.Left, Text = "SCRIPT HUB  v0.2" })
bind(title, "TextColor3", "text")
local search = new("TextBox", { Parent = header, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -52, 0.5, 0), Size = UDim2.new(0.38, 0, 0, 28),
	Font = Enum.Font.Gotham, TextSize = 14, PlaceholderText = "Ara...", Text = "", ClearTextOnFocus = false, BorderSizePixel = 0 })
bind(search, "BackgroundColor3", "bg2")
bind(search, "TextColor3", "text")
bind(search, "PlaceholderColor3", "sub")
corner(search, 8)
local closeBtn = new("TextButton", { Parent = header, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.fromOffset(32, 28),
	Font = Enum.Font.GothamBold, TextSize = 16, Text = "X", BorderSizePixel = 0, TextColor3 = Color3.new(1, 1, 1) })
bind(closeBtn, "BackgroundColor3", "acc")
corner(closeBtn, 8)

local sidebar = new("ScrollingFrame", { Parent = main, Position = UDim2.fromOffset(8, 48), Size = UDim2.new(0, 124, 1, -56), BackgroundTransparency = 1,
	BorderSizePixel = 0, ScrollBarThickness = 0, CanvasSize = UDim2.new(0, 0, 0, 0), AutomaticCanvasSize = Enum.AutomaticSize.Y, ZIndex = 5 })
new("UIListLayout", { Parent = sidebar, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder })
local content = new("ScrollingFrame", { Parent = main, Position = UDim2.fromOffset(140, 48), Size = UDim2.new(1, -148, 1, -56), BackgroundTransparency = 1,
	BorderSizePixel = 0, ScrollBarThickness = 4, CanvasSize = UDim2.new(0, 0, 0, 0), AutomaticCanvasSize = Enum.AutomaticSize.Y, ZIndex = 5 })
bind(content, "ScrollBarImageColor3", "acc")
new("UIListLayout", { Parent = content, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder })
new("UIPadding", { Parent = content, PaddingRight = UDim.new(0, 6) })

-- toast
local toast = new("TextLabel", { Parent = gui, ZIndex = 50, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, -60),
	Size = UDim2.fromOffset(320, 36), Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = Color3.new(1, 1, 1),
	BackgroundColor3 = Color3.fromRGB(20, 20, 20), BackgroundTransparency = 0.1, BorderSizePixel = 0, Text = "" })
corner(toast, 10)
stroke(toast, 1.5, "acc")
local toastId = 0
function Hub.notify(msg)
	toastId = toastId + 1
	local my = toastId
	toast.Text = tostring(msg)
	TweenService:Create(toast, TweenInfo.new(0.25, Enum.EasingStyle.Quad), { Position = UDim2.new(0.5, 0, 0, 56) }):Play()
	task.delay(2.4, function()
		if toastId == my then
			TweenService:Create(toast, TweenInfo.new(0.25), { Position = UDim2.new(0.5, 0, 0, -60) }):Play()
		end
	end)
end

------------------------------------------------------------------ SONG LIBRARY (180)
------------------------------------------------------------------ SONG LIBRARY (180)
-- Biçim: {"Ad", bpm, "notlar"}   Notlar: C4 D#4 Eb4 | süre ":2" ":.5" | sus "R:1" | akor "C4+E4+G4:2"
-- Adın sonunda "~" = kulaktan/yaklaşık yazıldı (yanlış olabilir), "~" yoksa ana tema büyük ölçüde doğru.
-- Hepsi telif süresi dolmuş (kamu malı) eser veya geleneksel ezgi. Menzil: C2..C7.
local SONGLIB = {
	{ cat = "Çocuk & Ninniler", songs = {
		{ "Twinkle Twinkle", 110, "C4 C4 G4 G4 A4 A4 G4:2 F4 F4 E4 E4 D4 D4 C4:2 G4 G4 F4 F4 E4 E4 D4:2 G4 G4 F4 F4 E4 E4 D4:2 C4 C4 G4 G4 A4 A4 G4:2 F4 F4 E4 E4 D4 D4 C4:2" },
		{ "Mary Had a Little Lamb", 110, "E4 D4 C4 D4 E4 E4 E4:2 D4 D4 D4:2 E4 G4 G4:2 E4 D4 C4 D4 E4 E4 E4 E4 D4 D4 E4 D4 C4:3" },
		{ "Happy Birthday", 100, "G4:.5 G4:.5 A4 G4 C5 B4:2 G4:.5 G4:.5 A4 G4 D5 C5:2 G4:.5 G4:.5 G5 E5 C5 B4 A4:2 F5:.5 F5:.5 E5 C5 D5 C5:2" },
		{ "Frère Jacques", 110, "C4 D4 E4 C4 C4 D4 E4 C4 E4 F4 G4:2 E4 F4 G4:2 G4:.5 A4:.5 G4:.5 F4:.5 E4 C4 G4:.5 A4:.5 G4:.5 F4:.5 E4 C4 C4 G3 C4:2 C4 G3 C4:2" },
		{ "London Bridge", 110, "G4:1.5 A4:.5 G4 F4 E4 F4 G4:2 D4 E4 F4:2 E4 F4 G4:2 G4:1.5 A4:.5 G4 F4 E4 F4 G4:2 D4 G4 E4 C4:3" },
		{ "Row Row Row Your Boat", 100, "C4 C4 C4:.75 D4:.25 E4:2 E4:.75 D4:.25 E4:.75 F4:.25 G4:2 C5:.333 C5:.333 C5:.333 G4:.333 G4:.333 G4:.333 E4:.333 E4:.333 E4:.333 C4:.333 C4:.333 C4:.333 G4:.75 F4:.25 E4:.75 D4:.25 C4:2" },
		{ "Old MacDonald", 110, "G4 G4 G4 D4 E4 E4 D4:2 B4 B4 A4 A4 G4:2 D4 G4 G4 G4 D4 E4 E4 D4:2 B4 B4 A4 A4 G4:3" },
		{ "Itsy Bitsy Spider", 100, "G3 C4 C4 C4 D4 E4 E4 E4:.5 D4:.5 C4 D4 E4 C4:2 E4:.5 E4:.5 F4 G4 G4 F4 E4 F4 G4 E4:2" },
		{ "Hot Cross Buns", 100, "E4 D4 C4:2 E4 D4 C4:2 C4:.5 C4:.5 C4:.5 C4:.5 D4:.5 D4:.5 D4:.5 D4:.5 E4 D4 C4:2" },
		{ "Brahms Beşik Şarkısı", 70, "E4:.5 E4:.5 G4:1.5 E4:.5 E4:.5 G4:1.5 E4:.5 G4:.5 C5:1 B4:1.5 A4:.5 A4:.5 G4:1.5 D4:.5 E4:.5 F4:1.5 D4:.5 D4:.5 E4:.5 F4:1.5 D4:.5 F4:.5 B4:1 A4:1.5 G4:.5 A4:.5 B4:.5 C5:3" },
		{ "Au Clair de la Lune", 100, "C4 C4 C4 D4 E4:2 D4:2 C4 E4 D4 D4 C4:4 D4 D4 D4 D4 A4:2 A4:2 D4 C4 B3 A3 G3:4" },
		{ "Pop Goes the Weasel ~", 120, "C4:.5 C4:.5 D4:.5 E4:.5 C4:.5 E4:.5 D4:1 G3:.5 G3:.5 C4:.5 D4:.5 E4:.5 C4:.5 C4:1.5 R:.5" },
		{ "Oh My Darling Clementine", 100, "G4:.5 G4:.5 G4 D4:2 B4:.5 B4:.5 B4 G4:2 G4:.5 C5:.5 C5 C5 B4 A4 G4 A4:2" },
		{ "Guguk Kuşu ~", 100, "G4:2 E4 G4:2 E4 G4 G4 E4 G4:2 E4:2" },
		{ "Bingo", 110, "G4 C5 C5 G4 G4 A4 A4 G4 G4 C5 C5 C5 C5 C5 D5 E5" },
		{ "Ring Around the Rosie ~", 100, "G4:.5 G4:.5 E4 A4 G4 E4 R:1 G4:.5 G4:.5 E4 A4 G4 E4:2" },
		{ "Rain Rain Go Away ~", 100, "G4 E4 G4 G4 E4 G4 A4 G4 E4 A4 G4 E4:2" },
		{ "Three Blind Mice", 120, "E4 D4 C4:2 E4 D4 C4:2 G4 F4:.5 F4:.5 E4:2 G4 F4:.5 F4:.5 E4:2" },
	} },
	{ cat = "Noel & Kış", songs = {
		{ "Jingle Bells", 140, "E4 E4 E4:2 E4 E4 E4:2 E4 G4 C4:1.5 D4:.5 E4:4 F4 F4 F4:1.5 F4:.5 F4 E4 E4 E4:.5 E4:.5 E4 D4 D4 E4 D4:2 G4:2" },
		{ "Sessiz Gece (Silent Night)", 90, "G4:1.5 A4:.5 G4:1 E4:3 G4:1.5 A4:.5 G4:1 E4:3 D5:2 D5:1 B4:3 C5:2 C5:1 G4:3 A4:2 A4:1 C5:1.5 B4:.5 A4:1 G4:1.5 A4:.5 G4:1 E4:3 A4:2 A4:1 C5:1.5 B4:.5 A4:1 G4:1.5 A4:.5 G4:1 E4:3 D5:2 D5:1 F5:1.5 D5:.5 B4:1 C5:3 E5:3 C5:1 G4:1 E4:1 G4:1.5 F4:.5 D4:1 C4:3" },
		{ "Deck the Halls", 120, "G4:1.5 F4:.5 E4 D4 C4 D4 E4 C4 D4:.5 E4:.5 F4:.5 D4:.5 E4:1.5 D4:.5 C4 B3 C4:2" },
		{ "Joy to the World", 110, "C5:1 B4:.75 A4:.25 G4:1.5 F4:.5 E4:1 D4:1 C4:2 G4:1 A4:1.5 A4:.5 B4:1.5 B4:.5 C5:2 C5:.5 B4:.5 A4:.5 G4:.5 G4:1.5 F4:.5 E4:.5 C5:.5 C5:.5 B4:.5 A4:.5 G4:.5 G4:1.5 F4:.5 E4:.5" },
		{ "O Come All Ye Faithful ~", 100, "G4 G4 D4 G4 A4 D4:2 D4 G4 A4 G4 F#4 G4:3 G4 G4 D4 G4 A4 D4:2 D4 G4 A4 G4 F#4 G4:3" },
		{ "Hark! The Herald Angels Sing ~", 110, "D5 G4:1.5 G4:.5 G4 B4 D5 D5:1.5 C5:.5 B4 A4 G4:2" },
		{ "We Wish You a Merry Christmas", 120, "D4 G4 G4:.5 A4:.5 G4:.5 F#4:.5 E4:1 E4 E4 A4 A4:.5 B4:.5 A4:.5 G4:.5 F#4:1 D4 D4 B4 B4:.5 C5:.5 B4:.5 A4:.5 G4:1 E4 D4:.5 D4:.5 E4 A4 F#4 G4:2" },
		{ "Away in a Manger ~", 90, "D4:1 G4:1.5 G4:.5 G4:1 A4:1 B4:1.5 B4:.5 B4:1 A4:1 G4:1.5 G4:.5 G4:1 D5:3" },
		{ "The First Noel ~", 100, "E4:.5 D4:.5 C4:1 D4:1 E4:1 F4:1 G4:3 A4:.5 B4:.5 C5:1.5 B4:.5 A4:1 G4:1 F4:1 E4:3" },
		{ "God Rest Ye Merry Gentlemen ~", 100, "E4 E4 B4 B4 A4 G4 F#4 E4 D4 E4 F#4 G4 A4 B4:2 E4 E4 B4 B4 A4 G4 F#4 E4 D4 E4 F#4 G4 E4:3" },
		{ "O Christmas Tree (Tannenbaum) ~", 100, "C4:1 F4:.75 F4:.25 F4:2 G4:1 A4:.75 A4:.25 A4:2 A4:1 G4:.5 A4:.5 A#4:1 D5:1 G4:.75 A4:.25 F4:3" },
		{ "Carol of the Bells ~", 130, "G4:.5 F#4:.25 G4:.25 E4:.5 G4:.5 F#4:.25 G4:.25 E4:.5 G4:.5 F#4:.25 G4:.25 E4:.5 G4:.5 F#4:.25 G4:.25 E4:.5 B4:.5 A4:.25 B4:.25 G4:.5 B4:.5 A4:.25 B4:.25 G4:.5" },
		{ "Good King Wenceslas ~", 100, "C4:1 C4:1 C4:1 D4:1 C4:1.5 B3:.5 C4:1 D4:1 E4:1 C4:1 C4:1 D4:1 E4:1 F4:1 G4:2" },
		{ "Angels We Have Heard on High ~", 110, "G4:1 G4:.5 F4:.5 E4:.5 D4:.5 E4:.5 F4:.5 G4:2 G4:.5 A4:.5 B4:.5 C5:.5 D5:.5 E5:.5 F5:.5 G5:3 R:1" },
		{ "Ding Dong Merrily on High ~", 110, "G4:1 G4:.5 F4:.5 E4:.5 D4:.5 C4:1 B3:.5 C4:.5 D4:1 E4:1 G4:2" },
		{ "O Little Town of Bethlehem ~", 90, "D4:1 G4:1.5 G4:.5 G4:1 B4:1 A4:1.5 G4:.5 F#4:1 D4:2" },
		{ "It Came Upon the Midnight Clear ~", 90, "D4:1 G4:1.5 G4:.5 G4:1 B4:1.5 B4:.5 A4:1 G4:1 E4:2" },
		{ "The Holly and the Ivy ~", 100, "D4:1 D4:1 G4:1 G4:1 B4:1 B4:1 A4:2 G4:1 A4:1 B4:1 D5:1 B4:1 A4:1 G4:2" },
		{ "I Saw Three Ships ~", 130, "D4:.5 G4:1 G4:.5 G4:.5 A4:.5 B4:1 B4:.5 A4:.5 G4:1 D4:1" },
		{ "Coventry Carol ~", 80, "E4:1 E4:1 G4:1 A4:2 G4:1 F#4:1 E4:1 F#4:1 G4:2" },
	} },
	{ cat = "İlahi & Marşlar", songs = {
		{ "Amazing Grace", 80, "D4:1 G4:2 B4:.5 G4:.5 B4:2 A4:1 G4:2 E4:1 D4:2 D4:1 G4:2 B4:.5 G4:.5 B4:2 A4:1 D5:3 B4:1 D5:2 B4:.5 G4:.5 B4:2 A4:1 G4:2 E4:1 D4:2 D4:1 G4:2 B4:.5 G4:.5 B4:2 A4:1 G4:3" },
		{ "Battle Hymn of the Republic ~", 100, "G4:1 C5:1.5 C5:.5 C5:1 C5:1 C5:1.5 B4:.5 A4:1 G4:1 G4:1 E4:1.5 E4:.5 E4:1 G4:1 D4:2" },
		{ "When the Saints Go Marching In", 120, "C4:1 E4:1 F4:1 G4:3 C4:1 E4:1 F4:1 G4:3 C4:1 E4:1 F4:1 G4:2 E4:2 C4:2 E4:2 D4:3 E4:1 E4:1 D4:1 C4:2 C4:1 E4:1 G4:2 G4:1 F4:3" },
		{ "Yankee Doodle", 120, "C4:1 C4:1 D4:1 E4:1 C4:1 E4:1 D4:1 G3:1 C4:1 C4:1 D4:1 E4:1 C4:2 B3:2 C4:1 C4:1 D4:1 E4:1 F4:1 E4:1 D4:1 C4:1 B3:1 G3:1 A3:1 B3:1 C4:2 C4:2" },
		{ "God Save the King", 90, "C4:1 C4:1 D4:1 B3:1.5 C4:.5 D4:1 E4:1 E4:1 F4:1 E4:1.5 D4:.5 C4:1 D4:1 C4:1 B3:1 C4:3" },
		{ "Star-Spangled Banner ~", 90, "G4:.75 E4:.25 C4:1 E4:1 G4:1 C5:2 E5:.75 D5:.25 C5:1 E4:1 F#4:1 G4:2" },
		{ "Nearer My God to Thee ~", 80, "E4:1 E4:1 G4:1 G4:2 F4:1 F4:1 A4:1 A4:2 G4:1 E4:1 C5:2" },
		{ "Abide With Me ~", 70, "E4:1 G4:1 E4:1 C5:2 B4:1 A4:2 G4:1 A4:1 B4:1 C5:2" },
		{ "Holy, Holy, Holy ~", 80, "D4:1 D4:1 F#4:1 A4:2 G4:1 E4:1 E4:1 A4:3" },
		{ "Swing Low, Sweet Chariot ~", 80, "D4:1.5 F4:.5 G4:1 G4:2 F4:1 D4:1 E4:1 G4:3" },
		{ "Kumbaya ~", 80, "C4:1 F4:2 F4:1 F4:2 F4:1 G4:1 A4:1 G4:3" },
		{ "Go Tell It on the Mountain ~", 110, "C4:.5 D4:.5 E4:1 E4:1 G4:1 G4:1.5 E4:.5 D4:1 C4:2" },
		{ "Onward, Christian Soldiers ~", 110, "G4:1 G4:1 B4:1 B4:1 D5:1.5 B4:.5 A4:1 G4:2" },
		{ "Rock of Ages ~", 80, "E4:1 E4:1 G4:1 G4:2 A4:1 B4:1 C5:2 B4:1 A4:3" },
		{ "Down by the Riverside ~", 110, "C4:.5 E4:.5 G4:1 G4:1 G4:1.5 A4:.5 G4:1 E4:2" },
		{ "This Little Light of Mine ~", 110, "G4:1 G4:.5 G4:.5 B4:1 D5:1 D5:2 B4:1 G4:2" },
	} },
	{ cat = "Dünya Halk Şarkıları", songs = {
		{ "Greensleeves", 90, "E4:1 G4:2 A4:1 B4:1.5 C5:.5 B4:1 A4:2 F#4:1 D4:1.5 E4:.5 F#4:1 G4:2 E4:1 E4:1.5 D#4:.5 E4:1 F#4:2 D#4:1 B3:2" },
		{ "Scarborough Fair", 90, "D4:1 D4:1 A4:2 A4:1 E4:1 F4:1 E4:3 D4:1 A4:1 C5:1 A4:2 G4:1 F4:1 E4:3 D4:3" },
		{ "Auld Lang Syne", 90, "C4:1 F4:1.5 F4:.5 F4:1 A4:1 G4:1.5 F4:.5 G4:1 A4:1 F4:1.5 F4:.5 A4:1 C5:1 D5:3 D5:1 C5:1.5 A4:.5 A4:1 F4:1 G4:1.5 F4:.5 G4:1 A4:1 F4:1.5 D4:.5 D4:1 C4:1 F4:3" },
		{ "Danny Boy ~", 70, "G4:1 C5:2 C5:.5 D5:.5 E5:2 E5:1 D5:1 C5:1 D5:1 E5:2 C5:1 G4:3" },
		{ "Kalinka ~", 110, "E4:2 C4:.5 D4:.5 E4:1 E4:2 C4:.5 D4:.5 E4:1 F4:.5 G4:.5 A4:1 G4:1 F4:1 E4:3" },
		{ "Korobeiniki (Tetris A)", 140, "E5:1 B4:.5 C5:.5 D5:1 C5:.5 B4:.5 A4:1 A4:.5 C5:.5 E5:1 D5:.5 C5:.5 B4:1.5 C5:.5 D5:1 E5:1 C5:1 A4:1 A4:2 R:.5 D5:1.5 F5:.5 A5:1 G5:.5 F5:.5 E5:1.5 C5:.5 E5:1 D5:.5 C5:.5 B4:1 B4:.5 C5:.5 D5:1 E5:1 C5:1 A4:1 A4:2" },
		{ "Hava Nagila ~", 130, "A4:.5 A4:.5 A4:.5 A4:.5 A#4:.5 A4:.5 G4:.5 F4:.5 A4:.5 A4:.5 A4:.5 A4:.5 A#4:.5 A4:.5 G4:.5 F4:.5 E4:2" },
		{ "Sakura Sakura", 80, "A4:1 A4:1 B4:2 A4:1 A4:1 B4:2 A4:1 B4:1 C5:1 B4:1 A4:1 B4:.5 A4:.5 F4:2 E4:1 C4:1 E4:1 F4:1 E4:1 E4:.5 C4:.5 B3:2" },
		{ "Santa Lucia ~", 90, "D4:1 G4:2 G4:1 A4:2 A4:1 B4:2 G4:3" },
		{ "O Sole Mio ~", 80, "E4:1 G4:1 C5:2 B4:1 A4:1 G4:2 E4:1 G4:1 A4:2" },
		{ "Cielito Lindo ~", 110, "G4:.5 G4:.5 E4:1 G4:1 C5:2 B4:.5 A4:.5 G4:1 A4:2" },
		{ "La Cucaracha", 130, "C4:.5 C4:.5 C4:.5 F4:1 A4:1 C4:.5 C4:.5 C4:.5 F4:1 A4:1 F4:.5 F4:.5 E4:.5 E4:.5 D4:.5 D4:.5 C4:2" },
		{ "Loch Lomond ~", 80, "D4:1 F4:1 G4:1.5 A4:.5 G4:1 F4:1 D4:2" },
		{ "Waltzing Matilda ~", 110, "G4:1 G4:.75 G4:.25 G4:.5 A4:.5 B4:1 B4:.5 B4:.5 D5:1 D5:.5 B4:.5 A4:2" },
		{ "Bella Ciao", 130, "E4:.5 A4:.5 B4:.5 C5:.5 A4:2 E4:.5 A4:.5 B4:.5 C5:.5 A4:2 E4:.5 A4:.5 B4:.5 C5:1 B4:.5 A4:.5 C5:1 B4:.5 A4:.5 B4:.5 A4:.5 E5:2 R:1" },
		{ "Dark Eyes (Ochi Chyornye) ~", 120, "E4:1 A4:2 B4:.5 C5:.5 B4:1 A4:2 G#4:1 E4:2" },
		{ "Alouette ~", 120, "G4:1 G4:.5 G4:.5 A4:1 G4:1 E4:1 C4:1 E4:1 G4:2" },
		{ "Funiculì Funiculà ~", 130, "C5:.5 C5:.5 C5:.5 B4:.5 A4:1 G4:1 G4:.5 G4:.5 G4:.5 F4:.5 E4:2" },
		{ "Plaisir d'amour ~", 70, "G4:1 G4:1 G4:1 E4:1 C5:2 B4:1 A4:3" },
	} },
	{ cat = "Amerikan Folk & Western", songs = {
		{ "Oh! Susanna", 130, "C4:.5 D4:.5 E4:1 G4:1 G4:1.5 A4:.5 G4:1 E4:1 C4:1 D4:1 E4:1 E4:1 D4:1 C4:1 D4:3" },
		{ "Camptown Races", 130, "G4:1 G4:1 E4:1 G4:1 A4:1 G4:2 E4:1 C4:1 D4:1 E4:1 E4:1 D4:2 G4:1 G4:1 E4:1 G4:1 A4:1 G4:2 E4:1 D4:1 C4:1 C4:1 D4:1 E4:3" },
		{ "Home on the Range ~", 80, "C4:1 F4:2 F4:1 A4:2 G4:1 F4:2 E4:1 D4:3" },
		{ "The Yellow Rose of Texas ~", 110, "C4:.5 C4:.5 E4:1 G4:1 G4:1 E4:1 C4:1 D4:1 E4:2" },
		{ "Streets of Laredo ~", 80, "D4:1 D4:1 D4:1 G4:2 B4:1 A4:1 G4:1 E4:1 D4:3" },
		{ "Turkey in the Straw ~", 150, "C4:.5 C4:.5 C4:.5 D4:.5 E4:.5 G4:.5 E4:.5 C4:.5 D4:.5 D4:.5 D4:.5 E4:.5 D4:1 C4:1" },
		{ "Shenandoah ~", 80, "G4:1 C5:2 C5:1 D5:1 E5:1 D5:1 C5:3" },
		{ "She'll Be Coming Round the Mountain ~", 120, "C4:1 F4:.5 F4:.5 F4:.5 F4:.5 F4:.5 A4:1 A4:.5 A4:.5 C5:2" },
		{ "Down in the Valley ~", 90, "G4:1 B4:1 D5:1 B4:1 A4:1 G4:3" },
		{ "I've Been Working on the Railroad ~", 120, "C4:.5 F4:.5 F4:.5 F4:.5 G4:.5 A4:.5 A4:1 A4:.5 G4:.5 F4:1 G4:1" },
		{ "Old Folks at Home (Swanee River) ~", 80, "C4:.5 C4:.5 D4:1 E4:1 G4:1 G4:1 A4:1 G4:1 E4:1 C4:1" },
		{ "My Old Kentucky Home ~", 80, "G4:1 C5:2 B4:1 A4:1 G4:1 E4:2" },
		{ "Beautiful Dreamer ~", 80, "E4:1 G4:1 C5:2 B4:1 A4:1 G4:2" },
		{ "Dixie ~", 130, "C4:.5 E4:.5 G4:1 G4:.5 C5:.5 C5:1 A4:.5 A4:.5 A4:1 G4:2" },
		{ "Buffalo Gals ~", 130, "G4:1 G4:.5 A4:.5 B4:1 B4:.5 C5:.5 D5:2" },
		{ "Red River Valley ~", 80, "G4:1 B4:1 D5:1 D5:1 C5:1 B4:1 A4:2" },
		{ "Maple Leaf Rag ~", 120, "D#4:.5 E4:.5 G4:.5 A#4:.5 C#5:1 A#4:.5 G4:.5 D#4:.5 E4:.5 G4:.5 A#4:.5 C#5:1 A#4:1" },
		{ "The Entertainer ~", 100, "D4:.25 D#4:.25 E4:.25 C5:.5 E4:.25 C5:.5 E4:.25 C5:1 C5:.25 D5:.25 D#5:.25 E5:.25 C5:.25 D5:.25 E5:.5 B4:.25 D5:.5 C5:1" },
	} },
	{ cat = "Klasik & Barok", songs = {
		{ "Neşeye Övgü (Beethoven)", 110, "E4 E4 F4 G4 G4 F4 E4 D4 C4 C4 D4 E4 E4:1.5 D4:.5 D4:2 E4 E4 F4 G4 G4 F4 E4 D4 C4 C4 D4 E4 D4:1.5 C4:.5 C4:2 D4 D4 E4 C4 D4 E4:.5 F4:.5 E4 C4 D4 E4:.5 F4:.5 E4 D4 C4 D4 G3:2 E4 E4 F4 G4 G4 F4 E4 D4 C4 C4 D4 E4 D4:1.5 C4:.5 C4:2" },
		{ "Für Elise", 100, "E5:.5 D#5:.5 E5:.5 D#5:.5 E5:.5 B4:.5 D5:.5 C5:.5 A4:1.5 R:.5 C4:.5 E4:.5 A4:.5 B4:1.5 R:.5 E4:.5 G#4:.5 B4:.5 C5:1.5 R:.5 E4:.5 E5:.5 D#5:.5 E5:.5 D#5:.5 E5:.5 B4:.5 D5:.5 C5:.5 A4:1.5 R:.5 C4:.5 E4:.5 A4:.5 B4:1.5 R:.5 E4:.5 C5:.5 B4:.5 A4:2" },
		{ "5. Senfoni (Beethoven)", 108, "G4:.5 G4:.5 G4:.5 D#4:3 R:.5 F4:.5 F4:.5 F4:.5 D4:3 R:1 G4:.5 G4:.5 G4:.5 D#4:3" },
		{ "Ay Işığı Sonatı (arpej)", 56, "G#3:.333 C#4:.333 E4:.333 G#3:.333 C#4:.333 E4:.333 G#3:.333 C#4:.333 E4:.333 G#3:.333 C#4:.333 E4:.333 G#3:.333 C#4:.333 E4:.333 G#3:.333 C#4:.333 E4:.333 G#3:.333 C#4:.333 E4:.333 G#3:.333 C#4:.333 E4:.333 A3:.333 C#4:.333 E4:.333 A3:.333 C#4:.333 E4:.333 A3:.333 D4:.333 F#4:.333 A3:.333 D4:.333 F#4:.333" },
		{ "Minuet in G", 120, "D5:1 G4:.5 A4:.5 B4:.5 C5:.5 D5:1 G4:1 G4:1 E5:1 C5:.5 D5:.5 E5:.5 F#5:.5 G5:1 G4:1 G4:1 C5:1 D5:.5 C5:.5 B4:.5 A4:.5 B4:1 C5:.5 B4:.5 A4:.5 G4:.5 F#4:1 G4:.5 A4:.5 B4:.5 G4:.5 B4:2" },
		{ "Türk Marşı (Mozart)", 130, "B4:.25 A4:.25 G#4:.25 A4:.25 C5:1 D5:.25 C5:.25 B4:.25 C5:.25 E5:1 F5:.25 E5:.25 D#5:.25 E5:.25 B5:.25 A5:.25 G#5:.25 A5:.25 B5:.25 A5:.25 G#5:.25 A5:.25 C6:1 A5:.5 C6:.5 B5:.5 A5:.5 G#5:.5 A5:.5 E5:2" },
		{ "Eine Kleine Nachtmusik", 120, "G4:1 R:.5 D4:.5 G4:1 R:.5 D4:.5 G4:.5 D4:.5 G4:.5 B4:.5 D5:2 C5:1 R:.5 A4:.5 C5:1 R:.5 A4:.5 C5:.5 A4:.5 F#4:.5 A4:.5 D4:2" },
		{ "Sürpriz Senfoni (Haydn)", 100, "C4:.5 C4:.5 E4:.5 E4:.5 G4:.5 G4:.5 E4:1 F4:.5 F4:.5 D4:.5 D4:.5 B3:.5 B3:.5 G3:1 C4:.5 C4:.5 E4:.5 E4:.5 G4:.5 G4:.5 E4:1 F4:.5 F4:.5 D4:.5 D4:.5 G4:1.5 C4:1" },
		{ "40. Senfoni (Mozart) ~", 120, "D#5:1 D5:1 D5:2 D#5:1 D5:1 D5:2 D#5:1 D5:1 D5:1 A#4:1 A#4:2" },
		{ "Pachelbel Canon", 70, "F#5:2 E5:2 D5:2 C#5:2 B4:2 A4:2 B4:2 C#5:2 D5:1 F#5:1 A5:1 G5:1 F#5:1 D5:1 F#5:1 E5:1 D5:1 B4:1 D5:1 A5:1 G5:1 B5:1 A5:1 G5:1" },
		{ "Do Majör Prelüd (Bach)", 66, "C4:.25 E4:.25 G4:.25 C5:.25 E5:.25 G4:.25 C5:.25 E5:.25 C4:.25 E4:.25 G4:.25 C5:.25 E5:.25 G4:.25 C5:.25 E5:.25 C4:.25 D4:.25 A4:.25 D5:.25 F5:.25 A4:.25 D5:.25 F5:.25 C4:.25 D4:.25 A4:.25 D5:.25 F5:.25 A4:.25 D5:.25 F5:.25 B3:.25 D4:.25 G4:.25 D5:.25 F5:.25 G4:.25 D5:.25 F5:.25 B3:.25 D4:.25 G4:.25 D5:.25 F5:.25 G4:.25 D5:.25 F5:.25 C4:.25 E4:.25 G4:.25 C5:.25 E5:.25 G4:.25 C5:.25 E5:.25 C4:.25 E4:.25 G4:.25 C5:.25 E5:.25 G4:.25 C5:.25 E5:.25 C4:.25 E4:.25 A4:.25 E5:.25 A5:.25 A4:.25 E5:.25 A5:.25 C4:.25 D4:.25 F#4:.25 A4:.25 D5:.25 F#4:.25 A4:.25 D5:.25 B3:.25 D4:.25 G4:.25 D5:.25 G5:.25 G4:.25 D5:.25 G5:.25 B3:.25 C4:.25 E4:.25 G4:.25 C5:.25 E4:.25 G4:.25 C5:.25" },
		{ "Toccata ve Füg (giriş)", 80, "A5:.25 G5:.25 A5:2 R:.5 G5:.25 F5:.25 E5:.25 D5:.25 C#5:.5 D5:2 R:1" },
		{ "Invention No.1 (Bach) ~", 90, "C4:.25 D4:.25 E4:.25 F4:.25 D4:.25 E4:.25 C4:.5 G4:.5 C5:.5 B4:.25 A4:.25 B4:.25 C5:.25 G4:1" },
		{ "Jesu, Joy of Man's Desiring ~", 70, "G4:.333 A4:.333 B4:.333 D5:2 C5:.333 B4:.333 A4:.333 B4:2 G4:.333 A4:.333 B4:.333 D5:1 E5:.5 D5:.5 C5:.333 B4:.333 A4:.333 B4:2" },
		{ "Halleluya Korosu (Handel) ~", 110, "D5:1 D5:1 D5:2 D5:.5 E5:.5 F#5:1 F#5:1 D5:2" },
		{ "Hava (G Teli, Bach) ~", 60, "F#4:2 A4:1 D5:2 C#5:1 B4:1 A4:1 G4:1 F#4:3" },
		{ "Badinerie (Bach) ~", 140, "B4:.5 D5:.5 F#5:.5 B5:.5 A#5:.5 F#5:.5 B4:.5 A#4:.5 B4:2" },
		{ "Trompet Marşı (Clarke) ~", 110, "D5:1 G4:.5 D5:.5 G5:2 F#5:.5 E5:.5 D5:1 C5:1 B4:2" },
		{ "Bahar (Vivaldi) ~", 120, "E4:.5 G#4:.5 G#4:1 G#4:.5 F#4:.25 E4:.25 B4:.5 E5:2" },
		{ "Lacrimosa (Mozart) ~", 60, "D4:1.5 F4:.5 A4:1 F4:1 D4:1.5 E4:.5 F4:1 D4:1 C#4:3" },
	} },
	{ cat = "Romantik & İzlenimci", songs = {
		{ "Nocturne Op.9 No.2 (Chopin)", 60, "G4:1 A#4:.25 G4:.25 D5:1.5 D5:.5 C5:.5 A#4:.5 G4:.5 F4:.5 G4:.5 A#4:1 G4:.25 F4:.25 G4:1 R:.5 G4:.5 A#4:.5 D5:.5 C5:1.5" },
		{ "Minute Waltz (Chopin) ~", 160, "D5:.5 C#5:.5 G5:1 F5:.5 E5:.5 D5:.5 C5:.5 A#4:1 A4:1 G4:.5 A4:.5 A#4:.5 A4:1" },
		{ "Cenaze Marşı (Chopin)", 52, "A#3:1.5 A#3:.5 A#3:1 G#3:2 B3:1.5 A#3:.5 A#3:1 A#3:2 A#3:1.5 A#3:.5 A#3:1 C#4:1.5 B3:.5 A#3:3" },
		{ "Liebestraum No.3 (Liszt) ~", 60, "C#5:1 E5:1 C#5:1 B4:1 G#4:2 E4:1 G#4:1 B4:2" },
		{ "Ave Maria (Schubert) ~", 60, "D4:1 E4:1 F4:2 G4:1 A4:1 B4:2 C5:3" },
		{ "Träumerei (Schumann)", 56, "C5:1 F5:1.5 E5:.5 D5:1 C5:1 A#4:1.5 A4:.5 G4:1 F4:1" },
		{ "Macar Dansı No.5 (Brahms) ~", 140, "G4:1 G4:.5 A4:.5 B4:1 B4:.5 C5:.5 D5:2 D5:1 C5:1 B4:1 A4:2" },
		{ "Düğün Marşı (Mendelssohn)", 110, "C4:1.5 C4:.5 C4:1 F4:1 A4:1 G4:1.5 G4:.5 F4:1 C4:3" },
		{ "Sabah Havası (Grieg) ~", 90, "E5:1 D5:1 B4:1 A4:1 B4:1 D5:1 E5:1 D5:1 B4:1 A4:1 B4:1 D5:1" },
		{ "Dağ Kralının Salonunda (Grieg)", 140, "B3:.5 C#4:.5 D4:.5 E4:.5 F#4:.5 D4:.5 F#4:1 F4:.5 C#4:.5 F4:1 E4:.5 C4:.5 E4:1 B3:.5 C#4:.5 D4:.5 E4:.5 F#4:.5 D4:.5 F#4:.5 B4:.5 A4:.5 F#4:.5 D4:.5 F#4:.5 A4:2" },
		{ "Largo (Yeni Dünya, Dvořák) ~", 56, "D#4:1.5 D#4:.5 F#4:2 D#4:1.5 D#4:.5 F#4:1 D#4:1 B3:3" },
		{ "Clair de Lune (Debussy) ~", 60, "C#5:1 E5:1 F#5:1 G#5:1.5 F#5:.5 E5:1 C#5:2" },
		{ "Gymnopédie No.1 (Satie)", 66, "F#4:3 A4:3 C#5:3 B4:3 F#4:3 G4:3 B4:3 A4:3" },
		{ "Kuğu (Saint-Saëns) ~", 60, "D4:1 G4:2 F#4:.5 G4:.5 A4:2 B4:2" },
		{ "Do# Minör Prelüd (Rachmaninoff) ~", 60, "C#4:1 G#3:1 C#4:1 R:1 C#4:1 G#3:1 C#4:1 R:1 C#4:1 G#3:1 C#4:1 R:1" },
		{ "Prelüd Op.28 No.7 (Chopin) ~", 80, "E5:1.5 F#5:.5 E5:1 C#5:1 A4:1.5 A4:.5 B4:1 G#4:1" },
		{ "Serenad - Ständchen (Schubert) ~", 70, "A4:1 B4:1 C5:1 D5:1.5 C5:.5 B4:1 A4:3" },
		{ "Brahms Valsi Op.39 No.15 ~", 100, "C5:1 E5:2 D5:1 C5:1 B4:2 A4:1 G4:3" },
	} },
	{ cat = "Opera & Bale", songs = {
		{ "Habanera (Carmen) ~", 100, "D5:1.5 C#5:.5 D5:.5 C#5:.5 A4:.5 E4:.5 F4:.5 D4:.5 E4:.5 F4:.5 A4:1 R:1" },
		{ "Toreador Marşı (Carmen) ~", 120, "D5:1 B4:.5 B4:.5 B4:1 G#4:.5 A4:.5 B4:1 D5:1 E5:3" },
		{ "La donna è mobile ~", 130, "B4:.5 D5:.5 F#5:1.5 F#5:.5 E5:.5 D5:.5 D5:1 B4:.5 A4:.5 G4:1 R:.5" },
		{ "Nessun dorma ~", 70, "E4:1 A4:1 B4:2 C#5:1 D5:.5 C#5:.5 B4:2 R:1 A4:1 D5:1 E5:3" },
		{ "O mio babbino caro ~", 70, "F4:.5 G4:.5 A4:1 A4:1 G4:.5 F4:.5 E4:2 D4:.5 E4:.5 F4:1 R:1" },
		{ "Va, pensiero (Verdi) ~", 70, "C4:1.5 C4:.5 F4:1 F4:1 G4:1.5 A4:.5 A#4:1 A4:2" },
		{ "Libiamo (Brindisi) ~", 140, "G4:.5 A4:.5 B4:1 B4:.5 D5:.5 D5:1 C5:.5 B4:.5 A4:2" },
		{ "Şeker Perisi Dansı (Çaykovski)", 110, "G5:.5 R:.5 G5:.5 R:.5 F#5:.25 R:.25 E5:.5 D5:.5 R:.5 D5:.5 C5:.25 D5:.25 E5:.5 D5:1" },
		{ "Çiçek Valsi (Fındıkkıran) ~", 120, "G4:1 B4:1 D5:2 C5:1 B4:1 A4:2 G4:3" },
		{ "Kuğu Gölü Teması ~", 80, "B4:2 E5:1 G5:1 F#5:2 E5:1 B4:1 A4:2" },
		{ "Gelin Korosu (Wagner) ~", 90, "G4:1 C5:2 C5:1 C5:1 D5:1 E5:3" },
		{ "Valkyrie'nin Dörtnalı (Wagner) ~", 150, "B4:.5 B4:.25 B4:.25 B4:.5 G4:.5 B4:.5 B4:.25 B4:.25 B4:.5 G4:.5 B4:1 D5:1 B4:2" },
		{ "Wilhelm Tell Uvertürü Finali", 150, "C5:.5 C5:.25 C5:.25 C5:.5 C5:.25 C5:.25 C5:.5 G4:.5 C5:.5 C5:.25 C5:.25 C5:.5 C5:.25 C5:.25 C5:.5 E5:.5 G5:.5 G5:.25 G5:.25 G5:.5 G5:.25 G5:.25 G5:.5 E5:.5" },
		{ "Figaro (Largo al factotum) ~", 140, "C5:1 G4:.5 G4:.5 C5:1 R:.5 E5:.5 D5:.5 C5:.5 B4:.5 A4:.5 G4:2" },
	} },
	{ cat = "Dans, Vals & Marş", songs = {
		{ "Mavi Tuna Valsi (Strauss) ~", 130, "D4:1 F#4:1 A4:2 A4:1 A4:1 R:1 D4:1 F#4:1 A4:1 F#4:1 A4:2" },
		{ "Can-Can (Offenbach)", 140, "C4:.5 C4:.5 C4:1 G4:.5 G4:.5 G4:1 C4:.5 C4:.5 C4:1 G4:1 R:1" },
		{ "Paten Valsi (Waldteufel) ~", 100, "E4:1 G4:1 C5:2 B4:1 A4:1 G4:3" },
		{ "Uyuyan Güzel Valsi (Çaykovski) ~", 110, "E5:1 D5:1 C5:2 B4:1 C5:1 D5:3" },
		{ "Neşeli Dul Valsi (Lehár) ~", 100, "D4:1 F#4:1 A4:2 G4:1 F#4:1 E4:3" },
		{ "Farandole (Bizet) ~", 120, "E4:.5 E4:.5 E4:.5 F4:.5 G4:.5 G4:.5 G4:1 F4:.5 E4:.5 D4:1" },
		{ "Tarantella Napoletana ~", 150, "A4:.5 A4:.5 E5:.5 E5:.5 D5:.5 C5:.5 B4:1 A4:.5 A4:.5 E5:.5 E5:.5 D5:.5 C5:.5 B4:1" },
		{ "Venedik Karnavalı ~", 130, "C5:1 B4:.5 A4:.5 G4:1 G4:1 A4:.5 B4:.5 C5:2" },
		{ "Gladyatörlerin Girişi (Fučík)", 130, "C4:.5 D4:.5 E4:1 R:.5 E4:.5 F4:.5 G4:1 C5:2" },
		{ "Radetzky Marşı ~", 120, "C4:.5 C4:.5 G4:1 C5:.5 C5:.5 G4:1 E4:.5 E4:.5 C4:1" },
		{ "Stars and Stripes Forever ~", 120, "C4:.5 E4:.5 G4:1 C5:1 G4:1 E4:1 C4:2" },
		{ "Pomp and Circumstance No.1 ~", 80, "G4:2 G4:1 B4:1 C5:1.5 B4:.5 A4:2 G4:3" },
		{ "Sailor's Hornpipe", 130, "D4:.5 G4:.5 G4:.5 G4:.5 A4:.5 B4:.5 B4:1 C5:.5 B4:.5 A4:.5 G4:.5 F#4:1 D4:1" },
		{ "Irish Washerwoman ~", 150, "D5:.5 B4:.5 G4:.5 B4:.5 D5:.5 B4:.5 G4:.5 B4:.5 D5:.5 E5:.5 D5:.5 C5:.5 B4:1" },
		{ "Ritual Ateş Dansı (Falla) ~", 140, "E4:.5 F4:.5 E4:.5 D4:.5 E4:1 R:.5 E4:.5 F4:.5 G4:.5 F4:.5 E4:1" },
	} },
	{ cat = "Türk Halk & Mehter", songs = {
		{ "Üsküdar'a Gider İken ~", 100, "E4:1 F4:.5 G4:.5 F4:.5 E4:.5 D4:1 E4:1 F4:1 G4:1 A4:1 G4:2 F4:1 E4:1 D4:2" },
		{ "Sarı Gelin ~", 80, "A4:1 B4:1 C5:2 B4:1 A4:1 G#4:2 A4:1 B4:1 C5:1 D5:2 C5:1 B4:3" },
		{ "Çanakkale İçinde ~", 90, "A4:1 A4:.5 B4:.5 C5:1 B4:1 A4:1 G#4:1 A4:2" },
		{ "Yemen Türküsü ~", 80, "A4:1 B4:1 C5:2 C5:1 D5:1 E5:2 D5:1 C5:1 B4:1 A4:3" },
		{ "Ceddin Deden (Mehter) ~", 120, "D4:1 D4:.5 E4:.5 F4:1 E4:1 D4:1 C4:1 D4:2" },
		{ "Hey Onbeşli ~", 110, "E4:1 G4:1 A4:2 G4:1 E4:1 D4:2" },
		{ "Dere Geliyor Dere ~", 110, "G4:.5 G4:.5 G4:1 A4:1 G4:1 F#4:.5 G4:.5 A4:2" },
		{ "Evlerinin Önü Mersin ~", 90, "A4:1 C5:1 B4:1 A4:1 G#4:1 A4:3" },
		{ "Kütahya'nın Pınarları ~", 90, "E4:1 A4:1 B4:1 C5:2 B4:1 A4:3" },
		{ "Erzurum Dağları ~", 80, "A4:1 B4:1 C5:2 D5:1 C5:1 B4:2 A4:3" },
	} },
	{ cat = "Alıştırma & Gamlar", songs = {
		{ "Do Majör Gam (2 oktav)", 120, "C4 D4 E4 F4 G4 A4 B4 C5 D5 E5 F5 G5 A5 B5 C6 B5 A5 G5 F5 E5 D5 C5 B4 A4 G4 F4 E4 D4 C4:2" },
		{ "Sol Majör Gam", 120, "G3 A3 B3 C4 D4 E4 F#4 G4 A4 B4 C5 D5 E5 F#5 G5 F#5 E5 D5 C5 B4 A4 G4 F#4 E4 D4 C4 B3 A3 G3:2" },
		{ "La Minör Gam (doğal)", 120, "A3 B3 C4 D4 E4 F4 G4 A4 B4 C5 D5 E5 F5 G5 A5 G5 F5 E5 D5 C5 B4 A4 G4 F4 E4 D4 C4 B3 A3:2" },
		{ "La Minör Gam (armonik)", 120, "A3 B3 C4 D4 E4 F4 G#4 A4 G#4 F4 E4 D4 C4 B3 A3:2" },
		{ "Kromatik Gam", 140, "C4:.5 C#4:.5 D4:.5 D#4:.5 E4:.5 F4:.5 F#4:.5 G4:.5 G#4:.5 A4:.5 A#4:.5 B4:.5 C5:1 B4:.5 A#4:.5 A4:.5 G#4:.5 G4:.5 F#4:.5 F4:.5 E4:.5 D#4:.5 D4:.5 C#4:.5 C4:1" },
		{ "Do Majör Arpej", 120, "C4:.5 E4:.5 G4:.5 C5:.5 E5:.5 G5:.5 C6:1 G5:.5 E5:.5 C5:.5 G4:.5 E4:.5 C4:2" },
		{ "Pentatonik Gam", 120, "C4 D4 E4 G4 A4 C5 A4 G4 E4 D4 C4:2" },
		{ "Blues Gamı", 110, "C4 D#4 F4 F#4 G4 A#4 C5 A#4 G4 F#4 F4 D#4 C4:2" },
		{ "Tam Ton Gamı", 120, "C4 D4 E4 F#4 G#4 A#4 C5 A#4 G#4 F#4 E4 D4 C4:2" },
		{ "Oktav Sıçramaları", 120, "C3 C4 D3 D4 E3 E4 F3 F4 G3 G4 A3 A4 B3 B4 C4 C5:2" },
		{ "Hız Testi (tekrar notası)", 200, "C4:.25 C4:.25 C4:.25 C4:.25 D4:.25 D4:.25 D4:.25 D4:.25 E4:.25 E4:.25 E4:.25 E4:.25 F4:.25 F4:.25 F4:.25 F4:.25 G4:1" },
		{ "Tüm Klavye Taraması (C2→C7)", 220, "C2:.25 D2:.25 E2:.25 F2:.25 G2:.25 A2:.25 B2:.25 C3:.25 D3:.25 E3:.25 F3:.25 G3:.25 A3:.25 B3:.25 C4:.25 D4:.25 E4:.25 F4:.25 G4:.25 A4:.25 B4:.25 C5:.25 D5:.25 E5:.25 F5:.25 G5:.25 A5:.25 B5:.25 C6:.25 D6:.25 E6:.25 F6:.25 G6:.25 A6:.25 B6:.25 C7:1" },
	} },
}

-- ad -> {cat, bpm, notes, name}
local SONGIDX = {}
local TOTALSONGS = 0
for _, c in ipairs(SONGLIB) do
	for _, s in ipairs(c.songs) do
		SONGIDX[s[1]] = { cat = c.cat, bpm = s[2], notes = s[3], name = s[1] }
		TOTALSONGS = TOTALSONGS + 1
	end
end
local function libCat(name)
	for _, c in ipairs(SONGLIB) do if c.cat == name then return c end end
	return SONGLIB[1]
end
local function libCatIndex(name)
	for i, c in ipairs(SONGLIB) do if c.cat == name then return i end end
	return 1
end
local songPick, songPlay, songStop -- piano bolumunde atanir
local nowPlaying = nil -- su an calan parca adi (piano bolumu gunceller)

------------------------------------------------------------------ ROW BUILDERS
local listening = nil
local function fmt(v)
	if type(v) ~= "number" then return tostring(v) end
	return tostring(math.floor(v * 100 + 0.5) / 100)
end

local function baseRow(d)
	local row = new("Frame", { Parent = content, Size = UDim2.new(1, -2, 0, 44), BorderSizePixel = 0, BackgroundTransparency = 0.3 })
	bind(row, "BackgroundColor3", "bg2")
	corner(row, 8)
	return row
end
local function nameLabel(row, text)
	local l = new("TextLabel", { Parent = row, BackgroundTransparency = 1, Position = UDim2.fromOffset(12, 0), Size = UDim2.new(0.6, 0, 1, 0),
		Font = Enum.Font.GothamMedium, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = true, Text = text })
	bind(l, "TextColor3", "text")
	return l
end

local function rowToggle(d, row)
	nameLabel(row, d.name)
	local sw = new("TextButton", { Parent = row, Text = "", AutoButtonColor = false, AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0.5, 0), Size = UDim2.fromOffset(46, 24), BorderSizePixel = 0 })
	corner(sw, 12)
	local knob = new("Frame", { Parent = sw, Size = UDim2.fromOffset(18, 18), Position = UDim2.fromOffset(3, 3), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0 })
	corner(knob, 9)
	d._ref = function()
		local on = d.value == true
		TweenService:Create(sw, TweenInfo.new(0.15), { BackgroundColor3 = on and Theme.acc or Theme.line }):Play()
		TweenService:Create(knob, TweenInfo.new(0.15), { Position = on and UDim2.fromOffset(25, 3) or UDim2.fromOffset(3, 3) }):Play()
	end
	sw.Activated:Connect(function() Hub.set(d.id, not d.value) end)
	d._ref()
end

local function rowSlider(d, row)
	row.Size = UDim2.new(1, -2, 0, 60)
	local nl = nameLabel(row, d.name)
	nl.Size = UDim2.new(0.6, 0, 0, 30)
	local val = new("TextLabel", { Parent = row, BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 6),
		Size = UDim2.fromOffset(90, 22), Font = Enum.Font.GothamBold, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Right })
	bind(val, "TextColor3", "acc")
	local hit = new("TextButton", { Parent = row, Text = "", BackgroundTransparency = 1, Position = UDim2.new(0, 12, 0, 30), Size = UDim2.new(1, -24, 0, 26), AutoButtonColor = false })
	local bar = new("Frame", { Parent = hit, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 0, 0.5, 0), Size = UDim2.new(1, 0, 0, 8), BorderSizePixel = 0 })
	bind(bar, "BackgroundColor3", "line")
	corner(bar, 4)
	local fill = new("Frame", { Parent = bar, Size = UDim2.fromScale(0, 1), BorderSizePixel = 0 })
	bind(fill, "BackgroundColor3", "acc")
	corner(fill, 4)
	local knob = new("Frame", { Parent = fill, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(1, 0.5), Size = UDim2.fromOffset(16, 16),
		BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0 })
	corner(knob, 8)
	d._ref = function()
		fill.Size = UDim2.fromScale((d.value - d.min) / (d.max - d.min), 1)
		val.Text = fmt(d.value)
	end
	local function upd(pos)
		local rel = math.clamp((pos.X - bar.AbsolutePosition.X) / math.max(1, bar.AbsoluteSize.X), 0, 1)
		local v = d.min + (d.max - d.min) * rel
		v = math.floor(v / d.step + 0.5) * d.step
		Hub.set(d.id, tonumber(string.format("%.4f", v)))
	end
	hit.InputBegan:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
			dragFn = upd
			content.ScrollingEnabled = false
			upd(Vector2.new(i.Position.X, i.Position.Y))
		end
	end)
	d._ref()
end

local function rowButton(d, row)
	row.BackgroundTransparency = 0.1
	bind(row, "BackgroundColor3", "acc")
	local b = new("TextButton", { Parent = row, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Font = Enum.Font.GothamBold,
		TextSize = 14, TextColor3 = Color3.new(1, 1, 1), Text = d.name })
	b.Activated:Connect(function()
		if d.onClick then
			local ok, e = pcall(d.onClick)
			if not ok then warn("[Hub] " .. d.id .. ": " .. tostring(e)) end
		end
	end)
end

local function rowDrop(d, row)
	nameLabel(row, d.name)
	local b = new("TextButton", { Parent = row, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.new(0.38, 0, 0, 28),
		Font = Enum.Font.GothamBold, TextSize = 13, BorderSizePixel = 0, TextColor3 = Color3.new(1, 1, 1), TextTruncate = Enum.TextTruncate.AtEnd })
	bind(b, "BackgroundColor3", "line")
	corner(b, 8)
	d._ref = function() b.Text = "< " .. tostring(d.value) .. " >" end
	b.Activated:Connect(function()
		local idx = table.find(d.options, d.value) or 0
		Hub.set(d.id, d.options[idx % #d.options + 1])
	end)
	d._ref()
end

local function rowKey(d, row)
	nameLabel(row, d.name)
	local b = new("TextButton", { Parent = row, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.new(0.3, 0, 0, 28),
		Font = Enum.Font.GothamBold, TextSize = 13, BorderSizePixel = 0, TextColor3 = Color3.new(1, 1, 1) })
	bind(b, "BackgroundColor3", "line")
	corner(b, 8)
	d._ref = function() b.Text = (listening == d) and "..." or tostring(d.value) end
	b.Activated:Connect(function()
		listening = d
		d._ref()
		Hub.notify("Bir tusa bas (Esc = temizle)")
	end)
	d._ref()
end

local function rowText(d, row)
	nameLabel(row, d.name).Size = UDim2.new(0.34, 0, 1, 0)
	local tb = new("TextBox", { Parent = row, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.new(0.6, 0, 0, 30),
		Font = Enum.Font.Gotham, TextSize = 13, ClearTextOnFocus = false, BorderSizePixel = 0, Text = tostring(d.value),
		PlaceholderText = d.placeholder or "", TextTruncate = Enum.TextTruncate.AtEnd })
	bind(tb, "BackgroundColor3", "line")
	bind(tb, "TextColor3", "text")
	bind(tb, "PlaceholderColor3", "sub")
	corner(tb, 8)
	tb.FocusLost:Connect(function() Hub.set(d.id, tb.Text) end)
	d._ref = function() tb.Text = tostring(d.value) end
end

local function rowSongs(d, row)
	row.Size = UDim2.new(1, -2, 0, 268)
	local catBtn = new("TextButton", { Parent = row, Position = UDim2.fromOffset(8, 6), Size = UDim2.new(1, -16, 0, 30), Font = Enum.Font.GothamBold,
		TextSize = 13, BorderSizePixel = 0, TextColor3 = Color3.new(1, 1, 1), TextTruncate = Enum.TextTruncate.AtEnd })
	bind(catBtn, "BackgroundColor3", "acc")
	corner(catBtn, 8)
	local list = new("ScrollingFrame", { Parent = row, Position = UDim2.fromOffset(8, 42), Size = UDim2.new(1, -16, 1, -50), BackgroundTransparency = 1,
		BorderSizePixel = 0, ScrollBarThickness = 4, CanvasSize = UDim2.new(0, 0, 0, 0), AutomaticCanvasSize = Enum.AutomaticSize.Y })
	new("UIListLayout", { Parent = list, Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder })
	local items = {}
	local builtCat = nil
	local PLAYGREEN = Color3.fromRGB(40, 170, 90)
	local function mark()
		for nm, it in pairs(items) do
			local isNow = (nm == nowPlaying)
			it.name.Text = (isNow and "  >> " or "  ") .. it.i .. ". " .. nm
			it.name.BackgroundColor3 = isNow and PLAYGREEN or ((nm == S.pn_song) and Theme.acc or Theme.line)
		end
	end
	local function fill()
		for _, c in ipairs(list:GetChildren()) do
			if c:IsA("Frame") then c:Destroy() end
		end
		items = {}
		local cat = libCat(S.pn_cat)
		builtCat = cat.cat
		catBtn.Text = "< " .. cat.cat .. "  (" .. #cat.songs .. ") >"
		for i, sg in ipairs(cat.songs) do
			local nm = sg[1]
			local line = new("Frame", { Parent = list, LayoutOrder = i, Size = UDim2.new(1, -6, 0, 32), BackgroundTransparency = 1 })
			local nameB = new("TextButton", { Parent = line, Size = UDim2.new(1, -92, 1, 0), Font = Enum.Font.Gotham, TextSize = 13,
				TextXAlignment = Enum.TextXAlignment.Left, BorderSizePixel = 0, AutoButtonColor = false, TextColor3 = Color3.new(1, 1, 1),
				TextTruncate = Enum.TextTruncate.AtEnd, Text = "" })
			corner(nameB, 6)
			local playB = new("TextButton", { Parent = line, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -46, 0, 0), Size = UDim2.fromOffset(42, 32),
				Font = Enum.Font.GothamBold, TextSize = 12, BorderSizePixel = 0, BackgroundColor3 = PLAYGREEN, TextColor3 = Color3.new(1, 1, 1), Text = "ÇAL" })
			corner(playB, 6)
			local stopB = new("TextButton", { Parent = line, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 0), Size = UDim2.fromOffset(42, 32),
				Font = Enum.Font.GothamBold, TextSize = 12, BorderSizePixel = 0, BackgroundColor3 = Color3.fromRGB(200, 40, 50), TextColor3 = Color3.new(1, 1, 1), Text = "DUR" })
			corner(stopB, 6)
			nameB.Activated:Connect(function() songPick(nm) end)
			playB.Activated:Connect(function() songPlay(nm) end)
			stopB.Activated:Connect(function() songStop() end)
			items[nm] = { name = nameB, i = i }
		end
		mark()
	end
	catBtn.Activated:Connect(function()
		local nxt = SONGLIB[libCatIndex(S.pn_cat) % #SONGLIB + 1]
		Hub.set("pn_cat", nxt.cat, true)
		fill()
	end)
	-- kategori ayniysa listeyi yeniden kurma (kaydirma konumu bozulmasin), sadece renkleri/isaretleri guncelle
	d._ref = function()
		if builtCat ~= S.pn_cat then fill() else mark() end
	end
	fill()
end

local builders = { songlist = rowSongs, toggle = rowToggle, slider = rowSlider, button = rowButton, dropdown = rowDrop, key = rowKey, text = rowText }

local curCat, curFilter = nil, ""
local catButtons = {}
local function render()
	for _, c in ipairs(content:GetChildren()) do
		if c:IsA("GuiObject") then c:Destroy() end
	end
	for _, d in ipairs(Hub.Order) do d._ref = nil end
	local order = 0
	for _, d in ipairs(Hub.Order) do
		local show
		if curFilter ~= "" then
			show = string.find(d.name:lower(), curFilter, 1, true) ~= nil
		else
			show = d.cat == curCat
		end
		if show and d.kind ~= "hidden" then
			local row = baseRow(d)
			row.LayoutOrder = order
			order = order + 1
			builders[d.kind](d, row)
		end
	end
	if curFilter ~= "" then
		local n = 0
		for _, c in ipairs(SONGLIB) do
			for _, sg in ipairs(c.songs) do
				if n < 30 and string.find(sg[1]:lower(), curFilter, 1, true) then
					n = n + 1
					local row = baseRow(nil)
					row.LayoutOrder = order + n
					local b = new("TextButton", { Parent = row, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Font = Enum.Font.GothamMedium,
						TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
						Text = "   > " .. sg[1] .. "   [" .. c.cat .. "]" })
					bind(b, "TextColor3", "text")
					local nm = sg[1]
					b.Activated:Connect(function()
						songPlay(nm)
					end)
				end
			end
		end
	end
	for name, b in pairs(catButtons) do
		local sel = (name == curCat) and curFilter == ""
		b.BackgroundTransparency = sel and 0.1 or 0.7
	end
end

local function buildSidebar()
	for i, cat in ipairs(Hub.CatList) do
		local b = new("TextButton", { Parent = sidebar, LayoutOrder = i, Size = UDim2.new(1, 0, 0, 36), Font = Enum.Font.GothamBold, TextSize = 13,
			TextColor3 = Color3.new(1, 1, 1), Text = cat, BorderSizePixel = 0, AutoButtonColor = false })
		bind(b, "BackgroundColor3", "acc")
		corner(b, 8)
		b.Activated:Connect(function()
			curCat = cat
			curFilter = ""
			search.Text = ""
			render()
		end)
		catButtons[cat] = b
	end
	curCat = Hub.CatList[1]
end

connect(search:GetPropertyChangedSignal("Text"), function()
	curFilter = search.Text:lower()
	render()
end)

------------------------------------------------------------------ OPEN / CLOSE + ORB
local isOpen = false
local function baseScale()
	local vp = vpSize()
	return math.clamp(math.min(vp.X / 620, vp.Y / 420), 0.45, 1.3) * (S.ui_scale or 1)
end
local function setOpen(v)
	isOpen = v
	if v then
		main.Visible = true
		uiscale.Scale = baseScale() * 0.88
		TweenService:Create(uiscale, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = baseScale() }):Play()
	else
		local tw = TweenService:Create(uiscale, TweenInfo.new(0.18), { Scale = baseScale() * 0.88 })
		tw:Play()
		tw.Completed:Connect(function() if not isOpen then main.Visible = false end end)
	end
end
closeBtn.Activated:Connect(function() setOpen(false) end)

local orb = new("TextButton", { Name = "Orb", Parent = gui, ZIndex = 20, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.04, 0.45),
	Size = UDim2.fromOffset(56, 56), BackgroundColor3 = ORBRED, Text = "HUB", Font = Enum.Font.GothamBlack, TextSize = 14,
	TextColor3 = Color3.new(1, 1, 1), AutoButtonColor = false, BorderSizePixel = 0 })
corner(orb, 28)
local orbStroke = new("UIStroke", { Parent = orb, Color = Color3.fromRGB(255, 120, 130), Thickness = 3 })
do
	local downPos, orbOff, moved
	orb.InputBegan:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
			downPos = Vector2.new(i.Position.X, i.Position.Y)
			moved = false
			local center = orb.AbsolutePosition + orb.AbsoluteSize / 2
			orbOff = downPos - center
			dragFn = function(pos)
				if (pos - downPos).Magnitude > 22 then moved = true end
				if moved then
					local vp = gui.AbsoluteSize
					local np = pos - orbOff
					orb.Position = UDim2.fromScale(math.clamp(np.X / vp.X, 0.02, 0.98), math.clamp(np.Y / vp.Y, 0.04, 0.96))
				end
			end
		end
	end)
	orb.Activated:Connect(function()
		if not moved then setOpen(not isOpen) end
	end)
end

-- header drag
do
	header.InputBegan:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
			local p0 = Vector2.new(i.Position.X, i.Position.Y)
			local center = main.AbsolutePosition + main.AbsoluteSize / 2
			local off = p0 - center
			dragFn = function(pos)
				local vp = gui.AbsoluteSize
				local np = pos - off
				main.Position = UDim2.fromScale(math.clamp(np.X / vp.X, 0.1, 0.9), math.clamp(np.Y / vp.Y, 0.1, 0.9))
			end
		end
	end)
end

-- global input
connect(UIS.InputChanged, function(i)
	if dragFn and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
		dragFn(Vector2.new(i.Position.X, i.Position.Y))
	end
end)
connect(UIS.InputEnded, function(i)
	if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
		dragFn = nil
		content.ScrollingEnabled = true
	end
end)
connect(UIS.InputBegan, function(i, gp)
	if i.UserInputType ~= Enum.UserInputType.Keyboard then return end
	if listening then
		local nm = i.KeyCode.Name
		if nm == "Escape" then nm = "None" end
		local d = listening
		listening = nil
		Hub.set(d.id, nm)
		return
	end
	if gp then return end
	for _, d in ipairs(Hub.Order) do
		if d.kind == "key" and d.value == i.KeyCode.Name and d.onPress then
			local ok, e = pcall(d.onPress)
			if not ok then warn("[Hub] " .. d.id .. ": " .. tostring(e)) end
		end
	end
end)

------------------------------------------------------------------ FEATURE: PIANO (v0.2: 180 sarkilik kutuphane + calar)
local KEYS = "1234567890qwertyuiopasdfghjklzxcvbnm" -- C2 ... C7 (dogal notalar, Virtual Piano duzeni), 36 tus
local DIG = { ["1"] = "One", ["2"] = "Two", ["3"] = "Three", ["4"] = "Four", ["5"] = "Five", ["6"] = "Six", ["7"] = "Seven", ["8"] = "Eight", ["9"] = "Nine", ["0"] = "Zero" }
local PCMAP = { C = 0, D = 2, E = 4, F = 5, G = 7, A = 9, B = 11 }
local DEGREE = { [0] = 0, [2] = 1, [4] = 2, [5] = 3, [7] = 4, [9] = 5, [11] = 6 } -- dogal nota -> 0..6
local SHARPBASE = { [1] = 0, [3] = 1, [6] = 3, [8] = 4, [10] = 5 }                 -- diyez -> altindaki dogal notanin sirasi
local playToken = 0
local playing = false
local held = {}
local vimOK = true

local function sendKC(kc, down)
	local ok = pcall(function() VIM:SendKeyEvent(down, kc, false, game) end)
	if not ok and vimOK then
		vimOK = false
		playing = false
		playToken = playToken + 1
		Hub.notify("VirtualInputManager yok: Auto Piano icin executor gerekli")
	end
end
local function kcOf(ch) return Enum.KeyCode[DIG[ch] or ch:upper()] end

-- nota adi (C4, D#4, Bb3) + transpoze (yari ses) -> {ch=tus, sharp=bool}; aralik disi notalar oktav katlanir
local function noteKey(name, tr)
	local n, acc, oct = name:match("^([A-Ga-g])([#b]?)(%d)$")
	if not n then return nil end
	local midi = 12 * (tonumber(oct) + 1) + PCMAP[n:upper()] + (acc == "#" and 1 or (acc == "b" and -1 or 0)) + (tr or 0)
	for _ = 1, 8 do
		local pc = midi % 12
		local o = math.floor(midi / 12) - 1
		local sharp = SHARPBASE[pc] ~= nil
		local deg = sharp and SHARPBASE[pc] or DEGREE[pc]
		local idx = (o - 2) * 7 + deg
		if idx < 0 then
			midi = midi + 12
		elseif idx > 35 or (sharp and idx >= 35) then
			midi = midi - 12
		else
			return { ch = KEYS:sub(idx + 1, idx + 1), sharp = sharp }
		end
	end
	return nil
end

-- "C4 D#4:2 R:1 C4+E4+G4:2" -> olay listesi
local function parse(text, tr)
	local ev = {}
	for tok in tostring(text):gmatch("%S+") do
		local body, dur = tok, 1
		local b, d = tok:match("^(.-):([%d%.]+)$")
		if b then body = b; dur = tonumber(d) or 1 end
		if body == "R" or body == "r" or body == "-" then
			table.insert(ev, { rest = true, beats = dur })
		else
			local keys = {}
			for nm in body:gmatch("[^+]+") do
				local k = noteKey(nm, tr)
				if k then table.insert(keys, k) end
			end
			if #keys > 0 then table.insert(ev, { keys = keys, beats = dur }) end
		end
	end
	return ev
end

local function pressKeys(keys)
	for _, k in ipairs(keys) do
		if k.sharp and S.pn_shift then
			sendKC(Enum.KeyCode.LeftShift, true)
			sendKC(kcOf(k.ch), true)
			sendKC(Enum.KeyCode.LeftShift, false)
		else
			sendKC(kcOf(k.ch), true)
		end
		held[k.ch] = true
	end
end
local function releaseKeys(keys)
	for _, k in ipairs(keys) do
		sendKC(kcOf(k.ch), false)
		held[k.ch] = nil
	end
end
local function releaseAll()
	for ch in pairs(held) do sendKC(kcOf(ch), false) end
	held = {}
end

-- kutuphane yardimcilari
local ALLNAMES = {}
for _, c in ipairs(SONGLIB) do
	for _, sg in ipairs(c.songs) do table.insert(ALLNAMES, sg[1]) end
end
local function neighbour(name, delta)
	local s = SONGIDX[name]
	local c = libCat(s and s.cat or SONGLIB[1].cat)
	local at = 1
	for i, sg in ipairs(c.songs) do
		if sg[1] == name then at = i end
	end
	return c.songs[(at - 1 + delta) % #c.songs + 1][1]
end
local function randomSong(excl)
	local pick = excl
	for _ = 1, 6 do
		pick = ALLNAMES[math.random(#ALLNAMES)]
		if pick ~= excl then break end
	end
	return pick
end
local function refreshBrowser()
	local b = Hub.Features.pn_browser
	if b and b._ref then pcall(b._ref) end
end

local function stopSong()
	playing = false
	playToken = playToken + 1
	releaseAll()
	nowPlaying = nil
	refreshBrowser()
end

-- tek parca; false = durduruldu/degistirildi, true = bitti. ikinci deger: olay sayisi
local function playNotes(text, bpm, my)
	local ev = parse(text, S.pn_transpose)
	if #ev == 0 then return true, 0 end
	local spb = 60 / (bpm * S.pn_speed / 100)
	local t0, acc = os.clock(), 0
	for _, e in ipairs(ev) do
		if playToken ~= my then return false, #ev end
		local dur = e.beats * spb
		if not e.rest then
			pressKeys(e.keys)
			task.wait(math.min(0.07, dur * 0.6))
			releaseKeys(e.keys)
		end
		acc = acc + dur
		local rem = t0 + acc - os.clock()
		if rem > 0 then task.wait(rem) else task.wait() end
	end
	return playToken == my, #ev
end

local function playSong()
	if not S.pn_enable then Hub.notify("Auto Piano kapalı: önce aç"); return end
	if not VIM then Hub.notify("VirtualInputManager yok: executor gerekli"); return end
	vimOK = true
	releaseAll()
	playToken = playToken + 1
	playing = true
	local my = playToken
	task.spawn(function()
		local name = S.pn_song
		while playToken == my do
			local text, bpm, label
			if S.pn_usecustom then
				text, bpm, label = S.pn_custom, S.pn_cbpm, "Özel metin"
			else
				local sg = SONGIDX[name]
				if not sg then Hub.notify("Parça bulunamadı"); break end
				text, bpm, label = sg.notes, sg.bpm, name
			end
			nowPlaying = (not S.pn_usecustom) and name or nil
			refreshBrowser()
			Hub.notify("Çalıyor: " .. label)
			local ok, n = playNotes(text, bpm, my)
			if not ok then return end -- durduruldu ya da baska parca basladi
			if n == 0 then Hub.notify("Nota bulunamadı"); break end
			local mode = S.pn_mode
			if mode == "Tek" then
				Hub.notify("Parça bitti")
				break
			elseif mode ~= "Tekrar" then
				if S.pn_usecustom then break end
				name = (mode == "Kategori sırayla") and neighbour(name, 1) or randomSong(name)
				Hub.set("pn_song", name, true)
				Hub.set("pn_cat", SONGIDX[name].cat, true)
				refreshBrowser()
			end
			task.wait(0.5)
		end
		if playToken == my then
			playing = false
			nowPlaying = nil
			refreshBrowser()
		end
	end)
end
table.insert(Hub.Cleanups, stopSong)

songPick = function(name)
	local sg = SONGIDX[name]
	if not sg then return end
	Hub.set("pn_cat", sg.cat, true)
	Hub.set("pn_song", name, true)
	if S.pn_usecustom then Hub.set("pn_usecustom", false, true) end
	refreshBrowser()
	if playing then playSong() end
end
songPlay = function(name)
	if not SONGIDX[name] then return end
	if not S.pn_enable then Hub.set("pn_enable", true) end -- ÇAL'a basinca piano otomatik acilir
	Hub.set("pn_cat", SONGIDX[name].cat, true)
	Hub.set("pn_song", name, true)
	if S.pn_usecustom then Hub.set("pn_usecustom", false, true) end
	refreshBrowser()
	playSong()
end
songStop = function() stopSong() end
local function pickDelta(dl)
	songPick(neighbour(SONGIDX[S.pn_song] and S.pn_song or ALLNAMES[1], dl))
end

Hub.add { id = "pn_enable", cat = "Piano", name = "Auto Piano (aç/kapat)", kind = "toggle", default = false,
	onChange = function(v) if not v then stopSong() end end }
Hub.add { id = "pn_browser", cat = "Piano", name = "Şarkı Kütüphanesi (" .. TOTALSONGS .. " parça)", kind = "songlist" }
Hub.add { id = "pn_cat", cat = "Piano", name = "Kategori", kind = "hidden", default = SONGLIB[1].cat }
Hub.add { id = "pn_song", cat = "Piano", name = "Parça", kind = "hidden", default = SONGLIB[1].songs[1][1] }
-- eski kayitta olmayan/degisen bir parca adi kalmissa guvenli bir degere don
if not SONGIDX[S.pn_song] then
	Hub.set("pn_song", SONGLIB[1].songs[1][1], true)
	Hub.set("pn_cat", SONGLIB[1].cat, true)
end
if SONGIDX[S.pn_song].cat ~= S.pn_cat then Hub.set("pn_cat", SONGIDX[S.pn_song].cat, true) end

Hub.add { id = "pn_play", cat = "Piano", name = "ÇAL (seçili parça)", kind = "button", onClick = function()
		if S.pn_usecustom then
			if not S.pn_enable then Hub.set("pn_enable", true) end
			playSong()
		else
			songPlay(S.pn_song)
		end
	end }
Hub.add { id = "pn_stop", cat = "Piano", name = "DURDUR", kind = "button", onClick = stopSong }
Hub.add { id = "pn_prev", cat = "Piano", name = "ÖNCEKİ PARÇA", kind = "button", onClick = function() pickDelta(-1) end }
Hub.add { id = "pn_next", cat = "Piano", name = "SONRAKİ PARÇA", kind = "button", onClick = function() pickDelta(1) end }
Hub.add { id = "pn_random", cat = "Piano", name = "RASTGELE PARÇA", kind = "button", onClick = function() songPick(randomSong(S.pn_song)) end }
Hub.add { id = "pn_mode", cat = "Piano", name = "Çalma modu", kind = "dropdown", default = "Tek",
	options = { "Tek", "Tekrar", "Kategori sırayla", "Karışık" } }
Hub.add { id = "pn_speed", cat = "Piano", name = "Hız (%)", kind = "slider", default = 100, min = 50, max = 200, step = 5 }
Hub.add { id = "pn_transpose", cat = "Piano", name = "Transpoze (yarım ses)", kind = "slider", default = 0, min = -12, max = 12, step = 1 }
Hub.add { id = "pn_shift", cat = "Piano", name = "Diyez için Shift kullan", kind = "toggle", default = true }
Hub.add { id = "pn_usecustom", cat = "Piano", name = "Özel nota metnini çal", kind = "toggle", default = false }
Hub.add { id = "pn_custom", cat = "Piano", name = "Özel nota metni", kind = "text", default = "C4 D4 E4 F4 G4:2 R:1 C4+E4+G4:2",
	placeholder = "C4 D#4:2 R C4+E4+G4" }
Hub.add { id = "pn_cbpm", cat = "Piano", name = "Özel metin BPM", kind = "slider", default = 120, min = 40, max = 300, step = 1 }
Hub.add { id = "pn_key", cat = "Piano", name = "Başlat/Durdur tuşu", kind = "key", default = "F6",
	onPress = function() if playing then stopSong() else playSong() end end }
Hub.add { id = "pn_next_key", cat = "Piano", name = "Sonraki parça tuşu", kind = "key", default = "Period",
	onPress = function() pickDelta(1) end }
Hub.add { id = "pn_prev_key", cat = "Piano", name = "Önceki parça tuşu", kind = "key", default = "Comma",
	onPress = function() pickDelta(-1) end }

------------------------------------------------------------------ FEATURE: MOVEMENT
local orig = {}
local function mvApply()
	local h = hum()
	if h then
		if S.mv_speed_on then
			orig.ws = orig.ws or h.WalkSpeed
			h.WalkSpeed = S.mv_speed
		elseif orig.ws then
			h.WalkSpeed = orig.ws
			orig.ws = nil
		end
		if S.mv_jump_on then
			if orig.jp == nil then orig.jp = h.JumpPower; orig.ujp = h.UseJumpPower end
			h.UseJumpPower = true
			h.JumpPower = S.mv_jump
		elseif orig.jp ~= nil then
			h.UseJumpPower = orig.ujp
			h.JumpPower = orig.jp
			orig.jp = nil
		end
	end
	if S.mv_grav_on then
		orig.g = orig.g or workspace.Gravity
		workspace.Gravity = S.mv_grav
	elseif orig.g then
		workspace.Gravity = orig.g
		orig.g = nil
	end
end
table.insert(Hub.Cleanups, function()
	S.mv_speed_on, S.mv_jump_on, S.mv_grav_on = false, false, false
	mvApply()
end)

local PROFILES = {
	["Normal"] = nil,
	["Hızlı"] = { 32, 70, 196.2 },
	["Yavaş"] = { 8, 35, 196.2 },
	["Ay yerçekimi"] = { 16, 100, 40 },
	["Atlet"] = { 24, 90, 196.2 },
}
local PROFNAMES = { "Normal", "Hızlı", "Yavaş", "Ay yerçekimi", "Atlet" }

Hub.add { id = "mv_speed_on", cat = "Hareket", name = "Yürüme hızı kontrolü", kind = "toggle", default = false, onChange = mvApply }
Hub.add { id = "mv_speed", cat = "Hareket", name = "Yürüme hızı", kind = "slider", default = 16, min = 0, max = 200, step = 1, onChange = mvApply }
Hub.add { id = "mv_jump_on", cat = "Hareket", name = "Zıplama ayarı", kind = "toggle", default = false, onChange = mvApply }
Hub.add { id = "mv_jump", cat = "Hareket", name = "Zıplama gücü", kind = "slider", default = 50, min = 0, max = 300, step = 1, onChange = mvApply }
Hub.add { id = "mv_grav_on", cat = "Hareket", name = "Yerçekimi ayarı", kind = "toggle", default = false, onChange = mvApply }
Hub.add { id = "mv_grav", cat = "Hareket", name = "Yerçekimi", kind = "slider", default = 196.2, min = 0, max = 400, step = 0.5, onChange = mvApply }
Hub.add { id = "mv_profile", cat = "Hareket", name = "Hareket profili", kind = "dropdown", default = "Normal", options = PROFNAMES,
	onChange = function(v)
		local p = PROFILES[v]
		if not p then
			Hub.set("mv_speed_on", false); Hub.set("mv_jump_on", false); Hub.set("mv_grav_on", false)
			return
		end
		Hub.set("mv_speed", p[1], true); Hub.set("mv_jump", p[2], true); Hub.set("mv_grav", p[3], true)
		Hub.set("mv_speed_on", true); Hub.set("mv_jump_on", true); Hub.set("mv_grav_on", true)
	end }

------------------------------------------------------------------ FEATURE: ANIMATION
local origAnim = {}
local function setAnimId(folderName, childName, id)
	local c = LP.Character
	local an = c and c:FindFirstChild("Animate")
	local f = an and an:FindFirstChild(folderName)
	local a = f and f:FindFirstChild(childName)
	if not a then return false end
	origAnim[folderName] = origAnim[folderName] or a.AnimationId
	local clone = f:Clone()
	clone[childName].AnimationId = id or origAnim[folderName]
	f:Destroy()
	clone.Parent = an -- ChildAdded: Animate scripti seti yeniden yukler
	return true
end
local function applyWalk()
	local raw = tostring(S.an_id or ""):gsub("%s", "")
	local id = raw
	if id:match("^%d+$") then id = "rbxassetid://" .. id end
	if S.an_on and id ~= "" then
		local a = setAnimId("walk", "WalkAnim", id)
		local b = setAnimId("run", "RunAnim", id)
		if not (a or b) then Hub.notify("Animate scripti bulunamadı (özel rig/oyun?)") end
	else
		for fname, cname in pairs({ walk = "WalkAnim", run = "RunAnim" }) do
			if origAnim[fname] then setAnimId(fname, cname, nil) end
		end
	end
end
table.insert(Hub.Cleanups, function() S.an_on = false; pcall(applyWalk) end)

Hub.add { id = "an_on", cat = "Animasyon", name = "Özel yürüyüş animasyonu", kind = "toggle", default = false, onChange = applyWalk }
Hub.add { id = "an_id", cat = "Animasyon", name = "Animasyon ID", kind = "text", default = "", placeholder = "ornek: 1234567890", onChange = applyWalk }
Hub.add { id = "an_speed_on", cat = "Animasyon", name = "Yürüyüş hızı çarpanı", kind = "toggle", default = false }
Hub.add { id = "an_speed", cat = "Animasyon", name = "Animasyon hızı", kind = "slider", default = 1, min = 0.2, max = 3, step = 0.05 }

------------------------------------------------------------------ FEATURE: CAMERA
local UGS
pcall(function() UGS = UserSettings():GetService("UserGameSettings") end)
local origFov, origSens, origZoom, origCamMode
local function camApplyOnce()
	if UGS then
		if S.cam_sens_on then
			origSens = origSens or UGS.MouseSensitivity
			pcall(function() UGS.MouseSensitivity = S.cam_sens end)
		elseif origSens then
			pcall(function() UGS.MouseSensitivity = origSens end)
			origSens = nil
		end
	end
	if S.cam_zoom_on then
		origZoom = origZoom or LP.CameraMaxZoomDistance
		LP.CameraMaxZoomDistance = S.cam_zoom
	elseif origZoom then
		LP.CameraMaxZoomDistance = origZoom
		origZoom = nil
	end
	if S.cam_fp then
		origCamMode = origCamMode or LP.CameraMode
		LP.CameraMode = Enum.CameraMode.LockFirstPerson
	elseif origCamMode then
		LP.CameraMode = origCamMode
		origCamMode = nil
	end
	local cam = camera()
	if cam then
		if S.cam_fov_on then
			origFov = origFov or cam.FieldOfView
		elseif origFov then
			cam.FieldOfView = origFov
			origFov = nil
		end
	end
end
table.insert(Hub.Cleanups, function()
	S.cam_sens_on, S.cam_zoom_on, S.cam_fp, S.cam_fov_on = false, false, false, false
	camApplyOnce()
end)

Hub.add { id = "cam_fov_on", cat = "Kamera", name = "FOV kontrolü", kind = "toggle", default = false, onChange = camApplyOnce }
Hub.add { id = "cam_fov", cat = "Kamera", name = "Kamera FOV", kind = "slider", default = 70, min = 30, max = 120, step = 1 }
Hub.add { id = "cam_sens_on", cat = "Kamera", name = "Kamera hassasiyeti (fare)", kind = "toggle", default = false, onChange = camApplyOnce }
Hub.add { id = "cam_sens", cat = "Kamera", name = "Hassasiyet", kind = "slider", default = 1, min = 0.1, max = 4, step = 0.05, onChange = camApplyOnce }
Hub.add { id = "cam_zoom_on", cat = "Kamera", name = "Maks. uzaklaşma ayarı", kind = "toggle", default = false, onChange = camApplyOnce }
Hub.add { id = "cam_zoom", cat = "Kamera", name = "Maks. zoom mesafesi", kind = "slider", default = 128, min = 10, max = 500, step = 1, onChange = camApplyOnce }
Hub.add { id = "cam_fp", cat = "Kamera", name = "Birinci şahıs kilidi", kind = "toggle", default = false, onChange = camApplyOnce }

------------------------------------------------------------------ FEATURE: CHARACTER / RAGDOLL
local rig = {}
local function setRagdoll(on)
	local c, h = LP.Character, hum()
	if not c or not h then return end
	if on then
		if #rig > 0 then return end
		for _, m in ipairs(c:GetDescendants()) do
			if m:IsA("Motor6D") and m.Part0 and m.Part1 and m.Name ~= "RootJoint" and m.Name ~= "Root" then
				local a0 = Instance.new("Attachment"); a0.CFrame = m.C0; a0.Parent = m.Part0
				local a1 = Instance.new("Attachment"); a1.CFrame = m.C1; a1.Parent = m.Part1
				local b = Instance.new("BallSocketConstraint")
				b.Attachment0, b.Attachment1 = a0, a1
				b.LimitsEnabled = true
				b.UpperAngle = 70
				b.TwistLimitsEnabled = true
				b.TwistLowerAngle, b.TwistUpperAngle = -45, 45
				b.Parent = m.Part0
				m.Enabled = false
				table.insert(rig, { m = m, a0 = a0, a1 = a1, b = b })
			end
		end
		h.PlatformStand = true
		h:ChangeState(Enum.HumanoidStateType.Physics)
	else
		for _, r in ipairs(rig) do
			pcall(function() r.b:Destroy(); r.a0:Destroy(); r.a1:Destroy(); r.m.Enabled = true end)
		end
		rig = {}
		h.PlatformStand = false
		h:ChangeState(Enum.HumanoidStateType.GettingUp)
	end
end
table.insert(Hub.Cleanups, function() pcall(setRagdoll, false) end)

local function resetChar()
	local h = hum()
	if h then h.Health = 0 end
end

Hub.add { id = "ch_reset", cat = "Karakter", name = "KARAKTERİ SIFIRLA", kind = "button", onClick = resetChar }
Hub.add { id = "ch_reset_key", cat = "Karakter", name = "Sıfırlama tuşu", kind = "key", default = "F7", onPress = resetChar }
Hub.add { id = "ch_ragdoll", cat = "Karakter", name = "Ragdoll", kind = "toggle", default = false, onChange = setRagdoll }
Hub.add { id = "ch_ragdoll_key", cat = "Karakter", name = "Ragdoll tuşu", kind = "key", default = "F8",
	onPress = function() Hub.set("ch_ragdoll", not S.ch_ragdoll) end }
Hub.add { id = "ch_launch", cat = "Karakter", name = "Ragdoll itme testi", kind = "button",
	onClick = function()
		Hub.set("ch_ragdoll", true)
		task.delay(0.1, function()
			local r = hrp()
			if r then r.AssemblyLinearVelocity = r.CFrame.LookVector * -60 + Vector3.new(0, 40, 0) end
		end)
	end }
Hub.add { id = "ch_fall", cat = "Karakter", name = "Ragdoll düşme testi (60 stud)", kind = "button",
	onClick = function()
		local r = hrp()
		if r then r.CFrame = r.CFrame + Vector3.new(0, 60, 0) end
		Hub.set("ch_ragdoll", true)
	end }

------------------------------------------------------------------ FEATURE: HUD / DEBUG
Hub.add { id = "hud_fps", cat = "Görsel / HUD", name = "FPS göstergesi", kind = "toggle", default = true, onChange = applyHudVis }
Hub.add { id = "hud_ping", cat = "Görsel / HUD", name = "Ping göstergesi", kind = "toggle", default = true, onChange = applyHudVis }
Hub.add { id = "hud_players", cat = "Görsel / HUD", name = "Oyuncu sayacı", kind = "toggle", default = false, onChange = applyHudVis }
Hub.add { id = "hud_clock", cat = "Görsel / HUD", name = "Saat ve tarih", kind = "toggle", default = false, onChange = applyHudVis }
Hub.add { id = "hud_dbg", cat = "Görsel / HUD", name = "Test/Debug overlay (sadece kendin)", kind = "toggle", default = false, onChange = applyHudVis }
Hub.add { id = "hud_edit", cat = "Görsel / HUD", name = "HUD düzenleyici (sürükle)", kind = "toggle", default = false, onChange = applyHudVis }
Hub.add { id = "hud_text", cat = "Görsel / HUD", name = "HUD yazı boyutu", kind = "slider", default = 14, min = 10, max = 30, step = 1,
	onChange = function(v) for _, it in pairs(hudItems) do it.label.TextSize = v end end }
Hub.add { id = "hud_reset", cat = "Görsel / HUD", name = "HUD konumlarını sıfırla", kind = "button",
	onClick = function()
		S.hud_pos = {}
		for n, it in pairs(hudItems) do it.frame.Position = UDim2.fromScale(hudDefaults[n][1], hudDefaults[n][2]) end
		Hub.save()
	end }

Hub.add { id = "xh_on", cat = "Nişangah", name = "Crosshair", kind = "toggle", default = false, onChange = rebuildCross }
Hub.add { id = "xh_size", cat = "Nişangah", name = "Uzunluk", kind = "slider", default = 10, min = 2, max = 40, step = 1, onChange = rebuildCross }
Hub.add { id = "xh_thick", cat = "Nişangah", name = "Kalınlık", kind = "slider", default = 2, min = 1, max = 8, step = 1, onChange = rebuildCross }
Hub.add { id = "xh_gap", cat = "Nişangah", name = "Orta boşluk", kind = "slider", default = 4, min = 0, max = 30, step = 1, onChange = rebuildCross }
Hub.add { id = "xh_color", cat = "Nişangah", name = "Renk", kind = "dropdown", default = "Kırmızı", options = XCOLNAMES, onChange = rebuildCross }
Hub.add { id = "xh_dot", cat = "Nişangah", name = "Orta nokta", kind = "toggle", default = true, onChange = rebuildCross }

------------------------------------------------------------------ FEATURE: GRAPHICS
local origQ
local function gfxApply()
	pcall(function()
		local r = settings().Rendering
		if S.gfx_on then
			origQ = origQ or r.QualityLevel
			r.QualityLevel = Enum.QualityLevel["Level" .. string.format("%02d", S.gfx_q)]
		elseif origQ then
			r.QualityLevel = origQ
			origQ = nil
		end
	end)
end
table.insert(Hub.Cleanups, function() S.gfx_on = false; gfxApply() end)
Hub.add { id = "gfx_on", cat = "Grafik", name = "Grafik kalitesi kontrolü", kind = "toggle", default = false, onChange = gfxApply }
Hub.add { id = "gfx_q", cat = "Grafik", name = "Kalite seviyesi (1-21)", kind = "slider", default = 5, min = 1, max = 21, step = 1, onChange = gfxApply }
if typeof(setfpscap) == "function" then
	Hub.add { id = "gfx_cap", cat = "Grafik", name = "FPS sınırı (60 = normal)", kind = "slider", default = 60, min = 15, max = 240, step = 5,
		onChange = function(v) pcall(setfpscap, v) end }
end

------------------------------------------------------------------ FEATURE: UI
Hub.add { id = "ui_key", cat = "Arayüz", name = "Menü aç/kapat tuşu", kind = "key", default = "RightShift", onPress = function() setOpen(not isOpen) end }
Hub.add { id = "ui_theme", cat = "Arayüz", name = "Renk teması", kind = "dropdown", default = "Kırmızı", options = THEMENAMES,
	onChange = function(v)
		Theme = THEMES[v] or THEMES["Kırmızı"]
		for i = #binds, 1, -1 do
			local b = binds[i]
			if b[1] and b[1].Parent and b[1]:IsDescendantOf(gui) then
				pcall(function() b[1][b[2]] = Theme[b[3]] end)
			else
				table.remove(binds, i)
			end
		end
		refreshGradient()
		render()
	end }
Hub.add { id = "ui_anim", cat = "Arayüz", name = "Animasyonlu arayüz", kind = "toggle", default = true }
Hub.add { id = "ui_scale", cat = "Arayüz", name = "Menü boyutu", kind = "slider", default = 1, min = 0.6, max = 1.5, step = 0.05,
	onChange = function() if isOpen then uiscale.Scale = baseScale() end end }
Hub.add { id = "ui_alpha", cat = "Arayüz", name = "Arka plan şeffaflığı", kind = "slider", default = 0.05, min = 0, max = 0.6, step = 0.05,
	onChange = function(v) bgGrad.BackgroundTransparency = v end }

------------------------------------------------------------------ MAIN LOOPS
local frames, accT, fps, t00 = 0, 0, 60, os.clock()
connect(RunService.RenderStepped, function(dt)
	frames = frames + 1
	accT = accT + dt
	if accT >= 0.5 then
		fps = math.floor(frames / accT + 0.5)
		frames, accT = 0, 0
		updateHud(fps)
	end
	if S.cam_fov_on then
		local cam = camera()
		if cam then cam.FieldOfView = S.cam_fov end
	end
	if S.ui_anim then
		local t = os.clock() - t00
		orbStroke.Thickness = 3 + math.sin(t * 3) * 1.5
		if main.Visible then
			grad.Rotation = (t * 10) % 360
			glow1.Position = UDim2.fromScale(0.25 + 0.15 * math.sin(t * 0.6), 0.35 + 0.2 * math.cos(t * 0.5))
			glow2.Position = UDim2.fromScale(0.75 + 0.12 * math.cos(t * 0.7), 0.65 + 0.18 * math.sin(t * 0.45))
		end
	end
end)

connect(RunService.Heartbeat, function()
	local h = hum()
	if h then
		if S.mv_speed_on and h.WalkSpeed ~= S.mv_speed then h.WalkSpeed = S.mv_speed end
		if S.mv_jump_on then
			if not h.UseJumpPower then h.UseJumpPower = true end
			if h.JumpPower ~= S.mv_jump then h.JumpPower = S.mv_jump end
		end
		if S.an_speed_on then
			local an = h:FindFirstChildOfClass("Animator")
			if an then
				for _, tr in ipairs(an:GetPlayingAnimationTracks()) do
					local nm = tr.Animation and tr.Animation.Name
					if nm == "WalkAnim" or nm == "RunAnim" then tr:AdjustSpeed(S.an_speed) end
				end
			end
		end
	end
	if S.mv_grav_on and workspace.Gravity ~= S.mv_grav then workspace.Gravity = S.mv_grav end
end)

connect(LP.CharacterAdded, function(c)
	rig = {}
	Hub.set("ch_ragdoll", false, true)
	orig.ws, orig.jp = nil, nil
	task.spawn(function()
		c:WaitForChild("Humanoid", 10)
		mvApply()
		if S.an_on then
			c:WaitForChild("Animate", 10)
			task.wait(1)
			applyWalk()
		end
	end)
end)
do
	local ok = pcall(function()
		connect(camera():GetPropertyChangedSignal("ViewportSize"), function() if isOpen then uiscale.Scale = baseScale() end end)
	end)
end

------------------------------------------------------------------ START
buildSidebar()
refreshGradient()
for n, it in pairs(hudItems) do it.label.TextSize = S.hud_text or 14 end
bgGrad.BackgroundTransparency = S.ui_alpha or 0.05
for _, d in ipairs(Hub.Order) do
	if d.onChange and d.kind ~= "button" and d.value ~= d.default then
		local ok, e = pcall(d.onChange, d.value)
		if not ok then warn("[Hub] init " .. d.id .. ": " .. tostring(e)) end
	end
end
applyHudVis()
rebuildCross()
render()
Hub.notify("Hub hazır. Kırmızı butona dokun ya da " .. tostring(S.ui_key))

end, function(e) return tostring(e) .. "\n" .. tostring(debug.traceback()) end)

if not __ok then
	-- yukleme hatasi: sessizce olme, ekranda goster
	warn("[ScriptHub] YUKLEME HATASI: " .. tostring(__err))
	pcall(function()
		local pg = game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui", 5)
		local g = Instance.new("ScreenGui")
		g.Name = "ScriptHubError"; g.ResetOnSpawn = false; g.DisplayOrder = 1000; g.IgnoreGuiInset = true
		local b = Instance.new("TextButton")
		b.Size = UDim2.new(0.92, 0, 0.7, 0); b.Position = UDim2.fromScale(0.04, 0.05)
		b.BackgroundColor3 = Color3.fromRGB(120, 10, 20); b.TextColor3 = Color3.new(1, 1, 1)
		b.TextWrapped = true; b.TextSize = 14; b.Font = Enum.Font.Code
		b.TextXAlignment = Enum.TextXAlignment.Left; b.TextYAlignment = Enum.TextYAlignment.Top
		b.Text = "SCRIPT HUB HATA (dokun = kapat, ekran görüntüsü al):\n\n" .. tostring(__err)
		b.Activated:Connect(function() g:Destroy() end)
		b.Parent = g
		g.Parent = pg
	end)
end
