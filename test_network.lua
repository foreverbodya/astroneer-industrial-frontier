local dir="mod/IndustrialFrontier/Scripts/"
local function module(name)return dofile(dir..name..".lua")end
local N,R,P,W,I=module("network"),module("routes"),module("plans"),module("walkway"),module("interact")
local function v(x,y,z)return {X=x,Y=y,Z=z}end
local function pad(id,x,y)
  local n={front=v(1,0,0),right=v(0,1,0),up=v(0,0,1),center=v(0,0,0),body=1,
    pos=v(x,y,120000),pad=id,id=id,space={true},edges={},rolls=1,level=0,modules=0,filters={},items={}}
  N.faces(n,{{pos=n.pos,index=1,size=112}})
  assert(#n.faces==4)
  return n
end
local panel=module("panel")
for _,program in ipairs({true,false}) do
  local cells,buffer={},0
  for i=1,8 do
    local x,y,c=panel.cell(program,i)
    if x then
      local key=x.."/"..y
      assert(not cells[key]);cells[key]=true
      if c=="blue" then buffer=buffer+1 end
    end
  end
  assert(buffer==2)
end
local tilted=pad("bank",0,0)
N.faces(tilted,{{pos=tilted.pos,index=8,size=112,normal=v(.707,0,.707)}})
local dock=assert(tilted.byCode[29])
assert(#tilted.faces==1 and dock.deck==0)
local flat=pad("flat",800,0)
local span=assert(R.track.build(dock,flat.byCode[3],2000))
assert(span.origin.Z==tilted.pos.Z and span.origin.X==16)
assert(R.track.build(flat.byCode[3],dock,2000))
local wide=pad("large",0,0)
N.faces(wide,{{pos=wide.pos,index=1,size=112},{pos=v(224,0,120000),index=2,size=112}})
assert(#wide.faces==6 and not wide.byCode[1] and not wide.byCode[7])
local a,b,c,d=pad("feed",-700,0),pad("sort",0,0),pad("east",700,0),pad("north",0,700)
local opts=N.options(a,b,R.track,2000)
assert(opts[1].s.code==1 and opts[1].t.code==3)
local rows={{tier=1,a=a.pos,b=b.pos,sa=1,sb=3},{tier=1,a=b.pos,b=c.pos,sa=1,sb=3},
  {tier=1,a=b.pos,b=d.pos,sa=2,sb=4}}
local encoded=P.encode(rows,12)
local decoded,seq=P.decode(encoded)
assert(seq==12 and #decoded==3 and decoded[3].sb==4 and encoded:match("^IFB2"))
assert(not P.decode(encoded:gsub(" 2 4\n"," 0 4\n")))
assert(not P.decode(encoded:gsub(" 2 4\n"," 2 257\n")))
assert(not P.decode(encoded:gsub("IFB2","IFB1")))
local nodes,ports={a,b,c,d},{}
N.attach(nodes,{records=decoded},P,ports)
assert(#ports==6 and #b.edges==3 and b.outCount==2)
assert(#N.options(a,b,R.track,2000)==0)
local links=R.match(ports,2000,true,{})
assert(#links==3)
N.allocate(links,true)
assert(#links==3 and #b.outputs==2)
local x,y=table.unpack(b.outputs)
assert(x.t.node==c and y.t.node==d)
assert(I.reverse({records=decoded,write=true},y,{near=P.near,commit=function(_,new)
  return new[3].sa==4 and new[3].sb==2 and new[3].a==decoded[3].b
end}))
local budget={}
assert(N.charge(budget,a,b,1400) and budget[a]==0 and budget[b]==600)
assert(not N.charge(budget,a,b,601) and budget[b]==600)
assert(N.charge(budget,a,b,600) and budget[b]==0)
b.level=2;b.filters={"Copper","Aluminum"}
b.items={{id=1,kind="Copper"},{id=2,kind="Aluminum"},{id=3,kind="Copper"}}
local function dispatch(q,t,state,rules)
  for _,l in ipairs(b.outputs) do l.assigned=nil;l.s.items={} end
  return N.dispatch({b},q,state or {},t,rules)
end
x.t.empty=nil
local state=dispatch({},0)
assert(#x.s.items==0 and #y.s.items==1 and y.s.items[1].id==2)
local q={[y.key]={path=y.path,entries={{id=2}},next=10}}
x.t.empty=true
state=dispatch(q,1,state)
assert(#x.s.items==1 and x.s.items[1].id==1 and #y.s.items==1 and y.s.items[1].id==2)
q[x.key]={path=x.path,entries={{id=1}},next=2}
state=dispatch(q,1.1,state)
assert(#x.s.items==1 and #y.s.items==1)
b.filters[2]=nil;x.t.empty=nil
dispatch({},5)
assert(#y.s.items==1 and y.s.items[1].id==2)
x.t.empty=true;b.level=4
dispatch({},6,nil,{{reserve=2},{only="Compound"}})
assert(#x.s.items+#y.s.items==0)
dispatch({},7,nil,{{reserve=1,only="Copper"},{exclude="Aluminum"}})
assert(#x.s.items==1 and #y.s.items==0)
b.filters={};b.level=1
state=dispatch({},8)
assert(#x.s.items==1)
dispatch({},9,state)
assert(#y.s.items==1)
local f=R.track.frame(x.path,100);f.extent=28
local deck={{path=x.path,frames={f}}}
local feet=R.track.world(x.path,100,0,0)
assert(W.contact(deck,feet)==deck[1])
assert(not W.contact(deck,R.track.world(x.path,100,100,0)))
assert(not W.contact(deck,R.track.world(x.path,100,0,60)))
print("Network OK: perimeter, routes, filters, reservations, spool budget, rules, walkway")
local e=pad("south",0,-700)
local third={s={items={},node=b,outIndex=3},t={node=e,empty=true},key="south"}
b.outputs={x,y,third};b.outCount=3;b.level=1
local counts={0,0,0}
state={}
for i=1,60 do
  b.items={{id=i,kind="Copper"}}
  state=dispatch({},i,state)
  for j,l in ipairs(b.outputs) do counts[j]=counts[j]+#l.s.items end
end
assert(counts[1]==20 and counts[2]==20 and counts[3]==20)
b.level=4;b.filters={{Copper=true,Aluminum=true},{Iron=true}}
for _,kind in ipairs({"Copper","Aluminum","Iron","Quartz"}) do
  b.items={{id=1,kind=kind}}
  dispatch({},100)
  assert(#b.outputs[({Iron=2,Quartz=3})[kind] or 1].s.items==1)
end
print("OK: 60 items split 20/20/20, multi-sample cartridge and overflow")
local grid={NetActualLoad=0,net=0,IsValid=function()return true end,GetAddress=function()return 22 end,
  GetNetPowerOutput=function(self)return self.net end,
  GetDefaultNetPowerOutput=function()return 0 end,
  SetNetPowerOutput=function(self,value)self.net=value end,
  IsFullySupplied=function()return true end}
b.level=1;b.device={GetComponentByClass=function()return grid end}
local power=N.power({},nodes,links,true,{},2)
assert(b.offline and x.offline and grid.net==-2)
grid.NetActualLoad=-2
power=N.power(power,nodes,links,true,{},2)
assert(not b.offline and not x.offline)
local q={}
local function noTransfer()error("premature transfer")end
x.s.items={{id=1}};x.t.empty=true
assert(R.step(q,x,0,noTransfer)=="moving")
local finish=q.entries[1].finish
x.offline=true
assert(R.step(q,x,.1,noTransfer)=="unpowered")
assert(R.step(q,x,20,noTransfer)=="unpowered")
x.offline=false
assert(R.step(q,x,20.1,noTransfer)=="moving")
assert(math.abs(q.entries[1].finish-20-finish)<.001)
N.power(power,{},{})
assert(grid.net==0)
print("Power OK: real demand, supply gate, suspended transit, release load")

local source={level=0,motor=b.device,outCount=2,edges={{pair=1},{pair=2}}}
local target={level=0,edges={}}
local line={s={node=source},t={node=target}}
local loads={}
for _,actual in ipairs({0,-2,-1,0,-2}) do
  grid.NetActualLoad=actual
  loads=N.power(loads,{source,target},{line},true,{},2,nil,nil,0,1)
  assert(grid.net==-2 and line.offline==(actual~=-2))
end
N.power(loads,{},{});assert(grid.net==0)
print("OK: independent drive load, brownout, blackout, restart and release")

local models=dofile("mod/IndustrialFrontier/Scripts/routers.lua")
local palette=dofile("mod/IndustrialFrontier/Scripts/belt.lua").palette
for _,level in ipairs({1,2,4}) do
  local channels,groups={},{}
  models.build(level,function(color,_,_,_,w,d,h,angle,round,key)
    assert(palette[color] and w>0 and d>0 and h>0)
    if key then channels[key]=(channels[key] or 0)+1 end
    groups[key or color..tostring(round==true)]=true
  end)
  local count=0
  for _ in pairs(groups) do count=count+1 end
  assert(count<=20)
  for j=1,4 do
    assert(channels["lamp"..j]==2)
    assert(channels["filter"..j]==(level==4 and 1 or nil))
  end
end
local device={filters={{Copper=true},{}}}
assert(models.filterColor(device,1)=="ready" and models.filterColor(device,2)=="yellow")
assert(models.filterColor(device,3)=="metal")
print("OK: 3 router cases, four port lamps, filter states and component limits")
