--[[ @summary Simoder UI Gallery (DevTools) — pure Launcher-styled viewer with Custom.TreeTable, Custom controls, and Side-by-Side Vanilla vs Custom comparison. ]]

local GalleryView = require("./ui/gallery_view")

local exports = {}

local WINDOW_FRAME = table.freeze({
    dragTarget = "gallery_window_title",
    minimizeAction = "gallery_window_minimize",
    maximizeAction = "gallery_window_maximize",
    closeAction = "gallery_window_close",
})

local function cloneFlatTable(src)
    local out = {}
    if type(src) == "table" then
        for k, v in pairs(src) do
            out[k] = v
        end
    end
    return out
end

local function normalizeExamples(spec)
    if type(spec.examples) == "table" and #spec.examples > 0 then
        return spec.examples
    end
    if type(spec.usageLuau) == "string" or type(spec.usageTsx) == "string" then
        return {
            {
                id = "default_usage",
                title = "Basic Usage",
                description = tostring(spec.description or ""),
                codeLuau = tostring(spec.usageLuau or ""),
                codeTsx = tostring(spec.usageTsx or ""),
                codeJsx = tostring(spec.usageJsx or spec.usageTsx or ""),
                render = function(kit)
                    return spec.render(cloneFlatTable(spec.initialState), kit)
                end,
            },
        }
    end
    return {}
end

exports.onEnable = function(api)
    local kit = api.ui.kit
    local entries = {}
    local entryOrder = {}
    local entryStates = {}
    local eventsLog = {}

    local uiState = {
        windowOpen = false,
        maximized = false,
        compareVanilla = false,
        selectedId = nil,
        selectedExampleId = nil,
        activeTab = "playground",
        codeLang = "luau",
        search = "",
        drawerCollapsed = false,
        backdrop = "light",
        mirrorInGame = false,
        expandedFolders = {},
        expandedComponents = {},
        expandedDocs = { doc_overview = true, doc_props = true, doc_styling = true },
        bannerMessage = nil,
        bannerTone = nil,
    }

    local function orderedEntries()
        local out = {}
        for _, fid in ipairs(entryOrder) do
            if entries[fid] then
                table.insert(out, entries[fid])
            end
        end
        return out
    end

    local function pushLog(msg)
        table.insert(eventsLog, 1, msg)
        while #eventsLog > 8 do
            table.remove(eventsLog)
        end
    end

    local function registerComponent(spec, ownerModId, ownerModName)
        if type(spec) ~= "table" or type(spec.id) ~= "string" or #spec.id == 0 then
            error("UI_GALLERY_ENTRY_ID_REQUIRED", 0)
        end
        local pg = type(spec.playground) == "table" and spec.playground or spec
        if type(pg.render) ~= "function" then
            error("UI_GALLERY_ENTRY_RENDER_REQUIRED", 0)
        end
        local fullId = ownerModId .. "." .. spec.id
        local isNew = entries[fullId] == nil
        local resolvedModName = (type(ownerModName) == "string" and #ownerModName > 0) and ownerModName or ownerModId
        local customOrigin = type(spec.origin) == "string" and (string.match(spec.origin, "^%s*(.-)%s*$") or "") or ""
        local resolvedOrigin = #customOrigin > 0 and customOrigin or (ownerModId == "simoder.base" and "VANILLA" or resolvedModName)
        entries[fullId] = {
            fullId = fullId,
            id = spec.id,
            ownerModId = ownerModId,
            ownerModName = resolvedModName,
            origin = resolvedOrigin,
            path = type(spec.path) == "table" and spec.path or nil,
            category = tostring(spec.category or "General"),
            title = tostring(spec.title or spec.id),
            summary = tostring(spec.summary or spec.description or ""),
            sourceRef = tostring(spec.sourceRef or ""),
            props = type(spec.props) == "table" and spec.props or {},
            notes = tostring(spec.notes or ""),
            initialState = cloneFlatTable(pg.initialState),
            controls = type(pg.controls) == "table" and pg.controls or {},
            render = pg.render,
            renderVanilla = type(pg.renderVanilla) == "function" and pg.renderVanilla or nil,
            defaultWidth = tonumber(pg.defaultWidth),
            defaultHeight = tonumber(pg.defaultHeight),
            onEvent = type(pg.onEvent) == "function" and pg.onEvent or nil,
            examples = normalizeExamples(spec),
        }
        if isNew then
            table.insert(entryOrder, fullId)
        end
        if not entryStates[fullId] then
            entryStates[fullId] = cloneFlatTable(pg.initialState)
        end
        if not uiState.selectedId then
            uiState.selectedId = fullId
        end
        return fullId
    end

    local syncWindow

    local function inspectorMessageForStatus(status)
        if status == "pending_approval" then
            return api.i18n.t("inspectorPending"), kit.Tones.Danger
        elseif status == "disabled" then
            return api.i18n.t("inspectorDisabled"), kit.Tones.Danger
        elseif status == "denied" then
            return api.i18n.t("inspectorDenied"), kit.Tones.Danger
        elseif status == "missing" then
            return api.i18n.t("inspectorMissing"), kit.Tones.Danger
        end
        return nil, nil
    end

    local function resolveExampleSelection(sel, rawId)
        local candidate = tostring(rawId or "")
        local stripped = string.sub(candidate, 1, 3) == "ex_" and string.sub(candidate, 4) or candidate
        for _, ex in ipairs(sel and sel.examples or {}) do
            local exId = tostring(ex.id or "")
            if exId == candidate or exId == stripped then
                return exId
            end
        end
        return stripped
    end

    local function onWindowEvent(ev)
        if type(ev) ~= "table" then return end
        local action = ev.action
        local targetId = ev.targetId

        if action == "window_closed" or action == WINDOW_FRAME.closeAction then
            uiState.windowOpen = false
            uiState.mirrorInGame = false
            api.ui.remove("mirror_preview")
            return
        elseif action == "window_maximized_changed" then
            uiState.maximized = (tostring(ev.value) == "true")
            syncWindow()
            return
        elseif action == WINDOW_FRAME.maximizeAction then
            uiState.maximized = not uiState.maximized
            syncWindow()
            return
        end

        if action == "gallery_inspector_panel" or action == "gallery_inspector_picker" then
            local msg, tone = inspectorMessageForStatus(tostring(ev.value or ""))
            uiState.bannerMessage = msg
            uiState.bannerTone = tone
            pushLog(action .. " -> " .. tostring(ev.value or "ok"))
            syncWindow()
            return
        elseif action == "gallery_copy_code" then
            uiState.bannerMessage = api.i18n.t("copiedNotice")
            uiState.bannerTone = kit.Tones.Primary
            pushLog("Copied snippet (" .. string.upper(uiState.codeLang) .. ") to clipboard")
            syncWindow()
            return
        elseif action == "gallery_dismiss_banner" then
            uiState.bannerMessage = nil
            syncWindow()
            return
        end

        pushLog(tostring(action) .. (targetId and (" [" .. tostring(targetId) .. "]") or "") .. (ev.value and (" = " .. tostring(ev.value)) or ""))

        if action == "gallery_search" then
            uiState.search = tostring(ev.value or "")
        elseif action == "gallery_toggle_drawer" then
            uiState.drawerCollapsed = not uiState.drawerCollapsed
        elseif action == "gallery_backdrop" then
            uiState.backdrop = tostring(ev.value or "light")
        elseif action == "gallery_toggle_mirror" then
            uiState.mirrorInGame = not uiState.mirrorInGame
        elseif action == "gallery_toggle_compare" then
            uiState.compareVanilla = not uiState.compareVanilla
        elseif action == "gallery_reset_size" then
            local sel = uiState.selectedId and entries[uiState.selectedId] or nil
            if sel then
                local st = entryStates[sel.fullId]
                if sel.defaultWidth ~= nil then st.width = sel.defaultWidth end
                if sel.defaultHeight ~= nil then st.height = sel.defaultHeight end
            end
        elseif action == "gallery_page_tab" then
            uiState.activeTab = tostring(ev.value or targetId or "playground")
        elseif action == "gallery_toggle_doc_section" then
            local secId = tostring(targetId or "")
            if secId ~= "" then
                if ev.value == "true" or ev.value == "false" then
                    uiState.expandedDocs[secId] = (ev.value == "true")
                else
                    uiState.expandedDocs[secId] = (uiState.expandedDocs[secId] == false)
                end
            end
        elseif action == "gallery_code_lang" then
            local lang = tostring(ev.value or "")
            if lang == "tsx" or lang == "jsx" or lang == "luau" then
                uiState.codeLang = lang
            elseif targetId == "lang_tsx" then
                uiState.codeLang = "tsx"
            elseif targetId == "lang_jsx" then
                uiState.codeLang = "jsx"
            else
                uiState.codeLang = "luau"
            end
        elseif action == "gallery_toggle_folder" and type(targetId) == "string" then
            local fkey = string.sub(targetId, 1, 7) == "folder_" and string.sub(targetId, 8) or targetId
            local cur = uiState.expandedFolders[fkey]
            uiState.expandedFolders[fkey] = (cur == false) and true or false
        elseif action == "gallery_toggle_comp_examples" and type(targetId) == "string" then
            local fid = string.sub(targetId, 1, 4) == "nav_" and string.sub(targetId, 5)
                or (string.sub(targetId, 1, 11) == "comptoggle_" and string.sub(targetId, 12) or targetId)
            uiState.expandedComponents[fid] = not (uiState.expandedComponents[fid] == true)
        elseif action == "gallery_select_entry" and type(targetId) == "string" then
            local fid = string.sub(targetId, 1, 4) == "nav_" and string.sub(targetId, 5) or targetId
            if entries[fid] then
                uiState.selectedId = fid
                uiState.selectedExampleId = nil
                if uiState.activeTab == "examples" then
                    uiState.activeTab = "playground"
                end
            end
        elseif action == "gallery_select_example_nav" and type(targetId) == "string" then
            local rest = string.sub(targetId, 7) -- strip "navex_"
            local sep = string.find(rest, "::", 1, true)
            if sep then
                local fid = string.sub(rest, 1, sep - 1)
                local exId = string.sub(rest, sep + 2)
                if entries[fid] then
                    uiState.selectedId = fid
                    uiState.selectedExampleId = exId
                    uiState.activeTab = "examples"
                    uiState.expandedComponents[fid] = true
                end
            end
        elseif action == "gallery_select_example_tab" then
            local sel = uiState.selectedId and entries[uiState.selectedId] or nil
            uiState.selectedExampleId = resolveExampleSelection(sel, ev.value or targetId)
            uiState.activeTab = "examples"
        elseif action == "gallery_reset_entry" then
            local sel = uiState.selectedId and entries[uiState.selectedId] or nil
            if sel then
                entryStates[sel.fullId] = cloneFlatTable(sel.initialState)
            end
        elseif action == "gallery_ctrl_change" and type(targetId) == "string" then
            local sel = uiState.selectedId and entries[uiState.selectedId] or nil
            if sel and string.sub(targetId, 1, 5) == "ctrl_" then
                local key = string.sub(targetId, 6)
                local st = entryStates[sel.fullId]
                local cur = st[key]
                if type(cur) == "boolean" then
                    st[key] = (ev.value == "true")
                elseif type(cur) == "number" then
                    st[key] = tonumber(ev.value) or cur
                else
                    st[key] = tostring(ev.value or "")
                end
            end
        else
            local sel = uiState.selectedId and entries[uiState.selectedId] or nil
            if sel and sel.onEvent then
                pcall(sel.onEvent, entryStates[sel.fullId], ev)
            end
        end

        syncWindow()
    end

    syncWindow = function()
        local list = orderedEntries()
        local sel = uiState.selectedId and entries[uiState.selectedId] or list[1]
        if sel then
            uiState.selectedId = sel.fullId
        end

        local renderedPlayground = nil
        local renderedVanilla = nil
        local activeExample = nil
        local renderedExample = nil

        if sel then
            local ok, node = pcall(sel.render, entryStates[sel.fullId], kit)
            if ok and type(node) == "table" then
                renderedPlayground = node
            else
                renderedPlayground = kit.Text("Playground render error: " .. tostring(node), kit.Tones.Danger)
            end

            if uiState.compareVanilla and sel.renderVanilla ~= nil then
                local vOk, vNode = pcall(sel.renderVanilla, entryStates[sel.fullId], kit)
                if vOk and type(vNode) == "table" then
                    renderedVanilla = vNode
                else
                    renderedVanilla = kit.Text("Vanilla render error: " .. tostring(vNode), kit.Tones.Danger)
                end
            end

            local exList = sel.examples or {}
            if #exList > 0 then
                activeExample = exList[1]
                for _, ex in ipairs(exList) do
                    if tostring(ex.id or "") == tostring(uiState.selectedExampleId or "") then
                        activeExample = ex
                        break
                    end
                end
                uiState.selectedExampleId = tostring(activeExample.id or "ex_1")
                if type(activeExample.render) == "function" then
                    local exOk, exNode = pcall(activeExample.render, kit, entryStates[sel.fullId])
                    if exOk and type(exNode) == "table" then
                        renderedExample = exNode
                    else
                        renderedExample = kit.Text("Example render error: " .. tostring(exNode), kit.Tones.Danger)
                    end
                else
                    renderedExample = renderedPlayground
                end
            end
        end

        if uiState.windowOpen then
            local rootNode = GalleryView.build(
                kit,
                api.i18n,
                uiState,
                list,
                sel,
                sel and entryStates[sel.fullId] or {},
                renderedPlayground,
                activeExample,
                renderedExample,
                eventsLog,
                renderedVanilla,
                WINDOW_FRAME
            )
            api.windows.open({
                id = "main",
                title = api.i18n.t("toolTitle"),
                width = 1140,
                height = 760,
                minWidth = 720,
                minHeight = 480,
                frame = WINDOW_FRAME,
                node = rootNode,
            }, onWindowEvent)
        end

        local mirrorTarget = uiState.activeTab == "examples" and renderedExample or renderedPlayground
        if uiState.windowOpen and uiState.mirrorInGame and sel and mirrorTarget then
            api.ui.register({
                id = "mirror_preview",
                view = "*",
                slot = "hud.top",
                priority = 200,
                node = kit.Panel({
                    id = "gallery_mirror_panel",
                    label = "UI Gallery: " .. sel.title,
                    children = { mirrorTarget },
                }),
            })
        else
            api.ui.remove("mirror_preview")
        end
    end

    local function openGallery()
        uiState.windowOpen = true
        syncWindow()
    end

    local function toggleGallery()
        if uiState.windowOpen then
            uiState.windowOpen = false
            uiState.mirrorInGame = false
            api.windows.close("main")
            api.ui.remove("mirror_preview")
        else
            openGallery()
        end
    end

    local function registerExternal(spec, callerInfo)
        local ownerId = callerInfo and callerInfo.modId or "external.mod"
        local ownerName = callerInfo and callerInfo.modName or ownerId
        local fullId = registerComponent(spec, ownerId, ownerName)
        if uiState.windowOpen then syncWindow() end
        return fullId
    end

    api.interfaces.export({
        registerComponent = registerExternal,
        register = registerExternal,
        unregister = function(entryId, callerInfo)
            local ownerId = callerInfo and callerInfo.modId or ""
            local fullId = ownerId .. "." .. tostring(entryId or "")
            if entries[fullId] then
                entries[fullId] = nil
                entryStates[fullId] = nil
                if uiState.selectedId == fullId then uiState.selectedId = nil end
                if uiState.windowOpen then syncWindow() end
                return true
            end
            return false
        end,
        open = openGallery,
        toggle = toggleGallery,
        count = function() return #orderedEntries() end,
    })

    api.interfaces.onModRevoked(function(revokedModId)
        local changed = false
        local nextOrder = {}
        for _, fid in ipairs(entryOrder) do
            local e = entries[fid]
            if e and e.ownerModId == revokedModId then
                entries[fid] = nil
                entryStates[fid] = nil
                if uiState.selectedId == fid then uiState.selectedId = nil end
                changed = true
            elseif e then
                table.insert(nextOrder, fid)
            end
        end
        entryOrder = nextOrder
        if changed and uiState.windowOpen then syncWindow() end
    end)

    api.devTools.register({
        id = "ui_gallery",
        title = api.i18n.t("toolTitle"),
        description = api.i18n.t("toolDesc"),
        buttonLabel = api.i18n.t("openLabel"),
        badge = "DEV",
    }, openGallery)

    api.keybinds.register({
        id = "toggle_gallery",
        title = api.i18n.t("toolTitle"),
        description = "Open or close the standalone Simoder UI Gallery window.",
        context = "global",
        defaultKey = "Ctrl+Alt+G",
    }, toggleGallery)

    --[[ @summary Replace the contents of an already open Gallery during a script reload. ]]
    if api.windows.wasOpenBeforeReload and api.windows.wasOpenBeforeReload("main") then
        openGallery()
    end
end

return table.freeze(exports)
