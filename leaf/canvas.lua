-- The layout uses 600 x 800 units. Fit it to the display without enlarging
-- the symbols relative to the tap areas. Text is drawn by KOReader itself.
local BB = require("ffi/blitbuffer")
local Font = require("ui/font")
local Text = require("ui/widget/textwidget")
local Screen = require("device").screen
local Canvas = { ink = BB.COLOR_BLACK, paper = BB.COLOR_WHITE, rule = BB.COLOR_DARK_GRAY, pale = BB.COLOR_LIGHT_GRAY }
Canvas.__index = Canvas
local function r(x) return math.floor(x + .5) end

function Canvas.new(panel, bb, x, y)
    local w, h = panel.dimen.w, panel.dimen.h
    local s = math.min(w/600, h/800)
    local c = setmetatable({ bb=bb, panel=panel, s=s, ox=x+r((w-600*s)/2), oy=y+r((h-800*s)/2) }, Canvas)
    panel.transform = { c.ox, c.oy, s }
    panel.hits = {}
    if panel.covers_fullscreen then bb:paintRect(x,y,w,h,c.paper) end
    local path=panel.path
    if not path:match("^/") and not path:match("^%./") then path="./"..path end
    c.base=path
    return c
end
function Canvas:box(x,y,w,h,color,border)
    if w <= 0 or h <= 0 then return end
    local a,b = self.ox+r(x*self.s), self.oy+r(y*self.s)
    local pw,ph = math.max(1,r(w*self.s)), math.max(1,r(h*self.s))
    if border then
        self.bb:paintBorder(a,b,pw,ph,math.max(1,r(border*self.s)),color or self.ink)
    else
        self.bb:paintRect(a,b,pw,ph,color or self.ink)
    end
end
function Canvas:dot(x,y,radius,color)
    local sz = r(radius*self.s)
    self.bb:paintCircle(self.ox+r(x*self.s),self.oy+r(y*self.s),sz,color or self.ink,sz)
end
function Canvas:ruleAt(y) self:box(28,y,544,1,self.rule) end
function Canvas:hit(x,y,w,h,callback)
    if callback then table.insert(self.panel.hits, {x,y,w,h,callback}) end
end
function Canvas:text(str,x,mid,w,size,bold,align,fg,serif)
    if w <= 1 then return 0 end
    local pts=math.max(7,r(size*self.s*100/Screen:scaleBySize(100)))
    local path=self.base.."/fonts/"..(serif and "Lora" or "DMSans")..(bold and "_700Bold.ttf" or "_400Regular.ttf")
    local ok,face=pcall(Font.getFace,Font,path,pts)
    if not ok or not face then face=Font:getFace(bold and "tfont" or "cfont",pts) end
    local label = Text:new{ text=tostring(str or ""):gsub("[%c]+"," "), face=face, max_width=r(w*self.s), fgcolor=fg or self.ink }
    local d = label:getSize()
    local dx = (align=="center" and .5 or align=="right" and 1 or 0) * (w*self.s-d.w)
    label:paintTo(self.bb,self.ox+r(x*self.s+dx),self.oy+r(mid*self.s-d.h/2))
    label:free()
    return d.w/self.s
end
function Canvas:icon(name,x,y,w,h)
    local ok=pcall(function()
        local image=require("ui/widget/imagewidget"):new{
            file=self.base.."/icons/"..name..".svg",
            width=r(w*self.s),height=r((h or w)*self.s),alpha=true,is_icon=true,
        }
        image:paintTo(self.bb,self.ox+r(x*self.s),self.oy+r(y*self.s))
        image:free()
    end)
    if not ok then
        if name=="leaf" then self:leaf(x,y,w)
        else self:text(name:sub(1,1):upper(),x,y+w/2,w,w*.65,true,"center") end
    end
end
function Canvas:button(label,x,y,w,h,action,selected,size)
    if selected then self:box(x+3,y+4,w-6,h-8) end
    self:text(label,x+7,y+h/2,w-14,size or 21,true,"center",selected and self.paper or self.ink)
    self:hit(x,y,w,h,action)
end
function Canvas:line(x1,y1,x2,y2,t,col)
    local n = math.ceil(math.max(math.abs(x2-x1),math.abs(y2-y1))*self.s)
    for i=0,n do
        local u=i/math.max(1,n)
        self:box(x1+u*(x2-x1)-t/2,y1+u*(y2-y1)-t/2,t,t,col)
    end
end
function Canvas:arrow(x,y,direction)
    if direction=="left" or direction=="right" then
        local k=direction=="left" and -1 or 1
        for i=-1,1,2 do self:line(x-k*5,y+i*10,x+k*5,y,3) end
    else
        local k=direction=="up" and -1 or 1
        for i=-1,1,2 do self:line(x+i*11,y-k*5,x,y+k*5,3) end
    end
end
-- Single leaf, rendered directly into the monochrome framebuffer.
function Canvas:leaf(x,y,w,ink,bg)
    local n=math.ceil(w*self.s)
    for i=0,n-1 do
        local u=i/n
        local a=1-math.sqrt(1-(u-1)^2)
        local b=math.sqrt(1-u^2)
        self:box(x+w*a,y+i/self.s,w*(b-a),1/self.s,ink)
    end
    self:line(x+.10*w,y+.9*w,x+.74*w,y+.26*w,.085*w,bg or self.paper)
    self:line(x-.05*w,y+1.05*w,x+.095*w,y+.905*w,.065*w,ink)
end
function Canvas:cover(x,y,w,h,book)
    local image = self.panel:getCover(book,r(w*self.s),r(h*self.s))
    if image then
        local d=image:getSize()
        image:paintTo(self.bb,self.ox+r((x+w/2)*self.s-d.w/2),self.oy+r((y+h/2)*self.s-d.h/2))
    else
        self:box(x,y,w,h,self.ink,1)
        self:box(x+3,y+3,w-6,h-6,self.rule,1)
        if book and w>55 then
            local title=book.title or "Leaf"
            local lines,words={},{}
            for word in title:gmatch("%S+") do
                if #words>0 and #table.concat(words," ")+#word>10 and #lines<2 then
                    lines[#lines+1]=table.concat(words," ") words={}
                end
                words[#words+1]=word
            end
            lines[#lines+1]=table.concat(words," ")
            for i,word in ipairs(lines) do
                self:text(word,x+5,y+h*(.23+(i-1-(#lines-1)/2)*.095),w-10,w*.116,true,"center",nil,true)
            end
            self:icon("botanical",x+w*.135,y+h*.42,w*.73,w*.38)
            self:text(book.author,x+6,y+h*.84,w-12,w*.081,false,"center")
        else self:icon("leaf",x+w*.24,y+h*.33,w*.52) end
    end
end

return Canvas
