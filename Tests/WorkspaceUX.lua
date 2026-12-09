-- Run from the addon root: lua Tests/WorkspaceUX.lua
local GD = {}
assert(loadfile("UI/Motion.lua"))("GuildDB",GD)
local reduced=false
function GD:GetSetting(name) return name=="reduceMotion" and reduced end
local panel={alpha=1,hooks={}}
function panel:SetAlpha(value) self.alpha=value end
function panel:HookScript(event, fn) self.hooks[event]=fn end
function panel:CreateAnimationGroup()
    self.created=(self.created or 0)+1
    local group={scripts={}}
    function group:CreateAnimation()
        return {SetFromAlpha=function() end,SetToAlpha=function() end,SetDuration=function() end,SetOrder=function() end}
    end
    function group:SetScript(event,fn) self.scripts[event]=fn end
    function group:Play() self.playing=true end
    function group:Stop() self.playing=false;if self.scripts.OnStop then self.scripts.OnStop() end end
    return group
end
GD:FadeIn(panel)
assert(panel.alpha==0 and panel.GuildDBFade.playing and panel.created==1)
panel.GuildDBFade.scripts.OnFinished();assert(panel.alpha==1)
GD:FadeIn(panel);assert(panel.created==1,"Reuse animation groups")
panel.hooks.OnHide();assert(panel.alpha==1 and not panel.GuildDBFade.playing)
reduced=true
GD:FadeIn(panel);assert(panel.alpha==1 and not panel.GuildDBFade.playing)
print("Workspace motion passed: animation reuse, hide cleanup, and reduced motion.")
