local M = {}

local BYTE_ORDER_MARK = '\239\187\191'
local CHAR_LITERAL_MAX = 10

local IDENT_START = '[%a_\128-\255]'
local IDENT = '^[%a_\128-\255][%w_\128-\255]*'

local OPENING = { ['('] = true, ['['] = true, ['{'] = true }
local CLOSING = { [')'] = true, [']'] = true, ['}'] = true }

local MODIFIERS = {
  abstract = true,
  actual = true,
  annotation = true,
  companion = true,
  const = true,
  data = true,
  enum = true,
  expect = true,
  external = true,
  final = true,
  infix = true,
  inline = true,
  inner = true,
  internal = true,
  lateinit = true,
  open = true,
  operator = true,
  override = true,
  private = true,
  protected = true,
  public = true,
  sealed = true,
  suspend = true,
  tailrec = true,
  value = true,
}

local DECLARATIONS = {
  class = true,
  fun = true,
  import = true,
  interface = true,
  object = true,
  package = true,
  typealias = true,
  val = true,
  var = true,
}

local CONTINUATIONS = {
  constructor = true,
  get = true,
  set = true,
}

local USE_SITE_TARGETS = {
  all = true,
  delegate = true,
  field = true,
  file = true,
  get = true,
  param = true,
  property = true,
  receiver = true,
  set = true,
  setparam = true,
}

local CONTINUES = {
  ['='] = true,
  ['+'] = true,
  ['-'] = true,
  ['*'] = true,
  ['/'] = true,
  ['%'] = true,
  ['&'] = true,
  ['|'] = true,
  [','] = true,
  ['.'] = true,
  [':'] = true,
  ['<'] = true,
  ['->'] = true,
}

local CONTINUING_WORDS = {
  as = true,
  ['else'] = true,
  ['in'] = true,
  is = true,
}

local skip_string

local function skip_comment(source, index)
  local pair = source:sub(index, index + 1)
  if pair == '//' then
    return source:find('\n', index, true) or #source + 1
  end
  if pair ~= '/*' then
    return nil
  end

  local depth = 1
  local cursor = index + 2
  while depth > 0 do
    local from, to = source:find('[/*][/*]', cursor)
    if not from then
      return #source + 1
    end
    local two = source:sub(from, to)
    if two == '/*' then
      depth = depth + 1
      cursor = to + 1
    elseif two == '*/' then
      depth = depth - 1
      cursor = to + 1
    else
      cursor = from + 1
    end
  end

  return cursor
end

local function skip_template(source, index)
  local depth = 1
  local length = #source

  while index <= length and depth > 0 do
    local char = source:sub(index, index)
    local comment = char == '/' and skip_comment(source, index)
    if comment then
      index = comment
    elseif char == '{' then
      depth = depth + 1
      index = index + 1
    elseif char == '}' then
      depth = depth - 1
      index = index + 1
    elseif char == '"' then
      index = skip_string(source, index)
    elseif char == "'" then
      local close = source:find("'", source:sub(index + 1, index + 1) == '\\' and index + 3 or index + 2, true)
      index = (close or index) + 1
    else
      index = index + 1
    end
  end

  return index
end
skip_string = function(source, index, dollars)
  local length = #source
  local raw = source:sub(index, index + 2) == '"""'
  local from = index + (raw and 3 or 1)
  local cursor = from
  local template = ('$'):rep(dollars or 1) .. '{'

  while cursor <= length do
    local char = source:sub(cursor, cursor)

    if char == '$' and source:sub(cursor, cursor + #template - 1) == template then
      cursor = skip_template(source, cursor + #template)
    elseif raw then
      if source:sub(cursor, cursor + 2) == '"""' then
        local last = cursor + 2
        while source:sub(last + 1, last + 1) == '"' do
          last = last + 1
        end
        return last + 1, source:sub(from, last - 3)
      end
      cursor = cursor + 1
    elseif char == '\\' then
      cursor = cursor + 2
    elseif char == '"' then
      return cursor + 1, source:sub(from, cursor - 1)
    elseif char == '\n' then
      return cursor, source:sub(from, cursor - 1)
    else
      cursor = cursor + 1
    end
  end

  return length + 1, source:sub(from)
end

local function count_lines(source, from, to)
  return select(2, source:sub(from, to):gsub('\n', ''))
end

function M.tokens(source)
  local tokens = {}
  local length = #source
  local index = source:sub(1, 3) == BYTE_ORDER_MARK and 4 or 1
  local line = 1
  local newline = true

  local function add(kind, to, text, content)
    table.insert(tokens, {
      kind = kind,
      text = text or source:sub(index, to),
      word = kind == 'ident' and not text and source:sub(index, to) or nil,
      content = content,
      line = line,
      from = index,
      to = to,
      newline = newline,
    })
    line = line + count_lines(source, index, to)
    index = to + 1
    newline = false
  end

  while index <= length do
    local char = source:sub(index, index)
    local pair = source:sub(index, index + 1)

    if char == '\n' then
      line = line + 1
      newline = true
      index = index + 1
    elseif char:match('%s') then
      index = index + 1
    elseif pair == '//' then
      index = skip_comment(source, index)
    elseif pair == '/*' then
      local after = skip_comment(source, index)
      local lines = count_lines(source, index, after - 1)
      if lines > 0 then
        line = line + lines
        newline = true
      end
      index = after
    elseif char == '"' then
      local after, content = skip_string(source, index)
      add('string', after - 1, nil, content)
    elseif char == '$' and source:find('^%$+"', index) then
      local _, quote = source:find('^%$+"', index)
      local after, content = skip_string(source, quote, quote - index)
      add('string', after - 1, nil, content)
    elseif char == "'" then
      local close = source:find("'", source:sub(index + 1, index + 1) == '\\' and index + 3 or index + 2, true)
      add('char', (close and close - index < CHAR_LITERAL_MAX) and close or index)
    elseif char == '`' then
      local close = source:find('`', index + 1, true) or length
      add('ident', close, source:sub(index + 1, close - 1))
    elseif char:match(IDENT_START) then
      local _, to = source:find(IDENT, index)
      add('ident', to)
    elseif char:match('%d') then
      local _, to = source:find('^%d[%w_]*', index)
      add('number', to)
    elseif pair == '->' then
      add('symbol', index + 1)
    else
      add('symbol', index)
    end
  end

  return tokens
end

local function is_symbol(token, text)
  return token ~= nil and token.kind == 'symbol' and token.text == text
end

local function is_ident(token)
  return token ~= nil and token.kind == 'ident'
end

local function is_word(token, text)
  return token ~= nil and token.word == text
end
local function closing(tokens, index)
  local depth = 0

  for cursor = index, #tokens do
    local token = tokens[cursor]
    if token.kind == 'symbol' then
      if OPENING[token.text] then
        depth = depth + 1
      elseif CLOSING[token.text] then
        depth = depth - 1
        if depth == 0 then
          return cursor
        end
      end
    end
  end

  return #tokens
end

local function closing_angle(tokens, index)
  local depth = 0

  for cursor = index, #tokens do
    local token = tokens[cursor]
    if is_symbol(token, '<') then
      depth = depth + 1
    elseif is_symbol(token, '>') then
      depth = depth - 1
      if depth == 0 then
        return cursor
      end
    elseif is_symbol(token, '{') or is_symbol(token, ';') then
      return cursor - 1
    end
  end

  return #tokens
end

local function arguments(source, tokens, open, close)
  local found = {}
  local depth = 0
  local from = open + 1

  local function add(to)
    if to < from then
      return
    end

    local key
    local first = from
    if is_ident(tokens[from]) and is_symbol(tokens[from + 1], '=') and not is_symbol(tokens[from + 2], '=') then
      key = tokens[from].text
      first = from + 2
    end

    if first <= to then
      table.insert(found, {
        key = key,
        value = source:sub(tokens[first].from, tokens[to].to),
        string = first == to and tokens[first].kind == 'string' and tokens[first].content or nil,
      })
    end
  end

  for cursor = open + 1, close - 1 do
    local token = tokens[cursor]
    if token.kind == 'symbol' then
      if OPENING[token.text] then
        depth = depth + 1
      elseif CLOSING[token.text] then
        depth = depth - 1
      elseif token.text == ',' and depth == 0 then
        add(cursor - 1)
        from = cursor + 1
      end
    end
  end
  add(close - 1)

  return found
end
local function annotation_entry(source, tokens, index)
  local segments = {}

  while is_ident(tokens[index]) do
    table.insert(segments, tokens[index].text)
    if is_symbol(tokens[index + 1], '.') and is_ident(tokens[index + 2]) and not tokens[index + 2].newline then
      index = index + 2
    else
      index = index + 1
      break
    end
  end

  if #segments == 0 then
    return nil, index
  end

  if is_symbol(tokens[index], '<') and not tokens[index].newline then
    index = closing_angle(tokens, index) + 1
  end

  local entry = { path = table.concat(segments, '.') }
  if is_symbol(tokens[index], '(') and not tokens[index].newline then
    local close = closing(tokens, index)
    entry.arguments = arguments(source, tokens, index, close)
    index = close + 1
  end

  return entry, index
end
local function annotation(source, tokens, index)
  local entries = {}
  local target

  index = index + 1
  if tokens[index] and USE_SITE_TARGETS[tokens[index].word] and is_symbol(tokens[index + 1], ':') then
    target = tokens[index].word
    index = index + 2
  end

  if is_symbol(tokens[index], '[') then
    local close = closing(tokens, index)
    index = index + 1
    while index < close do
      local entry, after = annotation_entry(source, tokens, index)
      if entry then
        table.insert(entries, entry)
      end
      index = math.max(after, index + 1)
    end
    index = close + 1
  else
    local entry, after = annotation_entry(source, tokens, index)
    if entry then
      table.insert(entries, entry)
    end
    index = after
  end

  return entries, index, target
end

local function has_context(tokens, index)
  return is_word(tokens[index], 'context') and is_symbol(tokens[index + 1], '(')
end

local function starts_declaration(tokens, index)
  local token = tokens[index]
  local starts = is_symbol(token, '@')
    or has_context(tokens, index)
    or MODIFIERS[token.word]
    or DECLARATIONS[token.word]
  if not starts then
    return false
  end

  local previous = tokens[index - 1]
  if token.newline then
    if not previous then
      return true
    end
    if CONTINUING_WORDS[previous.word] then
      return false
    end
    if previous.kind ~= 'symbol' or not CONTINUES[previous.text] then
      return true
    end
    local before = tokens[index - 2]
    return (previous.text == '+' or previous.text == '-')
      and is_symbol(before, previous.text)
      and before.to + 1 == previous.from
  end

  return is_symbol(previous, ';') or is_symbol(previous, '}')
end
local function next_declaration(tokens, index)
  local depth = 0

  for cursor = index + 1, #tokens do
    local token = tokens[cursor]
    if depth == 0 and starts_declaration(tokens, cursor) then
      return cursor
    end
    if token.kind == 'symbol' then
      if OPENING[token.text] then
        depth = depth + 1
      elseif CLOSING[token.text] then
        depth = math.max(depth - 1, 0)
      end
    end
  end

  return #tokens + 1
end

local function path_until_line_end(tokens, index)
  local segments = {}
  local alias
  local wildcard = false

  while tokens[index] and not tokens[index].newline and not is_symbol(tokens[index], ';') do
    local token = tokens[index]
    if is_word(token, 'as') and is_ident(tokens[index + 1]) and not tokens[index + 1].newline then
      alias = tokens[index + 1].text
      index = index + 1
    elseif token.kind == 'ident' then
      table.insert(segments, token.text)
    elseif is_symbol(token, '*') then
      wildcard = true
    end
    index = index + 1
  end

  return table.concat(segments, '.'), index, alias, wildcard
end

local function read_function(source, tokens, index)
  local cursor = index + 1
  local name

  while tokens[cursor] do
    local token = tokens[cursor]
    if is_symbol(token, '<') then
      cursor = closing_angle(tokens, cursor) + 1
    elseif token.kind == 'ident' then
      name = token
      cursor = cursor + 1
    elseif is_symbol(token, '.') or is_symbol(token, '?') then
      cursor = cursor + 1
    elseif is_symbol(token, '@') then
      local _, after = annotation(source, tokens, cursor)
      cursor = math.max(after, cursor + 1)
    elseif is_symbol(token, '(') then
      if name then
        break
      end
      cursor = closing(tokens, cursor) + 1
    else
      return nil, cursor
    end
  end

  if not name or not tokens[cursor] then
    return nil, cursor
  end

  local close = closing(tokens, cursor)
  local parameter_annotations = {}
  local depth = 0
  local inside = cursor
  while inside < close do
    local token = tokens[inside]
    if token.kind == 'symbol' and OPENING[token.text] then
      depth = depth + 1
      inside = inside + 1
    elseif token.kind == 'symbol' and CLOSING[token.text] then
      depth = depth - 1
      inside = inside + 1
    elseif depth == 1 and is_symbol(token, '@') then
      local entries, after = annotation(source, tokens, inside)
      vim.list_extend(parameter_annotations, entries)
      inside = math.max(after, inside + 1)
    else
      inside = inside + 1
    end
  end

  return { name = name.text, line = name.line, parameter_annotations = parameter_annotations }, close
end
function M.read(source)
  local tokens = M.tokens(source)
  local file = { file_annotations = {}, imports = {}, functions = {}, misread = {} }
  local index = 1

  while index <= #tokens do
    local start = index
    local annotations = {}
    local annotated_line

    while tokens[index] do
      local token = tokens[index]
      if is_symbol(token, '@') then
        local entries, after, target = annotation(source, tokens, index)
        if target == 'file' then
          vim.list_extend(file.file_annotations, entries)
        else
          annotated_line = annotated_line or token.line
          vim.list_extend(annotations, entries)
        end
        index = math.max(after, index + 1)
      elseif MODIFIERS[token.word] then
        index = index + 1
      elseif has_context(tokens, index) then
        index = closing(tokens, index + 1) + 1
      else
        break
      end
    end

    local token = tokens[index]
    local keyword = token and token.word

    if not token then
      if annotated_line then
        table.insert(file.misread, annotated_line)
      end
    elseif keyword == 'package' then
      local name, after = path_until_line_end(tokens, index + 1)
      file.package = name ~= '' and name or nil
      index = after
    elseif keyword == 'import' then
      local fqn, after, alias, wildcard = path_until_line_end(tokens, index + 1)
      table.insert(file.imports, { fqn = fqn, alias = alias, wildcard = wildcard })
      index = after
    elseif keyword == 'fun' and not is_word(tokens[index + 1], 'interface') then
      local read, at = read_function(source, tokens, index)
      if read then
        read.annotations = annotations
        table.insert(file.functions, read)
      elseif annotated_line then
        table.insert(file.misread, annotated_line)
      end
      index = next_declaration(tokens, at)
    elseif DECLARATIONS[keyword] or CONTINUATIONS[keyword] then
      index = next_declaration(tokens, index)
    else
      if annotated_line then
        table.insert(file.misread, annotated_line)
      end
      index = next_declaration(tokens, index)
    end

    if index <= start then
      index = start + 1
    end
  end

  return file
end

return M
