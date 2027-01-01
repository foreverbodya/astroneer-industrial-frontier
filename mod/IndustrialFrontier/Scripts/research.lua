-- Only the mod's four paid devices. The game validates and spends the bytes.
local D={}
local devices={
  {"IF_Junction_IT","Алюминий + медь"},
  {"IF_Sorter_IT","Пластик + медь"},
  {"IF_Router_IT","Титановый сплав + графен"},
  {"IF_Logic_IT","Наноуглеродный сплав + алмаз"}
}
local function valid(x)return x and x:IsValid()end
local function unlocked(s,t)
  if s.bCreativeModeActive and s:IsCatalogUnlockedCreative() then return true end
  local known=s.UnlockedItemTypes
  for i=1,#known do
    local entry=known[i]
    if valid(entry) and entry:GetAddress()==t:GetAddress() then return true end
  end
  return false
end
function D.update(u,pc,action,now)
  if action=="research" or action=="back" or action=="toggle" or action=="kit" then
    u.research=nil
    if action=="toggle" then u.open=false end
    return
  end
  local d=u.research
  if action and action:match("^mk[1234]$") then d.index=tonumber(action:sub(3));d.confirm=nil end
  if action=="next" or action=="tier" then
    d.index=(d.index-1+(action=="next" and 1 or -1))%#devices+1
    d.confirm=nil
  end
  if d.confirm and now>d.confirm then d.confirm=nil end
  local id,ingredients=table.unpack(devices[d.index])
  d.title="Нет пакета предметов";d.recipe=ingredients;d.ready=false;d.status="Проверьте установку мода"
  local t=StaticFindObject("/Game/Mods/IndustrialFrontier/"..id.."."..id.."_C")
  local s=FindFirstOf("AstroGameState")
  if not valid(t) or not valid(s) then return end
  local def=t:GetCDO()
  local cost=def.CatalogData.UnlockCost
  local balance=math.floor(s.CurrentResearchPointBalance)
  d.title=def.Name:ToString()
  d.status=("Цена  %d    /    Баланс  %d байт"):format(cost,balance)
  if unlocked(s,t) then
    d.confirm=nil;d.status="Открыто   ·   малый принтер";return
  end
  if now<(d.sent or 0) then d.status="Запрос отправлен";return end
  d.ready=balance>=cost
  if action=="accept" and d.ready then
    if d.confirm then
      pc:ServerRequestUnlockItem(t,false)
      d.confirm=nil;d.sent=now+2;d.ready=false
    else d.confirm=now+5 end
  end
end
return D
