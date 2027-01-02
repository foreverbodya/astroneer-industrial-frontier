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
