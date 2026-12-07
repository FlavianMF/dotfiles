local function open_diff(state)
  local node = state.tree:get_node()
  if not node or node.type == "directory" then
    return
  end
  local path = node:get_id()
  vim.cmd("DiffviewOpen --selected-file=" .. vim.fn.fnameescape(path))
end

return {
  "nvim-neo-tree/neo-tree.nvim",
  opts = {
    source_selector = {
      winbar = true,
      sources = {
        { source = "filesystem", display_name = " 󰉓 Files " },
        { source = "buffers", display_name = " 󰈚 Buffers " },
        { source = "git_status", display_name = " 󰊢 Git " },
      },
    },
    window = {
      mappings = {
        -- <C-b> fecha a árvore também dentro dela (o padrão rola o preview)
        ["<C-b>"] = "close_window",
        ["<S-h>"] = "prev_source",
        ["<S-l>"] = "next_source",
        ["gd"] = { open_diff, desc = "Git Diff (Diffview)" },
      },
    },
    filesystem = {
      window = {
        mappings = {
          ["<S-h>"] = "prev_source",
          ["<M-h>"] = "toggle_hidden",
        },
      },
    },
    git_status = {
      window = {
        mappings = {
          ["<CR>"] = { open_diff, desc = "Git Diff (Diffview)" },
        },
      },
    },
  },
}
