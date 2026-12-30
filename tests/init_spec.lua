local preview = require('compose-preview')

describe('source', function()
  local SAVED = 'package com.example\n\nfun saved() {}'
  local bufnr, file

  before_each(function()
    file = vim.fn.tempname() .. '.kt'
    vim.fn.writefile(vim.split(SAVED, '\n'), file)
    vim.cmd.edit(file)
    bufnr = vim.api.nvim_get_current_buf()
  end)

  after_each(function()
    vim.cmd('bwipeout!')
    vim.fn.delete(file)
  end)

  it('is the buffer when nothing is unsaved', function()
    assert.are.equal(SAVED, preview.source(bufnr))
  end)

  it('is the file on disk when the buffer has unsaved changes', function()
    vim.api.nvim_buf_set_lines(bufnr, 0, 1, false, {})

    assert.is_true(vim.bo[bufnr].modified)
    assert.are.equal(SAVED, preview.source(bufnr))
  end)

  it('is the buffer when the file was never written', function()
    vim.fn.delete(file)
    vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, { 'fun unsaved() {}' })

    assert.are.equal('fun unsaved() {}', preview.source(bufnr))
  end)
end)
