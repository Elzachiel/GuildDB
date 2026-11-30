-- Outdoor player-versus-player kill tracking and leaderboard.
local _, GD = ...
GD:RegisterBucket("pvpKills", function() return {} end)
GD:RegisterBucket("pvpDeaths", function() return {} end)
GD:RegisterBucket("pvpTotals", function() return {} end)
GD:RegisterBucket("pvpRivalries", function() return {} end)
GD:RegisterBucket("pvpEnemyClasses", function() return {} end)
GD:RegisterBucket("pvpNemesisClears", function() return {} end)
GD:RegisterBucket("pvpSeason", function() return { name = "All-time", start = 0, ts = 0 } end)
GD:RegisterBucket("pvpReset", function() return { ts = 0 } end)
GD:RegisterBucket("pvpSeasons", function() return {} end)
GD:RegisterBucket("pvpSeasonDeletes", function() return {} end)
local seenPlayers = {}
local honorCredits = {}
local creditScheduled = false
local lastTarget
local captureVisiblePlayers
local unmatchedCredit
local retryGroupCredit
local groupEvidence = {}
local deathRecorded = false
local deathSerial = 0

local DEFAULT_PVP_RANK_THRESHOLDS = { 25, 75, 150, 300 }

local function pvpRankThresholds()
    local configured = GD.bucket and GD.bucket.guildSettings and GD.bucket.guildSettings.pvpRankThresholds
    if type(configured) ~= "table" then return DEFAULT_PVP_RANK_THRESHOLDS end
    local result = {}
    for index = 1, 4 do
        local value = tonumber(configured[index])
        if not value then return DEFAULT_PVP_RANK_THRESHOLDS end
        result[index] = math.max(1, math.min(1000000, math.floor(value)))
    end
    for index = 2, 4 do
        if result[index] <= result[index - 1] then return DEFAULT_PVP_RANK_THRESHOLDS end
    end
    return result
end

function GD:GetPvPRankThresholds()
    local thresholds = pvpRankThresholds()
    return { thresholds[1], thresholds[2], thresholds[3], thresholds[4] }
end

function GD:GetPvPRank(kills)
    local tiers = { "Bronze", "Silver", "Gold", "Platinum", "Elite" }
    kills = math.max(0, tonumber(kills) or 0)
    local rank = "Bronze"
    for index, threshold in ipairs(pvpRankThresholds()) do
        if kills >= threshold then rank = tiers[index + 1] else break end
    end
    return rank
end

local function validRankThresholds(content)
    local values = {}
    for value in (content .. "\n"):gmatch("(.-)\n") do
        local number = tonumber(value)
        if not number or number ~= math.floor(number) or number < 1 or number > 1000000 then return nil end
        values[#values + 1] = number
    end
    if #values ~= 4 then return nil end
    for index = 2, 4 do if values[index] <= values[index - 1] then return nil end end
    return values
end

local function pvpGuildRank(name)
    if not name or not GetNumGuildMembers or not GetGuildRosterInfo then return nil end
    local wanted = (tostring(name):match("^([^-]+)") or tostring(name)):lower()
    for index = 1, GetNumGuildMembers() do
        local member, _, rank = GetGuildRosterInfo(index)
        if member and (member:match("^([^-]+)") or member):lower() == wanted then return tonumber(rank) end
    end
end

GD:RegisterRecordHandler("FR", function(id, ts, author, content, sender)
    if id ~= "ranks" or not GD.bucket or #content > 80 or ts <= 0 or ts > time() + 60 then return end
    if GetNumGuildMembers and GetNumGuildMembers() == 0 then return end
    local authorRank = pvpGuildRank(author)
    if pvpGuildRank(sender) == nil or authorRank == nil or authorRank > 1 then return end
    local values = validRankThresholds(content)
    if not values then return end
    local config = GD.bucket.guildSettings or { features = {} }
    if (config.pvpRankTs or 0) > ts or ((config.pvpRankTs or 0) == ts and tostring(config.pvpRankBy or "") > author) then return end
    config.pvpRankThresholds, config.pvpRankTs, config.pvpRankBy = values, ts, author
    GD.bucket.guildSettings = config
    if GD.RefreshUI then GD:RefreshUI() end
end)

GD:RegisterHistoryProvider(function()
    local config = GD.bucket and GD.bucket.guildSettings
    if not config or not config.pvpRankTs or config.pvpRankTs <= 0 then return end
    local thresholds = pvpRankThresholds()
    GD:SendRecord("FR", "ranks", config.pvpRankTs, config.pvpRankBy or "Guild officer", table.concat(thresholds, "\n"))
end)

function GD:SetPvPRankThresholds(values)
    if not self.bucket or not self:CanManage() then return false, "Only the guild leader or rank 1 can change PvP ranks." end
    local entries = {}
    for index = 1, 4 do entries[index] = tostring(values and values[index] or "") end
    local normalized = validRankThresholds(table.concat(entries, "\n"))
    if not normalized then return false, "Use four increasing whole-number kill thresholds." end
    local config = self.bucket.guildSettings or { features = {} }
    local ts = math.max(time(), (tonumber(config.pvpRankTs) or 0) + 1)
    local author = self:PlayerName()
    config.pvpRankThresholds, config.pvpRankTs, config.pvpRankBy = normalized, ts, author
    self.bucket.guildSettings = config
    self:SendRecord("FR", "ranks", ts, author, table.concat(normalized, "\n"))
    if self.RefreshUI then self:RefreshUI() end
    return true, "PvP rank thresholds saved."
end

-- Combat unit APIs may return protected values on this client. Never let a
-- failed optional unit read prevent an honor reward from being processed.
local function readable(value)
    if issecretvalue and issecretvalue(value) then return nil end
    return value
end

local function unitValue(api, unit)
    if not api then return nil end
    local ok, value = pcall(api, unit)
    if ok then return readable(value) end
end

local function refreshVisiblePlayers()
    if captureVisiblePlayers then pcall(captureVisiblePlayers) end
end

local function trackingNote(message)
    GD.pvpTrackingStatus = message
end

local function totalsKey(start, player)
    return tostring(start) .. "|" .. player
end

local function playerName()
    return GD.PlayerName and GD:PlayerName() or (UnitName and UnitName("player") or "Guild member")
end

local function resetTime()
    return (GD.bucket.pvpReset or {}).ts or 0
end

local function guildLeader(name)
    if not GetNumGuildMembers or not GetGuildRosterInfo then return false end
    local wanted = (tostring(name or ""):match("^([^-]+)") or ""):lower()
    for index = 1, GetNumGuildMembers() do
        local member, _, rank = GetGuildRosterInfo(index)
        if member and (member:match("^([^-]+)") or member):lower() == wanted then
            return tonumber(rank) == 0
        end
    end
    return false
end

function GD:CanManagePvPSeason()
    return self.bucket ~= nil and guildLeader(playerName())
end

-- Keep administrative actions ordered even when several happen in one second.
-- Deleted season IDs must never be reused by a replacement season.
local function nextSeasonStamp()
    local stamp = math.max(time(), resetTime() + 1, (GD.bucket.pvpSeason.ts or 0) + 1)
    for _, season in pairs(GD.bucket.pvpSeasons) do
        stamp = math.max(stamp, (season.start or 0) + 1, (season.ts or 0) + 1)
    end
    for start, deleted in pairs(GD.bucket.pvpSeasonDeletes) do
        stamp = math.max(stamp, (tonumber(start) or 0) + 1, (deleted.ts or 0) + 1)
    end
    return stamp
end

local function deleteSeason(start, stamp, author)
    local key = tostring(start)
    local previous = GD.bucket.pvpSeasonDeletes[key]
    if previous and previous.ts >= stamp then return end
    GD.bucket.pvpSeasonDeletes[key] = { ts = stamp, by = author }
    GD.bucket.pvpSeasons[key] = nil
    for id, totals in pairs(GD.bucket.pvpTotals) do
        if totals.start == start then GD.bucket.pvpTotals[id] = nil end
    end
    for id, totals in pairs(GD.bucket.pvpRivalries) do
        if totals.start == start then GD.bucket.pvpRivalries[id] = nil end
    end
    if GD.bucket.pvpSeason.start == start then
        GD.bucket.pvpSeason = { name = "All-time", start = 0, ts = stamp, by = author }
    end
    if GD.RefreshUI then GD:RefreshUI() end
end

function GD:DeletePvPSeason(start)
    if not self:CanManagePvPSeason() then return false, "Only the guild master can delete seasons." end
    start = tonumber(start)
    if not start or start <= 0 then return false, "Select a season first. All-time cannot be deleted here." end
    local stamp = nextSeasonStamp()
    deleteSeason(start, stamp, playerName())
    self:SendRecord("PD", tostring(start), stamp, playerName(), "")
    return true, "Season deleted. All-time stats were kept."
end

GD:RegisterRecordHandler("PD", function(id, ts, author)
    local start = tonumber(id)
    if not start or start <= 0 or not guildLeader(author) or ts <= resetTime() or ts > time() + 60 then return end
    deleteSeason(start, ts, author)
end)

local function applyReset(stamp, author)
    if stamp <= resetTime() then return end
    GD.bucket.pvpReset = { ts = stamp, by = author }
    GD.bucket.pvpSeasonDeletes = {}
    GD.bucket.pvpKills, GD.bucket.pvpDeaths, GD.bucket.pvpTotals, GD.bucket.pvpSeasons = {}, {}, {}, {}
    GD.bucket.pvpRivalries = {}
    GD.bucket.pvpBountyEvents, GD.pvpBountyCache = {}, nil
    GD.bucket.pvpSeason = { name = "All-time", start = 0, ts = stamp, by = author }
    honorCredits, seenPlayers = {}, {}
    unmatchedCredit, lastTarget, groupEvidence = nil, nil, {}
    if GDB then GDB.pvpHistory = {} end
    if GD.RefreshUI then GD:RefreshUI() end
end

GD:RegisterRecordHandler("PR", function(id, ts, author)
    if id ~= "wipe" or not guildLeader(author) or ts > time() + 60 then return end
    applyReset(ts, author)
end)

function GD:WipePvPStats()
    if not self.bucket then return false, "Join a guild first." end
    if not guildLeader(playerName()) then return false, "Only the guild master can wipe PvP stats." end
    local stamp = nextSeasonStamp()
    applyReset(stamp, playerName())
    self:SendRecord("PR", "wipe", stamp, playerName(), "")
    return true, "All guild PvP stats and seasons reset. Updated members receive the reset through guild sync."
end

local function isOpenWorld()
    if IsInInstance then
        local ok, inside, kind = pcall(IsInInstance)
        if ok and readable(inside) then return false end
        kind = ok and readable(kind) or nil
        if type(kind) == "string" and kind ~= "" and kind ~= "none" then return false end
    end
    for _, name in ipairs({ "IsBattleground", "IsArena" }) do
        local check = C_PvP and C_PvP[name]
        if check then
            local ok, active = pcall(check)
            if ok and readable(active) then return false end
        end
    end
    return true
end

local function sendTotals(start, player, totals)
    totals.id = "totals:" .. totalsKey(start, player)
    totals.ts = time()
    totals.by = player
    GD:SendRecord("Z", totals.id, totals.ts, player,
        table.concat({ start, totals.kills or 0, totals.kills or 0, totals.deaths or 0, resetTime() }, "\n"))
end

local function addLocalStat(field, points)
    if not GD.bucket then return end
    local player = playerName()
    local season = GD.bucket.pvpSeason or { start = 0 }
    local starts = { 0 }
    if (season.start or 0) > 0 and (not season.ends or season.ends == 0 or time() < season.ends) then
        starts[#starts + 1] = season.start
    end
    for _, start in ipairs(starts) do
        local key = totalsKey(start, player)
        local totals = GD.bucket.pvpTotals[key]
        if not totals then
            totals = { start = start, by = player, kills = 0, points = 0, deaths = 0 }
            for _, kill in ipairs(GD.bucket.pvpKills or {}) do
                if kill.by == player and kill.ts >= start then
                    totals.kills = totals.kills + 1
                    totals.points = totals.points + (tonumber(kill.points) or 1)
                end
            end
            for _, death in ipairs(GD.bucket.pvpDeaths or {}) do
                if death.by == player and death.ts >= start then totals.deaths = totals.deaths + 1 end
            end
        end
        totals[field] = (totals[field] or 0) + 1
        totals.points = totals.kills or 0
        GD.bucket.pvpTotals[key] = totals
        sendTotals(start, player, totals)
    end
end

local function encodeKill(record)
    return table.concat({ record.victim, record.victimLevel or 0, record.points or 1 }, "\n")
end

-- Keep full enemy names (including realms) distinct. Only the owning member
-- increments cumulative counters; peers merge snapshots with max, never sum.
local function rivalName(name)
    return tostring(name or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
end

local function rivalKey(start, author, enemy)
    return table.concat({ start, rivalName(author), rivalName(enemy) }, "\n")
end

local function sendRivalry(row)
    GD:SendRecord("PV", "rival", time(), row.by, table.concat({ resetTime(),
        row.start, row.kills, row.deaths, row.last, row.enemy }, "\n"))
end

local function recentRivalries(start, finish, owner, after)
    local rows = {}
    for _, source in ipairs({ { "pvpKills", "victim", "kills" }, { "pvpDeaths", "killer", "deaths" } }) do
        for _, record in ipairs(GD.bucket[source[1]] or {}) do
            local enemy = record[source[2]]
            if enemy and record.ts > resetTime() and record.ts >= start and record.ts < finish
                and (not after or record.ts > after)
                and (not owner or rivalName(record.by) == rivalName(owner)) then
                local key = rivalKey(start, record.by, enemy)
                local row = rows[key] or { start = start, by = record.by, enemy = enemy, kills = 0, deaths = 0, last = 0 }
                row[source[3]] = row[source[3]] + 1
                row.last = math.max(row.last, record.ts)
                rows[key] = row
            end
        end
    end
    return rows
end

function GD:SeedPvPRivalries()
    if not self.bucket then return end
    self.bucket.pvpRivalries = self.bucket.pvpRivalries or {}
    for _, season in ipairs(self:GetPvPSeasons()) do
        local finish = season.ends and season.ends > 0 and season.ends or math.huge
        for key, row in pairs(recentRivalries(season.start, finish, playerName())) do
            if not self.bucket.pvpRivalries[key] then self.bucket.pvpRivalries[key] = row end
        end
    end
end

local function addRivalry(enemy, field)
    GD:SeedPvPRivalries()
    local starts = { 0 }
    local season = GD.bucket.pvpSeason or {}
    if (season.start or 0) > 0 and (not season.ends or season.ends == 0 or time() < season.ends) then
        starts[#starts + 1] = season.start
    end
    for _, start in ipairs(starts) do
        local key = rivalKey(start, playerName(), enemy)
        local row = GD.bucket.pvpRivalries[key] or { start = start, by = playerName(), enemy = enemy, kills = 0, deaths = 0, last = 0 }
        row[field], row.last = row[field] + 1, time()
        GD.bucket.pvpRivalries[key] = row
        sendRivalry(row)
    end
end

GD:RegisterRecordHandler("PV", function(_, ts, author, content)
    local reset, start, kills, deaths, last, enemy = content:match("^(%d+)\n(%d+)\n(%d+)\n(%d+)\n(%d+)\n([^\n]+)$")
    reset, start, kills, deaths, last = tonumber(reset), tonumber(start), tonumber(kills), tonumber(deaths), tonumber(last)
    if not enemy or #enemy > 100 or rivalName(enemy) == "" or reset ~= resetTime()
        or kills > 1000000000 or deaths > 1000000000 or start > ts or last < start
        or ts <= resetTime() or ts > time() + 60 or last > ts or last <= resetTime()
        or (start > 0 and (start <= resetTime() or GD.bucket.pvpSeasonDeletes[tostring(start)])) then return end
    local key = rivalKey(start, author, enemy)
    local current = GD.bucket.pvpRivalries[key]
    GD.bucket.pvpRivalries[key] = { start = start, by = author, enemy = enemy,
        kills = math.max(kills, current and current.kills or 0),
        deaths = math.max(deaths, current and current.deaths or 0),
        last = math.max(last, current and current.last or 0) }
    if GD.RefreshUI then GD:RefreshUI() end
end)

function GD:ClearPersonalNemesis()
    if not self.bucket then return false, "Join a guild first." end
    self.bucket.pvpNemesisClears = self.bucket.pvpNemesisClears or {}
    self.bucket.pvpNemesisClears[rivalName(playerName())] = time()
    if self.RefreshUI then self:RefreshUI() end
    return true, "Your Nemesis board was cleared. PvP points, kills, deaths and season totals were kept."
end

function GD:GetPvPRivals(allTime, selectedStart, guildWide, sortByDeaths)
    if not self.bucket then return {} end
    self:SeedPvPRivalries()
    local season = self.bucket.pvpSeason or { start = 0 }
    if selectedStart ~= nil then
        for _, choice in ipairs(self:GetPvPSeasons()) do
            if choice.start == selectedStart then season, allTime = choice, selectedStart == 0; break end
        end
    end
    local start = allTime and 0 or season.start
    local finish = start > 0 and season.ends and season.ends > 0 and season.ends or math.huge
    local clearedAt = not guildWide and tonumber((self.bucket.pvpNemesisClears or {})[rivalName(playerName())]) or 0
    clearedAt = clearedAt or 0
    local rows = recentRivalries(start, finish, nil, clearedAt)
    for key, row in pairs(self.bucket.pvpRivalries) do
        -- Personal clears are local view cutoffs, never guild-stat resets.
        -- Cumulative snapshots contain pre-clear encounters, so use only new
        -- encounter records afterward; replayed old history stays hidden.
        if row.start == start and clearedAt == 0 then
            local recent = rows[key]
            rows[key] = { by = row.by, enemy = row.enemy,
                kills = math.max(row.kills, recent and recent.kills or 0),
                deaths = math.max(row.deaths, recent and recent.deaths or 0),
                last = math.max(row.last, recent and recent.last or 0) }
        end
    end
    local enemies = {}
    for _, row in pairs(rows) do
        if guildWide or rivalName(row.by) == rivalName(playerName()) then
            local key = rivalName(row.enemy)
            local enemy = enemies[key] or { name = row.enemy, kills = 0, deaths = 0, last = 0 }
            enemy.kills, enemy.deaths = enemy.kills + row.kills, enemy.deaths + row.deaths
            enemy.last = math.max(enemy.last, row.last)
            enemies[key] = enemy
        end
    end
    local result = {}
    local cutoff = time() - 3 * 86400
    for _, row in pairs(enemies) do
        row.kd = row.kills / math.max(1, row.deaths)
        if row.last > cutoff and (not guildWide or row.deaths > 0) then result[#result + 1] = row end
    end
    local primary, secondary = sortByDeaths and "deaths" or "kills", sortByDeaths and "kills" or "deaths"
    table.sort(result, function(a, b)
        if a[primary] ~= b[primary] then return a[primary] > b[primary] end
        if a[secondary] ~= b[secondary] then return a[secondary] > b[secondary] end
        return a.name:lower() < b.name:lower()
    end)
    return result
end

local function savePvPDeath(killer)
    if deathRecorded or not GD.bucket or not isOpenWorld() then return end
    deathRecorded = true
    local record = GD:NewRecord({ killer = killer })
    record.id = tostring(time()) .. "-death-" .. tostring(math.random(100000, 999999))
    -- Update totals before adding the recent record, so migration cannot count it twice.
    addLocalStat("deaths")
    addRivalry(record.killer, "deaths")
    if GD.RecordPvPBountyEvent then GD:RecordPvPBountyEvent("D", record, true) end
    GD:StoreRecord("pvpDeaths", record, "X", record.killer)
    trackingNote("Recorded PvP death: " .. record.killer)
end

local function hasFlag(flags, mask)
    return type(flags) == "number" and math.floor(flags / mask) % 2 == 1
end

local function recapPvPKiller()
    if not C_DeathRecap or not C_DeathRecap.HasRecapEvents or not C_DeathRecap.GetRecapEvents then return end
    local ok, hasEvents = pcall(C_DeathRecap.HasRecapEvents)
    if not ok or hasEvents ~= true then return end
    local read, events = pcall(C_DeathRecap.GetRecapEvents)
    if not read or type(events) ~= "table" then return end

    local latest, killingBlow, sawKillingBlow
    for _, event in ipairs(events) do
        local overkill = tonumber(readable(event.overkill))
        if overkill and overkill >= 0 then sawKillingBlow = true end
        local flags = readable(event.sourceFlags)
        local name = readable(event.sourceName)
        if type(name) == "string" and name ~= "" and hasFlag(flags, 0x40) and hasFlag(flags, 0x400) then
            local timestamp = tonumber(readable(event.timestamp))
            local candidate = { name = name, timestamp = timestamp }
            if overkill and overkill >= 0 then
                killingBlow = candidate
            elseif not latest or (timestamp and (not latest.timestamp or timestamp >= latest.timestamp)) then
                latest = candidate
            end
        end
    end
    local candidate = killingBlow or (not sawKillingBlow and latest)
    if candidate and candidate.timestamp and candidate.timestamp < time() - 60 then return end
    return candidate and candidate.name
end

local function inspectDeathRecap(serial, attempt)
    if serial ~= deathSerial or deathRecorded then return end
    local killer = recapPvPKiller()
    if killer then savePvPDeath(killer); return end
    if attempt < 3 and C_Timer and C_Timer.After then
        local delays = { 0.3, 1, 2 }
        C_Timer.After(delays[attempt + 1] - delays[attempt], function()
            inspectDeathRecap(serial, attempt + 1)
        end)
    end
end

local function recordDeath()
    deathSerial = deathSerial + 1
    local serial = deathSerial
    if C_Timer and C_Timer.After then
        C_Timer.After(0.3, function() inspectDeathRecap(serial, 1) end)
    else
        inspectDeathRecap(serial, 1)
    end
end

GD:RegisterEventHandler("PLAYER_DEAD", recordDeath)
local function resetDeathTracking()
    -- PLAYER_ALIVE also fires on release; a ghost is still the same death.
    if unitValue(UnitIsDeadOrGhost, "player") ~= false then return end
    deathSerial, deathRecorded = deathSerial + 1, false
end
GD:RegisterEventHandler("PLAYER_ALIVE", resetDeathTracking)
GD:RegisterEventHandler("PLAYER_UNGHOST", resetDeathTracking)

local function normalizedName(name)
    local baseName = tostring(name or ""):match("^([^-]+)") or tostring(name or "")
    return baseName:lower():gsub("%s", "")
end

local enemyClassTokens = { WARRIOR=true, PALADIN=true, HUNTER=true, ROGUE=true, PRIEST=true,
    DEATHKNIGHT=true, SHAMAN=true, MAGE=true, WARLOCK=true, MONK=true, DRUID=true, DEMONHUNTER=true, EVOKER=true }
function GD:RememberPvPEnemyClass(name, class)
    if not self.bucket or type(name) ~= "string" or name == "" or type(class) ~= "string" then return end
    local token = class:upper():gsub("%s", "")
    for file, localized in pairs(LOCALIZED_CLASS_NAMES_MALE or {}) do if localized == class then token = file; break end end
    for file, localized in pairs(LOCALIZED_CLASS_NAMES_FEMALE or {}) do if localized == class then token = file; break end end
    if not enemyClassTokens[token] then return end
    self.bucket.pvpEnemyClasses = self.bucket.pvpEnemyClasses or {}
    self.bucket.pvpEnemyClasses[normalizedName(name)] = token
end
function GD:GetPvPEnemyClass(name)
    local classes = self.bucket and self.bucket.pvpEnemyClasses
    return classes and classes[normalizedName(name)] or nil
end

local function recordKill(victim, victimLevel, outdoors)
    if not GD.bucket then trackingNote("No guild data available"); return end
    if not outdoors then trackingNote("Reward ignored: instanced area"); return end
    if not victim or victim == "" then trackingNote("Reward received without an identified enemy"); return end
    local level = tonumber(victimLevel) or 0
    local ownLevel = tonumber(unitValue(UnitLevel, "player")) or 60
    if level == -1 then level = math.min(60, ownLevel + 10)
    elseif level <= 0 then level = ownLevel end
    local record = GD:NewRecord({ victim = victim, victimLevel = level, points = 1 })
    record.id = tostring(time()) .. "-pvp-" .. tostring(math.random(100000, 999999))
    addLocalStat("kills", record.points)
    addRivalry(victim, "kills")
    if GD.RecordPvPBountyEvent then GD:RecordPvPBountyEvent("K", record, true) end
    trackingNote("Recorded " .. victim .. ": +" .. record.points .. " points")
    if GD.ShowPvPPopup then
        local player = playerName()
        local seasonStart = (GD.bucket.pvpSeason or {}).start or 0
        local totals = GD.bucket.pvpTotals[totalsKey(seasonStart, player)]
        GD:ShowPvPPopup(record.points, victim, level, totals and totals.kills or 1)
    end
    GD:StoreRecord("pvpKills", record, "P", encodeKill(record))
    return true
end

GD:RegisterRecordHandler("P", function(id, ts, author, content, sender)
    if ts <= resetTime() then return end
    local victim, level, points = content:match("^(.-)\n(%d+)\n(%d+)$")
    level, points = tonumber(level), tonumber(points)
    if not victim or victim == "" or #victim > 100 or not level or level > 100 or not points or points < 1 or points > 5 then return end
    GD:StoreRecord("pvpKills", { id = id, ts = ts, by = author, victim = victim, victimLevel = level, points = points })
    if GD.RecordPvPBountyEvent then GD:RecordPvPBountyEvent("K", { id = id, ts = ts, by = author, victim = victim }) end
    if retryGroupCredit then retryGroupCredit(ts, author, sender, victim, level) end
end)

GD:RegisterRecordHandler("X", function(id, ts, author, content)
    if ts <= resetTime() then return end
    local killer = content:gsub("^%s+", ""):gsub("%s+$", "")
    if killer == "" or #killer > 100 then return end
    GD:StoreRecord("pvpDeaths", { id = id, ts = ts, by = author, killer = killer })
    if GD.RecordPvPBountyEvent then GD:RecordPvPBountyEvent("D", { id = id, ts = ts, by = author, killer = killer }) end
end)

GD:RegisterRecordHandler("Y", function(id, ts, author, content)
    if ts <= resetTime() then return end
    if not guildLeader(author) then return end
    local name, start, ends = content:match("^(.-)\n(%d+)\n(%d+)$")
    if not name then name, start = content:match("^(.-)\n(%d+)$") end
    start = tonumber(start)
    if start and start > 0 and start <= resetTime() then return end
    if start and GD.bucket.pvpSeasonDeletes[tostring(start)] then return end
    ends = tonumber(ends) or 0
    if not name or name == "" or #name > 80 or not start then return end
    if id ~= "season" and id ~= "season:" .. tostring(start) then return end
    if ends ~= 0 and ends <= start then return end
    local current = GD.bucket.pvpSeason or {}
    local saved = GD.bucket.pvpSeasons[tostring(start)]
    local incoming = { name = name, start = start, ends = ends, ts = ts, by = author }
    if not saved or (saved.ts or 0) <= ts then GD.bucket.pvpSeasons[tostring(start)] = incoming end
    if id == "season" and (current.ts or 0) <= ts then
        if (current.start or 0) > 0 then
            local previous = GD.bucket.pvpSeasons[tostring(current.start)]
            if not previous or (previous.ts or 0) < (current.ts or 0) then
                GD.bucket.pvpSeasons[tostring(current.start)] = current
            end
        end
        GD.bucket.pvpSeason = incoming
        GD.bucket.pvpSeasons[tostring(start)] = incoming
    end
    if GD.RefreshUI then GD:RefreshUI() end
end)

GD:RegisterRecordHandler("Z", function(id, ts, author, content)
    local body, epoch = content:match("^(.*)\n(%d+)$")
    if body and select(2, content:gsub("\n", "")) == 4 then
        if tonumber(epoch) ~= resetTime() then return end
        content = body
    elseif resetTime() > 0 then return end
    local start, kills, points, deaths = content:match("^(%d+)\n(%d+)\n(%d+)\n(%d+)$")
    start, kills, points, deaths = tonumber(start), tonumber(kills), tonumber(points), tonumber(deaths)
    if start and start > 0 and start <= resetTime() then return end
    if start and GD.bucket.pvpSeasonDeletes[tostring(start)] then return end
    if not start or not kills or not points or not deaths or #author > 100 then return end
    local key = totalsKey(start, author)
    local current = GD.bucket.pvpTotals[key]
    if not current or kills > (current.kills or 0) or points > (current.points or 0) or deaths > (current.deaths or 0) then
        GD.bucket.pvpTotals[key] = { start = start, by = author, kills = math.max(kills, current and current.kills or 0), points = math.max(points, current and current.points or 0), deaths = math.max(deaths, current and current.deaths or 0), ts = ts }
        if GD.RefreshUI then GD:RefreshUI() end
    end
end)

local honorPatterns
local function buildHonorPatterns()
    honorPatterns = {}
    local function add(formatString)
        if type(formatString) ~= "string" or formatString == "" then return end
        local pattern = formatString:gsub("%%%d%$", "%%")
        pattern = pattern:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")
        local first = true
        pattern = pattern:gsub("%%([sd])", function(kind)
            if kind == "d" then return "%d+" end
            if first then first = false; return "(.-)" end
            return ".-"
        end)
        honorPatterns[#honorPatterns + 1] = "^" .. pattern .. "$"
    end
    add(COMBATLOG_HONORGAIN)
    add(COMBATLOG_HONORGAIN_NO_RANK)
    add(COMBATLOG_HONORGAIN_EXHAUSTION1)
    add("%s dies, honorable kill Rank: %s (Estimated Honor Points: %d)")
    add("%s dies, honorable kill (Estimated Honor Points: %d)")
    honorPatterns[#honorPatterns + 1] = "^(.-) dies, honorable kill"
end

local function victimFromHonorMessage(message)
    if type(message) ~= "string" then return end
    message = message:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    message = message:gsub("|H.-|h(.-)|h", "%1"):gsub("^%s+", ""):gsub("%s+$", "")
    if not honorPatterns then buildHonorPatterns() end
    for _, pattern in ipairs(honorPatterns) do
        local name = message:match(pattern)
        if name and name ~= "" then return name end
    end
    -- Some clients change capitalization or punctuation in the English text.
    local at = message:lower():find(" dies", 1, true)
    if at and message:lower():find("honorable kill", at, true) then
        return message:sub(1, at - 1)
    end
end

local function levelForVictim(name)
    local wanted = normalizedName(name)
    local first = (tostring(name):match("^([^-]+)") or tostring(name)):lower()
    local found
    for _, seen in pairs(seenPlayers) do
        local seenName = tostring(seen.name or "")
        if GetTime() - seen.seen <= 900 and (normalizedName(seenName) == wanted or seenName:lower() == first) then
            if found and found ~= seen then return 0 end
            found = seen
        end
    end
    return found and found.level or 0
end

-- Honor messages and counter updates describe the same reward. Resolve one
-- short batch together, retaining the location at the time of each signal.
local function resolveCredits()
    creditScheduled = false
    local batch = honorCredits
    honorCredits = {}
    local names, counters, outdoorCounter = 0, 0, false
    for _, reward in ipairs(batch) do
        if reward.victim then
            names = names + 1
            recordKill(reward.victim, levelForVictim(reward.victim), reward.outdoors)
        else
            counters = counters + 1
            outdoorCounter = outdoorCounter or reward.outdoors
        end
    end
    if counters <= names or not outdoorCounter then return end
    refreshVisiblePlayers()
    local candidate
    if lastTarget and GetTime() - lastTarget.targetAt <= 15 then
        local guid = unitValue(UnitGUID, "target")
        local dead = unitValue(UnitIsDeadOrGhost, "target")
        if dead or (guid and guid ~= lastTarget.guid) or unitValue(UnitExists, "target") == false then
            candidate = lastTarget
        end
    end
    if candidate then unmatchedCredit = nil; recordKill(candidate.name, candidate.level, true); return end
    for _, seen in pairs(seenPlayers) do
        if seen.diedAt and GetTime() - seen.diedAt <= 12 then
            -- Without a named message, multiple recent deaths are ambiguous.
            if candidate then trackingNote("Kill credit received: multiple enemy deaths, no named victim"); return end
            candidate = seen
        end
    end
    if not candidate and groupEvidence.expires and GetTime() <= groupEvidence.expires then
        candidate = groupEvidence
    end
    if candidate then
        recordKill(candidate.name, candidate.level, true)
        unmatchedCredit = nil
    else
        unmatchedCredit = { expires = GetTime() + 12 }
        trackingNote("Own kill credit received; waiting for enemy identification")
    end
end

-- A live report from someone currently in our group supplies a victim name,
-- never credit. Only consume it if this client already received its own reward.
retryGroupCredit = function(stamp, author, sender, victim, level)
    if not sender or normalizedName(sender) ~= normalizedName(author) then return end
    if math.abs(time() - stamp) > 12 or not isOpenWorld() then return end
    local grouped = false
    for _, prefix in ipairs({ "party", "raid" }) do
        local count = prefix == "party" and 4 or 40
        for index = 1, count do
            local name = unitValue(GetUnitName, prefix .. index)
            if name and normalizedName(name) == normalizedName(sender) then grouped = true; break end
        end
        if grouped then break end
    end
    if not grouped then return end
    groupEvidence = { name = victim, level = level, expires = GetTime() + 12 }
    if unmatchedCredit and GetTime() <= unmatchedCredit.expires then
        unmatchedCredit = nil
        recordKill(victim, level, true)
    end
end

local function queueCredit(victim)
    if not GD.bucket then return end
    honorCredits[#honorCredits + 1] = { victim = victim, outdoors = isOpenWorld() }
    if creditScheduled then return end
    creditScheduled = true
    C_Timer.After(0.8, resolveCredits)
end

GD:RegisterEventHandler("CHAT_MSG_COMBAT_HONOR_GAIN", function(_, message)
    message = readable(message)
    GD.pvpLastHonorMessage = type(message) == "string" and message or "Honor event had no readable text"
    refreshVisiblePlayers()
    local ok, victim = pcall(victimFromHonorMessage, message)
    if not ok then victim = nil end
    if victim then queueCredit(victim)
    else
        -- Generic honor can come from objectives and other rewards. Only a
        -- named honorable-kill message or the game's kill-credit event may
        -- authorize a kill; death observations only identify its victim.
        if not creditScheduled and not unmatchedCredit then
            trackingNote("Honor received; waiting for the game's honorable-kill credit")
        end
    end
end)
GD:RegisterEventHandler("PLAYER_PVP_KILLS_CHANGED", function(_, unit)
    unit = readable(unit)
    if type(unit) == "string" and unit ~= "player" then return end
    refreshVisiblePlayers()
    queueCredit(nil)
end)

GD:RegisterHistoryProvider(function()
    GD:SeedPvPRivalries()
    local reset = GD.bucket.pvpReset
    if reset and reset.ts > 0 then GD:SendRecord("PR", "wipe", reset.ts, reset.by, "") end
    for start, deleted in pairs(GD.bucket.pvpSeasonDeletes) do
        GD:SendRecord("PD", start, deleted.ts, deleted.by, "")
    end
    local list = GD.bucket.pvpKills or {}
    for i = math.min(#list, GD.maxItems), 1, -1 do
        local record = list[i]
        GD:SendRecord("P", record.id, record.ts, record.by, encodeKill(record))
    end
    local deaths = GD.bucket.pvpDeaths or {}
    for i = math.min(#deaths, GD.maxItems), 1, -1 do
        local death = deaths[i]
        GD:SendRecord("X", death.id, death.ts, death.by, death.killer)
    end
    local season = GD.bucket.pvpSeason or { name = "All-time", start = 0, ts = 0 }
    if season.ts and season.ts > 0 then GD:SendRecord("Y", "season", season.ts, season.by or "Guild officer", table.concat({ season.name, season.start, season.ends or 0 }, "\n")) end
    for _, archived in pairs(GD.bucket.pvpSeasons) do
        GD:SendRecord("Y", "season:" .. archived.start, archived.ts, archived.by,
            table.concat({ archived.name, archived.start, archived.ends or 0 }, "\n"))
    end
    for _, totals in pairs(GD.bucket.pvpTotals or {}) do
        sendTotals(totals.start or 0, totals.by, totals)
    end
    for _, row in pairs(GD.bucket.pvpRivalries) do sendRivalry(row) end
end)

-- Cache visible player units so honor messages can include the victim level
-- when that player was recently visible.
local function capturePlayer(unit)
    if not unitValue(UnitExists, unit) or not unitValue(UnitIsPlayer, unit) then return end
    if UnitFactionGroup then
        local faction = unitValue(UnitFactionGroup, unit)
        if not faction or faction == "Neutral" or faction == unitValue(UnitFactionGroup, "player") then return end
    end
    local guid = unitValue(UnitGUID, unit)
    local name = unitValue(GetUnitName, unit) or unitValue(UnitName, unit)
    if type(guid) ~= "string" or type(name) ~= "string" or name == "" then return end
    if UnitClass then
        local ok, localized, token = pcall(UnitClass, unit)
        if ok then GD:RememberPvPEnemyClass(name, readable(token) or readable(localized)) end
    end
    local level = tonumber(unitValue(UnitLevel, unit)) or 0
    local seen = seenPlayers[guid] or {}
    seen.guid = guid
    seen.name, seen.level, seen.seen = name, level or 0, GetTime()
    local dead = unitValue(UnitIsDeadOrGhost, unit)
    if dead then
        if seen.alive and not seen.diedAt then seen.diedAt = seen.seen end
    elseif dead == false then
        seen.alive, seen.diedAt = true, nil
    end
    seenPlayers[guid] = seen
    if unit == "target" then seen.targetAt = seen.seen; lastTarget = seen end
end

captureVisiblePlayers = function()
    capturePlayer("target")
    capturePlayer("mouseover")
    capturePlayer("focus")
    for index = 1, 4 do capturePlayer("party" .. index .. "target") end
    if IsInRaid and IsInRaid() then
        for index = 1, 40 do capturePlayer("raid" .. index .. "target") end
    end
    if GetNumNameplates then
        for i = 1, GetNumNameplates() do capturePlayer("nameplate" .. i) end
    else
        for i = 1, 40 do capturePlayer("nameplate" .. i) end
    end
end

GD:RegisterEventHandler("PLAYER_TARGET_CHANGED", refreshVisiblePlayers)
GD:RegisterEventHandler("UPDATE_MOUSEOVER_UNIT", refreshVisiblePlayers)
GD:RegisterEventHandler("NAME_PLATE_UNIT_ADDED", function(_, unit) capturePlayer(unit) end)
GD:RegisterEventHandler("NAME_PLATE_UNIT_REMOVED", function(_, unit) capturePlayer(unit) end)
GD:RegisterEventHandler("UNIT_HEALTH", function(_, unit)
    if unit == "target" or unit == "focus" then capturePlayer(unit) end
end)
GD:RegisterEventHandler("UNIT_FLAGS", function(_, unit)
    if unit == "target" or unit == "focus" then capturePlayer(unit) end
end)
-- This event supplies death evidence only. Points still require the local
-- player's own honor/kill credit, so a group member's killing blow cannot
-- independently award points.
GD:RegisterEventHandler("PARTY_KILL", function(_, attacker, victim)
    victim = readable(victim)
    if type(victim) ~= "string" then return end
    local seen = seenPlayers[victim]
    if seen then seen.diedAt = GetTime() end
end)
GD:RegisterEventHandler("PLAYER_ENTERING_WORLD", function()
    seenPlayers, groupEvidence = {}, {}
    lastTarget, unmatchedCredit = nil, nil
    deathSerial = deathSerial + 1
    deathRecorded = unitValue(UnitIsDeadOrGhost, "player") == true
end)
function GD:StartPvPSeason(name, endDate, restart)
    if not self:CanManagePvPSeason() then return false, "Only the guild master can start a PvP season." end
    name = (name or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if name == "" or #name > 80 then return false, "Enter a season name (up to 80 characters)." end
    local ts = nextSeasonStamp() + (restart and 1 or 0)
    local day, month, year = tostring(endDate or ""):match("^(%d%d)%-(%d%d)%-(%d%d%d%d)$")
    if not year then return false, "Enter an end date as DD-MM-YYYY (your local time)." end
    year, month, day = tonumber(year), tonumber(month), tonumber(day)
    if year < 1971 or year > 2099 or month < 1 or month > 12 or day < 1 or day > 31 then
        return false, "Enter a valid end date."
    end
    local midnight = time({ year = year, month = month, day = day, hour = 0, min = 0, sec = 0 })
    if not midnight or date("%d-%m-%Y", midnight) ~= endDate then return false, "Enter a valid end date." end
    local ends = time({ year = year, month = month, day = day + 1, hour = 0, min = 0, sec = 0 })
    if ends <= ts then return false, "The end date must be today or later." end
    if restart then
        name = "Season 1"
        local starts = {}
        for _, season in ipairs(self:GetPvPSeasons()) do
            if season.start > 0 then starts[#starts + 1] = season.start end
        end
        for _, start in ipairs(starts) do
            deleteSeason(start, ts - 1, playerName())
            self:SendRecord("PD", tostring(start), ts - 1, playerName(), "")
        end
    end
    local player = playerName()
    local previous = self.bucket.pvpSeason
    if previous and (previous.start or 0) > 0 then
        -- Starting a replacement season closes the previous scoring window.
        previous.ends = math.min(previous.ends and previous.ends > 0 and previous.ends or ts, ts)
        previous.ts, previous.by = ts, player
        self.bucket.pvpSeasons[tostring(previous.start)] = previous
        self:SendRecord("Y", "season:" .. previous.start, previous.ts, player,
            table.concat({ previous.name, previous.start, previous.ends }, "\n"))
    end
    self.bucket.pvpSeason = { name = name, start = ts, ends = ends, ts = ts, by = player }
    self.bucket.pvpSeasons[tostring(ts)] = self.bucket.pvpSeason
    self:SendRecord("Y", "season", ts, player, table.concat({ name, ts, ends }, "\n"))
    self:RefreshUI()
    return true, "PvP season started: " .. name
end

GD:RegisterCommand("pvp", function(rest)
    local action, name = rest:match("^(%S+)%s*(.*)$")
    if (action or ""):lower() == "wipe" then
        if not guildLeader(playerName()) then print("GuildDB: Only the guild master can wipe PvP stats."); return end
        if name ~= "CONFIRM" then print("GuildDB: This erases all guild PvP points, kills, deaths, history and seasons. Type /gd pvp wipe CONFIRM to proceed."); return end
        local _, result = GD:WipePvPStats()
        print("GuildDB: " .. result)
        return
    end
    GD.activeTab = "PvP"
    GD:Open()
end)

function GD:GetPvPSeasons()
    local bucket = self.bucket or {}
    local choices, known = {}, {}
    for start in pairs(bucket.pvpSeasonDeletes or {}) do known[tonumber(start)] = true end
    local current = bucket.pvpSeason
    if current and (current.start or 0) > 0 and not known[current.start] then
        choices[#choices + 1], known[current.start] = current, true
    end
    for _, season in pairs(bucket.pvpSeasons or {}) do
        if not known[season.start] then choices[#choices + 1], known[season.start] = season, true end
    end
    for _, total in pairs(bucket.pvpTotals or {}) do
        local start = total.start or 0
        if start > 0 and not known[start] then
            choices[#choices + 1] = { start = start, name = "Season " .. date("%d-%m-%Y", start) }
            known[start] = true
        end
    end
    table.sort(choices, function(a, b) return a.start > b.start end)
    for index = 2, #choices do
        local older = choices[index]
        older = { name = older.name, start = older.start, ends = older.ends, ts = older.ts, by = older.by }
        older.ends = math.min(older.ends and older.ends > 0 and older.ends or math.huge, choices[index - 1].start)
        choices[index] = older
    end
    choices[#choices + 1] = { start = 0, name = "All-time" }
    return choices
end

function GD:GetPvPLeaderboard(allTime, selectedStart)
    local bucket = GD.bucket or {}
    local season = bucket.pvpSeason or { name = "All-time", start = 0 }
    if selectedStart ~= nil then
        allTime = false
        for _, choice in ipairs(self:GetPvPSeasons()) do
            if choice.start == selectedStart then season = choice; allTime = selectedStart == 0; break end
        end
    end
    if allTime then season = { name = "All-time", start = 0 } end
    local start = allTime and 0 or (season.start or 0)
    local finish = not allTime and season.ends and season.ends > 0 and season.ends or math.huge
    local scores, totalRows = {}, {}
    for _, total in pairs(bucket.pvpTotals or {}) do
        if (total.start or 0) == start then
            local score = scores[total.by] or { name = total.by, points = 0, kills = 0, deaths = 0, recentPoints = { 0, 0, 0, 0, 0 } }
            score.points = math.max(score.points, total.points or 0)
            score.kills = math.max(score.kills, total.kills or 0)
            score.deaths = math.max(score.deaths, total.deaths or 0)
            scores[total.by] = score
            totalRows[total.by] = true
        end
    end
    for _, kill in ipairs(bucket.pvpKills or {}) do
        if kill.ts >= start and kill.ts < finish then
            local score = scores[kill.by] or { name = kill.by, points = 0, kills = 0, deaths = 0, recentPoints = { 0, 0, 0, 0, 0 } }
            if not totalRows[kill.by] then
                score.points = score.points + (tonumber(kill.points) or 1)
                score.kills = score.kills + 1
            end
            local band = math.max(1, math.min(5, tonumber(kill.points) or 1))
            score.recentPoints[band] = score.recentPoints[band] + 1
            if not score.lastKill or kill.ts > score.lastKill.ts then score.lastKill = kill end
            scores[kill.by] = score
        end
    end
    for _, death in ipairs(bucket.pvpDeaths or {}) do
        if death.ts >= start and death.ts < finish then
            local score = scores[death.by] or { name = death.by, points = 0, kills = 0, deaths = 0, recentPoints = { 0, 0, 0, 0, 0 } }
            if not totalRows[death.by] then score.deaths = score.deaths + 1 end
            scores[death.by] = score
        end
    end
    local bonuses = self.GetPvPBountyPoints and self:GetPvPBountyPoints(start, finish) or {}
    for _, bonus in pairs(bonuses) do
        local score = scores[bonus.name]
        if not score then
            for name, candidate in pairs(scores) do
                if name:lower() == bonus.name:lower() then score = candidate; break end
            end
        end
        if not score then
            score = { name = bonus.name, kills = 0, deaths = 0, recentPoints = { 0, 0, 0, 0, 0 } }
            scores[bonus.name] = score
        end
        score.bountyPoints = bonus.points
    end
    local ranking = {}
    for _, score in pairs(scores) do
        score.points = score.kills + (score.bountyPoints or 0)
        score.kd = score.kills / math.max(1, score.deaths)
        ranking[#ranking + 1] = score
    end
    table.sort(ranking, function(a, b)
        if a.points ~= b.points then return a.points > b.points end
        if a.kills ~= b.kills then return a.kills > b.kills end
        return a.name:lower() < b.name:lower()
    end)
    local ownName = playerName()
    local ownScore, ownRank
    for rank, score in ipairs(ranking) do
        if ownName and score.name:lower() == ownName:lower() then ownScore, ownRank = score, rank; break end
    end
    return season, ranking, ownScore, ownRank
end

GD:RegisterTab("PvP", function()
    if not GD.bucket then return "Join a guild to see the PvP leaderboard." end
    local kills = GD.bucket.pvpKills or {}
    local deaths = GD.bucket.pvpDeaths or {}
    if #kills == 0 and #deaths == 0 and not next(GD.bucket.pvpTotals or {}) then return "No outdoor PvP kills recorded yet. Defeat an enemy player in the open world to earn points." end
    local season = GD.bucket.pvpSeason or { name = "All-time", start = 0 }
    local _, ranking = GD:GetPvPLeaderboard()
    local wanted = {}
    for _, death in ipairs(deaths) do
        if death.ts >= (season.start or 0) and (not season.ends or season.ends == 0 or death.ts < season.ends) then
            wanted[death.killer] = (wanted[death.killer] or 0) + 1
        end
    end
    local lines = { "PvP season: " .. GD:Display(season.name or "All-time"), "Ranked by kills + bounty bonus points since season start", "" }
    for rank, score in ipairs(ranking) do
        lines[#lines + 1] = ("%d. %s — %d points · %d kills / %d deaths · %.2f K/D"):format(rank, GD:Display(score.name), score.points, score.kills, score.deaths, score.kills / math.max(1, score.deaths))
    end
    lines[#lines + 1] = ""
    lines[#lines + 1] = "Recent kills:"
    local shown = 0
    for _, kill in ipairs(kills) do
        if kill.ts >= (season.start or 0) and (not season.ends or season.ends == 0 or kill.ts < season.ends) and shown < 10 then
            shown = shown + 1
            local level = kill.victimLevel and kill.victimLevel > 0 and (" (level " .. kill.victimLevel .. ")") or " (level unknown)"
            lines[#lines + 1] = ("%s defeated %s%s · +%d"):format(GD:Display(kill.by), GD:Display(kill.victim), level, kill.points or 1)
        end
    end
    local enemies = {}
    for name, deaths in pairs(wanted) do enemies[#enemies + 1] = { name = name, deaths = deaths } end
    table.sort(enemies, function(a, b) if a.deaths ~= b.deaths then return a.deaths > b.deaths end; return a.name:lower() < b.name:lower() end)
    lines[#lines + 1] = ""
    lines[#lines + 1] = "Most wanted (enemy players with most guild kills against us):"
    for i = 1, math.min(#enemies, 5) do lines[#lines + 1] = ("%d. %s · %d kill(s)"):format(i, GD:Display(enemies[i].name), enemies[i].deaths) end
    return table.concat(lines, "\n")
end)
