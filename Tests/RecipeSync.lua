local clock, timers = 10000000, {}
function time() return clock end
function GetTime() return clock end
function CreateFrame() return {RegisterEvent=function() end,SetScript=function() end} end
C_Timer={After=function(delay,fn) timers[#timers+1]={at=clock+delay,fn=fn} end,NewTicker=function() end}
local function advance(seconds)
    clock=clock+seconds
    local previous=timers; timers={}
    for _,timer in ipairs(previous) do
        if timer.at<=clock then timer.fn() else timers[#timers+1]=timer end
    end
end
local GD={bucket={},ForeverRecipes={[100]={171,10},[101]={171,11}},handlers={},sent={}}
function GD:RegisterBucket(k) self.bucket[k]={} end
function GD:RegisterRecordHandler(k,fn) self.handlers[k]=fn end
GD.recordHandlers=GD.handlers
function GD:RegisterHistoryProvider(fn) self.history=fn end
function GD:RegisterEventHandler() end
function GD:PresenceName() return "Alice" end
function GD:QueueUIRefresh() end
function GD:SendRecord(...) self.sent[#self.sent+1]={...} end
assert(loadfile("Features/Recipes.lua"))("GuildDB",GD)
assert(loadfile("Features/RecipeSync.lua"))("GuildDB",GD)
local summary,ask,list=GD.handlers.RS,GD.handlers.RQ,GD.handlers.RC
local function lastKind() return GD.sent[#GD.sent] and GD.sent[#GD.sent][1] end
local fingerprint=GD:RecipeHash("100")..":1"
assert(GD:RecipeHash("")=="1")
assert(not summary("Bob:171",clock,"Mallory",fingerprint))
assert(summary("Bob:171",clock,"Bob",fingerprint))
assert(lastKind()=="RQ","Missing hash requests a list")
local count=#GD.sent
summary("Bob:171",clock,"Bob",fingerprint)
assert(#GD.sent==count,"Repeated summaries must not multiply requests")
assert(not list("Bob:171",clock,"Bob","101"),"Reject reply with wrong hash")
assert(list("Bob:171",clock,"Bob","100"))
advance(31)
assert(#GD.sent==count,"A satisfied request must not retry")
summary("Bob:171",clock,"Bob",fingerprint)
assert(#GD.sent==count,"Matching hashes do not transfer lists")
assert(GD.bucket.recipes.bob[171].ts==clock,"Matching summaries refresh timestamps")
GD.history()
assert(lastKind()=="RS","History sends summaries instead of recipe lists")
advance(11)
assert(ask("Bob:171",clock,"Alice",fingerprint))
assert(not ask("Bob:171",clock,"Carol",fingerprint),"Aggregate requests")
local before=#GD.sent
advance(4)
assert(#GD.sent==before+1 and lastKind()=="RC","One full list answers the batch")
assert(not ask("Bob:171",clock,"Alice",fingerprint),"Bound repeated responses")
assert(summary("Bob:171",clock,"Bob","1:0"))
assert(#GD.bucket.recipes.bob[171].ids==0,"Empty summaries clear removed recipes")
summary("Carol:171",clock,"Carol",fingerprint)
local start=#GD.sent
advance(31);advance(31);advance(31);advance(31)
assert(#GD.sent==start+2,"Bound retries to three attempts")
summary("Dave:171",clock,"Dave",fingerprint)
local sent=#GD.sent
GD.bucket={recipes={}}
advance(31)
assert(#GD.sent==sent,"Guild switches cancel delayed work")
print("Recipe sync passed: hash comparison, missing-list requests, integrity, timestamp refresh, summary-only history, response aggregation, empty clearing, bounded retries and guild isolation.")
