--[=[
    MinhDZ Hub Next Gen Update v37
    Modular Farm Level based on the supplied KaitunBF source; UI powered by the Zen Hub library with a MinhDZ compatibility adapter and custom snowfall overlay.

    Implemented features:
      * Farm Level with Kaitun-style Bring Mob grouping for up to five same-quest NPCs
      * Farm selector: Level / Bone / Cake Prince / Dough King with one Farm toggle
      * Independent ranged Melee/Sword Auto Click with adjustable 1-30 hit attempts per second
      * Auto Berry sweep for every available BerryBush in the current server
      * Auto Chest with strict 1-50 session cap, tagged chest discovery and per-Sea island rotation fallback
      * ESP for players, active berries and island locations
      * Zen Hub native window with launcher toggle, Liquid Glass menu switch and configurable keyboard shortcut
      * Hidden Quest tab: integrated First Sea secret quest automation, 40-step progress, manual order, per-island quest selection and support routines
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
local GlassToggleController = nil
local readNativeWindowVisibility

do

--// UI backend: Zen Hub library + MinhDZ compatibility adapter.
-- Reuse only the UI library from the supplied Zen Hub script. The unrelated
-- Zen gameplay core, FlowAuth payload, webhooks, Discord prompt and game logic
-- are intentionally not loaded. The old NEJI framework is removed entirely.
local ZEN_UI_LIBRARY_URL = "https://raw.githubusercontent.com/ghimireaniket31-max/Scripts/refs/heads/main/Library/raw%20(9).txt"
local ZEN_LOGO = "rbxassetid://87008228366461"

local function snapshotScreenGuis()
    local snapshot = {}
    local containers = {}
    pcall(function()
        local playerGui = LocalPlayer:FindFirstChildOfClass("PlayerGui")
        if playerGui then containers[#containers + 1] = playerGui end
    end)
    pcall(function()
        local coreGui = game:GetService("CoreGui")
        if coreGui then containers[#containers + 1] = coreGui end
    end)
    for _, container in ipairs(containers) do
        pcall(function()
            for _, descendant in ipairs(container:GetDescendants()) do
                if descendant:IsA("ScreenGui") then snapshot[descendant] = true end
            end
        end)
    end
    return snapshot
end

local zenLoadOk, zenLoadResult = pcall(function()
    assert(type(loadstring) == "function", "loadstring is unavailable in this executor")
    local beforeScreens = snapshotScreenGuis()
    local source = game:HttpGet(ZEN_UI_LIBRARY_URL)
    assert(type(source) == "string" and #source > 1000, "Zen UI library download was empty")
    local loader, compileError = loadstring(source)
    assert(type(loader) == "function", tostring(compileError or "Zen UI library did not compile"))
    local library = loader()
    assert(type(library) == "table" and type(library.CreateWindow) == "function", "Zen UI library API is incompatible")

    local window = library:CreateWindow({
        Title = "MinhDZ Hub Next Gen",
        Subtitle = "Blox Fruits | Update v37",
        Icon = ZEN_LOGO,
        Keybind = Enum.KeyCode.Unknown, -- configurable menu hotkey is managed in Settings
        ConfigurationSaving = { FolderName = "MinhDZHub" }
    })
    assert(window ~= nil, "Zen UI CreateWindow returned nil")
    pcall(function() window:SetToggleButton(true) end)
    pcall(function() window:SetToggleButtonIcon(ZEN_LOGO) end)
    -- Snapshot newly-created Zen window layers before MinhDZ creates its own overlays.
    local nativeScreens = {}
    local function collectNewScreens()
        local containers = {}
        pcall(function()
            local playerGui = LocalPlayer:FindFirstChildOfClass("PlayerGui")
            if playerGui then containers[#containers + 1] = playerGui end
        end)
        pcall(function()
            local coreGui = game:GetService("CoreGui")
            if coreGui then containers[#containers + 1] = coreGui end
        end)
        for _, container in ipairs(containers) do
            pcall(function()
                for _, descendant in ipairs(container:GetDescendants()) do
                    if descendant:IsA("ScreenGui") and not beforeScreens[descendant]
                        and descendant.Name ~= "MinhDZHubOverlay"
                        and descendant.Name ~= "MinhDZHubLiquidGlassToggleGui" then
                        nativeScreens[descendant] = true
                    end
                end
            end)
        end
    end
    collectNewScreens()
    task.wait(0.15)
    collectNewScreens()
    local screenList = {}
    for gui in pairs(nativeScreens) do screenList[#screenList + 1] = gui end
    return { Library = library, Window = window, ScreenGuis = screenList, BeforeScreens = beforeScreens }
end)

if not zenLoadOk or type(zenLoadResult) ~= "table" then
    local reason = tostring(zenLoadResult)
    warn("[MinhDZ Hub] Zen UI could not be loaded: " .. reason)
    error("[MinhDZ Hub Next Gen] Cannot start v37 because the Zen UI library is unavailable or incompatible. Check the library URL/network, then execute again.")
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

    function control:SetDesc(value)
        self.Description = tostring(value or "")
        local setter = getMethod(self.Native, "SetDesc") or getMethod(self.Native, "SetDescription")
        if setter then
            pcall(setter, self.Native, self.Description)
        elseif type(self.Native) == "table" then
            pcall(function() self.Native.Description = self.Description end)
        end
        return self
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

    function control:SetDesc(description)
        self.Description = tostring(description or "")
        local setter = getMethod(self.Native, "SetDesc") or getMethod(self.Native, "SetDescription")
        if setter then
            pcall(setter, self.Native, self.Description)
        elseif type(self.Native) == "table" then
            pcall(function() self.Native.Description = self.Description end)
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

readNativeWindowVisibility = function()
    for _, methodName in ipairs({ "IsOpen", "IsVisible", "GetVisible" }) do
        local method = getMethod(zenWindow, methodName)
        if method then
            local ok, value = pcall(method, zenWindow)
            if ok and type(value) == "boolean" then return value end
        end
    end
    for _, propertyName in ipairs({ "Visible", "Opened", "IsOpen" }) do
        local ok, value = pcall(function() return zenWindow[propertyName] end)
        if ok and type(value) == "boolean" then return value end
    end
    -- Last-resort state source for library builds with no public visibility API.
    -- Window:Minimize updates every captured ScreenGui, so this also keeps the
    -- Liquid Glass indicator synchronized when the native launcher is clicked.
    if Window and type(Window.NativeScreenGuis) == "table" and #Window.NativeScreenGuis > 0 then
        local hasParentedGui = false
        local anyEnabled = false
        for _, screenGui in ipairs(Window.NativeScreenGuis) do
            if screenGui and screenGui.Parent then
                hasParentedGui = true
                anyEnabled = anyEnabled or screenGui.Enabled == true
            end
        end
        if hasParentedGui then return anyEnabled end
    end
    return nil
end

Window = {
    Native = nativeWindow,
    Root = { Visible = true },
    Minimized = false,
    Tabs = {},
    NativeScreenGuis = zenLoadResult.ScreenGuis or {},
    NativeScreenGuiSnapshot = zenLoadResult.BeforeScreens or {}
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
    if nextState == nil then
        nextState = not self.Minimized
    end
    self.Minimized = nextState == true
    local shouldShow = not self.Minimized
    self.Root.Visible = shouldShow

    local called = false
    local methodNames = self.Minimized and { "Close", "Hide", "Minimize" } or { "Open", "Show", "Restore" }
    for _, methodName in ipairs(methodNames) do
        local method = getMethod(zenWindow, methodName)
        if method then
            local ok = pcall(method, zenWindow)
            if ok then called = true break end
        end
    end
    if not called then
        for _, methodName in ipairs({ "SetVisible", "SetOpen", "SetVisibility", "SetEnabled" }) do
            local method = getMethod(zenWindow, methodName)
            if method then
                local ok = pcall(method, zenWindow, shouldShow)
                if ok then called = true break end
            end
        end
    end

    -- Guaranteed visibility fallback for Zen libraries that do not expose a
    -- public Open/Close method. The Liquid Glass switch lives in its own ScreenGui.
    for _, screenGui in ipairs(self.NativeScreenGuis or {}) do
        if screenGui and screenGui.Parent then
            pcall(function() screenGui.Enabled = shouldShow end)
        end
    end

    if GlassToggleController and type(GlassToggleController.SetState) == "function" then
        pcall(GlassToggleController.SetState, GlassToggleController, shouldShow)
    end
    return true, called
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
    local title = tostring(notification.Title or "MinhDZ Hub Next Gen")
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
local HiddenQuestTab = Window:AddTab({ Title = "Hidden Quest", Icon = "scroll" })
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
    HiddenQuest = HiddenQuestTab,
    StackFarm = StackFarmTab,
    FarmOther = FarmOtherTab,
    RaceUpgrade = RaceUpgradeTab,
    Raid = RaidTab,
    ESP = ESPTab
}

Tabs.Dashboard:AddParagraph({
    Title = "MinhDZ Hub Next Gen | Update v37",
    Content = "MinhDZ Hub Next Gen. Three menu access methods: Zen launcher, Liquid Glass switch, and a configurable keyboard shortcut. Hidden Quest adds the complete First Sea secret-quest automation from the supplied Zen source. Existing farm features remain OFF until enabled."
})
Tabs.Dashboard:AddParagraph({
    Title = "Update v37 | Changelog",
    Content = "v37 repair: Hidden Quest builds all 40 First Sea quest entries, status, weapon/team controls, automation settings, custom selection, and an engine retry action before starting the quest worker; failures are reported and partial runtime state is cleaned up. Liquid Glass has a dedicated high-order PlayerGui layer, larger visible switch, click/drag input and deterministic Zen-window hide/show fallback. Travel uses the exact Zen selected marker transform, includes an explicit no-selection placeholder, refuses ambiguous markers, blocks other movement workers from hijacking its shared flight controller, verifies landing, and stops after one-shot arrival. Auto Chest coordinates remain separate.\nDeveloper: dev: P.Minh (2012)"
})

-- Lightweight overlay host for the chest-amount dialog only.
-- The selected UI backend owns the main hub window; this overlay hosts the chest dialog.
local OverlayGui = Instance.new("ScreenGui")
OverlayGui.Name = "MinhDZHubOverlay"
OverlayGui.ResetOnSpawn = false
OverlayGui.IgnoreGuiInset = true
OverlayGui.DisplayOrder = 1000000
OverlayGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
OverlayGui.Enabled = true
-- PlayerGui is the host used by the supplied Liquid Glass script. Some executors
-- accept CoreGui parenting without reliably rendering the ScreenGui; using the
-- local PlayerGui avoids an invisible overlay while keeping it above the hub.
local overlayParent = startupPlayerGui or LocalPlayer:FindFirstChildOfClass("PlayerGui")
if not overlayParent then
    overlayParent = LocalPlayer:WaitForChild("PlayerGui")
end
OverlayGui.Parent = overlayParent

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
        SelectedTravelPortal = nil,
        RaidChipType = "Ice",
        UseStoredFruitForRaidChip = false,
        ChestTargetCount = 5,
        StopOnChestReward = true,
        MenuSize = "Medium",
        MenuHotkey = tostring(ENV.MinhDZMenuHotkey or "LeftControl"),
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
            notify("MinhDZ Hub Next Gen diagnostics", message, 6)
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
    notify("MinhDZ Hub Next Gen", "Auto Stats paused: " .. tostring(reason), 6)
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
            notify("MinhDZ Hub Next Gen", "Second Sea travel request sent. Server unlock requirements still apply.", 5)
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
                notify("MinhDZ Hub Next Gen", "Third Sea travel request sent. Server unlock requirements still apply.", 5)
                setStatus("Third Sea travel requested | " .. tostring(result))
            else
                setStatus("Third Sea travel failed: " .. tostring(result))
            end
        end
    end
end

--// Live island travel (Update v37): mirror Zen's exact WorldOrigin location lookup.
-- Auto Chest keeps its own checkpoint routes above; island travel never reads those
-- stale chest coordinates or guesses an island from a similarly named checkpoint.
local function getWorldLocationsFolder()
    local worldOrigin = workspace:FindFirstChild("_WorldOrigin")
    return worldOrigin and worldOrigin:FindFirstChild("Locations") or nil
end

local function getLiveLocationCFrame(location)
    -- Zen's source reads the selected Location object's own .CFrame. Do not
    -- substitute a Model pivot or an arbitrary descendant part: those can be
    -- unrelated spawn/event markers and were a source of wrong-island travel.
    if not location or not location.Parent or not location:IsA("BasePart") then
        return nil
    end
    return location.CFrame
end

local function getLiveTravelLocationMap()
    local folder = getWorldLocationsFolder()
    local map, ambiguous = {}, {}
    if not folder then return map end
    for _, location in ipairs(folder:GetChildren()) do
        if getLiveLocationCFrame(location) then
            if map[location.Name] then
                map[location.Name] = nil
                ambiguous[location.Name] = true
            elseif not ambiguous[location.Name] then
                map[location.Name] = location
            end
        end
    end
    return map
end

local function getLiveTravelLocationNames()
    local map = getLiveTravelLocationMap()
    local names = {}
    for name in pairs(map) do names[#names + 1] = name end
    table.sort(names)
    return names
end

function Hub.GetTravelLocationByName(name)
    if type(name) ~= "string" or name == "" then return nil end
    local map = getLiveTravelLocationMap()
    return map[name]
end

local ISLAND_TRAVEL_CONFLICTS = {
    "FarmLevel", "SpecialFarm", "MaterialFarm", "BossFarm", "BossFarmAll",
    "StackDarkbeardSummon", "StackDarkbeardFarm", "StackIndraSummon", "StackIndraFarm",
    "StackDoughSummon", "StackDoughFarm", "AutoFactory", "AutoPirateRaid",
    "MeleePurchase", "RaceUpgrade", "AutoChest", "AutoBerry", "ShopTravel",
    "AutoStartRaid", "AutoRaid"
}

local function getIslandTravelConflict()
    for _, featureName in ipairs(ISLAND_TRAVEL_CONFLICTS) do
        local feature = Hub.Features[featureName]
        if feature and feature.Enabled then return featureName end
    end
    return nil
end

Hub.AutoIslandTravelOneShot = false

function Hub.AutoIslandTravelStep(token)
    if not isFeatureActive("AutoIslandTravel", token) then return end

    local conflict = getIslandTravelConflict()
    if conflict then
        setStatus("Auto Travel paused: " .. conflict .. " is using the shared flight controller. Stop it before island travel.")
        stopFeature("AutoIslandTravel")
        return
    end

    local selectedName = Hub.Settings.SelectedTravelIsland
    if type(selectedName) ~= "string" or selectedName == "" then
        setStatus("Auto Travel | choose an island marker first; no default destination is selected")
        task.wait(0.5)
        return
    end

    local folder = getWorldLocationsFolder()
    local location = Hub.GetTravelLocationByName(selectedName)
    if not folder or not location or location.Parent ~= folder then
        setStatus("Auto Travel | selected marker '" .. selectedName .. "' is missing or ambiguous; refresh the list and choose again")
        task.wait(0.75)
        return
    end

    local destinationCFrame = getLiveLocationCFrame(location)
    if not destinationCFrame then
        setStatus("Auto Travel | selected item is not a direct BasePart location marker; refusing an approximate destination")
        task.wait(0.75)
        return
    end

    local root = getRoot()
    local humanoid = getHumanoid()
    if not root or not humanoid or humanoid.Health <= 0 then
        setStatus("Auto Travel | waiting for your character")
        task.wait(0.5)
        return
    end

    -- Match Zen's exact selected-marker CFrame + 30 studs, but in world Y so
    -- rotated marker orientation cannot redirect the offset sideways.
    -- Preserve Zen's exact target transform: selectedPart.CFrame * CFrame.new(0, 30, 0).
    local target = destinationCFrame * CFrame.new(0, 30, 0)
    local distance = (root.Position - target.Position).Magnitude
    local markerPosition = destinationCFrame.Position
    if distance <= 14 then
        setStatus(string.format("Auto Travel | arrived at %s | marker %.0f, %.0f, %.0f", selectedName, markerPosition.X, markerPosition.Y, markerPosition.Z))
        if Hub.AutoIslandTravelOneShot then
            Hub.AutoIslandTravelOneShot = false
            task.defer(stopFeature, "AutoIslandTravel")
        end
        task.wait(1)
        return
    end

    setStatus(string.format("Auto Travel | %s | target %.0f, %.0f, %.0f | %.0f studs", selectedName, markerPosition.X, markerPosition.Y, markerPosition.Z, distance))
    local reached = moveTo(target, token, "AutoIslandTravel")
    if reached and isFeatureActive("AutoIslandTravel", token) then
        local arrivedRoot = getRoot()
        local actualDistance = arrivedRoot and (arrivedRoot.Position - target.Position).Magnitude or math.huge
        if actualDistance <= 45 then
            setStatus(string.format("Auto Travel | confirmed %s | error %.1f studs", selectedName, actualDistance))
            if Hub.AutoIslandTravelOneShot then
                Hub.AutoIslandTravelOneShot = false
                task.defer(stopFeature, "AutoIslandTravel")
            end
            task.wait(1)
        else
            setStatus(string.format("Auto Travel | did not reach %s | %.1f studs from target; retry stopped", selectedName, actualDistance))
            stopFeature("AutoIslandTravel")
        end
    elseif isFeatureActive("AutoIslandTravel", token) then
        setStatus("Auto Travel | movement interrupted; retrying the same exact marker")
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

    notify("MinhDZ Hub Next Gen", name .. " enabled", 3)
end

stopFeature = function(name)
    local feature = Hub.Features[name]
    if not feature or not feature.Enabled then
        return
    end

    feature.Enabled = false
    feature.Token = feature.Token + 1
    if name == "AutoIslandTravel" then
        Hub.AutoIslandTravelOneShot = false
    end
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
    notify("MinhDZ Hub Next Gen", name .. " disabled", 3)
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
    Title = "MinhDZ Hub Next Gen",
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
    Title = "Travel - Island",
    Content = "Island choices are read from Workspace._WorldOrigin.Locations in your current Sea, exactly by their live instance names. Auto Travel moves to that same instance; it does not use Auto Chest coordinates or substitute a different island."
})

local NO_TRAVEL_ISLAND = "-- Select an island --"
local function getTravelIslandNames()
    return getLiveTravelLocationNames()
end

local function makeTravelDropdownOptions(names)
    local options = { NO_TRAVEL_ISLAND }
    for _, name in ipairs(names or {}) do options[#options + 1] = name end
    return options
end

local initialTravelSea = getSeaIndex()
local initialTravelIslandNames = getTravelIslandNames()
if not table.find(initialTravelIslandNames, Hub.Settings.SelectedTravelIsland) then
    Hub.Settings.SelectedTravelIsland = nil
end
local initialTravelDropdownOptions = makeTravelDropdownOptions(initialTravelIslandNames)
Hub.TravelIslandOptionsSea = initialTravelSea
Hub.TravelIslandOptionsSignature = table.concat(initialTravelIslandNames, "|")

local travelIslandControl = Tabs.Travel:AddDropdown("SelectedTravelIsland", {
    Title = "Select Travelling | Sea " .. tostring(initialTravelSea),
    Description = "Unique direct BasePart markers from the current World's Locations folder. No approximate/model destinations.",
    Values = initialTravelDropdownOptions,
    Default = Hub.Settings.SelectedTravelIsland or NO_TRAVEL_ISLAND,
    Callback = function(value)
        if Hub.Features.AutoIslandTravel.Enabled then
            stopFeature("AutoIslandTravel")
        end
        Hub.AutoIslandTravelOneShot = false
        if value == NO_TRAVEL_ISLAND then
            Hub.Settings.SelectedTravelIsland = nil
            setStatus("Auto Travel | no island selected")
            if Hub.TravelTargetParagraph then Hub.TravelTargetParagraph:SetDesc("No destination selected. Choose an island from the current Sea.") end
            return
        end
        local marker = Hub.GetTravelLocationByName(value)
        if not marker then
            Hub.Settings.SelectedTravelIsland = nil
            setStatus("Auto Travel | selection is missing/ambiguous; refresh the list")
            if Hub.TravelTargetParagraph then Hub.TravelTargetParagraph:SetDesc("No valid unique marker selected.") end
            return
        end
        Hub.Settings.SelectedTravelIsland = value
        local p = marker.Position
        local summary = string.format("Selected: %s | exact marker: %.0f, %.0f, %.0f", value, p.X, p.Y, p.Z)
        setStatus("Auto Travel | " .. summary)
        if Hub.TravelTargetParagraph then Hub.TravelTargetParagraph:SetDesc(summary) end
    end
})
Hub.TravelIslandDropdown = travelIslandControl
Hub.TravelTargetParagraph = Tabs.Travel:AddParagraph({
    Title = "Selected Destination",
    Content = Hub.Settings.SelectedTravelIsland and ("Selected: " .. Hub.Settings.SelectedTravelIsland) or "No destination selected. Choose an exact live island marker above."
})

Tabs.Travel:AddButton({
    Title = "Refresh Island List",
    Description = "Reload the exact unique markers currently streamed in Workspace._WorldOrigin.Locations.",
    Callback = function()
        local names = getTravelIslandNames()
        if Hub.Settings.SelectedTravelIsland and not table.find(names, Hub.Settings.SelectedTravelIsland) then
            Hub.Settings.SelectedTravelIsland = nil
        end
        local native = Hub.TravelIslandDropdown and Hub.TravelIslandDropdown.Native
        local setOptions = native and getMethod(native, "SetOptions")
        if setOptions then pcall(setOptions, native, makeTravelDropdownOptions(names), true) end
        local setValue = native and (getMethod(native, "Set") or getMethod(native, "SetValue"))
        if setValue then pcall(setValue, native, Hub.Settings.SelectedTravelIsland or NO_TRAVEL_ISLAND, true) end
        if Hub.TravelTargetParagraph then
            Hub.TravelTargetParagraph:SetDesc(Hub.Settings.SelectedTravelIsland and ("Selected: " .. Hub.Settings.SelectedTravelIsland) or "No destination selected. Choose an island from the current Sea.")
        end
        setStatus("Travel | found " .. tostring(#names) .. " unique live island markers in Sea " .. tostring(getSeaIndex()) .. ". Reopen the selector to choose.")
        Hub.TravelIslandOptionsSignature = table.concat(names, "|")
    end
})

Tabs.Travel:AddButton({
    Title = "Travel to Selected Island",
    Description = "Start a one-destination flight using the exact live marker shown above. Stop with the Auto Travel toggle.",
    ButtonText = "Fly to selected island",
    Callback = function()
        local selected = Hub.Settings.SelectedTravelIsland
        local marker = selected and Hub.GetTravelLocationByName(selected)
        if not marker then
            notify("Auto Travel", "Choose a valid unique island marker first.", 5)
            return
        end
        local conflict = getIslandTravelConflict()
        if conflict then
            notify("Auto Travel", "Stop " .. conflict .. " first; both systems use the same flight controller.", 6)
            setStatus("Auto Travel blocked by active movement feature: " .. conflict)
            return
        end
        if Hub.Features.AutoIslandTravel.Enabled then
            stopFeature("AutoIslandTravel")
        end
        Hub.AutoIslandTravelOneShot = true
        Hub.SetFeature("AutoIslandTravel", true, Hub.AutoIslandTravelStep)
    end
})

Tabs.Travel:AddToggle("AutoIslandTravel", {
    Title = "Auto Travel",
    Description = "Fly to the exact selected live location. Turn OFF to cancel movement.",
    Default = false,
    Callback = function(value)
        if value then
            local conflict = getIslandTravelConflict()
            if conflict then
                notify("Auto Travel", "Stop " .. conflict .. " first; both systems use the same flight controller.", 6)
                local option = Fluent.Options.AutoIslandTravel
                if option then task.defer(function() option:SetValue(false) end) end
                return
            end
        end
        Hub.AutoIslandTravelOneShot = false
        Hub.SetFeature("AutoIslandTravel", value, Hub.AutoIslandTravelStep)
    end
})

Tabs.Travel:AddSection("Travel - Portal")
local ZEN_PORTALS_BY_SEA = {
    [1] = {
        { Name = "Sky", Position = Vector3.new(-7894, 5547, -380) },
        { Name = "UnderWater", Position = Vector3.new(61163, 11, 1819) },
    },
    [2] = {
        { Name = "SwanRoom", Position = Vector3.new(2285, 15, 905) },
        { Name = "Cursed Ship", Position = Vector3.new(923, 126, 32852) },
    },
    [3] = {
        { Name = "Castle On The Sea", Position = Vector3.new(-5097.93164, 316.447021, -3142.66602) },
        { Name = "Mansion Cafe", Position = Vector3.new(-12471.1699, 374.9402, -7551.6777) },
        { Name = "Hydra Teleport", Position = Vector3.new(5643.4526, 1013.0858, -340.5103) },
        { Name = "Canvendish Room", Position = Vector3.new(5314.5464, 22.5622, -127.0676) },
        { Name = "Temple of Time", Position = Vector3.new(28310.0234, 14895.1123, 109.4567) },
    }
}

local function getPortalNames(sea)
    local names = {}
    for _, portal in ipairs(ZEN_PORTALS_BY_SEA[tonumber(sea) or getSeaIndex()] or {}) do
        names[#names + 1] = portal.Name
    end
    return names
end

local initialPortalNames = getPortalNames(initialTravelSea)
if not table.find(initialPortalNames, Hub.Settings.SelectedTravelPortal) then
    Hub.Settings.SelectedTravelPortal = initialPortalNames[1]
end
Hub.TravelPortalOptionsSea = initialTravelSea

local travelPortalControl = Tabs.Travel:AddDropdown("SelectedTravelPortal", {
    Title = "Select Portal | Sea " .. tostring(initialTravelSea),
    Description = "Zen Hub requestEntrance destinations for the current Sea.",
    Values = initialPortalNames,
    Default = Hub.Settings.SelectedTravelPortal,
    Callback = function(value)
        Hub.Settings.SelectedTravelPortal = value
    end
})
Hub.TravelPortalDropdown = travelPortalControl

Tabs.Travel:AddButton({
    Title = "Request Entrance",
    Description = "Use the selected official game portal entrance.",
    ButtonText = "Teleport through selected portal",
    Callback = function()
        local sea = getSeaIndex()
        local selected = Hub.Settings.SelectedTravelPortal
        local portal
        for _, entry in ipairs(ZEN_PORTALS_BY_SEA[sea] or {}) do
            if entry.Name == selected then portal = entry; break end
        end
        if not portal then
            notify("Portal Travel", "Choose a portal available in your current Sea first.", 5)
            return
        end
        setStatus("Portal Travel | requesting " .. portal.Name)
        local ok, result = pcall(function()
            return CommF:InvokeServer("requestEntrance", portal.Position)
        end)
        if ok then
            notify("Portal Travel", "Entrance request sent: " .. portal.Name, 4)
            setStatus("Portal Travel | " .. portal.Name .. " request sent | " .. tostring(result))
        else
            notify("Portal Travel", "Request failed: " .. tostring(result), 6)
            setStatus("Portal Travel | failed: " .. tostring(result))
        end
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

-- Keep Travel selectors synchronized with the live current-Sea location folder.
local function updateTravelDropdown(wrapper, values, selected, title)
    local native = wrapper and wrapper.Native
    if native then
        local setOptions = getMethod(native, "SetOptions")
        if setOptions then
            local ok, err = pcall(setOptions, native, values, true)
            if not ok then warn("[MinhDZ Hub] Travel SetOptions failed: " .. tostring(err)) end
        elseif type(native) == "table" then
            pcall(function()
                native.Options = values
                native.Values = values
            end)
        end
        local setValue = getMethod(native, "Set") or getMethod(native, "SetValue")
        if selected and setValue then pcall(setValue, native, selected, true) end
        local titleSetter = getMethod(native, "SetTitle")
        if titleSetter and title then pcall(titleSetter, native, title) end
    end
    if wrapper then wrapper.Value = selected end
end

task.spawn(function()
    while not Hub.Unloading and not Fluent.Unloaded do
        local sea = getSeaIndex()
        local names = getTravelIslandNames()
        local signature = table.concat(names, "|")
        local seaChanged = sea ~= Hub.TravelIslandOptionsSea
        local listChanged = signature ~= Hub.TravelIslandOptionsSignature

        if seaChanged or listChanged then
            local selected = Hub.Settings.SelectedTravelIsland
            if seaChanged or not table.find(names, selected) then
                -- Never silently substitute a random destination after a Sea/map change.
                selected = nil
            end
            Hub.Settings.SelectedTravelIsland = selected
            updateTravelDropdown(Hub.TravelIslandDropdown, makeTravelDropdownOptions(names), selected or NO_TRAVEL_ISLAND, "Select Travelling | Sea " .. tostring(sea))
            if Hub.TravelTargetParagraph then
                local marker = selected and Hub.GetTravelLocationByName(selected)
                if marker then
                    local p = marker.Position
                    Hub.TravelTargetParagraph:SetDesc(string.format("Selected: %s | exact marker: %.0f, %.0f, %.0f", selected, p.X, p.Y, p.Z))
                else
                    Hub.TravelTargetParagraph:SetDesc("No destination selected. Choose an exact live island marker above.")
                end
            end
            Hub.TravelIslandOptionsSea = sea
            Hub.TravelIslandOptionsSignature = signature
            setStatus("Travel | refreshed exact island markers for Sea " .. tostring(sea) .. " (" .. tostring(#names) .. " unique markers)")
        end

        local portalNames = getPortalNames(sea)
        local portalSignature = table.concat(portalNames, "|")
        if sea ~= Hub.TravelPortalOptionsSea or portalSignature ~= Hub.TravelPortalOptionsSignature then
            local selectedPortal = Hub.Settings.SelectedTravelPortal
            if not table.find(portalNames, selectedPortal) then selectedPortal = portalNames[1] end
            Hub.Settings.SelectedTravelPortal = selectedPortal
            updateTravelDropdown(Hub.TravelPortalDropdown, portalNames, selectedPortal, "Select Portal | Sea " .. tostring(sea))
            Hub.TravelPortalOptionsSea = sea
            Hub.TravelPortalOptionsSignature = portalSignature
        end
        task.wait(1)
    end
end)

Tabs.Settings:AddParagraph({
    Title = "Menu Appearance",
    Content = "Resize MinhDZ Hub Next Gen. Use the Zen launcher, the floating Liquid Glass switch, or your configured keyboard shortcut to hide/reopen the menu. Hiding the menu never stops enabled features."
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
    Content = "Click Set Menu Hotkey, then press a key such as LeftControl. The selected key hides/reopens the menu without stopping enabled features. Press Escape while capturing to cancel."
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
        if Hub.HiddenQuestToggle then pcall(function() Hub.HiddenQuestToggle:SetValue(false) end) end
        stopMovement()
        stopHover()
        restoreAllBroughtMobs()
        Hub.ClearFarmTarget()
        notify("MinhDZ Hub Next Gen", "All features stopped", 4)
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

-- Menu access method 2: Liquid Glass floating visibility switch.
Hub.MenuAccess = {
    GlassToggleConnections = {},
    HotkeyCaptureActive = false,
    HotkeyCode = Enum.KeyCode.LeftControl,
    HotkeyParagraph = nil,
    GlassToggleRoot = nil,
}

-- Keep this UI-heavy section in its own function scope. The main chunk was
-- exceeding Luau's 200-local register limit, preventing the entire script
-- from compiling before the window could be created.
Hub.BuildMenuAccessControls = function()
    local menuAccess = Hub.MenuAccess

    -- Some Zen library builds create the ScreenGui lazily when the first tab is added.
    -- Capture those post-CreateWindow layers now, before creating MinhDZ's own overlays.
    local function captureNativeWindowScreens()
        local containers = {}
        pcall(function()
            local playerGui = LocalPlayer:FindFirstChildOfClass("PlayerGui")
            if playerGui then containers[#containers + 1] = playerGui end
        end)
        pcall(function()
            local coreGui = game:GetService("CoreGui")
            if coreGui then containers[#containers + 1] = coreGui end
        end)
        local seen = {}
        for _, gui in ipairs(Window.NativeScreenGuis or {}) do seen[gui] = true end
        for _, container in ipairs(containers) do
            pcall(function()
                for _, descendant in ipairs(container:GetDescendants()) do
                    if descendant:IsA("ScreenGui")
                        and not (Window.NativeScreenGuiSnapshot or {})[descendant]
                        and descendant ~= OverlayGui
                        and descendant.Name ~= "MinhDZHubLiquidGlassToggleGui"
                        and not seen[descendant] then
                        seen[descendant] = true
                        table.insert(Window.NativeScreenGuis, descendant)
                    end
                end
            end)
        end
    end
    captureNativeWindowScreens()

local function resolveMenuHotkey(name)
    if type(name) ~= "string" or name == "" then return Enum.KeyCode.LeftControl end
    local ok, value = pcall(function() return Enum.KeyCode[name] end)
    if ok and typeof(value) == "EnumItem" and value.EnumType == Enum.KeyCode then
        return value
    end
    return Enum.KeyCode.LeftControl
end

menuAccess.HotkeyCode = resolveMenuHotkey(Hub.Settings.MenuHotkey)
Hub.Settings.MenuHotkey = menuAccess.HotkeyCode.Name

menuAccess.HotkeyParagraph = Tabs.Settings:AddParagraph({
    Title = "Keyboard Menu Toggle",
    Content = "Current key: " .. menuAccess.HotkeyCode.Name .. ". Click Set Menu Hotkey, then press the key you want to use."
})

Tabs.Settings:AddButton({
    Title = "Set Menu Hotkey",
    Description = "Click this button, then press one keyboard key. Escape cancels capture.",
    ButtonText = "Capture key",
    Callback = function()
        menuAccess.HotkeyCaptureActive = true
        menuAccess.HotkeyParagraph:SetDesc("Waiting for a key... Press Escape to cancel.")
        notify("Menu Hotkey", "Press the key you want to use. Escape cancels.", 4)
    end
})

Tabs.Settings:AddButton({
    Title = "Reset Menu Hotkey",
    Description = "Restore LeftControl as the menu visibility shortcut.",
    ButtonText = "Reset to LeftControl",
    Callback = function()
        menuAccess.HotkeyCaptureActive = false
        menuAccess.HotkeyCode = Enum.KeyCode.LeftControl
        Hub.Settings.MenuHotkey = menuAccess.HotkeyCode.Name
        ENV.MinhDZMenuHotkey = menuAccess.HotkeyCode.Name
        menuAccess.HotkeyParagraph:SetDesc("Current key: " .. menuAccess.HotkeyCode.Name)
        notify("Menu Hotkey", "Shortcut reset to LeftControl.", 3)
    end
})

menuHotkeyConnection = UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if input.UserInputType ~= Enum.UserInputType.Keyboard then return end
    if Hub.Unloading then return end

    if menuAccess.HotkeyCaptureActive then
        if input.KeyCode == Enum.KeyCode.Escape then
            menuAccess.HotkeyCaptureActive = false
            menuAccess.HotkeyParagraph:SetDesc("Key capture cancelled. Current key: " .. menuAccess.HotkeyCode.Name)
            return
        end
        if input.KeyCode == Enum.KeyCode.Unknown then return end
        menuAccess.HotkeyCode = input.KeyCode
        Hub.Settings.MenuHotkey = menuAccess.HotkeyCode.Name
        ENV.MinhDZMenuHotkey = menuAccess.HotkeyCode.Name
        menuAccess.HotkeyCaptureActive = false
        menuAccess.HotkeyParagraph:SetDesc("Current key: " .. menuAccess.HotkeyCode.Name)
        notify("Menu Hotkey", "Menu shortcut set to " .. menuAccess.HotkeyCode.Name .. ".", 4)
        return
    end

    if UserInputService:GetFocusedTextBox() then return end
    if input.KeyCode == menuAccess.HotkeyCode then
        Window:Minimize()
    end
end)

-- This is the second visible toggle. It lives in the overlay layer, so it remains
-- available after the main Zen window is closed.
do
    local TweenService = game:GetService("TweenService")
    local glassGui = Instance.new("ScreenGui")
    glassGui.Name = "MinhDZHubLiquidGlassToggleGui"
    glassGui.ResetOnSpawn = false
    glassGui.IgnoreGuiInset = true
    glassGui.DisplayOrder = 2000000
    glassGui.ZIndexBehavior = Enum.ZIndexBehavior.Global
    glassGui.Enabled = true
    glassGui.Parent = LocalPlayer:WaitForChild("PlayerGui")
    menuAccess.GlassGui = glassGui

    local old = glassGui:FindFirstChild("MinhDZHubLiquidGlassToggle")
    if old then old:Destroy() end

    local main = Instance.new("Frame")
    main.Name = "MinhDZHubLiquidGlassToggle"
    main.Size = UDim2.fromOffset(142, 62)
    main.AnchorPoint = Vector2.new(1, 0.5)
    main.Position = UDim2.new(1, -24, 0.65, 0)
    main.BackgroundTransparency = 1
    main.Active = true
    main.Visible = true
    main.ZIndex = 20
    main.Parent = glassGui
    menuAccess.GlassToggleRoot = main

    local label = Instance.new("TextLabel")
    label.Name = "Caption"
    label.Size = UDim2.fromOffset(78, 30)
    label.Position = UDim2.fromOffset(0, 16)
    label.BackgroundTransparency = 1
    label.Text = "MINHDZ MENU"
    label.TextColor3 = Color3.fromRGB(245, 247, 250)
    label.TextSize = 11
    label.Font = Enum.Font.GothamSemibold
    label.TextXAlignment = Enum.TextXAlignment.Center
    label.ZIndex = 21
    label.Parent = main

    local sprites = {
        Id = "rbxassetid://77297718671545",
        MirroredId = "rbxassetid://92258969882244",
        Size = Vector2.new(102, 128),
        Total = 80,
        Cols = 10
    }
    local TRACK_W, TRACK_H = 56, 28
    local KNOB_W, KNOB_H = 28, 28
    local STRETCH_W = 40
    local COLOR_ON = Color3.fromRGB(0, 190, 100)
    local COLOR_OFF = Color3.fromRGB(210, 60, 70)

    local track = Instance.new("Frame")
    track.Name = "Track"
    track.Size = UDim2.fromOffset(TRACK_W, TRACK_H)
    track.Position = UDim2.fromOffset(82, 17)
    track.BackgroundColor3 = COLOR_ON
    track.BorderSizePixel = 0
    track.Active = true
    track.ZIndex = 21
    track.Parent = main
    track.Visible = true
    Instance.new("UICorner", track).CornerRadius = UDim.new(1, 0)
    local outline = Instance.new("UIStroke")
    outline.Color = Color3.fromRGB(255, 255, 255)
    outline.Transparency = 0.9
    outline.Thickness = 1
    outline.Parent = track

    local knob = Instance.new("Frame")
    knob.Name = "Knob"
    knob.Size = UDim2.fromOffset(KNOB_W, KNOB_H)
    knob.Position = UDim2.new(1, -KNOB_W, 0.5, 0)
    knob.AnchorPoint = Vector2.new(0, 0.5)
    knob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
    knob.BorderSizePixel = 0
    knob.ClipsDescendants = true
    knob.ZIndex = 22
    knob.Parent = track
    Instance.new("UICorner", knob).CornerRadius = UDim.new(1, 0)

    local glass = Instance.new("ImageLabel")
    glass.Name = "GlassSprite"
    glass.Size = UDim2.fromScale(1, 1)
    glass.BackgroundTransparency = 1
    glass.ImageTransparency = 1
    glass.ZIndex = 23
    glass.Parent = knob
    Instance.new("UICorner", glass).CornerRadius = UDim.new(1, 0)

    local hitbox = Instance.new("TextButton")
    hitbox.Name = "Hitbox"
    hitbox.Size = UDim2.new(1, 20, 1, 20)
    hitbox.Position = UDim2.new(0, -10, 0.5, -10)
    hitbox.BackgroundTransparency = 1
    hitbox.Text = ""
    hitbox.Active = true
    hitbox.AutoButtonColor = false
    hitbox.ZIndex = 24
    hitbox.Parent = track

    local currentT = 1
    local visualToken = 0
    local dragging = false
    local dragStartX = 0
    local dragStartT = 1
    local hasDragged = false

    local function frameFor(t)
        t = math.clamp(t, 0, 1)
        local frame
        if t <= 0.4 then
            frame = math.floor((t / 0.4) * (sprites.Total - 1))
        elseif t < 0.6 then
            frame = sprites.Total - 1
        else
            frame = math.floor(((t - 0.6) / 0.4) * (sprites.Total - 1))
        end
        frame = math.clamp(frame, 0, sprites.Total - 1)
        local mirrored = t >= 0.6
        if mirrored then frame = (sprites.Total - 1) - frame end
        return mirrored and sprites.MirroredId or sprites.Id,
            Vector2.new((frame % sprites.Cols) * sprites.Size.X, math.floor(frame / sprites.Cols) * sprites.Size.Y)
    end

    local function applyT(t)
        currentT = math.clamp(t, 0, 1)
        local imageId, offset = frameFor(currentT)
        glass.Image = imageId
        glass.ImageRectSize = sprites.Size
        glass.ImageRectOffset = offset
        local x = (TRACK_W - KNOB_W) * currentT
        knob.Position = UDim2.new(0, x, 0.5, 0)
    end

    local function animateTo(open)
        visualToken = visualToken + 1
        local token = visualToken
        local goal = open and 1 or 0
        local colour = open and COLOR_ON or COLOR_OFF
        pcall(function()
            TweenService:Create(track, TweenInfo.new(0.2, Enum.EasingStyle.Quad), { BackgroundColor3 = colour }):Play()
        end)
        task.spawn(function()
            while token == visualToken and math.abs(currentT - goal) > 0.005 do
                applyT(currentT + (goal - currentT) * 0.3)
                task.wait()
            end
            if token == visualToken then applyT(goal) end
        end)
    end

    GlassToggleController = {
        IsOpen = true,
        SetState = function(self, open)
            self.IsOpen = open == true
            animateTo(self.IsOpen)
        end
    }
    menuAccess.GlassToggleController = GlassToggleController
    applyT(1)

    table.insert(menuAccess.GlassToggleConnections, hitbox.InputBegan:Connect(function(input)
        if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then return end
        dragging = true
        hasDragged = false
        dragStartX = input.Position.X
        dragStartT = currentT
        pcall(function()
            TweenService:Create(knob, TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
                Size = UDim2.fromOffset(STRETCH_W, KNOB_H)
            }):Play()
            TweenService:Create(knob, TweenInfo.new(0.15), { BackgroundTransparency = 1 }):Play()
            TweenService:Create(glass, TweenInfo.new(0.15), { ImageTransparency = 0 }):Play()
        end)
    end))

    table.insert(menuAccess.GlassToggleConnections, UserInputService.InputChanged:Connect(function(input)
        if not dragging then return end
        if input.UserInputType ~= Enum.UserInputType.MouseMovement and input.UserInputType ~= Enum.UserInputType.Touch then return end
        local deltaX = input.Position.X - dragStartX
        if math.abs(deltaX) > 3 then hasDragged = true end
        if hasDragged then applyT(dragStartT + deltaX / (TRACK_W - KNOB_W)) end
    end))

    local suppressActivatedUntil = 0
    local function finishGlassDrag()
        dragging = false
        pcall(function()
            TweenService:Create(knob, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
                Size = UDim2.fromOffset(KNOB_W, KNOB_H)
            }):Play()
            TweenService:Create(knob, TweenInfo.new(0.15), { BackgroundTransparency = 0 }):Play()
            TweenService:Create(glass, TweenInfo.new(0.15), { ImageTransparency = 1 }):Play()
        end)
        if hasDragged then
            local nextOpen = currentT > 0.5
            suppressActivatedUntil = os.clock() + 0.25
            hasDragged = false
            Window:Minimize(not nextOpen)
        end
    end

    table.insert(menuAccess.GlassToggleConnections, UserInputService.InputEnded:Connect(function(input)
        if not dragging then return end
        if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then return end
        finishGlassDrag()
    end))

    table.insert(menuAccess.GlassToggleConnections, hitbox.Activated:Connect(function()
        if dragging and hasDragged then return end
        if os.clock() < suppressActivatedUntil then return end
        Window:Minimize(GlassToggleController.IsOpen)
    end))

    task.spawn(function()
        while not Hub.Unloading and menuAccess.GlassToggleController do
            local nativeVisible = readNativeWindowVisibility()
            if nativeVisible ~= nil then
                Window.Minimized = not nativeVisible
                Window.Root.Visible = nativeVisible
                if GlassToggleController.IsOpen ~= nativeVisible then
                    GlassToggleController:SetState(nativeVisible)
                end
            end
            task.wait(0.25)
        end
    end)
end
end -- Hub.BuildMenuAccessControls

Hub.BuildMenuAccessControls()
Hub.BuildMenuAccessControls = nil

-- Legacy Zen Secret Quest controls adapted to MinhDZ's existing tab adapter.
local function makeHiddenQuestUIAdapter(tab)
    local api = {}
    local controlIndex = 0

    function api:AddSection(title)
        return tab:CreateSection(tostring(title or "Hidden Quest"))
    end

    function api:AddParagraph(title, content)
        local config
        if type(title) == "table" then
            config = title
        else
            config = { Name = title, Content = content }
        end
        return tab:AddParagraph({
            Title = tostring(config.Title or config.Name or "Information"),
            Content = tostring(config.Content or config.Description or "")
        })
    end

    local function attachDescriptionSetter(control)
        if not control then return control end
        function control:SetDesc(value)
            value = tostring(value or "")
            self.Description = value
            local native = self.Native
            local setter = getMethod(native, "SetDesc") or getMethod(native, "SetDescription")
            if setter then
                pcall(setter, native, value)
            elseif type(native) == "table" then
                pcall(function() native.Description = value end)
            end
            return self
        end
        return control
    end

    function api:AddToggle(config)
        config = config or {}
        controlIndex = controlIndex + 1
        local control = tab:AddToggle("HiddenQuestToggle_" .. tostring(controlIndex), {
            Title = tostring(config.Title or config.Name or ("Hidden Quest Toggle " .. controlIndex)),
            Description = tostring(config.Description or ""),
            Default = config.Default == true,
            Callback = config.Callback
        })
        return attachDescriptionSetter(control)
    end

    function api:AddDropdown(config)
        config = config or {}
        controlIndex = controlIndex + 1
        local control = tab:AddDropdown("HiddenQuestDropdown_" .. tostring(controlIndex), {
            Title = tostring(config.Title or config.Name or ("Hidden Quest Dropdown " .. controlIndex)),
            Description = tostring(config.Description or ""),
            Values = config.Values or config.Options or {},
            Default = config.Default,
            Callback = config.Callback
        })
        return attachDescriptionSetter(control)
    end

    function api:AddButton(config)
        config = config or {}
        return tab:AddButton({
            Title = tostring(config.Title or config.Name or "Action"),
            Description = tostring(config.Description or ""),
            ButtonText = tostring(config.ButtonText or config.Name or config.Title or "Action"),
            Callback = config.Callback
        })
    end

    return api
end

-- Build all Hidden Quest controls before starting the large First Sea quest engine.
-- This guarantees the tab is populated even if a game module/remote is unavailable.
Hub.HiddenQuestPendingSettings = Hub.HiddenQuestPendingSettings or {}
Hub.HiddenQuestPendingSelection = Hub.HiddenQuestPendingSelection or {}
Hub.CreateHiddenQuestShell = function(UI)
    local ui = {
        Syncing = false,
        QuestRows = {},
        SettingToggles = {},
    }
    Hub.HiddenQuestUI = ui

    UI:AddSection("Secret Quest Status")
    ui.ProgressPara = UI:AddParagraph("Progress", "00 / 40")
    ui.CurrentPara = UI:AddParagraph("Current Quest", "No active quest")
    ui.StepPara = UI:AddParagraph("Current Step", "Waiting for the First Sea quest engine")
    ui.StatusPara = UI:AddParagraph("Status", "Interface ready | initializing quest engine")

    local function setControlSilently(control, value)
        ui.Syncing = true
        pcall(function()
            if control and type(control.SetValue) == "function" then control:SetValue(value) end
        end)
        ui.Syncing = false
    end

    local function updateSelection(name, enabled)
        if ui.Syncing then return end
        local order = table.clone(Hub.HiddenQuestPendingSelection or {})
        local index = table.find(order, name)
        if enabled and not index then
            order[#order + 1] = name
        elseif not enabled and index then
            table.remove(order, index)
        end
        Hub.HiddenQuestPendingSelection = order
        if Hub.HiddenQuestApplySelection then
            pcall(Hub.HiddenQuestApplySelection, order)
        end
        if ui.SelectionPara then
            ui.SelectionPara:SetDesc(#order > 0 and (tostring(#order) .. " quest(s) queued in order.") or "Automatic mode is active. Select quests to create a custom order.")
        end
    end

    UI:AddSection("Auto Secret Quest")
    ui.AutoToggle = UI:AddToggle({
        Name = "Auto Secret Quest",
        Description = "First Sea only. Starts the original Zen Secret Quest progression engine.",
        Default = Hub.HiddenQuestPendingEnabled == true,
        Callback = function(value)
            if ui.Syncing then return end
            value = value == true
            Hub.HiddenQuestPendingEnabled = value
            if Hub.HiddenQuestApplyAutomation then
                local ok, result = pcall(Hub.HiddenQuestApplyAutomation, value)
                if not ok or result == false then
                    setControlSilently(ui.AutoToggle, false)
                    Hub.HiddenQuestPendingEnabled = false
                end
            end
        end,
    })
    Hub.HiddenQuestToggle = ui.AutoToggle

    ui.WeaponDropdown = UI:AddDropdown({
        Name = "Select Weapon",
        Options = { "Melee", "Sword" },
        Default = Hub.HiddenQuestPendingSettings["Select Weapon"] or "Melee",
        Callback = function(value)
            if ui.Syncing then return end
            if value == "Melee" or value == "Sword" then
                Hub.HiddenQuestPendingSettings["Select Weapon"] = value
                if Hub.HiddenQuestApplySetting then pcall(Hub.HiddenQuestApplySetting, "Select Weapon", value) end
            end
        end,
    })
    ui.TeamDropdown = UI:AddDropdown({
        Name = "Select Team",
        Options = { "Marines", "Pirates" },
        Default = Hub.HiddenQuestPendingSettings["Select Team"] or Hub.Settings.PreferredTeam or "Marines",
        Callback = function(value)
            if ui.Syncing then return end
            if value == "Marines" or value == "Pirates" then
                Hub.HiddenQuestPendingSettings["Select Team"] = value
                if Hub.HiddenQuestApplySetting then pcall(Hub.HiddenQuestApplySetting, "Select Team", value) end
            end
        end,
    })

    UI:AddSection("Secret Quest Settings")
    local settings = {
        { Name = "Portal Travel", Key = "Use Portal Fruit Teleport", Default = false, Description = "Use Portal C for eligible distant First Sea quest locations." },
        { Name = "Anti AFK", Key = "Anti AFK", Default = true, Description = "Keep the game session active while quest automation runs." },
        { Name = "Auto Turn On Buso", Key = "Auto Turn On Buso", Default = true },
        { Name = "Auto Turn On Observation", Key = "Auto Turn On Observation", Default = true },
        { Name = "Auto Turn On V3", Key = "Auto Turn On V3", Default = true },
        { Name = "Auto Turn On V4", Key = "Auto Turn On V4", Default = true },
    }
    for _, item in ipairs(settings) do
        local settingKey = item.Key
        local settingName = item.Name
        local settingDescription = item.Description or ""
        local settingDefault = item.Default
        if Hub.HiddenQuestPendingSettings[settingKey] ~= nil then
            settingDefault = Hub.HiddenQuestPendingSettings[settingKey] == true
        end
        ui.SettingToggles[settingKey] = UI:AddToggle({
            Name = settingName,
            Description = settingDescription,
            Default = settingDefault,
            Callback = function(value)
                if ui.Syncing then return end
                value = value == true
                Hub.HiddenQuestPendingSettings[settingKey] = value
                if Hub.HiddenQuestApplySetting then pcall(Hub.HiddenQuestApplySetting, settingKey, value) end
            end,
        })
    end

    UI:AddSection("Secret Quest Selection")
    ui.SelectionPara = UI:AddParagraph("Selection", "Automatic mode is active. Select quests below to create a custom order.")
    UI:AddButton({
        Name = "Select All Quests",
        Callback = function()
            local all = {}
            for _, row in ipairs(ui.QuestRows) do all[#all + 1] = row.name end
            Hub.HiddenQuestPendingSelection = all
            for _, row in ipairs(ui.QuestRows) do setControlSilently(row.toggle, true) end
            if Hub.HiddenQuestApplySelection then pcall(Hub.HiddenQuestApplySelection, all) end
            ui.SelectionPara:SetDesc(tostring(#all) .. " quest(s) queued in selection order.")
        end,
    })
    UI:AddButton({
        Name = "Clear Selection (Automatic Mode)",
        Callback = function()
            Hub.HiddenQuestPendingSelection = {}
            for _, row in ipairs(ui.QuestRows) do setControlSilently(row.toggle, false) end
            if Hub.HiddenQuestApplySelection then pcall(Hub.HiddenQuestApplySelection, {}) end
            ui.SelectionPara:SetDesc("Automatic mode is active. Select quests below to create a custom order.")
        end,
    })

    -- This catalog mirrors the 39 quest definitions in the supplied Zen source.
    -- The engine later replaces each row.definition with its live quest definition.
    local catalog = {
        { "Jungle", "Banana Tree" },
        { "Frozen Village", "Frozen Defense" },
        { "Magma Village", "One Last Eruption" },
        { "Fountain", "Fountain Wire Repair" },
        { "Marine Fortress", "Fortress Under Fire" },
        { "SkyArea2", "The Tyrant Awakens" },
        { "SkyArea2", "Echoes Through the Clouds" },
        { "Underwater City", "Pearl of the Deep" },
        { "Pirate Village", "Chef's Kiss" },
        { "Prison", "Lever Jailbreak" },
        { "Prison", "Escape from Alcatraz" },
        { "Prison", "Don Megalo" },
        { "Magma Village", "Magma Ore Extraction" },
        { "Frozen Village", "Snowman" },
        { "Marine Fortress", "Battle Plans" },
        { "Colosseum", "Crowd Favorite" },
        { "SkyArea2", "Temple Intel" },
        { "Pirate Village", "Tavern Brawl" },
        { "Fountain", "Sewer Gangs" },
        { "Jungle", "The Thieving Monkey" },
        { "Underwater City", "Fishman Karate" },
        { "Underwater City", "Beyond the Bubble" },
        { "Magma Village", "Evil Slimes" },
        { "Sky", "Unexpected Guest" },
        { "Sky", "The Clown's Jewels" },
        { "Sky", "Electric Fighting Teacher" },
        { "Fountain", "Fountain Pipe Repair" },
        { "Colosseum", "King's Apprentice" },
        { "Colosseum", "Legendary Creator Statues" },
        { "Marine Fortress", "Fortress Flagpole" },
        { "Frozen Village", "Breaking the Ice" },
        { "Middle Town", "Early Access" },
        { "Middle Town", "Lookout" },
        { "Middle Town", "X Marks The Spot" },
        { "Pirate Village", "Windmill Maintenance" },
        { "Jungle", "Zipline Repair" },
        { "Desert", "Archaeologist's Tablet" },
        { "Desert", "Rescue Hasan" },
        { "Desert", "Prickly Harvest" },
    }
    local islandAliases = {
        Fountain = "Fountain City",
        SkyArea2 = "Upper Skylands",
        Sky = "Upper Skylands",
    }
    local islandOrder = {
        ["Middle Town"] = 1, ["Jungle"] = 2, ["Pirate Village"] = 3,
        ["Desert"] = 4, ["Frozen Village"] = 5, ["Marine Fortress"] = 6,
        ["Lower Skylands"] = 7, ["Prison"] = 8, ["Colosseum"] = 9,
        ["Magma Village"] = 10, ["Underwater City"] = 11,
        ["Upper Skylands"] = 12, ["Fountain City"] = 13,
    }
    local rows = {}
    for _, item in ipairs(catalog) do
        rows[#rows + 1] = {
            definition = { Island = item[1], Name = item[2] },
            name = item[2],
            island = islandAliases[item[1]] or item[1],
        }
    end
    rows[#rows + 1] = { name = "The Finale", island = "Finale", finale = true, definition = { Name = "The Finale", Island = "Finale" } }
    table.sort(rows, function(a, b)
        local ai, bi = islandOrder[a.island] or 99, islandOrder[b.island] or 99
        if ai ~= bi then return ai < bi end
        if a.island ~= b.island then return a.island < b.island end
        return a.name < b.name
    end)

    local lastIsland
    for _, row in ipairs(rows) do
        if row.island ~= lastIsland then
            lastIsland = row.island
            UI:AddSection("Secret Quest - " .. tostring(row.island))
        end
        local rowName = row.name
        local rowIsland = row.island
        local queued = table.find(Hub.HiddenQuestPendingSelection, rowName) ~= nil
        local control = {
            name = rowName,
            island = rowIsland,
            definition = row.definition,
        }
        control.toggle = UI:AddToggle({
            Name = rowName,
            Description = queued and "QUEUED" or "",
            Default = queued,
            Callback = function(value)
                updateSelection(rowName, value == true)
            end,
        })
        ui.QuestRows[#ui.QuestRows + 1] = control
    end
    UI:AddSection("Hidden Quest Engine")
    ui.RetryButton = UI:AddButton({
        Name = "Retry Hidden Quest Initialization",
        Description = "Use this if the First Sea quest engine reports an initialization error.",
        Callback = function()
            if Hub.StartHiddenQuestEngine then
                Hub.StartHiddenQuestEngine()
            elseif ui.StatusPara then
                ui.StatusPara:SetDesc("Quest engine startup function is not ready yet. Wait a moment and retry.")
            end
        end,
    })
    ui.StatusPara:SetDesc("40 quest entries loaded | controls are available | waiting for First Sea engine")
    return ui
end

local hiddenShellOk, hiddenShellResult = xpcall(function()
    return Hub.CreateHiddenQuestShell(makeHiddenQuestUIAdapter(Tabs.HiddenQuest))
end, function(err)
    return debug and debug.traceback and debug.traceback(tostring(err), 2) or tostring(err)
end)
if hiddenShellOk then
    Hub.HiddenQuestUIReady = true
    print("[MinhDZ Hub Next Gen] Hidden Quest controls created: " .. tostring(#(hiddenShellResult.QuestRows or {})) .. " quest entries")
else
    Hub.HiddenQuestUIReady = false
    warn("[MinhDZ Hub Next Gen][Hidden Quest UI] " .. tostring(hiddenShellResult))
    pcall(function()
        Tabs.HiddenQuest:AddSection("Hidden Quest Diagnostics")
        Tabs.HiddenQuest:AddParagraph({ Title = "UI initialization error", Content = tostring(hiddenShellResult):sub(1, 600) })
        Tabs.HiddenQuest:AddButton({ Title = "Retry UI build", Callback = function()
            if Hub.CreateHiddenQuestShell then
                local ok, result = pcall(Hub.CreateHiddenQuestShell, makeHiddenQuestUIAdapter(Tabs.HiddenQuest))
                Hub.HiddenQuestUIReady = ok
                if ok then Hub.HiddenQuestUI = result end
            end
        end })
    end)
end
if hiddenShellOk then
    Hub.CreateHiddenQuestShell = nil
end

-- Full First Sea Hidden Quest engine from the supplied Zen source, with its own
-- compatibility environment so legacy helper globals cannot replace MinhDZ APIs.
-- Secret Quest tab (First Sea secret quest automation)
local function SecretQuestInit(UI)
if Hub.Unloading then return nil end
-- First Sea Secret Quest Automation
-- Standalone build: automatic progression, manual quest ordering, progress tracking,
-- prerequisite handling, movement support, and saved settings.
-- Set SCRIPT_URL below to the published raw URL to enable reloads after server hops.

local sharedEnv = (type(getgenv) == "function" and getgenv()) or _G
local currentJobId = tostring(game.JobId)

-- A previous build could remain stuck before creating its UI while holding this
-- same-server lock. The parent hub unloads the previous runtime first; clear only
-- this hub's stale lock so v37 can initialize and build the controls.
if sharedEnv.MinhDZHiddenQuestJobLock == currentJobId then
    local staleHub = previousHub
    local staleRuntime = staleHub and staleHub.HiddenQuestRuntime
    if staleRuntime then
        staleRuntime.Shutdown = true
        for _, connection in ipairs(staleRuntime.Connections or {}) do
            pcall(function() connection:Disconnect() end)
        end
        for _, key in ipairs({ "SteppedConnection", "IdledConnection", "FishingConnection" }) do
            local connection = staleRuntime[key]
            if connection then pcall(function() connection:Disconnect() end) end
        end
        local proxy = staleRuntime.MoveState and staleRuntime.MoveState.Proxy
        if proxy and proxy.Parent then pcall(function() proxy:Destroy() end) end
    end
    sharedEnv.MinhDZHiddenQuestLoaded = false
    sharedEnv.MinhDZHiddenQuestJobLock = nil
end

sharedEnv.MinhDZHiddenQuestJobLock = currentJobId
sharedEnv.MinhDZHiddenQuestLoaded = true
sharedEnv.MinhDZHiddenQuestJobId = currentJobId

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local VirtualInputManager = game:GetService("VirtualInputManager")
local VirtualUser = game:GetService("VirtualUser")
local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local TeleportService = game:GetService("TeleportService")
local Lighting = game:GetService("Lighting")

local localPlayer = Players.LocalPlayer
local hiddenRemotes = ReplicatedStorage:WaitForChild("Remotes", 10)
local CommF = hiddenRemotes and hiddenRemotes:WaitForChild("CommF_", 10)
if not CommF then
    error("Hidden Quest could not initialize: ReplicatedStorage.Remotes.CommF_ was not available within 10 seconds")
end

getgc = getgc or function() return {} end
islclosure = islclosure or function() return false end
getupvalues = getupvalues or (debug and debug.getupvalues) or function() return {} end
getconnections = getconnections or function() return {} end

-- Runtime and saved preferences
local Runtime = {
    Version = "1.0.0",
    Enabled = false,
    Shutdown = false,
    Mode = "IDLE",
    Step = "Idle",
    Status = "Ready",
    LastNotice = "",
    CurrentTween = nil,
    TweenGoal = nil,
    LastMeaningfulProgress = tick(),
    LastSoftRecovery = 0,
    LastSignature = "",
    FinaleLastRequest = 0,
    XMark = { treeSince = nil, hits = 0, lastHit = 0 },
    Connections = {},
}
Hub.HiddenQuestRuntime = Runtime

local function trackRuntimeConnection(connection)
    if connection then
        if Runtime.Shutdown then
            pcall(function() connection:Disconnect() end)
        else
            table.insert(Runtime.Connections, connection)
        end
    end
    return connection
end

local SETTINGS_DIR = "MinhDZHiddenQuest"
local SETTINGS_FILE = SETTINGS_DIR .. "/settings_" .. tostring(localPlayer.UserId) .. ".json"
local DEFAULT_TWEEN_SPEED = 200
local SCRIPT_URL = "" -- Set a raw script URL to enable automatic reload after server hops.
local autoExecSetFile

local Settings = {
    ["Auto Secret Quest"] = false,
    ["Select Weapon"] = "Melee",
    ["Select Team"] = (Hub and Hub.Settings and Hub.Settings.PreferredTeam) or "Marines",
    ["Tween Speed"] = DEFAULT_TWEEN_SPEED,
    ["Use Portal Fruit Teleport"] = false,
    ["Hidden Hop Dead Hour"] = true,
    ["Select Bait"] = "Basic Bait",
    ["Anti AFK"] = true,
    ["Auto Turn On Buso"] = true,
    ["Auto Turn On Observation"] = true,
    ["Auto Turn On V3"] = true,
    ["Auto Turn On V4"] = true,
}

local Config = {
    Weapon = Settings["Select Weapon"],
    Raid = { Enabled = false },
}

local function loadSettings()
    if type(isfile) ~= "function" or type(readfile) ~= "function" then
        return
    end

    pcall(function()
        if not isfile(SETTINGS_FILE) then
            return
        end

        local saved = HttpService:JSONDecode(readfile(SETTINGS_FILE))
        if type(saved) ~= "table" then
            return
        end

        for key, value in pairs(saved) do
            if Settings[key] ~= nil then
                Settings[key] = value
            end
        end
    end)

    if Settings["Select Weapon"] ~= "Sword" then
        Settings["Select Weapon"] = "Melee"
    end
    if Settings["Select Team"] ~= "Pirates" and Settings["Select Team"] ~= "Marines" then
        Settings["Select Team"] = (Hub and Hub.Settings and Hub.Settings.PreferredTeam) or "Marines"
    end
    Settings["Tween Speed"] = DEFAULT_TWEEN_SPEED
    Config.Weapon = Settings["Select Weapon"]
end

loadSettings()
for key, value in pairs(Hub.HiddenQuestPendingSettings or {}) do
    if Settings[key] ~= nil then Settings[key] = value end
end
if Hub.HiddenQuestPendingEnabled ~= nil then
    Settings["Auto Secret Quest"] = Hub.HiddenQuestPendingEnabled == true
end
Config.Weapon = Settings["Select Weapon"]
Hub.HiddenQuestSettings = Settings
if Hub.HiddenQuestUI then
    local ui = Hub.HiddenQuestUI
    ui.Syncing = true
    pcall(function() ui.AutoToggle:SetValue(Settings["Auto Secret Quest"] == true) end)
    pcall(function() ui.WeaponDropdown:SetValue(Settings["Select Weapon"]) end)
    pcall(function() ui.TeamDropdown:SetValue(Settings["Select Team"]) end)
    for key, control in pairs(ui.SettingToggles or {}) do
        pcall(function() control:SetValue(Settings[key] == true) end)
    end
    ui.Syncing = false
end

local function getQueueOnTeleport()
    local g = (type(getgenv) == "function" and getgenv()) or _G
    return (g and rawget(g, "queue_on_teleport"))
        or (syn and syn.queue_on_teleport)
        or queueonteleport
        or (fluxus and fluxus.queue_on_teleport)
end

autoExecSetFile = function(enabled)
    if not enabled then
        Runtime.AutoExecQueuedJob = nil
        return true
    end

    if type(SCRIPT_URL) ~= "string" or SCRIPT_URL == "" then
        return false
    end
    if Runtime.AutoExecQueuedJob == tostring(game.JobId) then
        return true
    end

    local queue = getQueueOnTeleport()
    if type(queue) ~= "function" then
        return false
    end

    local loader = "task.spawn(function() "
        .. "repeat task.wait(0.5) until game:IsLoaded(); "
        .. "local ok, err = pcall(function() "
        .. "local source = game:HttpGet(" .. string.format("%q", SCRIPT_URL) .. "); "
        .. "local fn, compileError = loadstring(source); "
        .. "if not fn then error(compileError or 'Unable to compile script') end; "
        .. "fn() end); "
        .. "if not ok then warn('[SecretQuest] Reload failed: ' .. tostring(err)) end; "
        .. "end)"

    local ok = pcall(queue, loader)
    if ok then
        Runtime.AutoExecQueuedJob = tostring(game.JobId)
    end
    return ok
end

SaveSettings = function(key, value)
    Settings[key] = value

    pcall(function()
        if type(makefolder) == "function" and type(isfolder) == "function" and not isfolder(SETTINGS_DIR) then
            makefolder(SETTINGS_DIR)
        end
        if type(writefile) == "function" then
            writefile(SETTINGS_FILE, HttpService:JSONEncode(Settings))
        end
    end)

    if key == "Auto Secret Quest" then
        pcall(autoExecSetFile, value == true)
    end
end

if Settings["Auto Secret Quest"] then
    pcall(autoExecSetFile, true)
end

QuestLog = function(scope, text)
    print(("[SecretQuest/%s] %s"):format(tostring(scope), tostring(text)))
end

QuestNotify = function(title, text, kind, opts)
    Runtime.LastNotice = tostring(text or "")
    print(("[SecretQuest][%s][%s] %s"):format(tostring(kind or "info"), tostring(title or "AutoQuest"), tostring(text or "")))
end

FormatMagnetTime = function(seconds)
    seconds = math.max(0, math.floor(tonumber(seconds) or 0))
    local m = math.floor(seconds / 60)
    local s = seconds % 60
    return string.format("%02d:%02d", m, s)
end

local teamSelectionAttempted = false
-- Team selection
local function EnsureSelectedTeam(force)
    local current = localPlayer and localPlayer.Team and localPlayer.Team.Name or nil
    if current == "Pirates" or current == "Marines" then
        return true
    end
    if teamSelectionAttempted and not force then
        return false
    end

    teamSelectionAttempted = true
    local ok = pcall(function()
        CommF:InvokeServer("SetTeam", Settings["Select Team"])
    end)
    return ok
end

Hub.HiddenQuestApplySetting = function(key, value)
    if Settings[key] == nil then return false end
    SaveSettings(key, value)
    if key == "Select Weapon" then
        Config.Weapon = value
    elseif key == "Select Team" then
        teamSelectionAttempted = false
        EnsureSelectedTeam(true)
    end
    return true
end

 task.spawn(function()
    task.wait(0.5)
    while not Runtime.Shutdown do
        EnsureSelectedTeam(false)
        task.wait(2)
    end
end)

-- Character movement and travel
local tbl3 = { LastCall = 0 }
local TweenManager = { PauseUntil = 0 }
local MOVE_PROXY_NAME = "SecretQuest_OptimizedTweenPart"
local MoveState = {
    Tween = nil,
    Goal = nil,
    Proxy = nil,
    Active = false,
    Hold = false,
    HoldCFrame = nil,
    HoldWasAnchored = nil,
    Token = 0,
    Root = nil,
}

local function getCharacter()
    local c = localPlayer.Character or localPlayer.CharacterAdded:Wait()
    local hrp = c:WaitForChild("HumanoidRootPart")
    local hum = c:FindFirstChildOfClass("Humanoid") or c:WaitForChild("Humanoid")
    return c, hrp, hum
end

local function getTweenProxy()
    local p = workspace:FindFirstChild(MOVE_PROXY_NAME)
    if p and p:IsA("BasePart") then
        MoveState.Proxy = p
        return p
    end
    p = Instance.new("Part")
    p.Name = MOVE_PROXY_NAME
    p.Size = Vector3.one
    p.Anchored = true
    p.CanCollide = false
    p.CanTouch = false
    p.CanQuery = false
    p.CastShadow = false
    p.Massless = true
    p.Transparency = 1
    p.Parent = workspace
    MoveState.Proxy = p
    return p
end

local HiddenDescendantCache = setmetatable({}, {__mode = "k"})

local function HiddenGetDescendantsCached(root, copyArray)
    if not root then
        return {}
    end
    local entry = HiddenDescendantCache[root]
    if not entry then
        entry = {dirty = true, items = {}}
        HiddenDescendantCache[root] = entry
        pcall(function() trackRuntimeConnection(root.DescendantAdded:Connect(function() entry.dirty = true end)) end)
        pcall(function() trackRuntimeConnection(root.DescendantRemoving:Connect(function() entry.dirty = true end)) end)
    end
    if entry.dirty then
        local ok, descendants = pcall(root.GetDescendants, root)
        entry.items = ok and descendants or {}
        entry.dirty = false
    end
    return copyArray and table.clone(entry.items) or entry.items
end

local function addFloatForce(hrp)
    if not hrp then
        return
    end
    local force = hrp:FindFirstChild("FloatForce")
    if not force then
        force = Instance.new("BodyVelocity")
        force.Name = "FloatForce"
        force.Velocity = Vector3.zero
        force.MaxForce = Vector3.new(100000,100000,100000)
        force.P = 10000
        force.Parent = hrp
    else
        if force.Velocity.Magnitude > 0.01 then
            force.Velocity = Vector3.zero
        end
        local wantedForce = Vector3.new(100000,100000,100000)
        if force.MaxForce ~= wantedForce then
            force.MaxForce = wantedForce
        end
    end
end

local function removeFloatForce()
    local c = localPlayer.Character
    local hrp = c and c:FindFirstChild("HumanoidRootPart")
    if hrp then
        local force = hrp:FindFirstChild("FloatForce")
        if force then pcall(function() force:Destroy() end) end
        pcall(function()
            hrp.AssemblyLinearVelocity = Vector3.zero
            hrp.AssemblyAngularVelocity = Vector3.zero
        end)
    end
end

local NoclipCharacter = nil
local NoclipDescendantConnection = nil
local NoclipLastScan = 0
local NoclipScanInterval = 0.75
local NoclipOriginalCollision = setmetatable({}, {__mode = "k"})

local function disableNoclipPart(part)
    if not part or not part:IsA("BasePart") then
        return
    end
    if NoclipOriginalCollision[part] == nil then
        NoclipOriginalCollision[part] = part.CanCollide
    end
    if part.CanCollide then
        part.CanCollide = false
    end
end

local function clearCharacterNoclip()
    if NoclipDescendantConnection then
        pcall(function() NoclipDescendantConnection:Disconnect() end)
        NoclipDescendantConnection = nil
    end
    for part, original in pairs(NoclipOriginalCollision) do
        if part and part.Parent and original ~= nil then
            pcall(function() part.CanCollide = original end)
        end
    end
    table.clear(NoclipOriginalCollision)
    NoclipCharacter = nil
    NoclipLastScan = 0
end

local function setCharacterNoclip(character)
    if not character then
        return
    end
    if NoclipCharacter ~= character then
        clearCharacterNoclip()
        NoclipCharacter = character
        NoclipLastScan = 0
        NoclipDescendantConnection = character.DescendantAdded:Connect(function(part)
            if not Runtime.Shutdown then task.defer(disableNoclipPart, part) end
        end)
    end
    local now = os.clock()
    if now - NoclipLastScan < NoclipScanInterval then
        return
    end
    NoclipLastScan = now
    for _,part in ipairs(character:GetDescendants()) do
        disableNoclipPart(part)
    end
end

local function stopMove(keepForce)
    MoveState.Token += 1

    local tw = MoveState.Tween
    local holdRoot = MoveState.Root
    local wasHolding = MoveState.Hold
    local previousAnchored = MoveState.HoldWasAnchored

    if wasHolding and holdRoot and holdRoot.Parent then
        pcall(function()
            holdRoot.Anchored = previousAnchored == true
            holdRoot.AssemblyLinearVelocity = Vector3.zero
            holdRoot.AssemblyAngularVelocity = Vector3.zero
        end)
    end

    MoveState.Tween = nil
    Runtime.CurrentTween = nil
    Runtime.TweenGoal = nil
    MoveState.Active = false
    MoveState.Hold = false
    MoveState.HoldCFrame = nil
    MoveState.HoldWasAnchored = nil
    MoveState.Root = nil

    if tw then
        pcall(function()
            tw:Cancel()
            tw:Destroy()
        end)
    end

    if not keepForce then
        removeFloatForce()
    end
end

local function cancelTween()
    stopMove(false)
end

TweenManager.CancelTweenOnly = cancelTween
TweenManager.CancelCurrent = cancelTween
StopTweenNow = cancelTween

local function beginPositionHold(cf)
    stopMove(true)
    local c, hrp, hum = getCharacter()
    if not hrp or not hum or hum.Health <= 0 then
        removeFloatForce()
        return false
    end

    MoveState.Token += 1
    MoveState.Active = true
    MoveState.Hold = true
    MoveState.HoldCFrame = cf or hrp.CFrame
    MoveState.HoldWasAnchored = hrp.Anchored
    MoveState.Root = hrp

    setCharacterNoclip(c)
    hrp.AssemblyLinearVelocity = Vector3.zero
    hrp.AssemblyAngularVelocity = Vector3.zero
    hrp.CFrame = MoveState.HoldCFrame
    hrp.Anchored = true
    return true
end

local function releasePositionHold()
    if MoveState.Hold then
        stopMove(false)
    end
end

Runtime.SteppedConnection = RunService.Stepped:Connect(function()
    if Runtime.Shutdown then return end
    if not MoveState.Active then
        if Settings["Auto Secret Quest"] then
            local c = localPlayer.Character
            if c then
                setCharacterNoclip(c)
            end
        end
        return
    end

    local c = localPlayer.Character
    local hrp = c and c:FindFirstChild("HumanoidRootPart")
    local hum = c and c:FindFirstChildOfClass("Humanoid")
    if not hrp or not hum or hum.Health <= 0 or (MoveState.Root and MoveState.Root ~= hrp) then
        stopMove(false)
        return
    end

    setCharacterNoclip(c)

    if hrp.AssemblyLinearVelocity.Magnitude > 0.01 then
        hrp.AssemblyLinearVelocity = Vector3.zero
    end
    if hrp.AssemblyAngularVelocity.Magnitude > 0.01 then
        hrp.AssemblyAngularVelocity = Vector3.zero
    end

    if MoveState.Hold and MoveState.HoldCFrame then

        if not hrp.Anchored then
            hrp.Anchored = true
        end
        hrp.CFrame = MoveState.HoldCFrame
    elseif MoveState.Proxy and MoveState.Proxy.Parent then
        addFloatForce(hrp)
        hrp.CFrame = MoveState.Proxy.CFrame
    end
end)

local PORTAL_SEA1_POINTS = {
    Colosseum = Vector3.new(-2143.4133, 152.07433, -3025.5461),
    Desert = Vector3.new(1330.683, 103.55368, 4489.306),
    Fountain = Vector3.new(5420.3364, 431.04068, 4396.387),
    Jungle = Vector3.new(-1340.2195, 136.02054, -101.374214),
    ["Marine Fortress"] = Vector3.new(-5180.2383, 281.34344, 4383.0317),
    ["Middle Town"] = Vector3.new(-703.1675, 9.5518875, 1575.1864),
    ["Pirate Village"] = Vector3.new(-807.6621, 27.802052, 4119.3013),
    Prison = Vector3.new(5270.5693, 163.50847, 844.7282),
    Sky = Vector3.new(-4808.769, 721.32635, -2668.8179),
    Snow = Vector3.new(1394.464, 39.044888, -1321.639),
    ["Starter Island"] = Vector3.new(1038.2997, 112.136505, 1287.8345),
    ["Starter Marine"] = Vector3.new(-3096.5193, 231.44356, 2087.5193),
    Underwater = Vector3.new(61147.977, 20.57084, 1366.0984),
    ["Upper Sky"] = Vector3.new(-7950.0366, 5815.6846, -1968.3374),
    Volcano = Vector3.new(-5513.9785, 64.494316, 8577.4),
}

local function getPortalTool()
    local character = localPlayer.Character
    return (character and character:FindFirstChild("Portal-Portal"))
        or localPlayer.Backpack:FindFirstChild("Portal-Portal")
end

local function isPortalFruitReady()
    local data = localPlayer:FindFirstChild("Data")
    local devilFruit = data and data:FindFirstChild("DevilFruit")
    if not devilFruit or devilFruit.Value ~= "Portal-Portal" then
        return false
    end

    local tool = getPortalTool()
    if not tool then
        return false
    end

    local level = tool:FindFirstChild("Level")
    if level and tonumber(level.Value) and tonumber(level.Value) <= 200 then
        return false
    end

    local character = localPlayer.Character
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    if humanoid and tool.Parent ~= character then
        pcall(function() humanoid:EquipTool(tool) end)
        return false
    end

    local main = localPlayer.PlayerGui:FindFirstChild("Main")
    local skills = main and main:FindFirstChild("Skills")
    local fruitSkills = skills and skills:FindFirstChild("Portal-Portal")
    local cSkill = fruitSkills and fruitSkills:FindFirstChild("C")
    if not cSkill or not cSkill:IsA("Frame") then
        return false
    end

    local title = cSkill:FindFirstChild("Title")
    local cooldown = cSkill:FindFirstChild("Cooldown")
    if not title or not title:IsA("TextLabel") then
        return false
    end
    if title.TextColor3 ~= Color3.new(1,1,1) then
        return false
    end

    if cooldown and cooldown:IsA("GuiObject") then
        local sz = cooldown.Size
        if sz ~= UDim2.new(0,0,1,-1) and sz ~= UDim2.new(1,0,1,-1) then
            return false
        end
    end
    return true
end

local function activatePortalGateway(destination)
    local tool = getPortalTool()
    local character = localPlayer.Character
    local hrp = character and character:FindFirstChild("HumanoidRootPart")
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    if not tool or not humanoid or not hrp then
        return false
    end

    beginPositionHold(hrp.CFrame)

    if tool.Parent ~= character then
        pcall(function() humanoid:EquipTool(tool) end)
        task.wait(0.15)
    end

    local main = localPlayer.PlayerGui:FindFirstChild("Main")
    local gateway = main and main:FindFirstChild("Gateway")
    if not gateway then
        releasePositionHold()
        return false
    end

    pcall(function()
        VirtualInputManager:SendKeyEvent(true,"C",false,game)
        task.wait(0.03)
        VirtualInputManager:SendKeyEvent(false,"C",false,game)
    end)

    local deadline = tick()+3
    while not Runtime.Shutdown and not gateway.Visible and tick()<deadline do
        task.wait(0.05)
    end
    if not gateway.Visible then
        releasePositionHold()
        return false
    end

    local mainContent = gateway:FindFirstChild("MainContent")
    local scrolling = mainContent and mainContent:FindFirstChild("ScrollingFrame")
    local button = scrolling and scrolling:FindFirstChild(tostring(destination))
    if not button or not button:IsA("GuiButton") then
        releasePositionHold()
        return false
    end

    local fired = false
    if type(getconnections)=="function" then
        for _,connection in pairs(getconnections(button.MouseButton1Click)) do
            if connection.Function then
                local ok = pcall(connection.Function)
                fired = fired or ok
            end
        end
    end
    if not fired and type(firesignal)=="function" then
        fired = pcall(firesignal,button.MouseButton1Click)
    end

    if not fired then
        releasePositionHold()
        return false
    end

    Runtime.Status = "Portal C locked - waiting for teleport"
    local waitStart = tick()
    local sawTeleporting = false

    while not Runtime.Shutdown and tick() - waitStart < 2.25 do
        if localPlayer:HasTag("Teleporting") then
            sawTeleporting = true
            break
        end

        local currentCharacter = localPlayer.Character
        local currentRoot = currentCharacter and currentCharacter:FindFirstChild("HumanoidRootPart")
        if not currentRoot or currentRoot ~= MoveState.Root then
            break
        end

        task.wait(0.03)
    end

    releasePositionHold()

    if sawTeleporting then
        Runtime.Status = "Portal C teleporting"
    else
        Runtime.Status = "Portal C selection sent"
    end

    return true
end

local function portalFruitTravel(goal,distance)
    if not Settings["Use Portal Fruit Teleport"] or distance<3000 then
        return false
    end
    if tick()<(Runtime.PortalRetryAfter or 0) then
        return false
    end
    if not isPortalFruitReady() then
        return false
    end

    local bestName,bestPoint,bestDistance
    for name,point in pairs(PORTAL_SEA1_POINTS) do
        local d=(goal.Position-point).Magnitude
        if d<=3000 and (not bestDistance or d<bestDistance) then
            bestName,bestPoint,bestDistance=name,point,d
        end
    end
    if not bestName then
        return false
    end

    cancelTween()
    Runtime.Status="Portal C → "..bestName
    local ok=activatePortalGateway(bestName)
    if not ok then
        Runtime.PortalRetryAfter=tick()+3
        return false
    end

    local deadline=tick()+5
    while not Runtime.Shutdown and tick()<deadline do
        task.wait(0.15)
        local c=localPlayer.Character
        local hrp=c and c:FindFirstChild("HumanoidRootPart")
        if hrp and (hrp.Position-bestPoint).Magnitude<500 then
            hrp.AssemblyLinearVelocity=Vector3.zero
            hrp.AssemblyAngularVelocity=Vector3.zero
            Runtime.Status="Portal arrived: "..bestName
            return true
        end
    end

    Runtime.PortalRetryAfter=tick()+4
    Runtime.Status="Portal timeout; fallback Tween"
    return false
end

local function startProxyTween(goal,speed)
    local c,hrp,hum=getCharacter()
    if not hrp or not hum or hum.Health<=0 then
        return false
    end

    local dist=(hrp.Position-goal.Position).Magnitude
    if dist<=5 then
        stopMove(true)
        hrp.CFrame=goal
        hrp.AssemblyLinearVelocity=Vector3.zero
        hrp.AssemblyAngularVelocity=Vector3.zero
        removeFloatForce()
        return true
    end

    if MoveState.Active and not MoveState.Hold and MoveState.Goal and MoveState.Tween
        and (MoveState.Goal.Position-goal.Position).Magnitude<3 then
        return true
    end

    stopMove(true)
    local proxy=getTweenProxy()
    proxy.CFrame=hrp.CFrame

    local token=MoveState.Token+1
    MoveState.Token=token
    MoveState.Active=true
    MoveState.Hold=false
    MoveState.HoldCFrame=nil
    MoveState.Goal=goal
    MoveState.Root=hrp

    addFloatForce(hrp)
    setCharacterNoclip(c)

    local actualSpeed=math.clamp(tonumber(speed) or DEFAULT_TWEEN_SPEED,30,220)
    local duration=math.max(dist/actualSpeed,0.05)
    local tw=TweenService:Create(proxy,TweenInfo.new(duration,Enum.EasingStyle.Linear,Enum.EasingDirection.Out),{CFrame=goal})
    MoveState.Tween=tw
    Runtime.CurrentTween=tw
    Runtime.TweenGoal=goal
    tbl3.LastCall=tick()

    tw.Completed:Connect(function(playback)
        if Runtime.Shutdown or MoveState.Token~=token or MoveState.Tween~=tw then
            return
        end
        local cc=localPlayer.Character
        local root=cc and cc:FindFirstChild("HumanoidRootPart")
        if root and playback==Enum.PlaybackState.Completed then
            root.CFrame=goal
            root.AssemblyLinearVelocity=Vector3.zero
            root.AssemblyAngularVelocity=Vector3.zero
        end
        MoveState.Tween=nil
        Runtime.CurrentTween=nil
        Runtime.TweenGoal=nil
        MoveState.Active=false
        MoveState.Goal=nil
        MoveState.Root=nil
        removeFloatForce()
        pcall(function() tw:Destroy() end)
    end)

    tw:Play()
    return true
end

ToTarget=function(goal,speed)
    if typeof(goal)~="CFrame" then
        return false
    end
    if Runtime.HopInProgress then
        return false
    end
    if tick()<(TweenManager.PauseUntil or 0) then
        return false
    end
    local c,hrp,hum=getCharacter()
    if hum.Health<=0 then
        return false
    end

    if hum.Sit then
        hum.Sit=false
        task.wait()
    end

    local rawDist=(hrp.Position-goal.Position).Magnitude
    if portalFruitTravel(goal,rawDist) then
        return true
    end

    local hereUnder=hrp.Position.X>30000
    local goalUnder=goal.Position.X>30000
    if goalUnder and not hereUnder then
        local stand=Vector3.new(4050,6,-1815)
        if (hrp.Position-stand).Magnitude<=12 then
            cancelTween()
            pcall(function()
                CommF:InvokeServer("requestEntrance",Vector3.new(61163.85,11.6796875,1819.7842))
            end)
            task.wait(1)
            return true
        end
        goal=CFrame.new(stand)
    elseif hereUnder and not goalUnder then
        local stand=Vector3.new(61170,1,1952)
        if (hrp.Position-stand).Magnitude<=12 then
            cancelTween()
            pcall(function()
                CommF:InvokeServer("requestEntrance",Vector3.new(3864.6885,6.74402,-1926.2141))
            end)
            task.wait(1)
            return true
        end
        goal=CFrame.new(stand)
    end

    Runtime.Status="Stable tween "..math.floor((hrp.Position-goal.Position).Magnitude).." studs"
    return startProxyTween(goal,speed)
end

Runtime.WaterWalkOriginalSize = Runtime.WaterWalkOriginalSize or nil

local function ApplyWalkOnWater()
    pcall(function()
        local map = workspace:FindFirstChild("Map")
        local water = map and map:FindFirstChild("WaterBase-Plane")
        if water and water:IsA("BasePart") then
            Runtime.WaterWalkOriginalSize = Runtime.WaterWalkOriginalSize or water.Size
            local targetSize = Vector3.new(1000, 112, 1000)
            if water.Size ~= targetSize then
                water.Size = targetSize
            end
        end
    end)
end

task.spawn(function()
    while not Runtime.Shutdown do
        ApplyWalkOnWater()
        task.wait(0.2)
    end
end)

-- Inventory, equipment, and combat support
local WeaponCache = {}
NameWeapon = function(kind, returnTool)
    local activeFruit = ""
    if kind == "Blox Fruit" then pcall(function() activeFruit = tostring(localPlayer.Data.DevilFruit.Value) end) end

    local function normalizeToolName(value)
        return string.lower((tostring(value or ""):gsub("[%s%-]+", "")))
    end

    local function matches(tool)
        if not tool:IsA("Tool") then
            return false
        end
        if kind ~= "Blox Fruit" then
            return tool.ToolTip == kind
        end
        if tool:FindFirstChild("EatRemote") then
            return false
        end
        if tool.ToolTip == "Blox Fruit" then
            return true
        end
        local toolName = normalizeToolName(tool.Name)
        local fruitName = normalizeToolName(activeFruit)
        return activeFruit ~= "" and (toolName == fruitName or fruitName:sub(1, #toolName) == toolName or toolName:sub(1, #fruitName) == fruitName)
    end

    local function scan(container)
        if not container then
            return nil
        end
        for _, tool in ipairs(container:GetChildren()) do
            if matches(tool) then
                return tool
            end
        end
    end
    local tool = scan(localPlayer.Character) or scan(localPlayer:FindFirstChild("Backpack"))
    if tool then
        return returnTool and tool or tool.Name
    end
    return nil
end

local function equipTool(tool)
    if not tool then
        return nil
    end
    local c, _, hum = getCharacter()
    if tool.Parent ~= c then
        pcall(hum.EquipTool, hum, tool)
        task.wait(0.12)
    end
    return tool
end

local ItemReplicationService, ItemConfig
pcall(function()
    local itemReplicationModule = ReplicatedStorage:FindFirstChild("ItemReplicationService")
        or ReplicatedStorage:WaitForChild("ItemReplicationService", 5)
    local itemConfigModule = ReplicatedStorage:FindFirstChild("ItemConfig")
        or ReplicatedStorage:WaitForChild("ItemConfig", 5)
    if itemReplicationModule and itemConfigModule then
        ItemReplicationService = require(itemReplicationModule)
        ItemConfig = require(itemConfigModule)
    end
end)

SecretQuestGetStoredFruitKeys = function()
    if not ItemReplicationService or not ItemConfig then
        return nil, "inventory_replication_unavailable"
    end
    local ok, stored = pcall(function()
        local out = {}
        local keys = ItemReplicationService.KEYS
        for _, item in ItemReplicationService:GetItems(keys.QUANTITY) do
            if item.Value and item.Value > 0 then
                local okConfig, cfg = pcall(function() return ItemConfig.match(item.ItemId):unwrap() end)
                if okConfig and cfg and cfg.Display and cfg.Display.Category == "Blox Fruit" then
                    local storageKey = cfg.Index and cfg.Index.StorageKey
                    local name = storageKey or cfg.Display.Name or ("ItemId_" .. tostring(item.ItemId))
                    out[tostring(name)] = (out[tostring(name)] or 0) + item.Value
                end
            end
        end
        return out
    end)
    if not ok then
        return nil, "inventory_replication_read_failed"
    end
    return stored
end

GetInventoryItems = function()
    local out = {}
    if ItemReplicationService and ItemConfig then
        local ok = pcall(function()
            local KEYS = ItemReplicationService.KEYS
            for _,it in ItemReplicationService:GetItems(KEYS.QUANTITY) do
                if it.Value and it.Value > 0 then
                    local ok2, cfg = pcall(function() return ItemConfig.match(it.ItemId):unwrap() end)
                    if ok2 and cfg and cfg.Display then
                        local cat = cfg.Display.Category
                        local storage = cfg.Index and cfg.Index.StorageKey
                        local name = cat == "Blox Fruit" and (storage or cfg.Display.Name or ("ItemId_"..it.ItemId)) or (cfg.Display.Name or storage or ("ItemId_"..it.ItemId))
                        local mastery = ItemReplicationService:ReadItem(KEYS.MASTERY, it.ItemId, it.NetworkedUID) or 0
                        table.insert(out, {Name=name,
                            Type=cat,
                            Count=it.Value,
                            Mastery=mastery,
                            ItemId=it.ItemId,
                            UID=it.NetworkedUID
                        })
                    end
                end
            end
        end)
        if ok then
            return out
        end
    end

    for _,container in ipairs({localPlayer.Backpack, localPlayer.Character}) do
        if container then
            for _,tool in ipairs(container:GetChildren()) do
                if tool:IsA("Tool") then
                    table.insert(out, {Name=tool.Name, Type=tool.ToolTip, Count=1})
                end
            end
        end
    end
    return out
end

TakeFruitInventory = function()
    for _,it in ipairs(GetInventoryItems()) do
        if it.Type == "Blox Fruit" then
            return it.Name
        end
    end
end

SizePart = function(model)
    local root = model and model:FindFirstChild("HumanoidRootPart")
    if root then
        pcall(function()
            root.CanCollide = false
            root.Size = Vector3.new(28,28,28)
            root.Transparency = 1
        end)
    end
end
BringMob = function() end

UsedualFlock = function()
    local wanted = Settings["Select Weapon"] == "Sword" and "Sword" or "Melee"
    local tool = NameWeapon(wanted, true)
    if not tool then
        for _,it in ipairs(GetInventoryItems()) do
            if it.Type == wanted then
                pcall(function() CommF:InvokeServer("LoadItem", it.Name) end)
                task.wait(0.25)
                tool = NameWeapon(wanted, true)
                if tool then
                    break
                end
            end
        end
    end
    return equipTool(tool)
end

local Net
pcall(function() Net = require(ReplicatedStorage.Modules.Net) end)
local RegisterAttack = ReplicatedStorage.Modules.Net:FindFirstChild("RE/RegisterAttack")
local RegisterHit
pcall(function() RegisterHit = Net and Net:RemoteEvent("RegisterHit", true) end)

local function SecretQuestEquipSelectedCombatWeapon(category)
    local tool = EquipHiddenWeapon(category or Settings["Select Weapon"], false)
    if not tool and category ~= "Melee" then
        tool = EquipHiddenWeapon("Melee", false)
    end
    if tool then
        return equipTool(tool), "equipped"
    end
    return nil, "weapon_not_available"
end

local function SecretQuestQueueBasicAttack(target)
    if not target or not target.Parent then
        return false, "target_missing"
    end
    local env = (type(getgenv) == "function" and getgenv()) or _G
    if env and type(env.ClickM1) == "function" then
        env.ClickM1(target)
        return true, "basic_attack_queued"
    end
    return false, "basic_attack_handler_unavailable"
end

getgenv().ClickM1 = function(target)
    local tool = UsedualFlock()
    if tool then pcall(function() tool:Activate() end) end
    local root = target and target:FindFirstChild("HumanoidRootPart")
    if root and RegisterAttack and RegisterHit then
        pcall(function() RegisterAttack:FireServer(0.3) end)
        pcall(function() RegisterHit:FireServer(root, {{target, root}}) end)
    elseif type(mouse1click) == "function" then
        pcall(mouse1click)
    end
end

DetectRod = function()
    local c = localPlayer.Character
    local rodData = c and c:FindFirstChild("FishingRodData", true)
    if rodData then
        return rodData.Parent
    end
    for _,tool in ipairs(localPlayer.Backpack:GetChildren()) do
        if tool:FindFirstChild("FishingRodData") then
            return tool
        end
    end
end

local FishingRequest = ReplicatedStorage:FindFirstChild("FishReplicated") and ReplicatedStorage.FishReplicated:FindFirstChild("FishingRequest")
local FishingRemote
pcall(function() FishingRemote = Net and Net:RemoteEvent("FishingRemote", true) end)
local fishingListenerInstalled = false
RunFishingCycle = function()
    local c, hrp = getCharacter()
    local rod = DetectRod()
    if not rod or not FishingRequest then
        return
    end
    if rod.Parent == localPlayer.Backpack then equipTool(rod); task.wait(0.4); return end
    local state = rod:GetAttribute("ServerState")
    if not fishingListenerInstalled and FishingRemote then
        fishingListenerInstalled = true
        Runtime.FishingConnection = trackRuntimeConnection(FishingRemote.OnClientEvent:Connect(function(plr, action)
            if not Runtime.Shutdown and plr == localPlayer and action == "SpawnFishOnBob" and Settings["Auto Secret Quest"] then
                task.spawn(function()
                    task.wait(0.2)
                    pcall(function() FishingRequest:InvokeServer("Catching", true, {fastBite=true}) end)
                    task.wait(1.7)
                    pcall(function() FishingRequest:InvokeServer("Catch",1,1,1) end)
                    pcall(function() FishingRequest:InvokeServer("Catch",1,0,1) end)
                end)
            end
        end))
    end
    if not state or state == "ReeledIn" then
        pcall(function() FishingRequest:InvokeServer("StartCasting") end)
        task.wait(0.35)
        local water = HiddenEvent and HiddenEvent.fishWater or (hrp.Position + hrp.CFrame.LookVector * 60)
        pcall(function() FishingRequest:InvokeServer("CastLineAtLocation", water, 98, true) end)
    elseif state == "Biting" then
        pcall(function() FishingRequest:InvokeServer("Catching", true, {fastBite=true}) end)
    end
end

local ActionHandlers = setmetatable({}, {__mode="k"})

local function FindActionHandler(scriptName, constant)
    local c = localPlayer.Character
    local scriptObj = c and c:FindFirstChild(scriptName)
    if not scriptObj then
        return nil
    end
    if ActionHandlers[scriptObj] then
        return ActionHandlers[scriptObj]
    end
    for _,fn in ipairs(getgc(false)) do
        if type(fn)=="function" and islclosure(fn) then
            local ok, env = pcall(getfenv, fn)
            if ok and type(env)=="table" and rawget(env,"script")==scriptObj then
                local ok2, constants = pcall(debug.getconstants, fn)
                if ok2 then
                    for _,v in ipairs(constants) do
                        if v == constant then ActionHandlers[scriptObj]=fn; return fn end
                    end
                end
            end
        end
    end
end

local function PressGameAction(action, scriptName, constant)
    local fn = FindActionHandler(scriptName, constant)
    if not fn then
        return false
    end
    return pcall(fn, action, Enum.UserInputState.Begin, {UserInputState=Enum.UserInputState.Begin,
        UserInputType=Enum.UserInputType.Keyboard,
        KeyCode=Enum.KeyCode.Unknown
    })
end

local function HasBusoOn()
    local c=localPlayer.Character
    if not c then
        return false
    end
    return c:FindFirstChild("HasBuso") ~= nil or c:FindFirstChild("_BusoLayer1", true) ~= nil
end

local function ObservationOn()
    local blur = Lighting:FindFirstChild("Blur")
    return blur and blur.Enabled or false
end

local function TurnOnV3()
    local c=localPlayer.Character
    local transformed=c and c:FindFirstChild("RaceTransformed")
    if transformed and transformed.Value then
        return
    end
    local ce=ReplicatedStorage.Remotes:FindFirstChild("CommE")
    if ce then pcall(function() ce:FireServer("ActivateAbility") end) end
end

local function TurnOnV4()
    local c=localPlayer.Character
    local energy=c and c:FindFirstChild("RaceEnergy")
    local transformed=c and c:FindFirstChild("RaceTransformed")
    if not energy or energy.Value < 1 or not transformed or transformed.Value then
        return
    end
    local awakening=(c and c:FindFirstChild("Awakening")) or localPlayer.Backpack:FindFirstChild("Awakening")
    if awakening and awakening:FindFirstChild("RemoteFunction") then pcall(function() awakening.RemoteFunction:InvokeServer(true) end) end
end

Runtime.IdledConnection = trackRuntimeConnection(localPlayer.Idled:Connect(function()
    if Runtime.Shutdown or not Settings["Anti AFK"] then
        return
    end
    pcall(function()
        VirtualUser:CaptureController()
        VirtualUser:ClickButton2(Vector2.zero)
    end)
end))

    -- Secret quest task engine
HiddenEvent = {
        progress = {},
        checked = 0,
        current = nil,
        step = "Idle",
        handlers = {},
        skipped = {},
        lastNotify = {},
    }

    GetHiddenProgress = function(arg)
        local flag

        if arg then
            flag = arg
        else
            local checked = HiddenEvent.checked
            flag = os.clock() - checked > 15
        end

        if flag then
            HiddenEvent.checked = os.clock()

            local ok, result = pcall(function()
                return ReplicatedStorage.Modules.Net["RF/RequestBonusMomentReplication"]:InvokeServer({ Type = "GetMomentProgress" })
            end)

            if ok and type(result) == "table" and type(result.Data) == "table" then
                ReportHiddenDone(HiddenEvent.progress, result.Data)
                HiddenEvent.progress = result.Data
            end
        end

        return HiddenEvent.progress
    end

    ReportHiddenDone = function(arg, arg2)
        local done = 0

        for k, v6 in pairs(arg2) do
            if type(v6) == "table" and v6.Completed then
                done += 1
                local flag = type(arg) == "table" and arg[k]

                if type(flag) == "table" and not flag.Completed then
                    HiddenNotify((tostring(k):match("([^/]+)$") or tostring(k)) .. " completed", "done" .. tostring(k), "reward", { SubContent = done .. "/39 secret quests", Duration = 8 })
end
            end
        end

        HiddenEvent.done = done
    end

    HiddenNotify = function(arg, key, arg2, arg3)
        key = key or arg
        if os.clock() - (HiddenEvent.lastNotify[key] or 0) < 20 then
            return
        end
        HiddenEvent.lastNotify[key] = os.clock()
        local tbl9 = arg3 or {}
        tbl9.Key = key
        QuestNotify("Hidden Event", arg, arg2 or "info", tbl9)
    end

    SetHiddenStep = function(step)
        if step ~= HiddenEvent.step then
            local stepShape = tostring(step):gsub("%d+", "#")

            if stepShape ~= HiddenEvent.stepShape then
                HiddenEvent.stepShape = stepShape
                QuestLog("Hidden", step)
            end
        end

        HiddenEvent.step = step
    end

    HiddenModules = setmetatable({}, { __index = function(arg, arg2)
        local handlers = {
            Controller = function()
                return require(ReplicatedStorage.Controllers.BonusMomentsController)
            end,
            Guide = function()
                return require(ReplicatedStorage.BonusMomentsGuide)
            end,
            Map = function()
                return require(ReplicatedStorage.Definitions.Map)
            end,
            NpcList = function()
                return require(ReplicatedStorage.NPCManager.NPCList)
            end,
            Dialogues = function()
                return require(ReplicatedStorage.DialoguesList)
            end,
            RegisterAttack = function()
                local modules = ReplicatedStorage:FindFirstChild("Modules")
                local net = modules and modules:FindFirstChild("Net")
                local remote = net and (net:FindFirstChild("RE/RegisterAttack") or net:WaitForChild("RE/RegisterAttack", 8))
                if not remote then error("RE/RegisterAttack is not available") end
                return remote
            end,
            RegisterHit = function()
                return require(ReplicatedStorage.Modules.Net):RemoteEvent("RegisterHit", true)
            end,
        }

        local v6 = handlers[arg2] and handlers[arg2]()
        rawset(arg, arg2, v6)
        return v6
    end })

    GetHiddenIsland = function(arg)
        HiddenEvent.islands = HiddenEvent.islands or {}

        if HiddenEvent.islands[arg] == nil then
            local v6 = HiddenModules.Map.findCurrentMap()
            local v7 = pairs
            local islands = v6 and v6.Islands or {}

            for _, island in v7(islands) do
                if island.Index.Key == arg then
                    HiddenEvent.islands[arg] = island
                end
            end
        end

        return HiddenEvent.islands[arg]
    end

    GetHiddenMoment = function(arg)
        return HiddenModules.Controller:GetLoadedMoments()[arg]
    end

    GetHiddenQuestDefinition = function(name)
        for _, quest in ipairs(HiddenQuests or {}) do
            if quest.Name == name then
                return quest
            end
        end
        return nil
    end

    IsHiddenTaskLockValid = function(progress)
        local name = HiddenEvent.taskLock
        if not name then
            return false
        end

        local quest = GetHiddenQuestDefinition(name)
        if not quest then
            HiddenEvent.taskLock = nil
            HiddenEvent.taskLockSince = nil
            return false
        end

        local key = "Sea1/" .. quest.Island .. "/" .. quest.Name
        if progress and progress[key] == true then
            HiddenEvent.taskLock = nil
            HiddenEvent.taskLockSince = nil
            return false
        end

        local moment = GetHiddenMoment(name)

        if moment and moment.Active ~= false then
            HiddenEvent.taskLockSince = HiddenEvent.taskLockSince or tick()
            return true
        end

        if tick() - (HiddenEvent.taskLockSince or tick()) <= 15 then
            return true
        end

        HiddenEvent.taskLock = nil
        HiddenEvent.taskLockSince = nil
        return false
    end

    LockHiddenTask = function(name)
        if not name then
            return
        end
        if HiddenEvent.taskLock ~= name then
            HiddenEvent.taskLock = name
            HiddenEvent.taskLockSince = tick()
            print("[SecretQuest][Priority] LOCK " .. tostring(name))
        end
    end

    UnlockHiddenTask = function(name, reason)
        if HiddenEvent.taskLock == name then
            print("[SecretQuest][Priority] UNLOCK " .. tostring(name) .. (reason and (" | " .. tostring(reason)) or ""))
            HiddenEvent.taskLock = nil
            HiddenEvent.taskLockSince = nil
        end
    end

    HiddenRelease = function()
        local anchored = HiddenEvent.anchored

        if anchored and anchored.Parent then
            anchored.Anchored = false
        end

        HiddenEvent.anchored = nil
    end

    HiddenMove = function(arg)
        HiddenRelease()

        if Settings["Auto Secret Quest"] then
            ToTarget(arg)
        end
    end

    HiddenGoTo = function(arg, arg2)
        if localPlayer:DistanceFromCharacter(arg) <= (arg2 or 8) then
            return true
        end
        HiddenMove(CFrame.new(arg))
        return false
    end

    HiddenGoToIsland = function(arg)
        local v6 = GetHiddenIsland(arg)
        if not v6 then
            return
        end
        SetHiddenStep("Travel to " .. arg)
        local position = v6.TeleportPoints[1].Position
        local v7 = nil

        for _, child in ipairs(workspace._WorldOrigin.Locations:GetChildren()) do
            if child.Name == v6.Reference.Location then
                local magnitude = (child.Position - v6.World.Position).Magnitude

                if not v7 or magnitude < v7 then
                    position = child.Position
                    v7 = magnitude
                end
            end
        end

        return HiddenGoTo(position + Vector3.new(0, 30, 0), 150)
    end

    HiddenHold = function(arg)
        local humanoidRootPart = localPlayer.Character and localPlayer.Character:FindFirstChild("HumanoidRootPart")
        if not humanoidRootPart then
            return
        end

        if (humanoidRootPart.Position - arg.Position).Magnitude > 3 then
            HiddenMove(arg)
            return
        end

        if HiddenEvent.anchored ~= humanoidRootPart then
            humanoidRootPart.AssemblyLinearVelocity = Vector3.zero
            humanoidRootPart.Anchored = true
            HiddenEvent.anchored = humanoidRootPart
        end

        HiddenEvent.holdTime = tick()
        TweenHoldUntil = tick() + 1
    end

    SweepHiddenTrigger = function(arg, arg2, arg3)
        HiddenRelease()
        local character = localPlayer.Character
        local humanoidRootPart = character and character:FindFirstChild("HumanoidRootPart")
        character = character and character:FindFirstChildOfClass("Humanoid")
        if not humanoidRootPart or not character then
            return
        end
        HiddenEvent.walking = true
        local floatForce = humanoidRootPart:FindFirstChild("FloatForce")
        local maxForce = floatForce and floatForce.MaxForce

        if floatForce then
            floatForce.MaxForce = Vector3.zero
        end

        for k in pairs(NoclipChanged) do
            if k.Parent then
                k.CanCollide = true
            end
        end

        table.clear(NoclipChanged)
        humanoidRootPart.CFrame = CFrame.new(arg2)
        humanoidRootPart.AssemblyLinearVelocity = Vector3.zero
        task.wait(0.4)
        character:MoveTo(arg3)
        local now = tick()

        while not Runtime.Shutdown do
            task.wait(0.1)
            tbl3.LastCall = tick()
            TweenHoldUntil = tick() + 1
            if not ((humanoidRootPart.Position - arg3).Magnitude < 6 or tick() - now > 6 or not humanoidRootPart.Parent) then
                continue
            end
            break
        end

        if floatForce and floatForce.Parent then
            floatForce.MaxForce = maxForce
        end

        HiddenEvent.walking = false
    end

    HiddenDialoguePriority = {
        "not this time",
        "help hasan",
        "return the hat",
        "you're welcome",
        "hand over",
        "claim",
        "reward",
        "i'll get it",
        "accept",
        "let's go",
        "start",
        "yes",
        "sure",
        "okay",
        "go on",
        "continue",
        "so go get it back",
    }

    HiddenDialogueAvoid = {
        "walk away",
        "leave",
        "nevermind",
        "never mind",
        "not now",
        "maybe later",
        "no thanks",
        "no, ",
        "cancel",
        "skip",
        "bye",
        "goodbye",
        "forget it",
        "i'll pass",
        "decline",
        "quit",
        "exit",
        "stop",
    }

    PickHiddenDialogue = function(arg)
        local DialogueController = require(ReplicatedStorage.DialogueController)
        if not DialogueController.Active then
            return false
        end
        local ok, result = pcall(DialogueController.getActiveDialogue)
        ok = ok and result and result._pageStack and result._pageStack[#result._pageStack]
        if not ok then
            return false
        end
        local options2 = ok._options or {}
        if #options2 == 0 then
            pcall(DialogueController.advance)
            return false
        end
        local v6 = ipairs
        arg = arg or {}

        for _, v7 in v6(arg) do
            for _, v8 in ipairs(options2) do
                if string.find(string.lower(type(v8._text) == "table" and table.concat(v8._text, " ") or tostring(v8._text)), string.lower(v7), 1, true) then
                    pcall(DialogueController.select, v8)
                    return true
                end
            end
        end

        return false
    end

    AutoHiddenDialogue = function()
        if tick() < (HiddenEvent.talking or 0) then
            HiddenEvent.strayDialogue = nil
            return
        end

        if PickHiddenDialogue(HiddenDialoguePriority) then
            HiddenEvent.strayDialogue = nil
            return
        end
        local DialogueController = require(ReplicatedStorage.DialogueController)
        local ok, result = pcall(DialogueController.getActiveDialogue)
        local pageStack = DialogueController.Active and ok and result and result._pageStack and result._pageStack[#result._pageStack]

        if pageStack then
            pageStack = #(pageStack._options or {}) > 0
        end

        if pageStack then
            pageStack = tick() > (HiddenEvent.dialogueBusy or 0)
        end

        if pageStack then
            HiddenEvent.strayDialogue = HiddenEvent.strayDialogue or tick()
            local strayDialogue = HiddenEvent.strayDialogue

            if tick() - strayDialogue > 1.5 then
                HiddenEvent.strayDialogue = nil
                pcall(DialogueController.close)
            end
        else
            HiddenEvent.strayDialogue = nil
        end
    end

    HiddenDialogueLoop = function()
        while not Runtime.Shutdown do
            if Settings["Auto Secret Quest"] then
                pcall(AutoHiddenDialogue)
                task.wait(0.4)
            else
                task.wait(0.5)
            end
        end
    end

    HiddenMaterialMobs = {
        ["Yeti Fur"] = { mobs = { "Snow Bandit", "Snowman" }, center = Vector3.new(1350, 60, -1300) },
        Leather = { mobs = { "Brute", "Pirate" }, center = Vector3.new(-1436, 28, 4357) },
        ["Scrap Metal"] = { mobs = { "Brute", "Pirate" }, center = Vector3.new(-1436, 28, 4357) },
        ["Magma Ore"] = { mobs = { "Military Soldier", "Military Spy" }, center = Vector3.new(-5300, 20, 8500) },
        ["Angel Wings"] = { mobs = { "Shanda" }, center = Vector3.new(-7783, 5576, -519) },
        ["Fish Tail"] = { mobs = { "Fishman Warrior", "Fishman Commando" }, center = Vector3.new(61000, 23, 1300) },
    }

    CountHiddenMaterial = function(arg)
        local v6, v7, v8 = ipairs(GetInventoryItems() or {})
        local n = 0

        for _, v9 in v6, v7, v8 do
            if tostring(v9.Name) == arg then
                n = tonumber(v9.Count) or tonumber(v9.Amount) or 1
            end
        end

        return n
    end

    FarmHiddenMaterial = function(arg, arg2)
        local v6 = HiddenMaterialMobs[arg]
        if not v6 then
            return
        end
        arg2 = arg2 or 1
        local now = tick()
        local now2 = tick()
        local str2

        while not Runtime.Shutdown do

            local center = v6.center
            if arg == "Angel Wings" then
                pcall(function()
                    local spawnFolder = ReplicatedStorage:FindFirstChild("FortBuilderReplicatedSpawnPositionsFolder")
                    local marker = spawnFolder and spawnFolder:FindFirstChild("Shanda")
                    if marker then
                        center = marker:GetPivot().Position
                    end
                end)
            end
            local v7 = FindHiddenEnemy(v6.mobs, center, 1500)

            if not v7 then
                HiddenGoTo(center, 120)
                str2 = "Look for " .. v6.mobs[1] .. " to farm " .. arg
                task.wait(0.2)
            else
                str2 = "Farm " .. arg .. " from " .. v7.Name
                HiddenEvent.stallGrace = tick() + 20
                SizePart(v7)
                BringMob(v7)
                UsedualFlock()
                HiddenMove(GetHiddenFarmCFrame(v7))
                getgenv().ClickM1(v7, true)
                task.wait()
            end

            local flag

            if tick() - now2 > 4 then
                local now3 = tick()

                if not (arg2 <= CountHiddenMaterial(arg)) then
                    now2 = now3
                    flag = tick() - now > 45 or not Settings["Auto Secret Quest"]

                    if flag then
                        break
                    else
                        continue
                    end
                end
            else
                flag = tick() - now > 45 or not Settings["Auto Secret Quest"]

                if flag then
                    break
                else
                    continue
                end
            end

            break
        end

        return str2
    end

    FindHiddenWaterSpot = function()
        local humanoidRootPart = localPlayer.Character and localPlayer.Character:FindFirstChild("HumanoidRootPart")
        if not humanoidRootPart then
            return
        end
        local GetWaterHeightAtLocation = require(ReplicatedStorage.Util.GetWaterHeightAtLocation)
        local raycastParams = RaycastParams.new()
        raycastParams.FilterType = Enum.RaycastFilterType.Exclude
        raycastParams.FilterDescendantsInstances = { localPlayer.Character, workspace.Characters, workspace.Enemies }

        local function fn(arg)
            local ok, result = pcall(GetWaterHeightAtLocation, arg)
            return ok and tonumber(result)
        end

        local function fn2(arg, arg2)
            local hit = workspace:Raycast(Vector3.new(arg.X, arg2 + 200, arg.Z), Vector3.new(0, -500, 0), raycastParams)
            return hit and hit.Position or nil
        end

        for i_ = 15, 400, 15 do
            for i_2 = 0, 11 do
                local v6 = math.rad(i_2 * 30)
                local sin = math.sin
                local vector = Vector3.new(math.cos(v6), 0, sin(v6))
                local n = humanoidRootPart.Position + vector * i_
                local v7 = fn(n)

                if v7 then
                    local v8 = fn2(n, v7)

                    if v8 and v8.Y >= v7 - 1 then
                        local n3 = n + vector * 14
                        local v9 = fn(n3)
                        local v10 = v9 and fn2(n3, v9)
                        if v9 and (not v10 or v10.Y < v9 - 2) then
                            return Vector3.new(v8.X, v8.Y + 3, v8.Z), Vector3.new(n3.X, v9, n3.Z)
                        end
                    end
                end
            end
        end
    end

    TalkFishermanDialogue = function(arg, arg2, arg3)
        local DialogueController = require(ReplicatedStorage.DialogueController)
        HiddenEvent.dialogueBusy = tick() + (arg3 or 20) + 4
        pcall(DialogueController.close)
        task.wait(0.4)
        local fisherman = HiddenModules.NpcList.List.Fisherman
        if not fisherman then
            return false
        end
        local ok, result = pcall(fisherman.DialogueCallback)
        if not ok or not result then
            return false
        end
        task.spawn(pcall, DialogueController.start, result)
        local now = tick()
        local n = 1

        while not Runtime.Shutdown do
            task.wait(0.4)
            local ok2, result2 = pcall(DialogueController.getActiveDialogue)
            local pageStack = ok2 and result2 and result2._pageStack and result2._pageStack[#result2._pageStack]

            if pageStack then
                local options2 = pageStack._options or {}

                if #options2 == 0 then
                    pcall(DialogueController.advance)
                else
                    local v6 = nil

                    for _, v7 in ipairs(options2) do
                        local v8 = string.lower(type(v7._text) == "table" and table.concat(v7._text, " ") or tostring(v7._text))
                        local v9 = ipairs
                        local tbl9 = arg or {}

                        for _, v10 in v9(tbl9) do
                            if not v6 and string.find(v8, string.lower(v10), 1, true) then
                                v6 = v7
                            end
                        end
                    end

                    pcall(DialogueController.select, v6 or options2[1])
                    n += 1
                end
            end

            local flag = arg2 and arg2() or n > 6

            if not flag then
                flag = tick() - now > (arg3 or 15)
            end

            if not flag then
                continue
            end
            break
        end

        task.wait(0.5)
        pcall(DialogueController.close)
        return arg2 and arg2() or true
    end

    GoToFisherman = function()
        local fisherman = workspace.NPCs:FindFirstChild("Fisherman")
        fisherman = fisherman and fisherman:GetPivot().Position or Vector3.new(1065, 6, -1083)
        if localPlayer:DistanceFromCharacter(fisherman) <= 12 then
            return true
        end

        if Settings["Auto Secret Quest"] then
            return HiddenSettle(fisherman + Vector3.new(0, 1.5, 4), 10)
        end
        ToTarget(CFrame.new(fisherman + Vector3.new(0, 1.5, 4)))
        return false
    end

    CountFishingBait = function(arg)
        local v6 = ipairs
        local tbl9 = GetInventoryItems() or {}

        for _, v7 in v6(tbl9) do
            if tostring(v7.Name) == arg then
                return tonumber(v7.Count) or tonumber(v7.Amount) or 1
            end
        end

        return 0
    end

    BuyHiddenFishingGear = function(arg)
        local selectBait = arg or Settings["Select Bait"] or "Basic Bait"
        if DetectRod() and CountFishingBait(selectBait) > 0 then
            return true
        end

        if not GoToFisherman() then
            return false
        end

        if tick() - (HiddenEvent.rodAsked or 0) < 20 then
            return DetectRod() ~= nil
        end
        HiddenEvent.rodAsked = tick()

        if not DetectRod() then
            TalkFishermanDialogue({ "Thanks" }, function()
                return DetectRod() ~= nil
            end, 15)
        end

        if DetectRod() and CountFishingBait(selectBait) <= 0 then
            local v6 = CountFishingBait(selectBait)

            TalkFishermanDialogue({ "Bait", selectBait, "Craft", "Buy", "Confirm", "Yes" }, function()
                return CountFishingBait(selectBait) > v6
            end, 20)
        end

        return DetectRod() ~= nil
    end

    RunHiddenFishing = function()
        if not DetectRod() then
            if not BuyHiddenFishingGear() then
                HiddenNotify("Getting a Fishing Rod from the Fisherman for Chef's Kiss", "chefrod", "start")
                return "Get a Fishing Rod from the Fisherman"
            end
            DetectRod()
        end

        local selectBait = Settings["Select Bait"] or "Basic Bait"
        local fishingData = localPlayer.Data:FindFirstChild("FishingData")
        fishingData = fishingData and fishingData:GetAttribute("SelectedBait")

        if not fishingData or fishingData == "None" then
            if CountFishingBait(selectBait) > 0 then
                CommF:InvokeServer("LoadItem", selectBait, { "Usables" })
                task.wait(0.5)
            elseif not BuyHiddenFishingGear(selectBait) then
                return "Buy fishing bait from the Fisherman"
            end
        end

        local fishSpot = HiddenEvent.fishSpot

        if fishSpot then
            fishSpot = tick() - (HiddenEvent.fishSpotAt or 0) > 120
        end

        if fishSpot then
            HiddenEvent.fishSpot = nil
        end

        if not HiddenEvent.fishSpot then
            local v6 = HiddenEvent
            local v7 = HiddenEvent
            local v8, v9 = FindHiddenWaterSpot()
            v6.fishSpot = v8
            v7.fishWater = v9
            HiddenEvent.fishSpotAt = tick()
        end

        local fishSpot2 = HiddenEvent.fishSpot
        if not fishSpot2 then
            return "Looking for a shore to fish from"
        end

        if localPlayer:DistanceFromCharacter(fishSpot2) > 10 then
            HiddenMove(CFrame.new(fishSpot2, HiddenEvent.fishWater or fishSpot2 + Vector3.new(0, 0, 5)))
            return "Go to the shore to fish"
        end
        HiddenHold(CFrame.new(fishSpot2, HiddenEvent.fishWater or fishSpot2 + Vector3.new(0, 0, 5)))
        pcall(RunFishingCycle)
        task.wait(0.4)
        return "Fishing at the shore for Chef's Kiss"
    end

    GetHiddenFishCount = function()
        local tbl9 = {}

        for _, child in ipairs(ReplicatedStorage.FishReplicated.FishData:GetChildren()) do
            tbl9[child.Name] = true
        end

        local v6, v7, v8 = ipairs(GetInventoryItems() or {})
        local n = 0

        for _, v9 in v6, v7, v8 do
            if tbl9[tostring(v9.Name)] then
                n += tonumber(v9.Count) or 1
            end
        end

        return n
    end

    PrepareHiddenChef = function(arg)
        if arg["Sea1/Pirate Village/Chef's Kiss"] == true then
            return
        end

        if CountHiddenMaterial("Yeti Fur") < 1 then
            HiddenEvent.current = "Chef's Kiss"
            HiddenEvent.prepUntil = tick() + 60
            SetHiddenStep(FarmHiddenMaterial("Yeti Fur", 1) or "Farm Yeti Fur for Chef's Kiss")
            return true
        end

        if GetHiddenFishCount() < 1 then
            HiddenEvent.current = "Chef's Kiss"
            HiddenEvent.prepUntil = tick() + 60
            SetHiddenStep(RunHiddenFishing() or "Fishing for Chef's Kiss")
            return true
        end

        HiddenEvent.prepUntil = nil
    end

    GatherChefIngredients = function()
        local text = HiddenEvent.chefMissing and HiddenEvent.chefMissing.text or ""
        local v6 = string.lower(text)

        for k in pairs(HiddenMaterialMobs) do
            if string.find(text, k, 1, true) and CountHiddenMaterial(k) < 1 then
                local v7 = FarmHiddenMaterial(k)
                if v7 then
                    return v7
                end
            end
        end

        local flag = string.find(v6, "fish", 1, true) ~= nil

        if not flag then
            for _, child in ipairs(ReplicatedStorage.FishReplicated.FishData:GetChildren()) do
                if string.find(text, child.Name, 1, true) then
                    flag = true
                    break
                end
            end
        end

        if flag then
            local v7 = RunHiddenFishing()
            if v7 then
                return v7
            end
        end

        if string.find(v6, "material", 1, true) or string.find(v6, "ingredient", 1, true) then
            for k in pairs(HiddenMaterialMobs) do
                if CountHiddenMaterial(k) > 0 then
                    return
                end
            end

            local v7 = FarmHiddenMaterial("Yeti Fur", 1)
            if v7 then
                return v7
            end
        end
    end

    ResetHiddenMomentFlag = function(arg, arg2, arg3)
        for _, v6 in pairs(getgc()) do
            if type(v6) == "function" and islclosure(v6) and debug.info(v6, "n") == arg2 and string.find(tostring(debug.info(v6, "s")), arg, 1, true) then
                local ok, result = pcall(debug.getupvalues, v6)

                if ok and type(result[arg3]) == "boolean" then
                    pcall(debug.setupvalue, v6, arg3, false)
                end
            end
        end
    end

    TalkHiddenQuestNpc = function(arg, arg2)
        pcall(function()
            local v6 = HiddenModules.NpcList.List[arg].DialogueCallback()

            if type(v6) == "table" and type(v6.Get) == "function" then
                v6:Get()
            end
        end)

        task.wait(0.6)
        local v6 = GetHiddenDialogueKey(arg)

        if v6 then
            pcall(HiddenModules.Guide.interactQuestGiver, v6)
        end

        return RunHiddenDialogue(arg2, 10)
    end

    RunHiddenDialogue = function(arg, arg2)
        local DialogueController = require(ReplicatedStorage.DialogueController)
        local now = tick()
        HiddenEvent.dialogueBusy = tick() + (arg2 or 12) + 2
        local flag = false

        while not Runtime.Shutdown do
            task.wait(0.3)
            HiddenEvent.stallGrace = tick() + 20

            if PickHiddenDialogue(arg) then
                flag = true
            end

            local flag2 = flag and not DialogueController.Active

            if not flag2 then
                flag2 = tick() - now > (arg2 or 12)
            end

            if not flag2 then
                continue
            end
            break
        end

        if flag and DialogueController.Active then
            task.wait(1)
            pcall(DialogueController.close)
        end

        return flag
    end

    HiddenSettle = function(arg, arg2)
        if not HiddenGoTo(arg, arg2) then
            HiddenEvent.arrived = nil
            return false
        end
        HiddenHold(CFrame.new(arg))
        HiddenEvent.arrived = HiddenEvent.arrived or tick()

        if not game:GetService("CollectionService"):HasTag(localPlayer, "Teleporting") then
            HiddenEvent.teleportTag = nil
        else
            HiddenEvent.teleportTag = HiddenEvent.teleportTag or tick()
        end

        local arrived = HiddenEvent.arrived
        local flag = tick() - arrived > 1.5

        if flag then
            flag = not HiddenEvent.teleportTag

            if not flag then
                local teleportTag = HiddenEvent.teleportTag
                flag = tick() - teleportTag > 6
            end
        end

        return flag
    end

    ListenHiddenMoment = function(arg, arg2)
        return trackRuntimeConnection(ReplicatedStorage.Remotes.BonusMomentsRemoteEvent.OnClientEvent:Connect(function(arg3, arg4, ...)
            if arg3 == arg then
                arg2(arg4, ...)
            end
        end))
    end

    HitHiddenPart = function(arg)
        if localPlayer:DistanceFromCharacter(arg.Position) > 12 then
            HiddenMove(arg.CFrame * CFrame.new(0, 0, 6))
            return
        end
        HiddenHold(localPlayer.Character.HumanoidRootPart.CFrame)
        EquipHiddenWeapon("Melee")

        if os.clock() - (HiddenEvent.lastHit or 0) >= 0.4 then
            HiddenEvent.lastHit = os.clock()
            HiddenModules.RegisterAttack:FireServer(0.3)
            HiddenModules.RegisterHit:FireServer(arg)
        end
    end

    IsHiddenEnemyMine = function(arg)
        local attribute = arg:GetAttribute("LocalEnemy")
        if attribute and attribute ~= localPlayer.Name then
            return false
        end
        local num = tonumber(arg:GetAttribute("BossEngagedWith"))
        if num and num ~= localPlayer.UserId and not arg:GetAttribute("BossIndicatorAwakened") then
            return false
        end
        return true
    end

    IsHiddenTarget = function(arg)
        local humanoid = arg and arg.Parent and arg:FindFirstChildWhichIsA("Humanoid")
        return humanoid ~= nil and humanoid.Health > 0 and arg:FindFirstChild("HumanoidRootPart") ~= nil and IsHiddenEnemyMine(arg)
    end

    FindHiddenEnemyNear = function(arg, arg2)
        local huge = math.huge
        local v6 = nil

        for _, child in ipairs(workspace.Enemies:GetChildren()) do
            if IsHiddenTarget(child) and (child:GetPivot().Position - arg).Magnitude <= arg2 then
                local v7 = localPlayer:DistanceFromCharacter(child:GetPivot().Position)

                if v7 < huge then
                    huge = v7
                    v6 = child
                end
            end
        end

        return v6
    end

    FindHiddenEnemy = function(arg, arg2, arg3)
        local huge = math.huge
        local v6 = nil

        for _, child in ipairs(workspace.Enemies:GetChildren()) do
            if table.find(arg, child.Name) and IsHiddenTarget(child) and (child:GetPivot().Position - arg2).Magnitude <= arg3 then
                local v7 = localPlayer:DistanceFromCharacter(child:GetPivot().Position)

                if v7 < huge then
                    huge = v7
                    v6 = child
                end
            end
        end

        return v6
    end

    HiddenDodge = { untilTime = 0, target = nil, animations = {}, connection = nil, watching = false }
    IsHiddenDodging = function()return HiddenDodge.target~=nil and tick()<HiddenDodge.untilTime;end
    TriggerHiddenDodge = function(c)if HiddenDodge.target then HiddenDodge.untilTime=math.max(HiddenDodge.untilTime,tick()+math.clamp(c,0.3,8));end;end

    IsHiddenBoss = function(arg)
        if arg:GetAttribute("BossIndicatorAwakened") then
            return true
        end
        local v6 = ipairs
        local tbl9 = HiddenQuests or {}

        for _, v7 in v6(tbl9) do
            if v7.BossNames and table.find(v7.BossNames, arg.Name) then
                return true
            end
        end

        return false
    end

    OnHiddenEnemyAnimation = function(track)
        if track.Looped then
            return
        end

        local animationId = track.Animation and track.Animation.AnimationId or ""
        local now = tick()
        local record = HiddenDodge.animations[animationId]

        if not record or now - record.since > 20 then
            record = {count = 0, since = now}
            HiddenDodge.animations[animationId] = record
        end

        record.count += 1
        if record.count > 4 then
            return
        end

        task.wait(0.05)
        if track.IsPlaying and track.Length >= 0.9 then
            TriggerHiddenDodge(track.Length / math.max(track.Speed, 0.1) + 0.3)
        end
    end

    OnHiddenEnemySkill = function(object)
        if not HiddenDodge.target then
            return
        end
        if not object:IsA("BodyGyro") and not object:IsA("BodyPosition")
            and not string.find(object.Name, "KiBlast", 1, true) then
            return
        end

        local model = object.Parent
        while not Runtime.Shutdown and model and model.Parent ~= workspace.Enemies do
            model = model.Parent
        end

        local root = model and model:FindFirstChild("HumanoidRootPart")
        if not root then
            return
        end
        if model ~= HiddenDodge.target and localPlayer:DistanceFromCharacter(root.Position) > 70 then
            return
        end

        local startedAt = tick()
        TriggerHiddenDodge(1)
        while not Runtime.Shutdown and object.Parent and HiddenDodge.target and tick() - startedAt < 8 do
            TriggerHiddenDodge(0.5)
            task.wait(0.2)
        end
    end

    WatchHiddenEnemy = function(target)
        if HiddenDodge.target == target then
            return
        end
        StopHiddenDodge()
        HiddenDodge.target = target
        local humanoid = target:FindFirstChildOfClass("Humanoid")

        if humanoid then
            humanoid = humanoid:FindFirstChildOfClass("Animator") or humanoid
        end

        if humanoid then
            HiddenDodge.connection = humanoid.AnimationPlayed:Connect(OnHiddenEnemyAnimation)
        end

        if not HiddenDodge.watching then
            HiddenDodge.watching = true
            HiddenDodge.skillConnection = trackRuntimeConnection(workspace.Enemies.DescendantAdded:Connect(OnHiddenEnemySkill))
        end
    end

    StopHiddenDodge = function()
        if HiddenDodge.connection then
            pcall(function() HiddenDodge.connection:Disconnect() end)
            HiddenDodge.connection = nil
        end
        table.clear(HiddenDodge.animations)
        HiddenDodge.target = nil
        HiddenDodge.untilTime = 0
    end
GetHiddenFarmCFrame = function(character)
    local root = character.HumanoidRootPart
    local useFruit = Settings["Select Weapon"] == "Blox Fruit"
    local height = HiddenEvent.farmHeight or (useFruit and (getgenv().YPosFruit or 20) or 20)
    local verticalOffset = height

    if IsHiddenDodging() then
        verticalOffset = verticalOffset + (IsHiddenBoss(character) and 40 or 25)
    end

    local horizontalOffset = useFruit and -7 or 7
    return root.CFrame * CFrame.new(horizontalOffset, verticalOffset, 0)
end

    KillHiddenEnemy = function(fighting)
        local now = tick()
        local v6 = IsHiddenBoss(fighting)
        local n = v6 and 180 or 45
        HiddenEvent.fighting = fighting
        WatchHiddenEnemy(fighting)

        while not Runtime.Shutdown do
            task.wait()

            if not fighting:FindFirstChild("HumanoidRootPart") then
                break
            else
                SizePart(fighting)

                if not v6 then
                    BringMob(fighting)
                end

                UsedualFlock()
                local humanoidRootPart = fighting:FindFirstChild("HumanoidRootPart")

                if humanoidRootPart then
                    local cFrame = humanoidRootPart.CFrame
                    getgenv().AimPos = cFrame
                end

                HiddenMove(GetHiddenFarmCFrame(fighting))
                getgenv().ClickM1(fighting, true)
                local manualNoLongerAllowsCurrent = HiddenEvent.manualAllowedTasks ~= nil
                    and not HiddenEvent.manualAllowedTasks[HiddenEvent.current]
                if not (not IsHiddenTarget(fighting) or not Settings["Auto Secret Quest"] or manualNoLongerAllowsCurrent or tick() - now > n) then
                    continue
                end
                break
            end
        end

        HiddenEvent.fighting = nil
        StopHiddenDodge()
    end

    GetHiddenDialogueKey = function(arg)
        local v6 = HiddenModules.NpcList.List[arg]
        local tbl9 = {}
        local fn = nil

        fn = function(arg2, arg3)
            if type(arg2) ~= "function" or tbl9[arg2] or arg3 > 3 then
                return nil
            end
            tbl9[arg2] = true
            local ok, result = pcall(debug.getconstants, arg2)
            local v7 = ipairs
            local tbl10 = ok and result or {}

            for _, v8 in v7(tbl10) do
                if type(v8) == "string" and rawget(HiddenModules.Dialogues, v8) ~= nil then
                    return v8
                end
            end

            local ok2, result2 = pcall(debug.getupvalues, arg2)
            local v8 = pairs
            result2 = ok2 and result2 or {}

            for _, v9 in v8(result2) do
                local flag = fn(v9, arg3 + 1) or type(v9) == "table" and fn(rawget(v9, "original"), arg3 + 1)
                if flag then
                    return flag
                end
            end
        end

        return fn(v6 and v6.DialogueCallback, 0)
    end

    FindHiddenNpc = function(arg, arg2)
        for _, v6 in ipairs({ workspace.NPCs, ReplicatedStorage.NPCs }) do
            for _, child in ipairs(v6:GetChildren()) do
                if child:IsA("Model") and (child:GetPivot().Position - arg).Magnitude <= arg2 then
                    return child
                end
            end
        end
    end

    ClaimHiddenReward = function()
        local v6 = HiddenModules.Guide.getRewardTracker()
        local target = v6 and v6.Options and v6.Options.Target
        HiddenEvent.rewardSeen = HiddenEvent.rewardSeen or {}

        if typeof(target) == "Vector3" then
            HiddenEvent.rewardSeen[tostring(target)] = { position = target, time = tick() }
        end

        local rewardLock = HiddenEvent.rewardLock
        local v7 = rewardLock and HiddenEvent.rewardSeen[tostring(rewardLock)]
        local flag = not v7
        local flag2

        if flag then
            flag2 = flag
        else
            local time_ = v7.time
            flag2 = tick() - time_ > 8
        end

        if not flag2 then
            flag2 = tick() < (HiddenEvent.skipped["Reward:" .. tostring(rewardLock)] or 0)
        end

        if flag2 then
            local v8 = nil
            rewardLock = nil

            for k, v9 in pairs(HiddenEvent.rewardSeen) do
                local v10 = localPlayer:DistanceFromCharacter(v9.position)
                local time_ = v9.time
                local flag3 = tick() - time_ <= 8

                if flag3 then
                    flag3 = tick() >= (HiddenEvent.skipped["Reward:" .. k] or 0)
                end

                if flag3 and (not v8 or v10 < v8) then
                    rewardLock = v9.position
                    v8 = v10
                end
            end

            HiddenEvent.rewardLock = rewardLock
        end

        if typeof(rewardLock) ~= "Vector3" then
            return false
        end
        local reward = tostring(rewardLock)
        local v8 = FindHiddenNpc(rewardLock, 15)
        HiddenEvent.current = "Claim Reward"
        SetHiddenStep("Talk to " .. (v8 and v8.Name or "the quest giver") .. " for reward")
        if not v8 then
            HiddenGoTo(rewardLock + Vector3.new(0, 5, 0), 20)
            return true
        end

        if HiddenSettle(rewardLock + Vector3.new(0, 1.5, 4), 10) then
            HiddenEvent.dialogueBusy = tick() + 12

            pcall(function()
                local v9 = HiddenModules.NpcList.List[v8.Name].DialogueCallback()

                if type(v9) == "table" and type(v9.Get) == "function" then
                    v9:Get()
                end
            end)

            task.wait(1)
            local v9 = HiddenModules.Guide.getRewardTracker()
            local v10 = GetHiddenDialogueKey(v8.Name)

            if v10 and v9 and v9.Options and v9.Options.Target == rewardLock then
                HiddenModules.Guide.interactQuestGiver(v10)
            end

            HiddenEvent.checked = 0
            HiddenEvent.rewardSeen[tostring(rewardLock)] = nil
            HiddenEvent.rewardLock = nil
            local flag3 = false

            for i_ = 1, 8 do
                task.wait(0.5)
                local v11 = HiddenModules.Guide.getRewardTracker()
                flag3 = flag3 or v11 and v11.Options and v11.Options.Target == rewardLock
            end

            if flag3 then
                HiddenEvent.skipped["Reward:" .. reward] = tick() + 300
                HiddenNotify("Could not claim the reward from " .. v8.Name .. ", retry later", nil, "warning")
            else
                HiddenNotify("Claimed reward from " .. v8.Name, nil, "reward")
            end
        end

        return true
    end

    EquipHiddenWeapon = function(arg, allowAutoBuy)
        local character = localPlayer.Character
        local v6 = NameWeapon(arg, true)

        if arg == "Blox Fruit" then

            if not v6 then
                if os.clock() - (HiddenEvent.fruitEquipAttempt or 0) >= 0.75 then
                    HiddenEvent.fruitEquipAttempt = os.clock()
                    local resolvedTool = nil
                    pcall(function()
                        local methods = FunctionsHandler and FunctionsHandler.LocalPlayerController and FunctionsHandler.LocalPlayerController.Methods
                        if methods and methods.EquipTool then
                            resolvedTool = methods.EquipTool:Call("Blox Fruit")
                        end
                    end)
                    if typeof(resolvedTool) == "Instance" and resolvedTool:IsA("Tool") then
                        v6 = resolvedTool
                    end
                end
                if not v6 then
                    task.wait(0.12)
                    v6 = NameWeapon(arg, true)
                end
            end
            local deadline = os.clock() + 0.45
            while not Runtime.Shutdown and not v6 and os.clock() < deadline do
                task.wait(0.08)
                v6 = NameWeapon(arg, true)
            end
        else
            local flag = not v6 and os.clock() - (HiddenEvent.loadedWeapon or 0) > 5
            if flag then
                HiddenEvent.loadedWeapon = os.clock()
                for _, v7 in ipairs(GetInventoryItems()) do
                    if v7.Type == arg then
                        CommF:InvokeServer("LoadItem", v7.Name)
                        task.wait(0.5)
                        v6 = NameWeapon(arg, true)
                        break
                    end
                end
            end
        end

        local flag2 = not v6 and arg == "Gun" and allowAutoBuy ~= false

        if flag2 then
            flag2 = os.clock() - (HiddenEvent.boughtGun or 0) > 30
        end

        if flag2 then
            HiddenEvent.boughtGun = os.clock()
            QuestNotify("Hidden Event", "No gun in backpack or inventory, buying a Slingshot for the quest", "info", { Key = "hiddenbuygun" })

            pcall(function()
                CommF:InvokeServer("BuyItem", "Slingshot")
            end)

            task.wait(1)

            for _, v7 in ipairs(GetInventoryItems()) do
                if v7.Type == "Gun" then
                    CommF:InvokeServer("LoadItem", v7.Name)
                    task.wait(0.5)
                    break
                end
            end

            v6 = NameWeapon(arg, true)
        end

        if v6 and v6.Parent ~= character then
            local humanoid = character and character:FindFirstChildOfClass("Humanoid")
            if humanoid then pcall(function() humanoid:EquipTool(v6) end) end
        end

        return v6
    end

    GetHiddenState = function(arg, arg2)
        HiddenEvent.states = HiddenEvent.states or {}
        local tbl9 = HiddenEvent.states[arg]

        if not tbl9 then
            tbl9 = {}
            HiddenEvent.states[arg] = tbl9

            ListenHiddenMoment(arg, function(arg3, ...)
                local v6 = tbl9
                local v7 = table.pack(...)
                local v8 = arg2
                v7.n = 3 + v7.n - 1
                table.move(v7, 1, v7.n, 3, v7)
                v7[1] = v6
                v7[2] = arg3
                v8(table.unpack(v7, 1, v7.n))
            end)
        end

        return tbl9
    end

    FindTaggedPartNear = function(arg, arg2)
        for _, v6 in ipairs(game:GetService("CollectionService"):GetTagged("M1HitRegistry")) do
            if (v6.Position - arg).Magnitude <= arg2 then
                return v6
            end
        end
    end

    GetPrisonLocation = function(arg)
        local bonusMomentLocations = workspace.Map.Prison:FindFirstChild("BonusMoment_Locations", true)
        bonusMomentLocations = bonusMomentLocations and bonusMomentLocations:FindFirstChild(arg, true)
        return bonusMomentLocations and bonusMomentLocations:GetPivot().Position
    end

    FindHiddenEnemyMatch = function(arg, arg2, arg3)
        local huge = math.huge
        local v6 = nil

        for _, child in ipairs(workspace.Enemies:GetChildren()) do
            if IsHiddenTarget(child) and (child:GetPivot().Position - arg2).Magnitude <= arg3 then
                for _, v7 in ipairs(arg) do
                    if string.find(child.Name, v7, 1, true) then
                        local v8 = localPlayer:DistanceFromCharacter(child:GetPivot().Position)

                        if v8 < huge then
                            huge = v8
                            v6 = child
                        end

                        break
                    end
                end
            end
        end

        return v6
    end

    FindHiddenPromptNear = function(arg, arg2, arg3)
        local v6, v7, v8 = ipairs(arg)
        local v9 = nil
        local v10 = nil

        for _, v11 in v6, v7, v8 do
            for _, descendant in ipairs(HiddenGetDescendantsCached(v11)) do
                if descendant:IsA("ProximityPrompt") and descendant.Enabled then
                    local parent = descendant.Parent
                    local worldPosition = parent:IsA("Attachment") and parent.WorldPosition or parent:IsA("BasePart") and parent.Position or parent:IsA("Model") and parent:GetPivot().Position
                    local magnitude = worldPosition and (worldPosition - arg2).Magnitude

                    if magnitude and magnitude <= arg3 and (not v9 or magnitude < v9) then
                        v9 = magnitude
                        v10 = descendant
                    end
                end
            end
        end

        return v10
    end

    HoldHiddenPrompt = function(arg)
        if not pcall(function()
            arg:InputHoldBegin()
            task.wait(arg.HoldDuration + 0.35)
            arg:InputHoldEnd()
        end) and fireproximityprompt then
            pcall(fireproximityprompt, arg, arg.HoldDuration + 0.35)
        end
    end

    FindTaggedPartIn = function(arg)
        if not arg then
            return nil
        end
        local v6 = nil
        local v7 = nil

        for _, v8 in ipairs(game:GetService("CollectionService"):GetTagged("M1HitRegistry")) do
            if v8:IsDescendantOf(arg) then
                local v9 = localPlayer:DistanceFromCharacter(v8.Position)

                if not v6 or v9 < v6 then
                    v6 = v9
                    v7 = v8
                end
            end
        end

        return v7
    end

    GetNpcPosition = function(arg)
        local v6 = workspace.NPCs:FindFirstChild(arg) or ReplicatedStorage.NPCs:FindFirstChild(arg)
        if v6 then
            return v6:GetPivot().Position
        end
        local v7 = require(ReplicatedStorage.NPCManager).getNPCsByName(arg)[1]
        local instance = v7 and v7._modelState and v7._modelState._instance
        return instance and instance:GetPivot().Position
    end

    HoistHiddenFlag = function(arg, arg2)
        local humanoidRootPart = localPlayer.Character.HumanoidRootPart
        local tbl9 = {}
        local flag = false

        local v6 = ListenHiddenMoment("Fortress Flagpole", function(arg3, arg4, arg5, arg6)
            if arg3 == "Shell" and typeof(arg4) == "Vector3" then
                table.insert(tbl9, { position = arg4, time = tick() + (arg5 or 1.4), radius = arg6 or 9 })
            elseif arg3 == "Completed" then
                flag = true
            end
        end)

        arg:FireServer("Hoist")
        local now = tick()
        local v7 = arg2

        while Settings["Auto Secret Quest"] and not Runtime.Shutdown and not flag and tick() - now < 100 and humanoidRootPart.Parent do
            task.wait(0.05)
            local flag2 = false

            for _, v8 in ipairs(tbl9) do
                local vector = Vector3.new(v7.X - v8.position.X, 0, v7.Z - v8.position.Z)

                if not flag2 then
                    local n = v8.time + 0.5
                    flag2 = tick() < n and vector.Magnitude < v8.radius + 4
                end
            end

            if flag2 then
                local v8 = nil

                for i_ = 0, 330, 30 do
                    for _, v9 in ipairs({ 2, 7, 12, 15 }) do
                        local n = arg2 + Vector3.new(math.cos(math.rad(i_)) * v9, 0, math.sin(math.rad(i_)) * v9)
                        local v10, v11, v12 = ipairs(tbl9)
                        local huge = math.huge

                        for _, v13 in v10, v11, v12 do
                            local n3 = v13.time + 0.5

                            if tick() < n3 then
                                local radius = v13.radius
                                huge = math.min(huge, Vector3.new(n.X - v13.position.X, 0, n.Z - v13.position.Z).Magnitude - radius)
                            end
                        end

                        if not v8 or huge > v8 then
                            v8 = huge
                            v7 = n
                        end
                    end
                end
            end

            if (humanoidRootPart.Position - v7).Magnitude > 1.5 then
                humanoidRootPart.CFrame = CFrame.new(v7)
            end

            humanoidRootPart.AssemblyLinearVelocity = Vector3.zero

            for i_ = #tbl9, 1, -1 do
                if tbl9[i_].time + 1.5 < tick() then
                    table.remove(tbl9, i_)
                end
            end
        end

        v6:Disconnect()
        HiddenEvent.checked = 0
    end

    TalkHiddenNpc = function(arg, arg2)
        local DialogueController = require(ReplicatedStorage.DialogueController)
        HiddenEvent.talking = tick() + 25

        local function fn()
            local v6 = DialogueController.getActiveDialogue()
            return v6 and v6._pageStack[#v6._pageStack]
        end

        pcall(DialogueController.close)
        task.wait(0.3)
        task.spawn(pcall, DialogueController.start, HiddenModules.NpcList.List[arg].DialogueCallback())
        local now = tick()
        local n = 0

        while not Runtime.Shutdown do
            if tick() - now < 20 and n < #arg2 then
                task.wait(0.4)
                local v6 = fn()

                if v6 then
                    local options2 = v6._options or {}

                    if #options2 == 0 then
                        pcall(DialogueController.advance)
                        continue
                    else
                        local v7 = nil

                        for _, v8 in ipairs(options2) do
                            if table.concat(v8._text or {}, " ") == arg2[n + 1] then
                                v7 = v8
                            end
                        end

                        if v7 then
                            n += 1
                            DialogueController.select(v7)
                            task.wait(1)
                            continue
                        end
                    end
                else
                    continue
                end
            end

            break
        end

        task.wait(1)
        pcall(DialogueController.close)
        return n == #arg2
    end

    RunHiddenTempleIntel = function(arg)
        local v6 = GetHiddenState("Temple Intel", function(arg2, arg3, arg4, arg5)
            if arg3 == "Reveal" then
                arg2.revealed = tick()
                arg2.solved = arg5 == true
            elseif arg3 == "Storm" then
                arg2.storm = arg4 == true
            elseif arg3 == "Clear" or arg3 == "Dropped" then
                arg2.storm = false
                arg2.solved = false
                arg2.carrying = false
            end
        end)

        if not rawget(arg, "HiddenGuard") then
            local fireServer = arg.FireServer
            arg.HiddenGuard = true

            arg.FireServer = function(arg2, arg3, ...)
                if arg3 == "Struck" then
                    return
                end
                local v7 = table.pack(...)
                local v8 = fireServer
                v7.n = 3 + v7.n - 1
                table.move(v7, 1, v7.n, 3, v7)
                v7[1] = arg2
                v7[2] = arg3
                return v8(table.unpack(v7, 1, v7.n))
            end
        end

        if v6.carrying or v6.storm then
            local v7 = GetNpcPosition("Sky Quest Giver 2")

            if v7 and HiddenSettle(v7 + Vector3.new(0, 1.5, 4), 10) then
                TalkHiddenNpc("Sky Quest Giver 2", { "The old temple", "Hand over the Intel" })
                HiddenEvent.checked = 0
                v6.carrying = false
            end

            return "Bring the Intel back to Sky Quest Giver 2"
        end

        local flag = not v6.revealed

        if not flag then
            local revealed = v6.revealed
            flag = tick() - revealed > 6
        end

        if flag then
            if HiddenSettle(Vector3.new(-7389.5, 5599, 339) + Vector3.new(0, 6, 0), 10) then
                local arrived = HiddenEvent.arrived

                if tick() - arrived > 9 then
                    HiddenEvent.arrived = nil
                    local v7 = GetNpcPosition("Sky Quest Giver 2")
                    local now = tick()

                    while Settings["Auto Secret Quest"] and not Runtime.Shutdown and tick() - now < 60 do
                        task.wait(0.3)
                        if v7 and HiddenSettle(v7 + Vector3.new(0, 1.5, 4), 10) then
                            TalkHiddenNpc("Sky Quest Giver 2", { "The old temple", "I'll get it" })
                            return "Accept The old temple quest"
                        end
                    end

                    return "Accept The old temple quest"
                end
            end

            return "Enter the old temple"
        end

        if not HiddenSettle(Vector3.new(-7389.5, 5599, 339) + Vector3.new(0, 6, 0), 10) then
            HiddenEvent.stallGrace = tick() + 5
            return "Go back into the old temple"
        end

        if not v6.solved then
            arg:FireServer("Solved")
            task.wait(2)
            return "Turn the coils"
        end

        if arg:InvokeServer("TakeIntel") == true then
            v6.carrying = true
            HiddenNotify("Took the Intel, running back", nil, "found")
        end

        return "Take the Intel"
    end

    RunHiddenLookout = function(arg)
        local response = arg:InvokeServer("StartAttempt")
        if type(response) ~= "table" or type(response.Token) ~= "string" or type(response.Manifest) ~= "table" then
            return "Captain is not ready for lookout duty", true
        end
        local response2

        while Settings["Auto Secret Quest"] and not Runtime.Shutdown do
            local str2 = "/4: watching " .. #response.Manifest .. " ships"
            SetHiddenStep("Lookout round " .. tostring(response.Round) .. str2)
            local now = tick()

            while not Runtime.Shutdown do
                response2 = arg:InvokeServer("ObservationFinished", response.Token)
                local v6 = nil

                if type(response2) ~= "table" then
                    response2 = v6
                    break
                else
                    if response2.Ready == false then
                        task.wait(math.clamp(tonumber(response2.RetryAfter) or 1, 0.2, 5))
                        response2 = nil
                        if not (tick() - now > 120) then
                            continue
                        end
                    end

                    break
                end
            end

            if not response2 then
                arg:InvokeServer("AbortAttempt", response.Token)
                return "Lookout observation failed, retrying", true
            end
            local n = 0

            for _, v6 in ipairs(response.Manifest) do
                if v6.Boat == response2.TargetBoat and v6.FlagColor == response2.TargetFlagColor then
                    n += 1
                end
            end

            local response3 = arg:InvokeServer("SubmitAnswer", response.Token, n)
            if type(response3) ~= "table" then
                return "Lookout answer was rejected", true
            end

            if response3.Correct ~= true then
                if type(response3.FinaleToken) == "string" then
                    arg:InvokeServer("FinishFinale", response3.FinaleToken)
                end

                HiddenNotify("Lookout miscounted (" .. n .. " " .. tostring(response2.TargetFlagColor) .. " " .. tostring(response2.TargetBoat) .. "), retrying", nil, "warning")
                return "Lookout miscount, retrying"
            end

            if type(response3.NextRound) == "table" and type(response3.NextRound.Token) == "string" then
                response = response3.NextRound
                task.wait(1.25)
                continue
            end

            if type(response3.FinaleToken) == "string" then
                arg:InvokeServer("FinishFinale", response3.FinaleToken)
            end

            HiddenModules.Guide.interactQuestGiver("TravelDressrosa")
            HiddenEvent.checked = 0
            HiddenNotify("Lookout duty complete", nil, "success")
            return "Lookout duty complete"
        end

        return "Lookout stopped"
    end

    BuildHiddenSnowman = function(arg)
        if not HiddenSettle(Vector3.new(1300, 60, -1450), 40) then
            return "Go to the Frozen Village square"
        end
        local tbl9 = {}
        local flag = false

        local Snowman = ListenHiddenMoment("Snowman", function(arg2, arg3)
            if arg2 == "Setup" and type(arg3) == "table" then
                for k, v6 in pairs(arg3) do
                    tbl9[k] = v6
                end
            elseif arg2 == "Alive" then
                flag = true
            end
        end)

        arg:FireServer("Init")
        task.wait(3)
        if not next(tbl9) then
            Snowman:Disconnect()
            return "Waiting for snow piles on Frozen Village", true
        end
        local humanoidRootPart = localPlayer.Character.HumanoidRootPart
        local snowmanBallRemote = ReplicatedStorage.Remotes.SnowmanBallRemote
        local snowmanStackRemote = ReplicatedStorage.Remotes.SnowmanStackRemote
        local tbl10 = {}
        local tbl11 = {}
        HiddenEvent.snowSequence = (HiddenEvent.snowSequence or 0) + 1000

        local function fn()
            local v6 = HiddenEvent
            v6.snowSequence = v6.snowSequence + 1
            local tbl12 = {}

            for _, v7 in ipairs(tbl10) do
                table.insert(tbl12, { i = v7.i, c = v7.c, d = v7.d })
            end

            snowmanBallRemote:FireServer(HiddenEvent.snowSequence, tbl12)
        end

        local function fn2(arg2)
            local now = tick()
            HiddenEvent.arrived = nil

            while Settings["Auto Secret Quest"] and not Runtime.Shutdown and tick() - now < 60 do
                task.wait(0.1)
                fn()
                if HiddenSettle(arg2, 8) then
                    return true
                end
            end
        end

        local n = 0
        local cframe = nil

        for k, v6 in pairs(tbl9) do
            if not (not Settings["Auto Secret Quest"] or not fn2(v6.Position + Vector3.new(0, 3, 0))) then
                SetHiddenStep("Roll snowball " .. n + 1 .. "/3")
                arg:FireServer("GrabSnowball", k)
                n += 1
                local tbl12 = { i = n, c = humanoidRootPart.CFrame, d = 5 }
                table.insert(tbl10, tbl12)
                local n3 = humanoidRootPart.CFrame.LookVector * Vector3.new(1, 0, 1)
                local vector = n3.Magnitude < 0.1 and Vector3.new(0, 0, -1) or n3.Unit

                for i_ = 3.5, 315, 3.5 do
                    task.wait(0.066666666666666666)
                    tbl12.d = math.clamp(i_ / 300, 0, 1) * 10 + 5
                    tbl12.c = CFrame.new(humanoidRootPart.Position + vector * (tbl12.d / 2 + 2.5))
                    fn()
                end

                if not cframe then
                    cframe = CFrame.new(tbl12.c.Position - Vector3.new(0, tbl12.d / 2, 0))
                else
                    SetHiddenStep("Stack snowball " .. n .. "/3")
                    fn2(cframe.Position + Vector3.new(0, 3, 12))
                    tbl12.c = CFrame.new(cframe.Position + Vector3.new(0, 7.5, 0))
                    fn()
                    task.wait(0.2)
                    table.insert(tbl11, 15)

                    if #tbl11 == 1 then
                        table.insert(tbl11, 15)
                    end

                    tbl10 = {}
                    fn()
                    snowmanStackRemote:FireServer(tbl11, cframe)
                end

                task.wait(1)
                continue
            end

            break
        end

        local now = tick()

        while not Runtime.Shutdown do
            task.wait(0.5)
            if not (flag or tick() - now > 8) then
                continue
            end
            break
        end

        Snowman:Disconnect()

        if flag then
            task.wait(2)
            arg:FireServer("Finished")
            HiddenEvent.checked = 0
            HiddenNotify("Snowman is alive again", nil, "found")
            return "Snowman built"
        end

        tbl10 = {}
        fn()
        return "Snowman failed, retrying", true
    end

    FaceHiddenTarget = function(arg)
        local humanoidRootPart = localPlayer.Character.HumanoidRootPart
        humanoidRootPart.CFrame = CFrame.lookAt(humanoidRootPart.Position, Vector3.new(arg.X, humanoidRootPart.Position.Y, arg.Z))
        workspace.CurrentCamera.CFrame = CFrame.lookAt(humanoidRootPart.Position + Vector3.new(0, 2, 0), arg)
    end

    GetHiddenFruitM1 = function()
        local v6 = NameWeapon("Blox Fruit")
        local character = localPlayer.Character

        if v6 then
            v6 = character and character:FindFirstChild(v6) or localPlayer.Backpack:FindFirstChild(v6)
        end

        return v6
    end

    NotifyHiddenFruitM1 = function(arg)
        if os.clock() - (HiddenEvent.fruitNotified or -300) < 300 then
            return
        end
        HiddenEvent.fruitNotified = os.clock()
        local value = localPlayer.Data.DevilFruit.Value
        QuestNotify("Hidden Event", (value == "" and "You have no Blox Fruit" or value .. " has no M1 attack") .. ", please eat a Blox Fruit that has M1 (left click) for " .. arg, "warning", { Duration = 10 })
    end

    FindHiddenFruitTool = function()
        for _, v6 in ipairs({ localPlayer.Backpack, localPlayer.Character }) do
            for _, child in ipairs(v6:GetChildren()) do
                if child:IsA("Tool") and child:FindFirstChild("EatRemote") then
                    return child
                end
            end
        end
    end

    EnsureHiddenFruit = function(arg)
        if GetHiddenFruitM1() then
            return true
        end

        if localPlayer.Data.DevilFruit.Value ~= "" then
            return false, "your eaten fruit has no M1 attack"
        end
        local v6 = FindHiddenFruitTool()

        if not v6 then
            local v7 = TakeFruitInventory()
            if not v7 then
                return false, "no Blox Fruit in backpack or inventory, skipping this quest"
            end
            QuestNotify("Hidden Event", "Loading " .. v7 .. " from inventory to eat for " .. tostring(arg), "info", { Key = "hiddenloadfruit" })
            game:GetService("ReplicatedStorage").Remotes.CommF_:InvokeServer("LoadFruit", v7)
            local now = tick()

            while not Runtime.Shutdown do
                task.wait(0.3)
                v6 = FindHiddenFruitTool()
                if not (v6 or tick() - now > 4) then
                    continue
                end
                break
            end

            if not v6 then
                return false, "could not load a Blox Fruit from inventory, skipping this quest"
            end
        end

        pcall(function()
            localPlayer.Character.Humanoid:EquipTool(v6)
        end)

        task.wait(0.4)
        local eatRemote = v6:FindFirstChild("EatRemote")

        if eatRemote then
            pcall(function()
                eatRemote:InvokeServer("Eat")
            end)
        end

        local now = tick()

        while not Runtime.Shutdown do
            task.wait(0.3)
            if not (localPlayer.Data.DevilFruit.Value ~= "" or tick() - now > 4) then
                continue
            end
            break
        end

        if localPlayer.Data.DevilFruit.Value == "" then
            return false, "could not eat the Blox Fruit, skipping this quest"
        end
        QuestNotify("Hidden Event", "Ate " .. tostring(localPlayer.Data.DevilFruit.Value) .. " for " .. tostring(arg), "success", { Key = "hiddenatefruit" })
        task.wait(1.5)
        if not GetHiddenFruitM1() then
            return false, "the eaten fruit has no M1 attack"
        end
        return true
    end

    UseHiddenSkillAt = function(arg, fastMode)
        local fruitTool = EquipHiddenWeapon("Blox Fruit", false)
        if not fruitTool then
            return false, "no_active_blox_fruit_tool_found"
        end
        local fruitName = ""
        pcall(function() fruitName = tostring(localPlayer.Data.DevilFruit.Value) end)
        if fruitName == "" then
            return false, "no_eaten_blox_fruit"
        end
        local playerGui = localPlayer:FindFirstChildOfClass("PlayerGui")
        local mainGui = playerGui and playerGui:FindFirstChild("Main")
        local skillsRoot = mainGui and mainGui:FindFirstChild("Skills")
        local skills = skillsRoot and skillsRoot:FindFirstChild(fruitName)
        if skillsRoot and not skills then

            local function normalizeFruit(value)
                return string.lower((tostring(value or ""):gsub("[%s%-]+", "")))
            end
            local activeKey = normalizeFruit(fruitName)
            for _, candidate in ipairs(skillsRoot:GetChildren()) do
                local key = normalizeFruit(candidate.Name)
                if key == activeKey or key:sub(1, #activeKey) == activeKey or activeKey:sub(1, #key) == key then
                    skills = candidate
                    break
                end
            end
        end
        local v6 = nil
        local hasSkillControls = false

        for _, v7 in ipairs({ "Z", "X", "C", "V" }) do
            local v8 = skills and skills:FindFirstChild(v7)
            if v8 then
                hasSkillControls = true
                local title = v8:FindFirstChild("Title")
                local cooldown = v8:FindFirstChild("Cooldown")
                if (not title or not title:IsA("TextLabel") or title.TextColor3.R > 0.9) and (not cooldown or cooldown.Size.X.Scale <= 0) then
                    v6 = v7
                    break
                end
            end
        end

        if not v6 and not hasSkillControls then
            HiddenEvent.skillIndex = (HiddenEvent.skillIndex or 0) % 4 + 1
            v6 = ({ "Z", "X", "C", "V" })[HiddenEvent.skillIndex]
        end

        if not v6 then
            task.wait(fastMode and 0.12 or 0.5)
            return true, "skills_on_cooldown"
        end
        FaceHiddenTarget(arg.Position)

        pcall(function()
            VirtualInputManager:SendKeyEvent(true, v6, false, game)
        end)

        task.wait(0.1)

        pcall(function()
            VirtualInputManager:SendKeyEvent(false, v6, false, game)
        end)

        task.wait(fastMode and 0.12 or 1.5)
        return true, "skill_cast"
    end

    UseHiddenFruitM1At = function(targetRoot, fastMode)
        if not targetRoot or not targetRoot.Parent then
            return false, "target_root_missing"
        end
        local targetModel = targetRoot.Parent
        local raidState = _G.TiroState
        if not (Config and Config.Weapon == "Blox Fruit" and Config.Raid and Config.Raid.Enabled == true
            and raidState and raidState.RaidPhase == "active" and raidState.RaidHasStarted == true
            and tonumber(raidState.RaidIslandIndex) == 5 and raidState.RaidCurrentTarget == targetModel) then
            return false, "fruit_m1_outside_active_island5_raid"
        end

        local fruitTool = EquipHiddenWeapon("Blox Fruit", false)
        if not fruitTool then
            return false, "no_active_blox_fruit_tool_found"
        end
        local character = localPlayer.Character
        local humanoid = character and character:FindFirstChildOfClass("Humanoid")
        if not humanoid or not character then
            return false, "character_not_ready"
        end
        if fruitTool.Parent ~= character then
            pcall(function() humanoid:EquipTool(fruitTool) end)
            task.wait(0.08)
        end
        if fruitTool.Parent ~= character then
            return false, "active_fruit_tool_not_equipped"
        end

        local remote = fruitTool:FindFirstChild("LeftClickRemote")
        if not remote then
            return false, "fruit_left_click_remote_missing"
        end
        if not remote:IsA("RemoteEvent") then
            return false, "fruit_left_click_remote_not_event"
        end
        local characterRoot = character:FindFirstChild("HumanoidRootPart")
        if not characterRoot then
            return false, "character_root_missing"
        end
        if not targetRoot.Parent then
            return false, "target_disappeared_before_m1"
        end
        local delta = targetRoot.Position - characterRoot.Position
        if delta.Magnitude <= 0.001 then
            return false, "target_direction_zero"
        end
        pcall(function() FaceHiddenTarget(targetRoot.Position) end)

        local ok, err = pcall(function() remote:FireServer(delta.Unit, 1) end)
        if not ok then
            return false, "fruit_left_click_remote_error:" .. tostring(err)
        end
        return true, "fruit_left_click_remote_sent"
    end

    ShootHiddenGunAt = function(arg, allowAutoBuy, fastMode)
        local Gun = EquipHiddenWeapon("Gun", allowAutoBuy)
        if not Gun then
            return false, "no_owned_gun_found"
        end
        FaceHiddenTarget(arg.Position)
        task.wait(fastMode and 0.015 or 0.1)
        local camera = workspace.CurrentCamera
        if not camera then
            return false, "camera_unavailable"
        end
        local point = camera:WorldToViewportPoint(arg.Position)
        local shootGun
        pcall(function() shootGun = getupvalues(require(ReplicatedStorage.Controllers.CombatController).Attack)[9] end)

        local shotSent = false
        if type(shootGun) == "function" and debug.info(shootGun, "n") == "shootGun" and Gun.Parent == localPlayer.Character then
            local guiInset = game:GetService("GuiService"):GetGuiInset()
            local ok = pcall(shootGun, Gun, {
                UserInputType = Enum.UserInputType.Touch,
                Position = Vector3.new(point.X - guiInset.X, point.Y - guiInset.Y, 0),
            })
            shotSent = ok
        end
        if not shotSent then
            local ok = pcall(function() Gun:Activate() end)
            if not ok then
                return false, "gun_activation_failed"
            end
        end

        task.wait(fastMode and 0.12 or 1.2)
        return true, shotSent and "gun_shot_touch" or "gun_activated_without_mouse"
    end

    SecretQuestCombatWeaponAttack = function(targetRoot, fastMode, weaponChoice)
        if not targetRoot or not targetRoot.Parent then
            return false, "target_root_missing"
        end
        local selected = weaponChoice or (Config and Config.Weapon) or Settings["Select Weapon"] or "Melee"
        if selected == "Use Sword" then
            selected = "Sword"
        end
        local sharedEnv = type(getgenv) == "function" and getgenv() or nil
        local equipFn = (sharedEnv and sharedEnv.SecretQuestEquipSelectedCombatWeapon) or SecretQuestEquipSelectedCombatWeapon
        local equipped, equipDetail
        if type(equipFn) == "function" then
            equipped, equipDetail = equipFn(selected)
        end
        if not equipped then
            return false, equipDetail or "weapon_not_equipped"
        end

        if selected == "Blox Fruit" then

            local raidState = _G.TiroState
            local raidEnabled = Config and Config.Raid and Config.Raid.Enabled == true
            local activeRaid = raidEnabled and raidState and raidState.RaidPhase == "active" and raidState.RaidHasStarted == true
            if activeRaid and tonumber(raidState.RaidIslandIndex) == 5 then
                if raidState.RaidCurrentTarget ~= targetRoot.Parent then
                    return false, "fruit_m1_restricted_to_selected_island5_target"
                end
                return UseHiddenFruitM1At(targetRoot, fastMode)
            end
            if raidEnabled and not activeRaid then
                return false, "raid_not_active_for_fruit_m1"
            end
            return true, "fruit_m1_delegated_to_global_v1_02_worker"
        elseif selected == "Gun" then
            return ShootHiddenGunAt(targetRoot, false, fastMode)
        end

        local queueFn = (sharedEnv and sharedEnv.SecretQuestQueueBasicAttack) or SecretQuestQueueBasicAttack
        if type(queueFn) == "function" then
            return queueFn(targetRoot.Parent)
        end
        return false, "basic_attack_controller_unavailable"
    end

    pcall(function()
        local sharedEnv = type(getgenv) == "function" and getgenv() or nil
        if sharedEnv then
            sharedEnv.SecretQuestEquipSelectedCombatWeapon = SecretQuestEquipSelectedCombatWeapon
            sharedEnv.SecretQuestQueueBasicAttack = SecretQuestQueueBasicAttack
            sharedEnv.EquipHiddenWeapon = EquipHiddenWeapon
            sharedEnv.NameWeapon = NameWeapon
            sharedEnv.SecretQuestCombatWeaponAttack = SecretQuestCombatWeaponAttack
        end
    end)

    GetHiddenRaidHint = function()
        local flag = not HiddenEvent.hint

        if not flag then
            local time_ = HiddenEvent.hint.time
            flag = tick() - time_ > 20
        end

        if flag then
            local ok, result = pcall(function()
                return ReplicatedStorage.Modules.Net["RF/RequestNextRaidHint"]:InvokeServer()
            end)

            HiddenEvent.hint = { time = tick(), data = ok and type(result) == "table" and result or {} }

            if HiddenEvent.hint.data.Island and tonumber(HiddenEvent.hint.data.Seconds) then
                HiddenEvent.expectedBoss = {
                    key = os.date("!%Y%m%d%H", os.time() + tonumber(HiddenEvent.hint.data.Seconds) + 5),
                    hint = HiddenEvent.hint.data,
                }
            end
        end

        local expectedBoss = HiddenEvent.expectedBoss
        if not HiddenEvent.hint.data.Island and expectedBoss and expectedBoss.key == os.date("!%Y%m%d%H") and os.date("!*t").min < 8 then
            return { Island = expectedBoss.hint.Island, Boss = expectedBoss.hint.Boss, State = "Triggered", Seconds = 0 }
        end
        return HiddenEvent.hint.data
    end

    FindHiddenBoss = function(arg, arg2)
        for _, child in ipairs(workspace.Enemies:GetChildren()) do
            local position = child:GetPivot().Position

            if IsHiddenTarget(child) and ((position - arg2).Magnitude < 1500 or localPlayer:DistanceFromCharacter(position) < 1500) then
                for _, v6 in ipairs(arg) do
                    if string.find(child.Name, v6, 1, true) then
                        return child
                    end
                end
            end
        end
    end

    GetChargedClouds = function()
        return GetHiddenState("Electric Fighting Teacher", function(arg, arg2, arg3, arg4)
            if arg2 == "Charge" and typeof(arg3) == "Instance" then
                arg[arg3] = arg[arg3] or {}

                if typeof(arg4) == "Instance" and not table.find(arg[arg3], arg4) then
                    table.insert(arg[arg3], arg4)
                end
            elseif arg2 == "Split" and typeof(arg3) == "Instance" and type(arg4) == "table" then
                arg[arg3] = arg[arg3] or {}

                for _, v6 in ipairs(arg4) do
                    table.insert(arg[arg3], v6)
                end
            elseif arg2 == "Break" and typeof(arg3) == "Instance" then
                arg[arg3] = nil
            end
        end)
    end

    HitChargedCloud = function()
        for k, v6 in pairs(GetChargedClouds()) do
            local M1HitRegistry = nil

            for _, v7 in ipairs(v6) do
                if v7.Parent and v7:HasTag("M1HitRegistry") then
                    M1HitRegistry = v7
                    break
                else
                    M1HitRegistry = nil
                end
            end

            M1HitRegistry = M1HitRegistry or k.Parent and k:HasTag("M1HitRegistry") and k
            if M1HitRegistry then
                HitHiddenPart(M1HitRegistry)
                return true
            end
            GetChargedClouds()[k] = nil
        end
    end

    local function SecretQuestSendMobileTouchTap(x, y, holdDuration)
        local input = game:GetService("VirtualInputManager")
        if not input or type(input.SendTouchEvent) ~= "function" then
            return false, "touch_input_unavailable"
        end
        local touchId = 0
        local pressOK = pcall(function()
            input:SendTouchEvent(touchId, Enum.UserInputState.Begin.Value, x, y)
        end)
        if not pressOK then
            return false, "touch_press_failed"
        end
        task.wait(math.max(0.01, tonumber(holdDuration) or 0.04))
        local releaseOK = pcall(function()
            input:SendTouchEvent(touchId, Enum.UserInputState.End.Value, x, y)
        end)
        if not releaseOK then
            return false, "touch_release_failed"
        end
        return true, "touch_tap_sent"
    end

    PlayHiddenBellTune = function(arg, arg2)
        for i_, note in ipairs(arg.notes) do
            local str2 = tostring(note)
            local n = arg.start + (i_ - 1) * arg.beat
            local v6 = workspace
            local n3 = n + arg.good

            if v6:GetServerTimeNow() <= n3 then
                if str2 == "Fruit" and not GetHiddenFruitM1() then
                    pcall(EnsureHiddenFruit, "Echoes Through the Clouds")
                end

                local v7 = EquipHiddenWeapon(str2 == "Fruit" and "Blox Fruit" or str2)

                while not Runtime.Shutdown do
                    task.wait()

                    if v7 and v7.Parent ~= localPlayer.Character then
                        pcall(localPlayer.Character.Humanoid.EquipTool, localPlayer.Character.Humanoid, v7)
                    end

                    if not (workspace:GetServerTimeNow() >= n - 0.08 or not Settings["Auto Secret Quest"]) then
                        continue
                    end
                    break
                end

                FaceHiddenTarget(arg2.Position)

                if str2 == "Gun" and v7 then
                    local v8 = workspace.CurrentCamera:WorldToViewportPoint(arg2.Position)
                    local v9 = getupvalues(require(ReplicatedStorage.Controllers.CombatController).Attack)[9]

                    if type(v9) == "function" and v7.Parent == localPlayer.Character then
                        local guiInset = game:GetService("GuiService"):GetGuiInset()

                        pcall(v9, v7, {
                            UserInputType = Enum.UserInputType.Touch,
                            Position = Vector3.new(v8.X - guiInset.X, v8.Y - guiInset.Y, 0),
                        })
                    else
                        local touchSent = SecretQuestSendMobileTouchTap(v8.X, v8.Y, 0.035)
                        if not touchSent then pcall(function() v7:Activate() end) end
                    end
                elseif str2 == "Fruit" and v7 then
                    pcall(function()
                        VirtualInputManager:SendKeyEvent(true, "Z", false, game)
                    end)

                    pcall(function()
                        VirtualInputManager:SendKeyEvent(false, "Z", false, game)
                    end)
                elseif str2 == "Fruit" then
                    NotifyHiddenFruitM1("Echoes Through the Clouds")
                end

                if str2 ~= "Gun" then
                    HiddenModules.RegisterAttack:FireServer(0.3)
                    HiddenModules.RegisterHit:FireServer(arg2)
                end
            end
        end

        HiddenEvent.bellQuiet = tick() + 6
        task.wait(1)
    end

    FindHiddenRaidShip = function(arg)
        local v6 = nil
        local v7

        local function fn(arg2)
            for _, child in ipairs(arg2:GetChildren()) do
                if child:IsA("Model") and child ~= workspace.Map then
                    local v8 = string.lower(child.Name)

                    if string.find(v8, "ship", 1, true) or string.find(v8, "brigade", 1, true) or string.find(v8, "galleon", 1, true) or string.find(v8, "boat", 1, true) then
                        local ok, result = pcall(function()
                            return child:GetPivot().Position
                        end)

                        if ok then
                            local magnitude = (result - arg).Magnitude

                            if magnitude < 2500 and (not v7 or magnitude < v7) then
                                v6 = child
                                v7 = magnitude
                            end
                        end
                    end
                end
            end
        end

        fn(workspace)
        fn(workspace.Map)
        fn(workspace.Enemies)
        return v6
    end

    ListHiddenRaidShips = function(arg)
        local tbl9 = {}

        local function fn(arg2)
            for _, child in ipairs(arg2:GetChildren()) do
                if child:IsA("Model") and child ~= workspace.Map then
                    local v6 = string.lower(child.Name)

                    if string.find(v6, "brigade", 1, true) or string.find(v6, "ship", 1, true) or string.find(v6, "galleon", 1, true) then
                        local ok, result = pcall(function()
                            return child:GetPivot().Position
                        end)

                        if ok and (result - arg).Magnitude < 3000 then
                            table.insert(tbl9, { model = child, pos = result, dist = (result - arg).Magnitude })
                        end
                    end
                end
            end
        end

        fn(workspace.Enemies)
        fn(workspace)
        fn(workspace.Map)

        table.sort(tbl9, function(arg2, arg3)
            return arg2.dist < arg3.dist
        end)

        return tbl9
    end

    ListenHiddenRaidChat = function()
        if HiddenEvent.raidChat then
            return
        end
        local tbl9 = {}

        for _, descendant in ipairs(ReplicatedStorage:GetDescendants()) do
            if (descendant:IsA("RemoteEvent") or descendant:IsA("UnreliableRemoteEvent")) and string.find(descendant.Name, "Chat", 1, true) then
                table.insert(tbl9, descendant)
            end
        end

        if #tbl9 == 0 then
            return
        end
        HiddenEvent.raidChat = true

        local function fn(...)
            local str2 = ""

            local function fn2(arg)
                if type(arg) == "string" then
                    str2 ..= " " .. arg
                elseif type(arg) == "table" then
                    for _, v6 in pairs(arg) do
                        if type(v6) == "string" then
                            str2 ..= " " .. v6
                        end
                    end
                end
            end

            for _, v6 in ipairs({ ... }) do
                fn2(v6)
            end

            str2 = string.lower(str2)

            if string.find(str2, "pirate sails", 1, true) or string.find(str2, "fleet will be", 1, true) or string.find(str2, "lookouts have spotted", 1, true) then
                HiddenEvent.raidWarn = tick()
                HiddenNotify("Pirate fleet spotted, manning the fortress cannons", "raidwarn" .. math.floor(tick() / 60), "found")
            end
        end

        for _, v6 in ipairs(tbl9) do
            trackRuntimeConnection(v6.OnClientEvent:Connect(fn))
        end
    end

    GetCannonAimState = function(arg)
        if HiddenEvent.cannonState and HiddenEvent.cannonState.seat == arg then
            return HiddenEvent.cannonState
        end

        if tick() - (HiddenEvent.cannonScanAt or 0) < 3 then
            return nil
        end
        HiddenEvent.cannonScanAt = tick()

        for _, v6 in pairs(getgc(true)) do
            if type(v6) == "table" and rawget(v6, "targetYaw") ~= nil and rawget(v6, "seat") == arg then
                HiddenEvent.cannonState = v6
                return v6
            end
        end
    end

    SetCannonAim = function(arg, arg2)
        local center = arg.center
        local position = arg.seat.Position
        local vector = Vector3.new(arg2.X - center.X, 0, arg2.Z - center.Z)
        if vector.Magnitude < 40 then
            return
        end
        local vector2 = Vector3.new(arg2.X - position.X, 0, arg2.Z - position.Z)
        local restForward = vector2.Magnitude <= 0.01 and arg.restForward or vector2.Unit
        local n = math.clamp(arg2.Y - position.Y, -300, 60)
        local n3 = position + restForward * math.clamp(vector2.Magnitude, 8, 700) + Vector3.new(0, n, 0)
        local restForward2 = arg.restForward
        local targetYaw = (math.atan2(vector.Unit.X, vector.Unit.Z) - math.atan2(restForward2.X, restForward2.Z) + 3.1415926535897931) % 6.2831853071795862 - 3.1415926535897931
        local n4 = math.max(Vector3.new(n3.X - position.X, 0, n3.Z - position.Z).Magnitude, 8) / 180
        local targetPitch = math.clamp(math.atan2((n3.Y - position.Y + 2.25 + 0.5 * workspace.Gravity * n4 * n4) / n4, 180), 0, 1.1344640137963142)
        arg.targetYaw = targetYaw
        arg.targetPitch = targetPitch
        arg.yaw = targetYaw
        arg.pitch = targetPitch
        arg.yawVel = 0
        local model = arg.model
        local parent

        if model then
            parent = model
        else
            parent = arg.seat and arg.seat.Parent
        end

        local remotes = ReplicatedStorage:FindFirstChild("Remotes")
        remotes = remotes and remotes:FindFirstChild("MarineBusterAim")
        local flag = parent and remotes

        if flag then
            flag = tick() - (HiddenEvent.cannonRelay or 0) > 0.05
        end

        if flag then
            HiddenEvent.cannonRelay = tick()

            pcall(function()
                remotes:FireServer(parent, targetYaw, targetPitch)
            end)
        end
    end

    AimHiddenCannon = function(cannonTarget)
        local bonusMomentLocations = workspace.Map.MarineBase:FindFirstChild("BonusMoment_Locations")
        local humanoid = localPlayer.Character:FindFirstChildOfClass("Humanoid")
        local seatPart = humanoid and humanoid.SeatPart

        if not seatPart or seatPart.Parent.Name ~= "MarineBusterCannon" then
            local v6 = ipairs
            bonusMomentLocations = bonusMomentLocations and bonusMomentLocations:GetChildren() or {}
            local v7 = nil
            seatPart = nil

            for _, bonusMomentLocation in v6(bonusMomentLocations) do
                local seat = bonusMomentLocation.Name == "MarineBusterCannon" and bonusMomentLocation:FindFirstChild("Seat")
                local flag

                if seat then
                    flag = not seat.Occupant or seat.Occupant.Parent == localPlayer.Character
                else
                    flag = seat
                end

                if flag then
                    local magnitude = (seat.Position - cannonTarget).Magnitude

                    if not v7 or magnitude < v7 then
                        v7 = magnitude
                        seatPart = seat
                    end
                end
            end

            if not seatPart then
                return false
            end

            if localPlayer:DistanceFromCharacter(seatPart.Position) > 10 then
                HiddenMove(seatPart.CFrame * CFrame.new(0, 4, 0))
                return true
            end
            HiddenRelease()
            TweenManager.CancelTweenOnly()
            localPlayer.Character.HumanoidRootPart.CFrame = seatPart.CFrame * CFrame.new(0, 2, 0)
            task.wait(0.2)
            seatPart:Sit(humanoid)
            task.wait(0.6)
            HiddenEvent.cannonState = nil
        end

        local v6 = GetCannonAimState(seatPart)
        if not v6 then
            return false
        end
        HiddenEvent.cannonTarget = cannonTarget

        if not HiddenEvent.cannonLoop then
            HiddenEvent.cannonLoop = trackRuntimeConnection(game:GetService("RunService").RenderStepped:Connect(function(...) end))
        end

        pcall(SetCannonAim, v6, cannonTarget)
        task.wait(0.2)
        return true
    end

    FireHiddenCannon = function(arg)
        local bonusMomentLocations = workspace.Map.MarineBase:FindFirstChild("BonusMoment_Locations")
        local v6 = ipairs
        bonusMomentLocations = bonusMomentLocations and bonusMomentLocations:GetChildren() or {}
        local v7 = nil
        local v8 = nil

        for _, bonusMomentLocation in v6(bonusMomentLocations) do
            local seat = bonusMomentLocation.Name == "MarineBusterCannon" and bonusMomentLocation:FindFirstChild("Seat")

            if seat and (not seat.Occupant or seat.Occupant.Parent == localPlayer.Character) then
                local magnitude = (seat.Position - arg).Magnitude

                if not v7 or magnitude < v7 then
                    v7 = magnitude
                    v8 = seat
                end
            end
        end

        if not v8 then
            return false
        end
        local humanoid = localPlayer.Character:FindFirstChildOfClass("Humanoid")

        if humanoid.SeatPart ~= v8 then
            if localPlayer:DistanceFromCharacter(v8.Position) > 8 then
                HiddenMove(v8.CFrame * CFrame.new(0, 3, 0))
                return true
            end
            HiddenRelease()
            TweenManager.CancelTweenOnly()
            localPlayer.Character.HumanoidRootPart.CFrame = v8.CFrame * CFrame.new(0, 2, 0)
            task.wait(0.2)
            v8:Sit(humanoid)
            task.wait(0.5)
        end

        local currentCamera = workspace.CurrentCamera
        currentCamera.CFrame = CFrame.lookAt(v8.Position + Vector3.new(0, 12, 0) + (v8.Position - arg).Unit * 10, arg)
        task.wait(0.1)
        local v9, v10 = currentCamera:WorldToViewportPoint(arg)

        if not v10 then
            return false
        end
        local touchSent = SecretQuestSendMobileTouchTap(v9.X, v9.Y, 0.05)
        if not touchSent then
            return false
        end

        task.wait(0.6)
        return true
    end

    ShootHiddenCannon = function(arg)
        local humanoid = localPlayer.Character and localPlayer.Character:FindFirstChildOfClass("Humanoid")
        humanoid = humanoid and humanoid.SeatPart
        if not humanoid or humanoid.Parent.Name ~= "MarineBusterCannon" then
            return false
        end

        if tick() - (HiddenEvent.cannonShot or 0) < 1.2 then
            return true
        end
        local currentCamera = workspace.CurrentCamera
        local v6, v7 = currentCamera:WorldToViewportPoint(arg)

        if not v7 then
            currentCamera.CFrame = CFrame.lookAt(humanoid.Position + Vector3.new(0, 10, 0) + (humanoid.Position - arg).Unit * 8, arg)
            task.wait(0.12)
            v6, v7 = currentCamera:WorldToViewportPoint(arg)
        end

        if not v7 then
            return false
        end
        local touchSent = SecretQuestSendMobileTouchTap(v6.X, v6.Y, 0.06)
        if not touchSent then
            return false
        end
        HiddenEvent.cannonShot = tick()
        return true
    end

    LeaveHiddenCannon = function()
        local humanoid = localPlayer.Character and localPlayer.Character:FindFirstChildOfClass("Humanoid")

        if humanoid and humanoid.SeatPart and humanoid.SeatPart.Parent.Name == "MarineBusterCannon" then
            humanoid.Sit = false
            humanoid.Jump = true
        end
    end

    AttackHiddenSpot = function(arg)
        if localPlayer:DistanceFromCharacter(arg.Position) > 10 then
            HiddenMove(arg.CFrame * CFrame.new(0, 4, 4))
            return
        end
        HiddenHold(arg.CFrame * CFrame.new(0, 4, 4))
        EquipHiddenWeapon("Melee")

        if os.clock() - (HiddenEvent.lastHit or 0) >= 0.4 then
            HiddenEvent.lastHit = os.clock()
            HiddenModules.RegisterAttack:FireServer(0.3)
            HiddenModules.RegisterHit:FireServer(arg)
        end
    end

    RunMagmaOreCave = function()
        local magmaCave = workspace.Map:FindFirstChild("MagmaCave")
        local humanoidRootPart = localPlayer.Character and localPlayer.Character:FindFirstChild("HumanoidRootPart")
        if not magmaCave or not humanoidRootPart then
            return
        end
        local bonusMomentLocations = magmaCave:FindFirstChild("BonusMoment_Locations")
        bonusMomentLocations = bonusMomentLocations and bonusMomentLocations:FindFirstChildWhichIsA("BasePart")
        if not bonusMomentLocations or (humanoidRootPart.Position - bonusMomentLocations.Position).Magnitude > 1500 then
            return
        end

        for _, child in ipairs(workspace.Enemies:GetChildren()) do
            if child.Name == "Magma Drill" and IsHiddenTarget(child) then
                KillHiddenEnemy(child)
                HiddenEvent.checked = 0
                return "Destroy the Magma Drill"
            end
        end
    end

    FindAwakenedBoss = function(arg, arg2)
        for _, child in ipairs(workspace.Enemies:GetChildren()) do
            if child:GetAttribute("BossIndicatorAwakened") and IsHiddenTarget(child) then
                local flag = true

                if arg2 then
                    flag = false

                    for _, v6 in ipairs(arg2) do
                        if string.find(child.Name, v6, 1, true) then
                            flag = true
                        end
                    end
                end

                if flag and (not arg or (child:GetPivot().Position - arg).Magnitude < 3000) then
                    return child
                end
            end
        end
    end

    HitHiddenTriggers = function(arg, arg2)
        local v6 = nil
        local v7 = nil

        for _, v8 in ipairs(arg) do
            local descendants = HiddenGetDescendantsCached(v8, true)
            table.insert(descendants, v8)

            for _, descendant in ipairs(descendants) do
                if descendant:IsA("BasePart") and descendant:HasTag("M1HitRegistry") and (arg2 or descendant.Transparency < 1) then
                    local v9 = localPlayer:DistanceFromCharacter(descendant.Position)

                    if not v6 or v9 < v6 then
                        v6 = v9
                        v7 = descendant
                    end
                end
            end
        end

        if v7 then
            HitHiddenPart(v7)
            return true
        end
    end

    GetHiddenBossHour = function()
        local v6 = os.date("!%Y%m%d%H")

        if not HiddenEvent.bossHour or HiddenEvent.bossHour.key ~= v6 then
            HiddenEvent.bossHour = { key = v6, checked = {}, active = nil }
            local expectedBoss = HiddenEvent.expectedBoss

            if expectedBoss and expectedBoss.key == v6 then
                for _, v7 in ipairs(HiddenQuests) do
                    if v7.BossNames and not IsHiddenBossHinted(expectedBoss.hint, v7.HintIsland, v7.BossNames) then
                        HiddenEvent.bossHour.checked[v7.Name] = true
                    end
                end
            end
        end

        return HiddenEvent.bossHour
    end

    IsHiddenBossHinted = function(arg, arg2, arg3)
        if not arg.Island then
            return false
        end

        if table.find(arg3, arg.Boss) then
            return true
        end

        for _, v6 in ipairs(HiddenQuests) do
            if v6.BossNames and table.find(v6.BossNames, arg.Boss) then
                return false
            end
        end

        return arg.Island == arg2
    end

    IsHiddenHourUseful = function(arg)
        local v6 = GetHiddenRaidHint()
        if not v6 or not v6.Island or not v6.Boss then
            return true
        end

        for _, v7 in ipairs(HiddenQuests) do
            if arg["Sea1/" .. v7.Island .. "/" .. v7.Name] ~= true then
                if v7.BossNames then
                    if IsHiddenBossHinted(v6, v7.HintIsland or v7.Island, v7.BossNames) then
                        return true
                    end
                    continue
                end

                if v6.Island == (v7.HintIsland or v7.Island) then
                    return true
                end
            end
        end

        return false
    end

    GetActiveAwakenedBossInfo = function(progress)
        for _, child in ipairs(workspace.Enemies:GetChildren()) do
            if child:GetAttribute("BossIndicatorAwakened") and IsHiddenTarget(child) then
                local neededQuest = nil

                for _, quest in ipairs(HiddenQuests) do
                    local key = "Sea1/" .. quest.Island .. "/" .. quest.Name
                    if progress[key] ~= true and quest.BossNames then
                        for _, bossName in ipairs(quest.BossNames) do
                            if string.find(child.Name, bossName, 1, true) then
                                neededQuest = quest.Name
                                break
                            end
                        end
                    end
                    if neededQuest then
                        break
                    end
                end

                return {
                    Name = child.Name,
                    Needed = neededQuest ~= nil,
                    Quest = neededQuest,
                }
            end
        end

        return nil
    end

    DescribeAwakenedSituation = function(progress, hint)
        local parts = {}
        local active = GetActiveAwakenedBossInfo(progress)

        if active then
            table.insert(parts,
                "ACTIVE=" .. tostring(active.Name)
                .. " Needed=" .. (active.Needed and "YES" or "NO")
                .. (active.Quest and (" -> " .. active.Quest) or "")
            )
        else
            table.insert(parts, "ACTIVE=none")
        end

        if type(hint) == "table" and (hint.Boss or hint.Island) then
            local neededQuest = nil
            for _, quest in ipairs(HiddenQuests) do
                local key = "Sea1/" .. quest.Island .. "/" .. quest.Name
                if progress[key] ~= true and quest.BossNames
                    and IsHiddenBossHinted(hint, quest.HintIsland or quest.Island, quest.BossNames)
                then
                    neededQuest = quest.Name
                    break
                end
            end

            table.insert(parts,
                "HINT=" .. tostring(hint.Boss or "?")
                .. "@" .. tostring(hint.Island or "?")
                .. " State=" .. tostring(hint.State or "?")
                .. " T=" .. tostring(math.floor(tonumber(hint.Seconds) or 0))
                .. "s Needed=" .. (neededQuest and "YES" or "NO")
                .. (neededQuest and (" -> " .. neededQuest) or "")
            )
        else
            table.insert(parts, "HINT=none")
        end

        return table.concat(parts, " | ")
    end

    LogAwakenedSituation = function(progress, hint, force)
        local desc = DescribeAwakenedSituation(progress, hint)
        if force or Runtime.LastAwakenedSituation ~= desc then
            Runtime.LastAwakenedSituation = desc
            print("[SecretQuest][Awakened] " .. desc)
        end
        return desc
    end

    ListHiddenServers = function()
        local tbl9 = {}

        local ok, result = pcall(function()
            return ReplicatedStorage.__ServerBrowser:InvokeServer(1)
        end)

        if ok and type(result) == "table" then
            for k in pairs(result) do
                if type(k) == "string" then
                    tbl9[k] = true
                end
            end
        end

        return tbl9
    end

    QueueHiddenReload = function()
        return autoExecSetFile and autoExecSetFile(true) or false
    end

    HopHiddenServer = function()
        HiddenEvent.hopped = HiddenEvent.hopped or {}
        QueueHiddenReload()
        local v6 = ListHiddenServers()

        for i_ = 1, 2 do
            for k in pairs(v6) do
                if k ~= game.JobId and not HiddenEvent.hopped[k] then
                    HiddenEvent.hopped[k] = true
                    HiddenNotify("Dead boss hour, switching server", "hop" .. k, "travel")

                    local function fn()
                        ReplicatedStorage.__ServerBrowser:InvokeServer("teleport", k)
                    end

                    pcall(fn)
                    return true
                end
            end

            HiddenEvent.hopped = {}
        end

        return false
    end

    RunChefsKiss = function(arg)
        local chefMissing = HiddenEvent.chefMissing
        local flag

        if chefMissing then
            local time_ = HiddenEvent.chefMissing.time
            flag = tick() - time_ < 300
        else
            flag = chefMissing
        end

        if flag then
            local v6 = GatherChefIngredients(arg)
            if v6 then
                return v6
            end
            HiddenEvent.chefMissing = nil
            HiddenEvent.cooked = 0
        end

        local cauldronMoment = workspace.Map.Pirate:FindFirstChild("Cauldron_Moment")

        if cauldronMoment then
            cauldronMoment = cauldronMoment:FindFirstChild("Cauldron") or cauldronMoment:FindFirstChildWhichIsA("BasePart", true)
        end

        local flag2 = not cauldronMoment

        if not flag2 then
            flag2 = tick() - (HiddenEvent.cooked or 0) <= 15
        end

        if flag2 then
            return
        end

        if not HiddenSettle(cauldronMoment:GetPivot().Position + Vector3.new(0, 3, 6), 10) then
            return "Go to the tavern cauldron"
        end
        HiddenEvent.cooked = tick()
        local response = arg:InvokeServer("OpenCauldron")
        if type(response) ~= "table" then
            return "Waiting for the cauldron to open"
        end
        local tbl9 = {}
        local v6 = ipairs
        local slots = response.Slots or {}

        for _, slot in v6(slots) do
            if not response.Placed[slot] then
                local v7 = pairs
                local owned = response.Owned and response.Owned[slot] or {}
                local flag3 = nil

                for k, v8 in v7(owned) do
                    if not (v8 > 0) then
                        flag3 = nil
                    else
                        local response2 = arg:InvokeServer("Insert", k)

                        if type(response2) == "table" then
                            flag3 = true
                            response = response2
                            break
                        else
                            flag3 = nil
                        end
                    end
                end

                if not flag3 then
                    table.insert(tbl9, tostring(response.Examples and response.Examples[slot] and response.Examples[slot][1] or slot))
                end
            end
        end

        if #tbl9 > 0 then
            arg:FireServer("CloseCauldron")
            HiddenNotify("Chef's Kiss needs: " .. table.concat(tbl9, ", "), "chefmissing", "warning")
            HiddenEvent.chefMissing = {time = tick(),
                text = "Chef's Kiss needs " .. table.concat(tbl9, ", "),
                needs = response.Slots
            }
            return HiddenEvent.chefMissing.text, true
        end

        local response2 = arg:InvokeServer("Cook")
        arg:FireServer("CloseCauldron")
        HiddenEvent.awakened = HiddenEvent.awakened or {}

        if response2 == "Cooked" then
            HiddenEvent.awakened["Chef's Kiss"] = tick()
            HiddenNotify("Chef's Kiss: recipe cooked, the Chef is awakening", "chefcooked", "success")
        end

        return "Cook the Chef's recipe"
    end

    CreateBossQuest = function(arg, active, arg2, arg3, arg4, arg5)
        return {
            Island = arg,
            Name = active,
            HintIsland = arg2,
            BossNames = arg3,
            RetryDelay = 300,
            Precheck = function(arg6)
                local v6 = GetHiddenBossHour()
                local flag = IsHiddenBossHinted(arg6, arg2, arg3) or v6.active == active
                local flag2

                if flag then
                    flag2 = flag
                else
                    flag2 = tick() - ((HiddenEvent.announced or {})[active] or 0) < 400
                end

                if flag2 then
                    return true
                end

                if v6.active then
                    return false, "awakened boss is on " .. tostring(v6.active) .. " this hour"
                end
                return false, "waiting for the XX:50 boss hint"
            end,
            Run = function(arg6)
                local v6 = GetHiddenIsland(arg)
                local position = v6 and v6.World.Position or localPlayer.Character:GetPivot().Position
                FindHiddenBoss(arg3, position)
                HiddenEvent.awakened = HiddenEvent.awakened or {}
                local v7 = FindAwakenedBoss(position, arg3)

                if v7 then
                    GetHiddenBossHour().active = active
                    HiddenEvent.bossFight = { quest = active, time = tick() }
                    KillHiddenEnemy(v7)
                    HiddenEvent.checked = 0
                    return "Defeat the awakened " .. v7.Name
                end

                local v8 = GetHiddenBossHour()
                local v9 = GetHiddenRaidHint()
                local v10 = IsHiddenBossHinted(v9, arg2, arg3)

                if arg6.Active and not v10 and os.date("!*t").min >= 12 then
                    v8.checked[active] = true
                    v8.active = nil
                    return arg3[1] .. " window passed this hour, wait for XX:50 hint", true
                end
if arg6.Active then
                    v8.active = active

                    if arg4 then
                        local v11, v12 = arg4(arg6)
                        if v11 then
                            return v11, v12
                        end
                    end

                    return "Waiting for " .. arg3[1] .. " to awaken"
                end

                if v8.active == active then
                    v8.active = nil
                end

                if v10 then
                    local num = tonumber(v9.Seconds)
                    local flag = arg5

                    if arg5 then
                        flag = v9.State == "Triggered"

                        if not flag then
                            flag = (num or math.huge) <= 0
                        end
                    end

                    if flag then
                        local v11, v12 = arg5(arg6)
                        if v11 then
                            return v11, v12
                        end
                    end

                    return arg3[1] .. " stirs on " .. arg .. (num and " in ~" .. FormatMagnetTime(num) or " soon"), (num or 0) > 180
                end

                v8.checked[active] = true
                return "No awakened " .. arg3[1] .. " this hour", true
            end,
        }
    end

    do
        local tbl9 = {}

        local Jungle = CreateBossQuest("Jungle", "Banana Tree", "Jungle", { "Gorilla King" }, function()
            local v6 = GetHiddenState("Banana Tree", function(arg, arg2, arg3)
                if arg2 == "Availability" then
                    arg.tree = typeof(arg3) == "Instance" and arg3 or nil
                elseif arg2 == "Reset" or arg2 == "Finale" then
                    arg.tree = nil
                end
            end)

            if HitHiddenTriggers({ v6.tree and v6.tree.Parent and v6.tree or workspace.Map.Jungle:FindFirstChild("BananaTrees") }) then
                return "Shake the banana tree"
            end
        end)

        local v6 = CreateBossQuest("Frozen Village", "Frozen Defense", "Frozen Village", { "Yeti" }, function()
            local bonusMomentLocations = workspace.Map.Ice:FindFirstChild("BonusMoment_Locations")
            local v6 = ipairs
            local descendants = HiddenGetDescendantsCached(bonusMomentLocations)
            local v7 = nil
            local v8 = nil

            for _, descendant in v6(descendants) do
                local attribute = descendant:GetAttribute("FrozenDefenseRockPresent")
                local isBasePart = descendant:IsA("BasePart") and descendant or descendant:IsA("Model") and (descendant.PrimaryPart or descendant:FindFirstChildWhichIsA("BasePart", true))

                if attribute ~= nil and attribute ~= false and isBasePart then
                    local v9 = localPlayer:DistanceFromCharacter(isBasePart.Position)

                    if not v7 or v9 < v7 then
                        v7 = v9
                        v8 = isBasePart
                    end
                end
            end

            if v8 then
                AttackHiddenSpot(v8)
                return "Break the cursed ice rocks"
            end

            if HitHiddenTriggers({ bonusMomentLocations }) then
                return "Break the cursed ice rocks"
            end
            local bossFight = HiddenEvent.bossFight
            local flag = bossFight and bossFight.quest == "Frozen Defense"

            if flag then
                local time_ = bossFight.time
                flag = tick() - time_ < 240
            end

            if flag then
                local position = GetHiddenIsland("Frozen Village")
                position = position and position.World.Position

                for _, child in ipairs(workspace.NPCs:GetChildren()) do
                    if string.find(string.lower(child.Name), "villager", 1, true) and position and (child:GetPivot().Position - position).Magnitude < 900 then
                        if not HiddenSettle(child:GetPivot().Position + Vector3.new(0, 2, 4), 8) then
                            return "Go to " .. child.Name
                        end
                        TalkHiddenQuestNpc(child.Name, { "Yeti", "thank", "reward", "done" })
                        HiddenEvent.bossFight = nil
                        return "Report the Yeti to " .. child.Name
                    end
                end
            end
        end)

        local v7 = CreateBossQuest("Magma Village", "One Last Eruption", "Magma Village", { "Magma Admiral", "Magma General" }, function(arg)
            local v7 = GetHiddenState("One Last Eruption", function(arg2, arg3, spots)
                if arg3 == "Setup" and type(spots) == "table" then
                    arg2.spots = spots
                    arg2.destroyed = {}
                elseif arg3 == "Destroyed" and arg2.destroyed then
                    arg2.destroyed[spots] = true
                end
            end)

            if not v7.spots then
                if tick() - (v7.asked or 0) > 5 then
                    v7.asked = tick()
                    arg:FireServer("Init")
                end

                return "Waiting for the lava fissures"
            end

            local bonusMomentLocations = workspace.Map.Magma:FindFirstChild("BonusMoment_Locations")
            local v8 = nil
            local v9 = nil

            for k, spot in pairs(v7.spots) do
                if not v7.destroyed[k] then
                    local v10 = localPlayer:DistanceFromCharacter(spot.Position)

                    if not v8 or v10 < v8 then
                        v8 = v10
                        v9 = spot
                    end
                end
            end

            if not v9 then
                return
            end

            if v8 > 10 then
                HiddenMove(v9 * CFrame.new(0, 4, 3))
                return "Go to the next lava fissure"
            end
            local v10 = ipairs
            bonusMomentLocations = bonusMomentLocations and bonusMomentLocations:GetChildren() or {}
            local v11 = nil
            local v12 = nil

            for _, bonusMomentLocation in v10(bonusMomentLocations) do
                if bonusMomentLocation.Name == "Volcano Fissure" and bonusMomentLocation:IsA("BasePart") then
                    local magnitude = (bonusMomentLocation.Position - v9.Position).Magnitude

                    if not v11 or magnitude < v11 then
                        v11 = magnitude
                        v12 = bonusMomentLocation
                    end
                end
            end

            HiddenHold(v9 * CFrame.new(0, 4, 3))
            EquipHiddenWeapon("Melee")
            HiddenModules.RegisterAttack:FireServer(0.3)
            local v13 = nil
            local v14 = nil

            for _, child in ipairs(workspace:GetChildren()) do
                if child.Name == "MagmaFissure" and child:IsA("Model") then
                    local ok, result = pcall(child.GetPivot, child)
                    ok = ok and (result.Position - v9.Position).Magnitude

                    if ok and (not v13 or ok < v13) then
                        v13 = ok
                        v14 = child
                    end
                end
            end

            if v14 and v13 < 25 then
                local flag = false

                for _, descendant in ipairs(HiddenGetDescendantsCached(v14)) do
                    if descendant:IsA("BasePart") then
                        HiddenModules.RegisterHit:FireServer(descendant)
                        flag = true
                    end
                end

                if not flag then
                    HiddenModules.RegisterHit:FireServer(v14)
                end
            elseif v12 then
                HiddenModules.RegisterHit:FireServer(v12)
            end

            pcall(getgenv().ClickM1)
            task.wait(0.35)
            return "Break the lava fissures"
        end)

        local Fountain = CreateBossQuest("Fountain", "Fountain Wire Repair", "Fountain City", { "Cyborg" }, function()
            if HitHiddenTriggers({ workspace._WorldOrigin:FindFirstChild("FountainWireNodes") }, true) then
                return "Repair the sparking wires"
            end
        end)

        local v8 = CreateBossQuest("Marine Fortress", "Fortress Under Fire", "Marine Fortress", { "Vice Admiral" }, function()
            local bonusMomentLocations = workspace.Map.MarineBase:FindFirstChild("BonusMoment_Locations")
            bonusMomentLocations = bonusMomentLocations and bonusMomentLocations:FindFirstChild("MainBase")
            if not bonusMomentLocations then
                return
            end
            local y = nil
            local v8 = nil

            for _, descendant in ipairs(HiddenGetDescendantsCached(bonusMomentLocations)) do
                if descendant:IsA("BasePart") and descendant.Transparency < 1 and (descendant:HasTag("M1HitRegistry") or descendant.Name:find("Target")) then
                    if not y or descendant.Position.Y > y then
                        y = descendant.Position.Y
                        v8 = descendant
                    end
                end
            end

            local boundingBox, v9 = bonusMomentLocations:GetBoundingBox()
            if FireHiddenCannon(v8 and v8.Position or boundingBox.Position + Vector3.new(0, v9.Y / 4, 0)) then
                return "Shell the fortress building with the cannon"
            end
        end)

        local SkyArea2 = CreateBossQuest("SkyArea2", "The Tyrant Awakens", "Upper Skylands", {"Wysper",
            "Sky Warlord",
            "Tyrant"
        }, function()
            local skyArea2 = workspace.Map:FindFirstChild("SkyArea2")
            local v9 = HitHiddenTriggers
            local tbl10 = {}
            local tyrantClouds = skyArea2 and skyArea2:FindFirstChild("TyrantClouds")
            skyArea2 = skyArea2 and skyArea2:FindFirstChild("BonusMoment_Locations")
            tbl10[1] = tyrantClouds
            tbl10[2] = skyArea2
            if v9(tbl10) then
                return "Break the dark clouds"
            end
        end)

        local SkyArea22 = CreateBossQuest("SkyArea2", "Echoes Through the Clouds", "Upper Skylands", { "Thunder God", "Lightning God" }, function()
            local v9 = GetHiddenState("Echoes Through the Clouds", function(arg, arg2, arg3, arg4, arg5, arg6, arg7)
                if arg2 == "Listen" and type(arg3) == "table" and type(arg4) == "number" and type(arg5) == "number" then
                    arg.round = { notes = arg3, start = arg4, beat = arg5, good = tonumber(arg7) or 0.7 }
                    arg.listen = tick()
                elseif arg2 == "Finale" or arg2 == "Witness" or arg2 == "SetActive" then
                    arg.round = nil
                end
            end)

            local goldenBell = workspace.Map:FindFirstChild("SkyArea2") and workspace.Map.SkyArea2:FindFirstChild("Golden Bell")

            if goldenBell then
                goldenBell = goldenBell:FindFirstChild("Bell", true) or goldenBell:FindFirstChildWhichIsA("BasePart", true)
            end

            if not goldenBell then
                return
            end

            if not HiddenSettle(goldenBell.Position + Vector3.new(0, 2, 7), 10) then
                return "Go to the Golden Bell"
            end
            local round = v9.round
            local flag

            if round then
                local n = round.start + #round.notes * round.beat
                flag = workspace:GetServerTimeNow() < n
            else
                flag = round
            end

            if flag then
                v9.round = nil
                PlayHiddenBellTune(round, goldenBell)
                return "Play the bell tune (" .. #round.notes .. " notes)"
            end

            local flag2 = tick() < (HiddenEvent.bellQuiet or 0)

            if not flag2 then
                flag2 = tick() - (v9.listen or 0) < 12
            end

            if flag2 then
                return "Listen to the bell"
            end
            EquipHiddenWeapon("Melee")
            HiddenModules.RegisterAttack:FireServer(0.3)
            HiddenModules.RegisterHit:FireServer(goldenBell)
            task.wait(1)
            return "Ring the Golden Bell"
        end)

        local v9 = CreateBossQuest("Underwater City", "Pearl of the Deep", "Underwater City", { "Fishman Lord" }, function(arg)
            if not HiddenEvent.clamListener then
                HiddenEvent.clamListener = ListenHiddenMoment("Pearl of the Deep", function(arg2, arg3)
                    if arg2 == "ClamRespawned" and HiddenEvent.openedClams then
                        HiddenEvent.openedClams[arg3] = nil
                    elseif arg2 == "SetActive" or arg2 == "Loaded" then
                        HiddenEvent.openedClams = {}
                    end
                end)
            end

            HiddenEvent.openedClams = HiddenEvent.openedClams or {}
            if os.date("!*t").min >= 45 then
                return "Saving the clams for the XX:00 Fishman Lord window", true
            end
            local position = localPlayer.Character:GetPivot().Position

            for _, child in ipairs(workspace.Enemies:GetChildren()) do
                if IsHiddenTarget(child) and string.find(child.Name, "Mimic") and (child:GetPivot().Position - position).Magnitude < 300 then
                    KillHiddenEnemy(child)
                    return "Defeat the mimic clam"
                end
            end

            local v9 = nil
            local v10 = nil

            for _, v11 in ipairs(game:GetService("CollectionService"):GetTagged("PearlClam")) do
                local isBasePart = v11:IsA("BasePart") and v11 or v11:FindFirstChildWhichIsA("BasePart", true)

                if isBasePart and v11:IsDescendantOf(workspace) and not HiddenEvent.openedClams[v11] then
                    local v12 = localPlayer:DistanceFromCharacter(isBasePart.Position)

                    if not v9 or v12 < v9 then
                        v9 = v12
                        v10 = v11
                    end
                end
            end

            if not v10 then
                local v11 = FindHiddenBoss({ "Fishman Lord" }, position)
                if v11 then
                    KillHiddenEnemy(v11)
                    return "Defeat Fishman Lord while the clams refill"
                end
                return "Waiting for the clams to reappear", true
            end

            if HiddenSettle((v10:IsA("BasePart") and v10 or v10:FindFirstChildWhichIsA("BasePart", true)).CFrame * Vector3.new(0, 0, -3.5) + Vector3.new(0, 2, 0), 9) then
                local response = arg:InvokeServer("OpenClam", v10)
                HiddenEvent.openedClams[v10] = tick()
                HiddenEvent.arrived = nil

                if response == "Black" then
                    task.wait(1.5)

                    for i_ = 1, 5 do
                        if arg:InvokeServer("ClaimPearl") == true then
                            HiddenEvent.awakened["Pearl of the Deep"] = tick()
                            HiddenNotify("Found the black pearl, the Fishman Lord awakens", nil, "found")
                            break
                        else
                            task.wait(1)
                        end
                    end
                end
            end

            return "Search the clams for the black pearl"
        end)

        local v10 = CreateBossQuest("Pirate Village", "Chef's Kiss", "Pirate Village", { "Chef" }, RunChefsKiss, RunChefsKiss)

        local Prison = CreateBossQuest("Prison", "Lever Jailbreak", "Prison", { "Warden" }, function(arg)
            local bonusMomentLocations = workspace.Map.Prison:FindFirstChild("BonusMoment_Locations", true)
            bonusMomentLocations = bonusMomentLocations and bonusMomentLocations:FindFirstChild("Levers")
            if not bonusMomentLocations then
                return
            end
            local tbl10 = {}

            for _, child in ipairs(bonusMomentLocations:GetChildren()) do
                local lever = child:FindFirstChild("Lever")

                if lever then
                    table.insert(tbl10, lever)
                end
            end

            table.sort(tbl10, function(arg2, arg3)
                if math.abs(arg2.Position.X - arg3.Position.X) <= 0.001 then
                    return arg2.Position.Z < arg3.Position.Z
                end
                return arg2.Position.X < arg3.Position.X
            end)

            local leverPuzzle = HiddenEvent.leverPuzzle or { known = {}, pulled = 0, wrong = {} }
            HiddenEvent.leverPuzzle = leverPuzzle
            local v11

            if leverPuzzle.pulled < #leverPuzzle.known then
                v11 = leverPuzzle.known[leverPuzzle.pulled + 1]
            else
                local tbl11 = { 2, 3, 4, 1 }

                for i_ = 1, #tbl10 do
                    if not table.find(tbl11, i_) then
                        table.insert(tbl11, i_)
                    end
                end

                v11 = tbl11[#leverPuzzle.known + 1]
                local flag = v11 and v11 <= #tbl10 and not table.find(leverPuzzle.known, v11) and not leverPuzzle.wrong[#leverPuzzle.known + 1 .. ":" .. v11]
                local v12 = nil

                if not flag then
                    v11 = v12
                end

                for _, v13 in ipairs(tbl11) do
                    if not v11 then
                        if v13 <= #tbl10 and not table.find(leverPuzzle.known, v13) and not leverPuzzle.wrong[#leverPuzzle.known + 1 .. ":" .. v13] then
                            v11 = v13
                        end

                        continue
                    end

                    break
                end
            end

            if not v11 then
                HiddenEvent.leverPuzzle = nil
                return
            end
            local vector = Vector3.zero

            for _, v12 in ipairs(tbl10) do
                vector += v12.Position / #tbl10
            end

            HiddenEvent.stallGrace = tick() + 5

            if HiddenSettle(vector + Vector3.new(0, 3, 8), 12) then
                local response = arg:InvokeServer("Pull", v11)
                local result = type(response) == "table" and response.Result or response

                if result == "Accepted" then
                    if leverPuzzle.pulled == #leverPuzzle.known then
                        table.insert(leverPuzzle.known, v11)
                    end

                    leverPuzzle.pulled = leverPuzzle.pulled + 1
                elseif result == "Solved" then
                    HiddenEvent.leverPuzzle = nil
                elseif result == "Reset" then
                    if leverPuzzle.pulled == #leverPuzzle.known then
                        leverPuzzle.wrong[#leverPuzzle.known + 1 .. ":" .. v11] = true
                    end

                    leverPuzzle.pulled = 0
                end

                task.wait(0.4)
            end

            return "Solve the lever puzzle (" .. #leverPuzzle.known .. "/" .. #tbl10 .. ")"
        end)

        tbl9[1] = Jungle
        tbl9[2] = v6
        tbl9[3] = v7
        tbl9[4] = Fountain
        tbl9[5] = v8
        tbl9[6] = SkyArea2
        tbl9[7] = SkyArea22
        tbl9[8] = v9
        tbl9[9] = v10
        tbl9[10] = Prison

        tbl9[11] = {
            Island = "Prison",
            Name = "Escape from Alcatraz",
            Run = function(arg)
                local prisoners = arg.MiscData and arg.MiscData.Prisoners
                prisoners = type(prisoners) == "table" and prisoners or {}
                local prisonerKey = HiddenEvent.prisonerKey
                local v11 = prisonerKey and prisoners[prisonerKey]

                if not v11 or typeof(v11.Model) ~= "Instance" or not v11.Model.Parent then
                    local v12 = nil
                    prisonerKey = nil
                    v11 = nil

                    for k, prisoner in pairs(prisoners) do
                        local model = prisoner.Model

                        if typeof(model) == "Instance" and model.Parent then
                            local v13 = localPlayer:DistanceFromCharacter(model:GetPivot().Position)

                            if not v12 or v13 < v12 then
                                v12 = v13
                                prisonerKey = k
                                v11 = prisoner
                            end
                        end
                    end

                    HiddenEvent.prisonerKey = prisonerKey
                end

                if not v11 then
                    return "Waiting for prisoners to escape", true
                end
                local model = v11.Model
                local flag = HiddenEvent.provoked == model

                if flag then
                    flag = tick() - (HiddenEvent.provokedAt or 0) > 25
                end

                if flag then
                    HiddenEvent.provoked = nil
                end

                if HiddenEvent.provoked ~= model then
                    local n = model:GetPivot() * CFrame.new(0, 1.5, 6)

                    if localPlayer:DistanceFromCharacter(model:GetPivot().Position) > 12 then
                        HiddenMove(n)
                    else
                        HiddenHold(n)
                        HiddenEvent.provokeTry = HiddenEvent.provokeTry or {}

                        if tick() - (HiddenEvent.provokeTry[prisonerKey] or 0) > 1.5 then
                            HiddenEvent.provokeTry[prisonerKey] = tick()
                            arg:InvokeServer("Provoke", prisonerKey)
                            local v12 = HiddenEvent
                            local v13 = HiddenEvent
                            local now = tick()
                            v12.provoked = model
                            v13.provokedAt = now
                        end
                    end

                    return "Confront the escaping prisoner (" .. tostring(prisonerKey) .. ")"
                end

                HiddenEvent.stallGrace = tick() + 5
                local humanoidRootPart = model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart

                if humanoidRootPart then
                    HitHiddenPart(humanoidRootPart)

                    if model:FindFirstChildOfClass("Humanoid") then
                        SizePart(model)
                        pcall(BringMob, model)
                        UsedualFlock()
                        local cFrame = humanoidRootPart.CFrame
                        getgenv().AimPos = cFrame
                        HiddenMove(GetHiddenFarmCFrame(model))
                        getgenv().ClickM1(model, true)
                    end
                end

                return "Catch the prisoner (" .. tostring(prisonerKey) .. ")"
            end,
        }

        tbl9[12] = {
            Island = "Prison",
            Name = "Don Megalo",
            Run = function(arg)
                local v11 = GetHiddenState("Don Megalo", function(arg2, arg3, stage)
                    if arg3 == "Stage" then
                        arg2.stage = stage
                    elseif arg3 == "GateUnlocked" then
                        arg2.gateOpen = true
                    end
                end)

                if tick() - (v11.initialized or 0) > 30 then
                    v11.initialized = tick()
                    arg:FireServer("Init")
                    task.wait(1)
                end

                local v12 = FindHiddenEnemyMatch({ "Megalo Guard", "Bouncer" }, Vector3.new(5277, 5, 743), 900)
                if v12 then
                    KillHiddenEnemy(v12)
                    return "Defeat " .. v12.Name
                end
                local SharkCape = GetPrisonLocation("SharkCape")

                if SharkCape and v11.gateOpen then
                    if HiddenSettle(SharkCape + Vector3.new(0, 1.5, 3), 8) then
                        arg:FireServer("BouncerReady")
                        local v13 = FindHiddenPromptNear({ workspace.Map.Prison, workspace._WorldOrigin }, SharkCape, 25)

                        if v13 then
                            HoldHiddenPrompt(v13)
                        end

                        if arg:InvokeServer("TakeCape") == true then
                            arg:InvokeServer("ClaimCape")
                            HiddenEvent.checked = 0
                        end

                        task.wait(1)
                    end

                    return "Hold to steal Don Megalo's coat"
                end

                local MegaloGate = GetPrisonLocation("MegaloGate")

                if MegaloGate and not v11.gateOpen then
                    local Key = GetPrisonLocation("Key")

                    if Key and not v11.hasKey then
                        if HiddenSettle(Key + Vector3.new(0, 3, 3), 8) then
                            v11.hasKey = arg:InvokeServer("TakeKey") == true
                            task.wait(1)
                        end

                        return "Find the cell key"
                    end

                    if HiddenSettle(MegaloGate + Vector3.new(0, 3, 4), 8) then
                        v11.gateOpen = arg:InvokeServer("Unlock") == true
                        task.wait(1)
                    end

                    return "Unlock the tower gate"
                end

                return "Waiting for Don Megalo's tower", true
            end,
        }

        tbl9[13] = {
            Island = "Magma Village",
            Name = "Magma Ore Extraction",
            RetryDelay = 600,
            NoMoment = function()
                return RunMagmaOreCave()
            end,
            Run = function(arg)
                local v11 = RunMagmaOreCave()
                if v11 then
                    return v11
                end
                local magmaOreExtraction = HiddenEvent.announced and HiddenEvent.announced["Magma Ore Extraction"]
                local flag = not arg.Active

                if flag then
                    flag = not (magmaOreExtraction and tick() - magmaOreExtraction < 900)
                end

                if flag then
                    return "Waiting for the drilling at Magma Village", true
                end
                local backArea = workspace.Map.Magma:FindFirstChild("BackArea")
                backArea = backArea and backArea:FindFirstChild("Elevator")
                backArea = backArea and backArea:FindFirstChild("Part")
                if not backArea then
                    return "Waiting for the drilling at Magma Village", true
                end
                local humanoidRootPart = localPlayer.Character.HumanoidRootPart

                if HiddenGoTo(backArea.Position + Vector3.new(0, 4, 0), 6) then
                    HiddenHold(CFrame.new(backArea.Position + Vector3.new(0, 4, 0)))
                    pcall(firetouchinterest, humanoidRootPart, backArea, 0)
                    task.wait(0.2)
                    pcall(firetouchinterest, humanoidRootPart, backArea, 1)
                    task.wait(3)
                end

                return "Take the mine elevator"
            end,
        }

        tbl9[14] = {
            Island = "Frozen Village",
            Name = "Snowman",
            Run = function(arg)
                return BuildHiddenSnowman(arg)
            end,
        }

        tbl9[15] = {
            Island = "Marine Fortress",
            Name = "Battle Plans",
            RetryDelay = 300,
            Run = function(arg)
                ListenHiddenRaidChat()

                local v11 = GetHiddenState("Battle Plans", function(arg2, arg3)
                    if arg3 == "RaidStart" then
                        arg2.raid = tick()
                        arg2.failed = nil
                    elseif arg3 == "Failed" then
                        arg2.raid = nil
                        arg2.failed = tick()
                    end
                end)

                local position = workspace.Map.MarineBase:GetPivot().Position
                local bonusMomentLocations = workspace.Map.MarineBase:FindFirstChild("BonusMoment_Locations")
                bonusMomentLocations = bonusMomentLocations and bonusMomentLocations:FindFirstChild("PirateShip_Spawn")
                bonusMomentLocations = bonusMomentLocations and bonusMomentLocations.Position or position
                local v12 = ListHiddenRaidShips(bonusMomentLocations)
                local battlePlans = (HiddenEvent.announced or {})["Battle Plans"]
                local raidWarn = HiddenEvent.raidWarn

                if raidWarn then
                    local raidWarn2 = HiddenEvent.raidWarn
                    raidWarn = tick() - raidWarn2 < 900
                end

                raidWarn = raidWarn or battlePlans and tick() - battlePlans < 900
                local raid = v11.raid

                if raid then
                    local raid2 = v11.raid
                    raid = tick() - raid2 < 900
                end

                if not arg.Active and not raid and not raidWarn and #v12 == 0 then
                    LeaveHiddenCannon()
                    return "Waiting for pirates to raid the Marine Fortress", true
                end
                HiddenEvent.stallGrace = tick() + 60
                local v13 = v12[1]

                if v13 and v13.model.Parent then
                    local model = v13.model
                    if not AimHiddenCannon(v13.pos) then
                        return "Boarding the fortress cannon"
                    end

                    if ShootHiddenCannon(v13.pos) then
                        return "Shelling " .. model.Name .. " (" .. #v12 .. " ships left)"
                    end
                    return "Aiming the cannon at " .. model.Name
                end

                if AimHiddenCannon(bonusMomentLocations + Vector3.new(0, 20, 0)) then
                    return "Manning the cannon, waiting for the pirate fleet"
                end
                return "Go to the fortress cannon"
            end,
        }

        tbl9[16] = {
            Island = "Colosseum",
            Name = "Crowd Favorite",
            RetryDelay = 600,
            Run = function()
                local v11 = GetHiddenState("Crowd Favorite", function(arg, arg2, target, fill)
                    if arg2 == "ShowTarget" then
                        arg.target = target
                    elseif arg2 == "Hit" then
                        arg.fill = fill
                    elseif arg2 == "SetActive" then
                        arg.active = target == true
                    end
                end)

                local target = v11.target or workspace:FindFirstChild("Ring")
                local v12 = ipairs
                local descendants = target and target.Parent and HiddenGetDescendantsCached(target) or {}
                local v13 = nil

                for _, descendant in v12(descendants) do
                    if descendant:IsA("BasePart") and descendant:HasTag("M1HitRegistry") then
                        v13 = descendant
                        break
                    else
                        v13 = nil
                    end
                end

                if not v13 then
                    return "Waiting for a Colosseum target", true
                end
                HitHiddenPart(v13)
                if v11.active then
                    return "Crowd show: " .. math.floor((tonumber(v11.fill) or 0) * 100) .. "%"
                end
                return "Hit the ring to start the show"
            end,
        }

        tbl9[17] = {
            Island = "SkyArea2",
            Name = "Temple Intel",
            Run = function(arg)
                return RunHiddenTempleIntel(arg)
            end,
        }

        tbl9[18] = {
            Island = "Pirate Village",
            Name = "Tavern Brawl",
            RetryDelay = 600,
            Run = function(arg)
                local v11 = GetHiddenState("Tavern Brawl", function(arg2, arg3, arg4)
                    if arg3 == "SetAvailable" then
                        arg2.available = arg4 == true
                    elseif arg3 == "BreachStart" then
                        arg2.stage = "breach"
                    elseif arg3 == "DoorsBurst" then
                        arg2.stage = "inside"
                    elseif arg3 == "FightStart" then
                        arg2.stage = "fight"
                    elseif arg3 == "GangUpStart" then
                        arg2.stage = "gang"
                    elseif arg3 == "BrawlersDefeated" then
                        arg2.stage = "defeated"
                    elseif arg3 == "ResetProgress" then
                        arg2.stage = nil
                        arg2.sent = {}
                    end
                end)

                local tavernNEW = workspace.Map.Pirate:FindFirstChild("TavernNEW", true)
                tavernNEW = tavernNEW and tavernNEW:FindFirstChild("TavernDoor", true)
                local position = tavernNEW and tavernNEW:GetPivot().Position or Vector3.new(-1121, 14, 4121)

                if v11.stage == "defeated" then
                    local tavernOwner = workspace.Terrain:FindFirstChild("Tavern Owner")

                    if HiddenSettle(tavernOwner and (tavernOwner:GetPivot() * CFrame.new(0, 0, -4)).Position or position, 6) then
                        arg:FireServer("ClaimReward")
                        arg:FireServer("ExitTavern")
                        HiddenEvent.checked = 0
                        task.wait(1.5)
                    end

                    return "Take the brew from the Bartender"
                end

                v11.sent = v11.sent or {}

                if v11.stage and not v11.sent[v11.stage] then
                    v11.sent[v11.stage] = true

                    if v11.stage == "gang" then
                        arg:FireServer("BeginGangUp")
                    elseif v11.stage == "fight" or v11.stage == "inside" then
                        arg:FireServer("BeginFight")
                    elseif v11.stage == "breach" then
                        arg:FireServer("TakeBreachSpot")
                        task.wait(0.6)
                        arg:FireServer("DoorsKicked")
                    end

                    task.wait(1)
                    return "Start the tavern brawl (" .. v11.stage .. ")"
                end

                for _, child in ipairs(workspace.Enemies:GetChildren()) do
                    if IsHiddenTarget(child) and (child:GetPivot().Position - position).Magnitude < 120 and string.find(child.Name, "Tavern") then
                        KillHiddenEnemy(child)
                        return "Beat up the tavern punks"
                    end
                end

                if v11.stage == "gang" or v11.stage == "fight" or v11.stage == "inside" or v11.stage == "breach" then
                    if tick() - (v11.resent or 0) > 15 then
                        v11.resent = tick()
                        v11.sent[v11.stage] = nil
                    end

                    return "Waiting for the brawlers"
                end

                if not v11.available and not arg.Active then
                    return "Waiting for the tavern brawl (strange winds)", true
                end

                if HiddenSettle(position + Vector3.new(0, 3, 6), 10) then
                    arg:FireServer("Breach")
                    task.wait(2)
                end

                return "Breach the shaking tavern door"
            end,
        }

        tbl9[19] = {
            Island = "Fountain",
            Name = "Sewer Gangs",
            RetryDelay = 600,
            Precheck = function()
                local clockTime = game:GetService("Lighting").ClockTime
                if clockTime >= 18 or clockTime < 6 then
                    return true
                end
                return false, "waiting for night time"
            end,
            Run = function(arg)
                local v11 = GetHiddenState("Sewer Gangs", function(arg2, arg3, arg4)
                    if arg3 == "TreasureReady" and typeof(arg4) == "CFrame" then
                        arg2.chest = arg4.Position
                    end
                end)

                if v11.chest then
                    if HiddenSettle(v11.chest + Vector3.new(0, 3, 0), 5) then
                        if arg:InvokeServer("ClaimTreasure") == true then
                            v11.chest = nil
                            HiddenEvent.checked = 0
                        end

                        task.wait(1)
                    end

                    return "Claim the gang's treasure"
                end

                local sewerSystem = workspace.Map:FindFirstChild("SewerSystem")

                if sewerSystem and (localPlayer:GetAttribute("CurrentLocation") == "Sewers" or localPlayer.Character:GetPivot().Position.Y < -300) then
                    local position = localPlayer.Character:GetPivot().Position

                    for _, child in ipairs(workspace.Enemies:GetChildren()) do
                        if IsHiddenTarget(child) and (child:GetPivot().Position - position).Magnitude < 700 then
                            KillHiddenEnemy(child)
                            return "Fight Megalo's sewer gang"
                        end
                    end

                    if HitHiddenTriggers({ sewerSystem:FindFirstChild("BreakableWalls", true) }) then
                        return "Break through the sewer walls"
                    end
                    local sewerEnemyRooms = sewerSystem:FindFirstChild("SewerEnemyRooms", true)
                    HiddenEvent.sewerRoom = (HiddenEvent.sewerRoom or 0) % math.max(#(sewerEnemyRooms and sewerEnemyRooms:GetChildren() or {}), 1) + 1
                    local v12

                    if sewerEnemyRooms then
                        local sewerRoom = HiddenEvent.sewerRoom
                        v12 = sewerEnemyRooms:GetChildren()[sewerRoom]
                    else
                        v12 = sewerEnemyRooms
                    end

                    if v12 then
                        HiddenGoTo(v12:GetPivot().Position + Vector3.new(0, 5, 0), 20)
                        task.wait(2)
                    end

                    return "Search the sewers"
                end

                local cranes = workspace.Map.Fountain:FindFirstChild("Cranes")
                local sewerEntrancePrompt = cranes and cranes:FindFirstChild("SewerEntrancePrompt", true)
                cranes = cranes and cranes:FindFirstChild("CraneBonus")
                local sewerEntrance = workspace.Map.Fountain:FindFirstChild("SewerEntrance")

                if cranes and sewerEntrance and cranes:GetAttribute("SewerEntranceLifted") then
                    HiddenMove(CFrame.new(sewerEntrance.Position + Vector3.new(0, 1, 0)))
                    local humanoidRootPart = localPlayer.Character.HumanoidRootPart

                    pcall(function()
                        firetouchinterest(humanoidRootPart, sewerEntrance, 0)
                        firetouchinterest(humanoidRootPart, sewerEntrance, 1)
                    end)

                    task.wait(8)
                    return "Drop into the sewer entrance"
                end

                if sewerEntrancePrompt and sewerEntrancePrompt.Enabled then
                    if HiddenSettle(sewerEntrancePrompt.Parent.WorldPosition + Vector3.new(0, 3, 0), 6) then
                        HoldHiddenPrompt(sewerEntrancePrompt)
                        local now = tick()

                        while not Runtime.Shutdown do
                            task.wait(0.3)
                            if not (cranes and cranes:GetAttribute("SewerEntranceLifted") or tick() - now > 5) then
                                continue
                            end
                            break
                        end
task.wait(2.6)
                    end

                    return "Lift the crane over the sewer"
                end

                return "The sewers only open at night", true
            end,
        }

        tbl9[20] = {
            Island = "Jungle",
            Name = "The Thieving Monkey",
            RetryDelay = 600,
            Run = function(arg)
                local v11 = GetHiddenState("The Thieving Monkey", function(arg2, arg3, footprints, arg4)
                    if arg3 == "Footprints" then
                        footprints = type(footprints) == "table" and footprints or nil
                        arg2.footprints = footprints
                    elseif arg3 == "HatState" then
                        arg2.ownsHat = footprints == true

                        if arg2.ownsHat then
                            arg2.pickup = nil
                        end
                    elseif arg3 == "HatDropped" then
                        local position = typeof(footprints) == "CFrame" and footprints.Position
                        local flag

                        if position then
                            flag = position
                        else
                            flag = typeof(footprints) == "Vector3" and footprints
                        end

                        arg2.pickup = flag or typeof(arg4) == "CFrame" and arg4.Position or typeof(arg4) == "Vector3" and arg4 or nil
                        arg2.dropped = tick()
                    elseif arg3 == "ClearHatPickup" then
                        arg2.pickup = nil
                    elseif arg3 == "MonkeyFalling" then
                        arg2.monkey = typeof(footprints) == "Instance" and footprints or arg2.monkey
                        arg2.landed = tick()
                    elseif arg3 == "MonkeyLanded" then
                        arg2.landed = tick()
                    elseif arg3 == "MonkeyRetreat" or arg3 == "MonkeyDefeated" then
                        arg2.landed = nil
                    end
                end)

                local flag = not v11.landed and not v11.pickup

                if flag then
                    flag = tick() - (v11.initialized or 0) > 30
                end

                if flag then
                    v11.initialized = tick()
                    arg:FireServer("Initialize")
                    task.wait(1)
                end

                if v11.ownsHat or localPlayer.Backpack:FindFirstChild("Adventurer's Hat") or localPlayer.Character:FindFirstChild("Adventurer's Hat") then
                    v11.pickup = nil

                    if HiddenSettle((GetNpcPosition("Adventurer") or Vector3.new(-1680, 48, 175)) + Vector3.new(0, 1.5, 4), 8) then
                        arg:FireServer("ReturnHat")
                        task.wait(1)

                        if not arg.Completed then
                            pcall(TalkHiddenNpc, "Adventurer", { "Return the hat", "You're welcome." })
                        end

                        HiddenEvent.checked = 0
                        task.wait(1.5)
                    end

                    return "Return the hat to the Adventurer"
                end

                local adventurerSHat = workspace._WorldOrigin:FindFirstChild("Adventurer's Hat")
                local handle = adventurerSHat and adventurerSHat:FindFirstChild("Handle")

                if handle then
                    v11.pickup = v11.pickup or handle.Position
                end

                if v11.pickup then
                    local position = handle and handle.Position or v11.pickup

                    if HiddenGoTo(position + Vector3.new(0, 2, 0), 8) then
                        HiddenHold(CFrame.new(position + Vector3.new(0, 2, 0)))
                        handle = handle and handle:FindFirstChildOfClass("ProximityPrompt")

                        if handle and handle.Enabled then
                            pcall(fireproximityprompt, handle)
                        else
                            arg:FireServer("ClaimHat")
                        end

                        task.wait(1)
                    end

                    local flag2 = not adventurerSHat

                    if flag2 then
                        flag2 = tick() - (v11.dropped or 0) > 20
                    end

                    if flag2 then
                        v11.pickup = nil
                    end

                    return "Pick up the Adventurer's Hat"
                end

                local v12 = nil

                for _, child in ipairs(workspace.Enemies:GetChildren()) do
                    local flag2 = child.Name == "Monkey"

                    if flag2 then
                        local name_ = localPlayer.Name
                        flag2 = child:GetAttribute("LocalEnemy") == name_
                    end

                    if flag2 then
                        v12 = child
                        break
                    else
                        v12 = nil
                    end
                end

                local humanoidRootPart = v12 and v12:FindFirstChild("HumanoidRootPart")

                if humanoidRootPart and v11.landed then
                    HiddenEvent.stallGrace = tick() + 5

                    if HiddenGoTo(humanoidRootPart.Position + Vector3.new(0, 2, 4), 12) then
                        HiddenHold(humanoidRootPart.CFrame * CFrame.new(0, 2, 4))
                        EquipHiddenWeapon("Melee")

                        if os.clock() - (HiddenEvent.lastHit or 0) >= 0.4 then
                            HiddenEvent.lastHit = os.clock()
                            HiddenModules.RegisterAttack:FireServer(0.3)
                            HiddenModules.RegisterHit:FireServer(humanoidRootPart, { { v12, humanoidRootPart } })
                        end
                    end

                    return "Catch the thieving monkey"
                end

                if not v11.footprints then
                    return "Waiting for the monkey to steal the hat", true
                end
                local vector = Vector3.zero
                local n = 0

                for _, footprint in pairs(v11.footprints) do
                    if typeof(footprint) == "CFrame" then
                        vector += footprint.Position
                        n += 1
                    end
                end

                local position = n > 0 and vector / n or localPlayer.Character:GetPivot().Position
                local v13 = nil
                local v14 = nil

                for _, v15 in ipairs(game:GetService("CollectionService"):GetTagged("ValidMonkeyTree")) do
                    local magnitude = (v15:GetPivot().Position - position).Magnitude

                    if not v13 or magnitude < v13 then
                        v13 = magnitude
                        v14 = v15
                    end
                end

                local v15 = ipairs
                local descendants = v14 and HiddenGetDescendantsCached(v14) or {}
                local v16 = nil

                for _, descendant in v15(descendants) do
                    if descendant.Name == "Leaves" and descendant:IsA("BasePart") and descendant:HasTag("M1HitRegistry") then
                        if not v16 or (descendant.Position - position).Magnitude < (v16.Position - position).Magnitude then
                            v16 = descendant
                        end
                    end
                end

                if v16 then
                    if HiddenGoTo(v16.Position + Vector3.new(0, 0, 6), 10) then
                        HiddenHold(CFrame.new(v16.Position + Vector3.new(0, 0, 6)))
                        HitHiddenPart(v16)
                    end

                    return "Follow the footprints and shake the tree"
                end

                if v14 and HitHiddenTriggers({ v14 }) then
                    return "Follow the footprints and shake the tree"
                end
                return "Follow the monkey footprints", true
            end,
        }

        tbl9[21] = {
            Island = "Underwater City",
            Name = "Fishman Karate",
            Run = function(arg)
                if arg:InvokeServer("Initialize") == true then
                    arg:InvokeServer("Complete")
                    HiddenEvent.checked = 0
                    task.wait(2)
                    return "Bend the light for the Water Kung Fu Teacher"
                end

                return "Waiting for the sealed door", true
            end,
        }

        tbl9[22] = {
            Island = "Underwater City",
            Name = "Beyond the Bubble",
            Run = function(arg)
                local v11 = FindHiddenEnemy({ "Evil Wraith" }, Vector3.new(61696, 532, -1420), 400)
                if v11 then
                    KillHiddenEnemy(v11)
                    return "Clear the evil from the cavern"
                end
                local v12 = game:GetService("CollectionService"):GetTagged("CursedChest")[1]

                if v12 then
                    local isBasePart = v12:IsA("BasePart") and v12 or v12:FindFirstChildWhichIsA("BasePart", true)

                    if isBasePart and HiddenSettle(isBasePart.Position + Vector3.new(0, 3, 0), 9) then
                        arg:InvokeServer("OpenChest")
                        HiddenEvent.checked = 0
                        task.wait(2)
                    end

                    return "Open the cursed chest"
                end

                HiddenGoTo(Vector3.new(61696, 532, -1420), 30)
                return "Ride the bubble to the cavern", localPlayer:DistanceFromCharacter(Vector3.new(61696, 532, -1420)) < 40
            end,
        }

        tbl9[23] = {
            Island = "Magma Village",
            Name = "Evil Slimes",
            Run = function()
                local bonusMomentLocations = workspace.Map.Magma:FindFirstChild("BonusMoment_Locations")
                bonusMomentLocations = bonusMomentLocations and bonusMomentLocations:FindFirstChild("SlimeGeyser")
                if not bonusMomentLocations then
                    return "Waiting for the slime geyser", true
                end
                local position = bonusMomentLocations:GetPivot().Position
                local v11 = nil

                for _, child in ipairs(workspace.Enemies:GetChildren()) do
                    if string.find(child.Name, "Slime") and IsHiddenTarget(child) and (child:GetPivot().Position - position).Magnitude < 400 then
                        v11 = child
                        break
                    else
                        v11 = nil
                    end
                end

                if v11 then
                    KillHiddenEnemy(v11)
                    return "Defeat the Evil Slimes"
                end
                local tbl10 = {}

                for _, descendant in ipairs(HiddenGetDescendantsCached(bonusMomentLocations)) do
                    if descendant:IsA("BasePart") and descendant:HasTag("M1HitRegistry") then
                        table.insert(tbl10, descendant)
                    end
                end

                if #tbl10 == 0 then
                    return "Waiting for the slime geyser", true
                end

                table.sort(tbl10, function(arg, arg2)
                    return localPlayer:DistanceFromCharacter(arg.Position) < localPlayer:DistanceFromCharacter(arg2.Position)
                end)

                HitHiddenPart(tbl10[1])
                return "Smash the strange geyser"
            end,
        }

        tbl9[24] = {
            Island = "Sky",
            Name = "Unexpected Guest",
            RetryDelay = 600,
            Run = function(arg)
                local v11 = GetHiddenState("Unexpected Guest", function(arg2, arg3)
                    if arg3 == "Cleared" then
                        arg2.cleared = true
                    elseif arg3 == "VaultGuards" or arg3 == "ArchOpen" then
                        arg2.guards = true
                    elseif arg3 == "AmbushCleared" then
                        arg2.ambushCleared = true
                    elseif arg3 == "VaultOpened" then
                        arg2.vaultOpened = true
                    elseif arg3 == "DoorSealed" or arg3 == "Occupants" then
                        arg2.cleared = nil
                        arg2.guards = nil
                        arg2.ambushCleared = nil
                        arg2.vaultOpened = nil
                    end
                end)

                local skyCastle = workspace.Map.Sky:FindFirstChild("SkyCastle")
                if not skyCastle or not arg.Active then
                    return "Waiting for strangers at the castle", true
                end
                local skyInterior = skyCastle:FindFirstChild("SkyInterior")
                local vault = skyInterior and skyInterior:FindFirstChild("Vault")

                if v11.vaultOpened then
                    local angelicVaultChest = workspace:FindFirstChild("AngelicVaultChest")
                    angelicVaultChest = angelicVaultChest and angelicVaultChest:GetPivot().Position or vault and vault:GetPivot().Position

                    if angelicVaultChest and HiddenSettle(angelicVaultChest + Vector3.new(0, 3, 5), 10) then
                        arg:InvokeServer("TakeChest")
                        HiddenEvent.checked = 0
                        task.wait(1.5)
                    end

                    return "Take the vault treasure"
                end

                local position = skyCastle:GetPivot().Position

                for _, child in ipairs(workspace.Enemies:GetChildren()) do
                    if IsHiddenTarget(child) and (child:GetPivot().Position - position).Magnitude < 350 then
                        KillHiddenEnemy(child)
                        return "Clear out the castle intruders"
                    end
                end

                if v11.code and v11.ambushCleared and vault then
                    if HiddenSettle(vault:GetPivot().Position + Vector3.new(0, 3, 6), 12) then
                        arg:InvokeServer("VaultCodes")
                        arg:InvokeServer("TryCode", v11.code)
                        task.wait(1.5)
                    end

                    return "Open the Angelic Vault (" .. v11.code .. ")"
                end

                skyInterior = skyInterior and skyInterior:FindFirstChild("Letter")

                if skyInterior and not v11.code then
                    if HiddenSettle(skyInterior.Position + Vector3.new(0, 3, 3), 8) then
                        local response = arg:InvokeServer("ReadLetter")
                        v11.code = type(response) == "string" and response or nil
                        task.wait(1)
                    end

                    return "Read the crumpled letter"
                end

                if v11.code and not v11.guards then
                    arg:FireServer("CutsceneDone")
                    arg:FireServer("GuardsOut")
                    task.wait(2)
                    return "Wait for the vault guards"
                end

                local secretDoor = skyCastle:FindFirstChild("SecretDoor")

                if secretDoor and v11.cleared then
                    local n = 0
                    local v12 = nil

                    for _, descendant in ipairs(HiddenGetDescendantsCached(secretDoor)) do
                        if descendant:IsA("BasePart") and descendant.Size.X * descendant.Size.Y * descendant.Size.Z > n then
                            n = descendant.Size.X * descendant.Size.Y * descendant.Size.Z
                            v12 = descendant
                        end
                    end

                    if v12 and HiddenSettle(v12.Position + Vector3.new(0, 0, 4), 10) then
                        arg:FireServer("BreakDoor")
                        task.wait(1.5)
                    end

                    return "Break the secret door"
                end

                HiddenGoTo(position + Vector3.new(0, 20, 0), 60)
                return "Search the castle", true
            end,
        }

        tbl9[25] = {
            Island = "Sky",
            Name = "The Clown's Jewels",
            RetryDelay = 600,
            Run = function(arg)
                local v11 = GetHiddenState("The Clown's Jewels", function(arg2, arg3, arg4, arg5)
                    if arg3 == "CloudStruck" then
                        arg2.chest = typeof(arg5) == "CFrame" and arg5.Position or nil
                        arg2.provoked = nil
                        arg2.ready = nil
                    elseif arg3 == "Restore" then
                        arg2.chest = typeof(arg4) == "CFrame" and arg4.Position or arg2.chest
                    elseif arg3 == "ChestReady" then
                        arg2.ready = typeof(arg4) == "CFrame" and arg4.Position or nil
                    elseif arg3 == "Reset" or arg3 == "Setup" then
                        arg2.chest = nil
                        arg2.ready = nil
                        arg2.provoked = nil
                    end
                end)

                if v11.ready then
                    if HiddenGoTo(v11.ready + Vector3.new(0, 3, 0), 4) then
                        arg:FireServer("Collect")
                        v11.ready = nil
                        HiddenEvent.checked = 0
                        task.wait(1)
                    end

                    return "Collect the Skylands treasure"
                end

                for _, v12 in ipairs(game:GetService("CollectionService"):GetTagged("ClownJewelsGuard")) do
                    local name_ = localPlayer.Name
                    if v12:GetAttribute("LocalEnemy") == name_ and IsHiddenTarget(v12) then
                        KillHiddenEnemy(v12)
                        return "Defeat the Sky Bandits"
                    end
                end

                if v11.chest and localPlayer:DistanceFromCharacter(v11.chest) <= 25 then
                    if workspace:FindFirstChild("ClownJewelsLockedChest") or workspace:FindFirstChild("ClownJewelsChest") then
                        v11.missing = nil
                    else
                        v11.missing = v11.missing or tick()
                        local missing = v11.missing

                        if tick() - missing > 8 then
                            v11.chest = nil
                            v11.missing = nil
                            v11.provoked = nil
                        end
                    end
                end

                if v11.chest then
                    local flag = HiddenSettle(v11.chest + Vector3.new(0, 3, 6), 12)

                    if flag then
                        flag = tick() - (v11.provoked or 0) > 15
                    end

                    if flag then
                        v11.provoked = tick()
                        arg:FireServer("Provoke")
                        task.wait(1)
                        arg:FireServer("BeginFight")
                    end

                    return "Claim the chained chest"
                end

                if not arg.Active then
                    return "The treasure clouds are quiet", true
                end
                local persistentParts = workspace._WorldOrigin:FindFirstChild("PersistentParts")
                local v12 = FindTaggedPartIn(persistentParts and persistentParts:FindFirstChild("ClownJewelsClouds"))
                if v12 then
                    HitHiddenPart(v12)
                    return "Break the treasure cloud"
                end
                return "Waiting for the treasure cloud", true
            end,
        }

        tbl9[26] = {
            Island = "Sky",
            Name = "Electric Fighting Teacher",
            Run = function()
                local v11 = GetChargedClouds()
                local electro = HiddenEvent.electro
                local flag = not electro
                local flag2

                if flag then
                    flag2 = flag
                else
                    local time_ = electro.time
                    flag2 = tick() - time_ > 5
                end

                if flag2 then
                    electro = { time = tick(), state = CommF:InvokeServer("ElectroQuestState") }
                    HiddenEvent.electro = electro
                end

                local vector = GetNpcPosition("Mad Scientist") or Vector3.new(-4628.9, 12, -355.7)

                if electro.state == 4 then
                    if HiddenSettle(vector + Vector3.new(0, 1.5, 4), 8) then
                        if CommF:InvokeServer("DeliverLightningBolt") ~= 1 then
                            CommF:InvokeServer("BuyElectro")
                        end

                        HiddenEvent.electro = nil
                        HiddenEvent.checked = 0
                        task.wait(1.5)
                    end

                    return "Bring the Lightning Bolt to the Mad Scientist"
                end

                if electro.state ~= 1 and electro.state ~= 2 then
                    if HiddenSettle(vector + Vector3.new(0, 1.5, 4), 8) then
                        CommF:InvokeServer("AcceptElectroQuest")
                        HiddenEvent.electro = nil
                        task.wait(1)
                    end

                    return "Ask the Mad Scientist about Electric"
                end

                for k, v12 in pairs(v11) do
                    local M1HitRegistry = nil

                    for _, v13 in ipairs(v12) do
                        if v13.Parent and v13:HasTag("M1HitRegistry") then
                            M1HitRegistry = v13
                            break
                        else
                            M1HitRegistry = nil
                        end
                    end

                    M1HitRegistry = M1HitRegistry or k.Parent and k:HasTag("M1HitRegistry") and k

                    if M1HitRegistry then
                        HitHiddenPart(M1HitRegistry)
                        HiddenEvent.electro.time = tick() - 4
                        return "Strike the charged storm cloud"
                    end

                    v11[k] = nil
                end

                HiddenGoTo(Vector3.new(-5025, 820, -640), 200)
                return "Look for a charged storm cloud", true
            end,
        }

        tbl9[27] = {
            Island = "Fountain",
            Name = "Fountain Pipe Repair",
            Run = function(arg)
                local fountainPipeRepairState = arg.MiscData._fountainPipeRepairState
                local fountainPipeNodes = workspace._WorldOrigin:FindFirstChild("FountainPipeNodes")
                if not fountainPipeRepairState or not fountainPipeNodes or not fountainPipeRepairState.pipes then
                    return "Waiting for the fountain pipes", true
                end

                if not fountainPipeRepairState.fullyRepaired then
                    for _, child in ipairs(fountainPipeNodes:GetChildren()) do
                        local attribute = child:GetAttribute("FountainPipeRepairId")
                        local v11 = attribute and fountainPipeRepairState.pipes[attribute]
                        if v11 and v11.currentSteps ~= 0 then
                            HitHiddenPart(child)
                            return "Rotate " .. attribute .. " (" .. fountainPipeRepairState.repairedCount .. "/" .. fountainPipeRepairState.totalPipes .. ")"
                        end
                    end

                    return "Waiting for the water to flow", true
                end

                local boat = fountainPipeRepairState.boat
                boat = boat and boat:FindFirstChild("FakeVehicleSeat")

                if boat and HiddenSettle(boat.Position + Vector3.new(0, 3, 0), 5) then
                    arg:InvokeServer("TurnIn")
                    HiddenEvent.checked = 0
                    task.wait(3)
                end

                return "Launch the stuck ship"
            end,
        }

        tbl9[28] = {
            Island = "Colosseum",
            Name = "King's Apprentice",
            Run = function(arg)
                local vector = GetNpcPosition("Colosseum Emperor") or Vector3.new(-1846.5, 90, -3333.6)
                local kingSApprentice = workspace:FindFirstChild("King's Apprentice")

                if arg.Progress == 1 then
                    if HiddenSettle(vector + Vector3.new(0, 1.5, 4), 8) then
                        arg:FireServer("Report")
                        task.wait(1.5)
                        HiddenEvent.checked = 0
                    end

                    return "Report to the Emperor"
                end

                local v11 = kingSApprentice and FindHiddenEnemy({"Gladiator",
                    "Upgraded Gladiator",
                    "Supreme Gladiator"
                }, kingSApprentice.StartMatchHitbox.Position, 250)
                if v11 then
                    KillHiddenEnemy(v11)
                    return "Defeat the gladiator waves"
                end

                if not arg.Active then
                    if HiddenSettle(vector + Vector3.new(0, 1.5, 4), 8) then
                        arg:FireServer("Interact")
                        task.wait(1.5)
                    end

                    return "Accept the Emperor's challenge"
                end

                if kingSApprentice and HiddenSettle(kingSApprentice.StartMatchHitbox.Position + Vector3.new(0, 3, 0), 6) then
                    if tick() - (HiddenEvent.matchStarted or 0) > 20 then
                        HiddenEvent.matchStarted = tick()
                        arg:FireServer("StartMatch")
                    end
                end

                return "Step into the arena"
            end,
        }

        tbl9[29] = {
            Island = "Colosseum",
            Name = "Legendary Creator Statues",
            RetryDelay = 1800,
            Precheck = function()
                if not GetHiddenFruitM1() then
                    local v11, v12 = EnsureHiddenFruit("Legendary Creator Statues")
                    if not v11 then
                        NotifyHiddenFruitM1("Legendary Creator Statues")
                        return false, v12 or "needs an eaten Blox Fruit with M1 for the Fruit statue"
                    end
                end

                return true
            end,
            Run = function()
                local podiumModels = workspace.Map.Colosseum:FindFirstChild("PodiumModels")
                if not podiumModels then
                    return "Waiting for the statues", true
                end

                local v11 = GetHiddenState("Legendary Creator Statues", function(arg, arg2, arg3)
                    if typeof(arg3) == "Instance" then
                        arg3 = arg3.Name
                    end

                    if arg2 == "PodiumLit" then
                        arg[arg3] = true
                    elseif arg2 == "PodiumHit" then
                        arg.seen = arg.seen or {}
                        arg.seen[arg3] = (arg.seen[arg3] or 0) + 1
                    elseif arg2 == "PodiumWrong" or arg2 == "Loaded" or arg2 == "Completed" then
                        for _, v11 in ipairs({ "Melee", "Sword", "Fruit", "Gun" }) do
                            arg[v11] = nil
                        end

                        arg.seen = nil
                        arg.tries = nil
                    end
                end)

                for _, v12 in ipairs({ "Sword", "Fruit", "Melee", "Gun" }) do
                    local podiumTouchBox = podiumModels:FindFirstChild(v12)
                    podiumTouchBox = podiumTouchBox and podiumTouchBox:FindFirstChild("PodiumTouchBox")

                    if podiumTouchBox and not v11[v12] then
                        if localPlayer:DistanceFromCharacter(podiumTouchBox.Position) > 12 then
                            HiddenMove(podiumTouchBox.CFrame * CFrame.new(0, 3, 9))
                        else
                            if not HiddenSettle((podiumTouchBox.CFrame * CFrame.new(0, 3, 6)).Position, 10) then
                                return "Go to the " .. v12 .. " statue"
                            end

                            if v12 == "Fruit" then
                                if not GetHiddenFruitM1() then
                                    EnsureHiddenFruit("the Fruit statue")
                                end

                                if not GetHiddenFruitM1() or not EquipHiddenWeapon("Blox Fruit") then
                                    NotifyHiddenFruitM1("the Fruit statue")
                                    HiddenEvent.skipped["Legendary Creator Statues"] = tick() + 1800
                                    return "Need a Blox Fruit with M1 for the Fruit statue", true
                                end

                                UseHiddenSkillAt(podiumTouchBox)
                            elseif v12 == "Gun" then
                                if not ShootHiddenGunAt(podiumTouchBox) then
                                    return "Getting a gun for the Gun statue"
                                end
                            else
                                if not EquipHiddenWeapon(v12) then
                                    return "Need a " .. v12 .. " weapon", true
                                end

                                if os.clock() - (HiddenEvent.lastHit or 0) >= 0.6 then
                                    HiddenEvent.lastHit = os.clock()
                                    HiddenModules.RegisterAttack:FireServer(0.3)
                                    HiddenModules.RegisterHit:FireServer(podiumTouchBox)
                                    v11.tries = v11.tries or {}
                                    v11.tries[v12] = (v11.tries[v12] or 0) + 1
                                    local flag = v11.tries[v12] >= 10

                                    if flag then
                                        flag = not (v11.seen and v11.seen[v12])
                                    end

                                    if flag then
                                        v11[v12] = true
                                    end
                                end
                            end
                        end

                        return "Power the " .. v12 .. " statue"
                    end
                end

                HiddenEvent.checked = 0
                return "Waiting for the statues to answer", true
            end,
        }

        tbl9[30] = {
            Island = "Marine Fortress",
            Name = "Fortress Flagpole",
            Run = function(arg)
                local v11 = GetHiddenState("Fortress Flagpole", function(arg2, arg3, arg4, arg5, arg6, arg7)
                    if arg3 == "Setup" then
                        arg2.flag = typeof(arg4) == "CFrame" and arg4.Position or arg2.flag
                        arg2.rope = typeof(arg5) == "CFrame" and arg5.Position or arg2.rope
                        arg2.hasRope = arg7 == true
                        arg2.time = tick()
                    elseif arg3 == "Started" then
                        arg2.rope = typeof(arg4) == "CFrame" and arg4.Position or arg2.rope
                    elseif arg3 == "RopeTaken" then
                        arg2.hasRope = true
                    end
                end)

                local flag = not v11.time

                if not flag then
                    local time_ = v11.time
                    flag = tick() - time_ > 20
                end

                if flag then
                    v11.time = tick()
                    arg:FireServer("Init")
                    task.wait(1.5)
                    return "Check the flagpole"
                end

                if v11.hasRope and v11.flag then
                    if HiddenSettle(v11.flag + Vector3.new(0, 3, 0), 3) then
                        SetHiddenStep("Raise the flag and dodge the cannons")
                        HoistHiddenFlag(arg, v11.flag + Vector3.new(0, 3, 0))
                        v11.time = nil
                    end

                    return "Raise the flag and dodge the cannons"
                end

                if not arg.Active or not v11.rope then
                    local Parlus = GetNpcPosition("Parlus")

                    if Parlus and HiddenSettle(Parlus + Vector3.new(0, 1.5, 3), 8) then
                        arg:FireServer("Start")
                        task.wait(1.5)
                    end

                    return "Talk to Parlus"
                end

                if HiddenSettle(v11.rope + Vector3.new(0, 3, 0), 6) then
                    arg:FireServer("TakeRope")
                    task.wait(1.5)
                    v11.time = nil
                end

                return "Take the hidden rope"
            end,
        }

        tbl9[31] = {
            Island = "Frozen Village",
            Name = "Breaking the Ice",
            Run = function()
                local iceberg = workspace:FindFirstChild("Iceberg")
                iceberg = iceberg and iceberg:FindFirstChild("IceRock")
                if not iceberg then
                    return "Waiting for the frozen teacher", true
                end
                HitHiddenPart(iceberg)
                return "Break the ice around the Ability Teacher"
            end,
        }

        tbl9[32] = {
            Island = "Middle Town",
            Name = "Early Access",
            RetryDelay = 600,
            Run = function(arg)
                local earlyAccess = HiddenEvent.earlyAccess
                local flag = not earlyAccess

                if not flag then
                    local time_ = earlyAccess.time
                    flag = tick() - time_ > 8
                end

                if flag then
                    earlyAccess = {
                        time = tick(),
                        available = arg:InvokeServer("IsAvailable") == true,
                        stage = arg:InvokeServer("GetState"),
                    }

                    HiddenEvent.earlyAccess = earlyAccess
                end

                local n = tonumber(earlyAccess.stage) or 0

                local function fn(arg2, ...)
                    if not HiddenSettle(arg2, 8) then
                        return
                    end

                    for _, v11 in ipairs({ ... }) do
                        local response, v12 = arg:InvokeServer(v11)

                        if type(v12) == "number" then
                            earlyAccess.stage = v12
                        end

                        task.wait(0.5)
                    end

                    earlyAccess.time = 0
                end

                local robotmegaSuperfan = workspace.NPCs:FindFirstChild("robotmega superfan")
                robotmegaSuperfan = robotmegaSuperfan and robotmegaSuperfan:GetPivot().Position + Vector3.new(0, 1.5, 3) or Vector3.new(-1044.5, 26, 1683)

                if n == 0 then
                    if not earlyAccess.available then
                        return "DevBros are not visiting Middle Town now", true
                    end
                    fn(robotmegaSuperfan, "InteractQuestGiver", "AcceptQuest")
                    return "Talk to robotmega superfan"
                end

                if n == 1 then
                    local earlyAccessBonusMomentAssets = workspace._WorldOrigin:FindFirstChild("EarlyAccessBonusMomentAssets")
                    earlyAccessBonusMomentAssets = earlyAccessBonusMomentAssets and earlyAccessBonusMomentAssets:FindFirstChild("KeySpot")
                    fn(earlyAccessBonusMomentAssets and earlyAccessBonusMomentAssets.Position + Vector3.new(0, 3, 0) or Vector3.new(-1052, 13, 1781), "CollectKey")
                    return "Find the Rear Door Key"
                end

                if n == 2 then
                    fn(Vector3.new(-1091.8, 14, 1806), "InteractMansionDoor")
                    return "Open the rear door"
                end

                if n == 3 then
                    HiddenEvent.infiltration = HiddenEvent.infiltration or tick()
                    local infiltration = HiddenEvent.infiltration

                    if tick() - infiltration > 9 then
                        HiddenEvent.infiltration = nil
                        fn(localPlayer.Character:GetPivot().Position, "FinishInfiltration")
                    end

                    return "Sneak into the dev room"
                end

                if n == 4 then
                    fn(robotmegaSuperfan, "InteractQuestGiver", "ClaimReward")
                    return "Report to robotmega superfan"
                end
                return "Waiting for Early Access", true
            end,
        }

        tbl9[33] = {
            Island = "Middle Town",
            Name = "Lookout",
            RetryDelay = 1200,
            Run = function(arg)
                local lookout = HiddenEvent.lookout
                local flag = not lookout

                if not flag then
                    local time_ = lookout.time
                    flag = tick() - time_ > 10
                end

                if flag then
                    local response = arg:InvokeServer("GetProgress")
                    lookout = { time = tick(), progress = type(response) == "table" and response or nil }
                    HiddenEvent.lookout = lookout
                end

                local progress = lookout.progress
                if not progress then
                    return "Waiting for Experienced Captain", true
                end

                if progress.Unlocked then
                    local experiencedCaptain = workspace.NPCs:FindFirstChild("Experienced Captain")
                    if experiencedCaptain and HiddenSettle(experiencedCaptain:GetPivot().Position + Vector3.new(0, 1.5, 4), 10) then
                        HiddenEvent.lookout = nil
                        return RunHiddenLookout(arg)
                    end
                    return "Go to the Experienced Captain for lookout duty"
                end

                if (progress.SecondsRemaining or 0) > 0 then
                    local time_ = lookout.time
                    local n = progress.SecondsRemaining - tick() - time_

                    if n > 300 then
                        HiddenEvent.retryOverride = HiddenEvent.retryOverride or {}
                        HiddenEvent.retryOverride.Lookout = n - 60
                    end

                    return "Captain needs time (" .. FormatMagnetTime(math.max(0, n)) .. ")", n > 300
                end

                local experiencedCaptain = workspace.NPCs:FindFirstChild("Experienced Captain")

                if experiencedCaptain and HiddenSettle(experiencedCaptain:GetPivot().Position + Vector3.new(0, 1.5, 4), 10) then
                    arg:InvokeServer("AdvanceIntroduction")
                    HiddenEvent.lookout = nil
                    task.wait(1)
                end

                return "Talk to Experienced Captain (" .. (progress.IntroVisits or 0) .. "/3)"
            end,
        }

        tbl9[34] = {
            Island = "Middle Town",
            Name = "X Marks The Spot",
            Run = function(arg)
                local v11 = GetHiddenState("X Marks The Spot", function(arg2, arg3, stage, arg4, arg5, arg6, arg7)
                    if arg3 == "State" then
                        arg2.stage = stage
                        arg2.target = typeof(arg4) == "CFrame" and arg4.Position or nil
                        arg2.piece = typeof(arg7) == "CFrame" and arg7.Position or nil
                    elseif arg3 == "Setup" or arg3 == "MapDropped" then
                        stage = arg3 == "Setup" and stage or arg4
                        arg2.pickup = typeof(stage) == "CFrame" and stage.Position or arg2.pickup
                    end
                end)

                local flag = not v11.stage

                if not flag then
                    flag = tick() - (v11.initialized or 0) > 60
                end

                if flag then
                    v11.initialized = tick()
                    arg:FireServer("Initialize")
                    task.wait(1.5)
                    return "Read treasure map state"
                end

                if v11.stage == "Tree" then
                    local v12 = FindTaggedPartIn(workspace.Map:FindFirstChild("Town"))

                    if v12 then
                        HitHiddenPart(v12)
                    end

                    return "Shake the tree for the map"
                end
if v11.stage == "Pickup" and v11.pickup then
                    if HiddenSettle(v11.pickup + Vector3.new(0, 2, 0), 6) then
                        arg:FireServer("PickupMap")
                        task.wait(1.5)
                    end

                    return "Pick up Treasure Map"
                end

                if v11.stage == "Map" and v11.piece then
                    if HiddenSettle(v11.piece + Vector3.new(0, 2, 0), 6) then
                        arg:FireServer("CollectCheckpoint")
                        task.wait(1.5)
                    end

                    return "Collect broken map piece"
                end

                if v11.stage == "Dig" and v11.target then
                    local v12 = FindTaggedPartNear(v11.target, 4)

                    if v12 then
                        HitHiddenPart(v12)
                    else
                        HiddenGoTo(v11.target + Vector3.new(0, 3, 5), 6)
                    end

                    return "Dig at the X"
                end

                if v11.stage == "Chest" then
                    local persistentParts = workspace._WorldOrigin:FindFirstChild("PersistentParts")
                    persistentParts = persistentParts and persistentParts:FindFirstChild("Buried Treasure")
                    local openPrompt = persistentParts and persistentParts:FindFirstChild("OpenPrompt", true)

                    if openPrompt and HiddenSettle(openPrompt.Parent.Position + Vector3.new(0, 2, 3), 6) then
                        fireproximityprompt(openPrompt)
                        task.wait(1.5)
                    end

                    return "Open Buried Treasure"
                end

                if v11.stage == "Enemies" then
                    local v12 = FindHiddenEnemy({ "Desert Skeleton" }, v11.target or localPlayer.Character:GetPivot().Position, 300)

                    if v12 then
                        KillHiddenEnemy(v12)
                    end

                    return "Defeat treasure guards"
                end

                return "Waiting for treasure", true
            end,
        }

        tbl9[35] = {
            Island = "Pirate Village",
            Name = "Windmill Maintenance",
            Run = function()
                local windmillRig = workspace.Map.Pirate:FindFirstChild("WindmillRig")
                windmillRig = windmillRig and windmillRig:FindFirstChild("Windmill_rig")
                if not windmillRig then
                    return "Waiting for windmill", true
                end

                if not EquipHiddenWeapon("Sword") then
                    return "Need a sword to cut the ropes", true
                end

                if not HiddenEvent.windmill then
                    HiddenEvent.windmill = { cut = {} }

                    HiddenEvent.windmill.connection = ListenHiddenMoment("Windmill Maintenance", function(arg, arg2)
                        if arg == "RopeCut" then
                            HiddenEvent.windmill.cut[arg2] = true
                        end
                    end)
                end

                for i_ = 1, 5 do
                    local v11 = windmillRig:FindFirstChild("Rope" .. i_ .. "A")

                    if v11 and not HiddenEvent.windmill.cut["Rope" .. i_] and v11.Transparency < 1 then
                        if localPlayer:DistanceFromCharacter(v11.Position) > 12 then
                            HiddenMove(v11.CFrame * CFrame.new(0, 0, 5))
                        elseif os.clock() - (HiddenEvent.lastHit or 0) >= 0.6 then
                            HiddenEvent.lastHit = os.clock()
                            HiddenModules.RegisterAttack:FireServer(0.3)
                            HiddenModules.RegisterHit:FireServer(v11)
                        end

                        return "Cut windmill rope " .. i_ .. "/5"
                    end
                end

                return "Waiting for windmill to spin", true
            end,
        }

        tbl9[36] = {
            Island = "Jungle",
            Name = "Zipline Repair",
            Run = function(arg)
                local zipline = HiddenEvent.zipline
                local flag = not zipline

                if not flag then
                    local time_ = zipline.time
                    flag = tick() - time_ > 30
                end

                if flag then
                    local v11 = nil

                    v11 = ListenHiddenMoment("Zipline Repair", function(arg2, arg3, arg4, arg5, arg6, arg7, arg8)
                        if arg2 == "Setup" and typeof(arg3) == "CFrame" then
                            HiddenEvent.zipline = { time = tick(), pickup = arg3.Position, target = arg7, source = arg8 }
                            v11:Disconnect()
                        end
                    end)

                    arg:FireServer("Initialize")
                    task.wait(2)

                    if v11.Connected then
                        v11:Disconnect()
                    end

                    return "Locate grappling hook"
                end

                local character = localPlayer.Character
                local grapplingHook = character:FindFirstChild("Grappling Hook") or localPlayer.Backpack:FindFirstChild("Grappling Hook")

                if not grapplingHook then
                    if HiddenSettle(zipline.pickup + Vector3.new(0, 2, 0), 6) then
                        arg:FireServer("PickupTool")
                        task.wait(1.5)
                    end

                    return "Pick up grappling hook"
                end

                if HiddenSettle(zipline.source + Vector3.new(0, 4, 0), 6) then
                    if grapplingHook.Parent ~= character then
                        character.Humanoid:EquipTool(grapplingHook)
                        task.wait(0.5)
                    end

                    local position = character.HumanoidRootPart.Position
                    local target = zipline.target
                    local v11 = require(ReplicatedStorage.Util.Trajectory).getArcAim(position, target)
                    arg:InvokeServer("Throw", "Grappling Hook", v11)
                    HiddenEvent.checked = 0
                    task.wait(2)
                end

                return "Throw hook to the zipline"
            end,
        }

        tbl9[37] = {
            Island = "Desert",
            Name = "Archaeologist's Tablet",
            Run = function()
                local archaeologistSTablet = workspace:FindFirstChild("Archaeologist's Tablet")
                if not archaeologistSTablet then
                    return "Waiting for tablet", true
                end

                for _, child in ipairs(archaeologistSTablet.Pillars:GetChildren()) do
                    local attribute = child:GetAttribute("NumHits") or 0
                    if attribute < 3 then
                        HitHiddenPart(child:FindFirstChild("SandLayer" .. attribute + 1) or child.SandLayer3)
                        return "Clear sand " .. child.Name .. " (" .. attribute .. "/3)"
                    end
                end

                return "Waiting for completion", true
            end,
        }

        tbl9[38] = {
            Island = "Desert",
            Name = "Rescue Hasan",
            RetryDelay = 600,
            Run = function(arg)
                local hasan = workspace.NPCs:FindFirstChild("Hasan")
                local position = hasan and hasan:GetPivot().Position or Vector3.new(1308, 23, 4492)

                if (arg.Progress or 0) >= 1 then
                    hasan = hasan and HiddenSettle(position + Vector3.new(0, 1.5, 4), 10)

                    if hasan then
                        arg:FireServer("Interact")
                        HiddenEvent.checked = 0
                        task.wait(1.5)
                    end

                    return "Talk to Hasan"
                end

                local v11 = FindHiddenEnemy({ "Desert Skeleton" }, Vector3.new(1300, 15, 4460), 250)

                if v11 then
                    HiddenEvent.farmHeight = 25
                    KillHiddenEnemy(v11)
                    HiddenEvent.farmHeight = nil
                    HiddenEvent.hasanTries = 0
                    HiddenEvent.waveStarted = tick()
                    return "Kill Desert Skeleton"
                end

                local rescueHasan = workspace:FindFirstChild("Rescue Hasan")
                rescueHasan = rescueHasan and rescueHasan:FindFirstChild("CutsceneTrigger")
                if not rescueHasan then
                    return "Waiting for the pyramid scene", true
                end

                if tick() - (HiddenEvent.hasanHelped or 0) < 90 then
                    HiddenEvent.stallGrace = tick() + 20
                    return "Waiting for Hasan's skeletons to come out of the coffins"
                end
                local flag = (HiddenEvent.hasanTries or 0) >= 2
                local flag2

                if flag then
                    flag2 = (HiddenEvent.hasanTries or 0) < 4
                else
                    flag2 = flag
                end

                if flag2 and hasan then
                    if HiddenSettle(position + Vector3.new(0, 1.5, 4), 10) then
                        arg:FireServer("Interact")
                        HiddenEvent.checked = 0
                        HiddenEvent.hasanTries = (HiddenEvent.hasanTries or 0) + 1
                        task.wait(1.5)
                    end

                    return "Talk to Hasan to claim the reward"
                end

                if (HiddenEvent.hasanTries or 0) >= 4 then
                    HiddenEvent.hasanTries = 0
                    HiddenEvent.skipped["Rescue Hasan"] = tick() + 600
                    HiddenEvent.waiting["Rescue Hasan"] = "Hasan's intro did not start"
                    HiddenEvent.current = nil
                    return "Hasan's intro did not start, trying again later", true
                end

                if not HiddenEvent.hasanEntering then
                    if not HiddenSettle(rescueHasan.Position + Vector3.new(0, 5, 38), 8) then
                        return "Go to the pyramid entrance"
                    end
                    HiddenRelease()
                    StopTweenNow()
                    task.wait(1.5)
                    HiddenEvent.hasanEntering = tick()
                    localPlayer.Character.HumanoidRootPart.CFrame = CFrame.new(rescueHasan.Position + Vector3.new(0, 4, 0))
                end

                HiddenEvent.stallGrace = tick() + 30
                local v12 = RunHiddenDialogue({ "Help Hasan" }, 14)
                HiddenEvent.hasanEntering = nil

                if v12 then
                    HiddenEvent.hasanHelped = tick()
                    HiddenEvent.hasanTries = 0
                    return "Help Hasan"
                end

                HiddenEvent.hasanTries = (HiddenEvent.hasanTries or 0) + 1
                return "Walk into the pyramid again"
            end,
        }

        tbl9[39] = {
            Island = "Desert",
            Name = "Prickly Harvest",
            Requires = "Sea1/Desert/Rescue Hasan",
            RetryDelay = 900,
            Run = function(arg)
                local desertMerchant = workspace.NPCs:FindFirstChild("Desert Merchant")
                local flag = arg:InvokeServer("TurnInReady") == true

                if flag or not HiddenEvent.cactusStarted then
                    if desertMerchant and HiddenSettle(desertMerchant:GetPivot().Position + Vector3.new(0, 1.5, 4), 10) then
                        local response = arg:InvokeServer("Interact")
                        HiddenEvent.cactusStarted = response == "StartQuest" or response == "InProgress"
                        if response == "Unavailable" then
                            return "Cacti not blooming yet", true
                        end
                    end

                    return flag and "Turn in Cactus Petals" or "Talk to Desert Merchant"
                end

                local huge = math.huge
                local v11 = nil

                for _, child in ipairs(workspace.Map.Desert.Cacti:GetChildren()) do
                    local trunk = child:FindFirstChild("Trunk")

                    if trunk and trunk:HasTag("M1HitRegistry") then
                        local v12 = localPlayer:DistanceFromCharacter(trunk.Position)

                        if v12 < huge then
                            huge = v12
                            v11 = trunk
                        end
                    end
                end

                if v11 then
                    HitHiddenPart(v11)
                    return "Harvest cactus"
                end
                return "Waiting for cacti", true
            end,
        }

        HiddenQuests = tbl9
    end

    HiddenAnnouncements = {
        { "pirate sails", "Battle Plans" },
        { "drilling", "Magma Ore Extraction" },
        { "bananas", "Banana Tree" },
        { "curious smell", "Chef's Kiss" },
        { "rumbling echoes", "One Last Eruption" },
        { "dark energy", "Frozen Defense" },
        { "alarm has sounded", "Fortress Under Fire" },
        { "bell shimmers", "Echoes Through the Clouds" },
        { "skyland castle", "Unexpected Guest" },
        { "sewer", "Sewer Gangs" },
        { "clouds", "The Clown's Jewels" },
        { "cell", "Lever Jailbreak" },
        { "tavern", "Tavern Brawl" },
        { "snow heavily", "Snowman" },
        { "stands are filling", "Crowd Favorite" },
        { "crowd wants a show", "Crowd Favorite" },
        { "storm brews", "The Tyrant Awakens" },
        { "invaded skylands", "Unexpected Guest" },
        { "water is stirring", "Pearl of the Deep" },
        { "fishman lord has risen", "Pearl of the Deep" },
        { "junkyard", "Fountain Wire Repair" },
        { "magnetized", "Fountain Wire Repair" },
        { "military weaponry", "Fortress Under Fire" },
        { "loud drilling", "Magma Ore Extraction" },
        { "overflowing with bananas", "Banana Tree" },
        { "pirate sails", "Battle Plans" },
        { "fleet will be", "Battle Plans" },
        { "lookouts have spotted", "Battle Plans" },
        { "roar of excitement", "Crowd Favorite" },
        { "light of a full moon", "Sewer Gangs" },
        { "secret cloud", "The Clown's Jewels" },
        { "skylands castle", "Unexpected Guest" },
    }

    HiddenAnnounceDriven = {}

    for _, v6 in ipairs(HiddenAnnouncements) do
        HiddenAnnounceDriven[v6[2]] = true
    end

    HiddenRemoteChecks = {
        ["Crowd Favorite"] = function()
            return workspace:FindFirstChild("Ring") ~= nil
        end,
        ["Archaeologist's Tablet"] = function()
            return workspace:FindFirstChild("Archaeologist's Tablet") ~= nil
        end,
        ["Breaking the Ice"] = function()
            local iceberg = workspace:FindFirstChild("Iceberg")
            return iceberg ~= nil and iceberg:FindFirstChild("IceRock") ~= nil
        end,
        ["Rescue Hasan"] = function()
            local rescueHasan = workspace:FindFirstChild("Rescue Hasan")
            return rescueHasan ~= nil and rescueHasan:FindFirstChild("CutsceneTrigger") ~= nil
        end,
        ["Battle Plans"] = function()
            local v6 = GetHiddenIsland("Marine Fortress")
            return v6 ~= nil and #ListHiddenRaidShips(v6.World.Position) > 0
        end,
    }

    for _, v6 in ipairs(HiddenQuests) do
        if v6.BossNames and not HiddenRemoteChecks[v6.Name] then
            local bossNames = v6.BossNames

            HiddenRemoteChecks[v6.Name] = function()
                return FindAwakenedBoss(nil, bossNames) ~= nil
            end
        end
    end

    SweepHiddenRemote = function(arg)
        if tick() - (HiddenEvent.remoteSweep or 0) < 5 then
            return
        end
        HiddenEvent.remoteSweep = tick()
        HiddenEvent.remoteSeen = HiddenEvent.remoteSeen or {}

        for _, v6 in ipairs(HiddenQuests) do
            local v7 = HiddenRemoteChecks[v6.Name]

            if v7 and arg["Sea1/" .. v6.Island .. "/" .. v6.Name] ~= true then
                local ok, result = pcall(v7)

                if ok and result then
                    if not HiddenEvent.remoteSeen[v6.Name] then
                        HiddenEvent.remoteSeen[v6.Name] = true
                        HiddenEvent.skipped[v6.Name] = nil
                        HiddenEvent.announced = HiddenEvent.announced or {}
                        HiddenEvent.announced[v6.Name] = tick()
                        HiddenNotify(v6.Name .. " is up (seen from afar), heading there", v6.Name .. "remote", "found")
                    end
                else
                    HiddenEvent.remoteSeen[v6.Name] = nil
                end
            end
        end
    end

    HiddenPresenceQuests = {
        ["Battle Plans"] = "Marine Fortress",
        ["Magma Ore Extraction"] = "Magma Village",
        ["Crowd Favorite"] = "Colosseum",
        ["Unexpected Guest"] = "Sky",
        ["The Clown's Jewels"] = "Sky",
        Snowman = "Frozen Village",
        ["Prickly Harvest"] = "Desert",
        ["The Thieving Monkey"] = "Jungle",
        ["Tavern Brawl"] = "Pirate Village",
        ["Sewer Gangs"] = "Fountain",
    }

    NearestHiddenSpawn = function(arg)
        local playerSpawns = workspace._WorldOrigin:FindFirstChild("PlayerSpawns")
        local v6, v7, v8 = ipairs(HiddenGetDescendantsCached(playerSpawns))
        local v9 = nil
        local v10 = nil

        for _, v11 in v6, v7, v8 do
            if v11:IsA("BasePart") then
                local magnitude = (v11.Position - arg).Magnitude

                if not v9 or magnitude < v9 then
                    v9 = magnitude
                    v10 = v11
                end
            end
        end

        return v10 and v10.Position + Vector3.new(0, 4, 0), v9
    end

    PickHiddenParkSpot = function(arg)
        local tbl9 = {}

        for _, v6 in ipairs(HiddenQuests) do
            local island = HiddenPresenceQuests[v6.Name] and v6.Island

            if island and arg["Sea1/" .. v6.Island .. "/" .. v6.Name] ~= true and (not v6.Requires or arg[v6.Requires] == true) and not table.find(tbl9, island) then
                table.insert(tbl9, island)
            end
        end

        local park = HiddenEvent.park
        local flag

        if park then
            flag = not table.find(tbl9, park.island)

            if not flag then
                local since = park.since
                flag = tick() - since > 900
            end
        else
            flag = park
        end

        if flag then
            local n = (table.find(tbl9, park.island) or 0) % math.max(#tbl9, 1) + 1
            park = tbl9[n] and { island = tbl9[n], since = tick() } or nil
        elseif not park and #tbl9 > 0 then
            park = { island = tbl9[1], since = tick() }
        end

        HiddenEvent.park = park

        if park then
            local v6 = GetHiddenIsland(park.island)

            if v6 then
                local v7, v8 = NearestHiddenSpawn(v6.World.Position)
                if v7 and v8 < 2500 then
                    return v7
                end
                return v6.TeleportPoints[1].Position + Vector3.new(0, 4, 0)
            end
        end

        return NearestHiddenSpawn(localPlayer.Character:GetPivot().Position) or Vector3.new(-826, 30, 1613)
    end

    HiddenSkipFile = "Quest Hub/hidden_skip.json"

    SaveHiddenSkip = function()
        if type(writefile) ~= "function" then
            return
        end
        local tbl9 = { user = localPlayer.UserId, skips = {} }

        for k, v6 in pairs(HiddenEvent.skipped) do
            if type(k) == "string" and not k:find("^Reward:") and v6 > tick() then
                local floor = math.floor
                tbl9.skips[k] = os.time() + floor(v6 - tick())
            end
        end

        pcall(function()
            writefile(HiddenSkipFile, game:GetService("HttpService"):JSONEncode(tbl9))
        end)
    end

    LoadHiddenSkip = function()
        if HiddenEvent.skipLoaded then
            return
        end
        HiddenEvent.skipLoaded = true

        pcall(function()
            if type(isfile) == "function" and isfile(HiddenSkipFile) then
                local data = game:GetService("HttpService"):JSONDecode(readfile(HiddenSkipFile))

                if data.user == localPlayer.UserId then
                    local v6 = pairs
                    local skips = data.skips or {}

                    for k, skip in v6(skips) do
                        local n = skip - os.time()

                        if n > 0 and not HiddenEvent.skipped[k] then
                            HiddenEvent.skipped[k] = tick() + n
                        end
                    end
                end
            end
        end)
    end

    HiddenRetryDelay = function(arg)
        local retryOverride = HiddenEvent.retryOverride and HiddenEvent.retryOverride[arg.Name]
        if retryOverride then
            HiddenEvent.retryOverride[arg.Name] = nil
            return math.max(retryOverride, 120)
        end
        local retryDelay = arg.RetryDelay or 420
        if HiddenAnnounceDriven[arg.Name] then
            return math.max(retryDelay, 3600)
        end
        return retryDelay
    end

    OnHiddenAnnouncement = function(arg)
        local v6 = string.lower(tostring(arg))

        for _, v7 in ipairs(HiddenAnnouncements) do
            if string.find(v6, v7[1], 1, true) then
                HiddenEvent.announced = HiddenEvent.announced or {}
                HiddenEvent.announced[v7[2]] = tick()
                HiddenEvent.skipped[v7[2]] = nil
            end
        end
    end

    WatchHiddenAnnouncements = function()
        if HiddenEvent.watching then
            return
        end
        HiddenEvent.watching = true
        HiddenEvent.momentEvent = {}

        trackRuntimeConnection(ReplicatedStorage.Remotes.BonusMomentsRemoteEvent.OnClientEvent:Connect(function(arg)
            if not Runtime.Shutdown then HiddenEvent.momentEvent[tostring(arg)] = tick() end
        end))

        local notifications = localPlayer.PlayerGui:WaitForChild("Notifications", 10)

        if notifications then
            trackRuntimeConnection(notifications.DescendantAdded:Connect(function(descendant)
                if descendant:IsA("TextLabel") then
                    task.wait(0.1)
                    OnHiddenAnnouncement(descendant.Text)
                end
            end))
        end

        pcall(function()
            trackRuntimeConnection(game:GetService("TextChatService").MessageReceived:Connect(function(arg)
                if not Runtime.Shutdown and not arg.TextSource then
                    OnHiddenAnnouncement(arg.Text)
                end
            end))
        end)
    end

    CheckHiddenStall = function()
        local current = HiddenEvent.current
        local humanoidRootPart = localPlayer.Character and localPlayer.Character:FindFirstChild("HumanoidRootPart")
        if not current or not humanoidRootPart then
            HiddenEvent.stall = nil
            return
        end
        local stall = HiddenEvent.stall
        local position = humanoidRootPart.Position
        local parent = not stall or stall.quest ~= current or stall.step ~= HiddenEvent.step or (position - stall.position).Magnitude > 25 or HiddenEvent.fighting and HiddenEvent.fighting.Parent

        if not parent then
            parent = tick() < (HiddenEvent.stallGrace or 0)
        end

        local flag

        if parent then
            flag = parent
        else
            flag = tick() - (HiddenEvent.momentEvent and HiddenEvent.momentEvent[current] or 0) < 20
        end

        local flag2

        if flag then
            flag2 = flag
        else
            flag2 = tick() - (HiddenEvent.announced and HiddenEvent.announced[current] or 0) < 420
        end

        if flag2 then
            HiddenEvent.stall = { quest = current, step = HiddenEvent.step, position = position, time = tick() }
            return
        end

        if os.date("!*t").min < 8 and string.find(tostring(HiddenEvent.step), "awaken", 1, true) then
            return
        end
        local time_ = stall.time
        if tick() - time_ < 60 then
            return
        end
        HiddenEvent.stall = nil
        HiddenEvent.skipped[current] = tick() + 120
        HiddenEvent.current = nil
        HiddenEvent.arrived = nil
        HiddenEvent.islandArrived = nil
        HiddenEvent.waitingSince = nil
        LeaveHiddenCannon()
        pcall(require(ReplicatedStorage.DialogueController).close)
        HiddenNotify(current .. " got stuck on \"" .. tostring(stall.step) .. "\", trying another quest", current .. "stall", "warning")
    end

    AutoHiddenEvent = function()
        WatchHiddenAnnouncements()
        LoadHiddenSkip()
        local v6 = GetHiddenProgress()
        IsHiddenTaskLockValid(v6)
        SweepHiddenRemote(v6)
        if ClaimHiddenReward() then
            HiddenEvent.deadHourIdleSince = nil
            return
        end
        local v7 = GetHiddenRaidHint()
        local awakenedDesc = LogAwakenedSituation(v6, v7, false)
        local flag = v7.State == "Arming" or v7.State == "Armed" or v7.State == "Triggered"

        if not flag then
            flag = (tonumber(v7.Seconds) or math.huge) < 300
        end

        local flag2 = v7.State ~= "Triggered"

        if flag2 then
            flag2 = (tonumber(v7.Seconds) or 0) > 180
        end

        local tbl9 = {}
        local tbl10 = {}
        local tbl11 = {}

        for k, v8 in pairs(v6) do
            local flag3 = v8 == true and string.match(k, "^Sea1/([^/]+)/")

            if flag3 then
                tbl11[flag3] = (tbl11[flag3] or 0) + 1
            end
        end

        for _, v8 in ipairs(HiddenQuests) do
            if not HiddenEvent.manualAllowedTasks or HiddenEvent.manualAllowedTasks[v8.Name] then
            local active = GetHiddenMoment(v8.Name)

            local lockedPriority = HiddenEvent.taskLock == v8.Name
            local flag3 = v8.Name == "Rescue Hasan" and active

            if lockedPriority then
                tbl10[v8] = -10
                HiddenEvent.skipped[v8.Name] = nil
            elseif flag3 then
                flag3 = tick() - (HiddenEvent.hasanHelped or 0) < 150
            end

            if flag3 then
                tbl10[v8] = -2
                HiddenEvent.skipped[v8.Name] = nil
            else
                local hintIsland = v8.HintIsland

                if hintIsland then
                    active = active and active.Active

                    if active then
                        local name_ = v8.Name
                        hintIsland = not GetHiddenBossHour().checked[name_]
                    else
                        hintIsland = active
                    end

                    hintIsland = hintIsland or flag and not flag2 and IsHiddenBossHinted(v7, v8.HintIsland, v8.BossNames)
                end

                if hintIsland then
                    tbl10[v8] = -1
                    HiddenEvent.skipped[v8.Name] = nil
                elseif tick() - ((HiddenEvent.announced or {})[v8.Name] or 0) < 600 then
                    tbl10[v8] = -0.5
                elseif v8.Name == HiddenEvent.current then
                    tbl10[v8] = 0
                else
                    local n = GetHiddenIsland(v8.Island)
                    n = n and localPlayer:DistanceFromCharacter(n.World.Position) or 1000000

                    if v8.Island == HiddenEvent.currentIsland then
                        n *= 0.0001
                    end

                    tbl10[v8] = 1 + math.max(n - (tbl11[v8.Island] or 0) * 4000, 0)
                end
            end

            table.insert(tbl9, v8)
            end
        end

        table.sort(tbl9, function(arg, arg2)
            return tbl10[arg] < tbl10[arg2]
        end)

        if HiddenEvent.manualAllowedTasks then
            local filtered = {}
            for _, quest in ipairs(tbl9) do
                if HiddenEvent.manualAllowedTasks[quest.Name] then
                    filtered[#filtered + 1] = quest
                end
            end
            tbl9 = filtered
            table.sort(tbl9, function(a, b)
                local ar = HiddenEvent.manualOrderRanks and HiddenEvent.manualOrderRanks[a.Name]
                local br = HiddenEvent.manualOrderRanks and HiddenEvent.manualOrderRanks[b.Name]
                if ar ~= nil and br ~= nil and ar ~= br then
                    return ar < br
                end
                if ar ~= nil then
                    return true
                end
                if br ~= nil then
                    return false
                end
                return tostring(a.Name) < tostring(b.Name)
            end)
        end

        HiddenEvent.waiting = HiddenEvent.waiting or {}
        local n = 0

        for _, v8 in ipairs(tbl9) do
            local str2 = "Sea1/" .. v8.Island .. "/" .. v8.Name

            if v6[str2] ~= true then
                n += 1
            end

            local flag3 = v6[str2] ~= true and (not v8.Requires or v6[v8.Requires] == true)

            if flag3 then
                flag3 = tick() >= (HiddenEvent.skipped[v8.Name] or 0)
            end

            if flag3 then
                flag3 = not (tick() < (HiddenEvent.prepUntil or 0) and tbl10[v8] >= 1)
            end

            if flag3 then
                local v9 = GetHiddenMoment(v8.Name)
                local v10 = HiddenRemoteChecks[v8.Name]
                local flag4 = v10 and HiddenPresenceQuests[v8.Name] and not v8.HintIsland and not v9

                if flag4 then
                    flag4 = tick() - ((HiddenEvent.announced or {})[v8.Name] or 0) > 900
                end

                if flag4 then
                    local flag5 = v8.Name == "Rescue Hasan"

                    if flag5 then
                        flag5 = tick() - (HiddenEvent.hasanHelped or 0) < 150
                    end

                    flag4 = not flag5
                end

                local flag5 = true
                local awakenedBossQuests = nil

                if flag4 then
                    local ok, result = pcall(v10)
                    ok = ok and not result
                    awakenedBossQuests = nil

                    if ok then
                        flag5 = false
                        awakenedBossQuests = "not up yet (checked from afar)"
                    end
                end

                if flag5 and v8.Precheck and (not v9 or v8.HintIsland and not v9.Active) then
                    flag5, awakenedBossQuests = v8.Precheck(v7)
                end

                if not flag5 then
                    if HiddenEvent.waiting[v8.Name] ~= awakenedBossQuests then
                        if v8.HintIsland then
                            HiddenNotify("Awakened boss quests: " .. awakenedBossQuests, "bosshint", "found")
                        else
                            HiddenNotify(v8.Name .. ": " .. awakenedBossQuests, v8.Name .. awakenedBossQuests)
                        end
                    end

                    HiddenEvent.waiting[v8.Name] = awakenedBossQuests
                    HiddenEvent.skipped[v8.Name] = tick() + 30
                    continue
                end

                if v9 and v9.Active ~= false then
                    LockHiddenTask(v8.Name)
                end

                if HiddenEvent.current ~= v8.Name then
                    HiddenEvent.current = v8.Name
                    HiddenEvent.currentIsland = v8.Island
                    HiddenEvent.waitingSince = nil
                    HiddenEvent.arrived = nil
                    HiddenEvent.islandArrived = nil
                    HiddenNotify("Start " .. v8.Name .. " (" .. v8.Island .. ")", v8.Name, "start")
                end

                HiddenEvent.idleSince = nil
                HiddenEvent.deadHourIdleSince = nil
                local flag6 = not v9

                if flag6 and v8.BossNames then
                    for _, child in ipairs(workspace.Enemies:GetChildren()) do
                        if child:GetAttribute("BossIndicatorAwakened") and IsHiddenTarget(child) then
                            for _, bossName in ipairs(v8.BossNames) do
                                if string.find(child.Name, bossName, 1, true) and localPlayer:DistanceFromCharacter(child:GetPivot().Position) < 2500 then
                                    print("[SecretQuest][Awakened] MATCH -> stay and fight " .. child.Name .. " for " .. v8.Name)
                                    SetHiddenStep("Defeat the awakened " .. child.Name)
                                    KillHiddenEnemy(child)
                                    HiddenEvent.checked = 0
                                    return
                                end
                            end
                        end
                    end
                end

                if flag6 and v8.NoMoment then
                    local v11 = v8.NoMoment()
                    if v11 then
                        SetHiddenStep(v11)
                        return
                    end
                end

                if flag6 then
                    if HiddenGoToIsland(v8.Island) then
                        HiddenEvent.islandArrived = HiddenEvent.islandArrived or tick()
                        local islandArrived = HiddenEvent.islandArrived

                        if tick() - islandArrived > 8 then
                            HiddenEvent.islandArrived = nil

                            if v8.HintIsland then
                                local name_ = v8.Name
                                GetHiddenBossHour().checked[name_] = true
                            end

                            HiddenEvent.skipped[v8.Name] = math.max(HiddenEvent.skipped[v8.Name] or 0, tick() + HiddenRetryDelay(v8))
                            SaveHiddenSkip()
                            HiddenEvent.waiting[v8.Name] = v8.Name .. " is not happening on " .. v8.Island
                            UnlockHiddenTask(v8.Name, "moment not loaded")
                            HiddenEvent.current = nil
                            HiddenNotify(HiddenEvent.waiting[v8.Name] .. " yet, checking again later", v8.Name .. "notloaded", "warning")
                        end
                    else
                        HiddenEvent.islandArrived = nil
                    end

                    return
                end

                HiddenEvent.islandArrived = nil
                local v11, v12 = v8.Run(v9)
                SetHiddenStep(v11 or "Working")

                if v9 and v9.Active ~= false and not v12 then
                    LockHiddenTask(v8.Name)
                end

                if v12 then
                    HiddenEvent.waitingSince = HiddenEvent.waitingSince or tick()
                    local announced = HiddenEvent.announced and HiddenEvent.announced[v8.Name]
                    local waitingSince = HiddenEvent.waitingSince
                    local n3 = tick() - waitingSince
                    announced = announced and tick() - announced < 420

                    if announced then
                        announced = v9 and v9.Active and 420 or 60
                    end

                    if (announced or 6) < n3 then
                        HiddenEvent.waiting[v8.Name] = v11
                        HiddenEvent.skipped[v8.Name] = math.max(HiddenEvent.skipped[v8.Name] or 0, tick() + HiddenRetryDelay(v8))
                        SaveHiddenSkip()
                        UnlockHiddenTask(v8.Name, "scheduler switched task")
                        HiddenEvent.current = nil
                        local name_ = v8.Name
                        HiddenNotify(v8.Name .. ": " .. tostring(v11) .. ", switching to another quest", name_ .. tostring(v11), "warning")
                    end
                else
                    HiddenEvent.waiting[v8.Name] = nil
                    HiddenEvent.waitingSince = nil
                end

                return
            end
        end

        HiddenEvent.current = nil

        if n == 0 then
            SetHiddenStep("All 39 secrets are complete")
            SaveSettings("Auto Secret Quest", false)

            if getgenv().ToggleSecretQuest and getgenv().ToggleSecretQuest.SetStage then
                getgenv().ToggleSecretQuest:SetStage(false)
            end

            HiddenNotify("All 39 secret quests are done, turning off", "secretalldone", "success")
            return
        end

        HiddenEvent.idleSince = HiddenEvent.idleSince or tick()

        if tick() - (HiddenEvent.idleNotified or 0) > 300 then
            HiddenEvent.idleNotified = tick()
            HiddenNotify("No secret quest is available right now (" .. n .. " left), checking again soon", "idle", "warning")
        end

        local tbl12 = {}

        for k in pairs(HiddenEvent.waiting) do
            local str2 = nil

            for _, v8 in ipairs(HiddenQuests) do
                if v8.Name == k then
                    str2 = "Sea1/" .. v8.Island .. "/" .. v8.Name
                end
            end

            if str2 and v6[str2] ~= true then
                table.insert(tbl12, k)
            end
        end

        local v8 = nil

        for _, v9 in pairs(HiddenEvent.skipped) do
            if v9 > tick() and (not v8 or v9 < v8) then
                v8 = v9
            end
        end
if PrepareHiddenChef(v6) then
            return
        end
        local min = os.date("!*t").min
        local deadHour = Settings["Hidden Hop Dead Hour"] ~= false and min >= 50 and min <= 58

        local neededHintQuest = FindNeededAwakenedQuest(v6, v7)
        if neededHintQuest then
            HiddenEvent.deadHourIdleSince = nil
            HiddenEvent.hopAt = nil
        end

        if deadHour and not neededHintQuest and not IsHiddenTaskLockValid(v6) then
            HiddenEvent.deadHourIdleSince = HiddenEvent.deadHourIdleSince or tick()
            local deadIdle = tick() - HiddenEvent.deadHourIdleSince

            if deadIdle >= 10 and tick() - (HiddenEvent.hopAt or 0) >= 10 then
                HiddenEvent.hopAt = tick()
                HiddenEvent.deadHourIdleSince = nil

                print("[SecretQuest][Dead Hour] " .. awakenedDesc .. " | no actionable hidden task -> HOP")
                if HopHiddenServer("Dead-hour scan clear; searching another public server") then
                    SetHiddenStep("No hidden task here; hopping for awakened boss / secrets")
                    return
                end
            end
        else
            HiddenEvent.deadHourIdleSince = nil
        end

        local park = HiddenEvent.park
        local flag4 = Settings["Hidden Hop Dead Hour"] ~= false and park
        local flag5

        if flag4 then
            flag5 = tick() - (HiddenEvent.idleSince or tick()) > 1200
        else
            flag5 = flag4
        end

        flag5 = flag5 and min >= 5 and min < 45

        if flag5 then
            flag5 = tick() - (HiddenEvent.hopAt or 0) > 1200
        end

        if flag5 then
            HiddenEvent.hopAt = tick()
            if HopHiddenServer() then
                SetHiddenStep("Nothing triggered on " .. park.island .. " for 20 min, switching server")
                return
            end
        end

        if localPlayer.Character and localPlayer.Character:FindFirstChild("HumanoidRootPart") then
            local v9 = PickHiddenParkSpot(v6)
            HiddenEvent.idlePark = v9

            if HiddenGoTo(v9, 60) then
                HiddenHold(CFrame.new(v9))
            end
        end

        if neededHintQuest then
            SetHiddenStep("Dead-hour | " .. awakenedDesc .. " | NEEDED=YES -> STAY / NO HOP | " .. n .. " left")
        elseif deadHour and HiddenEvent.deadHourIdleSince then
            local hopIn = math.max(0, math.ceil(10 - (tick() - HiddenEvent.deadHourIdleSince)))
            SetHiddenStep("Dead-hour | " .. awakenedDesc .. " | hop " .. hopIn .. "s | " .. n .. " left")
        else
            SetHiddenStep("Waiting " .. n .. " quests" .. (v8 and " (next check in " .. math.ceil(v8 - tick()) .. "s)" or "") .. ": " .. table.concat(tbl12, ", "))
        end
    end

-- Quest progress tracking
local function IsSecretProgressComplete(value)
    if value == true then
        return true
    end
    if type(value) == "table" and value.Completed == true then
        return true
    end
    return false
end

local function NormalizeSecretProgressName(value)
    return tostring(value or ""):lower():gsub("[^%w]", "")
end

local function SecretQuestAutoSCProgressSea()
    local id = game.PlaceId
    if id == 2753915549 or id == 85211729168715 then
        return 1
    end
    if id == 4442272183 or id == 79091703265657 then
        return 2
    end
    if id == 7449423635 or id == 7449925015 or id == 100117331123089 then
        return 3
    end
    return 0
end

GetHiddenProgress = function(force)

    local now = os.clock()
    local sea = SecretQuestAutoSCProgressSea()
    HiddenEvent.progressScanBySea = HiddenEvent.progressScanBySea or {}
    local scanned = HiddenEvent.progressScanBySea[sea] == true
    local minRetry = (HiddenEvent.progressLastAttempt and now - HiddenEvent.progressLastAttempt < 2.5) or false
    local refresh = false
    if not scanned then
        refresh = not minRetry and (not HiddenEvent.progressLastAttempt or now - HiddenEvent.progressLastAttempt >= 12)
    elseif sea == 1 and (force == true or (tonumber(HiddenEvent.checked) or 0) <= 0) then
        refresh = not minRetry
    elseif (HiddenEvent.progressLastError or "") ~= "" and now - (HiddenEvent.progressLastAttempt or 0) >= 15 then
        refresh = true
    end
    if refresh then
        HiddenEvent.checked = now
        HiddenEvent.progressLastAttempt = now
        local ok, result = pcall(function()
            return ReplicatedStorage.Modules.Net["RF/RequestBonusMomentReplication"]:InvokeServer({Type="GetMomentProgress"})
        end)
        if ok and type(result) == "table" and type(result.Data) == "table" then
            local previous = type(HiddenEvent.progress) == "table" and HiddenEvent.progress or {}
            local normalized = {}
            local newlyCompleted = false
            for k, value in pairs(result.Data) do
                local done = IsSecretProgressComplete(value) or IsSecretProgressComplete(previous[k])
                normalized[k] = done
                if done and not IsSecretProgressComplete(previous[k]) and tostring(k):sub(1, 5) == "Sea1/" then
                    newlyCompleted = true
                end
            end

            for k, value in pairs(previous) do
                if IsSecretProgressComplete(value) then
                    normalized[k] = true
                end
            end
            HiddenEvent.progress = normalized
            HiddenEvent.progressVersion = (HiddenEvent.progressVersion or 0) + 1
            HiddenEvent.progressScanBySea[sea] = true
            HiddenEvent.progressScannedSea = sea
            HiddenEvent.progressLastError = nil
            HiddenEvent.progressLastSuccess = now
            if newlyCompleted then
                local env = type(getgenv) == "function" and getgenv() or _G
                local callback = env and env.SecretQuestOnSecretProgressChanged
                if type(callback) == "function" then
                    task.defer(callback)
                end
            end
        else
            HiddenEvent.progressLastError = ok and "The server returned no progress data" or tostring(result)
        end
    elseif HiddenEvent.progressLastError and not scanned and now - (HiddenEvent.progressLastAttempt or 0) >= 15 then
        HiddenEvent.checked = 0
    end
    return HiddenEvent.progress or {}
end

local cachedSecretProgressTable = nil
local cachedSecretProgressVersion = -1
local cachedSecretProgressDone = 0

local function CountSecretDone(progress)

    progress = type(progress) == "table" and progress or {}
    local version = tonumber(HiddenEvent.progressVersion) or 0
    if progress == cachedSecretProgressTable and version == cachedSecretProgressVersion then
        return cachedSecretProgressDone
    end

    local completedNames = {}
    for progressKey, value in pairs(progress) do
        if IsSecretProgressComplete(value) then
            local keyText = tostring(progressKey)
            if keyText:sub(1, 5) == "Sea1/" then
                local leaf = keyText:match("([^/]+)$") or keyText
                completedNames[NormalizeSecretProgressName(leaf)] = true
            end
        end
    end

    local n, seen = 0, {}
    for _, quest in ipairs(HiddenQuests or {}) do
        if type(quest) == "table" and type(quest.Name) == "string" and quest.Name ~= "" then
            local normalizedName = NormalizeSecretProgressName(quest.Name)
            if not seen[normalizedName] then
                seen[normalizedName] = true
                local key = "Sea1/" .. tostring(quest.Island or "") .. "/" .. quest.Name
                if IsSecretProgressComplete(progress[key]) or completedNames[normalizedName] then
                    n += 1
                end
            end
        end
    end

    cachedSecretProgressTable = progress
    cachedSecretProgressVersion = version
    cachedSecretProgressDone = math.min(n, 39)
    return cachedSecretProgressDone
end

QueueHiddenReload = function()
    return autoExecSetFile and autoExecSetFile(true) or false
end

HopHiddenServer = function(reason)
    if Runtime.HopInProgress then
        return true
    end

    Runtime.HopInProgress = true
    Runtime.Status = reason or "Server hopping"

    cancelTween()
    pcall(HiddenRelease)
    HiddenEvent.fighting = nil
    HiddenEvent.arrived = nil
    HiddenEvent.islandArrived = nil
    HiddenEvent.waitingSince = nil
    Runtime.TweenGoal = nil

    QueueHiddenReload()

    HiddenEvent.hopped = HiddenEvent.hopped or {}
    _G.JumpHistory = _G.JumpHistory or {}

    local startJobId = game.JobId

    local function SeenServer(id)
        return HiddenEvent.hopped[id] or table.find(_G.JumpHistory, id) ~= nil
    end

    local function RememberServer(id)
        HiddenEvent.hopped[id] = true
        table.insert(_G.JumpHistory, id)
        if #_G.JumpHistory > 100 then
            table.remove(_G.JumpHistory, 1)
        end
    end

    local function GetPublicServers(cursor)
        local url =
            "https://games.roblox.com/v1/games/"
            .. tostring(game.PlaceId)
            .. "/servers/Public?sortOrder=Desc&excludeFullGames=true&limit=100"

        if cursor and cursor ~= "" then
            url = url .. "&cursor=" .. HttpService:UrlEncode(cursor)
        end

        local ok, result = pcall(function()
            return HttpService:JSONDecode(game:HttpGet(url))
        end)

        if ok and type(result) == "table" and type(result.data) == "table" then
            return result
        end
        return nil
    end

    local function FindPublicServer(data)
        if type(data) ~= "table" then
            return nil
        end

        for _, server in ipairs(data) do
            if type(server) == "table" and server.id then
                local id = tostring(server.id)
                local playing = tonumber(server.playing) or 0
                local maxPlayers = tonumber(server.maxPlayers) or 12

                if id ~= tostring(startJobId)
                    and not SeenServer(id)
                    and playing < maxPlayers
                then
                    return id
                end
            end
        end

        return nil
    end

    local function PickNextPublicServer()
        local page = GetPublicServers()
        if not page then
            return nil
        end

        local id = FindPublicServer(page.data)
        if id then
            return id
        end

        local cursor = page.nextPageCursor
        for _ = 1, 3 do
            if not cursor then
                break
            end
            page = GetPublicServers(cursor)
            if not page then
                break
            end

            id = FindPublicServer(page.data)
            if id then
                return id
            end
            cursor = page.nextPageCursor
        end

        return nil
    end

    task.spawn(function()
        local attempts = 0

        while not Runtime.Shutdown and Runtime.HopInProgress and game.JobId == startJobId and attempts < 8 do
            attempts += 1

            local targetId = PickNextPublicServer()

            if not targetId then

                HiddenEvent.hopped = {}
                _G.JumpHistory = {}
                targetId = PickNextPublicServer()
            end

            if not targetId then
                Runtime.Status = "Hop: no public server found; retrying"
                task.wait(1.5)
                continue
            end

            RememberServer(targetId)
            Runtime.Status = ("Hop public server %d/8"):format(attempts)
            print("[SecretQuest] public hop ->", targetId, reason or "")

            local sent = pcall(function()
                local serverBrowser = ReplicatedStorage:FindFirstChild("__ServerBrowser")
                if serverBrowser then

                    serverBrowser:InvokeServer("teleport", targetId)
                else
                    TeleportService:TeleportToPlaceInstance(game.PlaceId, targetId, localPlayer)
                end
            end)

            if not sent then
                Runtime.Status = "Hop request failed; trying another public server"
            end

            local deadline = os.clock() + 4
            while not Runtime.Shutdown
                and Runtime.HopInProgress
                and game.JobId == startJobId
                and os.clock() < deadline
            do
                task.wait(0.1)
            end

            if game.JobId ~= startJobId then
                Runtime.HopInProgress = false
                return
            end

            Runtime.Status = "Hop did not leave server; trying next public server"
            task.wait(0.75)
        end

        if game.JobId == startJobId then
            Runtime.HopInProgress = false
            Runtime.Status = "Server hop failed after public-server retries"
        end
    end)

    return true
end

local function FindQuest(name)
    for _,q in ipairs(HiddenQuests or {}) do if q.Name==name then return q end end
end
local XMarkQuest = FindQuest("X Marks The Spot")
local EarlyAccessQuest = FindQuest("Early Access")

local function hasTreasureMapTool()
    local c=localPlayer.Character
    return localPlayer.Backpack:FindFirstChild("Treasure Map") ~= nil or (c and c:FindFirstChild("Treasure Map") ~= nil)
end

local function findTreeM1()
    local map=workspace:FindFirstChild("Map")
    local town=map and map:FindFirstChild("Town")
    local tree=town and town:FindFirstChild("Tree")
    if not tree then
        return nil
    end
    local best,dist
    local _,hrp=getCharacter()
    for _,p in ipairs(CollectionService:GetTagged("M1HitRegistry")) do
        if p:IsA("BasePart") and p:IsDescendantOf(tree) then
            local d=(p.Position-hrp.Position).Magnitude
            if not dist or d<dist then
                best,dist=p,d
            end
        end
    end
    return best, tree
end

if XMarkQuest then
    XMarkQuest.Run = function(moment)
        Runtime.Mode="SECRET"
        Runtime.Step="XMark"
        if not moment then
            Runtime.XMark.treeSince=nil
            return "Waiting for X Marks The Spot moment", true
        end
        local state = moment.MiscData and moment.MiscData._xMarksTheSpotState
        if not state then
            if tick()-(Runtime.XMark.initAt or 0)>2 then
                Runtime.XMark.initAt=tick(); pcall(function() moment:FireServer("Initialize") end)
            end
            return "Initialize treasure map state"
        end
        local stage=tostring(state.stage or "Tree")
        Runtime.Step=stage

        if stage=="Tree" then
            local part,tree=findTreeM1()
            if not tree then Runtime.XMark.treeSince=nil; return "Waiting for Middle Town tree to stream", true end
            if not part then
                Runtime.XMark.treeSince=Runtime.XMark.treeSince or tick()
                local elapsed=tick()-Runtime.XMark.treeSince
                Runtime.Status=("XMark Tree scan %.1f/6s"):format(math.min(elapsed,6))
                if elapsed>=6 then
                    Runtime.XMark.treeSince=nil
                    HopHiddenServer("XMark tree unavailable after 6s")
                end
                return "Scanning XMark tree target", false
            end
            Runtime.XMark.treeSince=nil
            if localPlayer:DistanceFromCharacter(part.Position)>11 then
                HiddenMove(part.CFrame*CFrame.new(0,0,6));
                return "Go to XMark tree"
            end
            HiddenHold(localPlayer.Character.HumanoidRootPart.CFrame)
            EquipHiddenWeapon("Melee")
            if os.clock()-Runtime.XMark.lastHit>=0.35 then
                Runtime.XMark.lastHit=os.clock();
                Runtime.XMark.hits+=1
                pcall(function() HiddenModules.RegisterAttack:FireServer(0.3) end)
                pcall(function() HiddenModules.RegisterHit:FireServer(part) end)
                local melee=NameWeapon("Melee",true); if melee then pcall(function() melee:Activate() end) end
                if Runtime.XMark.hits>=10 then
                    Runtime.XMark.hits=0
                    pcall(function() moment:FireServer("Initialize") end)
                end
            end
            if hasTreasureMapTool() then return "Treasure Map obtained; waiting for state" end
            return "Shake XMark tree until Treasure Map drops"
        end

        Runtime.XMark.hits=0
        if stage=="Pickup" then
            if state.pickupCFrame then
                if HiddenSettle(state.pickupCFrame.Position+Vector3.new(0,2,0),6) then
                    pcall(function() moment:FireServer("PickupMap") end); task.wait(0.4)
                end
                return "Pick up Treasure Map"
            end
            return "Waiting for Treasure Map drop"
        elseif stage=="Map" then
            if state.mapPieceCFrame then
                if HiddenSettle(state.mapPieceCFrame.Position+Vector3.new(0,2,0),6) then
                    pcall(function() moment:FireServer("CollectCheckpoint") end); task.wait(0.35)
                end
                return "Collect broken map piece #"..tostring((state.checkpointIndex or 0)+1)
            end
            return "Waiting for next map piece"
        elseif stage=="Dig" then
            if state.targetCFrame then
                local target = workspace:FindFirstChild("_WorldOrigin") and workspace._WorldOrigin:FindFirstChild("PersistentParts") and workspace._WorldOrigin.PersistentParts:FindFirstChild("X Marks The Spot")
                target = (target and target:IsA("BasePart") and target) or FindTaggedPartNear(state.targetCFrame.Position,10)
                if target then HitHiddenPart(target) else HiddenGoTo(state.targetCFrame.Position+Vector3.new(0,3,5),6) end
                return "Dig at the X "..tostring(state.hits or 0).."/3"
            end
            return "Waiting for dig location"
        elseif stage=="Chest" then
            local persistent=workspace:FindFirstChild("_WorldOrigin") and workspace._WorldOrigin:FindFirstChild("PersistentParts")
            local chest=persistent and persistent:FindFirstChild("Buried Treasure")
            local prompt=chest and chest:FindFirstChildWhichIsA("ProximityPrompt",true)
            if prompt and HiddenSettle(prompt.Parent.Position+Vector3.new(0,2,3),6) then
                pcall(function() fireproximityprompt(prompt) end); task.wait(0.5)
            end
            return "Open Buried Treasure"
        elseif stage=="Enemies" then
            local enemy=FindHiddenEnemy({"Desert Skeleton"}, state.targetCFrame and state.targetCFrame.Position or localPlayer.Character:GetPivot().Position,300)
            if enemy then
                KillHiddenEnemy(enemy)
            end
            return "Defeat treasure guards with "..Settings["Select Weapon"]
        elseif stage=="Completing" then
            return "Completing X Marks The Spot"
        end
        return "XMark stage: "..stage
    end
end

local hiddenRemoteFolder = ReplicatedStorage:FindFirstChild("Remotes")
local BonusMomentRF = hiddenRemoteFolder and hiddenRemoteFolder:FindFirstChild("BonusMomentsRemoteFunction")
local EarlyAccessProxy = {}

function EarlyAccessProxy:InvokeServer(...)
    if not BonusMomentRF then
        return nil -- Optional Early Access path is unavailable; the other quests remain usable.
    end
    return BonusMomentRF:InvokeServer("Early Access", ...)
end

local function TryEarlyAccessP0(progress)
    if not EarlyAccessQuest then
        return false
    end
    if progress["Sea1/Middle Town/Early Access"]==true then
        return false
    end
    HiddenEvent.earlyAccess = HiddenEvent.earlyAccess or {time=0}
    local cache=HiddenEvent.earlyAccess
    if tick()-(cache.time or 0)>3 then
        cache.time=tick()
        local ok1,available=pcall(function() return EarlyAccessProxy:InvokeServer("IsAvailable") end)
        local ok2,stage=pcall(function() return EarlyAccessProxy:InvokeServer("GetState") end)
        if ok1 then
            cache.available=available==true
        end
        if ok2 and tonumber(stage) then
            cache.stage=tonumber(stage)
        end
    end
    local stage=tonumber(cache.stage) or 0
    if not cache.available and stage<=0 then
        return false
    end
    HiddenEvent.current="Early Access"
    HiddenEvent.currentIsland="Middle Town"
    Runtime.Mode="P0 EARLY ACCESS"
    Runtime.Step="Stage "..stage
    local text,waiting=EarlyAccessQuest.Run(EarlyAccessProxy)
    SetHiddenStep(text or "Early Access")
    Runtime.Status=text or "Early Access"
    return true
end

local WorldTeleporterRF
pcall(function() WorldTeleporterRF=require(ReplicatedStorage.Modules.Net):RemoteFunction("WorldTeleporter") end)

local function RunFinale()
    Runtime.Mode="FINALE"
    Runtime.Step="Gateway"
    HiddenEvent.current="The Finale"
    SetHiddenStep("Complete the World Teleporter map")
    local data=localPlayer:FindFirstChild("Data")
    local level=data and data:FindFirstChild("Level")
    if localPlayer:GetAttribute("CompletedMap")==true or (level and level.Value>=3000) then
        Runtime.Mode="COMPLETE";
        Runtime.Step="40/40";
        Runtime.Status="Level 3000 reached"
        SaveSettings("Auto Secret Quest",false);
        Runtime.Enabled=false;
        cancelTween()
        return true
    end
    local tp=CollectionService:GetTagged("WORLD_TELEPORTER")[1]
    if not tp then Runtime.Status="Waiting for Middle Town World Teleporter"; HiddenGoToIsland("Middle Town"); return true end
    local anchor=tp:FindFirstChild("Smokes") or tp:FindFirstChildWhichIsA("BasePart",true)
    if anchor and localPlayer:DistanceFromCharacter(anchor.Position)>20 then
        HiddenMove(CFrame.new(anchor.Position+Vector3.new(0,3,0)));
        Runtime.Status="Going to The Finale gateway";
        return true
    end
    if localPlayer:GetAttribute("UnlockedGateways")~=true then
        Runtime.Status="Gateway prerequisite not replicated yet (UnlockedGateways=false)";
        return true
    end
    if WorldTeleporterRF and tick()-Runtime.FinaleLastRequest>3 then
        Runtime.FinaleLastRequest=tick()
        Runtime.Status="Sending CompleteMap"
        pcall(function() WorldTeleporterRF:InvokeServer({Type="GetLocations"}) end)
        local ok,res=pcall(function() return WorldTeleporterRF:InvokeServer({Type="CompleteMap"}) end)
        if ok and type(res)=="table" and res.ErrMessage then
            Runtime.Status="Finale: "..tostring(res.ErrMessage)
        end
        HiddenEvent.checked=0
    end
    return true
end

FindNeededAwakenedQuest = function(progress, hint)
    if type(hint) ~= "table" or not hint.Boss or not hint.Island then
        return nil
    end

    for _, quest in ipairs(HiddenQuests or {}) do
        local key = "Sea1/" .. quest.Island .. "/" .. quest.Name
        if progress[key] ~= true and quest.BossNames
            and IsHiddenBossHinted(hint, quest.HintIsland or quest.Island, quest.BossNames)
        then
            return quest
        end
    end

    return nil
end

local function HasMatchingActiveAwakenedBoss(quest)
    if not quest or not quest.BossNames then
        return false
    end

    for _, enemy in ipairs(workspace.Enemies:GetChildren()) do
        if enemy:GetAttribute("BossIndicatorAwakened") and IsHiddenTarget(enemy) then
            for _, bossName in ipairs(quest.BossNames) do
                if string.find(enemy.Name, bossName, 1, true) then
                    return true
                end
            end
        end
    end

    return false
end

local function TryNeededAwakenedHold(progress)

    if IsHiddenTaskLockValid(progress) then
        return false
    end

    local minute = os.date("!*t").min
    if minute < 50 or minute > 58 then
        HiddenEvent.neededBossHold = nil
        return false
    end

    local hint = GetHiddenRaidHint()
    local quest = FindNeededAwakenedQuest(progress, hint)

    if not quest then
        HiddenEvent.neededBossHold = nil
        return false
    end

    if HasMatchingActiveAwakenedBoss(quest) then
        HiddenEvent.neededBossHold = nil
        HiddenEvent.deadHourIdleSince = nil
        return false
    end

    HiddenEvent.neededBossHold = quest.Name
    HiddenEvent.deadHourIdleSince = nil
    HiddenEvent.hopAt = nil
    HiddenEvent.current = quest.Name
    HiddenEvent.currentIsland = quest.Island

    local boss = tostring(hint.Boss or "?")
    local state = tostring(hint.State or "?")
    local seconds = math.max(0, math.floor(tonumber(hint.Seconds) or 0))

    Runtime.Mode = "BOSS HOLD"
    Runtime.Step = quest.Name
    Runtime.Status =
        "Needed awakened " .. boss
        .. " | " .. state
        .. " | " .. seconds .. "s"
        .. " | staying in server"

    SetHiddenStep(
        "Needed=YES " .. boss
        .. " -> " .. quest.Name
        .. " | WAIT " .. seconds .. "s | NO HOP"
    )

    local logKey = boss .. "|" .. state .. "|" .. tostring(math.floor(seconds / 10))
    if Runtime.LastNeededBossHoldLog ~= logKey then
        Runtime.LastNeededBossHoldLog = logKey
        print(
            "[SecretQuest][Awakened] NEEDED HOLD -> "
            .. boss .. "@" .. tostring(hint.Island)
            .. " State=" .. state
            .. " T=" .. seconds .. "s"
            .. " -> " .. quest.Name
            .. " | STAY SERVER / NO HOP"
        )
    end

    if HiddenGoToIsland(quest.Island) then
        local island = GetHiddenIsland(quest.Island)
        local world = island and island.World
        if world then
            HiddenHold(world.CFrame * CFrame.new(0, 30, 0))
        end
    end

    return true
end

local function BuildManualSelection(progress)
    local queue = HiddenEvent.manualSelectionOrder
    if type(queue) ~= "table" or #queue == 0 then
        return nil, nil
    end
    local byName = {}
    for _, quest in ipairs(HiddenQuests or {}) do
        if type(quest) == "table" and type(quest.Name) == "string" then
            byName[quest.Name] = quest
        end
    end
    local allowed, ranks = {}, {}

    local function addTaskAndPrerequisites(name, rank, visiting)
        local quest = byName[name]
        if not quest then
            return
        end
        local key = "Sea1/" .. tostring(quest.Island) .. "/" .. tostring(quest.Name)
        if progress and progress[key] == true then
            return
        end
        if visiting[name] then
            return
        end
        visiting[name] = true
        if quest.Requires and (not progress or progress[quest.Requires] ~= true) then
            local requiredName = tostring(quest.Requires):match("([^/]+)$")
            if requiredName then
                addTaskAndPrerequisites(requiredName, rank - 0.01, visiting)
            end
        end
        visiting[name] = nil
        allowed[name] = true
        if ranks[name] == nil or rank < ranks[name] then
            ranks[name] = rank
        end
    end
    for index, name in ipairs(queue) do
        if name ~= "The Finale" then
            addTaskAndPrerequisites(name, index, {})
        end
    end
    return allowed, ranks
end

local BaseAutoHiddenEvent=AutoHiddenEvent
AutoHiddenEvent=function()
    local progress=GetHiddenProgress()
    local done=CountSecretDone(progress)
    local manualQueue = HiddenEvent.manualSelectionOrder
    local manualMode = type(manualQueue) == "table" and #manualQueue > 0
    local manualChosen = HiddenEvent.manualSelectedSet or {}

    if done>=39 then
        if manualMode and not manualChosen["The Finale"] then
            HiddenEvent.current = nil
            Runtime.Mode="SECRET"
            Runtime.Status="39/39 secrets complete; select The Finale to finish"
            SetHiddenStep("The Finale is not selected")
            return
        end
        return RunFinale()
    end

    if manualMode then
        local allowed, ranks = BuildManualSelection(progress)
        HiddenEvent.manualAllowedTasks = allowed or {}
        HiddenEvent.manualOrderRanks = ranks or {}
        if not next(HiddenEvent.manualAllowedTasks) then
            HiddenEvent.current = nil
            Runtime.Mode="SECRET"
            Runtime.Status="Selected secret quests are complete (or only The Finale is selected)"
            SetHiddenStep("Waiting for a selected task")
            return
        end
    else
        HiddenEvent.manualAllowedTasks = nil
        HiddenEvent.manualOrderRanks = nil
    end

    if (not manualMode or HiddenEvent.manualAllowedTasks["Early Access"]) and TryEarlyAccessP0(progress) then
        return
    end
    if not manualMode and TryNeededAwakenedHold(progress) then
        return
    end

    Runtime.Mode="SECRET"
    Runtime.Step="Task"
    return BaseAutoHiddenEvent()
end

local function waitingStep(step)
    step=string.lower(tostring(step or ""))
    return step:find("waiting",1,true) or step:find("stirs on",1,true) or step:find("needs time",1,true) or step:find("xx:",1,true) or step:find("saving the",1,true) or step:find("not up",1,true)
end
CheckHiddenStall=function()
    local progress=GetHiddenProgress()
    local done=CountSecretDone(progress)
    local sig=table.concat({tostring(done),tostring(HiddenEvent.current),tostring(HiddenEvent.step),tostring(Runtime.Step)},"|")
    if sig~=Runtime.LastSignature then Runtime.LastSignature=sig; Runtime.LastMeaningfulProgress=tick(); Runtime.LastSoftRecovery=tick(); return end
    if waitingStep(HiddenEvent.step) then Runtime.LastMeaningfulProgress=tick(); Runtime.LastSoftRecovery=tick(); return end
    local idle=tick()-Runtime.LastMeaningfulProgress
    if idle>=60 and tick()-Runtime.LastSoftRecovery>=60 then
        Runtime.LastSoftRecovery=tick();
        Runtime.Status="Soft recovery: retry current action"
        HiddenEvent.arrived=nil;
        HiddenEvent.islandArrived=nil;
        HiddenEvent.waitingSince=nil;
        pcall(HiddenRelease);
        cancelTween()
    end
    if idle>=600 then
        Runtime.LastMeaningfulProgress=tick();
        Runtime.Status="Hard stuck 10m: hopping server"
        HopHiddenServer("10 minute hard-stuck recovery")
    end
end

-- Checklist data and manual selection
local function normalizeQuestName(value)
    return tostring(value or ""):lower():gsub("[^%w]", "")
end

local islandOrder = {
    ["Middle Town"] = 1,
    ["Jungle"] = 2,
    ["Pirate Village"] = 3,
    ["Desert"] = 4,
    ["Frozen Village"] = 5,
    ["Marine Fortress"] = 6,
    ["Lower Skylands"] = 7,
    ["Prison"] = 8,
    ["Colosseum"] = 9,
    ["Magma Village"] = 10,
    ["Underwater City"] = 11,
    ["Upper Skylands"] = 12,
    ["Fountain City"] = 13,
}

local islandAliases = {
    Fountain = "Fountain City",
    SkyArea2 = "Upper Skylands",
    SkyArea22 = "Upper Skylands",
    SkyArea1 = "Lower Skylands",
    Sky = "Upper Skylands",
    Snow = "Frozen Village",
    Underwater = "Underwater City",
    Volcano = "Magma Village",
}

local function getQuestRows()
    local rows, seen = {}, {}

    for _, quest in ipairs(HiddenQuests or {}) do
        if type(quest) == "table" and type(quest.Name) == "string" and quest.Name ~= "" then
            local key = normalizeQuestName(quest.Name)
            if not seen[key] then
                seen[key] = true
                local island = tostring(quest.Island or quest.HintIsland or "Other")
                island = islandAliases[island] or island
                rows[#rows + 1] = {
                    name = quest.Name,
                    island = island,
                    definition = quest,
                }
            end
        end
    end

    table.sort(rows, function(a, b)
        local aOrder = islandOrder[a.island] or 99
        local bOrder = islandOrder[b.island] or 99
        if aOrder ~= bOrder then
            return aOrder < bOrder
        end
        if a.island ~= b.island then
            return a.island < b.island
        end
        return a.name < b.name
    end)

    rows[#rows + 1] = {name = "The Finale", island = "Finale", finale = true}
    return rows
end

local QuestRows = getQuestRows()

local function isQuestComplete(row, progress)
    if row.finale then
        local data = localPlayer:FindFirstChild("Data")
        local level = data and data:FindFirstChild("Level")
        return localPlayer:GetAttribute("CompletedMap") == true
            or (level and tonumber(level.Value) and level.Value >= 3000) or false
    end

    local definition = row.definition
    local exactKey = "Sea1/" .. tostring(definition.Island or "") .. "/" .. tostring(definition.Name or row.name)
    local exactValue = progress[exactKey]
    if exactValue == true or (type(exactValue) == "table" and exactValue.Completed == true) then
        return true
    end

    local target = normalizeQuestName(row.name)
    for key, value in pairs(progress or {}) do
        if tostring(key):sub(1, 5) == "Sea1/" then
            local leaf = tostring(key):match("([^/]+)$") or tostring(key)
            if normalizeQuestName(leaf) == target then
                if value == true or (type(value) == "table" and value.Completed == true) then
                    return true
                end
            end
        end
    end
    return false
end

local function applyManualSelection(orderList)
    local selectedOrder, selectedSet, seen = {}, {}, {}
    local available = {}

    for _, row in ipairs(QuestRows) do
        available[row.name] = true
    end

    for _, name in ipairs(orderList or {}) do
        if type(name) == "string" and available[name] and not seen[name] then
            seen[name] = true
            selectedOrder[#selectedOrder + 1] = name
            selectedSet[name] = true
        end
    end

    HiddenEvent.manualSelectionOrder = selectedOrder
    HiddenEvent.manualSelectedSet = selectedSet

    local manualMode = #selectedOrder > 0
    local allowed, ranks = BuildManualSelection(GetHiddenProgress())
    HiddenEvent.manualAllowedTasks = manualMode and (allowed or {}) or nil
    HiddenEvent.manualOrderRanks = manualMode and (ranks or {}) or nil

    if HiddenEvent.current and manualMode
        and not (HiddenEvent.manualAllowedTasks and HiddenEvent.manualAllowedTasks[HiddenEvent.current]) then
        HiddenEvent.current = nil
        HiddenEvent.fighting = nil
        HiddenEvent.arrived = nil
        HiddenEvent.islandArrived = nil
        HiddenEvent.waitingSince = nil
        pcall(cancelTween)
        pcall(HiddenRelease)
        pcall(UnlockHiddenTask, HiddenEvent.taskLock, "selection changed")
    end

    return #selectedOrder
end

local function toggleQuestSelection(name)
    local orderList = table.clone(HiddenEvent.manualSelectionOrder or {})
    local index = table.find(orderList, name)
    if index then
        table.remove(orderList, index)
    else
        orderList[#orderList + 1] = name
    end
    applyManualSelection(orderList)
end

local function setAutomationEnabled(enabled)
    enabled = enabled == true
    if enabled then
        if Hub and type(Hub.StopActiveFarmModes) == "function" then
            pcall(Hub.StopActiveFarmModes)
        end
        for _, featureName in ipairs({ "StackDarkbeardFarm", "StackIndraFarm", "StackDoughFarm", "AutoFactory", "AutoPirateRaid", "RaceUpgrade", "AutoChest", "AutoBerry", "AutoIslandTravel", "AutoSeaTravel", "ShopTravel", "AutoStartRaid", "AutoRaid", "AutoClick" }) do
            if Hub and Hub.Features and Hub.Features[featureName] and Hub.Features[featureName].Enabled then
                pcall(stopFeature, featureName)
            end
        end
    end
    if enabled and SecretQuestAutoSCProgressSea() ~= 1 then
        Settings["Auto Secret Quest"] = false
        Runtime.Enabled = false
        Runtime.Status = "Auto Secret Quest is available in the First Sea only"
        QuestNotify("Secret Quest", Runtime.Status, "warning")
        return false
    end

    SaveSettings("Auto Secret Quest", enabled)
    Runtime.Enabled = enabled

    if enabled then
        Runtime.LastMeaningfulProgress = tick()
        Runtime.Status = "Starting quest automation"
    else
        pcall(cancelTween)
        pcall(HiddenRelease)
        pcall(clearCharacterNoclip)
        HiddenEvent.current = nil
        SetHiddenStep("Idle")
        Runtime.Mode = "IDLE"
        Runtime.Status = "Stopped"
        local env = type(getgenv) == "function" and getgenv()
        if env then
            env.SecretQuestBusy = false
        end
    end

    return true
end


-- Unrelated Zen Quests-tab CDK/Tushita and Sea Event modules are deliberately excluded.
-- The actual controls were created early in the tab so they remain visible even if
-- an optional game module fails later in initialization.
local function totalProgress()
    local done = CountSecretDone(GetHiddenProgress())
    local data = localPlayer:FindFirstChild("Data")
    local level = data and data:FindFirstChild("Level")
    if localPlayer:GetAttribute("CompletedMap") == true or (level and tonumber(level.Value) and level.Value >= 3000) then
        return 40
    end
    return math.min(done, 39)
end

local function setObj(obj, value)
    if type(obj) ~= "table" then return end
    for _, method in ipairs({ "Set", "SetValue", "Update" }) do
        local fn = obj[method]
        if type(fn) == "function" then
            if pcall(fn, obj, value) then return end
        end
    end
end

local function setDesc(obj, text)
    if type(obj) ~= "table" then return end
    pcall(function() obj:SetDesc(text) end)
end

local uiState = Hub.HiddenQuestUI
local ProgressPara = uiState.ProgressPara
local CurrentPara = uiState.CurrentPara
local StepPara = uiState.StepPara
local StatusPara = uiState.StatusPara
local SelectionPara = uiState.SelectionPara
local AutoToggle = uiState.AutoToggle
local QuestRowControls = uiState.QuestRows
Hub.HiddenQuestToggle = AutoToggle

local definitionByName = {}
for _, row in ipairs(QuestRows) do
    definitionByName[row.name] = row
end
for _, controls in ipairs(QuestRowControls) do
    if definitionByName[controls.name] then
        controls.definition = definitionByName[controls.name]
    end
end

Hub.HiddenQuestApplySelection = applyManualSelection
if #(Hub.HiddenQuestPendingSelection or {}) > 0 then
    applyManualSelection(Hub.HiddenQuestPendingSelection)
end
Hub.HiddenQuestApplyAutomation = setAutomationEnabled
if Hub.HiddenQuestPendingEnabled ~= nil then
    local pending = Hub.HiddenQuestPendingEnabled == true
    Hub.HiddenQuestPendingEnabled = nil
    task.defer(function()
        if not Runtime.Shutdown then
            local ok, enabled = pcall(setAutomationEnabled, pending)
            if not ok or enabled == false then
                uiState.Syncing = true
                setObj(AutoToggle, false)
                uiState.Syncing = false
            end
        end
    end)
end

local function refreshQuestRows()
    local progress = GetHiddenProgress()
    local selected = HiddenEvent.manualSelectedSet or {}
    uiState.Syncing = true
    for _, controls in ipairs(QuestRowControls) do
        local definition = controls.definition or definitionByName[controls.name]
        if definition then
            local completed = isQuestComplete(definition, progress)
            local queued = selected[controls.name] == true
            controls.done = completed
            local shown = (not completed) and queued
            if controls.shown ~= shown then
                controls.shown = shown
                setObj(controls.toggle, shown)
            end
            local desc = completed and "DONE" or (queued and "QUEUED" or "")
            if controls.desc ~= desc then
                controls.desc = desc
                setDesc(controls.toggle, desc)
            end
        end
    end
    uiState.Syncing = false

    local count = #(HiddenEvent.manualSelectionOrder or {})
    setDesc(SelectionPara, count > 0
        and (tostring(count) .. " quest(s) queued in selection order. Prerequisites are added automatically.")
        or "Automatic mode is active. Select quests below to create a custom order.")
end

local function refreshInterface()
    local progress = totalProgress()
    setDesc(ProgressPara, string.format("%02d / 40", progress))
    setDesc(CurrentPara, tostring(HiddenEvent.current or (progress >= 39 and "The Finale" or "No active quest")))
    setDesc(StepPara, tostring(HiddenEvent.step or Runtime.Step or "Waiting for a task"))
    setDesc(StatusPara, tostring(Runtime.Status or "Ready") .. "  |  Mode: " .. tostring(Runtime.Mode or "IDLE"))
    pcall(refreshQuestRows)
end

setDesc(StatusPara, "Quest engine ready | First Sea only")
pcall(refreshInterface)
task.spawn(function()
    while not Runtime.Shutdown and task.wait(1.25) do
        pcall(refreshInterface)
    end
end)

-- Supporting abilities used by quest tasks
task.spawn(function()
    while not Runtime.Shutdown and task.wait(1) do
        if Settings["Auto Secret Quest"] then
            if Settings["Auto Turn On Buso"] and not HasBusoOn() then pcall(function() CommF:InvokeServer("Buso") end) end
            if Settings["Auto Turn On Observation"] and not ObservationOn() then pcall(function() PressGameAction("BoundActionKen","Observation","KenDisabled") end) end
            if Settings["Auto Turn On V3"] then
                pcall(TurnOnV3)
            end
            if Settings["Auto Turn On V4"] then
                pcall(TurnOnV4)
            end
        end
    end
end)

-- Quest scheduler
task.spawn(HiddenDialogueLoop)
task.spawn(function()
    while not Runtime.Shutdown and task.wait(0.50) do
        Runtime.Enabled=Settings["Auto Secret Quest"]
        if Runtime.Enabled then
            local ok,err=pcall(AutoHiddenEvent)
            if not ok then Runtime.Status="ERROR: "..tostring(err):sub(1,130); warn("[SecretQuest]",err) end
            pcall(CheckHiddenStall)
            local manualQueue = HiddenEvent.manualSelectionOrder
            local manualMode = type(manualQueue) == "table" and #manualQueue > 0
            local statusText = tostring(Runtime.Status or "")
            local waitingForManualChoice = manualMode and not HiddenEvent.current and (
                statusText:find("Selected secret quests are complete", 1, true)
                or statusText:find("39/39 secrets complete; select The Finale", 1, true))
            local env = type(getgenv) == "function" and getgenv()
            if env then
                env.SecretQuestBusy = Runtime.Enabled == true and not waitingForManualChoice
            end
            local anchored=HiddenEvent.anchored
            if anchored and tick()-(HiddenEvent.holdTime or 0)>0.7 then
                pcall(HiddenRelease)
            end
        elseif NoclipCharacter then
            local env = type(getgenv) == "function" and getgenv()
            if env then
                env.SecretQuestBusy = false
            end
            pcall(clearCharacterNoclip)
        else
            local env = type(getgenv) == "function" and getgenv()
            if env then
                env.SecretQuestBusy = false
            end
        end
    end
end)


local OldSetHiddenStep=SetHiddenStep
SetHiddenStep=function(step)
    OldSetHiddenStep(step)
    Runtime.Status=tostring(step or "Working")
    if Runtime.Mode=="SECRET" and (not Runtime.Step or Runtime.Step=="Idle" or Runtime.Step=="XMark") then
        Runtime.Step="Task"
    end
end

print("[MinhDZ][HiddenQuest] loaded",Runtime.Version,"team=",Settings["Select Team"],"weapon=",Settings["Select Weapon"],"tween=",Settings["Tween Speed"],"portalC=",Settings["Use Portal Fruit Teleport"],"auto=",Settings["Auto Secret Quest"])
QuestNotify("Hidden Quest", "Ready. Progress target: 40/40.", "success")

local controller = {}
function controller:SetEnabled(value)
    return setAutomationEnabled(value == true)
end
function controller:Shutdown()
    if Runtime.CleanupComplete then return end
    pcall(setAutomationEnabled, false)
    Runtime.Shutdown = true
    pcall(cancelTween)
    pcall(HiddenRelease)
    pcall(clearCharacterNoclip)
    pcall(StopHiddenDodge)
    pcall(LeaveHiddenCannon)
    if Runtime.SteppedConnection then pcall(function() Runtime.SteppedConnection:Disconnect() end) end
    if Runtime.IdledConnection then pcall(function() Runtime.IdledConnection:Disconnect() end) end
    if Runtime.FishingConnection then pcall(function() Runtime.FishingConnection:Disconnect() end) end
    for _, connection in ipairs(Runtime.Connections or {}) do
        pcall(function() connection:Disconnect() end)
    end
    table.clear(Runtime.Connections or {})
    if HiddenEvent.cannonLoop then
        pcall(function() HiddenEvent.cannonLoop:Disconnect() end)
        HiddenEvent.cannonLoop = nil
    end
    local water = workspace:FindFirstChild("Map") and workspace.Map:FindFirstChild("WaterBase-Plane")
    if water and Runtime.WaterWalkOriginalSize then
        pcall(function() water.Size = Runtime.WaterWalkOriginalSize end)
    end
    if MoveState.Proxy and MoveState.Proxy.Parent then
        pcall(function() MoveState.Proxy:Destroy() end)
    end
    local env = type(getgenv) == "function" and getgenv()
    if env then
        env.SecretQuestBusy = false
        env.MinhDZHiddenQuestLoaded = false
        if env.MinhDZHiddenQuestJobLock == currentJobId then env.MinhDZHiddenQuestJobLock = nil end
    end
    Runtime.CleanupComplete = true
    if Hub.HiddenQuestRuntime == Runtime then Hub.HiddenQuestRuntime = nil end
end
return controller

end

-- Install the legacy module in a private global environment, then adapt its UI.
local hiddenQuestEnvironment = setmetatable({}, { __index = _G })
if type(setfenv) == "function" then
    pcall(setfenv, SecretQuestInit, hiddenQuestEnvironment)
end

local hiddenQuestEngineStarting = false
function Hub.StartHiddenQuestEngine()
    if Hub.Unloading then return false end
    if hiddenQuestEngineStarting then return false end
    if Hub.HiddenQuestController and Hub.HiddenQuestRuntime and not Hub.HiddenQuestRuntime.Shutdown then
        if Hub.HiddenQuestUI and Hub.HiddenQuestUI.StatusPara then
            pcall(function() Hub.HiddenQuestUI.StatusPara:SetDesc("Quest engine is already running | First Sea only") end)
        end
        return true
    end

    hiddenQuestEngineStarting = true
    if Hub.HiddenQuestUI and Hub.HiddenQuestUI.StatusPara then
        pcall(function() Hub.HiddenQuestUI.StatusPara:SetDesc("Starting the original Zen First Sea quest engine...") end)
    end
    task.spawn(function()
        local ok, result = xpcall(function()
            return SecretQuestInit(makeHiddenQuestUIAdapter(Tabs.HiddenQuest))
        end, function(err)
            return debug and debug.traceback and debug.traceback(tostring(err), 2) or tostring(err)
        end)
        hiddenQuestEngineStarting = false
        if ok and type(result) == "table" then
            if Hub.Unloading then
                pcall(function() result:Shutdown() end)
            else
                Hub.HiddenQuestController = result
                if Hub.HiddenQuestUI and Hub.HiddenQuestUI.StatusPara then
                    pcall(function() Hub.HiddenQuestUI.StatusPara:SetDesc("Quest engine ready | First Sea only | 40 quests") end)
                end
            end
            print("[MinhDZ Hub Next Gen] Hidden Quest engine initialized")
        elseif not ok then
            local reason = tostring(result)
            warn("[MinhDZ Hub Next Gen][Hidden Quest] failed to initialize: " .. reason)
            if ENV.MinhDZHiddenQuestJobLock == tostring(game.JobId) then
                ENV.MinhDZHiddenQuestJobLock = nil
                ENV.MinhDZHiddenQuestLoaded = false
            end
            local failedRuntime = Hub.HiddenQuestRuntime
            if failedRuntime then
                failedRuntime.Shutdown = true
                for _, connection in ipairs(failedRuntime.Connections or {}) do
                    pcall(function() connection:Disconnect() end)
                end
                Hub.HiddenQuestRuntime = nil
            end
            notify("Hidden Quest", "Initialization failed: " .. reason:sub(1, 180), 8)
            if Hub.HiddenQuestUI and Hub.HiddenQuestUI.StatusPara then
                pcall(function() Hub.HiddenQuestUI.StatusPara:SetDesc("INITIALIZATION ERROR: " .. reason:sub(1, 420)) end)
            end
            pcall(function()
                Tabs.HiddenQuest:AddParagraph({ Title = "Initialization Error", Content = reason:sub(1, 500) })
            end)
        end
    end)
    return true
end

Hub.StartHiddenQuestEngine()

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
    if Hub.MenuAccess then
        Hub.MenuAccess.HotkeyCaptureActive = false
        for _, connection in ipairs(Hub.MenuAccess.GlassToggleConnections or {}) do
            pcall(function() connection:Disconnect() end)
        end
        table.clear(Hub.MenuAccess.GlassToggleConnections or {})
        Hub.MenuAccess.GlassToggleController = nil
    end
    GlassToggleController = nil
    if Hub.MenuAccess and Hub.MenuAccess.GlassGui then
        pcall(function() Hub.MenuAccess.GlassGui:Destroy() end)
        Hub.MenuAccess.GlassGui = nil
    end
    if Hub.HiddenQuestController and type(Hub.HiddenQuestController.Shutdown) == "function" then
        pcall(function() Hub.HiddenQuestController:Shutdown() end)
        Hub.HiddenQuestController = nil
    elseif Hub.HiddenQuestRuntime then
        Hub.HiddenQuestRuntime.Shutdown = true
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
    Title = "MinhDZ Hub Next Gen",
    Content = "MinhDZ Hub Next Gen Update v37 is ready. Hidden Quest controls are built independently from the automation engine, include all 40 entries, and expose engine errors plus a retry control. Liquid Glass is isolated on its own always-on PlayerGui layer. Island travel follows the exact Zen live marker transform, refuses ambiguous locations, blocks competing movement workers and confirms arrival before completing one-shot travel. Existing Stack Farm, Shop, Upgrade Race, farm, fruit, raid, ESP and Auto Chest systems remain. Developer: dev: P.Minh (2012). Blue Flower night-hop resume still needs a raw script URL and executor queue support.",
    Duration = 6
})

print("[MinhDZ Hub Next Gen] Loaded Update v37 | Hidden Quest init fix | Zen live island travel | Sea portal shortcuts | Liquid Glass menu switch | configurable menu hotkey | existing farm, stack farm, shop, fruit, raid, ESP and chest systems | dev: P.Minh (2012)")
