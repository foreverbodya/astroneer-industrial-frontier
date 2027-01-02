-- Collision is independent of visual quality. One segmented, pawn-only deck
-- per nearby span. Carry is an extra swept displacement, never a possession.
local W={}
local function valid(a)return a and a:IsValid() end
local function sub(a,b)return {X=a.X-b.X,Y=a.Y-b.Y,Z=a.Z-b.Z} end
local function dot(a,b)return a.X*b.X+a.Y*b.Y+a.Z*b.Z end
local function clear(h)
  if valid(h.actor) then h.actor:K2_DestroyActor() end
end
function W.clear(s)
  for _,h in pairs(s.deck or {}) do clear(h) end
  s.deck={};s.players={};s.last=nil
end
local function make(s,world,path,T)
  local actor=world:SpawnActor(s.cls,path.origin,{Pitch=0,Yaw=0,Roll=0})
  if not valid(actor) then return end
  local h={actor=actor,path=path}
  actor.StaticMeshComponent:SetCollisionEnabled(0)
  local n=math.ceil(path.len/(path.straight and 120 or 55))
  local d=path.len/n
  h.frames={}
  for i=1,n do
    local x=(i-.5)*d
    local tr=T.mesh(path,{x,0,T.deck-6,(d+4)/100,1.43,.14,0,0,0})
    local m=actor:AddComponentByClass(s.box,false,tr,false)
    if not valid(m) then clear(h);return end
    m:SetBoxExtent({X=50,Y=50,Z=50},false)
    m:SetCollisionProfileName(FName("BlockAll"),true)
    m:SetCollisionResponseToAllChannels(0)
    m:SetCollisionResponseToChannel(2,2)
    m:SetCollisionEnabled(3)
    local f=T.frame(path,x)
    f.extent=d*.5+4
    h.frames[i]=f
  end
  actor:SetActorEnableCollision(true)
  return h
end
function W.update(s,world,links,pc,auth,R,now)
  if #links==0 then
    if not s.deck or next(s.deck) then W.clear(s) end
    return
  end
  if not valid(s.cls) then
    s.cls=StaticFindObject("/Script/Engine.StaticMeshActor")
    s.box=StaticFindObject("/Script/Engine.BoxComponent")
    s.deck={}
  end
  if not valid(s.box) then return end
  local players={}
  if auth then
    for _,a in ipairs(FindAllOf("DesignAstro_C") or {}) do
      if valid(a) and a:GetWorld():GetAddress()==world:GetAddress() and valid(a.Controller) then players[#players+1]=a end
    end
  elseif valid(pc) and valid(pc.Pawn) and pc.Pawn:GetClass():GetFName():ToString()=="DesignAstro_C" then
    players[1]=pc.Pawn
  end
  -- The owning Astro client submits its own position in ServerMove.
  -- The dedicated server needs collision but must not advance the pawn twice.
  s.players=valid(pc) and pc:IsLocalController() and valid(pc.Pawn) and
    pc.Pawn:GetClass():GetFName():ToString()=="DesignAstro_C" and {pc.Pawn} or {}
  local keep={}
  for _,l in ipairs(links) do
    if l.path and l.s.mode=="belt" then
      for _,a in ipairs(players) do
        if R.distance(a:K2_GetActorLocation(),R.track.world(l.path,l.len*.5,0,0))<l.len*.5+850 then
          local h=s.deck[l.key]
          if h and (h.path~=l.path or not valid(h.actor)) then clear(h);h=nil end
          if not h then h=make(s,world,l.path,R.track);s.deck[l.key]=h end
          if h then
            local q=l.traffic and l.traffic[1]
            h.speed=(l.offline or q and q.finish<=now and not l.t.empty) and 0 or R.levels[l.s.tier].speed*100
            keep[l.key]=true
          end
          break
        end
      end
    end
  end
  for key,h in pairs(s.deck) do if not keep[key] then clear(h);s.deck[key]=nil end end
end
function W.contact(deck,feet)
  local selected,axis,minimum
  for _,h in pairs(deck) do
    local pos=sub(feet,h.path.origin)
    if dot(pos,pos)<(h.path.len+200)^2 then
      for _,f in ipairs(h.frames) do
        local v=sub(pos,f.p)
        local z,y,x=dot(v,f.u),dot(v,f.r),dot(v,f.f)
        if z>=-8 and z<=14 and math.abs(y)<=73 and math.abs(x)<=f.extent then
          local d=x*x+y*y+z*z
          if not minimum or d<minimum then selected=h;axis=f.f;minimum=d end
        end
      end
    end
  end
  return selected,axis
end
function W.tick(s,now)
  local dt=math.min(.065,math.max(0,now-(s.last or now)))
  s.last=now
  if dt==0 or not next(s.deck) then return end
  for _,a in ipairs(s.players or {}) do
    if valid(a) and valid(a.AstroMovementComponent) and valid(a.CapsuleComponent) and not valid(a:GetAttachParentActor()) then
      local m=a.AstroMovementComponent
      if m.CurrentMovementMode==0 then
        local p,u=a:K2_GetActorLocation(),a:GetActorUpVector()
        local z=a.CapsuleComponent:GetScaledCapsuleHalfHeight()
        local h,f=W.contact(s.deck,{X=p.X-z*u.X,Y=p.Y-z*u.Y,Z=p.Z-z*u.Z})
        if h and h.speed>0 then
          local d=dt*h.speed
          a:K2_AddActorWorldOffset({X=d*f.X,Y=d*f.Y,Z=d*f.Z},true,{},false)
        end
      end
    end
  end
end
return W
