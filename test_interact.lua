local dir="mod/IndustrialFrontier/Scripts/"
local I=dofile(dir.."interact.lua")
local P=dofile(dir.."plans.lua")
local T=dofile(dir.."track.lua")
local function v(x,y,z)return {X=x,Y=y,Z=z} end
local function rack(x,y,z)
  return {mode="belt",pos=v(x,y,z),up=v(0,0,1),front=v(1,0,0),right=v(0,1,0),center=v(0,0,0),tier=2,pad=x,body=1}
end
local function span(key,z)
  local a,b=rack(0,0,z),rack(900,370,z)
  local path=assert(T.build(a,b,2000))
  return {s=a,t=b,path=path,key=key}
end
local low,high=span("low",120000),span("high",120300)
local spans={low=true,high=true}
local o=T.world(high.path,high.path.len*.32,0,600)
local down=v(0,0,-1)
local function hit(list,drawn,d,here)
  return I.pick(list,drawn,T,o,d or down,here or high.s.pos)
end
assert(hit({low,high},spans)==high)
assert(hit({high,low},spans)==high)
assert(hit({low,high},{low=true})==low)
assert(not hit({low,high},{}) and not hit({high},spans,v(0,0,1)))
assert(not hit({high},spans,down,v(0,0,0)))
o.Y=o.Y+500
assert(not hit({high},spans))
local state={records={},write=false}
local api={near=P.near,commit=function(plan,rows) plan.records=rows;return true end}
assert(not I.reverse(state,low,api))
state.write=true
assert(I.reverse(state,low,api) and #state.records==1)
assert(state.records[1].a==low.t.pos and state.records[1].tier==2)
assert(not I.reverse(state,low,api))
low.s,low.t=low.t,low.s;low.s.pair=1;low.t.pair=1
assert(I.reverse(state,low,api) and #state.records==1)
assert(state.records[1].a==low.t.pos)
assert(not I.reverse(state,low,api))
state.error=true
assert(not I.reverse(state,high,api))
print("OK: cursor on bends, depth, range, hidden belts, host permissions, reversal, stale clicks")
-- Host inventory harness. Never occupy aux sockets or overwrite a full backpack.
local files={}
local env=setmetatable({StaticFindObject=function()return {IsValid=function()return true end}end,
  io={open=function(path,mode)
    if mode=="rb" and not files[path] then return nil end
    return {read=function()return files[path]end,close=function()return true end,
      write=function(_,s)files[path]=s;return true end}
  end}},{__index=_G})
local K=assert(loadfile(dir.."handset.lua","t",env))()
local function obj(t)
  t=t or {};t.IsValid=function()return true end;return t
end
local comp=obj({Slots={}})
local pc=obj({HasAuthority=function()return true end,PlayerState=obj({PlayerId=2}),
  Pawn=obj({GetBackpack=function()return obj({GetComponentByClass=function()return comp end}) end})})
local content,issued,visual={},0,0
local V={handset=function()visual=visual+1 end}
local function make(id)
  return obj({GetAddress=function()return id end,GetClass=function()return {
    GetFName=function()return {ToString=function()return id==77 and "World_Chesspiece_Rook02_BP_C" or "Other" end} end} end})
end
for i=0,8 do
  local index=i
  comp.Slots[i+1]={SlotTier=1,bCanHoldItem=true,Name={id=i,ToString=function()
    return index==0 and "Aux Slot Right" or "Item Slot "..index end}}
  if i>0 then content[i]=make(i) end
end
local A={tools={IsSlotReserved=function(_,s)return s.SlotName.id==3 end},st={
  SlotValid=function()return true end,
  GetSlotPrimaryItem=function(_,s)return content[s.SlotName.id]end,
  SpawnActorInSlot=function(_,s)
    local i=s.SlotName.id;assert(i==4 and not content[i])
    issued=issued+1;content[i]=make(77);return content[i]
  end}}
local h={auth=true,write=true,path="temp/belts_test_2",dir="temp/"}
local u={getKit=true}
K.update(u,h,pc,A,V,1)
assert(issued==0)
content[3]=nil;u.getKit=true;K.update(u,h,pc,A,V,2)
assert(issued==0)
content[4]=nil;u.getKit=true;K.update(u,h,pc,A,V,3)
K.update(u,h,pc,A,V,4)
assert(issued==1 and visual==1 and u.kit.index=="4" and u.kit.inBag)
content[1],content[4]=content[4],content[1]
K.update(u,h,pc,A,V,5)
assert(u.kit.index=="1" and visual==1)
local restored={}
K.update(restored,h,pc,A,V,6)
assert(restored.kit.inBag and restored.kit.index=="1" and visual==2)
content[1]=nil;restored.getKit=true;K.update(restored,h,pc,A,V,7)
assert(not restored.kit.inBag and issued==1)
print("OK: handset full bag, reserved slots, grant, relocation, restore, duplicate prevention")
