-- Trail Crafts: what to make, what to gather and when to train.
local _, ns = ...

local Crafts = {}
ns.Crafts = Crafts

local Data = ns.Data
local ART = "Interface\\AddOns\\RetroTrails\\Art\\Prof"
local window
local view                    -- nil = overview, or a profession key
local picked                  -- recipe whose shopping list is open
local nodeIds, scanning       -- node name -> object id
local reminded = {}

local ORDER = { "Alchemy", "Blacksmithing", "Leatherworking", "Engineering", "Enchanting", "Tailoring",
    "Mining", "Herbalism", "Skinning", "Fishing", "Cooking", "FirstAid" }
local NAMES = { FirstAid = "First Aid" }
-- English profession names, plus the ids GetProfessionInfo reports in any language.
local LINES = { [171] = "Alchemy", [164] = "Blacksmithing", [165] = "Leatherworking", [202] = "Engineering",
    [333] = "Enchanting", [197] = "Tailoring", [186] = "Mining", [182] = "Herbalism", [393] = "Skinning",
    [356] = "Fishing", [185] = "Cooking", [129] = "FirstAid" }

-- Node name and the skill needed to gather it (classic values).
local NODES = {
    Mining = { { "Copper Vein", 1 }, { "Tin Vein", 65 }, { "Silver Vein", 75 }, { "Iron Deposit", 125 },
        { "Gold Vein", 155 }, { "Mithril Deposit", 175 }, { "Truesilver Deposit", 230 },
        { "Dark Iron Deposit", 230 }, { "Small Thorium Vein", 245 }, { "Rich Thorium Vein", 275 } },
    Herbalism = { { "Peacebloom", 1 }, { "Silverleaf", 1 }, { "Earthroot", 15 }, { "Mageroyal", 50 },
        { "Briarthorn", 70 }, { "Stranglekelp", 85 }, { "Bruiseweed", 100 }, { "Wild Steelbloom", 115 },
        { "Grave Moss", 120 }, { "Kingsblood", 125 }, { "Liferoot", 150 }, { "Fadeleaf", 160 },
        { "Goldthorn", 170 }, { "Khadgar's Whisker", 185 }, { "Wintersbite", 195 }, { "Firebloom", 205 },
        { "Purple Lotus", 210 }, { "Arthas' Tears", 220 }, { "Sungrass", 230 }, { "Blindweed", 235 },
        { "Ghost Mushroom", 245 }, { "Gromsblood", 250 }, { "Golden Sansam", 260 }, { "Dreamfoil", 270 },
        { "Mountain Silversage", 280 }, { "Plaguebloom", 285 }, { "Icecap", 290 }, { "Black Lotus", 300 } },
}
Crafts.nodes = NODES

local function Icon(key, size) return "|T" .. ART .. key .. ":" .. (size or 16) .. "|t" end
local function Label(key) return NAMES[key] or key end

local function KeyFor(name, line)
    if line and LINES[line] then return LINES[line] end
    for _, key in ipairs(ORDER) do
        if name == Label(key) then return key end
    end
end

-- { key -> { skill, max } } for this character.
function Crafts.Skills()
    local skills = {}
    if GetProfessions and GetProfessionInfo then
        local slots = { GetProfessions() }
        for i = 1, 6 do
            if slots[i] then
                local name, _, skill, max, _, _, line = GetProfessionInfo(slots[i])
                local key = KeyFor(name, line)
                if key then skills[key] = { skill = skill or 0, max = max or 0 } end
            end
        end
    elseif GetNumSkillLines then
        for i = 1, GetNumSkillLines() do
            local name, header, _, skill, _, _, max = GetSkillLineInfo(i)
            local key = not header and KeyFor(name)
            if key then skills[key] = { skill = skill or 0, max = max or 0 } end
        end
    end
    return skills
end

local function NeedsTraining(info)
    return info.max > 0 and info.max < 300 and info.max - info.skill <= 10
end

---------------------------------------------------------------------------
-- Recipes (only readable while the profession window is open)
---------------------------------------------------------------------------
local function Have(itemID)
    local count = (C_Item and C_Item.GetItemCount) or GetItemCount
    return count and count(itemID) or 0
end

local function ItemName(itemID)
    local get = (C_Item and C_Item.GetItemNameByID) or GetItemInfo
    local name = get and get(itemID)
    if name then return name end
    local lib = Data.Library()
    return (lib and lib.Item.name(itemID)) or ("item " .. itemID)
end

-- chance: 3 orange, 2 yellow, 1 green, 0 grey
local function Recipe(name, chance, reagents)
    local missing = 0
    for _, r in ipairs(reagents) do
        r.have = Have(r.item)
        missing = missing + math.max(r.need - r.have, 0)
    end
    return { name = name, chance = chance, reagents = reagents, missing = missing }
end

local function ModernRecipes()
    local ui = C_TradeSkillUI
    if not (ui and ui.GetRecipeInfo) then return nil end
    local ids = (ui.GetFilteredRecipeIDs and ui.GetFilteredRecipeIDs()) or (ui.GetAllRecipeIDs and ui.GetAllRecipeIDs())
    if not ids or #ids == 0 then return nil end
    local recipes = {}
    for _, id in ipairs(ids) do
        local info = ui.GetRecipeInfo(id)
        if info and info.learned then
            local reagents = {}
            local schematic = ui.GetRecipeSchematic and ui.GetRecipeSchematic(id, false)
            for _, slot in ipairs(schematic and schematic.reagentSlotSchematics or {}) do
                local first = slot.reagents and slot.reagents[1]
                if first and first.itemID and (slot.required ~= false) and (slot.quantityRequired or 0) > 0 then
                    reagents[#reagents + 1] = { item = first.itemID, need = slot.quantityRequired }
                end
            end
            local chance = 3 - (info.relativeDifficulty or 3)
            recipes[#recipes + 1] = Recipe(info.name, chance, reagents)
        end
    end
    local base = ui.GetBaseProfessionInfo and ui.GetBaseProfessionInfo()
    return recipes, base and KeyFor(base.professionName, base.professionID)
end

local function ClassicRecipes()
    if not (GetNumTradeSkills and GetNumTradeSkills() > 0) then return nil end
    local chances = { optimal = 3, medium = 2, easy = 1, trivial = 0 }
    local recipes = {}
    for i = 1, GetNumTradeSkills() do
        local name, kind = GetTradeSkillInfo(i)
        if chances[kind] then
            local reagents = {}
            for r = 1, GetTradeSkillNumReagents(i) do
                local _, _, need = GetTradeSkillReagentInfo(i, r)
                local link = GetTradeSkillReagentItemLink(i, r)
                local item = link and tonumber(link:match("item:(%d+)"))
                if item then reagents[#reagents + 1] = { item = item, need = need } end
            end
            recipes[#recipes + 1] = Recipe(name, chances[kind], reagents)
        end
    end
    return recipes, KeyFor((GetTradeSkillLine()))
end

-- Best first: likeliest skill point, then fewest materials still to get.
function Crafts.Recipes()
    local recipes, key = ModernRecipes()
    if not recipes then recipes, key = ClassicRecipes() end
    if not recipes then return nil end
    table.sort(recipes, function(a, b)
        if a.chance ~= b.chance then return a.chance > b.chance end
        if a.missing ~= b.missing then return a.missing < b.missing end
        return a.name < b.name
    end)
    return recipes, key
end

---------------------------------------------------------------------------
-- Gathering nodes, from QuestieDB
---------------------------------------------------------------------------
local function ScanNodes()
    local lib = Data.Library()
    if nodeIds or scanning or not (lib and lib.Object.GetAllIds) then return end
    local wanted = {}
    for _, list in pairs(NODES) do
        for _, node in ipairs(list) do wanted[node[1]] = true end
    end
    local ids, found, i = {}, {}, 0
    for _, id in pairs(lib.Object.GetAllIds()) do ids[#ids + 1] = id end
    scanning = true
    local function step()
        for _ = 1, 400 do
            i = i + 1
            local id = ids[i]
            if not id then
                nodeIds, scanning = found, false
                Crafts.Render()
                return
            end
            local name = lib.Object.name(id)
            if name and wanted[name] then
                found[name] = found[name] or {}
                table.insert(found[name], id)
            end
        end
        C_Timer.After(0, step)
    end
    step()
end

local function Spots(name, points)
    local lib = Data.Library()
    ns.Nodes.Spots(name, points)
    for _, id in ipairs((nodeIds and nodeIds[name]) or {}) do
        for areaId, coords in pairs(lib.Object.spawns(id) or {}) do
            for _, c in ipairs(coords) do
                points[#points + 1] = { map = Data.UiMap(areaId), x = c[1], y = c[2], what = name }
            end
        end
    end
    return points
end

local function TrackNode(name)
    local points = Spots(name, {})
    if #points == 0 then
        ns.Print("No known places for " .. name .. ".")
    else
        ns.Route.Track(name, points)
        ns.Print("Arrow set to the nearest " .. name .. ". Right-click the arrow to stop.")
    end
end

-- A loop around this zone for one node, or for all that suit your skill.
function Crafts.GatherRoute(key, only)
    if not nodeIds then
        ScanNodes()
        ns.Print("Still looking up nodes. Try again in a moment.")
        return
    end
    local info = Crafts.Skills()[key]
    local skill = info and info.skill or 1
    local points = {}
    if only then
        Spots(only, points)
    else
        -- first the ones that can still raise your skill, else anything you can gather
        for _, window in ipairs({ 100, 1000 }) do
            for _, node in ipairs(NODES[key]) do
                if node[2] <= skill and skill < node[2] + window then Spots(node[1], points) end
            end
            if #points > 0 then break end
        end
    end
    local stops = ns.Route.Gather(only or (key .. " route"), points)
    if stops > 0 then
        ns.Print(("Gathering route: %d stops. Right-click the arrow for the next one."):format(stops))
    else
        ns.Print("No known " .. (only or "nodes you can gather") .. " in this zone.")
    end
    Crafts.Render()
end

---------------------------------------------------------------------------
-- Cloth: which zones have the most enemies that drop it
---------------------------------------------------------------------------
-- name, item id, enemy levels that are worth farming for it
local CLOTH = { { "Linen Cloth", 2589, 5, 20 }, { "Wool Cloth", 2592, 14, 32 }, { "Silk Cloth", 4306, 26, 44 },
    { "Mageweave Cloth", 4338, 38, 52 }, { "Runecloth", 14047, 50, 63 }, { "Felcloth", 14256, 47, 63 } }
local cloth                  -- the cloth being looked at

-- { name, count, low, high, spots }, most enemies first (worked out in ClothData.lua)
function Crafts.ClothZones(entry)
    local list = {}
    for _, z in ipairs((ns.ClothData or {})[entry[2]] or {}) do
        list[#list + 1] = { name = C_Map.GetAreaInfo(z.area) or ("Area " .. z.area), count = z.count,
            low = z.low, high = z.high,
            spots = z.x and { { map = Data.UiMap(z.area), x = z.x, y = z.y } } or {} }
    end
    return list
end

local function ClothView()
    if not cloth then
        window:Line("|cffaaaaaaWhich cloth are you after?|r")
        for _, entry in ipairs(CLOTH) do
            window:Line(("%s  |cff999999enemies level %d-%d|r"):format(entry[1], entry[3], entry[4]), 0, function()
                cloth = entry
                Crafts.Render()
            end)
        end
        return
    end
    window:Line("|cff88ccff< Other cloth|r", 0, function() cloth = nil Crafts.Render() end)
    local zones = Crafts.ClothZones(cloth)
    if #zones == 0 then window:Line("No known places yet.") return end
    window:Line("|cffffd100" .. cloth[1] .. "|r: zones with the most enemies that drop it. Click one for an arrow.")
    local level = UnitLevel("player")
    for i = 1, math.min(#zones, 8) do
        local z = zones[i]
        local colour = z.low > level + 4 and "ffff6060" or "ffffffff"   -- red: too tough for now
        local where = #z.spots == 0 and "  |cff999999(dungeon)|r" or ""
        window:Line(("|c%s%d. %s|r  levels %d-%d%s"):format(colour, i, z.name, z.low, z.high, where), 0, function()
            if #z.spots == 0 then
                ns.Print(z.name .. " is a dungeon, so there's no arrow inside it.")
            else
                ns.Route.Track(cloth[1], z.spots)
                ns.Print("Arrow set for " .. cloth[1] .. " in " .. z.name .. ". Right-click it to stop.")
            end
        end)
    end
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
local COLOUR = { [3] = "ffff8040", [2] = "ffffff00", [1] = "ff40c040", [0] = "ff808080" }

local function Back()
    window:Line("|cff88ccff< All professions|r", 0, function() view, picked = nil, nil Crafts.Render() end)
end

local function Overview(skills)
    if select(2, UnitClass("player")) == "HUNTER" then
        window:Line("|cffffd100> Pet skills: what to tame|r", 0, function() ns.Pets.Toggle() end)
    end
    window:Line(Icon("Tailoring", 26) .. "  |cffffd100Cloth finder|r", 0, function()
        view, picked, cloth = "Cloth", nil, nil
        Crafts.Render()
    end)
    window:Line("|cffaaaaaaClick a profession. Open its profession window to see recipes.|r")
    for _, key in ipairs(ORDER) do
        local info = skills[key]
        local text = Icon(key, 26) .. "  " .. Label(key)
        if info then
            text = text .. ("  |cffffd100%d/%d|r"):format(info.skill, info.max)
            if NeedsTraining(info) then text = text .. "  |cffff6060Train!|r" end
        else
            text = "|cff777777" .. text .. "|r"
        end
        window:Line(text, 0, function() view, picked = key, nil Crafts.Render() end)
    end
end

local function RecipeView(key)
    local recipes, open = Crafts.Recipes()
    if not recipes or (open and open ~= key) then
        window:Line("Open your " .. Label(key) .. " window and your recipes will show here.")
        return
    end
    window:Line("|cffaaaaaaTop of the list is your best next craft. Click for the shopping list.|r")
    local shown = 0
    for _, r in ipairs(recipes) do
        if r.chance > 0 and shown < 25 then
            shown = shown + 1
            local status = r.missing == 0 and "|cff55ff55ready|r" or ("|cffaaaaaaneed " .. r.missing .. "|r")
            window:Line(("|c%s%s|r  %s"):format(COLOUR[r.chance], r.name, status), 0, function()
                picked = picked ~= r.name and r.name or nil
                Crafts.Render()
            end)
            if picked == r.name then
                for _, reagent in ipairs(r.reagents) do
                    window:Line(("%s  %d/%d"):format(ItemName(reagent.item), reagent.have, reagent.need), 14)
                end
            end
        end
    end
    if shown == 0 then window:Line("All your recipes are grey. Visit your trainer or find new recipes.") end
end

local function NodeView(key, info)
    ScanNodes()
    local skill = info and info.skill or 1
    window:Line("|cffffd100> Start a gathering route in this zone|r", 0, function() Crafts.GatherRoute(key) end)
    if ns.Route.Tracking() then
        window:Line("|cffff6060> Stop gathering|r", 0, function() ns.Route.StopTracking() Crafts.Render() end)
    end
    window:Line("|cffaaaaaaClick: nearest spot. Right-click: route for just that one.|r")
    if scanning then window:Line("Looking up nodes...") return end
    if not nodeIds then window:Line("Install QuestieDB to see where these are.") end
    for _, node in ipairs(NODES[key]) do
        local name, need = node[1], node[2]
        local colour = skill < need and "ff777777" or (skill < need + 25 and COLOUR[3])
            or (skill < need + 50 and COLOUR[2]) or (skill < need + 100 and COLOUR[1]) or COLOUR[0]
        window:Line(("|c%s%s|r  |cff999999skill %d|r"):format(colour, name, need), 0, function(_, button)
            if button == "RightButton" then Crafts.GatherRoute(key, name) else TrackNode(name) end
        end)
    end
end

local function SkinView(info)
    local skill = info and info.skill or 1
    local level
    if skill < 100 then level = math.floor(skill / 10) + 10 else level = math.floor(skill / 5) end
    window:Line(("At skill %d you can skin beasts up to level %d."):format(skill, level))
    window:Line(("Best for skill points: beasts around level %d-%d."):format(math.max(level - 4, 1), level))
end

function Crafts.Render()
    if not (window and window:IsShown()) then return end
    window:Clear()
    local skills = Crafts.Skills()
    if not view then Overview(skills) return end
    Back()
    if view == "Cloth" then ClothView() return end
    local info = skills[view]
    window:Line(Icon(view, 32) .. "  " .. Label(view)
        .. (info and ("  |cffffd100%d/%d|r"):format(info.skill, info.max) or "  |cff999999not learned|r"))
    if info and NeedsTraining(info) then
        window:Line("|cffff6060Close to your limit: visit your trainer.|r")
    end
    if NODES[view] then
        NodeView(view, info)
    elseif view == "Skinning" then
        SkinView(info)
    elseif view == "Fishing" then
        window:Line("Keep casting in any water you can fish. Lures help where fish get away.")
    end
    if view ~= "Herbalism" and view ~= "Skinning" and view ~= "Fishing" then
        RecipeView(view)          -- includes Mining, for smelting
    end
end

local function Show()
    if not window then
        window = ns.UI.MakeWindow("Crafts", "Trail Crafts", 340, 420, 180)
    end
    window:SetFrameStrata("DIALOG")
    window:Show()
    Crafts.Render()
end

function Crafts.Cloth()
    view, picked, cloth = "Cloth", nil, nil
    Show()
end

function Crafts.Toggle()
    if window and window:IsShown() then window:Hide() else Show() end
end

-- A profession window was opened: jump to it.
function Crafts.Opened()
    local _, key = Crafts.Recipes()
    if not key then return end
    view = key
    if RetroTrailsDB.craftsAuto ~= false then Show() end
end

-- Recipes or skills changed.
function Crafts.Changed()
    for key, info in pairs(Crafts.Skills()) do
        if NeedsTraining(info) and reminded[key] ~= info.max then
            reminded[key] = info.max
            ns.Print(("%s is %d/%d: visit your trainer."):format(Label(key), info.skill, info.max))
        end
    end
    Crafts.Render()
end
