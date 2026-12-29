-- The Trail Journal: how far you have walked, by signpost, place and quest.
local _, ns = ...

local Journal = {}
ns.Journal = Journal

local Data = ns.Data
local ART = "Interface\\AddOns\\RetroTrails\\Art\\"
local WHITE = "Interface\\Buttons\\WHITE8X8"

local BATCH = 150   -- quests sorted per frame, so opening the book never freezes the game

local EVENT_SORTS = { [-21] = true, [-22] = true, [-41] = true, [-364] = true, [-366] = true, [-369] = true,
    [-370] = true, [-374] = true, [-375] = true, [-376] = true, [-378] = true, [-402] = true }
local PROFESSIONS = { [-24] = "Herbalism", [-101] = "Fishing", [-121] = "Blacksmithing", [-181] = "Alchemy",
    [-182] = "Leatherworking", [-201] = "Engineering", [-264] = "Tailoring", [-304] = "Cooking", [-324] = "First Aid" }
local CLASS_SORTS = { [-61] = true, [-81] = true, [-82] = true, [-141] = true, [-161] = true,
    [-162] = true, [-261] = true, [-262] = true, [-263] = true }
local BATTLEGROUNDS = { [2597] = true, [3277] = true, [3358] = true }
local JUNK = { "DEPRECATED", "UNUSED", "%[PH%]", "^zz", "REUSE", "<TEST>", "%[DNT%]", "<NYI>", "^TEST " }

---------------------------------------------------------------------------
-- Sorting every quest into signpost -> place
---------------------------------------------------------------------------
local lib, dungeonOf, parentZone

local function Zones()
    if dungeonOf then return end
    dungeonOf, parentZone = {}, {}
    local ok, support = pcall(function() return lib.Support.Get("ZoneDB").private end)
    if not ok or not support then return end
    for areaId, entry in pairs(support.dungeons or {}) do
        dungeonOf[areaId] = entry[1]
        for _, alt in ipairs(entry[2] or {}) do dungeonOf[alt] = entry[1] end
    end
    if support.subZoneToParentZone then
        local good, result = pcall(function() return loadstring(support.subZoneToParentZone)() end)
        if good and result then parentZone = result end
    end
end

-- Follows the game's map tree upward to find the continent.
local function Place(areaId)
    local zone = parentZone[areaId] or areaId
    local name = C_Map.GetAreaInfo(zone) or ("Area " .. zone)
    local map = Data.UiMap(zone)
    local info = map and C_Map.GetMapInfo(map)
    local top = name
    for _ = 1, 8 do
        if not info then break end
        if info.mapType == 2 then return info.name, name end   -- continent
        if info.mapType < 2 then break end
        top = info.name
        info = info.parentMapID and C_Map.GetMapInfo(info.parentMapID)
    end
    if map then return top, name end
    return "Odds and Ends", name
end

local function Classify(id)
    local sort = lib.Quest.zoneOrSort(id) or 0
    if sort > 0 then
        if BATTLEGROUNDS[sort] then return "Battlegrounds", C_Map.GetAreaInfo(sort) or "Battleground" end
        if dungeonOf[sort] then return "Dungeons", dungeonOf[sort] end
    end
    if sort == -25 then return "Battlegrounds", "Battlegrounds" end
    if EVENT_SORTS[sort] then return "Events", "Seasonal events" end
    if PROFESSIONS[sort] then return "Professions", PROFESSIONS[sort] end
    if lib.Quest.requiredSkill(id) then return "Professions", "Other skills" end
    if CLASS_SORTS[sort] then return "Class", "Class quests" end
    if sort > 0 then return Place(sort) end
    return "Odds and Ends", "Everything else"
end

local function Junk(id, name)
    for _, pattern in ipairs(JUNK) do
        if name:find(pattern) then return true end
    end
    -- Nobody and nothing starts it: not something you can pick up.
    local starts = lib.Quest.startedBy(id)
    return not (starts and (starts[1] or starts[2] or starts[3])) and not Data.IsDone(id)
end

local book, scanning, progress   -- book[signpost][place] = { ids = {}, low, high }

local function AddQuest(id)
    local name = lib.Quest.name(id)
    if not name or Junk(id, name) then return end
    if not (Data.Usable(id) or Data.IsDone(id)) then return end
    local signpost, place = Classify(id)
    book[signpost] = book[signpost] or {}
    local page = book[signpost][place]
    if not page then
        page = { ids = {} }
        book[signpost][place] = page
    end
    page.ids[#page.ids + 1] = id
    local level = lib.Quest.questLevel(id)
    if level and level > 0 then
        page.low = math.min(page.low or level, level)
        page.high = math.max(page.high or level, level)
    end
end

local function Scan()
    if scanning or book then return end
    lib = Data.Library()
    if not lib then return end
    Zones()
    scanning, progress = true, 0
    local all, found, i = lib.Quest.GetAllIds(), {}, 1
    book = found
    local function step()
        for _ = 1, BATCH do
            local id = all[i]
            if not id then break end
            pcall(AddQuest, id)
            i = i + 1
        end
        progress = #all > 0 and math.floor((i - 1) / #all * 100) or 100
        if all[i] then
            C_Timer.After(0.01, step)
        else
            scanning = false
        end
        Journal.Render()
    end
    step()
end

---------------------------------------------------------------------------
-- Counting
---------------------------------------------------------------------------
local function Count(ids)
    local done = 0
    for _, id in ipairs(ids) do
        if Data.IsDone(id) then done = done + 1 end
    end
    return done, #ids
end

local function Pages(signpost)
    local list, level = {}, UnitLevel("player")
    local function add(place, page)
        local done, total = Count(page.ids)
        list[#list + 1] = { place = place, page = page, done = done, total = total }
    end
    if signpost == "Done" then
        for _, places in pairs(book) do
            for place, page in pairs(places) do
                add(place, page)
                if list[#list].done == 0 then list[#list] = nil end
            end
        end
    elseif signpost == "Next Stop" then
        -- Unfinished places whose quests suit your level.
        local skip = { Events = true, Professions = true, Class = true, Battlegrounds = true }
        for signpost, places in pairs(book) do
            for place, page in pairs(skip[signpost] and {} or places) do
                if page.low and page.low <= level + 3 and page.high >= level - 3 then
                    add(place, page)
                    if list[#list].done == list[#list].total then list[#list] = nil end
                end
            end
        end
    else
        for place, page in pairs(book[signpost] or {}) do add(place, page) end
    end
    table.sort(list, function(a, b)
        local x, y = a.page.low or 99, b.page.low or 99
        if x ~= y then return x < y end
        return a.place < b.place
    end)
    return list
end

local ORDER = { "Next Stop", "Done", "Kalimdor", "Eastern Kingdoms", "Dungeons", "Battlegrounds", "Class",
    "Professions", "Events" }

local function Signposts()
    local list, listed = {}, {}
    for _, name in ipairs(ORDER) do
        if name == "Next Stop" or name == "Done" or book[name] then
            list[#list + 1] = name
            listed[name] = true
        end
    end
    -- New lands (such as Zephras Isle) get their own signpost.
    local extra = {}
    for name in pairs(book) do
        if not listed[name] then extra[#extra + 1] = name end
    end
    table.sort(extra)
    for _, name in ipairs(extra) do list[#list + 1] = name end
    return list
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------
local frame
local chosen, openPlace = "Next Stop", nil

local function Texture(parent, layer, path)
    local t = parent:CreateTexture(nil, layer)
    t:SetTexture(path or WHITE)
    return t
end

-- Parchment with brown ink, or a black page with pale ink for tired eyes.
local inked, page = {}, nil
local function Dark() return RetroTrailsDB and RetroTrailsDB.journalDark and true or false end

local function InkColour(s)
    if Dark() then s:SetTextColor(0.88, 0.84, 0.74) else s:SetTextColor(0.24, 0.14, 0.07) end
end

local function PageColour()
    if Dark() then page:SetVertexColor(0.02, 0.02, 0.02, 1) else page:SetVertexColor(0.93, 0.85, 0.65, 1) end
end

local function Ink(parent, font, x, y, width)
    local s = parent:CreateFontString(nil, "OVERLAY", font or "GameFontNormalSmall")
    s:SetPoint("TOPLEFT", x, y)
    if width then s:SetWidth(width) end
    s:SetJustifyH("LEFT")
    s:SetWordWrap(false)
    InkColour(s)
    inked[#inked + 1] = s
    s:SetShadowOffset(0, 0)
    return s
end

-- A dotted footpath with a map pin that walks along it.
local function Trail(parent, width)
    local trail = CreateFrame("Frame", nil, parent)
    trail:SetSize(width, 16)
    trail.dots = {}
    local count = math.floor(width / 10)
    for i = 1, count do
        local dot = Texture(trail, "ARTWORK")
        dot:SetSize(6, 4)
        dot:SetPoint("LEFT", (i - 1) * 10, (i % 2 == 0) and 1 or -2)
        trail.dots[i] = dot
    end
    trail.pin = Texture(trail, "OVERLAY", ART .. "Pin")
    trail.pin:SetSize(16, 16)
    function trail:Walk(fraction)
        local _, class = ns.Theme.Keys()
        local r, g, b = unpack(ns.Theme.classes[class].colour)
        local walked = math.floor(fraction * count + 0.5)
        for i, dot in ipairs(self.dots) do
            if i <= walked then
                local shine = Dark() and 0.9 or 0.55
                dot:SetVertexColor(r * shine, g * shine, b * shine, 1)
            else
                dot:SetVertexColor(0.55, 0.45, 0.3, 0.35)
            end
        end
        self.pin:ClearAllPoints()
        self.pin:SetPoint("BOTTOM", self, "LEFT", fraction * (width - 8) + 2, -3)
    end
    return trail
end

local signs, rows = {}, {}

local function Sign(i)
    if signs[i] then return signs[i] end
    local b = CreateFrame("Button", nil, frame)
    b:SetSize(168, 31)
    b:SetPoint("TOPLEFT", 14, -62 - (i - 1) * 32)
    b.wood = Texture(b, "ARTWORK", ART .. "Sign")
    b.wood:SetAllPoints()
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    b.text:SetPoint("LEFT", 24, 0)
    b.text:SetWidth(122)
    b.text:SetJustifyH("LEFT")
    b.text:SetWordWrap(false)
    signs[i] = b
    return b
end

local function Row(i)
    if rows[i] then return rows[i] end
    local row = CreateFrame("Button", nil, frame.content)
    row:SetSize(480, 30)
    row:SetPoint("TOPLEFT", 0, -(i - 1) * 32)
    row.shade = Texture(row, "BACKGROUND")
    row.shade:SetAllPoints()
    row.name = Ink(row, "GameFontNormal", 8, -3, 200)
    row.sub = Ink(row, "GameFontNormalSmall", 8, -18, 200)
    row.count = Ink(row, "GameFontNormalSmall", 420, -9, 56)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row.trail = Trail(row, 180)
    row.trail:SetPoint("LEFT", 220, -3)
    row.stamp = Texture(row, "OVERLAY", ART .. "Stamp")
    row.stamp:SetSize(20, 20)
    row.stamp:SetPoint("LEFT", 196, 0)
    rows[i] = row
    return row
end

-- kind: "place" shows a trail, "quest" and "note" are a single line.
local function Fill(i, kind, name, sub, done, total, onClick)
    local row = Row(i)
    local wide = kind ~= "place"
    row.name:SetWidth(wide and 464 or 186)
    row.name:SetText(name)
    row.sub:SetText(sub or "")
    row.count:SetText(kind == "place" and (done .. " / " .. total) or "")
    if kind == "place" then
        row.trail:Show()
        row.trail:Walk(total > 0 and done / total or 0)
        if done == total then row.stamp:Show() else row.stamp:Hide() end
    else
        row.trail:Hide()
        row.stamp:Hide()
    end
    row.shade:SetVertexColor(0.45, 0.3, 0.14, (i % 2 == 0) and 0.12 or 0.04)
    row:SetScript("OnClick", onClick)
    row:Show()
end

function Journal.Render()
    if not (frame and frame:IsShown()) then return end
    for _, row in ipairs(rows) do row:Hide() end
    for _, sign in ipairs(signs) do sign:Hide() end
    frame.back:Hide()

    if not Data.Library() then
        frame.heading:SetText("The journal needs QuestieDB")
        Fill(1, "note", "Install and enable the QuestieDB addon, then reload.")
        return
    end
    if scanning then
        frame.heading:SetText("Mapping your trails... " .. progress .. "%")
        frame.total:SetText("")
        return
    end
    if not book then return end

    local all, done = 0, 0
    for _, places in pairs(book) do
        for _, page in pairs(places) do
            local d, t = Count(page.ids)
            done, all = done + d, all + t
        end
    end
    frame.total:SetText(("%d of %d quests walked"):format(done, all))
    frame.trail:Walk(all > 0 and done / all or 0)

    for i, name in ipairs(Signposts()) do
        local sign = Sign(i)
        sign.text:SetText(name)
        if name == chosen then sign.text:SetTextColor(1, 1, 1) else sign.text:SetTextColor(1, 0.85, 0.5) end
        sign:SetScript("OnClick", function()
            chosen, openPlace = name, nil
            frame.scroll:SetVerticalScroll(0)
            Journal.Render()
        end)
        sign:Show()
    end

    local n = 0
    if openPlace then
        local finished = chosen == "Done"
        frame.heading:SetText(openPlace.place .. (finished and " - done" or ""))
        frame.back:Show()
        local ids = {}
        for _, id in ipairs(openPlace.page.ids) do
            if Data.IsDone(id) == finished then ids[#ids + 1] = id end
        end
        table.sort(ids, function(a, b)
            local x, y = lib.Quest.questLevel(a) or 0, lib.Quest.questLevel(b) or 0
            if x ~= y then return x < y end
            return a < b
        end)
        for _, id in ipairs(ids) do
            local state = Data.State(id)
            local green, amber, blue = "|cff1f7a1f", "|cffa06000", "|cff1f4fa0"
            if Dark() then green, amber, blue = "|cff55e055", "|cffffb040", "|cff66b3ff" end
            local mark = state == "done" and green .. "Done|r" or (state == "log" and amber .. "In log|r")
                or (Data.Repeatable(id) and blue .. "Repeatable|r") or "To do"
            n = n + 1
            Fill(n, "quest", Data.Title(id, nil, blue), ("#%d  -  Level %d  -  %s"):format(id, lib.Quest.questLevel(id) or 0, mark),
                nil, nil, function(_, button)
                    if IsShiftKeyDown and IsShiftKeyDown() then ns.Route.Toggle(id)
                    elseif button == "RightButton" then ns.UI.ShowLink(id) else ns.UI.ShowSteps(id) end
                end)
        end
        if n == 0 then
            n = 1
            Fill(1, "note", finished and "Nothing finished here yet." or "All done here! See the Done page.")
        end
    else
        frame.heading:SetText(chosen)
        for _, entry in ipairs(Pages(chosen)) do
            local low, high = entry.page.low, entry.page.high
            n = n + 1
            Fill(n, "place", entry.place, low and ("Levels " .. low .. " - " .. high) or "", entry.done,
                entry.total, function()
                    openPlace = entry
                    frame.scroll:SetVerticalScroll(0)
                    Journal.Render()
                end)
        end
        if n == 0 then
            Fill(1, "note", chosen == "Done" and "Finished quests will appear here."
                or "Nothing left here for your level. Try another signpost.")
        end
    end
    frame.content:SetHeight(math.max(1, n) * 32)
end

local function Build()
    frame = CreateFrame("Frame", "RetroTrailsJournal", UIParent, "BackdropTemplate")
    frame:SetSize(726, 486)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("HIGH")
    frame:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 } })
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    if UISpecialFrames then tinsert(UISpecialFrames, "RetroTrailsJournal") end   -- Esc closes it

    frame.title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    frame.title:SetPoint("TOPLEFT", 52, -9)
    frame.title:SetText((UnitName("player") or "My") .. "'s Trail Journal")

    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 0, 0)

    local logo = Texture(frame, "OVERLAY", ART .. "Logo")
    logo:SetSize(160, 40)
    logo:SetPoint("BOTTOMLEFT", 18, 10)

    -- the parchment page
    page = Texture(frame, "BORDER")
    page:SetPoint("TOPLEFT", 196, -58)
    page:SetPoint("BOTTOMRIGHT", -12, 12)
    PageColour()

    local shade = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    shade:SetSize(70, 22)
    shade:SetPoint("BOTTOMRIGHT", page, "TOPRIGHT", -84, -36)
    shade:SetScript("OnClick", function() Journal.SetDark(not Dark()) end)
    frame.shade = shade
    shade:SetText(Dark() and "Light" or "Black")

    frame.heading = Ink(frame, "GameFontNormalLarge", 210, -68, 380)
    frame.total = Ink(frame, "GameFontNormalSmall", 210, -90, 300)
    frame.trail = Trail(frame, 490)
    frame.trail:SetPoint("TOPLEFT", 210, -108)

    local dungeons = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    dungeons:SetSize(110, 22)
    dungeons:SetPoint("TOPRIGHT", -36, -5)
    dungeons:SetText("Dungeon Book")
    dungeons:SetScript("OnClick", function() ns.Dungeons.Toggle() end)

    ns.UI.Resizable(frame, "Journal", -152)

    local talents = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    talents:SetSize(70, 22)
    talents:SetPoint("TOPRIGHT", -198, -5)
    talents:SetText("Talents")
    talents:SetScript("OnClick", function() ns.Talents.Toggle() end)

    frame.back = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    frame.back:SetSize(70, 22)
    frame.back:SetPoint("TOPRIGHT", -20, -66)
    frame.back:SetText("Back")
    frame.back:SetScript("OnClick", function()
        openPlace = nil
        frame.scroll:SetVerticalScroll(0)
        Journal.Render()
    end)

    frame.scroll = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
    frame.scroll:SetPoint("TOPLEFT", 204, -132)
    frame.scroll:SetPoint("BOTTOMRIGHT", -34, 18)
    frame.content = CreateFrame("Frame", nil, frame.scroll)
    frame.content:SetSize(480, 10)
    frame.scroll:SetScrollChild(frame.content)

    ns.Theme.Apply(frame)
    frame.motto:Hide()
    frame:Hide()
end

function Journal.SetDark(on)
    RetroTrailsDB.journalDark = on and true or false
    if not frame then return end
    PageColour()
    for _, s in ipairs(inked) do InkColour(s) end
    frame.shade:SetText(Dark() and "Light" or "Black")
    if frame:IsShown() then Journal.Render() end
end

function Journal.Toggle()
    if not frame then Build() end
    if frame:IsShown() then frame:Hide() return end
    frame:Show()
    Scan()
    Journal.Render()
end

function Journal.Retheme()
    if frame then
        ns.Theme.Apply(frame)
        frame.motto:Hide()
        Journal.Render()
    end
end
