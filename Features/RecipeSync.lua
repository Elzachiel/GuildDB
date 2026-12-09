-- Recipe summaries and demand-driven lists over the existing throttled transport.
local _, GD = ...
local state
local function session()
    if not state or state.bucket ~= GD.bucket then
        state = {bucket=GD.bucket, requests={}, replies={}, sent={}, summary={}}
    end
    return state
end
local function now() return GetTime and GetTime() or time() end
local function later(delay, fn)
    if C_Timer and C_Timer.After then C_Timer.After(delay, fn) else fn() end
end
local function identity(id)
    local owner, line = tostring(id):match("^(.*):(%d+)$")
    line=tonumber(line)
    if owner and #owner>0 and #owner<=85 and GD.RecipeProfessions[line] then return owner,line end
end
local function recordFor(id)
    local owner,line=identity(id)
    return owner and GD.bucket and GD.bucket.recipes[owner:lower()] and GD.bucket.recipes[owner:lower()][line]
end
function GD:RecipeHash(payload)
    -- Adler-32 uses only exactly representable integer arithmetic in Lua 5.1.
    local a,b=1,0
    for i=1,#payload do a=(a+payload:byte(i))%65521; b=(b+a)%65521 end
    return string.format("%.0f", b*65536+a)
end
local function signature(record)
    return GD:RecipeHash(record.payload)..":"..#record.ids
end
function GD:SendRecipeSummary(line, record)
    if not self.bucket then return end
    local s=session()
    local id=record.by..":"..line
    local fingerprint=signature(record)
    local previous=s.summary[id]
    if previous and previous.hash==fingerprint and previous.ts==record.ts and now()-previous.at<10 then return end
    s.summary[id]={hash=fingerprint,ts=record.ts,at=now()}
    self:SendRecord("RS",id,record.ts,record.by,fingerprint)
end
local function validSummary(id,stamp,author,payload)
    local owner=identity(id)
    local hash,count=payload:match("^(%d+):(%d+)$")
    hash,count=tonumber(hash),tonumber(count)
    return owner and owner:lower()==author:lower() and hash and hash<=4294967295
        and count and count<=1000 and stamp<=time()+60 and stamp>=time()-30*86400
end
local request
request=function(id, pending, s)
    if session()~=s or s.requests[id]~=pending then return end
    if pending.attempts>=3 then s.requests[id]=nil; return end
    pending.attempts=pending.attempts+1
    GD:SendRecord("RQ",id,time(),GD:PresenceName(),pending.fingerprint)
    -- An unanswered request gets bounded retries, never a new full-list broadcast.
    if C_Timer and C_Timer.After then later(30,function() request(id,pending,s) end) end
end
GD:RegisterRecordHandler("RS",function(id,stamp,author,payload)
    if not GD.bucket or not validSummary(id,stamp,author,payload) then return false end
    local s=session()
    local current=recordFor(id)
    if current and current.ts>stamp then return false end
    if current and signature(current)==payload then
        current.ts=math.max(current.ts,stamp)
        s.requests[id]=nil
        return true
    end
    -- Empty lists are completely described by their summary, including removals.
    if payload==GD:RecipeHash("")..":0" then
        return GD.recordHandlers.RC(id,stamp,author,"")
    end
    local previous=s.requests[id]
    if previous and previous.ts>=stamp then return false end
    local pending={ts=stamp,fingerprint=payload,attempts=0}
    s.requests[id]=pending
    request(id,pending,s)
    return true
end,32)
GD:RegisterRecordHandler("RQ",function(id,stamp,author,payload,sender)
    if not GD.bucket or not identity(id) or math.abs(time()-stamp)>120 then return false end
    -- Requests cannot write any data. Answer only a version we actually hold.
    local s=session()
    local record=recordFor(id)
    if not record or record.ts<time()-30*86400 or signature(record)~=payload then return false end
    local token=id.."/"..payload
    if s.replies[token] or (s.sent[token] and now()-s.sent[token]<10) then return false end
    s.replies[token]=true
    later(1+math.random()*2,function()
        if session()~=s or not s.replies[token] then return end
        s.replies[token]=nil
        local latest=recordFor(id)
        if not latest or signature(latest)~=payload then return end
        s.sent[token]=now()
        GD:SendRecord("RC",id,latest.ts,latest.by,latest.payload)
    end)
    return true
end,32)
function GD:ValidateRecipeReply(id,stamp,payload,count)
    local pending=session().requests[id]
    return not pending or stamp~=pending.ts or self:RecipeHash(payload)..":"..count==pending.fingerprint
end
function GD:RecipeListAccepted(id,stamp,payload)
    local s=session()
    local pending=s.requests[id]
    if pending and stamp>=pending.ts then s.requests[id]=nil end
    -- Someone else's answer satisfies this guild-wide request too.
    local record=recordFor(id)
    if record then
        local token=id.."/"..signature(record)
        if s.replies[token] then
            s.replies[token]=nil
            s.sent[token]=now()
        end
    end
end
local function publish()
    if not GD.bucket then return end
    local own=GD.bucket.recipes[GD:PresenceName():lower()] or {}
    for line,record in pairs(own) do GD:SendRecipeSummary(line,record) end
end
GD:RegisterEventHandler("GUILDDB_GUILD_READY",function()
    local s=session()
    later(5,function() if session()==s then publish() end end)
end)
-- Summary-only heartbeat repairs dropped announcements for late joiners.
if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(600,publish) end
