-- Page view, navigation and local reading state. No host editor or menus.
local UI=require("ui/uimanager")
local Registry=require("document/documentregistry")
local Image=require("ui/widget/imagewidget")
local lfs=require("libs/libkoreader-lfs")
local function get(key,default) return G_reader_settings:readSetting("leaf_"..key,default) end
local function put(key,value) G_reader_settings:saveSetting("leaf_"..key,value) end
local function record(path)
    local records=get("reading",{})
    if path and not records[path] then records[path]={} end
    put("reading",records)
    return records[path] or {}
end
local function ratio(n) return math.max(0,math.min(1,tonumber(n) or 0)) end
local function dim(self)
    local w,h=self.dimen.w,self.dimen.h
    return w,h-math.floor(math.min(w/600,h/800)*44+.5)
end
local function saved(book)
    return book and get("reading",{})[book.path] or {}
end
local function ending(s)
    local finish,what,label=s.pages,"book",nil
    local ok,toc=pcall(s.getToc,s)
    if not ok or type(toc)~="table" then return math.max(0,s.pages-s.page),what end
    for _,row in ipairs(toc) do
        if row.page and row.page>s.page then
            finish,what=row.page-1,"chapter"
            break
        elseif row.page and row.title and row.title~="" then
            label=row.title
        end
    end
    return math.max(0,finish-s.page),what,label
end
local function leftText(n,what)
    if n==0 then return "End of "..what end
    local seconds=get("seconds_per_page")
    local how=seconds and (math.ceil(seconds*n/60).." min") or (n.." page"..(n==1 and "" or "s"))
    return how.." left in "..what
end

-- Store disjoint intervals, not a record for every page. Relative positions
-- keep repeat visits and changes to the text size from inflating the count.
local function firstRead(s)
    local list=s.settings.read_ranges or {}
    s.settings.read_ranges=list
    local a,b=(s.page-1)/s.pages,s.page/s.pages
    local middle=(a+b)/2
    local fresh=true
    local i=1
    while i<=#list and list[i+1]<a do i=i+2 end
    while i<=#list and list[i]<=b do
        if middle>=list[i] and middle<list[i+1] then fresh=false end
        a,b=math.min(a,list[i]),math.max(b,list[i+1])
        table.remove(list,i)
        table.remove(list,i)
    end
    table.insert(list,i,b)
    table.insert(list,i,a)
    return fresh
end

return function(Panel)
function Panel:bookProgress(book)
    local v=saved(book)
    return ratio(v.percent),v.finished==true
end
function Panel:homeChapter(book)
    local v=saved(book)
    if v.finished and v.page==v.pages then return "Last page","End of book" end
    local label=v.chapter or (v.page and "Page "..v.page)
    if v.left and v.left_kind then return label,leftText(v.left,v.left_kind) end
    if v.pages and v.page then return label,leftText(math.max(0,v.pages-v.page),"book") end
    return label
end
function Panel:remainingBookTime()
    local v=saved(self.current)
    local pace=get("seconds_per_page")
    if not pace or not v.pages or not v.page or v.page>=v.pages then return end
    local n=math.ceil((v.pages-v.page)*pace/60)
    if n<60 then return n.." min left" end
    local m=n%60
    return math.floor(n/60).." h"..(m~=0 and " "..m.." min" or "").." left"
end
function Panel:nextVolume(book)
    if not book or not book.number or not book.series or book.series=="" then return end
    local best
    for _,b in ipairs(self.books) do
        if b.number and b.series:lower()==book.series:lower() and b.author:lower()==book.author:lower()
            and b.number>book.number and b.number<=math.floor(book.number)+1 and b.path~=book.path
            and (not best or b.number<best.number) then best=b end
    end
    return best
end
function Panel:startReading()
    if not self.openedAt and self.session and self.page=="page" and not self.findQuery
        and not self.sleeping and not self.locked and not self.closed then
        self.openedAt=os.time()
    end
end
function Panel:stopReading(advanced,complete)
    local s,started=self.session,self.openedAt
    self.openedAt=nil
    if not s then return end
    local now=os.time()
    local elapsed=started and math.max(0,now-started) or 0
    local pages=0
    if elapsed>=2 and elapsed<=180 and advanced and firstRead(s) then
        pages=1
        if elapsed>=5 then
            local avg=get("seconds_per_page")
            put("seconds_per_page",avg and .8*avg+.2*elapsed or elapsed)
        end
    end
    -- At most three active minutes for a stationary page. A menu,
    -- lock, search, jump or close always ends the current interval.
    if elapsed>=2 or complete then
        if elapsed>180 then
            self:statsRecord(180,0,nil,started+180)
            if complete then self:statsRecord(0,0,s.path,now) end
        else
            self:statsRecord(elapsed>=2 and elapsed or 0,pages,complete and s.path or nil,now)
        end
        self:saveSoon()
    end
end

function Panel:tryResume()
    local interrupted=get("resume_pending",false)
    if interrupted then
        put("resume_pending",false)
        put("in_book",false)
        self:save()
        return
    end
    if not self.current or not get("auto_resume",true) or not get("in_book",true) then return end
    -- Only retry after a successful draw. A crash in the document engine
    -- should always leave Home reachable on the following launch.
    put("resume_pending",true)
    if not self:save() then put("resume_pending",false) return end
    local ok=pcall(self.open,self,self.current)
    if not ok or not self.session then
        if self.session then pcall(self.session.close,self.session) self.session=nil end
        self.page,self.history="home",{}
        put("in_book",false)
        put("resume_pending",false)
        self:save()
    end
end
function Panel:scan()
    if self.session then return end
    UI:unschedule(self.index)
    self:clearImages()
    self.books,self.root,self.warning=self.catalog.scan(get("root"))
    self.rows,self.slice,self.pending=nil,1,0
    local path=get("last")
    self.current=nil
    self.counts={}
    for _,b in ipairs(self.books) do
        if b.path==path then self.current=b end
        self.counts[b.category]=(self.counts[b.category] or 0)+1
        if b._pending then self.pending=self.pending+1 end
    end
    if self.pending>0 then UI:scheduleIn(.35,self.index) end
    self.progress=ratio(record(path).percent)
end
function Panel:coverBuffer(book)
    if self.session then
        if self.session.path==book.path then return self.session.doc:getCoverPageImage() end
        return
    end
    local doc=Registry:openDocument(book.path)
    if not doc then return end
    local ok,bb=pcall(function()
        if doc.loadDocument then doc:loadDocument(false) end
        return doc:getCoverPageImage()
    end)
    pcall(doc.close,doc)
    if ok then return bb end
end
function Panel:getCover(book,w,h,full)
    if not book or (not full and book.ext~="epub" and book.ext~="mobi" and book.ext~="azw3") then return end
    local key=book.path.."|"..w.."x"..h..(full and "|fill" or "")
    self.visible[key]=true
    if self.images[key]~=nil then return self.images[key] end
    self.images[key]=false
    local ok,picture=pcall(function()
        local bb=self:coverBuffer(book)
        if not bb then return end
        local options={image=bb,width=w,height=h,image_disposable=true}
        if full then
            -- Fill the display without clipping titles. Fit unusual aspect
            -- ratios inside the screen rather than distorting them heavily.
            options.stretch_limit_percentage=20
        else
            options.scale_factor=0
        end
        local img=Image:new(options)
        img:getSize()
        return img
    end)
    if ok and picture then self.images[key]=picture return picture end
end
function Panel:open(book)
    if not book then return self:library() end
    if self.session then return self:resume() end
    if lfs.attributes(book.path,"mode")~="file" then
        self:scan()
        return self:notice("Book missing","Reconnect the book over USB, then rescan.")
    end
    self:clearImages()
    UI:unschedule(self.index)
    local w,h=dim(self)
    local state=record(book.path)
    local result,s,why=pcall(self.book.open,book.path,state,w,h)
    if not result or not s then
        if self.pending>0 then UI:scheduleIn(.35,self.index) end
        return self:notice("Unable to open",result and why or "Try a different copy of this book.")
    end
    self.session,self.current=s,book
    local ok,props=pcall(function() return s.doc:getProps() end)
    if ok then self.catalog.learn(book,props) end
    put("in_book",true)
    self:rememberPlace()
    self.markDelete,self.placeBook,self.findQuery=nil,nil,nil
    self.history={}
    put("last",book.path)
    local history=get("recent",{})
    for i=#history,1,-1 do if history[i]==book.path then table.remove(history,i) end end
    table.insert(history,1,book.path)
    while #history>12 do table.remove(history) end
    put("recent",history)
    self.page="page"
    self:save()
    self:refresh("full")
end
function Panel:closeBook()
    if self.session then
        self:stopReading()
        self:rememberPlace()
        self.progress=self.session.settings.percent or 0
        put("in_book",false)
        put("resume_pending",false)
        self:save()
        self.session:close()
    end
    self.session,self.placeBook,self.leafEditor,self.findQuery=nil,nil,nil,nil
    self.history={}
    self:go("home")
    self:scan()
    self:refresh("full")
end
function Panel:resume()
    self.history={}
    self.page=self.session and "page" or "home"
    self:startReading()
    self:refresh()
end
function Panel:rememberPlace()
    local s=self.session
    if not s then return end
    local v=s.settings
    v.left,v.left_kind,v.chapter=ending(s)
end
function Panel:jump(anchor,advanced)
    if not self.session then return end
    self:stopReading(advanced)
    local ok,why=self.session:go(anchor)
    if not ok then return self:notice("Couldn’t turn page",why) end
    self:rememberPlace()
    self:resume()
    self:saveSoon()
end
function Panel:pageTurn(direction)
    local s=self.session
    if not s then return end
    if s.page+direction<1 then return self:go("reading") end
    if s.page+direction>s.pages then
        -- Explicit forward tap past the last page. Simply seeking to the
        -- end does not mark a book finished.
        self:stopReading(true,true)
        s.settings.finished=true
        self:closeBook()
        if self.current then self:go("finished") end
        return
    end
    self:jump(s.page+direction,direction==1)
    if get("full_refresh") then self:refresh("full") end
end
function Panel:finishedView(c)
    local b=self.current
    if not b then return self:home(c) end
    local following=self:nextVolume(b)
    c:icon("leaf",276,99,48)
    c:text("Book finished",28,195,544,40,true,"center",nil,true)
    c:text(b.title,30,251,540,26,false,"center")
    c:text(b.author,30,290,540,20,false,"center",c.rule)
    c:ruleAt(338)
    if following then
        c:cover(37,379,134,201,following)
        c:text("UP NEXT    /    BOOK "..following.number,197,401,365,17,true)
        c:text(following.title,197,453,365,30,true,"left",nil,true)
        c:text(following.series,197,499,365,19,false,"left",c.rule)
        c:text("Open book",197,553,280,22,true)
        c:icon("forward",335,540,26)
        c:hit(0,345,600,266,function() self:open(following) end)
    else
        c:icon("botanical",148,368,304,159)
        c:text(self.pending>0 and "Checking your library…" or "Browse library",32,573,536,22,true,"center")
        c:hit(0,346,600,263,function() self:library() end)
    end
    c:ruleAt(619)
    c:icon("back",178,653,27)
    c:text("Back to last page",217,666,280,21,false)
    c:hit(0,621,600,90,function() self:open(b) end)
    self:nav(c)
end
function Panel:findInBook(query,direction)
    if not self.session then return end
    self:stopReading()
    local ok,why=self.session:search(query,direction)
    if not ok then return self:notice("Find in book",why or "No matches.") end
    self.findQuery=query
    self:rememberPlace()
    self:resume()
    self:saveSoon()
end
function Panel:progressText()
    local s=self.session
    self:rememberPlace()
    return math.floor(100*s.page/s.pages).."%",leftText(s.settings.left,s.settings.left_kind)
end
function Panel:paintBook(c)
    local s=self.session
    local w,h=dim(self)
    local ok,why=s:draw(c.bb,0,0,w,h)
    if not ok then
        c:text(why or "Unable to draw page.",25,354,550,23,true,"center")
        self:homeControl(c,106,403,388,77)
        return
    end
    if get("resume_pending",false) then
        put("resume_pending",false)
        self:saveSoon()
    end
    self:startReading()
    if self.page=="reading" then
        c:box(0,0,600,64,c.paper)
        self:status(c)
        self:reading(c)
        return
    end
    if self.findQuery then
        c:box(0,692,600,108,c.paper)
        c:ruleAt(692)
        c:button("Previous",14,705,190,78,function() self:findInBook(self.findQuery,-1) end)
        c:button("Done",204,705,192,78,function() self.findQuery=nil self:startReading() self:refresh() end,true)
        c:button("Next",396,705,190,78,function() self:findInBook(self.findQuery,1) end)
    else
        local pct,detail=self:progressText()
        c:text(detail,28,778,437,18)
        c:text(pct,470,778,102,18,true,"right")
    end
    c:hit(0,0,600,120,function() self.findQuery=nil self:go("reading") end)
    c:hit(0,680,600,120,function() self:go("reading") end)
    c:hit(0,120,228,560,function() self:pageTurn(-1) end)
    c:hit(372,120,228,560,function() self:pageTurn(1) end)
end
end
