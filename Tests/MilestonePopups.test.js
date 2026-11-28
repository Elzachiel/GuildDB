const fs = require('fs'), path = require('path');
const dependency = name => require(process.env.GUILDDB_TEST_ROOT ? path.join(process.env.GUILDDB_TEST_ROOT, 'node_modules', name) : name);
const popupSource = fs.readFileSync(path.join(__dirname, '../Features/Popouts.lua'), 'utf8');
const runtime = fs.readFileSync(path.join(__dirname, '../Core/Runtime.lua'), 'utf8');
for (const source of [popupSource, runtime]) dependency('luaparse').parse(source, {luaVersion: '5.1'});
const transport = runtime.slice(runtime.indexOf('function GD:Encode'), runtime.indexOf('function GD:NewRecord'));
const {lua, lauxlib, lualib, to_luastring, to_jsstring} = dependency('fengari');
const L = lauxlib.luaL_newstate(); lualib.luaL_openlibs(L);
const program = `
unpack=table.unpack
local source = ${JSON.stringify(popupSource)}
local now, roster = 10000, {'Bot War-Realm','Other Player-Realm'}
time=function() return now end
GetNumGuildMembers=function() return #roster end
GetGuildRosterInfo=function(i) return roster[i] end
local function client(name)
 local g={bucket={},name=name,roster={},events={},handlers={},commands={},sent={},popups={},activity={},enabled=true}
 function g:RegisterEventHandler(event,fn) self.events[event]=fn end
 function g:RegisterRecordHandler(kind,fn) self.handlers[kind]=fn end
 function g:RegisterCommand(name,fn) self.commands[name]=fn end
 function g:PlayerName() return self.name end
 function g:GetSetting(setting) if setting=='popups' then return self.enabled end end
 function g:CanManage() return true end
 function g:RecordGuildActivity(...) self.activity[#self.activity+1]={...} end
 function g:SendRecord(...) self.sent[#self.sent+1]={...} end
 assert(load(source,'Popouts'))('GuildDB',g)
 function g:ShowPopout(...) if self.enabled then self.popups[#self.popups+1]={...} end end
 return g
end
local author,peer=client('Bot War'),client('Other Player')
author.events.PLAYER_LEVEL_UP('PLAYER_LEVEL_UP',40)
local packet=author.sent[#author.sent]
assert(packet[1]=='MP' and packet[6]==true and packet[5]=='L\\n40')
assert(#author.popups==1 and #author.activity==1)
peer.handlers.MP(packet[2],packet[3],packet[4],packet[5],'Bot-Realm')
assert(#peer.popups==1 and peer.popups[1][2]=='Level 40 reached!' and #peer.activity==1)
peer.handlers.MP(packet[2],packet[3],packet[4],packet[5],'Bot-Realm')
author.handlers.MP(packet[2],packet[3],packet[4],packet[5],'Bot-Realm')
assert(#peer.popups==1 and #author.popups==1)
-- Both full and unqualified short senders work without opening the roster UI.
peer.handlers.MP('full',now,'Bot War','L\\n50','Bot War-Realm')
peer.handlers.MP('short',now,'Bot War','L\\n60','Bot')
assert(#peer.popups==3)
-- Authentication rejects mismatched and ambiguous shortened senders.
peer.handlers.MP('spoof',now,'Bot War','L\\n40','Other-Realm')
roster={'Bot War-Realm','Bot Mage-Realm'}
peer.handlers.MP('ambiguous',now,'Bot War','L\\n40','Bot-Realm')
assert(#peer.popups==3)
-- Roster loading defers one live alert; stale and cross-guild pending data stay quiet.
roster={};local late=client('Other Player')
late.handlers.MP('waiting',now,'Bot War','L\\n40','Bot-Realm')
assert(#late.popups==0)
roster={'Bot War-Realm','Other Player-Realm'};late.events.GUILD_ROSTER_UPDATE()
assert(#late.popups==1)
roster={};late.handlers.MP('moved',now,'Bot War','L\\n40','Bot-Realm');late.bucket={}
roster={'Bot War-Realm'};late.events.GUILD_ROSTER_UPDATE();assert(#late.popups==1)
peer.handlers.MP('stale',now-121,'Bot War','L\\n40','Bot-Realm')
peer.handlers.MP('invalid',now,'Bot War','L\\n41','Bot-Realm');assert(#peer.popups==3)
peer.handlers.MP('profession',now,'Bot War','P\\nAlchemy\\n300','Bot-Realm')
assert(#peer.popups==4 and peer.popups[4][2]=='Alchemy 300!')
local activity=#peer.activity
peer.handlers.MP('test',now,'Bot War','TL\\n60','Bot-Realm');assert(#peer.popups==5 and #peer.activity==activity)
peer.enabled=false;peer.handlers.MP('disabled',now,'Bot War','L\\n20','Bot-Realm');assert(#peer.popups==5)
peer.enabled=true;peer.handlers.PT('popup-test',now,'Bot War','Bot War','Bot-Realm');assert(#peer.popups==6)
-- Milestones bypass background queues while keeping long-record FIFO fragments.
local queue={liveQueue={},sendQueue={},historyQueue={}}
assert(load('local _,GD=...; '..${JSON.stringify(transport)},'Transport'))('GuildDB',queue)
queue:Enqueue('AN|background',true)
queue:SendRecord('MP','level40',now,'Bot War','L\\n40',true)
assert(#queue.liveQueue==1 and queue.liveQueue[1]:find('MP|',1,true)==1)
assert(queue:GetAddonSendQueue()==queue.liveQueue and #queue.historyQueue>0)
queue:SendRecord('PT','test',now,'Bot War','Bot War',true)
assert(#queue.liveQueue==2 and queue.liveQueue[2]:find('PT|',1,true)==1)
print('Passed guild milestone popups: two-client level 40, short realm names, live roster auth, deduplication, deferral/isolation, professions, preferences and priority transport')
`;
const status = lauxlib.luaL_dostring(L, to_luastring(program));
if (status !== lua.LUA_OK) throw new Error(to_jsstring(lua.lua_tostring(L, -1)));
console.log('Popup and runtime Lua 5.1 syntax passed');
