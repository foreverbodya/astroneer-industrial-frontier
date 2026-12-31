local dir="mod/IndustrialFrontier/Scripts/"
local P=dofile(dir.."production.lua")
local c,e=dofile(dir.."catalog.lua"),dofile(dir.."energy.lua")
local plan=require("planner")
local p=P.new(c,e)
for _,r in ipairs(c.rows) do assert(p.marks[p.recipes[r.id]]==r.id) end
assert(p.marks["6000"]=="terminal")
local B=dofile(dir.."building.lua")
for code in pairs(p.marks) do assert(not B.shape(code)) end
for i,span in ipairs({4,8,16,32}) do
  for j=2,4 do
    local digits={6-i,0,0,0}
    digits[j]=i
    local size,offset,z=B.shape(table.concat(digits))
    assert(size.Y==span and math.abs(offset)==160+span*50)
    if j==2 then assert(size.X==span and z==-8)
    else assert(size.Z==4 and z==200 and (offset>0)==(j==3)) end
  end
end
for _,age in ipairs({2,6}) do
  local test=P.new(c,e)
  test.age=age;test.streak=1
  for i=1,60 do P.step(test,{},{}) end
  assert(test.minute==0 and test.streak==0)
end
local blank=P.encode(p)
for _,bad in ipairs({blank:sub(1,-6),blank:gsub("IF2","IF0"),blank:gsub("ore 0","ore -1")}) do
  assert(not pcall(P.decode,bad,c,e))
end
local stall=P.new(c,e)
for i=1,100 do P.step(stall,{ore=1},{}) end
assert(stall.stock.ore==0 and stall.work.ore==0 and stall.power.ore==-8)
stall.age=5;stall.stock.shipment=2
for i=1,60 do
  P.step(stall,{spent=1},{})
  assert(stall.stock.shipment==0 and stall.power.spent==2560)
end
P.step(stall,{spent=1},{})
assert(stall.stock.spent==2 and stall.power.spent==0)
for age=1,6 do
  local s=plan.plan(age)
  local installed={}
  for _,x in ipairs(s.rows) do
    if x.loc~="backup" then installed[x.id]=(installed[x.id] or 0)+x.n end
  end
  local start=p.time
  for i=1,12000 do
    P.step(p,installed,installed)
    if i%131==0 then p=P.decode(P.encode(p),c,e) end
    for _,v in pairs(p.stock) do assert(v>=0) end
    if p.age>age then break end
  end
  print(age,p.age,p.time-start,p.score,p.streak)
  if p.age==age then
    for _,r in ipairs(c.rows) do if installed[r.id] then print(r.id,p.states[r.id],p.stock[r.id]) end end
    error("stage stalled")
  end
end
for choice=8,9 do
  local endgame=P.decode(P.encode(p),c,e)
  for i=1,29 do P.step(endgame,{},{},choice) end
  assert(endgame.age==7)
  P.step(endgame,{},{})
  for i=1,29 do P.step(endgame,{},{},choice) end
  assert(endgame.age==7)
  P.step(endgame,{},{},choice)
  assert(P.decode(P.encode(endgame),c,e).age==choice)
end
print("OK: 6 contracts, endings, checkpoints, blackout, fuel and structures")
