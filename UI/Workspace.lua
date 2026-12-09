-- GuildDB's room navigation. Existing feature IDs and renderers stay intact.
local _, GD = ...
-- Text-sized navigation, independent of the larger action-button theme.
local function navButton(parent, pill)
    local button = CreateFrame("Button", nil, parent)
    button.caption = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    button.caption:SetPoint("CENTER")
    button.caption:SetWordWrap(false)
    button.fill = {}
    for i = 1, 3 do
        button.fill[i] = button:CreateTexture(nil, "BACKGROUND")
        button.fill[i]:SetTexture(i == 2 and "Interface/Buttons/WHITE8X8" or "Interface/AddOns/GuildDB/Assets/NavCircle")
    end
    button.rule = button:CreateTexture(nil, "ARTWORK")
    button.rule:SetPoint("BOTTOMLEFT")
    button.rule:SetPoint("BOTTOMRIGHT")
    button.rule:SetHeight(1)
    function button:Paint()
        local selected, hover = self.selected, self.hover
        local colors = GD:GetAppearanceColors()
        local text = (selected or hover) and colors.text or colors.muted
        local strength = selected and (pill and 0.90 or 0.72) or 0.20
        local base, accent = colors.alternate, colors.accent
        local r, g, b = base[1] + (accent[1] - base[1]) * strength,
            base[2] + (accent[2] - base[2]) * strength,
            base[3] + (accent[3] - base[3]) * strength
        if selected and GD.GetContrastText then self.caption:SetTextColor(GD:GetContrastText(r, g, b))
        else self.caption:SetTextColor(text[1], text[2], text[3]) end
        local height = pill and 24 or 30
        for i, strip in ipairs(self.fill) do
            strip:ClearAllPoints()
            if i == 2 then
                strip:SetPoint("TOPLEFT", height / 2, 0)
                strip:SetPoint("BOTTOMRIGHT", -height / 2, 0)
            else
                strip:SetSize(height, height)
                strip:SetPoint(i == 1 and "LEFT" or "RIGHT", 0, 0)
            end
            strip:SetVertexColor(r, g, b, (selected or hover) and 1 or 0)
        end
        self.rule:Hide()
    end
    function button:SetCaption(text, selected)
        self.caption:SetText(text)
        self.selected = selected
        self:SetSize(math.max(58, self.caption:GetStringWidth() + 26), pill and 24 or 30)
        self:Paint()
    end
    button:SetScript("OnEnter", function(self) self.hover = true; self:Paint() end)
    button:SetScript("OnLeave", function(self) self.hover = nil; self:Paint() end)
    return button
end
local rooms = {
    { "Guild Hall", "Home", "Chat", "Guild Info", "Polls" },
    { "Members", "Roster" },
    { "Raids & Loot", "Events", "DKP" },
    { "Artisan's Corner", "Crafters", "Requests" },
    { "Guild Legacy", "Guild Achievements", "Analytics", "PvP" },
    { "Officers", "Recruitment" },
    { "Settings", "Settings" },
}
local function available(tab)
    if tab == "Recruitment" and not GD:CanManage() then return false end
    for _, name in ipairs(GD.tabs) do
        if name == tab then return tab == "Settings" or GD:GetSetting("feature:" .. tab) ~= false end
    end
    return false
end
function GD:RefreshWorkspaceNavigation(frame)
    local function selectInfo(section)
        if frame.guildInfo and frame.guildInfo.editing and section ~= (GD.guildInfoSection or "info") then
            frame.guildInfo.note:SetText("Save or cancel your changes before switching pages.")
            return
        end
        GD.guildInfoSection, GD.activeTab = section, "Guild Info"
        GD:RefreshUI()
    end
    local colors = self:GetAppearanceColors()
    if frame.navigationBackground then frame.navigationBackground:SetColorTexture(unpack(colors.panel)) end
    for _, rule in ipairs(frame.navigationRules or {}) do
        rule:SetColorTexture(colors.border[1], colors.border[2], colors.border[3], 0.65)
    end
    frame.roomButtons = frame.roomButtons or {}
    frame.roomMemory = frame.roomMemory or {}
    local current
    for _, room in ipairs(rooms) do
        for i = 2, #room do if room[i] == self.activeTab then current = room end end
    end
    current = current or rooms[1]
    frame.roomMemory[current[1]] = self.activeTab
    local visibleRooms = {}
    for _, room in ipairs(rooms) do
        local first, unread
        for i = 2, #room do
            if available(room[i]) then
                first = first or room[i]
                unread = unread or (self.GetTabUnreadCount and self:GetTabUnreadCount(room[i]) > 0)
            end
        end
        local button = frame.roomButtons[room[1]]
        if first and not button then
            button = navButton(frame, false)
            frame.roomButtons[room[1]] = button
            button:SetScript("OnClick", function()
                local target = frame.roomMemory[room[1]]
                if not target or not available(target) then
                    for i = 2, #room do if available(room[i]) then target = room[i]; break end end
                end
                GD.activeTab, GD.selectedSection = target, nil
                GD:RefreshUI()
            end)
        end
        if button then
            button:SetShown(first ~= nil)
            if first then
                button:SetCaption(room[1] .. (unread and " *" or ""), room == current)
                visibleRooms[#visibleRooms + 1] = button
            end
        end
    end
    local x = 16
    for _, button in ipairs(visibleRooms) do
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", x, -76)
        x = x + button:GetWidth() + 4
    end
    for _, button in pairs(frame.tabButtons) do button:Hide() end
    for _, button in ipairs(frame.workshopButtons or {}) do button:Hide() end
    for _, button in pairs(frame.compactSubtabs or {}) do button:Hide() end
    if frame.rulesShortcut then frame.rulesShortcut:Hide() end
    frame.compactSubtabs = frame.compactSubtabs or {}
    local subtabs = {}
    for i = 2, #current do
        local tab = current[i]
        if available(tab) and (current[1] ~= "Artisan's Corner" or tab ~= "Requests") then
            local button = frame.compactSubtabs[tab]
            if not button then
                button = navButton(frame, true)
                button:SetScript("OnClick", function()
                    if tab == "Guild Info" then selectInfo("info"); return end
                    local original = frame.tabButtons[tab]
                    if original then original:GetScript("OnClick")() end
                end)
                frame.compactSubtabs[tab] = button
            end
            local captions = { Events = "Calendar", Announcements = "Notices", ["Guild Achievements"] = "Achievements", ["Member Board"] = "Board", ["Guild Wall"] = "Wall", ["Guild Info"] = "About" }
            local label = captions[tab] or tab
            local unread = self.GetTabUnreadCount and self:GetTabUnreadCount(tab, tab == "Guild Info" and "info" or nil) > 0
            button:SetCaption(label .. (unread and " *" or ""), tab == self.activeTab and (tab ~= "Guild Info" or self.guildInfoSection ~= "rules"))
            subtabs[#subtabs + 1] = button
            if tab == "Guild Info" then
                if not frame.rulesShortcut then
                    frame.rulesShortcut = navButton(frame, true)
                    frame.rulesShortcut:SetScript("OnClick", function() selectInfo("rules") end)
                end
                local newRules = self.GetTabUnreadCount and self:GetTabUnreadCount("Guild Info", "rules") > 0
                frame.rulesShortcut:SetCaption("Rules" .. (newRules and " *" or ""), self.activeTab == "Guild Info" and self.guildInfoSection == "rules")
                subtabs[#subtabs + 1] = frame.rulesShortcut
            end
        end
    end
    if current[1] == "Artisan's Corner" and available("Requests") then
        frame.tabButtons.Requests:Hide()
        frame.workshopButtons = frame.workshopButtons or {}
        for i, label in ipairs({ "Crafting", "Looking For" }) do
            local button = frame.workshopButtons[i]
            if not button then
                button = navButton(frame, true)
                button:SetScript("OnClick", function()
                    GD.workshopView, GD.activeTab = label, "Requests"
                    GD:RefreshUI()
                end)
                frame.workshopButtons[i] = button
            end
            button:SetCaption(label, self.activeTab == "Requests" and (self.workshopView or "Crafting") == label)
            button:Show()
        end
        for _, button in ipairs(frame.workshopButtons) do subtabs[#subtabs + 1] = button end
    end
    -- One quiet secondary row immediately under the larger room buttons.
    -- Reparent legacy navigation buttons so no hidden rail owns the controls.
    x = 16
    for _, button in ipairs(subtabs) do
        button:SetParent(frame)
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -113)
        x = x + button:GetWidth() + 6
        button:Show()
    end
    local festive = self:GetSetting("christmasEffects") ~= false
    if frame.christmasLights then frame.christmasLights:SetShown(festive) end
    if frame.snow then frame.snow:SetShown(festive and self:GetSetting("winterSnow") ~= false) end
end

-- A small string of lights below the header; no changes to the chosen UI palette.
local function createChristmasLights(frame)
    local lights = CreateFrame("Frame", nil, frame)
    lights:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -65)
    lights:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -12, -65)
    lights:SetHeight(8)
    lights:SetFrameLevel(frame:GetFrameLevel() + 5)
    lights:EnableMouse(false)
    lights:EnableMouseWheel(false)
    local cable = lights:CreateTexture(nil, "BACKGROUND")
    cable:SetPoint("TOPLEFT")
    cable:SetPoint("TOPRIGHT")
    cable:SetHeight(1)
    cable:SetColorTexture(0.16, 0.30, 0.25, 0.8)
    lights.bulbs = {}
    local colors = { { 0.96, 0.27, 0.32 }, { 0.28, 0.85, 0.52 }, { 1, 0.86, 0.57 }, { 0.65, 0.84, 1 } }
    for i = 1, 36 do
        local color = colors[(i - 1) % #colors + 1]
        local glow = lights:CreateTexture(nil, "ARTWORK")
        glow:SetTexture("Interface/AddOns/GuildDB/Assets/NavCircle")
        glow:SetSize(11, 11)
        glow:SetVertexColor(color[1], color[2], color[3], 0.12)
        local bulb = lights:CreateTexture(nil, "OVERLAY")
        bulb:SetTexture("Interface/AddOns/GuildDB/Assets/NavCircle")
        bulb:SetSize(4, 6)
        bulb:SetVertexColor(color[1], color[2], color[3], 1)
        glow:SetPoint("CENTER", bulb, "CENTER")
        lights.bulbs[i] = { bulb = bulb, glow = glow }
    end
    local function layout()
        local width = math.max(1, lights:GetWidth() - 8)
        for i, entry in ipairs(lights.bulbs) do
            entry.bulb:ClearAllPoints()
            entry.bulb:SetPoint("TOP", lights, "TOPLEFT", 4 + (i - 1) * width / (#lights.bulbs - 1), -1)
        end
    end
    lights:HookScript("OnSizeChanged", layout)
    lights:HookScript("OnShow", layout)
    layout()
    local phase, pending = 0, 0
    lights:SetScript("OnUpdate", function(_, elapsed)
        pending = pending + elapsed
        if pending < 0.1 then return end
        phase = (phase + pending * 0.8) % (math.pi * 2)
        pending = 0
        local still = GD:GetSetting("reduceMotion")
        for i, entry in ipairs(lights.bulbs) do
            local brightness = still and 1 or (0.80 + 0.20 * math.sin(phase + i * 0.65))
            entry.bulb:SetAlpha(brightness)
            entry.glow:SetAlpha(brightness)
        end
    end)
    lights:SetShown(GD:GetSetting("christmasEffects") ~= false)
    frame.christmasLights = lights
end

function GD:SetupWorkspace(frame)
    if frame.workspaceReady then return end
    frame.workspaceReady = true
    frame.sidebar:Hide()
    frame.navTitle:Hide()
    frame.navigationBackground = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
    frame.navigationBackground:SetPoint("TOPLEFT", 1, -72)
    frame.navigationBackground:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", -1, -144)
    local colors = self:GetAppearanceColors()
    frame.navigationBackground:SetColorTexture(unpack(colors.panel))
    frame.navigationRules = {}
    for _, y in ipairs({ -107, -144 }) do
        local rule = frame:CreateTexture(nil, "ARTWORK")
        rule:SetPoint("TOPLEFT", 1, y)
        rule:SetPoint("TOPRIGHT", -1, y)
        rule:SetHeight(1)
        rule:SetColorTexture(colors.border[1], colors.border[2], colors.border[3], 0.65)
        frame.navigationRules[#frame.navigationRules + 1] = rule
    end
    frame:SetClampedToScreen(true)
    frame:SetResizable(true)
    if frame.SetResizeBounds then frame:SetResizeBounds(1080, 680, 1800, 1200)
    elseif frame.SetMinResize then frame:SetMinResize(1080, 680); frame:SetMaxResize(1800, 1200) end
    frame:SetSize(self:GetSetting("windowWidth") or 1180, self:GetSetting("windowHeight") or 760)
    local grip = CreateFrame("Button", nil, frame)
    grip:SetPoint("BOTTOMRIGHT", -2, 2)
    grip:SetSize(24, 24)
    grip:SetNormalTexture("Interface/ChatFrame/UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface/ChatFrame/UI-ChatIM-SizeGrabber-Highlight")
    grip:SetScript("OnMouseDown", function(_, button)
        if button == "LeftButton" then frame:StartSizing("BOTTOMRIGHT"); frame.resizing = true end
    end)
    local function finish()
        if not frame.resizing then return end
        frame:StopMovingOrSizing()
        frame.resizing = nil
        GD:SetSetting("windowWidth", frame:GetWidth())
        GD:SetSetting("windowHeight", frame:GetHeight())
        GD:RefreshUI()
    end
    grip:SetScript("OnMouseUp", finish)
    frame:HookScript("OnHide", finish)
    frame:HookScript("OnSizeChanged", function()
        if not frame:IsShown() then return end
        if frame.resizing then frame.resizeLayoutPending = true
        else GD:QueueUIRefresh() end
    end)
    -- Reflow content during the drag without rebuilding every rendered frame.
    local resizeElapsed = 0
    frame:HookScript("OnUpdate", function(_, elapsed)
        if not frame.resizeLayoutPending then return end
        resizeElapsed = resizeElapsed + elapsed
        if resizeElapsed < 0.1 then return end
        resizeElapsed = 0
        frame.resizeLayoutPending = nil
        GD:QueueUIRefresh()
    end)
    frame:HookScript("OnShow", function() GD:RefreshUI() end)
    frame.resizeGrip = grip
    createChristmasLights(frame)
    -- Bounded, reusable texture pool, 20 Hz, no timers while the window is hidden.
    local snow = CreateFrame("Frame", nil, frame)
    snow:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
    snow:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
    -- A single clipped, click-through layer above the content cards.
    snow:SetFrameLevel(frame:GetFrameLevel() + 60)
    snow:SetFrameStrata(frame:GetFrameStrata())
    snow:SetAlpha(1)
    snow:EnableMouse(false)
    snow:EnableMouseWheel(false)
    if snow.SetClipsChildren then snow:SetClipsChildren(true) end
    snow.flakes = {}
    for i = 1, 80 do
        local texture = snow:CreateTexture(nil, "OVERLAY")
        local size = 2.5 + math.random() * 2
        texture:SetSize(size, size)
        texture:SetTexture("Interface/AddOns/GuildDB/Assets/NavCircle")
        texture:SetVertexColor(0.90, 0.96, 1, 0.45 + math.random() * 0.30)
        snow.flakes[i] = { texture = texture, x = math.random(), y = math.random(), speed = 22 + math.random() * 20, drift = (math.random() - 0.5) * 10 }
    end
    local function placeFlakes()
        local w, h = math.max(1, snow:GetWidth() - 6), math.max(1, snow:GetHeight() - 6)
        snow:SetFrameStrata(frame:GetFrameStrata())
        snow:SetFrameLevel(frame:GetFrameLevel() + 60)
        snow:SetAlpha(1)
        for _, flake in ipairs(snow.flakes) do
            flake.texture:SetPoint("TOPLEFT", snow, "TOPLEFT", flake.x * w, -flake.y * h)
        end
    end
    snow:HookScript("OnShow", placeFlakes)
    snow:HookScript("OnSizeChanged", placeFlakes)
    placeFlakes()
    local elapsedTotal = 0
    snow:SetScript("OnUpdate", function(layer, elapsed)
        elapsedTotal = elapsedTotal + elapsed
        if elapsedTotal < 0.05 then return end
        local dt = math.min(elapsedTotal, 0.15)
        elapsedTotal = 0
        local w, h = layer:GetWidth(), math.max(1, layer:GetHeight())
        if layer:GetFrameLevel() ~= frame:GetFrameLevel() + 60 then layer:SetFrameLevel(frame:GetFrameLevel() + 60) end
        for _, flake in ipairs(layer.flakes) do
            flake.y = (flake.y + dt * flake.speed / h) % 1
            flake.x = (flake.x + dt * flake.drift / math.max(1, w)) % 1
            flake.texture:SetPoint("TOPLEFT", layer, "TOPLEFT", flake.x * math.max(1, w - 6), -flake.y * math.max(1, h - 6))
        end
    end)
    frame.snow = snow
    snow:SetShown(self:GetSetting("christmasEffects") ~= false and self:GetSetting("winterSnow") ~= false)
end

-- Session-only override: never replace or persist the player's actual key binding.
local bindingOwner = CreateFrame("Frame")
local toggle = CreateFrame("Button", "GuildDBToggleButton", UIParent)
toggle:SetScript("OnClick", function()
    if GD.frame and GD.frame:IsShown() then GD.frame:Hide() else GD:Open() end
end)
function GD:RefreshGuildKey()
    if InCombatLockdown and InCombatLockdown() then return end
    ClearOverrideBindings(bindingOwner)
    if self:GetSetting("guildKey") ~= false then
        SetOverrideBindingClick(bindingOwner, true, "J", "GuildDBToggleButton", "LeftButton")
    end
end
for _, event in ipairs({ "PLAYER_LOGIN", "PLAYER_REGEN_ENABLED", "UPDATE_BINDINGS" }) do
    bindingOwner:RegisterEvent(event)
end
bindingOwner:SetScript("OnEvent", function() GD:RefreshGuildKey() end)
