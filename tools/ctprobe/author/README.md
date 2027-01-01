# CTProbe for addon authors

Copy only the `CTProbe` folder beside your addon in `Interface/AddOns`. If you used a research build, replace its addon folder first. Leave the saved variables in `WTF` alone. No companion addon is needed.

The recorder waits for a command. Use a test character and only request calls you understand. A query name alone cannot guarantee a call is safe. Keep the saved file private.

| Goal | In game |
| --- | --- |
| Record a single answer | `/ctp record C_Item.GetItemNameByID(6948)` |
| Record the built-in sample | `/ctp record` |
| Capture a vendor window | `/ctp record arm merchant`, then open the vendor and check `/ctp record status` |
| Compare clicks, editing, dragging and timers | `/ctp behavior` out of combat. Wait for the timer confirmation. |

Use `/reload` to save. For [recorded calls](../../docs/offline-and-recordings.md#record-what-your-addon-needs), import the saved `CTProbe.lua` with `ct recordings`. For [live verification](../../docs/verification.md#verify-both-clients), pass the saved file for each client to `ct verify-addon`. Disable CTProbe when done.

The other folders here support offline comparisons. The [research probe](https://github.com/NullStatBonus/wow-checkthat/tree/main/tools/ctprobe) is for maintainers who need to recalibrate the simulator.
