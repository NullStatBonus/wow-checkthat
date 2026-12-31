# PaintCheck

Shows how the [browser preview](../../docs/addon-tests.md#optional-browser-review) draws a gradient, an edit box without a template and text shadows. The test runs at default offline level 11: run `ct setup --ui-source` once ([Run Blizzard's own UI Lua](../../docs/offline-and-recordings.md#run-blizzards-own-ui-lua-optional)), or set `CT_TEST_LEVEL=9`.

```sh
ct test examples/PaintCheck --render build/paint
```

Open the HTML file in `build/paint`. To compare it with the game, copy `examples/PaintCheck` to the `Interface/AddOns` folder. The panel shows in the middle of the screen after login.
