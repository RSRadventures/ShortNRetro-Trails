-- Quest markers on the world map:
--   * the path to the quest you are looking at, numbered in order
--   * optionally, every quest you can pick up in the zone on screen
local _, ns = ...

local QuestMap = {}
ns.QuestMap = QuestMap

local Data = ns.Data
local NEW = "Interface\\GossipFrame\\AvailableQuestIcon"
local TURNIN = "Interface\\GossipFrame\\ActiveQuestIcon"
local AGAIN = "Interface\\GossipFrame\\DailyQuestIcon"   -- blue: repeatable
local BATCH, MAX_MARKERS = 150, 80

local path, pathFor                    -- cached markers for the chosen quest
local starts, indexing                 -- map -> { { id, x, y } }
local available = {}                   -- map -> cached markers
local markers = {}

-- Forget cached answers after quests or levels change.
function QuestMap.Invalidate()
    path, pathFor, available = nil, nil, {}
end

local function Add(list, seen, x, y, icon, number, line)
    local key = math.floor(x) .. ":" .. math.floor(y) .. icon
    local m = seen[key]
    if not m then
        m = { x = x, y = y, icon = icon, numbers = {}, lines = {} }
        seen[key] = m
        list[#list + 1] = m
    end
    if number then m.numbers[#m.numbers + 1] = number end
    m.lines[#m.lines + 1] = line
end

---------------------------------------------------------------------------
-- The path to one quest
---------------------------------------------------------------------------
local function Path(target)
    if pathFor == target then return path end
    path, pathFor = {}, target
    local seen = {}
    for number, step in ipairs((Data.Chain(target))) do
        local state = Data.State(step.id)
        if state ~= "done" then
            local spot
            if state == "log" then spot = Data.TurnIn(step.id) else spot = Data.Giver(step.id) end
            if spot and spot.map and spot.x and spot.y then
                local verb = state == "log" and "turn in to " or "starts at "
                seen[spot.map] = seen[spot.map] or {}   -- same numbers on two maps are two places
                local count = #path
                Add(path, seen[spot.map], spot.x, spot.y, state == "log" and TURNIN or NEW, number,
                    ("%d. %s #%d - %s%s"):format(number, Data.Name(step.id), step.id, verb, spot.name))
                if #path > count then path[#path].map = spot.map end
            end
        end
    end
    return path
end

---------------------------------------------------------------------------
-- Where to go for the quests in your log
---------------------------------------------------------------------------
local DOT = "Interface\\COMMON\\Indicator-Yellow"
local CELL, PER_QUEST = 4, 12        -- one dot per patch of map, a dozen per quest

function QuestMap.Objectives(mapID)
    local list, seen, number = {}, {}, 0
    for i = 1, C_QuestLog.GetNumQuestLogEntries() do
        local info = C_QuestLog.GetInfo(i)
        if info and not info.isHeader and not info.isHidden and info.questID and info.questID > 0 then
            number = number + 1
            local points, stage = ns.Route.QuestSpots(info.questID)
            local done = stage == "Turn in"
            local cells, used = {}, 0
            for _, p in ipairs(points or {}) do
                if p.map == mapID then
                    local cell = math.floor(p.x / CELL) .. ":" .. math.floor(p.y / CELL)
                    if not cells[cell] and used < PER_QUEST then
                        cells[cell], used = true, used + 1
                        Add(list, seen, p.x, p.y, done and TURNIN or DOT, number,
                            ("%d. %s - %s%s"):format(number, info.title or Data.Name(info.questID),
                                done and "turn in to " or "", p.what or "here"))
                    end
                end
            end
        end
    end
    return list
end

function QuestMap.ToggleObjectives()
    RetroTrailsDB.showObjectives = RetroTrailsDB.showObjectives == false
    ns.Print("Where to do your quests, on the map: " .. (RetroTrailsDB.showObjectives and "on" or "off"))
    ns.Map.Update()
end

---------------------------------------------------------------------------
-- Everything you can pick up here
---------------------------------------------------------------------------
-- Built once, in small slices, the first time the option is used.
local function BuildIndex()
    if starts or indexing then return end
    local lib = Data.Library()
    if not lib then return end
    indexing = true
    local index, all, i = {}, lib.Quest.GetAllIds(), 1

    local function place(id, entity, giver)
        local spawns = entity.spawns(giver)
        local name = entity.name(giver)
        for areaId, coords in pairs(spawns or {}) do
            local map, c = Data.UiMap(areaId), coords[1]
            if map and c and c[1] >= 0 then
                index[map] = index[map] or {}
                table.insert(index[map], { id = id, x = c[1], y = c[2], giver = name })
            end
        end
    end

    local function one(id)
        -- Skip quests that are not for this character, or that need a profession.
        if lib.Quest.requiredSkill(id) or not Data.Usable(id) then return end
        local by = lib.Quest.startedBy(id)
        if not by then return end
        for _, npc in ipairs(by[1] or {}) do place(id, lib.Npc, npc) end
        for _, object in ipairs(by[2] or {}) do place(id, lib.Object, object) end
    end

    local function step()
        for _ = 1, BATCH do
            local id = all[i]
            if not id then break end
            pcall(one, id)
            i = i + 1
        end
        if all[i] then
            C_Timer.After(0.01, step)
        else
            starts, indexing, available = index, false, {}
            ns.Map.Update()
        end
    end
    step()
end

local function CanPickUp(id)
    if Data.State(id) ~= "todo" or Data.ObsoleteReason(id) then return false end
    local lib = Data.Library()
    if (lib.Quest.requiredLevel(id) or 0) > UnitLevel("player") then return false end
    for _, other in ipairs(lib.Quest.exclusiveTo(id) or {}) do
        if Data.State(other) ~= "todo" then return false end
    end
    for _, slot in ipairs((Data.Prerequisites(id))) do
        local met = false
        for _, pre in ipairs(slot) do
            if Data.IsDone(pre) then met = true end
        end
        -- A parent quest only has to be in your log.
        if not met and not (#slot == 1 and lib.Quest.parentQuest(id) == slot[1] and Data.InLog(slot[1])) then
            return false
        end
    end
    return true
end

local function Available(map)
    if not starts then BuildIndex() end
    if not starts then return {} end
    if available[map] then return available[map] end
    local list, seen = {}, {}
    for _, entry in ipairs(starts[map] or {}) do
        if #list >= MAX_MARKERS then break end
        if CanPickUp(entry.id) then
            Add(list, seen, entry.x, entry.y, Data.Repeatable(entry.id) and AGAIN or NEW, nil,
                ("%s #%d - %s"):format(Data.Title(entry.id), entry.id, entry.giver or "?"))
        end
    end
    available[map] = list
    return list
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------
local function Marker(i, canvas)
    if markers[i] then return markers[i] end
    local m = CreateFrame("Button", nil, canvas)
    m:SetSize(20, 20)
    m:SetFrameStrata("HIGH")
    m.icon = m:CreateTexture(nil, "ARTWORK")
    m.icon:SetAllPoints()
    m.number = m:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    m.number:SetPoint("TOP", m, "BOTTOM", 0, 4)
    m:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        for _, line in ipairs(self.data.lines) do GameTooltip:AddLine(line, 1, 1, 1) end
        GameTooltip:Show()
    end)
    m:SetScript("OnLeave", function() GameTooltip:Hide() end)
    markers[i] = m
    return m
end

-- Called by Map.lua while the world map is open.
-- One big marker for the place you asked to see.
local spot, beacon

function QuestMap.Spotlight(where) spot = where end

local function DrawSpotlight(canvas, mapID, scale)
    if not (spot and spot.map == mapID) then
        if beacon then beacon:Hide() end
        return
    end
    if not beacon then
        beacon = CreateFrame("Button", nil, canvas)
        beacon:SetSize(40, 40)
        beacon:SetFrameStrata("TOOLTIP")
        beacon.icon = beacon:CreateTexture(nil, "OVERLAY")
        beacon.icon:SetAllPoints()
        beacon.icon:SetTexture("Interface\\GossipFrame\\AvailableQuestIcon")
        beacon.name = beacon:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        beacon.name:SetPoint("TOP", beacon, "BOTTOM", 0, -2)
        beacon:RegisterForClicks("RightButtonUp")
        beacon:SetScript("OnClick", function(self) spot = nil self:Hide() end)
        beacon:SetScript("OnUpdate", function(self)
            self.icon:SetAlpha(0.65 + 0.35 * math.abs(math.sin(GetTime() * 3)))
        end)
    end
    beacon.name:SetText(spot.name)
    beacon:SetScale(scale)
    beacon:ClearAllPoints()
    beacon:SetPoint("CENTER", canvas, "TOPLEFT", spot.x / 100 * canvas:GetWidth() / scale,
        -spot.y / 100 * canvas:GetHeight() / scale)
    beacon:Show()
end

function QuestMap.Draw(canvas, mapID, scale)
    DrawSpotlight(canvas, mapID, scale)
    local width, height, used = canvas:GetWidth(), canvas:GetHeight(), 0
    local function show(data)
        used = used + 1
        local m = Marker(used, canvas)
        m.data = data
        m.icon:SetTexture(data.icon)
        m.number:SetText(table.concat(data.numbers, ","))
        m:SetScale(scale)
        m:ClearAllPoints()
        m:SetPoint("CENTER", canvas, "TOPLEFT", data.x / 100 * width / scale, -data.y / 100 * height / scale)
        m:Show()
    end
    if RetroTrailsDB.showObjectives ~= false then
        for _, data in ipairs(QuestMap.Objectives(mapID)) do show(data) end
    end
    if RetroTrailsDB.showStarts then
        for _, data in ipairs(Available(mapID)) do show(data) end
    end
    local target = ns.UI.target
    if target and not QuestMap.hidden then
        for _, data in ipairs(Path(target)) do
            if data.map == mapID then show(data) end
        end
    end
    for i = used + 1, #markers do markers[i]:Hide() end
end

function QuestMap.ToggleStarts()
    RetroTrailsDB.showStarts = not RetroTrailsDB.showStarts
    ns.Print("Quest starts on the map: " .. (RetroTrailsDB.showStarts and "on" or "off"))
    if RetroTrailsDB.showStarts and not Data.Library() then ns.Print("This needs the QuestieDB addon.") end
    ns.Map.Update()
end

function QuestMap.ClearPath()
    QuestMap.hidden = true
    ns.Map.Update()
end
