-- Bounded, length-prefixed backup format. Imports are data, never executable Lua.
local _, GD = ...
local LIMIT=2000000
local function encode(value, depth, seen, budget)
    budget.n=budget.n+1
    if depth>24 or budget.n>100000 then error("Backup exceeds the nesting or record limit.") end
    local kind=type(value)
    if kind=="string" then return "s"..#value..":"..value end
    if kind=="number" then
        if value~=value or value==math.huge or value==-math.huge then error("Invalid number.") end
        local text=tostring(value); return "n"..#text..":"..text
    end
    if kind=="boolean" then return value and "t" or "f" end
    if kind~="table" or seen[value] then error("Unsupported or cyclic saved data.") end
    seen[value]=true
    local parts,count={},0
    for k,v in pairs(value) do
        if type(k)~="string" and type(k)~="number" then error("Unsupported table key.") end
        count=count+1
        parts[#parts+1]=encode(k,depth+1,seen,budget)
        parts[#parts+1]=encode(v,depth+1,seen,budget)
    end
    seen[value]=nil
    local result="a"..count..":"..table.concat(parts)
    if #result>LIMIT then error("Backup exceeds 2 MB.") end
    return result
end
local function decode(text)
    local pos,nodes=1,0
    local function read(depth)
        nodes=nodes+1
        if depth>24 or nodes>100000 then error("Backup exceeds safety limits.") end
        local tag=text:sub(pos,pos); pos=pos+1
        if tag=="t" then return true elseif tag=="f" then return false end
        if tag~="a" and tag~="s" and tag~="n" then error("Invalid backup field.") end
        local start,finish,size=text:find("^(%d+):",pos)
        if not start then error("Invalid backup length.") end
        size=tonumber(size); pos=finish+1
        if not size or size>LIMIT then error("Backup field is too large.") end
        if tag=="a" then
            if size>50000 then error("Too many table entries.") end
            local out={}
            for _=1,size do
                local k=read(depth+1)
                if type(k)~="string" and type(k)~="number" then error("Invalid table key.") end
                if out[k]~=nil then error("Duplicate table key.") end
                out[k]=read(depth+1)
            end
            return out
        end
        if pos+size-1>#text then error("Truncated backup.") end
        local value=text:sub(pos,pos+size-1); pos=pos+size
        if tag=="n" then
            value=tonumber(value)
            if not value or value~=value or math.abs(value)==math.huge then error("Invalid number.") end
        end
        return value
    end
    local result=read(0)
    if pos~=#text+1 then error("Unexpected trailing backup data.") end
    return result
end
function GD:ExportGuildBackup()
    if not self.bucket or not self.guildKey then return false,"Join a guild first." end
    local ok,value=pcall(encode,{format=1,guild=self.guildKey,version=self.version,at=time(),data=self.bucket},0,{}, {n=0})
    if not ok then return false,tostring(value) end
    if #value+13>LIMIT then return false,"Backup exceeds 2 MB." end
    return true,"GDB-BACKUP-1:"..value
end
function GD:PreviewGuildBackup(text)
    if type(text)~="string" or #text>LIMIT or text:sub(1,13)~="GDB-BACKUP-1:" then return nil,"Not a GuildDB backup, or larger than 2 MB." end
    local ok,value=pcall(decode,text:sub(14))
    if not ok then return nil,tostring(value) end
    if type(value)~="table" or value.format~=1 or value.guild~=self.guildKey or type(value.data)~="table" or type(value.at)~="number" then return nil,"Backup is malformed or belongs to another guild." end
    local counts={}
    for name,default in pairs(self.bucketDefaults) do
        if value.data[name]~=nil and type(value.data[name])~="table" then return nil,"Invalid saved bucket: "..name end
        if value.data[name]==nil then value.data[name]=default() end
        local count=0
        for _ in pairs(value.data[name]) do count=count+1 end
        counts[#counts+1]=name..": "..count.." entries"
    end
    table.sort(counts)
    value.preview="Guild: "..value.guild.."\nSaved: "..date("%Y-%m-%d %H:%M",value.at).."\nVersion: "..tostring(value.version).."\n\n"..table.concat(counts,"\n")
    return value
end
function GD:RestoreGuildBackup(text, expectedBucket)
    if not self.CanManageGuildInvite or not self:CanManageGuildInvite() then return false,"Only the guild master can restore a full guild backup." end
    if self.bucket~=expectedBucket then return false,"Your guild data changed; preview the backup again." end
    local preview,reason=self:PreviewGuildBackup(text)
    if not preview then return false,reason end
    local ok,previous=self:ExportGuildBackup()
    if not ok then return false,previous end
    GDB.guildBackupPrevious=previous
    GDB.guilds[self.guildKey]=preview.data
    self.bucket=preview.data
    if ReloadUI then ReloadUI() end
    return true,"Local guild snapshot restored. Normal guild sync will reconcile newer records after reload."
end
function GD:ShowGuildBackupExport(previous)
    local ok,text
    if previous then text=GDB and GDB.guildBackupPrevious; ok=type(text)=="string"
    else ok,text=self:ExportGuildBackup() end
    if not ok then print("GuildDB: "..tostring(text or "No pre-restore recovery copy is saved.")); return end
    self.ShowInputForm(previous and "Recovery copy" or "Export guild backup",{{label="Copy and save outside the game (Ctrl+A, Ctrl+C)",value=text,multiline=true,readOnly=true,max=LIMIT}},function() return true end,"Close")
end
function GD:ShowGuildBackupRestore()
    local bucket=self.bucket
    self.ShowInputForm("Preview guild backup",{{label="Paste a GuildDB backup; no changes until confirmation",value="",multiline=true,max=LIMIT}},function(values)
        local text=values[1]
        local preview,reason=self:PreviewGuildBackup(text)
        if not preview then return false,reason end
        local function confirm()
            self:ConfirmAction("Restore guild backup",preview.preview.."\n\nReplace this computer's guild snapshot and reload? A recovery copy will be kept. This is not a guild-wide rollback.",function()
                return self:RestoreGuildBackup(text,bucket)
            end,"Restore and reload","RESTORE")
        end
        if C_Timer and C_Timer.After then C_Timer.After(0,confirm) else confirm() end
        return true
    end,"Preview restore")
end
function GD:GetSyncDetails()
    local status=self.syncStatus or {}
    local queued=#(self.sendQueue or {})+#(self.historyQueue or {})+#(self.presenceQueue or {})+#(self.liveQueue or {})
    local peers=0
    local elapsed=GetTime and GetTime() or 0
    for _,entry in pairs(self.addonPresence or {}) do if (entry.seen or 0)>=elapsed-150 then peers=peers+1 end end
    local completed=(self.lastSuccessfulSyncGuild==self.guildKey and self.lastSuccessfulSyncAt) or status.completedAt
    return (self.guildName or "Not in a guild").."\nConnection: "..tostring(self.prefixRegistration or "Starting").."\nSync: "..tostring(status.state or "waiting").."\nConnected guild clients: "..peers.."\nPending packets: "..queued.."\nLast successful sync: "..(completed and date("%b %d, %H:%M",completed) or "Not completed this session").."\nRecipe lists transfer only when hashes differ."
end
