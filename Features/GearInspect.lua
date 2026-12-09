-- WoW Forever: nearby unit inspection only. No Retail APIs, bags or quest reads.
local _, GD = ...
GD:RegisterBucket("inspectedGear", function() return {} end)
GD.inspectRevision = 0
local pending, nextAllowed = nil, 0
local messages, attempted = {}, {}
local function key(name) return tostring(name or ""):lower() end
local function status(name, message)
    if messages[key(name)] == message then return end
    messages[key(name)] = message
    GD.inspectRevision = GD.inspectRevision + 1
    GD:QueueUIRefresh()
end
function GD:GetGearInspectStatus(name) return messages[key(name)], pending ~= nil and key(pending.name) == key(name) end
local function gearCount(record)
    local count=0
    for slot,item in pairs(record and record.gear or {}) do
        if slot~=4 and slot~=19 and type(item)=="string" and item:match("^item:%d+") then count=count+1 end
    end
    return count
end
local function guildMember(name)
    for _, member in ipairs(GD.roster or {}) do if key(member.name) == key(name) then return member.name end end
end
local function unitMatches(unit, name)
    if not UnitExists or not UnitExists(unit) then return false end
    if UnitIsPlayer and not UnitIsPlayer(unit) then return false end
    local full = GetUnitName and GetUnitName(unit, false) or UnitName and UnitName(unit)
    if key(full) == key(name) then return true end
    -- Forever may expose just a first name. Never guess among shared first names.
    local match, count = nil, 0
    for _, member in ipairs(GD.roster or {}) do
        if key(member.name:match("^(%S+)")) == key(full) then match, count = member.name, count + 1 end
    end
    return count == 1 and key(match) == key(name)
end
local function findUnit(name)
    local tokens = { "target", "mouseover", "focus" }
    for i = 1, 4 do tokens[#tokens + 1] = "party" .. i end
    for i = 1, 40 do tokens[#tokens + 1] = "raid" .. i end
    for _, unit in ipairs(tokens) do if unitMatches(unit, name) then return unit end end
end
function GD:GetMemberGear(name)
    local shared = self:GetCharacterSheet(name)
    local inspected
    for author, record in pairs(self.bucket and self.bucket.inspectedGear or {}) do
        if key(author) == key(name) then inspected = record; break end
    end
    if inspected and (not shared or gearCount(shared)==0 or inspected.ts > shared.ts) then return inspected, "inspect" end
    return shared, shared and "shared" or nil
end
local function finish(message)
    local request = pending
    pending = nil
    nextAllowed = math.max(nextAllowed, GetTime() + 2.5)
    if request and request.bucket == GD.bucket then status(request.name, message) end
end
function GD:RequestGearInspect(name, automatic)
    if not self.bucket or not guildMember(name) then return false, "Select a guild member first." end
    if key(name) == key(self:PresenceName()) then return self:PublishCharacterSheet(true) end
    local now = GetTime()
    if automatic then
        local gear = self:GetMemberGear(name)
        if gear and gearCount(gear)>0 and time() - gear.ts < 120 then return false end
        if attempted[key(name)] and now - attempted[key(name)] < 10 then return false end
    end
    if pending then
        if not automatic and key(pending.name) ~= key(name) then status(name, "Another inspection is in progress.") end
        return key(pending.name) == key(name), "Another inspection is in progress."
    end
    if now < nextAllowed then
        if not automatic then status(name, "Please wait a moment before inspecting again.") end
        return false, "Please wait a moment before inspecting again."
    end
    attempted[key(name)] = now
    local function unavailable(message) status(name, message); return false, message end
    if type(NotifyInspect) ~= "function" or type(CanInspect) ~= "function" or type(UnitGUID) ~= "function" then
        return unavailable("Inspection is unavailable on this client.")
    end
    if InCombatLockdown and InCombatLockdown() then return unavailable("Inspect after combat ends.") end
    if InspectFrame and InspectFrame:IsShown() then return unavailable("Close the game's inspect window first.") end
    local unit = findUnit(name)
    if not unit then return unavailable("Target this guildmate nearby, or join their group, to inspect their gear.") end
    local ok, can = pcall(CanInspect, unit)
    if not ok or not can then return unavailable("Move closer to this guildmate. Inspection will retry automatically.") end
    local guid = UnitGUID(unit)
    if not guid then return unavailable("Waiting for this guildmate's unit information.") end
    pending = { name = guildMember(name), unit = unit, guid = guid, bucket = self.bucket, expires = now + 8 }
    nextAllowed = now + 2.5
    status(name, "Inspecting nearby equipment...")
    local sent, result = pcall(NotifyInspect, unit)
    if not sent or result == false then finish("The game could not start this inspection."); return false end
    return true
end
local watcher = CreateFrame("Frame")
local nextAutomatic = 0
for _, event in ipairs({ "INSPECT_READY", "PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT", "GROUP_ROSTER_UPDATE", "PLAYER_REGEN_ENABLED" }) do pcall(watcher.RegisterEvent, watcher, event) end
watcher:SetScript("OnUpdate", function()
    local now = GetTime()
    if pending and (pending.bucket ~= GD.bucket or now >= pending.expires) then finish("Inspection timed out. Retrying automatically while this gear view is open.") end
    if now < nextAutomatic then return end
    nextAutomatic = now + 2
    if not pending and GD.activeTab == "Roster" and GD.frame and GD.frame:IsShown()
        and GD.frame.memberSheetTab == "Gear" and GD.selectedRosterName
        and key(GD.selectedRosterName) ~= key(GD:PresenceName()) then
        if GD.RequestMemberSheet then GD:RequestMemberSheet(GD.selectedRosterName) end
        GD:RequestGearInspect(GD.selectedRosterName, true)
    end
end)
watcher:SetScript("OnEvent", function(_, event, guid)
    if event ~= "INSPECT_READY" then
        if GD.activeTab == "Roster" and GD.frame and GD.frame:IsShown() and GD.frame.memberSheetTab == "Gear" then
            if not pending and GD.selectedRosterName and findUnit(GD.selectedRosterName) then attempted[key(GD.selectedRosterName)] = nil end
            -- A changed nearby unit must reach the profile renderer, not just
            -- the roster's lightweight row-refresh path.
            GD.inspectRevision = GD.inspectRevision + 1
            GD:QueueUIRefresh()
        end
        return
    end
    local request = pending
    if not request or guid ~= request.guid then return end
    if request.bucket ~= GD.bucket or not guildMember(request.name) or not unitMatches(request.unit, request.name)
        or UnitGUID(request.unit) ~= request.guid then finish("The target changed. Waiting for the selected guildmate."); return end
    if not GetInventoryItemLink then finish("Equipment inspection is unavailable."); return end
    local gear, found, incomplete = {}, 0, false
    for slot = 1, 19 do
        local ok, link = pcall(GetInventoryItemLink, request.unit, slot)
        local item = ok and type(link) == "string" and link:match("(item:[%d:%-]+)")
        if not item and GetInventoryItemID then
            local got, id = pcall(GetInventoryItemID, request.unit, slot)
            if got and type(id) == "number" and id > 0 then item = "item:" .. id end
        end
        gear[slot] = item or "?"
        if slot ~= 4 and slot ~= 19 then
            if item then found = found + 1 else incomplete = true end
        end
    end
    if found == 0 then finish("No equipment returned. The previous snapshot was kept."); return end
    -- Local-only cache. Inspection never writes the member's shared CS record,
    -- key collection, attunement declaration, or addon-version evidence.
    GD.bucket.inspectedGear[request.name] = { gear = gear, ts = time(), by = request.name, partial = incomplete }
    finish(incomplete and "Inspection saved. Some slots were not returned." or "Nearby inspection saved.")
end)
