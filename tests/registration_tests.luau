--[[ @summary Focused Luau tests for UI Gallery registration ownership and window rendering (`scripts/init.luau`). ]]

local Gallery = require("../scripts/init")

local function assertEq(actual, expected, message)
    if actual ~= expected then
        error(string.format("%s: expected %s, got %s", message, tostring(expected), tostring(actual)), 2)
    end
end

local function assertTrue(value, message)
    if not value then
        error(message, 2)
    end
end

local function assertErr(fn, needle, message)
    local ok, err = pcall(fn)
    assertTrue(not ok, message .. ": expected an error")
    assertTrue(string.find(tostring(err), needle, 1, true) ~= nil, message .. ": unexpected error: " .. tostring(err))
end

local function buildKit()
    local kindMap = {
        AppBar = "custom_app_bar",
        LauncherShell = "launcher_shell",
        PreviewStage = "preview_stage",
        Tab = "tab",
        Tabs = "custom_tabs",
        TreeTable = "tree_table",
        TreeTableRow = "tree_table_row",
        WindowControls = "custom_window_controls",
    }
    local function makeNode(kind)
        local resolvedKind = kindMap[kind] or kind
        return function(props, ...)
            if type(props) == "table" then
                props.kind = props.kind or resolvedKind
                return props
            end
            return { kind = resolvedKind, text = tostring(props or ""), extra = { ... } }
        end
    end
    local kit = {
        Tones = { Danger = "danger", Muted = "muted", Primary = "primary" },
        NativeClasses = { PanelRecessed = "PanelRecessed" },
        Custom = {},
    }
    for _, name in ipairs({ "Badge", "Checkbox", "CodeBlock", "Divider", "Input", "MutedText", "Panel", "PreviewStage", "Row", "SplitView", "StandardButton", "Tab", "Text", "Title" }) do
        kit[name] = makeNode(name)
    end
    for _, name in ipairs({ "Accordion", "AccordionItem", "AppBar", "Button", "ComboBox", "ConfirmButton", "LauncherShell", "Slider", "StandardButton", "Tabs", "TreeTable", "TreeTableRow", "WindowControls" }) do
        kit.Custom[name] = makeNode(name)
    end
    return kit
end

local function makeHarness()
    local exported = nil
    local revokeListener = nil
    local opened = {}
    local handler = nil
    local closed = false
    local api = {
        ui = {
            kit = buildKit(),
            register = function(_spec) end,
            remove = function(_id) end,
        },
        i18n = { t = function(key) return "[" .. tostring(key) .. "]" end },
        windows = {
            open = function(spec, onEvent)
                for key in pairs(opened) do opened[key] = nil end
                for key, value in pairs(spec) do opened[key] = value end
                handler = onEvent
            end,
            close = function(_id) closed = true end,
            wasOpenBeforeReload = function(_id) return false end,
        },
        interfaces = {
            export = function(iface) exported = iface end,
            onModRevoked = function(listener) revokeListener = listener end,
        },
        devTools = { register = function(_desc, _cb) end },
        keybinds = { register = function(_desc, _cb) end },
    }
    Gallery.onEnable(api)
    return {
        iface = exported,
        opened = function() return opened end,
        handler = function() return handler end,
        closed = function() return closed end,
        revoke = function(modId)
            if revokeListener then revokeListener(modId) end
        end,
    }
end

local function forEachNode(node, fn)
    if type(node) ~= "table" then return end
    fn(node)
    for _, key in ipairs({ "children", "rows", "items", "toolbar", "tabs", "drawer", "content" }) do
        if type(node[key]) == "table" then
            for _, child in ipairs(node[key]) do
                forEachNode(child, fn)
            end
        end
    end
    if type(node.appBar) == "table" then forEachNode(node.appBar, fn) end
    if type(node.windowControls) == "table" then forEachNode(node.windowControls, fn) end
end

local function findById(node, id)
    local found = nil
    forEachNode(node, function(candidate)
        if found == nil and candidate.id == id then found = candidate end
    end)
    return found
end

local function findIdsByPrefix(node, prefix)
    local out = {}
    forEachNode(node, function(candidate)
        if type(candidate.id) == "string" and string.sub(candidate.id, 1, #prefix) == prefix then
            table.insert(out, candidate.id)
        end
    end)
    return out
end

local function registerRenderCard(iface, summary)
    return iface.registerComponent({
        id = "render_card",
        title = "Render Card",
        summary = summary or "Renderer card summary",
        sourceRef = "src/alpha",
        path = { "Alpha Mod", "Cards" },
        notes = "Alpha notes",
        props = { { name = "label", type = "string", default = "nil", description = "Label text" } },
        playground = {
            initialState = { label = "Hello", width = 40 },
            defaultWidth = 40,
            defaultHeight = 30,
            controls = {
                { key = "label", label = "Label", kind = "input" },
                { key = "width", label = "Width", kind = "slider", min = 10, max = 80, step = 2 },
            },
            render = function(s, kit)
                return kit.Custom.StandardButton({ id = "preview_btn", label = s.label })
            end,
            renderVanilla = function(s, kit)
                return kit.StandardButton({ id = "vanilla_btn", label = s.label })
            end,
        },
        examples = {
            {
                id = "ready",
                title = "Ready example",
                description = "Ready description",
                codeLuau = "kit.Text('Ready')",
                codeTsx = "export default null",
                render = function(kit) return kit.Text("Ready") end,
            },
        },
    }, { modId = "alpha.mod", modName = "Alpha Mod" })
end

return {
    onEnable = function()
        local h = makeHarness()
        local iface = h.iface
        assertTrue(iface ~= nil, "gallery must export an interface")
        assertEq(iface.count(), 0, "standalone gallery starts empty")

        -- Registration validation and owner scoping.
        assertErr(function()
            iface.registerComponent({ title = "No id", playground = { render = function(_s, kit) return kit.Text("x") end } }, { modId = "alpha.mod" })
        end, "UI_GALLERY_ENTRY_ID_REQUIRED", "missing id")
        assertErr(function()
            iface.registerComponent({ id = "no_render", title = "No Render" }, { modId = "alpha.mod" })
        end, "UI_GALLERY_ENTRY_RENDER_REQUIRED", "missing render")

        local alphaId = registerRenderCard(iface, "Renderer card summary")
        assertEq(alphaId, "alpha.mod.render_card", "owner-scoped id")
        local betaId = iface.register({
            id = "plain_card",
            title = "Plain Card",
            playground = { render = function(_s, kit) return kit.Text("Plain") end },
        }, { modId = "beta.mod", modName = "Beta Mod" })
        assertEq(betaId, "beta.mod.plain_card", "register alias scoped id")
        assertEq(iface.count(), 2, "two entries registered")

        -- Re-registering an owner-scoped id updates in place and keeps the order/count.
        local updatedId = registerRenderCard(iface, "Updated summary")
        assertEq(updatedId, alphaId, "update keeps scoped id")
        assertEq(iface.count(), 2, "update keeps count")

        -- Renderer: open the LauncherShell window and inspect the built node tree.
        iface.open()
        local opened = h.opened()
        assertTrue(opened ~= nil, "open must call windows.open")
        assertTrue(type(h.handler()) == "function", "open must pass a window event handler")
        assertEq(opened.node.kind, "launcher_shell", "root shell")
        assertEq(findById(opened.node, "gallery_app_bar").kind, "custom_app_bar", "AppBar rendered")
        assertTrue(findById(opened.node, "gallery_window_controls") ~= nil, "WindowControls rendered")
        local tree = findById(opened.node, "gallery_nav_treetable")
        assertTrue(tree ~= nil, "TreeTable drawer rendered")
        assertEq(#tree.rows, 2, "TreeTable drawer lists both mod folders")
        assertEq(tree.rows[1].id, "folder_Alpha Mod", "Alpha folder row")
        assertEq(tree.rows[1].children[1].id, "folder_Alpha Mod/Cards", "nested Alpha folder row")
        assertEq(tree.rows[1].children[1].children[1].id, "nav_alpha.mod.render_card", "Alpha entry row")
        assertTrue(findById(opened.node, "preview_btn") ~= nil, "playground renderer output shown")
        assertEq(findById(opened.node, "preview_btn").label, "Hello", "initial playground state")
        local tabs = findById(opened.node, "gallery_page_tabs")
        assertTrue(tabs ~= nil and #tabs.tabs == 3, "playground/docs/examples tabs")
        assertEq(tabs.tabs[3].badge, "1", "examples tab badge")
        local windowsControls = findById(opened.node, "gallery_window_controls")
        assertEq(windowsControls.maximized, false, "window starts restored")

        local handler = h.handler()
        -- Side-by-side comparison and reset-size controls.
        handler({ action = "gallery_toggle_compare" })
        assertTrue(findById(opened.node, "gallery_compare_grid") ~= nil, "compare split renders")
        assertTrue(findById(opened.node, "preview_btn") ~= nil, "custom preview rendered in compare")
        assertTrue(findById(opened.node, "vanilla_btn") ~= nil, "vanilla preview rendered in compare")
        handler({ action = "gallery_reset_size" })
        handler({ action = "gallery_toggle_compare" })
        assertTrue(findById(opened.node, "gallery_compare_grid") == nil, "compare toggles off")

        -- Maximize synchronization.
        handler({ action = "window_maximized_changed", value = "true" })
        assertEq(findById(opened.node, "gallery_window_controls").maximized, true, "window controls reflect maximize")
        handler({ action = "window_maximized_changed", value = "false" })

        -- Examples tab uses supplied snippets and renders the example.
        handler({ action = "gallery_page_tab", value = "examples" })
        assertTrue(findById(opened.node, "gallery_example_picker") ~= nil, "example picker shown")
        assertEq(findById(opened.node, "gallery_copy_code_btn").copyText, "kit.Text('Ready')", "luau snippet")
        handler({ action = "gallery_code_lang", value = "tsx" })
        assertEq(findById(opened.node, "gallery_copy_code_btn").copyText, "export default null", "tsx snippet")

        -- Documentation tab: supplied props/notes and persisted accordion state.
        handler({ action = "gallery_page_tab", value = "docs" })
        local accordion = findById(opened.node, "gallery_docs_accordion")
        assertTrue(accordion ~= nil, "docs accordion rendered")
        local function docSection(id)
            for _, item in ipairs(accordion.items) do
                if item.id == id then return item end
            end
            error("missing doc section " .. tostring(id), 2)
        end
        assertEq(docSection("doc_overview").expanded, true, "overview expanded by default")
        assertEq(docSection("doc_props").badge, "1", "props section count")
        handler({ action = "gallery_toggle_doc_section", targetId = "doc_props", value = "false" })
        accordion = findById(opened.node, "gallery_docs_accordion")
        assertEq(docSection("doc_props").expanded, false, "props section collapses")
        handler({ action = "gallery_toggle_doc_section", targetId = "doc_props", value = "true" })

        -- Search filters the drawer; selecting another entry switches the preview.
        handler({ action = "gallery_search", value = "plain" })
        tree = findById(opened.node, "gallery_nav_treetable")
        assertTrue(tree ~= nil and #tree.rows == 1, "search filters folders")
        assertEq(tree.rows[1].id, "folder_Beta Mod", "search result folder")
        assertEq(tree.rows[1].children[1].children[1].id, "nav_beta.mod.plain_card", "search result row")
        handler({ action = "gallery_search", value = "" })
        handler({ action = "gallery_select_entry", targetId = "nav_beta.mod.plain_card" })
        assertEq(findById(opened.node, "gallery_search_input").value, "", "search cleared")
        assertTrue(findById(opened.node, "preview_btn") == nil, "preview switched to selected entry")

        -- Removed legacy usage fields: no example row is synthesized and the examples tab stays empty.
        local legacyId = iface.registerComponent({
            id = "legacy_only",
            title = "Legacy Only",
            usageLuau = "kit.Text('legacy')",
            usageTsx = "export function Legacy() { return null; }",
            playground = { render = function(_s, kit) return kit.Text("Legacy") end },
        }, { modId = "legacy.mod", modName = "Legacy Mod" })
        assertEq(legacyId, "legacy.mod.legacy_only", "legacy entry id")
        handler({ action = "gallery_select_entry", targetId = "nav_legacy.mod.legacy_only" })
        assertEq(#findIdsByPrefix(opened.node, "navex_legacy.mod.legacy_only"), 0, "legacy usage fields synthesize no examples")
        tabs = findById(opened.node, "gallery_page_tabs")
        assertEq(tabs.tabs[3].badge, nil, "empty examples tab has no badge")

        -- Unregister is owner-scoped; revoke removes only the revoked owner's entries.
        assertEq(iface.unregister("render_card", { modId = "beta.mod" }), false, "wrong owner cannot unregister")
        assertEq(iface.unregister("render_card", { modId = "alpha.mod" }), true, "owner unregister")
        assertEq(iface.count(), 2, "unregister removes one entry")
        h.revoke("beta.mod")
        assertEq(iface.count(), 1, "revoke removes only that owner")
        assertEq(iface.unregister("legacy_only", { modId = "legacy.mod" }), true, "remaining owner unregister")
        assertEq(iface.count(), 0, "gallery empty after unregister")
    end,
}
