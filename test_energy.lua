local e=require("energy")
local expected={starter=24,biomass=72,gas=240,thermal=720,uranium=2560,recycle=1280}
for name,p in pairs(expected) do assert(e.net(e.sites[name])==p,name) end
local open,loop=e.campus(3,0),e.campus(2,2)
assert(open.power==7680 and loop.power==open.power)
assert(open.imports==6 and open.spent==6 and open.sealed==0)
assert(loop.imports==4 and loop.spent==0 and loop.sealed==2)
assert(not pcall(e.campus,1,2))
local shipment,stock=e.manifest(loop,12,1)
assert(shipment==48 and stock==96)
for minute=1,24 do
  stock=stock-loop.imports
  assert(stock>=0)
end
assert(stock==0)
local bat={stored=1440,capacity=1440,limit=24}
for t=1,60 do
  local on,used=e.dispatch(0,{8,16,24},bat,1)
  assert(on[1] and on[2] and not on[3] and used==24)
end
assert(bat.stored==0)
local on=e.dispatch(8,{8,16,24},bat,1)
assert(on[1] and not on[2] and not on[3])
e.dispatch(100,{8},bat,1)
assert(bat.stored==24)
e.dispatch(100,{8},bat,60)
assert(bat.stored==1440)
local loads={}
for i=1,8 do loads[i]=800 end
local _,used=e.dispatch(loop.power,loads,{stored=0,capacity=0,limit=0},1)
assert(used==6400 and loop.power-used==1280)
print("OK: site loads, 2 campus layouts, missed delivery, battery, priorities")
