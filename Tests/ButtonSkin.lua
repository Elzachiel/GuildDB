-- Run from the addon root: lua Tests/ButtonSkin.lua
-- Reproduce native UIPanelButtonTemplate art being reset during OnShow.
local file=assert(io.open("UI/Main.lua","r"))
local source=file:read("*a");file:close()
local first=assert(source:find("function GD:StyleButton(",1,true))
local last=assert(source:find("function GD:StyleDropdown(",first,true))
local GD={}
function GD:GetAppearanceColors() return {border={.2,.25,.3}} end
local compile=loadstring or load
assert(compile("local GD=...;local themedButtons={};local GOLD={.2,.62,.98};local PANEL={.045,.055,.072};local PANEL_ALT={.075,.09,.115};"
    .. source:sub(first,last-1)))(GD)
local function texture()
    return {SetAllPoints=function() end,SetPoint=function() end,SetWidth=function() end,SetHeight=function() end,
        SetTexture=function(self,path) self.path=path end,
        SetVertexColor=function(self,r,g,b,a) self.r,self.g,self.b,self.a=r,g,b,a end,
        SetColorTexture=function() end, Hide=function(self) self.hidden=true end,
        GetObjectType=function() return "Texture" end}
end
local button={hooks={},Left=texture(),Middle=texture(),Right=texture()}
for _,state in ipairs({"Normal","Pushed","Highlight","Disabled"}) do
    button["Set"..state.."Texture"]=function(self,path)
        self[state]=self[state] or texture();self[state]:SetTexture(path)
    end
    button["Get"..state.."Texture"]=function(self) return self[state] end
end
function button:HookScript(event,fn) self.hooks[#self.hooks+1]=fn end
function button:CreateTexture() return texture() end
function button:SetNormalFontObject() end
function button:SetHighlightFontObject() end
function button:SetDisabledFontObject() end
function button:GetFontString() return nil end
function button:ShowNative()
    self:SetNormalTexture("NativeRedButton")
    self.Normal:SetVertexColor(1,0,0,1)
    self.Left.hidden,self.Middle.hidden,self.Right.hidden=false,false,false
    for _,hook in ipairs(self.hooks) do hook(self) end
end
for i=1,5 do GD:StyleButton(button,"primary") end
assert(#button.hooks==1,"Install exactly one OnShow skin hook")
button:ShowNative()
assert(button.Normal.path=="Interface/AddOns/GuildDB/Assets/MaterialButton")
assert(button.Normal.g>.45 and button.Normal.r<.2,"Replace native red with the selected accent")
assert(button.Left.hidden and button.Middle.hidden and button.Right.hidden)
GD:StyleButton(button)
button:ShowNative()
assert(button.Normal.r==.075 and button.Normal.g==.09,"Keep the current variant when reopening")
assert(#button.hooks==1)
print("Button skin passed: native red OnShow reset, template-piece cleanup, current-variant preservation, and hook deduplication.")
