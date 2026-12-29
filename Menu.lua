-- One small box with everything in it, so nobody has to remember commands.
local _, ns = ...

local Menu = {}
ns.Menu = Menu

local ART = "Interface\\AddOns\\RetroTrails\\Art\\"
local WIDTH = 290

-- { button label, what "/trails ..." it runs, plain words for a new player }
local TABS = {
    { name = "Adventure", items = {
        { "My quests", "", "Show or hide your quest list" },
        { "Find quests", "quests", "Quests to pick up, on your map" },
        { "Objectives", "objectives", "Where to do your quests" },
        { "Journal", "journal", "Where to go next" },
        { "Route", "route", "Quest to quest, in order" },
        { "Dungeons", "dungeons", "Bosses, loot and quests" },
        { "Flights", "flights", "Flight times and paths" },
    } },
    { name = "Team", items = {
        { "Friends", "group", "See your group's quests" },
        { "Map markers", "tags", "Spot your group on the map" },
        { "My pins", "pins", "Places you saved" },
    } },
    { name = "Crafts", items = {
        { "Professions", "crafts", "Level up your crafting" },
        { "Mining route", "gather mining", "A path past the ore" },
        { "Herb route", "gather herbs", "A path past the herbs" },
        { "Stop route", "gather stop", "Finish gathering" },
        { "Cloth", "cloth", "Where cloth drops" },
        { "Town helper", "town", "Sell, repair, bag warning" },
    } },
    { name = "Hero", items = {
        { "Talents", "talents", "Where to put your points" },
        { "Trainer", "trainer", "Find your class trainer" },
        { "Spell ranks", "ranks", "Swap in your newest ranks" },
        { "Pet skills", "pets", "Which beasts teach them", class = "HUNTER" },
    } },
}
Menu.tabs = TABS

local frame, mapButton
local tabs, rows = {}, {}

local function Saved()
    RetroTrailsDB.menu = RetroTrailsDB.menu or {}
    return RetroTrailsDB.menu
end

local function Run(command)
    if SlashCmdList and SlashCmdList.RETROTRAILS then SlashCmdList.RETROTRAILS(command) end
end

local function Tip(owner, title, text)
    if not GameTooltip then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(title)
    GameTooltip:AddLine(text, 1, 1, 1, true)
    GameTooltip:Show()
end

local function Button(parent, label, width, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 22)
    b:SetText(label)
    b:SetScript("OnClick", onClick)
    return b
end

local function Version()
    local read = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    local v = read and read("RetroTrails", "Version")
    return v and ("Version " .. v) or ""
end

-- The four buttons, and under them the list for whichever one is open.
local function Draw()
    local saved = Saved()
    local open = not saved.small
    local current
    for i, tab in ipairs(TABS) do
        if tab.name == saved.page then current = tab end
        tabs[i]:SetShown(open)
        -- the open page is written in white
        tabs[i]:SetText(tab.name == saved.page and ("|cffffffff" .. tab.name .. "|r") or tab.name)
    end
    for _, row in ipairs(rows) do row.button:Hide() row.words:Hide() end
    local _, class = UnitClass("player")
    local shown = 0
    if open and current then
        for _, item in ipairs(current.items) do
            if not item.class or item.class == class then
                shown = shown + 1
                local row = rows[shown]
                if not row then
                    row = { button = Button(frame, "", 100), words = frame:CreateFontString(nil, "OVERLAY",
                        "GameFontHighlightSmall") }
                    row.button:SetPoint("TOPLEFT", 12, -74 - (shown - 1) * 25)
                    row.words:SetPoint("LEFT", row.button, "RIGHT", 8, 0)
                    rows[shown] = row
                end
                row.button:SetText(item[1])
                row.words:SetText(item[3])
                row.button:SetScript("OnClick", function() Run(item[2]) end)
                row.button:Show()
                row.words:Show()
            end
        end
    end
    -- folded, it is just a little tab with a plus
    for _, part in ipairs(frame.big) do part:SetShown(open) end
    frame.tab:SetShown(not open)
    if open then
        frame:SetSize(WIDTH, 74 + (shown > 0 and shown * 25 + 8 or 0))
    else
        frame:SetSize(150, 24)
    end
end

local function Build()
    if frame then return frame end
    local saved = Saved()
    frame = CreateFrame("Frame", "RetroTrailsMenu", UIParent, "BackdropTemplate")
    frame:SetSize(WIDTH, 74)
    local at = saved.pos
    if at then
        frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", at[1], at[2])
    else
        -- anchored by the top, so folding doesn't move the title bar
        frame:SetPoint("TOP", UIParent, "TOP", 0, -180)
    end
    frame:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14,
        insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    ns.Theme.Paint(frame, 0.04, 0.03, 0.03, 0.95)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    local function drop()
        frame:StopMovingOrSizing()
        local x, y = frame:GetLeft(), frame:GetTop()
        if x and y then
            Saved().pos = { x, y }
            frame:ClearAllPoints()
            frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
        end
    end
    frame:SetScript("OnDragStop", drop)

    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", 0, -8)
    title:SetText("|cffc79cffShortNRetro Forever|r")
    local version = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    version:SetPoint("TOP", 0, -26)
    version:SetText(Version())

    -- the gear, top left
    local gear = Button(frame, "", 24, function() ns.Settings.Toggle() end)
    gear:SetPoint("TOPLEFT", 8, -8)
    local cog = gear:CreateTexture(nil, "OVERLAY")
    cog:SetTexture("Interface\\Buttons\\UI-OptionsButton")
    cog:SetSize(14, 14)
    cog:SetPoint("CENTER")
    gear:SetScript("OnEnter", function(self) Tip(self, "Settings", "Turn things on or off, change colours") end)
    gear:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local function flip()
        Saved().small = not Saved().small
        Draw()
    end
    frame.fold = Button(frame, "-", 24, flip)
    frame.fold:SetPoint("TOPRIGHT", -8, -8)

    frame.big = { title, version, gear, frame.fold }

    local chip = CreateFrame("Button", nil, frame)
    chip:SetAllPoints()
    local icon = chip:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(ART .. ns.Theme.Keys())
    icon:SetSize(18, 18)
    icon:SetPoint("LEFT", 5, 0)
    local name = chip:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    name:SetPoint("LEFT", icon, "RIGHT", 6, 0)
    name:SetText("|cffc79cffShortNRetro|r  +")
    chip:SetScript("OnClick", flip)
    chip:RegisterForDrag("LeftButton")
    chip:SetScript("OnDragStart", function() frame:StartMoving() end)
    chip:SetScript("OnDragStop", drop)
    frame.tab = chip

    for i, tab in ipairs(TABS) do
        local b = Button(frame, tab.name, 66, function()
            -- a second click closes the list again
            local now = Saved()
            now.page = now.page ~= tab.name and tab.name or nil
            Draw()
        end)
        b:SetPoint("TOPLEFT", 10 + (i - 1) * 68, -46)
        tabs[i] = b
    end
    Draw()
    return frame
end

function Menu.Show(show)
    Saved().shown = show
    if show then Build():Show() Draw() elseif frame then frame:Hide() end
end

function Menu.Toggle()
    Menu.Show(not (frame and frame:IsShown()))
end

---------------------------------------------------------------------------
-- The round button on the minimap
---------------------------------------------------------------------------
local function Place()
    local angle = math.rad(Saved().angle or 200)
    local radius = (Minimap.GetWidth and Minimap:GetWidth() or 140) / 2 + 6
    mapButton:ClearAllPoints()
    mapButton:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function Follow()
    local x, y = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    local cx, cy = Minimap:GetCenter()
    Saved().angle = math.deg(math.atan2(y / scale - cy, x / scale - cx))
    Place()
end

function Menu.MapButton(show)
    Saved().noButton = not show
    if not Minimap then return end
    if not mapButton then
        if not show then return end
        mapButton = CreateFrame("Button", "RetroTrailsMapButton", Minimap)
        mapButton:SetSize(30, 30)
        mapButton:SetFrameStrata("MEDIUM")
        mapButton:SetFrameLevel(8)
        local icon = mapButton:CreateTexture(nil, "ARTWORK")
        icon:SetAllPoints()
        local race = ns.Theme.Keys()
        icon:SetTexture(ART .. race)
        mapButton:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        mapButton:SetScript("OnClick", function(_, which)
            if which == "RightButton" then Run("") else Menu.Toggle() end
        end)
        mapButton:RegisterForDrag("LeftButton")
        mapButton:SetScript("OnDragStart", function(self) self:SetScript("OnUpdate", Follow) end)
        mapButton:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
        mapButton:SetScript("OnEnter", function(self)
            Tip(self, "ShortNRetro Forever", "Click: menu\nRight-click: tracker\nDrag: move me")
        end)
        mapButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    Place()
    mapButton:SetShown(show)
end

function Menu.Init()
    Menu.MapButton(not Saved().noButton)
    if Saved().shown ~= false then Menu.Show(true) end
end
