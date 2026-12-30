-- A single-line search editor. Keep transient input separate from the applied
-- search so Back and Cancel always leave the previous results intact.
local letters = { "qwertyuiop", "asdfghjkl", "zxcvbnm" }
local symbols = { "1234567890", "-/:;()$&@", "?!#%+_=" }
local chars = "[%z\1-\127\194-\244][\128-\191]*"

local function split(text)
    local out = {}
    for glyph in tostring(text or ""):gsub("%c"," "):gmatch(chars) do
        out[#out+1] = glyph
    end
    return out
end

local function insert(panel, state, text)
    for _, glyph in ipairs(split(text)) do state.input[#state.input+1] = glyph end
    state.upper = false
    panel:refresh()
end

local function finish(panel, state, apply)
    if panel.page ~= "keyboard" or panel.leafEditor ~= state then return end
    panel.leafEditor = nil
    panel:back()
    if apply then
        local query = table.concat(state.input):match("^%s*(.-)%s*$")
        state.confirm(query)
    end
end

local function drawInput(c, panel, state)
    c:box(25,179,550,100,c.ink,2)
    local count = #state.input
    if count == 0 then
        c:icon(state.note and "pen" or "search",46,215,28)
        c:text(state.note and "Write a note" or "Enter a search term",92,229,457,23,false,"left",c.rule)
        return
    end
    -- Always keep the trailing characters in view, even in a long title.
    -- Use two visual rows with space for a cursor and wide glyphs.
    local endStart = math.max(1,count-15)
    local y = endStart > 1 and 249 or 229
    if endStart > 1 then
        local start = math.max(1,endStart-16)
        local first = table.concat(state.input,"",start,endStart-1)
        c:text((start>1 and "…" or "")..first,43,208,420,22,false)
    end
    local width = c:text(table.concat(state.input,"",endStart,count),43,y,420,22,false)
    c:box(46+(width or 0),y-14,2,29)
    c:box(474,196,1,66,c.pale)
    c:button("Clear",476,180,98,98,function()
        state.input = {}
        panel:refresh()
    end,false,19)
end

return function(Panel)
    function Panel:askText(title, initial, confirmFn, action)
        self.leafEditor = { title=title or "Search", input=split(initial), confirm=confirmFn, action=action, note=action=="Save note" }
        self:go("keyboard")
    end

    -- A physical keyboard can also send composed characters on some devices.
    if not Panel.onTextInput then
        function Panel:onTextInput(text)
            if self.page ~= "keyboard" or not self.leafEditor or type(text) ~= "string" then return end
            insert(self,self.leafEditor,text)
            return true
        end
    end

    function Panel:keyboard(c)
        local state = self.leafEditor
        if not state then return self:heading(c,"Search") end
        self:heading(c,state.title)
        drawInput(c,self,state)
        local function button(label,x,y,w,action,size,selected)
            if not selected then c:box(x+3,y+4,w-6,86,c.rule,1) end
            c:button(label,x,y,w,94,action,selected,size or 24)
        end
        local function printable(label,x,y,w)
            button(label,x,y,w,function() insert(self,state,label) end,27)
        end

        local rows = state.numbers and symbols or letters
        for i,row in ipairs(rows) do
            local x = (600-58*#row)/2
            local y = 300+(i-1)*94
            for j=1,#row do
                local letter = row:sub(j,j)
                printable(state.upper and letter:upper() or letter,x+(j-1)*58,y,58)
            end
        end
        if state.numbers then
            printable('"',10,488,87)
        else
            button("Shift",10,488,87,function()
                state.upper = not state.upper
                self:refresh()
            end,18,state.upper)
        end
        button("Delete",503,488,87,function()
            state.input[#state.input] = nil
            self:refresh()
        end,17)
        button(state.numbers and "ABC" or "123",10,582,92,function()
            state.numbers = not state.numbers
            state.upper = false
            self:refresh()
        end,21)
        printable(state.numbers and "’" or "'",102,582,70)
        button("Space",172,582,278,function() insert(self,state," ") end,21)
        printable(",",450,582,70)
        printable(".",520,582,70)

        c:button("Cancel",12,694,239,92,function() finish(self,state,false) end,false,22)
        c:button(state.action or "Search",254,694,334,92,function() finish(self,state,true) end,true,24)
    end
end
