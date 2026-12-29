-- Dungeon Book: where each dungeon is, who the bosses are and what they drop.
local _, ns = ...

local Dungeons = {}
ns.Dungeons = Dungeons

local Data = ns.Data
local WEAPON, ARMOR = 2, 4     -- item classes

local window, chosen, openBoss
local bosses, scanning, progress   -- dungeon area id -> { {id, name, level, items} }

local function List()
    local lib = Data.Library()
    if not lib then return nil end
    local ok, support = pcall(function() return lib.Support.Get("ZoneDB").private end)
    if not ok or not support or not support.dungeons then return nil end
    local list = {}
    for areaId, entry in pairs(support.dungeons) do
        local areas = { [areaId] = true }
        for _, alt in ipairs(entry[2] or {}) do areas[alt] = true end
        list[#list + 1] = { area = areaId, name = entry[1], areas = areas, doors = entry[4] }
    end
    table.sort(list, function(a, b) return a.name < b.name end)
    return list
end

-- A boss here: it has at least two pieces of gear nobody else drops (ordinary enemies
-- sometimes have one), and there are only one or two of it.
local function Sort(lib, drops, list)
    local found = {}
    for npc, items in pairs(drops) do
        local spawns = lib.Npc.spawns(npc) or {}
        for _, dungeon in ipairs(list) do
            local count = 0
            for areaId, coords in pairs(spawns) do
                if dungeon.areas[areaId] then count = count + #coords end
            end
            if count >= 1 and count <= 2 and #items >= 2 then
                found[dungeon.area] = found[dungeon.area] or {}
                table.sort(items)
                table.insert(found[dungeon.area], { id = npc, name = lib.Npc.name(npc) or ("Enemy " .. npc),
                    level = lib.Npc.maxLevel(npc) or 0, items = items })
                break
            end
        end
    end
    for _, group in pairs(found) do
        table.sort(group, function(a, b)
            if a.level ~= b.level then return a.level < b.level end
            return a.name < b.name
        end)
    end
    return found
end

local function Scan()
    local lib = Data.Library()
    if bosses or scanning or not (lib and lib.Item.GetAllIds) then return end
    local list = List()
    if not list then return end
    local ids, drops, i = {}, {}, 0
    for _, id in pairs(lib.Item.GetAllIds() or {}) do ids[#ids + 1] = id end
    scanning, progress = true, 0
    local function step()
        for _ = 1, 400 do
            i = i + 1
            local id = ids[i]
            if not id then
                bosses, scanning = Sort(lib, drops, list), false
                Dungeons.Render()
                return
            end
            local class = lib.Item.class(id)
            if class == WEAPON or class == ARMOR then
                local from = lib.Item.npcDrops(id)
                if from and #from == 1 then
                    drops[from[1]] = drops[from[1]] or {}
                    table.insert(drops[from[1]], id)
                end
            end
        end
        progress = math.floor(i / math.max(#ids, 1) * 100)
        C_Timer.After(0, step)
        Dungeons.Render()
    end
    step()
end

function Dungeons.Bosses(areaId) return bosses and bosses[areaId] or {} end

---------------------------------------------------------------------------
-- The quest checklist
---------------------------------------------------------------------------
local quests, reading        -- dungeon area id -> quest ids

local function ReadQuests()
    local lib = Data.Library()
    if quests or reading or not (lib and lib.Quest.GetAllIds) then return end
    local list = List()
    if not list then return end
    local home, found = {}, {}
    for _, dungeon in ipairs(list) do
        for area in pairs(dungeon.areas) do home[area] = dungeon.area end
    end
    local ids, i = {}, 0
    for _, id in pairs(lib.Quest.GetAllIds() or {}) do ids[#ids + 1] = id end
    reading = true
    local function step()
        for _ = 1, 600 do
            i = i + 1
            local id = ids[i]
            if not id then
                for _, group in pairs(found) do table.sort(group) end
                quests, reading = found, false
                Dungeons.Render()
                return
            end
            local dungeon = home[lib.Quest.zoneOrSort(id) or 0]
            if dungeon then
                found[dungeon] = found[dungeon] or {}
                table.insert(found[dungeon], id)
            end
        end
        C_Timer.After(0, step)
    end
    step()
end

-- The quests you can do in a dungeon, sorted into what you still need, have and finished.
function Dungeons.Quests(areaId)
    local need, have, done = {}, {}, {}
    for _, id in ipairs(quests and quests[areaId] or {}) do
        local state = Data.State(id)
        if state == "done" then
            if Data.Usable(id) then done[#done + 1] = id end
        elseif state == "log" then
            have[#have + 1] = id
        elseif Data.Usable(id) and not Data.ObsoleteReason(id) then
            need[#need + 1] = id
        end
    end
    return need, have, done
end

local WORDS = { done = "|cff40ff40done|r", log = "|cffffd100has it|r", todo = "|cffff8060needs it|r" }

local function GroupLines(id)
    for _, m in ipairs(ns.Comms.Group(id)) do
        if m.hasAddon then
            local state = (m.log and m.log[id] and "log") or m.state
            if not state then ns.Comms.Ask(id) end
            window:Line(m.name .. ": " .. (WORDS[state] or "checking..."), 28)
        end
    end
end

local function QuestLines(id, state)
    local lib = Data.Library()
    local level = lib.Quest.requiredLevel and lib.Quest.requiredLevel(id) or 0
    local mark = state == "done" and "|cff40ff40Done|r" or state == "log" and "|cffffd100In log|r"
        or "|cffff8060Missing|r"
    window:Line(("%s  %s%s"):format(mark, Data.Title(id), level > 0 and ("  |cff999999level " .. level .. "|r") or ""), 0,
        function() ns.UI.ShowSteps(id) end)
    if state == "todo" then
        local spot = Data.Giver(id)
        if spot and spot.x and spot.x >= 0 then
            window:Line("|cff88ccff> Get it from " .. spot.name .. (spot.zone and (", " .. spot.zone) or "") .. "|r", 14,
                function() ns.UI.ShowOnMap(spot) end)
        elseif spot then
            window:Line("|cffaaaaaaFrom " .. spot.name .. " (no map spot, often inside the dungeon)|r", 14)
        end
        if #Data.Chain(id) > 1 then
            window:Line("|cffaaaaaaHas earlier quests first: click the name to see them.|r", 14)
        end
    end
    if state ~= "done" then GroupLines(id) end
end

local function QuestSection(areaId)
    if not quests then window:Line("Looking up quests...") return end
    local need, have, done = Dungeons.Quests(areaId)
    if #need + #have + #done == 0 then window:Line("No quests are known for this dungeon.") return end
    window:Line(("|cffffd100Quests|r  missing %d, in log %d, done %d"):format(#need, #have, #done))
    for _, id in ipairs(need) do QuestLines(id, "todo") end
    for _, id in ipairs(have) do QuestLines(id, "log") end
    for _, id in ipairs(done) do QuestLines(id, "done") end
    local without = {}
    for _, m in ipairs(ns.Comms.Group(0)) do
        if not m.hasAddon then without[#without + 1] = m.name end
    end
    if #without > 0 then
        window:Line("|cff888888Can't check (no addon): " .. table.concat(without, ", ") .. "|r")
    end
end

local function ItemText(id)
    local lib = Data.Library()
    local name = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or lib.Item.name(id) or ("item " .. id)
    local quality = C_Item and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(id)
    local colour = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    local level = lib.Item.requiredLevel(id)
    return (colour and colour.hex or "|cffffffff") .. name .. "|r"
        .. ((level and level > 0) and ("  |cff999999level " .. level .. "|r") or "")
end

local function Door(dungeon)
    local spots = {}
    for _, door in ipairs(dungeon.doors or {}) do
        spots[#spots + 1] = { map = Data.UiMap(door[1]), x = door[2], y = door[3] }
    end
    if #spots == 0 then
        ns.Print("No entrance known for " .. dungeon.name .. ".")
    else
        ns.Route.Track(dungeon.name .. " entrance", spots)
        ns.Print("Arrow set to the " .. dungeon.name .. " entrance. Right-click it to stop.")
    end
end

function Dungeons.Render()
    if not (window and window:IsShown()) then return end
    window:Clear()
    local list = List()
    if not list then window:Line("The Dungeon Book needs QuestieDB.") return end
    if not chosen then
        window:Line("|cffaaaaaaPick a dungeon.|r")
        for _, dungeon in ipairs(list) do
            window:Line(dungeon.name, 0, function()
                chosen, openBoss = dungeon, nil
                Scan()
                ReadQuests()
                Dungeons.Render()
            end)
        end
        return
    end
    window:Line("|cff88ccff< All dungeons|r", 0, function() chosen = nil Dungeons.Render() end)
    window:Line("|cffffd100" .. chosen.name .. "|r")
    window:Line("> Arrow to the entrance", 0, function() Door(chosen) end)
    QuestSection(chosen.area)
    window:Line("|cffffd100Bosses and loot|r")
    if scanning then window:Line("Reading the loot lists... " .. progress .. "%") return end
    local group = Dungeons.Bosses(chosen.area)
    if #group == 0 then window:Line("No boss loot is known for this dungeon yet.") return end
    window:Line("|cffaaaaaaClick a boss for its loot. Hover over an item to see its stats.|r")
    for _, boss in ipairs(group) do
        window:Line(("%s  |cff999999level %d, %d items|r"):format(boss.name, boss.level, #boss.items), 0, function()
            openBoss = openBoss ~= boss.id and boss.id or nil
            Dungeons.Render()
        end)
        if openBoss == boss.id then
            for _, item in ipairs(boss.items) do
                window:Line(ItemText(item), 14, nil, function(row)
                    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
                    if GameTooltip.SetItemByID then GameTooltip:SetItemByID(item)
                    else GameTooltip:SetHyperlink("item:" .. item) end
                    GameTooltip:Show()
                end)
            end
        end
    end
end

function Dungeons.Toggle()
    if window and window:IsShown() then window:Hide() return end
    if not window then window = ns.UI.MakeWindow("Dungeons", "Dungeon Book", 340, 440, -200) end
    window:SetFrameStrata("DIALOG")
    window:Show()
    Dungeons.Render()
end
