-- Backward planning. One output trunk per item, dedicated machines per recipe.
local c,e,f=require("catalog"),require("energy"),require("factory")
local P={}
P.modes={
  starter={root="starter",site="starter",label="Солнце и ветер"},
  biomass={root="biomass",site="biomass",label="Брикеты"},
  gas={root="gas",site="gas",label="Газ"},
  thermal={root="thermal",site="thermal",label="ТЭЦ"},
  uranium={root="spent",site="uranium",label="Уран"},
  loop={root="sealed",site="uranium",label="Уран и переработка"}
}
local fluids={water=true,fluid=true,feed=true,fuel=true,air=true,solvent=true}
local function add(t,key,n) t[key]=(t[key] or 0)+n end
local function ceil(n) return math.ceil(n-1e-9) end
function P.expand(targets,mk)
  local need,rows={},{}
  local rate=f.belt(20,mk).rate
  for k,v in pairs(targets) do assert(c.by[k] and v>0,k); need[k]=v end
  for i=#c.rows,1,-1 do
    local r=c.rows[i]
    if need[r.id] then
      local qty=need[r.id]
      local runs=qty/r.out
      local count=ceil(runs*r.sec/60)
      for k,v in pairs(r.inputs) do add(need,k,runs*v) end
      local pipes=fluids[r.id] and ceil(qty/120) or 0
      local lanes=(r.kind=="grid" or pipes>0) and 0 or ceil(qty/rate)
      rows[#rows+1]={id=r.id,qty=qty,n=count,w=count*r.w,b=lanes,p=pipes}
    end
  end
  return rows
end

function P.plan(age,lines,mode,mk)
  local ch=assert(c.chapters[age])
  mode=mode or ch.mode
  mk=mk or ch.mk
  assert(mk>=1 and mk<=ch.mk and mk%1==0)
  local m=assert(P.modes[mode])
  assert(c.by[m.root].age<=age)
  local n=(age==6 and lines) or ch.rate
  assert(n>=1 and n%1==0)
  local site=e.sites[m.site]
  local extra=mode=="loop" and e.sites.recycle or nil
  local gross=site.gross+(extra and extra.gross or 0)
  local net=e.net(site)+(extra and e.net(extra) or 0)
  local root=c.by[m.root]
  local atomic=m.site=="uranium"
  local only=P.expand({[ch.goal]=n},mk)
  local peak=0
  for _,x in ipairs(only) do peak=peak+x.w end
  local blocks=math.max(1,ceil(peak/net))
  for attempt=1,100 do
    local rows=P.expand({[ch.goal]=n,[m.root]=blocks*root.out},mk)
    local home,remote,own=0,0,0
    for _,x in ipairs(rows) do
      x.loc=c.by[x.id].zone
      if x.loc=="remote" then remote=remote+x.w
      elseif x.loc=="utility" then own=own+x.w
      else home=home+x.w end
    end
    assert(own==(gross-net)*blocks,"check station service costs")
    if home<=net*blocks then
      local localSites=ceil(remote/e.net(e.sites.thermal))
      if localSites>0 then
        for _,x in ipairs(P.expand({thermal=localSites},mk)) do
          x.loc="backup"
          rows[#rows+1]=x
        end
      end
      local machines,belts,pipes,extractors=0,0,0,0
      for _,x in ipairs(rows) do
        machines=machines+x.n; belts=belts+x.b; pipes=pipes+x.p
        if c.by[x.id].kind=="raw" then extractors=extractors+x.n end
      end
      local campus=e.campus(atomic and blocks or 0,extra and blocks or 0)
      local shipment,stock=e.manifest(campus,12,1)
      return {age=age,mode=mode,label=m.label,rate=n,mk=mk,capacity=f.belt(20,mk).rate,
        rows=rows,belts=belts,pipes=pipes,machines=machines,extractors=extractors,
        delivery=shipment,stock=stock,blocks=blocks,extra=extra and blocks or 0,
        rawPower=gross*blocks,own=own,power=net*blocks,load=home,reserve=net*blocks-home,
        localSites=localSites,remote=remote,remoteNet=localSites*e.net(e.sites.thermal),
        spent=campus.spent,sealed=campus.sealed}
    end
    blocks=ceil(home/net)
  end
  error("insufficient power after accounting for inbound logistics")
end
return P
