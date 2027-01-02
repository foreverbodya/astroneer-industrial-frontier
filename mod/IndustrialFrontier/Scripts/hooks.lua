-- A cable belongs to one of the two actuator slots. Never actuate the target.
local H={}
local function valid(a)return a and a:IsValid()end
local function name(a)return a:GetFName():ToString()end
local function install(item,A)
  local c=item:GetComponentByClass(A.cls)
  if not valid(c) then return end
  local first,last
  for i=1,#c.Slots do
    local s=c.Slots[i]
    if s.Name:ToString()=="ReactionSlot" then first={Component=c,SlotName=s.Name}
    elseif s.Name:ToString()=="IFHook" then last={Component=c,SlotName=s.Name} end
  end
  if not first then return end
  if not last then last=c:MakeSlotFromExisting(first,FName("IFHook"),FName("Root"),FName("None")) end
  if not last or not A.st:SlotValid(last) then return end
  local mathlib=StaticFindObject("/Script/Engine.Default__KismetMathLibrary")
  local function at(slot,x,y,z)
    A.st:SetSlotRelativeTransform(slot,mathlib:MakeTransform({X=x,Y=y,Z=z},
      {Roll=0,Pitch=0,Yaw=0},{X=1,Y=1,Z=1}))
  end
  -- The native socket has a quarter turn and a 95 cm offset from Root.
  at(first,-62,0,0);at(last,0,-62,95)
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
  local ends={}
  for i=1,#conn.Connectors do
    local pin=conn.Connectors[i]
    local j=pin.ParentCable+1
    if pin.bInUse and j>0 and j<=#conn.Cables then
      local cable=conn.Cables[j]
      local key=cable.SourceSlot.SlotName:ToString()
      local side=key=="ReactionSlot" and 1 or key=="IFHook" and 2
      if side and cable.bInUse then ends[side]=target(pin,byId) end
    end
  end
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
        if ends[1] or ends[2] then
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
