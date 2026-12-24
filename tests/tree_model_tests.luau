--[[ @summary Focused Luau tests for the UI Gallery navigation tree model (`scripts/tree_model.luau`). ]]

local TreeModel = require("../scripts/tree_model")

local function assertEq(actual, expected, message)
    if actual ~= expected then
        error(string.format("%s: expected %s, got %s", message, tostring(expected), tostring(actual)), 2)
    end
end

local kit = {
    Custom = {
        TreeTable = function(props) return props end,
        TreeTableRow = function(props) return props end,
    },
}

local function t(key) return key end

local function entry(overrides)
    local out = {
        fullId = "mod.entry",
        id = "entry",
        ownerModId = "mod",
        ownerModName = "Mod",
        origin = "Mod",
        title = "Entry",
        summary = "",
        sourceRef = "",
        category = "General",
        path = nil,
        examples = {},
    }
    for k, v in pairs(overrides or {}) do
        out[k] = v
    end
    return out
end

local function collectFullIds(folder, out)
    for _, item in ipairs(folder.items) do
        table.insert(out, item.fullId)
    end
    for _, name in ipairs(folder.folderOrder) do
        collectFullIds(folder.folders[name], out)
    end
end

local function matchingEntries(query, entries)
    local root = TreeModel.groupAndFilter(entries, query)
    local out = {}
    collectFullIds(root, out)
    return out
end

local function contains(list, value)
    for _, item in ipairs(list) do
        if item == value then return true end
    end
    return false
end

return {
    onEnable = function()
        -- Explicit path segments win; empty segments are ignored and fallback builds owner + category.
        assertEq(table.concat(TreeModel.resolvePath(entry({ path = { "Alpha", "", "Beta" } })), "/"), "Alpha/Beta", "explicit path")
        assertEq(table.concat(TreeModel.resolvePath(entry({ path = { "", "" }, ownerModName = "Hydro", category = "Forms/Buttons" })), "/"), "Hydro/Forms/Buttons", "path fallback")
        assertEq(table.concat(TreeModel.resolvePath({ fullId = "mod.bare", title = "Bare" }), "/"), "Mods/General", "default path")
        assertEq(table.concat(TreeModel.resolvePath({ ownerModName = "Mod", category = "" }), "/"), "Mod", "empty category adds no segment")

        local entries = {
            entry({
                fullId = "base.standard_button",
                title = "StandardButton",
                path = { "Vanilla (scrui)", "Buttons" },
                origin = "vanilla",
                summary = "Primary action",
                sourceRef = "0xABCD",
                examples = { { id = "ex1", title = "Click me", description = "Press" } },
            }),
            entry({
                fullId = "base.custom_slider",
                title = "Custom.Slider",
                path = { "Custom (Scalable)", "Forms" },
                origin = "SIMODER",
                category = "Forms/Controls",
            }),
            entry({
                fullId = "mod.status_text",
                title = "Status text",
                ownerModName = "Hydro Systems",
                origin = "Hydro Systems",
                category = "Text/Tools",
                examples = { { id = "ready", title = "Ready state", description = "Idle label" } },
            }),
        }

        -- groupAndFilter builds nested folders in first-seen order and preserves item membership.
        local root, searching = TreeModel.groupAndFilter(entries, "  ")
        assertEq(searching, false, "blank query is not a search")
        assertEq(#root.folderOrder, 3, "top-level folder count")
        assertEq(root.folderOrder[1], "Vanilla (scrui)", "first folder order")
        assertEq(root.folders["Vanilla (scrui)"].folderOrder[1], "Buttons", "nested folder order")
        assertEq(#root.folders["Vanilla (scrui)"].folders.Buttons.items, 1, "nested item count")
        assertEq(root.folders["Hydro Systems"].folders.Text.folders.Tools.items[1].fullId, "mod.status_text", "fallback nesting")

        -- Search matches title, id, summary, source reference, origin, path and example text.
        assert(contains(matchingEntries("standard", entries), "base.standard_button"), "title search")
        assert(contains(matchingEntries("0xabcd", entries), "base.standard_button"), "sourceRef search")
        assert(contains(matchingEntries("PRIMARY", entries), "base.standard_button"), "summary search")
        assert(contains(matchingEntries("hydro", entries), "mod.status_text"), "origin/owner search")
        assert(contains(matchingEntries("idle label", entries), "mod.status_text"), "example description search")
        assert(contains(matchingEntries("ready state", entries), "mod.status_text"), "example title search")
        assert(contains(matchingEntries("vanilla (scrui) buttons", entries), "base.standard_button"), "path search")
        assertEq(#matchingEntries("no-such-component", entries), 0, "unmatched search")
        local emptyRoot, emptySearching = TreeModel.groupAndFilter(entries, "no-such-component")
        assertEq(emptySearching, true, "non-blank search flag")
        assertEq(#emptyRoot.folderOrder, 0, "empty search has no folders")

        -- resolveOriginLabel maps canonical markers, returns custom origin verbatim and falls back to owner.
        assertEq(TreeModel.resolveOriginLabel(t, { origin = "SIMODER" }), "originCustom", "SIMODER origin")
        assertEq(TreeModel.resolveOriginLabel(t, { origin = " custom " }), "originCustom", "custom origin")
        assertEq(TreeModel.resolveOriginLabel(t, { origin = "vanilla" }), "originVanilla", "vanilla origin")
        assertEq(TreeModel.resolveOriginLabel(t, { origin = "HydroMod", ownerModId = "alpha.hydro" }), "HydroMod", "custom label")
        assertEq(TreeModel.resolveOriginLabel(t, { origin = "mod", ownerModName = "Hydro Systems" }), "Hydro Systems", "mod fallback name")
        assertEq(TreeModel.resolveOriginLabel(t, { origin = "", ownerModId = "alpha.hydro" }), "alpha.hydro", "empty origin fallback")
        assertEq(TreeModel.resolveOriginLabel(t, {}), "originMod", "missing origin fallback")

        -- buildDrawerTree renders nested rows, example sub-rows, selection/expansion state and counts.
        local state = {
            search = "",
            expandedFolders = {},
            expandedComponents = {},
            selectedId = "base.standard_button",
            activeTab = "docs",
            selectedExampleId = nil,
        }
        local tree = TreeModel.buildDrawerTree(kit, t, entries, state)
        assertEq(#tree.columns, 2, "tree columns")
        assertEq(#tree.rows, 3, "top-level tree rows")
        local folderRow = tree.rows[1]
        assertEq(folderRow.id, "folder_Vanilla (scrui)", "folder row id")
        assertEq(folderRow.badge, "1", "folder badge count")
        assertEq(folderRow.expanded, true, "folder expanded by default")
        local buttonsFolder = folderRow.children[1]
        assertEq(buttonsFolder.id, "folder_Vanilla (scrui)/Buttons", "nested folder row id")
        local componentRow = buttonsFolder.children[1]
        assertEq(componentRow.id, "nav_base.standard_button", "component row id")
        assertEq(componentRow.active, true, "selected component active on docs tab")
        assertEq(componentRow.cells[1], "originVanilla", "vanilla origin cell")
        assertEq(#componentRow.children, 1, "example sub-row rendered")
        assertEq(componentRow.children[1].id, "navex_base.standard_button::ex1", "example row id")
        assertEq(componentRow.expanded, false, "component collapsed unless selected on examples tab")

        state.selectedId = "base.standard_button"
        state.activeTab = "examples"
        state.selectedExampleId = "ex1"
        local expandedTree = TreeModel.buildDrawerTree(kit, t, entries, state)
        local selectedRow = expandedTree.rows[1].children[1].children[1]
        assertEq(selectedRow.expanded, true, "selected component expands examples")
        assertEq(selectedRow.children[1].active, true, "selected example active")
        assertEq(expandedTree.selectedId, "nav_base.standard_button", "tree selectedId prefix")

        state.expandedFolders["Vanilla (scrui)"] = false
        local collapsedTree = TreeModel.buildDrawerTree(kit, t, entries, state)
        assertEq(collapsedTree.rows[1].expanded, false, "folder collapse respected")

        local searchState = {
            search = "custom",
            expandedFolders = { ["Custom (Scalable)"] = false },
            expandedComponents = {},
            selectedId = nil,
            activeTab = "playground",
        }
        local searchTree = TreeModel.buildDrawerTree(kit, t, entries, searchState)
        assertEq(#searchTree.rows, 1, "search hides non-matching folders")
        assertEq(searchTree.rows[1].expanded, true, "search expands matching folders")
        local searchComponentRow = searchTree.rows[1].children[1].children[1]
        assertEq(searchComponentRow.id, "nav_base.custom_slider", "search match row")
        assertEq(searchComponentRow.cells[1], "originCustom", "custom origin cell")
    end,
}
