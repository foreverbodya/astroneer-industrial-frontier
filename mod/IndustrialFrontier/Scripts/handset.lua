local K={}
local shell="IF_Tool"
local function valid(x) return x and x:IsValid() end
local function read(path)
  local f=io.open(path,"rb")
  if not f then return "" end
  local s=f:read(160) or "";f:close();return s
end
local function write(path,s)
  local f=io.open(path,"wb")
  if not f then return false end
  local ok=f:write(s)
  return f:close() and ok~=nil
end
local function inspect(pc,A,owned,preferred)
  if not valid(pc) or not valid(pc.Pawn) then return end
  local bag=pc.Pawn:GetBackpack()
  if not valid(bag) then return end
  local c=bag:GetComponentByClass(A.cls)
  if not valid(c) then return end
  local free,found,index
  local slots=c.Slots
  for i=1,#slots do
    local v=slots[i]
    local n=v.Name:ToString():match("^Item Slot ([1-8])$")
    if n and v.SlotTier==1 and v.bCanHoldItem then
      local ref={Component=c,SlotName=v.Name}
      local item=A.st:GetSlotPrimaryItem(ref)
      if valid(item) then
        if item:GetClass():GetFName():ToString()==shell.."_C" then
          if valid(owned) then
            if owned:GetAddress()==item:GetAddress() then return item,n end
          elseif not found or n==preferred then found=item;index=n end
        end
      elseif not free and not A.tools:IsSlotReserved(ref) then free=ref end
    end
  end
  return found,index,free
end
local function issue(h,pc,A)
  if not valid(pc) or not pc:HasAuthority() or not valid(pc.PlayerState) then return end
  local item,_,free=inspect(pc,A)
  if item or not free then return end
  local id=pc.PlayerState.PlayerId
  h.issued=h.issued or {}
  if h.issued[id] then return end
  local cls=StaticFindObject("/Game/Mods/IndustrialFrontier/"..shell.."."..shell.."_C")
  if not valid(cls) or not A.st:SlotValid(free) or A.tools:IsSlotReserved(free) or valid(A.st:GetSlotPrimaryItem(free)) then return end
  local a=A.st:SpawnActorInSlot(free,cls)
  if valid(a) then h.issued[id]=true end
end
function K.server(h,game,instance,A,now)
  if not h.shared or not h.path or now<(h.checked or 0) then return end
  h.checked=now+.5
  local request=read(h.path.."_kit.request")
  if request=="" or request==h.lastRequest then return end
  local stamp,id,x,y,z=request:match("^(%d+) (%d+) (-?%d+) (-?%d+) (-?%d+)$")
  if not stamp or math.abs(os.time()-tonumber(stamp))>4 then return end
  h.lastRequest=request
  for i=0,15 do
    local pc=game:GetPlayerController(instance,i)
    if not valid(pc) then break end
    if valid(pc.PlayerState) and pc.PlayerState.PlayerId==tonumber(id) and valid(pc.Pawn) then
      local v=pc.Pawn:K2_GetActorLocation()
      if (v.X-x)^2+(v.Y-y)^2+(v.Z-z)^2<400^2 then issue(h,pc,A) end
      return
    end
  end
end
local function notice(u,text,now)
  u.notice=text;u.untilTime=now+3
end
function K.update(u,h,pc,A,V,now)
  if not h.path then return end
  local k=u.kit
  if not k then
    local file=h.dir..(h.auth and "solo_" or "host_")..h.path:match("(belts_[%w_]+)$").."_tool.txt"
    k={file=file,index=read(file):match("^([1-8])$")};u.kit=k
  end
  local request=u.getKit;u.getKit=nil
  if u.recipes then
    u.recipes=nil
    for _,id in ipairs({"IF_Tool_IT","IF_Roll_IT"}) do
      local t=StaticFindObject("/Game/Mods/IndustrialFrontier/"..id.."."..id.."_C")
      if valid(t) then
        local def=t:GetCDO()
        if valid(def) and valid(def.CatalogData) and def.CatalogData.UnlockCost==0 then
          pc:ServerRequestUnlockItem(t,false)
        end
      end
    end
    notice(u,"Малый принтер · монтажник = медь + стекло",now)
  end
  if not request and now<(k.poll or 0) then return end
  k.poll=now+(pc.Pawn.BackpackRaised and .2 or .55)

  local item,n,free=inspect(pc,A,k.actor,k.index)
  k.inBag=false
  if item then
    if not valid(k.actor) or item:GetAddress()~=k.actor:GetAddress() then
      k.actor=item;k.model=nil;k.named=nil
    end
    if k.index~=n then
      k.index=n;write(k.file,n)
    end
    k.inBag=true
    if request or k.pending then notice(u,"Монтажник в рюкзаке  ·  ячейка "..n,now) end
    k.pending=nil
    if not k.model then
      k.model=true
      V.handset(item)
    end
  elseif request and not k.pending then
    if valid(k.actor) then notice(u,"Верните монтажник в рюкзак",now)
    elseif not h.write then notice(u,"Выдача доступна на ПК хоста",now)
    elseif not free then notice(u,"Освободите ячейку в рюкзаке",now)
    elseif valid(pc.PlayerState) then
      k.pending=now+5
      notice(u,"Выдача монтажника…",now)
      if h.auth then issue(h,pc,A)
      else
        local v=pc.Pawn:K2_GetActorLocation()
        local data=("%d %d %.0f %.0f %.0f"):format(os.time(),pc.PlayerState.PlayerId,v.X,v.Y,v.Z)
        if not write(h.path.."_kit.request",data) then k.pending=nil;notice(u,"Не удалось передать запрос",now) end
      end
    end
  elseif k.pending and now>k.pending then
    k.pending=nil;notice(u,"Проверьте рюкзак и связь с хостом",now)
  end
end
return K
