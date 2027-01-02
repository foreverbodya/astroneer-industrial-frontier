-- Dimensions in centimetres, +X from source to receiver. Build once per span.
local B={}
B.palette={
  violet={.28,.013,.78}, lilac={.57,.14,1}, amber={1,.30,.008}, cyan={.002,.53,.85},
  void={0,0,0}, dark={.013,.026,.046}, tread={.064,.098,.139}, metal={.24,.34,.43},
  blue={.008,.155,.62}, white={.85,.94,1}, yellow={1,.56,.008},
  ready={.01,.92,.79}, stop={1,.085,.012}
}
function B.layout(length,tier,detail,crane,edged)
  local groups={}
  local function part(color,x,y,z,sx,sy,sz,pitch,yaw,roll,round,moving)
    local key=color..(round and "o" or "x")..(moving and "+" or "")
    local g=groups[key]
    if not g then g={color=color,round=round,moving=moving};groups[key]=g end
    g[#g+1]={x,y,z,sx/100,sy/100,sz/100,pitch or 0,yaw or 0,roll or 0}
  end
  local half=length/2
  local cut=edged and 0 or math.min(105,length*.19)
  local span=length-2*cut
  local plan={groups=groups,from=cut,to=length-cut,top=106,edged=edged}
  if crane then
    part("yellow",half,0,292,length,32,28)
    for _,x in ipairs({0,length}) do part("dark",x,0,145,24,24,290) end
    return plan
  end
  if edged and detail>0 then
    -- Side drive housing, centred along the arc and clear of the walking lane.
    part("dark",half,77,74,89,29,53)
    part("white",half,86,80,81,22,41)
    part("blue",half,98,80,65,5,28)
    part("ready",half,102,80,40,4,8)
    for _,x in ipairs({-34,34}) do part("yellow",half+x,99,81,6,6,30) end
  end
  if length<(edged and 180 or 285) or detail==0 then
    part("dark",half,0,87,span,122,34)
    for sign=-1,1,2 do part("white",half,sign*65,90,span,12,42) end
    return plan
  end
  -- Return run and recessed bed. The sliding plates disappear under both end covers.
  part("dark",half,0,79,span,130,43)
  local pitch=span/math.max(6,math.floor(span/26+.5))
  plan.pitch=pitch
  for i=0,math.floor(span/pitch+.5) do
    part("tread",cut+i*pitch,0,103,pitch-2.6,117,6,0,0,0,false,true)
  end
  local function hub(color,x,y,z,diameter,depth)
    part(color,x,y,z,diameter,diameter,depth,0,0,90,true)
  end
  for side=-1,1,2 do
    local x=half+side*span/2
    hub("dark",x,0,82,49,139)
    part("metal",x,0,104,53,119,6)
    part("yellow",x-side*21,0,108,5,117,2)
    -- Shoe at the platform edge, drum housing, concentric axle covers.
    part("blue",x,0,54,69,143,23)
    for s=-1,1,2 do
      hub("white",x,s*70,82,72,23)
      hub("blue",x,s*83,82,55,9)
      hub("dark",x,s*89,82,37,5)
      hub("yellow",x,s*93,82,22,6)
      if detail==2 then
        hub("metal",x,s*97,82,10,3)
        for a=0,3 do
          hub("metal",x+math.cos(a*math.pi/2)*22,s*88,82+math.sin(a*math.pi/2)*22,5,3)
        end
      end
    end
    part("blue",half,side*68,78,span-22,19,43)
    part("white",half,side*68,103,span-38,17,18)
    part("white",half,side*68,111,15,15,span-46,90,0,0,true)
    part("dark",half,side*78,80,span-68,3,17)
    local panels=math.max(1,math.floor(span/168+.5))
    local bay=(span-75)/panels
    for j=1,panels do
      local cx=half+(j-(panels+1)*.5)*bay
      part("white",cx,side*80,80,bay-7,5,13)
      if detail==2 then
        for n=1,3 do part("blue",cx-bay*.31+n*8,side*83,80,4,2,10,-22) end
      end
      if j<panels then
        part("metal",cx+bay/2,side*68,96,11,25,48)
        part("yellow",cx+bay/2,side*68,121,10,24,4)
        if detail==2 then hub("dark",cx+bay/2,side*82,95,10,5) end
      end
    end
    -- Status light and speed grade on the lip.
    for n=1,tier do part("yellow",cut+50+n*13,side*68,117,8,15,4) end
    part("ready",length-cut-65,side*68,117,48,14,4)
  end
  if detail==2 then
    -- Cross members and underslung braces on long spans.
    local count=math.max(1,math.ceil(span/225))
    local step=span/count
    for j=1,count do
      local x=cut+(j-.5)*step
      part("blue",x,0,53,21,151,12)
      for s=-1,1,2 do
        part("metal",x,s*56,44,26,17,12)
        for dir=-1,1,2 do
          part("blue",x+dir*step*.22,s*56,51,step*.46,9,10,dir*11)
        end
      end
    end
  end
  -- Raised chevrons face the receiver, mounted on the intake/outlet covers.
  for _,x in ipairs({cut,length-cut}) do
    for s=-1,1,2 do part("yellow",x,s*15,108,38,7,2,0,-s*54) end
  end
  return plan
end
-- A blocked item stays at the outlet. Following cargo queues at fixed spacing.
function B.position(plan,start,finish,now,index)
  local inset=plan.edged and 0 or 46
  local a,b=plan.from+inset,plan.to-inset
  if b<a then return end
  local limit=b-(index-1)*117
  if limit<a then return end
  local phase=math.max(0,math.min(1,(now-start)/math.max(.001,finish-start)))
  return math.min(limit,a+phase*(b-a)),limit
end
return B
