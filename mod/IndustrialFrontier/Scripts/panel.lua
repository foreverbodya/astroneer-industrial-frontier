-- Native UMG overlay on the local player's existing play canvas.
local M={}
local function valid(x) return x and x:IsValid() end
local function rgb(r,g,b,a) return {R=r,G=g,B=b,A=a or 1} end
local navy=rgb(.008,.025,.06,.97)
local paper=rgb(.96,.985,1)
local blue=rgb(.018,.19,.57)
local light=rgb(.49,.69,.88)
local dark=rgb(.026,.07,.14)
local mint=rgb(.027,.91,.72)
local orange=rgb(1,.56,.11)
local function color(t,c)
  t:SetColorAndOpacity({SpecifiedColor=c,ColorUseRule=0})
end
local function owner(pc)
  local best
  for _,o in ipairs(FindAllOf("PlayWidgetInstance_C") or {}) do
    if valid(o) and o:IsInViewport() and o:GetVisibility()~=1 and o:GetVisibility()~=2 then
      local player=o:GetOwningPlayer()
      if valid(player) and player:GetAddress()==pc:GetAddress() and valid(o.WidgetTree.RootWidget) then best=o end
    end
  end
  return best
end
local function mount(u,pc)
  local o=owner(pc)
  if not o then return end
  local h={owner=o,widgets={},buttons={},texts={},colors={}}
  u.hud=h
  h.layout=StaticFindObject("/Script/UMG.Default__WidgetLayoutLibrary")
  local function add(parent,kind,x,y,width,height,z)
    local obj=StaticConstructObject(StaticFindObject("/Script/UMG."..kind),o.WidgetTree)
    local slot=parent:AddChildToCanvas(obj)
    slot:SetPosition({X=x,Y=y});slot:SetSize({X=width,Y=height});slot:SetZOrder(z or 1)
    obj:SetVisibility(kind=="CanvasPanel" and 4 or 3)
    return obj,slot
  end
  local view=h.layout:GetViewportSize(pc)
  local dpi=h.layout:GetViewportScale(pc)
  local root=add(o.WidgetTree.RootWidget,"CanvasPanel",0,0,view.X/dpi,view.Y/dpi,10000)
  h.root=root
  local function box(parent,x,y,w,height,c)
    local b=add(parent,"Image",x,y,w,height)
    b:SetColorAndOpacity(c);return b
  end
  local function label(parent,key,x,y,width,height,size,c,text,align)
    local t=add(parent,"TextBlock",x,y,width,height,4)
    t.Font.Size=size
    t:SetFont(t.Font)
    t:SetJustification(align or 0)
    color(t,c);t:SetText(FText(text or ""))
    h.widgets[key]=t
  end
  local function action(parent,x,y,w,height,key)
    local button=add(parent,"Button",x,y,w,height,8)
    button:SetRenderOpacity(.005);button:SetVisibility(0)
    h.buttons[#h.buttons+1]={object=button,key=key}
  end
  h.hint=add(root,"CanvasPanel",38,168,315,50,5)
  box(h.hint,0,0,308,50,navy)
  box(h.hint,0,0,5,50,mint)
  label(h.hint,"hint",19,9,285,38,18,paper,"F6    Монтаж конвейера")
  action(h.hint,0,0,308,50,"toggle")
  local page=add(root,"CanvasPanel",38,130,496,584,5)
  h.page=page
  box(page,0,0,496,584,navy)
  box(page,0,0,496,5,mint)
  label(page,"brand",24,23,385,29,14,mint,"INDUSTRIAL FRONTIER    /    0.6")
  label(page,"heading",23,50,405,54,30,paper,"Конвейер")
  box(page,407,23,65,41,dark)
  label(page,"close",407,29,65,35,17,paper,"F6",1)
  action(page,407,23,65,41,"toggle")
  h.tabs={}
  for i=1,3 do
    local x=24+(i-1)*153
    h.tabs[i]=box(page,x,113,142,72,dark)
    label(page,"mk"..i,x,119,142,35,19,paper,"MK."..i,1)
    label(page,"speed"..i,x,152,142,29,14,paper,({"60","120","270"})[i].." ед/мин",1)
    action(page,x,113,142,72,"mk"..i)
  end
  label(page,"guide",24,199,449,35,16,light,"F9   Уровень           F8   Сменить склад")
  action(page,24,191,185,42,"tier")
  action(page,214,191,255,42,"next")
  box(page,24,235,448,2,dark)
  label(page,"step",24,249,449,40,22,paper)
  label(page,"summary",24,293,456,37,17,light)
  label(page,"status",24,339,463,67,16,mint)
  h.primary=box(page,24,392,448,60,mint)
  label(page,"accept",24,405,448,44,20,navy,"",1)
  action(page,24,392,448,60,"accept")
  label(page,"back",24,467,449,34,16,light)
  action(page,24,456,448,49,"back")
  box(page,24,509,448,54,dark)
  label(page,"kit",35,520,426,35,16,paper,"",1)
  action(page,24,509,448,54,"kit")
  local card,pos=add(root,"CanvasPanel",0,0,366,147,8)
  h.card=card;h.cardPos=pos;card:SetVisibility(1)
  local white=rgb(1,1,1,.98)
  local sky=rgb(.002,.38,.9)
  box(card,0,0,366,144,white)
  box(card,0,0,7,144,sky)
  label(card,"title",23,10,335,36,21,navy)
  label(card,"detail",24,47,334,32,15,rgb(.13,.21,.27))
  box(card,7,83,359,61,sky)
  box(card,23,95,38,37,white)
  label(card,"key",23,96,38,38,19,sky,"F",1)
  label(card,"use",76,98,286,40,17,white)
  h.badges={}
  for i,c in ipairs({mint,orange}) do
    local b,slot=add(root,"CanvasPanel",0,0,148,48,3)
    h.badges[i]={panel=b,slot=slot}
    box(b,0,0,148,44,navy);box(b,0,41,148,4,c)
    label(b,"badge"..i,0,6,148,36,19,c,"",1)
  end
  return h
end
function M.clear(u)
  if u and valid(u.suppressed) then u.suppressed:SetRenderOpacity(1) end
  if u and u.hud and valid(u.hud.root) then u.hud.root:RemoveFromParent() end
  if u then u.hud=nil end
end
local function set(h,key,text)
  if h.texts[key]~=text then
    h.widgets[key]:SetText(FText(text));h.texts[key]=text
  end
end
local function badge(h,pc,i,p,letter)
  local b=h.badges[i]
  if p then
    local pos={X=p.pos.X+p.up.X*290,Y=p.pos.Y+p.up.Y*290,Z=p.pos.Z+p.up.Z*290}
    local screen={}
    if pc:ProjectWorldLocationToScreen(pos,screen,false) then
      local dpi=h.layout:GetViewportScale(pc)
      b.slot:SetPosition({X=screen.X/dpi-74,Y=screen.Y/dpi-45})
      set(h,"badge"..i,("%s   %.1f м"):format(letter,p.dist/100))
      b.panel:SetVisibility(3)
      return
    end
  end
  b.panel:SetVisibility(1)
end
function M.draw(u,pc,now)
  local h=u.hud
  if not h or not valid(h.root) or not valid(h.owner) or not h.owner:IsInViewport() then
    if now<(u.retry or -1) then return end
    u.retry=now+1;M.clear(u);h=mount(u,pc)
    if not h then return end
    u.welcome=now+16
  end
  if h.open~=u.open then
    h.open=u.open
    h.page:SetVisibility(u.open and 4 or 1)
    if not u.open then
      for _,b in ipairs(h.badges) do b.panel:SetVisibility(1) end
    end
  end
  u.hint=not u.open and now<u.welcome
  local t=u.hover
  local visible=false
  if t and not u.open then
    local s={}
    if pc:ProjectWorldLocationToScreen(t.pos,s,false) then
      local dpi=h.layout:GetViewportScale(pc)
      local view=h.layout:GetViewportSize(pc)
      local x,y=s.X/dpi,s.Y/dpi
      local w,ht=view.X/dpi,view.Y/dpi
      if x>=0 and x<=w and y>=0 and y<=ht then
        h.cardPos:SetPosition({X=math.max(10,x+425<w and x+49 or x-411),Y=math.max(10,math.min(ht-158,y-167))})
        set(h,"title",t.title);set(h,"detail",t.detail);set(h,"use",t.action)
        set(h,"key",t.locked and "–" or "F")
        visible=true;u.hint=false
      end
    end
  end
  h.card:SetVisibility(visible and 3 or 1)
  local native
  if visible and t.key=="kit" and u.kit and valid(u.kit.actor) then
    local tip=u.kit.actor.TooltipComponent
    if valid(tip) and tip:GetHasFocus() and valid(tip.ToolTipWidget) then native=tip.ToolTipWidget end
  end
  if valid(u.suppressed) and (not native or native:GetAddress()~=u.suppressed:GetAddress()) then
    u.suppressed:SetRenderOpacity(1)
  end
  u.suppressed=native
  if native then native:SetRenderOpacity(0) end
  h.hint:SetVisibility(u.hint and 4 or 1)
  if not u.open then return end
  local k=u.kit
  set(h,"kit",k and k.inBag and ("Монтажник   /   ячейка "..k.index.."   /   Q → F") or
    k and k.pending and "Запрос отправлен…" or "F5    Получить монтажник в рюкзак")
  local target=u.target
  local src=u.src
  if h.tier~=u.tier then
    h.tier=u.tier
    for i,tab in ipairs(h.tabs) do tab:SetColorAndOpacity(i==u.tier and blue or dark) end
  end
  set(h,"step",src and "02    Куда доставлять?" or "01    Откуда забирать?")
  local info="Установите средний склад на платформу"
  if target then
    info=("Склад %d / %d    ·    %.1f м от вас"):format(u.index,#u.list,target.dist/100)
  end
  set(h,"summary",u.summary or info)
  set(h,"status",u.notice or u.status)
  color(h.widgets.status,u.warning and not u.notice and orange or mint)
  h.primary:SetColorAndOpacity(u.ready and mint or dark)
  color(h.widgets.accept,u.ready and navy or light)
  set(h,"accept",u.removing and "F7    Снять линию" or src and "F7    Построить" or "F7    Выбрать склад")
  set(h,"back",u.removing and "F10    Отмена" or src and "F10    Вернуться к началу" or target and target.pair and "F10    Демонтировать линию" or "F10    Выйти")
  badge(h,pc,1,src or target,"A")
  badge(h,pc,2,src and target or nil,"Б")
end
function M.click(u)
  local h=u.hud
  if not h or not valid(h.root) then return end
  for _,b in ipairs(h.buttons) do
    if valid(b.object) then
      local pressed=b.object:IsPressed()
      local changed=pressed and not b.down
      b.down=pressed
      if changed then return b.key end
    end
  end
end
return M
