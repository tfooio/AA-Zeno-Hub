-- Key window for the Luarmor build. tools/build_bundle.py puts this at the top of the bundle; Luarmor runs the function
-- BEFORE its key check (its init macro), so it can set script_key. The function is NOT obfuscated (people can read it): no secrets here.
-- Rules of the macro: one per script, the function is a literal, no upvalues (everything it uses is declared inside it).
-- Flow: key already set (teleport re-run) or saved in Zeno Hub/key.txt and still valid -> no window. Expired / wrong -> window with the reason.
LRM_INIT_SCRIPT(function()
    local KEY_LINK, SCRIPT_ID = "__KEY_LINK__", "__SCRIPT_ID__"
    local FILE = "Zeno Hub/key.txt"
    local env = getgenv()
    local MSG = {
        KEY_EXPIRED = "That key has expired. Copy the link, get a new key and paste it here.",
        KEY_INCORRECT = "That key is wrong or was deleted.",
        KEY_INVALID = "That key is not valid.",
        KEY_BANNED = "That key is banned.",
        KEY_HWID_LOCKED = "That key is locked to another device. Reset it in the Discord, then try again.",
    }
    local function clean(k) return type(k) == "string" and (k:gsub("%s+", "")) or "" end
    local function use(k) env.script_key = k; script_key = k end
    local function save(k) pcall(function() if not isfolder("Zeno Hub") then makefolder("Zeno Hub") end writefile(FILE, k) end) end

    local api
    local function check(k) -- a status code; "ERROR" when Luarmor cannot be reached
        local ok, status = pcall(function()
            api = api or loadstring(game:HttpGet("https://sdkapi-public.luarmor.net/library.lua"))()
            api.script_id = SCRIPT_ID
            return api.check_key(k)
        end)
        return ok and type(status) == "table" and status.code or "ERROR"
    end

    local key = clean(env.script_key or script_key)
    if key == "" and isfile(FILE) then key = clean(readfile(FILE)) end
    local note
    if key ~= "" then
        local code = check(key)
        -- shortcut: any code that is not a plain key fault (valid, network error, wrong script id) lets Luarmor decide.
        if not MSG[code] then
            if code == "KEY_VALID" then save(key) end
            use(key)
            return
        end
        note = MSG[code]
        if code ~= "KEY_HWID_LOCKED" then pcall(delfile, FILE) end
    end

    local done, busy = false, false
    local gui = Instance.new("ScreenGui")
    gui.Name, gui.ResetOnSpawn, gui.DisplayOrder = "ZenoKey", false, 999
    gui.Parent = (gethui and gethui()) or game:GetService("CoreGui")
    local function corner(o, r) local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, r); c.Parent = o end
    local function make(class, props, parent)
        local o = Instance.new(class)
        for p, v in props do o[p] = v end
        o.Parent = parent
        return o
    end
    local ACCENT, MAIN, TEXT = Color3.fromRGB(240, 143, 181), Color3.fromRGB(26, 26, 38), Color3.fromRGB(235, 235, 245)
    local frame = make("Frame", { Size = UDim2.fromOffset(380, 210), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), BackgroundColor3 = Color3.fromRGB(16, 16, 24) }, gui)
    corner(frame, 12)
    local stroke = make("UIStroke", { Color = Color3.fromRGB(46, 46, 64), Thickness = 1 }, frame)
    make("TextLabel", { Text = "Zeno Hub", Font = Enum.Font.GothamBold, TextSize = 18, TextColor3 = TEXT, BackgroundTransparency = 1, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(16, 10), Size = UDim2.fromOffset(300, 28) }, frame)
    local close = make("TextButton", { Text = "X", Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = TEXT, BackgroundColor3 = MAIN, Position = UDim2.new(1, -40, 0, 10), Size = UDim2.fromOffset(28, 28) }, frame)
    corner(close, 8)
    local status = make("TextLabel", { Text = note or "Enter your key to start.", Font = Enum.Font.GothamMedium, TextSize = 13, TextWrapped = true, TextColor3 = note and Color3.fromRGB(255, 120, 120) or TEXT, BackgroundTransparency = 1, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Position = UDim2.fromOffset(16, 44), Size = UDim2.new(1, -32, 0, 36) }, frame)
    local box = make("TextBox", { Text = "", PlaceholderText = "Paste your key here", ClearTextOnFocus = false, Font = Enum.Font.GothamMedium, TextSize = 14, TextColor3 = TEXT, PlaceholderColor3 = Color3.fromRGB(130, 130, 150), BackgroundColor3 = MAIN, Position = UDim2.fromOffset(16, 88), Size = UDim2.new(1, -32, 0, 40) }, frame)
    corner(box, 8)
    local copy = make("TextButton", { Text = "Copy key link", Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = TEXT, BackgroundColor3 = MAIN, Position = UDim2.fromOffset(16, 150), Size = UDim2.new(0.5, -22, 0, 40) }, frame)
    corner(copy, 8)
    local submit = make("TextButton", { Text = "Submit", Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = Color3.fromRGB(16, 16, 24), BackgroundColor3 = ACCENT, Position = UDim2.new(0.5, 6, 0, 150), Size = UDim2.new(0.5, -22, 0, 40) }, frame)
    corner(submit, 8)

    copy.MouseButton1Click:Connect(function()
        local set = setclipboard or toclipboard
        if set then set(KEY_LINK) end
        copy.Text = set and "Copied! Open it in your browser" or KEY_LINK
        task.delay(3, function() copy.Text = "Copy key link" end)
    end)
    close.MouseButton1Click:Connect(function() done = true end)
    local function send()
        if busy then return end
        local k = clean(box.Text)
        if k == "" then return end
        busy = true
        status.Text, status.TextColor3 = "Checking...", TEXT
        local code = check(k)
        if MSG[code] then
            status.Text, status.TextColor3 = MSG[code], Color3.fromRGB(255, 120, 120)
            busy = false
            return
        end
        if code == "KEY_VALID" then save(k) end
        use(k)
        done = true
    end
    submit.MouseButton1Click:Connect(send)
    box.FocusLost:Connect(function(enter) if enter then send() end end)

    while not done do task.wait(0.1) end
    gui:Destroy()
end)
