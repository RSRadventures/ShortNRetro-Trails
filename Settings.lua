-- Settings window: tabs of tick boxes for everything that can be switched.
local _, ns = ...

local Settings = {}
ns.Settings = Settings

local function DB() return RetroTrailsDB end

-- A switch saved under one key. on = what it is before the player touches it.
local function Flag(key, on, after)
    return function()
        if DB()[key] == nil then return on end
        return DB()[key] and true or false
    end, function(value)
        DB()[key] = value
        if after then after(value) end
    end
end

-- A module that only offers "toggle": flip it when it differs from the box.
local function Box(label, get, set) return { label = label, get = get, set = set } end
local function Saved(label, key, on, after)
    return Box(label, Flag(key, on, after))
end
local function Town(label, key)
    return Box(label,
        function() return not (DB().town and DB().town[key] == false) end,
        function(value) DB().town = DB().town or {} DB().town[key] = value end)
end

---------------------------------------------------------------------------
-- Hiding the game's own quest list
---------------------------------------------------------------------------
local hidden = {}

local function GameTrackers()
    local found = {}
    for _, name in ipairs({ "QuestObjectiveTracker", "CampaignQuestObjectiveTracker", "QuestWatchFrame", "WatchFrame" }) do
        if _G[name] then found[#found + 1] = _G[name] end
    end
    if #found == 0 and ObjectiveTrackerFrame then found[1] = ObjectiveTrackerFrame end
    return found
end

-- Made see-through, not hidden: hiding the game's frames can break its buttons.
-- The game fades its list back in now and then, so keep an eye on it while hidden.
local watch

function Settings.GameTracker()
    local hide = DB() and DB().hideGameTracker
    for _, f in ipairs(GameTrackers()) do
        if hide then
            f:SetAlpha(0)
            hidden[f] = true
        elseif hidden[f] then
            f:SetAlpha(1)
            hidden[f] = nil
        end
    end
    if hide and not watch then
        local since = 0
        watch = CreateFrame("Frame")
        watch:SetScript("OnUpdate", function(_, elapsed)
            since = since + (elapsed or 0)
            if since < 0.5 then return end
            since = 0
            if DB().hideGameTracker then Settings.GameTracker() end
        end)
    end
end

function Settings.Init() Settings.GameTracker() end

---------------------------------------------------------------------------
-- What is on each tab
---------------------------------------------------------------------------
local TABS = {
    { name = "General", width = 64, boxes = {
        Box("Show the quest tracker",
            function() return DB().showTracker ~= false end,
            function(value) ns.UI.ShowTracker(value) end),
        Saved("Hide the game's quest tracker", "hideGameTracker", false, function() Settings.GameTracker() end),
        Saved("\"Wait!\" box before skipping a quest", "waitBox", true),
        Saved("Quest reward picker", "rewards", true),
        Saved("Next spell suggestion", "tactics", true),
        Saved("Trainer and spell rank reminders", "trainer", true),
        Saved("Open Crafts with my profession window", "craftsAuto", true),
    } },
    { name = "Map", width = 46, boxes = {
        Saved("Where to do my quests", "showObjectives", true, function() ns.Map.Update() end),
        Saved("Quests I can pick up", "showStarts", false, function() ns.Map.Update() end),
        Saved("My herb and ore spots", "showNodes", true),
        Saved("Remind me about new flight paths", "flightRemind", true),
        Box("Minimap button",
            function() return not (DB().menu and DB().menu.noButton) end,
            function(value) ns.Menu.MapButton(value) end),
    } },
    { name = "Town", width = 50, boxes = {
        Town("Sell grey junk", "sell"),
        Town("Repair my gear", "repair"),
        Town("Warn me when bags are nearly full", "bags"),
        Saved("New pet skill alerts (hunters)", "petAlert", true),
    } },
    { name = "Social", width = 56, boxes = {
        Box("Share my quests with my group",
            function() return DB().share ~= false end,
            function(value) ns.Comms.SetShare(value) end),
    }, actions = {
        { "Group quests", "group" }, { "Map markers", "tags" }, { "My pins", "pins" },
    } },
    { name = "Backgrounds", width = 100, boxes = {
        Box("Black Trail Journal page (easier on the eyes)",
            function() return DB().journalDark and true or false end,
            function(value) ns.Journal.SetDark(value) end),
    }, background = true, actions = {
        { "Reset background", function() DB().background = nil ns.Theme.SetBackground() Settings.Open("Backgrounds") end },
        { "Arrow", "arrow" },
        { "Writing bigger", "text bigger" }, { "Writing smaller", "text smaller" },
        { "Reset positions", function()
            DB().pos, DB().scale, DB().folded = {}, {}, nil
            if DB().menu then DB().menu.pos = nil end
            ReloadUI()
        end },
    } },
}
Settings.tabs = TABS

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
local frame
local tabButtons, checks, actions = {}, {}, {}
local current = 1

local function Button(parent, label, width, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 22)
    b:SetText(label)
    b:SetScript("OnClick", onClick)
    return b
end

-- How solid the window backgrounds are, tracker included.
local slider, filling

local function Level()
    local saved = DB().background
    return saved and saved.alpha and math.floor(saved.alpha * 100 + 0.5)
end

local function Label()
    slider.label:SetText("Tracker and window background: " .. (Level() and (Level() .. "% solid") or "original"))
end

local function Slider()
    if slider then return slider end
    slider = CreateFrame("Slider", nil, frame)
    slider:SetOrientation("HORIZONTAL")
    slider:SetSize(290, 18)
    slider:SetPoint("TOP", 0, -246)
    slider:EnableMouse(true)
    local track = slider:CreateTexture(nil, "BACKGROUND")
    track:SetTexture("Interface\\Buttons\\WHITE8X8")
    track:SetVertexColor(0.5, 0.4, 0.25, 0.9)
    track:SetPoint("LEFT")
    track:SetPoint("RIGHT")
    track:SetHeight(4)
    slider:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    slider:SetMinMaxValues(20, 100)
    slider:SetValueStep(10)
    if slider.SetObeyStepOnDrag then slider:SetObeyStepOnDrag(true) end
    slider.label = slider:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    slider.label:SetPoint("BOTTOM", slider, "TOP", 0, 4)
    local function words(text, point)
        local s = slider:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        s:SetPoint("TOP" .. point, slider, "BOTTOM" .. point, 0, -2)
        s:SetText(text)
    end
    words("See-through", "LEFT")
    words("Solid", "RIGHT")
    slider:SetScript("OnValueChanged", function(_, value)
        if filling then return end        -- just showing the saved level
        ns.Theme.SetBackground(nil, value / 100)
        Label()
    end)
    return slider
end

local swatches = {}

local function Colours(show, top)
    for i, choice in ipairs(ns.Theme.backgrounds) do
        local b = swatches[i]
        if not b then
            b = Button(frame, "", 140, function() ns.Theme.SetBackground(choice.key) Settings.Redraw() end)
            if choice.colour then
                local dot = b:CreateTexture(nil, "OVERLAY")
                dot:SetTexture("Interface\\Buttons\\WHITE8X8")
                dot:SetSize(10, 10)
                dot:SetPoint("LEFT", 8, 0)
                -- brighter than the window so the colours are easy to tell apart
                dot:SetVertexColor(math.min(1, choice.colour[1] * 3), math.min(1, choice.colour[2] * 3),
                    math.min(1, choice.colour[3] * 3), 1)
            end
            swatches[i] = b
        end
        local saved = DB().background
        local picked = (saved and saved.colour or "auto") == choice.key
        b:SetText(picked and ("|cffffffff> " .. choice.name .. " <|r") or choice.name)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 20 + ((i - 1) % 2) * 154, top - math.floor((i - 1) / 2) * 24)
        b:SetShown(show)
    end
end

local function Draw()
    local tab = TABS[current]
    Colours(tab.background, -104)
    if tab.background then
        local s = Slider()
        filling = true
        s:SetValue(Level() or 90)
        filling = false
        Label()
        s:Show()
    elseif slider then
        slider:Hide()
    end
    for i, b in ipairs(tabButtons) do
        b:SetText(i == current and ("|cffffffff" .. TABS[i].name .. "|r") or TABS[i].name)
    end
    for _, c in ipairs(checks) do c:Hide() c.label:Hide() end
    for _, b in ipairs(actions) do b:Hide() end
    local y = -78
    for i, box in ipairs(tab.boxes) do
        local c = checks[i]
        if not c then
            c = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
            c:SetSize(24, 24)
            c.label = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            c.label:SetPoint("LEFT", c, "RIGHT", 4, 0)
            checks[i] = c
        end
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", 18, y)
        c.label:SetText(box.label)
        c:SetChecked(box.get())
        c:SetScript("OnClick", function(self) box.set(self:GetChecked() and true or false) end)
        c:Show()
        c.label:Show()
        y = y - 28
    end
    for i, action in ipairs(tab.actions or {}) do
        local b = actions[i]
        if not b then
            b = Button(frame, "", 140)
            actions[i] = b
        end
        b:SetText(action[1])
        b:ClearAllPoints()
        -- on the Backgrounds tab the buttons sit under the colours and slider
        local top = tab.background and -286 or (y - 6)
        b:SetPoint("TOPLEFT", 20 + ((i - 1) % 2) * 154, top - math.floor((i - 1) / 2) * 26)
        b:SetScript("OnClick", function()
            if type(action[2]) == "function" then action[2]()
            else SlashCmdList.RETROTRAILS(action[2]) end
        end)
        b:Show()
    end
end

local function Build()
    if frame then return frame end
    frame = CreateFrame("Frame", "RetroTrailsSettings", UIParent, "BackdropTemplate")
    frame:SetSize(344, 380)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("HIGH")
    frame:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 } })
    ns.Theme.Paint(frame, 0.06, 0.04, 0.03, 0.97)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)

    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", 0, -16)
    title:SetText("Trail Settings")
    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -4, -4)
    close:SetScript("OnClick", function() frame:Hide() end)
    local reload = Button(frame, "Reload UI", 80, function() ReloadUI() end)
    reload:SetPoint("TOPLEFT", 12, -12)

    local x = 12
    for i, tab in ipairs(TABS) do
        local b = Button(frame, tab.name, tab.width, function() current = i Draw() end)
        b:SetPoint("TOPLEFT", x, -44)
        x = x + tab.width
        tabButtons[i] = b
    end
    frame:Hide()
    return frame
end

function Settings.Toggle()
    local f = Build()
    if f:IsShown() then f:Hide() return end
    f:Show()
    Draw()
end

-- Opens the window on one tab.
function Settings.Open(name)
    local f = Build()
    for i, tab in ipairs(TABS) do
        if tab.name == name then current = i end
    end
    f:Show()
    Draw()
end

function Settings.Redraw() if frame and frame:IsShown() then Draw() end end

-- for the tests
function Settings.Tab(i) current = i Build() Draw() end
