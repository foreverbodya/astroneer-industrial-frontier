-- Local-only geometry. No shadows or collision. Static parts are moved only on change.
local V={}
local function valid(o) return o and o:IsValid() end
local function plus(p,v,n) return {X=p.X+v.X*n,Y=p.Y+v.Y*n,Z=p.Z+v.Z*n} end
local function diff(a,b) return {X=a.X-b.X,Y=a.Y-b.Y,Z=a.Z-b.Z} end
local graphite={R=0.034,G=0.059,B=0.092,A=1}
local snow={R=0.85,G=0.93,B=1,A=1}
local blue={R=0.008,G=0.19,B=0.54,A=1}
local amber={R=1,G=0.47,B=0.008,A=1}
local aqua={R=0.05,G=0.81,B=0.9,A=1}
local function render(v,i,shape,pos,rot,scale,color)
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
  if t.shape~=shape then t.mesh:SetStaticMesh(shape);t.shape=shape;t.color=nil end
  if t.color~=color and valid(v.material) then
    if not valid(t.mat) then t.mat=t.mesh:CreateDynamicMaterialInstance(0,v.material,FName("None")) end
    if valid(t.mat) then t.mat:SetVectorParameterValue(FName("Color"),color);t.color=color end
  end
  local key=("%.0f %.0f %.0f %.1f %.1f %.1f %.2f %.2f %.2f"):format(
    pos.X,pos.Y,pos.Z,rot.Pitch,rot.Yaw,rot.Roll,scale.X,scale.Y,scale.Z)
  if key~=t.key then
    t.actor:SetActorScale3D(scale)
    t.actor:K2_SetActorLocationAndRotation(pos,rot,false,{},true)
    t.key=key
  end
end
function V.clear(v)
  for _,t in pairs(v.pool or {}) do if valid(t.actor) then t.actor:K2_DestroyActor() end end
  v.pool={}
end
function V.draw(v,world,pc,routes,now,quality,R)
  if quality==0 or not valid(pc) or not valid(pc.Pawn) or #routes==0 then
    if v.pool and next(v.pool) then V.clear(v) end;return 0
  end
  if not valid(v.cls) or not valid(v.cube) then
    v.cls=StaticFindObject("/Script/Engine.StaticMeshActor")
    v.cube=StaticFindObject("/Engine/BasicShapes/Cube.Cube")
    v.ball=StaticFindObject("/Engine/BasicShapes/Sphere.Sphere")
    v.material=StaticFindObject("/Engine/BasicShapes/BasicShapeMaterial.BasicShapeMaterial")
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
    local crane=l.s.mode=="crane"
    local height=crane and 300 or 62
    local a,b=plus(l.s.pos,l.s.up,height),plus(l.t.pos,l.t.up,height)
    local axis=diff(b,a)
    local r=v.math:MakeRotFromXZ(axis,l.s.up)
    local rot={Pitch=r.Pitch,Yaw=r.Yaw,Roll=r.Roll}
    local side=v.math:GetRightVector(rot)
    local up=v.math:GetUpVector(rot)
    local len=math.max(R.distance(a,b),1)
    local mid=plus(a,axis,0.5)
    local function part(x,y,z,at,shade,rotation)
      n=n+1;render(v,n,v.cube,at,rotation or rot,{X=x/100,Y=y/100,Z=z/100},shade)
    end
    if crane then
      part(len,32,28,mid,amber)
      for _,j in ipairs({a,b}) do part(24,24,height,plus(j,up,-height/2),graphite) end
    else
      part(len,92,16,mid,graphite)
      if l.dist<2600 then
        for _,sign in ipairs({-1,1}) do part(len,9,24,plus(mid,side,sign*48),snow) end
        part(len,106,9,plus(mid,up,-10),blue)
        if len>280 then
          for _,sign in ipairs({-1,1}) do
            local dir=plus({X=axis.X/len,Y=axis.Y/len,Z=axis.Z/len},side,sign*0.9)
            local turn=v.math:MakeRotFromXZ(dir,up)
            part(45,12,2,plus(plus(mid,side,-sign*13),up,9),l.t.empty and amber or aqua,
              {Pitch=turn.Pitch,Yaw=turn.Yaw,Roll=turn.Roll})
          end
        end
      end
    end
    if quality>1 and l.dist<=1800 and valid(v.ball) then
      local count=math.min(3,#l.s.items)
      for j=1,count do
        local phase=(now*R.levels[l.s.tier].speed*100/len+j/count)%1
        if not l.t.empty then phase=1-0.09*j end
        n=n+1;render(v,n,v.ball,plus(plus(a,axis,phase),up,crane and -38 or 30),rot,
          {X=0.42,Y=0.42,Z=0.42},aqua)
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
