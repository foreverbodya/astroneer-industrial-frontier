-- Industrial Frontier. Fictional game recipes, ordered from sources to sinks.
-- id, label, machine, units per cycle, seconds, U/s while active, inputs
local C={rows={},by={},machines={},chapters={}}
local function machines(...)
  for _,pair in ipairs({...}) do C.machines[pair[1]]=pair[2] end
end
machines({"mine","Экстрактор"},{"furnace","Печь"},{"press","Пресс"},{"wire","Волочильный стан"},
 {"work","Верстак"},{"roll","Прокатный стан"},{"cut","Резак"},{"mill","Дробилка"},
 {"mix","Смеситель"},{"oven","Печь спекания"},{"chem","Химическая установка"},
 {"mount","Монтажный автомат"},{"fab","Сборщик"},{"lam","Ламинатор"},{"optic","Оптический станок"},
 {"heavy","Тяжёлый сборщик"},{"port","Грузовой терминал"},{"orbit","Орбитальная верфь"},
 {"farm","Сборщик органики"},{"well","Газосборник"},{"pump","Водозабор"},
 {"sun","Ветровая и солнечная ферма"},{"bio","Брикетный генератор"},{"gt","Газовая турбина"},
 {"heat","Теплоцентраль"},{"atom","Атомный блок"},{"cycle","Вторичный блок"},
 {"sort","Сортировщик"},{"pack","Кассетный автомат"},{"cool","Конденсатор"})
local age=0
local function chapter(name,goal,minutes,rate,mode,mk)
  age=age+1
  C.chapters[age]={name=name,goal=goal,minutes=minutes,rate=rate,mode=mode,mk=mk}
end
-- type: raw = map resource, product = crafted, grid = power only.
-- zone: base = normal factory, utility = site service, remote = Noctis.
local function r(id,label,machine,out,sec,w,inputs,kind,zone)
  assert(not C.by[id] and C.machines[machine] and out>0 and sec>0 and w>=0,id)
  local row={id=id,name=label,m=machine,out=out,sec=sec,w=w,inputs=inputs or {},
    age=age,kind=kind or "product",zone=zone or "base"}
  for k,n in pairs(row.inputs) do assert(C.by[k] and n>0,id.." <- "..k) end
  C.rows[#C.rows+1]=row
  C.by[id]=row
end
local function raw(id,label,m,rate,w,zone) r(id,label,m,rate,60,w,{},"raw",zone) end
local function u(id,label,m,rate,w,inputs,kind) r(id,label,m,rate,60,w,inputs,kind,"utility") end
chapter("Первая ночь","plate",2,50,"starter",1)
raw("ore","Железная руда","mine",120,8)
raw("copper","Медная руда","mine",120,8)
raw("sand","Кварцевый песок","mine",120,8)
r("ingot","Железная заготовка","furnace",2,1,16,{ore=2})
r("plate","Базовая пластина","press",1,1,12,{ingot=1})
r("rod","Катанка","roll",2,2,12,{ingot=1})
r("coil","Медная лента","furnace",2,2,16,{copper=1})
r("strand","Токопроводящая жила","wire",4,2,12,{coil=1})
r("glass","Оптическое стекло","furnace",2,3,16,{sand=2})
r("bolt","Крепёж","cut",4,2,8,{rod=1})
r("cell","Зарядная ячейка","work",1,4,8,{plate=1,strand=2})
r("beacon","Плата маяка","work",1,6,8,{cell=1,glass=1,bolt=2})
u("starter","Ветровая и солнечная генерация","sun",1,0,{},"grid")

chapter("Помехи","plate",10,120,"biomass",2)
raw("carbon","Углеродистая руда","mine",120,12)
raw("bauxite","Боксит","mine",120,12)
r("powder","Углеродная крошка","mill",4,2,24,{carbon=2})
r("steel","Конструкционная сталь","furnace",2,2,24,{ingot=2,powder=1})
r("alloy","Лёгкий сплав","furnace",2,2,24,{bauxite=2})
r("pipe","Стальная труба","roll",2,3,24,{steel=1})
r("bearing","Подшипник","work",2,4,16,{steel=1,bolt=2})
r("rail","Направляющая","cut",2,3,16,{steel=1,plate=1})
r("frame","Рама","work",1,4,20,{rail=2,bolt=4})
r("rotor","Ротор двигателя","work",1,4,20,{bearing=1,strand=4,rod=1})
r("engine","Электродвигатель","fab",1,6,32,{rotor=1,alloy=1,coil=2})
r("relay","Силовое реле","mount",1,4,24,{cell=1,coil=1,bolt=2})
raw("leaves","Органика","farm",12,8,"utility")
u("brick","Брикет","press",6,12,{leaves=12})
u("biomass","Брикетная генерация","bio",1,4,{brick=6},"grid")

chapter("Подземный цех","control",10,6,"gas",2)
raw("resin","Природная смола","mine",90,16)
raw("air","Атмосферный газ","well",60,20)
r("solvent","Растворитель","chem",3,6,48,{air=1,resin=1})
r("poly","Термопласт","mix",4,4,24,{resin=2,solvent=1})
r("rubber","Уплотнитель","press",4,4,24,{poly=2,powder=1})
r("cable","Кабельная сборка","wire",2,3,32,{strand=4,poly=1})
r("wafer","Кремниевая пластина","oven",4,6,48,{sand=2,powder=1})
r("board","Печатная плата","lam",2,4,32,{wafer=1,coil=2,poly=1})
r("sensor","Датчик давления","mount",2,6,48,{glass=1,board=1,strand=2})
r("valve","Управляемый клапан","fab",1,5,32,{pipe=1,rubber=1,relay=1})
r("chip","Микросхема","mount",4,6,48,{wafer=2,coil=2,solvent=1})
r("control","Блок управления","mount",1,5,48,{chip=2,board=1,sensor=1,relay=1})
raw("feed","Газовая смесь","well",12,40,"utility")
u("fuel","Турбинное топливо","mix",6,16,{feed=12,brick=6})
u("gas","Газовая генерация","gt",1,4,{fuel=6},"grid")

chapter("Обратная тара","cargo",12,2,"thermal",3)
raw("titan","Титановая руда","mine",60,24)
r("dust","Титановый порошок","mill",2,4,32,{titan=2})
r("foil","Титановая фольга","roll",4,4,40,{dust=2,alloy=1})
r("fiber","Углеволокно","oven",4,6,64,{powder=2,poly=1})
r("mat","Армирующая ткань","lam",2,4,40,{fiber=2,rubber=1})
r("panel","Композитная панель","lam",2,6,64,{mat=1,foil=2})
r("cooler","Теплообменник","fab",1,6,64,{pipe=2,foil=1,valve=1})
r("servo","Сервомодуль","fab",1,6,64,{engine=1,control=1,bearing=2})
r("lid","Замок контейнера","cut",2,6,32,{rail=1,rubber=2,bearing=1})
r("cargo","Грузовая платформа","heavy",1,10,96,{frame=1,panel=2,lid=2,servo=1})
r("arm","Захват автокрана","heavy",1,10,96,{servo=2,frame=1,valve=1})
raw("water","Подпиточная вода","pump",6,64,"utility")
u("fluid","Оборотная жидкость","cool",6,96,{water=6})
u("thermal","Тепловая генерация","heat",1,4,{fuel=6,fluid=6},"grid")

chapter("Ноктис","dock",24,1,"uranium",3)
r("shell","Корпус кассеты","press",2,6,32,{alloy=1,plate=1})
r("lens","Фокусирующая линза","optic",2,6,48,{glass=2,solvent=1})
r("bus","Силовая шина","roll",4,4,48,{coil=2,foil=1})
r("shield","Защитная обшивка","lam",2,6,64,{panel=1,steel=1})
r("radar","Навигационный модуль","mount",1,6,64,{beacon=1,chip=2,lens=1})
r("drive","Грузовой привод","heavy",1,10,96,{engine=2,cooler=1,bus=2})
r("dock","Секция грузового дока","port",1,15,128,{cargo=1,arm=1,radar=1,shield=2,drive=1})
raw("uranite","Урановая руда Ноктиса","mine",24,24,"remote")
r("core","Игровая вставка","sort",6,60,32,{uranite=24},nil,"remote")
r("case","Урановая кассета","pack",2,60,48,{core=6,shell=2},nil,"remote")
r("shipment","Груз кассет","port",2,60,16,{case=2},nil,"remote")
u("spent","Отработанный модуль","atom",2,640,{shipment=2})

chapter("Восемь линий","orbital",30,8,"loop",3)
r("link","Оптический канал","optic",2,8,64,{lens=2,cable=2,chip=2})
r("processor","Бортовой вычислитель","mount",1,8,112,{link=1,control=1,bus=2})
r("array","Антенная секция","fab",1,10,96,{radar=1,frame=1,cable=2})
r("shell6","Корпус спутника","lam",1,10,128,{shield=4,frame=4,foil=8})
r("thruster","Маневровый модуль","heavy",1,12,128,{drive=1,pipe=4,servo=2})
r("payload","Полезная нагрузка","heavy",1,12,128,{array=1,processor=2,cooler=1})
r("orbital","Орбитальный узел","orbit",1,60,256,{shell6=1,thruster=1,payload=1})
u("spentpack","Возвратный пакет","sort",2,80,{spent=2})
u("plut","Плутониевая кассета","pack",1,160,{spentpack=2})
u("sealed","Запечатанный остаток","cycle",1,80,{plut=1})
return C
