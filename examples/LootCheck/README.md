# LootCheck

Track one of 12 fictional drops in a native scroll frame. This example saves the item ID, restores the selected drop after reload and highlights it with a gold bookmark. The included TGA artwork is used in the game and the browser preview.

[Set up a working folder](../../docs/visual-setup.md#preview-a-test-without-installing-playwright) with `ct` on PATH and a writable copy of the entire `examples/LootCheck` folder, including `Media`. Run the commands below from that working folder. Leave the installed toolkit unchanged. The example supports Classic Era and Forever. No game assets or Pillow are needed for the synthetic preview.

| Restored after reload | Same saved ID, wrong scroll position |
| --- | --- |
| ![The gold bookmark and full Emberglass Blade name appear in the bottom row.](../../docs/images/lootcheck.png) | ![The preview still shows Emberglass Blade, but the list starts at Oathkeeper.](../../docs/images/lootcheck-scroll-bug.png) |

Both images come from the running addon in CheckThat’s browser renderer with a substitute font.

## Preview the selection and reload

```sh
ct test examples/LootCheck --name "tracked drop survives reload" --render build/loot-first-look
```

Open `build/loot-first-look/index.html` in your browser. Choose a client and compare the `loot.track` and `loot.visible` checkpoints. Emberglass Blade should be tracked, bookmarked and visible at the end of the list.

Replay a separate offline scenario that deliberately loses the scroll position.

```sh
ct test examples/LootCheck --name "replay the scroll bug" --render build/loot-bug
```

Open `build/loot-bug/index.html`. At `bug.saved-but-hidden`, the saved ID is still 8112, but Emberglass Blade is outside the list viewport. At `bug.recovered`, another reload restores it to view. The test passes when it detects the intended bad state and confirms recovery. The game addon contains no bug simulation.

## Verify the three checks

[Install Playwright and Chromium](../../docs/visual-setup.md#set-up-automated-browser-checks) for automated browser checks.

```sh
ct check-plan examples/LootCheck examples/LootCheck/plans/rendered.yaml --visual --visual-profile synthetic --build-dir build/loot-rendered --out build/loot-rendered.json
ct compile examples/LootCheck/plans/rendered.yaml -o build/lootcheck.ct
```

- Lua checks the saved ID (8112), restoration on reload and the scroll position (350).
- The browser makes a real pointer click on Emberglass Blade and checks that the Lua callback runs once. After reload it checks the tracked name for text, fit and visible paint.
- A player checks the full name and gold bookmark in WoW without scrolling. The native game's font and layout can differ from those in the synthetic browser.

Expect four passing rendered cards, two per client, in `build/loot-rendered.json`. The reload card executes in the simulator and has no separate browser check.

## Check in game

Install LootCheck beside CheckThat 1.6.0 or newer, including the `Media` folder. Enable both addons. *(Note: this demo addon declares `## Dependencies: CheckThat` in its TOC so it stays strictly a test-plan showcase; in a production addon, keep CheckThat optional and guard every `CheckThat.*` call—see [Make your addon testable](../../docs/debug-logging.md).)* Use one character with the client in English and start out of combat.

Type `/ct import` and paste the contents of `build/lootcheck.ct`. Type `/ct start LootCheck`.

Click Emberglass Blade once, even if it is already tracked. Press **Last** first if needed. The first card advances automatically. Press **Run** on the reload card. After reload the final card measures the restored position.

Without scrolling, check that the full name Emberglass Blade and its gold bookmark are visible at the bottom of the list. Press **Pass** if both are visible, **Partial** if the name is clipped, or **Fail** if the drop or bookmark is missing. When the run is complete, type `/reload` to save the result.
