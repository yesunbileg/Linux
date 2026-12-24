local path=assert(arg[1])
local function run(name, events, expected)
  local cb, calls, down = nil,0,{}
  package.loaded.variables={}
  hl={config=function() end,on=function(event,f) if event=="input.keyboard.key" then cb=f end end,
      is_key_down=function(key) return (down[key] or 0)>0 end,
      exec_cmd=function(cmd) assert(cmd=="hyprctl switchxkblayout current next");calls=calls+1 end}
  dofile(path)
  for _,e in ipairs(events) do
    local code,state=e[1],e[2]
    if state=="lost" then down[code]=0
    else
      cb(code,0,state)
      down[code]=state==1 and ((down[code] or 0)+1) or math.max(0,(down[code] or 0)-1)
    end
  end
  print(name,calls,expected,calls==expected and "PASS" or "FAIL")
  return calls==expected
end
local ok=true
for _,c in ipairs({
 {"bare Alt+Shift",{{64,1},{50,1},{50,0},{64,0}},1},
 {"Shift then Alt",{{50,1},{64,1},{64,0},{50,0}},1},
 {"third key cancels",{{64,1},{50,1},{24,1},{24,0},{50,0},{64,0}},0},
 {"ordinary key held before chord",{{24,1},{64,1},{50,1},{50,0},{64,0},{24,0}},0},
 {"lost ordinary release recovers",{{24,1},{24,"lost"},{64,1},{50,1},{50,0},{64,0}},1},
 {"lost Alt release recovers",{{64,1},{64,"lost"},{50,1},{64,1},{64,0},{50,0}},1},
 {"overlap same modifier cancels then recovers",{{64,1},{64,1},{64,0},{50,1},{50,0},{64,0},{64,1},{50,1},{50,0},{64,0}},1}
}) do if not run(table.unpack(c)) then ok=false end end
os.exit(ok and 0 or 1)
