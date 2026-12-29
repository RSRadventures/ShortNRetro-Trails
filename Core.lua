-- Events and slash commands.
local addonName, ns = ...

local Data, Comms, UI = ns.Data, ns.Comms, ns.UI

function ns.Print(text)
    print("|cff33ff99ShortNRetro Forever:|r " .. text)
end

-- Accepts a quest id, a Wowhead or in-game quest link, or a quest name.
local function FindQuest(text)
    local id = tonumber(text) or tonumber(text:match("quest:(%d+)")) or tonumber(text:match("quest=(%d+)"))
    if id then return id end
    local wanted = text:lower()
    for i = 1, C_QuestLog.GetNumQuestLogEntries() do
        local info = C_QuestLog.GetInfo(i)
        if info and not info.isHeader and info.title and info.title:lower():find(wanted, 1, true) then
            return info.questID
        end
    end
    return nil
end

local function Command(text)
    local typed = (text or ""):match("^%s*(.-)%s*$")
    text = typed:lower()     -- commands work with or without capitals
    if text == "" then
        UI.ShowTracker(not (UI.tracker and UI.tracker:IsShown()))
    elseif text == "help" then
        ns.Print("/trails - show or hide the tracker")
        ns.Print("/trails menu - everything in one box;  /trails minimap - hide the map button")
        ns.Print("/trails <quest id, quest link, or name in your log> - show the steps")
        ns.Print("/trails look <race> <class> - try another look (blank to reset)")
        ns.Print("/trails group - see your group's quests and progress")
        ns.Print("/trails journal - your Trail Journal")
        ns.Print("/trails tags - choose map markers for your group")
        ns.Print("/trails pin <note> - pin where you stand;  /trails pins - your list")
        ns.Print("/trails quests - show quests you can pick up on the map")
        ns.Print("/trails route - your route;  route auto, route skip, route clear")
        ns.Print("/trails arrow - design your arrow")
        ns.Print("/trails crafts - professions;  crafts auto - stop it opening by itself")
        ns.Print("/trails gather mining, gather herbs, gather stop - gathering routes")
        ns.Print("/trails dungeons - entrances, bosses and loot")
        ns.Print("/trails petalert - new pet skills in this zone;  petalert off, on, reset")
        ns.Print("/trails pets - which beasts teach your pet skills")
        ns.Print("/trails trainer - arrow to your class trainer ('trainer off' stops reminders)")
        ns.Print("/trails flights - flight times, and the flight path reminder")
        ns.Print("/trails objectives - show or hide where to do your quests on the map")
        ns.Print("/trails town - selling junk, repairs and the full-bag warning")
        ns.Print("/trails ranks - swap old spell ranks on your action bars")
        ns.Print("/trails rewards - turn the quest reward picker on or off")
        ns.Print("/trails talents - plan your talent tree")
        ns.Print("/trails nodes - show or hide your gathering spots on the map")
        ns.Print("/trails cloth - where cloth drops")
        ns.Print("/trails tactics - turn the next-spell suggestion on or off")
        ns.Print("/trails background - colour and see-through level of the windows")
        ns.Print("/trails text bigger, text smaller - size of the quest writing")
        ns.Print("/trails settings - tick boxes for everything")
        ns.Print("/trails status - check which data addons were found")
    elseif text == "look" or text:match("^look ") then
        local wanted = text:sub(6)
        local race, class = ns.Theme.Parse(wanted)
        if wanted == "" then
            RetroTrailsDB.look = nil
            ns.Print("Showing your own race and class look.")
        elseif race and class then
            RetroTrailsDB.look = { race = race, class = class }
        else
            ns.Print("Try: /trails look night elf mage")
        end
        UI.Retheme()
        ns.Journal.Retheme()
    elseif text == "journal" then
        ns.Journal.Toggle()
    elseif text == "pin" or text:match("^pin ") then
        local pin = ns.Map.AddHere(typed:sub(5))
        if pin then ns.Map.Edit(pin) end
    elseif text == "route" then
        ns.Route.ToggleWindow()
    elseif text == "route auto" then
        ns.Route.FromLog()
    elseif text == "route skip" then
        ns.Route.Skip()
    elseif text == "route clear" then
        ns.Route.Clear()
    elseif text:match("^route ") then
        local id = FindQuest(typed:sub(7))
        if id then ns.Route.Toggle(id) else ns.Print("No quest found. Try its quest id.") end
    elseif text == "crafts" or text == "professions" then
        ns.Crafts.Toggle()
    elseif text == "crafts auto" then
        RetroTrailsDB.craftsAuto = RetroTrailsDB.craftsAuto == false
        ns.Print("Trail Crafts opens with your profession window: " .. (RetroTrailsDB.craftsAuto and "on" or "off"))
    elseif text == "dungeons" then
        ns.Dungeons.Toggle()
    elseif text == "petalert" or text:match("^petalert ") then
        ns.PetAlert.Command(text:sub(10))
    elseif text == "pets" then
        ns.Pets.Toggle()
    elseif text == "trainer check" then
        ns.Trainer.Check()
    elseif text == "trainer" then
        ns.Trainer.Arrow()
    elseif text == "trainer off" or text == "trainer on" then
        if (RetroTrailsDB.trainer ~= false) ~= (text == "trainer on") then ns.Trainer.Toggle() end
    elseif text == "flights" or text == "flight" then
        ns.Flights.Toggle()
    elseif text == "objectives" then
        ns.QuestMap.ToggleObjectives()
    elseif text == "town" then
        ns.Town.Toggle()
    elseif text == "ranks" then
        ns.Ranks.Show()
    elseif text == "rewards" then
        ns.Rewards.Toggle()
    elseif text == "talents" then
        ns.Talents.Toggle()
    elseif text == "nodes" then
        ns.Nodes.Toggle()
    elseif text == "cloth" then
        ns.Crafts.Cloth()
    elseif text == "gather mining" then
        ns.Crafts.GatherRoute("Mining")
    elseif text == "gather herbs" then
        ns.Crafts.GatherRoute("Herbalism")
    elseif text == "gather stop" then
        ns.Route.StopTracking()
    elseif text == "text bigger" or text == "text smaller" then
        ns.Print("Quest writing size: " .. ns.UI.TextSize(text == "text bigger" and 1 or -1))
    elseif text == "settings" or text == "options" then
        ns.Settings.Toggle()
    elseif text == "menu" then
        ns.Menu.Toggle()
    elseif text == "minimap" then
        ns.Menu.MapButton(RetroTrailsDB.menu and RetroTrailsDB.menu.noButton or false)
    elseif text == "background" or text == "bg" then
        ns.Theme.TogglePicker()
    elseif text == "tactics" then
        ns.Tactics.Toggle()
    elseif text == "arrow" then
        ns.Route.Designer()
    elseif text == "quests" then
        ns.QuestMap.ToggleStarts()
    elseif text == "pins" then
        ns.Map.TogglePins()
    elseif text == "tags" then
        ns.Map.ToggleTags()
    elseif text == "group" then
        UI.ToggleGroup()
    elseif text == "status" then
        ns.Print("Quest data from: " .. (Data.Source() or "nothing, install QuestieDB"))
        ns.Print("Questie: " .. ((Questie and Questie.API and Questie.API.isReady) and "ready" or "not found or still loading"))
        ns.Print("Grail: " .. (Grail and "found" or "not found"))
        ns.Print("Wholly: " .. (Wholly and "found" or "not found"))
    else
        local id = FindQuest(typed)
        -- Not in your log: search every quest by its exact name. Several may share it.
        local lib = not id and Data.Library()
        local same = lib and lib.Quest.IdsByName and lib.Quest.IdsByName(typed)
        if same and #same > 1 then
            ns.Print(#same .. " quests are called '" .. typed .. "'. Type /trails and the number:")
            for _, match in ipairs(same) do
                ns.Print("  #" .. match .. "  level " .. (lib.Quest.questLevel(match) or "?")
                    .. (Data.IsDone(match) and "  (done)" or ""))
            end
            return
        end
        id = id or (same and same[1])
        if id then UI.ShowSteps(id) else ns.Print("No quest found for '" .. typed .. "'. Try its quest id.") end
    end
end

-- Tell the player what was skipped: on the offer screen, and again on pickup.
local function CheckMissed(id, accepted)
    if not id or id == 0 then return end
    local missed, crumbs = Data.Missed(id)
    local function warn(text)
        ns.Print(text)
        if UIErrorsFrame then UIErrorsFrame:AddMessage("ShortNRetro Forever: " .. text, 1, 0.82, 0) end
    end
    for _, pre in ipairs(missed) do
        warn((accepted and "You picked up " or "This offer, ") .. Data.Name(id) .. " (#" .. id .. ")"
            .. ", without finishing the prequest " .. Data.Name(pre) .. " (#" .. pre .. ").")
    end
    for _, lead in ipairs(crumbs) do
        warn((accepted and "You skipped the breadcrumb " or "Accepting may skip the breadcrumb ")
            .. Data.Name(lead) .. " (#" .. lead .. ", before " .. Data.Name(id) .. ").")
    end
end

local function OnOffer()
    local id = GetQuestID()
    if not id or id == 0 then return end
    local leadsTo = Data.Breadcrumbs(id)
    for _, follow in ipairs(leadsTo) do
        ns.Print(Data.Name(id) .. " is a breadcrumb for " .. Data.Name(follow) .. ".")
    end
    CheckMissed(id, false)
end

-- Progress changes arrive in bursts, so share at most once a second.
local sharing = false
local function ShareSoon()
    if sharing then return end
    sharing = true
    C_Timer.After(1, function() sharing = false Comms.ShareLog() end)
end

local handlers = {}
function handlers.PLAYER_LEVEL_UP() C_Timer.After(2, ns.Talents.Remind)  ns.QuestMap.Invalidate() end
local turnedIn = {}

function handlers.ADDON_LOADED(name)
    if name ~= addonName then return end
    RetroTrailsDB = RetroTrailsDB or {}
    RetroTrailsDB.pos = RetroTrailsDB.pos or {}
    if RetroTrailsDB.showTracker == nil then RetroTrailsDB.showTracker = true end
    SLASH_RETROTRAILS1 = "/trails"
    SLASH_RETROTRAILS2 = "/retrotrails"
    SlashCmdList.RETROTRAILS = Command
end

function handlers.PLAYER_LOGIN()
    Comms.Init()
    ns.Map.Init()
    ns.Route.Init()
    ns.Tactics.Init()
    ns.Menu.Init()
    ns.Settings.Init()
    UI.ShowTracker(RetroTrailsDB.showTracker)
    -- Questie builds its database after login.
    if Questie and Questie.API and Questie.API.RegisterOnReady then
        Questie.API.RegisterOnReady(UI.Refresh)
    end
    C_Timer.After(10, UI.Refresh)
end

function handlers.GROUP_ROSTER_UPDATE() Comms.Hello() UI.Refresh() ns.Map.Update() ns.Map.RenderTags() end
function handlers.QUEST_ACCEPTED(id) ns.Route.Refresh() ns.QuestMap.Invalidate() if id then turnedIn[id] = nil Comms.Tell(id, "log") CheckMissed(id, true) end ShareSoon() UI.Refresh() end
function handlers.QUEST_TURNED_IN(id) C_Timer.After(0.5, ns.Journal.Render) ns.Route.Refresh() ns.QuestMap.Invalidate() if id then turnedIn[id] = true Comms.Tell(id, "done") C_Timer.After(1, ns.Journal.Render) end UI.Refresh() end
-- Also fires after a turn-in, which must not be reported as abandoned.
function handlers.QUEST_REMOVED(id) ns.Route.Refresh() ns.QuestMap.Invalidate() if id and not turnedIn[id] then Comms.Tell(id) end UI.Refresh() end
function handlers.TRADE_SKILL_SHOW() C_Timer.After(0.2, ns.Crafts.Opened) end
function handlers.TRADE_SKILL_LIST_UPDATE() ns.Crafts.Changed() end
function handlers.SKILL_LINES_CHANGED() ns.Crafts.Changed() end
function handlers.UNIT_SPELLCAST_SENT(unit, target, _, spellID) if unit == "player" then ns.Nodes.Sent(target, spellID) end end
function handlers.UNIT_SPELLCAST_SUCCEEDED(unit, _, spellID)
    if unit == "player" then ns.Tactics.Cast(spellID) ns.Nodes.Succeeded(spellID) end
end
function handlers.PLAYER_TARGET_CHANGED() ns.Tactics.NewTarget() end
function handlers.TRAIT_CONFIG_UPDATED() ns.Talents.Render() end
function handlers.PLAYER_ENTERING_WORLD() C_Timer.After(5, ns.Talents.Remind) end
function handlers.QUEST_LOG_UPDATE() ns.Route.Render() ShareSoon() UI.Refresh() end
function handlers.QUEST_DETAIL() OnOffer() end
function handlers.CHAT_MSG_ADDON(...) Comms.OnMessage(...) end

local frame = CreateFrame("Frame")
for event in pairs(handlers) do pcall(frame.RegisterEvent, frame, event) end
frame:SetScript("OnEvent", function(_, event, ...) handlers[event](...) end)
