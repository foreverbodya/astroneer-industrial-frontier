local L=dofile(debug.getinfo(1,"S").source:sub(2):match("(.*[/\\])").."language.lua")
-- One native pin feeds a reroute node with two terminal cables. Never actuate the target.
local H={}
local function valid(a)return a and a:IsValid()end
local function name(a)return a:GetFName():ToString()end
local function install(item,A)
  local c=item:GetComponentByClass(A.cls)
  if not valid(c) then return end
  local ref={Component=c,SlotName=FName("ReactionSlot")}
  if not A.st:SlotValid(ref) then return end
  local m=StaticFindObject("/Script/Engine.Default__KismetMathLibrary")
  A.st:SetSlotRelativeTransform(ref,m:MakeTransform({X=0,Y=0,Z=-12},
    {Roll=0,Pitch=0,Yaw=0},{X=1,Y=1,Z=1}))
  return item:GetComponentByClass(StaticFindObject("/Script/Astro.ActuatorComponent"))
end
-- A platform may reject a signal pin on non-interactive trim. Allow a
-- stationary terrain pin directly under the rim, but never a loose cursor.
local function ground(pin,byId,planet)
  local p=pin.WorldTransform.Translation
  local best,chosen=125^2
  for _,n in pairs(byId) do
    if n.body==planet and not n.moving then
      for _,f in ipairs(n.faces) do
        local x,y,z=p.X-f.pos.X,p.Y-f.pos.Y,p.Z-f.pos.Z
        local zup=x*n.up.X+y*n.up.Y+z*n.up.Z
        local d=x*x+y*y+z*z-zup*zup
        if zup>=-245 and zup<=20 and d<best then best=d;chosen=n end
      end
    end
  end
  return chosen
end
local function target(pin,byId)
  local c=pin.TargetSlot.Component
  if not valid(c) then c=pin.TargetComponent end
  if not valid(c) then return end
  local a=c:GetOwner()
  for i=1,5 do
    if not valid(a) then break end
    if byId[name(a)] then return byId[name(a)] end
    if pin.WorldTransform and name(a):find("Planet") then return ground(pin,byId,a:GetAddress()) end
    a=a:GetAttachParentActor()
  end
end
function H.read(conn,byId)
  local ends={status=L("Create a segment from the pin","Создайте сегмент от крюка")}
  local root
  for i=1,#conn.Cables do
    local cable=conn.Cables[i]
    if cable.bInUse and cable.SourceSlot.SlotName:ToString()=="ReactionSlot" and cable.TargetConnector.bIsRerouteNode then
      if root then return {status=L("Keep one segment","Оставьте один сегмент")} end
      root=cable.TargetConnector.ConnectorIndex
    end
  end
  if not root or root<0 or root>=#conn.RerouteNodes then return ends end
  local junction=conn.RerouteNodes[root+1]
  if not junction.bInUse then return ends end
  local children=junction.ChildCables
  ends.status=L("Branch twice from the same segment","От сегмента нужны две ветки")
  if #children~=2 then return ends end
  for i=1,2 do
    local index=children[i]
    if index<0 or index>=#conn.Cables then return ends end
    local branch=conn.Cables[index+1]
    if not branch.bInUse or not branch.SourceConnector.bIsRerouteNode or branch.SourceConnector.ConnectorIndex~=root
        or branch.TargetConnector.bIsRerouteNode then return ends end
    local k=branch.TargetConnector.ConnectorIndex
    if k<0 or k>=#conn.Connectors then return ends end
    local pin=conn.Connectors[k+1]
    if not pin.bInUse or pin.ParentCable~=index then return ends end
    ends[i]=target(pin,byId)
  end
  if not ends[1] or not ends[2] then ends.status=L("Attach both branches to platforms","Закрепите обе ветки на столах")
  elseif ends[1]==ends[2] then ends.status=L("Choose different platforms","Выберите разные платформы")
  else ends.status=nil end
  return ends
end
function H.scan(state,rolls,h,worldId)
  local keep,byId={},{}
  h.hooks={}
  for _,n in ipairs(h.nodes) do byId[n.id]=n end
  for _,a in ipairs(rolls) do
    if valid(a) and a:GetWorld():GetAddress()==worldId then
      local id=name(a)
      local act=state[id]
      if not valid(act) then act=install(a,h.A) end
      if valid(act) then
        keep[id]=act
        local ends=H.read(act.Connections,byId)
        if a:GetMotionState()==0 or a:GetMotionState()==3 then
          ends.id=id;ends.actor=a
          h.hooks[id]=ends
        end
      end
    end
  end
  return keep
end
function H.match(r,a,b,h)
  local function fits(pin)
    return pin and not pin.used and pin[r.slot]==a and pin[3-r.slot]==b
  end
  local pins=h.hooks or {}
  local pin=pins[r.hook]
  if not r.hook then
    for _,p in pairs(pins) do if fits(p) then pin=p;break end end
  end
  if fits(pin) then
    pin.used=true;r.hook=pin.id
    return true
  end
  -- Never keep transporting from a stale shared plan after a disconnect.
  return false
end
-- Only the authority moves an unmounted, unheld module. Use a constant
-- physical side even when the flow reverses. Leave cargo and riders clear.
function H.center(state,plan,pins,links,T)
  local keep={}
  for _,l in ipairs(links) do
    local r=l.s.node and plan.records[l.s.pair]
    local pin=r and r.owner==3 and pins[r.hook]
    local a=pin and pin.actor
    if valid(a) and a:HasAuthority() and l.path and not valid(a:GetAttachParentActor()) then
      local m=a:GetMotionState()
      if m==0 or m==3 then
        local id=a:GetAddress()
        local side=r.slot==1 and 1 or -1
        local p=T.world(l.path,l.len*.5,side*129,-91)
        local old=state[id]
        if not old or old.path~=l.path or m==0 then
          local frame=T.frame(l.path,l.len*.5)
          local forward={X=side*frame.r.X,Y=side*frame.r.Y,Z=side*frame.r.Z}
          local rot=StaticFindObject("/Script/Engine.Default__KismetMathLibrary"):MakeRotFromXZ(forward,frame.u)
          if m==0 then a:SetNonSimulatingPhysics() end
          a:K2_SetActorLocationAndRotation(p,rot,false,{},true)
        end
        keep[id]={actor=a,path=l.path}
      end
    end
  end
  for id,old in pairs(state) do
    local a=old.actor
    if not keep[id] and valid(a) and a:HasAuthority() and a:GetMotionState()==3
      and not valid(a:GetAttachParentActor()) then a:SetWorldPhysics() end
  end
  return keep
end
return H
