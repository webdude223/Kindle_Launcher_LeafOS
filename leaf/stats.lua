-- Local reading totals. One row per active date, one entry per finished book.
-- The reader supplies active seconds and new pages, then saves with the position.
local weekdays={"Mon","Tue","Wed","Thu","Fri","Sat","Sun"}
local months={"January","February","March","April","May","June","July","August","September","October","November","December"}
local tabs={"Week","Month","Year","All time"}

local function data()
    return G_reader_settings:readSetting("leaf_stats") or {days={},finished={}}
end

local function dateKey(t)
    return string.format("%04d-%02d-%02d",t.year,t.month,t.day)
end

local function dayRecord(log,t)
    local key=dateKey(t)
    if not log.days[key] then
        log.days[key]={seconds=0,pages=0,books=0,weekday=(t.wday+5)%7+1}
    end
    return log.days[key]
end

local function record(self,seconds,pages,path,timestamp)
    local log=data()
    seconds=math.max(0,math.floor(seconds or 0))
    pages=math.max(0,math.floor(pages or 0))
    local finished=type(path)=="string" and path~="" and not log.finished[path]
    if seconds==0 and pages==0 and not finished then return end
    local now=timestamp or os.time()
    local today=os.date("*t",now)
    if pages>0 or finished then
        local row=dayRecord(log,today)
        row.pages=row.pages+pages
        if finished then
            log.finished[path]=dateKey(today)
            row.books=row.books+1
        end
    end
    -- An interval ending exactly at midnight belongs to the preceding day.
    -- Local calendar midnights also account for 23- or 25-hour days.
    while seconds>0 do
        local t=os.date("*t",now-1)
        local start=os.time{year=t.year,month=t.month,day=t.day,hour=0,min=0,sec=0}
        local used=math.min(seconds,math.max(1,now-start))
        local row=dayRecord(log,t)
        row.seconds=row.seconds+used
        now,seconds=now-used,seconds-used
    end
    G_reader_settings:saveSetting("leaf_stats",log)
end

local function date(y,m,d)
    return os.date("*t",os.time{year=y,month=m,day=d,hour=12})
end

local function shortDay(t)
    return months[t.month]:sub(1,3).." "..t.day
end

local function weeklyLabel(a,b)
    if a.year~=b.year then return shortDay(a)..", "..a.year.." – "..shortDay(b)..", "..b.year end
    return shortDay(a).." – "..(a.month==b.month and b.day or shortDay(b))..", "..b.year
end

-- Resolve the displayed calendar period at paint time so midnight and
-- changes to the device clock don't leave the current tab stuck on yesterday.
local function summarize(tab,offset)
    local now=os.date("*t",os.time())
    local today=dateKey(now)
    local y,m,d=now.year,now.month,now.day
    local labels,title,first,last,group
    if tab==1 then
        local mon=d-(now.wday+5)%7+offset*7
        local a,b=date(y,m,mon),date(y,m,mon+6)
        labels,title,first,last=weekdays,weeklyLabel(a,b),dateKey(a),dateKey(b)
        group=function(_,row) return row.weekday end
    elseif tab==2 then
        local a,b=date(y,m+offset,1),date(y,m+offset+1,0)
        title,first,last=months[a.month].." "..a.year,dateKey(a),dateKey(b)
        labels={}
        for i=1,b.day,7 do
            labels[#labels+1]=i==b.day and tostring(i) or i.."–"..math.min(i+6,b.day)
        end
        group=function(k) return math.ceil(tonumber(k:sub(9,10))/7) end
    elseif tab==3 then
        title=tostring(y+offset)
        first,last=title.."-01-01",title.."-12-31"
        labels={}
        for i,name in ipairs(months) do labels[i]=name:sub(1,3) end
        group=function(k) return tonumber(k:sub(6,7)) end
    else
        -- A fixed number of bars even after many years of use.
        labels,title,first,last=weekdays,"All time by weekday","",today
        group=function(_,row) return row.weekday end
    end
    local totals={seconds=0,pages=0,books=0,labels=labels,bars={},title=title,previous=false}
    for i=1,#labels do totals.bars[i]=0 end
    for key,row in pairs(data().days) do
        if key<first then
            totals.previous=true
        elseif key<=last and key<=today then
            local i=group(key,row)
            totals.bars[i]=totals.bars[i]+row.seconds
            totals.seconds=totals.seconds+row.seconds
            totals.pages=totals.pages+row.pages
            totals.books=totals.books+row.books
        end
    end
    return totals
end

local function turn(self,delta)
    local tab,offset=self.statsTab or 1,self.statsOffset or 0
    if tab==4 or (delta>0 and offset>=0) or (delta<0 and not summarize(tab,offset).previous) then return end
    self.statsOffset=offset+(delta<0 and -1 or 1)
    self:refresh()
end

local function duration(seconds,compact)
    if seconds==0 then return "0 min" end
    if seconds<60 then return compact and "<1m" or "<1 min" end
    local mins=math.floor(seconds/60)
    if compact then
        if mins<100 then return mins.."m" end
        if mins<600 then return string.format("%.1fh",mins/60) end
        return math.floor(mins/60+.5).."h"
    end
    if mins<60 then return mins.." min" end
    return math.floor(mins/60).." h"..(mins%60>0 and " "..(mins%60).." min" or "")
end

local function histogram(c,t)
    local n=#t.bars
    local step=532/n
    local width=math.min(42,step*.45)
    local size=n>7 and 15 or 17
    local peak=0
    for _,s in ipairs(t.bars) do peak=math.max(peak,s) end
    if peak==0 then c:text("No reading time recorded",30,406,540,21,false,"center",c.rule) end
    for i,seconds in ipairs(t.bars) do
        local x=34+(i-.5)*step
        if seconds>0 then
            local h=math.max(4,seconds*95/peak)
            c:box(x-width/2,474-h,width,h)
            c:text(duration(seconds,true),x-step/2,453-h,step,size,false,"center")
        else
            c:box(x-width/2,471,width,3,c.rule)
        end
        c:text(t.labels[i],x-step/2,501,step,size+1,false,"center")
    end
    c:box(36,474,528,1,c.rule)
end

local function stats(self,c)
    c:icon("back",29,92,31)
    c:text("Reading stats",78,107,488,40,true,"left",nil,true)
    c:hit(0,64,600,76,function() self:back() end)
    local tab,offset=self.statsTab or 1,self.statsOffset or 0
    local edges={0,124,244,336,600}
    for i,label in ipairs(tabs) do
        local x=edges[i]+(i==1 and 31 or 20)
        local width=c:text(label,x,167,edges[i+1]-x,21,i==tab)
        if i==tab then c:box(x,193,width,4) end
        c:hit(edges[i],140,edges[i+1]-edges[i],58,function()
            self.statsTab,self.statsOffset=i,0
            self:refresh()
        end)
    end
    c:box(30,196,540,1,c.rule)
    local t=summarize(tab,offset)
    if t.previous then
        c:icon("back",32,222,24)
        c:hit(0,198,96,72,function() self:statsTurn(-1) end)
    end
    if offset<0 and tab~=4 then
        c:icon("forward",541,222,24)
        c:hit(504,198,96,72,function() self:statsTurn(1) end)
    end
    c:text(t.title,96,235,408,20,true,"center")
    c:text(duration(t.seconds),30,307,540,54,false,"center",nil,true)
    histogram(c,t)
    local pace="—"
    if t.pages>0 and t.seconds>0 then
        local speed=math.floor(3600*t.pages/t.seconds+.5)
        pace=(speed==0 and "<1" or speed)..(speed==1 and " page" or " pages").." per hour"
    end
    local metrics={{"Pages read",t.pages},{"Average pace",pace},{"Books finished",t.books}}
    local remaining=self.remainingBookTime and self:remainingBookTime()
    if remaining then metrics[4]={"Current book",remaining} end
    local spacing=remaining and 45 or 56
    for i,line in ipairs(metrics) do
        local y=(remaining and 558 or 568)+(i-1)*spacing
        c:box(32,y-math.ceil(spacing/2),536,1,c.pale)
        c:text(line[1],32,y,188,21)
        c:text(tostring(line[2]),226,y,340,21,true,"right")
    end
    self:nav(c)
end

return function(Panel)
    Panel.statsRecord=record
    Panel.statsTurn=turn
    Panel.stats=stats
end
