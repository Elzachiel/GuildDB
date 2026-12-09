-- Run from the addon root: lua Tests/Community.lua

unpack=unpack or table.unpack
local now=1800000000
function time() return now end
function GetTime() return now end
function date() return 'Dec 09, 12:00' end
function GetNumGuildMembers() return 3 end
function GetGuildRosterInfo(i) return ({'Alice','Bob','Officer'})[i], nil, i==3 and 1 or 3 end
local frames={}
local methods={}
local function widget()
 local w={shown=true,width=1000,height=400,scripts={},value='',scroll=0}
 return setmetatable(w,{__index=function(self,k) if methods[k] then return methods[k] end; if k:match("^%u") then return function() end end end})
end
function methods:SetScript(k,v) self.scripts[k]=v end
function methods:GetScript(k) return self.scripts[k] end
function methods:Show() self.shown=true end
function methods:Hide() self.shown=false end
function methods:IsShown() return self.shown end
function methods:SetShown(v) self.shown=v end
function methods:SetSize(w,h) self.width=w;self.height=h end
function methods:SetHeight(h) self.height=h end
function methods:GetHeight() return self.height end
function methods:SetWidth(w) self.width=w end
function methods:GetWidth() return self.width end
function methods:SetText(s) self.value=s end
function methods:GetText() return self.value end
function methods:GetStringHeight() return 14 end
function methods:GetStringWidth() return #self.value*6 end
function methods:SetVerticalScroll(v) self.scroll=v end
function methods:GetVerticalScroll() return self.scroll end
function methods:SetScrollChild(c) self.child=c end
function methods:GetScrollChild() return self.child end
function methods:CreateFontString() return widget() end
function methods:CreateTexture() return widget() end
function CreateFrame() local f=widget();frames[#frames+1]=f;return f end
local GD={bucket={},handlers={},providers={},player='Alice',officer=false,refreshes=0,UI={padding=16,gap=12},tabs={},sent={}}
function GD:RegisterBucket(k,fn) self.bucket[k]=fn() end
function GD:RegisterTab(k,fn) self.tabs[k]=fn end
function GD:RegisterRecordHandler(k,fn) self.handlers[k]=fn end
function GD:RegisterHistoryProvider(fn) self.providers[#self.providers+1]=fn end
function GD:QueueUIRefresh() self.refreshes=self.refreshes+1 end
function GD:GetSetting() return true end
function GD:PlayerName() return self.player end
local serial=0
function GD:NewRecord(v) serial=serial+1;v.id=tostring(serial);v.ts=now;v.by=self.player;return v end
function GD:CanManage() return self.officer end
function GD:StoreRecord(k,v) table.insert(self.bucket[k],1,v);self:QueueUIRefresh() end
function GD:SendRecord(...) self.sent[#self.sent+1]={...} end
function GD:GetGuildActivity() return {{id='level',ts=now,by='Alice',kind='L',value=30}} end
function GD:GetGuildShoutouts() return {{id='thanks',ts=now-1,by='Alice',target='Bob',text='Great run!'}} end
function GD:GetAppearanceColors() return {accent={.2,.62,.98},text={.84,.89,.94},muted={.48,.60,.70},alternate={.075,.09,.115},panel={.045,.055,.072,1},border={.175,.19,.215}} end
function GD:Display(v) return tostring(v or '') end
assert(loadfile('Core/DisplayColors.lua'))('GuildDB',GD)
function GD:StyleButton() end
function GD:StyleSurface() end
function GD:StyleScrollFrame() end
function GD:StyleEditBox() end
function GD:StyleEmptyState() end
function GD:HideSettingsControls() end
assert(loadfile('Features/Community.lua'))('GuildDB',GD)
assert(GD.tabs.Chat and not GD.tabs['Member Board'] and not GD.tabs['Guild Wall'])
local chatFrame=frames[#frames]
assert(GD:PostCommunityMessage('Help','Dungeon help','Looking for a tank'))
assert(#GD:GetCommunityPosts('Help')==1)
assert(not GD:PostCommunityMessage('General','Too soon','Another post'))
local post=GD:GetCommunityPosts()[1]
assert(not GD.handlers.CB(post.id,post.ts,post.by,'Help\nDuplicate\nNo'))
assert(not GD.handlers.CB('bad',now,'Alice','Bad\nTitle\nBody'))
assert(not GD.handlers.CX(post.id,now,'Bob','Alice'))
assert(not GD.handlers.CX(post.id,now,'Bob','Bob'))
GD.player='Bob';assert(not GD:RemoveCommunityPost(post.id))
GD.player='Officer';GD.officer=true;assert(GD:RemoveCommunityPost(post.id))
assert(#GD:GetCommunityPosts()==0)
assert(not GD.handlers.CB(post.id,post.ts,post.by,'Help\nDungeon help\nLooking for a tank'))
GD.player='Alice';GD.officer=false;now=now+11
assert(GD:PostCommunityMessage('Social','Guild meetup','Meet at the inn'))
local saved=GD:GetCommunityPosts()[1];now=now+31*86400
assert(#GD:GetCommunityPosts()==0)
assert(not GD.handlers.CB(saved.id,saved.ts,saved.by,'Social\nGuild meetup\nMeet at the inn'))
for i=1,105 do chatFrame.scripts.OnEvent(chatFrame,'CHAT_MSG_GUILD','Hello '..i,'Bob') end
assert(#GD:GetCommunityChat()==100 and GD:GetCommunityChat()[1].text=='Hello 6')
assert(GD:GetCommunityChatUnread()==105)
GD:MarkCommunityChatRead();assert(GD:GetCommunityChatUnread()==0)
local sends=0
SendChatMessage=function(message,channel) assert(channel=='GUILD');sends=sends+1 end
assert(GD:SendCommunityChat('hello'));assert(sends==1)
assert(not GD:SendCommunityChat(''));assert(not GD:SendCommunityChat(string.rep('a',256)))
local wall=GD:GetCommunityWall();assert(#wall==2 and wall[1].id=='activity:level')
GD.frame={detailPanel=widget(),detailScroll=widget(),detailTitle=widget(),detailMeta=widget(),detailRule=widget(),footer=widget()}
assert(loadfile('UI/Community.lua'))('GuildDB',GD)
for _,tab in ipairs({'Chat','Member Board','Guild Wall'}) do
 GD.activeTab=tab;GD:RefreshCommunity();assert(GD.frame.community:IsShown())
end
local home=widget();GD:RefreshHomeCommunity(home);assert(#home.communityCards==1)
GD.bucket=nil;assert(#GD:GetCommunityChat()==0)
assert(not GD:PostCommunityMessage('General','Hello','No guild'))
assert(not GD:SendCommunityChat('Hello'))
GD.activeTab='Chat';GD:RefreshCommunity();GD:RefreshHomeCommunity(home)
print('Community checks passed: board validation, duplicates, ownership/moderation, tombstones, expiry, chat bounds/unread/guild isolation, send validation, wall ordering, all 3 tab renders, Home cards, and guildless states.')
