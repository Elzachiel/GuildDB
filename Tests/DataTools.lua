local GD={guildKey="Guild@Realm",version="0.3.0",bucketDefaults={profiles=function() return {} end,recipes=function() return {} end}}
function time() return 1000000 end
function date(_,stamp) return tostring(stamp) end
function GetTime() return 500 end
local permitted=true
function GD:CanManageGuildInvite() return permitted end
assert(loadfile("Features/DataTools.lua"))("GuildDB",GD)
GD.bucket={profiles={Alice={note="line1\nline2:|quoted",rank=12,flag=false}},recipes={}}
GDB={guilds={[GD.guildKey]=GD.bucket}}
local ok,text=GD:ExportGuildBackup()
assert(ok and text:find("GDB-BACKUP-1:",1,true)==1)
local preview,reason=GD:PreviewGuildBackup(text)
assert(preview,reason)
assert(preview.data.profiles.Alice.flag==false and preview.data.profiles.Alice.rank==12)
assert(preview.data.profiles.Alice.note==GD.bucket.profiles.Alice.note)
assert(preview.preview:find("profiles: 1 entries",1,true))
assert(not GD:PreviewGuildBackup(text:sub(1,-2)),"Reject truncated data")
assert(not GD:PreviewGuildBackup(text.."extra"),"Reject trailing data")
assert(not GD:PreviewGuildBackup("return os.execute('bad')"),"Never execute backup text")
GD.guildKey="Other"
assert(not GD:PreviewGuildBackup(text),"Reject cross-guild restore")
GD.guildKey="Guild@Realm"
local old=GD.bucket
permitted=false
assert(not GD:RestoreGuildBackup(text,old))
permitted=true
assert(not GD:RestoreGuildBackup(text,{}),"Reject stale preview")
old.profiles.Alice.rank=99
assert(GD:RestoreGuildBackup(text,old))
assert(GD.bucket.profiles.Alice.rank==12)
local recovery=assert(GD:PreviewGuildBackup(GDB.guildBackupPrevious))
assert(recovery.data.profiles.Alice.rank==99,"Keep the replaced snapshot")
GD.addonPresence={Alice={seen=490},Bob={seen=100}}
GD.sendQueue={1,2};GD.historyQueue={3}
local status=GD:GetSyncDetails()
assert(status:find("Connected guild clients: 1",1,true))
assert(status:find("Pending packets: 3",1,true))
GD.bucket.self=GD.bucket
assert(not GD:ExportGuildBackup(),"Reject cycles")
print("Data tools passed: round-trip, invalid/truncated input, guild/permission guards, recovery copy, client freshness and queue totals.")
