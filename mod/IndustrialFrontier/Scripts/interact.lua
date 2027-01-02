local L=dofile(debug.getinfo(1,"S").source:sub(2):match("(.*[/\\])").."language.lua")
-- Pick the visible swept deck, not the line between the two rack centres.
-- Ray tests are local and never add colliders or gameplay actors.
local I={}
local D=dofile(debug.getinfo(1,"S").source:sub(2):match("(.*[/\\])").."placement.lua")
local function sub(a,b)return {X=a.X-b.X,Y=a.Y-b.Y,Z=a.Z-b.Z} end
local function dot(a,b)return a.X*b.X+a.Y*b.Y+a.Z*b.Z end
local function add(a,b,t)return {X=a.X+b.X*t,Y=a.Y+b.Y*t,Z=a.Z+b.Z*t} end
local function slab(o,d,extent,lo,hi)
  if math.abs(d)<1e-6 then
    if math.abs(o)>extent then return 1,0 end
    return lo,hi
  end
  local t,u=(-extent-o)/d,(extent-o)/d
  return math.max(lo,math.min(t,u)),math.min(hi,math.max(t,u))
end
local function boxes(path,T)
  if not path.boxes then
    path.boxes={}
    for i=2,#path do
      local a,b=path[i-1].s,path[i].s
      local f=T.frame(path,(a+b)*.5)
      f.p=add(add(path.origin,f.p,1),f.u,-14)
      f.extent=(b-a)*.5+8
      path.boxes[#path.boxes+1]=f
    end
  end
  return path.boxes
end
function I.pick(links,spans,T,origin,direction,here)
  local best,chosen,point=6000
  for _,l in ipairs(links) do
    if l.s.mode=="belt" and l.path and spans[l.key] and (l.dist or 0)<2400 then
      for _,f in ipairs(boxes(l.path,T)) do
        local v=sub(origin,f.p)
        local lo,hi=slab(dot(v,f.u),dot(direction,f.u),30,0,best)
        if lo<=hi then lo,hi=slab(dot(v,f.r),dot(direction,f.r),77,lo,hi) end
        if lo<=hi then lo,hi=slab(dot(v,f.f),dot(direction,f.f),f.extent,lo,hi) end
        if lo<=hi and lo<best then
          local p=add(origin,direction,lo)
          local delta=sub(here,p)
          if dot(delta,delta)<1500^2 then best,chosen,point=lo,l,p end
        end
      end
    end
  end
  return chosen,point
end
function I.reverse(plan,l,P)
  if not plan.write or plan.error or l.s.mode~="belt" then return false end
  local i=l.s.pair or (#plan.records+1)
  local rows={}
  for k,r in ipairs(plan.records) do rows[k]=r end
  local r=rows[i]
  if l.s.pair then
    if l.t.pair~=i or not r or not P.near(r.a,l.s.node and l.s.node.pos or l.s.pos)
      or not P.near(r.b,l.t.node and l.t.node.pos or l.t.pos) then return false end
  else
    if #rows>=64 then return false end
    for _,q in ipairs(rows) do
      for _,p in ipairs({l.s.pos,l.t.pos}) do
        if P.near(q.a,p) or P.near(q.b,p) then return false end
      end
    end
    r={a=l.s.pos,b=l.t.pos,tier=l.s.tier}
  end
  local a,b=l.s.node,l.t.node
  if a and b then
    if not D.allows(a,(a.inCount or 0)+1,(a.outCount or 1)-1)
      or not D.allows(b,(b.inCount or 1)-1,(b.outCount or 0)+1) then return false end
  end
  rows[i]={a=r.b,b=r.a,aid=r.bid,bid=r.aid,tier=r.tier,sa=r.sb,sb=r.sa,
    owner=r.owner==3 and 3 or r.owner and (3-r.owner),slot=r.owner==3 and (3-r.slot) or r.slot,hook=r.hook,seen=r.seen}
  return P.commit(plan,rows)
end
local function aim(pc)
  local origin,d={},{}
  if pc:GetCursorVector(origin,d) or pc:DeprojectMousePositionToWorld(origin,d) then
    if dot(d,d)>.5 then return origin,d end
  end
end
local function locate(u,pc,view,links,A,R)
  if u.open or pc:IsEscapeMenuVisible() or pc:IsHelpMenuVisible() then return end
  if pc.Pawn.BackpackRaised then return end
  if not view.spans or not next(view.spans) then return end
  local o,d=aim(pc)
  if not o then return end
  local l,p=I.pick(links,view.spans,R.track,o,d,pc.Pawn:K2_GetActorLocation())
  if not l then return end
  -- The visual mesh has no gameplay collision. Give any native interaction
  -- behind it exclusive use of F while its tooltip has focus.
  local actor=pc.CurrentCursorHit.Actor:get()
  if actor and actor:IsValid() then
    local tips=actor:K2_GetComponentsByClass(StaticFindObject("/Script/Astro.TooltipComponent"))
    for i=1,#tips do
      local tip=tips[i]:get()
      if tip and tip:IsValid() and tip:GetHasFocus() then return end
    end
  end
  local hit={}
  if A.sys:LineTraceSingle(pc,o,p,0,false,{pc.Pawn},0,hit,false,{},{},0) then
    local delta=sub(hit.Location,p)
    if dot(delta,delta)>12^2 then return end
  end
  local endPt=R.track.world(l.path,l.len,0,0)
  local from,to={},{}
  local right=pc:ProjectWorldLocationToScreen(l.path.origin,from,false) and pc:ProjectWorldLocationToScreen(endPt,to,false)
  local flow=right and (to.X>=from.X and L("RIGHT","ВПРАВО") or L("LEFT","ВЛЕВО")) or L("FORWARD","ПО ЛЕНТЕ")
  if right and math.abs(to.Y-from.Y)>math.abs(to.X-from.X) then flow=to.Y>from.Y and L("DOWN","ВНИЗ") or L("UP","ВВЕРХ") end
  local level=R.levels[l.s.tier]
  local output=l.s.node and l.s.node.level==4 and (L("  /  OUTPUT ","  /  ВЫХОД ")..l.s.outIndex) or ""
  local src,dst=l.s.node,l.t.node
  local info=(L("%s   /   %d m/s   /   %.1f m","%s   /   %d м/с   /   %.1f м")):format(flow,level.speed,l.len/100)
  if l.offline and src and dst then
    local a,b=src.offline,dst.level==1 and dst.offline
    if a and b then info=(L("Power both platforms  /  %g + %g U/s","Питание обоих столов  /  %g + %g ед./с")):format(src.demand,dst.demand)
    elseif b then info=(L("Power receiving splitter  /  %g U/s","Запитайте разъединитель на приёме  /  %g ед./с")):format(dst.demand)
    else info=(L("Power source platform  /  %g U/s  /  %s","Запитайте стол отправки  /  %g ед./с  /  %s")):format(src.demand,flow) end
  end
  return {key=l.key,link=l,pos=p,title=L("CONVEYOR","КОНВЕЙЕР")..output,
    detail=info,action=L("Reverse direction","Сменить направление"),hold=true}
end
function I.held(u,key,down,now)
  if not down then u.press=nil;return false,0 end
  if not u.press then u.press={key=key,start=now} end
  local p=u.press
  if p.done or not key or p.key~=key then p.done=true;return false,0 end
  local progress=math.min(1,(now-p.start)/.75)
  if progress>=1 then p.done=true;return true,1 end
  return false,progress
end
function I.update(u,pc,view,links,A,R,plan,P,now)
  u.useKey=u.useKey or {KeyName=FName("F")}
  local down=pc:IsInputKeyDown(u.useKey)
  local pressed=down and not u.down
  u.down=down
  local actor=pc.CurrentCursorHit.Actor:get()
  local id=actor and actor:IsValid() and actor:GetAddress()
  local device=id and view.devices and view.devices[id]
  if device and device.router and not pc:IsEscapeMenuVisible() and not pc:IsHelpMenuVisible()
      and not pc.Pawn.HeldItem:IsValid() and actor:GetMotionState()~=1
      and R.distance(pc.Pawn:K2_GetActorLocation(),actor:K2_GetActorLocation())<1500 then
    u.hover=nil
    if I.held(u,id,down,now) then
      if u.panel==id then u.panel=nil else u.panel=id end
      view.nextDevice=0
    end
    return
  end
  local pin=actor and actor:IsValid() and u.pins and u.pins[actor:GetFName():ToString()]
  if pressed and not pin and u.pins then
    for _,candidate in pairs(u.pins) do
      if candidate.ready and candidate.tip and candidate.tip:IsValid() and candidate.tip:GetHasFocus() then pin=candidate;break end
    end
  end
  if pin and not pin.used then
    u.hover=nil
    I.held(u,nil,down,now)
    if pressed and pin.ready and not pc:IsEscapeMenuVisible() and not pc:IsHelpMenuVisible()
      and not pc.Pawn.BackpackRaised and not pc.Pawn.HeldItem:IsValid()
      and R.distance(pc.Pawn:K2_GetActorLocation(),pin.actor:K2_GetActorLocation())<=1500 then
      u.build={id=pin.id,a=pin[1].id,b=pin[2].id}
    end
    return
  end
  local target=locate(u,pc,view,links,A,R)
  u.hover=target
  local done,progress=I.held(u,target and target.key,down,now)
  if not target then return end
  if not plan.write or plan.error then target.locked=true;return end
  target.progress=progress
  if done then
    if I.reverse(plan,target.link,P) then
      u.hover=nil;print("[IF] Conveyor reversed\n")
    else
      u.denied=now+1.6
    end
  end
  if now<(u.denied or 0) then target.detail=L("Check input and output limits","Проверьте число входов и выходов");target.locked=true end
end
return I
