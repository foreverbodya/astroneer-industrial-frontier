-- Gameplay controller for the F6 construction tool. All selections are local
-- until the explicit build/remove action commits a plan.
local U={}
local why={planet="Нужна поверхность одной планеты",platform="Поставьте склады на разные платформы",
 gap="Раздвиньте площадки · минимум 1,4 м",range="Слишком далеко · предел 20 м",
 facing="Разверните площадки друг к другу",tilt="Выровняйте наклон платформы",
 fold="Разверните платформу к соседней",grade="Склон круче 35°",bend="Поворот тесный · раздвиньте платформы"}
local parts={"малый генератор","малый ветряк","малая батарея"}
function U.new()
  return {tier=1,open=false,keys={},list={}}
end
local function reset(u)
  u.from=nil;u.focus=nil;u.removing=nil;u.preview=nil;u.probe=nil
end
function U.input(u,action)
  if action=="toggle" or u.open then u.keys[#u.keys+1]=action end
end
local function message(u,text,now)
  u.notice=text;u.untilTime=now+3
end
local function route(u,a,b,h,now,existing)
  local T=h.R.track
  local c=u.probe
  if not c or not T.aligned(c.a,a) or not T.aligned(c.b,b) or c.a.id~=a.id or c.b.id~=b.id then
    local path,issue=T.build(a,b,h.cfg.range*100)
    c={path=path,issue=issue,a=a,b=b,check=-1};u.probe=c
  end
  if not c.path then return nil,why[c.issue] or "Нет пути" end
  if now>=c.check then
    c.clear=T.clear(c.path,function(x,y)return h.A.terrain(a,x,y) end);c.check=now+.65
  end
  if not c.clear then return nil,"Грунт задевает ленту · расчистите путь" end
  local len=c.path.len
  local need=h.cfg.priced and not h.creative and h.R.supports(len) or 0
  local tier=existing and a.tier or u.tier
  local have=a.modules[tier]+b.modules[tier]
  u.summary=("%.2f м    /    %.1f с    /    %s"):format(len/100,len/(100*h.R.levels[tier].speed),c.path.straight and "прямая" or "изгиб")
  if not existing then
    local s={id=a.id,pos=a.pos,up=a.up,mode="belt",tier=tier,items={}}
    u.preview={s=s,t=b,len=len,path=c.path,key="preview"..tier,ghost=true}
  end
  if have<need then
    return nil,("Добавьте %d × %s"):format(need-have,parts[tier])
  end
  return true,need==0 and "Дополнительные модули не нужны" or ("Модули на месте   %d / %d"):format(have,need)
end
local function diagnose(u,p,ports,h,now)
  local a,b
  for _,q in ipairs(ports) do
    if q.pair==p.pair then
      if q.role=="out" then a=q else b=q end
    end
  end
  if not a or not b then return "Второй склад отсутствует или сдвинут",true end
  local valid,issue=route(u,a,b,h,now,true)
  if not valid then return issue,true end
  local label="MK."..a.tier.."  ·  "
  if not b.empty then return label.."Приёмник заполнен",true end
  if #a.items==0 then return label.."Ждёт ресурс на отправителе",false end
  return label.."Есть груз и свободное место",false
end
local function choose(u,ports,here,h,now,action)
  local list,src={},nil
  for _,p in ipairs(ports) do
    if p.mode=="belt" then
      local dist=h.R.distance(here,p.pos)
      if dist<=3600 then
        p.dist=dist
        if p.id==u.from then src=p
        elseif not u.from or not p.pair then list[#list+1]=p end
      end
    end
  end
  if u.from and (not src or src.pair) then
    reset(u);message(u,"Исходный склад недоступен",now)
    return choose(u,ports,here,h,now,nil)
  end
  table.sort(list,function(a,b) if a.dist==b.dist then return a.id<b.id end;return a.dist<b.dist end)
  local index=1
  for i,p in ipairs(list) do if p.id==u.focus then index=i end end
  if action=="next" and #list>0 then index=index%#list+1;u.removing=nil;u.notice=nil end
  if action=="tier" then u.tier=u.tier%3+1;u.notice=nil;u.removing=nil end
  if action and action:match("^mk[123]$") then u.tier=tonumber(action:sub(3));u.notice=nil;u.removing=nil end
  local p=list[index]
  u.focus=p and p.id;u.index=index;u.list=list;u.src=src;u.target=p
  u.preview=nil;u.summary=nil
  u.warning=false;u.ready=false;u.status=""
  if not h.plan.write then
    u.status="Монтаж доступен на компьютере хоста";u.warning=true
  elseif h.plan.error then
    u.status="Файл линий повреждён";u.warning=true
  elseif h.over then
    u.status="Слишком много складов · проверьте лимит";u.warning=true
  elseif not p then
    u.status=src and "Нужен ещё один свободный склад" or "Нет складов на платформах в 36 м"
    u.warning=true
  elseif p.pair then
    u.status,u.warning=diagnose(u,p,ports,h,now)
  elseif #h.plan.records>=64 then
    u.status="Достигнут лимит в 64 линии";u.warning=true
  elseif p.role or (src and src.role) then
    u.status="Снимите светильники и прожекторы";u.warning=true
  elseif not src then
    u.status="Выберите склад для отправки груза"
    u.ready=true
  else
    u.ready,u.status=route(u,src,p,h,now)
    u.warning=not u.ready
  end
  if u.removing and (not p or u.removing~=p.pair or not h.plan.write or h.plan.error) then u.removing=nil end
  if u.removing then u.status="Снять линию?  F7 — да, F10 — нет";u.warning=true;u.ready=true end
  if action=="back" then
    u.notice=nil
    if u.removing then u.removing=nil
    elseif src then reset(u)
    elseif p and p.pair and h.plan.write and not h.plan.error then u.removing=p.pair
    else u.open=false end
  elseif action=="accept" then
    u.notice=nil
    if not u.ready then return end
    if not u.removing and not src then u.from=p.id;u.focus=nil;return end
    local rows={}
    for i,r in ipairs(h.plan.records) do if i~=u.removing then rows[#rows+1]=r end end
    if not u.removing then rows[#rows+1]={a=src.pos,b=p.pos,tier=u.tier} end
    if h.P.commit(h.plan,rows) then
      local removed=u.removing~=nil
      reset(u)
      message(u,removed and "Линия демонтирована" or "Линия MK."..u.tier.." построена",now)
    else message(u,"Не удалось сохранить линию",now) end
  end
end
function U.update(u,ports,here,h,now)
  local action=table.remove(u.keys,1)
  if action=="toggle" then
    reset(u);u.open=not u.open;u.notice=nil;action=nil
  end
  if u.open then
    if u.notice and now>u.untilTime then u.notice=nil end
    choose(u,ports,here,h,now,action)
  end
end
return U
