-- Shared shelf navigation. All coordinates are in Leaf's 600 x 800 design units.
local function save(k,v) G_reader_settings:saveSetting("leaf_"..k,v) end

local function tool(c,name,x,y,action)
    c:icon(name,x-15,y-15,31)
    c:hit(x-32,y-32,64,64,action)
end

local function chevron(c,x,y)
    c:line(x-4,y-8,x+4,y,2)
    c:line(x-4,y+8,x+4,y,2)
end

local function current(self,b)
    return self.current and self.current.path==b.path
end

local function pct(p)
    -- The saved ratio is a float. For example, 29/100 * 100 can equal 28.999…
    return math.floor(100*p+1e-8).."%"
end

-- A completed book can be reopened midway. Show that position for the
-- active book without disturbing the recorded completion in reading stats.
local function readingState(self,b)
    local p,finished=self:bookProgress(b)
    return p,finished and (p==1 or not current(self,b))
end

-- Limit the Recent filter to books still present on the device.
local function recent(self)
    local index,items={},{}
    for _,b in ipairs(self.books) do index[b.path]=b end
    local function append(path)
        if index[path] then
            items[#items+1]=index[path]
            index[path]=nil
        end
    end
    if self.current then append(self.current.path) end
    for _,path in ipairs(G_reader_settings:readSetting("leaf_recent",{})) do append(path) end
    return items
end

local function clock(c)
    local twelve=G_reader_settings:readSetting("leaf_clock12",true)
    local time=twelve and os.date("%I:%M %p"):gsub("^0","") or os.date("%H:%M")
    local digits,suffix=time:match("^(%d+:%d+)%s+(.+)$")
    local w=c:text(digits or time,30,121,310,69,false,"left",nil,true)
    if suffix then c:text(suffix,40+w,132,95,23,true) end
end

local function progressLeaf(c,p)
    local x,y,w=233,398,330
    local endx=x+w*p
    c:box(x,y,w,3,c.pale)
    c:box(x,y,w*p,3)
    c:box(endx-3,y-12,22,15,c.paper)
    c:icon("leaf",endx-4,y-16,22)
end

local function length(str)
    local _,count=str:gsub("[^\128-\191]","")
    return count
end

local function homeTitle(c,title,author)
    -- A second line for long titles keeps the cover fixed in place.
    local n=length(title)
    local top,bottom="",""
    if n>16 then
        for word in title:gmatch("%S+") do
            if top=="" then top=word
            elseif bottom=="" and length(top)+1+length(word)<=18 then top=top.." "..word
            elseif bottom=="" then bottom=word
            else bottom=bottom.." "..word end
        end
    end
    if bottom~="" then
        c:text(top,231,252,342,29,true,"left",nil,true)
        c:text(bottom,231,288,342,29,true,"left",nil,true)
        c:text(author,233,329,330,21)
    else
        c:text(title,231,263,342,n>16 and 29 or n>13 and 34 or 39,true,"left",nil,true)
        c:text(author,233,308,330,23)
    end
end

local function nowReading(self,c,book)
    c:cover(32,189,174,261,book)
    local label="NOW READING"
    if book.series and book.series~="" then
        label=book.series:upper()..(book.number and "   /   BOOK "..book.number or "")
    end
    c:text(label,233,213,335,16,true)
    homeTitle(c,book.title,book.author)
    local progress,finished=readingState(self,book)
    local chapter,eta=self:homeChapter(book)
    c:text(chapter or "Reading progress",233,373,234,20,true)
    c:text(finished and "Finished" or pct(progress),470,373,95,20,true,"right")
    progressLeaf(c,progress)
    if eta then c:text(eta,233,432,333,18,false,"left",c.rule) end
end

return function(Panel)
function Panel:nav(c)
    c:box(0,716,600,1)
    local home=self.page=="home" or self.page=="stats"
    local library=self.page=="library"
    c:text("Home",0,757,254,28,home,"center")
    c:text("Library",346,757,254,28,library,"center")
    if home or library then c:box(home and 88 or 426,778,home and 78 or 94,2) end
    c:hit(0,717,254,83,function() self:go("home") end)
    c:hit(346,717,254,83,function() self:library() end)
    if self.current then c:cover(276,723,48,70,self.current)
    else c:icon("book",283,741,34) end
    c:hit(254,717,92,83,function() self:open(self.current) end)
end

function Panel:home(c)
    clock(c)
    tool(c,"search",483,119,function() self:library() self:search() end)
    tool(c,"settings",554,119,function() self:go("settings") end)
    local book=self.current
    if book then
        nowReading(self,c,book)
    else
        local any=#self.books>0
        c:icon(any and "book" or "folder",47,283,56)
        c:text(any and "Choose a book" or "Add your first book",135,290,396,30,true,"left",nil,true)
        c:text(any and "Open Library" or "Transfer books over USB",135,337,396,21,false,"left",c.rule)
        chevron(c,553,313)
    end
    c:hit(0,166,600,317,function()
        if not book and #self.books==0 then self:go("usb") else self:open(book) end
    end)
    c:box(32,482,536,1,c.pale)
    local icons={"book","grid","page","folder","timer","stats"}
    for i,icon in ipairs(icons) do
        local col=(i-1)%2
        local x,y=32+col*284,521+math.floor((i-1)/2)*76
        local category=self.catalog.categories[i] or (i==5 and "Recent" or "Reading stats")
        if i==6 then
            for j,h in ipairs({11,21,16}) do c:box(x+3+(j-1)*9,y+11-h,5,h) end
        else c:icon(icon,x,y-14,28) end
        c:text(category,x+44,y,158,22,true)
        if i<=4 then
            local count=self.counts[category] or 0
            c:text(count,x+197,y,54,count>=10000 and 16 or 20,false,"right",c.rule)
            c:box(x,y+38,252,1,c.pale)
        else chevron(c,x+241,y) end
        c:hit(col*300,y-38,300,i>4 and 81 or 76,function()
            if i==6 then self:go("stats") else self:library(category) end
        end)
    end
    self:nav(c)
end

-- Group progress and upcoming volumes refer to the same local files as the
-- reader. Avoid inventing volume numbers from the position of a search result.
local function summary(self,g)
    local count=#g.books
    local detail=count..(count==1 and " book" or " books")
    if self.sort~="series" or g.key=="singles:" then return g.books[1],detail end
    local focus,started,lastDone
    local completeSet=count>1 and not self.query and not self.category
    local done=0
    for i,b in ipairs(g.books) do
        if tonumber(b.number)~=i then completeSet=false end
        local progress,finished=readingState(self,b)
        if current(self,b) then focus=b end
        if finished then lastDone=b done=done+1
        elseif progress>0 then started=b end
    end
    focus=focus or started or lastDone
    if not focus then return g.books[1],detail end
    local p,finished=readingState(self,focus)
    if focus.number then
        if not self.folded[g.key] then
            local nextBook=self:nextVolume(focus)
            g.upNext=nextBook and nextBook.path
        end
        local of=completeSet and " of "..count or ""
        detail="Book "..focus.number..of.."  ·  "..(finished and "Finished" or pct(p))
    elseif p>0 then
        detail=detail.."  ·  "..pct(p)
    end
    if done==count then detail=count==1 and "Finished" or count.." of "..count.." finished" end
    return focus,detail
end

local function drawGroup(self,c,g,y,h)
    local collapsed=self.folded[g.key]
    local cover,detail=summary(self,g)
    local mid=y+math.floor(h/2)
    if collapsed then
        c:cover(32,mid-27,36,54,cover)
        local w=c:text(detail,300,mid,221,18,false,"right",c.rule)
        c:text(g.title,86,mid,418-w,23,true,"left",nil,true)
        chevron(c,553,mid)
        c:box(32,y+h-1,536,1,c.pale)
    else
        local hasAuthor=g.subtitle and g.subtitle~=""
        local size=self.grid and 29 or 26
        local w=c:text(g.title,32,mid,hasAuthor and 304 or 488,size,true,"left",nil,true)
        if hasAuthor then c:text(g.subtitle,48+w,mid+2,475-w,21) end
        c:icon("down",537,mid-14,29)
    end
    c:hit(0,y,600,h,function()
        self.folded[g.key]=not self.folded[g.key] or nil
        save("folds",self.folded)
        self:saveSoon()
        self:buildPages(g.key)
        self:refresh()
    end)
end

local top,space=197,518
local foldH,headH,listH=70,58,90

-- Keep a heading with the first visible row of its group. Anchor that
-- heading after a fold, even when expanding moves it to the next page.
function Panel:buildPages(anchor)
    local books,category=self.books,self.category
    if category=="Recent" then books,category=recent(self),nil end
    local nextBook=self.sort~="series" and self.current and self.current.number and self:nextVolume(self.current)
    self.shelfNext=nextBook and nextBook.path
    local pages,used={{}},0
    local rowH,cols=self.grid and 200 or listH,self.grid and 3 or 1
    local function add(row,h)
        local p=pages[#pages]
        p[#p+1]=row
        used=used+h
    end
    local function newPage() pages[#pages+1]={} used=0 end
    for _,g in ipairs(self.catalog.groups(books,self.sort,category,self.query)) do
        local folded=self.folded[g.key]
        if used+(folded and foldH or headH+rowH)>space then newPage() end
        if anchor==g.key then self.slice=#pages end
        add({group=g},folded and foldH or headH)
        if not folded then
            for i=1,#g.books,cols do
                if used+rowH>space then newPage() add({group=g},headH) end
                local row={}
                for j=i,math.min(#g.books,i+cols-1) do row[#row+1]=g.books[j] end
                add(row,rowH)
            end
        end
    end
    self.rows=pages
    self.slice=math.max(1,math.min(self.slice,#pages))
end

local function displayState(self,b,g)
    local p,finished=readingState(self,b)
    if finished then return "Finished" end
    if p>0 or current(self,b) then return pct(p) end
    if g.upNext==b.path or self.shelfNext==b.path then return "Up next" end
    return "Unread"
end

local function gridBook(self,c,b,g,j,y,h)
    local cx=111+(j-1)*188
    local size=math.min(237,h-48)
    local width=math.floor(size*2/3)
    c:cover(cx-width/2,y,width,size,b)
    local number=(b.series and b.series~="" and b.number) and b.number.."  ·  " or ""
    local label=number..displayState(self,b,g)
    local active=current(self,b)
    c:text(label,cx-90,y+size+25,180,18,active,"center")
    if active then c:box(cx-39,y+size+43,78,3) end
    c:hit(cx-94,y,188,h,function() self:open(b) end)
end

local function listBook(self,c,b,g,y)
    c:cover(30,y+8,51,74,b)
    c:text(b.title,100,y+30,468,23,true,"left",nil,true)
    local detail=b.author
    if b.number and b.series~="" then
        detail=b.series.."  ·  "..b.number
        if self.sort=="title" or self.sort=="genre" then detail=detail.."  ·  "..b.author end
    end
    c:text(detail,100,y+61,342,18,false,"left",c.rule)
    c:text(displayState(self,b,g),446,y+61,122,18,current(self,b),"right")
    c:box(30,y+89,540,1,c.pale)
    c:hit(0,y,600,listH,function() self:open(b) end)
end

local function libraryTools(self,c)
    local filtered=self.query or self.category
    local label=self.query and ("“"..self.query.."”") or self.category or "Library"
    if filtered then
        c:icon("back",26,92,30)
        c:hit(0,70,440,64,function()
            if self.query then self:library(self.category) else self:library() end
        end)
    end
    c:text(label,filtered and 72 or 30,107,filtered and 361 or 400,filtered and 35 or 44,true,"left",nil,true)
    tool(c,"search",483,107,function() self:search() end)
    tool(c,self.grid and "list" or "grid",554,107,function()
        self.grid=not self.grid
        save("grid_v2",self.grid)
        self.slice,self.rows=1,nil
        self:refresh()
    end)
    local x={31,140,240,318}
    local bounds={0,119,224,301,397}
    for i,key in ipairs({"series","author","title","genre"}) do
        local active=self.sort==key
        local w=c:text(key:sub(1,1):upper()..key:sub(2),x[i],167,bounds[i+1]-x[i],21,active)
        if active then c:box(x[i],193,w,4) end
        c:hit(bounds[i],139,bounds[i+1]-bounds[i],58,function()
            self.sort=key
            save("sort",key)
            self.slice,self.rows=1,nil
            self:refresh()
        end)
    end
    c:box(30,196,540,1,c.rule)
    if not self.rows then self:buildPages() end
    local count=#self.rows
    if count>1 then
        if self.slice>1 then
            c:icon("back",408,154,27)
            c:hit(397,139,55,58,function() self:turn(-1) end)
        end
        local sep=count>=100 and "/" or " / "
        c:text(self.slice..sep..count,448,167,80,count>=100 and 14 or 18,false,"center")
        if self.slice<count then
            c:icon("forward",539,154,27)
            c:hit(526,139,74,58,function() self:turn(1) end)
        end
    elseif self.pending>0 and not self.session then
        c:text("Indexing…",415,167,154,16,false,"right",c.rule)
    end
end

function Panel:libraryView(c)
    libraryTools(self,c)
    local page=self.rows[self.slice]
    if #page==0 then
        local filtered=self.category or self.query
        local title=self.query and "No matches" or self.category=="Recent" and "No recent books"
            or self.category and ("No "..self.category:lower().." yet") or "No books here yet"
        c:text(title,30,344,540,30,true,"center",nil,true)
        if filtered then c:button("Show all books",116,389,368,68,function() self:library() end,true) end
        c:button("USB & book folder",116,465,368,68,function() self:go("usb") end,not filtered)
    end
    local heads,lines,folds=0,0,0
    for _,row in ipairs(page) do
        if not row.group then lines=lines+1
        elseif self.folded[row.group.key] then folds=folds+1
        else heads=heads+1 end
    end
    local header,rowH=headH,listH
    if self.grid and lines>0 then
        local available=space-folds*foldH
        header=math.min(76,math.floor((available-200*lines)/heads))
        rowH=math.min(302,math.floor((available-heads*header)/lines))
    end
    local y,g=top,nil
    for _,row in ipairs(page) do
        if row.group then
            g=row.group
            local h=self.folded[g.key] and foldH or header
            drawGroup(self,c,g,y,h)
            y=y+h
        else
            for j,b in ipairs(row) do
                if self.grid then gridBook(self,c,b,g,j,y,rowH)
                else listBook(self,c,b,g,y) end
            end
            if self.grid then c:box(32,y+rowH-1,536,1,c.pale) end
            y=y+rowH
        end
    end
    self:nav(c)
end
end
