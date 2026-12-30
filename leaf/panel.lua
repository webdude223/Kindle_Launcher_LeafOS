-- Leaf OS 0.4.0 • Paperwhite 4
-- Layout coordinates are expressed in 600 x 800 portrait units.
local Input = require("ui/widget/container/inputcontainer")
local Range = require("ui/gesturerange")
local Device = require("device")
local Screen = Device.screen
local UI = require("ui/uimanager")
local log = require("logger")
local Panel = Input:extend{ covers_fullscreen=true, stop_events_propagation=true }
local drawerBottom, sliderY, sliderLeft, sliderWidth = 400,324,63,474
local function sliderRatio(x) return math.min(1,math.max(0,(x-sliderLeft)/sliderWidth)) end
local function onSlider(y) return y>=299 and y<350 end
local function get(k,d) return G_reader_settings:readSetting("leaf_"..k,d) end
local function save(k,v) G_reader_settings:saveSetting("leaf_"..k,v) end
local function clamp(v,a,b) return math.min(b,math.max(a,v)) end
local function round(n) return math.floor(n+.5) end
local function top(w) return not UI.getTopmostVisibleWidget or UI:getTopmostVisibleWidget()==w end
local function timeText()
    if get("clock12",true) then return (os.date("%I:%M %p"):gsub("^0","")) end
    return os.date("%H:%M")
end
local function battery()
    local ok,cap = pcall(function() return Device:getPowerDevice():getCapacity() end)
    if ok and type(cap)=="number" and cap>=0 and cap<=100 then return round(cap) end
end
function Panel:init()
    self.draw=dofile(self.path.."/canvas.lua")
    self.catalog=dofile(self.path.."/catalog.lua")
    self.book=dofile(self.path.."/book.lua")
    self.flush=function() self:save() end
    self.sort = get("sort","series")
    self.grid = get("grid_v2",true)
    self.folded = get("folds",{})
    self.slice, self.images, self.hits, self.history = 1, {}, {}, {}
    self:resize()
    self.key_events.LeafBack = {{"Back"}}
    self.tick = function()
        if self.closed then return end
        if self.page~="page" and top(self) and not self.sleeping and not self.locked then self:refresh() end
        UI:scheduleIn(60-tonumber(os.date("%S")), self.tick)
    end
    self.index = function()
        if self.closed or self.session then return end
        if self.sleeping or self.locked or not top(self) then return UI:scheduleIn(2,self.index) end
        local _,remaining = self.catalog.enrich(self.books,2)
        self.pending = remaining
        if remaining > 0 then UI:scheduleIn(.35,self.index)
        else self.rows=nil self:refresh() end
    end
    self:scan()
    UI:scheduleIn(60-tonumber(os.date("%S")),self.tick)
end

function Panel:resize()
    self.dimen=Screen:getSize()
    for event, gesture in pairs{LeafTap="tap",LeafSwipe="swipe",LeafPan="pan",LeafRelease="pan_release"} do
        self.ges_events[event] = {Range:new{ ges=gesture, range=self.dimen }}
    end
end
function Panel:onSetDimensions() self:resize() self:clearImages() self:refresh() end
function Panel:onSuspend()
    if self.sleeping then return end
    self.drag,self.pull=nil,nil
    self:stopReading()
    self.sleeping=true
    self:beginSleep()
    self:save()
    self:refresh("full")
end
function Panel:onResume()
    if not self.sleeping then return end
    self.sleeping=false
    self.locked=get("wake_swipe",true)
    self:startReading()
    self:refresh("full")
end
function Panel:refresh(mode)
    if not self.closed then UI:setDirty(self,mode or "ui",self.dimen) end
end
function Panel:save()
    UI:unschedule(self.flush)
    local ok,err=pcall(G_reader_settings.flush,G_reader_settings)
    self.saveError=not ok
    if not ok then log.err("Leaf save",err) end
    return ok
end
function Panel:saveSoon()
    UI:unschedule(self.flush)
    UI:scheduleIn(3,self.flush)
end
function Panel:onFlushSettings() self:save() end
function Panel:shutdown()
    if self.closed then return end
    self:stopReading()
    self.closed=true
    self:save()
    UI:unschedule(self.tick)
    UI:unschedule(self.index)
    if self.session then self.session:close() self.session=nil end
    self:clearImages()
end
function Panel:exit()
    self:shutdown()
    UI:quit(0)
end
function Panel:onClose() self:exit() return true end
function Panel:onExit() self:exit() return true end
function Panel:onCloseWidget() self:shutdown() end
function Panel:clearImages()
    for _,v in pairs(self.images) do if v and v.free then pcall(v.free,v) end end
    self.images={}
end
function Panel:back()
    if self.locked or self.sleeping then return end
    self.drag,self.pull=nil,nil
    local last=table.remove(self.history)
    if last then self.page=last
    elseif self.session then
        if self.page=="page" then return self:go("reading") end
        return self:resume()
    elseif self.page=="home" then return self:go("leave")
    else self.page="home" end
    self:startReading()
    self:refresh()
end
function Panel:onLeafBack() self:back() return true end
function Panel:go(page)
    if page~=self.page then
        if self.page=="page" then self:stopReading() end
        self.drag,self.pull=nil,nil
        if page=="home" then self.history={}
        elseif page=="library" then self.history={"home"}
        else table.insert(self.history,self.page) end
        self.page=page
    end
    self:refresh()
end
function Panel:notice(title,body)
    self.noticeTitle,self.noticeBody=title,body or "Please try again."
    self:go("notice")
end
function Panel:message(c)
    self:heading(c,self.noticeTitle)
    c:icon("leaf",264,244,72)
    local words,lines={},{}
    for word in self.noticeBody:gmatch("%S+") do
        if #words>0 and #table.concat(words," ")+#word>39 then
            lines[#lines+1]=table.concat(words," ") words={}
        end
        words[#words+1]=word
    end
    lines[#lines+1]=table.concat(words," ")
    for i,line in ipairs(lines) do c:text(line,34,370+(i-1)*39,532,22,false,"center") end
    c:button("Back",29,682,542,82,function() self:back() end,true)
end
function Panel:library(category)
    self.category,self.query,self.slice,self.rows=category,nil,1,nil
    self:go("library")
end
-- The full strip stays tappable, independent of the smaller labels.
function Panel:status(c)
    local open=self.page=="quick"
    local y=open and 27 or 32
    local size=open and 20 or 17
    local weight=open and 14 or 13
    local cap=battery()
    c:icon("leaf",25,y-size/2,size)
    c:text("Leaf OS",31+size,y,118,weight,true)
    if open then
        local date=os.date("%a, %b %d"):gsub(" 0"," ")
        c:text(timeText().."   ·   "..date,125,y,350,18,false,"center")
    else
        c:icon("down",286,18,28)
        if self.page~="home" then c:text(timeText(),354,y,cap and 137 or 220,14,false,"right") end
    end
    if cap then
        local w,h=open and 23 or 18,open and 12 or 10
        local bx,by=571-w,y-h/2
        c:text(cap.."%",495,y,bx-501,weight,true,"right")
        c:box(bx,by,w,h,c.ink,1.4)
        c:box(572.5,y-2,2,4)
        if cap>0 then c:box(bx+2.6,by+2.5,(w-5.2)*cap/100,h-5) end
    end
    local edge=open and 54 or 64
    c:box(0,edge-1,600,1,c.rule)
    c:hit(0,0,600,edge,function()
        if open then self:back() else self:go("quick") end
    end)
end
function Panel:search()
    self:askText("Find a book",self.query or "",function(query)
        self.query=query~="" and query or nil
        self.slice,self.rows=1,nil
        self:refresh()
    end)
end
function Panel:turn(delta)
    if not self.rows then return end
    self.slice=clamp(self.slice+delta,1,#self.rows)
    self:refresh()
end
function Panel:light()
    if not Device:hasFrontlight() then return end
    local p=Device:getPowerDevice()
    local hi=tonumber(p.fl_max)
    if not hi or hi<=0 then return end
    if p.isFrontlightOn and not p:isFrontlightOn() then return 0,hi end
    return clamp(p:frontlightIntensity()/hi,0,1),hi
end
function Panel:setLight(x)
    local _,hi=self:light()
    if not hi then return end
    local level=round(sliderRatio(x)*hi)
    local p=Device:getPowerDevice()
    if level==0 then p:turnOffFrontlight() else p:setIntensity(level) end
    if p.updateResumeFrontlightState then p:updateResumeFrontlightState() end
    self:refresh()
end
function Panel:quick(c)
    self:status(c)
    local wifiok,wifi=pcall(function()
        return Device:hasWifiToggle() and require("ui/network/manager"):isWifiOn()
    end)
    local function tile(i,icon,label,on,action)
        local left=((i-1)%3)*200
        local x=left+100
        local row=54+math.floor((i-1)/3)*103
        local y=row+37
        c:dot(x,y,30,on and c.ink or c.rule)
        if not on then c:dot(x,y,28.6,c.paper) end
        c:icon(icon..(on and "-white" or ""),x-15,y-15,30)
        c:text(label,left+5,row+84,190,18,on,"center")
        c:hit(left,row,200,103,action)
    end
    tile(1,"wifi","Wi-Fi",wifiok and wifi,function()
        if not Device:hasWifiToggle() then
            return self:notice("Wi-Fi","Use Return to Kindle to change your network.")
        end
        local net=require("ui/network/manager")
        if net:isWifiOn() then net:turnOffWifi()
        elseif net.restoreWifiAsync then net:restoreWifiAsync()
        else return self:notice("Wi-Fi","Choose your network in Kindle settings.") end
        UI:scheduleIn(2,function() self:refresh() end)
    end)
    tile(2,"moon","Dark mode",G_reader_settings:readSetting("night_mode"),function()
        local night=not G_reader_settings:readSetting("night_mode")
        Screen:toggleNightMode()
        local doc=self.session and self.session.doc
        if doc and doc.resetCallCache then doc:resetCallCache() end
        G_reader_settings:saveSetting("night_mode",night)
        if UI.ToggleNightMode then UI:ToggleNightMode(night) end
        self:refresh("full")
    end)
    tile(3,"usb","USB transfer",false,function() self:go("usb") end)
    if self.session then
        tile(4,"home","Go home",false,function() self:closeBook() end)
    else
        tile(4,"sync","Rescan books",false,function() self:rescan() end)
    end
    tile(5,"power","Return to Kindle",false,function() self:go("leave") end)
    tile(6,"settings","All settings",false,function() self:go("settings") end)
    c:ruleAt(260)
    local ratio=self:light()
    if ratio then
        if self.drag then ratio=sliderRatio(self.drag) end
        c:icon("sun",33,271,24)
        c:text("Brightness",66,283,350,18,true)
        c:text(round(ratio*100).."%",426,283,142,18,true,"right")
        c:box(sliderLeft,sliderY-2,sliderWidth,4,c.pale)
        c:box(sliderLeft,sliderY-2,sliderWidth*ratio,4)
        c:dot(sliderLeft+sliderWidth*ratio,sliderY,20)
        c:hit(0,299,600,51,function(x) self:setLight(x) end)
    else
        c:text("No adjustable light detected",30,305,540,20,false,"center")
    end
    c:icon("up",282,356,36)
    c:hit(0,350,600,drawerBottom-350,function() self:back() end)
    c:box(0,drawerBottom-2,600,2)
end
function Panel:heading(c,label)
    c:icon("back",27,95,30)
    c:text(label,79,110,490,34,true,"left",nil,true)
    c:hit(0,64,600,92,function() self:back() end)
    c:ruleAt(156)
end
-- Filled semicircular ends keep the thumb and track round even on older runtimes.
local function switch(c,cy,on)
    local function track(radius,color)
        c:dot(505,cy,radius,color)
        c:dot(545,cy,radius,color)
        c:box(505,cy-radius,40,2*radius,color)
    end
    track(20,c.ink)
    if not on then track(18,c.paper) end
    c:dot(on and 545 or 505,cy,14,on and c.paper or c.ink)
end

function Panel:about(c)
    self:heading(c,"About Leaf")
    c:icon("leaf",257,218,86)
    c:text("Leaf OS",30,351,540,44,true,"center",nil,true)
    c:text("Version 0.4.0",30,402,540,19,false,"center",c.rule)
    c:box(253,453,94,1,c.rule)
    c:text("Created by Benji",30,511,540,30,true,"center",nil,true)
    c:text("benjidoesai.com",30,556,540,22,false,"center")
    c:text("Books, notes and progress stay on your Kindle.",25,646,550,18,false,"center",c.rule)
    c:button("Back to settings",27,712,546,74,function() self:back() end,true)
end
function Panel:settings(c)
    self:heading(c,"Settings")
    local function item(i,icon,title,kind,action)
        local y=157+69*(i-1)
        c:icon(icon,31,y+20,28)
        c:text(title,79,y+34,392,21,false)
        if kind=="menu" then c:arrow(546,y+34,"right")
        elseif kind~=nil then switch(c,y+34,kind) end
        c:hit(0,y,600,69,function() action() self:refresh() end)
        c:box(30,y+68,540,1,c.pale)
    end
    local function toggle(key,d)
        return function() save(key,not get(key,d)) self:save() end
    end
    item(1,"timer","12-hour clock",get("clock12",true),toggle("clock12",true))
    item(2,"lock","Swipe after wake",get("wake_swipe",true),toggle("wake_swipe",true))
    item(3,"moon","Sleep screen","menu",function() self:go("sleepSettings") end)
    item(4,"book","Resume book on launch",get("auto_resume",true),toggle("auto_resume",true))
    item(5,"display","Full refresh on each page",get("full_refresh",false),toggle("full_refresh",false))
    item(6,"usb","USB transfer","menu",function() self:go("usb") end)
    item(7,"info","About Leaf","menu",function() self:go("about") end)
    item(8,"power","Return to Kindle","menu",function() self:go("leave") end)
    c:button("Done",27,718,546,73,function() self:back() end,true)
end
function Panel:rescan()
    self:scan()
    self:notice("Library refreshed",self.warning or ("Found "..#self.books.." books."))
end
function Panel:leave(c)
    self:heading(c,"Return to Kindle")
    c:icon("leaf",251,226,98)
    c:text("Leave Leaf?",30,390,540,37,true,"center",nil,true)
    c:text("Your place will be saved on this device.",28,454,544,22,false,"center")
    c:text("For USB, wait for Kindle Home first.",28,499,544,22,false,"center")
    c:button("Return to Kindle",27,591,546,82,function() self:exit() end,true,23)
    c:button("Stay in Leaf",27,687,546,80,function() self:back() end,false,21)
end
function Panel:onCharging()
    if self.sleeping or self.locked or self.page=="leave" or self.page=="cable" then return end
    self:go("cable")
end
function Panel:onNotCharging()
    if self.page=="cable" then self:back() end
end
function Panel:cable(c)
    self:heading(c,"Power connected")
    c:icon("usb",252,214,96)
    c:text("Transfer books?",30,368,540,34,true,"center",nil,true)
    c:text("For file transfers, unplug the cable first.",23,435,554,22,false,"center")
    c:text("Return to Kindle, then reconnect it.",23,478,554,22,false,"center")
    c:button("Keep charging",27,583,546,82,function() self:back() end,true,23)
    c:button("USB instructions",27,687,546,80,function() self:back() self:go("usb") end,false,21)
end
function Panel:usb(c)
    self:heading(c,"USB transfer")
    c:icon("usb",28,199,37)
    c:text("Add books from your computer",84,218,483,26,true,"left",nil,true)
    for i,line in ipairs({
        "1.  Wait for Kindle Home before connecting.",
        "2.  On your computer, open documents.",
        "3.  Create a folder called Leaf if missing.",
        "4.  Drop your EPUB into documents/Leaf.",
        "      Leave Leaf.sh and Leaf.sh.sdr alone.",
        "5.  Eject, unplug and open Leaf.",
    }) do c:text(line,29,236+i*50,548,i==5 and 18 or 21,i==4,nil,i==5 and c.rule or c.ink) end
    c:ruleAt(582)
    c:button("Return to Kindle",26,608,548,80,function() self:go("leave") end,true,22)
    if self.session then c:button("Back",26,704,548,74,function() self:back() end)
    else c:button("Rescan books",26,704,548,74,function() self:rescan() end) end
end
function Panel:renderView(c)
    if self.page=="page" or self.page=="reading" then return self:paintBook(c) end
    self:status(c)
    local draw={home=self.home,library=self.libraryView,settings=self.settings,about=self.about,
        usb=self.usb,cable=self.cable,leave=self.leave,notice=self.message,type=self.typePanel,zones=self.zonesView,
        keyboard=self.keyboard,chapters=self.chapters,marks=self.marks,
        stats=self.stats,sleepSettings=self.sleepSettings,finished=self.finishedView}
    assert(draw[self.page],"Unknown Leaf screen")(self,c)
end

function Panel:renderDrawer(c,x,y)
    -- Repaint from the actual page, including its scroll position, covers,
    -- or reading controls. Discard all of that page's tap targets.
    local source=self.history[#self.history]
    self.page=source or (self.session and "reading" or "home")
    local ok,err=pcall(self.renderView,self,c)
    self.page="quick"
    self.hits={}
    if not ok then error(err) end
    local w,h=self.dimen.w,self.dimen.h
    local cut=round(h/2)
    local bb=c.bb
    local fade=bb.lightenRect or bb.dimRect
    if fade then fade(bb,x,y+cut,w,h-cut,.50) end
    if bb.darkenRect then bb:darkenRect(x,y+cut,w,h-cut,.15) end
    bb:paintRect(x,y,w,cut,c.paper)
    self:quick(c)
end

function Panel:render(bb,x,y)
    local c=self.draw.new(self,bb,x,y)
    self.visible={}
    if self.sleeping or self.locked then self:sleepView(c,x,y)
    elseif self.page=="quick" then self:renderDrawer(c,x,y)
    else self:renderView(c) end
    for k,v in pairs(self.images) do
        if not self.visible[k] then
            if v and v.free then pcall(v.free,v) end
            self.images[k]=nil
        end
    end
    if self.saveError and not (self.sleeping or self.locked) then
        c:box(0,0,600,64)
        c:text("Could not save. Check storage.",0,32,600,21,true,"center",c.paper)
    end
end
function Panel:paintTo(bb,x,y)
    local ok,err=pcall(self.render,self,bb,x or 0,y or 0)
    if not ok and not self.failed then
        self.failed=true
        log.err("Leaf display",err)
        UI:nextTick(function() self:exit() end)
    end
end
function Panel:point(ges)
    local t=self.transform
    if not t or not ges or not ges.pos then return -1,-1 end
    return (ges.pos.x-t[1])/t[3],(ges.pos.y-t[2])/t[3]
end
-- Flash only the control that received the tap. Page turns, sliders,
-- the book behind the controls, and drawer dismissal stay flash-free.
local function flash(self,hit)
    if not UI.widgetInvert or not UI.forceRePaint or not UI.yieldToEPDC or not top(self) then return end
    local x,y,w,h=hit[1],hit[2],hit[3],hit[4]
    if h>135 or self.page=="page" or (self.page=="quick" and onSlider(y+1))
        or (self.page=="reading" and y>=166) then return end
    local t=self.transform
    local ww,hh=round((w-6)*t[3]),round((h-6)*t[3])
    x=round(t[1]+(x+3)*t[3])
    y=round(t[2]+(y+3)*t[3])
    if ww<=0 or hh<=0 or x<0 or y<0 or x+ww>self.dimen.w or y+hh>self.dimen.h then return end
    local area=require("ui/geometry"):new{x=x,y=y,w=ww,h=hh}
    UI:widgetInvert(self,x,y,ww,hh)
    local ok=pcall(function()
        UI:setDirty(nil,"fast",area)
        UI:forceRePaint()
        UI:yieldToEPDC()
    end)
    UI:widgetInvert(self,x,y,ww,hh)
    UI:setDirty(nil,"ui",area)
    if not ok then self:refresh() end
end
function Panel:onLeafTap(_,ges)
    local x,y=self:point(ges)
    if self.locked or self.sleeping then return true end
    if self.page=="quick" and y>=drawerBottom then
        self:back()
        self.hits={}
        return true
    end
    for _,row in ipairs(self.hits) do
        if x>=row[1] and y>=row[2] and x<row[1]+row[3] and y<row[2]+row[4] then
            pcall(flash,self,row)
            local ok,err=pcall(row[5],x,y)
            if not ok then log.err("Leaf control",err) self:notice("Unavailable","Leaf could not complete this action.") end
            break
        end
    end
    return true
end
function Panel:onLeafPan(_,ges)
    local x,y=self:point(ges)
    if self.locked or self.sleeping then return true end
    local t=self.transform
    if not t then return true end
    if ges.start_pos then y=(ges.start_pos.y-t[2])/t[3]
    elseif ges.relative then y=y-(ges.relative.y or 0)/t[3] end
    if self.page=="quick" and (self.drag or onSlider(y)) and self:light() then
        if not self.drag or math.abs(x-self.drag)>=12 then
            self.drag=x
            self:refresh()
        end
    elseif self.page=="quick" and ges.direction=="north" then
        self.pull="close"
    elseif self.page~="quick" and self.page~="page" and y<120 and ges.direction=="south" then
        self.pull="open"
    end
    return true
end
function Panel:onLeafRelease(_,ges)
    if self.locked or self.sleeping then return true end
    local pull=self.pull
    self.pull=nil
    if self.drag and self.page=="quick" then
        local x=self:point(ges)
        local pos=x>=0 and x or self.drag
        self.drag=nil
        self:setLight(pos)
    elseif pull=="open" then self:go("quick")
    elseif pull=="close" then self:back() end
    self.drag=nil
    return true
end
function Panel:onLeafSwipe(_,ges)
    local x,y=self:point(ges)
    self.drag,self.pull=nil,nil
    if self.sleeping then return true end
    if self.locked then
        if ges.direction=="north" then self.locked=false self:startReading() self:refresh("full") end
        return true
    end
    if self.page=="page" then
        self.findQuery=nil
        if ges.direction=="west" then self:pageTurn(1)
        elseif ges.direction=="east" then self:pageTurn(-1)
        elseif ges.direction=="north" or ges.direction=="south" then self:go("reading") end
    elseif ges.direction=="north" and self.page=="quick" then self:back()
    elseif ges.direction=="south" and y<150 and self.page~="quick" then self:go("quick")
    elseif (self.page=="chapters" or self.page=="marks") and (ges.direction=="west" or ges.direction=="east") then
        self:turnPlaces(ges.direction=="west" and 1 or -1)
    elseif self.page=="stats" and (ges.direction=="east" or ges.direction=="west") then
        self:statsTurn(ges.direction=="west" and 1 or -1)
    elseif self.page=="library" and ges.direction=="west" then self:turn(1)
    elseif self.page=="library" and ges.direction=="east" then self:turn(-1)
    elseif self.page=="quick" and onSlider(y) and (ges.direction=="east" or ges.direction=="west") then
        self:setLight(ges.end_pos and (ges.end_pos.x-self.transform[1])/self.transform[3]
            or x+(ges.direction=="east" and 1 or -1)*(ges.distance or 0)/self.transform[3])
    end
    return true
end
return Panel
