-- Pick the visible swept deck, not the line between the two rack centres.
-- Ray tests are local and never add colliders or gameplay actors.
local I={}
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
  rows[i]={a=r.b,b=r.a,tier=r.tier,sa=r.sb,sb=r.sa}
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
  local k=u.kit
  if pc.Pawn.BackpackRaised then
    if not k or not k.inBag or not k.actor:IsValid() then return end
    local item=k.actor
    local p=add(item:K2_GetActorLocation(),item:GetActorUpVector(),24)
    local hover=item.TooltipComponent:IsValid() and item.TooltipComponent:GetHasFocus()
    if not hover then
      local o,d=aim(pc)
      if not o then return end
      local v=sub(p,o)
      if dot(v,d)<=0 or dot(v,v)-dot(v,d)^2>27^2 then return end
    end
    return {key="kit",pos=p,title="МОНТАЖНИК",detail="ИНСТРУМЕНТ КОНВЕЙЕРОВ",action="Открыть меню"}
  end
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
  local flow=right and (to.X>=from.X and "ВПРАВО" or "ВЛЕВО") or "ПО ЛЕНТЕ"
  if right and math.abs(to.Y-from.Y)>math.abs(to.X-from.X) then flow=to.Y>from.Y and "ВНИЗ" or "ВВЕРХ" end
  local level=R.levels[l.s.tier]
  return {key=l.key,link=l,pos=p,title="КОНВЕЙЕР  MK."..l.s.tier,
    detail=("%s   /   %d м/с   /   %.1f м"):format(flow,level.speed,l.len/100),action="Сменить направление"}
end
function I.update(u,pc,view,links,A,R,plan,P,U,now)
  local pressed=u.use;u.use=nil
  local target=locate(u,pc,view,links,A,R)
  u.hover=target
  if not target then return end
  if target.link and (not plan.write or plan.error) then
    target.action="Управляет хост";target.locked=true;return
  end
  if pressed==target.key and now>=(u.waitF or 0) then
    u.waitF=now+.65
    if target.key=="kit" then
      pc:OnReceiveBackpackToggleInput()
      U.input(u,"toggle");u.hover=nil
    elseif I.reverse(plan,target.link,P) then
      u.toast="Поток развёрнут";u.toastEnd=now+1.25;u.toastPath=target.link.path
    else
      u.toast="Ошибка сохранения";u.toastEnd=now+2;u.toastPath=target.link.path
    end
  end
  if target.link and now<(u.toastEnd or 0) and target.link.path==u.toastPath then target.action=u.toast end
end
return I
