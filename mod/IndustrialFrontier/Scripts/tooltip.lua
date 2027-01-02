local L=dofile(debug.getinfo(1,"S").source:sub(2):match("(.*[/\\])").."language.lua")
-- Use the game's UniversalTooltipWidget and its mapped interaction glyph.
local H={}
local function valid(o)return o and o:IsValid() end
local function display(tip,title,subtitle,action,progress,press)
  local d=tip.DefaultDisplayData
  tip:SetTooltipTitle(FText(title))
  d.SubTitle=FText(subtitle)
  d.Description=FText("")
  local prompts={}
  if action then
    prompts[1]={ActionName=FName("Use"),MappedActionName=FName("None"),AxisName=FName("None"),
      AxisScale=1,IsAxisInput=false,DisplayName=FText(action),InteractionType=press and 1 or 0,HoldAnimationProgress=progress or 0}
  end
  d.InteractionPrompts=prompts
  tip:SetupTooltipForCurrentDisplaySettings()
end
-- Keep the physical actor's own tooltip, focus and icon. Update only when
-- its wiring changes. The game positions the widget at render frequency.
function H.modules(u,pins)
  local keep={}
  for id,p in pairs(pins) do
    local old=u.modules and u.modules[id]
    local tip=old and old.tip
    if not valid(tip) then tip=p.actor:GetComponentByClass(StaticFindObject("/Script/Astro.TooltipComponent")) end
    if valid(tip) then
      local text=p.status or L("Connect platforms","Подключите платформы")
      if not old or old.text~=text or old.ready~=p.ready then
        display(tip,L("CONVEYOR","КОНВЕЙЕР"),text,p.ready and L("Build conveyor","Построить конвейер"),0,true)
      end
      keep[id]={tip=tip,text=text,ready=p.ready}
      p.tip=tip
    end
  end
  u.modules=keep
end
function H.routers(devices)
  for _,p in pairs(devices or {}) do
    if p.router and valid(p.actor) and p.promptOpen~=p.open then
      local tip=p.actor:GetComponentByClass(StaticFindObject("/Script/Astro.TooltipComponent"))
      if valid(tip) then
        local title=({[2]=L("Splitter","Разъединитель"),[3]=L("Merger","Соединитель"),
          [4]=L("Programmable Router","Программируемый")})[p.index]
        local info=p.program and L("Purple · filters   /   Cyan · samples   /   Blue · buffer",
          "Фиолетовый · фильтры   /   Бирюзовый · образцы   /   Синий · буфер")
          or L("Buffer   /   2 slots","Буфер   /   2 ячейки")
        display(tip,title,info,p.open and L("Close panel","Закрыть панель") or L("Open panel","Открыть панель"))
        p.promptOpen=p.open
      end
    end
  end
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
  local span=t.anchor or (view.spans and view.spans[t.key])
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
  local text=t.title..t.detail..(t.action or "")..tostring(t.locked)
  if text~=u.tipText then
    display(tip,t.title,t.detail,not t.locked and t.action,t.progress)
    u.tipText=text
    tip:SetHasFocus(true);tip:SetDesiredTooltipState(2)
  elseif not t.locked and t.progress~=u.lastProgress then
    local prompts=tip.DefaultDisplayData.InteractionPrompts
    if #prompts>0 then prompts[1].HoldAnimationProgress=t.progress end
  end
  u.lastProgress=t.progress
end
return H
