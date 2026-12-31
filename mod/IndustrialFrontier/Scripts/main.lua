-- UE4SS 4 / Astro 1.47.12.0. Script runs on the game thread only.
local dir=debug.getinfo(1,"S").source:sub(2):match("(.*[/\\])")
local function module(file) return dofile(dir..file..".lua") end
local A,R,V=module("astro"),module("routes"),module("visuals")
local cfg=module("settings")
local queues,locks,view={},{},{}
local lastWorld,lastCount,lastTrade
local function run()
  local game=StaticFindObject("/Script/Engine.Default__GameplayStatics")
  local instance=FindFirstOf("GameInstance")
  if not instance:IsValid() then return end
  local pc=game:GetPlayerController(instance,0)
  local gm=FindFirstOf("AstroGameMode")
  local auth=gm:IsValid() and gm:HasAuthority()
  if auth and gm:GetCurrentLifecycleState()~=9 then return end
  if not auth and (not pc:IsValid() or pc:HasAuthority() or not pc:IsLocalController()) then return end
  local context=auth and gm or pc
  local world=context:GetWorld()
  if not world:IsValid() then return end
  local worldId=world:GetAddress()
  if worldId~=lastWorld then
    if not A.init() then return end
    queues,locks,view={},{},{}
    lastWorld=worldId; lastCount=nil; lastTrade=-10
    print("[IF] World ready. Authority="..tostring(auth).."\n")
  end
  local now=game:GetTimeSeconds(context)
  local ports={}
  local cranes,trade=false,false
  local racks=FindAllOf("Storage_Medium_C") or {}
  if #racks>cfg.maxRacks then
    if lastCount~=-1 then print("[IF] Rack budget exceeded. Automation paused.\n") end
    queues={};V.clear(view);lastCount=-1
    return
  end
  for _,rack in ipairs(racks) do
    if rack:IsValid() and rack:GetWorld():GetAddress()==worldId then
      local p=A.port(rack)
      if p and (p.mode~="crane" or cfg.cranes) then
        ports[#ports+1]=p
        if p.mode=="crane" then cranes=true end
        if p.role=="trade" then trade=true end
      end
    end
  end
  if cranes and cfg.cranes then A.cranes(ports,R) end
  if auth and cfg.trade and now-lastTrade>=1 then
    if trade then A.trade(ports,locks,now,R) else locks={} end
    lastTrade=now
  end
  local links=R.match(ports,cfg.range*100)
  local keep={}
  for _,l in ipairs(links) do
    if auth then
      local q=queues[l.key] or {}
      keep[l.key]=q
      local result=R.step(q,l,now,A.move)
      if result=="fault" and not q.reported then
        q.reported=true
        print("[IF] Ambiguous transfer, stopped "..l.key.."\n")
      elseif cfg.verbose and result=="delivered" then print("[IF] Delivered "..l.key.."\n") end
    end
  end
  queues=keep
  if lastCount~=#links then
    lastCount=#links
    print("[IF] Routes "..#links.."\n")
  end
  if pc:IsValid() and pc:IsLocalController() then
    local drawn=V.draw(view,world,pc,links,now,cfg.quality,R)
    if cfg.verbose and view.count~=drawn then
      view.count=drawn;print("[IF] Local parts "..drawn.."\n")
    end
  end
end
local handle,failures
failures=0
handle=LoopInGameThreadWithDelay(100,function()
  local ok,msg=pcall(run)
  if ok then failures=0; return end
  failures=failures+1
  if failures==1 then print("[IF] Tick failed: "..tostring(msg).."\n") end
  if failures>=3 then
    pcall(V.clear,view)
    print("[IF] Paused after repeated errors.\n")
    CancelDelayedAction(handle)
  end
end)
print("[IF] Industrial Frontier loaded\n")
