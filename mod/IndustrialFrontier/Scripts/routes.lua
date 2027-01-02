-- Industrial Frontier. Decisions are independent of frame rate and UE object lifetimes.
local dir=debug.getinfo(1,"S").source:sub(2):match("(.*[/\\])")
local T=dofile(dir.."track.lua")
local R={track=T}
R.levels={{speed=2,rate=60},{speed=4,rate=120},{speed=6,rate=270}}
function R.distance(a,b)
  return math.sqrt((a.X-b.X)^2+(a.Y-b.Y)^2+(a.Z-b.Z)^2)
end
-- Ambiguous pairings are invalid. Never redirect a pending item to a new endpoint.
function R.supports(cm)
  -- The end markers include the first 5 m. Round to a centimetre to absorb replication jitter.
  return math.max(0,math.ceil((math.floor(cm+0.5)-500)/250))
end
local function pose(p)
  return {body=p.body,pad=p.pad,pos=p.pos,front=p.front,up=p.up,socket=p.socket,outward=p.outward}
end
function R.match(ports,range,priced,cache,now,terrain,debugLog)
  local links,degree={},{}
  cache=cache or {}
  now=now or 0
  local live={}
  local due
  local budget=terrain and 6 or math.huge
  for _,s in ipairs(ports) do
    if s.role=="out" then
      for _,t in ipairs(ports) do
        if t.role=="in" and s.tier==t.tier and s.mode==t.mode and s.pair==t.pair then
          local d=R.distance(s.pos,t.pos)
          local key=s.id..">"..t.id.."#"..s.tier..s.mode
          local c
          if s.mode=="belt" and s.front and t.front then
            if d<=math.min(range,T.maximum)+2*(T.edge+T.deck+22) then
              live[key]=true
              c=cache[key]
              if not c or c.range~=range or not T.aligned(c.a,s) or not T.aligned(c.b,t) then
                if budget>0 then
                  budget=budget-1
                  local path,issue=T.build(s,t,range)
                  c={a=pose(s),b=pose(t),path=path,len=path and path.len,range=range}
                  if debugLog then debugLog(key,issue or ("%.2fm, %s"):format(path.len/100,path.straight and "straight" or "curve")) end
                else
                  -- A pending candidate must never give another line exclusive access.
                  degree[s.id]=2;degree[t.id]=2;c=nil
                end
                cache[key]=c
              end
            end
            d=c and c.len or 0
          end
          if d>=50 and d<=range+.000001 then
            degree[s.id]=(degree[s.id] or 0)+1
            degree[t.id]=(degree[t.id] or 0)+1
            links[#links+1]={s=s,t=t,len=d,key=key,path=c and c.path}
          end
        end
      end
    end
  end
  local result={}
  for k in pairs(cache) do if not live[k] then cache[k]=nil end end
  for _,l in ipairs(links) do
    if degree[l.s.id]==1 and degree[l.t.id]==1 then
      local c=cache[l.key]
      if c and not c.path and budget>0 then
        budget=budget-1
        c.path=T.build(l.s,l.t,range)
        if c.path then c.len=c.path.len;l.path=c.path;l.len=c.len;c.a=pose(l.s);c.b=pose(l.t)
        else cache[l.key]=nil end
      end
      local need=priced and not l.s.free and l.s.mode=="belt" and R.supports(l.len) or 0
      local installed=(l.s.supports or 0)+(l.t.supports or 0)
      if installed>=need and (not c or c.path) then
        if c and terrain and (not c.check or now>=c.check) then
          if not due or (c.check or -1)<(cache[due.key].check or -1) then due=l end
        end
        result[#result+1]=l
      end
    elseif cache[l.key] then
      -- Retain only eligibility for ambiguous pairs, not every curve sample.
      local c=cache[l.key]
      c.path=nil;c.clear=nil;c.check=nil
    end
  end
  -- One terrain sweep per scan, oldest first, even on a large factory.
  if due then
    local c=cache[due.key]
    local clear=T.clear(due.path,function(a,b)return terrain(due.s,a,b) end)
    if debugLog and c.clear~=clear then debugLog(due.key,clear and "clear" or "terrain blocked") end
    c.clear=clear;c.check=now+3
  end
  if terrain then
    for i=#result,1,-1 do
      local c=cache[result[i].key]
      if c and not c.clear then table.remove(result,i) end
    end
  end
  table.sort(result,function(a,b) return a.key<b.key end)
  return result
end
-- Source retains the real object until an atomic game move is possible.
-- Removing a marker, moving a rack or taking a queued item cancels its reservation.
function R.step(q,link,now,move)
  local tier=R.levels[link.s.tier]
  local delay=link.len/(tier.speed*100)
  if link.s.mode=="crane" then delay=math.max(delay,3) end
  if not q.a or q.path~=link.path or R.distance(q.a,link.s.pos)>25 or R.distance(q.b,link.t.pos)>25 then
    q.path=link.path
    q.entries={}; q.next=now; q.a=link.s.pos; q.b=link.t.pos;q.held=nil;q.paused=nil
  end
  if link.offline then
    q.paused=q.paused or now;link.paused=q.paused
    return "unpowered"
  end
  if q.paused then
    local elapsed=math.max(0,now-q.paused)
    for _,e in ipairs(q.entries) do e.start=e.start+elapsed;e.finish=e.finish+elapsed end
    if q.held then q.held=q.held+elapsed end
    q.next=q.next+elapsed;q.paused=nil;link.paused=nil
  end
  -- Freeze the entire run while the lead package waits for a slot. Otherwise
  -- every overdue reservation would fire on consecutive server ticks.
  if q.held then
    local wait=math.max(0,now-q.held)
    for i=2,#q.entries do
      local e=q.entries[i]
      e.start=e.start+wait;e.finish=e.finish+wait
    end
    q.next=q.next+wait
    q.held=nil
  end
  local present={}
  for _,x in ipairs(link.s.items) do present[x.id]=x end
  local keep={}
  for _,e in ipairs(q.entries) do
    if present[e.id] then keep[#keep+1]=e; present[e.id]=nil end
  end
  q.entries=keep
  for _,x in ipairs(link.s.items) do
    if not link.t.empty and q.entries[1] and q.entries[1].finish<=now then break end
    if now+0.0001>=q.next and present[x.id] then
      q.entries[#q.entries+1]={id=x.id,start=now,finish=now+delay}
      q.next=math.max(now-0.1,q.next)+60/tier.rate
      break
    end
  end
  local head=q.entries[1]
  if not head then return "idle" end
  if now<head.finish then return "moving" end
  q.held=now
  if not link.t.empty then return "full" end
  if q.fault then return "fault" end
  local ok=move(head.id,link)
  if ok==true then q.held=nil;table.remove(q.entries,1); return "delivered" end
  if ok=="uncertain" then q.fault=true; return "fault" end
  return "blocked"
end
return R
