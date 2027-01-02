-- Build from game slot transitions. One physical T1 conveyor owns one span.
local D={}
local H=dofile(debug.getinfo(1,"S").source:sub(2):match("(.*[/\\])").."hooks.lua")
D.scanHooks=H.scan
D.center=H.center
local function valid(o)return o and o:IsValid() end
local function name(o)return o:GetFName():ToString() end
local function xyz(p)return {X=p.X,Y=p.Y,Z=p.Z} end
local function parentSlot(item,byId)
  local path=""
  for depth=1,5 do
    local parent=item:GetAttachParentActor()
    if not valid(parent) or not valid(item.CurrentSlot.Component) then return end
    path=item.CurrentSlot.SlotName:ToString().."/"..item:GetSubSlotIndex().."/"..path
    local n=byId[name(parent)]
    if n then
      local k=0
      for j=1,#path do k=(k*131+path:byte(j))%2147483647 end
      return n,k
    end
    item=parent
    if not name(item:GetClass()):match("^Storage_") and not name(item:GetClass()):match("^IF_") then return end
  end
end
function D.collect(rolls,nodes,worldId)
  local byId,items={},{}
  for _,n in ipairs(nodes) do byId[n.id]=n;n.sockets={} end
  for _,item in ipairs(rolls) do
    if valid(item) and item:GetWorld():GetAddress()==worldId then
      local state=item:GetMotionState()
      local n,k
      if state==2 then n,k=parentSlot(item,byId) end
      if n then n.sockets[k]=name(item) end
      if n or state==1 or state==0 then
        items[#items+1]={id=name(item),node=n,slot=k,pos=xyz(item:K2_GetActorLocation()),loose=state==0}
      end
    end
  end
  return items
end
local function resolve(nodes,byId,id,pos,P)
  if id then return byId[id] end
  local found
  for _,n in ipairs(nodes) do
    if P.near(n.pos,pos) then if found then return end;found=n end
  end
  return found
end
function D.allows(n,inputs,outputs)
  if n.modules>1 then return false end
  if n.level==1 then return inputs<=1 and outputs<=3 end
  if n.level==2 then return inputs<=3 and outputs<=1 end
  return true
end
function D.available(a,b)
  return D.allows(a,a.inCount or 0,(a.outCount or 0)+1)
    and D.allows(b,(b.inCount or 0)+1,b.outCount or 0)
end
local function propose(a,b,h)
  if not a or not b or a==b or a.moving or b.moving or not D.available(a,b) then return end
  for _,p in ipairs(h.N.options(a,b,h.R.track,h.cfg.range*100)) do
    local path=h.R.track.build(p.s,p.t,h.cfg.range*100)
    if path and h.R.track.clear(path,function(x,y)return h.A.terrain(p.s,x,y)end) then
      return p.s,p.t,path
    end
  end
end
local function candidate(a,pos,nodes,R)
  local best,chosen=420
  for _,n in ipairs(nodes) do
    if n~=a then
      for _,f in ipairs(n.faces) do
        local d=R.distance(pos,f.pos)
        if d<best then best=d;chosen=n end
      end
    end
  end
  return chosen
end
local function ghost(h,f,g,key,path)
  if not f or not g then return end
  local T=h.R.track
  path=path or T.build(f,g,h.cfg.range*100)
  local blocked=not path or not T.clear(path,function(a,b)return h.A.terrain(f,a,b) end)
  h.ghosts[#h.ghosts+1]={key=key,s=f,t=g,path=path,blocked=blocked}
end
-- Track each table by actor during manipulation. Persist only the settled pose.
function D.refresh(d,h,now)
  local plan,P=h.plan,h.P
  local byId,rows={},{}
  plan.follow={}
  for _,n in ipairs(h.nodes) do byId[n.id]=n;n.socketsInUse={} end
  local changed=false
  for i,r in ipairs(plan.records) do
    local keep=true
    if r.sa then
      local a=resolve(h.nodes,byId,r.aid,r.a,P)
      local b=resolve(h.nodes,byId,r.bid,r.b,P)
      r.suspended=true
      if a then r.aid=a.id;plan.follow[a.id]=true end
      if b then r.bid=b.id;plan.follow[b.id]=true end
      if a and b then
        local owner=r.owner==1 and a or b
        local absent=r.owner and r.owner~=3 and not owner.sockets[r.slot]
        if r.owner==3 then
          absent=not H.match(r,a,b,h)
        elseif r.owner then owner.socketsInUse[r.slot]=true end
        if a.moving or b.moving then
          r.settle=now+.25
          ghost(h,a.byCode[r.sa],b.byCode[r.sb],"carry"..i)
        elseif absent then
          r.missing=r.missing or now
          if plan.write and now-r.missing>1 and owner.dist<1800 and (r.seen or r.owner==3 and now-r.missing>5) then
            keep=false;changed=true
          end
        else
          r.seen=true;r.missing=nil
          if r.deploy and now<r.deploy and a.byCode[r.sa] and b.byCode[r.sb] then
            ghost(h,a.byCode[r.sa],b.byCode[r.sb],"deploy"..i)
            if h.ghosts[#h.ghosts] then h.ghosts[#h.ghosts].grow=math.max(.06,1-(r.deploy-now)/.75) end
          elseif now>=(r.settle or 0) then
            r.suspended=false
            if plan.write and (h.R.distance(a.pos,r.a)>2 or h.R.distance(b.pos,r.b)>2) then
              r={a=a.pos,b=b.pos,aid=a.id,bid=b.id,sa=r.sa,sb=r.sb,slot=r.slot,owner=r.owner,hook=r.hook,tier=r.tier,seen=true}
              changed=true
            end
          end
        end
      end
    end
    if keep then rows[#rows+1]=r end
  end
  if changed then P.commit(plan,rows) end
end
function D.connect(h,now)
  local plan=h.plan
  for id,pin in pairs(h.hooks or {}) do
    local a,b=pin[1],pin[2]
    if not pin.used and plan.write and not plan.error and #plan.records<64 then
      if a and b and a~=b then
        local f,g,path=propose(a,b,h)
        if f then
          local rows={}
          for i,r in ipairs(plan.records) do rows[i]=r end
          rows[#rows+1]={a=a.pos,b=b.pos,aid=a.id,bid=b.id,sa=f.code,sb=g.code,
            owner=3,slot=1,hook=id,tier=1,seen=true,deploy=now+.75}
          if h.P.commit(plan,rows) then
            f.pair=#rows;g.pair=#rows
            a.outCount=(a.outCount or 0)+1;b.inCount=(b.inCount or 0)+1
            ghost(h,f,g,"deploy"..#rows,path);h.ghosts[#h.ghosts].grow=.06
            print("[IF] Connected platform hooks "..f.code.." -> "..g.code.."\n")
          end
        elseif a.faces[1] and b.faces[1] then
          ghost(h,a.faces[1],b.faces[1],id)
          h.ghosts[#h.ghosts].blocked=true
        end
      elseif pin.actor then
        local source=a or b
        local p=xyz(pin.actor:K2_GetActorLocation())
        local dest=candidate(source,p,h.nodes,h.R)
        if dest then
          local f,g,path=propose(a or dest,b or dest,h)
          if f then ghost(h,f,g,id,path) end
        end
      end
    end
  end
end
function D.track(d,h,items,now)
  local plan=h.plan
  local byId,live={},{}
  for _,n in ipairs(h.nodes) do byId[n.id]=n end
  for _,item in ipairs(items) do
    local old=d[item.id]
    local a=old and byId[old.node]
    local b=item.node
    if h.hooks and h.hooks[item.id] then a=nil;b=nil end
    if b then
      live[item.id]={node=b.id,at=now}
      if plan.write and not plan.error and a and b~=a and #plan.records<64 and not b.socketsInUse[item.slot] then
        local f,g=propose(a,b,h)
        if f then
          local rows={}
          for _,r in ipairs(plan.records) do rows[#rows+1]=r end
          rows[#rows+1]={a=a.pos,b=b.pos,aid=a.id,bid=b.id,sa=f.code,sb=g.code,
            owner=2,slot=item.slot,tier=1,seen=true}
          if h.P.commit(plan,rows) then
            b.socketsInUse[item.slot]=true
            f.pair=#rows;g.pair=#rows
            a.outCount=(a.outCount or 0)+1;b.inCount=(b.inCount or 0)+1
            print("[IF] Conveyor installed "..f.code.." -> "..g.code.."\n")
          end
        else
          print("[IF] No valid free conveyor faces or port limit reached\n")
        end
      end
    elseif a and item.loose then
      if now-old.at<.35 then live[item.id]=old end
    elseif a then
      live[item.id]={node=a.id,at=now}
      local dest=candidate(a,item.pos,h.nodes,h.R)
      if dest then
        local f,g,path=propose(a,dest,h)
        if f then ghost(h,f,g,item.id,path)
        elseif a.faces[1] and dest.faces[1] then ghost(h,a.faces[1],dest.faces[1],item.id);h.ghosts[#h.ghosts].blocked=true end
      else
        local first,dist
        for _,f in ipairs(a.faces) do
          local dx=h.R.distance(item.pos,f.pos)
          if not f.pair and (not dist or dx<dist) then first=f;dist=dx end
        end
        if first and dist>90 and dist<2600 then
          h.ghosts[#h.ghosts+1]={key=item.id,s=first,t={pos=item.pos,up=a.up},blocked=dist>h.cfg.range*100}
        end
      end
    end
  end
  return live
end
return D
