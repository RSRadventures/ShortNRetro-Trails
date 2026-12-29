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

    f:SetBackdropColor(r * 0.22, g * 0.22, b * 0.22, 0.92)
    f:SetBackdropBorderColor(cr, cg, cb, 1)
    f.header:SetVertexColor(r, g, b, 0.95)
    f.stripe:SetVertexColor(cr, cg, cb, 1)
    f.emblem:SetTexture(ART .. raceKey)
    f.badge:SetTexture(ART .. classKey)
    f.motto:SetText(race.label .. " " .. class.name .. " - " .. race.place)
end
