local M = {}

local function u1(value)
  return string.char(value)
end

local function u2(value)
  return string.char(math.floor(value / 256) % 256, value % 256)
end

local function u4(value)
  return u2(math.floor(value / 65536)) .. u2(value % 65536)
end

function M.class(spec)
  local pool = {}
  local slots = 0
  local known = {}

  local function add(bytes, wide)
    table.insert(pool, bytes)
    slots = slots + 1
    local index = slots
    if wide then
      slots = slots + 1
    end
    return index
  end

  for _, constant in ipairs(spec.constants or {}) do
    add(constant[1], constant.wide)
  end

  local function utf8(text)
    if not known[text] then
      known[text] = add(u1(1) .. u2(#text) .. text)
    end
    return known[text]
  end

  local function class(name)
    return add(u1(7) .. u2(utf8(name)))
  end

  local annotation

  local function element(value)
    local tag = value[1]
    if tag == 'e' then
      return 'e' .. u2(utf8(value[2])) .. u2(utf8(value[3]))
    elseif tag == '@' then
      return '@' .. annotation(value[2])
    elseif tag == '[' then
      local parts = { '[', u2(#value[2]) }
      for _, item in ipairs(value[2]) do
        table.insert(parts, element(item))
      end
      return table.concat(parts)
    elseif tag == 's' or tag == 'c' then
      return tag .. u2(utf8(value[2]))
    end
    return tag .. u2(add(u1(3) .. u4(value[2])))
  end

  annotation = function(entry)
    if type(entry) == 'string' then
      entry = { entry }
    end
    local parts = { u2(utf8(entry[1])), u2(#(entry.values or {})) }
    for _, pair in ipairs(entry.values or {}) do
      table.insert(parts, u2(utf8(pair[1])) .. element(pair[2]))
    end
    return table.concat(parts)
  end

  local function attribute(name, body)
    return u2(utf8(name)) .. u4(#body) .. body
  end

  local function annotations(name, entries)
    local parts = { u2(#entries) }
    for _, entry in ipairs(entries) do
      table.insert(parts, annotation(entry))
    end
    return attribute(name, table.concat(parts))
  end

  local function member(entry)
    local attributes = {}
    if entry.code then
      table.insert(attributes, attribute('Code', u2(1) .. u2(1) .. u4(1) .. u1(177) .. u2(0) .. u2(0)))
    end
    if entry.visible then
      table.insert(attributes, annotations('RuntimeVisibleAnnotations', entry.visible))
    end
    if entry.invisible then
      table.insert(attributes, annotations('RuntimeInvisibleAnnotations', entry.invisible))
    end
    return u2(entry.access or 0x0019)
      .. u2(utf8(entry.name))
      .. u2(utf8(entry.descriptor or '()V'))
      .. u2(#attributes)
      .. table.concat(attributes)
  end

  local function members(entries)
    local parts = { u2(#entries) }
    for _, entry in ipairs(entries) do
      table.insert(parts, member(entry))
    end
    return table.concat(parts)
  end

  local this = class(spec.name)
  local super = class('java/lang/Object')

  local interfaces = { u2(#(spec.interfaces or {})) }
  for _, name in ipairs(spec.interfaces or {}) do
    table.insert(interfaces, u2(class(name)))
  end

  local class_attributes = { attribute('SourceFile', u2(utf8('Foo.kt'))) }
  if spec.invisible then
    table.insert(class_attributes, annotations('RuntimeInvisibleAnnotations', spec.invisible))
  end

  local body = u2(0x0031)
    .. u2(this)
    .. u2(super)
    .. table.concat(interfaces)
    .. members(spec.fields or {})
    .. members(spec.methods or {})
    .. u2(#class_attributes)
    .. table.concat(class_attributes)

  return '\202\254\186\190' .. u2(0) .. u2(52) .. u2(slots + 1) .. table.concat(pool) .. body
end

M.u1 = u1
M.u2 = u2
M.u4 = u4

return M
