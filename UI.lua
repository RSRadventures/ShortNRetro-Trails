-- The tracker and the step-by-step window.
local _, ns = ...

local UI = {}
ns.UI = UI

local Data, Comms = ns.Data, ns.Comms

local TYPES = {
    normal     = { label = "Normal",     icon = "Interface\\GossipFrame\\AvailableQuestIcon" },
    dungeon    = { label = "Dungeon",    icon = "Interface\\Icons\\INV_Misc_Key_03" },
    raid       = { label = "Raid",       icon = "Interface\\Icons\\INV_Misc_Head_Dragon_01" },
    profession = { label = "Profession", icon = "Interface\\Icons\\Trade_BlackSmithing" },
    class      = { label = "Class",      icon = "Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES" },
    elite      = { label = "Group",      icon = "Interface\\Icons\\Ability_Warrior_BattleShout" },
    pvp        = { label = "PvP",        icon = "Interface\\Icons\\INV_BannerPVP_02" },
}

local STATE_TEXT = {
    done = "|cff40ff40[Done]|r",
    log  = "|cffffd100[In log]|r",
    todo = "|cffbbbbbb[To do]|r",
}

local function Icon(kind, class)
    local path = TYPES[kind].icon
    -- Class quests wear our own class badge.
    if kind == "class" and class and ns.Theme.classes[class] then
        path = "Interface\\AddOns\\RetroTrails\\Art\\" .. class
    end
    return ("|T%s:14:14|t"):format(path)
end

local function Tag(id)
    return " |cff999999#" .. id .. "|r"
end

-- Addons cannot open a browser, so offer the Wowhead address ready to copy.
local linkBox
function UI.ShowLink(id, address, heading)
    if not linkBox then
        linkBox = CreateFrame("Frame", "RetroTrailsLink", UIParent, "BackdropTemplate")
        linkBox:SetSize(400, 84)
        linkBox:SetPoint("CENTER", 0, 160)
        linkBox:SetFrameStrata("FULLSCREEN_DIALOG")
        linkBox:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14,
            insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        linkBox:SetBackdropColor(0, 0, 0, 0.95)
        linkBox.title = linkBox:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        linkBox.title:SetPoint("TOPLEFT", 12, -12)
        linkBox.title:SetWidth(350)
        linkBox.title:SetWordWrap(false)
        local edit = CreateFrame("EditBox", nil, linkBox, "InputBoxTemplate")
        edit:SetSize(368, 24)
        edit:SetPoint("BOTTOM", 2, 14)
        edit:SetAutoFocus(false)
        edit:SetScript("OnEscapePressed", function() linkBox:Hide() end)
        linkBox.edit = edit
        local close = CreateFrame("Button", nil, linkBox, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", 0, 0)
    end
    linkBox.title:SetText((heading or Data.Name(id)) .. " - press Ctrl+C to copy")
    linkBox.edit:SetText(address or ("https://www.wowhead.com/forever/quest=" .. id))
    linkBox:Show()
    linkBox.edit:SetFocus()
    linkBox.edit:HighlightText()
end

---------------------------------------------------------------------------
-- Small - and + buttons that resize a window and remember the size.
---------------------------------------------------------------------------
function UI.Resizable(f, key, right)
    RetroTrailsDB.scale = RetroTrailsDB.scale or {}
    local function scaleOf() return RetroTrailsDB.scale[key] or 1 end
    f:SetScale(scaleOf())

    local function resize(step)
        local old = scaleOf()
        local new = math.max(0.5, math.min(1.4, math.floor((old + step) * 10 + 0.5) / 10))
        if new == old then return end
        -- positions are measured in the window's own size, so convert them
        local left, top = f:GetLeft(), f:GetTop()
        RetroTrailsDB.scale[key] = new
        f:SetScale(new)
        if left and top then
            left, top = left * old / new, top * old / new
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
            RetroTrailsDB.pos[key] = { "TOPLEFT", "BOTTOMLEFT", left, top }
        end
    end

    for i, sign in ipairs({ "+", "-" }) do
        local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        b:SetSize(20, 18)
        b:SetPoint("TOPRIGHT", right - (i - 1) * 21, -6)
        b:SetText(sign)
        b:SetScript("OnClick", function() resize(sign == "+" and 0.1 or -0.1) end)
    end
end

---------------------------------------------------------------------------
-- Quest text size, separate from the window size so shrinking a window
-- doesn't have to mean tiny writing.
---------------------------------------------------------------------------
local textWindows = {}

local function ApplyFont(line)
    local base = GameFontHighlightSmall
    if not (base and base.GetFont and line.SetFont) then return end
    local file, size, flags = base:GetFont()
    if file then line:SetFont(file, RetroTrailsDB.textSize or size, flags or "") end
end

-- step is +1 or -1
function UI.TextSize(step)
    local size = RetroTrailsDB.textSize
    if not size then
        local base = GameFontHighlightSmall
        size = base and base.GetFont and select(2, base:GetFont()) or 10
        size = math.floor(size + 0.5)
    end
    RetroTrailsDB.textSize = math.max(8, math.min(20, size + step))
    for _, f in ipairs(textWindows) do f:Reflow() end
    return RetroTrailsDB.textSize
end

---------------------------------------------------------------------------
-- A movable, scrollable window made of clickable text rows
---------------------------------------------------------------------------
local function MakeWindow(key, title, width, height, defaultX)
    local f = CreateFrame("Frame", "RetroTrails" .. key, UIParent, "BackdropTemplate")
    f:SetSize(width, height)
    local pos = RetroTrailsDB.pos[key]
    if pos then
        f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
    else
        f:SetPoint("CENTER", UIParent, "CENTER", defaultX, 0)
    end
    f:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    f:SetBackdropColor(0, 0, 0, 0.85)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relative, x, y = self:GetPoint()
        RetroTrailsDB.pos[key] = { point, relative, x, y }
    end)

    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.title:SetPoint("TOPLEFT", 52, -10)
    f.title:SetWidth(width - 215)
    f.title:SetJustifyH("LEFT")
    f.title:SetWordWrap(false)
    f.title:SetText(title)

    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 0, 0)
    close:SetScript("OnClick", function()
        f:Hide()
        if key == "Tracker" then RetroTrailsDB.showTracker = false end
    end)

    UI.Resizable(f, key, -30)

    local scroll = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 8, -52)
    scroll:SetPoint("BOTTOMRIGHT", -28, 34)

    local logo = f:CreateTexture(nil, "OVERLAY")
    logo:SetTexture("Interface\\AddOns\\RetroTrails\\Art\\Logo")
    logo:SetSize(112, 28)
    logo:SetPoint("BOTTOMLEFT", 8, 5)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(width - 36, 10)
    scroll:SetScrollChild(content)

    ns.Theme.Apply(f)

    local rows, used, offset = {}, 0, 0

    -- Grows or shrinks to show every line, up to most of the screen height.
    -- The top edge stays where it is.
    function f:Fit()
        if RetroTrailsDB.folded and RetroTrailsDB.folded[key] then return end
        local left, top = self:GetLeft(), self:GetTop()
        if left and top then
            self:ClearAllPoints()
            self:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
        end
        local most = math.floor((UIParent.GetHeight and UIParent:GetHeight() or 768) * 0.7)
        local wanted = offset + 52 + 34
        self:SetHeight(math.max(140, math.min(wanted, most)))
        if scroll.ScrollBar then scroll.ScrollBar:SetShown(wanted > most) end
        if wanted <= most then scroll:SetVerticalScroll(0) end
    end

    function f:Clear()
        used, offset = 0, 0
        for _, row in ipairs(rows) do row:Hide() end
    end

    function f:Line(text, indent, onClick, onEnter)
        used = used + 1
        local row = rows[used]
        if not row then
            row = CreateFrame("Button", nil, content)
            row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            row.text:SetPoint("TOPLEFT")
            row.text:SetJustifyH("LEFT")
            row.text:SetJustifyV("TOP")
            row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            rows[used] = row
        end
        indent = indent or 0
        local textWidth = width - 40 - indent
        ApplyFont(row.text)
        row.indent = indent
        row.text:SetWidth(textWidth)
        row.text:SetText(text)
        local h = math.max(14, row.text:GetStringHeight() or 14) + 2
        row:SetSize(textWidth, h)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", indent, -offset)
        row:SetScript("OnClick", onClick)
        row:SetScript("OnEnter", onEnter)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        row:Show()
        offset = offset + h
        content:SetHeight(offset)
    end

    -- Redraws the lines already shown after the text size changes.
    function f:Reflow()
        offset = 0
        for i = 1, used do
            local row = rows[i]
            ApplyFont(row.text)
            local h = math.max(14, row.text:GetStringHeight() or 14) + 2
            row:SetHeight(h)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", row.indent, -offset)
            offset = offset + h
        end
        content:SetHeight(math.max(10, offset))
        if self:IsShown() then self:Fit() end
    end

    for i, label in ipairs({ "A+", "A-" }) do
        local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        b:SetSize(28, 18)
        b:SetPoint("TOPRIGHT", -76 - (i - 1) * 29, -6)
        b:SetText(label)
        b:SetScript("OnClick", function() UI.TextSize(label == "A+" and 1 or -1) end)
    end
    textWindows[#textWindows + 1] = f

    -- "_" folds the window to its title bar.
    local fold = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    fold:SetSize(26, 18)
    fold:SetPoint("TOPRIGHT", -134, -6)

    -- only the tracker remembers being folded between logins
    if key ~= "Tracker" and RetroTrailsDB.folded then RetroTrailsDB.folded[key] = nil end

    function f:Fold(folded)
        RetroTrailsDB.folded = RetroTrailsDB.folded or {}
        RetroTrailsDB.folded[key] = folded or nil
        fold:SetText(folded and "^" or "_")
        -- everything along the bottom goes away with the lines
        for _, child in ipairs({ self:GetChildren() }) do
            local point = child.GetPoint and child:GetPoint()
            if child == scroll or point == "BOTTOMRIGHT" then child:SetShown(not folded) end
        end
        scroll:SetShown(not folded)
        logo:SetShown(not folded)
        if folded then
            local left, top = self:GetLeft(), self:GetTop()
            if left and top then
                self:ClearAllPoints()
                self:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
            end
            self:SetHeight(50)
        else
            self:Fit()
        end
    end
    fold:SetScript("OnClick", function()
        f:Fold(not (RetroTrailsDB.folded and RetroTrailsDB.folded[key]))
    end)
    fold:SetText("_")

    return f
end

-- One line per objective: how far along, and how many are still needed.
local function ProgressLines(id, progress)
    local lines = {}
    if progress.complete then return { "|cff40ff40Ready to turn in|r" } end
    local mine = C_QuestLog.GetQuestObjectives(id) or {}
    for i, o in ipairs(progress.objectives) do
        -- Borrow the objective's name from your own game, without your own count.
        local name = mine[i] and mine[i].text or ""
        name = name:gsub("%s*:?%s*%d+/%d+%s*:?%s*", "")
        if name == "" then name = "Objective " .. i end
        local left = math.max(0, o.need - o.have)
        lines[#lines + 1] = ("%s: %d/%d%s"):format(name, o.have, o.need,
            left > 0 and (" (" .. left .. " more)") or " (done)")
    end
    if #lines == 0 then lines[1] = "In progress" end
    return lines
end

UI.MakeWindow = MakeWindow

---------------------------------------------------------------------------
-- Step-by-step window
---------------------------------------------------------------------------
local function Where(spot)
    if not spot then return "location unknown" end
    local text = spot.name
    if spot.label then text = text .. " (" .. spot.label .. ")" end
    if spot.zone then text = text .. ", " .. spot.zone end
    if spot.x and spot.y then text = text .. (" %.1f, %.1f"):format(spot.x, spot.y) end
    return text
end

-- Open the world map on the spot, mark it, and point the arrow there.
local function Waypoint(spot)
    if not (spot and spot.map and spot.x and spot.y and spot.x >= 0) then
        ns.Print(spot and (Where(spot) .. " - there is no map position for it (dungeons have none).")
            or "No map position known for that step.")
        return
    end
    if TomTom and TomTom.AddWaypoint then
        TomTom:AddWaypoint(spot.map, spot.x / 100, spot.y / 100, { title = spot.name, from = "ShortNRetro Forever" })
    end
    ns.Route.Track(spot.name, { spot })
    ns.QuestMap.Spotlight(spot)
    -- the game does not let addons open the map in a fight
    if InCombatLockdown and InCombatLockdown() then
        ns.Print(Where(spot) .. " - marked on your map. Open it after the fight.")
    elseif OpenWorldMap then
        OpenWorldMap(spot.map)
    elseif WorldMapFrame then
        ShowUIPanel(WorldMapFrame)
        WorldMapFrame:SetMapID(spot.map)
    end
end
UI.ShowOnMap = Waypoint

local function RenderSteps()
    local f, target = UI.steps, UI.target
    if not (f and f:IsShown() and target) then return end
    f:Clear()
    f.title:SetText(Data.Name(target) .. Tag(target))

    if not Data.HasProvider() then
        f:Line("|cffff6060QuestieDB (or Questie) is not loaded yet, so prerequisites are unknown.|r")
    end

    local steps, truncated = Data.Chain(target)
    if truncated then f:Line("|cffff6060Very long chain: only part of it is shown.|r") end

    for number, step in ipairs(steps) do
        local id = step.id
        local state = Data.State(id)
        local kind, class = Data.Type(id)
        local spot = state == "log" and Data.TurnIn(id) or Data.Giver(id)

        f:Line(("%d. %s %s %s%s"):format(number, Icon(kind, class), STATE_TEXT[state], Data.Title(id), Tag(id)), 0,
            function(_, button)
                if IsShiftKeyDown and IsShiftKeyDown() then ns.Route.Toggle(id)
                elseif button == "RightButton" then UI.ShowLink(id) else Waypoint(spot) end
            end)

        local reason = Data.ObsoleteReason(id)
        if reason then f:Line("|cffff6060Warning: " .. reason .. "|r", 14) end

        local leadsTo, leadIns = Data.Breadcrumbs(id)
        for _, follow in ipairs(leadsTo) do
            f:Line("|cff66ccffBreadcrumb for: " .. Data.Name(follow) .. "|r", 14)
        end

        if state ~= "done" then
            for _, lead in ipairs(leadIns) do
                if Data.State(lead) == "todo" and state == "todo" then
                    f:Line("|cff66ccffOptional breadcrumb first: " .. Data.Name(lead) .. " from "
                        .. Where(Data.Giver(lead)) .. "|r", 14, function() Waypoint(Data.Giver(lead)) end)
                end
            end
            if state == "todo" then
                f:Line("Accept: " .. Where(Data.Giver(id)), 14, function() Waypoint(Data.Giver(id)) end)
                f:Line("|cff88ccff> Show quest giver on map|r", 24, function() Waypoint(Data.Giver(id)) end)
            end
            for _, objective in ipairs(Data.Objectives(id)) do
                local colour = objective.done and "|cff40ff40" or "|cffffffff"
                f:Line(colour .. "- " .. objective.text .. "|r", 14)
            end
            f:Line("Turn in: " .. Where(Data.TurnIn(id)), 14, function() Waypoint(Data.TurnIn(id)) end)
            if state == "log" then
                f:Line("|cff88ccff> Show turn-in on map|r", 24, function() Waypoint(Data.TurnIn(id)) end)
            end
            if #step.alternatives > 0 then
                local names = {}
                for _, alt in ipairs(step.alternatives) do names[#names + 1] = Data.Name(alt) .. Tag(alt) end
                f:Line("|cffaaaaaaOr instead: " .. table.concat(names, ", ") .. "|r", 14)
            end
            if #step.notes > 0 then
                f:Line("|cffaaaaaaOther requirements (Grail): " .. table.concat(step.notes, ", ") .. "|r", 14)
            end
        end
    end

    f:Line(" ")
    f:Line("|cffffd100Your group on " .. Data.Name(target) .. "|r")
    local members = Comms.Group(target)
    if #members == 0 then f:Line("You are not in a group.", 14) end
    for _, m in ipairs(members) do
        local status
        if not m.hasAddon then status = "|cff888888no ShortNRetro Forever detected|r"
        elseif m.state == "done" then status = "|cff40ff40completed|r"
        elseif m.state == "log" then status = "|cffffd100on it|r"
        elseif m.state == "todo" then status = "not done"
        else status = "has ShortNRetro Forever, waiting for answer" end
        f:Line(m.name .. ": " .. status, 14)
        if m.progress then
            for _, line in ipairs(ProgressLines(target, m.progress)) do f:Line(line, 28) end
        end
    end
end

function UI.ShowSteps(id)
    UI.target = id
    ns.QuestMap.hidden = false
    ns.QuestMap.Invalidate()
    UI.steps = UI.steps or MakeWindow("Steps", "Quest steps", 420, 440, 120)
    UI.steps:SetFrameStrata("DIALOG")   -- in front of the journal
    UI.steps:Show()
    Comms.Ask(id)
    RenderSteps()
end

---------------------------------------------------------------------------
-- Group window: every quest each group member has
---------------------------------------------------------------------------
local function RenderGroup()
    local f = UI.group
    if not (f and f:IsShown()) then return end
    f:Clear()
    local members = Comms.Group(0)
    if #members == 0 then f:Line("You are not in a group.") end
    for _, m in ipairs(members) do
        f:Line("|cffffd100" .. m.name .. "|r")
        if not m.hasAddon then
            f:Line("|cff888888no ShortNRetro Forever detected|r", 12)
        else
            local ids = {}
            for id in pairs(m.log) do ids[#ids + 1] = id end
            table.sort(ids)
            if #ids == 0 then f:Line("No quests received yet.", 12) end
            for _, id in ipairs(ids) do
                local mine = Data.InLog(id) and " |cff40ff40(you have it)|r" or ""
                f:Line(Icon(Data.Type(id)) .. " " .. Data.Title(id) .. Tag(id) .. mine, 12, function(_, button)
                    if IsShiftKeyDown and IsShiftKeyDown() then ns.Route.Toggle(id)
                    elseif button == "RightButton" then UI.ShowLink(id) else UI.ShowSteps(id) end
                end)
                for _, line in ipairs(ProgressLines(id, m.log[id])) do f:Line(line, 28) end
            end
        end
    end
end

function UI.ToggleGroup()
    if UI.group and UI.group:IsShown() then UI.group:Hide() return end
    if not UI.group then
        UI.group = MakeWindow("Group", "Group quests", 340, 420, -240)
        local tags = CreateFrame("Button", nil, UI.group, "UIPanelButtonTemplate")
        tags:SetSize(80, 22)
        tags:SetPoint("BOTTOMRIGHT", -8, 7)
        tags:SetText("Map tags")
        tags:SetScript("OnClick", function() ns.Map.ToggleTags() end)
    end
    UI.group:Show()
    RenderGroup()
end

---------------------------------------------------------------------------
-- Tracker
---------------------------------------------------------------------------
local function LogQuests()
    local list = {}
    for i = 1, C_QuestLog.GetNumQuestLogEntries() do
        local info = C_QuestLog.GetInfo(i)
        if info and not info.isHeader and not info.isHidden and info.questID and info.questID > 0 then
            list[#list + 1] = { id = info.questID, title = info.title }
        end
    end
    return list
end

local function Tooltip(row, id, kind)
    GameTooltip:SetOwner(row, "ANCHOR_LEFT")
    GameTooltip:AddLine(Data.Title(id))
    GameTooltip:AddLine(TYPES[kind].label .. " quest", 1, 1, 1)
    local leadsTo = Data.Breadcrumbs(id)
    for _, follow in ipairs(leadsTo) do
        GameTooltip:AddLine("Breadcrumb for " .. Data.Name(follow), 0.4, 0.8, 1)
    end
    for _, m in ipairs(Comms.Group(id)) do
        local status = not m.hasAddon and "no ShortNRetro Forever" or (m.state == "done" and "completed")
            or (m.state == "log" and "on it") or (m.state == "todo" and (Data.Repeatable(id) and "|cff4db8ffrepeatable|r" or "not done")) or "?"
        GameTooltip:AddDoubleLine(m.name, status, 1, 1, 1, 0.8, 0.8, 0.8)
    end
    GameTooltip:AddLine("Click: steps. Shift-click: route. Right-click: Wowhead", 0.5, 0.5, 0.5)
    GameTooltip:Show()
end

local function RenderTracker()
    local f = UI.tracker
    if not (f and f:IsShown()) then return end
    f:Clear()
    local quests = LogQuests()
    if #quests == 0 then f:Line("No quests in your log.") end
    for _, quest in ipairs(quests) do
        local id = quest.id
        local kind, class = Data.Type(id)
        local suffix = ""
        local leadsTo = Data.Breadcrumbs(id)
        if #leadsTo > 0 then suffix = " |cff66ccff(breadcrumb)|r" end

        local users, done = 0, 0
        for _, m in ipairs(Comms.Group(id)) do
            if m.hasAddon then
                users = users + 1
                if m.state == "done" then done = done + 1 end
                if not m.state then Comms.Ask(id) end
            end
        end
        if users > 0 then suffix = suffix .. (" |cffaaaaaa[%d/%d]|r"):format(done, users) end

        f:Line(Icon(kind, class) .. " " .. Data.Title(id, quest.title) .. Tag(id) .. suffix, 0,
            function(_, button)
                if IsShiftKeyDown and IsShiftKeyDown() then ns.Route.Toggle(id)
                elseif button == "RightButton" then UI.ShowLink(id) else UI.ShowSteps(id) end
            end,
            function(row) Tooltip(row, id, kind) end)
        for _, objective in ipairs(Data.Objectives(id)) do
            local colour = objective.done and "|cff40ff40" or "|cffcccccc"
            f:Line(colour .. objective.text .. "|r", 18)
        end
    end
    f:Fit()
end

function UI.ShowTracker(show)
    RetroTrailsDB.showTracker = show
    if show then
        if not UI.tracker then
            UI.tracker = MakeWindow("Tracker", "My quests", 340, 360, 420)
            local book = CreateFrame("Button", nil, UI.tracker, "UIPanelButtonTemplate")
            book:SetSize(70, 22)
            book:SetPoint("BOTTOMRIGHT", -8, 7)
            book:SetText("Journal")
            book:SetScript("OnClick", function() ns.Journal.Toggle() end)
            local route = CreateFrame("Button", nil, UI.tracker, "UIPanelButtonTemplate")
            route:SetSize(60, 22)
            route:SetPoint("BOTTOMRIGHT", -82, 7)
            route:SetText("Route")
            route:SetScript("OnClick", function() ns.Route.ToggleWindow() end)
            local crafts = CreateFrame("Button", nil, UI.tracker, "UIPanelButtonTemplate")
            crafts:SetSize(56, 22)
            crafts:SetPoint("BOTTOMRIGHT", -144, 7)
            crafts:SetText("Crafts")
            crafts:SetScript("OnClick", function() ns.Crafts.Toggle() end)
        end
        UI.tracker:Show()
        RenderTracker()
        if RetroTrailsDB.folded and RetroTrailsDB.folded.Tracker then UI.tracker:Fold(true) end
    elseif UI.tracker then
        UI.tracker:Hide()
    end
end

function UI.Retheme()
    if UI.tracker then ns.Theme.Apply(UI.tracker) end
    if UI.steps then ns.Theme.Apply(UI.steps) end
    if UI.group then ns.Theme.Apply(UI.group) end
end

-- Many events arrive together, so redraw at most once per half second.
local pending = false
function UI.Refresh()
    if pending then return end
    pending = true
    C_Timer.After(0.5, function()
        pending = false
        RenderTracker()
        RenderSteps()
        RenderGroup()
        if ns.Dungeons then ns.Dungeons.Render() end
    end)
end
