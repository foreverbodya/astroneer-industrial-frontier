-- Client-only components. Instances share one mesh and material per group.
local dir=debug.getinfo(1,"S").source:sub(2):match("(.*[/\\])")
local B=dofile(dir.."belt.lua")
local T=dofile(dir.."track.lua")
local V={}
local function valid(x) return x and x:IsValid() end
local function init(v)
  v.cls=StaticFindObject("/Script/Engine.StaticMeshActor")
  v.ism=StaticFindObject("/Script/Engine.InstancedStaticMeshComponent")
  v.mesh=StaticFindObject("/Script/Engine.StaticMeshComponent")
  v.cube=StaticFindObject("/Engine/BasicShapes/Cube.Cube")
  v.drum=StaticFindObject("/Engine/BasicShapes/Cylinder.Cylinder")
  v.material=StaticFindObject("/Engine/BasicShapes/BasicShapeMaterial.BasicShapeMaterial")
  v.math=StaticFindObject("/Script/Engine.Default__KismetMathLibrary")
  return valid(v.cls) and valid(v.ism) and valid(v.mesh) and valid(v.cube) and valid(v.material) and valid(v.math)
end
local function tint(mat,key)
  local rgb=B.palette[key]
  mat:SetVectorParameterValue(FName("Color"),{R=rgb[1],G=rgb[2],B=rgb[3],A=1})
end
local function destroy(h)
  if h and valid(h.actor) then h.actor:K2_DestroyActor() end
end
-- Touch only the visible mesh, never the slot, collision or actor visibility.
function V.reveal(v,id)
  local m=v.hidden and v.hidden[id]
  if not m then return end
  if valid(m) then m:SetVisibility(true,false) end
  v.hidden[id]=nil
end
function V.clear(v)
  for _,h in pairs(v.projections or {}) do destroy(h) end;v.projections={}
  for id in pairs(v.hidden or {}) do V.reveal(v,id) end
  for _,h in pairs(v.spans or {}) do destroy(h) end
  v.spans={}
end
local function component(v,h,instanced)
  local tr=v.math:MakeTransform({X=0,Y=0,Z=0},{Roll=0,Pitch=0,Yaw=0},{X=1,Y=1,Z=1})
  local m=h.actor:AddComponentByClass(instanced and v.ism or v.mesh,false,tr,false)
  assert(valid(m),"mesh component unavailable")
  m:SetMobility(2)
  m:SetCollisionEnabled(0)
  m:SetCastShadow(false)
  if instanced then m:SetBoundsScale(2) end
  return m
end
-- Build a small two-roller cassette on the physical slot actor. The original
-- root remains its collision and pickup target. No extra physics bodies.
local function equipment(item,level)
  local v,h={},{actor=item}
  if not init(v) then return end
  local root=item:GetMeshComponent()
  if not valid(root) then return end
  local groups={}
  local function part(color,x,y,z,w,d,height,angle,round,channel)
    local key=channel or color..(round and "o" or "")
    local m=groups[key]
    if not m then
      m=component(v,h,true)
      m:SetStaticMesh(round and v.drum or v.cube)
      local mat=m:CreateDynamicMaterialInstance(0,v.material,FName("None"))
      if valid(mat) then tint(mat,color) end
      groups[key]=m
    end
    m:AddInstance(v.math:MakeTransform({X=x,Y=y,Z=z},{Pitch=0,Yaw=angle or 0,Roll=0},
      {X=w/100,Y=d/100,Z=height/100}),false)
  end
  if level==1 then
    local function slab(color,r,corner,z,height)
      part(color,0,0,z,2*r,2*(r-corner),height)
      for _,s in ipairs({-1,1}) do
        part(color,0,s*(r-corner/2),z,2*(r-corner),corner,height)
        for _,t in ipairs({-1,1}) do
          part(color,s*(r-corner),t*(r-corner),z,corner*2,corner*2,height,0,true)
        end
      end
    end
    slab("dark",112,26,20,30)
    slab("white",127,32,49,32)
    slab("blue",128,33,67,10)
    slab("tread",124,30,83,22)
    part("dark",0,0,130,135,135,94)
    for _,x in ipairs({-95,95}) do
      for _,y in ipairs({-95,95}) do
        part("white",x,y,133,64,64,106,0,true)
        part("blue",x,y,96,66,66,10,0,true)
      end
    end
    slab("metal",123,28,185,20)
    slab("white",127,32,210,35)
    slab("blue",125,30,230,9)
    slab("white",119,28,240,12)
    part("dark",0,0,249,106,106,8,0,true)
    part("blue",0,0,254,89,89,6,0,true)
    for i=0,3 do
      local deg=i*90
      local dx,dy=math.cos(math.rad(deg)),math.sin(math.rad(deg))
      local function trim(c,x,y,z,w,d,height,yaw,key)
        part(c,x*dx-y*dy,x*dy+y*dx,z,w,d,height,deg+(yaw or 0),false,key)
      end
      trim("tread",91,0,97,54,130,8)
      for j=0,3 do trim("metal",76+j*13,0,103,7,126,5) end
      for _,s in ipairs({-1,1}) do
        trim("dark",92,s*66,139,58,9,75)
        trim("yellow",115,s*65,112,18,8,13)
        trim("metal",115,s*74,169,16,20,9)
      end
      trim("dark",126,0,209,6,89,22)
      trim("stop",130,0,209,5,72,10,0,"lamp"..(i+1))
      trim("dark",87,0,247,26,57,4)
      trim("stop",87,0,250,13,44,4,0,"lamp"..(i+1))
      trim("white",21,0,259,34,10,5)
    end
    root:SetVisibility(false,false)
    return groups
  elseif level==0 then
    -- Low cassette keeps both native pull handles exposed.
    part("dark",0,0,22,101,119,38)
    part("white",0,0,50,106,131,20)
    part("blue",0,0,63,102,124,8)
    part("dark",0,0,70,78,87,9)
    for x=-30,30,15 do part("metal",x,0,76,11,79,6) end
    for _,side in ipairs({-1,1}) do
      part(side==1 and "yellow" or "ready",0,side*62,74,45,25,11)
      for _,x in ipairs({-41,41}) do part("white",x,side*52,74,14,24,16) end
    end
    root:SetVisibility(false,false)
    return groups
  elseif level then
    local c=({"blue","ready","yellow","stop"})[level]
    part("dark",0,0,333,51,255,41)
    part(c,0,0,356,54,213,9)
    for _,side in ipairs({-1,1}) do
      part("blue",0,side*132,330,52,29,53)
      part("dark",side*19,0,198,23,32,220)
      part(c,side*32,0,198,6,13,157)
      for i=1,level do part("white",side*27,(i-(level+1)/2)*29,333,6,16,24) end
      if level==4 then
        for _,sign in ipairs({-1,1}) do
          local i=side==1 and (sign==1 and 1 or 2) or (sign==1 and 4 or 3)
          part("dark",side*20,sign*76,196,16,95,21)
          for j=1,i do part("yellow",side*30,sign*76+(j-(i+1)/2)*19,196,6,11,14) end
        end
      end
    end
    return groups
  end
  part("dark",0,0,37,96,55,67)
  part("white",0,0,75,109,66,21)
  part("blue",0,0,88,84,47,7)
  for j=-1,1 do part("yellow",j*22,0,95,11,30,7) end
  root:SetVisibility(false,false)
  return groups
end
local function signal(part,a,node)
  local front,right=a:GetActorForwardVector(),a:GetActorRightVector()
  local function dot(a,b)return a.X*b.X+a.Y*b.Y+a.Z*b.Z end
  local colors={}
  if node then
    for _,f in ipairs(node.edges) do
      local x,y=dot(front,f.outward),dot(right,f.outward)
      local j=math.abs(x)>math.abs(y) and (x>0 and 1 or 3) or (y>0 and 2 or 4)
      colors[j]=node.offline and "stop" or (f.role=="out" and "ready" or "yellow")
    end
  end
  part.colors=part.colors or {}
  for j=1,4 do
    local m=part.groups["lamp"..j]
    local color=colors[j] or "metal"
    if valid(m) and part.colors[j]~=color then
      local mat=m:GetMaterial(0)
      if valid(mat) then tint(mat,color);part.colors[j]=color end
    end
  end
end
local function shell(a,A,closed)
  local parts=a:K2_GetComponentsByClass(StaticFindObject("/Script/Engine.StaticMeshComponent"))
  for i=1,#parts do
    local m=parts[i]:get()
    if valid(m) then
      local key=m:GetFName():ToString()
      if key=="Root" or key=="StaticMesh" or key=="StaticMesh1" then m:SetVisibility(not closed,false) end
    end
  end
  local c=a:GetComponentByClass(A.cls)
  if not valid(c) then return end
  for i=1,#c.Slots do
    local s=c.Slots[i]
    if s.SlotTier==1 and not s.bIsBodySlot then
      local ref={Component=c,SlotName=s.Name}
      if A.st:SlotValid(ref) then A.st:SetSlotHidden(ref,closed) end
    end
  end
end
function V.equipment(v,pc,now,R,nodes,A)
  if now<(v.nextDevice or 0) then return end
  v.nextDevice=now+.35
  local here=pc.Pawn:K2_GetActorLocation()
  local seen={}
  local held=pc.Pawn.HeldItem
  local placing=valid(held) and held:GetClass():GetFName():ToString()=="IF_Roll_C"
  local mounted={}
  for _,n in ipairs(nodes) do if n.level==1 then mounted[n.device:GetAddress()]=n end end
  for i,class in ipairs({"IF_Roll_C","IF_Junction_C","IF_Sorter_C","IF_Logic_C","IF_Filter_C"}) do
    for _,a in ipairs(FindAllOf(class) or {}) do
      if valid(a) and not a.bHidden and R.distance(a:K2_GetActorLocation(),here)<3500 then
        local id=a:GetAddress()
        local part=v.devices and v.devices[id]
        if not part then part={groups=equipment(a,({0,1,2,4})[i])} end
        seen[id]=part
        local visible=i==1 or i==5 or not a.REP_ShouldExpand
        if i==2 and part.groups then
          visible=visible and not placing
          if part.visible~=visible then shell(a,A,visible) end
          if visible then signal(part,a,mounted[id]) end
        end
        if part.visible~=visible then
          for _,m in pairs(part.groups or {}) do if valid(m) then m:SetVisibility(visible,false) end end
          part.visible=visible
        end
      end
    end
  end
  for id,part in pairs(v.devices or {}) do
    if not seen[id] then
      for _,m in pairs(part.groups or {}) do if valid(m) then seen[id]=part;break end end
    end
  end
  v.devices=seen
end
local function build(v,h,l,world)
  local a,b=l.s.pos,l.t.pos
  local direction={X=b.X-a.X,Y=b.Y-a.Y,Z=b.Z-a.Z}
  local r=v.math:MakeRotFromXZ(direction,l.s.up)
  local rot={Pitch=r.Pitch,Yaw=r.Yaw,Roll=r.Roll}
  h.path=l.path
  if h.path then a=h.path.origin;rot={Pitch=0,Yaw=0,Roll=0} end
  local actor=world:SpawnActor(v.cls,a,rot)
  assert(valid(actor),"belt anchor unavailable")
  h.actor=actor
  actor:SetActorEnableCollision(false)
  actor.StaticMeshComponent:SetMobility(2)
  actor:K2_SetActorLocationAndRotation(a,rot,false,{},true)
  h.plan=B.layout(l.len,l.s.tier,h.detail,l.s.mode=="crane",h.path~=nil)
  h.parts=0
  for _,group in pairs(h.plan.groups) do
    local m=component(v,h,true)
    m:SetStaticMesh(group.round and valid(v.drum) and v.drum or v.cube)
    local mat=m:CreateDynamicMaterialInstance(0,v.material,FName("None"))
    if valid(mat) then
      tint(mat,l.ghost and (group.color=="dark" and "blue" or "ready") or group.color)
      if group.color=="ready" and not l.ghost then h.light=mat end
    end
    if group.moving and not l.ghost then h.treads=m;h.plates=group;h.phases={} end
    if h.path then
      for _,tr in ipairs(T.instances(h.path,group)) do m:AddInstance(tr,false) end
    else
      for _,p in ipairs(group) do
        local tr=v.math:MakeTransform({X=p[1],Y=p[2],Z=p[3]},
          {Pitch=p[7],Yaw=p[8],Roll=p[9]},{X=p[4],Y=p[5],Z=p[6]})
        m:AddInstance(tr,false)
      end
    end
    h.parts=h.parts+1
  end
  h.plan.groups=nil
end
local function shift(m,x,z)
  m:K2_SetRelativeLocation({X=x,Y=0,Z=z},false,{},true)
end
-- Borrow the live nugget's visible component. No inventory actors or physics.
local function bind(v,h,i,x)
  local source=x.item.StaticMesh
  if not valid(source) or not valid(source.StaticMesh) then return end
  if not source:IsVisible() and not v.hidden[x.id] then return end
  local t=h.cargo[i]
  if not t then
    local m=component(v,h,false)
    m:K2_SetRelativeRotation({Pitch=0,Yaw=0,Roll=180},false,{},true)
    m:SetRelativeScale3D({X=.77,Y=.77,Z=.77})
    t={mesh=m};h.cargo[i]=t
  end
  if t.id~=x.id then
    local mesh=source.StaticMesh
    local box=mesh:GetBoundingBox()
    t.z=h.plan.top+box.Max.Z*.77-2
    if not valid(t.mesh.StaticMesh) or t.mesh.StaticMesh:GetAddress()~=mesh:GetAddress() then
      if not t.mesh:SetStaticMesh(mesh) then return end
    end
    for j=0,source:GetNumMaterials()-1 do t.mesh:SetMaterial(j,source:GetMaterial(j)) end
    t.id=x.id
    t.mesh:SetVisibility(true,false)
  end
  v.visible[x.id]=true
  if source:IsVisible() then
    v.hidden[x.id]=source
    source:SetVisibility(false,false)
  end
  return t
end
local function sync(v,h,l,now,limit)
  h.paused=l.paused
  now=l.paused or now
  local jam=l.offline or not l.t.empty
  if h.jam~=jam and valid(h.light) then tint(h.light,jam and "stop" or "ready") end
  h.jam=jam
  local entries=l.traffic or {}
  local byId={}
  for _,x in ipairs(l.s.items) do byId[x.id]=x end
  local n=0
  h.sample=now
  for i,e in ipairs(entries) do
    if n>=limit or not h.treads then break end
    local x=byId[e.id]
    if x and valid(x.item) and B.position(h.plan,e.start,e.finish,now,i) then
      local t=bind(v,h,n+1,x)
      if t then
        t.start=e.start;t.finish=e.finish;t.index=i
        n=n+1
      end
    end
  end
  for i=n+1,#h.cargo do
    local t=h.cargo[i]
    if t.id then t.mesh:SetVisibility(false,false);t.id=nil end
  end
  h.active=n
  h.stall=entries[1] and entries[1].finish
  return n
end
function V.animate(v,now)
  for _,h in pairs(v.spans or {}) do
    if valid(h.actor) and valid(h.treads) then
      local dt=math.max(0,math.min(now-h.last,.16))
      h.last=now
      if not h.paused and (not h.stall or now<h.stall) then
        h.phase=(h.phase+dt*h.speed)%h.plan.pitch
        if h.path then
          local index=math.floor(16*h.phase/h.plan.pitch)
          if h.index~=index then
            local data=h.phases[index]
            if not data then
              data=T.instances(h.path,h.plates,(index/16-.5)*h.plan.pitch)
              h.phases[index]=data
            end
            h.treads:BatchUpdateInstancesTransforms(0,data,false,true,true)
            h.index=index
          end
        else shift(h.treads,h.phase-h.plan.pitch/2,0) end
      end
      for i=1,h.active do
        local t=h.cargo[i]
        local clock=h.paused or (h.stall and h.stall<=h.sample and h.sample or now)
        local x=B.position(h.plan,t.start,t.finish,clock,t.index)
        if x and t.at~=x and valid(t.mesh) then
          if h.path then
            local pos,rot=T.cargo(h.path,x,t.z)
            t.mesh:K2_SetRelativeLocationAndRotation(pos,rot,false,{},true)
          else shift(t.mesh,x,t.z) end
          t.at=x
        end
      end
    end
  end
end
function V.draw(v,world,pc,routes,now,quality,R)
  if quality==0 or not valid(pc) or not valid(pc.Pawn) or #routes==0 then
    V.clear(v);return 0
  end
  if (not valid(v.cls) or not valid(v.cube) or not valid(v.material)) and not init(v) then v.cls=nil;return 0 end
  v.spans=v.spans or {}
  v.hidden=v.hidden or {};v.visible={}
  local here=pc.Pawn:K2_GetActorLocation()
  local list={}
  for _,l in ipairs(routes) do
    l.dist=math.min(R.distance(here,l.s.pos),R.distance(here,l.t.pos))
    if l.path then
      for _,point in ipairs(l.path) do
        local p,o=point.p,l.path.origin
        l.dist=math.min(l.dist,math.sqrt((here.X-o.X-p.X)^2+(here.Y-o.Y-p.Y)^2+(here.Z-o.Z-p.Z)^2))
      end
    end
    if l.dist<5000 then list[#list+1]=l end
  end
  table.sort(list,function(a,b)
    local x=a.dist-(v.spans[a.key] and 55 or 0)
    local y=b.dist-(v.spans[b.key] and 55 or 0)
    if x==y then return a.key<b.key end
    return x<y
  end)
  local budget=quality==1 and 8 or 24
  local keep={}
  local n,created=0,0
  for i=1,math.min(#list,quality==1 and 8 or 16) do
    local l=list[i]
    local h=v.spans[l.key]
    local detail=0
    if i<=(quality==1 and 3 or 7) and l.dist<((h and h.detail>0) and 2450 or 2200) then
      detail=i<=(quality==1 and 1 or 3) and l.dist<1600 and 2 or 1
    end
    if h and (not valid(h.actor) or h.path~=l.path or R.distance(h.a,l.s.pos)>6 or R.distance(h.b,l.t.pos)>6) then
      destroy(h);v.spans[l.key]=nil;h=nil
    end
    if (not h or h.detail~=detail) and created<1 then
      local previous=h
      h={a=l.s.pos,b=l.t.pos,detail=detail,cargo={},active=0,last=now,phase=0,speed=100*R.levels[l.s.tier].speed}
      local ok,msg=pcall(build,v,h,l,world)
      if not ok then destroy(h);error(msg) end
      v.spans[l.key]=h;destroy(previous)
      if not h.path then h.speed=h.speed*math.max(.1,(h.plan.to-h.plan.from-92)/l.len) end
      created=created+1
    end
    if h then
      keep[l.key]=true
      local count=sync(v,h,l,now,budget)
      budget=budget-count
      n=n+h.parts+count
    end
  end
  for k,h in pairs(v.spans) do if not keep[k] then destroy(h);v.spans[k]=nil end end
  for id in pairs(v.hidden) do if not v.visible[id] then V.reveal(v,id) end end
  V.animate(v,now)
  return n
end
-- One instanced projection per moving span. Never create collision or traffic
-- for a preview, and never reconstruct a complete belt for each mouse sample.
function V.project(v,world,ghosts)
  v.projections=v.projections or {}
  local keep={}
  for _,l in ipairs(ghosts) do
    if not valid(v.cls) and not init(v) then return end
    local function endPoint(f)
      return {X=f.pos.X+106*f.up.X,Y=f.pos.Y+106*f.up.Y,Z=f.pos.Z+106*f.up.Z}
    end
    local a,b=endPoint(l.s),endPoint(l.t)
    local h=v.projections[l.key]
    if not h or not valid(h.actor) then
      local actor=world:SpawnActor(v.cls,a,{Pitch=0,Yaw=0,Roll=0})
      if not valid(actor) then return end
      actor:SetActorEnableCollision(false)
      actor.StaticMeshComponent:SetMobility(2)
      h={actor=actor,origin=a};v.projections[l.key]=h
      h.mesh=component(v,h,true);h.mesh:SetStaticMesh(v.cube)
      h.mat=h.mesh:CreateDynamicMaterialInstance(0,v.material,FName("None"))
    end
    keep[l.key]=true
    if valid(h.mat) then tint(h.mat,l.blocked and "stop" or "ready") end
    local function sample(t)
      t=.5+(t-.5)*(l.grow or 1)
      if l.path then return T.world(l.path,t*l.path.len,0,0) end
      return {X=a.X+t*(b.X-a.X),Y=a.Y+t*(b.Y-a.Y),Z=a.Z+t*(b.Z-a.Z)}
    end
    local data={}
    for i=1,24 do
      local x,y=sample((i-1)/24),sample(i/24)
      local delta={X=y.X-x.X,Y=y.Y-x.Y,Z=y.Z-x.Z}
      local len=math.sqrt(delta.X^2+delta.Y^2+delta.Z^2)
      local p={X=(x.X+y.X)/2-h.origin.X,Y=(x.Y+y.Y)/2-h.origin.Y,Z=(x.Z+y.Z)/2-h.origin.Z}
      local frame=l.path and T.frame(l.path,(.5+((i-.5)/24-.5)*(l.grow or 1))*l.path.len)
      local rot=v.math:MakeRotFromXZ(delta,frame and frame.u or l.s.up)
      local right=frame and frame.r or l.s.node.right
      local function beam(off,width,scale,z)
        local pos={X=p.X+off*right.X,Y=p.Y+off*right.Y,Z=p.Z+off*right.Z}
        data[#data+1]=v.math:MakeTransform(pos,rot,{X=math.max(1,len*scale)/100,Y=width,Z=z})
      end
      beam(-65,.07,1.05,.085);beam(65,.07,1.05,.085)
      beam(0,(i==1 or i==24) and 1.34 or 1.2,.12,.04)
      for _,sign in ipairs({-1,1}) do
        local tip=((i-1)%4)
        beam(sign*(36-tip*10),.12,1,.05)
      end
    end
    if not h.ready then
      for _,t in ipairs(data) do h.mesh:AddInstance(t,false) end
      h.ready=true
    else h.mesh:BatchUpdateInstancesTransforms(0,data,false,true,true) end
  end
  for k,h in pairs(v.projections) do if not keep[k] then destroy(h);v.projections[k]=nil end end
end
return V
