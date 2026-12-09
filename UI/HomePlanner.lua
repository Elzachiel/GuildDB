-- A compact forward-looking card, alongside the guild's message of the day.
local _, GD = ...
function GD:BuildHomePlanner(home)
    local panel = CreateFrame("Frame", nil, home, "BackdropTemplate")
    panel:SetBackdrop({ bgFile = "Interface/Buttons/WHITE8X8", edgeFile = "Interface/Buttons/WHITE8X8", edgeSize = 1 })
    panel:SetPoint("TOPRIGHT", -16, -16)
    panel:SetSize(350, 150)
    panel.title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    panel.title:SetPoint("TOPLEFT", 14, -14)
    panel.title:SetPoint("TOPRIGHT", -14, -14)
    panel.title:SetJustifyH("LEFT")
    panel.title:SetText("Coming up")
    panel.event = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    panel.event:SetPoint("TOPLEFT", 14, -44)
    panel.event:SetPoint("TOPRIGHT", -14, -44)
    panel.event:SetHeight(34)
    panel.event:SetJustifyH("LEFT")
    panel.event:SetJustifyV("TOP")
    panel.groups = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    panel.groups:SetPoint("TOPLEFT", 14, -82)
    panel.groups:SetPoint("TOPRIGHT", -14, -82)
    panel.groups:SetHeight(16)
    panel.groups:SetJustifyH("LEFT")
    panel.groups:SetWordWrap(false)
    local function action(caption, x, callback)
        local item = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
        item:SetPoint("BOTTOMLEFT", x, 12)
        item:SetSize(100, 26)
        item:SetText(caption)
        item.GuildDBTextOnly = true
        item:SetScript("OnClick", callback)
        return item
    end
    panel.calendar = action("Calendar", 14, function() GD.activeTab = "Events"; GD:RefreshUI() end)
    panel.findGroup = action("Find a group", 122, function()
        GD.workshopView, GD.activeTab = "Looking For", "Requests"
        GD:RefreshUI()
    end)
    home.planner = panel
end

function GD:RefreshHomePlanner(home)
    if not home.planner then self:BuildHomePlanner(home) end
    local panel, colors = home.planner, self:GetAppearanceColors()
    local calendar, groups = self:GetSetting("feature:Events") ~= false, self:GetSetting("feature:Requests") ~= false
    self:StyleSurface(panel)
    panel.title:SetTextColor(unpack(colors.text))
    panel.event:SetTextColor(unpack(colors.text))
    panel.groups:SetTextColor(unpack(colors.muted))
    local upcoming
    for _, event in ipairs(calendar and self:GetUpcomingEvents() or {}) do
        if not event.preview and event.at >= time() then upcoming = event; break end
    end
    panel.event:SetText(not self.bucket and "Join a guild to see what is planned."
        or not calendar and "The calendar is disabled by your guild."
        or upcoming and (date("%a %b %d, %H:%M", upcoming.at) .. "\n" .. self:Display(upcoming.title))
        or "A clear calendar. Time to plan the next adventure.")
    local requests = groups and self:GetActiveLookingRequests() or {}
    panel.groups:SetText(not groups and "Group requests are disabled."
        or #requests > 0 and (#requests .. " open group request(s) / " .. self:Display(requests[1].activity))
        or "No open groups right now.")
    panel.calendar:SetEnabled(self.bucket ~= nil and calendar)
    panel.findGroup:SetEnabled(self.bucket ~= nil and groups)
    self:StyleButton(panel.calendar)
    self:StyleButton(panel.findGroup, #requests > 0 and "primary" or nil)
end
