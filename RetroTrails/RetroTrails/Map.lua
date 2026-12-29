-- The world map: coloured markers for your group, and your own Trail Pins.
-- Member tags are yours alone; pins can be shared with the group.
local _, ns = ...

local Map = {}
ns.Map = Map

local ART = "Interface\\AddOns\\RetroTrails\\Art\\Tag"
local ICONS = { "Star", "Heart", "Paw", "Skull", "Shield", "Moon", "Bolt", "Flag" }
local COLOURS = {
    { "Gold", 1.00, 0.82, 0.20 }, { "Pink", 1.00, 0.45, 0.70 }, { "Sky", 0.35, 0.75, 1.00 },
    { "Green", 0.40, 0.90, 0.35 }, { "Red", 1.00, 0.28, 0.25 }, { "Purple", 0.72, 0.45, 1.00 },
    { "Orange", 1.00, 0.55, 0.12 }, { "White", 1.00, 1.00, 1.00 },
}

local function Readable(value)
    return value ~= nil and not (issecretvalue and issecretvalue(value))
end

-- Everyone in the group but you: { unit, name, index }
local function Members()
    local list = {}
    local prefix, count = "party", GetNumSubgroupMembers()
    if IsInRaid() then prefix, count = "raid", GetNumGroupMembers() end
    if not IsInGroup() then count = 0 end
    for i = 1, count do
        local unit = prefix .. i
        if UnitExists(unit) and not UnitIsUnit(unit, "player") then
            local name = GetUnitName(unit, true)
            if Readable(name) then list[#list + 1] = { unit = unit, name = name, index = i } end
        end
    end
    return list
end

-- Saved choice, or a different default for each group slot.
local function TagFor(member)
    local saved = RetroTrailsDB.tags and RetroTrailsDB.tags[member.name]
    local icon = saved and saved.icon or (member.index - 1) % #ICONS + 1
    local colour = saved and saved.colour or (member.index - 1) % #COLOURS + 1
    return icon, colour
end

-- Left click: next shape.  Right click: next colour.
local function Cycle(member, button)
    local icon, colour = TagFor(member)
    if button == "RightButton" then
        colour = colour % #COLOURS + 1
    else
        icon = icon % #ICONS + 1
    end
    RetroTrailsDB.tags = RetroTrailsDB.tags or {}
    RetroTrailsDB.tags[member.name] = { icon = icon, colour = colour }
    Map.Update()
    Map.RenderTags()
end

---------------------------------------------------------------------------
-- Markers on the world map
---------------------------------------------------------------------------
local pins, canvas = {}, nil

local function Pin(i)
    if pins[i] then return pins[i] end
    local pin = CreateFrame("Button", nil, canvas)
    pin:SetSize(26, 26)
    pin:SetFrameStrata("HIGH")
    pin.icon = pin:CreateTexture(nil, "OVERLAY")
    pin.icon:SetAllPoints()
    pin.label = pin:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    pin.label:SetPoint("TOP", pin, "BOTTOM", 0, 1)
    pin:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    pin:SetScript("OnClick", function(self, button) Cycle(self.member, button) end)
    pins[i] = pin
    return pin
end

local markers, DrawPins   -- defined with the Trail Pins below

function Map.Update()
    if not (canvas and WorldMapFrame:IsShown()) then return end
    DrawPins()
    ns.QuestMap.Draw(canvas, WorldMapFrame:GetMapID(), UIParent:GetEffectiveScale() / canvas:GetEffectiveScale())
    ns.Nodes.Draw(canvas, WorldMapFrame:GetMapID(), UIParent:GetEffectiveScale() / canvas:GetEffectiveScale())
    local mapID = WorldMapFrame:GetMapID()
    local width, height = canvas:GetWidth(), canvas:GetHeight()
    -- Keep markers the same size on screen however far the map is zoomed.
    local scale = UIParent:GetEffectiveScale() / canvas:GetEffectiveScale()
    local used = 0
    for _, member in ipairs(Members()) do
        -- The game gives no position inside dungeons, or for players on another continent.
        local ok, position = pcall(C_Map.GetPlayerMapPosition, mapID, member.unit)
        if ok and position then
            local x, y = position:GetXY()
            if Readable(x) and Readable(y) and x > 0 and x < 1 and y > 0 and y < 1 then
                used = used + 1
                local pin = Pin(used)
                local icon, colour = TagFor(member)
                local c = COLOURS[colour]
                pin.member = member
                pin.icon:SetTexture(ART .. ICONS[icon])
                pin.icon:SetVertexColor(c[2], c[3], c[4])
                pin.label:SetText(Ambiguate(member.name, "short"))
                pin.label:SetTextColor(c[2], c[3], c[4])
                pin:SetScale(scale)
                pin:ClearAllPoints()
                pin:SetPoint("CENTER", canvas, "TOPLEFT", x * width / scale, -y * height / scale)
                pin:Show()
            end
        end
    end
    for i = used + 1, #pins do pins[i]:Hide() end
end

---------------------------------------------------------------------------
-- Trail Pins
---------------------------------------------------------------------------
local MAX_NOTE, MAX_FROM_ONE = 60, 30
markers = {}
local editor, placer

local function Pins()
    RetroTrailsDB.pins = RetroTrailsDB.pins or {}
    return RetroTrailsDB.pins
end

-- Notes travel between players, so strip anything the game reads as formatting.
local function Clean(note)
    return (tostring(note or ""):gsub("|", ""):gsub("%c", " "):sub(1, MAX_NOTE))
end

local function Position(pin)
    local info = C_Map.GetMapInfo(pin.map)
    return ("%s %.1f, %.1f"):format(info and info.name or "Map " .. pin.map, pin.x * 100, pin.y * 100)
end

local function IndexOf(pin)
    for i, other in ipairs(Pins()) do
        if other == pin then return i end
    end
end

local function Marker(i)
    if markers[i] then return markers[i] end
    local m = CreateFrame("Button", nil, canvas)
    m:SetSize(24, 24)
    m:SetFrameStrata("HIGH")
    m.icon = m:CreateTexture(nil, "OVERLAY")
    m.icon:SetAllPoints()
    m:SetScript("OnClick", function(self) Map.Edit(self.pin) end)
    m:SetScript("OnEnter", function(self)
        local pin = self.pin
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(pin.note ~= "" and pin.note or "Trail Pin")
        GameTooltip:AddLine(Position(pin), 1, 1, 1)
        if pin.from then GameTooltip:AddLine("From " .. pin.from, 0.6, 0.8, 1) end
        GameTooltip:Show()
    end)
    m:SetScript("OnLeave", function() GameTooltip:Hide() end)
    markers[i] = m
    return m
end

function DrawPins()
    local mapID, used = WorldMapFrame:GetMapID(), 0
    local width, height = canvas:GetWidth(), canvas:GetHeight()
    local scale = UIParent:GetEffectiveScale() / canvas:GetEffectiveScale()
    for _, pin in ipairs(Pins()) do
        if pin.map == mapID then
            used = used + 1
            local m = Marker(used)
            local c = COLOURS[pin.colour] or COLOURS[1]
            m.pin = pin
            m.icon:SetTexture(ART .. (ICONS[pin.icon] or ICONS[1]))
            m.icon:SetVertexColor(c[2], c[3], c[4])
            m:SetScale(scale)
            m:ClearAllPoints()
            m:SetPoint("CENTER", canvas, "TOPLEFT", pin.x * width / scale, -pin.y * height / scale)
            m:Show()
        end
    end
    for i = used + 1, #markers do markers[i]:Hide() end
end

local function Changed()
    Map.Update()
    Map.RenderPins()
end

function Map.Add(mapID, x, y, note)
    local pin = { map = mapID, x = x, y = y, icon = #ICONS, colour = 1, note = Clean(note) }
    table.insert(Pins(), pin)
    Changed()
    return pin
end

-- A pin where your character is standing.
function Map.AddHere(note)
    local mapID = C_Map.GetBestMapForUnit("player")
    local position = mapID and C_Map.GetPlayerMapPosition(mapID, "player")
    if not position then
        ns.Print("The game gives no position here (inside dungeons, for example).")
        return
    end
    local x, y = position:GetXY()
    return Map.Add(mapID, x, y, note)
end

function Map.Share(pin)
    if not IsInGroup() then ns.Print("Join a group to share pins.") return end
    ns.Comms.Send(("P:%d:%d:%d:%d:%d:%s"):format(pin.map, pin.x * 10000 + 0.5, pin.y * 10000 + 0.5,
        pin.icon, pin.colour, Clean(pin.note)))
    ns.Print("Pin shared with your group.")
end

function Map.Receive(sender, message)
    local map, x, y, icon, colour, note = message:match("^P:(%d+):(%d+):(%d+):(%d+):(%d+):(.*)$")
    map, x, y = tonumber(map), tonumber(x), tonumber(y)
    if not map or x > 10000 or y > 10000 then return end
    local pin = { map = map, x = x / 10000, y = y / 10000, from = sender, note = Clean(note),
        icon = ICONS[tonumber(icon)] and tonumber(icon) or 1,
        colour = COLOURS[tonumber(colour)] and tonumber(colour) or 1 }
    local count = 0
    for i = #Pins(), 1, -1 do
        local other = Pins()[i]
        if other.from == sender then
            count = count + 1
            -- The same pin sent again replaces the old copy.
            if other.map == map and other.x == pin.x and other.y == pin.y then
                table.remove(Pins(), i)
                count = count - 1
            end
        end
    end
    if count >= MAX_FROM_ONE then return end
    table.insert(Pins(), pin)
    ns.Print(sender .. " shared a pin: " .. (pin.note ~= "" and pin.note .. " - " or "") .. Position(pin))
    Changed()
end

local function Panel(name, width, height)
    local f = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
    f:SetSize(width, height)
    f:SetPoint("CENTER", 0, 120)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:EnableMouse(true)
    f:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14,
        insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    f:SetBackdropColor(0.1, 0.07, 0.12, 0.97)
    return f
end

local function Button(parent, text, width, x, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 22)
    b:SetPoint("BOTTOMLEFT", x, 10)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
end

local function RefreshEditor()
    local pin = editor.pin
    local c = COLOURS[pin.colour]
    editor.icon:SetTexture(ART .. ICONS[pin.icon])
    editor.icon:SetVertexColor(c[2], c[3], c[4])
    editor.where:SetText(Position(pin))
end

function Map.Edit(pin)
    if not editor then
        editor = Panel("RetroTrailsPin", 340, 130)
        editor.icon = editor:CreateTexture(nil, "OVERLAY")
        editor.icon:SetSize(30, 30)
        editor.icon:SetPoint("TOPLEFT", 12, -12)
        editor.where = editor:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        editor.where:SetPoint("TOPLEFT", 50, -20)
        local box = CreateFrame("EditBox", nil, editor, "InputBoxTemplate")
        box:SetSize(308, 24)
        box:SetPoint("TOPLEFT", 18, -54)
        box:SetAutoFocus(false)
        box:SetMaxLetters(MAX_NOTE)
        box:SetScript("OnTextChanged", function(self) editor.pin.note = Clean(self:GetText()) end)
        box:SetScript("OnEnterPressed", function() editor:Hide() end)
        box:SetScript("OnEscapePressed", function() editor:Hide() end)
        editor.box = box
        local function cycle(field, list)
            editor.pin[field] = editor.pin[field] % #list + 1
            RefreshEditor()
            Changed()
        end
        Button(editor, "Shape", 60, 10, function() cycle("icon", ICONS) end)
        Button(editor, "Colour", 60, 72, function() cycle("colour", COLOURS) end)
        Button(editor, "Share", 60, 134, function() Map.Share(editor.pin) end)
        Button(editor, "Delete", 60, 196, function()
            local i = IndexOf(editor.pin)
            if i then table.remove(Pins(), i) end
            editor:Hide()
            Changed()
        end)
        Button(editor, "Done", 60, 270, function() editor:Hide() Changed() end)
    end
    editor.pin = pin
    editor.box:SetText(pin.note)
    RefreshEditor()
    editor:Show()
end

-- After pressing "+ Pin", the next click on the map drops one there.
function Map.StartPlacing()
    if not canvas then return end
    if not placer then
        placer = CreateFrame("Button", nil, canvas)
        placer:SetAllPoints()
        placer:SetFrameStrata("DIALOG")
        placer:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        placer:SetScript("OnClick", function(self, button)
            self:Hide()
            if button == "RightButton" then return end
            local cursorX, cursorY = GetCursorPosition()
            local s = canvas:GetEffectiveScale()
            local x = (cursorX / s - canvas:GetLeft()) / canvas:GetWidth()
            local y = (canvas:GetTop() - cursorY / s) / canvas:GetHeight()
            if x >= 0 and x <= 1 and y >= 0 and y <= 1 then
                Map.Edit(Map.Add(WorldMapFrame:GetMapID(), x, y))
            end
        end)
    end
    placer:Show()
    ns.Print("Click the map to drop your pin (right-click cancels).")
end

local list

function Map.RenderPins()
    if not (list and list:IsShown()) then return end
    list:Clear()
    if #Pins() == 0 then list:Line("No pins yet. Open the map and press + Pin.") end
    for _, pin in ipairs(Pins()) do
        local c = COLOURS[pin.colour] or COLOURS[1]
        list:Line(("|T%s:14:14:0:0:64:64:0:64:0:64:%d:%d:%d|t %s  |cff999999%s%s|r"):format(
            ART .. (ICONS[pin.icon] or ICONS[1]), c[2] * 255, c[3] * 255, c[4] * 255,
            pin.note ~= "" and pin.note or "Trail Pin", Position(pin), pin.from and (" from " .. pin.from) or ""),
            0, function() Map.Edit(pin) end)
    end
end

function Map.TogglePins()
    if list and list:IsShown() then list:Hide() return end
    list = list or ns.UI.MakeWindow("Pins", "Trail Pins", 380, 340, 0)
    list:SetFrameStrata("DIALOG")
    list:Show()
    Map.RenderPins()
end

local function MapButtons()
    local parent = WorldMapFrame.ScrollContainer
    local function add(text, x, onClick)
        local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
        b:SetSize(72, 22)
        b:SetPoint("BOTTOMLEFT", x, 44)   -- above the map coordinates
        b:SetFrameStrata("DIALOG")
        b:SetText(text)
        b:SetScript("OnClick", onClick)
    end
    add("+ Pin", 8, Map.StartPlacing)
    add("My pins", 82, Map.TogglePins)
    add("Group tags", 156, Map.ToggleTags)
    add("Quests", 230, function() ns.QuestMap.ToggleStarts() end)
    add("Clear path", 304, function() ns.QuestMap.ClearPath() end)
    add("Gathering", 378, function() ns.Nodes.Toggle() end)
    add("Objectives", 452, function() ns.QuestMap.ToggleObjectives() end)
end

-- Called at login; the updater only runs while the map is open.
function Map.Init()
    if canvas or not (WorldMapFrame and WorldMapFrame.ScrollContainer) then return end
    canvas = WorldMapFrame.ScrollContainer.Child
    MapButtons()
    local updater, since = CreateFrame("Frame", nil, canvas), 0
    updater:SetScript("OnUpdate", function(_, elapsed)
        since = since + elapsed
        if since < 0.2 then return end
        since = 0
        Map.Update()
    end)
end

---------------------------------------------------------------------------
-- The tag chooser
---------------------------------------------------------------------------
local window

function Map.RenderTags()
    if not (window and window:IsShown()) then return end
    window:Clear()
    local members = Members()
    if #members == 0 then window:Line("You are not in a group.") return end
    window:Line("|cffaaaaaaLeft-click changes the shape, right-click the colour.|r")
    for _, member in ipairs(members) do
        local icon, colour = TagFor(member)
        local c = COLOURS[colour]
        window:Line(("|T%s:14:14:0:0:64:64:0:64:0:64:%d:%d:%d|t %s  (%s %s)"):format(ART .. ICONS[icon],
            c[2] * 255, c[3] * 255, c[4] * 255, member.name, c[1], ICONS[icon]), 0,
            function(_, button) Cycle(member, button) end)
    end
end

function Map.ToggleTags()
    if window and window:IsShown() then window:Hide() return end
    window = window or ns.UI.MakeWindow("Tags", "Group tags", 320, 300, 0)
    window:SetFrameStrata("FULLSCREEN_DIALOG")   -- usable with the map open
    window:Show()
    Map.RenderTags()
end
