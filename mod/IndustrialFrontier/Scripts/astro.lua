-- No external commands, user files, or network sockets. All item moves use Astro slots.
local A={}
local function valid(o) return o and o:IsValid() end
local function vec(v) return {X=v.X,Y=v.Y,Z=v.Z} end
local function name(o) return o:GetFName():ToString() end
function A.init()
  A.cls=StaticFindObject("/Script/Astro.SlotsComponent")
  A.st=StaticFindObject("/Script/Astro.Default__SlotsComponent")
  A.tools=StaticFindObject("/Script/Astro.Default__SlotStatics")
  A.it=StaticFindObject("/Script/Astro.ItemComponent")
  A.planets=StaticFindObject("/Script/Astro.Default__PlanetStatics")
  A.sys=StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
  return valid(A.st) and valid(A.tools) and valid(A.cls)
end
function A.port(rack,inspect)
  if not valid(rack) then return end
  -- Free physics bodies drift independently on clients. Require a mounted rack.
  local parent=rack:GetAttachParentActor()
  if not valid(parent) or not name(parent:GetClass()):match("^Platform_") then return end
  local comp=rack:GetComponentByClass(A.cls)
  if not valid(comp) then return end
  local lights,beacons,lamps,battery,wind,gas,boost,other=0,0,0,0,0,0,0,0
  local p={id=name(rack),actor=rack,pos=vec(rack:K2_GetActorLocation()),up=vec(rack:GetActorUpVector()),items={},mode="belt"}
  local slots=comp.Slots
  for i=1,#slots do
    local v=slots[i]
    if v.SlotTier==1 and v.bCanHoldItem then
      local ref={Component=comp,SlotName=v.Name}
      local item=A.st:GetSlotPrimaryItem(ref)
      if valid(item) then
        local typ=name(item:GetClass())
        if typ=="WorkLight_C" then lights=lights+1
        elseif typ=="FloodLight_BP_C" then beacons=beacons+1
        elseif typ=="Solar_Small_C" then lamps=lamps+1
        elseif typ=="Battery_C" then battery=battery+1
        elseif typ=="Small_Wind_C" then wind=wind+1
        elseif typ=="Generator_Small_C" then gas=gas+1
        elseif typ=="Smelter_Small_C" then boost=boost+1
        elseif typ:match("^ResourceNugget") and not A.tools:IsSlotReserved(ref) then
          p.items[#p.items+1]={id=name(item),ref=ref,item=item}
        else other=other+1
        end
      elseif not p.empty and not A.tools:IsSlotReserved(ref) then p.empty=ref end
    end
  end
  if lights==1 and beacons==1 and #p.items==0 and other==0 and boost<=1 and battery+lamps+wind+gas>0 then
    p.role="plant";p.mode="plant";p.units=boost+1
    p.code=("%d%d%d%d"):format(battery,lamps,wind,gas)
    return p
  end
  if lights==2 and beacons==2 and lamps==0 then p.role="trade"; p.mode="trade"; return p end
  if lights>=2 and lights<=4 and beacons==0 then p.role="out";p.tier=lights-1
  elseif beacons>=2 and beacons<=4 and lights==0 then p.role="in";p.tier=beacons-1
  elseif not inspect then return end
  if p.role and lamps==1 then p.mode="crane"; p.items={};p.empty=nil
  elseif p.role and lamps>1 then p.role=nil end
  p.modules={gas,wind,battery}
  p.supports=p.modules[p.tier]
  if p.mode=="belt" then
    p.up=vec(parent:GetActorUpVector())
    p.front=vec(parent:GetActorForwardVector())
    p.right=vec(parent:GetActorRightVector())
    p.pad=parent:GetAddress()
    local world=A.planets:GetPlanet(parent,true)
    if valid(world) then
      p.body=world:GetAddress()
      p.center=vec(world:K2_GetActorLocation())
    end
  end
  return p
end
function A.terrain(port,a,b)
  local hit={}
  if A.sys:LineTraceSingle(port.actor,a,b,0,false,{},0,hit,false,{},{},0) then
    local actor=hit.Actor and hit.Actor:get()
    return valid(actor) and actor:GetAddress()==port.body
  end
  return false
end
function A.move(id,l)
  if not l.s.actor:HasAuthority() or not l.t.actor:HasAuthority() then return false end
  local dst=l.t.empty
  if not dst or not A.st:SlotValid(dst) or A.tools:IsSlotReserved(dst) or valid(A.st:GetSlotPrimaryItem(dst)) then return false end
  for _,x in ipairs(l.s.items) do
    if x.id==id and A.st:SlotValid(x.ref) and not A.tools:IsSlotReserved(x.ref) then
      local before=A.st:GetSlotPrimaryItem(x.ref)
      if not valid(before) or name(before)~=id or not before:HasAuthority() then return false end
      local ok=A.tools:MoveItemFromCurrentSlotToSlotArray(before,{dst},{},false)
      local after=A.st:GetSlotPrimaryItem(dst)
      local old=A.st:GetSlotPrimaryItem(x.ref)
      if valid(after) and name(after)==id and not valid(old) then return true end
      if not ok and valid(old) and name(old)==id and not valid(after) then return false end
      return "uncertain"
    end
  end
  return false
end
-- Dedicated T3 pads only. Markers must be alone within 3.5 m of their pads.
local function oneNearby(p,actors,radius,R)
  local found
  for _,a in ipairs(actors) do
    if a:IsValid() and R.distance(p,a:K2_GetActorLocation())<=radius then
      if found then return end
      found=a
    end
  end
  return found
end
function A.cranes(ports,R)
  local pads=FindAllOf("Platform_Standard_T3x1_P4_C") or {}
  local used={}
  for _,p in ipairs(ports) do
    if p.mode=="crane" then
      local pad=oneNearby(p.pos,pads,350,R)
      if pad then
        local id=name(pad)
        if used[id] then p.role="off";used[id].role="off"
        else
          used[id]=p
          local comp=pad:GetComponentByClass(A.cls)
          if valid(comp) then
            local ref={Component=comp,SlotName=FName("ResourceSlot-Primary")}
            if A.st:SlotValid(ref) and not A.tools:IsSlotReserved(ref) then
              local box=A.st:GetSlotPrimaryItem(ref)
              p.id=p.id.."/"..id
              p.pos=vec(pad:K2_GetActorLocation())
              if not valid(box) then p.empty=ref
              elseif name(box:GetClass())=="LargeResourceCanister_BP_C" then
                local info=box:GetComponentByClass(A.it)
                if valid(info) and info:IsFull() and info:GetAmount()>0 then
                  p.items={{id=name(box),ref=ref,item=box}}
                end
              end
            end
          end
        end
      else p.role="off" end
    end
  end
end
-- Activate the normal, non-event Trade Platform when a full trade is ready.
-- Only this native action may consume inputs. Never synthesize a trade result.
function A.trade(ports,locks,now,R)
  local stations=FindAllOf("Trade_Large_C") or {}
  local keep={}
  for _,p in ipairs(ports) do
    if p.role=="trade" then
      local t=oneNearby(p.pos,stations,350,R)
      if t and t:HasAuthority() then
        local id=name(t)
        local state=locks[id] or {next=now}
        locks[id]=state;keep[id]=true
        local dock=t.TradeShipDockComponent_ItemType
        if valid(dock) and not dock.bTradeInProgress and valid(t.TradeShipComponent) then
          local ship=t.TradeShipComponent:GetOwner()
          local comp=valid(ship) and ship:GetComponentByClass(A.cls)
          if valid(comp) then
            local n,accepted=0,0
            local slots=comp.Slots
            for i=1,#slots do
              local v=slots[i]
              if v.Name:ToString():match("^Resource%d+$") then
                local item=A.st:GetSlotPrimaryItem({Component=comp,SlotName=v.Name})
                if valid(item) then n=n+1; if dock:AcceptsItem(item) then accepted=accepted+1 end end
              end
            end
            if n==0 then state.wait=false end
            local used,out=t["Current Traded Input Amount"],t["Current Traded Output Amount"]
            if not state.wait and now>=state.next and n>0 and accepted==n and used==n
              and (used==8 or out==8) and out>0 then
              state.next=now+10
              t:ActivatedThroughControlPanel()
              if dock.bTradeInProgress then
                state.wait=true; print("[IF] Trade launched "..id.."\n")
              end
            end
          end
        end
      end
    end
  end
  for id in pairs(locks) do if not keep[id] then locks[id]=nil end end
end
return A
