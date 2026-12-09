# devdocs.nvim

An offline [DevDocs.io](https://devdocs.io) documentation browser for Neovim 0.12+, inspired by Emacs's `devdocs.el`.

## Features

- **Zero external HTML converters**: Native Lua HTML-to-buffer renderer powered by Neovim's built-in Tree-sitter HTML parser (with a pure-Lua fallback), extmarks, aligned Unicode tables, and Tree-sitter syntax highlighting for `<pre>` code blocks.
- **Fast offline storage**: Async `curl` downloads via `vim.system`, atomic installs, C-speed `vim.mpack` index serialization, and a libuv TTL cache.
- **Idiomatic Neovim navigation**: Preserves all core Vim motions (`h/j/k/l`, `w/b/e`, `/`, `n/N`, `gg/G`, `y`, `v`) while providing `:help` / `:Man`-style bindings for links, history, headings, and pagination.
- **Universal pickers + Library API**: Works out of the box with `vim.ui.select`, auto-detects `snacks.picker`, `fzf-lua`, and `telescope.nvim` (with live rendered previews), and exposes a clean `require("devdocs")` Lua API.

## Requirements

- Neovim `>= 0.12`
- `curl` (for downloading documentation sets)
- Optional: Tree-sitter parsers for `html` and the languages you read (falls back gracefully to a built-in pure-Lua HTML parser and plain code blocks if not installed)
- Optional: `snacks.nvim`, `fzf-lua`, or `telescope.nvim` (auto-detected; defaults to built-in `vim.ui.select`)

## Installation

### `vim.pack` (Neovim 0.12+ built-in)

```lua
vim.pack.add({
  "https://github.com/ColderCube/devdocs.nvim",
})

require("devdocs").setup({
  -- optional configuration
})
```

### `lazy.nvim`

```lua
{
  "ColderCube/devdocs.nvim",
  cmd = {
    "DevdocsInstall",
    "DevdocsDelete",
    "DevdocsUpdateAll",
    "DevdocsLookup",
    "DevdocsPeruse",
    "DevdocsOpen",
    "DevdocsBookmark",
    "DevdocsSearch",
  },
  opts = {
    -- picker = "auto", -- "auto" | "select" | "snacks" | "fzf-lua" | "telescope"
  },
}
```

### `mini.deps`

```lua
MiniDeps.add("ColderCube/devdocs.nvim")
require("devdocs").setup()
```

### `packer.nvim`

```lua
use({
  "ColderCube/devdocs.nvim",
  config = function()
    require("devdocs").setup()
  end,
})
```

### `vim-plug`

```vim
Plug 'ColderCube/devdocs.nvim'
```

Then in your config:

```lua
require("devdocs").setup()
```

### `paq-nvim`

```lua
require("paq")({
  "ColderCube/devdocs.nvim",
})
require("devdocs").setup()
```

## Configuration

All options are optional. Below are the defaults passed to `require("devdocs").setup(opts)`:

```lua
require("devdocs").setup({
  -- Directory where downloaded docsets, MessagePack indexes, and bookmarks are stored
  data_dir = vim.fs.joinpath(vim.fn.stdpath("data"), "devdocs"),

  -- DevDocs site and CDN endpoints
  site_url = "https://devdocs.io",
  cdn_url = "https://documents.devdocs.io",

  -- Seconds to keep docs.json, indexes, and entry lists cached in memory
  cache_timeout = 900,

  -- Breadcrumb separator used in the winbar and picker annotations
  separator = " » ",

  -- Highlight <pre> code blocks using Tree-sitter highlight queries
  fontify_code_blocks = true,

  -- Picker backend: "auto" | "select" | "snacks" | "fzf-lua" | "telescope"
  -- "auto" checks snacks.picker -> fzf-lua -> telescope -> vim.ui.select
  picker = "auto",

  -- Map Neovim filetypes to one or more DevDocs slugs (version prefixes like "python" match "python~3.12")
  filetype_map = {
    sh = { "bash" },
    zsh = { "bash" },
    typescriptreact = { "typescript", "react" },
    javascriptreact = { "javascript", "react" },
    cpp = { "cpp" },
  },

  -- Custom HTML tag renderers keyed by doc slug, doc.type, or "*" (wildcard)
  -- Resolution order: user[slug] > user[doc.type] > user["*"] > built-ins
  rendering_functions = {
    -- Example:
    -- ["*"] = {
    --   mark = function(node, ctx, walk)
    --     ctx.emit_text("[")
    --     for _, child in ipairs(node.children or {}) do walk(child) end
    --     ctx.emit_text("]")
    --   end,
    -- },
  },

  -- Buffer-local keymaps in the viewer buffer (set `keymaps = false` to disable all,
  -- or set any individual action to `false` to disable just that mapping)
  keymaps = {
    follow_link = { "<CR>", "<C-]>", "L" },
    open_external = "gx",
    go_back = { "<C-t>", "<BS>", "H" },
    go_forward = "<S-BS>",
    next_link = "<Tab>",
    prev_link = "<S-Tab>",
    next_section = "]]",
    prev_section = "[[",
    next_entry = "]e",
    prev_entry = "[e",
    next_page = "]p",
    prev_page = "[p",
    first_page = "[P",
    last_page = "]P",
    outline = "gO",
    goto_target = "g.",
    copy_url = "gy",
    lookup = "gs",
    goto_page = "gp",
    peruse = "gd",
    close = "q",
  },
})
```

### Per-Buffer Docsets

When running `:DevdocsLookup`, docsets are resolved in this order:
1. Buffer-local `vim.b.devdocs_current_docs` (a string or list of slugs, e.g. `vim.b.devdocs_current_docs = { "lua~5.4", "vim" }`, or set interactively via `:DevdocsLookup!`).
2. `filetype_map[vim.bo.filetype]` matched against installed slugs.
3. Automatic prefix match of `vim.bo.filetype` against installed slugs (e.g. `python` → `python~3.12`).
4. Fallback to all installed docsets.

### Highlights

The renderer uses standard Neovim markup highlight groups (`@markup.heading.1`..`6`, `@markup.strong`, `@markup.italic`, `@markup.raw`, `@markup.link`, `@markup.quote`, `@markup.strikethrough`) plus:

- `DevdocsCodeBlock` (links to `NormalFloat` by default) — background/face applied to `<pre>` code blocks.

## Commands

| Command | Description |
|---|---|
| `:DevdocsInstall [slug]` | Download and install a docset (interactive picker if omitted) |
| `:DevdocsDelete [slug]` | Delete an installed docset |
| `:DevdocsUpdateAll` | Update all outdated installed docsets |
| `:DevdocsLookup[!]` | Look up entries for current buffer's filetype (`!` to choose docset) |
| `:DevdocsPeruse [slug]` | Browse a docset starting from its first page |
| `:DevdocsOpen <slug> <path>` | Open a specific docset page directly |
| `:DevdocsBookmark[!]` | Open saved bookmarks (`!` to bookmark current page) |
| `:DevdocsSearch [query]` | Search on devdocs.io in your browser |

## Viewer Keymaps (`filetype=devdocs`)

| Key | Action |
|---|---|
| `<CR>` / `<C-]>` / `L` | Follow link under cursor |
| `gx` | Open link (or current page) in browser |
| `<Tab>` / `<S-Tab>` | Jump to next / previous link |
| `<C-t>` / `<BS>` / `H` | History back |
| `<S-BS>` | History forward |
| `]]` / `[[` | Next / previous heading |
| `gO` | Page outline (headings picker) |
| `]e` / `[e` | Next / previous index entry |
| `]p` / `[p` | Next / previous page |
| `[P` / `]P` | First / last page |
| `g.` | Jump back to entry's `#fragment` anchor |
| `gy` | Yank live devdocs.io URL |
| `gs` / `gp` / `gd` | Lookup entry / Goto page / Peruse doc |
| `q` | Close viewer window |

## Testing

```bash
make test
```
