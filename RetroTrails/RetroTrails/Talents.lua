-- Trail Talents: plan your tree for PvP, PvE, raids or dungeons. It never spends points for you.
local _, ns = ...

local Talents = {}
ns.Talents = Talents

local SLOTS = { "PvP", "PvE", "Raids", "Dungeons" }
local CELL, ICON, TOP = 40, 32, 118
local MAX_POINTS = 51
-- the classic names, left to right
local TREES = {
    WARRIOR = { "Arms", "Fury", "Protection" }, PALADIN = { "Holy", "Protection", "Retribution" },
    HUNTER = { "Beast Mastery", "Marksmanship", "Survival" }, ROGUE = { "Assassination", "Combat", "Subtlety" },
    PRIEST = { "Discipline", "Holy", "Shadow" }, SHAMAN = { "Elemental", "Enhancement", "Restoration" },
    MAGE = { "Arcane", "Fire", "Frost" }, WARLOCK = { "Affliction", "Demonology", "Destruction" },
    DRUID = { "Balance", "Feral", "Restoration" },
}

-- Where to start for each kind of play. These follow how classic trees are usually
-- played; they are not tested "best builds" for Forever.
local ADVICE = {
    WARRIOR = { PvP = "Arms for damage.", PvE = "Arms or Fury for questing.",
        Raids = "Damage: Fury. Tank: Protection.", Dungeons = "Tank: Protection. Damage: Fury." },
    PALADIN = { PvP = "Holy to survive and heal, Retribution for damage.", PvE = "Retribution for questing.",
        Raids = "Healing: Holy.", Dungeons = "Healing: Holy. Tank: Protection." },
    HUNTER = { PvP = "Marksmanship.", PvE = "Beast Mastery for questing with your pet.",
        Raids = "Marksmanship.", Dungeons = "Marksmanship." },
    ROGUE = { PvP = "Subtlety.", PvE = "Combat.", Raids = "Combat.", Dungeons = "Combat." },
    PRIEST = { PvP = "Shadow for damage, Discipline to survive.", PvE = "Shadow for questing.",
        Raids = "Healing: Holy or Discipline.", Dungeons = "Healing: Holy." },
    SHAMAN = { PvP = "Elemental for burst damage.", PvE = "Enhancement for questing.",
        Raids = "Healing: Restoration.", Dungeons = "Healing: Restoration." },
    MAGE = { PvP = "Frost.", PvE = "Frost for safe questing.",
        Raids = "Frost or Fire.", Dungeons = "Frost." },
    WARLOCK = { PvP = "Destruction or Affliction.", PvE = "Affliction for questing.",
        Raids = "Destruction.", Dungeons = "Destruction or Affliction." },
    DRUID = { PvP = "Feral or Restoration.", PvE = "Feral for questing.",
        Raids = "Healing: Restoration.", Dungeons = "Healing: Restoration. Tank: Feral." },
}
Talents.advice = ADVICE

local frame, buttons = nil, {}
local reminded

local function Class()
    local _, class = UnitClass("player")
    return class
end

local function Saved()
    RetroTrailsDB.talents = RetroTrailsDB.talents or {}
    local mine = (UnitName("player") or "me") .. "-" .. (Class() or "")
    local db = RetroTrailsDB.talents
    db[mine] = db[mine] or { slot = "PvE", plans = {} }
    return db[mine]
end

local function Plan() local s = Saved() s.plans[s.slot] = s.plans[s.slot] or {} return s.plans[s.slot] end

---------------------------------------------------------------------------
-- Reading the real talent tree
---------------------------------------------------------------------------
local function Describe(configID, info)
    local entryID = (info.activeEntry and info.activeEntry.entryID) or (info.entryIDs and info.entryIDs[1])
    local entry = entryID and C_Traits.GetEntryInfo(configID, entryID)
    local def = entry and entry.definitionID and C_Traits.GetDefinitionInfo(entry.definitionID)
    if not def then return nil end
    local spell = def.spellID
    local name = def.overrideName or (spell and C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(spell))
    local icon = def.overrideIcon or (spell and C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(spell))
    return name or "Talent", icon or "Interface\\Icons\\INV_Misc_QuestionMark", spell
end

-- { nodes = { [id] = node }, order = { ids }, trees = count }, or nil with no talent system
function Talents.Read()
    if not (C_Traits and C_ClassTalents and C_ClassTalents.GetActiveConfigID) then return nil end
    local configID = C_ClassTalents.GetActiveConfigID()
    local config = configID and C_Traits.GetConfigInfo(configID)
    if not (config and config.treeIDs) then return nil end
    local tree = { nodes = {}, order = {}, trees = 0 }
    for _, treeID in ipairs(config.treeIDs) do
        for _, nodeID in ipairs(C_Traits.GetTreeNodes(treeID) or {}) do
            local info = C_Traits.GetNodeInfo(configID, nodeID)
            if info and info.posX and (info.maxRanks or 0) > 0 and info.isVisible ~= false then
                local name, icon, spell = Describe(configID, info)
                if name then
                    local targets = {}
                    for _, edge in ipairs(info.visibleEdges or {}) do targets[#targets + 1] = edge.targetNode end
                    tree.nodes[nodeID] = { id = nodeID, name = name, icon = icon, spell = spell, x = info.posX,
                        y = info.posY, max = info.maxRanks, rank = info.currentRank or 0, targets = targets,
                        needs = {} }
                    tree.order[#tree.order + 1] = nodeID
                end
            end
        end
    end
    if #tree.order == 0 then return nil end
    table.sort(tree.order)

    -- All three trees share one grid: a wide gap between columns starts the next tree.
    local columns, top = {}, nil
    for _, id in ipairs(tree.order) do
        columns[#columns + 1] = tree.nodes[id].x
        top = math.min(top or tree.nodes[id].y, tree.nodes[id].y)
    end
    table.sort(columns)
    local lefts = { columns[1] }
    for i = 2, #columns do
        if columns[i] - columns[i - 1] > 960 then lefts[#lefts + 1] = columns[i] end
    end
    tree.trees = #lefts
    for _, id in ipairs(tree.order) do
        local node = tree.nodes[id]
        for t = #lefts, 1, -1 do
            if node.x >= lefts[t] - 100 then
                node.tree, node.col = t, math.floor((node.x - lefts[t]) / 600 + 0.5)
                break
            end
        end
        node.row = math.floor((node.y - top) / 600 + 0.5)
        for _, target in ipairs(node.targets) do
            if tree.nodes[target] then table.insert(tree.nodes[target].needs, id) end
        end
    end
    -- a talent can never need one from a lower row; the game draws some links both ways
    for _, node in pairs(tree.nodes) do
        for i = #node.needs, 1, -1 do
            if tree.nodes[node.needs[i]].row > node.row then table.remove(node.needs, i) end
        end
    end
    return tree
end

---------------------------------------------------------------------------
-- The plan: talents in the order you want to take them
---------------------------------------------------------------------------
-- May one more point go in this node, given the points before it?
local function Allowed(tree, node, counts)
    if (counts[node.id] or 0) >= node.max then return false end
    local below = 0
    for id, n in pairs(counts) do
        local other = tree.nodes[id]
        if other.tree == node.tree and other.row < node.row then below = below + n end
    end
    if below < node.row * 5 then return false end
    for _, id in ipairs(node.needs) do
        if (counts[id] or 0) < tree.nodes[id].max then return false end
    end
    return true
end

-- Drops any point that is no longer legal. Returns the clean plan and ranks per node.
local function Check(tree, plan)
    local clean, counts = {}, {}
    for _, id in ipairs(plan) do
        local node = tree.nodes[id]
        if node and #clean < MAX_POINTS and Allowed(tree, node, counts) then
            counts[id] = (counts[id] or 0) + 1
            clean[#clean + 1] = id
        end
    end
    return clean, counts
end
Talents.Check = Check

local function Store(clean) Saved().plans[Saved().slot] = clean end

function Talents.Add(id)
    local tree = Talents.Read()
    if not tree then return end
    local plan, counts = Check(tree, Plan())
    if tree.nodes[id] and #plan < MAX_POINTS and Allowed(tree, tree.nodes[id], counts) then plan[#plan + 1] = id end
    Store(plan)
    Talents.Render()
end

function Talents.Remove(id)
    local tree = Talents.Read()
    if not tree then return end
    local plan = Check(tree, Plan())
    for i = #plan, 1, -1 do
        if plan[i] == id then table.remove(plan, i) break end
    end
    Store((Check(tree, plan)))
    Talents.Render()
end

-- Where the plan says your next point goes.
function Talents.Next()
    local tree = Talents.Read()
    if not tree then return nil end
    local wanted = {}
    for _, id in ipairs(Check(tree, Plan())) do
        wanted[id] = (wanted[id] or 0) + 1
        if tree.nodes[id].rank < wanted[id] then return tree.nodes[id], wanted[id] end
    end
end

local function Unspent(tree)
    local spent = 0
    for _, id in ipairs(tree.order) do spent = spent + tree.nodes[id].rank end
    return math.max(0, (UnitLevel("player") or 0) - 9 - spent)
end

-- Called on level up and login: say where the point goes, once per level.
function Talents.Remind()
    local tree = Talents.Read()
    local level = UnitLevel("player")
    if not tree or reminded == level or Unspent(tree) == 0 then return end
    local node, rank = Talents.Next()
    if not node then return end
    reminded = level
    ns.Print(("Talent point: your %s plan takes %s (rank %d) next."):format(Saved().slot, node.name, rank))
end

function Talents.CopyMine()
    local tree = Talents.Read()
    if not tree then return end
    local order = {}
    for _, id in ipairs(tree.order) do order[#order + 1] = tree.nodes[id] end
    table.sort(order, function(a, b)
        if a.row ~= b.row then return a.row < b.row end
        return a.id < b.id
    end)
    local plan = {}
    -- two passes, so talents that unlock others are in place first
    for _ = 1, 3 do
        local _, counts = Check(tree, plan)
        for _, node in ipairs(order) do
            while (counts[node.id] or 0) < node.rank and Allowed(tree, node, counts) do
                counts[node.id] = (counts[node.id] or 0) + 1
                plan[#plan + 1] = node.id
            end
        end
    end
    Store((Check(tree, plan)))
    Talents.Render()
end

---------------------------------------------------------------------------
-- Our ready-made picks
---------------------------------------------------------------------------
local shown = {}          -- slot -> which of its picks was loaded last

-- One point at a time, always the first talent on the list that can take it.
function Talents.Fill(order)
    local tree = Talents.Read()
    if not tree then return nil end
    local byName, list, missing = {}, {}, {}
    for _, id in ipairs(tree.order) do byName[tree.nodes[id].name:lower()] = tree.nodes[id] end
    for name in order:gmatch("[^;]+") do
        local bare, cap = name:match("^(.-)=(%d+)$")
        local node = byName[(bare or name):lower()]
        if node then
            list[#list + 1] = { node = node, cap = tonumber(cap) or node.max }
        else
            missing[#missing + 1] = bare or name
        end
    end
    local plan, counts = {}, {}
    while #plan < MAX_POINTS do
        local pick
        for _, want in ipairs(list) do
            local node = want.node
            if (counts[node.id] or 0) < want.cap and Allowed(tree, node, counts) then pick = node break end
        end
        if not pick then break end
        counts[pick.id] = (counts[pick.id] or 0) + 1
        plan[#plan + 1] = pick.id
    end
    return plan, missing
end

-- Loads the next of our picks for the selected kind of play.
function Talents.LoadPick()
    local picks = ns.Picks and ns.Picks[Class()]
    local slot = Saved().slot
    local keys = picks and picks.slots[slot]
    if not keys then return end
    shown[slot] = (shown[slot] or 0) % #keys + 1
    local pick = picks[keys[shown[slot]]]
    local plan, missing = Talents.Fill(pick[1])
    if not plan then ns.Print("Your talents can't be read yet. They open at level 10.") return end
    Store(plan)
    ns.Print(("Loaded the %s pick: %s, %d points.%s"):format(slot, pick.role, #plan,
        #missing > 0 and (" Your game has no talent called: " .. table.concat(missing, ", ")
            .. ". Those were skipped, so check the tree.") or ""))
    if #keys > 1 then ns.Print("Click again for the other choice.") end
    Talents.Render()
end

---------------------------------------------------------------------------
-- Sharing: talents are sent as their place in the sorted list, to stay short
---------------------------------------------------------------------------
local incoming

function Talents.Encode()
    local tree = Talents.Read()
    if not tree then return nil end
    local place = {}
    for i, id in ipairs(tree.order) do place[id] = i end
    local parts = {}
    for _, id in ipairs(Check(tree, Plan())) do parts[#parts + 1] = place[id] end
    return ("T:%s:%s:%s"):format(Saved().slot, Class(), table.concat(parts, ","))
end

function Talents.Share()
    local message = Talents.Encode()
    if not message or #Plan() == 0 then ns.Print("Plan some talents first.") return end
    if not IsInGroup() then ns.Print("Join a group to share your build.") return end
    ns.Comms.Send(message:sub(1, 255))
    ns.Print("Build sent to your group.")
end

function Talents.Receive(name, message)
    local slot, class, list = message:match("^T:(%a+):(%u+):([%d,]*)$")
    if not slot then return end
    local known = false
    for _, s in ipairs(SLOTS) do known = known or s == slot end
    if not known or class ~= Class() then return end     -- another class's build is no use to you
    incoming = { name = name, slot = slot, list = list }
    ns.Print(name .. " shared a " .. slot .. " build. Open /trails talents to use it.")
    Talents.Render()
end

function Talents.Accept()
    local tree = Talents.Read()
    if not (tree and incoming) then return end
    local plan = {}
    for n in incoming.list:gmatch("%d+") do plan[#plan + 1] = tree.order[tonumber(n)] end
    Saved().slot = incoming.slot
    Store((Check(tree, plan)))
    incoming = nil
    Talents.Render()
end

---------------------------------------------------------------------------
-- A plain list of your class's real talents, to copy and send
---------------------------------------------------------------------------
function Talents.ListText()
    local tree = Talents.Read()
    if not tree then return nil end
    local order = {}
    for _, id in ipairs(tree.order) do order[#order + 1] = tree.nodes[id] end
    table.sort(order, function(a, b)
        if a.tree ~= b.tree then return a.tree < b.tree end
        if a.row ~= b.row then return a.row < b.row end
        return a.col < b.col
    end)
    local lines = { "TALENTS " .. (Class() or "?") .. " (tree.row name max < needs)" }
    for _, node in ipairs(order) do
        local needs = {}
        for _, id in ipairs(node.needs) do needs[#needs + 1] = tree.nodes[id].name end
        lines[#lines + 1] = ("%d.%d %s %d%s"):format(node.tree, node.row, node.name, node.max,
            #needs > 0 and (" < " .. table.concat(needs, ", ")) or "")
    end
    return table.concat(lines, "\n")
end

local copyBox
function Talents.CopyList()
    local text = Talents.ListText()
    if not text then ns.Print("Your talents can't be read yet. They open at level 10.") return end
    if not copyBox then
        copyBox = CreateFrame("Frame", "RetroTrailsTalentList", UIParent, "BackdropTemplate")
        copyBox:SetSize(440, 360)
        copyBox:SetPoint("CENTER")
        copyBox:SetFrameStrata("FULLSCREEN_DIALOG")
        copyBox:EnableMouse(true)
        copyBox:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14,
            insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        copyBox:SetBackdropColor(0, 0, 0, 0.98)
        local title = copyBox:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        title:SetPoint("TOPLEFT", 12, -12)
        title:SetText("Press Ctrl+C to copy")
        local close = CreateFrame("Button", nil, copyBox, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", 0, 0)
        local scroll = CreateFrame("ScrollFrame", nil, copyBox, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", 12, -34)
        scroll:SetPoint("BOTTOMRIGHT", -32, 12)
        local edit = CreateFrame("EditBox", nil, scroll)
        edit:SetMultiLine(true)
        edit:SetAutoFocus(false)
        edit:SetFontObject("GameFontHighlightSmall")
        edit:SetWidth(390)
        edit:SetScript("OnEscapePressed", function() copyBox:Hide() end)
        scroll:SetScrollChild(edit)
        copyBox.edit = edit
    end
    copyBox:Show()
    copyBox.edit:SetText(text)
    copyBox.edit:SetFocus()
    copyBox.edit:HighlightText()
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
local function Button(parent, text, width, x, y, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 22)
    b:SetPoint("TOPLEFT", x, y)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
end

local function Cell(i)
    if buttons[i] then return buttons[i] end
    local b = CreateFrame("Button", nil, frame)
    b:SetSize(ICON, ICON)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.count = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    b.count:SetPoint("BOTTOMRIGHT", 4, -4)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnClick", function(self, button)
        if button == "RightButton" then Talents.Remove(self.node) else Talents.Add(self.node) end
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    buttons[i] = b
    return b
end

local function GuideLink()
    local address = "https://www.wowhead.com/forever/talent-calc/" .. (Class() or ""):lower()
    ns.UI.ShowLink(nil, address, "Wowhead talent calculator")
end

local function Build()
    frame = CreateFrame("Frame", "RetroTrailsTalents", UIParent, "BackdropTemplate")
    frame:SetSize(540, 480)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 } })
    frame:SetBackdropColor(0.07, 0.05, 0.09, 0.97)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    if UISpecialFrames then tinsert(UISpecialFrames, "RetroTrailsTalents") end
    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 0, 0)
    ns.UI.Resizable(frame, "Talents", -30)
    frame.title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    frame.title:SetPoint("TOPLEFT", 14, -10)
    frame.title:SetText("Trail Talents")
    Button(frame, "Copy talent list", 120, 180, -8, Talents.CopyList)
    frame.slots = {}
    for i, slot in ipairs(SLOTS) do
        frame.slots[slot] = Button(frame, slot, 90, 14 + (i - 1) * 94, -34, function()
            Saved().slot = slot
            Talents.Render()
        end)
    end
    frame.status = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.status:SetPoint("TOPLEFT", 14, -62)
    frame.tip = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    frame.tip:SetPoint("TOPLEFT", 14, -78)
    frame.pick = Button(frame, "Load our pick", 120, 408, -58, Talents.LoadPick)
    frame.trees = {}
    for t = 1, 3 do
        local label = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        label:SetPoint("TOPLEFT", 14 + (t - 1) * 176, -98)
        frame.trees[t] = label
    end
    local function bottom(text, width, x, onClick)
        local b = Button(frame, text, width, 0, 0, onClick)
        b:ClearAllPoints()
        b:SetPoint("BOTTOMLEFT", x, 10)
        return b
    end
    bottom("Copy my talents", 130, 12, Talents.CopyMine)
    bottom("Clear", 70, 146, function() Store({}) Talents.Render() end)
    bottom("Share", 70, 220, Talents.Share)
    bottom("Guide link", 90, 294, GuideLink)
    frame.accept = bottom("Use shared", 100, 388, Talents.Accept)
    frame:Hide()
end

function Talents.Render()
    if not (frame and frame:IsShown()) then return end
    for _, b in ipairs(buttons) do b:Hide() end
    for slot, b in pairs(frame.slots) do
        b:SetText(slot == Saved().slot and ("> " .. slot .. " <") or slot)
    end
    if incoming then frame.accept:Show() else frame.accept:Hide() end
    local tip = (ADVICE[Class()] or {})[Saved().slot]
    frame.tip:SetText(tip and ("Good place to start: " .. tip) or "")
    local tree = Talents.Read()
    if not tree then
        frame.status:SetText("Your talents can't be read yet. They open at level 10.")
        for t = 1, 3 do frame.trees[t]:SetText("") end
        return
    end
    local plan, counts = Check(tree, Plan())
    local names, spent, rows = TREES[Class()] or {}, { 0, 0, 0 }, 0
    for i, id in ipairs(tree.order) do
        local node = tree.nodes[id]
        local t = math.min(node.tree, 3)
        local planned = counts[id] or 0
        spent[t] = spent[t] + planned
        rows = math.max(rows, node.row)
        local b = Cell(i)
        b.node = id
        b.icon:SetTexture(node.icon)
        b.icon:SetDesaturated(planned == 0)
        b.count:SetText(planned > 0 and ((planned == node.max and "|cffffd100" or "|cff55ff55") .. planned
            .. "/" .. node.max .. "|r") or "")
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 14 + (t - 1) * 176 + node.col * CELL, -TOP - node.row * CELL)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if node.spell and GameTooltip.SetSpellByID then GameTooltip:SetSpellByID(node.spell)
            else GameTooltip:SetText(node.name) end
            GameTooltip:AddLine(("Planned %d/%d, you have %d"):format(planned, node.max, node.rank), 1, 0.82, 0)
            GameTooltip:AddLine("Left-click add, right-click take away", 0.7, 0.7, 0.7)
            GameTooltip:Show()
        end)
        b:Show()
    end
    for t = 1, 3 do frame.trees[t]:SetText((names[t] or ("Tree " .. t)) .. "  " .. spent[t]) end
    frame:SetHeight(math.max(360, TOP + (rows + 1) * CELL + 44))
    local node, rank = Talents.Next()
    frame.status:SetText(("%d of %d points planned.  %s"):format(#plan, MAX_POINTS,
        node and ("Next: " .. node.name .. " rank " .. rank) or (#plan == 0 and "Click a talent to start."
            or "You have everything in this plan.")))
end

function Talents.Toggle()
    if not frame then Build() end
    if frame:IsShown() then frame:Hide() return end
    frame:Show()
    Talents.Render()
end
