# Scratch source map

[main.blood](main.blood) selects the default Blood UI window, classic mode, CLI commands or performance workloads. All folders here share the root [package](../package.blood) and the `scratch` namespace. A folder groups related files and their tests. The prefixes keep filenames unique when searching by name.

## Where to start

| Change | Files |
| --- | --- |
| Window layout or input | [Host and event loop](ui/shell/bui_host.blood), [scene](ui/shell/bui_shell.blood), [live resize](ui/shell/bui_resize.blood) |
| Mac windows and tab dragging | [Windows and note ownership](ui/windows/), [menu bar commands](ui/shell/bui_menu.blood), [native menus and drag preview](macos/windows.m) |
| Block editing | [Document model](editor/model.blood), [undo](editor/history.blood), [Blood UI editor](ui/editor/), [block controls](ui/blocks/) |
| Markdown editing | [Source ranges](editor/markdown/markdown_source.blood), [Live layout and controls](ui/editor/bui_markdown_live.blood), [line wrapping](ui/editor/bui_editor_layout.blood), [table editing](ui/editor/bui_markdown_grid.blood), [code fences](ui/editor/bui_markdown_snippets.blood) |
| Markdown navigation and data | [Sections](ui/editor/bui_markdown_sections.blood), [links](ui/editor/bui_markdown_links.blood), [slash menu](ui/editor/bui_markdown_slash.blood), [value projection](editor/markdown/markdown_values.blood), [live reports](ui/editor/bui_markdown_values.blood) |
| Markdown sharing | [HTML paste](ui/editor/bui_markdown_web.blood), [snapshot and export](ui/editor/bui_markdown_export.blood), [macOS printing and clipboard](macos/markdown.m) |
| Markdown preview | [Markdown reader](editor/markdown/markdown_reader.blood), [editor media](ui/editor/bui_editor_media.blood), [preview selection](ui/editor/bui_markdown_select.blood) |
| EPUB reader | [macOS shell](macos/reader/reader.m), [getting around](macos/reader/navigation.js), [margin](macos/reader/margin.js), [selection toolbar](macos/reader/selection.js), [questions](macos/reader/questions.js), [model menu](macos/reader/models.js), [word card](macos/reader/words.js), [index of questions](macos/reader/index.js), [contents](macos/reader/contents.js), [book summaries](macos/reader/map.js), [document](books/epub_document.blood), [quotes](ui/books/epub_quotes.blood), [look](ui/books/epub_look.blood), [Book inspection](books/epub.blood), [chapter loader](books/epub_archive.blood), [selection probe](ui/books/epub_page.blood), [results](../docs/epub/foundations.md) |
| Notes and projects | [Library and persistence](library/), [Blood UI store](ui/store/), [projects](projects/), [workspace and tiles](workspace/) |
| Navigation and capture | [Search and palette](search/), [capture](capture/), [Scratchpad capture, stack and recovery](ui/pad/), [Blood UI navigation](ui/library/) |
| Interactive documents | [Folio](folio/), [components](folio/components/), [Mermaid](folio/mermaid/), [Blood UI rendering](ui/folio/) |
| Block questions | [Scope and dispatch](ui/agent/bui_ask.blood), [palette and activity](ui/agent/bui_ask_draw.blood) |
| Chat | [Conversation state](ui/agent/bui_drafts.blood), [model picker and favorites](ui/agent/bui_models.blood), [composer](ui/agent/bui_composer.blood), [draft review](ui/agent/bui_drafts_review.blood), [external proposals](ui/agent/bui_agent_beside.blood), [launcher](agents/bridge.c), [providers and history](../tools/agent_drafts.py) |
| Agent commands | [CLI](agents/transport/agent_cli.blood), [MCP](agents/transport/agent_mcp.blood), [dispatch](agents/agent_dispatch.blood), [Blood UI handlers](ui/agent/) |
| Other block features | [Images and canvas](media/), [calculators, conversions and inspectors](tools/), [syntax highlighting](editor/syntax/) |
| Platform and appearance | [macOS bindings](macos/), [themes](appearance/), [core control styles](ui/settings/bui_core.blood), [Caret icons](ui/blocks/caret.blood), [classic window](classic/), [bundle resources](../packaging/macos/) |
| Cross-feature checks | [Integration tests](integration/), [benchmark workloads](benchmarks/), [Blood UI stress test](ui/bui_stress.blood) |

## Development

Run Blood from the repository root. For example, to inspect the editor and run its model tests, use

```sh
blood map src/editor/ --outline
blood test src/editor/model_tests.blood
```

Keep feature tests beside the implementation. Some tests also read the [guides](../docs/) and [demo fixtures](../Demos/). See [Build and verify](../README.md#build-and-verify) for the full suite and app bundle.
