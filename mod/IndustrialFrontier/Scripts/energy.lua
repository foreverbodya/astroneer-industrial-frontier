-- Industrial Frontier. Fictional steady-state balance, not an Astroneer API.
-- U/s is power, U is stored energy. Each row describes one complete site.
local E = {}
E.sites = {
  starter = {gross=24, own={}}, -- example at favourable weather only
  biomass = {gross=96, own={harvest=8, compact=12, feed=4}},
  gas = {gross=320, own={collect=40, mix=24, feed=16}},
  thermal = {gross=960, own={gas=80, water=64, pumps=64, return_line=32}},
  uranium = {gross=3200, own={docks=80, service=320, cooling=160, output=80},
             cases_per_min=2, spent_per_min=2},
  recycle = {gross=1600, own={sort=80, print=160, cooling=80},
             spent_needed=2, sealed_per_min=1}
}

function E.net(site)
  local p = site.gross
  for _,load in pairs(site.own) do p=p-load end
  return p
end

-- Steady state: the secondary module cannot run on its own output.
function E.campus(primary, secondary)
  assert(math.type(primary)=="integer" and primary>=0)
  assert(math.type(secondary)=="integer" and secondary>=0)
  local a,b = E.sites.uranium,E.sites.recycle
  local spare = primary*a.spent_per_min - secondary*b.spent_needed
  assert(spare>=0,"insufficient spent cases")
  return {
    power=primary*E.net(a)+secondary*E.net(b),
    imports=primary*a.cases_per_min,
    spent=spare, sealed=secondary*b.sealed_per_min
  }
end

-- Whole deliveries; initial stock covers the interval up to the next arrival.
function E.manifest(campus, minutes, missed)
  assert(minutes>0 and math.type(missed)=="integer" and missed>=0)
  local shipment=math.ceil(campus.imports*minutes)
  return shipment, math.ceil(campus.imports*minutes*(1+missed))
end

-- One dispatch step. Loads are ordered from critical to optional, each
-- circuit is either powered in full or paused. Supply is already net.
function E.dispatch(supply, circuits, battery, seconds)
  assert(supply>=0 and seconds>0 and battery.stored>=0 and
    battery.stored<=battery.capacity and battery.limit>=0)
  local available=supply+math.min(battery.limit,battery.stored/seconds)
  local used,on=0,{}
  for i,load in ipairs(circuits) do
    assert(load>=0)
    on[i]=(used+load<=available)
    if on[i] then used=used+load end
  end
  local change=math.min(supply-used,battery.limit)*seconds
  battery.stored=math.max(0,math.min(battery.capacity,battery.stored+change))
  return on,used
end
return E
