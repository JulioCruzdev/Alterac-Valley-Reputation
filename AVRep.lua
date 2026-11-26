-- Alterac Valley Reputation (AV REP)
-- Shows how many Alterac Valley wins you still need for Exalted, how much
-- reputation each match gave you, rep per hour, match length and honor.
-- Horde: Frostwolf Clan (729). Alliance: Stormpike Guard (730).

local ADDON_NAME = ...

local FACTIONS = {
    Horde    = { id = 729, name = "Frostwolf Clan" },
    Alliance = { id = 730, name = "Stormpike Guard" },
}
local WINNER_INDEX = { Horde = 0, Alliance = 1 } -- GetBattlefieldWinner(): 0 = Horde, 1 = Alliance
local EXALTED = 42000      -- absolute reputation where Exalted starts
local MAX_WINS = 30        -- rep average is taken over the last N wins
local MAX_HISTORY = 50     -- matches kept in the history
local AV_MAP_IDS = { [30] = true, [2197] = true } -- Alterac Valley (normal / Korrak's Revenge)
local HONOR_CURRENCY_IDS = { 1792, 1901 }         -- honor as a currency (retail / classic)

local REP_COLOR   = "|cff66ddff" -- reputation: highlighted
local HONOR_COLOR = "|cff999999" -- honor: secondary

local db
local frame, line1, line2, line3, line4

---------------------------------------------------------------------------
-- Utilities
---------------------------------------------------------------------------
local function Print(msg)
    print("|cff66bbffAV REP:|r " .. msg)
end

local function Comma(n)
    local s = tostring(math.floor(n + 0.5))
    local neg = s:sub(1, 1) == "-"
    if neg then s = s:sub(2) end
    s = s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
    return (neg and "-" or "") .. s
end

local function FormatTime(sec)
    if not sec or sec < 0 then return "?" end
    sec = math.floor(sec + 0.5)
    local h = math.floor(sec / 3600)
    local m = math.floor((sec % 3600) / 60)
    local s = sec % 60
    if h > 0 then
        return string.format("%d:%02d:%02d", h, m, s)
    end
    return string.format("%d:%02d", m, s)
end

-- Secret values: the game hides some data from addons (e.g. scoreboard honor
-- during a battleground). They can't be compared or used in math, so we treat
-- them as "no value" (nil) and fall back to another source.
local IsSecret = issecretvalue or function() return false end

local function Clean(v)
    if v ~= nil and IsSecret(v) then return nil end
    return v
end

local function SafeCall(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c, d, e, f, g, h, i, j, k, l = pcall(fn, ...)
    if ok then
        return Clean(a), Clean(b), Clean(c), Clean(d), Clean(e), Clean(f),
               Clean(g), Clean(h), Clean(i), Clean(j), Clean(k), Clean(l)
    end
    return nil
end

-- Reads a field from an API table, ignoring secret values
local function Field(t, key)
    if type(t) ~= "table" then return nil end
    local ok, v = pcall(function() return t[key] end)
    if not ok then return nil end
    return Clean(v)
end

local function PlayerFaction()
    local f = UnitFactionGroup("player")
    return FACTIONS[f] and f or "Horde"
end

local function GetRep()
    local info = FACTIONS[PlayerFaction()]
    if C_Reputation and C_Reputation.GetFactionDataByID then
        local d = SafeCall(C_Reputation.GetFactionDataByID, info.id)
        local standing = Field(d, "currentStanding")
        if standing then
            return standing, Field(d, "name") or info.name
        end
    end
    if GetFactionInfoByID then
        local name, _, _, _, _, value = SafeCall(GetFactionInfoByID, info.id)
        if name and value then return value, name end
    end
    return nil, info.name
end

local function InBattleground()
    local inInstance, instanceType = IsInInstance()
    return inInstance and instanceType == "pvp"
end

local function IsAlterac()
    local _, _, _, _, _, _, _, mapID = GetInstanceInfo()
    if mapID and AV_MAP_IDS[mapID] then return true end
    local zone = GetRealZoneText and GetRealZoneText() or ""
    return zone:find("Alterac") ~= nil
end

local function Average()
    local wins = db.wins
    if #wins == 0 then
        return db.manualAvg, 0
    end
    local total = 0
    for _, v in ipairs(wins) do total = total + v end
    return total / #wins, #wins
end

---------------------------------------------------------------------------
-- Match time and honor
---------------------------------------------------------------------------

-- Battle length in seconds, straight from the game (counts the whole match,
-- even if you joined late).
local function GetMatchDuration()
    if C_PvP and C_PvP.GetActiveMatchDuration then
        local s = SafeCall(C_PvP.GetActiveMatchDuration)
        if s and s > 0 then return s end
    end
    if GetBattlefieldInstanceRunTime then
        local ms = SafeCall(GetBattlefieldInstanceRunTime)
        if ms and ms > 0 then return ms / 1000 end
    end
    return nil
end

-- Current total honor (used to compute the difference if the scoreboard doesn't report it).
local function GetHonorTotal()
    if C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo then
        for _, id in ipairs(HONOR_CURRENCY_IDS) do
            local info = SafeCall(C_CurrencyInfo.GetCurrencyInfo, id)
            local qty, name = Field(info, "quantity"), Field(info, "name")
            if qty and (name or "") ~= "" then
                return qty
            end
        end
    end
    if GetHonorCurrency then
        local h = SafeCall(GetHonorCurrency)
        if h then return h end
    end
    if GetPVPSessionStats then
        local _, honor = SafeCall(GetPVPSessionStats)
        if honor then return honor end
    end
    return nil
end

local function SameName(a, b)
    a, b = Clean(a), Clean(b)
    if type(a) ~= "string" or type(b) ~= "string" then return false end
    return a == b or a:match("^[^-]+") == b
end

-- Honor the battleground scoreboard shows for you in this match.
local function GetScoreboardHonor()
    local myName = UnitName("player")

    if C_PvP and C_PvP.GetScoreInfoByPlayerGuid then
        local info = SafeCall(C_PvP.GetScoreInfoByPlayerGuid, UnitGUID("player"))
        local honor = Field(info, "honorGained")
        if honor then return honor end
    end

    local n = GetNumBattlefieldScores and SafeCall(GetNumBattlefieldScores) or 0
    for i = 1, n do
        if C_PvP and C_PvP.GetScoreInfo then
            local info = SafeCall(C_PvP.GetScoreInfo, i)
            if SameName(Field(info, "name"), myName) then
                return Field(info, "honorGained")
            end
        elseif GetBattlefieldScore then
            local name, _, _, _, honorGained = SafeCall(GetBattlefieldScore, i)
            if SameName(name, myName) then return honorGained end
        end
    end
    return nil
end

local function MatchHonor(m)
    local fromBoard = m.boardHonor
    if fromBoard and fromBoard > 0 then return fromBoard end
    if m.honorStart then
        local now = GetHonorTotal()
        if now and now > m.honorStart then return now - m.honorStart end
    end
    return fromBoard or 0
end

---------------------------------------------------------------------------
-- Display
---------------------------------------------------------------------------
local function RepHonorText(rep, honor)
    return string.format("%s+%s rep|r %s(+%s honor)|r",
        REP_COLOR, Comma(math.max(rep or 0, 0)), HONOR_COLOR, Comma(honor or 0))
end

local function LastMatchText()
    local last = db.history[#db.history]
    if not last then return "" end
    local result = last.won and "|cff00ff00Win|r" or "|cffff5555Loss|r"
    return string.format("Last AV: %s - %s - %s",
        result, FormatTime(last.duration), RepHonorText(last.rep, last.honor))
end

-- History stats (wins and losses): time, rep and honor
local function HistoryStats()
    local n, time, rep, honor = 0, 0, 0, 0
    for _, m in ipairs(db.history) do
        if m.duration and m.duration > 0 then
            n = n + 1
            time = time + m.duration
            rep = rep + math.max(m.rep or 0, 0)
            honor = honor + (m.honor or 0)
        end
    end
    local repPerHour = (time > 0 and rep > 0) and (rep / time * 3600) or nil
    return n, time, rep, honor, repPerHour
end

local function AveragesText()
    local n, time, rep, honor, repPerHour = HistoryStats()
    if n < 2 then return "" end
    return string.format("Avg: %s per AV - %s+%s rep - %s rep/h|r %s(+%s honor)|r (%d AVs)",
        FormatTime(time / n), REP_COLOR, Comma(rep / n), Comma(repPerHour or 0),
        HONOR_COLOR, Comma(honor / n), n)
end

-- Estimated play time to Exalted, based on rep/hour from the history
local function EtaText(left)
    local n, _, _, _, repPerHour = HistoryStats()
    if n < 2 or not repPerHour then return "" end
    return " (~" .. FormatTime(left / repPerHour * 3600) .. " of AV)"
end

local function Update()
    if not frame then return end
    local rep, name = GetRep()

    if not rep then
        line1:SetText("|cff66bbff" .. name .. ":|r no reputation yet")
        line2:SetText("Play an Alterac Valley to get started")
    elseif rep >= EXALTED then
        line1:SetText("|cff66bbff" .. name .. ":|r |cff00ff00Exalted!|r")
        line2:SetText("")
    else
        local left = EXALTED - rep
        local avg, n = Average()
        if avg and avg > 0 then
            local need = math.ceil(left / avg)
            line1:SetText(string.format("|cff66bbff%s:|r %d wins to Exalted%s", name, need, EtaText(left)))
            if n > 0 then
                line2:SetText(string.format("%s rep left - avg +%s over %d wins", Comma(left), Comma(avg), n))
            else
                line2:SetText(string.format("%s rep left - avg +%s (manual)", Comma(left), Comma(avg)))
            end
        else
            line1:SetText(string.format("|cff66bbff%s:|r ? wins to Exalted", name))
            line2:SetText(string.format("%s rep left - win an AV to start tracking", Comma(left)))
        end
    end

    -- During a match, show the running timer and rep/honor so far
    local m = db.match
    if m and InBattleground() then
        local dur = m.duration or GetMatchDuration() or (time() - (m.startTime or time()))
        local gained = (rep and m.start) and (rep - m.start) or 0
        line3:SetText(string.format("Current match: %s - %s",
            FormatTime(dur), RepHonorText(gained, MatchHonor(m))))
    else
        line3:SetText(LastMatchText())
    end
    line4:SetText(db.showAvg and AveragesText() or "")

    -- Resize the frame to fit the visible lines
    local lines = { line1, line2, line3, line4 }
    local w, h, prev = 0, 10, nil
    for _, fs in ipairs(lines) do
        local visible = fs:GetText() and fs:GetText() ~= ""
        fs:ClearAllPoints()
        if visible then
            if prev then
                fs:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, -3)
                h = h + 3
            else
                fs:SetPoint("TOPLEFT", 8, -5)
            end
            fs:Show()
            w = math.max(w, fs:GetStringWidth())
            h = h + fs:GetStringHeight()
            prev = fs
        else
            fs:Hide()
        end
    end
    frame:SetWidth(w + 16)
    frame:SetHeight(h)
end

local function SavePosition()
    local point, _, relPoint, x, y = frame:GetPoint()
    db.pos = { point, relPoint, x, y }
end

local function NewLine(font, r, g, b)
    local fs = frame:CreateFontString(nil, "OVERLAY", font)
    fs:SetJustifyH("LEFT")
    if r then fs:SetTextColor(r, g, b) end
    return fs
end

local function CreateDisplay()
    frame = CreateFrame("Frame", "AVRepFrame", UIParent, "BackdropTemplate")
    frame:SetSize(220, 38)
    frame:SetFrameStrata("MEDIUM")
    frame:SetClampedToScreen(true)
    if frame.SetBackdrop then
        frame:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" })
        frame:SetBackdropColor(0, 0, 0, 0.55)
    end

    if db.pos then
        frame:SetPoint(db.pos[1], UIParent, db.pos[2], db.pos[3], db.pos[4])
    else
        frame:SetPoint("CENTER", UIParent, "CENTER", 0, 200)
    end

    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(self)
        if not db.locked then self:StartMoving() end
    end)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        SavePosition()
    end)

    line1 = NewLine("GameFontHighlight")
    line2 = NewLine("GameFontHighlightSmall", 0.8, 0.8, 0.8)
    line3 = NewLine("GameFontHighlightSmall", 0.9, 0.9, 0.9)
    line4 = NewLine("GameFontHighlightSmall", 0.7, 0.7, 0.7)

    -- Refresh the timer once per second during a match
    local elapsed = 0
    frame:SetScript("OnUpdate", function(_, dt)
        elapsed = elapsed + dt
        if elapsed < 1 then return end
        elapsed = 0
        if db.match then Update() end
    end)

    if db.hidden then frame:Hide() end
end

---------------------------------------------------------------------------
-- Match tracking
---------------------------------------------------------------------------
local function RefreshScore()
    local m = db.match
    if not m then return end
    local h = Clean(GetScoreboardHonor())
    if type(h) == "number" and h > (m.boardHonor or 0) then m.boardHonor = h end
end

local function CheckWinner(winner)
    local m = db.match
    if not m then return end
    winner = Clean(winner)
    if winner == nil and GetBattlefieldWinner then
        winner = SafeCall(GetBattlefieldWinner)
    end
    if winner ~= nil then
        m.won = (winner == WINNER_INDEX[PlayerFaction()])
        -- Freeze the time the moment the match ends
        if not m.duration then
            m.duration = GetMatchDuration() or (time() - (m.startTime or time()))
        end
    end
    RefreshScore()
end

local function StartMatch()
    if db.match then return end -- /reload inside the BG: keep the current match
    if not IsAlterac() then return end
    db.match = {
        start = GetRep(),
        honorStart = GetHonorTotal(),
        startTime = time(),
    }
    if RequestBattlefieldScoreData then SafeCall(RequestBattlefieldScoreData) end
end

local function FinishMatch()
    local m = db.match
    db.match = nil
    if not m then return end

    -- Left before the end (no winner): not added to the history
    if m.won == nil then return end

    local honor = MatchHonor(m)
    local rep = GetRep()
    local gained = (rep and m.start) and (rep - m.start) or 0

    table.insert(db.history, {
        won = m.won,
        duration = m.duration,
        honor = honor,
        rep = gained,
        date = time(),
    })
    while #db.history > MAX_HISTORY do table.remove(db.history, 1) end

    -- Only wins that gave AV reputation count toward the rep average
    if m.won and gained > 0 then
        table.insert(db.wins, gained)
        while #db.wins > MAX_WINS do table.remove(db.wins, 1) end
    end

    Print(string.format("%s in %s: %s+%s reputation|r %s(+%s honor)|r",
        m.won and "|cff00ff00Win|r" or "|cffff5555Loss|r",
        FormatTime(m.duration), REP_COLOR, Comma(math.max(gained, 0)),
        HONOR_COLOR, Comma(honor)))
end

local function OnZoneChange()
    if InBattleground() then
        StartMatch()
    else
        FinishMatch()
    end
    Update()
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local events = CreateFrame("Frame")

local function SafeRegister(ev)
    pcall(events.RegisterEvent, events, ev)
end

events:SetScript("OnEvent", function(_, event, ...)
    if event == "ADDON_LOADED" then
        if ... ~= ADDON_NAME then return end
        -- Carry over data from the old "Frostwolf Wins" addon, if present
        if not AVRepDB and type(FrostwolfWinsDB) == "table" then
            AVRepDB = FrostwolfWinsDB
        end
        FrostwolfWinsDB = nil
        AVRepDB = AVRepDB or {}
        db = AVRepDB
        db.wins = db.wins or {}
        db.history = db.history or {}
        if db.showAvg == nil then db.showAvg = true end
        CreateDisplay()
        events:UnregisterEvent("ADDON_LOADED")
        return
    end
    if not db then return end

    if event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
        OnZoneChange()
    elseif event == "PVP_MATCH_COMPLETE" then
        CheckWinner((...))
        if RequestBattlefieldScoreData then SafeCall(RequestBattlefieldScoreData) end
        Update()
    elseif event == "UPDATE_BATTLEFIELD_SCORE" or event == "UPDATE_BATTLEFIELD_STATUS" then
        CheckWinner()
    elseif event == "UPDATE_FACTION" or event == "CURRENCY_DISPLAY_UPDATE" or event == "HONOR_XP_UPDATE" then
        Update()
    end
end)

SafeRegister("ADDON_LOADED")
SafeRegister("PLAYER_ENTERING_WORLD")
SafeRegister("ZONE_CHANGED_NEW_AREA")
SafeRegister("UPDATE_FACTION")
SafeRegister("UPDATE_BATTLEFIELD_SCORE")
SafeRegister("UPDATE_BATTLEFIELD_STATUS")
SafeRegister("PVP_MATCH_COMPLETE")
SafeRegister("CURRENCY_DISPLAY_UPDATE")
SafeRegister("HONOR_XP_UPDATE")

-- Request the scoreboard periodically during AV to keep honor up to date
C_Timer.NewTicker(15, function()
    if db and db.match and InBattleground() and RequestBattlefieldScoreData then
        SafeCall(RequestBattlefieldScoreData)
    end
end)

---------------------------------------------------------------------------
-- Commands: /avrep
---------------------------------------------------------------------------
local function ShowHistory(count)
    count = count or 10
    local h = db.history
    if #h == 0 then
        Print("no AV recorded yet.")
        return
    end
    Print(string.format("last %d AVs:", math.min(count, #h)))
    for i = #h, math.max(1, #h - count + 1), -1 do
        local m = h[i]
        print(string.format("  %s  %s  %s  %s",
            date("%m/%d %H:%M", m.date or 0),
            m.won and "|cff00ff00W|r" or "|cffff5555L|r",
            FormatTime(m.duration), RepHonorText(m.rep, m.honor)))
    end
    local avg = AveragesText()
    if avg ~= "" then print("  " .. avg) end
end

SLASH_AVREP1 = "/avrep"
SLASH_AVREP2 = "/avr"
SlashCmdList.AVREP = function(msg)
    msg = (msg or ""):lower()
    local cmd, arg = msg:match("^(%S*)%s*(.*)$")

    if cmd == "lock" then
        db.locked = not db.locked
        Print(db.locked and "locked." or "unlocked (drag to move).")
    elseif cmd == "hide" then
        db.hidden = true; frame:Hide()
    elseif cmd == "show" then
        db.hidden = false; frame:Show(); Update()
    elseif cmd == "hist" or cmd == "history" then
        ShowHistory(tonumber(arg))
    elseif cmd == "stats" then
        db.showAvg = not db.showAvg
        Print(db.showAvg and "averages line on." or "averages line off.")
        Update()
    elseif cmd == "avg" then
        local n = tonumber(arg)
        if n and n > 0 then
            db.manualAvg = n
            Print("manual average set to +" .. Comma(n) .. " (used until the first win is recorded).")
            Update()
        else
            Print("usage: /avrep avg 559")
        end
    elseif cmd == "add" then
        local n = tonumber(arg)
        if n and n > 0 then
            table.insert(db.wins, n)
            while #db.wins > MAX_WINS do table.remove(db.wins, 1) end
            Print("win of +" .. Comma(n) .. " added manually.")
            Update()
        else
            Print("usage: /avrep add 600")
        end
    elseif cmd == "reset" then
        wipe(db.wins); wipe(db.history); db.manualAvg = nil; db.match = nil
        Print("history cleared.")
        Update()
    else
        Print("commands:")
        print("  /avrep hist [n]  - show the last AVs (time, rep, honor)")
        print("  /avrep stats  - toggle the averages line")
        print("  /avrep lock  - lock/unlock the frame position")
        print("  /avrep show | hide")
        print("  /avrep avg <n>  - set a starting rep-per-win average")
        print("  /avrep add <n>  - add a win manually")
        print("  /avrep reset  - clear the history")
    end
end
