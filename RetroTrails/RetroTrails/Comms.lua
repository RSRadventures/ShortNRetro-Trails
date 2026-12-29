-- Talks to other ShortNRetro Forever users in your group.
--   H        hello, who has the addon?
--   I        I do
--   Q:<id>   what is your state on this quest?
--   A:<id>:<done|log|todo>
--   F        forget my old quest log, a fresh copy follows
--   L:<id>:<complete 0|1>:<have/need,...>   one quest in my log
local _, ns = ...

local Comms = {}
ns.Comms = Comms

local PREFIX = "RetroTrails"
local ASK_EVERY = 30   -- seconds before the same quest is asked again

Comms.users = {}       -- name -> { quests = { [id] = state } }
local asked = {}
local shared, resentFor = {}, {}   -- what was last sent, and when each player got a full copy
local outbox, sending = {}, false

local function Readable(value)
    return value ~= nil and not (issecretvalue and issecretvalue(value))
end

local function Channel()
    if IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then return "INSTANCE_CHAT" end
    if IsInRaid() then return "RAID" end
    if IsInGroup() then return "PARTY" end
    return nil
end

-- One message every 0.2s so the server does not throttle us.
local function Pump()
    local message = table.remove(outbox, 1)
    if not message then sending = false return end
    local channel = Channel()
    -- May be refused inside instanced content; that is fine, we just miss one update.
    if channel then pcall(C_ChatInfo.SendAddonMessage, PREFIX, message, channel) end
    C_Timer.After(0.2, Pump)
end

local function Send(message)
    if not Channel() then return end
    for _, queued in ipairs(outbox) do
        if queued == message then return end
    end
    outbox[#outbox + 1] = message
    if not sending then
        sending = true
        Pump()
    end
end

-- Sends each quest in your log whose progress changed since last time.
function Comms.ShareLog()
    if not Channel() then return end
    for i = 1, C_QuestLog.GetNumQuestLogEntries() do
        local info = C_QuestLog.GetInfo(i)
        local id = info and not info.isHeader and not info.isHidden and info.questID
        if id and id > 0 then
            local counts = {}
            for _, o in ipairs(C_QuestLog.GetQuestObjectives(id) or {}) do
                counts[#counts + 1] = (o.numFulfilled or 0) .. "/" .. (o.numRequired or 0)
            end
            local complete = C_QuestLog.IsComplete(id) and 1 or 0
            local message = "L:" .. id .. ":" .. complete .. ":" .. table.concat(counts, ",")
            if shared[id] ~= message then
                shared[id] = message
                Send(message:sub(1, 255))
            end
        end
    end
end

local function SendWholeLog(name)
    local now = GetTime()
    if resentFor[name] and now - resentFor[name] < ASK_EVERY then return end
    resentFor[name] = now
    shared = {}
    Send("F")
    Comms.ShareLog()
end

Comms.Send = Send

function Comms.Init()
    C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
    Send("H")
    Comms.ShareLog()
end

function Comms.Hello()
    asked = {}
    Send("H")
end

function Comms.Ask(id)
    local now = GetTime()
    if asked[id] and now - asked[id] < ASK_EVERY then return end
    asked[id] = now
    Send("Q:" .. id)
end

function Comms.Tell(id, state)
    if (state or ns.Data.State(id)) ~= "log" then shared[id] = nil end
    Send("A:" .. id .. ":" .. (state or ns.Data.State(id)))
end

function Comms.OnMessage(prefix, message, channel, sender)
    if not (Readable(prefix) and prefix == PREFIX and Readable(message) and Readable(sender)) then return end
    local name = Ambiguate(sender, "none")
    if name == UnitName("player") then return end

    local user = Comms.users[name] or { quests = {}, log = {} }
    Comms.users[name] = user

    if message == "H" then
        Send("I")
        SendWholeLog(name)
    elseif message:match("^P:") then
        -- Pins are only accepted from your group, never from a stranger's whisper.
        if channel == "PARTY" or channel == "RAID" or channel == "INSTANCE_CHAT" then ns.Map.Receive(name, message) end
    elseif message:match("^T:") then
        if channel == "PARTY" or channel == "RAID" or channel == "INSTANCE_CHAT" then ns.Talents.Receive(name, message) end
    elseif message == "F" then
        user.log = {}
    elseif message:match("^L:%d+:[01]:") then
        local id, complete, counts = message:match("^L:(%d+):([01]):(.*)$")
        id = tonumber(id)
        local objectives = {}
        for have, need in counts:gmatch("(%d+)/(%d+)") do
            objectives[#objectives + 1] = { have = tonumber(have), need = tonumber(need) }
        end
        user.log[id] = { complete = complete == "1", objectives = objectives }
        user.quests[id] = "log"
    elseif message:match("^Q:%d+$") then
        Comms.Tell(tonumber(message:sub(3)))
    else
        local id, state = message:match("^A:(%d+):(%a+)$")
        if id and (state == "done" or state == "log" or state == "todo") then
            user.quests[tonumber(id)] = state
            if state ~= "log" then user.log[tonumber(id)] = nil end
        end
    end
    if ns.UI then ns.UI.Refresh() end
end

-- One entry per other group member: { name, hasAddon, state }
function Comms.Group(id)
    local result = {}
    local prefix, count = "party", GetNumSubgroupMembers()
    if IsInRaid() then prefix, count = "raid", GetNumGroupMembers() end
    for i = 1, count do
        local unit = prefix .. i
        if UnitExists(unit) and not UnitIsUnit(unit, "player") then
            local full = GetUnitName(unit, true)
            if Readable(full) then
                local name = Ambiguate(full, "none")
                local user = Comms.users[name]
                result[#result + 1] = { name = name, hasAddon = user ~= nil, state = user and user.quests[id],
                    log = user and user.log, progress = user and user.log[id] }
            end
        end
    end
    return result
end
