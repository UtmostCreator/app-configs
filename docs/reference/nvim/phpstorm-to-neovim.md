---
documentation:
  schema_version: 1
  id: DOC-0151
  kind: reference
  status: active
  summary: "Find a PhpStorm shortcut and see how to do the same in Neovim"
  review:
    approval_ref: unknown
    summary_by: agent
---

# PhpStorm shortcuts in Neovim

Know the PhpStorm shortcut, but not the Neovim one? Search this page for it.

- **In Neovim or a browser:** search for the shortcut as PhpStorm writes it, such as `Shift+F6`.
- **In a terminal, from the repository folder:** this finds `Ctrl+F` without `Ctrl+F12`, because of the backticks:

  ```bash
  rg -F '`Ctrl+F`' docs/reference/nvim/phpstorm-to-neovim.md
  ```

You can also search for the action, such as "rename".

## What works today

| Works now | Meaning | Rows |
| --- | --- | --- |
| `yes` | Works with the Neovim set-up in this repository | 149 |
| `server` | The key exists, but needs a PHP language server. None is installed | 39 |
| `planned` | Needs a plugin or a `Space` key that is [only planned](../../plans/nvim-defaults.md) | 24 |
| `outside` | Another program does it, such as `lazygit` | 15 |
| `no` | No real equal. The row gives the nearest way | 20 |
| | **Total** | **247** |

A **language server** is a program that reads your code and tells the editor where things are defined and used. PhpStorm has this built in; Neovim needs it installed.

In a `yes` row, "Planned" names a shorter key that may come later. "Today" in another row gives a weaker way that already works.

## Before you start

- Press `Esc` first. Keys such as `dd` work in Normal mode, not while you type.
- Type a command that starts with `:` in full, then press `Enter`.
- Two keys with a space between them are pressed one after the other: `Ctrl+W d` is `Ctrl+W`, then `d`.
- Capital letters matter: `P` is `Shift+P`.
- **Indenting writes tabs.** This set-up has no indent settings yet, so `>>`, `==`, `gg=G` and new lines put tabs into PHP files. Run `:set expandtab shiftwidth=4` first, each time you start Neovim.

These PhpStorm habits do something else in Neovim:

| You press | Neovim does | Use instead |
| --- | --- | --- |
| `Ctrl+Z` | Leaves Neovim and shows the shell. Type `fg` to return | `u` |
| `Ctrl+S` | Nothing in Normal mode. The file is **not** saved | `:w` |
| `Ctrl+V` | Starts a block selection | `"+p` |
| `Ctrl+W` | Waits for a window command. While typing, deletes a word | `viw` |
| `Ctrl+Y` | Scrolls one line | `dd` |
| `Ctrl+D` | Moves half a page down | `yyp` |
| `Ctrl+F` | Moves one page down | `/` |
| `Ctrl+R` | Redoes the last undone change | `:%s/old/new/gc` |

## Coming from this repository's VS Code keys

The [VS Code key file](../../../home/.chezmoitemplates/vscode/keybindings.json) follows PhpStorm for most keys. 127 of its 174 shortcuts (different spellings of one key counted once) are in the tables below. The other 47 exist only in VS Code; find them in the [VS Code comparison](keymap.md).

Some keys do something else there than in PhpStorm. The tables below follow PhpStorm. The main differences:

| Key | In PhpStorm | In the VS Code file | In Neovim, for the VS Code meaning |
| --- | --- | --- | --- |
| `Alt+Left`, `Alt+Right` | Previous, next tab | Back, forward | `Ctrl+O`, `Ctrl+I` |
| `Alt+2` | Bookmarks | Search | `:grep text`, then `:copen` |
| `Alt+3` | Find results | Git | `lazygit` in a terminal |
| `Ctrl+[`, `Ctrl+]` | Start, end of the code block | Indent less, more | `<<`, `>>` |
| `Ctrl+N` | Go to class | New file | `:enew` |
| `Ctrl+Shift+M` | Matching brace | Problems | `:lua vim.diagnostic.setqflist()` |
| `Ctrl+Shift+T` | Go to test | Reopen the closed file | `:browse oldfiles` |
| `Alt+F2` | Open in browser | Rename the file | `:!git mv % new/path.php` |

## The shortcuts

No mark: from JetBrains' keymap page. †: from its reference card. ‡: from one of its topic pages.

### General

| PhpStorm | What it does | In Neovim | Works now |
| --- | --- | --- | --- |
| `Ctrl+Alt+S` | Settings | `:e ~/.config/nvim/init.lua`; edit the repository copy to keep a change | yes |
| `` Ctrl+` `` | Switch colour scheme or keymap ‡ | `:colorscheme `, then `Tab` | yes |

### Find and replace

| PhpStorm | What it does | In Neovim | Works now |
| --- | --- | --- | --- |
| `Double Shift` | Search Everywhere | `Space Space`. Today: `:e **/part*` then `Tab` for files, `:grep text` for text | planned |
| `Ctrl+F` | Find | `/` | yes |
| `F3` | Find Next / Move to Next Occurrence | `n` | yes |
| `Shift+F3` | Find Previous / Move to Previous Occurrence | `N` | yes |
| `Ctrl+R` | Replace | `:%s/old/new/gc` | yes |
| `Ctrl+Shift+F` | Find in Files | `:grep text`, then `:copen`. Planned: `Space f g` | yes |
| `Ctrl+Shift+R` | Replace in Files | `:grep old`, then `:cdo s/old/new/gc \| update`. Planned: `Space s r` | yes |
| `Ctrl+F3` | Next Occurrence of the Word at Caret | `*` | yes |
| `Ctrl+Shift+N` | Go to File | `:e **/part*`, then `Tab`. Planned: `Space f f` | yes |
| `Ctrl+F12` | File Structure | `gO` | server |
| `Ctrl+Alt+Shift+N` | Go to Symbol | `:lua vim.lsp.buf.workspace_symbol()` | server |
| `Ctrl+Shift+A` | Find Action | Type `:` and part of a command, then `Tab`. Planned: `Space f c` | yes |

### Go to code

| PhpStorm | What it does | In Neovim | Works now |
| --- | --- | --- | --- |
| `Alt+F7` | Find Usages | `grr`. Today: `:grep name` finds the text | server |
| `Ctrl+B` | Go to Declaration or Usages | `Ctrl+]`. Today: `gd` finds it inside this file, by text | server |
| `Ctrl+Shift+B` | Go to Type Declaration | `grt` | server |
| `Ctrl+Alt+F7` | Show Usages | `grr` | server |
| `Ctrl+U` | Go to Super Method | No key. Go to the parent class name and use `Ctrl+]` | no |
| `Ctrl+Alt+B` | Go to Implementation(s) | `gri` | server |
| `Ctrl+Shift+F7` | Highlight Usages in File | `*` highlights the same word | yes |
| `Ctrl+N` | Go to class † | `:lua vim.lsp.buf.workspace_symbol()`. Today: `:e **/Name.php` | server |
| `Ctrl+Click` | Go to declaration † | `Ctrl+]` | server |
| `Ctrl+Shift+I` | Quick definition † | `Ctrl+W ]` opens it in a split | server |
| `F4` | Edit source † | `Enter` in a result list; `gf` on a file name | yes |
| `Ctrl+F7` | Find usages in file † | `:vimgrep /\<name\>/ %`, then `:copen` | yes |
| `Ctrl+Shift+T` | Go to test, or back ‡ | No key. `:e **/NameTest.php`, then `Tab` | no |
| `Ctrl+H` | Type hierarchy ‡ | `:lua vim.lsp.buf.typehierarchy('subtypes')`, if the server offers it | server |
| `Ctrl+Shift+H` | Method hierarchy ‡ | No equal; `gri` lists implementations | no |
| `Ctrl+Alt+H` | Call hierarchy ‡ | `:lua vim.lsp.buf.incoming_calls()`, if the server offers it | server |

### Move between files and places

| PhpStorm | What it does | In Neovim | Works now |
| --- | --- | --- | --- |
| `Ctrl+G` | Go to Line/Column | `:120` or `120G`; column too: `:call cursor(120,5)` | yes |
| `Ctrl+Tab` | Switcher | `Ctrl+^` for the previous file, `:ls` for the list. Planned: `Space f b` | yes |
| `Alt+F1` | Select In | `:e %:h` opens the folder of this file | yes |
| `Ctrl+E` | Recent Files | `:browse oldfiles`. Planned: `Space f r` | yes |
| `Alt+Shift+C` | Recent Changes | `:packadd nvim.undotree`, then `:Undotree` | yes |
| `Ctrl+Shift+Backspace` | Last Edit Location | `g;` | yes |
| `Ctrl+Alt+Left` | Back | `Ctrl+O` | yes |
| `Ctrl+Alt+Right` | Forward | `Ctrl+I` | yes |
| `Alt+Right` | Select Next Tab | `]b` | yes |
| `Alt+Left` | Select Previous Tab | `[b` | yes |
| `F11` | Toggle Anonymous Bookmark | `ma` sets it, `:delmarks a` removes it | yes |
| `Ctrl+Shift+[digit]` | Toggle Bookmark with Digit | `mA`: a capital letter works across files | yes |
| `Ctrl+F11` | Toggle Bookmark with Mnemonic | `mA`: a capital letter works across files | yes |
| `Shift+F11` | Show All Bookmarks | `:marks` | yes |
| `Ctrl+[digit]` | Go to Bookmark with Digit | `'A` | yes |
| `Ctrl+Shift+F11` | Show Mnemonic Bookmarks | `:marks` | yes |
| `Ctrl+Alt+Down` | Next Occurrence | `]q` in a result list | yes |
| `Ctrl+Alt+Up` | Previous Occurrence | `[q` in a result list | yes |
| `Alt+Home` | Navigation bar ‡ | `:e %:h` opens the folder of this file | yes |
| `Alt+Q` | Show the enclosing method or class ‡ | No equal; `[[` jumps to it, `Ctrl+O` returns | no |
| `Ctrl+Alt+.` | Go to custom folding region ‡ | No equal; search for its comment with `/` | no |
| `Ctrl+F4` | Close the editor tab † | `:bd`. Planned: `Space b d` | yes |
| `Escape` | Return to the editor from a tool window † | `Ctrl+W p` | yes |
| `Alt+Shift+F` | Add to Favorites † | `mA`: a capital letter works across files | yes |

### Basic editing

| PhpStorm | What it does | In Neovim | Works now |
| --- | --- | --- | --- |
| `Ctrl+X` | Cut | Select with `v`, then `"+d` | yes |
| `Ctrl+C` | Copy | Select with `v`, then `"+y` | yes |
| `Ctrl+V` | Paste | `"+p`; while typing, `Ctrl+R` then `+` | yes |
| `Ctrl+Alt+Shift+V` | Paste as Plain Text | `"+p` | yes |
| `Ctrl+Shift+V` | Paste from History | `:registers`, then for example `"1p` | yes |
| `Ctrl+Shift+C` | Copy Paths | `:let @+ = expand('%:p')` | yes |
| `Ctrl+Alt+Shift+C` | Copy Reference | `:let @+ = expand('%') . ':' . line('.')` | yes |
| `Ctrl+S` | Save All | `:wa` (this file: `:w`) | yes |
| `Ctrl+Z` | Undo | `u` | yes |
| `Ctrl+Shift+Z` | Redo | `Ctrl+R` | yes |
| `Tab` | Indent Selection | `>` on a selection, `>>` on a line | yes |
| `Shift+Tab` | Unindent Line or Selection | `<` on a selection, `<<` on a line | yes |
| `Ctrl+Alt+I` | Auto-Indent Lines | `==` on a line, `=` on a selection | yes |
| `Shift+Enter` | Start New Line | `o` | yes |
| `Ctrl+Alt+Enter` | Start New Line Before Current | `O` | yes |
| `Ctrl+Y` | Delete Line | `dd` | yes |
| `Ctrl+Shift+J` | Join Lines | `J` | yes |
| `Ctrl+D` | Duplicate Line or Selection | `yyp`; on a selection `:t'>` | yes |
| `Ctrl+Shift+U` | Toggle Case | `g~iw` on a word, `~` on a selection | yes |
| `Ctrl+Alt+Shift+Insert` | Scratch File | `:enew`, then `:setlocal buftype=nofile` | yes |
| `Shift+F4` | Open Source in New Window | `Ctrl+W s` splits; `Ctrl+W T` moves it to a new tab | yes |
| `Alt+Shift+.` | Increase Font Size in All Editors | The terminal sets the font size | outside |
| `Alt+Shift+,` | Decrease Font Size in All Editors | The terminal sets the font size | outside |
| `Ctrl+Enter` | Split the line at the caret † | `i`, `Enter`, `Esc` | yes |
| `Ctrl+Delete` | Delete to word end † | `dw` | yes |
| `Ctrl+Backspace` | Delete to word start † | `db`; while typing `Ctrl+W` | yes |
| `Ctrl+Shift+Delete` | Unwrap or remove the surrounding statement ‡ | No equal; `%` finds the other brace, then delete both lines | no |

### Coding assistance

| PhpStorm | What it does | In Neovim | Works now |
| --- | --- | --- | --- |
| `Alt+Enter` | Show Intention Actions | `gra` | server |
| `Ctrl+Space` | Basic Completion | `Ctrl+X Ctrl+O`. Today: `Ctrl+N` completes words from open files | server |
| `Ctrl+Shift+Space` | Type-Matching Completion | `Ctrl+X Ctrl+O` | server |
| `Ctrl+Alt+Space` | Second Basic Completion | `Ctrl+X Ctrl+O`; file names today: `Ctrl+X Ctrl+F` | server |
| `Ctrl+Shift+Enter` | Complete Current Statement | `A;` then `Esc` adds the `;` only | yes |
| `Ctrl+Alt+L` | Reformat Code | `Space c f`. Today: `gg=G` repairs indentation only | planned |
| `Ctrl+P` | Parameter Info | `Ctrl+S` while typing | server |
| `Ctrl+Q` | Quick Documentation | `K` | server |
| `Ctrl+Shift+Up` | Move Statement Up | One line: `:m -2`. Selection: `:m '<-2` | yes |
| `Ctrl+Shift+Down` | Move Statement Down | One line: `:m +1`. Selection: `:m '>+1` | yes |
| `Ctrl+Alt+Shift+Left` | Move Element Left | Retype it, or `di"` and paste | no |
| `Ctrl+Alt+Shift+Right` | Move Statement Right | Retype it, or `di"` and paste | no |
| `Alt+Shift+Up` | Move Line Up | `:m -2` | yes |
| `Alt+Shift+Down` | Move Line Down | `:m +1` | yes |
| `Ctrl+/` | Comment with Line Comment | `gcc`; selection `gc`. In PHP it writes `/* … */`, not `//` | yes |
| `Ctrl+Shift+/` | Comment with Block Comment | `gcc`; selection `gc`. In PHP each line gets its own `/* … */` | yes |
| `Ctrl+Alt+T` | Surround With | Select, `c`, type the opening line, `Ctrl+R "`, type the closing line | yes |
| `Alt+Insert` | Generate | `gra`, if the server offers it | server |
| `Ctrl+O` | Override methods † | `gra`, if the server offers it | server |
| `Ctrl+I` | Implement methods † | `gra`, if the server offers it | server |
| `Ctrl+J` | Insert live template † | No template set is planned | no |
| `Ctrl+Alt+J` | Surround with live template ‡ | No template set is planned | no |
| `Ctrl+Alt+O` | Optimize imports ‡ | `gra`, if the server offers it | server |
| `Ctrl+Alt+Shift+L` | Reformat file dialog ‡ | `Space c f` | planned |
| `Ctrl+Shift+P` | Type of the expression ‡ | `K` | server |
| `Shift+F1` | External documentation ‡ | `:Open https://www.php.net/strlen` (put the function name last) | yes |

### Caret navigation

| PhpStorm | What it does | In Neovim | Works now |
| --- | --- | --- | --- |
| `Ctrl+Left` | Move Caret to Previous Word | `b` | yes |
| `Ctrl+Right` | Move Caret to Next Word | `w` | yes |
| `Home` | Move Caret to Line Start | `0`; first letter: `^` | yes |
| `End` | Move Caret to Line End | `$` | yes |
| `Ctrl+Shift+M` | Move Caret to Matching Brace | `%` | yes |
| `Ctrl+[` | Move Caret to Code Block Start | `[{` | yes |
| `Ctrl+]` | Move Caret to Code Block End | `]}` | yes |
| `Alt+Down` | Next Method | `]]` in PHP files | yes |
| `Alt+Up` | Previous Method | `[[` in PHP files | yes |
| `Ctrl+Page Up` | Move Caret to Page Top | `H` | yes |
| `Ctrl+Page Down` | Move Caret to Page Bottom | `L` | yes |
| `Page Up` | Page Up | `Ctrl+B`; half a page: `Ctrl+U` | yes |
| `Page Down` | Page Down | `Ctrl+F`; half a page: `Ctrl+D` | yes |
| `Ctrl+Home` | Move Caret to Text Start | `gg` | yes |
| `Ctrl+End` | Move Caret to Text End | `G` | yes |

### Select text

| PhpStorm | What it does | In Neovim | Works now |
| --- | --- | --- | --- |
| `Ctrl+A` | Select All | `ggVG` | yes |
| `Shift+Left` | Left with Selection | `v` then `h` | yes |
| `Shift+Right` | Right with Selection | `v` then `l` | yes |
| `Ctrl+Shift+Left` | Move Caret to Previous Word with Selection | `v` then `b` | yes |
| `Ctrl+Shift+Right` | Move Caret to Next Word with Selection | `v` then `w` | yes |
| `Shift+Home` | Move Caret to Line Start with Selection | `v` then `0` | yes |
| `Shift+End` | Move Caret to Line End with Selection | `v` then `$` | yes |
| `Shift+Up` | Up with Selection | `V` then `k` | yes |
| `Shift+Down` | Down with Selection | `V` then `j` | yes |
| `Ctrl+Shift+[` | Move Caret to Code Block Start with Selection | `v` then `[{` | yes |
| `Ctrl+Shift+]` | Move Caret to Code Block End with Selection | `v` then `]}` | yes |
| `Ctrl+Shift+Page Up` | Move Caret to Page Top with Selection | `v` then `H` | yes |
| `Ctrl+Shift+Page Down` | Move Caret to Page Bottom with Selection | `v` then `L` | yes |
| `Shift+Page Up` | Page Up with Selection | `v` then `Ctrl+B` | yes |
| `Shift+Page Down` | Page Down with Selection | `v` then `Ctrl+F` | yes |
| `Ctrl+Shift+Home` | Move Caret to Text Start with Selection | `v` then `gg` | yes |
| `Ctrl+Shift+End` | Move Caret to Text End with Selection | `v` then `G` | yes |
| `Ctrl+W` | Extend Selection | `viw`, `vi(`, `vi{`, `vip` choose the size directly. With a server: `v`, then `an` repeatedly | yes |
| `Ctrl+Shift+W` | Shrink Selection | With a server: `in` while selecting | server |

### Multiple carets and selection ranges

| PhpStorm | What it does | In Neovim | Works now |
| --- | --- | --- | --- |
| `Alt+Click` | Add/Remove Caret | No free-form carets. Repeat a change with `.` | no |
| `Alt+Shift+Insert` | Toggle Column Selection Mode | `Ctrl+V` | yes |
| `Double Ctrl + Up` | Clone Caret Above | `Ctrl+V`, move, then `I` or `A`, type, `Esc` | yes |
| `Double Ctrl + Down` | Clone Caret Below | `Ctrl+V`, move, then `I` or `A`, type, `Esc` | yes |
| `Alt+Shift+G` | Add Caret to Each Line in Selection | Select lines with `V`, then `:norm A;` (adds `;` to each) | yes |
| `Alt+J` | Add Selection for Next Occurrence | `*N`, `cgn`, type, `Esc`; then `.` for each next one | yes |
| `Ctrl+Alt+Shift+J` | Select All Occurrences | `:%s/old/new/g` | yes |
| `Alt+Shift+J` | Deselect Last Occurrence | Skip one with `n`, or take back with `u` | yes |
| `Alt+Shift+Middle-Click` | Create Rectangular Selection | `Ctrl+V`, then move | yes |
| `Alt+Shift+Click` | Drag to Create Rectangular Selection | `Ctrl+V`, then move | yes |
| `Ctrl+Alt+Shift+Click` | Drag to Create Multiple Rectangular Selections | One block at a time: `Ctrl+V` | no |

### Code folding

Run `:set foldmethod=indent` first. Without it there is nothing to fold.

| PhpStorm | What it does | In Neovim | Works now |
| --- | --- | --- | --- |
| `Ctrl+NumPad +` | Expand | `zo` | yes |
| `Ctrl+NumPad -` | Collapse | `zc` | yes |
| `Ctrl+Alt+NumPad +` | Expand Recursively | `zO` | yes |
| `Ctrl+Alt+NumPad -` | Collapse Recursively | `zC` | yes |
| `Ctrl+Shift+NumPad +` | Expand All | `zR` | yes |
| `Ctrl+Shift+NumPad -` | Collapse All | `zM` | yes |
| `Ctrl+.` | Fold Selection | `:set foldmethod=manual`, select, then `zf` | yes |
| `Ctrl+NumPad *, 1` | Expand to level 1 ‡ | `:set foldlevel=1` | yes |
| `Ctrl+Shift+NumPad *, 1` | Expand all to level 1 ‡ | `:set foldlevel=1` | yes |

### Code analysis

Neovim shows no PHP errors until a language server or checker is installed.

| PhpStorm | What it does | In Neovim | Works now |
| --- | --- | --- | --- |
| `Ctrl+F1` | Error Description | `Ctrl+W d` | server |
| `F2` | Next Highlighted Error | `]d` | server |
| `Shift+F2` | Previous Highlighted Error | `[d` | server |
| `Ctrl+Alt+Shift+I` | Run Inspection by Name | Run the check in a terminal, for example PHPStan | outside |
| `Alt+Shift+I` | Inspect this file † | `:lua vim.diagnostic.setqflist()` | server |
| `Ctrl+Alt+Shift+H` | Change the highlighting level ‡ | `:lua vim.diagnostic.enable(false)` hides all; `true` shows them | yes |

### Refactorings

| PhpStorm | What it does | In Neovim | Works now |
| --- | --- | --- | --- |
| `Ctrl+Alt+Shift+T` | Refactor This | `gra` | server |
| `Shift+F6` | Rename | `grn`. Today: `:%s/\<old\>/new/gc` in this file | server |
| `Ctrl+F6` | Change Signature | No equal; edit it, then check the callers with `grr` | no |
| `Ctrl+Alt+N` | Inline | Select, then `gra`, if the server offers it | server |
| `F6` | Move | `gra`, if the server offers it. Move the file only: `:!git mv % new/path.php` | server |
| `Ctrl+Alt+M` | Extract Method | Select, then `gra`, if the server offers it | server |
| `Ctrl+Alt+F` | Introduce Field | Select, then `gra`, if the server offers it | server |
| `Ctrl+Alt+P` | Introduce Parameter | No equal in the planned set-up | no |
| `Ctrl+Alt+V` | Introduce Variable | Select, then `gra`, if the server offers it | server |
| `Alt+Delete` | Safe Delete | `grr` must show no use, then delete it | server |
| `F5` | Copy † | `:saveas new.php` copies the file; rename the class yourself | yes |
| `Ctrl+Alt+C` | Extract constant † | Select, then `gra`, if the server offers it | server |

### Run and debug

The debugger is planned and not installed. The `:Dap…` commands come with that plugin and were not tested here.

| PhpStorm | What it does | In Neovim | Works now |
| --- | --- | --- | --- |
| `Double Ctrl` | Run Anything | `:!command`. Planned: `Space r r` | yes |
| `Shift+F10` | Run context configuration | `:!php %` runs this file. Planned: `Space r r` | yes |
| `Alt+Shift+F10` | Run | `:!command`. Planned: `Space r r` | yes |
| `Shift+F9` | Debug context configuration | `Space d c` | planned |
| `Alt+Shift+F9` | Debug | `Space d c` | planned |
| `Ctrl+Alt+F5` | Attach to Process | `Space d c`, then choose the entry | planned |
| `Ctrl+F2` | Stop | After the debugger is set up: `:DapTerminate`. A `:!` command stops with `Ctrl+C` | planned |
| `F9` | Resume Program | `Space d c` | planned |
| `Ctrl+Shift+F2` | Stop Background Processes | No equal; close its `:terminal` with `:bd!` | no |
| `F8` | Step Over | After the debugger is set up: `:DapStepOver` | planned |
| `Alt+Shift+F8` | Force Step Over | No separate version; use the normal step | no |
| `F7` | Step Into | After the debugger is set up: `:DapStepInto` | planned |
| `Shift+F7` | Smart Step Into | No separate version; use the normal step | no |
| `Alt+Shift+F7` | Force Step Into | No separate version; use the normal step | no |
| `Shift+F8` | Step Out | After the debugger is set up: `:DapStepOut` | planned |
| `Alt+F9` | Run To Cursor | After the debugger is set up: `:lua require('dap').run_to_cursor()` | planned |
| `Ctrl+Alt+F9` | Force Run To Cursor | No separate version; use the normal step | no |
| `Alt+F10` | Show Execution Point | After the debugger is set up: `:lua require('dap').focus_frame()` | planned |
| `Alt+F8` | Evaluate Expression | After the debugger is set up: `:DapEval` | planned |
| `Ctrl+Alt+F8` | Quick Evaluate Expression | After the debugger is set up: `:DapEval` | planned |
| `Ctrl+F8` | Toggle Line Breakpoint | `Space d b` | planned |
| `Ctrl+Alt+Shift+F8` | Toggle Temporary Line Breakpoint | No equal; `Space d b` twice | no |
| `Ctrl+Shift+F8` | View Breakpoints | After the debugger is set up: `:lua require('dap').list_breakpoints()` | planned |
| `Ctrl+Shift+F8` | Edit Breakpoint | After the debugger is set up: `:lua require('dap').set_breakpoint(vim.fn.input('Condition: '))` | planned |
| `Ctrl+Shift+F10` | Run the test or file at the caret † | `Space t t`. Today: `:!vendor/bin/phpunit %` | planned |
| `Ctrl+F5` | Rerun tests ‡ | `Space t t` | planned |
| `Ctrl+Shift+X` | Run command line † | `:!command` | yes |
| `Alt+F2` | Open in browser ‡ | `:!xdg-open %` (Linux) | yes |
| `Ctrl+Enter` | Run the HTTP request at the caret ‡ | `Space r h` | planned |

### Build

| PhpStorm | What it does | In Neovim | Works now |
| --- | --- | --- | --- |
| `Ctrl+Alt+Insert` | New in This Directory | `:e %:h/name.php`, then `:w` | yes |
| `Ctrl+F9` | Build Project | `:make`, or `:!command`. Planned: `Space r r` | yes |
| `Ctrl+Shift+F9` | Rebuild | `:make`, or `:!command`. Planned: `Space r r` | yes |

### Git

| PhpStorm | What it does | In Neovim | Works now |
| --- | --- | --- | --- |
| `` Alt+` `` | VCS Operations Popup | `lazygit` in a terminal. Planned: `Space g g` | outside |
| `Ctrl+K` | Commit | `lazygit`, then `c`. Planned: `Space g g` | outside |
| `Ctrl+T` | Update Project | `lazygit`, then `p` | outside |
| `Ctrl+Alt+Z` | Rollback | `lazygit`, then `d` on the file: this throws your change away | outside |
| `Ctrl+Shift+K` | Push | `lazygit`, then `P` | outside |
| `Ctrl+Alt+Shift+Down` | Next Change | `Space g h` for changes in a file. Today: `]c`, only while comparing | planned |
| `Ctrl+Alt+Shift+Up` | Previous Change | `Space g h` for changes in a file. Today: `[c`, only while comparing | planned |
| `Ctrl+Alt+K` | Commit and push ‡ | `lazygit`: `c`, then `P` | outside |

### Diff Viewer

Start with `:vert diffsplit other.php`, or `nvim -d one.php two.php` in a terminal.

| PhpStorm | What it does | In Neovim | Works now |
| --- | --- | --- | --- |
| `Ctrl+D` | Show Diff (comparing files) | `lazygit` shows it. Planned: `Space g d` | outside |
| `Ctrl+D` | Compare Files (comparing files) | `:vert diffsplit other.php` | yes |
| `F7` | Next Difference (comparing files) | `]c` | yes |
| `Shift+F7` | Previous Difference (comparing files) | `[c` | yes |
| `Ctrl+Alt+R` | Accept Left Side (comparing files) | In the file to change: `do` takes the other side | yes |
| `Ctrl+Alt+A` | Accept Right Side (comparing files) | In the file to change: `do` takes the other side | yes |
| `Ctrl+Shift+Tab` | Select Opposite Diff Pane (comparing files) | `Ctrl+W w` | yes |
| `Ctrl+Shift+D` | Show Diff Settings Popup (comparing files) | `:set diffopt?` shows them | yes |

### Tool windows

| PhpStorm | What it does | In Neovim | Works now |
| --- | --- | --- | --- |
| `Alt+2` | Show Bookmarks window | `:marks` | yes |
| `Alt+7` | Show Structure window | `gO` | server |
| `Alt+3` | Show Find window | `:copen` | yes |
| `Alt+6` | Show Problems window | `:lua vim.diagnostic.setqflist()`. Planned: `Space x x` | server |
| `Alt+4` | Show Run window | `:terminal`. Planned: `Space r r` | yes |
| `Alt+5` | Show Debug window | `Space d u` | planned |
| `Alt+8` | Show Services window | No equal; use a terminal | outside |
| `Alt+9` | Show Version Control window | `lazygit`. Planned: `Space g g` | outside |
| `Alt+0` | Show Commit window | `lazygit`. Planned: `Space g g` | outside |
| `Shift+Escape` | Hide Active Tool Window | `Ctrl+W c` | yes |
| `Ctrl+Shift+F12` | Hide All Tool Windows | `Ctrl+W o` | yes |
| `F12` | Jump to Last Tool Window | `Ctrl+W p` | yes |
| `Ctrl+Alt+Shift+Left` | Stretch to Left | `Ctrl+W <` narrower | yes |
| `Ctrl+Alt+Shift+Right` | Stretch to Right | `Ctrl+W >` wider | yes |
| `Ctrl+Alt+Shift+Up` | Stretch to Top | `Ctrl+W +` taller | yes |
| `Ctrl+Alt+Shift+Down` | Stretch to Bottom | `Ctrl+W -` shorter | yes |
| `Alt+1` | Show Project window | `:e .` lists the folder. Planned: `Space e` | yes |
| `Alt+F12` | Show Terminal window | `:terminal`; leave typing with `Ctrl+\ Ctrl+N` | yes |
| n/a | Show Database window | No equal; use a database program | outside |
| `Ctrl+Alt+F11` | Full screen † | The terminal or desktop does this | outside |

## Limits and sources

- PhpStorm side: the default "Windows" keymap of PhpStorm 2026.3, which JetBrains' card calls "Windows & Linux". Read on 2026-12-23: the [keymap page](https://www.jetbrains.com/help/phpstorm/reference-keymap-win-default.html) (206 different shortcuts here), the [reference card](https://resources.jetbrains.com/storage/products/phpstorm/docs/PhpStorm_ReferenceCard.pdf) and 31 topic pages (41 more).
- This is not every action. PhpStorm's own settings (Keymap) list more than these pages. Also left out: macOS keys, database keys, keys inside the terminal window, and keys you added yourself.
- On GNOME, the desktop may use some `Ctrl+Alt` and `Alt+F` keys before PhpStorm sees them.
- Neovim side: version 0.13.0 on Linux. About 90 keys and commands from the `yes` rows were run on a sample PHP file, with this repository's set-up; Copilot was off. The `server`, `planned` and `outside` rows were not run.
- Neovim's own PHP completion (`Ctrl+X Ctrl+O` without a server) stops with error `E565` in this version.
- To learn the basics, use the [cheat sheet](cheatsheet.md).
