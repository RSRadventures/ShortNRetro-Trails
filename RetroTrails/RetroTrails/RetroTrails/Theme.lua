-- The look of the windows: race picks the backdrop colour, emblem and place,
-- class picks the border colour, badge and nickname.
local _, ns = ...

local Theme = {}
ns.Theme = Theme

local ART = "Interface\\AddOns\\RetroTrails\\Art\\"

-- keyed by the game's race token.  colour = header band
Theme.races = {
    Human            = { label = "Human",     place = "Meadow Road",    colour = { 0.22, 0.36, 0.66 } },
    Orc              = { label = "Orc",       place = "Red Dust Track", colour = { 0.55, 0.20, 0.14 } },
    Dwarf            = { label = "Dwarf",     place = "Snowy Pass",     colour = { 0.38, 0.33, 0.45 } },
    NightElf         = { label = "Night Elf", place = "Moonlit Path",   colour = { 0.28, 0.20, 0.52 } },
    Scourge          = { label = "Undead",    place = "Misty Lane",     colour = { 0.18, 0.34, 0.28 } },
    Tauren           = { label = "Tauren",    place = "Prairie Walk",   colour = { 0.50, 0.34, 0.18 } },
    Gnome            = { label = "Gnome",     place = "Cog Alley",      colour = { 0.62, 0.24, 0.46 } },
    Troll            = { label = "Troll",     place = "Jungle Trail",   colour = { 0.08, 0.42, 0.44 } },
    SkyborneAlliance = { label = "Skyborne",  place = "Cloud Way",      colour = { 0.20, 0.46, 0.70 } },
    SkyborneHorde    = { label = "Skyborne",  place = "Wind Way",       colour = { 0.70, 0.36, 0.20 } },
}

Theme.classes = {
    WARRIOR = { name = "Vanguard",   colour = { 0.78, 0.61, 0.43 } },
    PALADIN = { name = "Lightkeeper", colour = { 0.96, 0.55, 0.73 } },
    HUNTER  = { name = "Pathfinder", colour = { 0.67, 0.83, 0.45 } },
    ROGUE   = { name = "Shadowstep", colour = { 1.00, 0.96, 0.41 } },
    PRIEST  = { name = "Candlebearer", colour = { 1.00, 1.00, 1.00 } },
    SHAMAN  = { name = "Stormcaller", colour = { 0.00, 0.44, 0.87 } },
    MAGE    = { name = "Stargazer",  colour = { 0.25, 0.78, 0.92 } },
    WARLOCK = { name = "Hexweaver",  colour = { 0.53, 0.53, 0.93 } },
    DRUID   = { name = "Grovewalker", colour = { 1.00, 0.49, 0.04 } },
}

-- The race and class to draw: the character's own, unless previewing another.
function Theme.Keys()
    local _, race = UnitRace("player")
    local _, class = UnitClass("player")
    -- The game calls both Skyborne factions "Skyborne".
    if race == "Skyborne" then
        race = UnitFactionGroup("player") == "Horde" and "SkyborneHorde" or "SkyborneAlliance"
    end
    local look = RetroTrailsDB and RetroTrailsDB.look
    if look then race, class = look.race, look.class end
    if not Theme.races[race] then race = "Human" end
    if not Theme.classes[class] then class = "WARRIOR" end
    return race, class
end

-- "night elf mage" -> "NightElf", "MAGE"
function Theme.Parse(text)
    local words = text:lower():gsub("%s", "")
    local class
    for token in pairs(Theme.classes) do
        local name = token:lower()
        if words:sub(-#name) == name then
            class, words = token, words:sub(1, -#name - 1)
        end
    end
    if words == "undead" then words = "scourge" end
    if words == "skyborne" then
        words = UnitFactionGroup("player") == "Horde" and "skybornehorde" or "skybornealliance"
    end
    for token in pairs(Theme.races) do
        if token:lower() == words then return token, class end
    end
    return nil
end

local function Band(frame, layer)
    local t = frame:CreateTexture(nil, layer)
    t:SetTexture("Interface\\Buttons\\WHITE8X8")
    return t
end

-- Adds or updates the decorations on one window.
function Theme.Apply(f)
    local raceKey, classKey = Theme.Keys()
    local race, class = Theme.races[raceKey], Theme.classes[classKey]
    local r, g, b = unpack(race.colour)
    local cr, cg, cb = unpack(class.colour)

    if not f.header then
        f.header = Band(f, "BORDER")
        f.header:SetPoint("TOPLEFT", 4, -4)
        f.header:SetPoint("TOPRIGHT", -4, -4)
        f.header:SetHeight(42)
        f.stripe = Band(f, "ARTWORK")
        f.stripe:SetPoint("TOPLEFT", f.header, "BOTTOMLEFT")
        f.stripe:SetPoint("TOPRIGHT", f.header, "BOTTOMRIGHT")
        f.stripe:SetHeight(2)
        -- The emblems sit on the top corners, poking out like stickers.
        f.emblem = f:CreateTexture(nil, "OVERLAY")
        f.emblem:SetSize(48, 48)
        f.emblem:SetPoint("TOPLEFT", -10, 10)
        f.badge = f:CreateTexture(nil, "OVERLAY")
        f.badge:SetSize(30, 30)
        f.badge:SetPoint("BOTTOMRIGHT", f.emblem, "BOTTOMRIGHT", 8, -4)
        f.badge:SetDrawLayer("OVERLAY", 2)
        f.motto = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        f.motto:SetPoint("TOPLEFT", 52, -27)
        f.motto:SetJustifyH("LEFT")
        f.motto:SetWordWrap(false)
    end

    Theme.Paint(f, r * 0.22, g * 0.22, b * 0.22, 0.92)
    f:SetBackdropBorderColor(cr, cg, cb, 1)
    f.header:SetVertexColor(r, g, b, 0.95)
    f.stripe:SetVertexColor(cr, cg, cb, 1)
    f.emblem:SetTexture(ART .. raceKey)
    f.badge:SetTexture(ART .. classKey)
    f.motto:SetText(race.label .. " " .. class.name .. " - " .. race.place)
end

-- Background colour and see-through level the player picked, shared by every window.
Theme.backgrounds = {
    { key = "auto",   name = "Original" },
    { key = "black",  name = "Black",  colour = { 0.02, 0.02, 0.02 } },
    { key = "slate",  name = "Slate",  colour = { 0.14, 0.16, 0.19 } },
    { key = "navy",   name = "Navy",   colour = { 0.03, 0.07, 0.20 } },
    { key = "forest", name = "Forest", colour = { 0.03, 0.14, 0.07 } },
    { key = "teal",   name = "Teal",   colour = { 0.02, 0.16, 0.17 } },
    { key = "plum",   name = "Plum",   colour = { 0.17, 0.05, 0.20 } },
    { key = "rose",   name = "Rose",   colour = { 0.28, 0.08, 0.17 } },
    { key = "wine",   name = "Wine",   colour = { 0.22, 0.03, 0.05 } },
    { key = "brown",  name = "Brown",  colour = { 0.17, 0.10, 0.04 } },
}

local painted = setmetatable({}, { __mode = "k" })   -- window -> its original colour

local function Repaint(frame)
    local own = painted[frame]
    local saved = RetroTrailsDB and RetroTrailsDB.background or {}
    local r, g, b = own[1], own[2], own[3]
    for _, choice in ipairs(Theme.backgrounds) do
        if choice.key == saved.colour and choice.colour then r, g, b = unpack(choice.colour) end
    end
    frame:SetBackdropColor(r, g, b, saved.alpha or own[4])
end

function Theme.Paint(frame, r, g, b, a)
    painted[frame] = { r, g, b, a or 1 }
    Repaint(frame)
end

-- colour is a key from Theme.backgrounds; alpha runs from 0.2 to 1. nil leaves it.
function Theme.SetBackground(colour, alpha)
    local saved = RetroTrailsDB.background or {}
    RetroTrailsDB.background = saved
    if colour then saved.colour = colour end
    if alpha then saved.alpha = math.max(0.2, math.min(1, math.floor(alpha * 10 + 0.5) / 10)) end
    for frame in pairs(painted) do Repaint(frame) end
end

local picker

local function Picker()
    if picker then return picker end
    picker = CreateFrame("Frame", "RetroTrailsBackground", UIParent, "BackdropTemplate")
    picker:SetSize(260, 250)
    picker:SetPoint("CENTER")
    picker:SetFrameStrata("DIALOG")
    picker:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 } })
    picker:SetMovable(true)
    picker:EnableMouse(true)
    picker:RegisterForDrag("LeftButton")
    picker:SetScript("OnDragStart", picker.StartMoving)
    picker:SetScript("OnDragStop", picker.StopMovingOrSizing)
    Theme.Paint(picker, 0.08, 0.05, 0.02, 0.97)

    local title = picker:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", 0, -12)
    title:SetText("Window background")

    local function button(label, width, x, y, onClick)
        local b = CreateFrame("Button", nil, picker, "UIPanelButtonTemplate")
        b:SetSize(width, 22)
        b:SetPoint("TOPLEFT", x, y)
        b:SetText(label)
        b:SetScript("OnClick", onClick)
        return b
    end
    for i, choice in ipairs(Theme.backgrounds) do
        local x, y = 14 + ((i - 1) % 2) * 118, -38 - math.floor((i - 1) / 2) * 26
        local b = button(choice.name, 114, x, y, function() Theme.SetBackground(choice.key) end)
        if choice.colour then
            local swatch = b:CreateTexture(nil, "OVERLAY")
            swatch:SetTexture("Interface\\Buttons\\WHITE8X8")
            swatch:SetSize(10, 10)
            swatch:SetPoint("LEFT", 8, 0)
            -- brighter than the window so the colours are easy to tell apart
            swatch:SetVertexColor(math.min(1, choice.colour[1] * 3), math.min(1, choice.colour[2] * 3),
                math.min(1, choice.colour[3] * 3), 1)
        end
    end

    local level = picker:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    level:SetPoint("TOP", 0, -180)
    local function show()
        local saved = RetroTrailsDB.background
        level:SetText("Solid: " .. (saved and saved.alpha and (math.floor(saved.alpha * 100 + 0.5) .. "%") or "original"))
    end
    local function step(by)
        local saved = RetroTrailsDB.background
        Theme.SetBackground(nil, (saved and saved.alpha or 0.9) + by)
        show()
    end
    button("See-through", 108, 14, -198, function() step(-0.1) end)
    button("More solid", 108, 138, -198, function() step(0.1) end)
    button("Reset", 108, 14, -222, function() RetroTrailsDB.background = nil Theme.SetBackground() show() end)
    button("Close", 108, 138, -222, function() picker:Hide() end)
    show()
    picker:Hide()
    return picker
end

function Theme.TogglePicker()
    local p = Picker()
    if p:IsShown() then p:Hide() else p:Show() end
end
