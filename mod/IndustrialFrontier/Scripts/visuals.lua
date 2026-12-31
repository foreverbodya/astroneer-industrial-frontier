-- Local-only dynamic geometry. No collisions or shadows. Bounded by scene profile.
local V={}
local function valid(o) return o and o:IsValid() end
local function plus(p,v,n) return {X=p.X+v.X*n,Y=p.Y+v.Y*n,Z=p.Z+v.Z*n} end
local function diff(a,b) return {X=a.X-b.X,Y=a.Y-b.Y,Z=a.Z-b.Z} end
local function render(v,i,shape,pos,rot,scale)
  local t=v.pool[i]
  if not t or not valid(t.actor) then
    local actor=v.world:SpawnActor(v.cls,pos,rot)
    if not valid(actor) then return end
    actor:SetActorEnableCollision(false)
    local mesh=actor.StaticMeshComponent
    mesh:SetMobility(2)
    mesh:SetCastShadow(false)
    t={actor=actor,mesh=mesh}; v.pool[i]=t
  end
  if t.shape~=shape then t.mesh:SetStaticMesh(shape);t.shape=shape end
  t.actor:SetActorScale3D(scale)
  t.actor:K2_SetActorLocationAndRotation(pos,rot,false,{},true)
end
function V.clear(v)
  for _,t in pairs(v.pool or {}) do if valid(t.actor) then t.actor:K2_DestroyActor() end end
  v.pool={}
end
function V.draw(v,world,pc,routes,now,quality,R)
  if quality==0 or not valid(pc) or not valid(pc.Pawn) then V.clear(v); return 0 end
  if not valid(v.cls) then
    v.cls=StaticFindObject("/Script/Engine.StaticMeshActor")
    v.cube=StaticFindObject("/Engine/BasicShapes/Cube.Cube")
    v.ball=StaticFindObject("/Engine/BasicShapes/Sphere.Sphere")
    v.math=StaticFindObject("/Script/Engine.Default__KismetMathLibrary")
  end
  if not valid(v.cube) or not valid(v.cls) or not valid(v.math) then return 0 end
  v.world=world;v.pool=v.pool or {}
  local here=pc.Pawn:K2_GetActorLocation()
  local list={}
  for _,l in ipairs(routes) do
    l.dist=math.min(R.distance(here,l.s.pos),R.distance(here,l.t.pos))
    if l.dist<5000 then list[#list+1]=l end
  end
  table.sort(list,function(a,b) return a.dist<b.dist end)
  local n=0
  for i=1,math.min(#list,quality==1 and 8 or 16) do
    local l=list[i]
    local a,b=plus(l.s.pos,l.s.up,26),plus(l.t.pos,l.t.up,26)
    local axis=diff(b,a)
    local r=v.math:MakeRotFromXZ(axis,l.s.up)
    local rot={Pitch=r.Pitch,Yaw=r.Yaw,Roll=r.Roll}
    local len=R.distance(a,b)
    n=n+1;render(v,n,v.cube,plus(a,axis,0.5),rot,{X=len/100,Y=l.s.mode=="crane" and 0.13 or 0.32,Z=0.055})
    if quality>1 and l.dist<=1800 and valid(v.ball) then
      local count=math.min(3,#l.s.items)
      for j=1,count do
        local phase=(now*R.levels[l.s.tier].speed*100/math.max(1,len)+j/count)%1
        if not l.t.empty then phase=1-0.09*j end
        n=n+1;render(v,n,v.ball,plus(plus(a,axis,phase),l.s.up,11),rot,{X=0.16,Y=0.16,Z=0.16})
      end
    end
  end
  for i,t in pairs(v.pool) do if i>n then
    if valid(t.actor) then t.actor:K2_DestroyActor() end
    v.pool[i]=nil
  end end
  return n
end
return V
