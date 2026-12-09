local _, GD = ...
local function plainChat(text)
    return text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h(.-)|h", "%1"):gsub("|T.-|t", ""):gsub("|A.-|a", ""):gsub("|", "")
end
local function label(parent, font)
    local text = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
    text:SetJustifyH("LEFT")
    text:SetWordWrap(true)
    return text
end
local function button(parent, caption, width, callback)
    local item = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    item:SetSize(width, 26)
    item:SetText(caption)
    item.GuildDBTextOnly = true
    GD:StyleButton(item)
    item:SetScript("OnClick", callback)
    return item
end
local function open(tab)
    if not GD:GetSetting("feature:" .. tab) then return end
    GD.activeTab = tab
    GD:RefreshUI()
end
local function postForm()
    GD.ShowInputForm("Share something with your guild", {
        { label = "Category", value = "General", options = { "General", "Help", "Trading", "Social" } },
        { label = "Title", value = "", max = 80 },
        { label = "Message (stays on the board for 30 days)", value = "", max = 500, multiline = true },
    }, function(values) return GD:PostCommunityMessage(values[1], values[2], values[3]) end, "Post")
end
local function build(frame)
    local panel = CreateFrame("Frame", nil, frame.detailPanel)
    panel:SetAllPoints()
    panel.rows, panel.filters = {}, {}
    panel.title = label(panel, "GameFontNormalLarge")
    panel.title:SetPoint("TOPLEFT", 16, -16)
    panel.summary = label(panel)
    panel.summary:SetPoint("TOPLEFT", 16, -44)
    panel.summary:SetPoint("TOPRIGHT", -16, -44)
    panel.summary:SetHeight(18)
    panel.status = label(panel)
    panel.status:SetPoint("BOTTOMLEFT", 16, 12)
    panel.status:SetPoint("BOTTOMRIGHT", -16, 12)
    panel.status:SetHeight(18)
    panel.status:SetWordWrap(false)
    panel.action = button(panel, "New post", 104, function()
        if GD.activeTab == "Member Board" then postForm()
        elseif GD.activeTab == "Chat" then GD:ClearCommunityChat()
        else
            GD.ShowInputForm("Give a guildmate a shoutout", {
                { label = "Guildmate", value = "", max = 80 },
                { label = "Your shoutout", value = "", max = 250 },
            }, function(values) return GD:PostShoutout(values[1], values[2]) end)
        end
    end)
    panel.action:SetPoint("TOPRIGHT", -16, -12)
    panel.title:SetPoint("RIGHT", panel.action, "LEFT", -12, 0)
    for i, category in ipairs({ "All", "General", "Help", "Trading", "Social" }) do
        local item = button(panel, category, 82, function() panel.category = category; GD:RefreshUI() end)
        item:SetPoint("TOPLEFT", 16 + (i - 1) * 90, -72)
        panel.filters[i] = item
    end
    panel.scroll = CreateFrame("ScrollFrame", nil, panel)
    panel.scroll:SetPoint("TOPLEFT", 16, -108)
    panel.scroll:SetPoint("BOTTOMRIGHT", -32, 78)
    panel.child = CreateFrame("Frame", nil, panel.scroll)
    panel.child:SetSize(100, 100)
    panel.scroll:SetScrollChild(panel.child)
    panel.scroll:SetScript("OnSizeChanged", function(_, w) panel.child:SetWidth(math.max(100, w)) end)
    GD:StyleScrollFrame(panel.scroll)
    panel.empty = label(panel.child)
    panel.empty:SetPoint("TOPLEFT", 4, -8)
    panel.empty:SetPoint("TOPRIGHT", -4, -8)
    panel.input = CreateFrame("EditBox", nil, panel, "BackdropTemplate")
    panel.input:SetPoint("BOTTOMLEFT", 16, 40)
    panel.input:SetPoint("BOTTOMRIGHT", -124, 40)
    panel.input:SetHeight(28)
    panel.input:SetAutoFocus(false)
    panel.input:SetMaxLetters(255)
    GD:StyleEditBox(panel.input)
    panel.input:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    local function send()
        local ok, message = GD:SendCommunityChat(panel.input:GetText())
        panel.status:SetText(ok and "Message submitted to /g." or message)
        if ok then panel.input:SetText(""); panel.input:ClearFocus() end
    end
    panel.input:SetScript("OnEnterPressed", send)
    panel.send = button(panel, "Send to /g", 96, send)
    panel.send:SetPoint("BOTTOMRIGHT", -16, 40)
    frame.community = panel
    return panel
end
function GD:RefreshCommunity()
    local frame, tab = self.frame, self.activeTab
    local panel = frame.community or build(frame)
    local changed = panel.tab ~= tab or panel.bucket ~= self.bucket
    if changed then panel.status:SetText(""); panel.input:SetText(""); panel.input:ClearFocus() end
    panel.tab, panel.bucket = tab, self.bucket
    for _, element in ipairs({ frame.detailScroll, frame.detailTitle, frame.detailMeta, frame.detailRule, frame.footer }) do element:Hide() end
    panel:Show()
    local colors = self:GetAppearanceColors()
    panel.title:SetText(tab == "Chat" and "Guild conversation" or tab == "Member Board" and "The member exchange" or "Around the guild")
    panel.title:SetTextColor(unpack(colors.text))
    panel.summary:SetTextColor(unpack(colors.muted))
    panel.status:SetTextColor(unpack(colors.muted))
    panel.summary:SetText(tab == "Chat" and "Live guild chat. Captured this session only; never synced or saved."
        or tab == "Member Board" and "Ideas, requests, trades, and plans from your guildmates. Posts expire after 30 days."
        or "Milestones, warm welcomes, officer updates, and thanks from guildmates.")
    local isChat, isBoard = tab == "Chat", tab == "Member Board"
    panel.action:SetText(isChat and "Clear locally" or isBoard and "New post" or "Give thanks")
    panel.action:SetEnabled(self.bucket ~= nil)
    self:StyleButton(panel.action, isChat and nil or "primary")
    for i, item in ipairs(panel.filters) do
        item:SetShown(isBoard)
        self:StyleButton(item, ({ "All", "General", "Help", "Trading", "Social" })[i] == (panel.category or "All") and "primary" or nil)
    end
    panel.input:SetShown(isChat)
    panel.send:SetShown(isChat)
    panel.send:SetEnabled(self.bucket ~= nil)
    self:StyleButton(panel.send, "primary")
    panel.scroll:ClearAllPoints()
    panel.scroll:SetPoint("TOPLEFT", 16, isBoard and -108 or -76)
    panel.scroll:SetPoint("BOTTOMRIGHT", -32, isChat and 80 or 40)
    panel.child:SetWidth(math.max(100, panel.scroll:GetWidth()))
    self:StyleScrollFrame(panel.scroll)
    local entries = isChat and self:GetCommunityChat() or isBoard and self:GetCommunityPosts(panel.category) or self:GetCommunityWall()
    local previousBottom = panel.scroll:GetVerticalScroll() >= math.max(0, panel.child:GetHeight() - panel.scroll:GetHeight()) - 10
    local y = 0
    for index, record in ipairs(entries) do
        local row = panel.rows[index]
        if not row then
            row = CreateFrame("Frame", nil, panel.child, "BackdropTemplate")
            row:SetBackdrop({ bgFile = "Interface/Buttons/WHITE8X8", edgeFile = "Interface/Buttons/WHITE8X8", edgeSize = 1 })
            row.title, row.body, row.meta = label(row, "GameFontNormal"), label(row), label(row)
            row.title:SetPoint("TOPLEFT", 12, -10)
            row.title:SetPoint("TOPRIGHT", -112, -10)
            row.body:SetPoint("TOPLEFT", row.title, "BOTTOMLEFT", 0, -7)
            row.body:SetPoint("RIGHT", -12, 0)
            row.meta:SetPoint("TOPLEFT", row.body, "BOTTOMLEFT", 0, -8)
            row.meta:SetPoint("RIGHT", -12, 0)
            row.remove = button(row, "Remove", 84, function()
                local id = row.record.id
                GD:ConfirmAction("Remove this post?", "Remove this message from the guild member board?",
                    function() return GD:RemoveCommunityPost(id) end, "Remove")
            end)
            row.remove:SetPoint("TOPRIGHT", -10, -8)
            panel.rows[index] = row
        end
        row.record = record
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -y)
        row:SetPoint("RIGHT", panel.child, "RIGHT", 0, 0)
        self:StyleSurface(row)
        row.title:SetText(isChat and self:ClassText(record.by) or self:Display(record.title))
        -- Strip markup in captured chat for this plain-text transcript; messages
        -- sent to the actual guild channel can still contain item links.
        local body = isChat and plainChat(record.text) or record.text
        row.body:SetText(self:Display(body))
        row.meta:SetText((isBoard and (record.category .. " / " .. self:Display(record.by) .. " / ") or "") .. date("%b %d, %H:%M", record.ts))
        row.title:SetTextColor(unpack(colors.accent))
        row.body:SetTextColor(unpack(colors.text))
        row.meta:SetTextColor(unpack(colors.muted))
        row.remove:SetShown(isBoard and self:CanRemoveCommunityPost(record))
        self:StyleButton(row.remove, "danger")
        row:SetHeight(40 + row.title:GetStringHeight() + row.body:GetStringHeight() + row.meta:GetStringHeight())
        row:Show()
        y = y + row:GetHeight() + 8
    end
    for i = #entries + 1, #panel.rows do panel.rows[i]:Hide() end
    panel.empty:SetText(not self.bucket and "Join a guild to use the community hub." or isChat and "No messages captured yet. Say hello to your guild below."
        or isBoard and "Nothing here yet. Share a plan, ask for help, or offer a trade." or "Your guild's story starts here. Milestones and shoutouts will appear as they happen.")
    self:StyleEmptyState(panel.empty)
    panel.empty:SetShown(#entries == 0)
    panel.child:SetHeight(math.max(panel.scroll:GetHeight(), y, 80))
    if changed then
        panel.scroll:SetVerticalScroll(0)
        if panel.scroll.GuildDBRefreshing then panel.scroll.GuildDBRefreshPosition = 0 end
    end
    if isChat then
        self:MarkCommunityChatRead()
        if changed or previousBottom then
            local position = math.max(0, y - panel.scroll:GetHeight())
            panel.scroll:SetVerticalScroll(position)
            if panel.scroll.GuildDBRefreshing then panel.scroll.GuildDBRefreshPosition = position end
        end
    end
end

function GD:RefreshHomeCommunity(home)
    if not home.communityCards then
        home.communityCards = {}
        for _, tab in ipairs({ "Chat" }) do
            local card = CreateFrame("Button", nil, home, "BackdropTemplate")
            card:SetBackdrop({ bgFile = "Interface/Buttons/WHITE8X8", edgeFile = "Interface/Buttons/WHITE8X8", edgeSize = 1 })
            card.title, card.preview = label(card, "GameFontNormal"), label(card)
            card.title:SetPoint("TOPLEFT", 12, -12)
            card.title:SetPoint("TOPRIGHT", -12, -12)
            card.preview:SetPoint("TOPLEFT", 12, -36)
            card.preview:SetPoint("BOTTOMRIGHT", -12, 12)
            card.preview:SetJustifyV("TOP")
            card:SetScript("OnClick", function() open(tab) end)
            home.communityCards[#home.communityCards + 1] = card
        end
    end
    local colors = self:GetAppearanceColors()
    local chat, lines = self:GetCommunityChat(), {}
    for index = math.max(1, #chat - 2), #chat do
        lines[#lines + 1] = self:Display(chat[index].by) .. ": " .. plainChat(chat[index].text):gsub("[\r\n]", " ")
    end
    local preview = #lines > 0 and table.concat(lines, "\n") or "Join the conversation. Live /g messages appear here."
    for _, card in ipairs(home.communityCards) do
        card:ClearAllPoints()
        card:SetPoint("TOPLEFT", 16, -178)
        card:SetPoint("TOPRIGHT", -16, -178)
        card:SetHeight(114)
        self:StyleSurface(card)
        local enabled = self:GetSetting("feature:Chat") ~= false
        local count = self:GetCommunityChatUnread()
        card.title:SetText("Guild chat" .. (count > 0 and (" / " .. count .. " unread") or "") .. "  >")
        card.title:SetTextColor(unpack(enabled and colors.accent or colors.muted))
        card.preview:SetText(enabled and self:Display(preview) or "Disabled by your guild.")
        card.preview:SetTextColor(unpack(colors.text))
        card:SetEnabled(enabled)
    end
end
