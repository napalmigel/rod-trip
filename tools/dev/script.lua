-- Dev helper: a test that runs by itself, for a BeamMP session: BeamMP turns the game's MCP server off while you're in one, so what
-- is to happen there is loaded before joining (python tools/dev/mcp.py lua tools/dev/script.lua, then the scenario, a Lua file that
-- calls bfScript). What it says is written to FOLDER/current/temp/bfScript.txt, its pictures beside it.
--   bfScript(function(t) ... end)   the scenario, as a job of the game's (it outlives the mod's code being swapped on joining)
--   t.say(fmt, ...)                 a line in the log, with the seconds since the start
--   t.wait(s)                       so many seconds of the clock
--   t.till(what, fn, s)             until fn() is true (or anything but nil and false: returned), at most s seconds; both are said
--   t.shot(name)                    a picture
--   t.run(path)                     another of these helpers, read when the scenario was loaded (t.files = { path, ... } first)
_G.bfScriptRun = (rawget(_G, 'bfScriptRun') or 0) + 1
_G.bfScript = function(fn)
  local run = _G.bfScriptRun
  local lines, t0, t = {}, os.clockhp(), {}
  function t.say(f, ...)
    lines[#lines + 1] = string.format('%6.1f ', os.clockhp() - t0) .. (select('#', ...) > 0 and string.format(f, ...) or tostring(f))
    writeFile('/temp/bfScript.txt', table.concat(lines, '\n') .. '\n')
  end
  core_jobsystem.create(function(job)
    function t.wait(s) job.sleep(s) if run ~= _G.bfScriptRun then error('another script was started') end end
    function t.till(what, f, s)
      local start = os.clockhp()
      while os.clockhp() - start < (s or 30) do
        local ok, v = pcall(f)
        if ok and v then t.say('%s: %s (%.1f s)', what, tostring(v), os.clockhp() - start) return v end
        t.wait(0.1)
      end
      t.say('%s: NOT within %d s', what, s or 30)
    end
    function t.shot(name)
      t.wait(0.1)
      require('screenshot').createScreenshotTracked({ filename = 'temp/bfShot_' .. name, writeJPG = false, superSampling = 1 })
      t.wait(0.6)
    end
    local ok, err = xpcall(function() fn(t) end, debug.traceback)
    t.say(ok and 'done' or 'FAILED: ' .. tostring(err))
  end)
  return 'the script runs'
end
return 'bfScript is ready'
