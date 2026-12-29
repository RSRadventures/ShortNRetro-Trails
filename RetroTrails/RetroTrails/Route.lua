-- Your route: an ordered list of quests, and an arrow that leads through them.
local _, ns = ...

local Route = {}
ns.Route = Route

local Data = ns.Data
local ART = "Interface\\AddOns\\RetroTrails\\Art\\"
local MAX_POINTS = 400        -- spawn points considered for one quest

local arrow, window
local cache = {}              -- quest id -> { key, points }

-- Each character has their own route.
local function Me()
    return (UnitName("player") or "?") .. "-" .. ((GetRealmName and GetRealmName()) or "")
end

local function List()
    RetroTrailsDB.route = nil          -- old versions shared one route between everyone
    RetroTrailsDB.routes = RetroTrailsDB.routes or {}
    local me = Me()
    RetroTrailsDB.routes[me] = RetroTrailsDB.routes[me] or {}
    return RetroTrailsDB.routes[me]
end

local function IndexOf(id)
    for i, other in ipairs(List()) do
        if other == id then return i end
    end
end

---------------------------------------------------------------------------
-- Positions.  World coordinates: x grows to the north, y to the west.
---------------------------------------------------------------------------
local function World(map, x, y)
    local continent, position = C_Map.GetWorldPosFromMapPos(map, CreateVector2D(x, y))
    if not position then return nil end
    local north, west = position:GetXY()
    return continent, north, west
end

local function PlayerWorld()
    local map = C_Map.GetBestMapForUnit("player")
    local position = map and C_Map.GetPlayerMapPosition(map, "player")
    if not position then return nil end
    return World(map, position:GetXY())
end

local function AddPoint(points, map, x, y, what)
    if #points >= MAX_POINTS or not (map and x and y) or x < 0 then return end
    local continent, north, west = World(map, x / 100, y / 100)
    if continent then
        points[#points + 1] = { continent = continent, north = north, west = west, what = what, map = map, x = x, y = y }
    end
end

local function AddSpawns(points, lib, entity, id, what)
    local name = entity.name(id)
    for areaId, coords in pairs(entity.spawns(id) or {}) do
        local map = Data.UiMap(areaId)
        for _, c in ipairs(coords) do AddPoint(points, map, c[1], c[2], what or name) end
    end
end

-- Where the unfinished objectives of a quest in your log can be done.
local function ObjectivePoints(points, id)
    local lib = Data.Library()
    if not lib then return end
    local finished = {}
    for _, o in ipairs(C_QuestLog.GetQuestObjectives(id) or {}) do
        if o.finished and o.text then finished[#finished + 1] = o.text:lower() end
    end
    local function needed(name)
        if not name then return false end
        for _, text in ipairs(finished) do
            if text:find(name:lower(), 1, true) then return false end
        end
        return true
    end

    local objectives = lib.Quest.objectives(id) or {}
    for _, entry in ipairs(objectives[1] or {}) do      -- creatures
        if needed(lib.Npc.name(entry[1])) then AddSpawns(points, lib, lib.Npc, entry[1]) end
    end
    for _, entry in ipairs(objectives[2] or {}) do      -- objects
        if needed(lib.Object.name(entry[1])) then AddSpawns(points, lib, lib.Object, entry[1]) end
    end
    for _, entry in ipairs(objectives[3] or {}) do      -- items: go where they drop
        local item = lib.Item.name(entry[1])
        if needed(item) then
            for _, npc in ipairs(lib.Item.npcDrops(entry[1]) or {}) do
                AddSpawns(points, lib, lib.Npc, npc, item)
            end
            for _, object in ipairs(lib.Item.objectDrops(entry[1]) or {}) do
                AddSpawns(points, lib, lib.Object, object, item)
            end
        end
    end
    local trigger = lib.Quest.triggerEnd(id)            -- "go to this place"
    for areaId, coords in pairs(trigger and trigger[2] or {}) do
        for _, c in ipairs(coords) do AddPoint(points, Data.UiMap(areaId), c[1], c[2], trigger[1]) end
    end
end

-- accept, work on, or turn in?
local function Stage(id)
    if Data.IsDone(id) then return "done" end
    if not Data.InLog(id) then return "Accept" end
    if C_QuestLog.IsComplete(id) then return "Turn in" end
    return "Do"
end

local function Points(id)
    local stage = Stage(id)
    local finishedCount = 0
    if stage == "Do" then
        for _, o in ipairs(C_QuestLog.GetQuestObjectives(id) or {}) do
            if o.finished then finishedCount = finishedCount + 1 end
        end
    end
    local key = stage .. finishedCount
    if cache[id] and cache[id].key == key then return cache[id].points, stage end

    local points = {}
    if stage == "Do" then
        pcall(ObjectivePoints, points, id)
    elseif stage ~= "done" then
        local spot
        if stage == "Accept" then spot = Data.Giver(id) else spot = Data.TurnIn(id) end
        if spot then AddPoint(points, spot.map, spot.x, spot.y, spot.name) end
    end
    cache[id] = { key = key, points = points }
    return points, stage
end

-- The closest of a quest's points to a position.
local function Nearest(points, continent, north, west)
    local best, bestDistance
    for _, p in ipairs(points) do
        if p.continent == continent then
            local distance = math.sqrt((p.north - north) ^ 2 + (p.west - west) ^ 2)
            if not bestDistance or distance < bestDistance then best, bestDistance = p, distance end
        end
    end
    return best, bestDistance
end

---------------------------------------------------------------------------
-- How the arrow looks
---------------------------------------------------------------------------
local SHAPES = { "Arrow", "Dart", "Chevron", "Sword", "Paw", "Wand", "Heart", "Feather" }
-- "Smart" is gold, turning green when you face the right way.
local COLOURS = { { "Smart" }, { "Class" }, { "Rainbow" }, { "Gold", 1, 0.82, 0.2 }, { "Pink", 1, 0.45, 0.7 },
    { "Sky", 0.35, 0.75, 1 }, { "Green", 0.45, 0.95, 0.35 }, { "Red", 1, 0.3, 0.25 }, { "Purple", 0.72, 0.45, 1 },
    { "Orange", 1, 0.6, 0.2 }, { "Teal", 0.3, 0.9, 0.8 }, { "White", 1, 1, 1 } }
local SIZES = { { "Small", 44 }, { "Medium", 64 }, { "Large", 88 }, { "Huge", 112 } }

local function Look()
    local look = RetroTrailsDB.arrow or {}
    RetroTrailsDB.arrow = look
    look.shape, look.colour, look.size = look.shape or 1, look.colour or 1, look.size or 2
    return look
end

local function ShapePath()
    local shape = SHAPES[Look().shape] or SHAPES[1]
    return ART .. (shape == "Arrow" and "Arrow" or ("Arrow" .. shape))
end

local function Tint(texture, onCourse)
    local colour = COLOURS[Look().colour] or COLOURS[1]
    local r, g, b = colour[2], colour[3], colour[4]
    if colour[1] == "Smart" then
        if onCourse then r, g, b = 0.45, 1, 0.45 else r, g, b = 1, 0.82, 0.25 end
    elseif colour[1] == "Class" then
        local _, class = ns.Theme.Keys()
        r, g, b = unpack(ns.Theme.classes[class].colour)
    elseif colour[1] == "Rainbow" then
        local t = GetTime() * 1.5
        r, g, b = 0.6 + 0.4 * math.sin(t), 0.6 + 0.4 * math.sin(t + 2.1), 0.6 + 0.4 * math.sin(t + 4.2)
    end
    texture:SetVertexColor(r, g, b)
end

local designer

local function Restyle()
    local look = Look()
    local size = (SIZES[look.size] or SIZES[2])[2]
    if arrow then
        arrow:SetSize(size, size)
        arrow.pointer:SetTexture(ShapePath())
    end
    if designer then
        designer.preview:SetTexture(ShapePath())
        Tint(designer.preview, false)
        designer.label:SetText(("%s  -  %s  -  %s"):format(SHAPES[look.shape] or SHAPES[1],
            (COLOURS[look.colour] or COLOURS[1])[1], (SIZES[look.size] or SIZES[2])[1]))
    end
end

function Route.Designer()
    if designer and designer:IsShown() then designer:Hide() return end
    if not designer then
        designer = CreateFrame("Frame", "RetroTrailsArrowDesigner", UIParent, "BackdropTemplate")
        designer:SetSize(300, 190)
        designer:SetPoint("CENTER", 0, 60)
        designer:SetFrameStrata("FULLSCREEN_DIALOG")
        designer:EnableMouse(true)
        designer:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14,
            insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        designer:SetBackdropColor(0.1, 0.07, 0.12, 0.97)
        local title = designer:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOP", 0, -12)
        title:SetText("Design your arrow")
        designer.preview = designer:CreateTexture(nil, "ARTWORK")
        designer.preview:SetSize(80, 80)
        designer.preview:SetPoint("TOP", 0, -36)
        designer.label = designer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        designer.label:SetPoint("TOP", 0, -126)
        local close = CreateFrame("Button", nil, designer, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", 0, 0)
        local function add(text, x, field, list)
            local b = CreateFrame("Button", nil, designer, "UIPanelButtonTemplate")
            b:SetSize(86, 24)
            b:SetPoint("BOTTOMLEFT", x, 14)
            b:SetText(text)
            b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            b:SetScript("OnClick", function(_, button)
                local step = button == "RightButton" and -2 or 0   -- right-click goes back
                local look = Look()
                look[field] = (look[field] + step) % #list + 1
                Restyle()
            end)
        end
        add("Shape", 14, "shape", SHAPES)
        add("Colour", 107, "colour", COLOURS)
        add("Size", 200, "size", SIZES)
    end
    designer:Show()
    Restyle()
end

---------------------------------------------------------------------------
-- The arrow
---------------------------------------------------------------------------
local goal = { age = 99 }
local custom                  -- a one-off target, such as a herb or ore node

-- Where to go for a quest right now, and whether that is "Do" or "Turn in".
function Route.QuestSpots(id) return Points(id) end

-- Point the arrow at the nearest of some map spots until right-clicked.
function Route.Track(name, spots)
    local points = {}
    for _, s in ipairs(spots) do AddPoint(points, s.map, s.x, s.y, name) end
    custom = { name = name, points = points }
    goal = { age = 99 }
end

function Route.Tracking() return custom and custom.name end

local MAX_STOPS, ARRIVED = 60, 15   -- stops in a loop; yards that count as "there"

-- A gathering loop: the spots in this zone, each followed by the closest one left.
function Route.Gather(name, spots)
    local here = C_Map.GetBestMapForUnit("player")
    local continent, north, west = PlayerWorld()
    if not continent then return 0 end
    local waiting = {}
    for _, s in ipairs(spots) do
        if s.map == here then AddPoint(waiting, s.map, s.x, s.y, s.what) end
    end
    local stops = {}
    while #waiting > 0 and #stops < MAX_STOPS do
        local point = Nearest(waiting, continent, north, west)
        if not point then break end
        for i = #waiting, 1, -1 do
            -- this one, and any so close that they are the same visit
            local w = waiting[i]
            if w == point or math.sqrt((w.north - point.north) ^ 2 + (w.west - point.west) ^ 2) < 30 then
                table.remove(waiting, i)
            end
        end
        stops[#stops + 1] = point
        north, west = point.north, point.west
    end
    if #stops > 0 then
        custom = { name = name, points = stops, index = 1 }
        goal = { age = 99 }
    end
    return #stops
end

function Route.NextStop()
    if custom and custom.index then
        custom.index = custom.index % #custom.points + 1
        goal = { age = 99 }
    end
end

function Route.StopTracking()
    custom, goal = nil, { age = 99 }
end

local function Retarget()
    if custom then
        goal = { age = 0, stage = custom.index and "Gather" or "Go to", points = custom.points, title = custom.name }
        local continent, north, west = PlayerWorld()
        if custom.index then
            goal.title = ("%s %d/%d"):format(custom.name, custom.index, #custom.points)
            local point = custom.points[custom.index]
            if point.continent == continent then goal.point = point end
        elseif continent then
            goal.point = Nearest(custom.points, continent, north, west)
        end
        return
    end
    local list = List()
    while list[1] and Data.IsDone(list[1]) do
        ns.Print("Finished " .. Data.Name(list[1]) .. "." .. (list[2] and (" Next: " .. Data.Name(list[2])) or ""))
        table.remove(list, 1)
        Route.Render()
    end
    goal = { age = 0, id = list[1] }
    if not goal.id then return end
    local points, stage = Points(goal.id)
    goal.stage, goal.points = stage, points
    local continent, north, west = PlayerWorld()
    if continent then goal.point = Nearest(points, continent, north, west) end
end

local function Draw()
    local id = goal.id
    if not (id or goal.title) then arrow:Hide() return end
    arrow.name:SetText(goal.title or Data.Name(id))
    local continent, north, west = PlayerWorld()
    local facing = GetPlayerFacing and GetPlayerFacing()
    local point = goal.point
    if not (continent and facing and point) then
        arrow.pointer:Hide()
        if not (continent and facing) then
            arrow.info:SetText("No direction here (dungeons, for example)")
        elseif #(goal.points or {}) > 0 then
            arrow.info:SetText(goal.stage .. ": on another continent")
        else
            arrow.info:SetText(goal.stage .. ": location unknown - right-click to skip")
        end
        return
    end
    local dNorth, dWest = point.north - north, point.west - west
    -- Facing and SetRotation both count anticlockwise from straight ahead.
    local angle = math.atan2(dWest, dNorth) - facing
    arrow.pointer:SetRotation(angle)
    arrow.pointer:Show()
    Tint(arrow.pointer, math.cos(angle) > 0.9)
    arrow.info:SetText(("%s: %s - %d yd"):format(goal.stage, point.what or "?", math.sqrt(dNorth ^ 2 + dWest ^ 2)))
    if custom and custom.index and math.sqrt(dNorth ^ 2 + dWest ^ 2) < ARRIVED then
        Route.NextStop()
    end
end

local function BuildArrow()
    arrow = CreateFrame("Button", "RetroTrailsArrow", UIParent)
    arrow:SetSize(64, 64)
    local pos = RetroTrailsDB.pos.Arrow
    if pos then
        arrow:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
    else
        arrow:SetPoint("TOP", 0, -140)
    end
    arrow:SetMovable(true)
    arrow:SetClampedToScreen(true)
    arrow:RegisterForDrag("LeftButton")
    arrow:RegisterForClicks("RightButtonUp")
    arrow:SetScript("OnDragStart", arrow.StartMoving)
    arrow:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relative, x, y = self:GetPoint()
        RetroTrailsDB.pos.Arrow = { point, relative, x, y }
    end)
    arrow:SetScript("OnClick", function()
        if custom and custom.index then Route.NextStop()
        elseif custom then Route.StopTracking()
        else Route.Skip() end
    end)
    arrow.pointer = arrow:CreateTexture(nil, "ARTWORK")
    arrow.pointer:SetTexture(ShapePath())
    arrow.pointer:SetAllPoints()
    arrow.name = arrow:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    arrow.name:SetPoint("TOP", arrow, "BOTTOM", 0, -2)
    arrow.info = arrow:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    arrow.info:SetPoint("TOP", arrow.name, "BOTTOM", 0, -2)

    -- A separate ticker, so it keeps running while the arrow is hidden.
    local ticker, since = CreateFrame("Frame", nil, UIParent), 0
    ticker:SetScript("OnUpdate", function(_, elapsed)
        since = since + elapsed
        goal.age = goal.age + elapsed
        if since < 0.05 then return end
        since = 0
        if not custom and #List() == 0 then arrow:Hide() return end
        if goal.age > 2 or (not custom and goal.id ~= List()[1]) then Retarget() end
        if goal.id or goal.title then
            arrow:Show()
            Draw()
        end
    end)
end

function Route.Init()
    if arrow then return end
    BuildArrow()
    Restyle()
    arrow:Hide()
end

-- Quests changed: look again straight away.
function Route.Refresh()
    goal.age = 99
    Route.Render()
end

---------------------------------------------------------------------------
-- Editing the route
---------------------------------------------------------------------------
local function Changed()
    goal.age = 99
    Route.Render()
end

function Route.Toggle(id)
    local i = IndexOf(id)
    if i then
        table.remove(List(), i)
        ns.Print("Removed from your route: " .. Data.Name(id))
    elseif Data.IsDone(id) then
        ns.Print("You have already finished " .. Data.Name(id) .. ".")
    else
        table.insert(List(), id)
        ns.Print(("Stop %d on your route: %s"):format(#List(), Data.Name(id)))
    end
    Changed()
end

function Route.Skip()
    local id = table.remove(List(), 1)
    if id then
        table.insert(List(), id)
        ns.Print("Skipped " .. Data.Name(id) .. " to the end of the route.")
    end
    Changed()
end

function Route.Clear()
    List()
    RetroTrailsDB.routes[Me()] = nil
    Changed()
end

-- Every quest in your log, ordered by walking to the closest one each time.
function Route.FromLog()
    local waiting = {}
    for i = 1, C_QuestLog.GetNumQuestLogEntries() do
        local info = C_QuestLog.GetInfo(i)
        if info and not info.isHeader and not info.isHidden and info.questID and info.questID > 0 then
            waiting[#waiting + 1] = info.questID
        end
    end
    local route = {}
    local continent, north, west = PlayerWorld()
    while continent and #waiting > 0 do
        local bestIndex, bestPoint, bestDistance
        for i, id in ipairs(waiting) do
            local point, distance = Nearest((Points(id)), continent, north, west)
            if point and (not bestDistance or distance < bestDistance) then
                bestIndex, bestPoint, bestDistance = i, point, distance
            end
        end
        if not bestIndex then break end
        route[#route + 1] = table.remove(waiting, bestIndex)
        north, west = bestPoint.north, bestPoint.west
    end
    for _, id in ipairs(waiting) do route[#route + 1] = id end   -- no known place: last
    List()
    RetroTrailsDB.routes[Me()] = route
    ns.Print(#route .. " quests on your route.")
    Changed()
end

---------------------------------------------------------------------------
-- The route window
---------------------------------------------------------------------------
function Route.Render()
    if not (window and window:IsShown()) then return end
    window:Clear()
    window:Line("|cffaaaaaaShift-click any quest to add or remove it.\nClick a stop to move it to the front.|r")
    if #List() == 0 then window:Line("Your route is empty. Try the 'From my log' button.") end
    for number, id in ipairs(List()) do
        window:Line(("%d. %s  |cff999999#%d|r"):format(number, Data.Name(id), id), 0, function(_, button)
            local i = IndexOf(id)
            if not i then return end
            table.remove(List(), i)
            if not (IsShiftKeyDown and IsShiftKeyDown()) and button ~= "RightButton" then
                table.insert(List(), 1, id)
            end
            Changed()
        end)
    end
end

function Route.ToggleWindow()
    if window and window:IsShown() then window:Hide() return end
    if not window then
        window = ns.UI.MakeWindow("Route", "My route", 410, 360, -120)
        local function add(text, width, x, onClick)
            local b = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
            b:SetSize(width, 22)
            b:SetPoint("BOTTOMRIGHT", x, 7)
            b:SetText(text)
            b:SetScript("OnClick", onClick)
        end
        add("Clear", 50, -8, Route.Clear)
        add("Skip", 46, -60, Route.Skip)
        add("From my log", 92, -108, Route.FromLog)
        add("Arrow look", 82, -202, Route.Designer)
    end
    window:SetFrameStrata("DIALOG")
    window:Show()
    Route.Render()
end
