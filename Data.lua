-- Quest data: Questie first, Grail fills the gaps. Also builds the step-by-step chain.
local _, ns = ...

local Data = {}
ns.Data = Data

local MAX_STEPS = 80

---------------------------------------------------------------------------
-- Providers
---------------------------------------------------------------------------
local function QuestieModule(name)
    local api = Questie and Questie.API
    if not (api and api.isReady and QuestieLoader) then return nil end
    return QuestieLoader:ImportModule(name)
end

-- Every call into another addon is protected so their changes cannot break ours.
local function safe(fn, ...)
    if not fn then return nil end
    local ok, result = pcall(fn, ...)
    if ok then return result end
    return nil
end

-- The standalone QuestieDB addon, which works without Questie.
local library, adapter
local function Standalone()
    if adapter then return adapter end
    if not GetLibQuestieDB then return nil end
    local ok, lib = pcall(GetLibQuestieDB, 6, "RetroTrails")
    if not ok or not lib then return nil end
    library = lib
    local function reader(kind)
        return function(id, key) return lib[kind][key](id) end
    end
    adapter = {
        QueryQuestSingle = reader("Quest"), QueryNPCSingle = reader("Npc"),
        QueryObjectSingle = reader("Object"), QueryItemSingle = reader("Item"),
    }
    return adapter
end

local function DB()
    return Standalone() or QuestieModule("QuestieDB")
end

-- Zone number -> world map number, needed for TomTom arrows.
local areaMaps
local function UiMap(areaId)
    local zones = QuestieModule("ZoneDB")
    if zones then
        local ok, map = pcall(zones.GetUiMapIdByAreaId, zones, areaId)
        if ok then return map end
    end
    if areaMaps == nil and Standalone() then
        local ok, result = pcall(function()
            return loadstring(library.Support.Get("ZoneDB").private.areaIdToUiMapId)()
        end)
        areaMaps = ok and result or false
    end
    return areaMaps and areaMaps[areaId] or nil
end

function Data.Library()
    Standalone()
    return library
end
Data.UiMap = UiMap

function Data.Source()
    if Standalone() then return "QuestieDB" end
    if QuestieModule("QuestieDB") then return "Questie" end
    if _G.Grail then return "Grail" end
    return nil
end

local function QQ(id, key)
    local db = DB()
    return db and safe(db.QueryQuestSingle, id, key)
end

local function grail(method, ...)
    local g = _G.Grail
    if not (g and g[method]) then return nil end
    return safe(g[method], g, ...)
end

function Data.HasProvider()
    return Data.Source() ~= nil
end

---------------------------------------------------------------------------
-- Basic facts
---------------------------------------------------------------------------
function Data.IsDone(id)
    return C_QuestLog.IsQuestFlaggedCompleted(id) and true or false
end

function Data.InLog(id)
    local index = C_QuestLog.GetLogIndexForQuestID(id)
    return index ~= nil and index > 0
end

function Data.State(id)
    if Data.IsDone(id) then return "done" end
    if Data.InLog(id) then return "log" end
    return "todo"
end

function Data.Name(id)
    local name = QQ(id, "name") or grail("QuestName", id) or C_QuestLog.GetTitleForQuestID(id)
    return name or ("Quest " .. id)
end

---------------------------------------------------------------------------
-- Repeatable quests never stay "completed", so they are shown in blue instead
---------------------------------------------------------------------------
function Data.Repeatable(id)
    local special, flags = QQ(id, "specialFlags") or 0, QQ(id, "questFlags") or 0
    if special % 2 == 1 then return true end                     -- repeatable
    if flags % 8192 >= 4096 or flags % 65536 >= 32768 then return true end   -- daily, weekly
    return safe(C_QuestLog.IsRepeatableQuest, id) == true
end

-- The quest's name, coloured blue and labelled when it can be done again.
function Data.Title(id, name, colour)
    name = name or Data.Name(id)
    if not Data.Repeatable(id) then return name end
    return (colour or "|cff4db8ff") .. name .. " (repeatable)|r"
end

---------------------------------------------------------------------------
-- Quest type (drives the tracker icon)
---------------------------------------------------------------------------
local CLASS_SORTS = { [-61] = "WARLOCK", [-81] = "WARRIOR", [-82] = "SHAMAN", [-141] = "PALADIN",
    [-161] = "MAGE", [-162] = "ROGUE", [-261] = "HUNTER", [-262] = "PRIEST", [-263] = "DRUID" }
local PROFESSION_SORTS = { [-24] = true, [-101] = true, [-121] = true, [-181] = true, [-182] = true,
    [-201] = true, [-264] = true, [-304] = true, [-324] = true }

local function TagID(id)
    local db = QuestieModule("QuestieDB")   -- Questie corrects some tags
    if db and db.GetQuestTagInfo then
        local ok, tag = pcall(db.GetQuestTagInfo, id)
        if ok and tag then return tag end
    end
    local info = C_QuestLog.GetQuestTagInfo and C_QuestLog.GetQuestTagInfo(id)
    return info and info.tagID
end

local function SingleClass(mask)
    if not mask or mask <= 0 then return false end
    local bits = 0
    while mask > 0 do
        bits = bits + mask % 2
        mask = math.floor(mask / 2)
    end
    return bits == 1
end

-- returns type key, and the class token for class quests
function Data.Type(id)
    local tag = TagID(id)
    if tag == 62 or tag == 88 or tag == 89 then return "raid" end
    if tag == 81 or tag == 85 then return "dungeon" end

    local sort = QQ(id, "zoneOrSort")
    if CLASS_SORTS[sort] or tag == 21 or SingleClass(QQ(id, "requiredClasses")) then
        local _, playerClass = UnitClass("player")
        return "class", CLASS_SORTS[sort] or playerClass
    end
    if QQ(id, "requiredSkill") or PROFESSION_SORTS[sort] then return "profession" end
    if tag == 41 then return "pvp" end
    if tag == 1 then return "elite" end
    return "normal"
end

---------------------------------------------------------------------------
-- Prerequisites
-- Result: list of "slots". Every slot is required; a slot with several ids
-- means any ONE of them is enough.
---------------------------------------------------------------------------
local function Usable(id)
    local player = QuestieModule("QuestiePlayer")
    if not player then
        if not Standalone() then return true end
        local function has(mask, flag)
            return not mask or mask == 0 or not flag or mask % (2 * flag) >= flag
        end
        local _, _, raceID = UnitRace("player")
        local _, _, classID = UnitClass("player")
        return has(QQ(id, "requiredRaces"), library.Enum.raceMaskById[raceID])
            and has(QQ(id, "requiredClasses"), classID and 2 ^ (classID - 1))
    end
    local okRace, race = pcall(player.HasRequiredRace, QQ(id, "requiredRaces"))
    local okClass, class = pcall(player.HasRequiredClass, QQ(id, "requiredClasses"))
    return (not okRace or race) and (not okClass or class) and true or false
end

local function QuestiePrereqs(id)
    local slots = {}
    local group = QQ(id, "preQuestGroup")
    if group then
        for _, pre in ipairs(group) do
            slots[#slots + 1] = { math.abs(pre) }
        end
    end
    local single = QQ(id, "preQuestSingle")
    if single and #single > 0 then
        local slot = {}
        for _, pre in ipairs(single) do slot[#slot + 1] = pre end
        slots[#slots + 1] = slot
    end
    local parent = QQ(id, "parentQuest")
    if parent and parent > 0 then slots[#slots + 1] = { parent } end
    return slots
end

-- Grail codes that refer to another quest. Anything else is a non-quest requirement.
local QUEST_CODES = { [""] = true, A = true, B = true, C = true, D = true, E = true, H = true }

local function ParseGrailCode(code)
    if type(code) == "number" then return code end
    local letter, number = tostring(code):match("^(%a?)(%d+)$")
    if letter and QUEST_CODES[letter] then return tonumber(number) end
    return nil
end

-- Grail: outer list = OR, each entry = AND, a table inside an AND entry = OR.
local function GrailPrereqs(id)
    local pattern = grail("QuestPrerequisites", id, false)
    local slots, notes = {}, {}
    if type(pattern) ~= "table" or #pattern == 0 then return slots, notes end

    local function add(slot, value)
        local quest = ParseGrailCode(value)
        if quest then
            slot[#slot + 1] = quest
        else
            notes[#notes + 1] = tostring(value)
        end
    end

    -- Several alternative routes, each a single quest: one "any of" slot.
    local allSimple = true
    for _, entry in ipairs(pattern) do
        if type(entry) == "table" then allSimple = false end
    end
    if allSimple then
        local slot = {}
        for _, entry in ipairs(pattern) do add(slot, entry) end
        if #slot > 0 then slots[1] = slot end
        return slots, notes
    end

    -- Alternative routes with several parts: follow the one furthest along.
    local best, bestScore
    for _, entry in ipairs(pattern) do
        local parts = type(entry) == "table" and entry or { entry }
        local score = 0
        for _, part in ipairs(parts) do
            local quest = ParseGrailCode(type(part) == "table" and part[1] or part)
            if quest and Data.IsDone(quest) then score = score + 1 end
        end
        if not bestScore or score > bestScore then best, bestScore = parts, score end
    end
    for _, part in ipairs(best) do
        local slot = {}
        if type(part) == "table" then
            for _, alt in ipairs(part) do add(slot, alt) end
        else
            add(slot, part)
        end
        if #slot > 0 then slots[#slots + 1] = slot end
    end
    if #pattern > 1 then notes[#notes + 1] = "another route also exists" end
    return slots, notes
end

function Data.Prerequisites(id)
    local slots = QuestiePrereqs(id)
    if #slots > 0 then return slots, {} end
    return GrailPrereqs(id)
end

local function Pick(slot)
    for _, id in ipairs(slot) do
        if Data.IsDone(id) then return id end
    end
    for _, id in ipairs(slot) do
        if Data.InLog(id) then return id end
    end
    for _, id in ipairs(slot) do
        if Usable(id) then return id end
    end
    return slot[1]
end

-- What was skipped to get this quest: unfinished prequests and lead-in breadcrumbs.
function Data.Missed(id)
    local missed = {}
    for _, slot in ipairs((Data.Prerequisites(id))) do
        local met = false
        for _, pre in ipairs(slot) do
            if Data.State(pre) ~= "todo" then met = true end
        end
        if not met then missed[#missed + 1] = Pick(slot) end
    end
    local _, leadIns = Data.Breadcrumbs(id)
    local tookOne = false
    for _, lead in ipairs(leadIns) do
        if Data.State(lead) ~= "todo" then tookOne = true end
    end
    local crumbs = {}
    if not tookOne then
        for _, lead in ipairs(leadIns) do
            if Usable(lead) then crumbs[#crumbs + 1] = lead end
        end
    end
    return missed, crumbs
end

Data.Usable = Usable

-- Quests that close for good once you take this one.
function Data.Exclusive(id) return QQ(id, "exclusiveTo") or {} end

-- Ordered steps, earliest prerequisite first, the chosen quest last.
function Data.Chain(target)
    local steps, seen = {}, {}
    local truncated = false

    local function visit(id, alternatives)
        if seen[id] then return end
        if #steps >= MAX_STEPS then truncated = true return end
        seen[id] = true
        local notes = {}
        -- A finished quest needs no further history.
        if not Data.IsDone(id) then
            local slots
            slots, notes = Data.Prerequisites(id)
            for _, slot in ipairs(slots) do
                local choice = Pick(slot)
                local others = {}
                for _, alt in ipairs(slot) do
                    if alt ~= choice and Usable(alt) then others[#others + 1] = alt end
                end
                visit(choice, others)
            end
        end
        steps[#steps + 1] = { id = id, alternatives = alternatives or {}, notes = notes }
    end

    visit(target)
    return steps, truncated
end

---------------------------------------------------------------------------
-- Breadcrumbs
---------------------------------------------------------------------------
local function AddUnique(list, seen, value)
    value = tonumber(value)
    if value and value > 0 and not seen[value] then
        seen[value] = true
        list[#list + 1] = value
    end
end

-- leadsTo: quests this one is a breadcrumb for.  leadIns: breadcrumbs pointing here.
function Data.Breadcrumbs(id)
    local leadsTo, leadIns, a, b = {}, {}, {}, {}
    AddUnique(leadsTo, a, QQ(id, "breadcrumbForQuestId"))
    for _, q in pairs(grail("QuestBreadcrumbsFor", id) or {}) do AddUnique(leadsTo, a, q) end
    for _, q in pairs(QQ(id, "breadcrumbs") or {}) do AddUnique(leadIns, b, q) end
    for _, q in pairs(grail("QuestBreadcrumbs", id) or {}) do AddUnique(leadIns, b, q) end
    return leadsTo, leadIns
end

-- Short warning text, or nil.
function Data.ObsoleteReason(id)
    if grail("IsQuestObsolete", id) then return "removed from the game" end
    if grail("IsQuestPending", id) then return "not in the game yet" end
    if Data.State(id) == "todo" then
        local leadsTo = Data.Breadcrumbs(id)
        for _, follow in ipairs(leadsTo) do
            if Data.State(follow) ~= "todo" then
                return "breadcrumb no longer offered: you already have " .. Data.Name(follow)
            end
        end
    end
    return nil
end

---------------------------------------------------------------------------
-- Where to go
---------------------------------------------------------------------------
local function AreaName(areaId)
    return (areaId and areaId > 0 and C_Map.GetAreaInfo(areaId)) or nil
end

local function Spot(kind, id, label)
    local db = DB()
    if not db then return nil end
    local query = kind == "npc" and db.QueryNPCSingle or db.QueryObjectSingle
    local name = safe(query, id, "name")
    if not name then return nil end
    local spot = { name = name, label = label }
    local spawns = safe(query, id, "spawns")
    if spawns then
        for areaId, coords in pairs(spawns) do
            spot.zone = AreaName(areaId)
            local c = coords[1]
            if c and c[1] and c[1] >= 0 then
                spot.x, spot.y = c[1], c[2]
                spot.map = UiMap(areaId)
                break
            end
        end
    end
    return spot
end

local function GrailSpot(method, id)
    local list = grail(method, id)
    local npc = list and list[1]
    if not npc or not npc.name then return nil end
    local info = npc.mapArea and C_Map.GetMapInfo(npc.mapArea)
    return { name = npc.name, zone = info and info.name, x = npc.x, y = npc.y, map = npc.mapArea,
        label = npc.dropName and ("kill for " .. npc.dropName) or (npc.kill and "kill to start") or nil }
end

function Data.Giver(id)
    local starts = QQ(id, "startedBy")
    if starts then
        local spot
        if starts[1] and starts[1][1] then spot = Spot("npc", starts[1][1]) end
        if not spot and starts[2] and starts[2][1] then spot = Spot("object", starts[2][1], "object") end
        if spot then return spot end
        local db = DB()
        if db and starts[3] and starts[3][1] then
            local item = safe(db.QueryItemSingle, starts[3][1], "name")
            if item then return { name = item, label = "item that starts the quest" } end
        end
    end
    return GrailSpot("QuestLocationsAccept", id)
end

function Data.TurnIn(id)
    local ends = QQ(id, "finishedBy")
    if ends then
        if ends[1] and ends[1][1] then
            local spot = Spot("npc", ends[1][1])
            if spot then return spot end
        end
        if ends[2] and ends[2][1] then
            local spot = Spot("object", ends[2][1], "object")
            if spot then return spot end
        end
    end
    return GrailSpot("QuestLocationsTurnin", id)
end

-- Live objectives for quests in the log, otherwise the description from Questie.
function Data.Objectives(id)
    local lines = {}
    if Data.InLog(id) then
        for _, o in ipairs(C_QuestLog.GetQuestObjectives(id) or {}) do
            if o.text and o.text ~= "" then
                lines[#lines + 1] = { text = o.text, done = o.finished }
            end
        end
    end
    if #lines == 0 then
        for _, text in ipairs(QQ(id, "objectivesText") or {}) do
            lines[#lines + 1] = { text = text, done = false }
        end
    end
    return lines
end
