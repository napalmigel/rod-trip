-- a tool at your side, close to a car, your view swept over it: does the tool stay in the hand, does the car move? as it is now, and with its body as before
W_, I_, P_ = require('beamngFishing/trip/workshop'), beamngFishing_core._items, require('beamngFishing/places')
wsPlay(function()
  for _, kind in ipairs({ 'unbolter', 'debender', 'stitcher' }) do
    for _, solid in ipairs({ false, true }) do
      R.empty() R.wait(1.5) for id, it in pairs(I_.all()) do if it.kind == kind then I_.remove(id) end end
      R.stand({ 1.25, -0.2, 0 }, { 0, -0.2, 0.7 }) R.wait(1)
      R.hand(kind)
      local id = I_.carried()
      if id then
        R.wait(0.5)
        I_.air(id, not solid)
        local p0, far, sum, n, tilt = R.pos(), 0, 0, 0, 0
        for i = 1, 240 do                                -- (the view to and fro over the car's side, 60 degrees each way, and a step in the end)
          local a = math.sin(i / 25) * 1.2
          R_eye = P_.toWorld(R.frame(), { 0.2, -0.2 + a, 0.75 })
          R.eyes(R_eye) coroutine.yield()
          local f = I_.frame(id)
          local cam, fwd = core_camera.getPosition(), core_camera.getForward()
          local right = fwd:cross(vec3(0, 0, 1)):normalized()
          local up = right:cross(fwd)
          local aim = W_.aimed()
          local want = cam + right * W_.REST[1] + fwd * (solid and W_.REST[2] or I_.drawn(W_.REST[2], aim and aim.far)) + up * W_.REST[3]
          if f and i > 20 then local d = (f.centre - want):length() far = math.max(far, d) sum, n = sum + d, n + 1 end
        end
        R.log('%s %s: from where it is held %.2f m on average, %.2f at most; car moved %.3f m, broken %s', kind, solid and 'WITH a body' or 'now', sum / math.max(1, n), far, R.moved(p0), tostring(R.brk()))
      else R.log('%s: not in the hands', kind) end
    end
  end
  R.empty()
end)
return 'on'
