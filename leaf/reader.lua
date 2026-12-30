-- SPDX-License-Identifier: AGPL-3.0-only
-- Leaf frontend, modified 2026-12-29. Startup adapted from reader.lua
-- by KOReader contributors, revision efe768eaee61c6028456fdb847ee21bf310528a9.
-- Use the installed device and renderer libraries, with isolated application data.
io.stdout:setvbuf("line")
os.setlocale("C","numeric")
local base="/mnt/us/leaf"
assert(os.getenv("KO_HOME")==base.."/state","Launch Leaf with its own shortcut.")
require("setupkoenv")
local DataStorage=require("datastorage")
assert(DataStorage:getDataDir()==base.."/state","Missing isolated data directory")
G_defaults=require("luadefaults"):open()
G_reader_settings=require("luasettings"):open(base.."/state/preferences.lua")
if not G_reader_settings:readSetting("device_id") then
    G_reader_settings:saveSetting("device_id",require("random").uuid())
end
local bb=require("ffi/blitbuffer")
bb:setUseCBB(true)
bb:enableCBB(true)
local device,panel
local function run()
    device=require("device")
    require("document/canvascontext"):init(device)
    require("ui/bidi").setup(nil)
    local manager=require("ui/uimanager")
    local Panel=dofile(base.."/panel.lua")
    for _,unit in ipairs({"shelves","chapters","controls","keyboard","reading","stats","sleep"}) do
        dofile(base.."/"..unit..".lua")(Panel)
    end
    panel=Panel:new{path=base,page="home"}
    -- This process uses only Leaf's lock screen on supported devices.
    -- On models with mandatory system lock screens, the device owns wake.
    package.loaded["ui/screensaver"]={
        setup=function() end,
        show=function()
            panel:onSuspend()
            device.screen_saver_mode=true
            manager:setDirty(panel,"full")
        end,
        close=function()
            device.screen_saver_mode=false
            panel:onResume()
            return true
        end,
    }
    panel:tryResume()
    manager:show(panel,"full")
    return manager:run()
end
local ok,result=xpcall(run,debug.traceback)
if not ok then print(result) end
if panel then pcall(panel.shutdown,panel) end
if device then pcall(device.exit,device) end
pcall(G_reader_settings.flush,G_reader_settings)
os.exit(ok and 0 or 1,true)
