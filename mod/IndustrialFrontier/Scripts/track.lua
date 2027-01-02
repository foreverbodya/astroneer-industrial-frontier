-- One distance coordinate (cm) for the frame, cargo, bill of materials and clock.
local T={edge=112,deck=106,minimum=140,maximum=2000}
local function add(a,b,t)
  return {X=a.X+t*b.X,Y=a.Y+t*b.Y,Z=a.Z+t*b.Z}
end
local function sub(a,b) return {X=a.X-b.X,Y=a.Y-b.Y,Z=a.Z-b.Z} end
local function dot(a,b) return a.X*b.X+a.Y*b.Y+a.Z*b.Z end
local function scale(a,s) return {X=a.X*s,Y=a.Y*s,Z=a.Z*s} end
local function cross(a,b)
  return {X=a.Y*b.Z-a.Z*b.Y,Y=a.Z*b.X-a.X*b.Z,Z=a.X*b.Y-a.Y*b.X}
end
local function size(a) return math.sqrt(dot(a,a)) end
local function unit(a) return scale(a,1/math.max(size(a),1e-10)) end
local function lerp(a,b,t) return add(a,sub(b,a),t) end
local function axes(pos,f,u)
  f=unit(f)
  local r=unit(cross(u,f))
  return {p=pos,f=f,r=r,u=cross(f,r)}
end
-- Each T2 bay has four local edges. Allow a short slide along an edge,
-- leaving space for the cheeks of the drive drum.
local function socket(p,to)
  if p.socket then return add(p.socket,p.up,p.deck or T.deck),p.outward end
  local x,y=dot(to,p.front),dot(to,p.right)
  local forward,lateral=p.front,p.right
  if math.abs(y)>math.abs(x) then x,y=y,x;forward,lateral=lateral,forward end
  local outward=scale(forward,x<0 and -1 or 1)
  local slide=math.max(-22,math.min(22,T.edge*y/math.max(1,math.abs(x))))
  local lip=add(add(p.pos,outward,T.edge),lateral,slide)
  return add(lip,p.up,T.deck),outward
end
local grade=math.sin(math.rad(35))
function T.build(s,t,range)
  if not s.center or not t.center or s.body~=t.body then return nil,"planet" end
  if s.pad==t.pad and s.pad then return nil,"platform" end
  local limit=math.min(range,T.maximum)
  local a,f=socket(s,sub(t.pos,s.pos))
  local b,back=socket(t,sub(s.pos,t.pos))
  local g=scale(back,-1)
  local chord=sub(b,a)
  local d=size(chord)
  if d<T.minimum then return nil,"gap" end
  if d>limit+1e-6 then return nil,"range" end
  local forward=unit(chord)
  local af,bf=dot(f,forward),dot(g,forward)
  if math.min(af,bf)<.34 then return nil,"facing" end
  local center=s.center
  local ra,rb=sub(a,center),sub(b,center)
  local ua,ub=unit(ra),unit(rb)
  if dot(ua,s.up)<.72 or dot(ub,t.up)<.72 or dot(ua,ub)<.94 then return nil,"tilt" end
  -- Hermite tangents leave and enter perpendicular to the selected edges.
  -- Radius is interpolated separately, so a level span follows the planet
  -- instead of cutting through the ground along its chord.
  -- Grade is independent of the heading on each pad.
  local function aligned(normal,heading)
    return dot(unit(add(forward,normal,-dot(forward,normal))),heading)>math.cos(math.rad(2))
  end
  local straight=aligned(s.up,f) and aligned(t.up,g)
  local handle=straight and d or 1.24*d
  local r0,r1=size(ra),size(rb)
  local v0,v1=handle*dot(f,ua),handle*dot(g,ub)
  local n=math.max(24,math.ceil(d/25))
  local path={len=0,origin=a,straight=straight}
  local prev,dir,step
  for i=0,n do
    local h=i/n
    local w=h*h*(3-2*h)
    local x,y=h*(1-h)^2,-h*h*(1-h)
    local radial=straight and lerp(ra,rb,h) or add(add(lerp(ra,rb,w),f,x*handle),g,y*handle)
    local normal=unit(radial)
    local radius=r0+w*(r1-r0)+x*v0+y*v1
    local pos=add(center,normal,radius)
    -- Blend the platform roll out over the first quarter, back in at the far end.
    local u=add(add(normal,sub(s.up,ua),math.max(0,1-4*h)),sub(t.up,ub),math.max(0,4*h-3))
    if prev then
      local delta=sub(pos,prev)
      local ds=size(delta)
      local tangent=unit(delta)
      if ds<.01 or dot(tangent,forward)<.22 then return nil,"fold" end
      if math.abs(dot(tangent,normal))>grade then return nil,"grade" end
      if dir and size(sub(tangent,dir))*110>(ds+step)*.5 then return nil,"bend" end
      path.len=path.len+ds
      dir,step=tangent,ds
    end
    path[i+1]={s=path.len,p=sub(pos,a),u=u}
    prev=pos
  end
  if path.len>limit+1e-6 then return nil,"range" end
  for i,k in ipairs(path) do
    local delta=sub(path[math.min(#path,i+1)].p,path[math.max(1,i-1)].p)
    k.f=unit(delta)
  end
  if not straight then path[1].f=f;path[#path].f=g end
  return path
end
function T.frame(path,s)
  local i,j=1,#path
  while i+1<j do
    local k=(i+j)//2
    if path[k].s<=s then i=k else j=k end
  end
  local a,b=path[i],path[j]
  local t=(s-a.s)/(b.s-a.s)
  return axes(lerp(a.p,b.p,t),lerp(a.f,b.f,t),lerp(a.u,b.u,t))
end
function T.offset(frame,y,z)
  return add(add(frame.p,frame.r,y),frame.u,z)
end
function T.world(path,s,y,z)
  return add(path.origin,T.offset(T.frame(path,s),y,z),1)
end
-- Relative transforms use an unrotated anchor on the first drum. Rotate each
-- detail in the local moving frame before converting its axes to a quaternion.
local function quat(f,r,u)
  local x,y,z,w
  local trace=f.X+r.Y+u.Z
  if trace>0 then
    local s=2*math.sqrt(1+trace)
    w,x,y,z=s/4,(r.Z-u.Y)/s,(u.X-f.Z)/s,(f.Y-r.X)/s
  elseif f.X>r.Y and f.X>u.Z then
    local s=2*math.sqrt(1+f.X-r.Y-u.Z)
    w,x,y,z=(r.Z-u.Y)/s,s/4,(r.X+f.Y)/s,(u.X+f.Z)/s
  elseif r.Y>u.Z then
    local s=2*math.sqrt(1+r.Y-f.X-u.Z)
    w,x,y,z=(u.X-f.Z)/s,(r.X+f.Y)/s,s/4,(u.Y+r.Z)/s
  else
    local s=2*math.sqrt(1+u.Z-f.X-r.Y)
    w,x,y,z=(f.Y-r.X)/s,(u.X+f.Z)/s,(u.Y+r.Z)/s,s/4
  end
  return {X=x,Y=y,Z=z,W=w}
end
local function turn(a,b,angle)
  local c,s=math.cos(math.rad(angle)),math.sin(math.rad(angle))
  return add(scale(a,c),b,s),add(scale(b,c),a,-s)
end
function T.mesh(path,p,slide)
  local x,y,z=p[1]+(slide or 0),p[2],p[3]-T.deck
  local frame=T.frame(path,x)
  local f,r,u=frame.f,frame.r,frame.u
  if p[8]~=0 then f,r=turn(f,r,p[8]) end
  if p[7]~=0 then f,u=turn(f,u,p[7]) end
  if p[9]~=0 then r,u=turn(r,u,-p[9]) end
  return {Translation=T.offset(frame,y,z),Rotation=quat(f,r,u),Scale3D={X=p[4],Y=p[5],Z=p[6]}}
end
function T.instances(path,group,slide)
  local out={}
  for _,p in ipairs(group) do
    local tube=group.round and p[7]==90
    local beam=not group.round and p[7]==0 and p[8]==0
    local span=p[tube and 6 or 4]*100
    if (tube or beam) and span>42 and not slide then
      local n=math.ceil(span/(path.straight and 90 or 32))
      local start=p[1]-span*.5
      local function endpoint(x)
        return T.offset(T.frame(path,x),p[2],p[3]-T.deck)
      end
      local a=endpoint(start)
      for i=1,n do
        local b=endpoint(start+span*i/n)
        local k=T.frame(path,start+span*(i-.5)/n)
        local fitted=axes(lerp(a,b,.5),sub(b,a),k.u)
        local width=(tube and 1 or p[5]*100)
        local length=(size(sub(b,a))+math.max(1,width*.065))/100
        local rotation=tube and quat(fitted.u,fitted.r,scale(fitted.f,-1)) or quat(fitted.f,fitted.r,fitted.u)
        local dims={X=tube and p[4] or length,Y=p[5],Z=tube and length or p[6]}
        out[#out+1]={Translation=fitted.p,Rotation=rotation,Scale3D=dims}
        a=b
      end
    else out[#out+1]=T.mesh(path,p,slide) end
  end
  return out
end
function T.cargo(path,s,z)
  local k=T.frame(path,s)
  local f=k.f
  return T.offset(k,0,z-T.deck),{
    Pitch=math.deg(math.atan(f.Z,math.sqrt(f.X*f.X+f.Y*f.Y))),
    Yaw=math.deg(math.atan(f.Y,f.X)),
    Roll=180+math.deg(math.atan(-k.r.Z,k.u.Z))}
end
function T.aligned(a,b)
  if a.socket or b.socket then
    if not (a.socket and b.socket) or size(sub(a.socket,b.socket))>=2 or dot(a.outward,b.outward)<.99997 then return false end
  end
  local x,y,z=a.pos.X-b.pos.X,a.pos.Y-b.pos.Y,a.pos.Z-b.pos.Z
  return a.body==b.body and a.pad==b.pad and x*x+y*y+z*z<4
     and dot(a.front,b.front)>.99997 and dot(a.up,b.up)>.99997
end
-- Trace the underside and cargo clearance. This detects terrain, not other machines.
function T.clear(path,test)
  local n=math.ceil(path.len/85)
  for i=0,n do
    local frame=T.frame(path,path.len*i/n)
    for _,y in ipairs({0,-67,67}) do
      local top=add(path.origin,T.offset(frame,y,105),1)
      local bottom=add(top,frame.u,-173)
      if test(top,bottom) then return false end
    end
  end
  return true
end
return T
