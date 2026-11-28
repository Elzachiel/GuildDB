-- A GM-authenticated reset starts a new ledger generation. Old clients' records
-- have no generation and cannot restore a ledger that has already been reset.
local _, GD = ...
GD:RegisterBucket("dkpReset", function() return {} end)
local pending, pendingBytes, pendingResets = {}, 0, {}
local function epoch(bucket) return bucket and bucket.dkpReset and bucket.dkpReset.id end
local function identity(name) return GD:GetDKPGuildMember(name) end
local function newer(id, ts, previous)
    return not previous or not previous.id or ts > previous.ts or ts == previous.ts and id > previous.id
end
function GD:CanResetDKP()
    if not self.bucket or not self.guildName or self:IsDKPSoloTesting() then return false end
    local name, rank = identity(self:PlayerName())
    if not GetGuildInfo then return false end
    local guild, _, playerRank = GetGuildInfo("player")
    return name ~= nil and rank == 0 and guild == self.guildName and playerRank == 0 and self:CanManage()
end
function GD:EncodeDKPContent(content)
    local id = epoch(self:GetDKPBucket())
    return id and ("GDBDKP:" .. id .. "\n" .. (content or "")) or content
end
function GD:SendDKPResetMarker(force)
    local reset = self.bucket and self.bucket.dkpReset
    if not reset or not reset.id or not self:CanResetDKP() then return end
    local now = self:GetDKPTime()
    if not force and self.dkpResetSent == reset.id and now - (self.dkpResetSentAt or 0) < 10 then return end
    self.dkpResetSent, self.dkpResetSentAt = reset.id, now
    -- Ensure the marker precedes live data even during a background history sync.
    local syncing = self.historySyncing; self.historySyncing = false
    self:SendRecord("DKRESET", reset.id, reset.ts, identity(self:PlayerName()), "", true)
    self.historySyncing = syncing
end
function GD:RouteDKPRecord(kind, callback, limit, id, ts, author, content, sender)
    if type(content) ~= "string" then return end
    local recordEpoch, body = content:match("^GDBDKP:(%d+:%d+)\n(.*)$")
    local current = epoch(self:GetDKPBucket())
    if recordEpoch ~= current then
        -- Out-of-order records may arrive ahead of their GM reset marker.
        -- Buffer only authenticated officers, with strict memory bounds.
        local stamp = recordEpoch and tonumber(recordEpoch:match("^(%d+):"))
        local reset = self:GetDKPBucket() and self:GetDKPBucket().dkpReset
        local _, rank = identity(sender)
        if stamp and (not current or newer(recordEpoch, stamp, reset)) and rank and rank <= 1
            and #pending < 200 and pendingBytes + #content <= 500000 then
            pending[#pending + 1] = { bucket = self.bucket, kind = kind, callback = callback, limit = limit,
                id = id, ts = ts, author = author, content = content, sender = sender }
            pendingBytes = pendingBytes + #content
        end
        return
    end
    body = recordEpoch and body or content
    if #body > limit then return end
    return callback(id, ts, author, body, sender)
end
local function applyReset(id, ts, by)
    local old, fresh = GD.bucket, {}
    -- Replace the bucket so pending records and already-open confirmation forms
    -- captured before the reset cannot write into the new ledger.
    for key, value in pairs(old) do if not key:match("^dkp") then fresh[key] = value end end
    fresh.dkpConfig, fresh.dkpStartingBids = old.dkpConfig or {}, old.dkpStartingBids or {}
    fresh.dkpReset = { id = id, ts = ts, by = by }
    for _, key in ipairs({"dkpBalances", "dkpAwards", "dkpSystems", "dkpAccounts", "dkpAuctionQueues", "dkpAuctionPopups"}) do fresh[key] = {} end
    if GDB and GDB.guilds then
        for key, value in pairs(GDB.guilds) do if value == old then GDB.guilds[key] = fresh end end
    end
    GD.bucket, GD.dkpSolo = fresh, nil
    GD.dkpLive, GD.dkpPendingBid, GD.dkpSyncCheck = nil, nil, nil
    GD.dkpLastBidRequest, GD.dkpBidStatus = nil, nil
    GD.dkpMasterLootBucket, GD.dkpMasterLootBindings, GD.dkpMasterLootReceipts, GD.dkpMasterLootSession = nil, nil, nil, nil
    for _, key in ipairs({"dkpQueueWindow", "dkpRaidSummaryWindow", "dkpSyncWindow", "dkpAuctionResultWindow", "dkpReadinessWindow", "dkpRaidExportWindow", "dkpAuctionLauncher"}) do
        local window = GD[key]; if window then window:Hide() end
    end
    local queued = pending; pending, pendingBytes = {}, 0
    for _, record in ipairs(queued) do
        if record.bucket == old and record.content:match("^GDBDKP:([^\n]+)\n") == id then
            GD:RouteDKPRecord(record.kind, record.callback, record.limit, record.id, record.ts, record.author, record.content, record.sender)
        end
    end
    if GD.RefreshUI then GD:RefreshUI() end
    if GD.RefreshDKPAuctionPopup then GD:RefreshDKPAuctionPopup() end
end
local function receiveReset(id, ts, author, content, sender)
    if not GD.bucket or type(id) ~= "string" or #id > 80 or content ~= "" or type(ts) ~= "number"
        or ts ~= math.floor(ts) or ts <= 0 or ts > GD:GetDKPTime() + 120
        or tonumber(id:match("^(%d+):%d+$")) ~= ts then return end
    local name, rank = identity(sender)
    local original, authorRank = identity(author)
    if rank == nil or authorRank == nil then
        if #pendingResets < 20 then pendingResets[#pendingResets + 1] = {id, ts, author, content, sender, bucket = GD.bucket} end
        return
    end
    -- Only a message actually sent by the current GM may erase saved records.
    -- An officer cannot forge a reset by putting the GM's name in the payload.
    if rank ~= 0 or authorRank ~= 0 or name ~= original then return end
    if not newer(id, ts, GD.bucket.dkpReset) then return end
    applyReset(id, ts, name)
    print("GuildDB: The GM reset guild DKP. Previous balances, raids, auctions and loot history were cleared.")
end
GD:RegisterRecordHandler("DKRESET", receiveReset, 1)
GD:RegisterEventHandler("GUILD_ROSTER_UPDATE", function()
    local queued = pendingResets; pendingResets = {}
    for _, record in ipairs(queued) do if record.bucket == GD.bucket then receiveReset(unpack(record)) end end
end)
GD:RegisterHistoryProvider(function() GD:SendDKPResetMarker(true) end, false)
function GD:ResetAllDKP()
    if not self:CanResetDKP() then return false, "Only the guild master can reset guild DKP. Exit Solo Test first." end
    local ts = math.max(self:GetDKPTime(), (self.bucket.dkpReset and self.bucket.dkpReset.ts or 0) + 1)
    local id = ts .. ":" .. math.random(100000, 999999)
    applyReset(id, ts, identity(self:PlayerName()))
    self:SendDKPResetMarker(true)
    return true, "All guild DKP points and logs reset. Updated members sync when they connect with the GM online."
end
