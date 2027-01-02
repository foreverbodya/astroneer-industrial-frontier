-- UE4SS 4 / Astro 1.47.12.0. Script runs on the game thread only.
local dir=debug.getinfo(1,"S").source:sub(2):match("(.*[/\\])")
local function module(file) return dofile(dir..file..".lua") end
local A,R,V=module("astro"),module("routes"),module("visuals")
local cfg=module("settings")
local H,B=module("industry"),module("building")
local P,I=module("plans"),module("interact")
local N,Placement=module("network"),module("placement")
local deviceIds={"IF_Roll_IT","IF_Junction_IT","IF_Sorter_IT","IF_Logic_IT","IF_Filter_IT"}
local L=module("language")
local titles={"Конвейер","Разъединитель","Соединитель","Программируемый","Фильтр конвейера"}
local hints={"Создайте сегмент, протяните две ветки к платформам и нажмите F",
  "Один вход, до трёх выходов по очереди","До трёх входов и один выход",
  "Откройте панель для настройки выходов","Установите под образцом в панели фильтров"}
local function recipes(u,pc)
  if u.recipes then return end
  local s=FindFirstOf("AstroGameState")
  if not s:IsValid() or not pc.PlayerState:IsValid() then return end
  local known={}
  local entries=s.UnlockedItemTypes
  for i=1,#entries do
    local entry=entries[i]
    if entry:IsValid() then known[entry:GetAddress()]=true end
  end
  for index,id in ipairs(deviceIds) do
    local t=StaticFindObject("/Game/Mods/IndustrialFrontier/"..id.."."..id.."_C")
    if t:IsValid() and L(false,true) then
      local item=t:GetCDO()
      item.Name=FText(titles[index]);item.Description=FText(hints[index])
    end
    if t:IsValid() and not known[t:GetAddress()] and t:GetCDO().CatalogData.UnlockCost==0 then
      pc:ServerRequestUnlockItem(t,false)
    end
  end
  u.recipes=true
end
local routing,nodes,power={},{},{}
local powerClass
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
local u,plan,ghost={},nil,{}
local view={}
local placement,hooks,centers={},{},{}
local function aim(pc,links,now)
  if pc.Pawn:IsValid() then
    local ok,msg=pcall(function()
      I.update(u,pc,view,links,A,R,plan,P,now)
      Tooltip.show(u,view)
    end)
    if not ok then
      u.hover=nil
      if not u.aimError then u.aimError=true;print("[IF] Cursor error "..tostring(msg).."\n") end
    end
  end
end
local focusLoop,focus
local function updateFocus()
  local f=focus
  if f and f.pc:IsValid() and f.world:IsValid() and f.pc:IsLocalController() then
    aim(f.pc,f.links,f.clock:GetTimeSeconds(f.world))
  end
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
  focus=nil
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
    focus=nil;placement={}
    power=N.power(power,{},{})
    powerClass=StaticFindObject("/Script/Astro.PowerComponent")
    u,plan,ghost={},P.new(dir,cfg,auth),{}
    factory=auth and cfg.production and H.new(dir,cfg) or nil
    queues,locks,view={},{},{}
    paths={};routing={};nodes={};hooks={};centers={}
    buildings={}
    lastWorld=worldId; lastCount=nil; lastTrade=-10;lastScan=-10
    print("[IF] World ready. Authority="..tostring(auth).."\n")
  end
  local now=game:GetTimeSeconds(context)
  local localPlayer=pc:IsValid() and pc:IsLocalController()
  P.update(plan,instance,localPlayer,now)
  local inspecting=#plan.records>0
  local ports={}
  local cranes,trade=false,false
  local racks=FindAllOf("Storage_Medium_C") or {}
  if #racks>cfg.maxRacks then
    focus=nil
    power=N.power(power,{},{})
    centers=Placement.center(centers,plan,{},{},R.track)
    W.clear(walk)
    V.clear(ghost);Tooltip.hide(u)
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
  local rolls=FindAllOf("IF_Roll_C") or {}
  local here=localPlayer and pc.Pawn:IsValid() and pc.Pawn:K2_GetActorLocation()
  local ghosts,pins={},{}
  nodes={}
  local nearby=here and (#rolls>0 or #(FindAllOf("IF_Logic_C") or {})>0)
  if nearby or inspecting or #rolls>0 then
    nodes=N.scan(A,worldId,ports,plan,nearby and here,R,P)
    local h={A=A,R=R,N=N,P=P,plan=plan,cfg=cfg,nodes=nodes,ghosts=ghosts}
    Placement.collect(rolls,nodes,worldId)
    hooks=Placement.scanHooks(hooks,rolls,h,worldId)
    pins=h.hooks
    Placement.refresh(placement,h,now)
    N.attach(nodes,plan,P,endpoints)
    if here then Placement.connect(h,now,u.build) end
  else placement={} end
  local links=R.match(endpoints,cfg.range*100,cfg.priced,paths,now,A.terrain,cfg.verbose and report)
  N.allocate(links,false)
  if auth then centers=Placement.center(centers,plan,pins,links,R.track) end
  power=N.power(power,nodes,links,auth,powerClass,cfg.splitterPower or 2,plan,P,now,cfg.beltPower or 1)
  routing=N.dispatch(nodes,queues,routing,now,cfg.rules)
  if here then V.project(ghost,world,ghosts) end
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
    recipes(u,pc)
    V.equipment(view,pc,now,R,nodes,A,u)
    Tooltip.routers(view.devices)
    u.pins=pins;u.build=nil
    Tooltip.modules(u,pins)
    focus={pc=pc,world=context,clock=game,links=links}
    if not focusLoop then focusLoop=LoopInGameThreadWithDelay(1,updateFocus) end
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
    focus=nil
    pcall(H.stop,factory)
    pcall(Placement.center,centers,plan,{},{},R.track)
    pcall(N.power,power,{},{})
    pcall(V.clear,view)
    pcall(V.clear,ghost)
    pcall(W.clear,walk)
    pcall(Tooltip.hide,u)
    print("[IF] Paused after repeated errors.\n")
    CancelDelayedAction(handle)
    if animation then CancelDelayedAction(animation) end
  end
end)
print("[IF] Industrial Frontier loaded\n")
