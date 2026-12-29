-- Wait box: stays beside a quest offer when taking it could cost you another quest.
local _, ns = ...

local Warning = {}
ns.Warning = Warning

local Data = ns.Data
local panel

-- Quests you could lose by accepting this one.
function Warning.Lost(id)
    local lost, seen = {}, {}
    local function add(other)
        if other and other ~= id and not seen[other] and Data.State(other) == "todo" and Data.Usable(other) then
            seen[other] = true
            lost[#lost + 1] = other
        end
    end
    local _, crumbs = Data.Missed(id)
    for _, other in ipairs(crumbs) do add(other) end
    for _, other in ipairs(Data.Exclusive(id)) do add(other) end
    return lost
end

local function Panel()
    if panel then return panel end
    panel = CreateFrame("Frame", "RetroTrailsWait", UIParent, "BackdropTemplate")
    panel:SetSize(300, 130)
    panel:SetFrameStrata("DIALOG")
    panel:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border", edgeSize = 20,
        insets = { left = 5, right = 5, top = 5, bottom = 5 } })
    ns.Theme.Paint(panel, 0.25, 0.03, 0.03, 0.98)
    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", 0, -14)
    title:SetText("Wait! Taking this may skip:")
    panel.text = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    panel.text:SetPoint("TOP", 0, -40)
    panel.text:SetWidth(270)
    local function button(label, x, onClick)
        local b = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
        b:SetSize(132, 22)
        b:SetPoint("BOTTOM", x, 14)
        b:SetText(label)
        b:SetScript("OnClick", onClick)
    end
    button("Show me that one", -68, function()
        local spot = panel.first and Data.Giver(panel.first)
        if spot then ns.UI.ShowOnMap(spot) else ns.Print("No map spot is known for that quest.") end
    end)
    button("Got it", 68, function() panel:Hide() end)
    return panel
end

function Warning.Show(id)
    local lost = id and id ~= 0 and Warning.Lost(id) or {}
    if #lost == 0 then if panel then panel:Hide() end return end
    local p = Panel()
    local lines = {}
    for i = 1, math.min(#lost, 3) do
        local spot = Data.Giver(lost[i])
        lines[#lines + 1] = Data.Name(lost[i]) .. (spot and spot.name and ("\n|cffcccccc from " .. spot.name
            .. (spot.zone and (", " .. spot.zone) or "") .. "|r") or "")
    end
    if #lost > 3 then lines[#lines + 1] = "and " .. (#lost - 3) .. " more" end
    p.first = lost[1]
    p.text:SetText(table.concat(lines, "\n"))
    local tall = p.text.GetStringHeight and p.text:GetStringHeight()
    p:SetHeight(math.max(130, (tall or 0) + 88))
    p:ClearAllPoints()
    local reward = RetroTrailsReward
    if reward and reward:IsShown() then              -- sit under the reward picker
        p:SetPoint("TOPLEFT", reward, "BOTTOMLEFT", 0, -6)
    elseif QuestFrame and QuestFrame:IsShown() then
        p:SetPoint("TOPLEFT", QuestFrame, "TOPRIGHT", 4, -20)
    else
        p:SetPoint("CENTER", 320, -60)
    end
    p:Show()
end

local events = CreateFrame("Frame")
for _, event in ipairs({ "QUEST_DETAIL", "QUEST_FINISHED", "QUEST_ACCEPTED" }) do
    pcall(events.RegisterEvent, events, event)
end
events:SetScript("OnEvent", function(_, event)
    if not RetroTrailsDB or RetroTrailsDB.waitBox == false then return end
    if event == "QUEST_DETAIL" then
        C_Timer.After(0.3, function() Warning.Show(GetQuestID()) end)
    elseif panel then
        panel:Hide()
    end
end)
