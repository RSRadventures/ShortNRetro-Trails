-- Pet skills: which beasts teach a hunter's pet each ability.
local _, ns = ...

local Pets = {}
ns.Pets = Pets

-- ability and what it does; who teaches each rank is in PetData.lua
local SKILLS = {
    { "Bite", "Big hit on a cooldown" }, { "Claw", "Quick extra hits" }, { "Charge", "Rush the enemy" },
    { "Cower", "Draw less attention" }, { "Dash", "Run faster" }, { "Demoralizing Screech", "Weaken enemies" },
    { "Dismember", "New in Forever" }, { "Dive", "Fly faster" }, { "Dust Cloud", "Family ability" },
    { "Furious Howl", "Boost your damage" }, { "Lightning Breath", "Ranged zap" }, { "Mine!", "New in Forever" },
    { "Pinch", "Family ability" }, { "Prowl", "Sneak" }, { "Savage Rend", "New in Forever" },
    { "Scorpid Poison", "Poison over time" }, { "Shell Shield", "Toughen up" }, { "Sonic Blast", "Family ability" },
    { "Swipe", "Family ability" }, { "Tendon Rip", "New in Forever" }, { "Thunderstomp", "Hit everything nearby" },
    { "Trickster's Dance", "New in Forever" }, { "Web", "Family ability" },
}
Pets.skills = SKILLS

local window, chosen

local function ZoneName(map)
    local info = C_Map.GetMapInfo and C_Map.GetMapInfo(map)
    return info and info.name or nil
end

-- Name, levels, zone and map spots of a beast. Spots are packed as xxxyyy, tenths of a percent.
function Pets.Find(id)
    local b = ns.PetData.beasts[id]
    if not b then return nil end
    local beast = { name = b[1], min = b[2], max = b[3], spots = {}, maps = {} }
    for map, packed in pairs(b.spots) do
        beast.maps[map] = true
        for x, y in packed:gmatch("(%d%d%d)(%d%d%d)") do
            beast.spots[#beast.spots + 1] = { map = map, x = tonumber(x) / 10, y = tonumber(y) / 10 }
        end
    end
    for _, map in ipairs(b.zones) do
        beast.maps[map] = true
        beast.zone = beast.zone or ZoneName(map)
    end
    beast.zone = beast.zone or "zone unknown"
    return beast
end

-- The beasts for one rank: the ones in your zone first, then by level.
function Pets.Beasts(skill, rank)
    local entry = ns.PetData.skills[skill] and ns.PetData.skills[skill][rank]
    local mine = C_Map.GetBestMapForUnit("player")
    local list = {}
    for i = 2, #(entry or {}) do
        local beast = Pets.Find(math.abs(entry[i]))
        if beast then
            beast.few = entry[i] < 0
            beast.here = mine and beast.maps[mine] or false
            list[#list + 1] = beast
        end
    end
    table.sort(list, function(a, b)
        if a.here ~= b.here then return a.here end
        if a.min ~= b.min then return a.min < b.min end
        return a.name < b.name
    end)
    return list
end

local function Track(name, beast)
    if #beast.spots == 0 then
        ns.Print("No spot has been reported for " .. name .. " yet (some are inside dungeons).")
    else
        ns.Route.Track(name, beast.spots)
        ns.Print("Arrow set to " .. name .. ". Right-click the arrow to stop.")
    end
end

local PETOPIA = "https://www.wow-petopia.com/forever/abilities.php"

local function PetopiaRow()
    window:Line("|cffffd100> Visit Petopia for the full pet guide|r", 0, function()
        ns.UI.ShowLink(nil, PETOPIA, "Petopia")
    end)
end

function Pets.Render()
    if not (window and window:IsShown()) then return end
    window:Clear()
    PetopiaRow()
    local petLevel = UnitExists("pet") and UnitLevel("pet") or UnitLevel("player")
    if not chosen then
        window:Line("|cffaaaaaaPick a skill. To learn it, tame a beast that has it and fight with it"
            .. " until the game says you've learned it. Taming starts at level 10.|r")
        for _, skill in ipairs(SKILLS) do
            window:Line(("|cffffd100%s|r  |cff999999%s|r"):format(skill[1], skill[2]), 0, function()
                chosen = skill
                Pets.Render()
            end)
        end
        window:Line("|cffaaaaaaGrowl, Great Stamina, Natural Armor and resistances come from a pet trainer.|r")
        window:Line("|cff777777Beast data: Forever Hunter Pets by Elmar Hofinghoff and its players.|r")
        return
    end
    window:Line("|cff88ccff< All skills|r", 0, function() chosen = nil Pets.Render() end)
    window:Line("|cffffd100" .. chosen[1] .. "|r - click a beast for an arrow")
    local ranks = {}
    for rank in pairs(ns.PetData.skills[chosen[1]] or {}) do ranks[#ranks + 1] = rank end
    table.sort(ranks)
    for _, rank in ipairs(ranks) do
        local level = ns.PetData.skills[chosen[1]][rank][1]
        window:Line(("Rank %d  %s"):format(rank, level == 0 and "" or ("|c"
            .. (level > petLevel and "ffff6060" or "ff55ff55") .. "pet level " .. level .. "|r")))
        local list = Pets.Beasts(chosen[1], rank)
        for _, beast in ipairs(list) do
            local levels = beast.min == beast.max and tostring(beast.min) or (beast.min .. "-" .. beast.max)
            window:Line(("%s  |cff999999level %s, %s|r%s%s"):format(beast.name, levels, beast.zone,
                beast.here and "  |cff55ff55in your zone|r" or "", beast.few and "  |cffffd100(few reports)|r" or ""),
                14, function() Track(beast.name, beast) end)
        end
        if #list == 0 then window:Line("|cff999999No beast has been reported yet.|r", 14) end
    end
end

function Pets.Toggle()
    if window and window:IsShown() then window:Hide() return end
    if not window then window = ns.UI.MakeWindow("Pets", "Pet skills", 340, 420, 220) end
    window:SetFrameStrata("DIALOG")
    window:Show()
    Pets.Render()
end
