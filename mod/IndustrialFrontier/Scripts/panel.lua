-- One world-space control surface. Keep native inventory drag, replication
-- and save ownership on the device. Slot indices are independent of array order.
local M={}
function M.cell(program,j)
  if not program then
    if j<=2 then return 0,(j-1.5)*148,"blue" end
    return
  end
  local col=({1,2,3,4,2,3,4,1})[j]
  local bottom=j<=4
  return bottom and -73 or 73,(col-2.5)*148,col==4 and "blue" or bottom and "violet" or "ready",col
end
function M.draw(program,part)
  local w,d=program and 306 or 152,program and 610 or 312
  part("dark",0,0,295,w,d,21)
  part("white",0,0,306,w-8,d-8,6)
  part("dark",0,0,312,w-16,d-16,6)
  for j=1,program and 8 or 2 do
    local x,y,color,col=M.cell(program,j)
    part(color,x,y,316,132,132,5)
    part("tread",x,y,319,118,118,4)
    if col and col<4 and j<=3 then
      for i=1,col do part("white",x-55,y+(i-(col+1)/2)*15,323,10,9,4) end
    end
  end
end
function M.layout(a,A,program,open,changed)
  local c=a:GetComponentByClass(A.cls)
  if not c:IsValid() then return end
  local mathlib=StaticFindObject("/Script/Engine.Default__KismetMathLibrary")
  for i=1,#c.Slots do
    local s=c.Slots[i]
    local num=s.Name:ToString():match("^ChildSlot(%d*)$")
    if num then
      local j=(tonumber(num) or 0)+1
      local ref={Component=c,SlotName=s.Name}
      local x,y=M.cell(program,j)
      local show=open and x~=nil
      local offset=(j==1 or j==2 or j==5 or j==8) and 20.3 or -19.2
      local p=show and {X=x-offset,Y=y,Z=143} or
        {X=(j%2==0 and 50 or -50)-offset,Y=((j-1)%4<2 and 50 or -50),Z=j<=4 and -173 or -63}
      if changed then
        A.st:SetSlotRelativeTransform(ref,mathlib:MakeTransform(p,{Pitch=0,Yaw=0,Roll=0},{X=1,Y=1,Z=1}))
        A.st:SetSlotHidden(ref,not show)
      end
      -- Slot transforms alone do not update a previously attached item.
      local item=A.st:GetSlotPrimaryItem(ref)
      if item:IsValid() and item:GetMotionState()==2 then
        local parent=item:GetAttachParentActor()
        if parent:IsValid() and parent:GetAddress()==a:GetAddress() then
          local t=A.st:GetSlotTransform(ref)
          local anchor,up=t.Translation,a:GetActorUpVector()
          local z=item:GetClass():GetFName():ToString():match("^ResourceNugget") and 35 or 0
          local to={X=anchor.X+z*up.X,Y=anchor.Y+z*up.Y,Z=anchor.Z+z*up.Z}
          local from=item:K2_GetActorLocation()
          if (from.X-to.X)^2+(from.Y-to.Y)^2+(from.Z-to.Z)^2>4 then
            item:K2_SetActorLocationAndRotation(to,a:K2_GetActorRotation(),false,{},true)
          end
        end
      end
    end
  end
end
return M
