-- These controls are drawn directly over the current page.
local function homeControl(self,c,x,y,w,h)
    local left,mid=x+(w-128)/2,y+h/2
    c:icon("back",left,mid-13,26)
    c:text("Go home",left+33,mid,107,21,false)
    c:hit(x,y,w,h,function() self:closeBook() end)
end

local function reading(self,c)
    c:box(0,64,600,102,c.paper)
    self:homeControl(c,0,64,160,100)
    c:box(159,82,1,64,c.rule)
    local function tool(i,icon,title,action)
        local x=165+71*(i-1)
        if icon then c:icon(icon,x+22,86,27)
        else c:text("Aa",x,99,71,26,true,"center",nil,true) end
        c:text(title,x,136,71,15,false,"center")
        c:hit(x,64,71,101,action)
    end
    local function places(tab)
        self.markTab,self.markDelete=tab,nil
        self:go("marks")
    end
    tool(1,nil,"Type",function() self:go("type") end)
    tool(2,"list","Chapters",function() self:go("chapters") end)
    tool(3,"bookmark","Marks",function() places("bookmarks") end)
    tool(4,"pen","Notes",function() places("notes") end)
    tool(5,"search","Search",function()
        self:askText("Find in book",self.session.lastQuery or "",function(query)
            if query~="" then self:findInBook(query,1) end
        end)
    end)
    tool(6,"zones","Zones",function() self:go("zones") end)
    c:box(0,164,600,2)
    local footer=688
    c:hit(0,166,600,footer-166,function() self:resume() end)
    c:box(0,footer,600,800-footer,c.paper)
    c:box(0,footer,600,2)
    local page,count = self.session.page,self.session.pages
    local percent,eta = self:progressText()
    local details = percent.." read"
    if eta and eta~="" then details=details.." · "..eta end
    c:text(details,25,footer+32,354,18,true)
    if page and count and count>0 then
        local ratio=math.max(0,math.min(1,(page-1)/math.max(1,count-1)))
        c:text("Page "..page.." of "..count,388,footer+32,187,18,false,"right")
        c:box(36,footer+75,528,4,c.pale)
        c:box(36,footer+75,528*ratio,4)
        c:dot(36+528*ratio,footer+77,15)
        if count>1 then
            c:hit(14,footer+50,572,57,function(x)
                local target=math.floor(math.max(0,math.min(1,(x-36)/528))*(count-1)+1.5)
                self:jump(target)
            end)
        end
    else c:ruleAt(footer+80) end
end

local function typePanel(self,c)
    self:heading(c,"Reading options")
    local book=self.session
    if book.rolling then
        local function adjust(y,label,value,action,min,max,suffix)
            c:text(label,30,y,244,23,true)
            c:text(value..(suffix or ""),378,y,104,23,true,"center")
            for i,k in ipairs({-1,1}) do
                local x=i==1 and 278 or 480
                local enabled=(k<0 and value>min) or (k>0 and value<max)
                local ink=enabled and c.ink or c.pale
                c:box(x,y-35,90,70,ink,2)
                c:box(x+32,y-1,26,3,ink)
                if k>0 then c:box(x+44,y-13,3,26,ink) end
                if enabled then
                    c:hit(x-6,y-51,102,102,function()
                        local ok,err=action(k)
                        if not ok then
                            return self:notice("Reading options",err or "Could not adjust the text.")
                        end
                        self:save()
                        self:refresh()
                    end)
                end
            end
            c:ruleAt(y+65)
        end
        adjust(223,"Font size",book.size,function(k) return book:changeSize(k) end,14,56)
        adjust(354,"Line spacing",book.line_spacing,function(k)
            return book:spacing(book.line_spacing+10*k)
        end,70,200,"%")
    else
        c:icon("page",270,195,60)
        c:text("Fixed page layout",28,296,544,26,true,"center",nil,true)
        c:text("This book has a fixed type size and spacing.",28,346,544,21,false,"center")
        c:ruleAt(419)
    end
    local function option(y,icon,title,action)
        c:icon(icon,32,y-14,28)
        c:text(title,83,y,440,22)
        c:arrow(550,y,"right")
        c:hit(0,y-44,600,88,action)
        c:ruleAt(y+44)
    end
    option(464,"list","Table of contents",function() self:go("chapters") end)
    option(553,"bookmark","Bookmarks and notes",function()
        self.markTab,self.markDelete="bookmarks",nil
        self:go("marks")
    end)
    option(642,"zones","Show tap zones",function() self:go("zones") end)
    c:button("Done",24,710,552,75,function() self:resume() end,true,22)
end

local function zonesView(self,c)
    self:heading(c,"Tap zones")
    c:box(27,177,546,485,c.ink,2)
    c:box(27,177,546,73)
    c:text("Tap for reading tools and Home",35,214,530,22,true,"center",c.paper)
    c:box(27,589,546,2)
    for _,x in ipairs({234,366}) do c:box(x,250,1,339,c.rule) end
    c:arrow(128,384,"left")
    c:arrow(470,384,"right")
    c:text("Previous",29,442,199,23,true,"center")
    c:text("page",29,473,199,21,false,"center")
    c:text("Next",372,442,198,23,true,"center")
    c:text("page",372,473,198,21,false,"center")
    c:icon("leaf",280,364,40)
    c:text("No page",232,442,135,19,false,"center")
    c:text("turn",232,473,135,19,false,"center")
    c:text("Tap for reading controls",32,625,536,22,true,"center")
    c:button("Back",24,700,552,83,function() self:back() end,true,22)
    c:hit(27,177,546,485,function() self:back() end)
end

return function(Panel)
    Panel.homeControl=homeControl
    Panel.reading=reading
    Panel.typePanel=typePanel
    Panel.zonesView=zonesView
end
