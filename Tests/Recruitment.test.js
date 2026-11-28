const fs = require('fs'), path = require('path');
const dependency = name => require(process.env.GUILDDB_TEST_ROOT ? path.join(process.env.GUILDDB_TEST_ROOT, 'node_modules', name) : name);
const source = fs.readFileSync(path.join(__dirname, '../Features/Recruitment.lua'), 'utf8');
dependency('luaparse').parse(source, {luaVersion: '5.1'});
const {lua, lauxlib, lualib, to_luastring, to_jsstring} = dependency('fengari');
const L = lauxlib.luaL_newstate(); lualib.luaL_openlibs(L);
const program = `
local source = ${JSON.stringify(source)}
local now, results = 10000, {}
time=function() return now end
date=function() return '2026-11-27' end
GetNumWhoResults=function() return #results end
GetWhoInfo=function(i) local r=results[i];return r.name,r.guild,r.level,'Human','Warrior','Zone' end
SendWho=function() end
CanGuildInvite=function() return true end
SendChatMessage=function() end
local function client(saved)
 local g={bucket=saved or {},guildKey='Guild',guildName='Guild',roster={},handlers={},rank=1}
 function g:CanManage() return self.rank<=1 end
 function g:PlayerName() return 'Recruiter' end
 function g:RegisterTab() end
 function g:RegisterCommand() end
 function g:RegisterEventHandler(event,fn) self.handlers[event]=fn end
 assert(load(source,'Recruitment'))('GuildDB',g)
 return g
end
local g=client()
assert(g:AddRecruitCandidate('Saved Offline','Warrior',55))
g:ShowRecruitSavedCandidates()
assert(#g:GetRecruitCandidates('New','', '50-60')==0)
assert(#g:GetRecruitCandidates('All','', '50-60')==1)
results={{name='Fresh Player',guild='',level=55},{name='Guilded Player',guild='Other Guild',level=55},{name='Low Player',guild='',level=10}}
assert(g:SearchRecruits('50-60'));g.handlers.WHO_LIST_UPDATE()
local rows=g:GetRecruitCandidates('New','', '50-60')
assert(#rows==1 and rows[1].record.name=='Fresh Player')
assert(not g:GetRecruitContactBlock('Fresh Player','whisper'))
assert(#g:GetRecruitCandidates('New','', '40-49')==0)
-- A fresh empty response replaces the previous result set, without deleting contacts.
now=now+11;results={};assert(g:SearchRecruits('50-60'));g.handlers.WHO_LIST_UPDATE()
assert(#g:GetRecruitCandidates('New','', '50-60')==0)
g:ShowRecruitSavedCandidates();assert(#g:GetRecruitCandidates('All','', '50-60')==2)
now=now+11;results={{name='Fresh Player',guild='',level=55}}
assert(g:SearchRecruits('50-60'));g.handlers.WHO_LIST_UPDATE()
now=now+121
assert(#g:GetRecruitCandidates('New','', '50-60')==0)
assert(g:GetRecruitContactBlock('Fresh Player','whisper'):find('Availability',1,true))
assert(not g:ContactRecruit('Fresh Player','whisper'))
-- Rechecking permits contact again; contacted history remains available when stale.
assert(g:SearchRecruits('50-60'));g.handlers.WHO_LIST_UPDATE()
assert(g:ContactRecruit('Fresh Player','whisper'))
assert(#g:GetRecruitCandidates('New','', '50-60')==0)
now=now+121;g:ShowRecruitSavedCandidates()
assert(#g:GetRecruitCandidates('Contacted','', '50-60')==1)
assert(g:GetRecruitContactBlock('Fresh Player','invite'):find('Availability',1,true))
-- Reload keeps contact history but discards online sightings.
local reloaded=client(g.bucket)
reloaded:ShowRecruitSavedCandidates()
assert(#reloaded:GetRecruitCandidates('New','', '50-60')==0)
assert(#reloaded:GetRecruitCandidates('Contacted','', '50-60')==1)
assert(reloaded:GetRecruitContactBlock('Fresh Player','invite'):find('Availability',1,true))
-- A returning contact who joined a guild is hidden, and unavailable roles cannot recruit.
results={{name='Fresh Player',guild='Other Guild',level=55}}
assert(reloaded:SearchRecruits('50-60'));reloaded.handlers.WHO_LIST_UPDATE()
assert(#reloaded:GetRecruitCandidates('Contacted','', '50-60')==0)
reloaded.rank=2;assert(#reloaded:GetRecruitCandidates('All','', '50-60')==0)
print('Passed recruitment presence regression: fresh Who-only New list, empty replacement, level filters, stale/reloaded sightings, retained contact history, contact recheck and guild exclusion')
`;
const status = lauxlib.luaL_dostring(L, to_luastring(program));
if (status !== lua.LUA_OK) throw new Error(to_jsstring(lua.lua_tostring(L, -1)));
console.log('Recruitment Lua 5.1 syntax passed');
