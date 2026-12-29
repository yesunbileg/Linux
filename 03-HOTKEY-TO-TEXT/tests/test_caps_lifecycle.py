import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path
from test_caps_backend import hotkey

LUA = r'''
local path=assert(arg[1])
local mode=assert(arg[2])
local calls,callbacks,timers=0,{},{}
local function ready()
    hl.plugin.yesko_text={configure=function(m)
        calls=calls+1
        local n=0
        for k,v in pairs(m) do n=n+1; assert(type(v)=="string") end
        assert(n==21 and m["alt-a"] and m["alt-0"] and m["alt-caps-9"])
    end}
end
local function newState(loaded)
    callbacks,timers={},{}
    hl={
        plugin={load=function(_) end},
        on=function(name,fn)
            assert(name=="config.reloaded")
            callbacks[#callbacks+1]=fn
        end,
        timer=function(fn,opts)
            assert(opts.type=="oneshot" and opts.timeout>0)
            timers[#timers+1]=fn
        end
    }
    if loaded then ready() end
    dofile(path)
end
local function event()
    for _,fn in ipairs(callbacks) do fn() end
end
local function tick()
    local pending=timers
    timers={}
    for _,fn in ipairs(pending) do fn() end
end
if mode=="startup_reload" then
    newState(false)
    event()
    assert(calls==0)
    -- Compositor initializes PluginSystem and reloads the Lua state.
    newState(true)
    event();event();tick()
    assert(calls==1 and #timers==0)
elseif mode=="late_ready" then
    newState(false)
    event();event()
    assert(calls==0 and #timers==1)
    ready()
    tick();event()
    assert(calls==1 and #timers==0)
elseif mode=="failed_plugin" then
    newState(false)
    event()
    local ok,msg=pcall(tick)
    assert(not ok and msg:find("Caps plugin is unavailable",1,true))
    assert(calls==0 and #timers==0)
elseif mode=="reload" then
    newState(true)
    event();event();tick()
    assert(calls==1 and #timers==0)
    newState(true)
    event();tick()
    assert(calls==2 and #timers==0)
end
print(mode.." PASS")
'''

class CapsLifecycleTests(unittest.TestCase):
    def test_generated_lifecycle(self):
        lua=shutil.which("lua")
        if not lua:
            self.skipTest("lua unavailable")
        with tempfile.TemporaryDirectory() as temp:
            root=Path(temp)
            backend=hotkey.Backend(root/"snippets",root/"generated.lua",live=False)
            backend.save(None,"Alt+A","synthetic")
            runner=root/"test.lua"
            runner.write_text(LUA)
            for mode in ("startup_reload","late_ready","failed_plugin","reload"):
                with self.subTest(mode=mode):
                    result=subprocess.run([lua,str(runner),str(backend.config_file),mode],
                                          capture_output=True,text=True,timeout=5)
                    self.assertEqual(result.returncode,0,result.stdout+result.stderr)


if __name__ == "__main__":
    unittest.main()
