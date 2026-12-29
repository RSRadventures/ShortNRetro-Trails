-- Flight Paths: a reminder for ones you have not picked up, and how long each flight takes.
local _, ns = ...

local Flights = {}
ns.Flights = Flights

local panel, bar, board, window
local here, slots = nil, {}            -- at a flight master: where you are, and slot -> destination
local trip                             -- the flight being timed
local told = {}                        -- flight points already mentioned this session

local function Me()
    return (UnitName("player") or "?") .. "-" .. ((GetRealmName and GetRealmName()) or "")
end

local function DB(key)
    RetroTrailsDB[key] = RetroTrailsDB[key] or {}
    return RetroTrailsDB[key]
end

local function Known()
    local all = DB("flightKnown")
    all[Me()] = all[Me()] or {}
    return all[Me()]
end

local function Clock(seconds)
    seconds = math.max(0, math.floor(seconds + 0.5))
    return ("%d:%02d"):format(math.floor(seconds / 60), seconds % 60)
end

function Flights.Time(from, to) return DB("flights")[from .. ">" .. to] end

local function Box(name, width, height, y)
    local f = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
    f:SetSize(width, height)
    f:SetPoint("TOP", 0, y)
    f:SetFrameStrata("DIALOG")
    f:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14,
        insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    f:SetBackdropColor(0.08, 0.05, 0.02, 0.97)
    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.title:SetPoint("TOP", 0, -10)
    f.text = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.text:SetPoint("TOP", 0, -28)
    f.text:SetWidth(width - 20)
    return f
end

---------------------------------------------------------------------------
-- Reminder
---------------------------------------------------------------------------
local function MySide(faction)
    if not faction or faction == 0 then return true end          -- neutral
    return faction == (UnitFactionGroup("player") == "Horde" and 1 or 2)
end

-- Flight points in this zone you do not have. Only says so when the game or an
-- earlier visit to a flight master actually tells us.
function Flights.Missing(map)
    local list = {}
    if not (C_TaxiMap and C_TaxiMap.GetTaxiNodesForMap and map) then return list end
    local known = Known()
    local visited = next(known) ~= nil
    for _, node in ipairs(C_TaxiMap.GetTaxiNodesForMap(map) or {}) do
        local missing = node.isUndiscovered
        if missing == nil then missing = visited and not known[node.nodeID] end
        if missing and not known[node.nodeID] and MySide(node.faction) and node.position then
            list[#list + 1] = { id = node.nodeID, name = node.name, map = map,
                x = node.position.x * 100, y = node.position.y * 100 }
        end
    end
    return list
end

function Flights.Remind()
    if RetroTrailsDB.flightRemind == false then return end
    local map = C_Map.GetBestMapForUnit("player")
    local fresh = {}
    for _, spot in ipairs(Flights.Missing(map)) do
        if not told[spot.id] then fresh[#fresh + 1] = spot told[spot.id] = true end
    end
    if #fresh == 0 then return end
    if not panel then
        panel = Box("RetroTrailsFlight", 300, 92, -200)
        panel.title:SetText("Flight path to pick up!")
        local function button(text, x, onClick)
            local b = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
            b:SetSize(120, 22)
            b:SetPoint("BOTTOM", x, 10)
            b:SetText(text)
            b:SetScript("OnClick", onClick)
        end
        button("Show me the way", -63, function()
            panel:Hide()
            ns.Route.Track("Flight master", panel.spots)
        end)
        button("Later", 63, function() panel:Hide() end)
    end
    panel.spots = fresh
    local names = {}
    for _, spot in ipairs(fresh) do names[#names + 1] = spot.name end
    panel.text:SetText(table.concat(names, "\n"))
    panel:SetHeight(80 + 12 * #names)
    panel:Show()
    ns.Print("You don't have this flight path yet: " .. table.concat(names, ", "))
end

---------------------------------------------------------------------------
-- At the flight master
---------------------------------------------------------------------------
function Flights.MapOpened()
    here, slots = nil, {}
    if not (C_TaxiMap and C_TaxiMap.GetAllTaxiNodes) then return end
    local map = GetTaxiMapID and GetTaxiMapID() or C_Map.GetBestMapForUnit("player")
    local current = Enum and Enum.FlightPathState and Enum.FlightPathState.Current or 0
    local locked = Enum and Enum.FlightPathState and Enum.FlightPathState.Unreachable or 2
    local known, times = Known(), {}
    for _, node in ipairs(C_TaxiMap.GetAllTaxiNodes(map) or {}) do
        if node.state ~= locked then known[node.nodeID] = true end
        if node.slotIndex then slots[node.slotIndex] = node.name end
        if node.state == current then here = node.name end
    end
    if panel then panel:Hide() end
    if not here then return end
    for _, name in pairs(slots) do
        local t = name ~= here and Flights.Time(here, name)
        if t then times[#times + 1] = name .. ": " .. Clock(t) end
    end
    table.sort(times)
    if not board then board = Box("RetroTrailsFlightTimes", 260, 60, -90) board.title:SetText("Flight times from here") end
    board.text:SetText(#times > 0 and table.concat(times, "\n")
        or "None timed yet. Each route is timed the first time you fly it.")
    board:SetHeight(46 + 12 * math.max(#times, 2))
    board:Show()
end

function Flights.MapClosed()
    if board then board:Hide() end
end

---------------------------------------------------------------------------
-- Timing
---------------------------------------------------------------------------
local ticker = CreateFrame("Frame")

local function Stop()
    trip = nil
    ticker:SetScript("OnUpdate", nil)
    if bar then bar:Hide() end
end

function Flights.Tick()
    if not trip then return end
    local now = GetTime()
    local flying = UnitOnTaxi("player")
    if not trip.start then
        if flying then trip.start = now
        elseif now - trip.asked > 15 then Stop() end     -- the flight never started
        return
    end
    local gone = now - trip.start
    if flying then
        local total = Flights.Time(trip.from, trip.to)
        if not bar then bar = Box("RetroTrailsFlightBar", 280, 48, -60) end
        bar.title:SetText("Flying to " .. trip.to)
        bar.text:SetText(total and (Clock(total - gone) .. " left")
            or ("Timing this flight: " .. Clock(gone)))
        bar:Show()
        return
    end
    -- landed: keep it, unless you asked to get off early
    if not trip.early and gone > 5 then
        DB("flights")[trip.from .. ">" .. trip.to] = math.floor(gone + 0.5)
        ns.Print(("%s to %s takes %s."):format(trip.from, trip.to, Clock(gone)))
    end
    Stop()
end

function Flights.Take(slot)
    local to = slots[slot] or (TaxiNodeName and TaxiNodeName(slot))
    if not (here and to) then return end
    trip = { from = here, to = to, asked = GetTime() }
    local since = 0
    ticker:SetScript("OnUpdate", function(_, elapsed)
        since = since + elapsed
        if since < 0.25 then return end
        since = 0
        Flights.Tick()
    end)
end

if hooksecurefunc then
    if TakeTaxiNode then hooksecurefunc("TakeTaxiNode", function(slot) Flights.Take(slot) end) end
    if TaxiRequestEarlyLanding then
        hooksecurefunc("TaxiRequestEarlyLanding", function() if trip then trip.early = true end end)
    end
end

---------------------------------------------------------------------------
-- /trails flights
---------------------------------------------------------------------------
function Flights.Render()
    if not (window and window:IsShown()) then return end
    window:Clear()
    local on = RetroTrailsDB.flightRemind ~= false
    window:Line((on and "|cff40ff40[On]|r  " or "|cffff6060[Off]|r  ") .. "Remind me about flight paths I don't have", 0,
        function()
            RetroTrailsDB.flightRemind = not on
            Flights.Render()
        end)
    local lines = {}
    for route, seconds in pairs(DB("flights")) do
        local from, to = route:match("^(.-)>(.*)$")
        if from then lines[#lines + 1] = from .. " to " .. to .. "  |cffffd100" .. Clock(seconds) .. "|r" end
    end
    table.sort(lines)
    window:Line("|cffffd100Flights you have timed|r")
    if #lines == 0 then window:Line("None yet. Take a flight and it is timed for you.") end
    for _, line in ipairs(lines) do window:Line(line) end
end

function Flights.Toggle()
    if window and window:IsShown() then window:Hide() return end
    if not window then window = ns.UI.MakeWindow("Flights", "Flight Paths", 380, 320, 200) end
    window:SetFrameStrata("DIALOG")
    window:Show()
    Flights.Render()
end

local events = CreateFrame("Frame")
for _, event in ipairs({ "TAXIMAP_OPENED", "TAXIMAP_CLOSED", "ZONE_CHANGED_NEW_AREA", "PLAYER_ENTERING_WORLD" }) do
    pcall(events.RegisterEvent, events, event)
end
events:SetScript("OnEvent", function(_, event)
    if not RetroTrailsDB then return end
    if event == "TAXIMAP_OPENED" then
        Flights.MapOpened()
    elseif event == "TAXIMAP_CLOSED" then
        Flights.MapClosed()
    else
        C_Timer.After(6, Flights.Remind)
    end
end)
