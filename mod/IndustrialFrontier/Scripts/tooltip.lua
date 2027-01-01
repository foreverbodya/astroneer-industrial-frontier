-- Use the game's UniversalTooltipWidget and its mapped interaction glyph.
local H={}
local function valid(o)return o and o:IsValid() end
local function display(tip,title,subtitle,action)
  local d=tip.DefaultDisplayData
  tip:SetTooltipTitle(FText(title))
  d.SubTitle=FText(subtitle)
  d.Description=FText("")
  local prompts={}
  if action then
    prompts[1]={ActionName=FName("Use"),MappedActionName=FName("None"),AxisName=FName("None"),
      AxisScale=1,IsAxisInput=false,DisplayName=FText(action),InteractionType=1,HoldAnimationProgress=0}
  end
  d.InteractionPrompts=prompts
  tip:SetupTooltipForCurrentDisplaySettings()
end
function H.hide(u)
  if valid(u.tip) then
    u.tip:SetHasFocus(false);u.tip:SetDesiredTooltipState(0)
  end
  u.tip=nil;u.tipText=nil
end
function H.show(u,view)
  local t=u.hover
  if not t or u.open then H.hide(u);return end
  if t.key=="kit" then
    H.hide(u)
    local k=u.kit
    if valid(k.actor) and valid(k.actor.TooltipComponent) and not k.named then
      display(k.actor.TooltipComponent,t.title,t.detail,"ОТКРЫТЬ МЕНЮ")
      k.named=true
    end
    return
  end
  local span=view.spans[t.key]
  if not span or not valid(span.actor) then H.hide(u);return end
  if not valid(span.tip) then
    local item=StaticFindObject("/Game/Mods/IndustrialFrontier/IF_Roll_IT.IF_Roll_IT_C")
    if not valid(item) then H.hide(u);return end
    local tr=view.math:MakeTransform({X=0,Y=0,Z=0},{Roll=0,Pitch=0,Yaw=0},{X=1,Y=1,Z=1})
    span.pin=span.actor:AddComponentByClass(StaticFindObject("/Script/Engine.SceneComponent"),false,tr,false)
    span.tip=span.actor:AddComponentByClass(StaticFindObject("/Script/Astro.TooltipComponent"),false,tr,false)
    span.tip:SetCustomTooltipReferenceAnchor(span.pin)
    span.tip:SetupTooltipForItemType(item:GetCDO(),0,0)
  end
  local tip=span.tip
  if not valid(u.tip) or u.tip:GetAddress()~=tip:GetAddress() then H.hide(u);u.tip=tip end
  local p,o=t.pos,span.path.origin
  span.pin:K2_SetRelativeLocation({X=p.X-o.X,Y=p.Y-o.Y,Z=p.Z-o.Z},false,{},true)
  local text=t.title..t.detail..t.action
  if text~=u.tipText then
    display(tip,t.title,t.detail,not t.locked and t.action)
    u.tipText=text
    tip:SetHasFocus(true);tip:SetDesiredTooltipState(2)
  end
end
return H
