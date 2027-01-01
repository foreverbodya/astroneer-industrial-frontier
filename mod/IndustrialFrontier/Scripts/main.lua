-- UE4SS 4 / Astro 1.47.12.0. Script runs on the game thread only.
local dir=debug.getinfo(1,"S").source:sub(2):match("(.*[/\\])")
local function module(file) return dofile(dir..file..".lua") end
local A,R,V=module("astro"),module("routes"),module("visuals")
local cfg=module("settings")
local H,B=module("industry"),module("building")
local U,M,P=module("builder"),module("panel"),module("plans")
local K,I=module("handset"),module("interact")
local D=module("research")
local N,L=module("network"),module("layout")
local routing,nodes={},{}
local Tooltip=module("tooltip")
local W=module("walkway")
local walk={}
local walking
local function carry()
  if not walk.clock or not walk.context:IsValid() then return end
  local ok,msg=pcall(W.tick,walk,walk.clock:GetTimeSeconds(walk.context))
  if not ok then
    walk.clock=nil;walk.failed=true
    print("[IF] Carry stopped "..tostring(msg).."\n")
  end
end
local u,plan,ghost=U.new(),nil,{}
local view={}
local inputHandle
local function bindControls()
  if inputHandle then return end
  for key,action in pairs({J="research",F2="legacy",F3="face",F4="lines",F5="kit",F6="toggle",F7="accept",F8="next",F9="tier",F10="back"}) do
    RegisterKeyBindAsync(Key[key],function() U.input(u,action) end)
  end
  RegisterKeyBindAsync(Key.F,function()
    if u.hover and not u.open then u.use=u.hover.key end
  end)
  inputHandle=LoopInGameThreadWithDelay(16,function()
    if not u.hud or (not u.open and not u.hint) then return end
    local ok,action=pcall(M.click,u)
    if ok and action then U.input(u,action) end
  end)
  print("[IF] Conveyor tool ready (F6)\n")
end
local function aim(pc,links,now)
  if pc.Pawn:IsValid() and not u.open then
    local ok,msg=pcall(function()
      I.update(u,pc,view,links,A,R,plan,P,U,now)
      Tooltip.show(u,view)
    end)
    if not ok then
      u.hover=nil
      if not u.aimError then u.aimError=true;print("[IF] Cursor error "..tostring(msg).."\n") end
    end
  end
end
local function tool(pc,world,ports,now,creative,over)
  bindControls()
  if u.open and not u.research and u.keys[1]=="kit" then
    table.remove(u.keys,1)
    if creative then u.getKit=true else u.recipes=true end
  end
  local ok,msg=pcall(K.update,u,plan,pc,A,V,now)
  if not ok and not u.kitError then u.kitError=true;print("[IF] Handset error "..tostring(msg).."\n") end
  if not u.deviceError then
    local done,err=pcall(V.equipment,view,pc,now,R)
    if not done then u.deviceError=true;print("[IF] Device model error "..tostring(err).."\n") end
  end
  if u.network==nil then u.network=true end
  if u.open and not u.research and u.keys[1]=="legacy" then
    table.remove(u.keys,1)
    u.network=not u.network
    u.from=nil;u.focus=nil;u.edge=nil;u.selected=nil;u.removing=nil;u.preview=nil;u.probe=nil;u.notice=nil
  end
  local h={A=A,R=R,cfg=cfg,plan=plan,P=P,creative=creative,over=over,N=N,nodes=nodes,kit=u.kit and u.kit.inBag}
  if u.open and not u.research and u.keys[1]=="research" then
    table.remove(u.keys,1)
    u.research={index=1};u.preview=nil;u.notice=nil
  end
  if u.research then D.update(u,pc,table.remove(u.keys,1),now)
  elseif u.network then L.update(u,h,now,table.remove(u.keys,1))
  else U.update(u,ports,pc.Pawn:K2_GetActorLocation(),h,now) end
  if u.open or over then u.hover=nil;u.use=nil;Tooltip.hide(u) end
  M.draw(u,pc,now)
  if u.open and u.preview then
    V.draw(ghost,world,pc,{u.preview},now,1,R)
  elseif ghost.spans and next(ghost.spans) then V.clear(ghost) end
end
local buildings={}
local factory
local queues,locks={},{}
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
  if link.s.node then return N.move(A,id,link) end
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
    W.clear(walk);walk={}
    V.clear(view)
    V.clear(ghost)
    Tooltip.hide(u)
    M.clear(u)
    u,plan,ghost=U.new(),P.new(dir,cfg,auth),{}
    factory=auth and cfg.production and H.new(dir,cfg) or nil
    queues,locks,view={},{},{}
    paths={};routing={};nodes={}
    buildings={}
    lastWorld=worldId; lastCount=nil; lastTrade=-10;lastScan=-10
    print("[IF] World ready. Authority="..tostring(auth).."\n")
  end
  local now=game:GetTimeSeconds(context)
  local localPlayer=pc:IsValid() and pc:IsLocalController()
  P.update(plan,instance,localPlayer,now)
  if auth and not localPlayer then
    local ok,msg=pcall(K.server,plan,game,instance,A,now)
    if not ok and not plan.kitError then plan.kitError=true;print("[IF] Kit request error "..tostring(msg).."\n") end
  end
  local inspecting=u.open or #u.keys>0 or #plan.records>0
  if not auth then
    local interval=cfg.quality==0 and not inspecting and not u.kit and 0.5 or 0
    if now>=lastScan and now-lastScan<interval then return end
    lastScan=now
  end
  local ports={}
  local cranes,trade=false,false
  local racks=FindAllOf("Storage_Medium_C") or {}
  if #racks>cfg.maxRacks then
    W.clear(walk)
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
  if cfg.structures then B.update(buildings,world,ports) end
  if factory then H.tick(factory,ports,now) end
  if cranes and cfg.cranes then A.cranes(ports,R) end
  if auth and cfg.trade and now-lastTrade>=1 then
    if trade then A.trade(ports,locks,now,R) else locks={} end
    lastTrade=now
  end
  local endpoints={}
  for i,p in ipairs(ports) do endpoints[i]=p end
  local choosing=localPlayer and pc.Pawn:IsValid() and (u.open or #u.keys>0)
  local network=choosing
  for _,row in ipairs(plan.records) do if row.sa then network=true;break end end
  nodes={}
  if network then
    nodes=N.scan(A,worldId,ports,plan,choosing and pc.Pawn:K2_GetActorLocation(),R,P)
    N.attach(nodes,plan,P,endpoints)
  end
  local links=R.match(endpoints,cfg.range*100,cfg.priced,paths,now,A.terrain,cfg.verbose and report)
  local budget=N.allocate(links,cfg.priced and not creative)
  for _,n in ipairs(nodes) do n.balance=budget[n] or n.rolls*1000 end
  routing=N.dispatch(nodes,queues,routing,now,cfg.rules)
  if localPlayer and pc.Pawn:IsValid() then
    local ok,msg=pcall(tool,pc,world,ports,now,creative,false)
    if not ok and not u.warned then
      u.warned=true;print("[IF] Tool error "..tostring(msg).."\n")
    end
  end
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
  if cfg.walkways~=false and not walk.failed then
    local ok,msg=pcall(W.update,walk,world,links,pc,auth,R,now)
    if not ok then
      W.clear(walk);walk.failed=true
      print("[IF] Walkway error "..tostring(msg).."\n")
    elseif localPlayer then
      walk.context=context;walk.clock=game
      if not walking then walking=LoopInGameThreadWithDelay(16,carry) end
    end
  end
  if lastCount~=#links then
    lastCount=#links
    print("[IF] Routes "..#links.."\n")
  end
  if pc:IsValid() and pc:IsLocalController() then
    local drawn=V.draw(view,world,pc,links,now,cfg.quality,R)
    aim(pc,links,now)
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
    pcall(W.clear,walk)
    pcall(M.clear,u)
    print("[IF] Paused after repeated errors.\n")
    CancelDelayedAction(handle)
    if animation then CancelDelayedAction(animation) end
  end
end)
print("[IF] Industrial Frontier loaded\n")
