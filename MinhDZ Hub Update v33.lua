--[=[
    MinhDZ Hub Update v33
    Modular Farm Level based on the supplied KaitunBF source; UI powered by the Zen Hub library with a MinhDZ compatibility adapter and custom snowfall overlay.

    Implemented features:
      * Farm Level with Kaitun-style Bring Mob grouping for up to five same-quest NPCs
      * Farm selector: Level / Bone / Cake Prince / Dough King with one Farm toggle
      * Independent ranged Melee/Sword Auto Click with adjustable 1-30 hit attempts per second
      * Auto Berry sweep for every available BerryBush in the current server
      * Auto Chest with strict 1-50 session cap, tagged chest discovery and per-Sea island rotation fallback
      * ESP for players, active berries and island locations
      * Zen Hub native window with scrollable pages, launcher toggle and RightControl visibility shortcut
      * Decorative snowfall overlay with an independent Settings toggle
      * Selectable weapon category; auto-equip runs only inside active farm workers
      * Portal-aware farm travel for Underwater City, Upper Skylands, Flamingo Mansion / Room, Cursed Ship and main Sea 3 portals, with safe flight fallback
      * Kaitun-style direct CFrame flight + persistent hover above the target
      * Auto Buso (Haki)
      * Single-target Auto Stats (Melee / Sword / Gun / Blox Fruit)
      * Live Status tab with current-server player roster
      * Shop navigator for current-server vendors
      * One-click Melee/Fighting Style purchase through visible teachers; missing teachers do not send purchase requests
      * Auto Buy All Beli swords and guns, including Legendary Sword Dealer and True Triple Katana purchase handlers
      * Stack Farm tab: independent Darkbeard / rip_indra / Dough King summon and farm controls, Auto Factory and Castle Raid
      * Current-server status indicators for Darkbeard, rip_indra and Dough King
      * Upgrade Race automation: Red -> Blue -> Yellow flowers for V2, then race-specific Arowe V3 tasks (Dragon/Draco excluded)
      * One-click Shop Redeem All using the 24-code list from the supplied KaitunBF reference
      * Auto Click attacks the nearest live NPC with the currently equipped Melee/Sword from a configurable distance
      * Farm Materials with a separate five-NPC Bring Mob controller copied from Farm Level behavior
      * Farm Boss with current-sea boss selector, single-boss mode and all-spawned-boss mode
      * Dashboard with author and update history
      * Remote Auto Random Fruit using the supplied Kaitun GachaClient flow
      * Independent Auto Store Fruit worker; it does not run as part of Random Fruit
      * Auto Buy Raid Chip, Auto Start Raid and autonomous five-island Auto Raid
      * Auto Island Travel with a current-Sea island selector and cancellable controlled flight
      * One-click Sea 1 / Sea 2 / Sea 3 travel requests; the game server validates unlock requirements
      * Auto Sea Travel progression toggle retained as a separate optional feature
      * Zen UI Small/Medium/Big window sizing

    Notes:
      * The hub UI is created without waiting for a Pirates/Marines team; startup and manual team joins use a serialized SetTeam request and verify Team replication.
      * All farm modes remain OFF until the user selects a mode and enables the Farm toggle.
      * Auto Click is OFF by default, runs independently from Farm, and requires an equipped Melee or Sword Tool.
      * Auto Chest stops when a known special item or a newly acquired Tool is detected; re-enable it manually after checking the item.
      * Auto Berry scans all tagged BerryBush instances in the current server and waits locally when none remain; it does not server-hop.
      * Auto Buso activates once per character spawn, only when Buso is not already active.
      * Selected weapon is equipped only while Farm Level or a special farm is active; manual weapon control is unrestricted when farming is OFF.
      * NoClip is automatically applied during controlled flight/hover and restored afterwards.
      * Disabling Farm Level cancels movement and removes only MinhDZ-owned NPC pull constraints; it never teleports NPCs back to saved positions.
      * When Farm Level has no live target, the character holds a fixed hover position until the next spawn; disabling Farm releases it.
      * Bring Mob is part of Farm Level and groups up to five same-quest NPCs; the first two form the stable hover/attack anchor pair.
      * Grouped NPCs are pulled toward one shared anchor using Kaitun-style BodyPosition; client physics ownership is capped at a finite 384-stud radius.
      * At most one ownership-gated initial CFrame correction is attempted per NPC; there are no repeated hard snaps or original-position teleports.
      * Bone and Cake farms are Third Sea modes. Dough King mode handles Cake/Elite Hunter prerequisites that can be resolved from the current server; God's Chalice and Sweet Chalice requirements still apply.
      * Farm Level and Farm Materials each own an independent five-NPC Bring Mob state; neither clears or replaces the other's NPC group.
      * Shop navigation uses visible NPCs; purchases stay in the game's official interaction flow.
      * Redeem All submits the supplied KaitunBF promo-code list serially through ReplicatedStorage.Remotes.Redeem; the server decides validity and prior redemption.
      * Auto Click uses the existing registered melee/sword hit pipeline; it does not equip a weapon and requires an already-equipped Melee or Sword Tool.
      * Material farm uses the same five-NPC Bring Mob algorithm with its own records, anchor, and watchdog; stopping Materials restores only its own brought NPCs.
      * Auto Chest cycles island checkpoints per Sea when no streamed-in chest remains nearby.
      * Boss summon workers require the corresponding in-game item and let the game server validate every summon.
      * Blue Flower day-server hops require an executor queue_on_teleport function and a reachable raw script URL; the script resumes after each hop and checks the new server's Lighting clock.
      * Race PvP tasks target eligible opposing players only; PvP must be enabled by the game.
]=]

--// Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local TeleportService = game:GetService("TeleportService")
local LocalPlayer = Players.LocalPlayer

--// Environment / re-execution cleanup
local ENV = (type(getgenv) == "function" and getgenv()) or _G
local previousHub = ENV.MinhDZBloxFruitsHub
if previousHub and type(previousHub.Unload) == "function" then
    -- v5.9 restored NPCs by teleporting them to their saved spawn CFrames on
    -- unload. Suppress only that stale teleport during an upgrade; preserve its
    -- normal cleanup of movers, Humanoid settings and collision flags.
    if type(previousHub.BroughtMobs) == "table" then
        for _, oldRecord in pairs(previousHub.BroughtMobs) do
            if type(oldRecord) == "table" then
                oldRecord.OriginalPivot = nil
                oldRecord.OriginalLinearVelocity = nil
                oldRecord.OriginalAngularVelocity = nil
            end
        end
    end
    pcall(previousHub.Unload)
end

--// Startup faction gate
-- The hub menu is created even before faction selection; join requests run separately.
-- Choose Pirates or Marines in Settings, or set ENV.MinhDZPreferredTeam before execution.
local STARTUP_PREFERRED_TEAM = ENV.MinhDZPreferredTeam
if STARTUP_PREFERRED_TEAM ~= "Pirates" and STARTUP_PREFERRED_TEAM ~= "Marines" then
    STARTUP_PREFERRED_TEAM = "Pirates"
end
local STARTUP_AUTO_JOIN_TEAM = ENV.MinhDZAutoJoinTeam ~= false

local function getCurrentTeamName()
    local team = LocalPlayer.Team
    return team and team.Name or nil
end

local function hasSelectedTeam()
    local teamName = getCurrentTeamName()
    return teamName == "Pirates" or teamName == "Marines"
end

-- Team selection is server-authoritative. Keep requests serialized, retry only
-- after the previous RemoteFunction call has returned, and verify the replicated
-- LocalPlayer.Team property instead of assuming InvokeServer means success.
local TeamJoinState = {
    InProgress = false,
    LastRequestedTeam = nil,
    LastResult = "Not requested",
    LastRequestAt = 0,
}

local function resolveTeamRemote(timeout)
    local deadline = os.clock() + math.max(0, tonumber(timeout) or 20)
    repeat
        local remotes = ReplicatedStorage:FindFirstChild("Remotes")
        local remote = remotes and remotes:FindFirstChild("CommF_")
        if remote and remote:IsA("RemoteFunction") then
            return remote
        end
        task.wait(0.2)
    until os.clock() >= deadline or hasSelectedTeam()
    return nil
end

local function requestTeamJoin(teamName, source, onComplete)
    if teamName ~= "Pirates" and teamName ~= "Marines" then
        return false, "Invalid team. Choose Pirates or Marines."
    end
    if hasSelectedTeam() then
        local current = getCurrentTeamName()
        return false, "Already assigned to " .. tostring(current) .. "; the game does not allow this hub to switch an active team."
    end
    if TeamJoinState.InProgress then
        return false, "A team join request is already running."
    end

    TeamJoinState.InProgress = true
    TeamJoinState.LastRequestedTeam = teamName
    TeamJoinState.LastRequestAt = os.clock()
    TeamJoinState.LastResult = "Waiting for CommF_"

    task.spawn(function()
        local function finish(success, message)
            TeamJoinState.InProgress = false
            TeamJoinState.LastResult = tostring(message)
            if success then
                print("[MinhDZ Hub] " .. tostring(message))
            else
                warn("[MinhDZ Hub] " .. tostring(message))
            end
            if type(onComplete) == "function" then
                pcall(onComplete, success == true, tostring(message))
            end
        end

        local remote = resolveTeamRemote(20)
        if hasSelectedTeam() then
            finish(true, "Joined " .. tostring(getCurrentTeamName()) .. ".")
            return
        end
        if not remote then
            finish(false, "CommF_ RemoteFunction was not available; no team request was sent.")
            return
        end

        for attempt = 1, 3 do
            if hasSelectedTeam() then
                finish(true, "Joined " .. tostring(getCurrentTeamName()) .. ".")
                return
            end

            local callFinished = false
            local callResult
            local callOk = false
            task.spawn(function()
                local packed = table.pack(pcall(function()
                    return remote:InvokeServer("SetTeam", teamName)
                end))
                callOk = packed[1] == true
                callResult = packed[2]
                callFinished = true
            end)

            -- Never stack repeated InvokeServer calls if the game remote stalls.
            local callDeadline = os.clock() + 10
            while not callFinished and os.clock() < callDeadline and not hasSelectedTeam() do
                task.wait(0.1)
            end

            if hasSelectedTeam() then
                finish(true, "Joined " .. tostring(getCurrentTeamName()) .. ".")
                return
            end
            if not callFinished then
                finish(false, "SetTeam request timed out. The game server did not answer CommF_; retry after the team selection screen is ready.")
                return
            end
            if not callOk then
                warn("[MinhDZ Hub] SetTeam attempt " .. tostring(attempt) .. " failed: " .. tostring(callResult))
            else
                print("[MinhDZ Hub] SetTeam attempt " .. tostring(attempt) .. " returned " .. tostring(callResult) .. "; waiting for Team replication.")
            end

            local replicationDeadline = os.clock() + 2.5
            while os.clock() < replicationDeadline and not hasSelectedTeam() do
                task.wait(0.1)
            end
            if hasSelectedTeam() then
                finish(true, "Joined " .. tostring(getCurrentTeamName()) .. ".")
                return
            end

            if attempt < 3 then
                task.wait(attempt * 1.25)
            end
        end

        finish(false, "The server did not assign " .. teamName .. ". Make sure the game is showing its team-selection screen; a selected team cannot be changed from this hub.")
    end)

    return true, "Team join request started for " .. teamName .. "."
end

local function waitForInitialGameReady(timeout)
    -- Only wait for the client itself, not Blox Fruits' optional DataLoaded marker.
    -- Some client builds never expose that marker as a child, which previously
    -- caused the script to return before the UI was constructed.
    local deadline = os.clock() + math.max(0, tonumber(timeout) or 0)
    while os.clock() < deadline do
        if game:IsLoaded() and LocalPlayer:FindFirstChildOfClass("PlayerGui") then
            return true
        end
        task.wait(0.2)
    end
    return game:IsLoaded() and LocalPlayer:FindFirstChildOfClass("PlayerGui") ~= nil
end

print("[MinhDZ Hub] Starting UI bootstrap...")
if not waitForInitialGameReady(20) then
    warn("[MinhDZ Hub] Client/PlayerGui readiness timed out; continuing with guarded UI startup.")
end

local startupPlayerGui = LocalPlayer:FindFirstChildOfClass("PlayerGui")
if not startupPlayerGui then
    startupPlayerGui = LocalPlayer:WaitForChild("PlayerGui", 15)
end

-- Team selection must not block UI creation. Start one serialized, verified
-- server request in the background; Settings also exposes manual join actions.
if STARTUP_AUTO_JOIN_TEAM and not hasSelectedTeam() then
    requestTeamJoin(STARTUP_PREFERRED_TEAM, "startup")
end

-- Do not wait for CharacterAdded here. Character-dependent helpers below are
-- nil-safe and retry when the character becomes available; a respawn must not
-- hold the entire UI behind a 45-second startup gate.

local Fluent, Window, Tabs, SnowFX, applyMenuScale

do

--// UI backend: Zen Hub library + MinhDZ compatibility adapter.
-- Reuse only the UI library from the supplied Zen Hub script. The unrelated
-- Zen gameplay core, FlowAuth payload, webhooks, Discord prompt and game logic
-- are intentionally not loaded. The old NEJI framework is removed entirely.
local ZEN_UI_LIBRARY_URL = "https://raw.githubusercontent.com/ghimireaniket31-max/Scripts/refs/heads/main/Library/raw%20(9).txt"
local ZEN_LOGO = "rbxassetid://87008228366461"

local zenLoadOk, zenLoadResult = pcall(function()
    assert(type(loadstring) == "function", "loadstring is unavailable in this executor")
    local source = game:HttpGet(ZEN_UI_LIBRARY_URL)
    assert(type(source) == "string" and #source > 1000, "Zen UI library download was empty")
    local loader, compileError = loadstring(source)
    assert(type(loader) == "function", tostring(compileError or "Zen UI library did not compile"))
    local library = loader()
    assert(type(library) == "table" and type(library.CreateWindow) == "function", "Zen UI library API is incompatible")

    local window = library:CreateWindow({
        Title = "MinhDZ Hub",
        Subtitle = "Blox Fruits | Update v33",
        Icon = ZEN_LOGO,
        Keybind = Enum.KeyCode.RightControl,
        ConfigurationSaving = { FolderName = "MinhDZHub" }
    })
    assert(window ~= nil, "Zen UI CreateWindow returned nil")
    pcall(function() window:SetToggleButton(true) end)
    pcall(function() window:SetToggleButtonIcon(ZEN_LOGO) end)
    return { Library = library, Window = window }
end)

if not zenLoadOk or type(zenLoadResult) ~= "table" then
    local reason = tostring(zenLoadResult)
    warn("[MinhDZ Hub] Zen UI could not be loaded: " .. reason)
    error("[MinhDZ Hub] Cannot start v33 because the Zen UI library is unavailable or incompatible. Check the library URL/network, then execute again.")
end

local useZenUI = true
local zenLibrary = zenLoadResult.Library
local zenWindow = zenLoadResult.Window
local nativeWindow = zenWindow
print("[MinhDZ Hub] Zen UI backend loaded; legacy NEJI UI removed")

Fluent = {
    Options = {},
    Unloaded = false,
    Library = zenLibrary
}

local function getMethod(object, methodName)
    local ok, method = pcall(function() return object and object[methodName] end)
    if ok and type(method) == "function" then return method end
    return nil
end

local function callUiMethod(owner, methodName, ...)
    local method = getMethod(owner, methodName)
    if not method then error("[MinhDZ Hub UI] Missing method: " .. tostring(methodName)) end
    local ok, result = pcall(method, owner, ...)
    if not ok then error("[MinhDZ Hub UI] " .. tostring(methodName) .. " failed: " .. tostring(result)) end
    return result
end

local function yieldUiBuild()
    task.wait(0.012)
end

local function normalizeDropdownValue(value)
    if type(value) == "table" then
        if value.Value ~= nil then value = value.Value
        elseif value.Title ~= nil then value = value.Title
        elseif value.Name ~= nil then value = value.Name
        elseif value[1] ~= nil then value = value[1]
        else return value end
    end
    if value == nil then return nil end
    return tostring(value)
end

local function makeControl(id, title, kind, nativeControl, initialValue, callback, normalizeValue)
    local control = {
        Native = nativeControl,
        Id = id,
        Title = title,
        Kind = kind,
        Value = initialValue,
        Visible = true,
        _SuppressNativeCallbackUntil = 0
    }

    local function dispatch(rawValue)
        if os.clock() <= (control._SuppressNativeCallbackUntil or 0) then return end
        local value = normalizeValue(rawValue)
        if value == nil then return end
        control.Value = value
        if type(callback) == "function" then
            local ok, err = pcall(callback, value)
            if not ok then warn("[MinhDZ Hub UI] Callback failed for " .. tostring(id) .. ": " .. tostring(err)) end
        end
    end

    function control:SetValue(rawValue)
        local value = normalizeValue(rawValue)
        if value == nil then return false end
        local setter = getMethod(self.Native, "Set") or getMethod(self.Native, "SetValue") or getMethod(self.Native, "SetState")
        self._SuppressNativeCallbackUntil = os.clock() + 0.35
        local setOk = false
        if setter then setOk = pcall(setter, self.Native, value, true) end
        self.Value = value
        if type(callback) == "function" then
            local ok, err = pcall(callback, value)
            if not ok then warn("[MinhDZ Hub UI] SetValue callback failed for " .. tostring(id) .. ": " .. tostring(err)) end
        end
        return setOk or true
    end

    function control:SetVisible(visible)
        self.Visible = visible == true
        local setter = getMethod(self.Native, "SetVisible") or getMethod(self.Native, "SetVisibility")
        if setter then
            pcall(setter, self.Native, self.Visible)
        elseif type(self.Native) == "table" then
            pcall(function() self.Native.Visible = self.Visible end)
        end
        return self
    end

    function control:Destroy()
        local destroy = getMethod(self.Native, "Destroy")
        if destroy then pcall(destroy, self.Native)
        elseif typeof(self.Native) == "Instance" then pcall(function() self.Native:Destroy() end) end
        self.Native = nil
    end

    control._Dispatch = dispatch
    return control
end

Window = {
    Native = nativeWindow,
    Root = { Visible = true },
    Minimized = false,
    Tabs = {}
}

function Window:AddTab(tabConfig)
    tabConfig = tabConfig or {}
    local title = tostring(tabConfig.Title or ("Tab " .. tostring(#self.Tabs + 1)))
    local page = callUiMethod(zenWindow, "Tab", { Name = title, Icon = tabConfig.Icon })
    if not page then error("[MinhDZ Hub UI] Could not create tab: " .. title) end
    yieldUiBuild()

    local tab = { Native = page, Title = title, CurrentSection = nil, Config = tabConfig }

    function tab:_EnsureGroup()
        if not self.CurrentSection then
            self.CurrentSection = callUiMethod(self.Native, "Groupbox", { Name = self.Title })
            yieldUiBuild()
        end
        return self.CurrentSection
    end

    function tab:CreateSection(sectionName)
        local sectionTitle = type(sectionName) == "table" and (sectionName.Title or sectionName.Name) or sectionName
        self.CurrentSection = callUiMethod(self.Native, "Groupbox", { Name = tostring(sectionTitle or self.Title) })
        yieldUiBuild()
        return self.CurrentSection or self.Native
    end
    tab.AddSection = tab.CreateSection
    function tab:EnsureSection() return self:_EnsureGroup() end

    local function makeNative(tabSelf, zenMethod, nejiMethod, config)
        local group = tabSelf:_EnsureGroup()
        return callUiMethod(group, zenMethod, config)
    end

    function tab:AddParagraph(rowConfig)
        rowConfig = rowConfig or {}
        local titleText = tostring(rowConfig.Title or "Information")
        local contentText = tostring(rowConfig.Content or "")
        local nativeControl = makeNative(self, "Paragraph", "CreateParagraph", {
            Name = titleText,
            Content = contentText,
            Description = rowConfig.Description
        })
        local wrapper = { Native = nativeControl, Title = titleText, Content = contentText }
        function wrapper:SetDesc(value)
            self.Content = tostring(value or "")
            local setter = getMethod(self.Native, "Set") or getMethod(self.Native, "SetDesc")
            if setter then
                pcall(setter, self.Native, self.Content)
            elseif type(self.Native) == "table" then
                pcall(function() self.Native.Content = self.Content end)
            end
        end
        function wrapper:SetTitle(value)
            self.Title = tostring(value or "Information")
            local setter = getMethod(self.Native, "SetTitle")
            if setter then pcall(setter, self.Native, self.Title) end
        end
        yieldUiBuild()
        return wrapper
    end

    function tab:AddToggle(id, rowConfig)
        rowConfig = rowConfig or {}
        local titleText = tostring(rowConfig.Title or id)
        local defaultValue = rowConfig.Default == true
        local control = makeControl(id, titleText, "toggle", nil, defaultValue, rowConfig.Callback, function(value) return value == true end)
        local nativeControl = makeNative(self, "Toggle", "CreateToggle", {
            Id = tostring(id), Name = titleText, Description = tostring(rowConfig.Description or ""),
            Default = defaultValue,
            Callback = function(value) control._Dispatch(value) end
        })
        control.Native = nativeControl
        Fluent.Options[id] = control
        yieldUiBuild()
        return control
    end

    function tab:AddButton(rowConfig)
        rowConfig = rowConfig or {}
        local titleText = tostring(rowConfig.Title or "Action")
        local callback = function(...)
            if type(rowConfig.Callback) == "function" then
                local ok, err = pcall(rowConfig.Callback, ...)
                if not ok then warn("[MinhDZ Hub UI] Button callback failed: " .. tostring(err)) end
            end
        end
        local nativeControl = makeNative(self, "Button", "CreateButton", {
            Name = titleText,
            Description = tostring(rowConfig.Description or ""),
            ButtonText = tostring(rowConfig.ButtonText or titleText),
            Callback = callback
        })
        yieldUiBuild()
        return nativeControl
    end

    function tab:AddDropdown(id, rowConfig)
        rowConfig = rowConfig or {}
        local titleText = tostring(rowConfig.Title or id)
        local sourceValues = rowConfig.Values or rowConfig.Options or {}
        local values = {}
        for _, item in ipairs(sourceValues) do
            local normalized = normalizeDropdownValue(item)
            if normalized ~= nil then table.insert(values, normalized) end
        end
        local defaultValue = rowConfig.Default
        if type(defaultValue) ~= "table" then defaultValue = normalizeDropdownValue(defaultValue) end
        if defaultValue == nil or (type(defaultValue) ~= "table" and #values > 0 and not table.find(values, defaultValue)) then
            defaultValue = values[1]
        end
        local control = makeControl(id, titleText, "dropdown", nil, defaultValue, rowConfig.Callback, normalizeDropdownValue)
        local nativeControl = makeNative(self, "Dropdown", "CreateDropdown", {
            Id = tostring(id), Name = titleText, Description = tostring(rowConfig.Description or ""),
            Options = values, Default = defaultValue, Multi = rowConfig.MultiSelect == true,
            Callback = function(value) control._Dispatch(value) end
        })
        control.Native = nativeControl
        Fluent.Options[id] = control
        yieldUiBuild()
        return control
    end

    function tab:AddSlider(id, rowConfig)
        rowConfig = rowConfig or {}
        local titleText = tostring(rowConfig.Title or id)
        local minimum = tonumber(rowConfig.Min) or 0
        local maximum = math.max(minimum, tonumber(rowConfig.Max) or 100)
        local rounding = math.clamp(tonumber(rowConfig.Rounding) or 0, 0, 4)
        local defaultValue = math.clamp(tonumber(rowConfig.Default) or minimum, minimum, maximum)
        local step = tonumber(rowConfig.Step) or (rounding > 0 and (10 ^ -rounding) or 1)
        local function normalizeSlider(value)
            local number = tonumber(value)
            if not number then return nil end
            number = math.clamp(number, minimum, maximum)
            if rounding > 0 then number = tonumber(string.format("%." .. tostring(rounding) .. "f", number)) or number
            else number = math.floor(number + 0.5) end
            return number
        end
        local control = makeControl(id, titleText, "slider", nil, defaultValue, rowConfig.Callback, normalizeSlider)
        local nativeControl = makeNative(self, "Slider", "CreateSlider", {
            Id = tostring(id), Name = titleText, Description = tostring(rowConfig.Description or ""),
            Min = minimum, Max = maximum, Default = defaultValue, Increment = step, Step = step,
            Rounding = rounding, Suffix = tostring(rowConfig.Suffix or ""),
            Callback = function(value) control._Dispatch(value) end
        })
        control.Native = nativeControl
        Fluent.Options[id] = control
        yieldUiBuild()
        return control
    end

    function tab:AddTextBox(id, rowConfig)
        rowConfig = rowConfig or {}
        local titleText = tostring(rowConfig.Title or id)
        local initialValue = tostring(rowConfig.Default or "")
        local control = makeControl(id, titleText, "textbox", nil, initialValue, rowConfig.Callback, function(value) return tostring(value or "") end)
        local nativeControl = makeNative(self, "Input", "CreateTextbox", {
            Id = tostring(id), Name = titleText, Description = tostring(rowConfig.Description or ""),
            Default = initialValue, Placeholder = tostring(rowConfig.PlaceholderText or rowConfig.Placeholder or "Enter value"),
            MaxLength = tonumber(rowConfig.MaxLength) or 128, ClearOnFocus = false,
            Live = rowConfig.Live == true, EnterOnly = rowConfig.EnterOnly == true,
            Callback = function(value) control._Dispatch(value) end
        })
        control.Native = nativeControl
        Fluent.Options[id] = control
        yieldUiBuild()
        return control
    end


    table.insert(self.Tabs, tab)
    return tab
end

function Window:Minimize(state)
    local nextState = state
    if nextState == nil then nextState = not self.Minimized end
    self.Minimized = nextState == true
    local method = getMethod(zenWindow, self.Minimized and "Close" or "Open")
    if method then return pcall(method, zenWindow) end
    return true
end

function Window:SelectTab(tabOrIndex)
    local tab = tabOrIndex
    if type(tabOrIndex) == "number" then tab = self.Tabs[tabOrIndex] end
    if type(tab) ~= "table" or not tab.Native then return false end
    local selectMethod = getMethod(tab.Native, "Select") or getMethod(tab.Native, "Open")
    if selectMethod then return pcall(selectMethod, tab.Native) end
    -- The Zen backend selects the first created tab automatically. Dashboard is first.
    return true
end

function Fluent:Notify(notification)
    if self.Unloaded then return end
    notification = notification or {}
    local title = tostring(notification.Title or "MinhDZ Hub")
    local content = tostring(notification.Content or notification.Description or "")
    local duration = tonumber(notification.Duration) or 4
    local ok = pcall(function()
        callUiMethod(zenWindow, "Notify", { Title = title, Content = content, Image = ZEN_LOGO, Duration = duration })
    end)
    if not ok then
        pcall(function() game:GetService("StarterGui"):SetCore("SendNotification", { Title = title, Text = content, Duration = duration }) end)
    end
end

function Fluent:Destroy()
    if self.Unloaded then return end
    self.Unloaded = true
    local destroy = getMethod(zenWindow, "Destroy") or getMethod(zenWindow, "Unload")
    if destroy then pcall(destroy, zenWindow) end
end

-- Custom snow overlay. Lightweight text flakes are non-interactive and can be
-- disabled from Settings; no ParticleEmitter or extra asset download is needed.
local function createSnowfall()
    local controller = { Enabled = true, Alive = true, Flakes = {} }
    local gui = Instance.new("ScreenGui")
    gui.Name = "MinhDZHubSnowfall"
    gui.ResetOnSpawn = false
    gui.IgnoreGuiInset = true
    gui.DisplayOrder = 9900
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    local parentOk = pcall(function()
        if type(gethui) == "function" then gui.Parent = gethui() end
    end)
    if not parentOk or not gui.Parent then
        local coreOk = pcall(function() gui.Parent = game:GetService("CoreGui") end)
        if not coreOk or not gui.Parent then gui.Parent = LocalPlayer:WaitForChild("PlayerGui") end
    end
    local canvas = Instance.new("Frame")
    canvas.Name = "SnowCanvas"
    canvas.Size = UDim2.fromScale(1, 1)
    canvas.BackgroundTransparency = 1
    canvas.Active = false
    canvas.Parent = gui
    local rng = Random.new()
    for index = 1, 20 do
        local flake = Instance.new("TextLabel")
        flake.Name = "Snowflake" .. index
        flake.BackgroundTransparency = 1
        flake.BorderSizePixel = 0
        flake.Active = false
        flake.Selectable = false
        flake.Font = Enum.Font.GothamBold
        flake.Text = (index % 3 == 0) and "✧" or "❄"
        flake.TextColor3 = Color3.fromRGB(225, 239, 255)
        flake.TextTransparency = rng:NextNumber(0.38, 0.66)
        flake.TextSize = rng:NextInteger(8, 15)
        flake.Size = UDim2.fromOffset(18, 18)
        flake.ZIndex = 4
        flake.Parent = canvas
        controller.Flakes[index] = {
            Object = flake,
            X = rng:NextNumber(0, 1),
            Y = rng:NextNumber(0, 1),
            Speed = rng:NextNumber(0.035, 0.11),
            Drift = rng:NextNumber(-0.018, 0.018),
            Phase = rng:NextNumber(0, math.pi * 2)
        }
        flake.Position = UDim2.fromScale(controller.Flakes[index].X, controller.Flakes[index].Y)
    end
    function controller:SetEnabled(enabled)
        self.Enabled = enabled == true
        gui.Enabled = self.Enabled
    end
    function controller:Destroy()
        self.Alive = false
        if self.Connection then self.Connection:Disconnect(); self.Connection = nil end
        if gui then gui:Destroy() end
    end
    controller.Connection = RunService.RenderStepped:Connect(function(dt)
        if not controller.Alive or not controller.Enabled or not gui.Parent then return end
        local width = math.max(1, canvas.AbsoluteSize.X)
        for _, item in ipairs(controller.Flakes) do
            item.Y = item.Y + item.Speed * math.min(dt, 0.1)
            item.X = item.X + item.Drift * math.min(dt, 0.1) + math.sin(os.clock() * 0.8 + item.Phase) * 0.00012
            if item.Y > 1.04 then
                item.Y = -0.04
                item.X = rng:NextNumber(0, 1)
            end
            if item.X < -0.03 then item.X = 1.02 elseif item.X > 1.03 then item.X = -0.02 end
            item.Object.Position = UDim2.fromScale(item.X, item.Y)
        end
    end)
    return controller
end

SnowFX = createSnowfall()

local DashboardTab = Window:AddTab({ Title = "Dashboard", Icon = "layout-dashboard" })
local ShopTab = Window:AddTab({ Title = "Shop", Icon = "shopping-bag" })
local StatusTab = Window:AddTab({ Title = "Server", Icon = "server" })
local CharacterTab = Window:AddTab({ Title = "Character", Icon = "user-round" })
local SettingsTab = Window:AddTab({ Title = "Settings", Icon = "settings" })
local SkillsTab = Window:AddTab({ Title = "Skills", Icon = "zap" })
local FarmingTab = Window:AddTab({ Title = "Farming", Icon = "swords" })
local StackFarmTab = Window:AddTab({ Title = "Stack Farm", Icon = "layers" })
local FarmOtherTab = Window:AddTab({ Title = "Farm Other", Icon = "package" })
local RaceUpgradeTab = Window:AddTab({ Title = "Upgrade Race", Icon = "award" })
local TravelTab = Window:AddTab({ Title = "Travel", Icon = "map-pinned" })
local ESPTab = Window:AddTab({ Title = "ESP", Icon = "eye" })
local RaidTab = Window:AddTab({ Title = "Raid & Random Fruit", Icon = "radio-tower" })
Tabs = {
    Dashboard = DashboardTab,
    Shop = ShopTab,
    Travel = TravelTab,
    Status = StatusTab,
    Stats = CharacterTab,
    Utility = CharacterTab,
    Skills = SkillsTab,
    Settings = SettingsTab,
    Farming = FarmingTab,
    StackFarm = StackFarmTab,
    FarmOther = FarmOtherTab,
    RaceUpgrade = RaceUpgradeTab,
    Raid = RaidTab,
    ESP = ESPTab
}

Tabs.Dashboard:AddParagraph({
    Title = "MinhDZ Hub Update v33",
    Content = "Zen Hub visual interface with RightControl toggle button and decorative snowfall. Motor Studio was removed as requested. Farm controls remain OFF until enabled."
})
Tabs.Dashboard:AddParagraph({
    Title = "Update v33 | Changelog",
    Content = "UI: replaced the previous NEJI interface with the Zen Hub visual library and MinhDZ compatibility adapter; added lightweight falling snow with a Settings toggle; removed the Motor Studio/car tab and its viewer code. Only the Zen UI library is reused; Zen gameplay core, FlowAuth/key payload, webhooks, Discord prompt and unrelated game features are not loaded. Travel: current-Sea island dropdown, cancellable Auto Travel and one-click Sea 1/2/3 travel remain included.\nDeveloper: dev: P.Minh (2012)"
})

-- Lightweight overlay host for the chest-amount dialog only.
-- The selected UI backend owns the main hub window; this overlay hosts the chest dialog.
local OverlayGui = Instance.new("ScreenGui")
OverlayGui.Name = "MinhDZHubOverlay"
OverlayGui.ResetOnSpawn = false
OverlayGui.IgnoreGuiInset = true
OverlayGui.DisplayOrder = 100000
OverlayGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

local overlayParent
pcall(function() overlayParent = game:GetService("CoreGui") end)
local parentedToCoreGui = false
if overlayParent then
    parentedToCoreGui = pcall(function() OverlayGui.Parent = overlayParent end)
end
if not parentedToCoreGui then
    OverlayGui.Parent = LocalPlayer:WaitForChild("PlayerGui")
end

applyMenuScale = function(sizeName)
    local sizeByName = {
        Small = Vector2.new(700, 540),
        Medium = Vector2.new(780, 620),
        Big = Vector2.new(880, 700)
    }
    local targetSize = sizeByName[sizeName] or sizeByName.Medium
    if useZenUI then
        local scaleByName = { Small = 0.82, Medium = 1, Big = 1.16 }
        return pcall(function() callUiMethod(zenWindow, "SetUIScale", scaleByName[sizeName] or 1) end)
    end
    local ok = pcall(function()
        nativeWindow.BaseSize = targetSize
        nativeWindow:_Layout()
    end)
    return ok
end

end -- scoped UI initialization

-- The selected UI backend binds RightControl in CreateWindow; no second hotkey connection.
local menuHotkeyConnection = nil

--// Game remotes / modules used by the source script
-- Game remotes are resolved lazily. Waiting for these before building the tabs
-- used to leave an empty hub forever when one game remote streamed in late.
local missingRemoteWarnings = {}
local function warnMissingRemote(name)
    if missingRemoteWarnings[name] then return end
    missingRemoteWarnings[name] = true
    warn("[MinhDZ Hub] Remote not ready yet: " .. tostring(name) .. ". The UI will remain available and retry on the next use.")
end

local RemotesFolder = {}
function RemotesFolder:FindFirstChild(name)
    local folder = ReplicatedStorage:FindFirstChild("Remotes")
    return folder and folder:FindFirstChild(name) or nil
end
function RemotesFolder:WaitForChild(name, timeout)
    local folder = ReplicatedStorage:FindFirstChild("Remotes")
    if not folder then
        folder = ReplicatedStorage:WaitForChild("Remotes", tonumber(timeout) or 0)
    end
    if not folder then return nil end
    return folder:FindFirstChild(name) or folder:WaitForChild(name, tonumber(timeout) or 0)
end

local CommF = {}
function CommF:InvokeServer(...)
    local folder = ReplicatedStorage:FindFirstChild("Remotes")
    local remote = folder and folder:FindFirstChild("CommF_")
    if not remote or not remote:IsA("RemoteFunction") then
        warnMissingRemote("ReplicatedStorage.Remotes.CommF_")
        return nil
    end
    return remote:InvokeServer(...)
end

local function fireNetRemote(name, ...)
    local modules = ReplicatedStorage:FindFirstChild("Modules")
    local net = modules and modules:FindFirstChild("Net")
    local remote = net and net:FindFirstChild(name)
    if not remote or not remote:IsA("RemoteEvent") then
        warnMissingRemote("ReplicatedStorage.Modules.Net." .. name)
        return false
    end
    remote:FireServer(...)
    return true
end

local RegisterAttack = {
    FireServer = function(_, ...)
        return fireNetRemote("RE/RegisterAttack", ...)
    end
}
local RegisterHit = {
    FireServer = function(_, ...)
        return fireNetRemote("RE/RegisterHit", ...)
    end
}

local GlobalModule
local function getGlobalModule()
    if not GlobalModule then
        pcall(function()
            GlobalModule = require(ReplicatedStorage:WaitForChild("Global", 10))
        end)
    end
    return GlobalModule
end

local QuestModule
local GuideModule
local function getQuestModule()
    if not QuestModule then
        local questModule = ReplicatedStorage:WaitForChild("Quests", 10)
        if not questModule then return nil end
        local ok, result = pcall(require, questModule)
        if ok and type(result) == "table" then
            QuestModule = result
        end
    end
    return QuestModule
end

local function getGuideModule()
    if not GuideModule then
        local guideModule = ReplicatedStorage:WaitForChild("GuideModule", 10)
        if not guideModule then return nil end
        local ok, result = pcall(require, guideModule)
        if ok and type(result) == "table" then
            GuideModule = result
        end
    end
    return GuideModule
end

--// State
local Hub = {
    Unloading = false,
    UIReady = false,
    FruitStoreCooldowns = setmetatable({}, { __mode = "k" }),
    ChestRewardCacheAt = -math.huge,
    ChestRewardCacheValue = nil,
    FruitStoreBusy = false,
    Features = {
        FarmLevel = { Enabled = false, Token = 0 },
        SpecialFarm = { Enabled = false, Token = 0 },
        MaterialFarm = { Enabled = false, Token = 0 },
        BossFarm = { Enabled = false, Token = 0 },
        BossFarmAll = { Enabled = false, Token = 0 },
        StackDarkbeardSummon = { Enabled = false, Token = 0 },
        StackDarkbeardFarm = { Enabled = false, Token = 0 },
        StackIndraSummon = { Enabled = false, Token = 0 },
        StackIndraFarm = { Enabled = false, Token = 0 },
        StackDoughSummon = { Enabled = false, Token = 0 },
        StackDoughFarm = { Enabled = false, Token = 0 },
        AutoFactory = { Enabled = false, Token = 0 },
        AutoPirateRaid = { Enabled = false, Token = 0 },
        MeleePurchase = { Enabled = false, Token = 0 },
        AutoBuyAllBeliWeapons = { Enabled = false, Token = 0 },
        RaceUpgrade = { Enabled = false, Token = 0 },
        AutoClick = { Enabled = false, Token = 0 },
        AutoChest = { Enabled = false, Token = 0 },
        AutoBerry = { Enabled = false, Token = 0 },
        ESPPlayers = { Enabled = false, Token = 0 },
        ESPBerry = { Enabled = false, Token = 0 },
        ESPIslands = { Enabled = false, Token = 0 },
        AutoBuso = { Enabled = false, Token = 0 },
        AutoStats = { Enabled = false, Token = 0 },
        AutoSeaTravel = { Enabled = false, Token = 0 },
        AutoIslandTravel = { Enabled = false, Token = 0 },
        ShopTravel = { Enabled = false, Token = 0 },
        AutoRandomFruit = { Enabled = false, Token = 0 },
        AutoStoreFruit = { Enabled = false, Token = 0 },
        AutoBuyRaidChip = { Enabled = false, Token = 0 },
        AutoStartRaid = { Enabled = false, Token = 0 },
        AutoRaid = { Enabled = false, Token = 0 }
    },
    Settings = {
        FlightSpeed = 250,
        NoClipEnabled = true,
        AttackHeight = 18,
        AttackInterval = 0.18,
        BringPairRadius = 220,
        WeaponCategory = "Melee",
        AutoStatCategory = "Melee",
        FruitSkill = "Z",
        PreferredTeam = STARTUP_PREFERRED_TEAM,
        AutoJoinTeam = STARTUP_AUTO_JOIN_TEAM,
        ShopVendor = "Blox Fruit Dealer",
        SelectedMeleeStyle = "Dark Step",
        RaceResumeUrl = tostring(ENV.MinhDZRaceResumeUrl or ""),
        SelectedFarmMode = "Farm Level",
        ClicksPerSecond = 20,
        AutoClickRange = 45,
        SelectedMaterial = "Scrap Metal",
        SelectedBoss = "The Gorilla King",
        SelectedTravelIsland = nil,
        RaidChipType = "Ice",
        UseStoredFruitForRaidChip = false,
        ChestTargetCount = 5,
        StopOnChestReward = true,
        MenuSize = "Medium",
    },
    Status = "Ready",
    LastFarmQuestStart = 0,
    -- Keeps the accepted objective available when a game update changes quest GUI labels.
    PendingLevelQuest = nil,
    LastSeaTravel = 0,
    LastSeaCheck = 0,
    BusoCharacter = nil,
    BusoCharacterReadyAt = 0,
    BusoAttemptedCharacter = nil,
    LastEquipCheck = 0,
    LastStatAllocation = 0,
    LastCakeSpawnerCall = 0,
    LastDoughNpcCall = 0,
    LastEliteHunterCall = 0,
    ChestCollectedCount = 0,
    ChestPending = nil,
    ChestPausedItem = nil,
    RedeemRunning = false,
    MeleePurchaseBusy = false,
    BeliBuyIndex = 1,
    BeliBuyAttempts = 0,
    StackSummonCooldowns = {},
    LastIndraAuraAttempt = 0,
    RaceV3Progress = { Human = {}, Pvp = {}, ChestCount = 0, ChestPending = nil },
    RaceHopPending = false,
    LastRaceHopAt = 0,
    RaceStatusText = "Off",
    LastAutoClickAt = 0,
    ChestStopReason = nil,
    ChestRunId = 0,
    ChestCountedInstances = setmetatable({}, { __mode = "k" }),
    ChestIslandSea = nil,
    ChestIslandIndex = nil,
    ChestIslandPending = nil,
    ChestIslandArrivedAt = 0,
    ChestKnownTools = setmetatable({}, { __mode = "k" }),
    BerryWaitingNotified = false,
    AutoStatFailureCount = 0,
    MismatchCount = 0,
    QuestGuiFallback = { At = -math.huge, Mob = nil, Title = nil, Progress = 0, Maximum = 0 },
    MovementToken = 0,
    FarmPortalRoute = nil,
    MovementObjects = {},
    SavedCollision = {},
    NoClipParts = {},
    NoClipConnection = nil,
    NoClipRemovingConnection = nil,
    NoClipStepConnection = nil,
    NoClipCharacter = nil,
    Hover = { Connection = nil, Position = nil, Gyro = nil, TargetRoot = nil, SecondTargetRoot = nil, AnchorPosition = nil, Character = nil, Humanoid = nil, AutoRotate = nil },
    FarmTarget = nil,
    BroughtMobs = setmetatable({}, { __mode = "k" }),
    BringControlStatus = "not active",
    UnresponsiveFarmTargets = setmetatable({}, { __mode = "k" }),
    FarmTargetWatch = { Model = nil, LastHealth = nil, LastDamageAt = 0 },
    FarmTargetWatchers = setmetatable({}, { __mode = "k" }),
    ActiveFarmPair = nil,
    RaidState = {
        Busy = false,
        NextRandomFruitAt = 0,
        NextStoreFruitAt = 0,
        NextChipAttemptAt = 0,
        LastStartAttempt = 0,
        LastActiveRaid = false,
        IslandIndex = 0,
        EmptySince = nil,
        LastStatusAt = 0,
        LastTimerCheckAt = 0,
        TimerActive = false
    }
}

-- Farm Level keeps its original Bring Mob records. Materials gets a separate
-- controller state while using the exact same selection/pull/restore algorithm.
-- This prevents a material worker from clearing or re-anchoring Farm Level data.
Hub.EnemyModelCache = { Folder = nil, Models = {}, At = -math.huge, AddedConnection = nil, RemovedConnection = nil }
Hub.NearestFarmTargetCache = { Name = nil, Model = nil, At = -math.huge, PlayerPosition = nil }
Hub.QuestGiverCache = {}

Hub.BringControllers = {
    FarmLevel = {
        BroughtMobs = Hub.BroughtMobs,
        ActiveFarmPair = nil,
        BringControlStatus = "not active",
        TargetWatchers = Hub.FarmTargetWatchers,
        UnresponsiveTargets = Hub.UnresponsiveFarmTargets,
        RetryAfter = setmetatable({}, { __mode = "k" })
    },
    MaterialFarm = {
        BroughtMobs = setmetatable({}, { __mode = "k" }),
        ActiveFarmPair = nil,
        BringControlStatus = "not active",
        TargetWatchers = setmetatable({}, { __mode = "k" }),
        UnresponsiveTargets = setmetatable({}, { __mode = "k" }),
        RetryAfter = setmetatable({}, { __mode = "k" })
    }
}

function Hub.GetBringController(controllerName)
    local key = controllerName or "FarmLevel"
    return Hub.BringControllers[key] or Hub.BringControllers.FarmLevel
end

ENV.MinhDZBloxFruitsHub = Hub

local function notify(title, content, duration)
    pcall(function()
        Fluent:Notify({
            Title = title,
            Content = content,
            Duration = duration or 4
        })
    end)
end

local function setStatus(message)
    message = tostring(message)
    if Hub.Status ~= message then
        Hub.Status = message
        print("[MinhDZ Hub] " .. Hub.Status)
        local lower = message:lower()
        if lower:find("error", 1, true)
            or lower:find("unavailable", 1, true)
            or lower:find("not found", 1, true)
            or lower:find("no level quest", 1, true)
            or lower:find("rejected", 1, true) then
            notify("MinhDZ Hub diagnostics", message, 6)
        end
    end
end

local function isFeatureActive(name, token)
    local feature = Hub.Features[name]
    return feature ~= nil
        and feature.Enabled
        and feature.Token == token
        and not Hub.Unloading
        and not Fluent.Unloaded
end

--// Character helpers
local function getCharacter()
    return LocalPlayer.Character
end

local function getHumanoid()
    local character = getCharacter()
    return character and character:FindFirstChildOfClass("Humanoid")
end

local function getRoot()
    local character = getCharacter()
    return character and character:FindFirstChild("HumanoidRootPart")
end

local SPECIAL_CHEST_ITEM_NAMES = {
    fistofdarkness = "Fist of Darkness",
    godschalice = "God's Chalice",
    sweetchalice = "Sweet Chalice",
    redkey = "Red Key",
    hallowessence = "Hallow Essence",
    librarykey = "Library Key",
    hellfiretorch = "Hellfire Torch"
}

function Hub.NormalizeInventoryItemName(value)
    return tostring(value or ""):lower():gsub("[^%w]", "")
end

local function getInventoryContainers()
    local containers = {}
    local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
    local character = getCharacter()
    if backpack then table.insert(containers, backpack) end
    if character then table.insert(containers, character) end
    return containers
end

local function getHeldSpecialChestItem()
    local containers = getInventoryContainers()
    for _, container in ipairs(containers) do
        if container then
            -- Inventory Tools are direct children of Backpack/Character. Avoid
            -- recursively traversing every descendant several times per second.
            for _, item in ipairs(container:GetChildren()) do
                if item:IsA("Tool") then
                    local displayName = SPECIAL_CHEST_ITEM_NAMES[Hub.NormalizeInventoryItemName(item.Name)]
                    if displayName then
                        return displayName
                    end
                end
            end
        end
    end
    return nil
end

function Hub.SnapshotChestTools()
    Hub.ChestRewardCacheAt = -math.huge
    Hub.ChestRewardCacheValue = nil
    local known = setmetatable({}, { __mode = "k" })
    local containers = getInventoryContainers()
    for _, container in ipairs(containers) do
        if container then
            for _, item in ipairs(container:GetChildren()) do
                if item:IsA("Tool") then
                    known[item] = true
                end
            end
        end
    end
    Hub.ChestKnownTools = known
end

function Hub.GetChestRewardStopReason()
    if not Hub.Settings.StopOnChestReward then
        return nil
    end

    local now = os.clock()
    if now - Hub.ChestRewardCacheAt < 0.3 then
        return Hub.ChestRewardCacheValue
    end
    Hub.ChestRewardCacheAt = now

    local specialItem = getHeldSpecialChestItem()
    if specialItem then
        Hub.ChestRewardCacheValue = specialItem
        return specialItem
    end

    local containers = getInventoryContainers()
    for _, container in ipairs(containers) do
        if container then
            -- Tools are direct children of Backpack/Character in the normal inventory
            -- hierarchy; avoiding a recursive traversal here removes a per-frame hotspot.
            for _, item in ipairs(container:GetChildren()) do
                if item:IsA("Tool") and not Hub.ChestKnownTools[item] then
                    Hub.ChestKnownTools[item] = true
                    Hub.ChestRewardCacheValue = item.Name
                    return item.Name
                end
            end
        end
    end
    Hub.ChestRewardCacheValue = nil
    return nil
end

local function getPlayerLevel()
    local data = LocalPlayer:FindFirstChild("Data")
    local level = data and data:FindFirstChild("Level")
    return level and tonumber(level.Value) or nil
end

local function getSeaIndex()
    local mapAttribute = workspace:GetAttribute("MAP")
    if mapAttribute == "Sea1" then
        return 1
    elseif mapAttribute == "Sea2" then
        return 2
    elseif mapAttribute == "Sea3" then
        return 3
    end

    -- Same PlaceId fallback table used by the supplied KaitunBF script.
    local placeMap = {
        [2753915549] = 1,
        [79091703265657] = 2,
        [4442272183] = 2,
        [100117331123089] = 3,
        [7449423635] = 3
    }
    return placeMap[game.PlaceId] or 1
end

local function stripLevelSuffix(name)
    local value = tostring(name or "")
    value = value:gsub("%s*%[Lv%.?%s*%d+%]%s*", "")
    value = value:gsub("^%s+", ""):gsub("%s+$", "")
    return value
end

local function normalizeMobName(name)
    local value = stripLevelSuffix(name)
    value = value:gsub("^%s*[Dd][Ee][Ff][Ee][Aa][Tt]%s+%d+%s+", "")
    value = value:gsub("%s*%(%s*%d+%s*/%s*%d+%s*%)%s*$", "")
    value = value:gsub("^%s+", ""):gsub("%s+$", "")
    if value == "Military Soldiers" then
        value = "Military Soldier"
    end
    return value
end

local function mobNamesMatch(left, right)
    if not left or not right then
        return false
    end
    local a = normalizeMobName(left):lower()
    local b = normalizeMobName(right):lower()
    if a == b then
        return true
    end
    if #a > 1 and a:sub(-1) == "s" and a:sub(-2) ~= "ss" then
        a = a:sub(1, -2)
    end
    if #b > 1 and b:sub(-1) == "s" and b:sub(-2) ~= "ss" then
        b = b:sub(1, -2)
    end
    return a == b
end

--// Quest selection: follows the level/quest selection pattern in KaitunBF.
local BLACKLISTED_QUESTS = {
    BartiloQuest = true,
    CitizenQuest = true,
    Trainees = true,
    MarineQuest = true
}

Hub.QuestSelectionCache = { Key = nil, Quest = nil, Error = nil }
local function selectQuestForLevel(level, sea)
    local cacheKey = tostring(sea) .. ":" .. tostring(level)
    if Hub.QuestSelectionCache.Key == cacheKey then
        return Hub.QuestSelectionCache.Quest, Hub.QuestSelectionCache.Error
    end

    local quests = getQuestModule()
    if not quests then
        return nil, "ReplicatedStorage.Quests is unavailable"
    end

    local effectiveLevel = level
    if sea == 1 and effectiveLevel >= 700 then
        effectiveLevel = 699
    elseif sea == 2 and effectiveLevel >= 1500 then
        effectiveLevel = 1499
    end

    local best = nil
    local bestRequirement = -1

    for questId, stages in pairs(quests) do
        if not BLACKLISTED_QUESTS[questId] and type(stages) == "table" then
            for stageId, stage in pairs(stages) do
                local requiredLevel = tonumber(stage.LevelReq)
                local tasks = type(stage.Task) == "table" and stage.Task or nil

                if requiredLevel and tasks and requiredLevel <= effectiveLevel and requiredLevel >= bestRequirement then
                    for mobName, amount in pairs(tasks) do
                        local numericAmount = tonumber(amount) or 0
                        local normalizedName = normalizeMobName(mobName)
                        if numericAmount > 1
                            and normalizedName ~= "Gladiator"
                            and normalizedName ~= "Factory Staff" then
                            bestRequirement = requiredLevel
                            best = {
                                QuestId = questId,
                                StageId = stageId,
                                MobName = normalizedName,
                                LevelReq = requiredLevel,
                                QuestName = stage.Name
                            }
                        end
                    end
                end
            end
        end
    end

    if not best then
        local cacheError = "No level quest found for the current sea/level"
        Hub.QuestSelectionCache.Key = cacheKey
        Hub.QuestSelectionCache.Quest = nil
        Hub.QuestSelectionCache.Error = cacheError
        return nil, cacheError
    end

    Hub.QuestSelectionCache.Key = cacheKey
    Hub.QuestSelectionCache.Quest = best
    Hub.QuestSelectionCache.Error = nil
    return best
end

--// Resolve quest-giver CFrame from GuideModule.Data.NPCList (same source data as KaitunBF).
local function getObjectCFrame(object)
    if typeof(object) == "CFrame" then
        return object
    elseif typeof(object) == "Vector3" then
        return CFrame.new(object)
    end
    if typeof(object) ~= "Instance" then
        return nil
    end
    if object:IsA("BasePart") then
        return object.CFrame
    elseif object:IsA("Attachment") then
        return object.WorldCFrame
    elseif object:IsA("Model") then
        local ok, pivot = pcall(function()
            return object:GetPivot()
        end)
        if ok then
            return pivot
        end
    end
    local ok, cframe = pcall(function()
        return object.CFrame
    end)
    return ok and typeof(cframe) == "CFrame" and cframe or nil
end

local function getQuestGiverCFrame(requiredLevel)
    local cached = Hub.QuestGiverCache[tonumber(requiredLevel)]
    if cached then
        return cached
    end

    local guide = getGuideModule()
    local npcList = guide and guide.Data and guide.Data.NPCList
    if type(npcList) ~= "table" then
        return nil
    end

    for npcObject, npcInfo in pairs(npcList) do
        if type(npcInfo) == "table" and type(npcInfo.Levels) == "table" then
            for _, levelValue in ipairs(npcInfo.Levels) do
                if tonumber(levelValue) == tonumber(requiredLevel) then
                    local npcCFrame = getObjectCFrame(npcObject)
                    if not npcCFrame then
                        npcCFrame = getObjectCFrame(npcInfo.CFrame or npcInfo.NPC or npcInfo.Position)
                    end
                    if npcCFrame then
                        Hub.QuestGiverCache[tonumber(requiredLevel)] = npcCFrame
                        return npcCFrame
                    end
                end
            end
        end
    end
    return nil
end

--// Current quest parser. Mirrors KaitunBF's TrackedQuestFrame/Main.Quest
-- paths and includes a visible-label fallback for minor GUI layout changes.
local function parseQuestMob(text)
    if type(text) ~= "string" or text == "" then
        return nil
    end

    local value = text:gsub("[\r\n]+", " ")
    -- Quest text is not always the first phrase in the label (some UI builds
    -- prepend a heading). Extract the objective wherever it appears.
    local objective = value:match("[Dd][Ee][Ff][Ee][Aa][Tt]%s+%d+%s+(.+)")
    if objective then
        value = objective
    else
        value = value:gsub("^%s*[Dd][Ee][Ff][Ee][Aa][Tt]%s*%d*%s*", "")
    end
    value = value:gsub("%s*%(%s*%d+%s*/%s*%d+%s*%)%s*$", "")
    value = value:gsub("%s+%d+%s*/%s*%d+%s*$", "")
    value = value:gsub("^%s*%d+%s+", "")
    value = value:gsub("^%s*%[(.-)%]%s*$", "%1")
    value = value:gsub("^%s+", ""):gsub("%s+$", "")
    value = value:gsub("^[Mm]il%.?%s*[Ss]oldier.*", "Military Soldier")
    value = value:gsub("^[Mm]il%.?%s*[Ss]py.*", "Military Spy")

    if value == "" then
        return nil
    end
    return normalizeMobName(value)
end

local function readActiveQuestUncached()
    local playerGui = LocalPlayer:FindFirstChild("PlayerGui")
    if not playerGui then
        return nil, nil, 0, 0
    end

    local tracked = playerGui:FindFirstChild("TrackedQuestFrame")
    if tracked and tracked.Enabled then
        local frame = tracked:FindFirstChild("Frame", true)
        if frame then
            local header = frame:FindFirstChild("header", true)
            local headerLabel = header and (header:FindFirstChild("textLabel", true)
                or header:FindFirstChildWhichIsA("TextLabel", true))
            local description = frame:FindFirstChild("description", true)
            local descriptionLabel = description and (description:IsA("TextLabel") and description
                or description:FindFirstChildWhichIsA("TextLabel", true))
            local progressLabel = frame:FindFirstChild("progress", true)
            local progressText = progressLabel and progressLabel:IsA("TextLabel") and progressLabel.Text or ""
            local headerText = headerLabel and headerLabel.Text or ""
            local descriptionText = descriptionLabel and descriptionLabel.Text
                or (description and description:IsA("TextLabel") and description.Text)
                or ""
            local headerHasObjective = headerText:lower():find("defeat", 1, true) ~= nil
            local titleText = headerHasObjective and headerText or descriptionText
            if titleText == "" then
                titleText = headerText
            end
            local mob = parseQuestMob(titleText)
            local current, maximum = 0, 0
            local cur, max = progressText:match("(%d+)%s*/%s*(%d+)")
            if not cur then
                cur, max = titleText:match("(%d+)%s*/%s*(%d+)")
            end
            current, maximum = tonumber(cur) or 0, tonumber(max) or 0
            if mob then
                return mob, titleText, current, maximum
            end
        end
    end

    local main = playerGui:FindFirstChild("Main")
    local questFrame = main and main:FindFirstChild("Quest", true)
    if questFrame and questFrame.Visible then
        local titleFolder = questFrame:FindFirstChild("QuestTitle", true)
        local title = titleFolder and (titleFolder:FindFirstChild("Title", true)
            or titleFolder:FindFirstChildWhichIsA("TextLabel", true))
        local titleText = title and title.Text or ""
        local mob = parseQuestMob(titleText)
        local cur, max = titleText:match("%((%d+)%s*/%s*(%d+)%)")
        if not cur then
            cur, max = titleText:match("(%d+)%s*/%s*(%d+)")
        end
        if mob then
            return mob, titleText, tonumber(cur) or 0, tonumber(max) or 0
        end
    end

    -- Throttled compatibility fallback: some Blox Fruits builds place the
    -- active quest text under a different GUI branch. The old full scan ran on
    -- every farm tick and caused FPS drops; this version scans at most once per
    -- 0.9 seconds and caches both hits and misses.
    local fallback = Hub.QuestGuiFallback
    local now = os.clock()
    if now - fallback.At < 0.9 then
        return fallback.Mob, fallback.Title, fallback.Progress, fallback.Maximum
    end

    fallback.At = now
    fallback.Mob = nil
    fallback.Title = nil
    fallback.Progress = 0
    fallback.Maximum = 0

    local function isQuestTextVisible(element)
        local current = element
        while current do
            if current:IsA("GuiObject") and not current.Visible then
                return false
            end
            if current:IsA("ScreenGui") and not current.Enabled then
                return false
            end
            current = current.Parent
        end
        return true
    end

    -- The quest panel can be nested differently by game updates. Only inspect
    -- text controls, stop at the first valid "Defeat N ..." title, and cap the
    -- number of inspected descendants as an additional safety bound.
    local descendants = playerGui:GetDescendants()
    local inspected = 0
    for _, node in ipairs(descendants) do
        inspected = inspected + 1
        if inspected > 2500 then
            break
        end
        if (node:IsA("TextLabel") or node:IsA("TextButton") or node:IsA("TextBox"))
            and isQuestTextVisible(node) then
            local labelText = node.Text
            if type(labelText) == "string" and labelText:lower():find("defeat", 1, true) then
                local objectiveText = labelText:match("[Dd][Ee][Ff][Ee][Aa][Tt]%s+%d+[^\r\n]*") or labelText
                local mob = parseQuestMob(objectiveText)
                if mob then
                    local cur, max = objectiveText:match("%((%d+)%s*/%s*(%d+)%)")
                    if not cur then
                        cur, max = objectiveText:match("(%d+)%s*/%s*(%d+)")
                    end
                    fallback.Mob = mob
                    fallback.Title = objectiveText
                    fallback.Progress = tonumber(cur) or 0
                    fallback.Maximum = tonumber(max) or 0
                    break
                end
            end
        end
    end

    return fallback.Mob, fallback.Title, fallback.Progress, fallback.Maximum
end

local questReadCache = {
    At = -math.huge,
    Mob = nil,
    Title = nil,
    Progress = 0,
    Maximum = 0
}

local function readActiveQuest()
    local now = os.clock()
    if now - questReadCache.At < 0.35 then
        return questReadCache.Mob, questReadCache.Title,
            questReadCache.Progress, questReadCache.Maximum
    end

    questReadCache.At = now
    questReadCache.Mob, questReadCache.Title,
        questReadCache.Progress, questReadCache.Maximum = readActiveQuestUncached()
    return questReadCache.Mob, questReadCache.Title,
        questReadCache.Progress, questReadCache.Maximum
end

--// Movement: direct CFrame flight with bounded speed-limited Heartbeat steps.
local function restoreCollision()
    for part, originalValue in pairs(Hub.SavedCollision) do
        if part and part.Parent then
            pcall(function()
                part.CanCollide = originalValue
            end)
        end
    end
    table.clear(Hub.SavedCollision)
    table.clear(Hub.NoClipParts)
end

local function removeNoClipPart(part, restoreOriginal)
    if not part then
        return
    end

    local originalValue = Hub.SavedCollision[part]
    if restoreOriginal and originalValue ~= nil and part.Parent then
        pcall(function()
            part.CanCollide = originalValue
        end)
    end
    Hub.SavedCollision[part] = nil

    local parts = Hub.NoClipParts
    for index = #parts, 1, -1 do
        if parts[index] == part then
            table.remove(parts, index)
            break
        end
    end
end

local function disableCollisionForPart(part)
    if not part or not part:IsA("BasePart") then
        return
    end

    -- Save the pre-NoClip value once. The cached array lets the physics-step
    -- guard re-apply CanCollide=false without scanning the entire character.
    if Hub.SavedCollision[part] == nil then
        Hub.SavedCollision[part] = part.CanCollide
        table.insert(Hub.NoClipParts, part)
    end
    if part.CanCollide then
        part.CanCollide = false
    end
end

local function disableCollisionForCharacter(character)
    if not character or not Hub.Settings.NoClipEnabled then
        return
    end

    if Hub.NoClipCharacter ~= character then
        if Hub.NoClipConnection then
            pcall(function() Hub.NoClipConnection:Disconnect() end)
            Hub.NoClipConnection = nil
        end
        if Hub.NoClipRemovingConnection then
            pcall(function() Hub.NoClipRemovingConnection:Disconnect() end)
            Hub.NoClipRemovingConnection = nil
        end
        if Hub.NoClipStepConnection then
            pcall(function() Hub.NoClipStepConnection:Disconnect() end)
            Hub.NoClipStepConnection = nil
        end

        restoreCollision()
        Hub.NoClipCharacter = character

        -- One initial scan per character spawn; later parts are tracked by signals.
        for _, descendant in ipairs(character:GetDescendants()) do
            disableCollisionForPart(descendant)
        end
    end

    if not Hub.NoClipConnection then
        Hub.NoClipConnection = character.DescendantAdded:Connect(function(descendant)
            if Hub.NoClipCharacter == character and Hub.Settings.NoClipEnabled then
                disableCollisionForPart(descendant)
            end
        end)
    end

    if not Hub.NoClipRemovingConnection then
        Hub.NoClipRemovingConnection = character.DescendantRemoving:Connect(function(descendant)
            if descendant:IsA("BasePart") then
                removeNoClipPart(descendant, true)
            end
        end)
    end

    -- The old build re-scanned GetDescendants() on every Stepped event. This
    -- keeps the same anti-wall behavior while iterating only cached BaseParts.
    if not Hub.NoClipStepConnection then
        Hub.NoClipStepConnection = RunService.Stepped:Connect(function()
            if not Hub.Settings.NoClipEnabled or Hub.NoClipCharacter ~= character
                or getCharacter() ~= character then
                return
            end

            local parts = Hub.NoClipParts
            for index = #parts, 1, -1 do
                local part = parts[index]
                if part and part.Parent and part:IsDescendantOf(character) then
                    if part.CanCollide then
                        part.CanCollide = false
                    end
                else
                    -- If an accessory/part was detached without its own removal
                    -- event, restore its saved collision value before dropping it.
                    removeNoClipPart(part, true)
                end
            end
        end)
    end
end

local function stopNoClip()
    if Hub.NoClipConnection then
        pcall(function() Hub.NoClipConnection:Disconnect() end)
        Hub.NoClipConnection = nil
    end
    if Hub.NoClipRemovingConnection then
        pcall(function() Hub.NoClipRemovingConnection:Disconnect() end)
        Hub.NoClipRemovingConnection = nil
    end
    if Hub.NoClipStepConnection then
        pcall(function() Hub.NoClipStepConnection:Disconnect() end)
        Hub.NoClipStepConnection = nil
    end
    Hub.NoClipCharacter = nil
    restoreCollision()
end

local function destroyMovementObjects()
    for _, object in pairs(Hub.MovementObjects) do
        if object and object.Parent then
            pcall(function() object:Destroy() end)
        end
    end
    table.clear(Hub.MovementObjects)
end

local function stopHover()
    local hover = Hub.Hover
    if hover.Connection then
        pcall(function() hover.Connection:Disconnect() end)
        hover.Connection = nil
    end
    for _, object in pairs({ hover.Position, hover.Gyro }) do
        if object and object.Parent then
            pcall(function() object:Destroy() end)
        end
    end
    if hover.Humanoid and hover.Humanoid.Parent and hover.AutoRotate ~= nil then
        pcall(function() hover.Humanoid.AutoRotate = hover.AutoRotate end)
    end
    hover.Position = nil
    hover.Gyro = nil
    stopNoClip()
    hover.TargetRoot = nil
    hover.SecondTargetRoot = nil
    hover.AnchorPosition = nil
    hover.AnchorPosition = nil
    hover.Character = nil
    hover.Humanoid = nil
    hover.AutoRotate = nil
end

local function stopMovement()
    Hub.MovementToken = Hub.MovementToken + 1
    destroyMovementObjects()
    stopNoClip()
    local root = getRoot()
    if root then
        root.AssemblyLinearVelocity = Vector3.zero
        root.AssemblyAngularVelocity = Vector3.zero
    end
end

local function moveTo(targetCFrame, farmToken, featureName)
    featureName = featureName or "FarmLevel"
    if typeof(targetCFrame) ~= "CFrame" then
        return false
    end

    stopHover()
    Hub.MovementToken = Hub.MovementToken + 1
    local movementToken = Hub.MovementToken
    local character = getCharacter()
    local humanoid = getHumanoid()
    local root = getRoot()
    if not character or not humanoid or humanoid.Health <= 0 or not root then
        return false
    end

    destroyMovementObjects()
    disableCollisionForCharacter(character)

    -- Kaitun's supplied TweenController uses a direct CFrame step on Heartbeat,
    -- rather than a BodyPosition chasing a moving target. Its default is 275;
    -- Main uses 250 (about 9% slower) while retaining the same 50..325 range.
    local flightSpeed = math.clamp(tonumber(Hub.Settings.FlightSpeed) or 250, 50, 325)
    local targetPosition = targetCFrame.Position
    local initialDistance = (root.Position - targetPosition).Magnitude
    if initialDistance < 6 then
        stopNoClip()
        return true
    end

    -- Match Kaitun's zero-velocity float support, with a hub-owned name so cleanup
    -- never touches a float object created by another script.
    local floatForce = Instance.new("BodyVelocity")
    floatForce.Name = "MinhDZKaitunFloat"
    floatForce.MaxForce = Vector3.new(100000, 100000, 100000)
    floatForce.Velocity = Vector3.zero
    floatForce.P = 10000
    floatForce.Parent = root
    Hub.MovementObjects.Float = floatForce

    if humanoid.FloorMaterial ~= Enum.Material.Air then
        pcall(function()
            humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
        end)
    end
    humanoid.PlatformStand = false

    local movementCharacter = character
    local movementHumanoid = humanoid
    local currentSpeed = flightSpeed
    local lastSpeedRecoveryAt = 0
    local lastExpectedPosition = root.Position
    local startedAt = os.clock()
    local moveTimeout = math.clamp((initialDistance / flightSpeed) * 2.5 + 20, 20, 300)
    local reachedTarget = false

    while true do
        if not isFeatureActive(featureName, farmToken) or movementToken ~= Hub.MovementToken then
            break
        end
        if featureName == "AutoChest" then
            local detectedItem = Hub.GetChestRewardStopReason()
            if detectedItem then
                Hub.ChestStopReason = detectedItem
                setStatus("Auto Chest | special item detected: " .. detectedItem)
                break
            end
        end
        if os.clock() - startedAt > moveTimeout then
            setStatus("Flight timed out; movement was stopped safely")
            break
        end

        local liveCharacter = getCharacter()
        local liveHumanoid = getHumanoid()
        local liveRoot = getRoot()
        if liveCharacter ~= movementCharacter or not liveHumanoid or liveHumanoid.Health <= 0
            or not liveRoot or liveRoot ~= root or root.Anchored or not floatForce.Parent then
            break
        end

        local dt = RunService.Heartbeat:Wait()
        dt = math.max(0, math.min(tonumber(dt) or 0, 0.1))
        local currentPosition = root.Position
        if Hub.FarmPortalRoute and (currentPosition - lastExpectedPosition).Magnitude > 2500 then
            -- A physical portal can move the character while this tween is still
            -- running. Stop steering toward the old-world entry; the router below
            -- verifies the landing before continuing to the actual farm target.
            break
        end
        local offset = targetPosition - currentPosition
        local remainingDistance = offset.Magnitude

        if remainingDistance <= 2.5 then
            root.CFrame = targetCFrame
            root.AssemblyLinearVelocity = Vector3.zero
            root.AssemblyAngularVelocity = Vector3.zero
            reachedTarget = true
            break
        end

        -- Directly ported speed recovery behavior from Kaitun:
        -- large corrections temporarily reduce speed; otherwise it ramps back up.
        if (currentPosition - lastExpectedPosition).Magnitude > 40 then
            currentSpeed = math.max(120, currentSpeed * 0.7)
            lastSpeedRecoveryAt = os.clock() + 3
        elseif os.clock() >= lastSpeedRecoveryAt then
            currentSpeed = math.min(flightSpeed, currentSpeed * 1.08)
            lastSpeedRecoveryAt = os.clock() + 1.5
        end

        local stepDistance = math.min(currentSpeed * dt, 18, remainingDistance)
        if stepDistance > 0 and remainingDistance > 0 then
            local nextPosition = currentPosition + offset.Unit * stepDistance
            root.CFrame = CFrame.new(nextPosition) * targetCFrame.Rotation
            root.AssemblyLinearVelocity = Vector3.zero
            root.AssemblyAngularVelocity = Vector3.zero
            lastExpectedPosition = nextPosition
        end
    end

    destroyMovementObjects()
    if movementHumanoid and movementHumanoid.Parent then
        pcall(function()
            movementHumanoid.PlatformStand = false
        end)
    end
    if movementToken == Hub.MovementToken then
        stopNoClip()
    end
    return reachedTarget and isFeatureActive(featureName, farmToken) and movementToken == Hub.MovementToken
end

--// Shared Farming travel router.
-- Farm workers use the game's own entrance routes when a target lives behind a
-- map portal. If a route is unavailable in a future game update, normal flight
-- remains the final fallback so no farm worker gets stranded.
local FARM_PORTAL_ROUTES = {
    {
        Name = "Underwater City Whirlpool",
        Sea = 1,
        TargetCenter = Vector3.new(61163.8516, 11.6797, 1819.7842),
        TargetRadius = 9000,
        Mode = "Touch",
        Entry = CFrame.new(3893.9531, 5.3990, -1893.4851),
        Landing = Vector3.new(61163.8516, 11.6797, 1819.7842),
        LandingRadius = 6500,
        SkipRadius = 5000
    },
    {
        Name = "Upper Skylands entrance",
        Sea = 1,
        TargetCenter = Vector3.new(-4607.8228, 872.5425, -1667.5569),
        TargetRadius = 3000,
        Mode = "Request",
        Landing = Vector3.new(-4607.8228, 872.5425, -1667.5569),
        LandingRadius = 1600,
        SkipRadius = 1800
    },
    {
        Name = "Upper Skylands Sky 2 entrance",
        Sea = 1,
        TargetCenter = Vector3.new(-7894.6177, 5547.1416, -380.2912),
        TargetRadius = 2800,
        Mode = "Request",
        Landing = Vector3.new(-7894.6177, 5547.1416, -380.2912),
        LandingRadius = 1800,
        SkipRadius = 2000
    },
    {
        Name = "Flamingo Mansion portal",
        Sea = 2,
        TargetCenter = Vector3.new(-317, 331, 597),
        TargetRadius = 2600,
        Mode = "Request",
        Landing = Vector3.new(-317, 331, 597),
        LandingRadius = 1500,
        SkipRadius = 1800
    },
    {
        Name = "Flamingo Room portal",
        Sea = 2,
        TargetCenter = Vector3.new(2284.9121, 15.1520, 905.4829),
        TargetRadius = 2400,
        Mode = "Request",
        Landing = Vector3.new(2284.9121, 15.1520, 905.4829),
        LandingRadius = 1500,
        SkipRadius = 1800
    },
    {
        Name = "Cursed Ship entrance",
        Sea = 2,
        TargetCenter = Vector3.new(923.2125, 126.9760, 32852.8320),
        TargetRadius = 6500,
        Mode = "Request",
        Landing = Vector3.new(923.2125, 126.9760, 32852.8320),
        LandingRadius = 1800,
        SkipRadius = 2200
    },
    {
        Name = "Hydra Island portal",
        Sea = 3,
        TargetCenter = Vector3.new(5756, 610, -282),
        TargetRadius = 4200,
        Mode = "Request",
        Landing = Vector3.new(5742.96, 613.97, -283.69),
        LandingRadius = 2100,
        SkipRadius = 2500
    },
    {
        Name = "Floating Turtle Mansion portal",
        Sea = 3,
        TargetCenter = Vector3.new(-12471, 374, -7551),
        TargetRadius = 5000,
        Mode = "Request",
        Landing = Vector3.new(-12463.60, 378.33, -7466.08),
        LandingRadius = 2400,
        SkipRadius = 2700
    },
    {
        Name = "Castle on the Sea portal",
        Sea = 3,
        TargetCenter = Vector3.new(-5092, 315, -3130),
        TargetRadius = 3500,
        Mode = "Request",
        Landing = Vector3.new(-5089.66, 318.50, -3146.13),
        LandingRadius = 1800,
        SkipRadius = 2200
    }
}

local function moveFarmTo(targetCFrame, farmToken, featureName)
    featureName = featureName or "FarmLevel"
    if typeof(targetCFrame) ~= "CFrame" then
        return false
    end

    local root = getRoot()
    if not root then
        return false
    end

    local route = nil
    local sea = getSeaIndex()
    for _, candidate in ipairs(FARM_PORTAL_ROUTES) do
        if candidate.Sea == sea
            and (targetCFrame.Position - candidate.TargetCenter).Magnitude <= candidate.TargetRadius then
            route = candidate
            break
        end
    end

    if not route or (root.Position - route.Landing).Magnitude <= route.SkipRadius then
        return moveTo(targetCFrame, farmToken, featureName)
    end
    if not isFeatureActive(featureName, farmToken) then
        return false
    end

    local function waitForLanding(timeout)
        local deadline = os.clock() + timeout
        repeat
            if not isFeatureActive(featureName, farmToken) then
                return false
            end
            local liveRoot = getRoot()
            if liveRoot and (liveRoot.Position - route.Landing).Magnitude <= route.LandingRadius then
                return true
            end
            task.wait(0.12)
        until os.clock() >= deadline
        return false
    end

    local portalUsed = false
    setStatus("Farming | taking portal: " .. route.Name)

    if route.Mode == "Touch" and route.Entry then
        local entryReached = (root.Position - route.Entry.Position).Magnitude <= 8
        if not entryReached then
            Hub.FarmPortalRoute = route
            entryReached = moveTo(route.Entry, farmToken, featureName)
            Hub.FarmPortalRoute = nil
        end
        -- Check even when the approach tween was interrupted: the character may
        -- already have been transported by the physical trigger mid-flight.
        portalUsed = waitForLanding(3.5)
    end

    Hub.FarmPortalRoute = nil
    if not portalUsed then
        local requestPosition = route.Landing
        local requestOk = pcall(function()
            CommF:InvokeServer("requestEntrance", requestPosition)
        end)
        if requestOk then
            portalUsed = waitForLanding(3.0)
        end
    end

    if not isFeatureActive(featureName, farmToken) then
        return false
    end

    if portalUsed then
        local liveRoot = getRoot()
        if liveRoot and (liveRoot.Position - targetCFrame.Position).Magnitude <= 7 then
            return true
        end
        setStatus("Farming | portal reached: " .. route.Name .. " | moving to target")
        return moveTo(targetCFrame, farmToken, featureName)
    end

    setStatus("Farming | portal unavailable: " .. route.Name .. " | using normal flight")
    return moveTo(targetCFrame, farmToken, featureName)
end

local function startHoverAboveTarget(targetRoot, farmToken, secondTargetRoot, featureName)
    featureName = featureName or "FarmLevel"
    local character = getCharacter()
    local humanoid = getHumanoid()
    local playerRoot = getRoot()
    if not targetRoot or not targetRoot.Parent or not character or not humanoid or humanoid.Health <= 0 or not playerRoot then
        stopHover()
        return false
    end

    local hover = Hub.Hover
    if hover.TargetRoot == targetRoot and hover.SecondTargetRoot == secondTargetRoot
        and hover.Character == character and hover.Connection then
        return true
    end

    stopHover()
    disableCollisionForCharacter(character)
    local positionMover = Instance.new("BodyPosition")
    positionMover.Name = "MinhDZFarmHoverPosition"
    positionMover.MaxForce = Vector3.new(2e7, 2e7, 2e7)
    positionMover.P = 18000
    positionMover.D = 1800
    positionMover.Position = targetRoot.Position + Vector3.new(0, Hub.Settings.AttackHeight, 0)
    positionMover.Parent = playerRoot

    local gyro = Instance.new("BodyGyro")
    gyro.Name = "MinhDZFarmHoverOrientation"
    gyro.MaxTorque = Vector3.new(2e7, 2e7, 2e7)
    gyro.P = 15000
    gyro.D = 1400
    gyro.CFrame = CFrame.lookAt(playerRoot.Position, targetRoot.Position)
    gyro.Parent = playerRoot

    hover.Position = positionMover
    hover.Gyro = gyro
    hover.TargetRoot = targetRoot
    hover.SecondTargetRoot = secondTargetRoot
    hover.Character = character
    hover.Humanoid = humanoid
    hover.AutoRotate = humanoid.AutoRotate
    humanoid.AutoRotate = false

    hover.Connection = RunService.Heartbeat:Connect(function()
        if not isFeatureActive(featureName, farmToken)
            or not positionMover.Parent
            or not gyro.Parent then
            stopHover()
            return
        end

        local liveCharacter = getCharacter()
        local liveRoot = getRoot()
        local liveHumanoid = getHumanoid()
        if liveCharacter ~= character or not liveRoot or not liveHumanoid or liveHumanoid.Health <= 0 then
            stopHover()
            return
        end

        local targetModel = targetRoot.Parent
        local targetHumanoid = targetModel and targetModel:FindFirstChildOfClass("Humanoid")
        if not targetModel or not targetRoot:IsDescendantOf(workspace)
            or not targetHumanoid or targetHumanoid.Health <= 0 then
            -- Convert target hover into a fixed hover without destroying the mover.
            -- This prevents even a brief fall between the last kill and respawn wait.
            hover.AnchorPosition = hover.AnchorPosition or positionMover.Position
            hover.TargetRoot = nil
            hover.SecondTargetRoot = nil
            positionMover.Position = hover.AnchorPosition
            gyro.CFrame = CFrame.lookAt(liveRoot.Position, hover.AnchorPosition + Vector3.new(0, -4, -8))
            return
        end

        if hover.AnchorPosition then
            positionMover.Position = hover.AnchorPosition
            gyro.CFrame = CFrame.lookAt(liveRoot.Position, hover.AnchorPosition + Vector3.new(0, -4, -8))
            return
        end

        local targetPosition = targetRoot.Position
        if secondTargetRoot and secondTargetRoot.Parent and secondTargetRoot:IsDescendantOf(workspace) then
            local secondHumanoid = secondTargetRoot.Parent:FindFirstChildOfClass("Humanoid")
            if secondHumanoid and secondHumanoid.Health > 0 then
                targetPosition = (targetPosition + secondTargetRoot.Position) * 0.5
            end
        end
        local height = math.clamp(tonumber(Hub.Settings.AttackHeight) or 18, 8, 60)
        positionMover.Position = targetPosition + Vector3.new(0, height, 0)
        gyro.CFrame = CFrame.lookAt(liveRoot.Position, targetPosition)
    end)
    return true
end

-- Hold a stable position during the respawn gap. Unlike target hover, this
-- controller does not depend on a living NPC and stays active until Farm stops.
function Hub.StartHoverAtPosition(worldPosition, farmToken, featureName)
    featureName = featureName or "FarmLevel"
    if typeof(worldPosition) ~= "Vector3" then
        return false
    end

    local character = getCharacter()
    local humanoid = getHumanoid()
    local playerRoot = getRoot()
    if not character or not humanoid or humanoid.Health <= 0 or not playerRoot then
        stopHover()
        return false
    end

    local hover = Hub.Hover
    if hover.AnchorPosition and hover.Character == character and hover.Connection
        and hover.Position and hover.Position.Parent and hover.Gyro and hover.Gyro.Parent then
        hover.AnchorPosition = worldPosition
        hover.Position.Position = worldPosition
        return true
    end

    stopHover()
    disableCollisionForCharacter(character)

    local positionMover = Instance.new("BodyPosition")
    positionMover.Name = "MinhDZFarmRespawnHoverPosition"
    positionMover.MaxForce = Vector3.new(2e7, 2e7, 2e7)
    positionMover.P = 18000
    positionMover.D = 1800
    positionMover.Position = worldPosition
    positionMover.Parent = playerRoot

    local gyro = Instance.new("BodyGyro")
    gyro.Name = "MinhDZFarmRespawnHoverOrientation"
    gyro.MaxTorque = Vector3.new(2e7, 2e7, 2e7)
    gyro.P = 15000
    gyro.D = 1400
    gyro.CFrame = CFrame.lookAt(playerRoot.Position, worldPosition + Vector3.new(0, -4, -8))
    gyro.Parent = playerRoot

    hover.Position = positionMover
    hover.Gyro = gyro
    hover.TargetRoot = nil
    hover.SecondTargetRoot = nil
    hover.AnchorPosition = worldPosition
    hover.Character = character
    hover.Humanoid = humanoid
    hover.AutoRotate = humanoid.AutoRotate
    humanoid.AutoRotate = false

    hover.Connection = RunService.Heartbeat:Connect(function()
        if not isFeatureActive(featureName, farmToken)
            or not positionMover.Parent
            or not gyro.Parent then
            stopHover()
            return
        end

        local liveCharacter = getCharacter()
        local liveRoot = getRoot()
        local liveHumanoid = getHumanoid()
        if liveCharacter ~= character or not liveRoot or not liveHumanoid or liveHumanoid.Health <= 0 then
            stopHover()
            return
        end

        positionMover.Position = hover.AnchorPosition or worldPosition
        local lookPosition = positionMover.Position + Vector3.new(0, -4, -8)
        gyro.CFrame = CFrame.lookAt(liveRoot.Position, lookPosition)
    end)
    return true
end

--// Enemy helpers
function Hub.GetCachedEnemyModels()
    local now = os.clock()
    local folder = workspace:FindFirstChild("Enemies")
    local cache = Hub.EnemyModelCache

    if not folder then
        if cache.AddedConnection then pcall(function() cache.AddedConnection:Disconnect() end) end
        if cache.RemovedConnection then pcall(function() cache.RemovedConnection:Disconnect() end) end
        cache.Folder = nil
        cache.Models = {}
        cache.At = now
        cache.AddedConnection = nil
        cache.RemovedConnection = nil
        return {}, nil
    end

    if cache.Folder ~= folder then
        if cache.AddedConnection then pcall(function() cache.AddedConnection:Disconnect() end) end
        if cache.RemovedConnection then pcall(function() cache.RemovedConnection:Disconnect() end) end
        cache.Folder = folder
        local function invalidateSnapshot()
            cache.At = -math.huge
            if Hub.NearestFarmTargetCache then
                Hub.NearestFarmTargetCache.At = -math.huge
            end
        end
        cache.AddedConnection = folder.ChildAdded:Connect(invalidateSnapshot)
        cache.RemovedConnection = folder.ChildRemoved:Connect(invalidateSnapshot)
        cache.At = -math.huge
    end

    -- ChildAdded/ChildRemoved invalidates immediately; this slower refresh is a
    -- fallback for executor/game edge cases where hierarchy events are missed.
    if now - cache.At >= 1.0 then
        cache.Models = folder:GetChildren()
        cache.At = now
    end
    return cache.Models, folder
end

local function findNearestQuestMob(mobName)
    local playerRoot = getRoot()
    local models, enemies = Hub.GetCachedEnemyModels()
    if not enemies or not playerRoot then
        return nil
    end

    local now = os.clock()
    local normalizedName = normalizeMobName(mobName)
    local cached = Hub.NearestFarmTargetCache
    if cached.Name == normalizedName and now - cached.At < 0.30
        and cached.PlayerPosition
        and (playerRoot.Position - cached.PlayerPosition).Magnitude < 100 then
        if cached.Model == nil then
            return nil
        end
        if cached.Model.Parent == enemies then
            local cachedHumanoid = cached.Model:FindFirstChildOfClass("Humanoid")
            local cachedRoot = cached.Model:FindFirstChild("HumanoidRootPart")
            local ignoredUntil = Hub.UnresponsiveFarmTargets[cached.Model]
            if cachedHumanoid and cachedRoot and cachedHumanoid.Health > 0
                and (not ignoredUntil or ignoredUntil <= now) then
                return cached.Model
            end
        end
    end

    local closest, closestDistance = nil, math.huge
    for _, model in ipairs(models) do
        if model.Parent == enemies and mobNamesMatch(model.Name, mobName) then
            local humanoid = model:FindFirstChildOfClass("Humanoid")
            local root = model:FindFirstChild("HumanoidRootPart")
            local ignoredUntil = Hub.UnresponsiveFarmTargets[model]
            if humanoid and root and humanoid.Health > 0
                and (not ignoredUntil or ignoredUntil <= now) then
                if ignoredUntil then
                    Hub.UnresponsiveFarmTargets[model] = nil
                end
                local distance = (root.Position - playerRoot.Position).Magnitude
                if distance < closestDistance then
                    closest = model
                    closestDistance = distance
                end
            end
        end
    end

    cached.Name = normalizedName
    cached.Model = closest
    cached.At = now
    cached.PlayerPosition = playerRoot.Position
    return closest
end

local FARM_MOB_SPAWN_POSITIONS = {
    ['Bandit'] = Vector3.new(1045.96264648438, 27.0025081634521, 1560.8203125),
    ['Desert Bandit'] = Vector3.new(924.7998046875, 6.44867467880249, 4481.5859375),
    ['Snowman'] = Vector3.new(1201.64123535156, 144.57958984375, -1550.06701660156),
    ['Prisoner'] = Vector3.new(5098.9736328125, -0.320405811071396, 474.237335205078),
    ['Toga Warrior'] = Vector3.new(-1820.21484375, 51.6838569641113, -2740.6650390625),
    ["God's Guard"] = Vector3.new(-4710.04296875, 845.276977539062, -1927.30798339844),
    ['Shanda'] = Vector3.new(-7678.48974609375, 5566.40380859375, -497.215606689453),
    ['Royal Squad'] = Vector3.new(-7624.25244140625, 5658.13330078125, -1467.35424804688),
    ['Galley Pirate'] = Vector3.new(5551.02197265625, 78.9013519287109, 3930.41284179688),
    ['Galley Captain'] = Vector3.new(5441.95166015625, 42.5020599365234, 4950.09375),
    ['Royal Soldier'] = Vector3.new(-7836.75341796875, 5645.6640625, -1790.62365722656),
    ['Fishman Commando'] = Vector3.new(61922.6328125, 18.4828300476074, 1493.93432617188),
    ['Fishman Warrior'] = Vector3.new(60878.30078125, 18.4828300476074, 1543.75744628906),
    ['Military Spy'] = Vector3.new(-5802.8681640625, 86.2624130249023, 8828.859375),
    ['Military Soldier'] = Vector3.new(-5411.16455078125, 11.0815544128418, 8454.29296875),
    ['Gladiator'] = Vector3.new(-1292.83813476562, 56.3808822631836, -3339.03149414062),
    ['Dangerous Prisoner'] = Vector3.new(5654.5634765625, 15.6334018707275, 866.299194335938),
    ['Dark Master'] = Vector3.new(-5259.8447265625, 391.397674560547, -2229.03540039062),
    ['Sky Bandit'] = Vector3.new(-4953.20703125, 295.744201660156, -2899.22900390625),
    ['Chief Petty Officer'] = Vector3.new(-4881.23095703125, 22.6520442962646, 4273.75244140625),
    ['Snow Bandit'] = Vector3.new(1354.34790039062, 87.2727737426758, -1393.94653320312),
    ['Desert Officer'] = Vector3.new(1608.2822265625, 8.61422443389893, 4371.00732421875),
    ['Brute'] = Vector3.new(-1140.08374023438, 14.8098850250244, 4322.92138671875),
    ['Pirate'] = Vector3.new(-1103.51342773438, 13.7520523071289, 3896.09106445312),
    ['Gorilla'] = Vector3.new(-1129.88366699219, 40.4635467529297, -525.423706054688),
    ['Monkey'] = Vector3.new(-1448.51806640625, 67.8530120849609, 11.4657964706421),
    ['Pirate Millionaire'] = Vector3.new(-245.996383666992, 47.30615234375, 5584.1005859375),
    ['Dragon Crew Warrior'] = Vector3.new(6709.76367, 52.3442993, -1139.02966),
    ['Dragon Crew Archer'] = Vector3.new(6668.76172, 481.376923, 329.12207),
    ['Fishman Captain'] = Vector3.new(-10994.701171875, 352.381408691406, -9002.1103515625),
    ['Jungle Pirate'] = Vector3.new(-12256.16015625, 331.73828125, -10485.8369140625),
    ['Musketeer Pirate'] = Vector3.new(-13457.904296875, 391.545654296875, -9859.177734375),
    ['Reborn Skeleton'] = Vector3.new(-8763.7236328125, 165.722991943359, 6159.86181640625),
    ['Demonic Soul'] = Vector3.new(-9505.8720703125, 172.104827880859, 6158.9931640625),
    ['Posessed Mummy'] = Vector3.new(-9582.0224609375, 6.25152730941772, 6205.478515625),
    ['Peanut President'] = Vector3.new(-1859.35400390625, 38.1031684875488, -10422.4296875),
    ['Ice Cream Chef'] = Vector3.new(-872.24658203125, 65.8195724487305, -10919.95703125),
    ['Ice Cream Commander'] = Vector3.new(-558.06103515625, 112.048957824707, -11290.7744140625),
    ['Cookie Crafter'] = Vector3.new(-2374.13671875, 37.7982635498047, -12125.30859375),
    ['Baking Staff'] = Vector3.new(-1887.80993652344, 77.6185073852539, -12998.3505859375),
    ['Head Baker'] = Vector3.new(-2216.18823242188, 82.884521484375, -12869.2939453125),
    ['Chocolate Bar Battler'] = Vector3.new(582.590576171875, 77.1880950927734, -12463.162109375),
    ['Sweet Thief'] = Vector3.new(165.1884765625, 76.0588531494141, -12600.8369140625),
    ['Candy Rebel'] = Vector3.new(134.865631103516, 77.2476806640625, -12876.5478515625),
    ['Snow Demon'] = Vector3.new(-880.200622558594, 71.2477645874023, -14538.609375),
    ['Isle Outlaw'] = Vector3.new(-16442.814453125, 116.138999938965, -264.463775634766),
    ['Isle Champion'] = Vector3.new(-16641.6796875, 235.78254699707, 1031.28295898438),
    ['Skull Slayer'] = Vector3.new(-16855.043, 122.457253, 1478.15308),
    ['Serpent Hunter'] = Vector3.new(-16521.0625, 106.09285, 1488.78467),
    ['Island Boy'] = Vector3.new(-16901.26171875, 84.0675659179688, -192.889068603516),
    ['Candy Pirate'] = Vector3.new(-1310.50036621094, 26.0165233612061, -14562.404296875),
    ['Cocoa Warrior'] = Vector3.new(-21.5532836914062, 80.5749969482422, -12352.3876953125),
    ['Cake Guard'] = Vector3.new(-1598.30700683594, 43.7731971740723, -12244.5810546875),
    ['Peanut Scout'] = Vector3.new(-2143.24194335938, 47.7219848632812, -10029.9951171875),
    ['Living Zombie'] = Vector3.new(-10144.1318359375, 138.626678466797, 5838.0888671875),
    ['Mythological Pirate'] = Vector3.new(-13680.607421875, 501.08154296875, -6991.189453125),
    ['Forest Pirate'] = Vector3.new(-13274.478515625, 332.378143310547, -7769.58056640625),
    ['Fishman Raider'] = Vector3.new(-10407.5263671875, 331.762634277344, -8368.5166015625),
    ['Marine Rear Admiral'] = Vector3.new(3761.81006, 123.912003, -6823.52197),
    ['Marine Commodore'] = Vector3.new(2577.25391, 75.6100006, -7739.87207),
    ['Venomous Assailant'] = Vector3.new(4674.92676, 1134.82654, 996.308838),
    ['Hydra Enforcer'] = Vector3.new(4547.11523, 1003.10217, 334.194824),
    ['Pistol Billionaire'] = Vector3.new(-54.8110352, 83.7698746, 5947.84082),
    ['Mercenary'] = Vector3.new(-1004.32440185547, 80.1588668823242, 1424.61938476562),
    ['Swan Pirate'] = Vector3.new(1068.66430664062, 137.614288330078, 1322.10607910156),
    ['Marine Lieutenant'] = Vector3.new(-2821.37231445312, 75.8972778320312, -3070.08911132812),
    ['Marine Captain'] = Vector3.new(-1861.23107910156, 80.1765823364258, -3254.69750976562),
    ['Vampire'] = Vector3.new(-6037.66796875, 32.1846389770508, -1340.65979003906),
    ['Winter Warrior'] = Vector3.new(1142.7451171875, 475.639801025391, -5199.41650390625),
    ['Lab Subordinate'] = Vector3.new(-5707.4716796875, 15.9517097473145, -4513.39208984375),
    ['Horned Warrior'] = Vector3.new(-6341.36669921875, 15.9517707824707, -5723.162109375),
    ['Ship Deckhand'] = Vector3.new(1212.01110839844, 150.792053222656, 33059.24609375),
    ['Ship Steward'] = Vector3.new(919.438537597656, 129.555999755859, 33436.03515625),
    ['Snow Lurker'] = Vector3.new(5407.07373046875, 69.1943740844727, -6880.88037109375),
    ['Water Fighter'] = Vector3.new(-3352.9013671875, 285.015563964844, -10534.841796875),
    ['Sea Soldier'] = Vector3.new(-3028.2236328125, 64.6745147705078, -9775.4267578125),
    ['Arctic Warrior'] = Vector3.new(5966.24609375, 62.9700202941895, -6179.3828125),
    ['Ship Officer'] = Vector3.new(1036.01794433594, 181.439041137695, 33315.7265625),
    ['Ship Engineer'] = Vector3.new(919.478637695312, 43.5440139770508, 32779.96875),
    ['Lava Pirate'] = Vector3.new(-5213.33154296875, 49.7378807067871, -4701.451171875),
    ['Magma Ninja'] = Vector3.new(-5449.6728515625, 76.6587448120117, -5808.20068359375),
    ['Snow Trooper'] = Vector3.new(549.147338867188, 427.387054443359, -5563.69873046875),
    ['Zombie'] = Vector3.new(-5657.77685546875, 78.9697341918945, -928.68701171875),
    ['Factory Staff'] = Vector3.new(73.0786743164062, 81.8634414672852, -27.4706726074219),
    ['Raider'] = Vector3.new(-728.326721191406, 52.7793197631836, 2345.7705078125),
}

-- Dynamic spawn data takes priority; the static table is only a fallback
-- for standard level mobs when the game does not expose spawn instances.

local function findMobSpawnCFrame(mobName)
    local spawnFolder = ReplicatedStorage:FindFirstChild("FortBuilderReplicatedSpawnPositionsFolder")
    if spawnFolder then
        for _, spawnObject in ipairs(spawnFolder:GetChildren()) do
            local candidates = { spawnObject.Name, tostring(spawnObject) }
            if spawnObject:IsA("StringValue") then
                table.insert(candidates, spawnObject.Value)
            end
            for _, candidate in ipairs(candidates) do
                if mobNamesMatch(candidate, mobName) then
                    local spawnCFrame = getObjectCFrame(spawnObject)
                    if spawnCFrame then
                        return spawnCFrame
                    end
                end
            end
        end
    end

    -- Some game versions do not replicate FortBuilder spawn markers. Fall back
    -- to the known mob camp position instead of treating the quest giver as the
    -- mob spawn and hovering there forever.
    local normalizedName = normalizeMobName(mobName)
    local spawnPosition = FARM_MOB_SPAWN_POSITIONS[normalizedName]
    if not spawnPosition then
        for knownName, knownPosition in pairs(FARM_MOB_SPAWN_POSITIONS) do
            if mobNamesMatch(knownName, normalizedName) then
                spawnPosition = knownPosition
                break
            end
        end
    end
    return spawnPosition and CFrame.new(spawnPosition) or nil
end

--// Shared farm context + safe same-quest NPC grouping controller.
-- It selects up to five targets; the first two form the stable hover pair.
function Hub.SetFarmTarget(mobName, anchorPosition)
    if type(mobName) ~= "string" or mobName == "" then
        Hub.FarmTarget = nil
        return
    end
    Hub.FarmTarget = {
        Name = normalizeMobName(mobName),
        Anchor = typeof(anchorPosition) == "Vector3" and anchorPosition or nil,
        UpdatedAt = os.clock()
    }
end

function Hub.ClearFarmTarget(controllerName)
    Hub.NearestFarmTargetCache.Name = nil
    Hub.NearestFarmTargetCache.Model = nil
    Hub.NearestFarmTargetCache.At = -math.huge
    Hub.NearestFarmTargetCache.PlayerPosition = nil
    local controller = Hub.GetBringController(controllerName)
    controller.ActiveFarmPair = nil
    controller.TargetWatchers = setmetatable({}, { __mode = "k" })
    if controllerName == "MaterialFarm" then
        Hub.FarmTarget = nil
        return
    end

    Hub.FarmTarget = nil
    Hub.FarmTargetWatch.Model = nil
    Hub.FarmTargetWatch.LastHealth = nil
    Hub.FarmTargetWatch.LastDamageAt = 0
    Hub.FarmTargetWatchers = controller.TargetWatchers
end

local BRING_EXCLUDED_MOBS = {
    ["Ice Admiral"] = true,
    ["Awakened Ice Admiral"] = true,
    ["Saber Expert"] = true,
    ["The Gorilla King"] = true,
    Bobby = true,
    ["Mob Leader"] = true,
    ["Vice Admiral"] = true,
    Swan = true,
    ["Magma Admiral"] = true,
    ["Fishman Lord"] = true,
    Wysper = true,
    ["Thunder God"] = true,
    Cyborg = true,
    ["Don Swan"] = true,
    Greybeard = true,
    ["The Saw"] = true,
    Core = true,
    ["Cake Prince"] = true,
    ["Dough King"] = true
}

local function getEligibleFarmMob(model, mobName, controllerName)
    if not model or not model.Parent or not model:IsDescendantOf(workspace)
        or not mobNamesMatch(model.Name, mobName) or BRING_EXCLUDED_MOBS[model.Name] then
        return nil, nil
    end
    local humanoid = model:FindFirstChildOfClass("Humanoid")
    local root = model:FindFirstChild("HumanoidRootPart")
    if not humanoid or not root or humanoid.Health <= 0 then
        return nil, nil
    end
    local controller = Hub.GetBringController(controllerName)
    local ignoredUntil = controller.UnresponsiveTargets[model]
    if ignoredUntil and ignoredUntil > os.clock() then
        return nil, nil
    elseif ignoredUntil then
        controller.UnresponsiveTargets[model] = nil
    end
    return humanoid, root
end

local function findNearestPartners(anchorModel, mobName, excludedModels, controllerName, limit)
    local _, anchorRoot = getEligibleFarmMob(anchorModel, mobName, controllerName)
    local enemies = workspace:FindFirstChild("Enemies")
    if not anchorRoot or not enemies or limit <= 0 then
        return {}
    end

    local maxDistance = math.clamp(tonumber(Hub.Settings.BringPairRadius) or 220, 40, 260)
    local models = Hub.GetCachedEnemyModels()
    local candidates = {}

    -- Keep only the closest required candidates while scanning the shared snapshot.
    -- This avoids sorting every matching NPC when the server is crowded.
    for _, model in ipairs(models) do
        if model.Parent == enemies and not (excludedModels and excludedModels[model]) then
            local _, root = getEligibleFarmMob(model, mobName, controllerName)
            if root then
                local distance = (root.Position - anchorRoot.Position).Magnitude
                if distance < maxDistance then
                    local insertAt = #candidates + 1
                    for index = 1, #candidates do
                        if distance < candidates[index].Distance then
                            insertAt = index
                            break
                        end
                    end
                    if insertAt <= limit then
                        table.insert(candidates, insertAt, { Model = model, Distance = distance })
                        if #candidates > limit then
                            table.remove(candidates)
                        end
                    end
                end
            end
        end
    end

    local partners = {}
    for index, candidate in ipairs(candidates) do
        partners[index] = candidate.Model
    end
    return partners
end

local BRING_MAX_GROUP_SIZE = 5

local function getFarmTargetPair(primaryTarget, mobName, controllerName)
    local controller = Hub.GetBringController(controllerName)
    if not primaryTarget then
        controller.ActiveFarmPair = nil
        return {}
    end

    local normalizedName = normalizeMobName(mobName)
    local pairState = controller.ActiveFarmPair
    local group = {}
    local used = {}

    -- Keep valid targets from the previous group first. This prevents the
    -- farm anchor from changing every frame while NPCs move toward it.
    if pairState and pairState.Name == normalizedName then
        for _, model in ipairs(pairState.Models or {}) do
            if #group >= BRING_MAX_GROUP_SIZE then break end
            local humanoid = getEligibleFarmMob(model, mobName, controllerName)
            if humanoid then
                used[model] = true
                table.insert(group, model)
            end
        end
    end

    if #group == 0 then
        local humanoid = getEligibleFarmMob(primaryTarget, mobName, controllerName)
        if humanoid then
            used[primaryTarget] = true
            table.insert(group, primaryTarget)
        end
    end

    if #group == 0 then
        controller.ActiveFarmPair = nil
        return {}
    end

    -- Recruit on a short interval, not on every Farm worker tick. If the group
    -- is incomplete, one ranked enemy scan finds all remaining partners.
    local now = os.clock()
    local lastRecruitAt = pairState and pairState.Name == normalizedName
        and pairState.LastRecruitAt or -math.huge
    if #group < BRING_MAX_GROUP_SIZE and now - lastRecruitAt >= 0.75 then
        local partners = findNearestPartners(
            group[1], mobName, used, controllerName,
            BRING_MAX_GROUP_SIZE - #group
        )
        for _, partner in ipairs(partners) do
            used[partner] = true
            group[#group + 1] = partner
        end
        lastRecruitAt = now
    end

    local groupHasSurvivor = false
    if pairState and pairState.Name == normalizedName then
        for _, previousModel in ipairs(pairState.Models or {}) do
            if used[previousModel] then
                groupHasSurvivor = true
                break
            end
        end
    end

    local anchorPosition = groupHasSurvivor and pairState.AnchorPosition or nil
    if typeof(anchorPosition) ~= "Vector3" then
        local _, firstRoot = getEligibleFarmMob(group[1], mobName, controllerName)
        anchorPosition = firstRoot and firstRoot.Position or nil
    end

    controller.ActiveFarmPair = {
        Name = normalizedName,
        Models = group,
        AnchorPosition = anchorPosition,
        LastRecruitAt = lastRecruitAt,
        UpdatedAt = now
    }
    return group
end

--// Farm-integrated Kaitun-style NPC grouping (up to five targets).
-- The controller uses a finite client SimulationRadius, selects quest NPCs
-- inside an approximately 280-300 stud camp radius, then pins them to one anchor
-- with BodyPosition (P=20000, D=1250, MaxForce=1e6). This port limits the group
-- to five NPCs, applies the constraint at a throttled interval, and restores only
-- properties owned by MinhDZ. It never repeatedly teleports NPCs or writes zero
-- velocity every frame.
local BRING_POSITION_NAME = "MinhDZ_FarmingPosition_v513"
local BRING_BODY_POSITION_P = 20000
local BRING_BODY_POSITION_D = 1250
local BRING_MAX_FORCE = 1000000
local BRING_UPDATE_INTERVAL = 0.22
local BRING_OWNERSHIP_CHECK_INTERVAL = 2.0
local BRING_STALL_SECONDS = 6.0
local BRING_MAX_PLAYER_DISTANCE = 260
local BRING_GROUPED_DISTANCE = 12
local BRING_FALLBACK_OWNERSHIP_RADIUS = 240
-- Never request infinite client physics ownership: that can make low-end clients
-- simulate NPCs across the whole map and freeze as soon as Bring Mob starts.
-- 280 studs covers the reduced 260-stud pull radius with a small margin.
Hub.BringSimulationRadius = 280

local function getExecutorFunction(name)
    local sources = { ENV, _G }
    for _, source in ipairs(sources) do
        if type(source) == "table" then
            local candidate = rawget(source, name)
            if type(candidate) == "function" then
                return candidate
            end
        end
    end
    local getRuntimeEnv = rawget(_G, "getrenv")
    if type(getRuntimeEnv) == "function" then
        local ok, runtimeEnv = pcall(getRuntimeEnv)
        if ok and type(runtimeEnv) == "table" then
            local candidate = rawget(runtimeEnv, name)
            if type(candidate) == "function" then
                return candidate
            end
        end
    end
    return nil
end

local function refreshBringSimulationRadius()
    local now = os.clock()
    if now - (Hub.LastBringRadiusRefresh or 0) < 2 then
        return Hub.BringSimulationRadiusAvailable == true
    end
    Hub.LastBringRadiusRefresh = now

    local setter = getExecutorFunction("sethiddenproperty")
    if not setter then
        Hub.BringSimulationRadiusAvailable = false
        return false
    end

    -- Keep network ownership local to the farm camp. math.huge here is a major
    -- physics/CPU spike: it can expand the client simulation region to the map.
    local okA = pcall(setter, LocalPlayer, "SimulationRadius", Hub.BringSimulationRadius)
    local okB = pcall(setter, LocalPlayer, "MaxSimulationRadius", Hub.BringSimulationRadius)
    Hub.BringSimulationRadiusAvailable = okA or okB
    return Hub.BringSimulationRadiusAvailable
end

local function readNpcNetworkOwnership(root)
    local checker = getExecutorFunction("isnetworkowner")
    if not checker then
        return nil -- Older Kaitun pin loop did not require this optional API.
    end
    local ok, owned = pcall(checker, root)
    if not ok then
        return nil
    end
    return owned == true
end

local function captureBroughtMobState(model, humanoid, root, controller)
    local record = controller.BroughtMobs[model]
    if record then
        return record
    end

    record = {
        Mover = nil,
        Root = root,
        Humanoid = humanoid,
        OriginalHumanoid = {
            WalkSpeed = humanoid.WalkSpeed,
            JumpPower = humanoid.JumpPower,
            JumpHeight = humanoid.JumpHeight,
            UseJumpPower = humanoid.UseJumpPower,
            AutoRotate = humanoid.AutoRotate,
            PlatformStand = humanoid.PlatformStand
        },
        OriginalCollision = {},
        DescendantConnection = nil,
        LastDesiredPosition = nil,
        LastAppliedAt = 0,
        ConfiguredMover = nil,
        LastOwnershipCheck = 0,
        HasNetworkOwnership = nil,
        SimulationRadiusAvailable = false,
        LastDistance = nil,
        LastProgressAt = os.clock(),
        InitialSnapDone = false
    }

    local function disablePartCollision(part)
        if part and part:IsA("BasePart") then
            if record.OriginalCollision[part] == nil then
                record.OriginalCollision[part] = part.CanCollide
            end
            part.CanCollide = false
        end
    end

    for _, descendant in ipairs(model:GetDescendants()) do
        disablePartCollision(descendant)
    end
    record.DescendantConnection = model.DescendantAdded:Connect(disablePartCollision)

    -- Match Kaitun's low-physics setup, but keep the original values so they can
    -- be restored when the NPC leaves the pair or Farm Level is stopped.
    pcall(function()
        humanoid.PlatformStand = false
        humanoid.WalkSpeed = 0
        humanoid.JumpPower = 0
        humanoid.JumpHeight = 0
        humanoid.AutoRotate = false
    end)

    controller.BroughtMobs[model] = record
    return record
end

local function ensureBringBodyPosition(root, record)
    local mover = record.Mover
    if not mover or mover.Parent ~= root then
        mover = root:FindFirstChild(BRING_POSITION_NAME)
        if mover and not mover:IsA("BodyPosition") then
            mover:Destroy()
            mover = nil
        end
        if not mover then
            mover = Instance.new("BodyPosition")
            mover.Name = BRING_POSITION_NAME
            mover.Parent = root
        end
        record.Mover = mover
    end

    if record.ConfiguredMover ~= mover then
        mover.MaxForce = Vector3.new(BRING_MAX_FORCE, BRING_MAX_FORCE, BRING_MAX_FORCE)
        mover.P = BRING_BODY_POSITION_P
        mover.D = BRING_BODY_POSITION_D
        record.ConfiguredMover = mover
    end
    return mover
end

local restoreBroughtMob

local function applyKaitunBring(model, humanoid, root, anchorPosition, playerRoot, controller)
    local records = controller.BroughtMobs
    local existingRecord = model and records[model]
    if not model or not model.Parent or not humanoid or humanoid.Health <= 0
        or not root or not root.Parent or root.Anchored
        or typeof(anchorPosition) ~= "Vector3" then
        if existingRecord then
            restoreBroughtMob(model, existingRecord)
            records[model] = nil
        end
        return false, "invalid or anchored NPC"
    end

    if playerRoot and (root.Position - playerRoot.Position).Magnitude > BRING_MAX_PLAYER_DISTANCE then
        if existingRecord then
            restoreBroughtMob(model, existingRecord)
            records[model] = nil
        end
        return false, "NPC is outside the 360-stud player radius"
    end

    local now = os.clock()
    local retryUntil = controller.RetryAfter[model]
    if retryUntil and retryUntil > now and not records[model] then
        return false, "NPC pull cooling down after server correction"
    elseif retryUntil then
        controller.RetryAfter[model] = nil
    end

    local record = records[model]
    if not record then
        record = captureBroughtMobState(model, humanoid, root, controller)
    end

    if now - (record.LastOwnershipCheck or 0) >= BRING_OWNERSHIP_CHECK_INTERVAL then
        record.SimulationRadiusAvailable = refreshBringSimulationRadius()
        record.HasNetworkOwnership = readNpcNetworkOwnership(root)
        record.LastOwnershipCheck = now
    end

    local mover = ensureBringBodyPosition(root, record)
    local distance = (root.Position - anchorPosition).Magnitude

    -- Use a one-time snap only when ownership is confirmed, or when the
    -- executor lacks isnetworkowner but did successfully extend SimulationRadius
    -- and the NPC is inside the legacy Kaitun 320-stud control radius. The
    -- BodyPosition then maintains a soft pull instead of repeated CFrame writes.
    local canInitialSnap = record.HasNetworkOwnership == true
        or (record.SimulationRadiusAvailable == true
            and playerRoot ~= nil
            and (root.Position - playerRoot.Position).Magnitude <= BRING_FALLBACK_OWNERSHIP_RADIUS)
    if not record.InitialSnapDone and distance > 6 and canInitialSnap then
        local ok = pcall(function()
            root.CFrame = CFrame.new(anchorPosition) * root.CFrame.Rotation
            root.AssemblyLinearVelocity = Vector3.zero
            root.AssemblyAngularVelocity = Vector3.zero
        end)
        record.InitialSnapDone = ok
    elseif distance <= 6 then
        record.InitialSnapDone = true
    end

    if now - (record.LastAppliedAt or 0) >= BRING_UPDATE_INTERVAL
        and (not record.LastDesiredPosition
            or (record.LastDesiredPosition - anchorPosition).Magnitude > 0.35
            or (mover.Position - anchorPosition).Magnitude > 0.35) then
        mover.Position = anchorPosition
        record.LastDesiredPosition = anchorPosition
        record.LastAppliedAt = now
    end

    local currentDistance = (root.Position - anchorPosition).Magnitude
    if record.LastDistance == nil or currentDistance < record.LastDistance - 0.20 then
        record.LastProgressAt = now
    elseif currentDistance <= BRING_GROUPED_DISTANCE then
        record.LastProgressAt = now
    end
    record.LastDistance = currentDistance

    if currentDistance > BRING_GROUPED_DISTANCE
        and now - (record.LastProgressAt or now) >= BRING_STALL_SECONDS then
        restoreBroughtMob(model, record)
        records[model] = nil
        controller.RetryAfter[model] = now + 4
        controller.BringControlStatus = "server corrected NPC position; pin paused to prevent lag"
        return false, controller.BringControlStatus
    end

    return currentDistance <= BRING_GROUPED_DISTANCE,
        currentDistance <= BRING_GROUPED_DISTANCE and "NPC grouped at shared anchor" or "pinning NPC to shared anchor"
end

restoreBroughtMob = function(model, record)
    if not record then
        return
    end

    if record.DescendantConnection then
        pcall(function() record.DescendantConnection:Disconnect() end)
        record.DescendantConnection = nil
    end

    local mover = record.Mover
    if mover and mover.Parent == record.Root and mover.Name == BRING_POSITION_NAME then
        pcall(function() mover:Destroy() end)
    end

    local humanoid = record.Humanoid
    local original = record.OriginalHumanoid
    if humanoid and humanoid.Parent and original then
        pcall(function()
            humanoid.WalkSpeed = original.WalkSpeed
            humanoid.UseJumpPower = original.UseJumpPower
            humanoid.JumpPower = original.JumpPower
            humanoid.JumpHeight = original.JumpHeight
            humanoid.AutoRotate = original.AutoRotate
            humanoid.PlatformStand = original.PlatformStand
        end)
    end

    for part, canCollide in pairs(record.OriginalCollision or {}) do
        if part and part.Parent then
            pcall(function() part.CanCollide = canCollide end)
        end
    end
end

local function restoreAllBroughtMobs(controllerName)
    local controllerNames = controllerName and { controllerName } or { "FarmLevel", "MaterialFarm" }
    for _, name in ipairs(controllerNames) do
        local controller = Hub.GetBringController(name)
        for model, record in pairs(controller.BroughtMobs) do
            restoreBroughtMob(model, record)
            controller.BroughtMobs[model] = nil
        end
        controller.ActiveFarmPair = nil
        controller.BringControlStatus = "not active"
        controller.TargetWatchers = setmetatable({}, { __mode = "k" })
    end
    Hub.FarmTargetWatchers = Hub.GetBringController("FarmLevel").TargetWatchers
    Hub.BringControlStatus = Hub.GetBringController("FarmLevel").BringControlStatus
end

local function restoreBroughtMobsOutsidePair(activeModels, controllerName)
    local controller = Hub.GetBringController(controllerName)
    for model, record in pairs(controller.BroughtMobs) do
        if not activeModels[model] then
            restoreBroughtMob(model, record)
            controller.BroughtMobs[model] = nil
        end
    end
end

local function bringFarmMobPair(group, controllerName)
    controllerName = controllerName or "FarmLevel"
    local controller = Hub.GetBringController(controllerName)
    local activeModels = {}
    for _, model in ipairs(group or {}) do
        activeModels[model] = true
    end
    restoreBroughtMobsOutsidePair(activeModels, controllerName)

    if not group or #group == 0 then
        controller.BringControlStatus = "waiting for quest NPC"
        return {}, controller.BringControlStatus, false, 0
    end
    if #group < 2 then
        controller.BringControlStatus = "waiting for a second same-quest NPC inside 300 studs"
        return group, controller.BringControlStatus, false, 0
    end

    local playerRoot = getRoot()
    local firstHumanoid, firstRoot = getEligibleFarmMob(group[1], group[1].Name, controllerName)
    if not firstHumanoid or not firstRoot then
        return {}, "primary NPC is no longer valid", false, 0
    end

    local groupState = controller.ActiveFarmPair
    local anchorPosition = groupState and groupState.Name == normalizeMobName(group[1].Name)
        and groupState.AnchorPosition or nil
    if typeof(anchorPosition) ~= "Vector3" then
        anchorPosition = firstRoot.Position
        if groupState then groupState.AnchorPosition = anchorPosition end
    end

    local groupedCount = 0
    local coreGroupedCount = 0
    local failureStatus = nil
    local newNpcSetupUsed = false
    for index, model in ipairs(group) do
        local humanoid, root = getEligibleFarmMob(model, group[1].Name, controllerName)
        if humanoid and root then
            local existingRecord = controller.BroughtMobs[model]
            if not existingRecord and newNpcSetupUsed then
                failureStatus = failureStatus or "staggering NPC setup to protect FPS"
            else
                if not existingRecord then
                    newNpcSetupUsed = true
                end
                local grouped, status = applyKaitunBring(model, humanoid, root, anchorPosition, playerRoot, controller)
                if grouped then
                    groupedCount = groupedCount + 1
                    if index <= 2 then
                        coreGroupedCount = coreGroupedCount + 1
                    end
                elseif status and (not failureStatus
                    or status:find("server corrected", 1, true)
                    or status:find("outside", 1, true)) then
                    failureStatus = status
                end
            end
        end
    end

    local total = #group
    -- The hover controller follows exactly the first two NPC roots. Do not
    -- report the group ready until that same core pair has reached the anchor.
    local ready = coreGroupedCount == 2
    if groupedCount == total then
        controller.BringControlStatus = string.format("%d/%d mobs grouped at shared anchor", groupedCount, total)
    elseif groupedCount >= 2 then
        controller.BringControlStatus = string.format("%d/%d mobs grouped; pulling remaining targets", groupedCount, total)
    elseif failureStatus then
        controller.BringControlStatus = failureStatus
    else
        controller.BringControlStatus = string.format("pulling %d same-quest mobs to one anchor", total)
    end

    return group, controller.BringControlStatus, ready, groupedCount
end

--// Weapon helpers: equip the selected category only from an active farm worker.
local VALID_WEAPON_CATEGORIES = { "Melee", "Sword", "Gun", "Blox Fruit" }

local function getToolCategory(tool)
    if not tool or not tool:IsA("Tool") then
        return nil
    end
    if tool.Name == "Combat" then
        return "Melee"
    end
    local tip = tostring(tool.ToolTip or "")
    for _, category in ipairs(VALID_WEAPON_CATEGORIES) do
        if tip == category then
            return category
        end
    end
    return nil
end

local function findToolForCategory(category)
    local character = getCharacter()
    if character then
        for _, tool in ipairs(character:GetChildren()) do
            if getToolCategory(tool) == category then
                return tool, true
            end
        end
    end

    local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
    if backpack then
        for _, tool in ipairs(backpack:GetChildren()) do
            if getToolCategory(tool) == category and tool.Name ~= "Tool" then
                return tool, false
            end
        end
    end
    return nil, false
end

local function equipSelectedWeapon()
    local category = Hub.Settings.WeaponCategory
    if not table.find(VALID_WEAPON_CATEGORIES, category) then
        category = "Melee"
        Hub.Settings.WeaponCategory = category
    end

    local tool, alreadyEquipped = findToolForCategory(category)
    if alreadyEquipped then
        return tool
    end
    if not tool then
        return nil
    end

    local humanoid = getHumanoid()
    if not humanoid or humanoid.Health <= 0 then
        return nil
    end
    local ok = pcall(function()
        humanoid:EquipTool(tool)
    end)
    if not ok then
        return nil
    end
    return tool
end

local function hasBuso(character)
    character = character or getCharacter()
    -- Kaitun checks the HasBuso marker under Character. Keep the Player tag as
    -- a second authoritative indicator for game versions that expose it there.
    if character and character:FindFirstChild("HasBuso") then
        return true
    end
    local ok, result = pcall(function()
        return LocalPlayer:HasTag("Buso")
    end)
    return ok and result == true
end

--// Combat: melee/sword use the source hit pipeline; guns activate their Tool;
-- Blox Fruit uses the selected fruit skill key (same VirtualInputManager pattern as KaitunBF).
local LastAttackAt = 0
local LastFruitSkillAt = 0
local function pressFruitSkill()
    local skillName = tostring(Hub.Settings.FruitSkill or "Z")
    local validSkills = { Z = true, X = true, C = true, V = true }
    if not validSkills[skillName] then
        skillName = "Z"
    end
    local keyCode = Enum.KeyCode[skillName]
    if not keyCode then
        return false
    end

    local ok, err = pcall(function()
        local inputManager = game:GetService("VirtualInputManager")
        inputManager:SendKeyEvent(true, keyCode, false, game)
        task.wait(0.12)
        inputManager:SendKeyEvent(false, keyCode, false, game)
    end)
    if not ok then
        warn("[MinhDZ Hub] Fruit skill input unavailable: " .. tostring(err))
    end
    return ok
end

local function attackNearbyQuestMobs(primaryTarget, mobName, selectedTool, lockedTargets)
    local category = Hub.Settings.WeaponCategory
    local interval = Hub.Settings.AttackInterval
    if category == "Blox Fruit" then
        interval = math.max(0.8, interval)
        if os.clock() - LastFruitSkillAt < interval then
            return
        end
        if not selectedTool then
            return
        end
        LastFruitSkillAt = os.clock()
        pressFruitSkill()
        return
    elseif category == "Gun" then
        interval = math.max(0.35, interval)
        if os.clock() - LastAttackAt < interval then
            return
        end
        if not selectedTool then
            return
        end
        LastAttackAt = os.clock()
        local ok, err = pcall(function()
            selectedTool:Activate()
        end)
        if not ok then
            warn("[MinhDZ Hub] Gun activation failed: " .. tostring(err))
        end
        return
    end

    if os.clock() - LastAttackAt < interval then
        return
    end

    local playerRoot = getRoot()
    local enemies = workspace:FindFirstChild("Enemies")
    if not playerRoot or not enemies then
        return
    end

    local hitTargets = {}
    local hitPart = nil
    local seenTargets = {}
    local function addHitTarget(model)
        if not model or seenTargets[model] or #hitTargets >= BRING_MAX_GROUP_SIZE then
            return
        end
        seenTargets[model] = true
        local humanoid, root = getEligibleFarmMob(model, mobName)
        if humanoid and root and (root.Position - playerRoot.Position).Magnitude <= 65 then
            local candidatePart = model:FindFirstChild("Head") or model.PrimaryPart or root
            hitPart = hitPart or candidatePart
            table.insert(hitTargets, { model, root })
        end
    end

    -- Attack only the selected same-quest group, capped at five NPCs. Do not
    -- sweep unrelated mobs in Workspace order.
    addHitTarget(primaryTarget)
    for _, model in ipairs(lockedTargets or {}) do
        if #hitTargets >= BRING_MAX_GROUP_SIZE then
            break
        end
        if model ~= primaryTarget then
            addHitTarget(model)
        end
    end

    if #hitTargets == 0 or not hitPart then
        return
    end

    LastAttackAt = os.clock()
    local ok, err = pcall(function()
        RegisterAttack:FireServer(0.16, 1)
        local global = getGlobalModule()
        if global and type(global.SendHitsToServer) == "function" then
            global.SendHitsToServer(hitPart, hitTargets)
        else
            RegisterHit:FireServer(hitPart, hitTargets)
        end
    end)
    if not ok then
        warn("[MinhDZ Hub] Attack remote error: " .. tostring(err))
    end
end

--// Per-NPC health watchdog. Each member of the selected farm group has its own timer,
-- so alternating health updates cannot accidentally reset the other NPC's timer.
local FARM_TARGET_STALL_SECONDS = 14
local FARM_TARGET_RETRY_SECONDS = 10
local function watchFarmTargetHealth(model, humanoid, controllerName)
    if not model then
        return false
    end
    local controller = Hub.GetBringController(controllerName)
    local watchers = controller.TargetWatchers
    if not humanoid or humanoid.Health <= 0 then
        watchers[model] = nil
        return false
    end

    local now = os.clock()
    local health = humanoid.Health
    local watch = watchers[model]
    if not watch then
        watchers[model] = { LastHealth = health, LastDamageAt = now }
        return false
    end

    if health < watch.LastHealth - 0.01 then
        watch.LastHealth = health
        watch.LastDamageAt = now
        return false
    elseif health > watch.LastHealth + 0.01 then
        -- Regeneration is not progress; update the comparison baseline only.
        watch.LastHealth = health
    end

    if now - watch.LastDamageAt >= FARM_TARGET_STALL_SECONDS then
        controller.UnresponsiveTargets[model] = now + FARM_TARGET_RETRY_SECONDS
        watchers[model] = nil
        if controller.ActiveFarmPair then
            local remaining = {}
            for _, activeModel in ipairs(controller.ActiveFarmPair.Models or {}) do
                if activeModel ~= model then
                    table.insert(remaining, activeModel)
                end
            end
            controller.ActiveFarmPair.Models = remaining
        end
        setStatus((controllerName == "MaterialFarm" and "Farm Materials" or "Farm Level") .. " | NPC not taking damage; skipping that NPC and refreshing the mob group")
        return true
    end
    return false
end

--// Farm Level feature step
local function farmLevelStep(token)
    if not isFeatureActive("FarmLevel", token) then
        return
    end

    local level = getPlayerLevel()
    if not level then
        restoreAllBroughtMobs("FarmLevel")
        Hub.ClearFarmTarget()
        stopHover()
        setStatus("Waiting for player level data...")
        task.wait(1)
        return
    end

    local sea = getSeaIndex()
    local quest, questError = selectQuestForLevel(level, sea)
    if not quest then
        restoreAllBroughtMobs("FarmLevel")
        Hub.ClearFarmTarget()
        stopHover()
        setStatus(questError)
        task.wait(2)
        return
    end

    local activeMob, activeTitle, activeProgress, activeMaximum = readActiveQuest()
    local pendingQuest = Hub.PendingLevelQuest
    if pendingQuest and (pendingQuest.Sea ~= sea or pendingQuest.Level ~= level) then
        Hub.PendingLevelQuest = nil
        pendingQuest = nil
    end

    if activeMob and pendingQuest then
        if mobNamesMatch(activeMob, pendingQuest.MobName) then
            pendingQuest.LastConfirmedAt = os.clock()
        else
            -- A different visible quest is authoritative; discard the fallback.
            Hub.PendingLevelQuest = nil
            pendingQuest = nil
        end
    end

    if activeMob and activeMaximum > 0 and activeProgress >= activeMaximum then
        -- The objective is complete; allow the next worker pass to observe the
        -- game's quest transition instead of reusing a stale accepted objective.
        Hub.PendingLevelQuest = nil
        pendingQuest = nil
    end

    local usingPendingQuest = false
    if not activeMob and pendingQuest then
        -- A successful StartQuest call can outlive a changed/renamed GUI tree.
        -- Continue with the objective we just accepted rather than flying back
        -- to the quest giver every few seconds.
        activeMob = pendingQuest.MobName
        activeTitle = pendingQuest.Title
        activeProgress = pendingQuest.Progress or 0
        activeMaximum = pendingQuest.Maximum or 0
        usingPendingQuest = true
    end

    local hasProgress = (tonumber(activeProgress) or 0) > 0
    if activeMob and not mobNamesMatch(activeMob, quest.MobName) and not hasProgress then
        Hub.MismatchCount = Hub.MismatchCount + 1
        if Hub.MismatchCount >= 3 then
            setStatus("Different quest detected; abandoning it before level farm...")
            pcall(function()
                CommF:InvokeServer("AbandonQuest")
            end)
            questReadCache.At = -math.huge
            Hub.QuestGuiFallback.At = -math.huge
            Hub.MismatchCount = 0
            Hub.PendingLevelQuest = nil
            Hub.LastFarmQuestStart = os.clock()
            task.wait(0.8)
        end
        return
    end

    if not activeMob then
        restoreAllBroughtMobs("FarmLevel")
        Hub.ClearFarmTarget()
        Hub.MismatchCount = 0

        -- Keep the character suspended through the short quest-refresh window.
        -- If the next quest giver is farther away, moveTo switches to controlled
        -- flight; otherwise the fixed hover remains active while the quest starts.
        local root = getRoot()
        if os.clock() - Hub.LastFarmQuestStart < 3 then
            if root then
                Hub.StartHoverAtPosition(root.Position, token)
            end
            setStatus("Waiting for quest refresh | hovering")
            task.wait(0.35)
            return
        end

        local questGiver = getQuestGiverCFrame(quest.LevelReq)
        if questGiver and root and (root.Position - questGiver.Position).Magnitude > 14 then
            setStatus(string.format("Travelling to quest giver | %s | Lv. %d", tostring(quest.QuestId), quest.LevelReq))
            moveFarmTo(questGiver * CFrame.new(0, 4, 4), token, "FarmLevel")
            return
        elseif root then
            Hub.StartHoverAtPosition(root.Position, token)
        end

        if not isFeatureActive("FarmLevel", token) then
            return
        end

        setStatus(string.format("Accepting quest | %s | %s", tostring(quest.QuestId), quest.MobName))
        Hub.LastFarmQuestStart = os.clock()
        local ok, result = pcall(function()
            return CommF:InvokeServer("StartQuest", quest.QuestId, quest.StageId)
        end)
        -- Force the very next worker pass to inspect the newly created quest UI.
        -- Do not wait for an old cached "no quest" result to expire.
        questReadCache.At = -math.huge
        Hub.QuestGuiFallback.At = -math.huge
        if ok and result ~= false then
            Hub.PendingLevelQuest = {
                MobName = quest.MobName,
                Title = quest.QuestName or quest.MobName,
                QuestId = quest.QuestId,
                StageId = quest.StageId,
                Sea = sea,
                Level = level,
                StartedAt = os.clock(),
                Progress = 0,
                Maximum = 0
            }
            setStatus("Quest requested | locking onto " .. tostring(quest.MobName))
        else
            Hub.PendingLevelQuest = nil
            setStatus("StartQuest failed or was rejected: " .. tostring(result))
        end
        task.wait(0.8)
        return
    end

    Hub.MismatchCount = 0
    local farmMobName = activeMob or quest.MobName
    local target = findNearestQuestMob(farmMobName)
    if not target then
        restoreAllBroughtMobs("FarmLevel")
        local spawnCFrame = findMobSpawnCFrame(farmMobName)
        local root = getRoot()
        local height = math.clamp(tonumber(Hub.Settings.AttackHeight) or 18, 8, 60)
        local anchorPosition

        if spawnCFrame then
            anchorPosition = spawnCFrame.Position
            Hub.SetFarmTarget(farmMobName, anchorPosition)
        elseif Hub.FarmTarget and Hub.FarmTarget.Name == normalizeMobName(farmMobName)
            and typeof(Hub.FarmTarget.Anchor) == "Vector3" then
            -- Keep the last active camp as a fallback if spawn metadata is absent.
            anchorPosition = Hub.FarmTarget.Anchor
        end

        if anchorPosition and root then
            local hoverPosition = anchorPosition + Vector3.new(0, height, 0)
            if (root.Position - hoverPosition).Magnitude > 25 then
                setStatus("Searching mob spawn | " .. farmMobName)
                moveFarmTo(CFrame.lookAt(hoverPosition, anchorPosition), token, "FarmLevel")
                return
            end
            Hub.StartHoverAtPosition(hoverPosition, token)
            setStatus("Waiting for mob spawn | " .. farmMobName .. " | at mob camp")
        else
            -- Never hold a fixed hover at the quest giver when no mob spawn
            -- location is known. Retry the live NPC scan on the next worker pass.
            stopHover()
            setStatus("Mob spawn position unavailable | retrying " .. farmMobName)
        end
        task.wait(0.5)
        return
    end

    local farmTargets = getFarmTargetPair(target, farmMobName, "FarmLevel")
    if #farmTargets == 0 then
        Hub.GetBringController("FarmLevel").ActiveFarmPair = nil
        task.wait(0.1)
        return
    end

    target = farmTargets[1]
    local targetHumanoid, targetRoot = getEligibleFarmMob(target, farmMobName)
    local playerRoot = getRoot()
    if not targetRoot or not targetHumanoid or targetHumanoid.Health <= 0 or not playerRoot then
        Hub.GetBringController("FarmLevel").ActiveFarmPair = nil
        return
    end

    -- Actual Bring Mob runs before selecting the hover point and attack list.
    -- Both selected same-quest NPCs are pinned to one shared camp anchor; the
    -- attack pipeline retains both targets while the secondary moves inward.
    local farmAttackTargets, bringStatus, pairGrouped, groupedCount = bringFarmMobPair(farmTargets, "FarmLevel")
    local secondRoot = nil
    local pairCenter = targetRoot.Position
    if pairGrouped and #farmAttackTargets > 1 then
        local _, firstCoreRoot = getEligibleFarmMob(farmAttackTargets[1], farmMobName)
        local _, secondCoreRoot = getEligibleFarmMob(farmAttackTargets[2], farmMobName)
        if firstCoreRoot and secondCoreRoot then
            secondRoot = secondCoreRoot
            pairCenter = (firstCoreRoot.Position + secondCoreRoot.Position) * 0.5
        end
    end

    local attackPosition = pairCenter + Vector3.new(0, Hub.Settings.AttackHeight, 0)
    local attackCFrame = CFrame.lookAt(attackPosition, pairCenter)
    local distance = (playerRoot.Position - attackPosition).Magnitude
    Hub.SetFarmTarget(farmMobName, pairCenter)

    if distance > 18 then
        stopHover()
        local groupedText = secondRoot and (tostring(#farmAttackTargets) .. "-mob group") or ("single mob | " .. tostring(bringStatus))
        setStatus(string.format("Farm Level | %s | flying to %s", farmMobName, groupedText))
        moveFarmTo(attackCFrame, token, "FarmLevel")
        return
    end

    if not startHoverAboveTarget(targetRoot, token, secondRoot) then
        return
    end

    if (playerRoot.Position - attackPosition).Magnitude > 7 then
        setStatus(string.format("Farm Level | %s | stabilizing group hover", farmMobName))
        task.wait(0.08)
        return
    end

    local selectedTool = equipSelectedWeapon()
    if not selectedTool then
        setStatus("Selected weapon not found: " .. tostring(Hub.Settings.WeaponCategory) .. ". Check Backpack tools.")
        task.wait(1)
        return
    end

    local stalledTarget = false
    for _, model in ipairs(farmAttackTargets) do
        local humanoid = model:FindFirstChildOfClass("Humanoid")
        local mobRoot = model:FindFirstChild("HumanoidRootPart")
        -- Only start the no-damage watchdog for NPCs that are currently inside
        -- the actual hit pipeline range. A distant partner must not be marked
        -- unresponsive merely because it has not reached the player yet.
        if humanoid and mobRoot and (mobRoot.Position - playerRoot.Position).Magnitude <= 65 then
            if watchFarmTargetHealth(model, humanoid) then
                stalledTarget = true
            end
        end
    end
    if stalledTarget then
        task.wait(0.12)
        return
    end

    local activeCount = 0
    for _, model in ipairs(farmAttackTargets) do
        local _, candidateRoot = getEligibleFarmMob(model, farmMobName)
        if candidateRoot and (candidateRoot.Position - playerRoot.Position).Magnitude <= 65 then
            activeCount = activeCount + 1
        end
    end
    local bringSuffix
    if pairGrouped then
        bringSuffix = string.format(" | Bring Mob: %d grouped", tonumber(groupedCount) or activeCount)
    elseif activeCount >= 2 then
        bringSuffix = string.format(" | Bring Mob: %d targets in range; %s", activeCount, tostring(bringStatus))
    else
        bringSuffix = " | Bring Mob: " .. tostring(bringStatus)
    end
    local questReadSuffix = usingPendingQuest and " | quest UI fallback" or ""
    setStatus(string.format("Farm Level | %s | %d target(s) | %s%s%s | Lv. %d",
        farmMobName, activeCount, selectedTool.Name, bringSuffix, questReadSuffix, level))
    attackNearbyQuestMobs(target, farmMobName, selectedTool, farmAttackTargets)
    task.wait(0.06)
end

--// Independent special farms. These workers do not modify Farm Level's quest,
-- Farm Level grouping, damage watchdog, or Bring Mob ownership controller.
local BONE_ENEMY_NAMES = {
    "Reborn Skeleton",
    "Living Zombie",
    "Demonic Soul",
    "Posessed Mummy",
    "Possessed Mummy"
}
local CAKE_ENEMY_NAMES = {
    "Cookie Crafter",
    "Cake Guard",
    "Baking Staff",
    "Head Baker"
}
local ELITE_ENEMY_NAMES = { "Diablo", "Deandre", "Urban" }
local BONE_CAMP_CFRAME = CFrame.new(-9506.234375, 172.130615234375, 6117.0771484375)
local CAKE_CAMP_CFRAME = CFrame.new(-2130.80712890625, 69.95634460449219, -12327.83984375)

local function hasInventoryItem(itemName)
    local character = getCharacter()
    local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
    return (character and character:FindFirstChild(itemName) ~= nil)
        or (backpack and backpack:FindFirstChild(itemName) ~= nil)
end

local function enemyNameMatchesAny(modelName, names, allowBossSuffix)
    local normalized = normalizeMobName(modelName):lower()
    for _, expectedName in ipairs(names) do
        local expected = expectedName:lower()
        if normalized == expected then
            return true
        end
        if allowBossSuffix and normalized:sub(1, #expected + 1) == expected .. " " then
            return true
        end
    end
    return false
end

local function findNearestNamedEnemy(folder, names, allowBossSuffix)
    if not folder then return nil end
    local playerRoot = getRoot()
    local best, bestDistance
    for _, model in ipairs(folder:GetChildren()) do
        if model:IsA("Model") and enemyNameMatchesAny(model.Name, names, allowBossSuffix) then
            local humanoid = model:FindFirstChildOfClass("Humanoid")
            local root = model:FindFirstChild("HumanoidRootPart")
            if humanoid and root and humanoid.Health > 0 then
                local distance = playerRoot and (root.Position - playerRoot.Position).Magnitude or 0
                if not best or distance < bestDistance then
                    best, bestDistance = model, distance
                end
            end
        end
    end
    return best
end

local function getQuestTitleText()
    local playerGui = LocalPlayer:FindFirstChild("PlayerGui")
    local main = playerGui and playerGui:FindFirstChild("Main")
    local questFrame = main and main:FindFirstChild("Quest")
    local container = questFrame and questFrame:FindFirstChild("Container")
    local titleFolder = container and container:FindFirstChild("QuestTitle")
    local title = titleFolder and titleFolder:FindFirstChild("Title")
    return questFrame and questFrame.Visible == true, title and title.Text or ""
end

local function attackSingleSpecialEnemy(model, selectedTool)
    local category = Hub.Settings.WeaponCategory
    local humanoid = model and model:FindFirstChildOfClass("Humanoid")
    local root = model and model:FindFirstChild("HumanoidRootPart")
    local playerRoot = getRoot()
    if not humanoid or humanoid.Health <= 0 or not root or not playerRoot
        or (root.Position - playerRoot.Position).Magnitude > 65 then
        return
    end

    if category == "Blox Fruit" then
        local interval = math.max(0.8, Hub.Settings.AttackInterval)
        if os.clock() - LastFruitSkillAt >= interval and selectedTool then
            LastFruitSkillAt = os.clock()
            pressFruitSkill()
        end
        return
    elseif category == "Gun" then
        local interval = math.max(0.35, Hub.Settings.AttackInterval)
        if os.clock() - LastAttackAt >= interval and selectedTool then
            LastAttackAt = os.clock()
            pcall(function() selectedTool:Activate() end)
        end
        return
    end

    if os.clock() - LastAttackAt < Hub.Settings.AttackInterval then
        return
    end
    local hitPart = model:FindFirstChild("Head") or model.PrimaryPart or root
    if not hitPart then return end
    LastAttackAt = os.clock()
    local hitTargets = { { model, root } }
    local ok, err = pcall(function()
        RegisterAttack:FireServer(0.16, 1)
        local global = getGlobalModule()
        if global and type(global.SendHitsToServer) == "function" then
            global.SendHitsToServer(hitPart, hitTargets)
        else
            RegisterHit:FireServer(hitPart, hitTargets)
        end
    end)
    if not ok then
        warn("[MinhDZ Hub] Special farm attack error: " .. tostring(err))
    end
end

local function fightSpecialEnemy(model, token, modeLabel, featureName)
    featureName = featureName or "SpecialFarm"
    local humanoid = model and model:FindFirstChildOfClass("Humanoid")
    local targetRoot = model and model:FindFirstChild("HumanoidRootPart")
    local playerRoot = getRoot()
    if not humanoid or humanoid.Health <= 0 or not targetRoot or not playerRoot then
        stopHover()
        return
    end

    local targetPosition = targetRoot.Position + Vector3.new(0, Hub.Settings.AttackHeight, 0)
    local distance = (playerRoot.Position - targetPosition).Magnitude
    if distance > 18 then
        stopHover()
        setStatus(string.format("%s | travelling to %s | %.0f studs", modeLabel, model.Name, distance))
        moveFarmTo(CFrame.lookAt(targetPosition, targetRoot.Position), token, featureName)
        return
    end

    if not startHoverAboveTarget(targetRoot, token, nil, featureName) then
        return
    end
    local selectedTool = equipSelectedWeapon()
    if not selectedTool then
        setStatus(modeLabel .. " | selected weapon not found: " .. tostring(Hub.Settings.WeaponCategory))
        task.wait(0.8)
        return
    end
    if humanoid.Health > 0 then
        setStatus(string.format("%s | attacking %s | HP %.0f", modeLabel, model.Name, humanoid.Health))
        attackSingleSpecialEnemy(model, selectedTool)
    end
end

local function requestCakePortalIfReady(modeLabel)
    if os.clock() - Hub.LastCakeSpawnerCall < 4 then
        return nil
    end
    Hub.LastCakeSpawnerCall = os.clock()
    local ok, result = pcall(function()
        return CommF:InvokeServer("CakePrinceSpawner")
    end)
    if not ok then
        setStatus(modeLabel .. " | CakePrinceSpawner request failed: " .. tostring(result))
        return nil
    end

    local message = tostring(result or "")
    if message:find("Do you want to open the portal now?", 1, true) then
        local openOk, openResult = pcall(function()
            return CommF:InvokeServer("CakePrinceSpawner")
        end)
        if openOk then
            setStatus(modeLabel .. " | portal request sent; waiting for boss spawn")
        else
            setStatus(modeLabel .. " | portal request failed: " .. tostring(openResult))
        end
    elseif message:find("%d+%s*/%s*500") then
        setStatus(modeLabel .. " | " .. message)
    end
    return message
end

local function findBossOrSpawn(names)
    local enemies = workspace:FindFirstChild("Enemies")
    local live = findNearestNamedEnemy(enemies, names, true)
    if live then return live, true end
    local replicated = findNearestNamedEnemy(ReplicatedStorage, names, true)
    if replicated then return replicated, false end
    return nil, false
end

local function farmCakeMobs(token, modeLabel)
    local enemies = workspace:FindFirstChild("Enemies")
    local target = findNearestNamedEnemy(enemies, CAKE_ENEMY_NAMES, false)
    if target then
        fightSpecialEnemy(target, token, modeLabel .. " | Cake Island mobs")
        return true
    end

    local replicated = findNearestNamedEnemy(ReplicatedStorage, CAKE_ENEMY_NAMES, false)
    if replicated then
        local targetRoot = replicated:FindFirstChild("HumanoidRootPart")
        if targetRoot then
            stopHover()
            setStatus(modeLabel .. " | waiting for cake mob: " .. replicated.Name)
            moveFarmTo(targetRoot.CFrame * CFrame.new(0, Hub.Settings.AttackHeight, 0), token, "SpecialFarm")
            return true
        end
    end

    stopHover()
    local root = getRoot()
    if root and (root.Position - CAKE_CAMP_CFRAME.Position).Magnitude > 18 then
        setStatus(modeLabel .. " | searching Cake Island mobs")
        moveFarmTo(CAKE_CAMP_CFRAME, token, "SpecialFarm")
    else
        setStatus(modeLabel .. " | waiting for Cake Island mobs / boss spawn")
        task.wait(1)
    end
    return false
end

local function doughKingPrerequisiteStep(token)
    -- Reuse the source script's prerequisite order conservatively: process an
    -- existing Red Key with Cake Scientist, request Elite Hunter when no quest
    -- is active, and only open the cake portal when Sweet Chalice is present.
    local hasSweetChalice = hasInventoryItem("Sweet Chalice")
    local hasGodsChalice = hasInventoryItem("God's Chalice")
    local hasRedKey = hasInventoryItem("Red Key")

    if hasGodsChalice and not hasSweetChalice then
        if os.clock() - Hub.LastDoughNpcCall >= 5 then
            Hub.LastDoughNpcCall = os.clock()
            local ok, response = pcall(function()
                return CommF:InvokeServer("SweetChaliceNpc")
            end)
            if ok and type(response) == "string" and response:find("Where", 1, true) then
                pcall(function() CommF:InvokeServer("SweetChaliceNpc") end)
                setStatus("Farm Dough King | Sweet Chalice NPC interaction requested")
            elseif not ok then
                setStatus("Farm Dough King | Sweet Chalice NPC unavailable: " .. tostring(response))
            else
                setStatus("Farm Dough King | God's Chalice found; check Sweet Chalice NPC requirements")
            end
        end
        return true
    end

    if hasSweetChalice then
        requestCakePortalIfReady("Farm Dough King")
        return farmCakeMobs(token, "Farm Dough King")
    end

    if hasRedKey then
        if os.clock() - Hub.LastDoughNpcCall >= 5 then
            Hub.LastDoughNpcCall = os.clock()
            local ok, result = pcall(function()
                return CommF:InvokeServer("CakeScientist", "Check")
            end)
            if ok then
                setStatus("Farm Dough King | Red Key checked with Cake Scientist")
            else
                setStatus("Farm Dough King | Cake Scientist check failed: " .. tostring(result))
            end
        end
        task.wait(0.5)
        return true
    end

    local questVisible, questTitle = getQuestTitleText()
    local eliteName = nil
    for _, name in ipairs(ELITE_ENEMY_NAMES) do
        if questTitle:find(name, 1, true) then
            eliteName = name
            break
        end
    end

    if eliteName then
        local enemies = workspace:FindFirstChild("Enemies")
        local target = findNearestNamedEnemy(enemies, { eliteName }, false)
        if target then
            fightSpecialEnemy(target, token, "Farm Dough King | Elite Hunter")
            return true
        end
        local replicated = findNearestNamedEnemy(ReplicatedStorage, { eliteName }, false)
        local replicatedRoot = replicated and replicated:FindFirstChild("HumanoidRootPart")
        if replicatedRoot then
            stopHover()
            setStatus("Farm Dough King | waiting for Elite target " .. eliteName)
            moveFarmTo(replicatedRoot.CFrame * CFrame.new(0, Hub.Settings.AttackHeight, 0), token, "SpecialFarm")
            return true
        end
        setStatus("Farm Dough King | Elite Hunter target not spawned: " .. eliteName)
        task.wait(1)
        return true
    end

    if not questVisible and os.clock() - Hub.LastEliteHunterCall >= 8 then
        Hub.LastEliteHunterCall = os.clock()
        local ok, result = pcall(function()
            return CommF:InvokeServer("EliteHunter")
        end)
        if not ok then
            setStatus("Farm Dough King | Elite Hunter request failed: " .. tostring(result))
        else
            setStatus("Farm Dough King | Elite Hunter quest requested; waiting for Red Key / Sweet Chalice")
        end
    else
        setStatus("Farm Dough King | needs God's Chalice / Sweet Chalice or an Elite Hunter Red Key")
        task.wait(1)
    end
    return true
end

local function specialFarmStep(token)
    if not isFeatureActive("SpecialFarm", token) then return end
    local mode = Hub.Settings.SelectedFarmMode
    if mode == "Farm Level" then
        setStatus("Select a special farm type or use Farm Level")
        task.wait(0.5)
        return
    end
    if getSeaIndex() ~= 3 then
        stopHover()
        setStatus(mode .. " | available in Third Sea only")
        task.wait(2)
        return
    end

    local character = getCharacter()
    local humanoid = getHumanoid()
    if not character or not humanoid or humanoid.Health <= 0 or not getRoot() then
        stopHover()
        setStatus(mode .. " | waiting for character")
        task.wait(1)
        return
    end

    if mode == "Farm Bone" then
        local enemies = workspace:FindFirstChild("Enemies")
        local target = findNearestNamedEnemy(enemies, BONE_ENEMY_NAMES, false)
        if target then
            fightSpecialEnemy(target, token, "Farm Bone")
            return
        end
        local replicated = findNearestNamedEnemy(ReplicatedStorage, BONE_ENEMY_NAMES, false)
        local replicatedRoot = replicated and replicated:FindFirstChild("HumanoidRootPart")
        if replicatedRoot then
            stopHover()
            setStatus("Farm Bone | waiting for " .. replicated.Name)
            moveFarmTo(replicatedRoot.CFrame * CFrame.new(0, Hub.Settings.AttackHeight, 0), token, "SpecialFarm")
            return
        end
        local root = getRoot()
        if root and (root.Position - BONE_CAMP_CFRAME.Position).Magnitude > 18 then
            stopHover()
            setStatus("Farm Bone | travelling to Haunted Castle")
            moveFarmTo(BONE_CAMP_CFRAME, token, "SpecialFarm")
        else
            setStatus("Farm Bone | searching for Reborn Skeleton / Living Zombie / Demonic Soul / Possessed Mummy")
            task.wait(1)
        end
        return
    end

    if mode == "Farm Cake Prince" then
        local boss, isLive = findBossOrSpawn({ "Cake Prince" })
        if boss and isLive then
            fightSpecialEnemy(boss, token, "Farm Cake Prince | boss")
            return
        elseif boss and not isLive then
            local bossRoot = boss:FindFirstChild("HumanoidRootPart")
            if bossRoot then
                stopHover()
                setStatus("Farm Cake Prince | boss is queued; moving to spawn")
                moveFarmTo(bossRoot.CFrame * CFrame.new(0, Hub.Settings.AttackHeight, 0), token, "SpecialFarm")
                return
            end
        end
        requestCakePortalIfReady("Farm Cake Prince")
        farmCakeMobs(token, "Farm Cake Prince")
        return
    end

    if mode == "Farm Dough King" then
        local boss, isLive = findBossOrSpawn({ "Dough King" })
        if boss and isLive then
            fightSpecialEnemy(boss, token, "Farm Dough King | boss")
            return
        elseif boss and not isLive then
            local bossRoot = boss:FindFirstChild("HumanoidRootPart")
            if bossRoot then
                stopHover()
                setStatus("Farm Dough King | boss is queued; moving to spawn")
                moveFarmTo(bossRoot.CFrame * CFrame.new(0, Hub.Settings.AttackHeight, 0), token, "SpecialFarm")
                return
            end
        end
        doughKingPrerequisiteStep(token)
        return
    end

    stopHover()
    setStatus("Unknown farm mode: " .. tostring(mode))
    task.wait(1)
end

--// Sea-aware material and boss farms. These use the existing movement/hover
-- and registered-hit helpers, and never run alongside another farm worker.
local MATERIAL_OPTIONS_BY_SEA = {
    [1] = { "Scrap Metal", "Leather", "Angel Wings", "Magma Ore", "Fish Tail" },
    [2] = { "Scrap Metal", "Leather", "Radioactive Material", "Mystic Droplet", "Magma Ore", "Vampire Fang" },
    [3] = { "Scrap Metal", "Leather", "Demonic Wisp", "Conjured Cocoa", "Dragon Scale", "Gunpowder", "Fish Tail", "Mini Tusk", "Hydra Enforcer", "Venomous Assailant" }
}

-- NPC choices are based on the supplied HDanh/Kaitun material maps. Some
-- materials drop from several NPCs; the worker picks the nearest live candidate.
local MATERIAL_FARM_DATA = {
    -- Exact mob targets are translated from MaterialMon() in the supplied
    -- HDanh reference. Keep one named source mob per material/Sea so the farm
    -- does not accidentally attack an unrelated NPC just because it is nearby.
    [1] = {
        ["Scrap Metal"] = { "Brute" },
        ["Leather"] = { "Brute" },
        ["Angel Wings"] = { "God's Guard" },
        ["Magma Ore"] = { "Military Spy" },
        ["Fish Tail"] = { "Fishman Warrior" }
    },
    [2] = {
        ["Scrap Metal"] = { "Swan Pirate" },
        ["Leather"] = { "Marine Captain" },
        ["Radioactive Material"] = { "Factory Staff" },
        ["Mystic Droplet"] = { "Water Fighter" },
        ["Magma Ore"] = { "Magma Ninja" },
        ["Vampire Fang"] = { "Vampire" }
    },
    [3] = {
        ["Scrap Metal"] = { "Jungle Pirate" },
        ["Leather"] = { "Jungle Pirate" },
        ["Demonic Wisp"] = { "Demonic Soul" },
        ["Conjured Cocoa"] = { "Chocolate Bar Battler" },
        ["Dragon Scale"] = { "Dragon Crew Archer" },
        ["Gunpowder"] = { "Pistol Billionaire" },
        ["Fish Tail"] = { "Fishman Raider" },
        ["Mini Tusk"] = { "Mythological Pirate" },
        -- These two entries exist in the reference dropdown, but its
        -- MaterialMon() function does not define a separate farming target.
        -- They intentionally remain unavailable rather than inventing a drop.
    }
}

local BOSS_NAMES_BY_SEA = {
    [1] = {
        "The Gorilla King", "Bobby", "The Saw", "Yeti", "Mob Leader",
        "Vice Admiral", "Warden", "Chief Warden", "Swan", "Magma Admiral",
        "Fishman Lord", "Wysper", "Thunder God", "Cyborg", "Saber Expert",
        "Ice Admiral", "Greybeard"
    },
    [2] = {
        "Diamond", "Jeremy", "Fajita", "Don Swan", "Smoke Admiral",
        "Awakened Ice Admiral", "Tide Keeper", "Darkbeard", "Cursed Captain", "Order", "Core"
    },
    [3] = {
        "Stone", "Hydra Leader", "Kilo Admiral", "Captain Elephant", "Beautiful Pirate",
        "Cake Queen", "Longma", "Soul Reaper", "rip_indra True Form", "rip_indra",
        "Cake Prince", "Dough King", "Tyrant of the Skies"
    }
}

local function findSpawnCFrameForNames(names, allowBossSuffix)
    local folders = {}
    local worldOrigin = workspace:FindFirstChild("_WorldOrigin")
    local replicatedSpawns = ReplicatedStorage:FindFirstChild("FortBuilderReplicatedSpawnPositionsFolder")
    local worldSpawns = worldOrigin and worldOrigin:FindFirstChild("EnemySpawns")
    if replicatedSpawns then table.insert(folders, replicatedSpawns) end
    if worldSpawns then table.insert(folders, worldSpawns) end

    local playerRoot = getRoot()
    local bestCFrame, bestDistance
    for _, folder in ipairs(folders) do
        for _, spawnObject in ipairs(folder:GetChildren()) do
            local candidates = { spawnObject.Name, tostring(spawnObject) }
            if spawnObject:IsA("StringValue") then
                table.insert(candidates, spawnObject.Value)
            end
            for _, candidate in ipairs(candidates) do
                if enemyNameMatchesAny(candidate, names, allowBossSuffix) then
                    local spawnCFrame = getObjectCFrame(spawnObject)
                    if spawnCFrame then
                        local distance = playerRoot and (playerRoot.Position - spawnCFrame.Position).Magnitude or 0
                        if not bestDistance or distance < bestDistance then
                            bestCFrame, bestDistance = spawnCFrame, distance
                        end
                    end
                    break
                end
            end
        end
    end
    return bestCFrame
end

-- Materials invokes the same Bring Mob algorithm as Farm Level with its own
-- controller key, so the group map and NPC records remain completely separate.
-- Only NPCs matching the selected material's mapped mob name are recruited.
local function fightMaterialEnemy(model, token, modeLabel, featureName)
    featureName = featureName or "MaterialFarm"
    if not isFeatureActive(featureName, token) then
        return
    end

    local mobName = model and model.Name
    local group = getFarmTargetPair(model, mobName, "MaterialFarm")
    if #group == 0 then
        restoreAllBroughtMobs("MaterialFarm")
        Hub.ClearFarmTarget("MaterialFarm")
        stopHover()
        return
    end

    local farmTargets, bringStatus, pairGrouped, groupedCount = bringFarmMobPair(group, "MaterialFarm")
    local primary = farmTargets[1]
    local primaryHumanoid, primaryRoot = getEligibleFarmMob(primary, mobName, "MaterialFarm")
    local playerRoot = getRoot()
    if not primaryHumanoid or not primaryRoot or not playerRoot then
        task.wait(0.1)
        return
    end

    local secondRoot
    local anchorPosition = primaryRoot.Position
    if pairGrouped and #farmTargets > 1 then
        local _, firstRoot = getEligibleFarmMob(farmTargets[1], mobName, "MaterialFarm")
        local _, nextRoot = getEligibleFarmMob(farmTargets[2], mobName, "MaterialFarm")
        if firstRoot and nextRoot then
            secondRoot = nextRoot
            anchorPosition = (firstRoot.Position + nextRoot.Position) * 0.5
        end
    end

    Hub.SetFarmTarget(mobName, anchorPosition)
    local attackPosition = anchorPosition + Vector3.new(0, Hub.Settings.AttackHeight, 0)
    local distance = (playerRoot.Position - attackPosition).Magnitude
    if distance > 18 then
        stopHover()
        setStatus(string.format("%s | flying to %d-mob group | %s", modeLabel, #farmTargets, bringStatus))
        moveFarmTo(CFrame.lookAt(attackPosition, anchorPosition), token, featureName)
        return
    end

    if not startHoverAboveTarget(primaryRoot, token, secondRoot, featureName) then
        return
    end
    if (playerRoot.Position - attackPosition).Magnitude > 7 then
        setStatus(modeLabel .. " | stabilizing Bring Mob hover")
        task.wait(0.08)
        return
    end

    local stalledTarget = false
    for _, targetModel in ipairs(farmTargets) do
        local targetHumanoid = targetModel:FindFirstChildOfClass("Humanoid")
        if targetHumanoid and watchFarmTargetHealth(targetModel, targetHumanoid, "MaterialFarm") then
            stalledTarget = true
        end
    end
    if stalledTarget then
        task.wait(0.12)
        return
    end

    local selectedTool = equipSelectedWeapon()
    if not selectedTool then
        setStatus(modeLabel .. " | selected weapon not found: " .. tostring(Hub.Settings.WeaponCategory))
        task.wait(0.8)
        return
    end

    setStatus(string.format("%s | %d/5 mobs grouped | %s | %s", modeLabel, groupedCount, selectedTool.Name, bringStatus))
    attackNearbyQuestMobs(primary, mobName, selectedTool, farmTargets)
end

local function targetFarmStep(token, featureName, targetNames, modeLabel, allowBossSuffix, allowSpawnTravel)
    if not isFeatureActive(featureName, token) then
        return
    end
    local enemies = workspace:FindFirstChild("Enemies")
    local target = findNearestNamedEnemy(enemies, targetNames, allowBossSuffix == true)
    if target then
        if featureName == "MaterialFarm" then
            fightMaterialEnemy(target, token, modeLabel .. " | " .. target.Name, featureName)
        else
            fightSpecialEnemy(target, token, modeLabel .. " | " .. target.Name, featureName)
        end
        return
    end

    -- A cleared wave must release the previous material NPC group before waiting
    -- for the next spawn so no old BodyPosition constraint remains active.
    if featureName == "MaterialFarm" then
        restoreAllBroughtMobs("MaterialFarm")
        Hub.ClearFarmTarget("MaterialFarm")
    end

    local queued = allowSpawnTravel ~= false and findNearestNamedEnemy(ReplicatedStorage, targetNames, allowBossSuffix == true) or nil
    local queuedRoot = queued and queued:FindFirstChild("HumanoidRootPart")
    if queuedRoot then
        stopHover()
        setStatus(modeLabel .. " | travelling to spawn: " .. queued.Name)
        moveFarmTo(queuedRoot.CFrame * CFrame.new(0, Hub.Settings.AttackHeight, 0), token, featureName)
        return
    end

    local spawnCFrame = allowSpawnTravel ~= false and findSpawnCFrameForNames(targetNames, allowBossSuffix == true) or nil
    local root = getRoot()
    if spawnCFrame and root then
        local waitPosition = spawnCFrame.Position + Vector3.new(0, Hub.Settings.AttackHeight, 0)
        if (root.Position - waitPosition).Magnitude > 22 then
            stopHover()
            setStatus(modeLabel .. " | travelling to spawn area")
            moveFarmTo(CFrame.lookAt(waitPosition, spawnCFrame.Position), token, featureName)
            return
        end
        Hub.StartHoverAtPosition(waitPosition, token, featureName)
        setStatus(modeLabel .. " | waiting for target spawn")
    elseif root then
        local holdPosition = Hub.Hover.AnchorPosition
        if typeof(holdPosition) ~= "Vector3" or not Hub.Hover.Connection then
            holdPosition = root.Position + Vector3.new(0, 3, 0)
        end
        Hub.StartHoverAtPosition(holdPosition, token, featureName)
        setStatus(modeLabel .. " | waiting for target in this server")
    else
        setStatus(modeLabel .. " | waiting for character")
    end
    task.wait(0.75)
end

local function materialFarmStep(token)
    local sea = getSeaIndex()
    local selected = Hub.Settings.SelectedMaterial
    local seaData = MATERIAL_FARM_DATA[sea]
    local targets = seaData and seaData[selected]
    if not targets then
        stopHover()
        setStatus("Farm Materials | no NPC mapping for " .. tostring(selected) .. " in the supplied reference (Sea " .. tostring(sea) .. ")")
        task.wait(1)
        return
    end
    targetFarmStep(token, "MaterialFarm", targets, "Farm Material | " .. selected, false)
end

local function bossFarmStep(token)
    local sea = getSeaIndex()
    local bossList = BOSS_NAMES_BY_SEA[sea] or {}
    local selected = Hub.Settings.SelectedBoss
    if not table.find(bossList, selected) then
        selected = bossList[1]
        Hub.Settings.SelectedBoss = selected
    end
    if not selected then
        setStatus("Farm Boss | no boss list for current sea")
        task.wait(1)
        return
    end
    targetFarmStep(token, "BossFarm", { selected }, "Farm Boss | " .. selected, true)
end

local function bossFarmAllStep(token)
    local sea = getSeaIndex()
    local bossList = BOSS_NAMES_BY_SEA[sea] or {}
    if #bossList == 0 then
        setStatus("Farm All Boss | no boss list for current sea")
        task.wait(1)
        return
    end
    -- All Boss mode deliberately targets only boss models already alive in
    -- Workspace.Enemies; it must not fly to a dormant ReplicatedStorage template.
    targetFarmStep(token, "BossFarmAll", bossList, "Farm All Boss | Sea " .. tostring(sea), true, false)
end

-- Forward declaration is shared by Auto Chest's completion path and shop workers.
local stopFeature

-- Auto Chest route checkpoints come from the user's earlier island-navigation
-- reference. The route is a fallback for StreamingEnabled servers: after local
-- chests are exhausted, fly to the next island, wait for streaming, then rescan.
local CHEST_ISLANDS_BY_SEA = {
    [1] = {
        { Name = "WindMill", CFrame = CFrame.new(979.799, 16.516, 1429.047) },
        { Name = "Marine", CFrame = CFrame.new(-2566.43, 6.856, 2045.256) },
        { Name = "Middle Town", CFrame = CFrame.new(-690.331, 15.094, 1582.238) },
        { Name = "Jungle", CFrame = CFrame.new(-1612.796, 36.852, 149.128) },
        { Name = "Pirate Village", CFrame = CFrame.new(-1181.309, 4.751, 3803.546) },
        { Name = "Desert", CFrame = CFrame.new(944.158, 20.92, 4373.3) },
        { Name = "Snow Island", CFrame = CFrame.new(1347.807, 104.668, -1319.737) },
        { Name = "MarineFord", CFrame = CFrame.new(-4914.821, 50.964, 4281.028) },
        { Name = "Magma Village", CFrame = CFrame.new(-5247.716, 12.884, 8504.969) },
        { Name = "Fountain City", CFrame = CFrame.new(5127.128, 59.501, 4105.446) },
        { Name = "Sky Island 1", CFrame = CFrame.new(-483.734, 332.038, 595.327) },
        { Name = "Sky Island 2", CFrame = CFrame.new(2284.414, 15.152, 875.725) },
        { Name = "Sky Island 3", CFrame = CFrame.new(-2448.53, 73.016, -3210.631) },
        { Name = "Prison", CFrame = CFrame.new(4875.33, 5.652, 734.85) },
        { Name = "Colosseum", CFrame = CFrame.new(-11.311, 29.277, 2771.522) },
        { Name = "Under Water Island", CFrame = CFrame.new(-2850.201, 7.392, 5354.993) },
        { Name = "Shank Room", CFrame = CFrame.new(-1442.166, 29.879, -28.355) },
        { Name = "Underwater City", CFrame = CFrame.new(61163.852, 11.68, 1819.784) }
    },
    [2] = {
        { Name = "The Cafe", CFrame = CFrame.new(-380.479, 77.22, 255.826) },
        { Name = "Dark Area", CFrame = CFrame.new(3780.03, 22.652, -3498.586) },
        { Name = "Factory", CFrame = CFrame.new(424.127, 211.162, -427.54) },
        { Name = "Colosseum", CFrame = CFrame.new(-1503.622, 219.796, 1369.31) },
        { Name = "Zombie Island", CFrame = CFrame.new(-5622.033, 492.196, -781.786) },
        { Name = "Two Snow Mountain", CFrame = CFrame.new(753.143, 408.236, -5274.615) },
        { Name = "Punk Hazard", CFrame = CFrame.new(-6127.654, 15.952, -5040.286) },
        { Name = "Cursed Ship", CFrame = CFrame.new(923.402, 125.057, 32885.875) },
        { Name = "Ice Castle", CFrame = CFrame.new(6148.412, 294.387, -6741.117) },
        { Name = "Forgotten Island", CFrame = CFrame.new(-3032.764, 317.897, -10075.373) },
        { Name = "Flamingo Mansion", CFrame = CFrame.new(-281.937, 306.131, 609.28) },
        { Name = "Flamingo Room", CFrame = CFrame.new(2284.912, 15.152, 905.483) },
        { Name = "Ussop Island", CFrame = CFrame.new(4816.862, 8.46, 2863.82) },
        { Name = "Mini Sky Island", CFrame = CFrame.new(-288.741, 49326.316, -35248.594) }
    },
    [3] = {
        { Name = "Mansion", CFrame = CFrame.new(-12471.17, 374.94, -7551.678) },
        { Name = "Port Town", CFrame = CFrame.new(-226.751, 20.603, 5538.34) },
        { Name = "Great Tree", CFrame = CFrame.new(2681.274, 1682.809, -7190.985) },
        { Name = "Hydra Island", CFrame = CFrame.new(5291.249, 1005.443, 393.762) },
        { Name = "Floating Turtle", CFrame = CFrame.new(-13274.528, 531.821, -7579.223) },
        { Name = "Haunted Castle", CFrame = CFrame.new(-9515.372, 164.006, 5786.061) },
        { Name = "Ice Cream Island", CFrame = CFrame.new(-902.568, 79.932, -10988.848) },
        { Name = "Peanut Island", CFrame = CFrame.new(-2062.748, 50.474, -10232.568) },
        { Name = "Cake Island", CFrame = CFrame.new(-1884.775, 19.328, -11666.897) },
        { Name = "Cocoa Island", CFrame = CFrame.new(87.943, 73.555, -12319.465) },
        { Name = "Candy Island", CFrame = CFrame.new(-1014.424, 149.111, -14555.963) },
        { Name = "Tiki Outpost", CFrame = CFrame.new(-16218.683, 9.086, 445.618) },
        { Name = "Dragon Dojo", CFrame = CFrame.new(5743.319, 1206.91, 936.011) },
        { Name = "MiniSky", CFrame = CFrame.new(-288.741, 49326.316, -35248.594) },
        { Name = "Castle On The Sea", CFrame = CFrame.new(-5075.509, 314.516, -3150.022) }
    }
}

local function getNearestChestIslandIndex(route, position)
    local closestIndex, closestDistance
    for index, checkpoint in ipairs(route) do
        local distance = (checkpoint.CFrame.Position - position).Magnitude
        if not closestDistance or distance < closestDistance then
            closestIndex, closestDistance = index, distance
        end
    end
    return closestIndex or 1
end

--// Auto Chest: find active chest instances and travel to their touch parts.
local function getChestPart(instance)
    if not instance or not instance.Parent then return nil end
    if instance:IsA("BasePart") then return instance end
    if instance:IsA("Model") then
        return instance.PrimaryPart or instance:FindFirstChildWhichIsA("BasePart", true)
    end
    return instance:FindFirstChildWhichIsA("BasePart", true)
end

local chestScanCache = { At = -math.huge, Part = nil, Distance = nil, Instance = nil }
local chestLegacyScanAt = -math.huge
local chestLegacyCandidates = {}
local chestCooldowns = setmetatable({}, { __mode = "k" })

function Hub.GetChestIdentity(instance)
    if not instance then return nil end
    if instance.Name:lower():match("^chest%d*$") then
        return instance
    end
    local ancestor = instance.Parent
    while ancestor and ancestor ~= workspace do
        if ancestor.Name:lower():match("^chest%d*$") then
            return ancestor
        end
        ancestor = ancestor.Parent
    end
    return instance
end

local function findNearestChest()
    local now = os.clock()
    local cachedPart = chestScanCache.Part
    local cachedInstance = chestScanCache.Instance
    if now - chestScanCache.At < 0.75 then
        if cachedPart and cachedInstance
            and cachedPart:IsDescendantOf(workspace)
            and cachedInstance:IsDescendantOf(workspace)
            and cachedInstance:GetAttribute("IsDisabled") ~= true
            and (chestCooldowns[cachedPart] or 0) <= now then
            return cachedPart, chestScanCache.Distance, cachedInstance
        elseif not cachedPart then
            return nil
        end
    end

    chestScanCache.At = now
    chestScanCache.Part = nil
    chestScanCache.Distance = nil
    chestScanCache.Instance = nil

    local root = getRoot()
    if not root then return nil end

    local candidates = {}
    local seenInstances = {}
    local function addCandidate(item)
        if not item or seenInstances[item] then return end
        seenInstances[item] = true
        table.insert(candidates, item)
    end

    -- Blox Fruits marks its chest instances with _ChestTagged. This catches
    -- streamed-in chest models even when their internal part is not named Chest.
    local taggedOk, tagged = pcall(function()
        return CollectionService:GetTagged("_ChestTagged")
    end)
    if taggedOk and type(tagged) == "table" then
        for _, item in ipairs(tagged) do
            addCandidate(item)
        end
    end

    -- Legacy fallback is only needed when the current server exposes no tagged
    -- chests. Cache it for 8 seconds instead of traversing Workspace every 0.5 s.
    if #candidates == 0 and now - chestLegacyScanAt >= 8 then
        chestLegacyScanAt = now
        table.clear(chestLegacyCandidates)
        for _, item in ipairs(workspace:GetDescendants()) do
            if item.Name:lower():match("^chest%d*$") then
                table.insert(chestLegacyCandidates, item)
            end
        end
    end
    if #candidates == 0 then
        for _, item in ipairs(chestLegacyCandidates) do
            if item and item.Parent then
                addCandidate(item)
            end
        end
    end

    local best, bestDistance, bestInstance
    local seenChestParts = {}
    for _, item in ipairs(candidates) do
        if item:IsDescendantOf(workspace) and item:GetAttribute("IsDisabled") ~= true then
            local identity = Hub.GetChestIdentity(item)
            if identity and identity:IsDescendantOf(workspace)
                and identity:GetAttribute("IsDisabled") ~= true then
                local part = getChestPart(identity)
                if part and part:IsDescendantOf(workspace) and part:GetAttribute("IsDisabled") ~= true
                    and not seenChestParts[part] then
                    seenChestParts[part] = true
                    if (chestCooldowns[part] or 0) <= now then
                        local distance = (part.Position - root.Position).Magnitude
                        if not bestDistance or distance < bestDistance then
                            best, bestDistance, bestInstance = part, distance, identity
                        end
                    end
                end
            end
        end
    end

    chestScanCache.Part = best
    chestScanCache.Distance = bestDistance
    chestScanCache.Instance = bestInstance
    return best, bestDistance, bestInstance
end

local function setAutoChestToggleOff()
    local option = Fluent.Options.AutoChest
    if option and type(option.SetValue) == "function" then
        pcall(function() option:SetValue(false) end)
    end
end

local function finishAutoChestAtLimit()
    local targetCount = math.clamp(math.floor(tonumber(Hub.Settings.ChestTargetCount) or 5), 1, 50)
    -- Disable the worker before updating the UI so no extra chest can be queued.
    stopFeature("AutoChest")
    Hub.ChestPending = nil
    setAutoChestToggleOff()
    setStatus(string.format("Auto Chest | target reached: %d/%d", Hub.ChestCollectedCount, targetCount))
    notify("Auto Chest", string.format("Collected exactly %d/%d chests. Auto Chest stopped.", Hub.ChestCollectedCount, targetCount), 6)
end

local function stopAutoChestForItem(itemName)
    local reason = tostring(itemName or "Special item")
    stopFeature("AutoChest")
    Hub.ChestPending = nil
    Hub.ChestStopReason = nil
    Hub.ChestPausedItem = reason
    setAutoChestToggleOff()
    setStatus("Auto Chest | stopped: detected " .. reason)
    notify("Auto Chest stopped", reason .. " detected. Chest farming has been stopped; re-enable it manually after checking the item.", 7)
end

local function autoChestStep(token)
    if not isFeatureActive("AutoChest", token) then return end

    local rewardStopReason = Hub.ChestStopReason or Hub.GetChestRewardStopReason()
    Hub.ChestStopReason = nil
    if rewardStopReason then
        stopAutoChestForItem(rewardStopReason)
        return
    end

    local targetCount = math.clamp(math.floor(tonumber(Hub.Settings.ChestTargetCount) or 5), 1, 50)
    if Hub.ChestCollectedCount >= targetCount then
        finishAutoChestAtLimit()
        return
    end

    -- A chest counts once, and only after its top-level chest instance disappears.
    -- Tracking the model identity avoids counting both a model and its named child part.
    local pending = Hub.ChestPending
    if pending then
        local chestGone = not pending.Part or not pending.Part:IsDescendantOf(workspace)
            or not pending.Instance or not pending.Instance:IsDescendantOf(workspace)
        local chestDisabled = pending.Instance and pending.Instance.Parent
            and pending.Instance:GetAttribute("IsDisabled") == true
            or pending.Part and pending.Part.Parent and pending.Part:GetAttribute("IsDisabled") == true
        if chestGone or chestDisabled then
            if pending.RunId == Hub.ChestRunId and pending.Instance
                and not Hub.ChestCountedInstances[pending.Instance] then
                Hub.ChestCountedInstances[pending.Instance] = true
                Hub.ChestCollectedCount = math.min(Hub.ChestCollectedCount + 1, targetCount)
            end
            Hub.ChestPending = nil
            chestScanCache.At = -math.huge
            chestScanCache.Part = nil
            chestScanCache.Instance = nil
            setStatus(string.format("Auto Chest | collected %d/%d", Hub.ChestCollectedCount, targetCount))
            if Hub.ChestCollectedCount >= targetCount then
                finishAutoChestAtLimit()
                return
            end
        elseif os.clock() >= pending.VerifyAt then
            if pending.Part then
                chestCooldowns[pending.Part] = os.clock() + 8
            end
            Hub.ChestPending = nil
            chestScanCache.At = -math.huge
            chestScanCache.Part = nil
            chestScanCache.Instance = nil
            setStatus(string.format("Auto Chest | pickup not confirmed | %d/%d", Hub.ChestCollectedCount, targetCount))
            task.wait(0.4)
            return
        else
            task.wait(0.2)
            return
        end
    end

    local character = getCharacter()
    local humanoid = getHumanoid()
    local root = getRoot()
    if not character or not humanoid or humanoid.Health <= 0 or not root then
        setStatus("Auto Chest | waiting for character")
        task.wait(1)
        return
    end

    local chest, distance, chestInstance = findNearestChest()
    if not chest then
        local sea = getSeaIndex()
        local route = CHEST_ISLANDS_BY_SEA[sea] or {}
        if #route > 0 then
            if Hub.ChestIslandSea ~= sea then
                Hub.ChestIslandSea = sea
                Hub.ChestIslandIndex = nil
                Hub.ChestIslandPending = nil
                Hub.ChestIslandArrivedAt = 0
            end

            if not Hub.ChestIslandIndex or Hub.ChestIslandIndex < 1 or Hub.ChestIslandIndex > #route then
                Hub.ChestIslandIndex = getNearestChestIslandIndex(route, root.Position)
                Hub.ChestIslandPending = nil
                Hub.ChestIslandArrivedAt = 0
            end

            local checkpoint = route[Hub.ChestIslandIndex]
            local checkpointDistance = (checkpoint.CFrame.Position - root.Position).Magnitude
            if Hub.ChestIslandPending ~= Hub.ChestIslandIndex then
                Hub.ChestIslandPending = Hub.ChestIslandIndex
                Hub.ChestIslandArrivedAt = 0
            end

            if checkpointDistance > 28 then
                setStatus(string.format("Auto Chest | travelling to %s | %d/%d", checkpoint.Name, Hub.ChestCollectedCount, targetCount))
                moveTo(checkpoint.CFrame, token, "AutoChest")
                return
            end

            if Hub.ChestIslandArrivedAt <= 0 then
                Hub.ChestIslandArrivedAt = os.clock()
                setStatus("Auto Chest | scanning island: " .. checkpoint.Name)
                task.wait(1.8)
                return
            end

            if os.clock() - Hub.ChestIslandArrivedAt < 1.8 then
                task.wait(0.25)
                return
            end

            -- No active streamed chest was found here; rotate and load the next island.
            local previousName = checkpoint.Name
            Hub.ChestIslandIndex = (Hub.ChestIslandIndex % #route) + 1
            Hub.ChestIslandPending = nil
            Hub.ChestIslandArrivedAt = 0
            setStatus(string.format("Auto Chest | no chest at %s; next: %s", previousName, route[Hub.ChestIslandIndex].Name))
            task.wait(0.15)
            return
        end

        setStatus(string.format("Auto Chest | no island route for Sea %d | %d/%d", sea, Hub.ChestCollectedCount, targetCount))
        task.wait(1.5)
        return
    end

    -- A chest was found; clear route wait state so the next empty scan resumes
    -- at the current island and then continues the island rotation.
    Hub.ChestIslandArrivedAt = 0

    if distance and distance > 7 then
        setStatus(string.format("Auto Chest | flying to chest | %d/%d", Hub.ChestCollectedCount, targetCount))
        moveTo(CFrame.new(chest.Position + Vector3.new(0, 2.5, 0)), token, "AutoChest")
    else
        setStatus(string.format("Auto Chest | collecting | %d/%d", Hub.ChestCollectedCount, targetCount))
        if chestInstance and not Hub.ChestCountedInstances[chestInstance] then
            Hub.ChestPending = { Part = chest, Instance = chestInstance, RunId = Hub.ChestRunId, VerifyAt = os.clock() + 2.2 }
        else
            chestScanCache.At = -math.huge
        end
        task.wait(0.25)
    end
end

--// Auto Berry: visit every active BerryBush marker in this server. It does not hop.
local berryRetryAfter = setmetatable({}, { __mode = "k" })

local function resolveBerryBush(tag)
    if not tag or not tag.Parent then return nil end
    local parent = tag.Parent
    local attributes = tag:GetAttributes()
    local berryName, targetPart

    for attributeName, attributeValue in pairs(attributes) do
        if attributeValue ~= nil then
            local candidateName = tostring(attributeValue)
            local candidate = parent:FindFirstChild(candidateName, true)
            if candidate then
                local part = candidate:IsA("BasePart") and candidate or candidate:FindFirstChildWhichIsA("BasePart", true)
                if part then
                    berryName = candidateName
                    targetPart = part
                    break
                end
            end
            if not berryName then
                berryName = tostring(attributeName)
            end
        end
    end

    if not targetPart then
        if tag:IsA("BasePart") then
            targetPart = tag
        elseif parent:IsA("Model") then
            targetPart = parent.PrimaryPart or parent:FindFirstChildWhichIsA("BasePart", true)
        elseif parent:IsA("BasePart") then
            targetPart = parent
        end
    end
    if not targetPart or not targetPart:IsDescendantOf(workspace) then return nil end
    return targetPart, berryName or tag.Name
end

local function findNearestBerry()
    local root = getRoot()
    if not root then return nil end
    local bestTag, bestPart, bestName, bestDistance
    for _, tag in ipairs(CollectionService:GetTagged("BerryBush")) do
        if tag and tag.Parent and (berryRetryAfter[tag] or 0) <= os.clock() then
            local attributes = tag:GetAttributes()
            if next(attributes) ~= nil then
                local part, berryName = resolveBerryBush(tag)
                if part then
                    local distance = (part.Position - root.Position).Magnitude
                    if not bestDistance or distance < bestDistance then
                        bestTag, bestPart, bestName, bestDistance = tag, part, berryName, distance
                    end
                end
            end
        end
    end
    return bestTag, bestPart, bestName, bestDistance
end

local function autoBerryStep(token)
    if not isFeatureActive("AutoBerry", token) then return end
    local character = getCharacter()
    local humanoid = getHumanoid()
    local root = getRoot()
    if not character or not humanoid or humanoid.Health <= 0 or not root then
        setStatus("Auto Berry | waiting for character")
        task.wait(1)
        return
    end

    local tag, part, berryName, distance = findNearestBerry()
    if not tag or not part then
        setStatus("Auto Berry | waiting berry")
        if not Hub.BerryWaitingNotified then
            Hub.BerryWaitingNotified = true
            notify("Auto Berry", "Waiting berry — no active berries remain in this server.", 6)
        end
        task.wait(2)
        return
    end

    Hub.BerryWaitingNotified = false
    setStatus("Auto Berry | collecting " .. tostring(berryName))
    if distance and distance > 5 then
        moveTo(CFrame.new(part.Position + Vector3.new(0, 2, 0)), token, "AutoBerry")
    else
        task.wait(0.45)
    end

    if tag and tag.Parent then
        local currentAttributes = tag:GetAttributes()
        if next(currentAttributes) ~= nil then
            berryRetryAfter[tag] = os.clock() + 3
        else
            berryRetryAfter[tag] = nil
        end
    end
    task.wait(0.25)
end

--// Lightweight local ESP objects; all generated instances are owned and cleaned by this hub.
local ESP_GUI_PREFIX = "MinhDZ_ESP_"
local espPlayerRecords = {}
local espBerryRecords = setmetatable({}, { __mode = "k" })
local espIslandRecords = setmetatable({}, { __mode = "k" })

local function destroyESPRecord(record)
    if not record then return end
    for _, object in ipairs({ record.Billboard, record.Highlight }) do
        if object and object.Parent then
            pcall(function() object:Destroy() end)
        end
    end
end

local function makeESPBillboard(part, name, text, color, offsetY)
    if not part or not part:IsA("BasePart") or not part:IsDescendantOf(workspace) then return nil end
    local billboard = part:FindFirstChild(name)
    if not billboard or not billboard:IsA("BillboardGui") then
        billboard = Instance.new("BillboardGui")
        billboard.Name = name
        billboard.Adornee = part
        billboard.AlwaysOnTop = true
        billboard.LightInfluence = 0
        billboard.Size = UDim2.fromOffset(190, 44)
        billboard.StudsOffset = Vector3.new(0, offsetY or 2.5, 0)
        billboard.Parent = part
        local label = Instance.new("TextLabel")
        label.Name = "Label"
        label.BackgroundTransparency = 1
        label.Size = UDim2.fromScale(1, 1)
        label.Font = Enum.Font.GothamBold
        label.TextSize = 12
        label.TextWrapped = true
        label.TextStrokeTransparency = 0.35
        label.TextColor3 = color
        label.Parent = billboard
    end
    local label = billboard:FindFirstChild("Label")
    if label and label:IsA("TextLabel") then
        label.Text = text
        label.TextColor3 = color
    end
    return billboard
end

local function makeESPHighlight(character, name, fillColor, outlineColor)
    if not character or not character:IsA("Model") then return nil end
    local highlight = character:FindFirstChild(name)
    if not highlight or not highlight:IsA("Highlight") then
        highlight = Instance.new("Highlight")
        highlight.Name = name
        highlight.Adornee = character
        highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
        highlight.Parent = character
    end
    highlight.FillColor = fillColor
    highlight.OutlineColor = outlineColor
    highlight.FillTransparency = 0.78
    highlight.OutlineTransparency = 0.08
    return highlight
end

local function clearESPRecordTable(records)
    for key, record in pairs(records) do
        destroyESPRecord(record)
        records[key] = nil
    end
end

local function updatePlayersESP()
    local seen = {}
    local localRoot = getRoot()
    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= LocalPlayer then
            local character = player.Character
            local humanoid = character and character:FindFirstChildOfClass("Humanoid")
            local head = character and (character:FindFirstChild("Head") or character:FindFirstChild("HumanoidRootPart"))
            if character and humanoid and humanoid.Health > 0 and head and head:IsA("BasePart") then
                seen[player] = true
                local record = espPlayerRecords[player]
                if record and record.Character ~= character then
                    destroyESPRecord(record)
                    record = nil
                end
                local distance = localRoot and math.floor((localRoot.Position - head.Position).Magnitude + 0.5) or 0
                local healthPercent = humanoid.MaxHealth > 0 and math.floor((humanoid.Health / humanoid.MaxHealth) * 100 + 0.5) or 0
                local isEnemy = player.Team ~= LocalPlayer.Team
                local color = isEnemy and Color3.fromRGB(235, 115, 115) or Color3.fromRGB(115, 190, 245)
                local billboard = makeESPBillboard(head, ESP_GUI_PREFIX .. "Player", string.format("%s (@%s)\n%d studs | HP %d%%", player.DisplayName, player.Name, distance, healthPercent), color, 2.5)
                local highlight = makeESPHighlight(character, ESP_GUI_PREFIX .. "PlayerHighlight", color, color)
                espPlayerRecords[player] = { Character = character, Billboard = billboard, Highlight = highlight }
            end
        end
    end
    for player, record in pairs(espPlayerRecords) do
        if not seen[player] then
            destroyESPRecord(record)
            espPlayerRecords[player] = nil
        end
    end
end

function Hub.UpdateBerryESP()
    local seen = {}
    local localRoot = getRoot()
    for _, tag in ipairs(CollectionService:GetTagged("BerryBush")) do
        if tag and tag.Parent and next(tag:GetAttributes()) ~= nil then
            local part, berryName = resolveBerryBush(tag)
            if part then
                seen[tag] = true
                local distance = localRoot and math.floor((localRoot.Position - part.Position).Magnitude + 0.5) or 0
                local billboard = makeESPBillboard(part, ESP_GUI_PREFIX .. "Berry", string.format("Berry: %s\n%d studs", tostring(berryName), distance), Color3.fromRGB(140, 225, 160), 2)
                local record = espBerryRecords[tag]
                if record and record.Part ~= part then destroyESPRecord(record); record = nil end
                espBerryRecords[tag] = { Part = part, Billboard = billboard }
            end
        end
    end
    for tag, record in pairs(espBerryRecords) do
        if not seen[tag] then
            destroyESPRecord(record)
            espBerryRecords[tag] = nil
        end
    end
end

function Hub.UpdateIslandESP()
    local locations = workspace:FindFirstChild("_WorldOrigin")
    locations = locations and locations:FindFirstChild("Locations")
    local seen = {}
    local localRoot = getRoot()
    if locations then
        for _, location in ipairs(locations:GetChildren()) do
            if location.Name ~= "Sea" then
                local part = location:IsA("BasePart") and location or getChestPart(location)
                if part and part:IsDescendantOf(workspace) then
                    seen[location] = true
                    local distance = localRoot and math.floor((localRoot.Position - part.Position).Magnitude + 0.5) or 0
                    local billboard = makeESPBillboard(part, ESP_GUI_PREFIX .. "Island", string.format("%s\n%d studs", location.Name, distance), Color3.fromRGB(130, 205, 235), 3)
                    local record = espIslandRecords[location]
                    if record and record.Part ~= part then destroyESPRecord(record); record = nil end
                    espIslandRecords[location] = { Part = part, Billboard = billboard }
                end
            end
        end
    end
    for location, record in pairs(espIslandRecords) do
        if not seen[location] then
            destroyESPRecord(record)
            espIslandRecords[location] = nil
        end
    end
end

function Hub.ESPPlayersStep()
    updatePlayersESP()
    task.wait(0.7)
end

function Hub.ESPBerryStep()
    Hub.UpdateBerryESP()
    task.wait(0.8)
end

function Hub.ESPIslandsStep()
    Hub.UpdateIslandESP()
    task.wait(1.5)
end

function Hub.ClearAllESP()
    clearESPRecordTable(espPlayerRecords)
    clearESPRecordTable(espBerryRecords)
    clearESPRecordTable(espIslandRecords)
end

--// Selected weapons are equipped by Farm Level / SpecialFarm workers only.
-- With both farm workers OFF, the player keeps normal manual weapon control.

--// Auto Buso follows Kaitun's character-spawn behavior: wait for the character,
-- check Character.HasBuso first, then invoke the toggle remote once only if absent.
-- Never poll the toggle remote: repeated calls can turn Buso back OFF.
function Hub.AutoBusoStep()
    local character = getCharacter()
    if not character then
        Hub.BusoCharacter = nil
        Hub.BusoAttemptedCharacter = nil
        task.wait(0.75)
        return
    end

    if Hub.BusoCharacter ~= character then
        Hub.BusoCharacter = character
        Hub.BusoCharacterReadyAt = os.clock()
        Hub.BusoAttemptedCharacter = nil
    end

    if hasBuso(character) then
        Hub.BusoAttemptedCharacter = character
        setStatus("Auto Buso: active")
        task.wait(2)
        return
    end

    -- One attempt per spawned character. The 3-second delay mirrors the
    -- supplied Kaitun startup activation while allowing Character data to load.
    if Hub.BusoAttemptedCharacter == character then
        task.wait(2)
        return
    end
    if os.clock() - Hub.BusoCharacterReadyAt < 3 then
        task.wait(0.4)
        return
    end
    if not character:FindFirstChildOfClass("Humanoid") or not character:FindFirstChild("HumanoidRootPart") then
        return
    end

    -- Mark before invoking so even an ambiguous remote response cannot cause
    -- a second toggle on this same character.
    Hub.BusoAttemptedCharacter = character
    local ok, result = pcall(function()
        return CommF:InvokeServer("Buso")
    end)
    if not ok then
        warn("[MinhDZ Hub] Auto Buso activation error: " .. tostring(result))
        setStatus("Auto Buso activation error: " .. tostring(result))
    else
        setStatus("Auto Buso activation sent; waiting for HasBuso")
    end
end

--// Auto Stats follows the reference AutomateStats + AutoStats concept, but uses
--// exactly one selected target at a time. Changing the dropdown is the only way
--// to redirect future points; no second stat can be selected concurrently.
Hub.AutoStatRemoteNames = {
    ["Melee"] = "Melee",
    ["Sword"] = "Sword",
    ["Gun"] = "Gun",
    ["Defense"] = "Defense",
    ["Blox Fruit"] = "Demon Fruit"
}
Hub.MaxStatPointsPerRequest = 100

function Hub.PauseAutoStats(reason)
    local feature = Hub.Features.AutoStats
    local option = Fluent.Options.AutoStats
    if option then
        pcall(function() option:SetValue(false) end)
    end
    if feature.Enabled then
        feature.Enabled = false
        feature.Token = feature.Token + 1
    end
    notify("MinhDZ Hub", "Auto Stats paused: " .. tostring(reason), 6)
end

function Hub.GetAvailableStatPoints()
    local data = LocalPlayer:FindFirstChild("Data")
    local points = data and data:FindFirstChild("Points")
    return points and math.max(0, math.floor(tonumber(points.Value) or 0)) or nil
end

function Hub.AutoStatsStep()
    if os.clock() - Hub.LastStatAllocation < 0.45 then
        return
    end

    local selectedCategory = Hub.Settings.AutoStatCategory
    local remoteStat = Hub.AutoStatRemoteNames[selectedCategory]
    if not remoteStat then
        setStatus("Auto Stats: choose Melee, Defense, Sword, Gun or Blox Fruit")
        return
    end

    local availablePoints = Hub.GetAvailableStatPoints()
    if availablePoints == nil then
        setStatus("Auto Stats: player stat data is not ready")
        return
    end
    if availablePoints < 1 then
        Hub.AutoStatFailureCount = 0
        setStatus("Auto Stats: waiting for points | target " .. selectedCategory)
        return
    end

    local amount = math.min(availablePoints, Hub.MaxStatPointsPerRequest)
    local pointsBefore = availablePoints
    Hub.LastStatAllocation = os.clock()

    local ok, result = pcall(function()
        return CommF:InvokeServer("AddPoint", remoteStat, amount)
    end)
    if not ok then
        Hub.AutoStatFailureCount = Hub.AutoStatFailureCount + 1
        setStatus("Auto Stats request error: " .. tostring(result))
        if Hub.AutoStatFailureCount >= 4 then
            Hub.PauseAutoStats("the server remote failed repeatedly. Check connection and try again.")
        end
        return
    end

    -- Give replicated Data.Points a moment to reflect the server response.
    task.wait(0.2)
    local pointsAfter = Hub.GetAvailableStatPoints()
    if pointsAfter ~= nil and pointsAfter < pointsBefore then
        local spent = pointsBefore - pointsAfter
        Hub.AutoStatFailureCount = 0
        setStatus(string.format("Auto Stats: +%d %s | %d points left", spent, selectedCategory, pointsAfter))
    else
        Hub.AutoStatFailureCount = Hub.AutoStatFailureCount + 1
        setStatus(string.format("Auto Stats: server did not spend points on %s (response: %s)", selectedCategory, tostring(result)))
        if Hub.AutoStatFailureCount >= 4 then
            -- Stop instead of hammering the remote if the selected stat is capped
            -- or the server rejects the request. The user can choose another stat.
            Hub.PauseAutoStats("the server rejected repeated point allocations. Choose another stat or inspect your points.")
        end
    end
end

--// Auto Sea Travel: keeps the unlock checks visible and conservative.
function Hub.GetServerMeleeMastery(styleName)
    local highest = 0
    pcall(function()
        local itemServiceModule = ReplicatedStorage:FindFirstChild("ItemReplicationService")
        local itemConfigModule = ReplicatedStorage:FindFirstChild("ItemConfig")
        if not itemServiceModule or not itemConfigModule then
            return
        end

        local itemService = require(itemServiceModule)
        local itemConfig = require(itemConfigModule)
        local userCache = itemService._UserCache and itemService._UserCache[LocalPlayer.UserId]
        local masteryItems = userCache and userCache:GetItems("Mastery")
        if type(masteryItems) ~= "table" then
            return
        end

        local wanted = tostring(styleName):lower():gsub("[^%w]", "")
        for _, entry in pairs(masteryItems) do
            if entry and entry.ItemId then
                local ok, item = pcall(function()
                    return itemConfig.match(entry.ItemId):unwrap()
                end)
                local debugLabel = ok and item and item.Index and item.Index.DebugLabel
                if debugLabel then
                    local label = tostring(debugLabel):lower():gsub("[^%w]", "")
                    local matches = label == wanted or (wanted == "dragonclaw" and label == "dragonbreath")
                    if matches then
                        highest = math.max(highest, tonumber(entry.Value) or 0)
                    end
                end
            end
        end
    end)
    return highest
end

function Hub.FindDragonClawMastery()
    local mastery = Hub.GetServerMeleeMastery("Dragon Claw")
    local owned = mastery > 0
    local containers = { LocalPlayer.Character, LocalPlayer:FindFirstChildOfClass("Backpack") }
    for _, container in ipairs(containers) do
        if container then
            for _, tool in ipairs(container:GetChildren()) do
                if tool:IsA("Tool") and (tool.Name:lower():find("dragon claw", 1, true) or tool.Name:lower():find("dragon breath", 1, true)) then
                    owned = true
                    local masteryValue = tool:FindFirstChild("Level", true)
                    mastery = math.max(mastery, masteryValue and tonumber(masteryValue.Value) or 0)
                end
            end
        end
    end
    return mastery, owned
end

function Hub.AutoSeaTravelStep(token)
    if not isFeatureActive("AutoSeaTravel", token) then
        return
    end
    local level = getPlayerLevel()
    if not level then
        return
    end

    local sea = getSeaIndex()
    if sea == 1 and level < 700 then
        setStatus("Auto Sea Travel: Sea 1 requires level 700")
        return
    elseif sea == 2 and level < 1500 then
        setStatus("Auto Sea Travel: Sea 2 requires level 1500")
        return
    elseif sea >= 3 then
        setStatus("Auto Sea Travel: already in Sea 3")
        return
    end

    if os.clock() - Hub.LastSeaCheck < 10 then
        return
    end
    Hub.LastSeaCheck = os.clock()
    if os.clock() - Hub.LastSeaTravel < 60 then
        return
    end

    if sea == 1 and level >= 700 then
        Hub.LastSeaTravel = os.clock()
        setStatus("Checking Second Sea access...")
        pcall(function()
            CommF:InvokeServer("DressrosaQuestProgress", "Detective")
        end)
        task.wait(1)
        if not isFeatureActive("AutoSeaTravel", token) then
            return
        end
        local ok, result = pcall(function()
            return CommF:InvokeServer("TravelDressrosa")
        end)
        if ok then
            notify("MinhDZ Hub", "Second Sea travel request sent. Server unlock requirements still apply.", 5)
            setStatus("Second Sea travel requested | " .. tostring(result))
        else
            setStatus("Second Sea travel failed: " .. tostring(result))
        end
        return
    end

    if sea == 2 and level >= 1500 then
        local mastery, hasDragonClaw = Hub.FindDragonClawMastery()
        if not hasDragonClaw or mastery < 400 then
            setStatus("Third Sea: Dragon Claw mastery 400 is still required by the source logic")
            return
        end

        local phoeyuDoorExists = false
        pcall(function()
            local map = workspace:FindFirstChild("Map")
            local iceCastle = map and map:FindFirstChild("IceCastle")
            local hall = iceCastle and iceCastle:FindFirstChild("Hall")
            local libraryDoor = hall and hall:FindFirstChild("LibraryDoor")
            phoeyuDoorExists = libraryDoor and libraryDoor:FindFirstChild("PhoeyuDoor") ~= nil
        end)

        if not phoeyuDoorExists then
            if not isFeatureActive("AutoSeaTravel", token) then
                return
            end
            Hub.LastSeaTravel = os.clock()
            setStatus("Checking Third Sea access...")
            local ok, result = pcall(function()
                return CommF:InvokeServer("TravelZou")
            end)
            if ok then
                notify("MinhDZ Hub", "Third Sea travel request sent. Server unlock requirements still apply.", 5)
                setStatus("Third Sea travel requested | " .. tostring(result))
            else
                setStatus("Third Sea travel failed: " .. tostring(result))
            end
        end
    end
end

--// Selected-island travel and one-click Sea travel (Update v32).
function Hub.AutoIslandTravelStep(token)
    if not isFeatureActive("AutoIslandTravel", token) then
        return
    end

    local sea = getSeaIndex()
    local route = CHEST_ISLANDS_BY_SEA[sea]
    local selectedName = Hub.Settings.SelectedTravelIsland
    if not route or #route == 0 then
        setStatus("Auto Travel | island list unavailable for Sea " .. tostring(sea))
        task.wait(0.8)
        return
    end

    local checkpoint
    for _, island in ipairs(route) do
        if island.Name == selectedName then
            checkpoint = island
            break
        end
    end
    if not checkpoint then
        setStatus("Auto Travel | choose an island from the current Sea " .. tostring(sea) .. " list")
        task.wait(0.8)
        return
    end

    local root = getRoot()
    local humanoid = getHumanoid()
    if not root or not humanoid or humanoid.Health <= 0 then
        setStatus("Auto Travel | waiting for your character")
        task.wait(0.5)
        return
    end

    local destination = checkpoint.CFrame + Vector3.new(0, 6, 0)
    local distance = (root.Position - destination.Position).Magnitude
    if distance <= 12 then
        setStatus(string.format("Auto Travel | arrived at %s (Sea %d)", checkpoint.Name, sea))
        task.wait(1)
        return
    end

    setStatus(string.format("Auto Travel | travelling to %s (Sea %d, %.0f studs)", checkpoint.Name, sea, distance))
    local reached = moveFarmTo(destination, token, "AutoIslandTravel")
    if reached and isFeatureActive("AutoIslandTravel", token) then
        setStatus("Auto Travel | arrived at " .. checkpoint.Name .. " (Sea " .. tostring(sea) .. ")")
        task.wait(1)
    elseif isFeatureActive("AutoIslandTravel", token) then
        setStatus("Auto Travel | journey interrupted; will retry while enabled")
        task.wait(0.7)
    end
end

local SEA_TRAVEL_ACTIONS = {
    [1] = { Remote = "TravelMain", Name = "Sea 1" },
    [2] = { Remote = "TravelDressrosa", Name = "Sea 2" },
    [3] = { Remote = "TravelZou", Name = "Sea 3" }
}

function Hub.RequestSeaTravel(targetSea)
    targetSea = math.floor(tonumber(targetSea) or 0)
    local request = SEA_TRAVEL_ACTIONS[targetSea]
    if not request then
        notify("Sea Travel", "Invalid Sea selection.", 4)
        return false
    end

    local currentSea = getSeaIndex()
    if currentSea == targetSea then
        notify("Sea Travel", "You are already in " .. request.Name .. ".", 4)
        setStatus("Sea Travel | already in " .. request.Name)
        return false
    end

    if Hub.SeaTravelRequestBusy then
        notify("Sea Travel", "A Sea travel request is already being processed.", 4)
        return false
    end

    Hub.SeaTravelRequestBusy = true
    setStatus("Sea Travel | requesting " .. request.Name .. " from the game server")
    task.spawn(function()
        local ok, result = pcall(function()
            return CommF:InvokeServer(request.Remote)
        end)
        Hub.SeaTravelRequestBusy = false
        if ok then
            local response = tostring(result)
            notify("Sea Travel", request.Name .. " request sent. The game server decides whether its unlock requirements are met. Response: " .. response, 6)
            setStatus("Sea Travel | " .. request.Name .. " request returned: " .. response)
        else
            notify("Sea Travel", "Could not request " .. request.Name .. ": " .. tostring(result), 6)
            setStatus("Sea Travel | request failed for " .. request.Name)
        end
    end)
    return true
end

--// Shop navigation. This locates vendor NPCs in the active server and travels
-- to them; purchases are completed through the game's normal NPC dialogue/UI.
-- No shop purchase remote is invoked from a distance and no server checks are bypassed.
Hub.ShopVendorAliases = {
    ["Blox Fruit Dealer"] = { "Blox Fruit Dealer" },
    ["Advanced Fruit Dealer"] = { "Advanced Fruit Dealer" },
    ["Melee / Fighting Style Teacher"] = {
        "Dark Step Teacher", "Water Kung Fu Teacher", "Mad Scientist", "Sabi",
        "Martial Arts Master", "Phoeyu, the Reformed", "Sharkman Teacher",
        "Previous Hero", "Uzoth", "Ancient Monk", "Shafi"
    },
    ["Haki / Ability Teacher"] = { "Ability Teacher" },
    ["Sword Dealer"] = { "Sword Dealer", "Sword Dealer of the East", "Sword Dealer of the West" },
    ["Master Sword Dealer"] = { "Master Sword Dealer" },
    ["Legendary Sword Dealer"] = { "Legendary Sword Dealer" },
    ["Weapon Dealer"] = { "Weapon Dealer" },
    ["Advanced Weapon Dealer"] = { "Advanced Weapon Dealer" }
}

Hub.ShopVendorOptions = {
    "Blox Fruit Dealer",
    "Advanced Fruit Dealer",
    "Melee / Fighting Style Teacher",
    "Haki / Ability Teacher",
    "Sword Dealer",
    "Master Sword Dealer",
    "Legendary Sword Dealer",
    "Weapon Dealer",
    "Advanced Weapon Dealer"
}

function Hub.NormalizeShopName(value)
    return tostring(value or ""):lower():gsub("[^%w]", "")
end

function Hub.FindShopVendor(selection)
    local aliases = Hub.ShopVendorAliases[selection]
    if not aliases then
        return nil, nil
    end

    local wanted = {}
    for _, alias in ipairs(aliases) do
        wanted[Hub.NormalizeShopName(alias)] = alias
    end

    local playerRoot = getRoot()
    local closestModel, closestRoot, closestAlias, closestDistance
    for _, instance in ipairs(workspace:GetDescendants()) do
        if instance:IsA("Model") and instance ~= getCharacter() then
            local humanoid = instance:FindFirstChildOfClass("Humanoid")
            local root = instance:FindFirstChild("HumanoidRootPart") or instance.PrimaryPart
            if humanoid and root and root:IsA("BasePart") and humanoid.Health > 0 then
                local modelName = Hub.NormalizeShopName(instance.Name)
                local displayName = Hub.NormalizeShopName(instance:GetAttribute("DisplayName"))
                local alias = wanted[modelName] or wanted[displayName]
                if alias then
                    local distance = playerRoot and (root.Position - playerRoot.Position).Magnitude or 0
                    if not closestDistance or distance < closestDistance then
                        closestModel, closestRoot, closestAlias, closestDistance = instance, root, alias, distance
                    end
                end
            end
        end
    end
    return closestModel, closestRoot, closestAlias
end

function Hub.TryOpenVendorPrompt(vendorModel, vendorRoot)
    if not vendorModel or not vendorModel.Parent then
        return false
    end

    local playerRoot = getRoot()
    if not playerRoot then
        return false
    end

    for _, descendant in ipairs(vendorModel:GetDescendants()) do
        if descendant:IsA("ProximityPrompt") and descendant.Enabled then
            local promptParent = descendant.Parent
            local promptPart
            if promptParent and promptParent:IsA("Attachment") then
                promptPart = promptParent.Parent
            elseif promptParent and promptParent:IsA("BasePart") then
                promptPart = promptParent
            elseif promptParent then
                promptPart = promptParent:FindFirstAncestorWhichIsA("BasePart")
            end

            local promptPosition = promptPart and promptPart.Position or vendorRoot.Position
            local distance = (playerRoot.Position - promptPosition).Magnitude
            local activationDistance = tonumber(descendant.MaxActivationDistance) or 0
            local keyCode = descendant.KeyboardKeyCode

            -- Only synthesize the prompt's normal key after the player is already
            -- within the prompt's configured range. No direct prompt/remote firing.
            if activationDistance > 0 and distance <= activationDistance
                and keyCode and keyCode ~= Enum.KeyCode.Unknown then
                local ok = pcall(function()
                    local inputManager = game:GetService("VirtualInputManager")
                    local holdDuration = math.clamp(tonumber(descendant.HoldDuration) or 0, 0, 3)
                    inputManager:SendKeyEvent(true, keyCode, false, game)
                    task.wait(math.max(0.08, holdDuration + 0.05))
                    inputManager:SendKeyEvent(false, keyCode, false, game)
                end)
                if ok then
                    return true
                end
            end
        end
    end
    return false
end

function Hub.ShopTravelStep(token)
    if not isFeatureActive("ShopTravel", token) then
        return
    end

    local selection = Hub.Settings.ShopVendor
    local vendor, vendorRoot, matchedAlias = Hub.FindShopVendor(selection)
    if not vendor or not vendorRoot then
        setStatus("Shop | " .. tostring(selection) .. " is not present in this server/sea")
        notify("Shop Navigator", "Vendor not found in the current server. This vendor may be in another sea or unavailable now.", 6)
        stopFeature("ShopTravel")
        return
    end

    local playerRoot = getRoot()
    if not playerRoot then
        setStatus("Shop | waiting for character")
        task.wait(0.5)
        return
    end

    local distance = (playerRoot.Position - vendorRoot.Position).Magnitude
    if distance > 11 then
        local approachPosition = vendorRoot.Position + vendorRoot.CFrame.RightVector * 5 + Vector3.new(0, 2, 0)
        setStatus(string.format("Shop | travelling to %s | %.0f studs", matchedAlias, distance))
        moveTo(CFrame.lookAt(approachPosition, vendorRoot.Position), token, "ShopTravel")
        return
    end

    stopMovement()
    local promptSent = Hub.TryOpenVendorPrompt(vendor, vendorRoot)
    if promptSent then
        setStatus("Shop | arrived at " .. matchedAlias .. " | normal in-range interaction key sent")
        notify("Shop Navigator", "Reached " .. matchedAlias .. " and sent its normal in-range prompt key. Complete/confirm the shop dialogue if it appears.", 7)
    else
        setStatus("Shop | arrived at " .. matchedAlias .. " | use the NPC's normal prompt/dialogue")
        notify("Shop Navigator", "Reached " .. matchedAlias .. ". No usable in-range prompt key was found; interact with the NPC normally.", 7)
    end
    stopFeature("ShopTravel")
end

--// Auto Click attacks the nearest live NPC with an already-equipped Melee/Sword.
-- This is intentionally not a mouse click loop: it uses the same hit-registration
-- path as Farm Level, while remaining independent of the farm workers.
function Hub.FindNearestAutoClickTarget(maxRange)
    local enemies = workspace:FindFirstChild("Enemies")
    local playerRoot = getRoot()
    if not enemies or not playerRoot then
        return nil
    end

    local best, bestDistance
    for _, model in ipairs(enemies:GetChildren()) do
        if model:IsA("Model") then
            local humanoid = model:FindFirstChildOfClass("Humanoid")
            local root = model:FindFirstChild("HumanoidRootPart")
            if humanoid and humanoid.Health > 0 and root then
                local distance = (root.Position - playerRoot.Position).Magnitude
                -- Keep a small no-contact buffer while still allowing a genuine ranged hit.
                if distance >= 10 and distance <= maxRange and (not bestDistance or distance < bestDistance) then
                    best, bestDistance = model, distance
                end
            end
        end
    end
    return best, bestDistance
end

function Hub.AutoClickWorker(token)
    while isFeatureActive("AutoClick", token) do
        local character = getCharacter()
        local equippedTool = character and character:FindFirstChildOfClass("Tool")
        local category = getToolCategory(equippedTool)
        if not equippedTool or (category ~= "Melee" and category ~= "Sword") then
            setStatus("Auto Click | equip a Melee or Sword tool first")
            task.wait(0.25)
        else
            local maxRange = math.clamp(tonumber(Hub.Settings.AutoClickRange) or 45, 10, 65)
            local target, distance = Hub.FindNearestAutoClickTarget(maxRange)
            if not target then
                setStatus("Auto Click | waiting for a live NPC within " .. tostring(maxRange) .. " studs")
                task.wait(0.12)
            else
                local humanoid = target:FindFirstChildOfClass("Humanoid")
                local root = target:FindFirstChild("HumanoidRootPart")
                local hitPart = target:FindFirstChild("Head") or target.PrimaryPart or root
                local cps = math.clamp(tonumber(Hub.Settings.ClicksPerSecond) or 20, 1, 30)
                local interval = 1 / cps
                if humanoid and humanoid.Health > 0 and root and hitPart
                    and os.clock() - Hub.LastAutoClickAt >= interval then
                    Hub.LastAutoClickAt = os.clock()
                    local hitTargets = { { target, root } }
                    local ok, err = pcall(function()
                        RegisterAttack:FireServer(0.16, 1)
                        local global = getGlobalModule()
                        if global and type(global.SendHitsToServer) == "function" then
                            global.SendHitsToServer(hitPart, hitTargets)
                        else
                            RegisterHit:FireServer(hitPart, hitTargets)
                        end
                    end)
                    if not ok then
                        warn("[MinhDZ Hub] Auto Click attack error: " .. tostring(err))
                        setStatus("Auto Click error: " .. tostring(err))
                    else
                        setStatus(string.format("Auto Click | %s | %.0f studs | %s", target.Name, distance or 0, equippedTool.Name))
                    end
                end
                task.wait(math.max(0.015, interval * 0.5))
            end
        end
    end
end

--// Independent feature runner
function Hub.StartFeature(name, worker)
    local feature = Hub.Features[name]
    if not feature or feature.Enabled then
        return
    end

    feature.Enabled = true
    feature.Token = feature.Token + 1
    local token = feature.Token
    local workerInterval = 0.16
    if name == "FarmLevel" or name == "SpecialFarm" or name == "MaterialFarm"
        or name == "BossFarm" or name == "BossFarmAll"
        or name == "StackDarkbeardSummon" or name == "StackDarkbeardFarm"
        or name == "StackIndraSummon" or name == "StackIndraFarm"
        or name == "StackDoughSummon" or name == "StackDoughFarm"
        or name == "AutoFactory" or name == "AutoPirateRaid"
        or name == "MeleePurchase" or name == "RaceUpgrade" then
        workerInterval = 0.28
    end

    task.spawn(function()
        -- Let the toggle callback and UI finish their current frame before
        -- starting any world scans, physics setup, or quest requests.
        task.wait(0.20)
        while isFeatureActive(name, token) do
            local startedAt = os.clock()
            local ok, err = pcall(worker, token)
            if not ok then
                warn("[MinhDZ Hub] " .. name .. " error: " .. tostring(err))
                setStatus(name .. " error: " .. tostring(err))
                task.wait(1)
            else
                local elapsed = os.clock() - startedAt
                task.wait(math.max(0.05, workerInterval - elapsed))
            end
        end
    end)

    notify("MinhDZ Hub", name .. " enabled", 3)
end

stopFeature = function(name)
    local feature = Hub.Features[name]
    if not feature or not feature.Enabled then
        return
    end

    feature.Enabled = false
    feature.Token = feature.Token + 1
    if name == "FarmLevel" or name == "SpecialFarm" or name == "MaterialFarm"
        or name == "BossFarm" or name == "BossFarmAll"
        or name == "StackDarkbeardSummon" or name == "StackDarkbeardFarm"
        or name == "StackIndraSummon" or name == "StackIndraFarm"
        or name == "StackDoughSummon" or name == "StackDoughFarm"
        or name == "AutoFactory" or name == "AutoPirateRaid"
        or name == "MeleePurchase" or name == "RaceUpgrade" or name == "AutoIslandTravel"
        or name == "AutoChest" or name == "AutoBerry" or name == "ShopTravel"
        or name == "AutoStartRaid" or name == "AutoRaid" then
        stopMovement()
    end
    if name == "AutoChest" then
        Hub.ChestPending = nil
        Hub.ChestPausedItem = nil
        Hub.ChestStopReason = nil
        Hub.ChestIslandSea = nil
        Hub.ChestIslandIndex = nil
        Hub.ChestIslandPending = nil
        Hub.ChestIslandArrivedAt = 0
        chestScanCache.At = -math.huge
    elseif name == "AutoBerry" then
        Hub.BerryWaitingNotified = false
    elseif name == "ESPPlayers" then
        clearESPRecordTable(espPlayerRecords)
    elseif name == "ESPBerry" then
        clearESPRecordTable(espBerryRecords)
    elseif name == "ESPIslands" then
        clearESPRecordTable(espIslandRecords)
    end
    if name == "SpecialFarm" or name == "MaterialFarm" or name == "BossFarm" or name == "BossFarmAll"
        or name == "StackDarkbeardSummon" or name == "StackIndraSummon" or name == "StackDoughSummon"
        or name == "StackDarkbeardFarm" or name == "StackIndraFarm" or name == "StackDoughFarm"
        or name == "AutoFactory" or name == "AutoPirateRaid" or name == "RaceUpgrade" then
        stopHover()
        setStatus(name .. " stopped; movement and hover cancelled")
    end
    if name == "FarmLevel" then
        stopHover()
        restoreAllBroughtMobs("FarmLevel")
        Hub.ClearFarmTarget("FarmLevel")
        Hub.PendingLevelQuest = nil
        Hub.LastFarmQuestStart = 0
        Hub.MismatchCount = 0
        setStatus("FarmLevel stopped; its movement, hover and Bring Mob cleaned up")
    elseif name == "MaterialFarm" then
        stopHover()
        restoreAllBroughtMobs("MaterialFarm")
        Hub.ClearFarmTarget("MaterialFarm")
        setStatus("MaterialFarm stopped; its independent movement, hover and Bring Mob cleaned up")
    elseif name == "AutoStartRaid" or name == "AutoRaid" then
        stopHover()
        Hub.RaidState.LastActiveRaid = false
        Hub.RaidState.IslandIndex = 0
        Hub.RaidState.EmptySince = nil
        setStatus(name .. " stopped; raid movement and hover cancelled")
    elseif name == "AutoRandomFruit" then
        setStatus("Auto Random Fruit stopped")
    elseif name == "AutoStoreFruit" then
        setStatus("Auto Store Fruit stopped")
    elseif name == "AutoBuyRaidChip" then
        setStatus("Auto Buy Raid Chip stopped")
    elseif name == "MeleePurchase" then
        Hub.MeleePurchaseBusy = false
        setStatus("Melee purchase stopped")
    elseif name == "AutoBuyAllBeliWeapons" then
        setStatus("Auto Buy Beli Weapons stopped")
    elseif name == "RaceUpgrade" then
        Hub.RaceV3Progress.ChestPending = nil
        Hub.RaceStatusText = "Off"
        setStatus("Race Upgrade stopped")
    end
    notify("MinhDZ Hub", name .. " disabled", 3)
end

function Hub.SetFeature(name, enabled, worker)
    if enabled then
        Hub.StartFeature(name, worker)
    else
        stopFeature(name)
    end
end

function Hub.GetFruitToolId(tool)
    if not tool or not tool:IsA("Tool") or not tool.Name:find("Fruit", 1, true) then
        return nil
    end
    if tool:FindFirstChild("Ignored") then
        return nil
    end

    local originalName = tool:GetAttribute("OriginalName")
    if type(originalName) == "string" and originalName ~= "" then
        return originalName
    end

    local baseName = tool.Name:gsub("%s*Fruit", "")
    if baseName ~= "" then
        return baseName .. "-" .. baseName
    end
    return nil
end

function Hub.StoreUnreservedFruits(featureToken)
    local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
    local character = getCharacter()
    local containers = {}
    if backpack then table.insert(containers, backpack) end
    if character then table.insert(containers, character) end
    if #containers == 0 then
        return 0, "Backpack and Character unavailable"
    end

    local stored = 0
    for _, container in ipairs(containers) do
        if container then
            -- Match the reference StoreFruit behavior: inspect both Backpack
            -- and Character, preserve OriginalName for variant fruits, and add
            -- an Ignored marker after a successful request to prevent spam.
            for _, tool in ipairs(container:GetChildren()) do
                if featureToken and not isFeatureActive("AutoStoreFruit", featureToken) then
                    return stored, "Auto Store Fruit stopped"
                end
                if tool:IsA("Tool") then
                    local fruitId = Hub.GetFruitToolId(tool)
                    if fruitId then
                        local ok, result = pcall(function()
                            return CommF:InvokeServer("StoreFruit", fruitId, tool)
                        end)
                        if ok then
                            local marker = Instance.new("IntValue")
                            marker.Name = "Ignored"
                            marker.Parent = tool
                            stored = stored + 1
                        else
                            warn("[MinhDZ Hub] StoreFruit request failed for " .. tool.Name .. ": " .. tostring(result))
                        end
                        task.wait(2)
                    end
                end
            end
        end
    end
    return stored
end

function Hub.WithRaidLock(callback)
    if Hub.RaidState.Busy then
        return false, "busy"
    end
    Hub.RaidState.Busy = true
    local packed = table.pack(pcall(callback))
    Hub.RaidState.Busy = false
    if not packed[1] then
        warn("[MinhDZ Hub] Raid/Fruit action error: " .. tostring(packed[2]))
        return false, tostring(packed[2])
    end
    return true, table.unpack(packed, 2, packed.n)
end

function Hub.AutoRandomFruitStep(token)
    if not isFeatureActive("AutoRandomFruit", token) then return end
    if os.clock() < Hub.RaidState.NextRandomFruitAt then
        task.wait(math.min(2, Hub.RaidState.NextRandomFruitAt - os.clock()))
        return
    end
    local locked, result, detail = Hub.WithRaidLock(function()
        local controllers = ReplicatedStorage:FindFirstChild("Controllers")
        local gachaModule = controllers and controllers:FindFirstChild("GachaClient")
        if not gachaModule then
            Hub.RaidState.NextRandomFruitAt = os.clock() + 20
            return false, "GachaClient module unavailable"
        end
        local gacha = require(gachaModule)
        if type(gacha) ~= "table" or type(gacha.CheckGachaAsync) ~= "function"
            or type(gacha.PurchaseGachaAsync) ~= "function" then
            Hub.RaidState.NextRandomFruitAt = os.clock() + 20
            return false, "GachaClient API unavailable"
        end
        local checkOk, checkResult = pcall(function()
            return gacha.CheckGachaAsync("ZiolesGacha", "Blox Fruit Gacha")
        end)
        if not checkOk then
            Hub.RaidState.NextRandomFruitAt = os.clock() + 20
            return false, "Gacha check failed: " .. tostring(checkResult)
        end
        if type(checkResult) ~= "table" or checkResult.RequirementsMet ~= true then
            Hub.RaidState.NextRandomFruitAt = os.clock() + 20
            return false, "Gacha requirements not met; retrying"
        end
        local purchaseOk, purchased, purchaseDetail = pcall(function()
            return gacha.PurchaseGachaAsync("ZiolesGacha")
        end)
        if not purchaseOk then
            Hub.RaidState.NextRandomFruitAt = os.clock() + 30
            return false, "Gacha purchase failed: " .. tostring(purchased)
        end
        if purchased ~= true then
            Hub.RaidState.NextRandomFruitAt = os.clock() + 30
            return false, "Gacha purchase was not confirmed: " .. tostring(purchaseDetail or purchased)
        end
        Hub.RaidState.NextRandomFruitAt = os.clock() + 60
        return true, "Random fruit purchase completed. Auto Store Fruit is controlled independently."
    end)
    if not locked then
        task.wait(0.4)
        return
    end
    if result then
        setStatus("Auto Random Fruit | " .. tostring(detail))
        notify("Auto Random Fruit", tostring(detail), 4)
    elseif detail and detail ~= "busy" then
        setStatus("Auto Random Fruit | " .. tostring(detail))
    end
    task.wait(0.5)
end

function Hub.WithFruitStoreLock(callback)
    if Hub.FruitStoreBusy then
        return false, "busy"
    end
    Hub.FruitStoreBusy = true
    local packed = table.pack(pcall(callback))
    Hub.FruitStoreBusy = false
    if not packed[1] then
        warn("[MinhDZ Hub] Auto Store Fruit error: " .. tostring(packed[2]))
        return false, tostring(packed[2])
    end
    return true, table.unpack(packed, 2, packed.n)
end

function Hub.AutoStoreFruitStep(token)
    if not isFeatureActive("AutoStoreFruit", token) then return end

    local now = os.clock()
    if now < Hub.RaidState.NextStoreFruitAt then
        task.wait(math.min(1, Hub.RaidState.NextStoreFruitAt - now))
        return
    end

    -- Independent lock: Auto Store Fruit does not share the Random Fruit/Raid lock.
    local locked, stored, detail = Hub.WithFruitStoreLock(function()
        return Hub.StoreUnreservedFruits(token)
    end)
    if not locked then
        task.wait(0.75)
        return
    end

    Hub.RaidState.NextStoreFruitAt = os.clock() + ((tonumber(stored) or 0) > 0 and 15 or 6)
    if (tonumber(stored) or 0) > 0 then
        setStatus("Auto Store Fruit | submitted " .. tostring(stored) .. " fruit(s) to storage")
        notify("Auto Store Fruit", "Submitted " .. tostring(stored) .. " fruit(s) to storage.", 4)
    elseif detail and detail ~= "busy" then
        setStatus("Auto Store Fruit | " .. tostring(detail))
    end
    task.wait(0.5)
end

function Hub.HasSpecialMicrochip()
    local character = getCharacter()
    local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
    if character and character:FindFirstChild("Special Microchip") then
        return character:FindFirstChild("Special Microchip")
    end
    return backpack and backpack:FindFirstChild("Special Microchip") or nil
end

function Hub.FindStoredRaidFruit()
    local noRaidFruits = {
        ["Quake-Quake"] = true, ["Buddha-Buddha"] = true, ["Love-Love"] = true,
        ["Spider-Spider"] = true, ["Sound-Sound"] = false, ["Phoenix-Phoenix"] = true,
        ["Portal-Portal"] = true, ["Lightning-Lightning"] = true, ["Pain-Pain"] = true,
        ["Blizzard-Blizzard"] = true, ["Gravity-Gravity"] = true, ["Mammoth-Mammoth"] = true,
        ["T-Rex-T-Rex"] = true, ["Gas-Gas"] = true, ["Yeti-Yeti"] = true,
        ["Tiger-Tiger"] = true, ["Dough-Dough"] = true, ["Shadow-Shadow"] = true,
        ["Venom-Venom"] = true, ["Control-Control"] = true, ["Spirit-Spirit"] = true,
        ["Dragon-Dragon"] = true, ["Magnet-Magnet"] = true, ["Kitsune-Kitsune"] = true,
        ["Creation-Creation"] = true, ["Leopard-Leopard"] = true
    }
    local serviceModule = ReplicatedStorage:FindFirstChild("ItemReplicationService")
    local configModule = ReplicatedStorage:FindFirstChild("ItemConfig")
    local keysModule = serviceModule and serviceModule:FindFirstChild("KEYS")
    if not serviceModule or not configModule or not keysModule then
        return nil
    end
    local serviceOk, service = pcall(require, serviceModule)
    local keysOk, keys = pcall(require, keysModule)
    local configOk, itemConfig = pcall(require, configModule)
    if not serviceOk or not keysOk or not configOk or type(service) ~= "table"
        or type(itemConfig) ~= "table" or type(itemConfig.match) ~= "function" then
        return nil
    end
    local ok, items = pcall(function()
        return service:GetItems(keys.QUANTITY)
    end)
    if not ok or type(items) ~= "table" then return nil end
    for _, item in pairs(items) do
        if (tonumber(item.Value) or 0) > 0 and item.ItemId then
            local matchedOk, matched = pcall(function()
                return itemConfig.match(item.ItemId):unwrap()
            end)
            local index = matchedOk and matched and matched.Index
            local name = index and index.DebugLabel
            if type(name) == "string" then
                name = name:gsub("%s*%[.-%]%s*$", "")
                local prefix, suffix = name:match("^(.-)%-(.+)$")
                if prefix and prefix == suffix and not noRaidFruits[name] then
                    return { Name = name, Count = tonumber(item.Value) or 1, ItemId = item.ItemId }
                end
            end
        end
    end
    return nil
end

function Hub.EnsureRaidChipUnlocked()
    if Hub.HasSpecialMicrochip() then
        return true, "Special Microchip already owned"
    end
    if os.clock() < Hub.RaidState.NextChipAttemptAt then
        return false, "Raid chip purchase cooldown"
    end
    local data = LocalPlayer:FindFirstChild("Data")
    local beliValue = data and data:FindFirstChild("Beli")
    local beli = beliValue and tonumber(beliValue.Value) or 0
    local chipType = tostring(Hub.Settings.RaidChipType or "Ice")
    local beliError
    if beli >= 100000 then
        local ok, result = pcall(function()
            return CommF:InvokeServer("RaidsNpc", "Select", chipType)
        end)
        task.wait(1)
        if Hub.HasSpecialMicrochip() then
            Hub.RaidState.NextChipAttemptAt = os.clock() + 3
            return true, "Bought " .. chipType .. " Raid Chip with Beli"
        end
        beliError = ok and ("Server did not grant Special Microchip: " .. tostring(result)) or ("Raid chip remote failed: " .. tostring(result))
        if Hub.Settings.UseStoredFruitForRaidChip ~= true then
            Hub.RaidState.NextChipAttemptAt = os.clock() + 180
            return false, beliError
        end
    end

    if Hub.Settings.UseStoredFruitForRaidChip == true then
        local fruit = Hub.FindStoredRaidFruit()
        if fruit then
            local loadOk, loadResult = pcall(function()
                return CommF:InvokeServer("LoadFruit", fruit.Name)
            end)
            if loadOk then
                task.wait(0.6)
                local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
                local character = getCharacter()
                local humanoid = getHumanoid()
                local fruitTool
                for _, container in ipairs({ character, backpack }) do
                    if container then
                        for _, tool in ipairs(container:GetChildren()) do
                            if tool:IsA("Tool") and Hub.GetFruitToolId(tool) == fruit.Name then
                                fruitTool = tool
                                break
                            end
                        end
                    end
                    if fruitTool then break end
                end
                if fruitTool and humanoid then
                    pcall(function() humanoid:EquipTool(fruitTool) end)
                    task.wait(0.4)
                    local selectOk, selectResult = pcall(function()
                        return CommF:InvokeServer("RaidsNpc", "Select", chipType)
                    end)
                    task.wait(1)
                    if Hub.HasSpecialMicrochip() then
                        Hub.RaidState.NextChipAttemptAt = os.clock() + 3
                        return true, "Bought " .. chipType .. " Raid Chip using stored " .. fruit.Name
                    end
                    Hub.RaidState.NextChipAttemptAt = os.clock() + 20
                    return false, selectOk and ("Stored fruit was not accepted for chip: " .. tostring(selectResult)) or tostring(selectResult)
                end
                Hub.RaidState.NextChipAttemptAt = os.clock() + 15
                return false, "Could not equip stored fruit " .. fruit.Name
            end
            Hub.RaidState.NextChipAttemptAt = os.clock() + 15
            return false, "Could not load stored fruit: " .. tostring(loadResult)
        end
    end

    Hub.RaidState.NextChipAttemptAt = os.clock() + 20
    if beliError then
        return false, beliError .. "; no eligible stored fruit was available or accepted"
    end
    if Hub.Settings.UseStoredFruitForRaidChip then
        return false, "Need 100,000 Beli or an eligible stored fruit"
    end
    return false, "Need 100,000 Beli (stored-fruit spending is OFF)"
end

function Hub.FindRaidSummon()
    local sea = getSeaIndex()
    local modelName = sea == 2 and "CircleIsland" or (sea == 3 and "Boat Castle" or nil)
    if not modelName then
        return nil, nil, "Raids are supported here only in Sea 2 or Sea 3"
    end
    local map = workspace:FindFirstChild("Map")
    local model = map and map:FindFirstChild(modelName)
    if not model then
        return nil, nil, "Raid summon area has not streamed in"
    end
    local summon = model:FindFirstChild("RaidSummon2")
    return model, summon, nil
end

function Hub.StartRaidUnlocked(token, featureName)
    featureName = featureName or "AutoStartRaid"
    if Hub.GetRaidTimerActive() then
        return true, "A raid is already active"
    end
    if os.clock() - Hub.RaidState.LastStartAttempt < 25 then
        return false, "Raid start is on cooldown"
    end
    if not Hub.HasSpecialMicrochip() then
        return false, "Special Microchip is missing"
    end
    local model, summon, areaError = Hub.FindRaidSummon()
    if not model then return false, areaError end
    if not summon then
        local pivot
        pcall(function()
            pivot = model:IsA("Model") and model:GetPivot() or model.CFrame
        end)
        if typeof(pivot) == "CFrame" then
            setStatus("Auto Start Raid | travelling to raid summon area")
            moveTo(pivot + Vector3.new(0, 25, 0), token, featureName)
        end
        task.wait(1)
        model, summon, areaError = Hub.FindRaidSummon()
        if not model or not summon then
            return false, areaError or "RaidSummon2 is not available after travel"
        end
    end
    local main = summon:FindFirstChild("Main", true)
    local clickDetector = summon:FindFirstChildWhichIsA("ClickDetector", true)
    local prompt = summon:FindFirstChildWhichIsA("ProximityPrompt", true)
    local targetPart = (main and main:IsA("BasePart") and main)
        or (clickDetector and clickDetector.Parent and clickDetector.Parent:IsA("BasePart") and clickDetector.Parent)
        or (prompt and prompt.Parent and prompt.Parent:IsA("BasePart") and prompt.Parent)
    if targetPart then
        local root = getRoot()
        if not root or (root.Position - targetPart.Position).Magnitude > 12 then
            moveTo(targetPart.CFrame + Vector3.new(0, 3, 0), token, featureName)
        end
    end
    if not isFeatureActive(featureName, token) then return false, "Raid start cancelled" end
    local chip = Hub.HasSpecialMicrochip()
    local humanoid = getHumanoid()
    if not chip or not humanoid then return false, "Microchip or character is unavailable" end
    pcall(function() humanoid:EquipTool(chip) end)
    task.wait(0.25)
    Hub.RaidState.LastStartAttempt = os.clock()
    local clickOk, clickError = false, nil
    if clickDetector and type(fireclickdetector) == "function" then
        local oldDistance = clickDetector.MaxActivationDistance
        pcall(function() clickDetector.MaxActivationDistance = math.huge end)
        clickOk, clickError = pcall(function() fireclickdetector(clickDetector) end)
        pcall(function() clickDetector.MaxActivationDistance = oldDistance end)
    elseif prompt and type(fireproximityprompt) == "function" then
        clickOk, clickError = pcall(function() fireproximityprompt(prompt) end)
    else
        return false, "Executor click-detector/proximity-prompt function is unavailable"
    end
    if not clickOk then return false, "Could not activate raid summon: " .. tostring(clickError) end
    setStatus("Auto Start Raid | waiting for raid timer")
    local startedAt = os.clock()
    repeat
        task.wait(0.25)
        if not isFeatureActive(featureName, token) then return false, "Raid start cancelled" end
    until Hub.GetRaidTimerActive() or os.clock() - startedAt >= 30
    if Hub.GetRaidTimerActive() then
        Hub.RaidState.LastActiveRaid = true
        Hub.RaidState.IslandIndex = 0
        Hub.RaidState.EmptySince = nil
        return true, "Raid started"
    end
    return false, "Summon was activated but the raid timer did not appear within 30 seconds"
end

function Hub.GetRaidTimerActive()
    local now = os.clock()
    if now - Hub.RaidState.LastTimerCheckAt < 1 then
        return Hub.RaidState.TimerActive
    end
    Hub.RaidState.LastTimerCheckAt = now
    local playerGui = LocalPlayer:FindFirstChild("PlayerGui")
    if not playerGui then
        Hub.RaidState.TimerActive = false
        return false
    end
    for _, label in ipairs(playerGui:GetDescendants()) do
        if label:IsA("TextLabel") and label.Visible then
            local textValue = tostring(label.Text or ""):gsub("<[^>]+>", "")
            local hasTimerText = textValue:find("Time Left", 1, true) ~= nil
            local hasTimerName = label.Name == "Timer" or label.Name == "RaidTimer"
            local hasTime = textValue:match("%d+:%d%d") ~= nil
            if hasTimerText or (hasTimerName and hasTime) then
                local visible = true
                local node = label.Parent
                while node and node ~= playerGui do
                    if node:IsA("GuiObject") and not node.Visible then
                        visible = false
                        break
                    elseif node:IsA("ScreenGui") and not node.Enabled then
                        visible = false
                        break
                    end
                    node = node.Parent
                end
                if visible then
                    Hub.RaidState.TimerActive = true
                    return true
                end
            end
        end
    end
    Hub.RaidState.TimerActive = false
    return false
end

function Hub.AutoBuyRaidChipStep(token)
    if not isFeatureActive("AutoBuyRaidChip", token) then return end
    if Hub.GetRaidTimerActive() or Hub.HasSpecialMicrochip() then
        task.wait(1.5)
        return
    end
    local locked, result, detail = Hub.WithRaidLock(function()
        return Hub.EnsureRaidChipUnlocked()
    end)
    if not locked then
        task.wait(0.5)
    elseif result then
        setStatus("Auto Buy Raid Chip | " .. tostring(detail))
        notify("Raid Chip", tostring(detail), 4)
        task.wait(2)
    else
        setStatus("Auto Buy Raid Chip | " .. tostring(detail))
        task.wait(1)
    end
end

function Hub.AutoStartRaidStep(token)
    if not isFeatureActive("AutoStartRaid", token) then return end
    if Hub.GetRaidTimerActive() then
        task.wait(1.5)
        return
    end
    local locked, result, detail = Hub.WithRaidLock(function()
        local chipOk, chipDetail = Hub.EnsureRaidChipUnlocked()
        if not chipOk then return false, chipDetail end
        return Hub.StartRaidUnlocked(token, "AutoStartRaid")
    end)
    if not locked then
        task.wait(0.5)
    elseif result then
        setStatus("Auto Start Raid | " .. tostring(detail))
        task.wait(1.5)
    else
        setStatus("Auto Start Raid | " .. tostring(detail))
        task.wait(1)
    end
end

function Hub.GetRaidMarkers()
    local origin = workspace:FindFirstChild("_WorldOrigin")
    local locations = origin and origin:FindFirstChild("Locations")
    local markers = {}
    if not locations then return markers end
    for index = 1, 5 do
        local marker = locations:FindFirstChild("Island " .. tostring(index))
        if marker and marker:IsA("BasePart") then
            markers[index] = marker
        end
    end
    return markers
end

function Hub.FindRaidEnemies(centerPosition)
    local enemies = workspace:FindFirstChild("Enemies")
    local found = {}
    if not enemies or typeof(centerPosition) ~= "Vector3" then return found end
    for _, model in ipairs(enemies:GetChildren()) do
        if model:IsA("Model") then
            local humanoid = model:FindFirstChildOfClass("Humanoid")
            local root = model:FindFirstChild("HumanoidRootPart")
            if humanoid and root and humanoid.Health > 0
                and (root.Position - centerPosition).Magnitude <= 850 then
                table.insert(found, model)
            end
        end
    end
    return found
end

function Hub.AttackRaidEnemies(targets, centerPosition)
    if type(targets) ~= "table" or #targets == 0 then return end
    local category = Hub.Settings.WeaponCategory
    local selectedTool = equipSelectedWeapon()
    if not selectedTool then
        setStatus("Auto Raid | selected weapon not found: " .. tostring(category))
        return
    end
    if category == "Blox Fruit" or category == "Gun" then
        attackSingleSpecialEnemy(targets[1], selectedTool)
        return
    end
    if os.clock() - LastAttackAt < Hub.Settings.AttackInterval then return end
    local playerRoot = getRoot()
    if not playerRoot then return end
    local hitTargets, hitPart = {}, nil
    for _, model in ipairs(targets) do
        if #hitTargets >= BRING_MAX_GROUP_SIZE then break end
        local humanoid = model:FindFirstChildOfClass("Humanoid")
        local root = model:FindFirstChild("HumanoidRootPart")
        if humanoid and root and humanoid.Health > 0
            and (root.Position - centerPosition).Magnitude <= 850
            and (root.Position - playerRoot.Position).Magnitude <= 70 then
            hitPart = hitPart or model:FindFirstChild("Head") or model.PrimaryPart or root
            table.insert(hitTargets, { model, root })
        end
    end
    if #hitTargets == 0 or not hitPart then return end
    LastAttackAt = os.clock()
    local ok, err = pcall(function()
        RegisterAttack:FireServer(0.16, 1)
        local global = getGlobalModule()
        if global and type(global.SendHitsToServer) == "function" then
            global.SendHitsToServer(hitPart, hitTargets)
        else
            RegisterHit:FireServer(hitPart, hitTargets)
        end
    end)
    if not ok then warn("[MinhDZ Hub] Raid attack error: " .. tostring(err)) end
end

function Hub.AutoRaidStep(token)
    if not isFeatureActive("AutoRaid", token) then return end
    if not Hub.GetRaidTimerActive() then
        if Hub.RaidState.LastActiveRaid then
            Hub.RaidState.LastActiveRaid = false
            Hub.RaidState.IslandIndex = 0
            Hub.RaidState.EmptySince = nil
            stopHover()
            stopMovement()
            setStatus("Auto Raid | previous raid ended; preparing the next one")
        end
        local locked, result, detail = Hub.WithRaidLock(function()
            local chipOk, chipDetail = Hub.EnsureRaidChipUnlocked()
            if not chipOk then return false, chipDetail end
            return Hub.StartRaidUnlocked(token, "AutoRaid")
        end)
        if not locked then
            task.wait(0.5)
        elseif result then
            setStatus("Auto Raid | " .. tostring(detail))
            task.wait(1)
        else
            setStatus("Auto Raid | " .. tostring(detail))
            task.wait(1)
        end
        return
    end

    Hub.RaidState.LastActiveRaid = true
    local markers = Hub.GetRaidMarkers()
    local playerRoot = getRoot()
    if not playerRoot then
        setStatus("Auto Raid | waiting for character")
        task.wait(0.5)
        return
    end
    if Hub.RaidState.IslandIndex == 0 then
        local nearestIndex, nearestDistance = nil, math.huge
        for index = 1, 5 do
            local marker = markers[index]
            if marker then
                local distance = (playerRoot.Position - marker.Position).Magnitude
                if distance < nearestDistance then
                    nearestIndex, nearestDistance = index, distance
                end
            end
        end
        Hub.RaidState.IslandIndex = nearestIndex or 1
    end
    local island = markers[Hub.RaidState.IslandIndex]
    if not island then
        setStatus("Auto Raid | waiting for Island " .. tostring(Hub.RaidState.IslandIndex) .. " to stream in")
        task.wait(0.75)
        return
    end

    local targets = Hub.FindRaidEnemies(island.Position)
    if #targets > 0 then
        Hub.RaidState.EmptySince = nil
        local nearest, nearestDistance = nil, math.huge
        for _, model in ipairs(targets) do
            local root = model:FindFirstChild("HumanoidRootPart")
            if root then
                local distance = (root.Position - playerRoot.Position).Magnitude
                if distance < nearestDistance then nearest, nearestDistance = model, distance end
            end
        end
        local targetRoot = nearest and nearest:FindFirstChild("HumanoidRootPart")
        local humanoid = nearest and nearest:FindFirstChildOfClass("Humanoid")
        if not targetRoot or not humanoid or humanoid.Health <= 0 then return end
        local targetPosition = targetRoot.Position + Vector3.new(0, Hub.Settings.AttackHeight, 0)
        if (playerRoot.Position - targetPosition).Magnitude > 20 then
            stopHover()
            setStatus("Auto Raid | Island " .. tostring(Hub.RaidState.IslandIndex) .. " | travelling to " .. nearest.Name)
            moveTo(CFrame.lookAt(targetPosition, targetRoot.Position), token, "AutoRaid")
            return
        end
        startHoverAboveTarget(targetRoot, token, nil, "AutoRaid")
        Hub.AttackRaidEnemies(targets, island.Position)
        setStatus("Auto Raid | Island " .. tostring(Hub.RaidState.IslandIndex) .. " | " .. tostring(#targets) .. " enemies")
        return
    end

    if not Hub.RaidState.EmptySince then
        Hub.RaidState.EmptySince = os.clock()
    end
    local waitPosition = island.Position + Vector3.new(0, 30, 0)
    if (playerRoot.Position - waitPosition).Magnitude > 25 then
        stopHover()
        setStatus("Auto Raid | moving to Island " .. tostring(Hub.RaidState.IslandIndex))
        moveTo(CFrame.new(waitPosition), token, "AutoRaid")
        return
    end
    Hub.StartHoverAtPosition(waitPosition, token, "AutoRaid")
    if os.clock() - Hub.RaidState.EmptySince >= 8 then
        local nextIndex
        for index = Hub.RaidState.IslandIndex + 1, 5 do
            if markers[index] then
                nextIndex = index
                break
            end
        end
        if nextIndex then
            Hub.RaidState.IslandIndex = nextIndex
            Hub.RaidState.EmptySince = nil
            setStatus("Auto Raid | advancing to Island " .. tostring(nextIndex))
            moveTo(CFrame.new(markers[nextIndex].Position + Vector3.new(0, 30, 0)), token, "AutoRaid")
            return
        end
        setStatus("Auto Raid | Island 5 cleared; waiting for raid completion")
    else
        setStatus("Auto Raid | Island " .. tostring(Hub.RaidState.IslandIndex) .. " clear; waiting for next wave")
    end
    task.wait(0.4)
end

-- Raid mode movement is exclusive: Auto Start and full Auto Raid cannot drive
-- the same character at the same time. Auto Raid includes chip purchase/start.
function Hub.PrepareRaidMode(activeName)
    local otherName = activeName == "AutoRaid" and "AutoStartRaid" or "AutoRaid"
    local otherOption = Fluent.Options[otherName]
    if otherOption and Hub.Features[otherName].Enabled then
        pcall(function() otherOption:SetValue(false) end)
    elseif Hub.Features[otherName].Enabled then
        stopFeature(otherName)
    end

    -- Raid controls character movement; stop every other active travel/farm worker first.
    Hub.StopActiveFarmModes()
    for _, featureName in ipairs({ "AutoChest", "AutoBerry", "ShopTravel" }) do
        if Hub.Features[featureName] and Hub.Features[featureName].Enabled then
            local option = Fluent.Options[featureName]
            if option then
                pcall(function() option:SetValue(false) end)
            else
                stopFeature(featureName)
            end
        end
    end
end


Tabs.Raid:AddDropdown("RaidChipType", {
    Title = "Raid Chip Type",
    Description = "Loại Raid sẽ được chọn khi mua Special Microchip.",
    Values = { "Flame", "Ice", "Quake", "Light", "Dark", "String", "Rumble", "Magma", "Buddha", "Sand", "Phoenix", "Dough", "Gravity", "Spider" },
    Default = Hub.Settings.RaidChipType,
    Callback = function(value)
        Hub.Settings.RaidChipType = tostring(value)
        setStatus("Raid chip type: " .. tostring(value))
    end
})

Tabs.Raid:AddToggle("UseStoredFruitForRaidChip", {
    Title = "Allow Stored Fruit for Raid Chip",
    Description = "Cho phép dùng trái đang lưu trong kho để đổi chip khi thiếu 100,000 Beli. Mặc định OFF để tránh tiêu thụ trái ngoài ý muốn.",
    Default = false,
    Callback = function(value)
        Hub.Settings.UseStoredFruitForRaidChip = value == true
        setStatus("Stored-fruit chip purchase: " .. (value and "ON" or "OFF"))
    end
})

Hub.AutoRandomFruitToggle = Tabs.Raid:AddToggle("AutoRandomFruit", {
    Title = "Auto Random Fruit (Remote)",
    Description = "Dùng trực tiếp GachaClient / ZiolesGacha để mua trái ngẫu nhiên. Không tự cất trái; Auto Store Fruit là công tắc riêng.",
    Default = false,
    Callback = function(value)
        if value then
            Hub.StartFeature("AutoRandomFruit", Hub.AutoRandomFruitStep)
        else
            stopFeature("AutoRandomFruit")
        end
    end
})

Hub.AutoStoreFruitToggle = Tabs.Raid:AddToggle("AutoStoreFruit", {
    Title = "Auto Store Fruit",
    Description = "Tự cất trái vật lý trong Backpack hoặc đang cầm vào kho. Hoạt động độc lập; không tự random và không phụ thuộc Auto Random Fruit.",
    Default = false,
    Callback = function(value)
        if value then
            Hub.StartFeature("AutoStoreFruit", Hub.AutoStoreFruitStep)
        else
            stopFeature("AutoStoreFruit")
        end
    end
})

Hub.AutoBuyRaidChipToggle = Tabs.Raid:AddToggle("AutoBuyRaidChip", {
    Title = "Auto Buy Raid Chip",
    Description = "Tự mua Special Microchip bằng 100,000 Beli; có thể bật thêm tùy chọn dùng trái trong kho ở trên.",
    Default = false,
    Callback = function(value)
        if value then
            Hub.StartFeature("AutoBuyRaidChip", Hub.AutoBuyRaidChipStep)
        else
            stopFeature("AutoBuyRaidChip")
        end
    end
})

Hub.AutoStartRaidToggle = Tabs.Raid:AddToggle("AutoStartRaid", {
    Title = "Auto Start Raid",
    Description = "Tự chuẩn bị chip, đến Raid Summon, trang bị chip và kích hoạt bắt đầu Raid.",
    Default = false,
    Callback = function(value)
        if value then
            Hub.PrepareRaidMode("AutoStartRaid")
            Hub.StartFeature("AutoStartRaid", Hub.AutoStartRaidStep)
        else
            stopFeature("AutoStartRaid")
        end
    end
})

Hub.AutoRaidToggle = Tabs.Raid:AddToggle("AutoRaid", {
    Title = "Auto Raid All Islands",
    Description = "Tự mua chip, bắt đầu Raid, bay qua tối đa 5 đảo và đánh các đợt quái cho đến khi Raid kết thúc; sau đó chuẩn bị lượt tiếp theo.",
    Default = false,
    Callback = function(value)
        if value then
            Hub.PrepareRaidMode("AutoRaid")
            Hub.StartFeature("AutoRaid", Hub.AutoRaidStep)
        else
            stopFeature("AutoRaid")
        end
    end
})

--// Unified Farm toggle. Turning the same switch ON starts the selected mode;
-- turning it OFF stops the active Farm Level or special-farm worker.
Tabs.Farming:AddParagraph({
    Title = "MinhDZ Hub",
    Content = "Chọn kiểu farm rồi bật công tắc tương ứng. Toàn bộ Farm Level / Materials / Boss / Bone / Cake / Dough dùng chung điều hướng cổng: Underwater City, Upper Skylands, Flamingo Mansion / Room, Cursed Ship và các cổng chính Sea 3 (Hydra / Mansion / Castle); nếu cổng bị khóa hoặc không hoạt động, script tự quay về bay thường. Bring Mob vẫn giữ bộ điều khiển riêng của từng farm."
})

-- Farm controls are stored on Hub to keep the top-level chunk under Lua local limits.

function Hub.StopActiveFarmModes()
    local hadActiveFarm = false
    for _, featureName in ipairs({ "FarmLevel", "SpecialFarm", "MaterialFarm", "BossFarm", "BossFarmAll" }) do
        if Hub.Features[featureName] and Hub.Features[featureName].Enabled then
            hadActiveFarm = true
            stopFeature(featureName)
        end
    end
    -- Each active feature already performs its own cleanup in stopFeature.
    -- Only perform a fallback cleanup when stale movement objects remain.
    if not hadActiveFarm and (Hub.Hover.Connection or next(Hub.MovementObjects) ~= nil
        or Hub.NoClipConnection or next(Hub.SavedCollision) ~= nil) then
        stopMovement()
        stopHover()
    end
end

function Hub.PrepareExclusiveFarmMode(activeControl)
    for _, control in ipairs({ Hub.FarmToggle, Hub.MaterialFarmToggle, Hub.BossFarmToggle, Hub.BossFarmAllToggle }) do
        if control and control ~= activeControl and control.Value == true then
            control:SetValue(false)
        end
    end
    for _, featureName in ipairs({ "AutoStartRaid", "AutoRaid" }) do
        if Hub.Features[featureName] and Hub.Features[featureName].Enabled then
            local option = Fluent.Options[featureName]
            if option then
                pcall(function() option:SetValue(false) end)
            else
                stopFeature(featureName)
            end
        end
    end
    Hub.StopActiveFarmModes()
end

Tabs.Farming:AddDropdown("SelectedFarmMode", {
    Title = "Select Farm Type",
    Description = "Level / Bone / Cake Prince / Dough King",
    Values = { "Farm Level", "Farm Bone", "Farm Cake Prince", "Farm Dough King" },
    Default = Hub.Settings.SelectedFarmMode,
    Callback = function(value)
        if table.find({ "Farm Level", "Farm Bone", "Farm Cake Prince", "Farm Dough King" }, value) then
            if Hub.Features.FarmLevel.Enabled or Hub.Features.SpecialFarm.Enabled
                or Hub.Features.MaterialFarm.Enabled or Hub.Features.BossFarm.Enabled or Hub.Features.BossFarmAll.Enabled then
                if Hub.FarmToggle then Hub.FarmToggle:SetValue(false) end
                if Hub.MaterialFarmToggle then Hub.MaterialFarmToggle:SetValue(false) end
                if Hub.BossFarmToggle then Hub.BossFarmToggle:SetValue(false) end
                if Hub.BossFarmAllToggle then Hub.BossFarmAllToggle:SetValue(false) end
                Hub.StopActiveFarmModes()
            end
            Hub.Settings.SelectedFarmMode = value
            setStatus("Selected: " .. value)
        end
    end
})

Hub.FarmToggle = Tabs.Farming:AddToggle("Farm", {
    Title = "Farm",
    Description = "",
    Default = false,
    Callback = function(value)
        if value then
            Hub.PrepareExclusiveFarmMode(Hub.FarmToggle)
            local mode = Hub.Settings.SelectedFarmMode
            if mode == "Farm Level" then
                Hub.StartFeature("FarmLevel", farmLevelStep)
            else
                Hub.StartFeature("SpecialFarm", specialFarmStep)
            end
            setStatus("Farm ON | " .. mode)
        else
            Hub.StopActiveFarmModes()
            setStatus("Farm OFF")
        end
    end
})

Hub.seaForFarming = getSeaIndex()
Hub.materialOptions = MATERIAL_OPTIONS_BY_SEA[Hub.seaForFarming] or MATERIAL_OPTIONS_BY_SEA[1]
Hub.bossOptions = BOSS_NAMES_BY_SEA[Hub.seaForFarming] or BOSS_NAMES_BY_SEA[1]
Hub.materialDropdown = nil
Hub.bossDropdown = nil

function Hub.destroyDropdownControl(control)
    if not control then return end
    if type(control.Destroy) == "function" then
        pcall(function() control:Destroy() end)
    elseif control.Native and type(control.Native.Destroy) == "function" then
        pcall(function() control.Native:Destroy() end)
    end
end

function Hub.rebuildMaterialDropdown(sea, resetSelection)
    Hub.materialOptions = MATERIAL_OPTIONS_BY_SEA[sea] or MATERIAL_OPTIONS_BY_SEA[1]
    if resetSelection or not table.find(Hub.materialOptions, Hub.Settings.SelectedMaterial) then
        Hub.Settings.SelectedMaterial = Hub.materialOptions[1]
    end
    Hub.destroyDropdownControl(Hub.materialDropdown)
    Hub.materialDropdown = Tabs.Farming:AddDropdown("SelectedMaterial", {
        Title = "Select Material",
        Description = "Danh sách tự đổi theo Sea hiện tại.",
        Values = Hub.materialOptions,
        Default = Hub.Settings.SelectedMaterial,
        Flag = "SelectedMaterial_Sea" .. tostring(sea),
        Callback = function(value)
            if table.find(Hub.materialOptions, value) then
                Hub.Settings.SelectedMaterial = value
                setStatus("Selected material: " .. value)
            end
        end
    })
end

function Hub.rebuildBossDropdown(sea, resetSelection)
    Hub.bossOptions = BOSS_NAMES_BY_SEA[sea] or BOSS_NAMES_BY_SEA[1]
    if resetSelection or not table.find(Hub.bossOptions, Hub.Settings.SelectedBoss) then
        Hub.Settings.SelectedBoss = Hub.bossOptions[1]
    end
    Hub.destroyDropdownControl(Hub.bossDropdown)
    Hub.bossDropdown = Tabs.Farming:AddDropdown("SelectedBoss", {
        Title = "Select Boss",
        Description = "Boss theo Sea hiện tại.",
        Values = Hub.bossOptions,
        Default = Hub.Settings.SelectedBoss,
        Flag = "SelectedBoss_Sea" .. tostring(sea),
        Callback = function(value)
            if table.find(Hub.bossOptions, value) then
                Hub.Settings.SelectedBoss = value
                setStatus("Selected boss: " .. value)
            end
        end
    })
end

Tabs.Farming:AddParagraph({
    Title = "Farm Materials",
    Content = "Chọn nguyên liệu theo Sea hiện tại. Farm tìm đúng NPC được ánh xạ trong script tham khảo; danh sách tự cập nhật khi đổi Sea. Hai mục Hydra Enforcer/Venomous Assailant có trong dropdown gốc nhưng không có mapping trong MaterialMon(), nên sẽ báo chưa hỗ trợ thay vì đánh nhầm NPC."
})

Hub.rebuildMaterialDropdown(Hub.seaForFarming, false)

Hub.MaterialFarmToggle = Tabs.Farming:AddToggle("MaterialFarm", {
    Title = "Auto Farm Material",
    Description = "Tự tìm NPC rơi nguyên liệu đã chọn trong Sea hiện tại.",
    Default = false,
    Callback = function(value)
        if value then
            Hub.PrepareExclusiveFarmMode(Hub.MaterialFarmToggle)
            Hub.StartFeature("MaterialFarm", materialFarmStep)
        else
            stopFeature("MaterialFarm")
        end
    end
})

Tabs.Farming:AddParagraph({
    Title = "Farm Boss",
    Content = "Boss list chỉ hiển thị boss của Sea hiện tại. Hai chế độ Auto Farm Boss và Auto Farm All Boss là hai công tắc độc lập, không chạy đồng thời."
})

Hub.rebuildBossDropdown(Hub.seaForFarming, false)

Hub.BossFarmToggle = Tabs.Farming:AddToggle("BossFarm", {
    Title = "Auto Farm Selected Boss",
    Description = "Chỉ tìm và farm boss đã chọn ở danh sách trên.",
    Default = false,
    Callback = function(value)
        if value then
            Hub.PrepareExclusiveFarmMode(Hub.BossFarmToggle)
            Hub.StartFeature("BossFarm", bossFarmStep)
        else
            stopFeature("BossFarm")
        end
    end
})

Hub.BossFarmAllToggle = Tabs.Farming:AddToggle("BossFarmAll", {
    Title = "Auto Farm All Boss",
    Description = "Tìm và farm lần lượt các boss đang xuất hiện trong server hiện tại.",
    Default = false,
    Callback = function(value)
        if value then
            Hub.PrepareExclusiveFarmMode(Hub.BossFarmAllToggle)
            Hub.StartFeature("BossFarmAll", bossFarmAllStep)
        else
            stopFeature("BossFarmAll")
        end
    end
})

-- The player may change Sea through a teleport without re-executing the hub.
-- The material dropdown is rebuilt so names from the previous Sea disappear.
task.spawn(function()
    while not Hub.Unloading do
        if Hub.UIReady then
            local liveSea = getSeaIndex()
            if liveSea ~= Hub.seaForFarming then
                Hub.seaForFarming = liveSea
                Hub.rebuildMaterialDropdown(liveSea, true)
                Hub.rebuildBossDropdown(liveSea, true)
                notify("Farming selectors updated", "Material and Boss lists now show Sea " .. tostring(liveSea) .. " entries.", 5)
            end
        end
        task.wait(Hub.UIReady and 3 or 0.5)
    end
end)

Hub.BoneCountParagraph = Tabs.Farming:AddParagraph({
    Title = "Bone Counter",
    Content = "Bone count: loading..."
})

task.spawn(function()
    while not Hub.Unloading do
        if Hub.UIReady and getSeaIndex() == 3 then
            local ok, count = pcall(function()
                return CommF:InvokeServer("Bones", "Check")
            end)
            if ok then
                Hub.BoneCountParagraph:SetDesc("You have: " .. tostring(count) .. " Bones")
            else
                Hub.BoneCountParagraph:SetDesc("Bone count unavailable in this server")
            end
        elseif Hub.UIReady then
            Hub.BoneCountParagraph:SetDesc("Bone counter is available in Third Sea")
        end
        task.wait(Hub.UIReady and 15 or 0.5)
    end
end)

Tabs.FarmOther:AddParagraph({
    Title = "Auto Chest",
    Content = "Collects the exact target count. Stops immediately when a known special item or a newly acquired Tool is detected; re-enable manually after checking it."
})

Hub.ChestProgressParagraph = Tabs.FarmOther:AddParagraph({
    Title = "Chest Progress",
    Content = "Collected: 0/5"
})
Hub.ChestAmountParagraph = nil

task.spawn(function()
    while not Hub.Unloading do
        if Hub.UIReady then
            local target = math.clamp(math.floor(tonumber(Hub.Settings.ChestTargetCount) or 5), 1, 50)
            Hub.ChestProgressParagraph:SetDesc(string.format("Collected: %d/%d%s",
                Hub.ChestCollectedCount, target,
                Hub.ChestPausedItem and (" | Stopped: " .. Hub.ChestPausedItem) or ""))
            if Hub.ChestAmountParagraph then
                Hub.ChestAmountParagraph:SetDesc("Target: " .. tostring(target) .. " chest(es)")
            end
        end
        task.wait(Hub.UIReady and 2 or 0.5)
    end
end)

Hub.ChestAmountPopup = Instance.new("Frame")
Hub.ChestAmountPopup.Name = "Hub.ChestAmountPopup"
Hub.ChestAmountPopup.Size = UDim2.fromScale(1, 1)
Hub.ChestAmountPopup.Position = UDim2.fromScale(0, 0)
Hub.ChestAmountPopup.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
Hub.ChestAmountPopup.BackgroundTransparency = 0.45
Hub.ChestAmountPopup.BorderSizePixel = 0
Hub.ChestAmountPopup.Visible = false
Hub.ChestAmountPopup.Active = true
Hub.ChestAmountPopup.ZIndex = 200
Hub.ChestAmountPopup.Parent = OverlayGui

Hub.ChestAmountCard = Instance.new("Frame")
Hub.ChestAmountCard.Name = "Card"
Hub.ChestAmountCard.Size = UDim2.fromOffset(310, 176)
Hub.ChestAmountCard.Position = UDim2.fromScale(0.5, 0.5)
Hub.ChestAmountCard.AnchorPoint = Vector2.new(0.5, 0.5)
Hub.ChestAmountCard.BackgroundColor3 = Color3.fromRGB(26, 30, 39)
Hub.ChestAmountCard.BorderSizePixel = 0
Hub.ChestAmountCard.Active = true
Hub.ChestAmountCard.ZIndex = 201
Hub.ChestAmountCard.Parent = Hub.ChestAmountPopup
Hub.ChestCardCorner = Instance.new("UICorner")
Hub.ChestCardCorner.CornerRadius = UDim.new(0, 12)
Hub.ChestCardCorner.Parent = Hub.ChestAmountCard
Hub.ChestCardStroke = Instance.new("UIStroke")
Hub.ChestCardStroke.Color = Color3.fromRGB(75, 135, 205)
Hub.ChestCardStroke.Thickness = 1.2
Hub.ChestCardStroke.Parent = Hub.ChestAmountCard

Hub.ChestAmountTitle = Instance.new("TextLabel")
Hub.ChestAmountTitle.BackgroundTransparency = 1
Hub.ChestAmountTitle.Position = UDim2.fromOffset(16, 12)
Hub.ChestAmountTitle.Size = UDim2.new(1, -32, 0, 25)
Hub.ChestAmountTitle.Font = Enum.Font.GothamBold
Hub.ChestAmountTitle.Text = "AUTO CHEST AMOUNT"
Hub.ChestAmountTitle.TextSize = 14
Hub.ChestAmountTitle.TextColor3 = Color3.fromRGB(230, 240, 255)
Hub.ChestAmountTitle.TextXAlignment = Enum.TextXAlignment.Left
Hub.ChestAmountTitle.ZIndex = 202
Hub.ChestAmountTitle.Parent = Hub.ChestAmountCard

Hub.ChestAmountHint = Instance.new("TextLabel")
Hub.ChestAmountHint.BackgroundTransparency = 1
Hub.ChestAmountHint.Position = UDim2.fromOffset(16, 39)
Hub.ChestAmountHint.Size = UDim2.new(1, -32, 0, 20)
Hub.ChestAmountHint.Font = Enum.Font.Gotham
Hub.ChestAmountHint.Text = "Enter a whole number from 1 to 50."
Hub.ChestAmountHint.TextSize = 11
Hub.ChestAmountHint.TextColor3 = Color3.fromRGB(175, 188, 205)
Hub.ChestAmountHint.TextXAlignment = Enum.TextXAlignment.Left
Hub.ChestAmountHint.ZIndex = 202
Hub.ChestAmountHint.Parent = Hub.ChestAmountCard

Hub.ChestAmountInput = Instance.new("TextBox")
Hub.ChestAmountInput.Name = "Hub.ChestAmountInput"
Hub.ChestAmountInput.ClearTextOnFocus = false
Hub.ChestAmountInput.TextEditable = true
pcall(function() Hub.ChestAmountInput.Modal = true end)
Hub.ChestAmountInput.Active = true
Hub.ChestAmountInput.Selectable = true
Hub.ChestAmountInput.MultiLine = false
Hub.ChestAmountInput.Text = tostring(Hub.Settings.ChestTargetCount or 5)
Hub.ChestAmountInput.PlaceholderText = "1-50"
Hub.ChestAmountInput.Position = UDim2.fromOffset(16, 68)
Hub.ChestAmountInput.Size = UDim2.new(1, -32, 0, 38)
Hub.ChestAmountInput.BackgroundColor3 = Color3.fromRGB(39, 46, 59)
Hub.ChestAmountInput.BorderSizePixel = 0
Hub.ChestAmountInput.Font = Enum.Font.GothamBold
Hub.ChestAmountInput.TextSize = 17
Hub.ChestAmountInput.TextColor3 = Color3.fromRGB(245, 248, 255)
Hub.ChestAmountInput.PlaceholderColor3 = Color3.fromRGB(135, 148, 166)
Hub.ChestAmountInput.TextXAlignment = Enum.TextXAlignment.Center
Hub.ChestAmountInput.ZIndex = 203
Hub.ChestAmountInput.Parent = Hub.ChestAmountCard
Hub.ChestInputCorner = Instance.new("UICorner")
Hub.ChestInputCorner.CornerRadius = UDim.new(0, 7)
Hub.ChestInputCorner.Parent = Hub.ChestAmountInput

function Hub.makeChestPopupButton(name, caption, position, color)
    local button = Instance.new("TextButton")
    button.Name = name
    button.Text = caption
    button.Position = position
    button.Size = UDim2.fromOffset(132, 32)
    button.BackgroundColor3 = color
    button.BorderSizePixel = 0
    button.Font = Enum.Font.GothamBold
    button.TextSize = 12
    button.TextColor3 = Color3.fromRGB(245, 248, 255)
    button.AutoButtonColor = true
    button.ZIndex = 203
    button.Parent = Hub.ChestAmountCard
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 7)
    corner.Parent = button
    return button
end

Hub.ChestAmountApply = Hub.makeChestPopupButton("Apply", "APPLY", UDim2.new(0, 16, 1, -44), Color3.fromRGB(45, 112, 175))
Hub.ChestAmountCancel = Hub.makeChestPopupButton("Cancel", "CANCEL", UDim2.new(1, -148, 1, -44), Color3.fromRGB(65, 72, 85))

Hub.ChestAmountParagraph = Tabs.FarmOther:AddParagraph({
    Title = "Chest Amount",
    Content = "Target: " .. tostring(Hub.Settings.ChestTargetCount or 5)
})

function Hub.closeChestAmountPopup()
    Hub.ChestAmountPopup.Visible = false
    pcall(function() Hub.ChestAmountInput:ReleaseFocus() end)
end

function Hub.commitChestAmount()
    local raw = tostring(Hub.ChestAmountInput.Text or ""):match("^%s*(.-)%s*$")
    local amount = tonumber(raw)
    if not amount or amount % 1 ~= 0 then
        notify("Auto Chest", "Enter a whole number from 1 to 50.", 4)
        Hub.ChestAmountInput.Text = tostring(Hub.Settings.ChestTargetCount or 5)
        pcall(function() Hub.ChestAmountInput:CaptureFocus() end)
        return false
    end

    local clamped = math.clamp(amount, 1, 50)
    Hub.Settings.ChestTargetCount = clamped
    Hub.ChestAmountInput.Text = tostring(clamped)
    Hub.ChestAmountParagraph:SetDesc("Target: " .. tostring(clamped) .. " chest(es)")
    Hub.ChestProgressParagraph:SetDesc(string.format("Collected: %d/%d", Hub.ChestCollectedCount, clamped))
    setStatus("Chest target set to " .. tostring(clamped))
    if clamped ~= amount then
        notify("Auto Chest", "Chest amount is limited to 1-50. Set to " .. tostring(clamped) .. ".", 4)
    else
        notify("Auto Chest", "Target set to " .. tostring(clamped) .. " chest(es).", 3)
    end
    Hub.closeChestAmountPopup()
    return true
end

function Hub.openChestAmountPopup()
    Hub.ChestAmountInput.Text = tostring(Hub.Settings.ChestTargetCount or 5)
    Hub.ChestAmountPopup.Visible = true
    Hub.ChestAmountPopup.Active = true
    task.spawn(function()
        -- Release stale focus first, then focus after the overlay has rendered.
        RunService.RenderStepped:Wait()
        if not Hub.ChestAmountPopup.Visible or Hub.Unloading then return end
        pcall(function()
            local focused = UserInputService:GetFocusedTextBox()
            if focused and focused ~= Hub.ChestAmountInput then
                focused:ReleaseFocus()
            end
            Hub.ChestAmountInput:CaptureFocus()
            Hub.ChestAmountInput.CursorPosition = #Hub.ChestAmountInput.Text + 1
        end)
        task.wait(0.05)
        local focusOk = false
        pcall(function() focusOk = Hub.ChestAmountInput:IsFocused() end)
        if not focusOk and Hub.ChestAmountPopup.Visible then
            pcall(function() Hub.ChestAmountInput:CaptureFocus() end)
        end
    end)
end

Hub.ChestAmountApply.Activated:Connect(Hub.commitChestAmount)
Hub.ChestAmountCancel.Activated:Connect(Hub.closeChestAmountPopup)
Hub.ChestAmountInput.FocusLost:Connect(function(enterPressed)
    if enterPressed and Hub.ChestAmountPopup.Visible then
        Hub.commitChestAmount()
    end
end)

Tabs.FarmOther:AddButton({
    Title = "Set Chest Amount",
    Description = "Choose how many chests to collect (1-50).",
    Callback = Hub.openChestAmountPopup
})

Tabs.FarmOther:AddToggle("StopOnChestReward", {
    Title = "Stop on Special / New Item",
    Description = "Stop Auto Chest when a rare named item or a newly acquired Tool appears.",
    Default = true,
    Callback = function(value)
        Hub.Settings.StopOnChestReward = value == true
    end
})

Tabs.FarmOther:AddToggle("AutoChest", {
    Title = "Auto Chest",
    Description = "Toggle chest collection ON/OFF.",
    Default = false,
    Callback = function(value)
        if value then
            Hub.ChestCollectedCount = 0
            Hub.ChestPending = nil
            Hub.ChestPausedItem = nil
            Hub.ChestStopReason = nil
            Hub.ChestRunId = Hub.ChestRunId + 1
            Hub.ChestCountedInstances = setmetatable({}, { __mode = "k" })
            Hub.ChestIslandSea = getSeaIndex()
            Hub.ChestIslandIndex = nil
            Hub.ChestIslandPending = nil
            Hub.ChestIslandArrivedAt = 0
            Hub.SnapshotChestTools()
            chestScanCache.At = -math.huge
            chestScanCache.Part = nil
            chestScanCache.Instance = nil
            table.clear(chestCooldowns)
            Hub.ChestProgressParagraph:SetDesc(string.format("Collected: 0/%d", Hub.Settings.ChestTargetCount))
        end
        Hub.SetFeature("AutoChest", value, autoChestStep)
    end
})

Tabs.FarmOther:AddParagraph({
    Title = "Auto Berry",
    Content = "Visits every active BerryBush in this server. When none remain, it displays Waiting berry and keeps checking this server; it does not hop."
})

Tabs.FarmOther:AddToggle("AutoBerry", {
    Title = "Auto Berry",
    Description = "Collect all currently spawned berries in this server.",
    Default = false,
    Callback = function(value)
        if value then
            Hub.BerryWaitingNotified = false
            table.clear(berryRetryAfter)
        end
        Hub.SetFeature("AutoBerry", value, autoBerryStep)
    end
})

Tabs.ESP:AddParagraph({
    Title = "ESP",
    Content = "Local-only labels and highlights. Toggle each category independently."
})

Tabs.ESP:AddToggle("ESPPlayers", {
    Title = "ESP Players",
    Description = "Names, distance, health and team-colored highlights for other players in this server.",
    Default = false,
    Callback = function(value)
        Hub.SetFeature("ESPPlayers", value, Hub.ESPPlayersStep)
    end
})

Tabs.ESP:AddToggle("ESPBerry", {
    Title = "ESP Berry",
    Description = "Shows the active berry bush name and distance.",
    Default = false,
    Callback = function(value)
        Hub.SetFeature("ESPBerry", value, Hub.ESPBerryStep)
    end
})

Tabs.ESP:AddToggle("ESPIslands", {
    Title = "ESP Island",
    Description = "Shows island location names and distance from Workspace._WorldOrigin.Locations.",
    Default = false,
    Callback = function(value)
        Hub.SetFeature("ESPIslands", value, Hub.ESPIslandsStep)
    end
})

--// Stats tab: one target dropdown prevents simultaneous allocation into multiple stats.
Tabs.Stats:AddParagraph({
    Title = "Automatic Stat Allocation",
    Content = "Choose exactly one stat. When points become available, the hub spends them only on that selection. Changing the dropdown redirects future allocations; Defense is available as a selectable target."
})

Tabs.Stats:AddDropdown("AutoStatCategory", {
    Title = "Target Stat",
    Description = "Only this stat receives points while Auto Stats is enabled.",
    Values = { "Melee", "Defense", "Sword", "Gun", "Blox Fruit" },
    Default = Hub.Settings.AutoStatCategory,
    Callback = function(value)
        if Hub.AutoStatRemoteNames[value] then
            Hub.Settings.AutoStatCategory = value
            Hub.AutoStatFailureCount = 0
            setStatus("Auto Stats target changed to " .. value)
        end
    end
})

Tabs.Stats:AddToggle("AutoStats", {
    Title = "Auto Stats",
    Description = "Automatically spend available stat points on the selected category only.",
    Default = false,
    Callback = function(value)
        Hub.AutoStatFailureCount = 0
        Hub.SetFeature("AutoStats", value, Hub.AutoStatsStep)
    end
})

Hub.AutoStatsStatusParagraph = Tabs.Stats:AddParagraph({
    Title = "Allocation Status",
    Content = "Auto Stats is OFF. Select a target stat and enable the toggle to begin."
})

--// Status tab: current-server roster, similar to the game's Player Profile Server Tab.
function Hub.readPlayerValue(player, containerNames, valueNames)
    for _, containerName in ipairs(containerNames) do
        local container = player:FindFirstChild(containerName)
        if container then
            for _, valueName in ipairs(valueNames) do
                local valueObject = container:FindFirstChild(valueName)
                if valueObject then
                    local ok, value = pcall(function() return valueObject.Value end)
                    if ok and value ~= nil then
                        return value
                    end
                end
            end
        end
    end
    return nil
end

function Hub.getPlayerLevelForStatus(player)
    return tonumber(Hub.readPlayerValue(player, { "Data", "leaderstats" }, { "Level", "Lv" }))
end

function Hub.buildServerStatusText()
    local currentPlayers = Players:GetPlayers()
    table.sort(currentPlayers, function(a, b)
        local levelA = Hub.getPlayerLevelForStatus(a) or -1
        local levelB = Hub.getPlayerLevelForStatus(b) or -1
        if levelA ~= levelB then
            return levelA > levelB
        end
        return a.Name:lower() < b.Name:lower()
    end)

    local maxPlayers = "?"
    pcall(function() maxPlayers = tostring(Players.MaxPlayers) end)
    local serverId = tostring(game.JobId or "")
    if #serverId > 12 then
        serverId = serverId:sub(1, 12) .. "…"
    elseif serverId == "" then
        serverId = "Unavailable"
    end

    local lines = {
        string.format("Players online: %d / %s", #currentPlayers, maxPlayers),
        "Place ID: " .. tostring(game.PlaceId),
        "Server ID: " .. serverId,
        "Hub status: " .. tostring(Hub.Status),
        string.format("Auto Stats: %s | Target: %s | Points: %s",
            Hub.Features.AutoStats.Enabled and "ON" or "OFF",
            tostring(Hub.Settings.AutoStatCategory),
            tostring(Hub.GetAvailableStatPoints() or "?")),
        "",
        "PLAYERS IN THIS SERVER:"
    }

    if #currentPlayers == 0 then
        table.insert(lines, "No players detected.")
    else
        for index, player in ipairs(currentPlayers) do
            local level = Hub.getPlayerLevelForStatus(player)
            local race = Hub.readPlayerValue(player, { "Data" }, { "Race" })
            local bounty = Hub.readPlayerValue(player, { "leaderstats", "Data" }, { "Bounty/Honor", "Bounty", "Honor" })
            local team = player.Team and player.Team.Name or "No Team"
            local line = string.format("%02d. %s (@%s) | Lv %s | Race %s | %s",
                index,
                tostring(player.DisplayName or player.Name),
                tostring(player.Name),
                level and tostring(level) or "?",
                race and tostring(race) or "?",
                tostring(team))
            if bounty ~= nil then
                line = line .. " | Bounty " .. tostring(bounty)
            end
            table.insert(lines, line)
        end
    end

    return table.concat(lines, "\n")
end

Hub.ServerStatusParagraph = Tabs.Status:AddParagraph({
    Title = "Current Server",
    Content = "Reading current server information..."
})
Hub.StackBossStatusParagraph = Tabs.Status:AddParagraph({
    Title = "Stack Boss Status",
    Content = "Darkbeard: ❌ Not spawned\nrip_indra: ❌ Not spawned\nDough King: ❌ Not spawned"
})

Tabs.Status:AddParagraph({
    Title = "About this list",
    Content = "Shows players currently connected to this server only. Level, race and bounty are shown when the game replicates those values to your client. It does not search or reveal players from other servers."
})

Hub.LastServerStatusContent = nil
function Hub.refreshServerStatus()
    local content = Hub.buildServerStatusText()
    if content ~= Hub.LastServerStatusContent then
        Hub.LastServerStatusContent = content
        pcall(function()
            Hub.ServerStatusParagraph:SetDesc(content)
        end)
    end
    local points = Hub.GetAvailableStatPoints()
    local allocationText
    if Hub.Features.AutoStats.Enabled then
        allocationText = string.format("ON | Target: %s | Points remaining: %s",
            tostring(Hub.Settings.AutoStatCategory), tostring(points or "?"))
    else
        allocationText = "OFF | Target: " .. tostring(Hub.Settings.AutoStatCategory)
    end
    pcall(function()
        Hub.AutoStatsStatusParagraph:SetDesc(allocationText)
    end)
    if Hub.GetCurrentBossStatusText then
        pcall(function()
            Hub.StackBossStatusParagraph:SetDesc(Hub.GetCurrentBossStatusText())
        end)
    end
    pcall(function()
        Hub.RaceStatusParagraph:SetDesc("Feature: " .. tostring(Hub.RaceStatusText or "Off") .. "\nCurrent status: " .. tostring(Hub.Status))
    end)
end

Tabs.Status:AddButton({
    Title = "Refresh Server List",
    Description = "Refresh the current-server player roster immediately.",
    Callback = Hub.refreshServerStatus
})

task.spawn(function()
    while not Hub.Unloading do
        if Hub.UIReady then
            Hub.refreshServerStatus()
        end
        task.wait(Hub.UIReady and 4 or 0.5)
    end
end)

Tabs.Farming:AddParagraph({
    Title = "Bring Mob – Kaitun-style grouping",
    Content = "Farm Level groups up to five nearby same-quest NPCs at one anchor. The first two form the stable hover pair; all gathered targets are included in the attack list. One controlled initial snap is attempted only when SimulationRadius/ownership allows it, then BodyPosition maintains a soft pull."
})

Tabs.Farming:AddParagraph({
    Title = "NPC Stability Guard",
    Content = "Each NPC has an independent damage-progress timer. A stalled target is temporarily skipped; Farm Level retains healthy group members and recruits replacements when possible. Pull constraints are removed on stop; no saved-position teleport is used."
})

Tabs.Farming:AddParagraph({
    Title = "Farm Status",
    Content = "Runtime status and errors are printed with the [MinhDZ Hub] prefix in the executor console."
})

Tabs.Utility:AddParagraph({
    Title = "Independent utilities",
    Content = "Auto Buso checks the Kaitun HasBuso marker and activates once per character spawn. The selected weapon is equipped only while Farm Level or a special combat farm is running; with farming OFF, manual weapon switching works normally."
})

Tabs.Utility:AddToggle("AutoBuso", {
    Title = "Auto Buso (Haki)",
    Description = "Activate once per character spawn only when Buso is missing; never repeatedly toggle the Buso remote.",
    Default = true,
    Callback = function(value)
        Hub.SetFeature("AutoBuso", value, Hub.AutoBusoStep)
    end
})


local function buildStackFarmRaceAndShopControls()
--// Stack Farm + Race Upgrade workers. All workers use the hub's tokenized
-- movement/attack core; each feature can be stopped without leaving movers behind.
local raceResumeRequested = ENV.MinhDZRaceAutoResume == true
if raceResumeRequested then
    ENV.MinhDZRaceAutoResume = nil
end
local DARKBEARD_ALTAR_FALLBACK = CFrame.new(3677.08, 62.75, -3144.83)
local FACTORY_CORE_WAIT = CFrame.new(448.46756, 199.35678, -441.38925)
local CASTLE_RAID_CENTER = Vector3.new(-5539.31, 313.80, -2972.37)
local CASTLE_RAID_WAIT = CFrame.new(-5496.17, 313.77, -2841.53)
local INDRA_BOSS_WAIT = CFrame.new(-5344.82, 423.98, -2725.09)
local DOUGH_BOSS_WAIT = CFrame.new(-1943.68, 251.51, -12337.88)
local ALCHEMIST_POSITION = CFrame.new(-2777.60, 72.97, -3571.42)

local CASTLE_RAID_MOBS = {
    ["Galley Pirate"] = true, ["Galley Captain"] = true, ["Raider"] = true,
    ["Mercenary"] = true, ["Vampire"] = true, ["Zombie"] = true,
    ["Snow Trooper"] = true, ["Winter Warrior"] = true,
    ["Lab Subordinate"] = true, ["Horned Warrior"] = true,
    ["Magma Ninja"] = true, ["Lava Pirate"] = true,
    ["Ship Deckhand"] = true, ["Ship Engineer"] = true,
    ["Ship Steward"] = true, ["Ship Officer"] = true,
    ["Arctic Warrior"] = true, ["Snow Lurker"] = true,
    ["Sea Soldier"] = true, ["Water Fighter"] = true
}

local function getToolFromInventory(toolName)
    for _, container in ipairs(getInventoryContainers()) do
        local tool = container and container:FindFirstChild(toolName)
        if tool and tool:IsA("Tool") then
            return tool
        end
    end
    return nil
end

local function equipInventoryTool(toolName)
    local tool = getToolFromInventory(toolName)
    local character = getCharacter()
    local humanoid = getHumanoid()
    if tool and character and humanoid and tool.Parent ~= character then
        pcall(function() humanoid:EquipTool(tool) end)
    end
    return tool
end

local function getObjectCFrame(instance)
    if not instance then return nil end
    if instance:IsA("BasePart") then return instance.CFrame end
    if instance:IsA("Model") then
        local ok, frame = pcall(function() return instance:GetPivot() end)
        if ok then return frame end
        local part = instance.PrimaryPart or instance:FindFirstChildWhichIsA("BasePart", true)
        return part and part.CFrame or nil
    end
    local part = instance:FindFirstChildWhichIsA("BasePart", true)
    return part and part.CFrame or nil
end

local function findWorkspaceNpcByNames(names)
    local wanted = {}
    for _, name in ipairs(names) do
        wanted[Hub.NormalizeShopName(name)] = true
    end
    for _, instance in ipairs(workspace:GetDescendants()) do
        if instance:IsA("Model") and wanted[Hub.NormalizeShopName(instance.Name)] then
            local root = instance:FindFirstChild("HumanoidRootPart") or instance.PrimaryPart
            if root and root:IsA("BasePart") then
                return instance, root
            end
        end
    end
    return nil, nil
end

local function isBossAlive(names)
    local enemies = workspace:FindFirstChild("Enemies")
    return findNearestNamedEnemy(enemies, names, true) ~= nil
end

local function getCurrentBossStatusText()
    local dark = isBossAlive({ "Darkbeard" })
    local indra = isBossAlive({ "rip_indra True Form", "rip_indra" })
    local dough = isBossAlive({ "Dough King" })
    return table.concat({
        "Darkbeard: " .. (dark and "✅ Boss active" or "❌ Not spawned") .. "  |  Sea 2",
        "rip_indra: " .. (indra and "✅ Boss active" or "❌ Not spawned") .. "  |  Sea 3",
        "Dough King: " .. (dough and "✅ Boss active" or "❌ Not spawned") .. "  |  Sea 3"
    }, "\n")
end
Hub.GetCurrentBossStatusText = getCurrentBossStatusText

local function touchPart(part, toolName)
    if not part or not part:IsA("BasePart") then return false end
    local character = getCharacter()
    local root = getRoot()
    if not character or not root then return false end
    local tool = toolName and equipInventoryTool(toolName) or nil
    local handle = tool and tool:FindFirstChild("Handle")
    if type(firetouchinterest) == "function" then
        local ok = pcall(function()
            if handle and handle:IsA("BasePart") then
                firetouchinterest(handle, part, 0)
                firetouchinterest(handle, part, 1)
            end
            firetouchinterest(root, part, 0)
            firetouchinterest(root, part, 1)
        end)
        return ok
    end
    return (root.Position - part.Position).Magnitude <= 7
end

-- Darkbeard: the Fist is consumed by the game's altar touch detection.
local function darkbeardSummonStep(token)
    if getSeaIndex() ~= 2 then
        setStatus("Stack Farm | Darkbeard summon requires Sea 2")
        task.wait(1)
        return
    end
    if isBossAlive({ "Darkbeard" }) then
        setStatus("Stack Farm | Darkbeard is already active")
        task.wait(1)
        return
    end
    if not hasInventoryItem("Fist of Darkness") then
        setStatus("Stack Farm | waiting for Fist of Darkness")
        task.wait(1)
        return
    end

    local map = workspace:FindFirstChild("Map")
    local arena = map and (map:FindFirstChild("DarkbeardArena") or map:FindFirstChild("Dark Arena"))
    local summoner = arena and arena:FindFirstChild("Summoner")
    local detection = summoner and summoner:FindFirstChild("Detection")
    if not detection or not detection:IsA("BasePart") then
        setStatus("Stack Farm | Dark Arena altar sensor is not loaded; no Fist interaction was attempted")
        task.wait(1)
        return
    end
    local target = detection.CFrame
    local root = getRoot()
    if not root then return end

    if (root.Position - target.Position).Magnitude > 5 then
        setStatus("Stack Farm | carrying Fist of Darkness to Dark Arena altar")
        moveFarmTo(target, token, "StackDarkbeardSummon")
        return
    end

    local fist = equipInventoryTool("Fist of Darkness")
    if not fist then
        setStatus("Stack Farm | Fist of Darkness disappeared before summoning")
        task.wait(1)
        return
    end
    local touched = touchPart(detection, "Fist of Darkness")
    if touched then
        setStatus("Stack Farm | Fist of Darkness altar interaction attempted; waiting for Darkbeard")
    else
        setStatus("Stack Farm | could not trigger Dark Arena altar touch; check executor touch support")
    end
    task.wait(1.5)
end

local function bossOnlyFarmStep(token, featureName, names, modeLabel, waitPosition, summonFeatureName)
    local enemies = workspace:FindFirstChild("Enemies")
    local target = findNearestNamedEnemy(enemies, names, true)
    if target then
        fightSpecialEnemy(target, token, modeLabel, featureName)
        return
    end
    if summonFeatureName and Hub.Features[summonFeatureName] and Hub.Features[summonFeatureName].Enabled then
        -- The summon worker may be farming prerequisites (especially Dough King
        -- Cake mobs); do not stop its shared hover while this boss worker waits.
        setStatus(modeLabel .. " | waiting for the separate summon worker")
        task.wait(0.8)
        return
    end
    local root = getRoot()
    if root and waitPosition and (root.Position - waitPosition.Position).Magnitude > 20 then
        setStatus(modeLabel .. " | waiting at boss spawn")
        moveFarmTo(waitPosition, token, featureName)
    else
        stopHover()
        setStatus(modeLabel .. " | boss not spawned in this server")
        task.wait(0.8)
    end
end

local function indraSummonStep(token)
    if getSeaIndex() ~= 3 then
        setStatus("Stack Farm | rip_indra summon requires Sea 3")
        task.wait(1)
        return
    end
    if isBossAlive({ "rip_indra True Form", "rip_indra" }) then
        setStatus("Stack Farm | rip_indra is already active")
        task.wait(1)
        return
    end
    if not hasInventoryItem("God's Chalice") then
        setStatus("Stack Farm | waiting for God's Chalice")
        task.wait(1)
        return
    end

    local map = workspace:FindFirstChild("Map")
    local boatCastle = map and map:FindFirstChild("Boat Castle")
    local summoner = boatCastle and boatCastle:FindFirstChild("Summoner")
    local circle = summoner and summoner:FindFirstChild("Circle")
    if not circle then
        setStatus("Stack Farm | Castle on the Sea aura buttons are not loaded")
        task.wait(1)
        return
    end

    local auraRemote
    pcall(function()
        local net = ReplicatedStorage:FindFirstChild("Modules")
            and ReplicatedStorage.Modules:FindFirstChild("Net")
        auraRemote = net and net:FindFirstChild("RF/FruitCustomizerRF")
    end)
    local auraNames = {
        ["Really red"] = "Pure Red",
        ["Oyster"] = "Snow White",
        ["Hot pink"] = "Winter Sky"
    }

    for _, pad in ipairs(circle:GetChildren()) do
        if pad.Name == "Part" then
            local colorPart = pad:FindFirstChild("Part")
            if colorPart and colorPart:IsA("BasePart")
                and tostring(colorPart.BrickColor) ~= "Lime green" then
                local auraName = auraNames[tostring(pad.BrickColor)]
                if not auraName then
                    setStatus("Stack Farm | unknown aura pad color: " .. tostring(pad.BrickColor))
                    task.wait(0.6)
                    return
                end
                if not auraRemote or not auraRemote:IsA("RemoteFunction") then
                    setStatus("Stack Farm | Aura Customizer remote unavailable")
                    task.wait(1)
                    return
                end
                if os.clock() - Hub.LastIndraAuraAttempt >= 1.2 then
                    Hub.LastIndraAuraAttempt = os.clock()
                    local ok, result = pcall(function()
                        return auraRemote:InvokeServer({
                            StorageName = auraName,
                            Type = "AuraSkin",
                            Context = "Equip"
                        })
                    end)
                    if not ok then
                        setStatus("Stack Farm | cannot equip " .. auraName .. ": " .. tostring(result))
                        task.wait(0.8)
                        return
                    end
                end

                local padFrame = getObjectCFrame(pad)
                local root = getRoot()
                if padFrame and root and (root.Position - padFrame.Position).Magnitude > 6 then
                    setStatus("Stack Farm | activating " .. auraName .. " aura button")
                    moveFarmTo(padFrame, token, "StackIndraSummon")
                    return
                end
                if pad:IsA("BasePart") then touchPart(pad) end
                task.wait(0.25)
                if tostring(colorPart.BrickColor) ~= "Lime green" then
                    setStatus("Stack Farm | " .. auraName .. " pad not activated yet")
                    task.wait(0.5)
                end
                return
            end
        end
    end

    local detection = summoner:FindFirstChild("Detection", true)
    if not detection or not detection:IsA("BasePart") then
        setStatus("Stack Farm | aura buttons are ready, but chalice pedestal Detection was not found")
        task.wait(1)
        return
    end
    local root = getRoot()
    if not root then return end
    if (root.Position - detection.Position).Magnitude > 6 then
        setStatus("Stack Farm | all three aura pads ready; placing God's Chalice")
        moveFarmTo(detection.CFrame, token, "StackIndraSummon")
        return
    end
    local chalice = equipInventoryTool("God's Chalice")
    if not chalice then
        setStatus("Stack Farm | God's Chalice not available in Backpack/Character")
        task.wait(1)
        return
    end
    local touched = touchPart(detection, "God's Chalice")
    if touched then
        setStatus("Stack Farm | God's Chalice altar interaction attempted; waiting for rip_indra")
    else
        setStatus("Stack Farm | could not trigger the chalice pedestal touch; check executor touch support")
    end
    task.wait(1.5)
end

local function doughSummonStep(token)
    if getSeaIndex() ~= 3 then
        setStatus("Stack Farm | Dough King summon requires Sea 3")
        task.wait(1)
        return
    end
    if isBossAlive({ "Dough King" }) then
        setStatus("Stack Farm | Dough King is already active")
        task.wait(1)
        return
    end
    if not hasInventoryItem("Sweet Chalice") then
        setStatus("Stack Farm | waiting for Sweet Chalice")
        task.wait(1)
        return
    end
    if os.clock() - Hub.LastCakeSpawnerCall >= 5 then
        Hub.LastCakeSpawnerCall = os.clock()
        local ok, result = pcall(function()
            return CommF:InvokeServer("CakePrinceSpawner", true)
        end)
        if ok then
            setStatus("Stack Farm | Dough King summon request: " .. tostring(result or "sent; checking 500 Cake Island kills"))
        else
            setStatus("Stack Farm | Dough King summon request failed: " .. tostring(result))
        end
    end

    local cakeTarget = findNearestNamedEnemy(workspace:FindFirstChild("Enemies"), CAKE_ENEMY_NAMES, false)
    if cakeTarget then
        fightSpecialEnemy(cakeTarget, token, "Stack Farm | Dough King summon progress (Cake Island)", "StackDoughSummon")
        return
    end

    local root = getRoot()
    if root and (root.Position - CAKE_CAMP_CFRAME.Position).Magnitude > 18 then
        setStatus("Stack Farm | Dough King summon progress: travelling to Cake Island")
        moveFarmTo(CAKE_CAMP_CFRAME, token, "StackDoughSummon")
    else
        setStatus("Stack Farm | Dough King summon progress: waiting for Cake Island enemies / 500-kill requirement")
        task.wait(1)
    end
end

local function factoryFarmStep(token)
    if getSeaIndex() ~= 2 then
        setStatus("Stack Farm | Auto Factory requires Sea 2")
        task.wait(1)
        return
    end
    local core = findNearestNamedEnemy(workspace:FindFirstChild("Enemies"), { "Core" }, false)
    if core then
        fightSpecialEnemy(core, token, "Auto Factory | Core", "AutoFactory")
        return
    end
    local root = getRoot()
    if root and (root.Position - FACTORY_CORE_WAIT.Position).Magnitude > 22 then
        setStatus("Auto Factory | travelling to Factory Core")
        moveFarmTo(FACTORY_CORE_WAIT, token, "AutoFactory")
    else
        stopHover()
        setStatus("Auto Factory | waiting for Factory event / Core spawn")
        task.wait(1)
    end
end

local function pirateRaidFarmStep(token)
    if getSeaIndex() ~= 3 then
        setStatus("Stack Farm | Auto Pirate Raid requires Sea 3")
        task.wait(1)
        return
    end
    local root = getRoot()
    if not root then return end
    if (root.Position - CASTLE_RAID_CENTER).Magnitude > 500 then
        setStatus("Auto Pirate Raid | travelling to Castle on the Sea")
        moveFarmTo(CASTLE_RAID_WAIT, token, "AutoPirateRaid")
        return
    end

    local enemies = workspace:FindFirstChild("Enemies")
    local target, targetDistance
    if enemies then
        for _, model in ipairs(enemies:GetChildren()) do
            local humanoid = model:FindFirstChildOfClass("Humanoid")
            local targetRoot = model:FindFirstChild("HumanoidRootPart")
            if model:IsA("Model") and humanoid and humanoid.Health > 0 and targetRoot
                and CASTLE_RAID_MOBS[normalizeMobName(model.Name)]
                and (targetRoot.Position - CASTLE_RAID_CENTER).Magnitude <= 2200 then
                local distance = (targetRoot.Position - root.Position).Magnitude
                if not target or distance < targetDistance then
                    target, targetDistance = model, distance
                end
            end
        end
    end
    if target then
        fightSpecialEnemy(target, token, "Auto Pirate Raid | " .. target.Name, "AutoPirateRaid")
    else
        stopHover()
        setStatus("Auto Pirate Raid | waiting for Castle on the Sea raid wave")
        task.wait(0.7)
    end
end

--// Race V2 helpers
local FLOWER_PRIORITY = {
    { Name = "Flower 2", WorldName = "Flower2", Label = "Red Flower" },
    { Name = "Flower 1", WorldName = "Flower1", Label = "Blue Flower" },
    { Name = "Flower 3", WorldName = "Flower3", Label = "Yellow Flower" }
}

local function raceFlowerOwned(name)
    return hasInventoryItem(name)
end

local function tryRaceNightHop()
    if Hub.RaceHopPending or os.clock() - Hub.LastRaceHopAt < 18 then
        return
    end
    local url = tostring(Hub.Settings.RaceResumeUrl or "")
    if not url:match("^https?://") then
        setStatus("Upgrade Race | Blue Flower spawns only at night. Add the raw script URL in Race Upgrade > Resume URL to enable automatic night-server hopping.")
        task.wait(1.2)
        return
    end
    local queueFunction = queue_on_teleport
    if type(queueFunction) ~= "function" and syn and type(syn.queue_on_teleport) == "function" then
        queueFunction = syn.queue_on_teleport
    end
    if type(queueFunction) ~= "function" then
        setStatus("Upgrade Race | executor has no queue_on_teleport; cannot safely resume after hopping")
        task.wait(1.2)
        return
    end

    Hub.RaceHopPending = true
    Hub.LastRaceHopAt = os.clock()
    local bootstrap = string.format(
        "repeat task.wait() until game:IsLoaded() and game:GetService('Players').LocalPlayer; getgenv().MinhDZRaceResumeUrl=%q; getgenv().MinhDZRaceAutoResume=true; loadstring(game:HttpGet(%q))()",
        url, url
    )
    local queued, queueError = pcall(queueFunction, bootstrap)
    if not queued then
        Hub.RaceHopPending = false
        setStatus("Upgrade Race | failed to queue script resume: " .. tostring(queueError))
        task.wait(1)
        return
    end
    setStatus("Upgrade Race | day server detected; hopping and queuing race-upgrade resume")
    local teleportOk, teleportError = pcall(function()
        TeleportService:Teleport(game.PlaceId, LocalPlayer)
    end)
    if not teleportOk then
        Hub.RaceHopPending = false
        setStatus("Upgrade Race | server hop failed: " .. tostring(teleportError))
    end
end

local function getRaceName()
    local data = LocalPlayer:FindFirstChild("Data")
    local race = data and data:FindFirstChild("Race")
    return race and tostring(race.Value) or "Unknown"
end

local function getAroweNpc()
    return findWorkspaceNpcByNames({ "Arowe" })
end

local function moveToArowe(token)
    local npc, npcRoot = getAroweNpc()
    local target = npcRoot and (npcRoot.CFrame * CFrame.new(0, 0, 4)) or nil
    if not target then
        setStatus("Upgrade Race | Arowe NPC is not loaded in this server/sea")
        task.wait(1)
        return false
    end
    local root = getRoot()
    if root and (root.Position - target.Position).Magnitude > 9 then
        moveFarmTo(target, token, "RaceUpgrade")
        return false
    end
    return true
end

local function getRacePlayerTarget(wantedRace)
    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= LocalPlayer and player.Character and player.Character.Parent then
            local data = player:FindFirstChild("Data")
            local race = data and data:FindFirstChild("Race")
            local level = data and data:FindFirstChild("Level")
            local character = player.Character
            local humanoid = character:FindFirstChildOfClass("Humanoid")
            local root = character:FindFirstChild("HumanoidRootPart")
            local raceValue = race and tostring(race.Value) or ""
            local raceMatches = not wantedRace
                or raceValue == wantedRace
                or (wantedRace == "Angel" and (raceValue == "Skypiea" or raceValue == "Angel"))
            local levelOk = (tonumber(level and level.Value) or 0) >= 700
            if raceMatches and levelOk and humanoid and humanoid.Health > 0 and root then
                local safe = false
                local safeZones = workspace:FindFirstChild("_WorldOrigin")
                safeZones = safeZones and safeZones:FindFirstChild("SafeZones")
                if safeZones then
                    for _, zone in ipairs(safeZones:GetChildren()) do
                        if zone:IsA("BasePart")
                            and (zone.Position - root.Position).Magnitude <= 400
                            and humanoid.Health / math.max(1, humanoid.MaxHealth) >= 0.9 then
                            safe = true
                            break
                        end
                    end
                end
                if not safe and (not LocalPlayer.Team or not player.Team or player.Team ~= LocalPlayer.Team) then
                    return player
                end
            end
        end
    end
    return nil
end

local function enablePvpIfDisabled()
    local playerGui = LocalPlayer:FindFirstChild("PlayerGui")
    local main = playerGui and playerGui:FindFirstChild("Main")
    local bottom = main and main:FindFirstChild("BottomHUDList")
    local disabled = bottom and bottom:FindFirstChild("PvpDisabled")
    if disabled and disabled.Visible then
        pcall(function() CommF:InvokeServer("EnablePvp") end)
        task.wait(0.35)
    end
end

local function racePlayerHuntStep(token, wantedRace, label, requiredKills)
    local progress = Hub.RaceV3Progress
    progress.PvpCount = tonumber(progress.PvpCount) or 0
    if progress.PvpCount >= requiredKills then
        setStatus("Upgrade Race | " .. label .. " local kill target reached; checking Arowe")
        return true
    end

    local activeCharacter = progress.ActivePvpCharacter
    local activePlayer = progress.ActivePvpTarget
    if activeCharacter then
        local activeHumanoid = activeCharacter:FindFirstChildOfClass("Humanoid")
        if not activeCharacter.Parent or not activeHumanoid or activeHumanoid.Health <= 0 then
            progress.PvpCount = progress.PvpCount + 1
            progress.ActivePvpCharacter = nil
            progress.ActivePvpTarget = nil
            setStatus("Upgrade Race | " .. label .. " progress: " .. tostring(progress.PvpCount) .. "/" .. tostring(requiredKills))
            return false
        end
        enablePvpIfDisabled()
        fightSpecialEnemy(activeCharacter, token, "Upgrade Race | " .. label .. " target: " .. tostring(activePlayer and activePlayer.Name or activeCharacter.Name), "RaceUpgrade")
        return false
    end

    local target = getRacePlayerTarget(wantedRace)
    if not target then
        setStatus("Upgrade Race | " .. label .. " waiting for an eligible level 700+ player in this server")
        task.wait(1)
        return false
    end
    local character = target.Character
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    local root = character and character:FindFirstChild("HumanoidRootPart")
    if not humanoid or humanoid.Health <= 0 or not root then return false end

    progress.ActivePvpTarget = target
    progress.ActivePvpCharacter = character
    enablePvpIfDisabled()
    fightSpecialEnemy(character, token, "Upgrade Race | " .. label .. " target: " .. target.Name, "RaceUpgrade")
    return false
end

local function collectRaceChestStep(token)
    local progress = Hub.RaceV3Progress
    progress.ChestSeen = progress.ChestSeen or setmetatable({}, { __mode = "k" })
    local pending = progress.ChestPending
    if pending then
        local gone = not pending.Part or not pending.Part:IsDescendantOf(workspace)
            or not pending.Instance or not pending.Instance:IsDescendantOf(workspace)
        local disabled = pending.Instance and pending.Instance:GetAttribute("IsDisabled") == true
            or pending.Part and pending.Part:GetAttribute("IsDisabled") == true
        if gone or disabled then
            if not progress.ChestSeen[pending.Instance] then
                progress.ChestSeen[pending.Instance] = true
                progress.ChestCount = (tonumber(progress.ChestCount) or 0) + 1
            end
            progress.ChestPending = nil
        else
            task.wait(0.2)
            return
        end
    end

    if (tonumber(progress.ChestCount) or 0) >= 30 then
        setStatus("Upgrade Race | Rabbit chest target reached: 30/30")
        return
    end
    local chest, distance, chestInstance = findNearestChest()
    if chest and chestInstance then
        local root = getRoot()
        if distance and distance > 7 then
            setStatus(string.format("Upgrade Race | Rabbit chest collection: %d/30", progress.ChestCount or 0))
            moveTo(CFrame.new(chest.Position + Vector3.new(0, 2.5, 0)), token, "RaceUpgrade")
        else
            progress.ChestPending = { Part = chest, Instance = chestInstance }
            task.wait(0.25)
        end
        return
    end

    local route = CHEST_ISLANDS_BY_SEA[getSeaIndex()] or CHEST_ISLANDS_BY_SEA[2]
    local root = getRoot()
    if route and #route > 0 and root then
        local best, bestDistance
        for _, checkpoint in ipairs(route) do
            local d = (checkpoint.CFrame.Position - root.Position).Magnitude
            if not best or d < bestDistance then best, bestDistance = checkpoint, d end
        end
        if best and bestDistance > 20 then
            setStatus("Upgrade Race | Rabbit collecting: searching " .. best.Name)
            moveTo(best.CFrame, token, "RaceUpgrade")
        else
            setStatus("Upgrade Race | Rabbit collecting: waiting for chest spawn")
            task.wait(1)
        end
    else
        setStatus("Upgrade Race | Rabbit collecting: no chest route available")
        task.wait(1)
    end
end

local function raceSeaBeastStep(token)
    local progress = Hub.RaceV3Progress
    if progress.SharkDone then
        setStatus("Upgrade Race | Shark V3 Sea Beast defeated; checking Arowe")
        moveToArowe(token)
        return
    end

    local seaBeasts = workspace:FindFirstChild("SeaBeasts")
    local seaBeast
    if seaBeasts then
        for _, model in ipairs(seaBeasts:GetChildren()) do
            if model.Name == "SeaBeast1" then
                local health = model:FindFirstChild("Health")
                local root = model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart
                if health and root and tonumber(health.Value) and tonumber(health.Value) > 0 then
                    seaBeast = model
                    progress.ActiveSeaBeast = { Model = model, Health = health }
                    break
                end
            end
        end
    end

    if not seaBeast then
        local active = progress.ActiveSeaBeast
        local previousHealth = active and active.Health
        if previousHealth and tonumber(previousHealth.Value) and tonumber(previousHealth.Value) <= 0 then
            progress.SharkDone = true
            progress.ActiveSeaBeast = nil
            setStatus("Upgrade Race | Shark V3 Sea Beast defeated; checking Arowe")
            moveToArowe(token)
            return
        end
        progress.ActiveSeaBeast = nil
        setStatus("Upgrade Race | Shark V3 waiting for a natural Sea Beast")
        task.wait(1)
        return
    end

    local health = seaBeast:FindFirstChild("Health")
    local targetRoot = seaBeast:FindFirstChild("HumanoidRootPart") or seaBeast.PrimaryPart
    local root = getRoot()
    if not health or not targetRoot or not root then return end
    if tonumber(health.Value) and tonumber(health.Value) <= 0 then
        progress.SharkDone = true
        progress.ActiveSeaBeast = nil
        moveToArowe(token)
        return
    end
    local targetPosition = targetRoot.Position + Vector3.new(0, 12, 0)
    if (root.Position - targetPosition).Magnitude > 75 then
        setStatus("Upgrade Race | Shark V3 approaching Sea Beast")
        moveFarmTo(CFrame.new(targetPosition), token, "RaceUpgrade")
        return
    end

    local selectedTool = equipSelectedWeapon()
    if not selectedTool then
        setStatus("Upgrade Race | Shark V3 needs an equipped weapon category")
        task.wait(0.8)
        return
    end
    if Hub.Settings.WeaponCategory == "Blox Fruit" then
        if os.clock() - LastFruitSkillAt >= math.max(0.8, Hub.Settings.AttackInterval) then
            LastFruitSkillAt = os.clock()
            pressFruitSkill()
        end
    elseif Hub.Settings.WeaponCategory == "Gun" then
        pcall(function() selectedTool:Activate() end)
    else
        local hitPart = seaBeast:FindFirstChild("Head") or targetRoot
        if os.clock() - LastAttackAt >= Hub.Settings.AttackInterval then
            LastAttackAt = os.clock()
            pcall(function()
                RegisterAttack:FireServer(0.16, 1)
                local global = getGlobalModule()
                local hits = { { seaBeast, targetRoot } }
                if global and type(global.SendHitsToServer) == "function" then
                    global.SendHitsToServer(hitPart, hits)
                else
                    RegisterHit:FireServer(hitPart, hits)
                end
            end)
        end
    end
    setStatus("Upgrade Race | Shark V3 attacking Sea Beast")
end

local function raceCyborgFruitStep(token)
    local fruitTool
    for _, container in ipairs(getInventoryContainers()) do
        if container then
            for _, tool in ipairs(container:GetChildren()) do
                if tool:IsA("Tool") and Hub.GetFruitToolId(tool) then
                    fruitTool = tool
                    break
                end
            end
        end
        if fruitTool then break end
    end
    if not fruitTool then
        setStatus("Upgrade Race | Cyborg V3 needs a physical Blox Fruit in Backpack/Character")
        task.wait(1)
        return
    end
    if not moveToArowe(token) then return end
    local humanoid = getHumanoid()
    if humanoid and fruitTool.Parent ~= getCharacter() then
        pcall(function() humanoid:EquipTool(fruitTool) end)
    end
    local ok, result = pcall(function()
        return CommF:InvokeServer("Wenlocktoad", "1")
    end)
    setStatus("Upgrade Race | Cyborg V3 showing " .. fruitTool.Name .. " to Arowe | " .. tostring(ok and result or result))
    task.wait(1)
end

local function raceV2Step(token)
    if getSeaIndex() ~= 2 then
        setStatus("Upgrade Race | travelling to Second Sea for Alchemist flowers")
        pcall(function() CommF:InvokeServer("TravelDressrosa") end)
        task.wait(2)
        return
    end

    local ok, state = pcall(function()
        return CommF:InvokeServer("Alchemist", "1")
    end)
    if not ok then
        setStatus("Upgrade Race | Alchemist status check failed: " .. tostring(state))
        task.wait(1)
        return
    end
    if state == -2 then
        setStatus("Upgrade Race | Race V2 complete; moving to Arowe V3 tasks")
        return true
    elseif state == 0 then
        local startOk, result = pcall(function()
            return CommF:InvokeServer("Alchemist", "2")
        end)
        setStatus("Upgrade Race | starting Alchemist flower quest: " .. tostring(startOk and result or result))
        task.wait(1)
        return
    elseif state == 1 then
        for _, flower in ipairs(FLOWER_PRIORITY) do
            if not raceFlowerOwned(flower.Name) then
                if flower.Name == "Flower 1" and Lighting.ClockTime >= 6 and Lighting.ClockTime < 18 then
                    tryRaceNightHop()
                    return
                end
                if flower.Name == "Flower 3" then
                    setStatus("Upgrade Race | farming Swan Pirates for Yellow Flower")
                    targetFarmStep(token, "RaceUpgrade", { "Swan Pirate" }, "Upgrade Race | Yellow Flower", false, true)
                    return
                end
                local flowerObject = workspace:FindFirstChild(flower.WorldName, true)
                local frame = getObjectCFrame(flowerObject)
                if frame then
                    local root = getRoot()
                    if root and (root.Position - frame.Position).Magnitude > 7 then
                        setStatus("Upgrade Race | collecting " .. flower.Label)
                        moveFarmTo(frame, token, "RaceUpgrade")
                    else
                        task.wait(0.35)
                    end
                else
                    setStatus("Upgrade Race | " .. flower.Label .. " not spawned/streamed yet")
                    task.wait(1)
                end
                return
            end
        end

        local root = getRoot()
        if root and (root.Position - ALCHEMIST_POSITION.Position).Magnitude > 8 then
            setStatus("Upgrade Race | all flowers collected; returning to Alchemist")
            moveFarmTo(ALCHEMIST_POSITION, token, "RaceUpgrade")
        else
            local claimOk, result = pcall(function()
                return CommF:InvokeServer("Alchemist", "3")
            end)
            setStatus("Upgrade Race | Alchemist V2 hand-in: " .. tostring(claimOk and result or result))
            task.wait(1)
        end
        return
    elseif state == 2 then
        local root = getRoot()
        if root and (root.Position - ALCHEMIST_POSITION.Position).Magnitude > 8 then
            setStatus("Upgrade Race | returning to Alchemist to claim V2")
            moveFarmTo(ALCHEMIST_POSITION, token, "RaceUpgrade")
        else
            local claimOk, result = pcall(function()
                return CommF:InvokeServer("Alchemist", "3")
            end)
            setStatus("Upgrade Race | Alchemist V2 claim: " .. tostring(claimOk and result or result))
            task.wait(1)
        end
        return
    else
        setStatus("Upgrade Race | Alchemist response: " .. tostring(state) .. " | check Colosseum quest and 500,000 Beli")
        task.wait(1.5)
    end
end

local function raceV3Step(token)
    local stateOk, state = pcall(function()
        return CommF:InvokeServer("Wenlocktoad", "1")
    end)
    if not stateOk then
        setStatus("Upgrade Race | Arowe status check failed: " .. tostring(state))
        task.wait(1)
        return
    end
    if state == -2 then
        setStatus("Upgrade Race | V3 complete for " .. getRaceName())
        Hub.RaceStatusText = "V3 complete"
        stopHover()
        task.wait(2)
        return true
    elseif state == 0 then
        local startOk, result = pcall(function()
            return CommF:InvokeServer("Wenlocktoad", "2")
        end)
        setStatus("Upgrade Race | starting Arowe V3 quest: " .. tostring(startOk and result or result))
        task.wait(1)
        return
    elseif state == 2 then
        if moveToArowe(token) then
            local claimOk, result = pcall(function()
                return CommF:InvokeServer("Wenlocktoad", "3")
            end)
            setStatus("Upgrade Race | Arowe V3 completion request: " .. tostring(claimOk and result or result))
            task.wait(1)
        end
        return
    elseif state == -1 then
        setStatus("Upgrade Race | need 2,000,000 Beli for Arowe V3")
        task.wait(1.5)
        return
    end

    local race = getRaceName()
    if race == "Human" then
        local bosses = { "Diamond", "Jeremy", "Orbitus" }
        Hub.RaceV3Progress.Human = Hub.RaceV3Progress.Human or {}
        for _, name in ipairs(bosses) do
            if not Hub.RaceV3Progress.Human[name] then
                local target = findNearestNamedEnemy(workspace:FindFirstChild("Enemies"), { name }, true)
                if target then
                    local humanoid = target:FindFirstChildOfClass("Humanoid")
                    fightSpecialEnemy(target, token, "Upgrade Race | Human V3: " .. name, "RaceUpgrade")
                    if humanoid and humanoid.Health <= 0 then
                        Hub.RaceV3Progress.Human[name] = true
                    end
                else
                    targetFarmStep(token, "RaceUpgrade", { name }, "Upgrade Race | Human V3: " .. name, true, true)
                end
                return
            end
        end
        setStatus("Upgrade Race | Human V3 targets locally completed; checking Arowe")
        moveToArowe(token)
    elseif race == "Ghoul" then
        local completed = racePlayerHuntStep(token, nil, "Ghoul V3 player kills", 5)
        if completed then moveToArowe(token) end
    elseif race == "Angel" or race == "Skypiea" then
        local completed = racePlayerHuntStep(token, "Angel", "Angel V3 same-race kill", 1)
        if completed then moveToArowe(token) end
    elseif race == "Shark" or race == "Fishman" then
        raceSeaBeastStep(token)
    elseif race == "Cyborg" then
        raceCyborgFruitStep(token)
    elseif race == "Rabbit" or race == "Mink" then
        collectRaceChestStep(token)
    else
        setStatus("Upgrade Race | unsupported/unknown race: " .. tostring(race) .. " (Dragon is intentionally excluded)")
        task.wait(1.5)
    end
end

local function raceUpgradeStep(token)
    if not isFeatureActive("RaceUpgrade", token) then return end
    local race = getRaceName()
    if race == "Draco" or race == "Dragon" then
        setStatus("Upgrade Race | Dragon/Draco is reserved for a later update")
        task.wait(2)
        return
    end

    -- raceV2Step owns the Alchemist state request; avoid probing the same
    -- RemoteFunction twice on every worker cycle.
    local v2Complete = raceV2Step(token)
    if v2Complete then
        Hub.RaceStatusText = "V2 complete / V3 in progress"
        raceV3Step(token)
    else
        Hub.RaceStatusText = "V2 in progress"
    end
end

local function getBeliAmount()
    local data = LocalPlayer:FindFirstChild("Data")
    local beli = data and data:FindFirstChild("Beli")
    return beli and tonumber(beli.Value) or 0
end

local OwnedWeaponInventoryCache = { At = -math.huge, Names = {} }
local function getOwnedInventoryNames()
    local owned = {}
    for _, container in ipairs(getInventoryContainers()) do
        if container then
            for _, item in ipairs(container:GetChildren()) do
                if item:IsA("Tool") then owned[item.Name] = true end
            end
        end
    end
    if os.clock() - OwnedWeaponInventoryCache.At >= 8 then
        local ok, inventory = pcall(function()
            return CommF:InvokeServer("getInventory")
        end)
        local snapshot = {}
        if ok and type(inventory) == "table" then
            for _, item in pairs(inventory) do
                if type(item) == "table" and type(item.Name) == "string" then
                    snapshot[item.Name] = true
                end
            end
        end
        OwnedWeaponInventoryCache.Names = snapshot
        OwnedWeaponInventoryCache.At = os.clock()
    end
    for name in pairs(OwnedWeaponInventoryCache.Names) do
        owned[name] = true
    end
    return owned
end

local BELI_WEAPONS = {
    { Name = "Cutlass", Item = "Cutlass", Price = 1000, Category = "Sword" },
    { Name = "Katana", Item = "Katana", Price = 1000, Category = "Sword" },
    { Name = "Dual Katana", Item = "Duel Katana", Price = 12000, Category = "Sword" },
    { Name = "Iron Mace", Item = "Iron Mace", Price = 25000, Category = "Sword" },
    { Name = "Triple Katana", Item = "Triple Katana", Price = 60000, Category = "Sword" },
    { Name = "Pipe", Item = "Pipe", Price = 100000, Category = "Sword" },
    { Name = "Dual-Headed Blade", Item = "Dual-Headed Blade", Price = 400000, Category = "Sword" },
    { Name = "Bisento", Item = "Bisento", Price = 1000000, Category = "Sword" },
    -- These modern names map to the three server-side Legendary Sword Dealer slots.
    { Name = "Shizu", Price = 2000000, Category = "Sword", Remote = "LegendarySwordDealer", Args = { "1" } },
    { Name = "Oroshi", Price = 2000000, Category = "Sword", Remote = "LegendarySwordDealer", Args = { "2" } },
    { Name = "Saishi", Price = 2000000, Category = "Sword", Remote = "LegendarySwordDealer", Args = { "3" } },
    { Name = "True Triple Katana", Price = 2000000, Category = "Sword", Remote = "MysteriousMan", Args = { "2" } },
    { Name = "Slingshot", Item = "Slingshot", Price = 5000, Category = "Gun" },
    { Name = "Musket", Item = "Musket", Price = 8000, Category = "Gun" },
    { Name = "Flintlock", Item = "Flintlock", Price = 10500, Category = "Gun" },
    { Name = "Refined Slingshot", Item = "Refined Slingshot", Price = 30000, Category = "Gun" },
    { Name = "Dual Flintlock", Item = "Dual Flintlock", Price = 65000, Category = "Gun" },
    { Name = "Cannon", Item = "Cannon", Price = 100000, Category = "Gun" }
}

local MELEE_STYLES = {
    ["Dark Step"] = { Remote = "BuyBlackLeg", Teacher = { "Dark Step Teacher", "Black Leg Teacher" }, Price = 150000 },
    ["Water Kung Fu"] = { Remote = "BuyFishmanKarate", Teacher = { "Water Kung-fu Teacher", "Water Kung Fu Teacher" }, Price = 750000 },
    ["Electric"] = { Remote = "BuyElectro", Teacher = { "Mad Scientist" }, Price = 500000 },
    ["Dragon Breath"] = { Remote = "DragonClaw", Teacher = { "Sabi" }, Fragments = 1500, Special = "DragonClaw" },
    ["Superhuman"] = { Remote = "BuySuperhuman", Teacher = { "Martial Arts Master" }, Price = 3000000 },
    ["Death Step"] = { Remote = "BuyDeathStep", Teacher = { "Phoeyu, the Reformed" }, Price = 2500000 },
    ["Sharkman Karate"] = { Remote = "BuySharkmanKarate", Teacher = { "Sharkman Teacher" }, Price = 2500000 },
    ["Electric Claw"] = { Remote = "BuyElectricClaw", Teacher = { "Previous Hero" }, Price = 3000000 },
    ["Dragon Talon"] = { Remote = "BuyDragonTalon", Teacher = { "Uzoth" }, Price = 3000000 },
    ["Godhuman"] = { Remote = "BuyGodhuman", Teacher = { "Ancient Monk" }, Price = 5000000, Fragments = 5000 },
    ["Sanguine Art"] = { Remote = "BuySanguineArt", Teacher = { "Shafi", "Sanguine Teacher" }, Price = 5000000, Fragments = 5000 }
}

local function findMeleeTeacher(teacherNames)
    local wanted = {}
    for _, name in ipairs(teacherNames or {}) do
        wanted[Hub.NormalizeShopName(name)] = true
    end
    for _, instance in ipairs(workspace:GetDescendants()) do
        if instance:IsA("Model") and wanted[Hub.NormalizeShopName(instance.Name)] then
            local humanoid = instance:FindFirstChildOfClass("Humanoid")
            local root = instance:FindFirstChild("HumanoidRootPart") or instance.PrimaryPart
            if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
                return instance, root
            end
        end
    end
    return nil, nil
end

local function meleePurchaseStep(token)
    if Hub.MeleePurchaseBusy then return end
    Hub.MeleePurchaseBusy = true
    local selection = Hub.Settings.SelectedMeleeStyle
    local entry = MELEE_STYLES[selection]
    if not entry then
        setStatus("Shop | invalid melee selection: " .. tostring(selection))
        Hub.MeleePurchaseBusy = false
        stopFeature("MeleePurchase")
        return
    end
    if hasInventoryItem(selection) then
        setStatus("Shop | already own " .. selection .. "; purchase skipped")
        notify("Auto Buy Melee", "You already own " .. selection .. ".", 5)
        Hub.MeleePurchaseBusy = false
        stopFeature("MeleePurchase")
        return
    end
    local teacher, teacherRoot = findMeleeTeacher(entry.Teacher)
    if not teacher or not teacherRoot then
        setStatus("Shop | " .. selection .. " teacher/menu is not loaded in this server. Purchase was not requested.")
        notify("Auto Buy Melee", selection .. " teacher is unavailable in this server/sea; no purchase remote was sent.", 6)
        Hub.MeleePurchaseBusy = false
        stopFeature("MeleePurchase")
        return
    end
    local root = getRoot()
    if not root then
        Hub.MeleePurchaseBusy = false
        return
    end
    local distance = (root.Position - teacherRoot.Position).Magnitude
    if distance > 10 then
        setStatus("Shop | travelling to " .. selection .. " teacher")
        Hub.MeleePurchaseBusy = false
        moveTo(teacherRoot.CFrame * CFrame.new(0, 3, 3), token, "MeleePurchase")
        return
    end

    if entry.Price and getBeliAmount() < entry.Price then
        setStatus(string.format("Shop | %s needs %d Beli; current balance is %d. No purchase request sent.", selection, entry.Price, getBeliAmount()))
        notify("Auto Buy Melee", selection .. " skipped: not enough Beli.", 5)
        Hub.MeleePurchaseBusy = false
        stopFeature("MeleePurchase")
        return
    end

    local remoteOk, response
    if entry.Special == "DragonClaw" then
        remoteOk, response = pcall(function()
            return CommF:InvokeServer("BlackbeardReward", "DragonClaw", "2")
        end)
    else
        remoteOk, response = pcall(function()
            return CommF:InvokeServer(entry.Remote)
        end)
    end
    setStatus("Shop | " .. selection .. " purchase response: " .. tostring(remoteOk and response or response))
    notify("Auto Buy Melee", selection .. " request sent to the game's purchase handler. Requirements and ownership are validated by the game server.", 6)
    Hub.MeleePurchaseBusy = false
    stopFeature("MeleePurchase")
end

local function autoBuyBeliWeaponStep(token)
    local index = Hub.BeliBuyIndex or 1
    if index > #BELI_WEAPONS then
        stopFeature("AutoBuyAllBeliWeapons")
        Hub.BeliBuyIndex = 1
        notify("Auto Buy Beli Weapons", "Completed the Beli weapon purchase pass. Unsupported vendors/requirements are reported by the game server.", 7)
        return
    end
    local entry = BELI_WEAPONS[index]
    local owned = getOwnedInventoryNames()
    if owned[entry.Name] or (entry.Item and owned[entry.Item]) then
        Hub.BeliBuyIndex = index + 1
        setStatus("Shop | already owned: " .. entry.Name)
        task.wait(0.25)
        return
    end
    local beli = getBeliAmount()
    if beli < entry.Price then
        Hub.BeliBuyIndex = index + 1
        setStatus(string.format("Shop | skipped %s: need %d Beli, have %d", entry.Name, entry.Price, beli))
        task.wait(0.3)
        return
    end

    local ok, result = pcall(function()
        if entry.Remote then
            return CommF:InvokeServer(entry.Remote, unpack(entry.Args or {}))
        end
        return CommF:InvokeServer("BuyItem", entry.Item)
    end)
    Hub.BeliBuyAttempts = (Hub.BeliBuyAttempts or 0) + 1
    Hub.BeliBuyIndex = index + 1
    setStatus("Shop | " .. entry.Name .. " (" .. entry.Category .. ") purchase response: " .. tostring(ok and result or result))
    task.wait(0.55)
end

--// Shop tab: a safe vendor navigator that retains the official purchase flow.
Tabs.Shop:AddParagraph({
    Title = "Shop Navigator",
    Content = "Choose a vendor in the current server. The hub travels to the NPC and sends its normal ProximityPrompt key only when already inside activation range; confirm the official shop dialogue to purchase. It does not bypass distance, currency, level or item requirements."
})


--// Redeem Codes: use the game's own Redeem RemoteFunction with public promo codes.
-- Codes are attempted serially with a small delay. The game server decides whether
-- each code is valid, expired, or already redeemed for this account.
Hub.BLOX_FRUITS_REDEEM_CODES = {
    "SUB2GAMERROBOT_EXP1",
    "Sub2CaptainMaui",
    "Sub2Fer999",
    "Enyu_is_Pro",
    "Magicbus",
    "JCWK",
    "Starcodeheo",
    "Bluxxy",
    "kittgaming",
    "Axiore",
    "Sub2Daigrock",
    "Sub2NoobMaster123",
    "Sub2OfficialNoobie",
    "StrawHatMaine",
    "TheGreatAce",
    "TantaiGaming",
    "EASTEREXP",
    "KITT_RESET",
    "SUB2GAMERROBOT_RESET1",
    "Sub2UncleKizaru",
    "Bignews",
    "Fudd10",
    "fudd10_v2",
    "Chandler"
}

Tabs.Shop:AddParagraph({
    Title = "Redeem Codes",
    Content = "Redeem All sends the currently listed public codes through the game's Redeem remote, one at a time. Already-used or expired codes are decided by the server and cannot grant rewards again."
})

Tabs.Shop:AddButton({
    Title = "Redeem All Codes",
    Description = "Try the 24 codes from the supplied KaitunBF reference, one at a time.",
    Callback = function()
        if Hub.RedeemRunning then
            notify("Redeem Codes", "A code redemption batch is already running.", 4)
            return
        end
        if Hub.Unloading then
            return
        end

        Hub.RedeemRunning = true
        notify("Redeem Codes", "Starting code batch: " .. tostring(#Hub.BLOX_FRUITS_REDEEM_CODES) .. " codes.", 4)

        task.spawn(function()
            local completedCalls = 0
            local failedCalls = 0
            local redeemRemote

            local batchOk, batchError = pcall(function()
                redeemRemote = RemotesFolder:FindFirstChild("Redeem")
                    or RemotesFolder:WaitForChild("Redeem", 8)

                if not redeemRemote then
                    error("ReplicatedStorage.Remotes.Redeem was not found")
                end
                if not redeemRemote:IsA("RemoteFunction") then
                    error("The Redeem object is not a RemoteFunction")
                end

                for index, code in ipairs(Hub.BLOX_FRUITS_REDEEM_CODES) do
                    if Hub.Unloading then
                        break
                    end

                    local callOk, response = pcall(function()
                        return redeemRemote:InvokeServer(code)
                    end)

                    if callOk then
                        completedCalls = completedCalls + 1
                        local responseText = tostring(response)
                        if response == nil then
                            responseText = "nil (server did not return a message)"
                        end
                        if #responseText > 140 then
                            responseText = responseText:sub(1, 137) .. "..."
                        end
                        print(string.format("[MinhDZ Hub] Redeem %d/%d | %s | %s",
                            index, #Hub.BLOX_FRUITS_REDEEM_CODES, code, responseText))
                    else
                        failedCalls = failedCalls + 1
                        warn(string.format("[MinhDZ Hub] Redeem failed | %s | %s", code, tostring(response)))
                    end

                    -- Keep requests sequential and give the server time to respond.
                    task.wait(0.25)
                end
            end)

            Hub.RedeemRunning = false

            if not batchOk then
                warn("[MinhDZ Hub] Redeem batch error: " .. tostring(batchError))
                notify("Redeem Codes", "Stopped: " .. tostring(batchError), 6)
                return
            end

            notify("Redeem Codes",
                string.format("Finished: %d requests completed, %d request errors. Check the game response/console for each code.",
                    completedCalls, failedCalls), 7)
        end)
    end
})

Tabs.Shop:AddDropdown("ShopVendor", {
    Title = "Select Shop",
    Description = "Fighting-style teachers and shop NPCs currently loaded in this sea/server.",
    Values = Hub.ShopVendorOptions,
    Default = Hub.Settings.ShopVendor,
    Callback = function(value)
        if Hub.ShopVendorAliases[value] then
            Hub.Settings.ShopVendor = value
            setStatus("Shop target selected: " .. value)
        end
    end
})

Tabs.Shop:AddButton({
    Title = "Go to Selected Shop",
    Description = "Find the selected vendor in the current server and travel to its NPC.",
    Callback = function()
        if Hub.Features.ShopTravel.Enabled then
            stopFeature("ShopTravel")
        end
        Hub.StartFeature("ShopTravel", Hub.ShopTravelStep)
    end
})

Tabs.Shop:AddButton({
    Title = "Go to Blox Fruit Dealer",
    Description = "Travel to the regular Blox Fruit Dealer and try its normal in-range prompt to open the fruit shop.",
    Callback = function()
        Hub.Settings.ShopVendor = "Blox Fruit Dealer"
        if Hub.Features.ShopTravel.Enabled then
            stopFeature("ShopTravel")
        end
        Hub.StartFeature("ShopTravel", Hub.ShopTravelStep)
    end
})

Tabs.Shop:AddSection("Auto Buy Melee")
Tabs.Shop:AddDropdown("SelectedMeleeStyle", {
    Title = "Select Melee / Fighting Style",
    Description = "Choose one style. The hub finds its teacher in the current server, travels into range, then sends the game's normal purchase request.",
    Values = {
        "Dark Step", "Water Kung Fu", "Electric", "Dragon Breath",
        "Superhuman", "Death Step", "Sharkman Karate", "Electric Claw",
        "Dragon Talon", "Godhuman", "Sanguine Art"
    },
    Default = Hub.Settings.SelectedMeleeStyle,
    Callback = function(value)
        if MELEE_STYLES[value] then
            Hub.Settings.SelectedMeleeStyle = value
            setStatus("Shop | selected melee: " .. value)
        end
    end
})
Tabs.Shop:AddButton({
    Title = "Buy Selected Melee",
    Description = "Click once to travel to the matching teacher and request the selected fighting style. If the teacher/menu is not loaded, no purchase remote is sent.",
    Callback = function()
        if Hub.Features.MeleePurchase.Enabled then
            notify("Auto Buy Melee", "A purchase request is already running.", 4)
            return
        end
        Hub.MeleePurchaseBusy = false
        Hub.StartFeature("MeleePurchase", meleePurchaseStep)
    end
})
Tabs.Shop:AddSection("Beli Weapons")
Tabs.Shop:AddParagraph({
    Title = "Auto Buy All Beli Weapons",
    Content = "Buys supported Beli swords and guns sequentially. Standard vendor items use BuyItem; Oroshi/Saishi/Shizu use LegendarySwordDealer and True Triple Katana uses MysteriousMan. Already-owned or unaffordable items are skipped; the server validates extra requirements."
})
Tabs.Shop:AddToggle("AutoBuyAllBeliWeapons", {
    Title = "Auto Buy All Beli Weapons",
    Description = "Attempt each supported Beli sword/gun once. The game server validates the item, shop availability and ownership.",
    Default = false,
    Callback = function(value)
        Hub.BeliBuyIndex = 1
        Hub.BeliBuyAttempts = 0
        Hub.SetFeature("AutoBuyAllBeliWeapons", value, autoBuyBeliWeaponStep)
    end
})

--// Stack Farm tab
Tabs.StackFarm:AddParagraph({
    Title = "Stack Farm",
    Content = "Summon and boss-farm controls are separate. For Darkbeard, rip_indra and Dough King, enable both matching toggles when you want the hub to summon and then fight the boss. Factory is Sea 2; Pirate Raid is Sea 3."
})
Tabs.StackFarm:AddSection("Darkbeard | Sea 2")
Tabs.StackFarm:AddToggle("StackDarkbeardSummon", {
    Title = "Auto Summon Darkbeard",
    Description = "When Fist of Darkness is in your inventory, travel to Dark Arena and touch the altar. The Fist is consumed by the game.",
    Default = false,
    Callback = function(value)
        Hub.SetFeature("StackDarkbeardSummon", value, darkbeardSummonStep)
    end
})
Tabs.StackFarm:AddToggle("StackDarkbeardFarm", {
    Title = "Auto Farm Darkbeard",
    Description = "Attack Darkbeard when he is already spawned. Does not summon or consume a Fist.",
    Default = false,
    Callback = function(value)
        Hub.SetFeature("StackDarkbeardFarm", value, function(token)
            bossOnlyFarmStep(token, "StackDarkbeardFarm", { "Darkbeard" }, "Auto Farm Darkbeard", DARKBEARD_ALTAR_FALLBACK, "StackDarkbeardSummon")
        end)
    end
})

Tabs.StackFarm:AddSection("rip_indra | Sea 3")
Tabs.StackFarm:AddToggle("StackIndraSummon", {
    Title = "Auto Summon rip_indra",
    Description = "Requires God's Chalice and the three legendary Aura colors: Snow White, Pure Red and Winter Sky. Activates the Castle on the Sea pads, then offers the Chalice.",
    Default = false,
    Callback = function(value)
        Hub.SetFeature("StackIndraSummon", value, indraSummonStep)
    end
})
Tabs.StackFarm:AddToggle("StackIndraFarm", {
    Title = "Auto Farm rip_indra",
    Description = "Attack rip_indra True Form when already spawned. Does not automatically summon.",
    Default = false,
    Callback = function(value)
        Hub.SetFeature("StackIndraFarm", value, function(token)
            bossOnlyFarmStep(token, "StackIndraFarm", { "rip_indra True Form", "rip_indra" }, "Auto Farm rip_indra", INDRA_BOSS_WAIT, "StackIndraSummon")
        end)
    end
})

Tabs.StackFarm:AddSection("Dough King | Sea 3")
Tabs.StackFarm:AddToggle("StackDoughSummon", {
    Title = "Auto Summon Dough King",
    Description = "Requires Sweet Chalice. Sends the Dough King summon request and farms Cake Island enemies until the server accepts the 500-kill prerequisite.",
    Default = false,
    Callback = function(value)
        Hub.SetFeature("StackDoughSummon", value, doughSummonStep)
    end
})
Tabs.StackFarm:AddToggle("StackDoughFarm", {
    Title = "Auto Farm Dough King",
    Description = "Attack Dough King when spawned. Does not automatically obtain God's Chalice, Conjured Cocoa or Sweet Chalice.",
    Default = false,
    Callback = function(value)
        Hub.SetFeature("StackDoughFarm", value, function(token)
            bossOnlyFarmStep(token, "StackDoughFarm", { "Dough King" }, "Auto Farm Dough King", DOUGH_BOSS_WAIT, "StackDoughSummon")
        end)
    end
})

Tabs.StackFarm:AddSection("Events")
Tabs.StackFarm:AddToggle("AutoFactory", {
    Title = "Auto Factory",
    Description = "Sea 2: travel to Factory, wait for Core and attack it when the event starts.",
    Default = false,
    Callback = function(value)
        Hub.SetFeature("AutoFactory", value, factoryFarmStep)
    end
})
Tabs.StackFarm:AddToggle("AutoPirateRaid", {
    Title = "Auto Pirate Raid",
    Description = "Sea 3: travel to Castle on the Sea, detect raid waves and attack the spawned Castle raid pirates.",
    Default = false,
    Callback = function(value)
        Hub.SetFeature("AutoPirateRaid", value, pirateRaidFarmStep)
    end
})

--// Upgrade Race tab
Hub.RaceStatusParagraph = Tabs.RaceUpgrade:AddParagraph({
    Title = "Automation Status",
    Content = "Off"
})
Tabs.RaceUpgrade:AddParagraph({
    Title = "Race V2 → V3",
    Content = "One toggle handles Alchemist V2 flowers, then Arowe V3 for Human, Ghoul, Shark, Angel, Cyborg and Rabbit. Dragon/Draco is intentionally not included. Flowers are lost on death or server leave, so complete the three flowers in one server."
})
Tabs.RaceUpgrade:AddParagraph({
    Title = "V3 task mapping",
    Content = "Human: Diamond, Jeremy, Orbitus. Ghoul: 5 player kills. Shark: 1 Sea Beast. Angel: 1 Angel/Skypiea player kill. Cyborg: show/equip a physical Fruit at Arowe. Rabbit: collect 30 chests."
})
Tabs.RaceUpgrade:AddTextBox("RaceResumeUrl", {
    Title = "Raw Script URL (for auto night-server hop resume)",
    Description = "Optional. Enter a direct raw .lua URL; auto-resume after daytime server hops also requires executor queue_on_teleport support.",
    Default = Hub.Settings.RaceResumeUrl,
    Placeholder = "https://raw.githubusercontent.com/username/repo/main/MinhDZ_Hub.lua",
    Callback = function(value)
        local url = tostring(value or ""):gsub("^%s+", ""):gsub("%s+$", "")
        if url == "" or url:match("^https?://") then
            Hub.Settings.RaceResumeUrl = url
            ENV.MinhDZRaceResumeUrl = url
            setStatus("Upgrade Race | resume URL saved for this session")
        else
            notify("Upgrade Race", "URL must start with http:// or https://", 5)
        end
    end
})
Tabs.RaceUpgrade:AddToggle("AutoUpgradeRaceV2V3", {
    Title = "Auto Upgrade Race V2/V3",
    Description = "Collects Red → Blue → Yellow flowers, submits V2, then handles the selected race's Arowe V3 task. Dragon/Draco is skipped.",
    Default = raceResumeRequested,
    Callback = function(value)
        Hub.RaceV3Progress = { Human = {}, Pvp = {}, ChestCount = 0, ChestPending = nil }
        Hub.RaceHopPending = false
        Hub.SetFeature("RaceUpgrade", value, raceUpgradeStep)
    end
})
Tabs.RaceUpgrade:AddButton({
    Title = "Reset Local Race Task Counter",
    Description = "Reset only this hub's estimated Human/PvP/Rabbit progress counters; this does not reset the game's Arowe quest.",
    Callback = function()
        Hub.RaceV3Progress = { Human = {}, Pvp = {}, ChestCount = 0, ChestPending = nil }
        setStatus("Upgrade Race | local progress counters reset; game quest progress is unchanged")
        notify("Upgrade Race", "Local counters reset.", 4)
    end
})

-- Keep the long-lived worker callable after this local declaration scope closes.
Hub.RaceUpgradeWorker = raceUpgradeStep
Hub.RaceResumeRequested = raceResumeRequested
end -- buildStackFarmRaceAndShopControls
buildStackFarmRaceAndShopControls()

Tabs.Travel:AddParagraph({
    Title = "Auto Island Travel",
    Content = "The island list follows your current Sea. Select an island, then enable Auto Travel. Travel uses the hub's controlled flight and available map portal routes; turn the toggle off to cancel movement."
})

local function getTravelIslandNames(sea)
    local route = CHEST_ISLANDS_BY_SEA[tonumber(sea) or getSeaIndex()] or {}
    local names = {}
    for _, island in ipairs(route) do
        table.insert(names, island.Name)
    end
    return names
end

local initialTravelSea = getSeaIndex()
local initialTravelIslandNames = getTravelIslandNames(initialTravelSea)
if not table.find(initialTravelIslandNames, Hub.Settings.SelectedTravelIsland) then
    Hub.Settings.SelectedTravelIsland = initialTravelIslandNames[1]
end
Hub.TravelIslandOptionsSea = initialTravelSea

local travelIslandControl = Tabs.Travel:AddDropdown("SelectedTravelIsland", {
    Title = "Select Island | Sea " .. tostring(initialTravelSea),
    Description = "Shows all island checkpoints available in your current Sea.",
    Values = initialTravelIslandNames,
    Default = Hub.Settings.SelectedTravelIsland,
    Callback = function(value)
        Hub.Settings.SelectedTravelIsland = value
        setStatus("Auto Travel | selected " .. tostring(value) .. " in Sea " .. tostring(getSeaIndex()))
    end
})
Hub.TravelIslandDropdown = travelIslandControl

Tabs.Travel:AddToggle("AutoIslandTravel", {
    Title = "Auto Travel",
    Description = "Automatically fly to the selected island. Disable this toggle to stop and cancel travel.",
    Default = false,
    Callback = function(value)
        Hub.SetFeature("AutoIslandTravel", value, Hub.AutoIslandTravelStep)
    end
})

Tabs.Travel:AddSection("One-Click Sea Travel")
Tabs.Travel:AddButton({
    Title = "Auto Sea 1",
    Description = "Send the game's normal request to travel to Sea 1. Unlock and server requirements still apply.",
    ButtonText = "Travel to Sea 1  →",
    Callback = function()
        Hub.RequestSeaTravel(1)
    end
})
Tabs.Travel:AddButton({
    Title = "Auto Sea 2",
    Description = "Send the game's normal request to travel to Sea 2. Unlock and server requirements still apply.",
    ButtonText = "Travel to Sea 2  →",
    Callback = function()
        Hub.RequestSeaTravel(2)
    end
})
Tabs.Travel:AddButton({
    Title = "Auto Sea 3",
    Description = "Send the game's normal request to travel to Sea 3. Unlock and server requirements still apply.",
    ButtonText = "Travel to Sea 3  →",
    Callback = function()
        Hub.RequestSeaTravel(3)
    end
})

Tabs.Travel:AddSection("Automatic Sea Progression")
Tabs.Travel:AddToggle("AutoSeaTravel", {
    Title = "Auto Unlock Next Sea",
    Description = "Automatically requests the next Sea when the hub's level and progression checks are satisfied. The three buttons above remain one-click actions.",
    Default = false,
    Callback = function(value)
        Hub.SetFeature("AutoSeaTravel", value, Hub.AutoSeaTravelStep)
    end
})

-- Keep the island selector synchronized if the game changes Sea in-place.
task.spawn(function()
    while not Hub.Unloading and not Fluent.Unloaded do
        local sea = getSeaIndex()
        if sea ~= Hub.TravelIslandOptionsSea then
            local names = getTravelIslandNames(sea)
            local selected = Hub.Settings.SelectedTravelIsland
            if not table.find(names, selected) then
                selected = names[1]
            end
            Hub.Settings.SelectedTravelIsland = selected

            local nativeDropdown = Hub.TravelIslandDropdown and Hub.TravelIslandDropdown.Native
            if nativeDropdown then
                local setOptions = getMethod(nativeDropdown, "SetOptions")
                if setOptions then
                    local ok, err = pcall(setOptions, nativeDropdown, names, true)
                    if not ok then
                        warn("[MinhDZ Hub] Could not refresh Travel island list: " .. tostring(err))
                    end
                end
                local setValue = getMethod(nativeDropdown, "Set")
                if selected and setValue then
                    pcall(setValue, nativeDropdown, selected, true)
                end
            end
            if Hub.TravelIslandDropdown then
                Hub.TravelIslandDropdown.Value = selected
            end
            Hub.TravelIslandOptionsSea = sea
            local titleSetter = nativeDropdown and getMethod(nativeDropdown, "SetTitle")
            if titleSetter then
                pcall(titleSetter, nativeDropdown, "Select Island | Sea " .. tostring(sea))
            end
            setStatus("Travel | island list updated for Sea " .. tostring(sea))
        end
        task.wait(1.5)
    end
end)

Tabs.Settings:AddParagraph({
    Title = "Menu Appearance",
    Content = "Resize the MinhDZ Hub menu. Press RightControl to hide or reopen the menu; this does not stop enabled features."
})

Tabs.Settings:AddDropdown("MenuSize", {
    Title = "Menu Size",
    Description = "Choose Small, Medium or Big.",
    Values = { "Small", "Medium", "Big" },
    Default = Hub.Settings.MenuSize,
    Callback = function(value)
        if value == "Small" or value == "Medium" or value == "Big" then
            Hub.Settings.MenuSize = value
            if not applyMenuScale(value) then
                task.spawn(function()
                    for _ = 1, 20 do
                        if applyMenuScale(value) then break end
                        task.wait(0.5)
                    end
                end)
            end
        end
    end
})

Tabs.Settings:AddParagraph({
    Title = "Menu Visibility",
    Content = "Press RightControl to hide or reopen the menu. Hiding the menu does not stop enabled features."
})

Tabs.Settings:AddParagraph({
    Title = "Team Selection",
    Content = "When you have not joined a faction yet, the hub requests the selected team through the game's CommF_ SetTeam remote and verifies the server-replicated Team value. The game server decides whether a join is allowed; an already assigned team is not forcibly switched."
})

local function showTeamJoinResult(success, message)
    if Fluent and type(Fluent.Notify) == "function" then
        Fluent:Notify({
            Title = success and "Team Join" or "Team Join Status",
            Content = tostring(message),
            Duration = 5
        })
    end
end

Tabs.Settings:AddDropdown("PreferredTeam", {
    Title = "Preferred Team",
    Description = "Choose Pirates or Marines. If Auto Join is enabled and no team is assigned, changing this selection requests the team immediately.",
    Values = { "Pirates", "Marines" },
    Default = Hub.Settings.PreferredTeam,
    Callback = function(value)
        if value == "Pirates" or value == "Marines" then
            Hub.Settings.PreferredTeam = value
            ENV.MinhDZPreferredTeam = value
            if Hub.Settings.AutoJoinTeam and not hasSelectedTeam() then
                local started, message = requestTeamJoin(value, "preferred-team-change", showTeamJoinResult)
                if not started then showTeamJoinResult(false, message) end
            end
        end
    end
})

Tabs.Settings:AddToggle("AutoJoinTeam", {
    Title = "Auto Join Team on Startup",
    Description = "Automatically request your preferred team when this script starts. Turning it ON here also tries immediately if you have not joined a team yet.",
    Default = Hub.Settings.AutoJoinTeam,
    Callback = function(value)
        Hub.Settings.AutoJoinTeam = value == true
        ENV.MinhDZAutoJoinTeam = Hub.Settings.AutoJoinTeam
        if Hub.Settings.AutoJoinTeam and not hasSelectedTeam() then
            local started, message = requestTeamJoin(Hub.Settings.PreferredTeam, "settings-auto-join", showTeamJoinResult)
            if not started then showTeamJoinResult(false, message) end
        end
    end
})

Tabs.Settings:AddButton({
    Title = "Join Preferred Team Now",
    Description = "Send one verified join request for the selected Pirates/Marines team.",
    ButtonText = "Join selected team  →",
    Callback = function()
        local started, message = requestTeamJoin(Hub.Settings.PreferredTeam, "manual-preferred", showTeamJoinResult)
        if not started then showTeamJoinResult(false, message) end
    end
})

Tabs.Settings:AddButton({
    Title = "Join Pirates Now",
    Description = "Request Pirates if no faction has been assigned yet.",
    ButtonText = "Join Pirates  →",
    Callback = function()
        Hub.Settings.PreferredTeam = "Pirates"
        ENV.MinhDZPreferredTeam = "Pirates"
        local started, message = requestTeamJoin("Pirates", "manual-pirates", showTeamJoinResult)
        if not started then showTeamJoinResult(false, message) end
    end
})

Tabs.Settings:AddButton({
    Title = "Join Marines Now",
    Description = "Request Marines if no faction has been assigned yet.",
    ButtonText = "Join Marines  →",
    Callback = function()
        Hub.Settings.PreferredTeam = "Marines"
        ENV.MinhDZPreferredTeam = "Marines"
        local started, message = requestTeamJoin("Marines", "manual-marines", showTeamJoinResult)
        if not started then showTeamJoinResult(false, message) end
    end
})

Tabs.Skills:AddParagraph({
    Title = "Chọn và giữ kỹ năng",
    Content = "Chọn nhóm vũ khí và phím kỹ năng. Nhóm vũ khí chỉ được tự trang bị trong lúc Farm đang chạy; khi Farm OFF, bạn có thể đổi vũ khí bình thường."
})

Tabs.Skills:AddDropdown("WeaponCategory", {
    Title = "Farm Weapon Category",
    Description = "Used only while a combat farm is ON. With Farm OFF, the hub does not change your equipped weapon.",
    Values = { "Melee", "Defense", "Sword", "Gun", "Blox Fruit" },
    Default = Hub.Settings.WeaponCategory,
    Callback = function(value)
        if table.find(VALID_WEAPON_CATEGORIES, value) then
            Hub.Settings.WeaponCategory = value
            if Hub.Features.FarmLevel.Enabled or Hub.Features.SpecialFarm.Enabled
                or Hub.Features.MaterialFarm.Enabled or Hub.Features.BossFarm.Enabled or Hub.Features.BossFarmAll.Enabled then
                task.defer(equipSelectedWeapon)
            end
            setStatus("Farm weapon category set: " .. value)
        end
    end
})

Tabs.Skills:AddDropdown("FruitSkill", {
    Title = "Blox Fruit Skill",
    Description = "Skill key used while Blox Fruit is selected. Only available/unlocked skills will work.",
    Values = { "Z", "X", "C", "V" },
    Default = Hub.Settings.FruitSkill,
    Callback = function(value)
        if value == "Z" or value == "X" or value == "C" or value == "V" then
            Hub.Settings.FruitSkill = value
        end
    end
})


Tabs.Skills:AddParagraph({
    Title = "Auto Click | Ranged Hit",
    Content = "Không phải click chuột. Khi đang cầm Melee hoặc Sword, Auto Click liên tục gửi hit vào NPC gần nhất trong tầm chọn, giữ khoảng cách tối thiểu để nhân vật không cần chạm vào quái."
})

Tabs.Skills:AddToggle("AutoClick", {
    Title = "Auto Click",
    Description = "Attack the nearest live NPC from range with the currently equipped Melee/Sword. Does not auto-equip.",
    Default = false,
    Callback = function(value)
        Hub.SetFeature("AutoClick", value, Hub.AutoClickWorker)
    end
})

Tabs.Skills:AddSlider("ClicksPerSecond", {
    Title = "Auto Click Attack Rate (hits/s)",
    Description = "Attack attempt rate. Server-side weapon cooldowns may limit actual hit frequency.",
    Default = 20,
    Min = 1,
    Max = 30,
    Rounding = 0,
    Callback = function(value)
        Hub.Settings.ClicksPerSecond = math.clamp(math.floor(tonumber(value) or 20), 1, 30)
    end
})

Tabs.Skills:AddSlider("AutoClickRange", {
    Title = "Auto Click Range",
    Description = "Maximum distance to an NPC (10–65 studs); the attack loop keeps a 10-stud no-contact buffer.",
    Default = 45,
    Min = 10,
    Max = 65,
    Rounding = 0,
    Callback = function(value)
        Hub.Settings.AutoClickRange = math.clamp(math.floor(tonumber(value) or 45), 10, 65)
    end
})

Tabs.Settings:AddSlider("BringPairRadius", {
    Title = "Bring Mob Pair Radius",
    Description = "Kaitun-style camp radius for selecting a same-quest partner. Default 300 studs; the player must be within the normal simulation range.",
    Default = 300,
    Min = 40,
    Max = 300,
    Rounding = 0,
    Callback = function(value)
        Hub.Settings.BringPairRadius = math.clamp(tonumber(value) or 300, 40, 300)
        Hub.GetBringController("FarmLevel").ActiveFarmPair = nil
        Hub.GetBringController("MaterialFarm").ActiveFarmPair = nil
    end
})

Tabs.Settings:AddSlider("FlightSpeed", {
    Title = "Flight Speed",
    Description = "Kaitun-style direct CFrame flight. Default 250 studs/second (Kaitun default 275, reduced slightly); NoClip is re-applied every physics step.",
    Default = 250,
    Min = 50,
    Max = 325,
    Rounding = 0,
    Callback = function(value)
        Hub.Settings.FlightSpeed = math.clamp(tonumber(value) or 250, 50, 325)
    end
})

Tabs.Settings:AddSlider("AttackHeight", {
    Title = "Attack Height",
    Description = "Continuous hover height above the target mob; maintained even while attacks are cooling down.",
    Default = 18,
    Min = 8,
    Max = 60,
    Rounding = 0,
    Callback = function(value)
        Hub.Settings.AttackHeight = math.clamp(tonumber(value) or 18, 8, 60)
    end
})

Tabs.Settings:AddSlider("AttackInterval", {
    Title = "Attack Interval",
    Description = "Cooldown for melee/sword hits; Gun and Blox Fruit use their own minimum cooldowns.",
    Default = 0.18,
    Min = 0.12,
    Max = 0.6,
    Rounding = 2,
    Callback = function(value)
        Hub.Settings.AttackInterval = math.clamp(tonumber(value) or 0.18, 0.12, 0.6)
    end
})

Tabs.Settings:AddButton({
    Title = "Stop All Features",
    Description = "Stops every enabled feature and cancels active movement.",
    Callback = function()
        if Hub.FarmToggle then
            pcall(function() Hub.FarmToggle:SetValue(false) end)
        else
            Hub.StopActiveFarmModes()
        end
        local optionNames = {
            AutoClick = "AutoClick",
            MaterialFarm = "MaterialFarm",
            BossFarm = "BossFarm",
            BossFarmAll = "BossFarmAll",
            AutoChest = "AutoChest",
            AutoBerry = "AutoBerry",
            ESPPlayers = "ESPPlayers",
            ESPBerry = "ESPBerry",
            ESPIslands = "ESPIslands",
            AutoBuso = "AutoBuso",
            AutoStats = "AutoStats",
            AutoSeaTravel = "AutoSeaTravel",
            AutoIslandTravel = "AutoIslandTravel",
            ShopTravel = "ShopTravel",
            AutoRandomFruit = "AutoRandomFruit",
            AutoStoreFruit = "AutoStoreFruit",
            AutoBuyRaidChip = "AutoBuyRaidChip",
            AutoStartRaid = "AutoStartRaid",
            AutoRaid = "AutoRaid"
        }
        for featureName, optionName in pairs(optionNames) do
            local option = Fluent.Options[optionName]
            if option and Hub.Features[featureName].Enabled then
                option:SetValue(false)
            else
                stopFeature(featureName)
            end
        end
        stopMovement()
        stopHover()
        restoreAllBroughtMobs()
        Hub.ClearFarmTarget()
        notify("MinhDZ Hub", "All features stopped", 4)
    end
})

Tabs.Settings:AddToggle("MinhDZS snowfall effect", {
    Title = "Snowfall Effect",
    Description = "Bật hoặc tắt hiệu ứng tuyết rơi trang trí trên giao diện MinhDZ Hub.",
    Default = true,
    Callback = function(value)
        if SnowFX then SnowFX:SetEnabled(value) end
    end
})

Tabs.Settings:AddButton({
    Title = "Unload Hub",
    Description = "Stops all loops, restores collisions and removes the MinhDZ Hub UI.",
    Callback = function()
        Hub.Unload()
    end
})

function Hub.Unload()
    if Hub.Unloading then
        return
    end
    Hub.Unloading = true
    for _, feature in pairs(Hub.Features) do
        feature.Enabled = false
        feature.Token = feature.Token + 1
    end
    stopMovement()
    stopHover()
    restoreAllBroughtMobs()
    if Hub.EnemyModelCache then
        for _, connectionName in ipairs({ "AddedConnection", "RemovedConnection" }) do
            local connection = Hub.EnemyModelCache[connectionName]
            if connection then pcall(function() connection:Disconnect() end) end
            Hub.EnemyModelCache[connectionName] = nil
        end
    end
    Hub.ClearFarmTarget()
    Hub.ClearAllESP()
    if menuHotkeyConnection then
        pcall(function() menuHotkeyConnection:Disconnect() end)
        menuHotkeyConnection = nil
    end
    pcall(function()
        OverlayGui:Destroy()
    end)
    pcall(function()
        if SnowFX then SnowFX:Destroy() end
    end)
    pcall(function()
        Fluent:Destroy()
    end)
end

-- The UI and all controls are now complete. Background status/selector tasks may start.
Hub.UIReady = true

-- Start fixed baseline utilities automatically. Farm remains OFF until its toggle is enabled.
-- Calling Hub.StartFeature explicitly avoids relying on UI initial Default callbacks.
Hub.StartFeature("AutoBuso", Hub.AutoBusoStep)

-- Auto-restart Race Upgrade only when the server hop was explicitly queued by this hub.
if Hub.RaceResumeRequested == true and type(Hub.RaceUpgradeWorker) == "function" then
    Hub.RaceResumeRequested = false
    Hub.RaceStatusText = "Resumed after night-server hop"
    Hub.StartFeature("RaceUpgrade", Hub.RaceUpgradeWorker)
end

-- Apply menu scaling only after all tabs and controls have been created.
task.spawn(function()
    for _ = 1, 20 do
        if applyMenuScale(Hub.Settings.MenuSize or "Medium") then
            break
        end
        task.wait(0.25)
    end
end)

Window:SelectTab(Tabs.Dashboard)

-- Team selection has already completed before the MinhDZ Hub window was constructed.
-- No background SetTeam worker runs after the menu becomes available.

Fluent:Notify({
    Title = "MinhDZ Hub",
    Content = "MinhDZ Hub Update v33 is ready. Added Stack Farm (Darkbeard, rip_indra, Dough King, Factory and Castle Pirate Raid), three-boss server status, Shop Melee purchase, Auto Buy Beli swords/guns, and Upgrade Race V2/V3 for Human/Ghoul/Shark/Angel/Cyborg/Rabbit. Travel now includes current-Sea island selection, cancellable Auto Travel, and one-click Sea 1/2/3 requests. Developer: dev: P.Minh (2012). Existing level/material/boss farms, fruit, raid, ESP and chest features remain included. Blue Flower night-hop resume needs a raw script URL and executor queue support.",
    Duration = 6
})

print("[MinhDZ Hub] Loaded Update v33 with Zen UI and snowfall | Motor Studio removed | Stack Farm summon/farm controls | Factory/Pirate Raid | Status boss indicators | Race V2/V3 automation | Beli weapon purchase | melee purchase | prior farm, ESP, fruit, raid and chest features | island travel + one-click Sea travel | dev: P.Minh (2012)")
