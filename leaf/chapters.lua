-- Leaf owns the chapter list and each book’s saved places. Only the
-- document session resolves anchors. There are no external menu routes.
local function clean(s)
    if type(s) ~= "string" then return end
    -- Avoid shaping an entire long note for one line of preview text.
    if #s > 512 then
        local n = 513
        while n>1 and s:byte(n) >= 128 and s:byte(n) < 192 do n = n-1 end
        s = s:sub(1,n-1)
    end
    s = s:gsub("%s+", " "):match("^ *(.-) *$")
    if s ~= "" then return s end
end

local function begin(panel)
    local book = panel.session
    if panel.placeBook ~= book.settings then
        panel.placeBook = book.settings
        panel.placePages, panel.placeKey, panel.markDelete = {}, nil, nil
        panel.placePosition = nil
    end
    return book
end

local function visit(panel,book,anchor,page)
    if panel.session~=book then return end
    if anchor and book:pageFor(anchor) then
        panel:jump(anchor)
    elseif type(page)=="number" and book:pageFor(page) then
        panel:jump(page)
    else
        panel:notice("Place unavailable","This location is no longer in the book.")
    end
end

local function pager(self,c,key,total,size,initial)
    self.placePages = self.placePages or {}
    local pages = math.max(1, math.ceil(total/size))
    local page = math.min(pages,self.placePages[key] or math.ceil((initial or 1)/size))
    self.placePages[key], self.placeKey, self.placeCount = page, key, pages
    c:box(0,711,600,2)
    if page>1 then
        c:arrow(44,756,"left")
        c:text("Previous",71,756,135,21,true)
        c:hit(0,713,206,87,function() self:turnPlaces(-1) end)
    end
    if page<pages then
        c:arrow(556,756,"right")
        c:text("Next",394,756,135,21,true,"right")
        c:hit(394,713,206,87,function() self:turnPlaces(1) end)
    end
    c:button("Done",206,719,188,73,function() self:resume() end,true,23)
    return (page-1)*size+1, math.min(page*size,total), page.." / "..pages
end

local function currentIndex(toc, page)
    -- Find the first chapter on this page or the most recent earlier chapter.
    local lo, hi = 1, #toc+1
    while lo < hi do
        local mid = math.floor((lo+hi)/2)
        local n = tonumber(toc[mid].page)
        if not n then return end
        if n < page then lo=mid+1 else hi=mid end
    end
    if toc[lo] and tonumber(toc[lo].page)==page then return lo end
    if lo>1 then return lo-1 end
end

local function contents(self,c)
    self:heading(c,"Table of contents")
    local book = begin(self)
    local rows = book:getToc()
    if type(rows)~="table" or #rows==0 then
        self.placeKey = nil
        c:text("No chapters listed",30,348,540,31,true,"center",nil,true)
        c:button("Return to book",66,422,468,78,function() self:resume() end,true,22)
        return
    end
    local active = currentIndex(rows,book.page)
    if self.placePosition~=book.page then
        self.placePages.chapters, self.placePosition = nil,book.page
    end
    local first,last,counter = pager(self,c,"chapters",#rows,6,active)
    c:text(clean(book.title) or "Chapters",31,190,390,21,true)
    c:text(counter,430,190,139,18,false,"right")
    c:ruleAt(222)
    for i=first,last do
        local item = rows[i]
        local y = 223+(i-first)*81
        local indent = math.max(0,math.min(3,(tonumber(item.depth) or 1)-1))*17
        local selected = (i==active)
        if selected then
            c:box(26,y+3,548,74,c.pale)
            c:box(26,y+3,5,74)
        end
        local label = clean(item.title) or clean(item.text) or ("Section "..i)
        c:text(i..".",36,y+40,60,18,selected,"center")
        c:text(label,101+indent,y+40,368-indent,23,selected,"left",nil,true)
        c:text(item.mandatory or item.page or "",476,y+40,81,20,selected,"right")
        c:hit(0,y,600,80,function()
            local xp = book.rolling and clean(item.xpointer) and item.xpointer
            visit(self,book,xp,tonumber(item.page))
        end)
        if i<last then c:ruleAt(y+80) end
    end
end

local function saved(self,c)
    self:heading(c,"Saved places")
    local book = begin(self)
    local store = book.settings
    local notes = self.markTab=="notes"
    local key = notes and "notes" or "bookmarks"
    store.notes,store.bookmarks = store.notes or {},store.bookmarks or {}
    local items = store[key]
    local first,last,counter = pager(self,c,key,#items,5)
    for i,tab in ipairs({"bookmarks","notes"}) do
        local title = i==1 and "Bookmarks" or "Notes"
        c:button(title.."  "..#store[tab],26+(i-1)*274,158,274,68,function()
            self.markTab,self.markDelete = tab,nil
            self:refresh()
        end,tab==key,21)
    end
    local function keep()
        self.markDelete=nil
        self:refresh()
    end
    local function commit()
        self.markDelete=nil
        self:save()
        self:refresh()
    end
    local function addOrEdit(index)
        local item = index and items[index]
        local page,anchor = book.page,book:anchor()
        local function apply(text)
            if self.session~=book or items~=store[key] then return end
            if item then
                if items[index]~=item then return end
                item.text=text
            else
                table.insert(items,1,{anchor=anchor,page=page,text=text})
                self.placePages[key]=1
            end
            commit()
        end
        if notes then
            self:askText(item and "Edit note" or "Add a note",item and item.text or "",function(text)
                if text and text:find("%S") then apply(text) end
            end,"Save note")
        else
            -- Select the existing bookmark instead of adding duplicates.
            for i,v in ipairs(items) do
                if v.anchor==anchor then
                    self.placePages[key]=math.ceil(i/5)
                    self.markDelete={item=v,index=i,source=items}
                    return self:refresh()
                end
            end
            local rows = book:getToc() or {}
            local active = currentIndex(rows,page)
            apply(active and clean(rows[active].title) or "Bookmark")
        end
    end
    local target = self.markDelete
    if target and (target.source~=items or items[target.index]~=target.item) then
        target,self.markDelete=nil,nil
    end
    if target then
        c:button("Keep",26,231,206,74,keep,false,21)
        c:button(notes and "Remove note" or "Remove bookmark",233,231,341,74,function()
            if self.session==book and items==store[key] and items[target.index]==target.item
                and self.markDelete==target then
                table.remove(items,target.index)
                return commit()
            end
            keep()
        end,true,20)
    else
        c:button(notes and "Add a note" or "Bookmark this page",26,230,396,74,function()
            addOrEdit()
        end,false,21)
        c:text(counter,430,267,139,18,false,"right")
    end
    c:ruleAt(305)
    if #items==0 then
        c:text(notes and "No notes yet" or "No bookmarks yet",30,460,540,30,true,"center",nil,true)
        c:text(notes and "Save a thought on the page you’re reading." or "Bookmark this page to return to it later.",30,512,540,21,false,"center")
    end
    for i=first,last do
        local item = items[i]
        local page = (item.anchor and book:pageFor(item.anchor)) or item.page
        local y = 306+(i-first)*81
        local endX = notes and 402 or 492
        if target and target.item==item then c:box(26,y+2,548,76,c.pale) end
        c:text(clean(item.text) or (notes and "Note" or "Bookmark"),38,y+24,endX-51,22,false,"left",nil,true)
        c:text(page and "Page "..page or "Saved place",38,y+55,endX-51,17,false,"left",c.rule)
        c:hit(0,y,endX,80,function()
            self.markDelete=nil
            visit(self,book,item.anchor,item.page)
        end)
        if notes then
            c:icon("pen",434,y+27,26)
            c:hit(402,y,90,80,function() self.markDelete=nil addOrEdit(i) end)
        end
        c:icon("trash",519,y+27,26)
        c:hit(492,y,108,80,function()
            self.markDelete={item=item,index=i,source=items}
            self:refresh()
        end)
        if i<last then c:ruleAt(y+80) end
    end
end

return function(Panel)
    Panel.chapters, Panel.marks = contents, saved
    function Panel:turnPlaces(delta)
        if not self.placeKey then return end
        local key = self.placeKey
        self.placePages[key]=math.max(1,math.min(self.placeCount,self.placePages[key]+delta))
        self.markDelete=nil
        self:refresh()
    end
end
