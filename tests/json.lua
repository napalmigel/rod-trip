-- A small JSON for the tests: the game has jsonEncode / jsonDecode, BeamMP's server Util.JsonEncode / JsonDecode.
local M = {}

local function quote(s)
  return '"' .. s:gsub('[%c"\\]', function(c) return string.format('\\u%04x', c:byte()) end) .. '"'
end

function M.encode(v)
  local t = type(v)
  if t == 'table' then
    local out = {}
    if #v > 0 then
      for i = 1, #v do out[i] = M.encode(v[i]) end
      return '[' .. table.concat(out, ',') .. ']'
    end
    for k, x in pairs(v) do out[#out + 1] = quote(tostring(k)) .. ':' .. M.encode(x) end
    return '{' .. table.concat(out, ',') .. '}'
  elseif t == 'string' then return quote(v)
  elseif t == 'number' then return string.format('%.14g', v)
  elseif t == 'boolean' then return tostring(v) end
  return 'null'
end

function M.decode(s)
  local i = 1
  local value
  local function space() i = s:find('%S', i) or #s + 1 end
  local function text()
    local out = {}
    i = i + 1
    while true do
      local c = s:sub(i, i)
      if c == '' then error('json: an open string') end
      if c == '"' then i = i + 1 return table.concat(out) end
      if c == '\\' then
        local e = s:sub(i + 1, i + 1)
        if e == 'u' then out[#out + 1] = string.char(tonumber(s:sub(i + 2, i + 5), 16) % 256) i = i + 6
        else out[#out + 1] = ({ n = '\n', t = '\t', r = '\r' })[e] or e i = i + 2 end
      else out[#out + 1] = c i = i + 1 end
    end
  end
  function value()
    space()
    local c = s:sub(i, i)
    if c == '"' then return text() end
    if c == '{' or c == '[' then
      local out, close = {}, c == '{' and '}' or ']'
      i = i + 1
      space()
      if s:sub(i, i) == close then i = i + 1 return out end
      while true do
        space()
        if c == '{' then
          local k = text()
          space()
          if s:sub(i, i) ~= ':' then error('json: no colon') end
          i = i + 1
          out[k] = value()
        else out[#out + 1] = value() end
        space()
        local d = s:sub(i, i)
        i = i + 1
        if d == close then return out end
        if d ~= ',' then error('json: no comma') end
      end
    end
    for word, v in pairs({ ['true'] = true, ['false'] = false }) do
      if s:sub(i, i + #word - 1) == word then i = i + #word return v end
    end
    if s:sub(i, i + 3) == 'null' then i = i + 4 return nil end
    local n = s:match('^-?%d+%.?%d*[eE]?[+-]?%d*', i)
    if not n then error('json: what is this? ' .. s:sub(i, i + 10)) end
    i = i + #n
    return tonumber(n)
  end
  return value()
end

return M
