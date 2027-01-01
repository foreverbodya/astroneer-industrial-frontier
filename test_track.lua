local dir="mod/IndustrialFrontier/Scripts/"
local R=dofile(dir.."routes.lua")
local T=R.track
local B=dofile(dir.."belt.lua")
local origin={X=0,Y=0,Z=0}
local function near(a,b,tol)
  assert(math.abs(a-b)<(tol or 1e-5),("%f vs %f"):format(a,b))
end
local function flat(x,y,id,yaw,z)
  local c,s=math.cos(math.rad(yaw or 0)),math.sin(math.rad(yaw or 0))
  return {id=id,pad=id,body=1,center=origin,mode="belt",role=id=="a" and "out" or "in",tier=1,
    pos={X=x,Y=y,Z=z or 120000},up={X=0,Y=0,Z=1},front={X=c,Y=s,Z=0},right={X=-s,Y=c,Z=0},
    items={},empty=true}
end
local function radius(v) return R.distance(v,origin) end
local function build(s,t,limit)
  local path,issue=T.build(s,t,limit or 2000)
  assert(path,issue)
  return path
end
local a,b=flat(-500,0,"a"),flat(500,0,"b")
local line=build(a,b)
assert(line.straight)
near(line.len,776,.002)
near(line.origin.X,-388)
near(T.world(line,line.len,0,0).X,388)
assert(build(a,flat(500,0,"b",0,120155)).straight)
assert(select(2,T.build(a,flat(500,0,"b",0,120600),2000))=="grade")
assert(select(2,T.build(a,flat(-200,0,"b"),2000))=="gap")
assert(select(2,T.build(a,flat(1725,0,"b"),2100))=="range")
assert(build(a,flat(1723,0,"b")).len>1998)
local other=flat(500,0,"b")
other.body=2
assert(select(2,T.build(a,other,2000))=="planet")
-- Small planet exaggerates sag. Rack tops lie on a sphere, the centres
-- of both drums must stay at the same radius and the middle must rise.
local function globe(angle,id)
  local s,c=math.sin(angle),math.cos(angle)
  local p=flat(s*7500,0,id,0,c*7500)
  p.up={X=s,Y=0,Z=c};p.front={X=c,Y=0,Z=-s}
  return p
end
local arc=build(globe(-.115,"a"),globe(.115,"b"))
local height=radius(arc.origin)
assert(arc.straight and arc.len>radius(arc[#arc].p)+1)
local mid=T.world(arc,arc.len/2,0,0)
assert(mid.Z>arc.origin.Z+25)
-- Drum centres are offset on the tangent plane of each rack. The small
-- radial derivative from that offset blends continuously into the span.
near(radius(mid),height,7)
for i=1,100 do
  local p=T.world(arc,arc.len*i/100,0,0)
  local prev=T.world(arc,arc.len*(i-1)/100,0,0)
  near(R.distance(p,prev),arc.len/100,.01)
end
local s,t=flat(-580,0,"a",30),flat(580,0,"b",30)
local bend=build(s,t)
assert(not bend.straight)
local chord=radius(bend[#bend].p)
assert(bend.len>chord+5)
assert(select(2,T.build(s,t,(chord+bend.len)/2))=="range")
local angle=T.frame(bend,0)
near(angle.f.X,s.front.X);near(angle.f.Y,s.front.Y)
near(T.frame(bend,bend.len).f.Y,t.front.Y)
for _,detail in ipairs({0,1,2}) do
  local plan=B.layout(bend.len,2,detail,false,true)
  for _,group in pairs(plan.groups) do
    local batch=T.instances(bend,group)
    for _,tr in ipairs(batch) do
      local q=tr.Rotation
      near(q.X^2+q.Y^2+q.Z^2+q.W^2,1)
      assert(tr.Scale3D.X>0 and tr.Scale3D.Y>0 and tr.Scale3D.Z>0)
    end
  end
  local x=B.position(plan,0,10,5,1)
  near(x,bend.len/2)
  near(R.distance(T.cargo(bend,x,T.deck),T.frame(bend,x).p),0)
end
local cache,q={},{}
local calls=0
local blocked=false
local function terrain(_,top,bottom)
  calls=calls+1
  near(R.distance(top,bottom),173)
  return blocked
end
s.supports=R.supports(bend.len)-1
assert(#R.match({s,t},2000,true,cache,1,terrain)==0)
s.supports=s.supports+1
local l=R.match({s,t},2000,true,cache,1,terrain)[1]
assert(l and calls>0)
local before=calls
assert(R.match({s,t},2000,true,cache,2,terrain)[1].path==l.path and calls==before)
s.items={{id="ore"}}
assert(R.step(q,l,2,function()error()end)=="moving")
near(q.entries[1].finish,2+bend.len/200)
blocked=true
assert(#R.match({s,t},2000,true,cache,4,terrain)==0)
blocked=false
assert(#R.match({s,t},2000,true,cache,7,terrain)==1)
local rotated=flat(-580,0,"a",10)
rotated.items=s.items
local changed=R.match({rotated,t},2000,false,cache,8,terrain)[1]
assert(changed and changed.path~=l.path)
assert(R.step(q,changed,8,function()error()end)=="moving")
near(q.entries[1].start,8)
-- Dense unpaired arrays stay stopped. Returning to one unambiguous pair
-- rebuilds the exact route before an item can move again.
local crowded={a,b}
for i=1,15 do crowded[#crowded+1]=flat(500+i,0,"extra"..i) end
local memo={}
for i=1,5 do assert(#R.match(crowded,2000,false,memo,i,terrain)==0) end
for _,c in pairs(memo) do assert(c.len and not c.path) end
assert(R.match({a,b},2000,false,memo,10,terrain)[1].path)
local rows={}
for i=1,40 do
  local x,y=flat(-500,0,"from"..i),flat(500,0,"to"..i)
  x.role="out"
  x.pos.Y=i*3400;y.pos.Y=i*3400
  x.center={X=0,Y=x.pos.Y,Z=0};y.center=x.center
  x.body=i;y.body=i
  rows[#rows+1]=x;rows[#rows+1]=y
end
memo={}
for i=1,85 do
  assert(#R.match(rows,2000,false,memo,i*.1,terrain)==math.min(i,40))
end
for _,c in pairs(memo) do assert(c.check>7) end
print("OK: edge anchors, arc length, planet curvature, slope, billing, transforms, terrain and rerouting")
