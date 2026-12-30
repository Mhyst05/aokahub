--[[
	Aoka Store Hub | @jbtheforge  -  Key Loader (JNKIE), one loadstring for every game
	Put THIS file on GitHub as AokaHub.lua. The hubs themselves go to JNKIE (Lua scripts), never on GitHub.
	The loader looks at the game the player is in and loads that game's JNKIE script.
	Nothing in here is secret: do not add API keys or passwords, everybody can read this file.
]]

-- ================================================================ FILL THIS IN
local CONFIG = {
	SERVICE = "Aoka Hub", -- JNKIE > Services: the exact name of your service (every script below must be in it)
	IDENTIFIER = "1255398", -- your JNKIE user id (bottom left in the dashboard)
	PROVIDER = "Free Key", -- JNKIE > Providers: the exact name of your provider
	TITLE = "Aoka Store Hub",
	DISCORD = "https://discord.gg/pZaGJ95fjY",
	PREMIUM = true, -- shows the "Premium key" button (opens your Discord)

	-- one line per game: [game.GameId] = { name, JNKIE script id }
	-- the script id is the long code in "Copy loadstring": .../public/THIS_PART/download
	-- GameId (not PlaceId) so every place of a game (worlds, raids, dungeons) is covered
	GAMES = {
		[7671049560] = { -- The Forge
			NAME = "The Forge",
			SCRIPT_ID = "df19fcb068e86a4c5b318be229889c99ffad475283586fe8b5ac1805da6c8c6f",
		},
		[10776505075] = { -- Build an AI
			NAME = "Build an AI",
			SCRIPT_ID = "5b5903fe91b2a3a481e55ec34db99909d5ee244febdffd16ef53b3beeda014b4",
		},
	},
}
-- ================================================================

local SDK_URL = "https://jnkie.com/sdk/library.lua"
local FOLDER = "AokaStoreHub"
local KEY_FILE = FOLDER .. "/key.txt"

if not game:IsLoaded() then
	game.Loaded:Wait()
end

-- read after loading: an auto-execute run can start before GameId is set
local GAME = CONFIG.GAMES[game.GameId]

local genv = _G
if getgenv then
	local ok, g = pcall(getgenv)
	if ok and type(g) == "table" then
		genv = g
	end
end

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local HttpService = game:GetService("HttpService")

-- a second run replaces the window of the first one
local token = {}
genv.AOKA_KEY_LOADER = token
if type(genv.AOKA_KEY_CLOSE) == "function" then
	pcall(genv.AOKA_KEY_CLOSE)
end
local function current()
	return genv.AOKA_KEY_LOADER == token
end

-- ---------------------------------------------------------------- helpers
local function toast(text, seconds)
	pcall(function()
		game:GetService("StarterGui"):SetCore("SendNotification", {
			Title = CONFIG.TITLE,
			Text = text,
			Duration = seconds or 6,
		})
	end)
end

local function clean(text)
	text = tostring(text or "")
	text = text:gsub("%s+", "")
	text = text:gsub("[\"']", "")
	return text
end

local function readKey()
	if not (isfile and readfile) then
		return nil
	end
	local ok, text = pcall(function()
		return isfile(KEY_FILE) and readfile(KEY_FILE) or nil
	end)
	text = ok and text and clean(text) or ""
	return text ~= "" and text or nil
end

local function saveKey(key)
	pcall(function()
		if makefolder and isfolder and not isfolder(FOLDER) then
			makefolder(FOLDER)
		end
		writefile(KEY_FILE, key)
	end)
end

local function forgetKey()
	pcall(function()
		if isfile(KEY_FILE) then
			if delfile then
				delfile(KEY_FILE)
			else
				writefile(KEY_FILE, "")
			end
		end
	end)
end

local function copyText(text)
	local copy = setclipboard or toclipboard or (syn and syn.write_clipboard)
	return copy ~= nil and (pcall(copy, text))
end

-- opens an invite in the Discord app when it is running (local port), else only copies it
local function openDiscord()
	local copied = copyText(CONFIG.DISCORD)
	local code = CONFIG.DISCORD:match("discord%.gg/([%w%-_]+)")
	local req = request or http_request or (syn and syn.request)
	if code and req and not UserInputService.TouchEnabled then
		task.spawn(function()
			for port = 6463, 6472 do
				local ok, res = pcall(req, {
					Url = "http://127.0.0.1:" .. port .. "/rpc?v=1",
					Method = "POST",
					Headers = { ["Content-Type"] = "application/json", ["Origin"] = "https://discord.com" },
					Body = HttpService:JSONEncode({
						cmd = "INVITE_BROWSER",
						args = { code = code },
						nonce = HttpService:GenerateGUID(false),
					}),
				})
				if ok and type(res) == "table" and res.StatusCode then
					break
				end
			end
		end)
	end
	return copied
end

-- ---------------------------------------------------------------- JNKIE
local function filled(v)
	return type(v) == "string" and v ~= "" and not v:find("^PUT_")
end

local function configured()
	for _, name in ipairs({ "SERVICE", "IDENTIFIER", "PROVIDER" }) do
		if not filled(CONFIG[name]) then
			return false, name
		end
	end
	return true
end

local Junkie
local function sdk()
	if Junkie then
		return Junkie
	end
	local err
	for try = 1, 3 do
		local ok, lib = pcall(function()
			return loadstring(game:HttpGet(SDK_URL))()
		end)
		if ok and type(lib) == "table" and type(lib.check_key) == "function" then
			lib.service = CONFIG.SERVICE
			lib.identifier = CONFIG.IDENTIFIER
			lib.provider = CONFIG.PROVIDER
			lib.script_id = GAME.SCRIPT_ID
			Junkie = lib
			return lib
		end
		err = lib
		task.wait(try)
	end
	return nil, tostring(err)
end

-- turns the server's answer into something a player understands
local function explain(code)
	local text = tostring(code or "")
	local low = text:lower()
	if low:find("service") or low:find("provider") then
		return "The key system is not set up correctly. Please tell us in our Discord. (" .. text:sub(1, 40) .. ")"
	elseif low:find("429") or low:find("rate") then
		return "Too many tries. Wait a minute and try again."
	elseif low:find("expire") then
		return "This key has expired. Press Get Key for a new one."
	elseif low:find("hwid") or low:find("device") or low:find("fingerprint") then
		return "This key belongs to another device."
	elseif low:find("ban") or low:find("blacklist") then
		return "Access denied. Ask for help in our Discord."
	elseif low:find("already") then
		return "This key was already used. Press Get Key for a new one."
	elseif low:find("premium") then
		return "This script needs a premium key."
	elseif low:find("invalid") or low:find("not found") or low:find("not_found") or low:find("400") or low:find("404") then
		return "Wrong key. Copy the whole key and try again."
	end
	return "Key not accepted (" .. text:sub(1, 60) .. ")."
end

-- returns "ok", "bad" (the key is refused) or "net" (no answer), and a text
local function checkKey(key)
	local lib = sdk()
	if not lib then
		return "net", "The key server cannot be reached. Try again in a moment."
	end
	for try = 1, 3 do
		local ok, res = pcall(lib.check_key, key)
		if ok and type(res) == "table" then
			if res.valid then
				return "ok", res
			end
			local code = tostring(res.error or res.message or "")
			if code ~= "ERROR" and not code:find("^http 5") then
				if code:find("429") or code:find("SERVICE") then
					return "net", explain(code) -- not the key's fault: keep it
				end
				return "bad", explain(code)
			end
		end
		task.wait(try)
	end
	return "net", "The key server does not answer. Try again in a moment."
end

-- the hub comes from JNKIE's server, which checks the key again before it sends anything
local function startHub(key)
	genv.SCRIPT_KEY = key
	local lib, err = sdk()
	if not lib then
		return false, err
	end
	toast("Key accepted. Loading the hub, please wait...", 12)
	local ok, why = pcall(lib.load_script)
	return ok, tostring(why)
end

-- ---------------------------------------------------------------- key window
local function openWindow(firstText, firstBad, firstKey)
	local result = Instance.new("BindableEvent")
	local parent
	pcall(function()
		parent = gethui and gethui() or nil
	end)
	if not parent then
		local ok, core = pcall(function()
			return game:GetService("CoreGui")
		end)
		parent = ok and core or Players.LocalPlayer:WaitForChild("PlayerGui")
	end

	local PINK, ORANGE = Color3.fromRGB(255, 15, 123), Color3.fromRGB(248, 155, 41)
	local BG, FIELD, TEXT, DIM = Color3.fromRGB(16, 16, 18), Color3.fromRGB(28, 28, 32), Color3.fromRGB(240, 240, 242), Color3.fromRGB(150, 150, 158)
	local GOOD, BAD = Color3.fromRGB(96, 214, 137), Color3.fromRGB(255, 107, 107)

	local function make(class, props, inside)
		local o = Instance.new(class)
		for k, v in pairs(props) do
			o[k] = v
		end
		o.Parent = inside
		return o
	end
	local function round(o, px)
		make("UICorner", { CornerRadius = UDim.new(0, px) }, o)
	end

	local gui = make("ScreenGui", {
		Name = "AokaKeyLoader",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 9999,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, nil)
	local card = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(400, 272),
		BackgroundColor3 = BG,
		BorderSizePixel = 0,
		Active = true,
	}, gui)
	round(card, 14)
	make("UIStroke", { Color = Color3.fromRGB(52, 52, 58), Thickness = 1 }, card)
	local scale = make("UIScale", { Scale = 1 }, card)

	make("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(20, 16),
		Size = UDim2.new(1, -76, 0, 24),
		Font = Enum.Font.GothamBold,
		TextSize = 19,
		TextColor3 = TEXT,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = CONFIG.TITLE,
	}, card)
	make("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(20, 41),
		Size = UDim2.new(1, -40, 0, 18),
		Font = Enum.Font.Gotham,
		TextSize = 13,
		TextColor3 = DIM,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = GAME.NAME .. "  ·  Enter your key to continue",
	}, card)

	local close = make("TextButton", {
		Name = "Close",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 12),
		Size = UDim2.fromOffset(32, 32),
		BackgroundColor3 = FIELD,
		BorderSizePixel = 0,
		Font = Enum.Font.GothamBold,
		TextSize = 15,
		TextColor3 = DIM,
		Text = "X",
	}, card)
	round(close, 8)

	local field = make("Frame", {
		Position = UDim2.fromOffset(20, 74),
		Size = UDim2.new(1, -40, 0, 44),
		BackgroundColor3 = FIELD,
		BorderSizePixel = 0,
	}, card)
	round(field, 10)
	local ring = make("UIStroke", { Color = Color3.fromRGB(58, 58, 66), Thickness = 1 }, field)
	local box = make("TextBox", {
		Name = "Key",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(14, 0),
		Size = UDim2.new(1, -28, 1, 0),
		Font = Enum.Font.Code,
		TextSize = 15,
		TextColor3 = TEXT,
		PlaceholderText = "Paste your key here",
		PlaceholderColor3 = DIM,
		TextXAlignment = Enum.TextXAlignment.Left,
		ClearTextOnFocus = false,
		ClipsDescendants = true,
		Text = firstKey or "",
	}, field)

	local function button(name, text, x, color, textColor)
		local b = make("TextButton", {
			Name = name,
			Position = UDim2.new(x, x == 0 and 20 or 5, 0, 130),
			Size = UDim2.new(0.5, -25, 0, 42),
			BackgroundColor3 = color,
			BorderSizePixel = 0,
			AutoButtonColor = true,
			Font = Enum.Font.GothamBold,
			TextSize = 15,
			TextColor3 = textColor,
			Text = text,
		}, card)
		round(b, 10)
		return b
	end
	local get = button("GetKey", "Get Key", 0, FIELD, TEXT)
	local submit = button("Submit", "", 0.5, Color3.new(1, 1, 1), Color3.new(1, 1, 1))
	make("UIGradient", { Color = ColorSequence.new(PINK, ORANGE) }, submit)
	local submitText = make("TextLabel", { -- own label: the gradient would colour the button's text too
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Font = Enum.Font.GothamBold,
		TextSize = 15,
		TextColor3 = Color3.new(1, 1, 1),
		Text = "Check Key",
	}, submit)

	local status = make("TextLabel", {
		Name = "Status",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(20, 180),
		Size = UDim2.new(1, -40, 0, 38),
		Font = Enum.Font.Gotham,
		TextSize = 13,
		TextWrapped = true,
		TextColor3 = DIM,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		Text = "",
	}, card)

	local extra = make("TextButton", {
		Name = "Discord",
		Position = UDim2.fromOffset(20, 224),
		Size = UDim2.new(1, -40, 0, 34),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamMedium,
		TextSize = 13,
		TextColor3 = ORANGE,
		Text = CONFIG.PREMIUM and "Premium key without ads  ·  Join our Discord" or "Need help?  ·  Join our Discord",
	}, card)

	local function say(text, color)
		status.Text = text
		status.TextColor3 = color or DIM
	end
	say(firstText or "No key yet? Press Get Key, finish the steps in your browser, then paste the key.", firstBad and BAD or DIM)

	-- fits small phone screens and moves up while the phone keyboard is open
	local function fit()
		local cam = workspace.CurrentCamera
		local v = cam and cam.ViewportSize or Vector2.new(1280, 720)
		scale.Scale = math.clamp(math.min(v.X / 440, v.Y / 310), 0.6, 1.15)
	end
	local conns = {}
	local function on(signal, fn)
		table.insert(conns, signal:Connect(fn))
	end
	fit()
	if workspace.CurrentCamera then
		on(workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"), fit)
	end

	-- drag the window by any empty part of the card
	local dragFrom, startPos
	on(card.InputBegan, function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
			dragFrom, startPos = i.Position, card.Position
		end
	end)
	on(UserInputService.InputChanged, function(i)
		if dragFrom and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
			local d = i.Position - dragFrom
			card.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
		end
	end)
	on(UserInputService.InputEnded, function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
			dragFrom = nil
		end
	end)
	on(box.Focused, function()
		ring.Color = ORANGE
		if UserInputService.TouchEnabled then
			TweenService:Create(card, TweenInfo.new(0.2), { Position = UDim2.fromScale(0.5, 0.3) }):Play()
		end
	end)

	local busy, over = false, false
	local function finish(key)
		if over then
			return
		end
		over = true
		genv.AOKA_KEY_CLOSE = nil
		for _, c in ipairs(conns) do
			c:Disconnect()
		end
		gui:Destroy()
		result:Fire(key)
	end
	genv.AOKA_KEY_CLOSE = function()
		finish(nil)
	end

	local function check()
		if busy or over then
			return
		end
		local key = clean(box.Text)
		if key == "" then
			say("Paste your key first.", BAD)
			return
		end
		busy = true
		submitText.Text = "Checking..."
		say("Checking your key...")
		local state, info = checkKey(key)
		busy = false
		if over then
			return
		end
		submitText.Text = "Check Key"
		if state == "ok" then
			saveKey(key)
			say("Key accepted. Loading the hub...", GOOD)
			task.wait(0.4)
			finish(key)
		else
			say(info, BAD)
		end
	end
	on(submit.Activated, check)
	on(box.FocusLost, function(enter)
		ring.Color = Color3.fromRGB(58, 58, 66)
		if UserInputService.TouchEnabled then
			TweenService:Create(card, TweenInfo.new(0.2), { Position = UDim2.fromScale(0.5, 0.5) }):Play()
		end
		if enter then
			check()
		end
	end)

	local link, linkAt = nil, 0
	on(get.Activated, function()
		if busy or over then
			return
		end
		busy = true
		if not link or os.clock() - linkAt > 280 then -- the same link can be used again for five minutes
			get.Text = "Please wait..."
			say("Creating your key link...")
			local lib = sdk()
			local ok, url, err
			if lib then
				ok, url, err = pcall(lib.get_key_link)
			end
			if ok and type(url) == "string" and url ~= "" then
				link, linkAt = url, os.clock()
			else
				link = nil
				local why = tostring((ok and err) or (not ok and url) or "no answer")
				if why:lower():find("rate") then
					say("Too many links. Wait a few minutes and try again.", BAD)
				else
					say("Could not create a key link. Try again in a moment.", BAD)
				end
			end
		end
		busy = false
		if over then
			return
		end
		get.Text = "Get Key"
		if link then
			if copyText(link) then
				say("Link copied! Open it in your browser, finish the steps, then paste the key here.", GOOD)
			else
				box.Text = link
				say("Copy the link from the box above and open it in your browser.", GOOD)
			end
		end
	end)
	on(extra.Activated, function()
		if openDiscord() then
			say("Discord invite copied: " .. CONFIG.DISCORD, GOOD)
		else
			say("Join us: " .. CONFIG.DISCORD, GOOD)
		end
	end)
	on(close.Activated, function()
		finish(nil)
	end)

	gui.Parent = parent
	local key = result.Event:Wait()
	result:Destroy()
	return key
end

-- ---------------------------------------------------------------- start
-- unsupported game, or a game whose script is not on JNKIE yet: say so, no key window
if type(GAME) ~= "table" then
	toast(CONFIG.TITLE .. " does not support this game yet. Check our Discord for supported games.", 10)
	warn("[Aoka Store Hub] no hub for GameId " .. tostring(game.GameId))
	if current() then
		genv.AOKA_KEY_LOADER = nil
	end
	return
end
if not filled(GAME.SCRIPT_ID) then
	toast(tostring(GAME.NAME) .. " is coming soon. Check our Discord for updates.", 10)
	warn("[Aoka Store Hub] key loader: fill in the SCRIPT_ID of " .. tostring(GAME.NAME))
	if current() then
		genv.AOKA_KEY_LOADER = nil
	end
	return
end

local okCfg, missing = configured()
if not okCfg then
	toast("The loader is not set up yet: " .. tostring(missing), 10)
	warn("[Aoka Store Hub] key loader: fill in CONFIG." .. tostring(missing))
	return
end

-- a key given before the loader (Discord bot, own script) or the saved one: no window when it still works
local given = type(genv.SCRIPT_KEY) == "string" and clean(genv.SCRIPT_KEY) or ""
local key = given ~= "" and given or readKey()
local text, bad, again
if key then
	local state, info = checkKey(key)
	if not current() then
		return
	end
	if state == "ok" then
		saveKey(key)
	else
		text, bad = info, true
		if state == "bad" then
			forgetKey()
		else
			again = key -- no answer from the server: keep the key in the box for another try
		end
		genv.SCRIPT_KEY = nil
		key = nil
	end
end

while current() do
	if not key then
		key = openWindow(text, bad, again)
		if not key then
			return -- closed by the player
		end
	end
	local ok, why = startHub(key)
	if ok then
		return
	end
	warn("[Aoka Store Hub] " .. tostring(why))
	text, bad, again = "The hub could not be loaded. Try again in a moment.", true, key
	key = nil
end
