-- Short, native UI fades. No polling or background animation timers.
local _, GD = ...
function GD:FadeIn(panel)
    if not panel or not panel.CreateAnimationGroup then return end
    if self:GetSetting("reduceMotion") then
        if panel.GuildDBFade then panel.GuildDBFade:Stop() end
        panel:SetAlpha(1)
        return
    end
    local group = panel.GuildDBFade
    if not group then
        group = panel:CreateAnimationGroup()
        local fade = group:CreateAnimation("Alpha")
        fade:SetFromAlpha(0)
        fade:SetToAlpha(1)
        fade:SetDuration(0.14)
        fade:SetOrder(1)
        local function finish() panel:SetAlpha(1) end
        group:SetScript("OnFinished", finish)
        group:SetScript("OnStop", finish)
        panel:HookScript("OnHide", function() group:Stop(); panel:SetAlpha(1) end)
        panel.GuildDBFade = group
    end
    group:Stop()
    panel:SetAlpha(0)
    group:Play()
end
