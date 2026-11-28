-- Mock runtime checks, not an in-game integration test.
local combat, secure, clock = false, false, 1
local mouseX, mouseY = 600, 400
local foci, units, marks = {}, {}, {}
local frames, named, logs = {}, {}, {}
local SECRET = {}
local restrictedGUID, restrictedEquality, absentGUID = false, false, false
local n = 0
local ctrl, pendingWorldMarker = false, nil
local shift, alt, refusePlacement = false, false, false
local worldActions = {}
local forceStartupFailure = os.getenv('EMF_FORCE_INIT_FAILURE') == '1'
local noWorldAPI = os.getenv('EMF_NO_WORLD_API') == '1'
local startInCombat = os.getenv('EMF_START_IN_COMBAT') == '1'
local invalidSettings = os.getenv('EMF_INVALID_SETTINGS') == '1'
local worldDisabled = os.getenv('EMF_WORLD_DISABLED') == '1'
local nativeActions = os.getenv('EMF_NATIVE_ACTIONS') == '1'
local nativeOnClick
function IsControlKeyDown() return ctrl end
function SpellIsTargeting() return pendingWorldMarker~=nil end
if not noWorldAPI then
 function PlaceRaidMarker(index)
  assert(secure,'world placement must use native secure action')
  if not refusePlacement then pendingWorldMarker=index end
  worldActions[#worldActions+1]={action='place',marker=index}
 end
 function ClearRaidMarker(index)
  assert(secure,'world clearing must use native secure action')
  worldActions[#worldActions+1]={action='clear',marker=index}
 end
end
function issecretvalue(v) return v == SECRET end
function InCombatLockdown() return combat end
function GetTime() return clock end
function GetCursorPosition() return mouseX, mouseY end
function GetMouseFoci() return foci end
function UnitExists(u) return units[u] ~= nil end
function UnitGUID(u)
 if absentGUID then return nil end
 if restrictedGUID and units[u] then return SECRET end
 return units[u]
end
function UnitIsUnit(a,b)
 if restrictedEquality then return SECRET end
 return units[a] ~= nil and units[a] == units[b]
end
function GetBuildInfo() return '1.60.1', '69913', 'today', 16001 end
if worldDisabled then function IsRaidMarkerSystemEnabled() return false end end
function SecureCmdOptionParse() return combat and 'yes' or 'no' end
DEFAULT_CHAT_FRAME = {AddMessage=function(_,m) logs[#logs+1]=m end}
SlashCmdList = {}
local F = {}
function F:check() assert(not combat or secure, 'protected mutation in combat: ' .. (self.name or 'unnamed')) end
function F:SetSize(w,h) self:check(); self.w=w;self.h=h end
function F:SetPoint(...) self:check();self.point={...} end
function F:ClearAllPoints() self:check();self.point=nil end
function F:SetFrameStrata(s) self:check();self.strata=s end
function F:SetClampedToScreen(v) self:check();self.clamped=v end
function F:SetFrameLevel(l) self:check();self.level=l end
function F:GetFrameLevel() return self.level or 0 end
function F:EnableMouse() self:check() end
function F:SetMouseClickEnabled(v) self:check();self.mouseClicks=v end
function F:SetMouseMotionEnabled(v) self:check();self.mouseMotion=v end
function F:RegisterForClicks() self:check() end
function F:SetPropagateMouseClicks(v) self:check();self.propagateClicks=v end
function F:SetPropagateMouseMotion(v) self:check();self.propagateMotion=v end
function F:CanPropagateMouseClicks() return self.propagateClicks and not self:IsProtected() end
function F:CanPropagateMouseMotion() return self.propagateMotion end
function F:SetPassThroughButtons(...) self:check();self.passThrough={...} end
function F:SetScale(s) self:check();self.scale=s end
function F:GetEffectiveScale() return (self.scale or 1)*(self.parent and self.parent:GetEffectiveScale() or 1) end
function F:GetWidth() return self.w or 0 end
function F:GetHeight() return self.h or 0 end
function F:GetParent() return self.parent end
function F:IsProtected() return self.template~=nil end
function F:IsForbidden() return false end
function F:HasScript(script) return self.kind=='Button' or script~='OnDoubleClick' end
function F:SetAttribute(k,v) self:check();self.attrs[k]=v end
function F:GetAttribute(prefix,name,suffix)
 if name==nil then return self.attrs[prefix] end
 for _,key in ipairs({prefix..name..suffix,'*'..name..suffix,prefix..name..'*','*'..name..'*',name}) do
  if self.attrs[key]~=nil then return self.attrs[key] end
 end
end
function F:SetFrameRef(k,v) self:check();self.refs[k]=v end
function F:GetFrameRef(k) return self.refs[k] end
function F:Show() self:check();local was=self.shown;self.shown=true;if not was and self.scripts.OnShow then self.scripts.OnShow(self) end end
function F:Hide() self:check();local was=self.shown;self.shown=false;if was and self.scripts.OnHide then self.scripts.OnHide(self) end end
function F:SetShown(v) if v then self:Show() else self:Hide() end end
function F:IsShown() return self.shown and (not self.parent or self.parent:IsShown()) end
function F:SetScript(k,v) self.scripts[k]=v end
function F:RegisterEvent(k) self.events[k]=true end
function F:UnregisterEvent(k) self.events[k]=nil end
function F:UnregisterAllEvents() self.events={} end
function F:SetAllPoints() self:check() end
function F:SetHighlightTexture() end
function F:WrapScript(b,k,pre,post)
 assert(type(pre)=='string', 'Invalid pre-handler body')
 assert(post==nil or type(post)=='string', 'Invalid post-handler body')
 if forceStartupFailure then error('Injected initialization failure') end
 b.wrappers=b.wrappers or {}
 b.wrappers[k]={owner=self,pre=pre,post=post}
 if k=='OnClick' then b.wrapper=b.wrappers[k] end
end
local function region()
 local methods={}
 function methods:SetSize(w,h) self.w=w;self.h=h end
 function methods:SetTexture(t) self.texture=t end
 function methods:SetDrawLayer(layer) self.layer=layer end
 function methods:AddMaskTexture(mask) self.mask=mask end
 return setmetatable({}, {__index=function(_,k) return methods[k] or function() end end})
end
function F:CreateTexture() return region() end
function F:CreateMaskTexture() return region() end
function F:CreateFontString() return region() end
function SetPortraitTexture(texture,unit) texture.portraitUnit=unit end
function CreateFrame(kind,name,parent,template)
 local f=setmetatable({kind=kind,name=name,parent=parent,template=template,attrs={},refs={},scripts={},events={},shown=true}, {__index=F})
 frames[#frames+1]=f;if name then named[name]=f;_G[name]=f end;return f
end
UIParent=CreateFrame('Frame','UIParent');UIParent:SetSize(1200,800)
WorldFrame=CreateFrame('Frame','WorldFrame',UIParent)
TargetFrame=CreateFrame('Button','TargetFrame',UIParent,'SecureUnitButtonTemplate')
local targetNativeCalls=0
TargetFrame:SetScript('OnDoubleClick',function() targetNativeCalls=targetNativeCalls+1 end)
GameTooltip=region()
C_NamePlate={GetNamePlates=function() return {} end}
function RegisterStateDriver(f,key,text) f.driver={key=key,text=text} end
if nativeActions then
 -- Run the actual pinned Blizzard action dispatcher. Frame attributes, C APIs,
 -- restricted snippets and the hardware/security context remain simulated.
 local marked={}
 local env=setmetatable({
  CopyTable=function(t)local c={};for k,v in pairs(t) do c[k]=v end;return c end,
  GetFrameMetatable=function()return {__index=F} end,
  IsShiftKeyDown=function()return shift end, IsAltKeyDown=function()return alt end,
  UnitCanAttack=function()return false end,UnitCanAssist=function()return false end,
  UnitHasVehicleUI=function()return false end,CursorHasItem=function()return false end,
  SpellCanTargetItem=function()return false end,SpellCanTargetItemID=function()return false end,
  GetCVarBool=function(k)return k=='ActionButtonUseKeyDown' end,
  TargetUnit=function(u)assert(secure);units.target=units[u] end,
  GetRaidTargetIndex=function(u)return marked[units[u]] end,
  SetRaidTarget=function(u,index)
   assert(secure,'raid marking must run as native action')
   assert(units[u],'missing action unit')
   marked[units[u]]=index~=0 and index or nil
   marks[#marks+1]={guid=units[u],marker=index}
  end,
  gsub=string.gsub,
 },{__index=_G})
 assert(loadfile(os.getenv('EMF_FRAME_XML') or 'audit-source/SecureTemplates.lua','t',env))()
 nativeOnClick=env.SecureActionButton_OnClick
end
local function snippet(code, self, owner, extra)
 if not code then return end
 local env=setmetatable({self=self,control=owner,down=false,button='LeftButton'},{__index=_G})
 if extra then for k,v in pairs(extra) do env[k]=v end end
 local fn=assert(load(code,'secure snippet','t',env));local before=secure;secure=true
 local ok,a,b=pcall(fn);secure=before;assert(ok,a);return a,b
end
local function click(b,button,fromKeyBinding)
 button=button or 'LeftButton'
 local allow,message
 if b.wrapper then
  allow,message=snippet(b.wrapper.pre,b,b.wrapper.owner,{button=button})
  if allow==false then return end
 end
 if b.scripts.PreClick then b.scripts.PreClick(b,button,false) end
 if b.attrs._onclick then snippet(b.attrs._onclick,b,b) end
 -- Model modifier-specific lookup instead of reading type1 directly.
 local prefix=(alt and 'alt-' or '')..(ctrl and 'ctrl-' or '')..(shift and 'shift-' or '')
 local suffix=button=='LeftButton' and '1' or '2'
 local actionType=b.attrs[prefix..'type'..suffix] or b.attrs['*type'..suffix]
  or b.attrs[prefix..'type*'] or b.attrs['*type*'] or b.attrs.type
 if nativeOnClick and b.template=='SecureActionButtonTemplate' then
  local before=secure;secure=true
  local ok,err=pcall(nativeOnClick,b,button,false,fromKeyBinding or false,true)
  secure=before;assert(ok,err)
 elseif button=='LeftButton' and actionType=='target' then
  -- Simulate the native SecureActionButton target action, before its post-handler.
  -- Key bindings respect useOnKeyDown. Test with the global key-down setting
  -- enabled; explicit release activation must still select the new target.
  local useOnKeyDown=false
  if fromKeyBinding then
   useOnKeyDown=b.attrs.useOnKeyDown
   if useOnKeyDown==nil then useOnKeyDown=true end
  end
  if not useOnKeyDown and units[b.attrs.unit] then units.target=units[b.attrs.unit] end
 end
 if not nativeOnClick and button=='LeftButton' and actionType=='raidtarget' then
  assert(units[b.attrs.unit], 'missing action unit')
  marks[#marks+1]={guid=units[b.attrs.unit], marker=b.attrs.action=='clear' and 0 or b.attrs.marker}
 end
 if not nativeOnClick and button=='LeftButton' and actionType=='worldmarker' then
  local before=secure;secure=true
  if b.attrs.action=='clear' then ClearRaidMarker(b.attrs.marker) else PlaceRaidMarker(b.attrs.marker) end
  secure=before
 end
 if b.wrapper and message~=nil then snippet(b.wrapper.post,b,b.wrapper.owner,{button=button,message=message}) end
 if b.scripts.PostClick then b.scripts.PostClick(b,button,false) end
end
local function event(ev,arg)
 for _,f in ipairs(frames) do if f.events[ev] and f.scripts.OnEvent then f.scripts.OnEvent(f,ev,arg) end end
end
local function doubleClick(frame,button)
 button=button or 'LeftButton'
 local w=frame.wrappers and frame.wrappers.OnDoubleClick
 local allow,message
 if w then
  allow,message=snippet(w.pre,frame,w.owner,{button=button})
  if allow==false then return end
 end
 if frame.scripts.OnDoubleClick then frame.scripts.OnDoubleClick(frame,button) end
 if w and message~=nil then snippet(w.post,frame,w.owner,{button=button,message=message}) end
end
local function check(v,label) assert(v,label);n=n+1;print('PASS: '..label) end
local function mouse(dt,unit,focus)
 clock=clock+dt;units.mouseover=unit;foci=focus or {WorldFrame};event('GLOBAL_MOUSE_UP','LeftButton')
end
if invalidSettings then
 EasyMarksForeverDB={enabled='invalid',interval=0/0,scale=math.huge,timeout=-100}
end
if startInCombat then combat=true end
assert(loadfile((os.getenv('EMF_ADDON_ROOT') or 'EasyMarksForever')..'/EasyMarksForever.lua'))('EasyMarksForever')
event('ADDON_LOADED','EasyMarksForever')
if startInCombat then
 check(EasyMarksForeverCursorWheel==nil and EasyMarksForeverToggle==nil,'combat startup defers all protected setup')
 SlashCmdList.EASYMARKSFOREVER('status')
 check(logs[#logs]:find('Waiting for combat',1,true),'deferred startup explains readiness')
 combat=false;event('PLAYER_REGEN_ENABLED')
 check(EasyMarksForeverCursorWheel and EasyMarksForeverToggle,'deferred startup completes after combat')
 local frameCount=#frames
 event('PLAYER_REGEN_ENABLED')
 check(#frames==frameCount,'subsequent combat exits do not initialize twice')
end
if invalidSettings then
 check(EasyMarksForeverDB.enabled==true,'invalid saved enabled setting restores default')
 check(EasyMarksForeverDB.interval==.35 and EasyMarksForeverDB.scale==1,'non-finite saved numeric settings restore defaults')
 check(EasyMarksForeverDB.timeout==2,'finite out-of-range saved timeout is clamped')
end
if forceStartupFailure then
 check(not EasyMarksForeverCursorWheel:IsShown(),'failed startup leaves cursor wheel hidden')
 check(EasyMarksForeverCombatWheel==nil,'failed startup stops further setup')
 local registered=false
 for _,f in ipairs(frames) do if f.events.GLOBAL_MOUSE_UP then registered=true end end
 check(not registered,'failed startup does not leave click listener active')
 SlashCmdList.EASYMARKSFOREVER('status')
 check(logs[#logs]:find('Injected initialization failure',1,true)~=nil,'status reports startup failure')
 SlashCmdList.EASYMARKSFOREVER('hide')
 check(not EasyMarksForeverCursorWheel:IsShown(),'hide command works after partial initialization')
 local partialCount=#frames
 SlashCmdList.EASYMARKSFOREVER('inputcheck')
 check(#frames==partialCount+6,'hidden input check remains available after partial initialization failure')
 check(logs[#logs]:find('Check complete',1,true),'partial initialization does not prevent diagnostic completion')
 print('\n'..n..' initialization recovery checks passed.')
 return
end
local cw=EasyMarksForeverCursorWheel
local tw=EasyMarksForeverCombatWheel
local toggle=EasyMarksForeverToggle
local opener=EasyMarksForeverMouseover
local ww=EasyMarksForeverWorldWheel
local worldToggle=EasyMarksForeverWorldToggle
local skull=EasyMarksForeverCursorWheelMarker8
check(cw and tw and #cw.buttons==9 and #tw.buttons==9,'wheel initialization and nine buttons')
check(not cw:IsShown() and not tw:IsShown(),'wheels initially hidden')
local listener=false
for _,f in ipairs(frames) do if f.events.GLOBAL_MOUSE_UP then listener=true end end
check(listener,'startup completes and registers double-click listener')
check(skull.attrs.type1=='raidtarget' and skull.attrs.action=='set','native secure marker configuration')
check(TargetFrame.wrappers.OnDoubleClick~=nil,'default target-frame combat hook installed')
local beforeProbeFrames=#frames
local beforeProbeLogs=#logs
SlashCmdList.EASYMARKSFOREVER('inputcheck')
check(#frames==beforeProbeFrames+6,'input check creates six native-type probes')
check(#logs==beforeProbeLogs+8,'input check reports header, six cases and completion')
local hidden=true
for index=beforeProbeFrames+1,#frames do
 local f=frames[index]
 hidden=hidden and not f:IsShown() and f.w==1 and f.h==1 and not f.driver and next(f.events)==nil
end
check(hidden,'diagnostic probes remain hidden and never register input or state drivers')
local probeCount=#frames
SlashCmdList.EASYMARKSFOREVER('inputcheck')
check(#frames==probeCount,'repeated input check reuses hidden frames')
combat=true
SlashCmdList.EASYMARKSFOREVER('inputcheck')
check(#frames==probeCount and logs[#logs]:find('outside combat',1,true),'input check does not create or mutate protected frames in combat')
combat=false
check(opener and opener.template=='SecureActionButtonTemplate' and opener.w==0 and opener.h==0,'mouseover binding uses native action button without a screen hit area')
check(EasyMarksForeverWorldListener==nil,'failed world listener is no longer created')
check(ww and #ww.buttons==9 and not ww:IsShown(),'separate world wheel initializes with eight icons and clear center')
if noWorldAPI or worldDisabled then
 click(worldToggle)
 check(not ww:IsShown(),'missing world APIs disable secure world toggle')
 ctrl=true;mouse(1,nil);mouse(.1,nil);ctrl=false
 check(not ww:IsShown(),'missing world APIs do not open gesture wheel')
 check(logs[#logs]:find('unavailable',1,true),'unsupported world feature reports its availability')
 units.target='mob-A';combat=true;click(toggle);click(EasyMarksForeverCombatWheelMarker8)
 check(marks[#marks].guid=='mob-A' and not tw:IsShown(),'missing world APIs preserve combat unit marking')
 print('\n'..n..' missing-API checks passed.');return
end
doubleClick(TargetFrame)
check(not tw:IsShown() and targetNativeCalls==1,'out-of-combat native double click retains original behavior')
units.target='mob-A'
mouse(.1,'mob-A');check(not cw:IsShown(),'single click does not open')
mouse(.2,'mob-A');check(cw:IsShown(),'model double click opens cursor wheel')
units.mouseover=nil
click(skull);check(marks[#marks].guid=='mob-A' and marks[#marks].marker==8,'moving off mouseover retains clicked mob')
check(not cw:IsShown(),'selection closes cursor wheel securely')
mouse(.1,'mob-A');mouse(.2,'mob-B');check(not cw:IsShown(),'two different mobs do not count as double click')
mouse(1,'mob-A');mouse(.6,'mob-A');check(not cw:IsShown(),'slow clicks do not open')
mouse(1,'mob-A');mouse(.1,'mob-A');units.target='mob-B'
local count=#marks;click(skull)
check(#marks==count and not cw:IsShown(),'changed target rejected before marking')
units.target='mob-A'
local uf=CreateFrame('Button','TestTargetFrame',UIParent);uf:SetAttribute('unit','target')
mouse(1,nil,{uf});mouse(.2,nil,{uf});check(cw:IsShown(),'unit-frame double click opens')
click(EasyMarksForeverCursorWheelMarker0);check(marks[#marks].marker==0,'center removes marker')
units.nameplate1='mob-C'
local plate=CreateFrame('Frame',nil,WorldFrame);plate.namePlateUnitToken='nameplate1'
local child=CreateFrame('Frame',nil,plate)
mouse(1,'mob-C',{child});mouse(.2,'mob-C',{child});check(cw:IsShown(),'nameplate child resolves unit through parent')
count=#marks;units.nameplate1='mob-D';click(skull)
check(#marks==count,'recycled nameplate is not marked')
local panel=CreateFrame('Frame',nil,UIParent)
mouse(1,'mob-A',{panel});mouse(.2,'mob-A',{panel});check(not cw:IsShown(),'unrelated UI cannot use stale mouseover')
units.target='mob-A';mouse(1,'mob-A');mouse(.1,'mob-A')
clock=clock+6;foci={WorldFrame};cw.scripts.OnUpdate(cw)
check(not cw:IsShown(),'idle wheel times out')
mouse(1,'mob-A');mouse(.1,'mob-A');combat=true
snippet(cw.attrs['_onstate-combat'],cw,cw,{newstate='1'})
check(not cw:IsShown(),'combat entry hides cursor wheel through secure state driver')
mouse(1,'mob-A');mouse(.1,'mob-A');check(not cw:IsShown(),'ordinary combat double click does not mutate protected frames')
units.target='mob-A';units.mouseover='mob-C'
click(opener,'LeftButton',true)
check(units.target=='mob-C' and tw:IsShown() and tw.point[2]=='$cursor','mouseover input targets a different mob then opens combat wheel at cursor')
units.mouseover=nil
click(EasyMarksForeverCombatWheelMarker8)
check(marks[#marks].guid=='mob-C' and not tw:IsShown(),'moving off model before marker selection retains newly selected target')
units.mouseover=nil;units.target='mob-A'
click(opener,'LeftButton',true)
check(not tw:IsShown() and units.target=='mob-A','empty-world binding does not open stale current target')
units.target=nil;units.mouseover='mob-D'
click(opener,'LeftButton',true)
check(tw:IsShown() and units.target=='mob-D','mouseover opening works without a previous target')
click(EasyMarksForeverCombatWheelMarker7)
check(marks[#marks].guid=='mob-D','first target acquired by mouseover action can be marked in combat')
units.mouseover='mob-E'
click(opener,'RightButton')
check(not tw:IsShown() and units.target=='mob-D','non-left opener input does not target or open')
units.mouseover='mob-C';foci={child,WorldFrame}
click(opener,'LeftButton',true)
check(tw:IsShown() and units.target=='mob-C','existing nameplate mouseover takes same secure input route')
click(EasyMarksForeverCombatWheelMarker2)
check(marks[#marks].guid=='mob-C' and not tw:IsShown(),'nameplate binding marks acquired target and closes')
units.target='mob-A'
doubleClick(TargetFrame)
check(tw:IsShown() and tw.point[2]=='$cursor','target-frame double click opens wheel at cursor during combat')
check(targetNativeCalls==2,'combat double click preserves native handler')
click(EasyMarksForeverCombatWheelMarker8)
check(not tw:IsShown() and marks[#marks].marker==8,'combat double-click wheel marks and closes securely')
doubleClick(TargetFrame,'RightButton')
check(not tw:IsShown() and targetNativeCalls==3,'right double click does not open wheel or suppress native handler')
click(toggle);check(tw:IsShown(),'keybinding secure toggle opens wheel in combat')
check(tw.point[2]=='$cursor','combat keybinding wheel now opens at cursor')
check(tw.portrait.portraitUnit=='target','fixed wheel displays target portrait')
local visual=EasyMarksForeverCombatWheelMarker2
local bw,bh=visual.w,visual.h
visual.scripts.OnEnter(visual)
for i=1,20 do tw.scripts.OnUpdate(tw,1/60) end
check(visual.icon.w>47.8 and visual.w==bw and visual.h==bh,'hover enlarges only artwork during combat')
visual.scripts.OnLeave(visual)
for i=1,20 do tw.scripts.OnUpdate(tw,1/60) end
check(visual.icon.w==24,'hover artwork smoothly returns to normal size')
units.target='mob-B';click(EasyMarksForeverCombatWheelMarker7)
check(marks[#marks].guid=='mob-B' and marks[#marks].marker==7,'combat wheel marks current target')
check(not tw:IsShown(),'combat marker selection closes securely')
click(toggle);click(toggle);check(not tw:IsShown(),'combat keybinding cancels wheel')
click(toggle);click(EasyMarksForeverCombatWheelMarker2,'RightButton')
check(not tw:IsShown(),'right-click closes transparent wheel securely in combat')
SlashCmdList.EASYMARKSFOREVER('scale 1.3');check(EasyMarksForeverDB.scale==1,'settings do not mutate in combat')
combat=false;event('PLAYER_REGEN_ENABLED')
restrictedGUID=true;restrictedEquality=true
units.target='dungeon-A';mouseX=600;mouseY=400
mouse(1,'dungeon-A')
check(not cw:IsShown() and not tw:IsShown(),'one restricted model click does not open')
local messagesBefore=#logs
mouse(.1,'dungeon-A')
check(tw:IsShown() and not cw:IsShown() and tw.portrait.portraitUnit=='target','restricted model double click opens selected-target wheel')
check(tw.point[2]==UIParent and #logs==messagesBefore,'restricted fallback opens at cursor without identity warning')
units.mouseover=nil;click(EasyMarksForeverCombatWheelMarker8)
check(marks[#marks].guid=='dungeon-A' and marks[#marks].marker==8 and not tw:IsShown(),'restricted identity marks selected target after leaving mouseover')
units.nameplate1='dungeon-A'
mouse(1,'dungeon-A',{child});mouse(.1,'dungeon-A',{child})
check(tw:IsShown(),'restricted nameplate child opens selected-target wheel')
click(EasyMarksForeverCombatWheelMarker0)
check(marks[#marks].marker==0 and not tw:IsShown(),'restricted wheel center clears unit marker')
mouse(1,nil,{uf});mouse(.1,nil,{uf})
check(tw:IsShown(),'restricted target unit frame double click opens')
click(EasyMarksForeverCombatWheelMarker2,'RightButton')
check(not tw:IsShown(),'restricted wheel right click cancels')
mouse(1,'dungeon-A');mouse(.6,'dungeon-A')
check(not tw:IsShown(),'restricted slow clicks do not open')
mouse(1,'dungeon-A');mouseX=650;mouse(.1,'dungeon-A')
check(not tw:IsShown(),'restricted drag does not open')
mouseX=600
mouse(1,'dungeon-A');units.target='dungeon-B';event('PLAYER_TARGET_CHANGED');mouse(.1,'dungeon-B')
check(not tw:IsShown(),'target change between restricted clicks resets the pair')
mouse(.1,'dungeon-B');check(tw:IsShown(),'fresh restricted pair opens after target change')
units.target='dungeon-C';event('PLAYER_TARGET_CHANGED')
check(tw.portrait.portraitUnit=='target','restricted wheel tracks displayed target when selection changes')
click(EasyMarksForeverCombatWheelMarker7)
check(marks[#marks].guid=='dungeon-C','restricted fallback marks current target at selection')
units.target=nil;event('PLAYER_TARGET_CHANGED');mouse(1,'dungeon-A');mouse(.1,'dungeon-A')
check(not tw:IsShown(),'restricted model input with no selected target does not open')
units.target='dungeon-A'
mouse(1,'dungeon-A',{panel});mouse(.1,'dungeon-A',{panel})
check(not tw:IsShown(),'restricted unrelated UI cannot open on stale mouseover')
local otherUnitFrame=CreateFrame('Button','RestrictedOtherUnitFrame',UIParent)
otherUnitFrame:SetAttribute('unit','focus');units.focus='dungeon-other'
mouse(1,'dungeon-other',{otherUnitFrame});mouse(.1,'dungeon-other',{otherUnitFrame})
check(not tw:IsShown(),'restricted non-target unit frame does not mark unrelated selected target')
units.focus=nil
mouse(1,'dungeon-A');mouse(.1,'dungeon-A')
clock=clock+6;foci={WorldFrame};tw.scripts.OnUpdate(tw,0)
check(not tw:IsShown(),'restricted fallback idle timeout closes outside combat')
mouse(1,'dungeon-A');mouse(.1,'dungeon-A');units.target=nil;event('PLAYER_TARGET_CHANGED')
tw.scripts.OnUpdate(tw,0)
check(not tw:IsShown(),'restricted wheel closes if target disappears outside combat')
units.target='dungeon-A';mouse(1,'dungeon-A');mouse(.1,'dungeon-A')
combat=true;clock=clock+6;tw.scripts.OnUpdate(tw,0)
check(tw:IsShown(),'fallback timeout makes no protected changes on combat entry')
click(EasyMarksForeverCombatWheelMarker1)
check(marks[#marks].guid=='dungeon-A' and not tw:IsShown(),'fallback wheel still marks securely after combat starts')
combat=false
mouse(1,'dungeon-A');combat=true;mouse(.1,'dungeon-A');combat=false;mouse(.1,'dungeon-A')
check(not tw:IsShown(),'combat boundary resets restricted click pair')
mouse(1,'dungeon-A');ctrl=true;mouse(.1,'dungeon-A');ctrl=false;mouse(.1,'dungeon-A')
check(not tw:IsShown(),'Ctrl and ordinary restricted input do not mix click modes')
restrictedGUID=false;restrictedEquality=false
mouse(1,'dungeon-A');restrictedGUID=true;mouse(.1,'dungeon-A')
check(not tw:IsShown() and not cw:IsShown(),'readable first click and restricted second click do not mix identities')
restrictedGUID=false;mouse(.1,'dungeon-A')
check(not tw:IsShown() and not cw:IsShown(),'restricted first click and readable second click do not mix identities')
mouse(1,'dungeon-A');mouse(.1,'dungeon-A')
check(cw:IsShown(),'normal GUID-validated behavior resumes when identity becomes readable')
SlashCmdList.EASYMARKSFOREVER('hide')
absentGUID=true;mouse(1,'dungeon-A');mouse(.1,'dungeon-A')
check(tw:IsShown(),'missing GUID also uses selected-target fallback')
click(EasyMarksForeverCombatWheelMarker8);absentGUID=false
click(toggle);check(tw:IsShown(),'secure target wheel available with restricted identities')
click(toggle)
SlashCmdList.EASYMARKSFOREVER('scale 1.4');check(cw.scale==1.4 and tw.scale==1.4,'scale applies to both wheels')
SlashCmdList.EASYMARKSFOREVER('speed nope');check(EasyMarksForeverDB.interval==.35,'invalid setting rejected')
SlashCmdList.EASYMARKSFOREVER('off');click(toggle)
check(not tw:IsShown(),'disabled addon blocks secure toggle')
combat=true;doubleClick(TargetFrame);combat=false
check(not tw:IsShown(),'disabled addon blocks combat target double click')
units.mouseover='mob-F';units.target='mob-A';combat=true
click(opener,'LeftButton',true)
check(not tw:IsShown() and units.target=='mob-A','disabled addon prevents both mouseover targeting and opening')
combat=false
SlashCmdList.EASYMARKSFOREVER('reset');check(EasyMarksForeverDB.enabled and cw.scale==1,'reset restores defaults')
SlashCmdList.EASYMARKSFOREVER('world on')
check(EasyMarksForeverWorldListener==nil and logs[#logs]:find('Use /emf world',1,true),'legacy world settings cannot enable an overlay')
units.target='mob-A';units.mouseover='mob-G'
click(opener,'LeftButton',true)
check(tw:IsShown() and units.target=='mob-G','same mouseover binding also works outside combat')
click(toggle)
units.target='mob-A';mouseX=2;mouseY=2
mouse(1,'mob-A');mouse(.1,'mob-A');check(cw:IsShown(),'wheel opens near screen edge')
check(cw.point[4]>=cw:GetWidth()/2 and cw.point[5]>=cw:GetHeight()/2,'cursor position clamps wheel inside screen')
SlashCmdList.EASYMARKSFOREVER('hide')
check(not cw:IsShown() and not tw:IsShown(),'hide command closes both wheels')
units.target=nil;units.mouseover=nil;mouseX=600;mouseY=400
ctrl=true
mouse(1,nil);check(not ww:IsShown(),'one Ctrl click on empty ground does not open')
mouse(.1,nil)
check(ww:IsShown() and not cw:IsShown() and not tw:IsShown(),'Ctrl double click opens world wheel without any unit')
check(ww.clearIcon and not ww.portrait,'world center shows clear icon rather than target portrait')
local markCount=#marks
click(EasyMarksForeverWorldWheelMarker8)
check(pendingWorldMarker==8 and not ww:IsShown() and #marks==markCount,'world skull arms ground placement and does not mark a mob')
mouse(.1,nil);mouse(.1,nil)
check(not ww:IsShown(),'active ground reticle clicks do not reopen a wheel')
pendingWorldMarker=nil;ctrl=false
local expectedIDs={5,6,3,2,7,1,4,8}
for artworkIndex,worldID in ipairs(expectedIDs) do
 click(worldToggle)
 click(_G['EasyMarksForeverWorldWheelMarker'..artworkIndex])
 check(pendingWorldMarker==worldID and not ww:IsShown(),'world artwork '..artworkIndex..' invokes correct ground marker '..worldID)
 pendingWorldMarker=nil
end
for _,mod in ipairs({'ctrl','shift','alt','all'}) do
 ctrl=mod=='ctrl' or mod=='all';shift=mod=='shift' or mod=='all';alt=mod=='alt' or mod=='all'
 click(worldToggle);click(EasyMarksForeverWorldWheelMarker1)
 check(pendingWorldMarker==5,'world star starts placement with '..mod..' held')
 pendingWorldMarker=nil
 click(worldToggle);click(EasyMarksForeverWorldWheelMarker0)
 check(worldActions[#worldActions].action=='clear','world clear works with '..mod..' held')
 click(worldToggle);click(EasyMarksForeverWorldWheelMarker1,'RightButton')
 check(pendingWorldMarker==nil and not ww:IsShown(),'modified right click cancels without placement: '..mod)
end
ctrl=false;shift=false;alt=false
refusePlacement=true
local logCount=#logs
click(worldToggle);click(EasyMarksForeverWorldWheelMarker8)
check(not pendingWorldMarker and #logs==logCount+1 and logs[#logs]:find('/wm 8',1,true),'refused native placement gives direct command diagnostic')
refusePlacement=false
click(worldToggle);click(EasyMarksForeverWorldWheelMarker0)
check(worldActions[#worldActions].action=='clear' and worldActions[#worldActions].marker==nil and #marks==markCount,'world center clears all ground markers without changing unit marks')
ctrl=true
mouse(1,nil);mouse(.6,nil);check(not ww:IsShown(),'slow Ctrl clicks do not open')
mouse(1,nil);mouseX=650;mouse(.1,nil);check(not ww:IsShown(),'Ctrl drag movement does not count as double click')
mouseX=600
local panel=CreateFrame('Frame','WorldTestPanel',UIParent)
mouse(1,nil,{panel});mouse(.1,nil,{panel});check(not ww:IsShown(),'Ctrl double click over ordinary UI does not open')
units.target='mob-A'
mouse(1,'mob-A',{TargetFrame});mouse(.1,'mob-A',{TargetFrame})
check(not ww:IsShown() and not cw:IsShown(),'Ctrl double click on unit frame does not open a world or unit wheel')
ctrl=false;mouse(1,'mob-A');ctrl=true;mouse(.1,'mob-A')
check(not ww:IsShown() and not cw:IsShown(),'plain click followed by Ctrl click does not mix modes')
ctrl=false;mouse(.1,'mob-A')
check(not ww:IsShown() and not cw:IsShown(),'Ctrl click followed by plain click does not mix modes')
ctrl=true;mouse(1,nil);mouse(.1,nil);ctrl=false
clock=clock+6;foci={WorldFrame};ww.scripts.OnUpdate(ww,0)
check(not ww:IsShown(),'idle world wheel closes outside combat')
units.target=nil;combat=true;ctrl=true
mouse(1,nil);mouse(.1,nil);ctrl=false
check(not ww:IsShown(),'ordinary Ctrl double click in combat makes no protected changes')
click(worldToggle)
check(ww:IsShown() and ww.point[2]=='$cursor' and not tw:IsShown(),'secure world binding opens at cursor in combat without a target')
ctrl=true
click(EasyMarksForeverWorldWheelMarker6)
check(pendingWorldMarker==1 and not ww:IsShown(),'combat world square arms its correct placement action with Ctrl held')
ctrl=false
pendingWorldMarker=nil
click(worldToggle);click(EasyMarksForeverWorldWheelMarker0)
check(worldActions[#worldActions].action=='clear' and worldActions[#worldActions].marker==nil,'combat clear center uses secure world action')
click(worldToggle);click(EasyMarksForeverWorldWheelMarker2,'RightButton')
check(not ww:IsShown() and pendingWorldMarker==nil,'right click cancels world wheel without placement')
click(worldToggle);click(worldToggle);check(not ww:IsShown(),'world binding toggles closed in combat')
units.target='mob-A';click(toggle);click(worldToggle)
check(ww:IsShown() and not tw:IsShown(),'world binding closes unit wheel')
doubleClick(TargetFrame)
check(tw:IsShown() and not ww:IsShown(),'combat portrait opening closes world wheel')
click(worldToggle);units.mouseover='mob-C';click(opener,'LeftButton',true)
check(tw:IsShown() and not ww:IsShown() and units.target=='mob-C','combat mouseover opening closes world wheel')
click(toggle);combat=false;event('PLAYER_REGEN_ENABLED')
SlashCmdList.EASYMARKSFOREVER('world');check(ww:IsShown(),'slash command opens world wheel outside combat')
SlashCmdList.EASYMARKSFOREVER('scale 1.2')
check(ww.scale==1.2 and not ww:IsShown(),'scale setting includes world wheel and closes it safely')
SlashCmdList.EASYMARKSFOREVER('world');SlashCmdList.EASYMARKSFOREVER('hide')
check(not ww:IsShown() and not tw:IsShown() and not cw:IsShown(),'hide command closes all three wheels')
SlashCmdList.EASYMARKSFOREVER('off');combat=true;click(worldToggle);combat=false
ctrl=true;mouse(1,nil);mouse(.1,nil);ctrl=false
check(not ww:IsShown(),'disabled addon blocks both secure and gesture world opening')
SlashCmdList.EASYMARKSFOREVER('reset')
check(ww.scale==1 and worldToggle.attrs.enabled,'reset restores world scale and binding availability')

-- Launch audit: mouse queries and third-party/forbidden UI must fail safely.
local function allHidden() return not cw:IsShown() and not tw:IsShown() and not ww:IsShown() end
local normalGetFoci=GetMouseFoci
units.target='audit-A'
for _,behavior in ipairs({'error','nil','secret'}) do
 GetMouseFoci=function()
  if behavior=='error' then error('restricted mouse query') end
  return behavior=='secret' and SECRET or nil
 end
 local ok=pcall(function()mouse(1,'audit-A');mouse(.1,'audit-A')end)
 check(ok and allHidden(),'mouse query '..behavior..' cannot open on stale mouseover or raise an error')
 ctrl=true
 ok=pcall(function()mouse(1,nil);mouse(.1,nil)end);ctrl=false
 check(ok and allHidden(),'Ctrl world input fails safely for mouse query '..behavior)
end
GetMouseFoci=normalGetFoci
local forbidden=setmetatable({}, {__index=function(_,key)
 if key=='IsForbidden' then return function()return true end end
 error('forbidden frame field: '..key)
end})
local badParent=CreateFrame('Frame','AuditBadParent',UIParent)
badParent.GetParent=function()error('parent unavailable')end
for _,focus in ipairs({forbidden,badParent,SECRET}) do
 local ok=pcall(function()mouse(1,'audit-A',{focus});mouse(.1,'audit-A',{focus})end)
 check(ok and allHidden(),'opaque, forbidden or unreadable-parent focus cannot crash or mark')
end
local overlay=CreateFrame('Frame','AuditOverlay',UIParent)
mouse(1,'audit-A',{overlay,WorldFrame});mouse(.1,'audit-A',{overlay,WorldFrame})
check(allHidden(),'unrelated overlay plus WorldFrame cannot reuse stale mouseover')
local mixedFrame=CreateFrame('Button','AuditSecretField',UIParent)
mixedFrame.unit=SECRET;mixedFrame.displayedUnit='target'
mouse(1,'audit-A',{mixedFrame});mouse(.1,'audit-A',{mixedFrame})
check(cw:IsShown(),'secret unit field is skipped in favor of readable displayedUnit')
click(skull)
local normalPlates=C_NamePlate.GetNamePlates
C_NamePlate.GetNamePlates=function()error('nameplate list unavailable')end
local ok=pcall(function()mouse(1,'audit-unselected');mouse(.1,'audit-unselected')end)
check(ok and allHidden(),'unavailable nameplate enumeration gives no unsafe unit or Lua error')
C_NamePlate.GetNamePlates=normalPlates
local normalTargeting=SpellIsTargeting
for _,behavior in ipairs({'error','secret'}) do
 SpellIsTargeting=function()if behavior=='error' then error('reticle query unavailable')end;return SECRET end
 ok=pcall(function()mouse(1,'audit-A');mouse(.1,'audit-A')end)
 check(ok and allHidden(),'unreadable targeting cursor ('..behavior..') cancels gestures safely')
end
SpellIsTargeting=normalTargeting
local focusReads=0
GetMouseFoci=function()focusReads=focusReads+1;error('must not inspect focus in combat')end
combat=true;mouse(1,'audit-A');mouse(.1,'audit-A');combat=false
check(focusReads==0 and allHidden(),'ordinary combat input returns before inspecting third-party UI')
GetMouseFoci=normalGetFoci
IsInGroup=function()return false end
refusePlacement=true;click(worldToggle);click(EasyMarksForeverWorldWheelMarker1)
check(logs[#logs]:find('require a party or raid',1,true) and not pendingWorldMarker,'solo placement failure explains group requirement')
IsInGroup=function()return SECRET end
IsRaidMarkerSystemEnabled=function()return SECRET end
local statusStart=#logs
SlashCmdList.EASYMARKSFOREVER('status')
check(#logs>statusStart and logs[#logs]:find('system enabled: unknown',1,true)
 and logs[#logs]:find('in group: unknown',1,true),'diagnostics never stringify or branch on secret status values')
IsInGroup=nil;IsRaidMarkerSystemEnabled=nil;refusePlacement=false
units.target=nil
SlashCmdList.EASYMARKSFOREVER('')
check(allHidden() and logs[#logs]:find('Select a target first',1,true),'slash wheel refuses empty target')
units.target='audit-A';mouseX=700;mouseY=500
SlashCmdList.EASYMARKSFOREVER('')
check(tw:IsShown() and tw.point[4]==700 and tw.point[5]==500,'slash target wheel opens at current cursor position')
SlashCmdList.EASYMARKSFOREVER('hide')
mouse(1,'audit-A');event('PLAYER_REGEN_DISABLED');mouse(.1,'audit-A')
check(allHidden(),'combat-entry event invalidates pending ordinary click pair')
mouse(1,'audit-A');mouse(.1,'audit-A');event('PLAYER_LEAVING_WORLD')
check(allHidden(),'zone departure closes wheels and discards opening state outside combat')
mouse(.1,'audit-A');check(allHidden(),'zone departure prevents a stale double-click pair')
SlashCmdList.EASYMARKSFOREVER('hide')
local rebuilt=CreateFrame('Button','AuditReplacementTarget',UIParent,'SecureUnitButtonTemplate')
rebuilt:SetScript('OnDoubleClick',function()end);TargetFrame=rebuilt
event('PLAYER_REGEN_ENABLED');combat=true;doubleClick(rebuilt)
check(tw:IsShown(),'replacement protected target frame gets the combat portrait hook after regeneration')
click(EasyMarksForeverCombatWheelMarker1);combat=false
if nativeOnClick then
 units.target='audit-native-keyup'
 local beforeMarks=#marks
 secure=true;nativeOnClick(EasyMarksForeverCombatWheelMarker2,'LeftButton',true,true,true);secure=false
 check(#marks==beforeMarks,'Blizzard dispatcher ignores key-down for explicitly release-activated marker')
 click(toggle);click(EasyMarksForeverCombatWheelMarker2)
 beforeMarks=#marks;click(toggle);click(EasyMarksForeverCombatWheelMarker2)
 check(#marks==beforeMarks and not tw:IsShown(),'Blizzard set action is idempotent when target already has selected marker')
 click(toggle);combat=true;units.target=nil
 local ok=pcall(click,EasyMarksForeverCombatWheelMarker8)
 combat=false
 check(ok and #marks==beforeMarks and not tw:IsShown(),'Blizzard dispatcher safely ignores lost target and secure wrapper still closes')
end
print('\n'..n..' '..(nativeActions and 'Blizzard Lua dispatcher + mock runtime' or 'mock runtime')..' checks passed. Real client verification remains required.')
