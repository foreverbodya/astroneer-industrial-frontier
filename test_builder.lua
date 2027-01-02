local dir="mod/IndustrialFrontier/Scripts/"
local function module(s)return dofile(dir..s..".lua")end
local N,R,D,P,I=module("network"),module("routes"),module("placement"),module("plans"),module("interact")
local function v(x,y,z)return {X=x,Y=y,Z=z}end
local function pad(id,x,y)
  local n={front=v(1,0,0),right=v(0,1,0),up=v(0,0,1),center=v(0,0,0),body=1,
    pos=v(x,y,120000),pad=id,id=id,space={true},edges={},rolls=1,level=0,modules=0,
    filters={},items={},sockets={},dist=600}
  N.faces(n,{{pos=n.pos,index=1,size=112}})
  return n
end
local a,b=pad("A",0,0),pad("B",800,0)
local plan={write=true,records={}}
local h={cfg={range=20},plan=plan,R=R,N=N,A={terrain=function()return false end},ghosts={},
  P={near=P.near,commit=function(s,rows)s.records=rows;return true end},nodes={a,b}}
local d={}
local function tick(now,n,p)
  h.ghosts={}
  D.refresh(d,h,now)
  assert(not D.track) -- moving a physical item never commits a line
end
tick(0,a)
tick(1,nil,v(740,0,120000))
assert(#plan.records==0 and #h.ghosts==0)
b.sockets[3]="roll"
tick(2,b)
assert(#plan.records==0)
-- Previously saved lines can still be reversed and removed.
plan.records={{a=a.pos,b=b.pos,tier=1,sa=1,sb=3,aid=a.id,bid=b.id,owner=2,slot=3,seen=true}}
local rows,seq=P.decode(P.encode(plan.records,33))
assert(seq==33 and rows[1].slot==3 and rows[1].owner==2 and rows[1].sa==1 and rows[1].sb==3)
assert(not P.decode(P.encode(rows,33):gsub(" 2 3\n"," 0 3\n")))
a,b=pad("A",0,0),pad("B",800,0);b.sockets[3]="roll";h.nodes={a,b}
local ports={}
N.attach(h.nodes,plan,h.P,ports)
local l=R.match(ports,2000,true)[1]
assert(I.reverse(plan,l,h.P))
assert(plan.records[1].owner==1 and plan.records[1].slot==3)
b.moving=true;b.pos=v(800,200,120000)
tick(3,b)
assert(plan.records[1].suspended and #h.ghosts==1)
b.moving=false;tick(4,b)
assert(plan.records[1].a.Y==200 and #h.ghosts==0)
b.sockets[3]=nil
D.refresh(d,h,5);assert(plan.records[1].suspended)
D.refresh(d,h,6.1);assert(#plan.records==0)
local u={}
assert(not I.held(u,"A",true,0))
assert(not I.held(u,"A",false,.2))
assert(not I.held(u,"A",true,1))
assert(not I.held(u,"B",true,2))
assert(not I.held(u,"B",false,2.1))
assert(not I.held(u,"A",true,3))
assert(I.held(u,"A",true,3.8))
assert(not I.held(u,"A",true,5))
assert(D.allows({level=1,modules=1},1,3) and not D.allows({level=1,modules=1},2,2))
assert(D.allows({level=2,modules=1},3,1) and not D.allows({level=2,modules=1},1,2))
assert(D.allows({level=4,modules=1},2,2))
print("OK: slot drag, preview, move, F hold, physical owner, detach and directional limits")
local files={}
local env=setmetatable({io={open=function(path,mode)
  if mode=="rb" and not files[path] then return end
  return {read=function() return files[path] end,close=function() return true end,
    write=function(_,data) files[path]=data;return true end}
end}},{__index=_G})
local store=assert(loadfile(dir.."plans.lua","t",env))()
local name=""
local game={GetActiveSaveFileDescriptiveName=function()return {ToString=function()return name end}end}
local function open()
  local s=store.new("temp/",{profile="test"},true)
  store.update(s,game,true,0)
  return s
end
local s=open()
assert(store.commit(s,rows))
name="solo"
store.update(s,game,true,1)
assert(#open().records==1)
assert(store.commit(s,{}))
assert(#open().records==0)
files[s.path.."_0.txt"]="partial"
assert(#open().records==1)
name="another"
assert(#open().records==0)
print("OK: IFB3 save recovery")

-- The layout of Large Platform B is one central T3 and two side T2 bays.
local function hookScene(now,connected)
  local left,right=pad("source",0,0),pad("largeB",1200,0)
  N.faces(right,{{pos=right.pos,index=1,size=205},{pos=v(1200,800,120000),index=2,size=112},
    {pos=v(1200,-800,120000),index=3,size=112}})
  h.nodes={left,right};h.ghosts={};h.hooks={}
  if connected then h.hooks.sensor={id="sensor",left,right} end
  D.refresh({},h,now)
  local ports={}
  N.attach(h.nodes,plan,P,ports)
  D.connect(h,now,now==1 and {id="sensor",a=left.id,b=right.id} or nil)
  return R.match(ports,2000,true)
end
plan.records={}
assert(#hookScene(.8,true)==0 and #plan.records==0 and h.hooks.sensor.ready)
-- New terrain between preview and confirmation must invalidate the cached route.
h.A.terrain=function()return true end
assert(#hookScene(1,true)==0 and #plan.records==0 and not h.hooks.sensor.ready)
h.A.terrain=function()return false end
plan.previewChecks=nil
assert(#hookScene(1,true)==0 and #plan.records==1 and #h.ghosts==1)
assert(#hookScene(1.4,true)==0 and h.ghosts[1].grow>.4)
local installed=hookScene(2,true)
assert(#installed==1 and plan.records[1].owner==3)
assert(I.reverse(plan,installed[1],h.P))
plan.records=P.decode(P.encode(plan.records,100))
assert(plan.records[1].slot==2)
local reversed=hookScene(3,true)
assert(#reversed==1 and reversed[1].s.node.id=="largeB")
assert(#hookScene(4,false)==0 and #hookScene(6,false)==0 and #plan.records==0)
local H=module("hooks")
local targets={a={},b={}}
local conn={Cables={{bInUse=true,SourceSlot={SlotName={ToString=function()return "ReactionSlot" end}},
  TargetConnector={ConnectorIndex=0,bIsRerouteNode=true}}},Connectors={},RerouteNodes={{bInUse=true,ChildCables={1,2}}}}
for i,key in ipairs({"a","b"}) do
  local actor={IsValid=function()return true end,GetFName=function()
    return {ToString=function()return key end}end}
  conn.Cables[i+1]={bInUse=true,SourceSlot={SlotName={ToString=function()return "None" end}},
    SourceConnector={ConnectorIndex=0,bIsRerouteNode=true},TargetConnector={ConnectorIndex=2-i,bIsRerouteNode=false}}
  conn.Connectors[3-i]={ParentCable=i,bInUse=true,TargetSlot={Component={
    IsValid=function()return true end,GetOwner=function()return actor end}}}
end
local pins=H.read(conn,targets)
assert(pins[1]==targets.a and pins[2]==targets.b and not pins.status)
conn.Connectors[1].bInUse=false
assert(H.read(conn,targets).status)
conn.Connectors[1].bInUse=true
conn.RerouteNodes[1].ChildCables={1,2,3}
assert(H.read(conn,targets).status)
print("OK: native segment, confirmation, reversal, reload and removal on large B")
