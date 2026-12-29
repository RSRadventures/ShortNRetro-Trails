-- Remembers every vein and herb you gather, and keeps an icon there on the world map.
local _, ns = ...

local Nodes = {}
ns.Nodes = Nodes

local ART = "Interface\\AddOns\\RetroTrails\\Art\\Prof"
local SAME = 0.015          -- finds closer together than this (part of the map) are one spot
-- the gathering spells, by id and by English name
local SPELLS = { [2575] = "Mining", [2576] = "Mining", [3564] = "Mining", [10248] = "Mining",
    [2366] = "Herbalism", [2368] = "Herbalism", [3570] = "Herbalism", [11993] = "Herbalism" }
local NAMES = { Mining = "Mining", ["Herb Gathering"] = "Herbalism" }

local pending               -- the node being gathered right now
local marks = {}

local function Plain(v) return not (issecretvalue and issecretvalue(v)) end

local function All()
    RetroTrailsDB.nodes = RetroTrailsDB.nodes or {}
    return RetroTrailsDB.nodes
end

-- Which gathering profession this is, if either.
local function Kind(spellID, node)
    if Plain(spellID) then
        if SPELLS[spellID] then return SPELLS[spellID] end
        local name
        if C_Spell and C_Spell.GetSpellName then name = C_Spell.GetSpellName(spellID)
        elseif GetSpellInfo then name = GetSpellInfo(spellID) end
        if name and Plain(name) and NAMES[name] then return NAMES[name] end
    end
    for kind, list in pairs(ns.Crafts.nodes) do
        for _, entry in ipairs(list) do
            if entry[1] == node then return kind end
        end
    end
end

-- UNIT_SPELLCAST_SENT names what you are casting on.
function Nodes.Sent(target, spellID)
    pending = nil
    if not (target and Plain(target)) or target == "" then return end
    local kind = Kind(spellID, target)
    if kind then pending = { name = target, kind = kind, spell = spellID } end
end

function Nodes.Add(map, x, y, name, kind)
    local list = All()[map] or {}
    All()[map] = list
    for _, node in ipairs(list) do
        if node.name == name and math.abs(node.x - x) < SAME and math.abs(node.y - y) < SAME then
            node.times = node.times + 1
            return false
        end
    end
    list[#list + 1] = { x = x, y = y, name = name, kind = kind, times = 1 }
    return true
end

function Nodes.Succeeded(spellID)
    local found = pending
    if not (found and Plain(spellID) and spellID == found.spell) then return end
    pending = nil
    local map = C_Map.GetBestMapForUnit("player")
    local position = map and C_Map.GetPlayerMapPosition(map, "player")
    if not position then return end
    local x, y = position:GetXY()
    if Nodes.Add(map, x, y, found.name, found.kind) then
        ns.Print(found.name .. " saved to your map.")
    end
end

-- Your finds of one node, for gathering routes (x and y from 0 to 100).
function Nodes.Spots(name, points)
    for map, list in pairs(All()) do
        for _, node in ipairs(list) do
            if node.name == name then
                points[#points + 1] = { map = map, x = node.x * 100, y = node.y * 100, what = name }
            end
        end
    end
    return points
end

local function Mark(canvas, i)
    if marks[i] then return marks[i] end
    local m = CreateFrame("Button", nil, canvas)
    m:SetSize(16, 16)
    m:SetFrameStrata("HIGH")
    m.icon = m:CreateTexture(nil, "OVERLAY")
    m.icon:SetAllPoints()
    m:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    m:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.node.name)
        GameTooltip:AddLine("Gathered here " .. self.node.times .. (self.node.times == 1 and " time" or " times"), 1, 1, 1)
        GameTooltip:AddLine("Right-click to remove", 0.7, 0.7, 0.7)
        GameTooltip:Show()
    end)
    m:SetScript("OnLeave", function() GameTooltip:Hide() end)
    m:SetScript("OnClick", function(self, button)
        if button ~= "RightButton" then return end
        for index, node in ipairs(self.list) do
            if node == self.node then table.remove(self.list, index) break end
        end
        self:Hide()
        GameTooltip:Hide()
    end)
    marks[i] = m
    return m
end

function Nodes.Draw(canvas, mapID, scale)
    local used = 0
    local list = RetroTrailsDB.showNodes ~= false and All()[mapID]
    for _, node in ipairs(list or {}) do
        used = used + 1
        local m = Mark(canvas, used)
        m.node, m.list = node, list
        m.icon:SetTexture(ART .. node.kind)
        m:SetScale(scale)
        m:ClearAllPoints()
        m:SetPoint("CENTER", canvas, "TOPLEFT", node.x * canvas:GetWidth() / scale, -node.y * canvas:GetHeight() / scale)
        m:Show()
    end
    for i = used + 1, #marks do marks[i]:Hide() end
end

function Nodes.Toggle()
    RetroTrailsDB.showNodes = RetroTrailsDB.showNodes == false
    ns.Print("Your gathering spots on the map: " .. (RetroTrailsDB.showNodes and "on" or "off"))
end
