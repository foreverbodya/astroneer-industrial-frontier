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
local D=module("research")
local function valid()return true end
local cls={IsValid=valid,GetAddress=function()return 98 end,GetCDO=function()
  return {CatalogData={UnlockCost=1500},Name={ToString=function()return "Router" end}}
end}
local game={IsValid=valid,UnlockedItemTypes={},CurrentResearchPointBalance=1499}
function StaticFindObject(path)assert(path:match("IF_Junction_IT"));return cls end
function FindFirstOf(k)assert(k=="AstroGameState");return game end
local requests=0
local pc={ServerRequestUnlockItem=function(_,t,b)assert(t==cls and not b);requests=requests+1 end}
local u={open=true,research={index=1}}
D.update(u,pc,"accept",0)
assert(not u.research.ready and not u.research.confirm and requests==0)
game.CurrentResearchPointBalance=1500
D.update(u,pc,"accept",1)
assert(u.research.confirm and requests==0)
D.update(u,pc,"accept",7)
assert(u.research.confirm and requests==0)
D.update(u,pc,"accept",8)
D.update(u,pc,"accept",9)
assert(requests==1)
game.UnlockedItemTypes={cls}
D.update(u,pc,"accept",12)
assert(not u.research.ready and requests==1)
D.update(u,pc,"back",13)
assert(not u.research and u.open)
print("Research OK: cost, timeout, confirmation, duplicate purchase")
