local R=dofile("mod/IndustrialFrontier/Scripts/routes.lua")
local function port(id,role,x,tier,mode)
  return {id=id,role=role,pos={X=x,Y=0,Z=0},items={},tier=tier or 1,mode=mode or "belt"}
end
local s,t=port("a","out",0),port("b","in",400)
local function links(other) return R.match({s,t,other},2000) end
assert(#links()==1)
assert(#links(port("c","out",120))==0)
assert(#links(port("d","in",240))==0)
assert(#links(port("d","in",240,2))==1)
assert(#links(port("d","in",240,1,"crane"))==1)
local l=links()[1]
local q={}
local function move(id,link)
  assert(link.t.empty)
  local x=table.remove(link.s.items,1)
  assert(x.id==id)
  table.insert(link.t.items,x)
  return true
end
s.items={{id="one"},{id="two"}}
assert(R.step(q,l,0,move)=="moving")
assert(R.step(q,l,1,move)=="moving")
assert(R.step(q,l,2,move)=="full" and #s.items==2)
t.empty=true
assert(R.step(q,l,2.1,move)=="delivered" and #t.items==1)
s.items={}
assert(R.step(q,l,3,move)=="idle")
s.items={{id="three"}}
assert(R.step(q,l,4,move)=="moving")
t.pos={X=500,Y=0,Z=0}
l=links()[1]
assert(R.step(q,l,6,move)=="moving")
assert(R.step(q,l,8.5,function()return "uncertain" end)=="fault")
assert(R.step(q,l,10,move)=="fault" and #t.items==1 and #s.items==1)
for tier=1,3 do
  s,t=port("a","out",0,tier),port("b","in",100,tier)
  t.empty=true
  q={};l=links()[1]
  local data={}
  for i=1,800 do
    while #s.items<4 do
      data[#data+1]=#data+1
      s.items[#s.items+1]={id=#data}
    end
    R.step(q,l,i/10,move)
  end
  for i,it in ipairs(t.items) do assert(i==it.id) end
  assert(#t.items+#s.items==#data)
end
print("OK: live route pairing, jam, pickup, relocation, uncertain outcome, all three tiers")
assert(R.supports(500)==0 and R.supports(501)==1 and R.supports(750)==1 and R.supports(751)==2)
for tier=1,3 do
  s,t=port("a","out",0,tier),port("b","in",2000,tier)
  s.supports,t.supports=3,2
  assert(#R.match({s,t},2000,true)==0)
  t.supports=3
  assert(#R.match({s,t},2000,true)==1)
  s.supports,t.supports=0,0
  s.mode,t.mode="crane","crane"
  assert(#R.match({s,t},2000,true)==1)
end
print("OK: installed extensions on either end, all tiers, no crane surcharge")
-- An accumulated 90 s outage must not discharge the entire belt in a burst.
s,t=port("a","out",0),port("b","in",800)
q={};l=links()[1]
for i=1,4 do s.items[i]={id=i} end
for i=0,3 do assert(R.step(q,l,i,move)=="moving") end
assert(R.step(q,l,4,move)=="full")
for i=5,94 do assert(R.step(q,l,i,move)=="full") end
t.empty=true
for j=0,3 do
  assert(R.step(q,l,95+j,move)=="delivered")
  assert(#t.items==j+1 and t.items[j+1].id==j+1)
  if j<3 then assert(R.step(q,l,95.1+j,move)=="moving") end
end
local B=dofile("mod/IndustrialFrontier/Scripts/belt.lua")
for _,cm in ipairs({50,220,285,400,804,1087,2000}) do
  for detail=0,2 do
    local plan=B.layout(cm,3,detail,false)
    local groups=0
    for _,g in pairs(plan.groups) do
      groups=groups+1
      assert(B.palette[g.color])
      for _,p in ipairs(g) do
        assert(p[4]>0 and p[5]>0 and p[6]>0)
      end
    end
    assert(groups<=12)
    if plan.pitch then
      local last=math.huge
      for j=1,6 do
        local x=B.position(plan,0,4,10,j)
        if x then
          assert(x>plan.from and x<plan.to and last-x>=116.99)
          last=x
        end
      end
    end
  end
end
print("OK: jam recovery cadence, span geometry, batch bounds and cargo spacing")
