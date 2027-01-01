-- UE4SS 4 / Astro 1.47.12.0. Script runs on the game thread only.
local dir=debug.getinfo(1,"S").source:sub(2):match("(.*[/\\])")
local function module(file) return dofile(dir..file..".lua") end
local A,R,V=module("astro"),module("routes"),module("visuals")
local cfg=module("settings")
local H,B=module("industry"),module("building")
local U,M,P=module("builder"),module("panel"),module("plans")
local u,plan,ghost=U.new(),nil,{}
local inputHandle
local function bindControls()
  if inputHandle then return end
  for key,action in pairs({F6="toggle",F7="accept",F8="next",F9="tier",F10="back"}) do
    RegisterKeyBindAsync(Key[key],function() U.input(u,action) end)
  end
  inputHandle=LoopInGameThreadWithDelay(16,function()
    if not u.hud or (not u.open and not u.hint) then return end
    local ok,action=pcall(M.click,u)
    if ok and action then U.input(u,action) end
  end)
  print("[IF] Conveyor tool ready (F6)\n")
end
local function tool(pc,world,ports,now,creative,over)
  bindControls()
  U.update(u,ports,pc.Pawn:K2_GetActorLocation(),{A=A,R=R,cfg=cfg,plan=plan,P=P,creative=creative,over=over},now)
  M.draw(u,pc,now)
  if u.open and u.preview then
    V.draw(ghost,world,pc,{u.preview},now,1,R)
  elseif ghost.spans and next(ghost.spans) then V.clear(ghost) end
end
local buildings={}
local factory
local queues,locks,view={},{},{}
local paths={}
local function report(key,reason)
  print("[IF] Path "..key.." "..reason.."\n")
end
local lastWorld,lastCount,lastTrade,lastScan
local handle,failures,animation
local function animate()
  if not view.clock then return end
  local ok,msg=pcall(function()
    if view.context:IsValid() then V.animate(view,view.clock:GetTimeSeconds(view.context)) end
  end)
  if not ok then
    print("[IF] Animation paused: "..tostring(msg).."\n")
    CancelDelayedAction(animation)
    animation=false
  end
end
local function previewOnly() return false end
local function transfer(id,link)
  V.reveal(view,id)
  return A.move(id,link)
end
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
    H.stop(factory)
    V.clear(view)
    V.clear(ghost)
    M.clear(u)
    u,plan,ghost=U.new(),P.new(dir,cfg,auth),{}
    factory=auth and cfg.production and H.new(dir,cfg) or nil
    queues,locks,view={},{},{}
    paths={}
    buildings={}
    lastWorld=worldId; lastCount=nil; lastTrade=-10;lastScan=-10
    print("[IF] World ready. Authority="..tostring(auth).."\n")
  end
  local now=game:GetTimeSeconds(context)
  local localPlayer=pc:IsValid() and pc:IsLocalController()
  P.update(plan,instance,localPlayer,now)
  local inspecting=u.open or #u.keys>0 or #plan.records>0
  if not auth then
    local interval=cfg.quality==0 and not inspecting and 0.5 or 0
    if now>=lastScan and now-lastScan<interval then return end
    lastScan=now
  end
  local ports={}
  local cranes,trade=false,false
  local racks=FindAllOf("Storage_Medium_C") or {}
  if #racks>cfg.maxRacks then
    if localPlayer and pc.Pawn:IsValid() then pcall(tool,pc,world,ports,now,false,true) end
    if lastCount~=-1 then print("[IF] Rack budget exceeded. Automation paused.\n") end
    H.stop(factory);queues={};V.clear(view);B.update(buildings,world,{});lastCount=-1
    return
  end
  for _,rack in ipairs(racks) do
    if rack:IsValid() and rack:GetWorld():GetAddress()==worldId then
      local p=A.port(rack,inspecting)
      if p and (p.mode~="crane" or cfg.cranes) then
        ports[#ports+1]=p
        if p.mode=="crane" then cranes=true end
        if p.role=="trade" then trade=true end
      end
    end
  end
  local creative=false
  if inspecting then
    local state=FindFirstOf("AstroGameState")
    creative=state:IsValid() and state.bCreativeModeActive
    P.assign(plan,ports,creative)
  end
  if localPlayer and pc.Pawn:IsValid() then
    local ok,msg=pcall(tool,pc,world,ports,now,creative,false)
    if not ok and not u.warned then
      u.warned=true;print("[IF] Tool error "..tostring(msg).."\n")
    end
  end
  if cfg.structures then B.update(buildings,world,ports) end
  if not auth and cfg.quality==0 then return end
  if factory then H.tick(factory,ports,now) end
  if cranes and cfg.cranes then A.cranes(ports,R) end
  if auth and cfg.trade and now-lastTrade>=1 then
    if trade then A.trade(ports,locks,now,R) else locks={} end
    lastTrade=now
  end
  local links=R.match(ports,cfg.range*100,cfg.priced,paths,now,A.terrain,cfg.verbose and report)
  local keep={}
  for _,l in ipairs(links) do
    if auth then
      local q=queues[l.key] or {}
      keep[l.key]=q
      local result=R.step(q,l,now,transfer)
      l.traffic=q.entries
      if result=="fault" and not q.reported then
        q.reported=true
        print("[IF] Ambiguous transfer, stopped "..l.key.."\n")
      elseif cfg.verbose and result=="delivered" then print("[IF] Delivered "..l.key.."\n") end
    elseif l.s.mode=="belt" then
      local q=queues[l.key] or {}
      keep[l.key]=q
      R.step(q,l,now,previewOnly)
      l.traffic=q.entries
    end
  end
  queues=keep
  if lastCount~=#links then
    lastCount=#links
    print("[IF] Routes "..#links.."\n")
  end
  if pc:IsValid() and pc:IsLocalController() then
    local drawn=V.draw(view,world,pc,links,now,cfg.quality,R)
    view.clock=drawn>0 and game or nil
    view.context=context
    if drawn>0 and animation==nil then
      animation=LoopInGameThreadWithDelay(cfg.quality==1 and 33 or 16,animate)
    end
    if cfg.verbose and view.count~=drawn then
      view.count=drawn;print("[IF] Local parts "..drawn.."\n")
    end
  end
end
failures=0
handle=LoopInGameThreadWithDelay(100,function()
  local ok,msg=pcall(run)
  if ok then failures=0; return end
  failures=failures+1
  if failures==1 then print("[IF] Tick failed: "..tostring(msg).."\n") end
  if failures>=3 then
    pcall(H.stop,factory)
    pcall(V.clear,view)
    pcall(V.clear,ghost)
    pcall(M.clear,u)
    print("[IF] Paused after repeated errors.\n")
    CancelDelayedAction(handle)
    if animation then CancelDelayedAction(animation) end
  end
end)
print("[IF] Industrial Frontier loaded\n")
