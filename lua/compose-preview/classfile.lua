local M = {}

local MAGIC = '\202\254\186\190'

local CONSTANT_SIZES = {
  [3] = 4,
  [4] = 4,
  [5] = 8,
  [6] = 8,
  [7] = 2,
  [8] = 2,
  [9] = 4,
  [10] = 4,
  [11] = 4,
  [12] = 4,
  [15] = 3,
  [16] = 2,
  [17] = 4,
  [18] = 4,
  [19] = 2,
  [20] = 2,
}

local WIDE_CONSTANTS = { [5] = true, [6] = true }

local ANNOTATION_ATTRIBUTES = {
  RuntimeVisibleAnnotations = true,
  RuntimeInvisibleAnnotations = true,
}

local CONSTANT_VALUES = 'BCDFIJSZsc'

local function reader(bytes)
  local self = { position = 1 }

  local function need(count)
    if count < 0 or self.position + count - 1 > #bytes then
      error('truncated')
    end
  end

  function self.u1()
    need(1)
    local value = bytes:byte(self.position)
    self.position = self.position + 1
    return value
  end

  function self.u2()
    need(2)
    local high, low = bytes:byte(self.position, self.position + 1)
    self.position = self.position + 2
    return high * 256 + low
  end

  function self.u4()
    local high = self.u2()
    return high * 65536 + self.u2()
  end

  function self.take(count)
    need(count)
    local text = bytes:sub(self.position, self.position + count - 1)
    self.position = self.position + count
    return text
  end

  function self.skip(count)
    need(count)
    self.position = self.position + count
  end

  return self
end

local function read_constants(input)
  local count = input.u2()
  local strings = {}
  local classes = {}
  local index = 1

  while index < count do
    local tag = input.u1()
    if tag == 1 then
      strings[index] = input.take(input.u2())
    elseif tag == 7 then
      classes[index] = input.u2()
    elseif CONSTANT_SIZES[tag] then
      input.skip(CONSTANT_SIZES[tag])
    else
      error('unknown constant')
    end
    index = index + (WIDE_CONSTANTS[tag] and 2 or 1)
  end

  return strings, classes
end

local skip_annotation

local function skip_value(input)
  local tag = string.char(input.u1())

  if tag == 'e' then
    input.skip(4)
  elseif tag == '@' then
    skip_annotation(input)
  elseif tag == '[' then
    for _ = 1, input.u2() do
      skip_value(input)
    end
  elseif CONSTANT_VALUES:find(tag, 1, true) then
    input.skip(2)
  else
    error('unknown annotation value')
  end
end

skip_annotation = function(input)
  local type_index = input.u2()
  for _ = 1, input.u2() do
    input.skip(2)
    skip_value(input)
  end
  return type_index
end

local function class_name(descriptor)
  local name = descriptor and descriptor:match('^L(.+);$')
  if not name then
    error('unknown annotation type')
  end
  return (name:gsub('/', '.'))
end

local function read_annotations(input, strings, found)
  for _ = 1, input.u2() do
    table.insert(found, class_name(strings[skip_annotation(input)]))
  end
end

local function read_attributes(input, strings, found)
  for _ = 1, input.u2() do
    local name = strings[input.u2()]
    local length = input.u4()
    local after = input.position + length

    if found and ANNOTATION_ATTRIBUTES[name] then
      read_annotations(input, strings, found)
      if input.position ~= after then
        error('misread annotations')
      end
    else
      input.skip(length)
    end
  end
end

local function read_members(input, strings, keep)
  local members = {}

  for _ = 1, input.u2() do
    input.skip(2)
    local name = strings[input.u2()]
    input.skip(2)
    local annotations = keep and {} or nil
    read_attributes(input, strings, annotations)

    if keep then
      if not name then
        error('unnamed method')
      end
      table.insert(members, { name = name, annotations = annotations })
    end
  end

  return members
end

local function read(bytes)
  local input = reader(bytes)
  if input.take(4) ~= MAGIC then
    error('not a class')
  end
  input.skip(4)

  local strings, classes = read_constants(input)
  input.skip(2)
  local name = strings[classes[input.u2()]]
  if not name then
    error('unnamed class')
  end
  input.skip(2)
  input.skip(2 * input.u2())

  read_members(input, strings, false)
  local methods = read_members(input, strings, true)
  read_attributes(input, strings, nil)

  return { name = name, methods = methods }
end

function M.parse(bytes)
  local ok, parsed = pcall(read, bytes)
  if not ok then
    return nil
  end
  return parsed
end

return M
