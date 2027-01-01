-- Industrial Frontier. Decisions are independent of frame rate and UE object lifetimes.
local R={}
R.levels={{speed=2,rate=60},{speed=4,rate=120},{speed=6,rate=270}}
function R.distance(a,b)
  return math.sqrt((a.X-b.X)^2+(a.Y-b.Y)^2+(a.Z-b.Z)^2)
end
-- Ambiguous pairings are invalid. Never redirect a pending item to a new endpoint.
function R.supports(cm)
  -- The end markers include the first 5 m. Round to a centimetre to absorb replication jitter.
  return math.max(0,math.ceil((math.floor(cm+0.5)-500)/250))
end
function R.match(ports,range,priced)
  local links,degree={},{}
  for _,s in ipairs(ports) do
    if s.role=="out" then
      for _,t in ipairs(ports) do
        if t.role=="in" and s.tier==t.tier and s.mode==t.mode then
          local d=R.distance(s.pos,t.pos)
          if d>=50 and d<=range then
            degree[s.id]=(degree[s.id] or 0)+1
            degree[t.id]=(degree[t.id] or 0)+1
            links[#links+1]={s=s,t=t,len=d,key=s.id..">"..t.id.."#"..s.tier..s.mode}
          end
        end
      end
    end
  end
  local result={}
  for _,l in ipairs(links) do
    if degree[l.s.id]==1 and degree[l.t.id]==1 then
      local need=priced and l.s.mode=="belt" and R.supports(l.len) or 0
      local installed=(l.s.supports or 0)+(l.t.supports or 0)
      if installed>=need then result[#result+1]=l end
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
  if not q.a or R.distance(q.a,link.s.pos)>25 or R.distance(q.b,link.t.pos)>25 then
    q.entries={}; q.next=now; q.a=link.s.pos; q.b=link.t.pos;q.held=nil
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
