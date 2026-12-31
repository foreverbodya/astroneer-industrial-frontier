-- Pure Lua model. One step = one second of server time.
local M = {}
local tiers = {
  {rate=60, speed=2, material="compound", per10=2},
  {rate=120, speed=4, material="aluminum", per10=2},
  {rate=270, speed=6, material="steel", per10=2}
}
function M.belt(meters, tier)
  local t = assert(tiers[tier])
  assert(meters > 0)
  return {cost=math.ceil(meters*t.per10/10), material=t.material,
    rate=t.rate, delay=math.ceil(meters/t.speed), cursor=1, phase=0, slots={}}
end

-- One resource per belt. Occupied exit pauses the whole line.
function M.step(b, src, dst)
  if src.kind ~= dst.kind or (b.kind and src.kind ~= b.kind) then return "filter" end
  b.kind = src.kind
  local i = b.cursor
  local load = b.slots[i] or 0
  local delivered = math.min(load, dst.cap-dst.n)
  dst.n = dst.n + delivered
  if delivered < load then
    b.slots[i] = load-delivered
    return "blocked"
  end
  b.phase = b.phase + b.rate
  local take = math.min(src.n, math.floor(b.phase/60))
  b.phase = b.phase % 60
  src.n = src.n - take
  b.slots[i] = take
  b.cursor = i % b.delay + 1
  return "running"
end

-- Docks are dedicated to this crane. The cargo retains its identity.
function M.crane(c, from, to)
  if c.cargo then
    c.left = math.max(0,c.left-1)
    if c.left > 0 then return "moving" end
    if to.box then return "blocked" end
    to.box,c.cargo = c.cargo,nil
    return "placed"
  end
  if not c.auto or to.box or not from.box or from.box.n < from.box.cap then return "idle" end
  c.cargo,from.box,c.left = from.box,nil,c.seconds
  return "picked"
end

-- Simulated trade only. A real adapter must await server confirmation.
function M.trade(r, input, output)
  if r.flight then
    r.flight = math.max(0,r.flight-1)
    if r.flight > 0 then return "flying" end
    if output.kind ~= r.reward or output.cap-output.n < r.amount then return "blocked" end
    output.n = output.n + r.amount
    r.flight = nil
    return "unloaded"
  end
  if not r.auto or input.kind ~= r.payment or input.n < r.price then return "idle" end
  if output.kind ~= r.reward or output.cap-output.n < r.amount then return "blocked" end
  input.n,r.flight = input.n-r.price,r.seconds
  return "launched"
end
return M
