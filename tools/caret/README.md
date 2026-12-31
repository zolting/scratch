# Caret

[paths.json](paths.json) contains Scratch’s 48 Caret drawings on a 20-unit grid. Each drawing has a rounded stroke and a solid, cut-ended detail. The two layers can take different inks on an enabled tool.

Edit the paths, then run the following from the repository root.

```sh
uv run tools/caret/generate.py
tools/blood-queue test src/ui/blocks/caret_tests.blood
```

Keep the generated [drawing commands](../../src/ui/blocks/caret_draw.blood) with the source paths. Only regeneration needs Python. The app draws curves directly, uses even-odd fills triangulated ahead of time, and requests exact coverage at every internal mesh edge. The [renderer](../../src/ui/blocks/caret.blood) adjusts stroke weight for small sizes and caches each drawing by shape, size and inks.

Use a Caret name directly for an action with a distinct meaning. Common platform symbol names are mapped at the view boundary. Keep labels, focus and interaction on the enclosing control. A drawing is decorative and should never be the only way to identify an action.
