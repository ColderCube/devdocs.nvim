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
| `<CR>` / `<C-]>` | Follow link under cursor |
| `gx` | Open link (or current page) in browser |
| `<Tab>` / `<S-Tab>` | Jump to next / previous link |
| `<C-t>` / `<BS>` | History back |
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
