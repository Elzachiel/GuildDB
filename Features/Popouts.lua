-- Compact, queued screen notifications for PvP rewards and GuildDB news.
local _, GD = ...

local WIDTH, HEIGHT = 360, 76
local DEFAULT_DURATION, FADE_DURATION, MAX_QUEUE = 6, 0.7, 6
local queue, toast = {}, nil
local pvpPopup

function GD:RefreshPopoutAppearance()
    local colors = self:GetAppearanceColors()
    for _, window in pairs({ news = toast, pvp = pvpPopup }) do
        self:StyleSurface(window, "window")
        window.accent:SetColorTexture(unpack(colors.accent))
        window.title:SetTextColor(unpack(colors.text))
        window.body:SetTextColor(unpack(colors.muted))
        if window.close then self:StyleCloseButton(window.close) end
        if window.timer then window.timer:SetColorTexture(colors.accent[1], colors.accent[2], colors.accent[3], 0.7) end
    end
    if pvpPopup then
        pvpPopup:ClearAllPoints()
        if toast and toast:IsShown() then pvpPopup:SetPoint("TOP", toast, "BOTTOM", 0, -12)
        else pvpPopup:SetPoint("TOP", UIParent, "TOP", 0, -140 - HEIGHT - 12) end
    end
end

local function polishNotification(window, dismiss)
    window:SetWidth(WIDTH)
    window.accent:ClearAllPoints()
    window.accent:SetPoint("TOPLEFT", 0, -1)
    window.accent:SetPoint("BOTTOMLEFT", 0, 1)
    window.accent:SetWidth(3)
    window.icon:ClearAllPoints()
    window.icon:SetPoint("TOPLEFT", 16, -16)
    window.icon:SetSize(36, 36)
    window.title:ClearAllPoints()
    window.title:SetPoint("TOPLEFT", 64, -14)
    window.title:SetPoint("TOPRIGHT", -38, -14)
    window.body:ClearAllPoints()
    window.body:SetPoint("TOPLEFT", window.title, "BOTTOMLEFT", 0, -6)
    window.body:SetPoint("RIGHT", -16, 0)
    window.body:SetWordWrap(true)
    window.body:SetSpacing(2)
    window.close = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
    GD:StyleCloseButton(window.close)
    window.close:SetPoint("TOPRIGHT", -8, -8)
    window.close:SetScript("OnClick", dismiss)
    window.timer = window:CreateTexture(nil, "ARTWORK")
    window.timer:SetPoint("BOTTOMLEFT", 16, 7)
    window.timer:SetSize(WIDTH - 32, 2)
end

local function fitTextHeight(frame, minimum, topPadding, gap, bottomPadding)
    local titleHeight = frame.title:GetStringHeight() or 18
    local bodyHeight = frame.body:GetStringHeight() or 0
    local contentHeight = math.ceil(topPadding + titleHeight + gap + bodyHeight + bottomPadding)
    local screenHeight = UIParent and UIParent.GetHeight and UIParent:GetHeight() or 768
    local maximum = math.max(minimum, screenHeight - 160)
    frame:SetHeight(math.min(maximum, math.max(minimum, contentHeight)))
end

local function nextToast()
    if not toast then
        toast = CreateFrame("Frame", "GuildDBAnnouncementPopout", UIParent, "BackdropTemplate")
        UISpecialFrames = UISpecialFrames or {}; table.insert(UISpecialFrames, "GuildDBAnnouncementPopout")
        toast:SetSize(WIDTH, HEIGHT)
        toast:SetFrameStrata("FULLSCREEN_DIALOG")
        toast:SetClampedToScreen(true)
        toast:EnableMouse(true)
        toast:SetBackdrop({ bgFile = "Interface/Buttons/WHITE8X8", edgeFile = "Interface/Buttons/WHITE8X8", edgeSize = 1 })
        toast:SetBackdropColor(0.025, 0.032, 0.043, 0.99)
        toast:SetBackdropBorderColor(0.20, 0.62, 0.98, 0.9)

        toast.accent = toast:CreateTexture(nil, "ARTWORK")
        toast.accent:SetPoint("TOPLEFT", 6, -7)
        toast.accent:SetPoint("BOTTOMLEFT", 6, 7)
        toast.accent:SetWidth(3)
        toast.accent:SetColorTexture(0.20, 0.62, 0.98, 1)

        toast.icon = toast:CreateTexture(nil, "ARTWORK")
        toast.icon:SetSize(36, 36)
        toast.icon:SetPoint("LEFT", 10, 0)
        toast.icon:SetTexture("Interface/Icons/INV_Misc_Note_01")
        toast.title = toast:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        toast.title:SetPoint("TOPLEFT", 56, -10)
        toast.title:SetPoint("RIGHT", -12, 0)
        toast.title:SetJustifyH("LEFT")
        toast.title:SetWordWrap(true)
        toast.title:SetTextColor(0.92, 0.96, 1)
        toast.body = toast:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        toast.body:SetPoint("TOPLEFT", toast.title, "BOTTOMLEFT", 0, -4)
        toast.body:SetPoint("RIGHT", -12, 0)
        toast.body:SetJustifyH("LEFT")
        toast.body:SetJustifyV("TOP")
        toast.body:SetWordWrap(true)
        toast.body:SetTextColor(0.78, 0.84, 0.9)
        toast:Hide()
        polishNotification(toast, function() toast:Hide(); nextToast() end)

        toast:SetScript("OnMouseUp", function(self)
            local callback = self.onClick
            self:Hide()
            if callback then callback() end
            nextToast()
        end)
        toast:SetScript("OnUpdate", function(self, elapsed)
            self.elapsed = (self.elapsed or 0) + elapsed
            local duration = self.duration or DEFAULT_DURATION
            self.timer:SetWidth(math.max(1, (WIDTH - 32) * math.max(0, 1 - self.elapsed / duration)))
            if self.elapsed > duration then
                local alpha = math.max(0, 1 - (self.elapsed - duration) / FADE_DURATION)
                self:SetAlpha(alpha)
                if alpha <= 0 then
                    self:Hide()
                    nextToast()
                end
            end
        end)
    end

    if toast:IsShown() then return end
    local item = table.remove(queue, 1)
    if not item then return end
    toast:ClearAllPoints()
    toast:SetPoint("TOP", UIParent, "TOP", 0, -140)
    toast.title:SetText(item.title)
    toast.body:SetText(item.message)
    if item.largeText then
        toast.body:SetFontObject("GameFontHighlightLarge")
        local font, size, flags = toast.body:GetFont()
        if font then toast.body:SetFont(font, math.max(18, size or 12), flags or "") end
        toast.body:SetTextColor(0.78, 0.84, 0.9)
    else
        toast.body:SetFontObject("GameFontHighlight")
        toast.body:SetTextColor(0.78, 0.84, 0.9)
    end
    fitTextHeight(toast, HEIGHT, 14, 6, 20)
    if toast.icon:SetTexture(item.icon or "Interface/Icons/INV_Misc_Note_01") == false then
        toast.icon:SetTexture("Interface/Icons/INV_Misc_Note_01")
    end
    toast.duration = math.max(2, tonumber(item.duration) or DEFAULT_DURATION)
    toast.elapsed = 0
    toast.timer:SetWidth(WIDTH - 32)
    toast.onClick = item.onClick
    toast:SetAlpha(1)
    toast:Show()
    GD:RefreshPopoutAppearance()
end

function GD:ShowPopout(category, title, message, icon, onClick, duration, largeText)
    if self.GetSetting and self:GetSetting("popups") == false then return false end
    queue[#queue + 1] = {
        title = tostring(title or category or "GuildDB"),
        message = tostring(message or ""),
        icon = icon,
        onClick = onClick,
        duration = duration,
        largeText = largeText,
    }
    while #queue > MAX_QUEUE do table.remove(queue, 1) end
    nextToast()
end

-- PvP rewards use their own compact popup, matching GuildDB's stacking behavior
-- and blue and dark color scheme.
function GD:ShowPvPPopup(points, victim, level, totalPoints)
    if self.GetSetting and self:GetSetting("popups") == false then return end
    points = tonumber(points) or 0
    if points <= 0 then return end
    if not pvpPopup then
        pvpPopup = CreateFrame("Frame", "GuildDBPvPPointsPopout", UIParent, "BackdropTemplate")
        UISpecialFrames = UISpecialFrames or {}; table.insert(UISpecialFrames, "GuildDBPvPPointsPopout")
        pvpPopup:SetSize(350, 78)
        pvpPopup:SetFrameStrata("FULLSCREEN_DIALOG")
        pvpPopup:SetClampedToScreen(true)
        pvpPopup:SetBackdrop({ bgFile = "Interface/Buttons/WHITE8X8", edgeFile = "Interface/Buttons/WHITE8X8", edgeSize = 1 })
        pvpPopup:SetBackdropColor(0.025, 0.032, 0.043, 0.99)
        pvpPopup:SetBackdropBorderColor(0.20, 0.62, 0.98, 0.9)
        pvpPopup.accent = pvpPopup:CreateTexture(nil, "ARTWORK")
        pvpPopup.accent:SetPoint("TOPLEFT", 5, -6)
        pvpPopup.accent:SetPoint("BOTTOMLEFT", 5, 6)
        pvpPopup.accent:SetWidth(4)
        pvpPopup.accent:SetColorTexture(0.20, 0.62, 0.98, 1)
        pvpPopup.icon = pvpPopup:CreateTexture(nil, "ARTWORK")
        pvpPopup.icon:SetTexture("Interface/Icons/Achievement_PVP_A_01")
        pvpPopup.icon:SetSize(46, 46)
        pvpPopup.icon:SetPoint("LEFT", 13, 0)
        pvpPopup.title = pvpPopup:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        pvpPopup.title:SetPoint("TOPLEFT", 68, -11)
        pvpPopup.title:SetPoint("RIGHT", -12, 0)
        pvpPopup.title:SetJustifyH("LEFT")
        pvpPopup.title:SetWordWrap(true)
        pvpPopup.title:SetTextColor(0.92, 0.96, 1)
        pvpPopup.body = pvpPopup:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        pvpPopup.body:SetPoint("TOPLEFT", pvpPopup.title, "BOTTOMLEFT", 0, -4)
        pvpPopup.body:SetPoint("RIGHT", -12, 0)
        pvpPopup.body:SetJustifyH("LEFT")
        pvpPopup.body:SetTextColor(0.78, 0.84, 0.9)
        polishNotification(pvpPopup, function() pvpPopup:Hide(); pvpPopup.sum, pvpPopup.count = 0, 0 end)
        pvpPopup:SetScript("OnUpdate", function(self, elapsed)
            self.left = (self.left or 0) - elapsed
            self.timer:SetWidth(math.max(1, (WIDTH - 32) * math.max(0, self.left / DEFAULT_DURATION)))
            if self.left <= 0 then
                self:Hide()
                self.sum, self.count = 0, 0
            elseif self.left < FADE_DURATION then
                self:SetAlpha(self.left / FADE_DURATION)
            end
        end)
        pvpPopup:Hide()
    end

    local showing = pvpPopup:IsShown()
    pvpPopup.sum = (showing and pvpPopup.sum or 0) + points
    pvpPopup.count = (showing and pvpPopup.count or 0) + 1
    pvpPopup.title:SetText("+" .. pvpPopup.count .. (pvpPopup.count == 1 and " PvP kill" or " PvP kills"))
    local levelText = tonumber(level) and tonumber(level) > 0 and tostring(level) or "?"
    pvpPopup.body:SetText(tostring(victim or "Unknown") .. " · lvl " .. levelText .. " · " .. tostring(totalPoints or 0) .. " total kills")
    pvpPopup.left = DEFAULT_DURATION
    pvpPopup.timer:SetWidth(WIDTH - 32)
    fitTextHeight(pvpPopup, HEIGHT, 14, 6, 20)
    pvpPopup:ClearAllPoints()
    pvpPopup:SetPoint("TOP", UIParent, "TOP", 0, -140 - ((toast and toast:IsShown()) and toast:GetHeight() or HEIGHT) - 12)
    pvpPopup:SetAlpha(1)
    self:RefreshPopoutAppearance()
    pvpPopup:Show()
end

local seenMilestones = {}
local professionIconPatterns = {
    { "blacksmith", "Interface/Icons/Trade_BlackSmithing" },
    { "engineer", "Interface/Icons/Trade_Engineering" },
    { "alchemy", "Interface/Icons/Trade_Alchemy" },
    { "leatherworking", "Interface/Icons/Trade_LeatherWorking" },
    { "tailor", "Interface/Icons/Trade_Tailoring" },
    { "herbal", "Interface/Icons/Trade_Herbalism" },
    { "mining", "Interface/Icons/Trade_Mining" },
    { "skinning", "Interface/Icons/INV_Misc_Pelt_Wolf_01" },
    { "enchant", "Interface/Icons/Trade_Engraving" },
    { "jewelcraft", "Interface/Icons/Trade_Jewelcrafting" },
    { "inscription", "Interface/Icons/Trade_Inscription" },
    { "fishing", "Interface/Icons/Trade_Fishing" },
    { "cooking", "Interface/Icons/INV_Misc_Food_15" },
    { "first aid", "Interface/Icons/Spell_Holy_SealOfSacrifice" },
}

function GD:GetProfessionIcon(profession)
    local name = tostring(profession or ""):lower()
    for _, entry in ipairs(professionIconPatterns) do
        if name:find(entry[1], 1, true) then return entry[2] end
    end
    return "Interface/Icons/Trade_BlackSmithing"
end
local function milestoneToast(kind, value, author, profession, isTest)
    if kind == "L" then
        local message = isTest and ("GuildDB test popup for " .. author .. ".") or (author .. " reached level " .. value .. ".")
        local share
        if not isTest and author == GD:PlayerName() and GD:GetSetting("levelGuildChat")
            and IsInGuild and IsInGuild() and type(ChatFrame_OpenChat) == "function" then
            message = message .. "\nClick to prepare a guild-chat ding. Press Enter to send."
            share = function()
                if IsInGuild and IsInGuild() then
                    ChatFrame_OpenChat("/g Ding! " .. author .. " hit level " .. value .. "!")
                end
            end
        end
        GD:ShowPopout(isTest and "Level milestone test" or "Level milestone", isTest and "Level " .. value .. " test" or "Level " .. value .. " reached!", message, "Interface/Icons/Achievement_Level_" .. value, share, 8, true)
    elseif kind == "P" then
        GD:ShowPopout(isTest and "Profession milestone test" or "Profession milestone", isTest and (profession .. " " .. value .. " test") or (profession .. " " .. value .. "!"), isTest and ("GuildDB test popup for " .. author .. ".") or (author .. " reached " .. value .. " in " .. profession .. "."), GD:GetProfessionIcon(profession), nil, 8, true)
    end
end

local function broadcastMilestone(kind, value, profession, isTest)
    if not GD.bucket then return end
    local author = GD:PlayerName()
    local wireKind = isTest and ("T" .. kind) or kind
    local content = kind == "L" and (wireKind .. "\n" .. value) or (wireKind .. "\n" .. profession .. "\n" .. value)
    local id = (isTest and "milestone-test:" or "milestone:") .. tostring(time()) .. ":" .. tostring(math.random(100000, 999999))
    seenMilestones[id] = true
    if not isTest and GD.RecordGuildActivity then GD:RecordGuildActivity(id, time(), author, kind, value, profession, true) end
    GD:SendRecord("MP", id, time(), author, content, true)
    milestoneToast(kind, value, author, profession, isTest)
end

local function samePlayerName(left, right)
    local source = tostring(left or ""):match("^([^-]+)") or tostring(left or "")
    local target = tostring(right or ""):match("^([^-]+)") or tostring(right or "")
    local function key(name)
        name = tostring(name or ""):match("^([^-]+)") or tostring(name or "")
        return name:lower():gsub("[%s%-]", "")
    end
    if key(left) ~= "" and key(left) == key(right) then return true end
    -- Forever may shorten the chat sender while the record keeps the full name.
    if source == "" or source:find("%s") or key(source) ~= key(target:match("^(%S+)")) then return false end
    local count, matched = 0, false
    local names = {}
    if GetNumGuildMembers and GetGuildRosterInfo then
        for index = 1, GetNumGuildMembers(true) or 0 do
            local name = GetGuildRosterInfo(index)
            if name then names[#names + 1] = name end
        end
    end
    if #names == 0 then for _, member in ipairs(GD.roster or {}) do names[#names + 1] = member.name end end
    if #names == 0 then return nil end
    for _, name in ipairs(names) do
        local first = tostring(name):match("^(%S+)")
        if key(first) == key(source) then
            count = count + 1
            if key(name) == key(right) then matched = true end
        end
    end
    return count == 1 and matched
end

local pendingMilestones = {}
local function receiveMilestone(id, ts, author, content, sender)
    if not GD.bucket or seenMilestones[id] then return end
    if type(ts) ~= "number" or ts < time() - 120 or ts > time() + 60 then return end
    local same = samePlayerName(sender, author)
    if same == nil then
        if #pendingMilestones < 50 then pendingMilestones[#pendingMilestones + 1] = {id, ts, author, content, sender, bucket = GD.bucket} end
        if #pendingMilestones == 1 then
            if C_GuildInfo and C_GuildInfo.GuildRoster then C_GuildInfo.GuildRoster()
            elseif GuildRoster then GuildRoster() end
        end
        return
    end
    if not same then return end

    local kind, first = content:match("^(T?L)\n(%d+)$")
    if kind then
        local level = tonumber(first)
        if level ~= 10 and level ~= 20 and level ~= 30 and level ~= 40 and level ~= 50 and level ~= 60 then return end
        seenMilestones[id] = true
        if kind == "L" and GD.RecordGuildActivity then GD:RecordGuildActivity(id, ts, author, "L", level) end
        milestoneToast("L", level, author, nil, kind == "TL")
        return
    end

    local second
    kind, first, second = content:match("^(T?P)\n(.-)\n(%d+)$")
    if not kind or first == "" or #first > 60 then return end
    local rank = tonumber(second)
    if rank ~= 150 and rank ~= 225 and rank ~= 300 then return end
    seenMilestones[id] = true
    if kind == "P" and GD.RecordGuildActivity then GD:RecordGuildActivity(id, ts, author, "P", rank, first) end
    milestoneToast("P", rank, author, first, kind == "TP")
end
GD:RegisterRecordHandler("MP", receiveMilestone)
GD:RegisterEventHandler("GUILD_ROSTER_UPDATE", function()
    local queued = pendingMilestones; pendingMilestones = {}
    for _, record in ipairs(queued) do if record.bucket == GD.bucket then receiveMilestone(unpack(record)) end end
end)

local levelMilestones = { [10] = true, [20] = true, [30] = true, [40] = true, [50] = true, [60] = true }
GD:RegisterEventHandler("PLAYER_LEVEL_UP", function(_, newLevel)
    local level = tonumber(newLevel) or (UnitLevel and tonumber(UnitLevel("player")))
    if not level or level < 2 or level > 60 or level ~= math.floor(level) then return end
    if not levelMilestones[level] then return end
    broadcastMilestone("L", level)
end)

local professionMilestones = { 150, 225, 300 }
local professionScanPending = false
local function scanProfessionMilestones()
    if professionScanPending then return end
    professionScanPending = true
    local function scan()
        professionScanPending = false
        if not GD.GetPlayerProfessions then return end
        local _, professions = GD:GetPlayerProfessions()
        if type(professions) ~= "table" then return end

        GDB = type(GDB) == "table" and GDB or {}
        GDB.professionMilestoneRanks = type(GDB.professionMilestoneRanks) == "table" and GDB.professionMilestoneRanks or {}
        local characterKey = UnitGUID and UnitGUID("player") or (UnitName and UnitName("player") or "player")
        local previous = GDB.professionMilestoneRanks[characterKey]
        local current = {}
        for _, skill in ipairs(professions) do
            local name, rank = tostring(skill.name or ""), tonumber(skill.rank) or 0
            if name ~= "" then
                current[name] = rank
                local oldRank = previous and (tonumber(previous[name]) or 0)
                if oldRank then
                    for _, milestone in ipairs(professionMilestones) do
                        if oldRank < milestone and rank >= milestone then
                            broadcastMilestone("P", milestone, name)
                        end
                    end
                end
            end
        end
        GDB.professionMilestoneRanks[characterKey] = current
    end
    if C_Timer and C_Timer.After then C_Timer.After(1, scan) else scan() end
end

GD:RegisterEventHandler("PLAYER_LOGIN", scanProfessionMilestones)
GD:RegisterEventHandler("SKILL_LINES_CHANGED", scanProfessionMilestones)
GD:RegisterEventHandler("TRADE_SKILL_UPDATE", scanProfessionMilestones)

local function showPopupTest(id, author)
    GD.popupTestIds = GD.popupTestIds or {}
    if GD.popupTestIds[id] then return end
    GD.popupTestIds[id] = true
    GD:ShowPopout("Guild-wide test", "Popup test", "GuildDB popup test from " .. author .. ".", "Interface/Icons/INV_Letter_15")
end

GD:RegisterRecordHandler("PT", function(id, ts, author, content, sender)
    if #id > 100 or #author > 100 or #content > 100 then return end
    if not samePlayerName(sender, author) then return end
    showPopupTest(id, author)
end)

GD:RegisterCommand("popout", function(rest)
    local action, milestone = (rest or ""):lower():match("^(%S+)%s*(.-)$")
    -- Accept the previous `test <kind>` form too, while making each preview
    -- directly available as `/gd popout pvp`, `/gd popout level10`, etc.
    if action == "test" then
        if milestone == "" then action = "pvp"
        else action, milestone = milestone:match("^(%S+)%s*(.-)$") end
    end
    action = (action or ""):gsub("%s+", "")
    local selected = action == "" and milestone or action
    if (action == "level" or action == "profession") and milestone ~= "" then
        selected = action .. milestone
    end
    local player = GD:PlayerName()
    selected = (selected or ""):gsub("%s+", "")
    if selected == "pvp" then
        local playerPoints = 0
        local seasonStart = GD.bucket and GD.bucket.pvpSeason and GD.bucket.pvpSeason.start or 0
        local totals = GD.bucket and GD.bucket.pvpTotals and GD.bucket.pvpTotals[tostring(seasonStart) .. "|" .. player]
        if totals then playerPoints = totals.points or 0 end
        GD:ShowPvPPopup(3, "Enemy Player", 60, playerPoints + 3)
        return
    end

    if selected == "guild" or selected == "all" then
        if not GD:CanManage() then
            print("GuildDB: Only the guild leader or rank 1 can broadcast a popup test.")
            return
        end
        GD.popupTestIds = GD.popupTestIds or {}
        local id = tostring(time()) .. "-popup-test-" .. tostring(math.random(100000, 999999))
        GD.popupTestIds[id] = true
        GD:SendRecord("PT", id, time(), player, player, true)
        GD:ShowPopout("Guild-wide test", "Popup test", "GuildDB popup test from " .. player .. ".", "Interface/Icons/INV_Letter_15")
        print("GuildDB: Popup test sent to online GuildDB users.")
        return
    end

    local level = tonumber(selected:match("^level(%d+)$"))
    if level and (level == 10 or level == 20 or level == 30 or level == 40 or level == 50 or level == 60) then
        GD:ShowPopout("Level milestone", "Level " .. level .. " reached!", player .. " reached level " .. level .. ".", "Interface/Icons/Achievement_Level_" .. level)
        return
    end

    local profession = tonumber(selected:match("^profession(%d+)$"))
    if profession and (profession == 150 or profession == 225 or profession == 300) then
        GD:ShowPopout("Profession milestone", profession .. " skill reached!", player .. " reached " .. profession .. " skill in a profession.", "Interface/Icons/Trade_BlackSmithing")
        return
    end

    print("GuildDB: use /gd popout guild, /gd popout pvp, /gd popout level10/20/30/40/50/60, or /gd popout profession150/225/300.")
end)

GD:RegisterCommand("testpopout", function(rest)
    if not GD:CanManage() then
        print("GuildDB: Only the guild leader or rank 1 can broadcast milestone popup tests.")
        return
    end
    local kind = tostring(rest or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    if kind == "level" then
        broadcastMilestone("L", 60, nil, true)
        print("GuildDB: Level milestone popup test sent to online GuildDB users.")
    elseif kind == "profession" then
        broadcastMilestone("P", 300, "Alchemy", true)
        print("GuildDB: Profession milestone popup test sent to online GuildDB users.")
    else
        print("GuildDB: use /gd testpopout level or /gd testpopout profession.")
    end
end)
