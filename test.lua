local f = require("factory")
local b = f.belt(137,3)
assert(b.cost==28 and b.delay==23)
local a,z={kind="steel",n=50000},{kind="steel",n=0,cap=1000}
for i=1,10000 do
  local state=f.step(b,a,z)
  if i==23 then assert(z.n==0) end
  if i==83 then assert(z.n==270) end
  if i==300 then assert(state=="blocked" and z.n==1000) z.cap=50000 end
  local total=a.n+z.n
  for _,n in pairs(b.slots) do total=total+n end
  assert(total==50000)
end
assert(z.n>43000)
local box={n=400,cap=400,id=17}
local c,x,y={auto=true,seconds=2},{box=box},{}
assert(f.crane(c,x,y)=="picked" and not x.box)
y.box={}
assert(f.crane(c,x,y)=="moving")
assert(f.crane(c,x,y)=="blocked")
y.box=nil
assert(f.crane(c,x,y)=="placed" and y.box==box and not c.cargo)
local r={auto=true,price=8,payment="scrap",reward="ore",amount=4,seconds=2}
local p,q={n=16,kind="scrap"},{n=0,cap=4,kind="ore"}
assert(f.trade(r,p,q)=="launched")
q.n=4
assert(f.trade(r,p,q)=="flying")
assert(f.trade(r,p,q)=="blocked" and p.n==8)
q.n=0
assert(f.trade(r,p,q)=="unloaded" and q.n==4)
assert(f.trade(r,p,q)=="blocked" and p.n==8)
print("OK: 10000 belt steps, crane, trade")
