-- Location-bound routes. No game actors, inventory or executable Lua in the file.
local P={}
local function read(path)
  local f=io.open(path,"rb")
  if not f then return end
  local s=f:read(16385) or ""
  f:close()
  return s
end
local function write(path,s)
  local f=io.open(path,"wb")
  if not f then return false end
  local ok=f:write(s)
  return f:close() and ok~=nil
end
local function xyz(s)
  local x,y,z=s:match("^(-?%d+),(-?%d+),(-?%d+)$")
  if not x or #x>10 or #y>10 or #z>10 then return end
  return {X=tonumber(x),Y=tonumber(y),Z=tonumber(z)}
end
local function coord(p)
  return ("%d,%d,%d"):format(math.floor(p.X+.5),math.floor(p.Y+.5),math.floor(p.Z+.5))
end
function P.encode(records,seq)
  local lines={"IFB1 "..seq}
  for _,r in ipairs(records) do
    if r.owner then lines[1]="IFB3 "..seq
    elseif r.sa and lines[1]:sub(1,4)=="IFB1" then lines[1]="IFB2 "..seq end
    lines[#lines+1]=r.tier.." "..coord(r.a).." "..coord(r.b)..(r.sa and (" "..r.sa.." "..r.sb) or "")
      ..(r.owner and (" "..r.owner.." "..r.slot) or "")
  end
  return table.concat(lines,"\n").."\nEND\n"
end
function P.decode(text)
  if not text or #text>16384 then return end
  local n=text:match("^IFB[123] (%d+)\n")
  if not n or #n>12 then return end
  local records={}
  for line in text:gmatch("[^\n]+") do
    local base,owner,slot=line:match("^(.-) ([123]) (%d+)$")
    if not base or not base:match("^%d %S+ %S+ %d+ %d+$") then base=line;owner=nil;slot=nil end
    if owner=="3" and slot~="1" and slot~="2" then return end
    if slot and #slot>10 then return end
    local level,a,b,sa,sb=base:match("^([123]) (%S+) (%S+) (%d+) (%d+)$")
    if level then
      sa,sb=tonumber(sa),tonumber(sb)
      if sa<1 or sa>256 or sb<1 or sb>256 then return end
    else level,a,b=line:match("^([123]) (%S+) (%S+)$") end
    if level then
      if #records>=64 or not xyz(a) or not xyz(b) then return end
      records[#records+1]={a=xyz(a),b=xyz(b),tier=tonumber(level),sa=sa,sb=sb,owner=tonumber(owner),slot=tonumber(slot)}
    end
  end
  if P.encode(records,tonumber(n))==text then return records,tonumber(n) end
end
local function loadPlan(h,path)
  local best,exists=-1,false
  local records={}
  for slot=0,1 do
    local text=read(path.."_"..slot..".txt")
    if text then
      exists=true
      local rows,n=P.decode(text)
      if rows and n>best then records=rows;best=n end
    end
  end
  h.error=exists and best<0
  if not h.error or path~=h.path then
    h.records=records;h.seq=math.max(best,0);h.path=path
  end
  return exists
end
function P.commit(h,records)
  if not h.path or h.error or not h.write or #records>64 then return false end
  local n=h.seq+1
  if not write(h.path.."_"..(n%2)..".txt",P.encode(records,n)) then return false end
  h.seq=n;h.records=records
  return true
end
function P.new(dir,cfg,auth)
  local bridge=read(dir.."LocalBeltFolder.txt")
  if bridge then bridge=bridge:match("^([^\r\n]+)") end
  return {dir=dir,shared=bridge and (bridge.."/"),profile=cfg.profile,auth=auth,records={},poll=-1}
end
function P.update(h,instance,localPlayer,now)
  if now<h.poll then return end
  h.poll=now+.8
  if h.auth then
    local save=instance:GetActiveSaveFileDescriptiveName():ToString()
    local key=0
    for j=1,#save do key=(key*31+save:byte(j))%2147483647 end
    local id="belts_"..h.profile.."_"..key
    local shared=not localPlayer and h.shared
    local path=(shared or h.dir)..id
    if shared then write(shared.."online.txt",id.." "..os.time()) end
    h.write=localPlayer
    if path~=h.path or shared then
      local firstSave=localPlayer and h.unnamed and save~="" and not h.error and #h.records>0
      local old=h.records
      local exists=loadPlan(h,path)
      if firstSave and not exists and not P.commit(h,old) then
        h.records=old;h.error=true
      end
      h.unnamed=save==""
    end
  elseif h.shared then
    local id,stamp=(read(h.shared.."online.txt") or ""):match("^(belts_[%w_]+) (%d+)$")
    if id and math.abs(os.time()-tonumber(stamp))<=4 then
      local path=h.shared..id
      if path~=h.path then loadPlan(h,path) end
      h.write=true
    else h.write=false;h.records={};h.path=nil end
  end
end
function P.near(a,b)
  return (a.X-b.X)^2+(a.Y-b.Y)^2+(a.Z-b.Z)^2<45^2
end
function P.assign(h,ports,creative)
  for _,p in ipairs(ports) do
    if p.mode=="belt" then
      for i,r in ipairs(h.records) do
        local first,last=P.near(r.a,p.pos),P.near(r.b,p.pos)
        if not r.sa and (first or last) then
          p.pair=i;p.role=first and "out" or "in";p.tier=r.tier
          p.supports=p.modules[r.tier];p.free=creative
          break
        end
      end
    end
  end
end
-- Dedicated clients don't receive NetActualLoad. Send only the energized
-- powered ends in the same local bridge as the matching route revision.
function P.power(h,nodes,now)
  local file=h.path.."_power.txt"
  if h.auth then
    local bits={}
    for _,n in ipairs(nodes) do
      if (n.demand or 0)>0 and not n.offline then
        for _,f in ipairs(n.edges) do bits[#bits+1]=" "..f.pair..f.role.." " end
      end
    end
    table.sort(bits)
    local body=h.seq.."|"..table.concat(bits).."|"
    if h.powerText~=body or file~=h.powerFile or now>=(h.powerTime or 0) then
      if write(file,body..os.time()) then h.powerText=body;h.powerFile=file;h.powerTime=now+1 end
    end
  else
    if now>=(h.powerTime or 0) or h.powerFile~=file then
      h.powerText=read(file) or "";h.powerTime=now+.25;h.powerFile=file
    end
    local text=h.powerText or ""
    local seq,ts=text:match("^(%d+)|.*|(%d+)$")
    if seq~=tostring(h.seq) or math.abs(os.time()-tonumber(ts))>2 then return end
    for _,n in ipairs(nodes) do
      if (n.demand or 0)>0 then
        for _,f in ipairs(n.edges) do
          if text:find(" "..f.pair..f.role.." ",1,true) then n.offline=false;break end
        end
      end
    end
  end
end
return P
