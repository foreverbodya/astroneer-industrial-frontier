local dir="mod/IndustrialFrontier/Scripts/"
local R=dofile(dir.."routes.lua")
local P=dofile(dir.."plans.lua")
local U=dofile(dir.."builder.lua")
local function rack(x,id)
  return {id=id,pad=id,body=1,center={X=0,Y=0,Z=0},mode="belt",
    pos={X=x,Y=0,Z=120000},up={X=0,Y=0,Z=1},front={X=1,Y=0,Z=0},right={X=0,Y=1,Z=0},
    modules={0,0,0},items={},empty=true}
end
local world={}
local function rebuild()
  world={rack(-410,"a"),rack(410,"b"),rack(905,"c")}
  world[3].mode="plant"
end
rebuild()
local u=U.new()
local blocked=false
local plan={write=true,records={}}
local h={cfg={range=20,priced=true},plan=plan,A={terrain=function() return blocked end},R=R,
  P={commit=function(state,rows) state.records=rows;return true end}}
local now=0
local function press(key)
  now=now+1
  if key then U.input(u,key) end
  P.assign(plan,world,h.creative)
  U.update(u,world,world[1].pos,h,now)
end
press("toggle")
assert(u.open and u.ready and #u.list==2 and u.focus=="a")
press("next");assert(u.focus=="b")
press("next");press("accept");press("tier")
assert(u.from=="a" and u.focus=="b" and u.preview and u.tier==2)
press("accept")
assert(not u.ready and #plan.records==0 and u.status:find("ветряк"))
world[2].modules[2]=1
blocked=true;press("accept")
assert(not u.ready and not u.preview and #plan.records==0)
blocked=false;press("mk3");h.creative=true;press("accept")
assert(#plan.records==1 and plan.records[1].tier==3 and not u.from)
press()
assert(not u.preview and not u.warning and world[1].role=="out" and world[2].role=="in")
local foreign=rack(800,"foreign");foreign.role="in";foreign.tier=3
world[4]=foreign
local routes=R.match(world,2000,true)
assert(#routes==1 and routes[1].t.id=="b")
h.creative=false;press()
assert(u.warning and u.status:find("батарея") and #R.match(world,2000,true)==0)
local saved=P.encode(plan.records,4)
local rows,seq=P.decode(saved)
assert(seq==4 and #rows==1 and P.near(rows[1].b,world[2].pos))
assert(not P.decode(saved.."extra") and not P.decode(saved:sub(1,-6)))
assert(not P.decode(saved:gsub("3 ","4 ")))
rebuild();world[2].pos.X=460;press()
assert(u.warning and u.status:find("сдвинут"))
press("back");press("back");assert(not u.removing and #plan.records==1)
press("back");press("accept");assert(#plan.records==0)
rebuild();plan.write=false;press("accept");assert(not u.ready and not u.from)
press("toggle");assert(not u.open)
-- In-memory filesystem exercises both checkpoints without touching real saves.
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
print("OK: conveyor tool, terrain, cost, pairing, demolition, save recovery")
