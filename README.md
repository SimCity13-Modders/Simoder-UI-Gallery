# Simoder UI Gallery

Simoder UI Gallery is a developer mod for SimCity (2013). It opens a standalone, non-modal window for browsing native SimCity `scrui` controls exposed through Simoder, exploring Simoder UI Kit components, and previewing components from other mods. Simoder Base supplies the main catalog.

![Simoder UI Gallery in SimCity showing the component drawer and the StandardButton playground](docs/gallery-in-game.png)

*The StandardButton playground in SimCity (2013).*

## Requirements and installation

- SimCity (2013) for Windows on a game build supported by [Simoder](https://github.com/SimCity13-Modders/Simoder#dependencies--requirements).
- A compatible Simoder runtime and [Simoder Base](https://github.com/SimCity13-Modders/Simoder-Base). The runtime loads the Gallery's Luau scripts directly. The SDK is optional for authoring.
- Simoder UI Inspector (`simoder.ui_inspector`) is optional and requires approval for **Inspect Panel** and **Pick Element**.

1. Close SimCity and follow the [Simoder installation guide](https://github.com/SimCity13-Modders/Simoder#installation) to install the runtime and Base.
2. Copy `mod.toml`, `scripts/`, and `locs/` from this repository into `<SimCity Install>/mods/simoder.ui_gallery/`. The manifest must be directly inside that folder.
3. Launch SimCity and enable **Simoder UI Gallery (DevTools)** in the in-game **Mods** window. Open **Development** and choose **Open UI Gallery**, or use the default **Ctrl+Alt+G** shortcut to toggle the window.

## Explore components

Use the search box or expand folders in the navigation drawer. Search matches names, folder paths, descriptions, source references, and example titles and descriptions. Select a component or expand its row to jump directly to an example.

| View | What you can do |
| --- | --- |
| **Playground** | Change the properties exposed by the entry, try a different stage backdrop, and inspect recent interaction events. Use **Reset Props** to restore the entry's initial state. **Compare: Vanilla vs Custom** appears for entries that supply an original-control preview. |
| **Documentation** | Read the component overview and any supplied source references, property descriptions, and notes on styling and child composition. |
| **Examples** | Open a rendered example and use **Language** and **Copy Code** to copy available Luau, TSX, or JSX snippets. The preview comes from the registered renderer, and the snippets are supplied by the entry author. |

Use **Mirror in Game** to display the active preview in the game HUD. Turn it off or close the Gallery to remove the mirror. Gallery interface strings are available in English and Polish.

![Workflow diagram showing components from Simoder Base and other mods feeding a searchable catalog with Playground, Documentation, and Examples views](docs/gallery-workflow.png)

## Register a component from your mod

The Gallery exports a ModInterfaces interface under `simoder.ui_gallery`. In your Luau mod's `onEnable(api)` callback, subscribe with `api.interfaces.whenAvailable` so registration can occur when the Gallery becomes available.

```luau
api.interfaces.whenAvailable("simoder.ui_gallery", function(gallery)
    gallery.registerComponent({
        id = "status_text",
        title = "Status text",
        path = { "My Mod", "Text" },
        summary = "Shows a short status message.",
        playground = {
            initialState = { message = "Ready" },
            render = function(state, kit)
                return kit.Text(state.message)
            end,
        },
        examples = {
            {
                id = "ready",
                title = "Ready state",
                codeLuau = 'kit.Text("Ready")',
                render = function(kit)
                    return kit.Text("Ready")
                end,
            },
        },
    })
end)
```

`registerComponent(spec)` (also exposed as `register`) requires a non-empty `id` and a `render(state, kit)` function on `playground` or on the entry itself. It returns an ID scoped to the calling mod. Use `unregister(entryId)` with the original local ID to remove your entry. `count()` returns the number of registered entries, and `open()` and `toggle()` control the window.

Use `path` for explicit folder segments, `props` and `notes` for documentation, and `examples` for named snippets and previews. An example renderer receives `kit` first and the current entry state second. The `codeLuau`, `codeTsx`, and `codeJsx` fields supply the snippets displayed by the language picker.

See the [Simoder SDK](https://github.com/SimCity13-Modders/Simoder-SDK) for API declarations and the [example mod installation guide](https://github.com/SimCity13-Modders/Simoder-Mod-Examples#installation) for runnable examples of the mod folder layout.

## Tests

Focused Luau tests live under `tests/`:

- `tests/tree_model_tests.luau` covers drawer path resolution, nested folders, search matching, origin labels and selection/expansion state.
- `tests/registration_tests.luau` covers owner-scoped registration, update/unregister/revoke behavior, the rendered Launcher window and tabs, and that examples come only from `examples`.

They run in the shared Luau VM harness from the [Simoder-DevTools](https://github.com/SimCity13-Modders/Simoder-DevTools) checkout:

```powershell
cargo test -p simoder-base-packager --test gallery_tests
```

Use the sibling checkout layout (or set `SIMODER_UI_GALLERY_DIR` and `SIMODER_BASE_DIR`).
