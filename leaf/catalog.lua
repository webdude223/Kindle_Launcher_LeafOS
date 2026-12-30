-- Read-only local shelf. Neither the folder scan nor the fallback labels require Tree.
local lfs = require("libs/libkoreader-lfs")
local has_registry, registry = pcall(require, "document/documentregistry")
local Catalog = {}
Catalog.categories = {"Books", "Comics", "PDFs", "Research"}
Catalog.extensions = {
    epub=true, txt=true, pdf=true, cbz=true, cbt=true, mobi=true, fb2=true,
    djvu=true, djv=true, html=true, htm=true, rtf=true, azw=true, azw3=true,
    xhtml=true, md=true, doc=true, docx=true, odt=true, xps=true, pdb=true,
}
local categories = {}
for _, name in ipairs(Catalog.categories) do categories[name:lower()] = name end
local defaults = { pdf="PDFs", cbz="Comics", cbt="Comics" }
local metadata = {} -- session-only, invalidated by path, size and modification time
local function clean(s)
    if type(s) ~= "string" then return "" end
    return (s:gsub("%c", " "):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", ""))
end

local function attributes(path)
    local ok, a = pcall(lfs.symlinkattributes or lfs.attributes, path)
    if ok then return a end
end

function Catalog.root(configured)
    local paths = { "/mnt/us/documents/Leaf", "/mnt/us/Documents/Leaf" }
    if type(configured) == "string" and configured:match("^/[^/]") and not configured:find("%z") then
        local path = configured:gsub("/+$", "")
        if not (path .. "/"):find("/../", 1, true) then table.insert(paths, 1, path) end
    end
    for _, path in ipairs(paths) do
        local attr = attributes(path)
        if attr and attr.mode == "directory" then return path, true end
    end
    return paths[1], false
end

-- EPUB subjects often arrive as several lines of keywords or as a
-- classification such as "Fiction / Fantasy / Epic". Pick one shelf per
-- book and use that label for search.
local function genreOf(props)
    local data=props.genre or props.subjects or props.keywords or props.subject
    if type(data)=="table" then
        local tags={}
        for _,v in ipairs(data) do if type(v)=="string" then tags[#tags+1]=v end end
        data=table.concat(tags,";")
    end
    if type(data)~="string" then return end
    local fallback
    for tag in data:gmatch("[^,;|/\r\n]+") do
        tag=clean(tag)
        if tag~="" and #tag<=96 then
            local key=tag:lower()
            if key~="fiction" and key~="nonfiction" and key~="non-fiction" and key~="general" and key~="books" then
                return tag
            end
            fallback=fallback or tag
        end
    end
    return fallback
end

local function apply(book, props)
    local title, author = clean(props.title), clean(props.authors or props.author)
    local series = clean(props.series)
    book.genre=genreOf(props) or book.genre
    if title ~= "" then book.title = title end
    if author ~= "" then book.author = author end
    if series ~= "" then
        if series ~= book.series then book.number = nil end
        book.series = series
    end
    book.number = tonumber(props.series_index) or book.number
end

function Catalog.learn(b, props)
    if not b or type(props)~="table" then return end
    apply(b,props)
    b._pending=nil
    metadata[b.path]={title=b.title,author=b.author,series=b.series,series_index=b.number,
        genre=b.genre,size=b.size,mtime=b.mtime}
end

local function record(path, rel, file, ext, attr)
    local parts = {}
    for part in rel:gmatch("[^/]+") do parts[#parts+1] = clean(part) end
    local selected = parts[1] and categories[parts[1]:lower()]
    local first = selected and 2 or 1
    local author = parts[first]
    local series = parts[first+1] or ""
    local title = clean(file:sub(1, -#ext-2))
    local by, rest = title:match("^(.-) %- (.+)$")
    if not author and by and not tonumber(by) then author, title = by, rest end
    local index, label = title:match("^#?(%d+%.?%d*)%s*[-.]%s+(.+)$")
    if index and series ~= "" then title = label end
    local b = {
        path=path, ext=ext, title=title, author=author or "Unknown author",
        category=selected or defaults[ext] or "Books", series=series,
        number=tonumber(index), size=attr.size or 0, mtime=attr.modification or 0,
    }
    local cached = metadata[path]
    if cached and cached.size == b.size and cached.mtime == b.mtime then
        apply(b, cached)
    elseif ext == "epub" and b.size <= 32*1024*1024 then
        b._pending = true
    end
    return b
end

local function supported(path, ext)
    if not Catalog.extensions[ext] then return false end
    if has_registry and registry.hasProvider then
        local ok, yes = pcall(registry.hasProvider, registry, path)
        if ok then return not not yes end
    end
    return true
end

-- Scan bounded folders one at a time. Avoid open directory handles down the stack.
function Catalog.scan(configured)
    local root, exists = Catalog.root(configured)
    local books = {}
    if not exists then
        return books, root, "No Leaf folder found. Create Leaf inside the Kindle documents folder during USB transfer."
    end
    local dirs = {{rel="", depth=0}}
    local visits, warning, cursor = 0, nil, 1
    local function visit(dir)
        local path = dir.rel == "" and root or root .. "/" .. dir.rel
        local iter, handle = lfs.dir(path)
        for name in iter, handle do
            visits = visits + 1
            if visits > 20000 then
                warning = "Scan stopped at 20,000 entries. Select a smaller folder."
                if handle and handle.close then pcall(handle.close, handle) end
                return
            end
            if name:sub(1,1) ~= "." and not name:lower():match("%.sdr$") and name ~= "__MACOSX" then
                local full = path .. "/" .. name
                local attr = attributes(full)
                if not attr then
                    warning = "Some items could not be read. Reconnect storage and refresh."
                elseif attr.mode == "directory" then
                    if dir.depth < 24 then
                        local rel = dir.rel == "" and name or dir.rel .. "/" .. name
                        dirs[#dirs+1] = {rel=rel, depth=dir.depth+1}
                    else
                        warning = "Some folders are more than 24 levels deep and were skipped."
                    end
                elseif attr.mode == "file" and attr.size ~= 0 then
                    local ext = name:lower():match("%.([%w]+)$")
                    if supported(full, ext) then
                        books[#books+1] = record(full, dir.rel, name, ext, attr)
                    end
                end
            end
        end
    end
    while dirs[cursor] and visits <= 20000 do
        if not pcall(visit, dirs[cursor]) then warning = "Some folders could not be read. Check storage and refresh." end
        cursor = cursor + 1
    end
    table.sort(books, function(a,b) return a.path < b.path end)
    local retained = {}
    for _, b in ipairs(books) do
        if not b._pending then retained[b.path] = metadata[b.path] end
    end
    metadata = retained
    return books, root, warning
end

local function readProps(path)
    if not has_registry or not registry.openDocument then return end
    local ok, doc = pcall(registry.openDocument, registry, path)
    if not ok or not doc then return end
    local got, props = pcall(function()
        if doc.loadDocument and not doc:loadDocument(false) then return end
        return doc:getProps()
    end)
    pcall(doc.close, doc)
    if got and type(props) == "table" then return props end
end

-- Run from the file manager, with no open document. Call again on a later tick.
function Catalog.enrich(books, limit)
    limit = math.max(0, math.min(8, math.floor(tonumber(limit) or 2)))
    local processed, remaining = 0, 0
    for _, b in ipairs(books) do
        if b._pending then
            if processed < limit then
                b._pending = nil
                processed = processed + 1
                local props = readProps(b.path)
                if props then Catalog.learn(b,props) end
            else
                remaining = remaining + 1
            end
        end
    end
    return processed, remaining
end

local function firstLetter(title)
    local c = title:match("^[%z\1-\127\194-\244][\128-\191]*")
    return c and (c:match("%a") or c:byte() > 127) and c:upper() or "#"
end

function Catalog.groups(books, sort, category, query)
    local mode = ({[0]="series", [1]="author", [2]="title", [3]="category", [4]="genre"})[sort] or tostring(sort):lower()
    if mode ~= "title" and mode ~= "author" and mode ~= "category" and mode ~= "genre" then mode = "series" end
    local term = clean(query):lower()
    local result, keyed = {}, {}
    for _, b in ipairs(books) do
        if (not category or category == "" or category == "All" or b.category == category)
            and (term == "" or (b.title.." "..b.author.." "..b.series.." "..(b.genre or "")):lower():find(term,1,true)) then
            local label, key, subtitle
            if mode == "title" then label = firstLetter(b.title)
            elseif mode == "author" then label = b.author
            elseif mode == "category" then label = b.category
            elseif mode == "genre" then
                label=b.genre or "No genre"
                key="genre:"..label:lower()
            elseif b.series == "" then label, key = "Standalones", "singles:"
            else label, subtitle = b.series, b.author end
            key = key or mode..":"..label
            local group = keyed[key]
            if not group then
                group = {key=key, title=label, subtitle=subtitle or "", books={}}
                keyed[key] = group
                result[#result+1] = group
            elseif subtitle and group.subtitle ~= subtitle then group.subtitle = "" end
            group.books[#group.books+1] = b
        end
    end
    table.sort(result, function(a,b)
        if a.key == "singles:" or a.key=="genre:no genre" then return false end
        if b.key == "singles:" or b.key=="genre:no genre" then return true end
        local x,y = a.title:lower(), b.title:lower()
        if x ~= y then return x < y end
        return a.key < b.key
    end)
    for _, group in ipairs(result) do
        table.sort(group.books, function(a,b)
            if mode ~= "title" then
                if a.series ~= b.series then return a.series < b.series end
                if a.series ~= "" and a.number ~= b.number then
                    return (a.number or math.huge) < (b.number or math.huge)
                end
            end
            local x,y = a.title:lower(), b.title:lower()
            if x ~= y then return x < y end
            return a.path < b.path
        end)
    end
    return result
end
return Catalog
