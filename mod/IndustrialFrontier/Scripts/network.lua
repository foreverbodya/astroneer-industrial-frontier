-- A node owns inventory. Each face has an independent lane and queue.
local N={configured={}}
local function add(a,b,t)return {X=a.X+b.X*t,Y=a.Y+b.Y*t,Z=a.Z+b.Z*t} end
local function sub(a,b)return {X=a.X-b.X,Y=a.Y-b.Y,Z=a.Z-b.Z} end
local function dot(a,b)return a.X*b.X+a.Y*b.Y+a.Z*b.Z end
local function length(v)return math.sqrt(dot(v,v)) end
local function unit(v)local l=math.max(.001,length(v));return {X=v.X/l,Y=v.Y/l,Z=v.Z/l} end
local function valid(a)return a and a:IsValid() end
local function name(a)return a:GetFName():ToString() end
local function vec(a)return {X=a.X,Y=a.Y,Z=a.Z} end
local routers={IF_Junction_C=1,IF_Sorter_C=2,IF_Logic_C=4}
local function kind(a)
  local t=a:GetFunctionalItemTypeClass()
  return valid(t) and name(t):gsub("_C$","") or name(a:GetClass())
end
local function slots(n,c,A,mode)
  local list=c.Slots
  local samples={}
  if mode=="program" then
    local cartridges={}
    for i=1,#list do
      local s=list[i]
      local index=s.Name:ToString():match("^ChildSlot(%d*)$")
      if index then
        local j=(tonumber(index) or 0)+1
        local it=A.st:GetSlotPrimaryItem({Component=c,SlotName=s.Name})
        if j<=3 and valid(it) and name(it:GetClass())=="IF_Filter_C" then cartridges[j]=true end
      end
    end
    local output
    for j=1,4 do
      if cartridges[j] then output=j;n.filters[j]={} end
      -- Keep the last upper slot free for through traffic even at 3 filters.
      -- On this rack the upper row starts above slot 2 and wraps to slot 1.
      if j<4 then samples[({8,5,6,7})[j]]=output or 0 end
    end
  end
  for i=1,#list do
    local s=list[i]
    if s.SlotTier==1 and s.bCanHoldItem and not s.bIsBodySlot then
      local label=s.Name:ToString()
      local ref={Component=c,SlotName=s.Name}
      local item=A.st:GetSlotPrimaryItem(ref)
      local index=label:match("^ChildSlot(%d*)$")
      local sample=index and samples[(tonumber(index) or 0)+1]
      if mode=="buffer" and index and (tonumber(index) or 0)>=2 then
        -- Only two physical transit cells on the simple routers.
      elseif sample then
        if sample>0 and valid(item) and name(item:GetClass()):match("^ResourceNugget") then n.filters[sample][kind(item)]=true end
      elseif mode=="program" and index and (tonumber(index) or 0)<3 then
        -- Dedicated cartridge sockets must stay free even on a saturated network.
      elseif not A.tools:IsSlotReserved(ref) then
        if not valid(item) then
          if mode~="can" or label=="InputSlot" then n.space[#n.space+1]=ref end
        elseif name(item:GetClass())=="IF_Roll_C" then n.rolls=n.rolls+1
        elseif (mode~="can" or label=="OutputSlot") and name(item:GetClass()):match("^ResourceNugget") then
          n.items[#n.items+1]={id=name(item),ref=ref,item=item,kind=kind(item)}
        end
      end
    end
  end
end
local function inventory(n,a,A,reserved,depth)
  if not valid(a) or depth>3 or reserved[name(a)] then return end
  local class=name(a:GetClass())
  if class=="IF_Roll_C" then n.rolls=n.rolls+1;return end
  local level=routers[class]
  local can=class:match("ResourceCanister")
  if class:match("^Storage_") and not n.motor then n.motor=a end
  if not level and not can and not class:match("^Storage_") then return end
  local c=a:GetComponentByClass(A.cls)
  if not valid(c) then return end
  if level then
    n.modules=n.modules+1;n.level=level;n.device=a
    if a:HasAuthority() and not N.configured[a:GetAddress()] then
      for i=1,#c.Slots do
        local s=c.Slots[i]
        local num=s.Name:ToString():match("^ChildSlot(%d*)$")
        if num then
          local j=(tonumber(num) or 0)+1
          if level~=4 and j>2 then
            A.st:SetSlotAcceptsItems({Component=c,SlotName=s.Name},false)
          elseif level==4 and j~=4 and j~=7 then
            s.bIgnoreDuringSlotOrgRules=true
          end
        end
      end
      N.configured[a:GetAddress()]=a
    end
  end
  slots(n,c,A,can and "can" or level==4 and "program" or level and "buffer" or "rack")
  if level or can then return end
  for i=1,#c.Slots do
    local s=c.Slots[i]
    if s.bCanHoldItem and s.SlotTier>=2 and not s.bIsBodySlot then
      inventory(n,A.st:GetSlotPrimaryItem({Component=c,SlotName=s.Name}),A,reserved,depth+1)
    end
  end
end
-- Perimeter of a union of platform slot footprints. Internal edges are hidden.
function N.faces(n,bays)
  n.faces={};n.byCode={}
  local axes={n.front,n.right,add(n.front,n.front,-2),add(n.right,n.right,-2)}
  for _,bay in ipairs(bays) do
    for side,out in ipairs(axes) do
      -- A slanted socket is already on the face. The square footprint
      -- and the extra deck lift would leave the drive drum in midair.
      local tilted=bay.normal and dot(bay.normal,n.up)<.94
      local exposed=not tilted or (dot(bay.normal,n.up)>-.1 and dot(bay.normal,out)>.31
        and dot(bay.normal,out)>math.abs(dot(bay.normal,axes[side%4+1])))
      local edge=add(bay.pos,out,tilted and 16 or bay.size)
      local cross=axes[side%4+1]
      for _,other in ipairs(bays) do
        if other~=bay then
          local d=sub(other.pos,edge)
          local forward=dot(d,out)
          if not tilted and math.abs(dot(d,n.up))<other.size+70 and forward> -10 and forward<other.size+100 and math.abs(dot(d,cross))<other.size+45 then exposed=false;break end
        end
      end
      if exposed then
        local code=4*(bay.index-1)+side
        local f={id=n.id..":"..code,code=code,node=n,pad=n.pad,actor=n.actor,mode="belt",
          body=n.body,center=n.center,pos=edge,socket=edge,deck=tilted and 0 or nil,outward=out,front=n.front,up=n.up,right=n.right,
          items={},modules={0,0,0},free=true}
        n.faces[#n.faces+1]=f;n.byCode[code]=f
      end
    end
  end
end
local function node(a,A,reserved,station)
  local c=a:GetComponentByClass(A.cls)
  if not valid(c) then return end
  local body=A.planets:GetPlanet(a,true)
  if not valid(body) then return end
  local n={id=name(a),pad=a:GetAddress(),actor=a,pos=vec(a:K2_GetActorLocation()),
    body=body:GetAddress(),center=vec(body:K2_GetActorLocation()),up=vec(a:GetActorUpVector()),
    front=vec(a:GetActorForwardVector()),right=vec(a:GetActorRightVector()),items={},space={},filters={},
    modules=0,level=0,rolls=0,edges={}}
  n.station=station
  n.moving=a:GetMotionState()==1
  local bays={}
  local all=c.Slots
  for i=1,math.min(64,#all) do
    local s=all[i]
    local label=s.Name:ToString()
    if s.bCanHoldItem and not s.bIsBodySlot and
       ((station and label=="StorageSlot") or (not station and s.SlotTier>=1 and (label:match("^Resource") or s.SlotType==6))) then
      local ref={Component=c,SlotName=s.Name}
      local tr=A.st:GetSlotTransform(ref)
      local q=tr.Rotation
      local normal={X=2*(q.X*q.Z+q.Y*q.W),Y=2*(q.Y*q.Z-q.X*q.W),Z=1-2*(q.X*q.X+q.Y*q.Y)}
      bays[#bays+1]={index=i,pos=vec(tr.Translation),normal=normal,size=({80,112,205,340})[s.SlotTier] or 112}
      local occupied=A.st:GetSlotItems(ref)
      local filled=0
      for j=1,#occupied do
        local part=occupied[j]:get()
        if valid(part) then
          filled=filled+1
          if name(part:GetClass()):match("^ResourceNugget") and not A.tools:IsSlotReserved(ref) then
            n.items[#n.items+1]={id=name(part),item=part,ref=ref,kind=kind(part)}
          else inventory(n,part,A,reserved,1) end
        end
      end
      if (filled<#occupied or #occupied==0) and not A.tools:IsSlotReserved(ref) and A.tools:FindFirstAvailableSubslot(ref,1,false)>=0 then
        n.space[#n.space+1]=ref
      end
    end
  end
  if #bays==0 then return end
  N.faces(n,bays)
  return n
end
function N.scan(A,worldId,ports,plan,here,R,P)
  for id,a in pairs(N.configured) do if not valid(a) then N.configured[id]=nil end end
  local reserved,nodes={},{}
  for _,p in ipairs(ports) do if p.role then reserved[p.id]=true end end
  local function consider(a,station)
    if valid(a) and (station or name(a:GetClass()):match("^Platform_")) and a:GetWorld():GetAddress()==worldId then
      local pos=a:K2_GetActorLocation()
      local needed=(here and R.distance(here,pos)<3600) or (plan.follow and plan.follow[name(a)])
      if not needed then
        for _,r in ipairs(plan.records) do
          if r.sa and (P.near(r.a,pos) or P.near(r.b,pos)) then needed=true;break end
        end
      end
      if needed then
        local n=node(a,A,reserved,station)
        if n then n.dist=here and R.distance(here,pos) or 0;nodes[#nodes+1]=n end
      end
    end
  end
  -- Long platforms (including Large B) inherit Platform_BASE directly.
  local seen={}
  for _,base in ipairs({"Platform_BASE_C","Breadboard_BASE_C"}) do
    for _,a in ipairs(FindAllOf(base) or {}) do
      if valid(a) and not seen[a:GetAddress()] then
        seen[a:GetAddress()]=true;consider(a,false)
      end
    end
  end
  for _,a in ipairs(FindAllOf("RailPost_Station_C") or {}) do consider(a,true) end
  table.sort(nodes,function(a,b) if a.dist==b.dist then return a.id<b.id end;return a.dist<b.dist end)
  return nodes
end
local function resolve(nodes,pos,P,id)
  local match
  for _,n in ipairs(nodes) do
    if (id and n.id==id) or (not id and P.near(n.pos,pos)) then if match then return end;match=n end
  end
  return match
end
function N.attach(nodes,plan,P,ports)
  for i,r in ipairs(plan.records) do
    if r.sa and not r.suspended then
      for _,endpt in ipairs({{r.a,r.sa,"out",r.aid},{r.b,r.sb,"in",r.bid}}) do
        local n=resolve(nodes,endpt[1],P,endpt[4])
        local f=n and n.byCode[endpt[2]]
        if f then
          if f.pair then f.role="conflict"
          else
            f.pair=i;f.role=endpt[3];f.tier=r.tier;f.empty=n.space[1]
            if f.role=="out" then n.outCount=(n.outCount or 0)+1;f.outIndex=n.outCount
            else n.inCount=(n.inCount or 0)+1 end
            n.edges[#n.edges+1]=f
            ports[#ports+1]=f
          end
        end
      end
    end
  end
end
function N.options(a,b,T,limit)
  local pairs={}
  if not a or not b or a==b then return pairs end
  for _,f in ipairs(a.faces) do if not f.pair then
    for _,g in ipairs(b.faces) do if not g.pair then
      local delta=sub(g.pos,f.pos)
      local d=length(delta)
      local v=unit(delta)
      local first,last=dot(f.outward,v),-dot(g.outward,v)
      if d<=limit+100 and first>.30 and last>.30 then
        pairs[#pairs+1]={s=f,t=g,score=d+140*(2-first-last)}
      end
    end end
  end end
  table.sort(pairs,function(x,y)if x.score==y.score then return x.s.id..x.t.id<y.s.id..y.t.id end;return x.score<y.score end)
  return pairs
end
-- Charge by actual arc length, pooling the ten-metre spools mounted on each
-- pair of endpoints. No spool can pay for two different runs at once.
function N.charge(budget,a,b,cm)
  local x,y=budget[a] or a.rolls*1000,budget[b] or b.rolls*1000
  cm=math.floor(cm+.5)
  if x+y<cm then return false,math.ceil((cm-x-y)/1000) end
  budget[a]=math.max(x-cm,0);budget[b]=y-math.max(cm-x,0)
  return true
end
function N.allocate(links,paid)
  local budget={}
  local network={}
  for _,l in ipairs(links) do if l.s.node then network[#network+1]=l end end
  table.sort(network,function(a,b)return a.s.pair<b.s.pair end)
  for _,l in ipairs(network) do
    local a,b=l.s.node,l.t.node
    local function invalid(n)
      local x,y=n.inCount or 0,n.outCount or 0
      return n.modules>1 or (n.level==1 and (x>1 or y>3)) or (n.level==2 and (x>3 or y>1))
    end
    l.inactive=invalid(a) or invalid(b) or (paid and not N.charge(budget,a,b,l.len))
    if not l.inactive then
      a.outputs=a.outputs or {};a.outputs[#a.outputs+1]=l
    end
  end
  for i=#links,1,-1 do if links[i].inactive then table.remove(links,i) end end
  return budget
end
local function accepts(filter,kind)
  return filter==kind or type(filter)=="table" and filter[kind]
end
local function eligible(n,route,item,hasMatch,rule)
  if route.offline then return false end
  if route.s.node.level<2 then return true end
  if route.filter and not accepts(route.filter,item.kind) or not route.filter and hasMatch then return false end
  if not rule then return true end
  if rule.only and rule.only~=item.kind or rule.exclude==item.kind then return false end
  if rule.reserve and (n.count[item.kind] or 0)<=rule.reserve then return false end
  if rule.maxStored and #route.t.node.items>=rule.maxStored then return false end
  if rule.minFree and #route.t.node.space<rule.minFree then return false end
  return true
end
-- One owner per physical nugget, including while en route. Resolve blocked
-- exits before scheduling so copper cannot stall the iron queue.
function N.dispatch(nodes,queues,state,now,rules)
  local keep={}
  for _,n in ipairs(nodes) do if n.outputs then
    local book=state[n.id] or {cursor=0,sent={},next=0}
    keep[n.id]=book
    local held={}
    n.count={}
    local configured=n.level==4 and n.random and rules and rules.expanded or rules
    for i,l in ipairs(n.outputs) do
      local index=l.s.outIndex or i
      l.index=i;l.filter=n.filters[index]
      l.rule=n.level>=4 and configured and configured[index] or nil
      local q=queues[l.key]
      if q and q.path==l.path then
        for _,e in ipairs(q.entries or {}) do held[e.id]=l end
      end
    end
    for _,item in ipairs(n.items) do
      if not held[item.id] then n.count[item.kind]=(n.count[item.kind] or 0)+1 end
    end
    for _,item in ipairs(n.items) do
      local chosen=held[item.id]
      if not chosen and now+.0001>=book.next then
        local has=false
        for i=1,n.outCount or #n.outputs do if accepts(n.filters[i],item.kind) then has=true end end
        local best
        for k=1,#n.outputs do
          local j=(book.cursor+k-1)%#n.outputs+1
          local l=n.outputs[j]
          local q=queues[l.key]
          local rule=l.rule or {}
          if l.t.empty and not l.assigned and (not q or now+.0001>=(q.next or 0)) and eligible(n,l,item,has,rule) then
            local score=k
            if n.random then score=math.random() end
            if n.level>=3 then
              local weight=math.max(1,math.min(100,rule.weight or (n.random and (#n.outputs-j+1) or 1)))
              score=(book.sent[j] or 0)/weight-100000*(rule.priority or 0)
            end
            if not best or score<best then best=score;chosen=l end
          end
        end
        if chosen then
          book.cursor=chosen.index;chosen.assigned=true
          local interval=60/(({[0]=#n.outputs>1 and 30 or 600,60,120,270,600})[n.level] or 60)
          book.next=math.max(now-.08,book.next)+interval
          book.sent[chosen.index]=(book.sent[chosen.index] or 0)+1
          n.count[item.kind]=n.count[item.kind]-1
        end
      end
      if chosen then chosen.s.items[#chosen.s.items+1]=item end
    end
  end end
  return keep
end
local function contains(A,ref,id)
  local all=A.st:GetSlotItems(ref)
  for i=1,#all do local a=all[i]:get();if valid(a) and name(a)==id then return true end end
  return false
end
function N.move(A,id,l)
  if not l.s.actor:HasAuthority() or not l.t.actor:HasAuthority() then return false end
  for _,item in ipairs(l.s.items) do
    if item.id==id and valid(item.item) and item.item:HasAuthority() and A.st:SlotValid(item.ref)
      and not A.tools:IsSlotReserved(item.ref) and contains(A,item.ref,id) then
      for _,ref in ipairs(l.t.node.space) do
        if A.st:SlotValid(ref) and not A.tools:IsSlotReserved(ref) and A.tools:WillTakePhysicalItemToSlotArray({ref},item.item) then
          local moved=A.tools:MoveItemFromCurrentSlotToSlotArray(item.item,{ref},{},false)
          if not contains(A,item.ref,id) then
            if contains(A,ref,id) or moved then return true end
            return "uncertain"
          end
          if moved then return "uncertain" end
        end
      end
    end
  end
  return false
end
-- Only the authoritative world changes the load on the native power grid.
local function gridLive(actor)
  if not valid(actor) then return false end
  local grid=actor:GetComponentByClass(StaticFindObject("/Script/Astro.ActorStreamingPowerNodeComponent"))
  if not valid(grid) then return false end
  local data=grid.PowerVisualizationDataReplicated
  return data.ConsumerDemandFulfilmentRatio>=.999
end
function N.power(state,nodes,links,auth,cls,draw,plan,P,now,belt)
  local keep={}
  for _,n in ipairs(nodes) do
    local demand=(n.level==1 and #n.edges>0 and draw or 0)+(n.outCount or 0)*(belt or 0)
    n.demand=demand
    if demand>0 then
      n.offline=true
      local load=n.device or n.motor
      local comp=load and load:GetComponentByClass(cls)
      if valid(comp) and auth then
        local id=comp:GetAddress()
        local old=state[id]
        local current=comp:GetNetPowerOutput()
        -- Never take over a generator or a production machine.
        if current==0 or old and old.demand==current then
          keep[id]={comp=comp,demand=-demand}
          if current~=-demand then comp:SetNetPowerOutput(-demand) end
          n.offline=not (comp:IsFullySupplied() and comp.NetActualLoad<=-demand+.001)
        end
      elseif auth and not n.device then
        -- A bare platform only exposes grid telemetry, no writable consumer.
        n.offline=not gridLive(n.actor)
      end
    else n.offline=false end
  end
  for id,entry in pairs(state) do
    if not keep[id] and valid(entry.comp) and entry.comp:GetNetPowerOutput()==entry.demand then
      entry.comp:SetNetPowerOutput(entry.comp:GetDefaultNetPowerOutput())
    end
  end
  if plan and plan.shared and plan.path then P.power(plan,nodes,now) end
  for _,l in ipairs(links) do
    if l.s.node then l.offline=l.s.node.offline or (l.t.node.level==1 and l.t.node.offline) end
  end
  return keep
end
return N
