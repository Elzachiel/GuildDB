-- Community data: session-only /g chat, a shared member board, and a derived wall.
local _, GD = ...
local DAY, MAX = 86400, 60
local categories = { General = true, Help = true, Trading = true, Social = true }
GD:RegisterBucket("communityBoard", function() return {} end)
GD:RegisterBucket("communityDeletes", function() return {} end)
GD:RegisterTab("Chat", function() return "" end)

local function clean(text)
    return tostring(text or ""):gsub("[%c|]", " "):gsub("^%s+", ""):gsub("%s+$", "")
end
local function key(name) return tostring(name or ""):lower():gsub("%-.*$", "") end
local function rank(name)
    if not GetNumGuildMembers or not GetGuildRosterInfo then return end
    for i = 1, GetNumGuildMembers(true) do
        local member, _, value = GetGuildRosterInfo(i)
        if member and key(member) == key(name) then return tonumber(value) end
    end
end
local function trim()
    if not GD.bucket then return end
    local now, records = time(), GD.bucket.communityBoard
    for i = #records, 1, -1 do
        if records[i].ts < now - 30 * DAY then table.remove(records, i) end
    end
    table.sort(records, function(a, b) if a.ts ~= b.ts then return a.ts > b.ts end return a.id < b.id end)
    while #records > MAX do table.remove(records) end
    for id, record in pairs(GD.bucket.communityDeletes) do
        if record.ts < now - 31 * DAY then GD.bucket.communityDeletes[id] = nil end
    end
end
local function valid(id, ts, author)
    return GD.bucket and type(id) == "string" and #id > 0 and #id <= 100
        and type(ts) == "number" and ts >= time() - 30 * DAY and ts <= time() + 60
        and type(author) == "string" and #author > 0 and #author <= 100 and not author:find("[%c|]")
end
local function receivePost(id, ts, author, content)
    if not valid(id, ts, author) then return false end
    if id:sub(1, #key(author) + 1) ~= key(author) .. ":" then return false end
    local category, title, body = content:match("^([^\n]+)\n([^\n]+)\n([^\n]+)$")
    if not categories[category] or #title > 80 or #body > 500 or title ~= clean(title) or body ~= clean(body)
        or title == "" or body == "" then return false end
    trim()
    if GD.bucket.communityDeletes[id] then return false end
    for _, record in ipairs(GD.bucket.communityBoard) do if record.id == id then return false end end
    GD:StoreRecord("communityBoard", { id = id, ts = ts, by = author, category = category, title = title, text = body })
    trim()
    return true
end
function GD:GetCommunityPosts(category)
    trim()
    local result = {}
    for _, record in ipairs(self.bucket and self.bucket.communityBoard or {}) do
        if not category or category == "All" or record.category == category then result[#result + 1] = record end
    end
    return result
end
function GD:PostCommunityMessage(category, title, body)
    if not self.bucket then return false, "Join a guild first." end
    if not self:GetSetting("feature:Member Board") then return false, "The member board is disabled by your guild." end
    title, body = clean(title), clean(body)
    if not categories[category] or title == "" or #title > 80 or body == "" or #body > 500 then
        return false, "Choose a category, a title (up to 80 bytes), and a message (up to 500 bytes)."
    end
    local now = GetTime()
    if self.communityPostAt and now - self.communityPostAt < 10 then return false, "Please wait a few seconds before posting again." end
    local record = self:NewRecord({})
    record.id = key(record.by) .. ":" .. record.id
    local content = category .. "\n" .. title .. "\n" .. body
    if not receivePost(record.id, record.ts, record.by, content) then return false, "The post could not be saved." end
    self.communityPostAt = now
    self:SendRecord("CB", record.id, record.ts, record.by, content)
    return true, "Posted to the member board. Posts stay for 30 days and sync with GuildDB members."
end
function GD:CanRemoveCommunityPost(record)
    return self.bucket ~= nil and (key(record.by) == key(self:PlayerName()) or self:CanManage())
end
local function receiveDelete(id, ts, author, owner)
    if not valid(id, ts, author) or type(owner) ~= "string" or #owner > 100 then return false end
    if key(owner) == "" or id:sub(1, #key(owner) + 1) ~= key(owner) .. ":" then return false end
    -- Tombstones carry the original author so an own-post deletion works even
    -- when it reaches a peer before the post. Officer removals require its roster.
    local officer = rank(author)
    if key(author) ~= key(owner) and not (officer and officer <= 1) then return false end
    for _, post in ipairs(GD.bucket.communityBoard) do
        if post.id == id and key(post.by) ~= key(owner) then return false end
    end
    local previous = GD.bucket.communityDeletes[id]
    if previous and previous.ts >= ts then return false end
    GD.bucket.communityDeletes[id] = { ts = ts, by = author, owner = owner }
    for i = #GD.bucket.communityBoard, 1, -1 do
        if GD.bucket.communityBoard[i].id == id then table.remove(GD.bucket.communityBoard, i) end
    end
    GD:QueueUIRefresh()
    return true
end
function GD:RemoveCommunityPost(id)
    for _, post in ipairs(self:GetCommunityPosts()) do
        if post.id == id then
            if not self:CanRemoveCommunityPost(post) then return false, "Only the author or an officer can remove this post." end
            local ts, author = time(), self:PlayerName()
            if not receiveDelete(id, ts, author, post.by) then return false, "The removal could not be verified. Try again after the roster loads." end
            self:SendRecord("CX", id, ts, author, post.by)
            return true, "Post removed."
        end
    end
    return false, "That post is no longer on the board."
end
GD:RegisterRecordHandler("CB", receivePost, 620)
GD:RegisterRecordHandler("CX", receiveDelete, 100)
GD:RegisterHistoryProvider(function()
    trim()
    for id, record in pairs(GD.bucket and GD.bucket.communityDeletes or {}) do
        GD:SendRecord("CX", id, record.ts, record.by, record.owner)
    end
    for _, post in ipairs(GD:GetCommunityPosts()) do
        GD:SendRecord("CB", post.id, post.ts, post.by, post.category .. "\n" .. post.title .. "\n" .. post.text)
    end
end)

-- Chat is never saved, exported, or relayed through addon-message history.
local chatBucket, chat, unread = nil, {}, 0
function GD:GetCommunityChat()
    if chatBucket ~= self.bucket then chatBucket, chat, unread = self.bucket, {}, 0 end
    return chat
end
function GD:GetCommunityChatUnread() self:GetCommunityChat(); return unread end
function GD:MarkCommunityChatRead() unread = 0 end
function GD:ClearCommunityChat() chatBucket, chat, unread = self.bucket, {}, 0; self:QueueUIRefresh() end
local chatEvents = CreateFrame("Frame")
chatEvents:RegisterEvent("CHAT_MSG_GUILD")
chatEvents:SetScript("OnEvent", function(_, _, message, author)
    if not GD.bucket or (issecretvalue and (issecretvalue(message) or issecretvalue(author))) then return end
    if type(message) ~= "string" or type(author) ~= "string" then return end
    GD:GetCommunityChat()
    chat[#chat + 1] = { text = message:sub(1, 2048), by = author:sub(1, 100), ts = time() }
    while #chat > 100 do table.remove(chat, 1) end
    if not (GD.frame and GD.frame:IsShown() and GD.activeTab == "Chat") then unread = unread + 1 end
    GD:QueueUIRefresh()
end)
function GD:SendCommunityChat(text)
    text = tostring(text or ""):gsub("[%c]", " "):gsub("^%s+", ""):gsub("%s+$", "")
    if not self.bucket or (IsInGuild and not IsInGuild()) then return false, "Join a guild to chat." end
    if text == "" or #text > 255 then return false, "Enter a guild message of 1 to 255 bytes." end
    if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then
        return false, "Guild messaging is temporarily locked by the game."
    end
    local send = C_ChatInfo and C_ChatInfo.SendChatMessage or SendChatMessage
    if not send then return false, "Guild chat is unavailable on this client." end
    local ok, result = pcall(send, text, "GUILD")
    if not ok or result == false then return false, "The game could not send your message." end
    return true
end

function GD:GetCommunityWall()
    local result, bucket = {}, self.bucket
    if not bucket then return result end
    local function add(id, ts, title, text, destination)
        result[#result + 1] = { id = id, ts = ts or 0, title = title, text = text, destination = destination }
    end
    for _, record in ipairs(self:GetGuildActivity()) do
        add("activity:" .. record.id, record.ts, record.by,
            record.kind == "L" and ("Reached level " .. record.value) or (record.profession .. " reached " .. record.value), "Guild Achievements")
    end
    for _, record in ipairs(self:GetGuildShoutouts()) do
        add("shout:" .. record.id, record.ts, "Cheers for " .. record.target, record.by .. ": " .. record.text, "Guild Wall")
    end
    for _, record in pairs(bucket.homeMembers and bucket.homeMembers.recent or {}) do
        add("join:" .. record.name, record.ts, "Welcome, " .. record.name, "A new face in the guild.", "Roster")
    end
    for _, record in ipairs(bucket.announcements or {}) do
        add("notice:" .. record.id, record.ts, record.title and record.title ~= "" and record.title or "Officer update", record.text, "Home")
    end
    table.sort(result, function(a, b) if a.ts ~= b.ts then return a.ts > b.ts end return a.id < b.id end)
    while #result > 60 do table.remove(result) end
    return result
end
