local c,p,e=require("catalog"),require("planner"),require("energy")
local seen,types,products={},0,0
for _ in pairs(c.machines) do types=types+1 end
for _,r in ipairs(c.rows) do
  if r.kind=="product" then products=products+1 end
  assert(c.machines[r.m] and c.chapters[r.age])
  for k in pairs(r.inputs) do assert(c.by[k].age<=r.age) end
end
assert(types==30 and products==63)
local function verify(s)
  local ch=c.chapters[s.age]
  local used,flow={},{}
  local home,remote=0,0
  local machines,belts,pipes=0,0,0
  for _,x in ipairs(s.rows) do
    local r=c.by[x.id]
    seen[x.id]=true
    assert(r.age<=s.age)
    local prefix=x.loc=="backup" and "local/" or ""
    local key=prefix..x.id
    assert(not flow[key])
    flow[key]=x.qty
    local capacity=r.out*60/r.sec
    assert(x.n*capacity+1e-8>=x.qty and (x.n-1)*capacity<x.qty-1e-8)
    for k,v in pairs(r.inputs) do
      used[prefix..k]=(used[prefix..k] or 0)+v*x.qty/r.out
    end
    if r.kind~="grid" then
      local cap=x.p>0 and 120 or s.capacity
      assert((x.b+x.p)*cap>=x.qty-1e-8 and (x.b+x.p-1)*cap<x.qty-1e-8)
    end
    if x.loc=="remote" or x.loc=="backup" then remote=remote+x.w else home=home+x.w end
    machines=machines+x.n; belts=belts+x.b; pipes=pipes+x.p
  end
  for k,v in pairs(used) do assert(math.abs(v-flow[k])<1e-7,k) end
  assert(flow[ch.goal]==s.rate)
  assert(home==s.load+s.own and home+s.reserve==s.rawPower and s.reserve>=0)
  assert(remote<=s.localSites*e.sites.thermal.gross)
  assert(machines==s.machines and belts==s.belts and pipes==s.pipes)
  assert(s.remote<=s.remoteNet and s.stock==s.delivery*2)
end
local tests=0
for age=1,5 do
  for mk=1,c.chapters[age].mk do verify(p.plan(age,nil,nil,mk)); tests=tests+1 end
end
for n=1,12 do
  for _,mode in ipairs({"thermal","uranium","loop"}) do
    for mk=1,3 do verify(p.plan(6,n,mode,mk)); tests=tests+1 end
  end
end
for _,r in ipairs(c.rows) do assert(seen[r.id],r.id.." not used") end
local s=p.plan(6)
assert(s.rate==8 and s.load==6456 and s.blocks==2 and s.extra==2 and s.delivery==48)
assert(s.reserve==1224 and s.belts==70 and s.pipes==6)
assert(p.plan(6,8,"thermal").load==6400)
assert(p.plan(6,8,"uranium").blocks==3)
assert(not pcall(p.plan,1,nil,"loop") and not pcall(p.plan,1,nil,nil,2))
assert(not pcall(p.plan,6,0))
print("OK: "..tests.." plans, all recipes, material flows, machine and lane capacities, both grids")
