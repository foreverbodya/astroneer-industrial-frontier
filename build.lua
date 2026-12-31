-- Run from repository root with Lua 5.4. No dependencies.
local c,p=require("catalog"),require("planner")
local function keys(t)
  local a={}
  for k in pairs(t) do a[#a+1]=k end
  table.sort(a)
  return a
end
local function json(v)
  if type(v)=="number" then return string.format("%.12g",v) end
  if type(v)=="string" then
    assert(not v:find("[%z\1-\31<]"))
    return '"'..v:gsub('\\','\\\\'):gsub('"','\\"')..'"'
  end
  local s={}
  if #v>0 then
    for i,x in ipairs(v) do s[i]=json(x) end
    return "["..table.concat(s,",").."]"
  end
  for _,k in ipairs(keys(v)) do s[#s+1]=json(k)..":"..json(v[k]) end
  return "{"..table.concat(s,",").."}"
end
local plans={}
local function add(a,n,m,mk) plans[#plans+1]=p.plan(a,n,m,mk) end
for i=1,5 do for k=1,c.chapters[i].mk do add(i,nil,nil,k) end end
for n=1,12 do
  for _,m in ipairs({"thermal","uranium","loop"}) do
    for mk=1,3 do add(6,n,m,mk) end
  end
end
local function write(file,text)
  local f=assert(io.open(file,"wb"))
  assert(f:write(text))
  assert(f:close())
end
local f=assert(io.open("planner.template.html","rb"))
local template=f:read("a"):gsub("\r\n","\n")
f:close()
local layout=require("mod.IndustrialFrontier.Scripts.production").new(c,require("energy"))
for _,r in ipairs(c.rows) do r.code=layout.recipes[r.id] end
local data=json({chapters=c.chapters,machines=c.machines,rows=c.rows,plans=plans})
local html,count=template:gsub("@@DATA@@",function() return data end)
assert(count==1)
write("planner.html",html)
local lines={}
local function line(s) lines[#lines+1]=s end
line("# Производственный справочник")
line("")
line("Собирается из [каталога](mod/IndustrialFrontier/Scripts/catalog.lua) командой `lua build.lua`. [Как читать расчёт](BALANCE.md).")
line("")
line("Поставьте на среднее хранилище рабочий светильник и прожектор. Цифры кода слева направо задают число малых батарей, солнечных панелей, ветряков и генераторов. Для запуска нужен терминал 6000. [Инструкция](INDUSTRY.md). На строку указан один цикл. Строки генерации показывают работу одной площадки за минуту. Число в U/s у генератора означает собственный расход этой машины. Полная выработка указана в [балансе станций](ENERGY.md).")
for i,ch in ipairs(c.chapters) do
  line(""); line("## "..i..". "..ch.name); line("")
  local target=(i==2 or i==6) and (ch.rate.." ед./мин × "..ch.minutes.." мин подряд") or (ch.rate*ch.minutes.." ед. всего")
  line("Заказ «"..c.by[ch.goal].name.."» — "..target..".")
  line(""); line("| Код | Выход | Вход | Механизм | Секунд | U/s |")
  line("|---|---|---|---|---:|---:|")
  for _,r in ipairs(c.rows) do
    if r.age==i then
      local items={}
      for _,k in ipairs(keys(r.inputs)) do items[#items+1]=r.inputs[k].." × "..c.by[k].name end
      local inputs=#items>0 and table.concat(items,", ") or (r.kind=="raw" and "Месторождение или сбор" or "Свет и ветер")
      line(("| %s | %s | %s | %s | %d | %d |"):format(r.code,(r.kind=="grid" and "" or r.out.." × ")..r.name,inputs,c.machines[r.m],r.sec,r.w))
    end
  end
end
write("RECIPES.md",table.concat(lines,"\n").."\n")
print("Generated planner.html and RECIPES.md for "..#plans.." plans")
