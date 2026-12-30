-- Leaf's renderer boundary. There is no window, event loop or menu here.
-- The caller owns the saved state table and flushes it with Leaf settings.
local Registry = require("document/documentregistry")
local Book = {}
Book.__index = Book

local function int(n, low, high)
    return math.max(low, math.min(high, math.floor(n + .5)))
end

local function optional(obj, method, ...)
    if obj and type(obj[method]) == "function" then
        local ok, result = pcall(obj[method], obj, ...)
        if ok then return result end
    end
end

-- Register the packaged reading faces only in this application process.
local preferred
local function face(doc)
    if preferred then return preferred end
    preferred = doc.default_font or "Noto Serif"
    local engine = optional(doc, "engineInit")
    if engine and engine.getFontFaces and engine.registerFont then
        local function registered()
            for _, name in ipairs(engine.getFontFaces()) do
                if name == "Lora" then return true end
            end
        end
        if not registered() then
            local src = debug and debug.getinfo and debug.getinfo(1, "S").source or ""
            local path = (src:match("^@(.*/)") or "./leaf/") .. "fonts/"
            for _, style in ipairs({"400Regular", "700Bold"}) do
                pcall(engine.registerFont, path .. "Lora_" .. style .. ".ttf")
            end
        end
        if registered() then preferred = "Lora" end
    end
    return preferred
end

local function pageCount(doc)
    local n = tonumber(doc:getPageCount())
    assert(n and n >= 1, "Empty document")
    return n
end

function Book:pageFor(anchor)
    if not self.doc then return end
    local n = anchor
    if type(anchor)=="string" and self.rolling and anchor~="" then
        if optional(self.doc,"isXPointerInDocument",anchor)==false then return end
        n=optional(self.doc,"getPageFromXPointer",anchor)
    end
    if type(n)=="number" and n>=1 and n<=self.pages then return math.floor(n) end
end

function Book:anchor()
    return self.settings.xpointer or self.page
end

function Book:go(target)
    if not self.doc then return nil,"Book closed." end
    local page = type(target)=="number" and int(target,1,self.pages) or self:pageFor(target)
    if not page then return nil,"That place is no longer available." end
    local xp
    if self.rolling then
        if not pcall(self.doc.gotoPage,self.doc,page) then return nil,"Cannot open this page." end
        -- Retain the exact anchor across repeated font changes. Substituting
        -- the start of the new page each time would cause reading drift.
        xp = type(target)=="string" and target or optional(self.doc,"getXPointer")
        if type(xp)~="string" or xp=="" then xp=nil end
    end
    self.page=page
    self.settings.xpointer=xp
    self.settings.page,self.settings.pages=page,self.pages
    self.settings.percent=page/self.pages
    return true
end

local function layout(self,w,h)
    local doc=self.doc
    self.width,self.height=w,h
    local scale=math.min(w/600,h/750)
    local margin=math.floor(30*scale+.5)
    local vertical=math.floor(16*scale+.5)
    doc:setViewDimen{w=w,h=h}
    doc:setPageMargins(margin,vertical,margin,vertical)
    doc:setFontSize(math.max(10,math.floor(self.size*scale+.5)))
    doc:setInterlineSpacePercent(self.line_spacing)
end

local function reflow(self,w,h)
    local anchor,oldPage=self:anchor(),self.page
    layout(self,w,h)
    self.doc:render()
    self.pages=pageCount(self.doc)
    self.toc=nil
    if not self:go(anchor) then assert(self:go(oldPage)) end
end

local function change(self,key,value)
    if not self.doc or not self.rolling then return nil,"This page has a fixed layout." end
    if value==self[key] then return true end
    local prev=self[key]
    self[key]=value
    if not pcall(reflow,self,self.width,self.height) then
        self[key]=prev
        pcall(reflow,self,self.width,self.height)
        return nil,"Cannot adjust this text."
    end
    self.settings.font_size,self.settings.line_spacing=self.size,self.line_spacing
    return true
end

function Book:changeSize(delta)
    return change(self,"size",int(self.size+delta,14,56))
end

function Book:spacing(value)
    return change(self,"line_spacing",int(value,70,200))
end

local function draw(self,bb,x,y,w,h)
    local doc=self.doc
    if self.rolling then
        if w~=self.width or h~=self.height then reflow(self,w,h) end
        doc:drawCurrentViewByPage(bb,x,y,{w=w,h=h},self.page)
    else
        local native=doc:getNativePageDimensions(self.page)
        assert(native.w>0 and native.h>0,"Invalid page size")
        local zoom=math.min(w/native.w,h/native.h)
        local rect=doc:getPageDimensions(self.page,zoom,0)
        rect.w,rect.h=math.min(rect.w,w),math.min(rect.h,h)
        local dx,dy=math.floor((w-rect.w)/2),math.floor((h-rect.h)/2)
        doc:drawPage(bb,x+dx,y+dy,rect,self.page,zoom,0,1,1)
    end
end

function Book:draw(bb,x,y,w,h)
    if not self.doc then return nil,"Book closed." end
    w,h=math.floor(w or self.width),math.floor(h or self.height)
    if w<1 or h<1 then return nil,"Page area too small." end
    if not pcall(draw,self,bb,math.floor(x or 0),math.floor(y or 0),w,h) then
        return nil,"This page could not be drawn."
    end
    return true
end

function Book:getToc()
    if not self.doc then return {} end
    if self.toc then return self.toc end
    local rows=optional(self.doc,"getToc") or {}
    self.toc={}
    for _,row in ipairs(rows) do
        local n=self:pageFor(tonumber(row.page)) or self:pageFor(row.xpointer)
        if n then
            self.toc[#self.toc+1]={page=n,title=row.title or row.text or "",
                depth=row.depth or 1,xpointer=row.xpointer}
        end
    end
    return self.toc
end

-- The two engines use different search result shapes. A fresh query
-- includes this page, repeating it starts on the adjacent page.
function Book:search(query,direction)
    if not self.doc or type(query)~="string" or not query:find("%S") then
        return nil,"Enter some text to find."
    end
    local reverse=direction==-1 or direction=="backward" or direction=="prev"
    local origin=(query==self.lastQuery and self.page==self.lastHit) and 1 or 0
    local function seek(where)
        local hits=optional(self.doc,"findText",query,where,reverse and 1 or 0,true,self.page,false,512,0)
        if type(hits)~="table" then return end
        if hits.page then return self:pageFor(hits.page) end
        for _,hit in ipairs(hits) do
            for _,key in ipairs({"start","end"}) do
                local target=hit[key]
                local n=self:pageFor(target)
                if n and (where==-1 or (reverse and n<=self.page-where)
                        or (not reverse and n>=self.page+where)) then return target end
            end
        end
    end
    local target=seek(origin) or seek(-1)
    if not target then return nil,"No other matches." end
    local ok,msg=self:go(target)
    if ok then self.lastQuery,self.lastHit=query,self.page end
    return ok,msg
end

function Book:close()
    if self.doc then
        local doc=self.doc
        self.doc,self.document,self.toc=nil,nil,nil
        if not pcall(doc.close,doc) then return nil,"Could not finish closing this book." end
    end
    return true
end

local function initialize(self)
    local doc,settings=self.doc,self.settings
    self.rolling=not doc.info.has_pages
    if self.rolling then
        doc:setupDefaultView()
        if doc.requestDomVersion and doc.getLatestDomVersion then
            local current=doc:getLatestDomVersion()
            self.dom=math.min(tonumber(settings.dom_version) or current,current)
            doc:requestDomVersion(self.dom)
        end
        doc:setViewMode("page")
        doc:setVisiblePageCount(1)
        doc:setStatusLineProp(1) -- CRengine uses 1 to hide the native header.
        if doc.default_css then doc:setStyleSheet(doc.default_css) end
        doc:setFontFace(face(doc))
        layout(self,self.width,self.height)
        assert(doc:loadDocument(),"Document not readable")
        doc:render()
    elseif doc.configurable then
        doc.configurable.text_wrap=0
    end
    self.pages=pageCount(doc)
    local meta=optional(doc,"getProps") or {}
    self.title=meta.title or self.path:match("([^/]+)$")
    self.author=meta.authors or meta.author or ""
    if not (self.rolling and settings.xpointer and self:go(settings.xpointer)) then
        assert(self:go(tonumber(settings.page) or 1))
    end
    if self.rolling then
        settings.dom_version=self.dom
        settings.font_size,settings.line_spacing=self.size,self.line_spacing
    end
end

function Book.open(path,settings,width,height)
    if type(path)~="string" or path=="" then return nil,"Select a book first." end
    width,height=math.floor(tonumber(width) or 0),math.floor(tonumber(height) or 0)
    if width<1 or height<1 then return nil,"Page area too small." end
    settings=settings or {}
    local ok,doc=pcall(Registry.openDocument,Registry,path)
    if not ok or not doc then return nil,"This file could not be opened." end
    local self=setmetatable({
        doc=doc,document=doc,path=path,settings=settings,width=width,height=height,
        size=int(tonumber(settings.font_size) or 24,14,56),
        line_spacing=int(tonumber(settings.line_spacing) or 110,70,200),
    },Book)
    if doc.is_locked then
        self:close()
        return nil,"This book requires a password."
    end
    if not pcall(initialize,self) then
        self:close()
        return nil,"This book could not be displayed."
    end
    return self
end

return Book
