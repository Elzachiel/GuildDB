-- Self-published character snapshots. No remote inspection or invented access.
local _, GD = ...
GD:RegisterBucket("characterSheets", function() return {} end)
GD:RegisterBucket("attunementDeclarations", function() return {} end)
GD.EquipmentSlots = { "Head", "Neck", "Shoulders", "Shirt", "Chest", "Waist", "Legs", "Feet", "Wrists", "Hands", "Ring 1", "Ring 2", "Trinket 1", "Trinket 2", "Back", "Main hand", "Off hand", "Ranged", "Tabard" }
GD.CharacterKeys = {
    { name = "Drakefire Amulet", item = 16309 }, { name = "Seal of Ascension", item = 12344 },
    { name = "Skeleton Key", item = 13704 }, { name = "Crescent Key", item = 18249 },
    { name = "Shadowforge Key", item = 11000 }, { name = "Brooch of the Wardens", item = 277136 },
}
GD.CharacterAttunements = { "Onyxia", "Molten Core", "Blackwing Lair", "Naxxramas" }
-- Keep the wire slots stable while only exposing currently supported raids.
GD.VisibleCharacterAttunements = { 1 }
local function key(name) return tostring(name or ""):lower() end
function GD:GetCharacterSheet(name)
    for author, sheet in pairs(self.bucket and self.bucket.characterSheets or {}) do
        if key(author) == key(name) then return sheet, author end
    end
end
local function apply(id, ts, author, payload)
    if not GD.bucket or key(id) ~= key(author) or #id == 0 or #id > 100
        or type(ts) ~= "number" or ts > time() + 60 or ts < time() - 30 * 86400 then return false end
    local rows = {}
    for line in (payload .. "\n"):gmatch("([^\n]*)\n") do rows[#rows + 1] = line end
    if #rows ~= 22 or rows[1] ~= "1" or not rows[21]:match("^[01u][01u][01u][01u][01u][01u]$")
        or not rows[22]:match("^[qmun][qmun][qmun][qmun]$") then return false end
    local previous, storedName = GD:GetCharacterSheet(author)
    if previous and previous.ts >= ts then return false end
    local gear = {}
    for slot = 1, 19 do
        local value = rows[slot + 1]
        if #value > 200 or (value ~= "-" and value ~= "?" and not value:match("^item:[%d:%-]+$")) then return false end
        gear[slot] = value
    end
    GD.bucket.characterSheets[storedName or author] = { gear = gear, keys = rows[21], attunements = rows[22], ts = ts, by = author, payload = payload }
    GD:QueueUIRefresh()
    return true
end
GD:RegisterRecordHandler("CS", apply, 4100)
local requestBucket, requests, lastReply = nil, {}, nil
function GD:RequestMemberSheet(name)
    if not self.bucket or key(name)==key(self:PresenceName()) then return false end
    if requestBucket~=self.bucket then requestBucket,requests,lastReply=self.bucket,{},nil end
    local now=GetTime()
    if requests[key(name)] and now-requests[key(name)]<30 then return false end
    requests[key(name)]=now
    self:SendRecord("CQ",name,time(),self:PresenceName(),"")
    return true
end
GD:RegisterRecordHandler("CQ",function(id,ts,author,content)
    if not GD.bucket or key(id)~=key(GD:PresenceName()) or math.abs(time()-ts)>60 or content~="" then return false end
    if requestBucket~=GD.bucket then requestBucket,requests,lastReply=GD.bucket,{},nil end
    local now=GetTime()
    if lastReply and now-lastReply<15 then return false end
    lastReply=now
    return GD:PublishCharacterSheet(true)
end,1)
GD:RegisterHistoryProvider(function()
    for name, sheet in pairs(GD.bucket and GD.bucket.characterSheets or {}) do
        if sheet.ts >= time() - 30 * 86400 then GD:SendRecord("CS", name, sheet.ts, name, sheet.payload) end
    end
end)

local lastPayload, lastBucket, lastSent, pending
function GD:PublishCharacterSheet(force)
    if not self.bucket then return false end
    if self.PublishAttunementProgress then self:PublishAttunementProgress(force) end
    local name = self:PresenceName()
    local rows = { "1" }
    for slot = 1, 19 do
        local link = GetInventoryItemLink and GetInventoryItemLink("player", slot)
        local itemID = GetInventoryItemID and GetInventoryItemID("player", slot)
        rows[#rows + 1] = link and link:match("(item:[%d:%-]+)") or itemID and ("item:" .. itemID) or (GetInventoryItemLink and "-" or "?")
    end
    local keys = {}
    local countItem = C_Item and C_Item.GetItemCount or GetItemCount
    for _, entry in ipairs(self.CharacterKeys) do
        local ok, count
        if countItem then ok, count = pcall(countItem, entry.item, true) end
        keys[#keys + 1] = ok and type(count) == "number" and (count > 0 and "1" or "0") or "u"
    end
    rows[#rows + 1] = table.concat(keys)
    local declarations = self.bucket.attunementDeclarations[name] or {}
    local attunements = {}
    local quest = C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted or IsQuestFlaggedCompleted
    local questID = UnitFactionGroup and UnitFactionGroup("player") == "Horde" and 6602 or 6502
    for index in ipairs(self.CharacterAttunements) do
        local detected = false
        if index == 1 and quest then local ok, done = pcall(quest, questID); detected = ok and done == true end
        attunements[index] = detected and "q" or declarations[index] == true and "m" or declarations[index] == "not" and "n" or "u"
    end
    rows[#rows + 1] = table.concat(attunements)
    local payload = table.concat(rows, "\n")
    if not force and lastBucket == self.bucket and lastPayload == payload then return false end
    local previous = self:GetCharacterSheet(name)
    local stamp = math.max(time(), previous and previous.ts + 1 or 0)
    if stamp > time() + 60 then return false end
    if not apply(name, stamp, name, payload) then return false end
    lastPayload, lastBucket = payload, self.bucket
    if not force and lastSent and GetTime() - lastSent < 30 and C_Timer and C_Timer.After then
        if not pending then
            pending = true
            C_Timer.After(30, function() pending = nil; GD:PublishCharacterSheet(true) end)
        end
    else
        self:SendRecord("CS", name, stamp, name, payload)
        lastSent = GetTime()
    end
    return true
end
function GD:SetCharacterAttunements(selected)
    if not self.bucket then return false, "Join a guild first." end
    local flags = {}
    for index, label in ipairs(self.CharacterAttunements) do flags[index] = selected[label] == "not" and "not" or selected[label] == true end
    self.bucket.attunementDeclarations[self:PresenceName()] = flags
    self:PublishCharacterSheet(true)
    return true, "Self-reported attunements saved and shared."
end
function GD:GetCharacterAlts(name)
    local profile = self:GetProfile(name)
    local result, seen = {}, { [key(name)] = true }
    for alt in tostring(profile and profile.alts or ""):gmatch("[^,;\n]+") do
        alt = alt:match("^%s*(.-)%s*$")
        if alt ~= "" and not seen[key(alt)] then
            seen[key(alt)] = true
            local match
            for _, member in ipairs(self.roster or {}) do if key(member.name) == key(alt) then match = member; break end end
            result[#result + 1] = { name = match and match.name or alt, member = match }
        end
    end
    return result
end
local watcher = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_EQUIPMENT_CHANGED", "BAG_UPDATE_DELAYED", "QUEST_TURNED_IN", "BANKFRAME_CLOSED" }) do pcall(watcher.RegisterEvent, watcher, event) end
local queued = false
local function schedule()
    if queued then return end
    queued = true
    local function collect() queued = false; GD:PublishCharacterSheet() end
    if C_Timer and C_Timer.After then C_Timer.After(2, collect) else collect() end
end
watcher:SetScript("OnEvent", schedule)
GD:RegisterEventHandler("GUILDDB_GUILD_READY", schedule)
