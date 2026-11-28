// Run with the same fengari/luaparse dependencies as DKP.test.js.
const fs = require('fs'), path = require('path');
const dependency = name => require(process.env.GUILDDB_TEST_ROOT ? path.join(process.env.GUILDDB_TEST_ROOT, 'node_modules', name) : name);
const source = fs.readFileSync(path.join(__dirname, '../Features/Announcements.lua'), 'utf8');
dependency('luaparse').parse(source, { luaVersion: '5.1' });
const { lua, lauxlib, lualib, to_luastring, to_jsstring } = dependency('fengari');
const L = lauxlib.luaL_newstate();
lualib.luaL_openlibs(L);
const program = `
local source = ${JSON.stringify(source)}
local now, ready = 10000, true
time = function() return now end
GetNumGuildMembers = function() return ready and 2 or 0 end
GetGuildRosterInfo = function(i) if i == 1 then return 'Officer One-Realm', '', 1 else return 'Member One-Realm', '', 2 end end
UnitName = function() return 'Officer One' end
local function bucket() return {announcements={}, announcementDeletes={}, announcementPopupSeen={}} end
local function client(saved)
    local g = {bucket=saved or bucket(), handlers={}, events={}, history={}, sent={}, popups={}}
    function g:RegisterBucket(name, factory) self.bucket[name] = self.bucket[name] or factory() end
    function g:RegisterRecordHandler(kind, callback) self.handlers[kind] = callback end
    function g:RegisterEventHandler(event, callback) self.events[event] = callback end
    function g:RegisterHistoryProvider(callback) self.history[#self.history+1] = callback end
    function g:RegisterCommand() end
    function g:RegisterTab() end
    function g:CanManage() return true end
    function g:PlayerName() return 'Officer One' end
    function g:RefreshUI() end
    function g:ShowPopout(...) self.popups[#self.popups+1] = {...} end
    function g:SendRecord(...) self.sent[#self.sent+1] = {...} end
    function g:NewRecord(data) data.id='post:'..now; data.ts=now; data.by=self:PlayerName(); return data end
    function g:StoreRecord(name, record) table.insert(self.bucket[name], record) end
    assert(load(source, 'Announcements'))('GuildDB', g)
    return g
end
local g = client()
g.handlers.AN('live', now, 'Officer One', 'Title\\nMessage', 'Officer One-Realm')
assert(#g.popups == 1 and #g.bucket.announcements == 1 and g.bucket.announcementPopupSeen.live)
g.handlers.AN('live', now, 'Officer One', 'Title\\nMessage', 'Officer One-Realm')
assert(#g.popups == 1)
-- A reload loses session variables, but saved posts and popup receipts survive.
g = client(g.bucket)
g.handlers.AN('live', now, 'Officer One', 'Title\\nMessage', 'Officer One-Realm')
g.handlers.AN('live', now+1, 'Officer One', 'Edited\\nMessage', 'Officer One-Realm')
assert(#g.popups == 0 and g.bucket.announcements[1].title == 'Edited')
g.handlers.AN('old-author-history', now-600, 'Officer One', 'Old\\nMessage', 'Officer One-Realm')
g.handlers.AN('relay', now, 'Officer One', 'Relayed\\nMessage', 'Member One-Realm')
g.handlers.AE('silent-history', now, 'Officer One', 'Silent\\nMessage', 'Officer One-Realm')
g.handlers.AN('silent-history', now, 'Officer One', 'Silent\\nMessage', 'Officer One-Realm')
assert(#g.popups == 0 and #g.bucket.announcements == 4)
-- Already-loaded posts from installations without saved receipts stay quiet.
local legacy = bucket()
legacy.announcements = {{id='legacy', ts=now, by='Officer One', title='Legacy', text='Message'}}
local old = client(legacy)
old.handlers.AN('legacy', now, 'Officer One', 'Legacy\\nMessage', 'Officer One-Realm')
assert(#old.popups == 0)
-- Seen receipts also protect against a pruned local post being replayed.
g.bucket.announcements = {}
g.handlers.AN('live', now, 'Officer One', 'Title\\nMessage', 'Officer One-Realm')
assert(#g.popups == 0)
g.bucket.announcementDeletes.deleted = {ts=now+1, by='Officer One'}
g.handlers.AN('deleted', now, 'Officer One', 'Deleted\\nMessage', 'Officer One-Realm')
g.handlers.AN('member-post', now, 'Member One', 'No\\nPermission', 'Member One-Realm')
assert(#g.popups == 0 and #g.bucket.announcements == 1)
-- Deferred roster checks store and alert once, without crossing guilds.
ready=false
local pending=client()
pending.handlers.AN('pending', now, 'Officer One', 'Waiting\\nMessage', 'Officer One-Realm')
pending.handlers.AN('pending', now, 'Officer One', 'Waiting\\nMessage', 'Officer One-Realm')
ready=true; pending.events.GUILD_ROSTER_UPDATE()
assert(#pending.popups == 1 and #pending.bucket.announcements == 1)
ready=false
pending.handlers.AN('wrong-guild', now, 'Officer One', 'Waiting\\nMessage', 'Officer One-Realm')
pending.bucket=bucket(); ready=true; pending.events.GUILD_ROSTER_UPDATE()
assert(#pending.popups == 1 and #pending.bucket.announcements == 0)
ready=false
pending.handlers.AN('too-late', now, 'Officer One', 'Waiting\\nMessage', 'Officer One-Realm')
now=now+120; ready=true; pending.events.GUILD_ROSTER_UPDATE()
assert(#pending.popups == 1 and #pending.bucket.announcements == 1)
-- New local posts alert once. History and name migrations only send silent AE.
assert(g:PostAnnouncement('New', 'Message')); assert(#g.popups == 1 and g.sent[#g.sent][1] == 'AN')
g.sent={}; g.history[1]()
for _, packet in ipairs(g.sent) do assert(packet[1] == 'AE' or packet[1] == 'AD') end
UnitName=function() return 'Officer' end
g.bucket.announcements[1].by='Officer'
g.sent={}; g.events.PLAYER_LOGIN()
assert(#g.sent == 1 and g.sent[1][1] == 'AE' and g.bucket.announcements[1].by == 'Officer One')
print('Passed announcement popup regression: live once, reload, legacy history, author sync, silent edits, saved receipts, deletion, permissions, roster deferral, guild isolation and name migration')
`;
const status = lauxlib.luaL_dostring(L, to_luastring(program));
if (status !== lua.LUA_OK) throw new Error(to_jsstring(lua.lua_tostring(L, -1)));
console.log('Announcement Lua 5.1 syntax passed');
