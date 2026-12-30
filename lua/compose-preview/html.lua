local assets = require('compose-preview.assets')

local M = {}

local ENTITIES = {
  ['&'] = '&amp;',
  ['<'] = '&lt;',
  ['>'] = '&gt;',
  ['"'] = '&quot;',
  ["'"] = '&#39;',
}

function M.escape(text)
  return (tostring(text):gsub('[&<>"\']', ENTITIES))
end

local ICON = '<svg class="%s" viewBox="0 0 16 16" width="14" height="14" fill="none" stroke="currentColor" '
  .. 'stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">%s</svg>'

local COPY_BUTTON = table.concat({
  '<button type="button" id="copy-log" class="copy" aria-label="Copy the build log" title="Copy">',
  ICON:format(
    'icon-copy',
    '<rect x="5.5" y="5.5" width="8" height="8" rx="1.5"/><path d="M10.5 2.5h-6a2 2 0 0 0-2 2v6"/>'
  ),
  ICON:format('icon-copied', '<path d="M3 8.5l3.5 3.5L13 4.5"/>'),
  ICON:format('icon-failed', '<path d="M4 4l8 8M12 4l-8 8"/>'),
  '</button>',
})

local function render_card(item)
  local title = M.escape(item.label or item.name or '(unnamed)')

  if item.loading then
    return ('<div class="card loading"><div class="card-title">%s</div><div class="card-body"><div class="skeleton"></div></div></div>'):format(
      title
    )
  end

  if not item.ok or not item.image_src then
    return ('<div class="card failed"><div class="card-title">%s</div><div class="error">Failed to render. See the build log.</div></div>'):format(
      title
    )
  end

  local body = ('<div class="card-body"><img src="%s" alt="%s"></div>'):format(M.escape(item.image_src), title)

  return ('<div class="card"><div class="card-title">%s</div>%s</div>'):format(title, body)
end

function M.build(opts)
  local items = opts.items or {}
  local parts = {}

  local function add(line)
    table.insert(parts, line)
  end

  add('<!doctype html>')
  add('<html lang="en"><head><meta charset="utf-8">')
  add(('<title>%s - Compose Preview</title>'):format(M.escape(opts.title or 'Compose Preview')))
  add('<meta name="viewport" content="width=device-width, initial-scale=1">')
  add(('<style>%s</style>'):format(assets.style()))
  add('</head><body>')

  add('<header>')
  add(('<h1>%s</h1>'):format(M.escape(opts.title or 'Compose Preview')))
  if #items > 0 or not opts.global_error then
    add(('<span class="meta">%d previews</span>'):format(#items))
  end
  if opts.generated_at then
    add(('<span class="meta">%s</span>'):format(M.escape(opts.generated_at)))
  end
  if opts.loading then
    add(('<span class="meta step" id="step">%s</span>'):format(M.escape(opts.step or '')))
  end
  add('</header>')

  if opts.global_error then
    add(('<div class="banner">%s</div>'):format(M.escape(opts.global_error)))
  end

  if opts.loading or opts.log then
    local open = opts.loading or opts.global_error ~= nil
    for _, item in ipairs(items) do
      open = open or (not item.loading and not item.ok)
    end

    add(('<details class="log"%s><summary>Build log</summary>'):format(open and ' open' or ''))
    local text = M.escape(table.concat(opts.log or {}, '\n'))
    if opts.failures and #opts.failures > 0 then
      text = ('%s\n<span id="failures">%s</span>'):format(text, M.escape(table.concat(opts.failures, '\n')))
    end

    add('<div class="log-box">')
    add(COPY_BUTTON)
    add(('<pre id="log">%s</pre>'):format(text))
    add('</div>')
    add('</details>')
  end

  if #items > 0 then
    add('<div class="grid">')
    for _, item in ipairs(items) do
      add(render_card(item))
    end
    add('</div>')
  elseif not opts.loading and not opts.global_error then
    add('<p class="empty">No @Preview to show.</p>')
  end

  if opts.loading then
    add('<script>window.__composePreviewLoading = true;</script>')
  end

  if opts.token then
    add(('<script>window.__composePreviewToken = "%s";</script>'):format(M.escape(opts.token)))
    add(('<script>%s</script>'):format(assets.script()))
  end

  add('</body></html>')

  return table.concat(parts, '\n')
end

function M.token_script(token)
  return ('window.__composePreviewLatest = "%s";'):format(M.escape(token))
end

return M
