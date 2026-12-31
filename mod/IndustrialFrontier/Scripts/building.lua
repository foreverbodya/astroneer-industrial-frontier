-- Structures are rebuilt from normal replicated platform markers.
-- One static mesh per marker, independent of graphics quality.
local B={}
local profiles={
  ["5100"]={4}, ["4200"]={8}, ["3300"]={16}, ["2400"]={32},
  ["5010"]={4,1}, ["4020"]={8,1}, ["3030"]={16,1}, ["2040"]={32,1},
  ["5001"]={4,-1}, ["4002"]={8,-1}, ["3003"]={16,-1}, ["2004"]={32,-1}
}
function B.shape(code)
  local s=profiles[code]
  if not s then return end
  local span,side=s[1],s[2]
  if side then return {X=0.16,Y=span,Z=4},(160+span*50)*side,200 end
  return {X=span,Y=span,Z=0.16},160+span*50,-8
end
local function valid(x) return x and x:IsValid() end
local function destroy(x) if valid(x.actor) then x.actor:K2_DestroyActor() end end
function B.update(scene,world,ports)
  local keep={}
  for _,p in ipairs(ports) do
    local size,offset,z=B.shape(p.code)
    if size then
      local pad=p.actor:GetAttachParentActor()
      if valid(pad) then
        local pos,up,f=pad:K2_GetActorLocation(),pad:GetActorUpVector(),pad:GetActorForwardVector()
        local target={}
        for _,k in ipairs({"X","Y","Z"}) do target[k]=pos[k]+offset*f[k]+z*up[k] end
        local r=pad:K2_GetActorRotation()
        local rot={Roll=r.Roll,Pitch=r.Pitch,Yaw=r.Yaw}
        local old=scene[p.id]
        local key=("%s/%.0f/%.0f/%.0f/%.1f/%.1f/%.1f"):format(p.code,target.X,target.Y,target.Z,r.Roll,r.Pitch,r.Yaw)
        if old and valid(old.actor) and old.key==key then keep[p.id]=true
        else
          if old then destroy(old);scene[p.id]=nil end
          local cls=StaticFindObject("/Script/Engine.StaticMeshActor")
          local cube=StaticFindObject("/Engine/BasicShapes/Cube.Cube")
          if valid(cls) and valid(cube) then
            local actor=world:SpawnActor(cls,target,rot)
            if valid(actor) then
              scene[p.id]={actor=actor,key=key}
              actor:SetActorEnableCollision(false)
              local sm=actor.StaticMeshComponent
              sm:SetMobility(2)
              sm:SetCastShadow(false)
              if sm:SetStaticMesh(cube) then
                actor:SetActorScale3D(size)
                sm:SetCollisionProfileName(FName("BlockAll"),true)
                sm:SetCollisionEnabled(3)
                actor:SetActorEnableCollision(true)
                keep[p.id]=true
              end
            end
          end
        end
      end
    end
  end
  for k,o in pairs(scene) do if not keep[k] then destroy(o);scene[k]=nil end end
end
return B
