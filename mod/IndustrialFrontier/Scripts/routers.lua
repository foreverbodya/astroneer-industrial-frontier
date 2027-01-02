-- Shared four-port case. Dimensions are local centimetres, +Z is the roof.
local M={}
function M.build(level,part)
  local split,merge=level==1,level==2
  local trim=split and "blue" or merge and "amber" or "violet"
  local function slab(c,r,k,z,h)
    part(c,0,0,z,2*r,2*(r-k),h)
    for _,s in ipairs({-1,1}) do
      part(c,0,s*(r-k/2),z,2*(r-k),k,h)
      for _,t in ipairs({-1,1}) do
        part(c,s*(r-k),t*(r-k),z,2*k,2*k,h,0,true)
      end
    end
  end
  slab("dark",128,31,32,55)
  slab(trim,126,30,65,11)
  slab("tread",124,28,82,23)
  -- One black core backs all four mouths. Reuse its batch for the liners.
  part("void",0,0,137,140,140,90)
  slab("white",127,31,188,23)
  slab(trim,128,32,206,14)
  slab("white",124,28,228,30)
  for i=0,3 do
    local yaw=i*90
    local x,y=math.cos(math.rad(yaw)),math.sin(math.rad(yaw))
    local function face(c,u,v,z,w,d,h,key,round)
      part(c,x*u-y*v,y*u+x*v,z,w,d,h,yaw,round,key)
    end
    face("white",95,95,130,66,66,142,nil,true)
    face("void",94,0,97,62,134,8)
    -- Fade the rollers into the cavity with existing opaque material groups.
    face("dark",88,0,103,10,124,6)
    face("tread",102,0,103,10,124,6)
    face("metal",116,0,103,10,124,6)
    for _,s in ipairs({-1,1}) do
      face("void",94,s*67,139,52,10,91)
      face("dark",126,s*67,139,12,10,91)
      face("white",117,s*82,139,22,19,106)
    end
    face("void",94,0,179,50,124,7)
    face("dark",125,0,181,14,140,11)
    face("dark",125,0,94,14,140,9)
    face("dark",125,0,227,6,79,18)
    face("metal",130,0,227,6,64,10,"lamp"..(i+1))
    face("metal",130,0,49,6,54,8,"lamp"..(i+1))
    face("ready",130,95,140,5,10,48)
    if split then
      face("blue",95,95,207,69,69,29,nil,true)
      face("white",95,95,235,68,68,26,nil,true)
      face("tread",95,95,251,48,48,8,nil,true)
    elseif merge then
      face("amber",100,100,35,61,61,50)
      face("tread",100,100,228,62,62,69)
      face("white",100,100,262,52,52,12)
      face("yellow",133,100,231,6,14,43)
    end
  end
  if level==4 then
    slab("tread",97,22,253,22)
    slab("dark",86,15,265,6)
    for i=1,4 do
      local x,y=i<=2 and 41 or -41,(i==1 or i==4) and 41 or -41
      part("violet",x,y,273,66,66,12)
      part("lilac",x,y,281,55,55,6)
      part("dark",x,y,285,45,12,3)
      part("metal",x,y,288,36,7,4,0,false,"filter"..i)
    end
  else
    if split then
      part("blue",0,0,251,205,205,19,0,true)
      part("cyan",0,0,262,182,182,6,0,true)
    else
      slab("amber",92,15,249,12)
      slab("tread",84,11,259,10)
    end
    -- A fork has three tips. The collector has just one.
    local function line(x,y,l,a)part("white",x,y,268,l,10,5,a)end
    local function tip(x,y,a)
      for _,s in ipairs({-1,1}) do
        local angle=a+s*39
        line(x-10*math.cos(math.rad(angle)),y-10*math.sin(math.rad(angle)),25,angle)
      end
    end
    line(0,0,133,0)
    for _,s in ipairs({-1,1}) do
      line(13,s*29,68,s*63)
      if split then tip(28,s*60,s*63) end
    end
    if split then tip(67,0,0) else tip(-67,0,180) end
  end
end
function M.filterColor(node,i)
  local f=node and node.filters and node.filters[i]
  if not f then return "metal" end
  return next(f) and "ready" or "yellow"
end
return M
