-- Server-side factory controller. Gameplay state lives in two versioned text files.
-- No deserialization of Lua code, client commands or remote services.
local H={}
local function valid(x) return x and x:IsValid() end
local function read(path)
  local f=io.open(path,"rb")
  if not f then return end
  local s=f:read(100001); f:close()
  return s or ""
end
local function write(path,text)
  local f=assert(io.open(path,"wb"));assert(f:write(text));assert(f:close())
end
local function init(h)
  local slot=StaticFindObject("/Script/Astro.Default__AstroServerSettings")
  local profile=h.cfg.profile
  assert(profile:match("^[%w_]+$"))
  if valid(slot) then
    local name=slot.ActiveSaveFileDescriptiveName:ToString()
    if name~="" then
      local hash=0
      for i=1,#name do hash=(hash*31+name:byte(i))%2147483647 end
      profile=profile.."_"..hash
    end
  end
  h.path=h.dir.."factory_"..profile
  local exists=false
  for i=0,1 do
    local text=read(h.path.."_"..i..".txt")
    if text then
      exists=true
      local ok,p=pcall(h.P.decode,text,h.c,h.e)
      if ok and (not h.state or h.state.sequence<p.sequence) then h.state=p end
    end
  end
  assert(not exists or h.state,"no complete checkpoint, refusing to overwrite state")
  h.state=h.state or h.P.new(h.c,h.e)
  h.cls=StaticFindObject("/Script/Astro.PowerComponent")
  assert(valid(h.cls))
end
local function checkpoint(h)
  local p=h.state
  p.sequence=p.sequence+1
  write(h.path.."_"..(p.sequence%2)..".txt",h.P.encode(p))
end
local translations={working="В работе",full="Заполнено",generating="Генерация",partial="Часть без питания",
 unpowered="Нет питания",idle="Простой",waiting="Нет сырья",locked="Закрыто",absent="Нет цеха"}
local radio={
  "Смена 17 не вышла на связь. Корпорация прислала чертёж аварийного маяка. Начните со ста пластин для обшивки.",
  "Маяк заговорил голосом диспетчера пропавшей смены. «Приём… у нас тут ещё…» Чтобы разобрать запись, соберите антенную решётку. Каждый минутный комплект должен прийти вовремя.",
  "В записи слышен гул турбины. За старой шахтой обнаружен подземный цех. Восстановите его управление, чтобы прочитать бортовой журнал.",
  "Последний рейс ушёл к заброшенному карьеру. Вместо обратной тары в порт вернулись пустые скафандры. Подготовьте груз для экспедиции.",
  "Ноктис. На краю карьера работает посадочный огонь. Пока док разобран, сесть невозможно. На базе ждут первые кассеты для энергоблока.",
  "Передатчик всё ещё работает. «Мы внизу. Они слышали нас с первого дня». Разверните орбитальную сеть. Корпорация требует передать ей единственный канал связи.",
  "Сеть готова. Установите на отдельном складе с двумя разными светильниками шесть солнечных панелей (0600) для корпорации или шесть ветряков (0060) для спасателей. Один адрес в течение 30 секунд закрепит общий выбор. Снимите маркер для отмены.",
  "Канал передан корпорации. Заявка закрыта, в ведомости смены 17 появилась строка «переведены». Каждую полночь с карьера приходит пустой пакет.",
  "Координаты открыты спасателям. В эфире по очереди называют семнадцать имён. Под конец диспетчер просит оставить маяк включённым."
}
local function display(h,counts)
  local p=h.state
  local ch=h.c.chapters[p.age]
  local parts={[1]=[=[<!doctype html><html lang="ru"><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><meta http-equiv="refresh" content="10"><title>Industrial Frontier</title><style>body{background:#eff5f8;color:#163758;max-width:970px;margin:2em auto;padding:0 12px;font:16px/1.45 "Segoe UI",sans-serif}table{width:100%;border-collapse:collapse;background:white}td,th{text-align:left;padding:.45em;border-bottom:1px solid #d6e5ec}th{position:sticky;top:0;background:#163758;color:white}.work{color:#006d59}.wait{color:#a34813}h1{margin-bottom:0}code{font-size:17px}small{color:#506877}</style><h1>Industrial Frontier</h1>]=]}
  local function line(s) parts[#parts+1]=s end
  line("<small>Снимок на "..p.time.." с работы терминала. Обновляется каждые 10 с при активном производстве.</small>")
  if ch then
    local target=ch.minutes*ch.rate
    line("<h2>"..p.age.." · "..ch.name.." · "..h.c.by[ch.goal].name.."</h2>")
    if p.age==2 or p.age==6 then
      line(("В окне %d / %d ед. за %d с. Серия %d / %d мин."):format(p.score,ch.rate,p.minute,p.streak,ch.minutes))
    else line(("Принято %d из %d ед."):format(p.score,target)) end
  else line("<h2>"..(p.age==7 and "Кому отправить сигнал?" or "Сигнал отправлен · Свободная игра").."</h2>") end
  line("<p>"..radio[p.age].."</p>")
  if p.signal then line("<b>"..(p.signal==8 and "Корпорация" or "Спасатели").." · "..p.hold.." / 30 с</b>") end
  line("<p>Код склада — число малых батарей, солнечных панелей, ветряков и генераторов. Для каждого склада нужен один рабочий светильник и один прожектор. Терминал имеет код 6000. U/s показывает запрос или отдачу цехов.</p>")
  line("<table><tr><th>Код</th><th>Продукт</th><th>Линии</th><th>Запас</th><th>U/s</th><th>Состояние</th></tr>")
  for _,r in ipairs(h.c.rows) do
    if r.age<=p.age or counts[r.id] then
      local id=r.id;local status=p.states[id]
      local label=translations[status] or "—"
      if status=="waiting" then
        local missing={}
        for k,v in pairs(r.inputs) do if p.stock[k]<v then missing[#missing+1]=h.c.by[k].name end end
        if #missing>0 then label=label.." · "..table.concat(missing,", ") end
      end
      local color=not counts[id] and "" or (status=="working" or status=="generating") and "work" or "wait"
      line(('<tr class="%s"><td><code>%s</code></td><td>%s</td><td>%d</td><td>%d</td><td>%+d</td><td>%s</td></tr>'):format(color,p.recipes[id],r.name,counts[id] or 0,p.stock[id],p.power[id] or 0,label))
    end
  end
  line("</table></html>")
  write(h.dir.."status.html",table.concat(parts,"\n"))
end
function H.new(dir,cfg)
  local h={dir=dir,cfg=cfg,last=-10,attached={}}
  for k,n in pairs({P="production",c="catalog",e="energy"}) do h[k]=dofile(dir..n..".lua") end
  h.codes=h.P.new(h.c,h.e).marks
  return h
end
local function restore(a)
  if valid(a.comp) and a.comp:GetNetPowerOutput()==a.demand then a.comp:SetNetPowerOutput(a.old) end
end
function H.stop(h)
  if not h then return end
  for _,entry in pairs(h.attached) do restore(entry) end
  h.attached={}
  if h.active then h.active=false;checkpoint(h) end
end
function H.tick(h,ports,now)
  if now-h.last<1 then return end
  h.last=math.max(now-0.2,h.last+1)
  local enabled,corp,rescue=false,false,false
  local active={}
  for _,port in ipairs(ports) do
    local id=h.codes[port.code]
    if id=="terminal" then enabled=true
    elseif port.code=="0600" then corp=true
    elseif port.code=="0060" then rescue=true
    elseif id then port.recipe=id;active[#active+1]=port end
  end
  if not enabled then
    if h.state then h.state.signal=nil;h.state.hold=0 end
    H.stop(h);return
  end
  if not h.state then init(h) end
  local p=h.state
  local counts,supplied,keep={},{},{}
  table.sort(active,function(a,b)return a.id<b.id end)
  for _,a in ipairs(active) do
    local id=a.recipe
    local comp=a.actor:GetComponentByClass(h.cls)
    if valid(comp) then
      local old=h.attached[a.id]
      if old and (not valid(old.comp) or old.comp:GetAddress()~=comp:GetAddress()) then old=nil end
      local units=a.units
      counts[id]=(counts[id] or 0)+units
      if old and old.id==id and old.demand==-units*h.c.by[id].w and comp:IsFullySupplied() and comp.NetActualLoad<=old.demand+0.001 then
        supplied[id]=(supplied[id] or 0)+units
      end
      keep[a.id]={id=id,comp=comp,old=old and old.old or comp:GetDefaultNetPowerOutput(),units=units}
    end
  end
  for k,entry in pairs(h.attached) do if not keep[k] then restore(entry) end end
  local previous=p.age
  h.P.step(p,counts,supplied,corp~=rescue and (corp and 8 or 9) or nil)
  local left={}
  for _,a in ipairs(active) do
    local t=keep[a.id]
    if t then
      local id=t.id
      local draw=p.power[id]
      if draw>0 then
        local maxPower=t.units*(p.generation[id]-h.c.by[id].w)
        t.demand=math.min(left[id] or draw,maxPower)
        left[id]=(left[id] or draw)-t.demand
      else t.demand=draw*t.units/counts[id] end
      if t.comp:GetNetPowerOutput()~=t.demand then t.comp:SetNetPowerOutput(t.demand) end
    end
  end
  h.attached=keep
  if not h.active or p.time%10==0 or previous~=p.age then
    checkpoint(h);display(h,counts)
    print(("[IF] Factory t=%d phase=%d score=%d sites=%d\n"):format(p.time,p.age,p.score,#active))
  end
  h.active=true
end
return H
