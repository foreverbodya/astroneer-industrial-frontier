-- Standalone production state. No engine handles or host paths in checkpoints.
local P={}
function P.new(c,e)
  local p={c=c,stock={},work={},duty={},sites={},states={},power={},recipes={},
    time=0,age=1,score=0,minute=0,streak=0,sequence=0,marks={},generation={}}
  for id,site in pairs(e.sites) do
    local output=({uranium="spent",recycle="sealed"})[id] or id
    p.generation[output]=site.gross
  end
  -- Inventory combinations in increasing cost, independent of slot order.
  local codes={}
  for n=1,5 do
    for b=n,0,-1 do for s=n-b,0,-1 do for w=n-b-s,0,-1 do
      codes[#codes+1]=("%d%d%d%d"):format(b,s,w,n-b-s-w)
    end end end
  end
  for i,r in ipairs(c.rows) do
    local code=assert(codes[i])
    p.marks[code]=r.id;p.recipes[r.id]=code
    p.stock[r.id]=0;p.work[r.id]=0;p.duty[r.id]=0
  end
  p.marks["6000"]="terminal"
  return p
end
local function maxCycles(p,r)
  local n=100000
  for k,v in pairs(r.inputs) do n=math.min(n,p.stock[k]//v) end
  return n
end
local function pay(p,r,n)
  for k,v in pairs(r.inputs) do p.stock[k]=p.stock[k]-v*n end
end
local function done(p,r,n)
  if r.kind=="grid" then return end
  p.stock[r.id]=p.stock[r.id]+n*r.out
end
local function contract(p)
  if p.age>6 then return end
  local ch=p.c.chapters[p.age]
  local id=ch.goal
  local rate=ch.rate
  local goal=rate*ch.minutes
  -- Only freshly manufactured goods count. Never spend the same batch twice.
  local units=math.min(p.stock[id],p.output[id] or 0)
  if units==0 and p.minute==0 and p.streak==0 then return end
  p.stock[id]=p.stock[id]-units
  if p.age==2 or p.age==6 then
    p.minute=p.minute+1;p.score=p.score+units
    if p.minute==60 then
      if p.score>=rate then p.streak=p.streak+1 else p.streak=0 end
      p.minute=0;p.score=0
    end
    if p.streak<ch.minutes then return end
  else
    p.score=p.score+units
    if p.score<goal then return end
  end
  p.age=p.age+1;p.score=0;p.streak=0;p.minute=0
end
-- One second of game time. Installed and powered are counts by recipe.
-- A generator buys a full 60-second run up front. A paused rack retains fuel.
function P.step(p,installed,powered,signal)
  p.time=p.time+1;p.states={};p.power={};p.output={}
  local nextStock={}
  for _,r in ipairs(p.c.rows) do
    local id=r.id
    local n=installed[id] or 0
    local gen=p.generation[id]
    local room=math.max(0,math.max(120,12*r.out*n)-p.stock[id])//r.out
    local state,draw="idle",0
    if n==0 then state="absent"
    elseif r.age>p.age then state="locked"
    elseif gen then
      local active=0
      p.sites[id]=p.sites[id] or {}
      for i=1,n do
        local left=p.sites[id][i] or 0
        if left==0 and room>active and maxCycles(p,r)>0 then
          pay(p,r,1); left=r.sec
        end
        if left>0 then
          active=active+1;left=left-1
          if left==0 then nextStock[id]=(nextStock[id] or 0)+1 end
        end
        p.sites[id][i]=left
      end
      state=active>0 and "generating" or (room==0 and "full" or "waiting")
      draw=active*(gen-r.w)
    elseif room==0 then state="full"
    elseif maxCycles(p,r)==0 then state="waiting"
    else
      draw=-n*r.w
      local count=math.min(n,powered[id] or 0)
      state=count==0 and "unpowered" or (count<n and "partial" or "working")
      p.work[id]=p.work[id]+count
      local batches=math.min(maxCycles(p,r),room,p.work[id]//r.sec)
      if batches>0 then pay(p,r,batches);nextStock[id]=batches end
      p.work[id]=p.work[id]%r.sec
    end
    p.states[id]=state;p.power[id]=draw
  end
  for id,n in pairs(nextStock) do
    local r=p.c.by[id]
    done(p,r,n)
    p.output[id]=n*r.out
  end
  if p.stock.sealed>0 then p.stock.sealed=0 end
  if p.age==7 then
    -- Require a single destination for 30 uninterrupted terminal ticks.
    -- A restart cancels an unconfirmed vote.
    if signal~=8 and signal~=9 then signal=nil end
    if p.signal~=signal then p.hold=0 end
    p.signal=signal
    if signal then
      p.hold=p.hold+1
      if p.hold>=30 then p.age=signal;p.signal=nil;p.hold=0 end
    end
  else contract(p) end
end
function P.encode(p)
  local a={("IF2 %d %d %d %d %d %d"):format(p.sequence,p.time,p.age,p.score,p.minute,p.streak)}
  for _,r in ipairs(p.c.rows) do
    local id=r.id
    local s=("%s %d %d"):format(id,p.stock[id],p.work[id])
    for _,v in ipairs(p.sites[id] or {}) do s=s.." "..v end
    a[#a+1]=s
  end
  return table.concat(a,"\n").."\nEND\n"
end
function P.decode(text,c,e)
  assert(#text<100000 and text:sub(-5)=="\nEND\n")
  local p=P.new(c,e)
  local i=0
  for line in text:gmatch("[^\n]+") do
    if i==0 then
      local v,t,a,s,m,h=line:match("^IF2 (%d+) (%d+) (%d+) (%d+) (%d+) (%d+)$")
      assert(h and tonumber(a)>=1 and tonumber(a)<=9 and tonumber(m)<60)
      p.sequence,p.time,p.age,p.score,p.minute,p.streak=tonumber(v),tonumber(t),tonumber(a),tonumber(s),tonumber(m),tonumber(h)
    elseif i<=#c.rows then
      local id,n,w,sites=line:match("^(%w+) (%d+) (%d+)(.*)$")
      assert(id==c.rows[i].id and tonumber(w)<c.rows[i].sec)
      p.stock[id],p.work[id]=tonumber(n),tonumber(w)
      if sites~="" then
        assert(p.generation[id])
        p.sites[id]={}
        for v in sites:gmatch("%d+") do
          assert(tonumber(v)<=60 and #p.sites[id]<512)
          table.insert(p.sites[id],tonumber(v))
        end
      end
    else assert(line=="END") end
    i=i+1
  end
  assert(i==#c.rows+2 and P.encode(p)==text)
  return p
end
return P
