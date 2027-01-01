-- Platform network builder. F2 switches back to editing old rack links.
local L={}
local desc={"РАЗВЕТВИТЕЛЬ","СОРТИРОВЩИК","МАРШРУТИЗАТОР","КОНТРОЛЛЕР"}
local function reset(u)
  u.from=nil;u.focus=nil;u.removing=nil;u.preview=nil;u.probe=nil;u.face=1;u.edge=nil;u.selected=nil
end
local function message(u,text,now)
  u.notice=text;u.untilTime=now+2.5
end
local function find(list,id)
  for i,node in ipairs(list) do if node.id==id then return i end end
end
local function splice(plan,remove,extra)
  local rows={}
  for i,r in ipairs(plan.records)do if remove~=i then rows[#rows+1]=r end end
  if extra then rows[#rows+1]=extra end
  return rows
end
local function preview(u,h,a,b,now)
  local N,T=h.N,h.R.track
  local options=N.options(a,b,T,h.cfg.range*100)
  local k=u.face or 1
  if k>#options then k=1 end
  u.face=k
  local pair=options[k]
  if not pair then return "Нет свободных встречных граней" end
  local f,g=pair.s,pair.t
  local c=u.probe
  if not c or c.a.id~=f.id or c.b.id~=g.id or not T.aligned(c.a,f) or not T.aligned(c.b,g) then
    local path,why=T.build(f,g,h.cfg.range*100)
    c={a=f,b=g,path=path,why=why,check=-1};u.probe=c
  end
  if not c.path then
    return ({gap="Грани ближе 1,4 м",range="Длина превышает лимит",grade="Склон круче 35°",planet="Нужна одна планета",
      bend="Тесный изгиб · попробуйте F3"})[c.why] or "Смените грань через F3"
  end
  if now>=c.check then c.clear=T.clear(c.path,function(x,y)return h.A.terrain(f,x,y)end);c.check=now+.65 end
  if not c.clear then return "Расчистите грунт под лентой" end
  local length=c.path.len
  local s={id=f.id,pos=f.pos,up=f.up,mode="belt",tier=u.tier,items={}}
  u.preview={s=s,t=g,len=length,path=c.path,key="preview"..u.tier,ghost=true}
  u.summary=("Грани %d → %d    /    %.2f м    /    F3   %d/%d"):format(f.code,g.code,length/100,k,#options)
  if a.modules>1 or b.modules>1 then return "Оставьте один распределитель на стол" end
  if not h.creative and h.cfg.priced then
    local ok,need=N.charge({[a]=a.balance,[b]=b.balance},a,b,length)
    if not ok then return "Добавьте катушки на концы   × "..need end
  end
  u.ready=true
  u.add={tier=u.tier,a=a.pos,b=b.pos,sa=f.code,sb=g.code}
  return ("Доставка за %.1f с   ·   %s"):format(length/(100*h.R.levels[u.tier].speed),c.path.straight and "прямая" or "изгиб")
end
function L.update(u,h,now,action)
  if action=="toggle" then reset(u);u.open=not u.open;u.notice=nil;action=nil end
  if not u.open then return end
  if u.notice and now>u.untilTime then u.notice=nil end
  local list,src={},nil
  for _,n in ipairs(h.nodes or {}) do
    if n.dist<3600 then
      if n.id==u.from then src=n else list[#list+1]=n end
    end
  end
  if u.from and not src then reset(u);message(u,"Первая платформа вне зоны",now);action=nil end
  local index=find(list,u.focus) or 1
  if action=="next" and #list>0 then
    index=index%#list+1;u.removing=nil;u.edge=nil;u.face=1;u.notice=nil
  end
  local p=list[index]
  if not p or u.focus~=p.id then u.edge=nil;u.removing=nil;u.face=1 end
  u.focus=p and p.id;u.index=index;u.list=list;u.src=src;u.target=p
  u.ready=false;u.preview=nil;u.summary=nil;u.add=nil;u.selected=nil
  if action=="tier" then u.tier=u.tier%3+1;u.notice=nil end
  if action and action:match("^mk[123]$") then u.tier=tonumber(action:sub(3));u.notice=nil end
  if action=="face" and src then u.face=(u.face or 1)+1;u.notice=nil end
  if not src and p and action=="lines" then
    local edges=p.edges
    u.edge=#edges>0 and ((u.edge or 0)%(#edges+1)+1) or nil
    if u.edge and u.edge>#edges then u.edge=nil end
    u.removing=nil;u.notice=nil
    if #edges==0 then message(u,"На столе нет сетевых линий",now) end
  end
  local f=p and u.edge and p.edges[u.edge]
  if not f then u.edge=nil;u.removing=nil end
  if not h.plan.write or h.plan.error then u.status="Схема недоступна для записи"
  elseif h.over then u.status="Превышен лимит складов"
  elseif not p then u.status=src and "Нужна ещё одна платформа" or "Нет платформ в радиусе 36 м"
  elseif f then
    u.selected=f
    local r=h.plan.records[f.pair]
    if u.removing and u.removing~=r then u.removing=nil end
    u.summary=("Линия %d/%d    ·    грань %d    ·    MK.%d"):format(u.edge,#p.edges,f.code,f.tier)
    u.status=f.role=="out" and ("Выход "..f.outIndex.."    ·    "..(p.filters[f.outIndex] or "без образца").."    ·    F4 далее") or "Вход    ·    F4 следующая линия"
    if u.removing then u.status="Снять линию?  F7 — да, F10 — нет";u.ready=true end
  elseif not h.creative and not h.kit then u.status="Напечатайте монтажник · F5 рецепт"
  elseif #h.plan.records>=64 then u.status="Лимит 64 линии · F4 для просмотра"
  elseif not src then
    u.summary=("%s %d/%d   ·   %.1f м"):format(desc[p.level] or (p.station and "СТАНЦИЯ" or "ПЛАТФОРМА"),index,#list,p.dist/100)
    u.status=("Грани  %d/%d    ·    F4  линии    ·    F2  склады"):format(#p.edges,#p.faces)
    u.ready=#p.edges<#p.faces
  else u.status=preview(u,h,src,p,now) end
  u.warning=not u.ready and not u.selected
  if action=="back" then
    u.notice=nil
    if u.removing then u.removing=nil
    elseif u.selected then u.removing=h.plan.records[f.pair]
    elseif src then reset(u)
    else u.open=false end
  elseif action=="accept" and u.ready then
    if not src and not u.removing then u.from=p.id;u.focus=nil;u.notice=nil;return end
    local rows=splice(h.plan,u.removing and f.pair,u.add)
    if h.P.commit(h.plan,rows) then
      message(u,u.removing and "Линия снята" or "Линия MK."..u.tier.." построена",now)
      reset(u)
    else message(u,"Не удалось сохранить линию",now) end
  end
end
return L
