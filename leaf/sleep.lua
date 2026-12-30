-- Leaf sleep screens. Pick art only once per suspend, before saving preferences.
local Image=require("ui/widget/imagewidget")
local lfs=require("libs/libkoreader-lfs")
local function get(k,d) return G_reader_settings:readSetting("leaf_"..k,d) end
local function put(k,v) G_reader_settings:saveSetting("leaf_"..k,v) end
local modes={
    {"cover","Book cover","book"},
    {"botanical","Botanical art","botanical"},
    {"personal","Personal image","folder"},
    {"clock","Clock","timer"},
    {"logo","Leaf logo","leaf"},
}
local plates={"fern.png","oak.png","poppy.png"}
local function selected()
    local mode=get("sleep_mode")
    if mode==nil then return get("sleep_cover",true) and "cover" or "logo" end
    for _,row in ipairs(modes) do if mode==row[1] then return mode end end
    return "logo"
end

local function listImages(folder)
    local names={}
    local attrs=lfs.symlinkattributes or lfs.attributes
    for file in lfs.dir(folder) do
        local ext=file:lower():match("%.([a-z]+)$")
        if (ext=="jpg" or ext=="jpeg" or ext=="png") and not file:match("^%.") then
            local a=attrs(folder.."/"..file)
            if a and a.mode=="file" and a.size>0 then names[#names+1]=file end
        end
    end
    table.sort(names)
    return names
end

local function choices(self,mode)
    if mode=="botanical" then return plates end
    -- A missing or unreadable USB folder must not interfere with suspend.
    local ok,items=pcall(listImages,self.path.."/art")
    return ok and items or {}
end

local function indexOf(items,key)
    if not key or key=="" then return 0 end
    for i,name in ipairs(items) do if name==key then return i end end
    -- A previously chosen photo is gone. Do not silently select another.
    return nil
end

local function beginSleep(self)
    self.sleepTime=os.time()
    self.sleepArt=nil
    local mode=selected()
    if mode~="personal" and mode~="botanical" then return end
    local items=choices(self,mode)
    if #items==0 then return end
    local key="sleep_"..mode
    local pos=indexOf(items,get(key))
    if not pos then return end
    if pos==0 then
        pos=(indexOf(items,get(key.."_last")) or 0)%#items+1
        put(key.."_last",items[pos])
    end
    self.sleepArt=self.path..(mode=="personal" and "/art/" or "/botanical/")..items[pos]
end

local function loadArt(path,mode,w,h)
    local options={width=w,height=h,file_do_cache=false}
    if mode=="personal" then
        -- Use the decoder directly to catch invalid photos without a checkerboard.
        options.image=require("ui/renderimage"):renderImageFile(path,false)
        if not options.image then return end
        options.alpha=true
        options.image_disposable=true
        options.stretch_limit_percentage=12
    else
        local f=io.open(path,"rb")
        if not f then return end
        local head=f:read(8)
        f:close()
        if head~="\137PNG\r\n\26\n" then return end
        options.file=path
    end
    return Image:new(options)
end

local function art(self,mode,w,h)
    if not self.sleepArt then return end
    local key="sleep|"..self.sleepArt.."|"..w.."x"..h
    self.visible[key]=true
    if self.images[key]==nil then
        local ok,image=pcall(loadArt,self.sleepArt,mode,w,h)
        self.images[key]=(ok and image) or false
    end
    return self.images[key]
end

local function sleepView(self,c,x,y)
    local mode=selected()
    if mode=="clock" then
        local when=self.sleepTime or os.time()
        local clock=get("clock12",true) and os.date("%I:%M %p",when):gsub("^0","") or os.date("%H:%M",when)
        c:icon("leaf",275,232,50)
        c:text("Asleep since",24,339,552,24,false,"center")
        c:text(clock,20,416,560,86,false,"center",nil,true)
        c:text(os.date("%A, %B %d",when):gsub(" 0"," "),24,499,552,21,false,"center",c.rule)
        return
    end
    local w,h=self.dimen.w,self.dimen.h
    local book=mode=="cover" and self.current
    local picture
    if book then picture=self:getCover(book,w,h,true)
    elseif mode=="botanical" or mode=="personal" then picture=art(self,mode,w,h) end
    if picture then
        if pcall(picture.paintTo,picture,c.bb,x,y) then return end
        c.bb:paintRect(x,y,w,h,c.paper)
    end
    if book then
        c:text(book.title or "Leaf",24,196,552,48,true,"center",nil,true)
        c:icon("botanical",60,284,480,250)
        c:text(book.author or "",30,633,540,31,false,"center")
    else
        c:icon("leaf",210,260,180)
        c:text("Leaf",10,514,580,55,true,"center",nil,true)
    end
end

local function picker(self,c,mode)
    local items=choices(self,mode)
    if #items==0 then
        c:text("Add a JPG or PNG over USB",24,612,552,22,true,"center")
        c:text("Kindle  /  leaf  /  art",24,652,552,20,false,"center",c.rule)
        return
    end
    local key="sleep_"..mode
    local index=indexOf(items,get(key))
    local label="Image unavailable"
    if index==0 then label="Rotate each sleep"
    elseif index then
        label=items[index]
        if mode=="botanical" then label=label:gsub("%.png$",""):gsub("^.",string.upper) end
    end
    c:text(label,107,622,386,23,true,"center")
    local detail
    if mode=="personal" then detail="Kindle  /  leaf  /  art"
    else detail="Fern, Oak and Poppy" end
    c:text(detail,40,660,520,18,false,"center",c.rule)
    local function change(step)
        local nextIndex=((index or 0)+step)%(#items+1)
        put(key,items[nextIndex] or "")
        self:save()
        self:refresh()
    end
    c:icon("back",42,614,30)
    c:icon("forward",528,614,30)
    c:hit(0,571,105,119,function() change(-1) end)
    c:hit(495,571,105,119,function() change(1) end)
end

-- The full botanical illustration is too fine to read at this size.
local function flower(c,x,y)
    for pass=1,2 do
        for petal=0,4 do
            local a=petal*2*math.pi/5
            c:dot(x+7*math.sin(a),y-7*math.cos(a),pass==1 and 6 or 4,pass==1 and c.ink or c.paper)
        end
        c:dot(x,y,pass==1 and 7 or 6,pass==1 and c.ink or c.paper)
    end
    c:dot(x,y,2.5,c.ink)
end

local function sleepSettings(self,c)
    self:heading(c,"Sleep screen")
    local mode=selected()
    for i,row in ipairs(modes) do
        local y=198+82*(i-1)
        local key=row[1]
        local chosen=key==mode
        if key=="botanical" then flower(c,45,y)
        else c:icon(row[3],31,y-14,28) end
        c:text(row[2],79,y,395,23,chosen)
        c:dot(545,y,14)
        c:dot(545,y,12,c.paper)
        if chosen then c:dot(545,y,8) end
        c:hit(0,y-41,600,82,function()
            put("sleep_mode",key)
            put("sleep_cover",key=="cover")
            self:save()
            self:refresh()
        end)
        c:box(30,y+40,540,1,c.pale)
    end
    if mode=="botanical" or mode=="personal" then picker(self,c,mode)
    else
        local label=mode=="clock" and "Shows the time Leaf went to sleep."
            or mode=="cover" and "Shows your current book while asleep."
            or "Keeps your reading private."
        c:text(label,25,631,550,21,false,"center",c.rule)
    end
    c:button("Done",27,710,546,78,function() self:back() end,true)
end

return function(Panel)
    Panel.beginSleep=beginSleep
    Panel.sleepView=sleepView
    Panel.sleepSettings=sleepSettings
end
