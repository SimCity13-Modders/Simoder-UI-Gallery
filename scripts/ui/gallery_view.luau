--[[ @summary Launcher-styled SimCity UI Gallery view (AppBar, Custom.TreeTable drawer, Custom controls, Side-by-Side comparison). ]]

local TreeModel = require("../tree_model")

local exports = {}

local function buildBackdropCombo(kit, t, idSuffix, uiState)
    return kit.Custom.ComboBox({
        id = "gallery_backdrop_select_" .. idSuffix,
        label = t("backdropLabel"),
        value = uiState.backdrop or "light",
        action = "gallery_backdrop",
        width = 200,
        height = 26,
        options = {
            { value = "light", label = t("backdropLight") },
            { value = "dark", label = t("backdropDark") },
            { value = "contrast", label = t("backdropContrast") },
        },
    })
end

local function normalizeComboOptions(rawOptions)
    local out = {}
    if type(rawOptions) ~= "table" then
        return out
    end
    for _, opt in ipairs(rawOptions) do
        if type(opt) == "table" then
            local val = tostring(opt.value ~= nil and opt.value or (opt.id ~= nil and opt.id or ""))
            local lbl = tostring(opt.label ~= nil and opt.label or val)
            table.insert(out, { value = val, label = lbl })
        elseif opt ~= nil then
            local s = tostring(opt)
            table.insert(out, { value = s, label = s })
        end
    end
    return out
end

local function buildPlaygroundControls(kit, t, entry, entryState, uiState)
    local items = {
        buildBackdropCombo(kit, t, "pg", uiState),
        kit.Divider(),
    }
    local controls = entry and entry.controls or {}
    if type(controls) ~= "table" or #controls == 0 then
        table.insert(items, kit.MutedText(t("noControls")))
        return items
    end
    for _, c in ipairs(controls) do
        local key = tostring(c.key or "")
        local val = entryState[key]
        local ctrlId = "ctrl_" .. key
        if c.kind == "slider" then
            local minV = tonumber(c.min) or 0
            local maxV = tonumber(c.max) or 100
            local stepV = tonumber(c.step) or 1
            table.insert(items, kit.Custom.Slider({
                id = ctrlId,
                label = c.label or key,
                min = minV,
                max = maxV,
                step = stepV,
                value = val ~= nil and tonumber(val) or minV,
                width = 240,
                action = "gallery_ctrl_change",
            }))
        elseif c.kind == "checkbox" then
            table.insert(items, kit.Checkbox({
                id = ctrlId,
                label = c.label or key,
                checked = val == true,
                action = "gallery_ctrl_change",
            }))
        elseif c.kind == "select" then
            table.insert(items, kit.Custom.ComboBox({
                id = ctrlId,
                label = c.label or key,
                value = val ~= nil and tostring(val) or "",
                options = normalizeComboOptions(c.options),
                width = 220,
                height = 26,
                action = "gallery_ctrl_change",
            }))
        else
            table.insert(items, kit.Input({
                id = ctrlId,
                label = c.label or key,
                value = val ~= nil and tostring(val) or "",
                placeholder = c.placeholder or "",
                action = "gallery_ctrl_change",
            }))
        end
    end
    return items
end

local function buildDocumentationTab(kit, t, uiState, entry)
    if not entry then
        return { kit.MutedText("Select a component from the drawer.") }
    end

    local expandedDocs = type(uiState.expandedDocs) == "table" and uiState.expandedDocs or {}
    local overviewChildren = {
        entry.summary ~= "" and kit.Text(entry.summary, nil, nil, true) or kit.MutedText(entry.title),
        kit.Row({
            kit.MutedText(t("sourceRefLabel")),
            kit.Badge(entry.sourceRef ~= "" and entry.sourceRef or "UiKit Native", kit.Tones.Primary),
        }),
    }

    local propsList = type(entry.props) == "table" and entry.props or {}
    local propRows = {}
    if #propsList == 0 then
        table.insert(propRows, kit.MutedText("Standard CommonProps (`id`, `className`, `style`, `visible`, `children`)."))
    else
        for _, p in ipairs(propsList) do
            local reqTag = p.required == true and "required" or ("default: " .. tostring(p.default ~= nil and p.default or "nil"))
            table.insert(propRows, kit.Panel({
                className = "mb-1 " .. kit.NativeClasses.PanelRecessed,
                children = {
                    kit.Row({
                        kit.Title(tostring(p.name or "prop")),
                        kit.Badge(tostring(p.type or "any"), kit.Tones.Muted),
                        kit.Badge(reqTag, p.required == true and kit.Tones.Danger or kit.Tones.Muted),
                    }),
                    kit.Text(tostring(p.description or ""), nil, nil, true),
                },
            }))
        end
    end

    local notes = entry.notes ~= "" and entry.notes
        or "Supports per-instance `style = { ... }` overrides, `visible` / `isVisible` toggling, and child composition identically across Luau, TSX, and JSX."

    return {
        kit.Custom.Accordion({
            id = "gallery_docs_accordion",
            multiple = true,
            action = "gallery_toggle_doc_section",
            items = {
                kit.Custom.AccordionItem({
                    id = "doc_overview",
                    label = t("docOverviewTitle"),
                    expanded = expandedDocs.doc_overview ~= false,
                    children = overviewChildren,
                }),
                kit.Custom.AccordionItem({
                    id = "doc_props",
                    label = t("docPropsTitle"),
                    badge = tostring(#propsList),
                    expanded = expandedDocs.doc_props ~= false,
                    children = propRows,
                }),
                kit.Custom.AccordionItem({
                    id = "doc_styling",
                    label = t("docStylingTitle"),
                    expanded = expandedDocs.doc_styling ~= false,
                    children = {
                        kit.Text(notes, nil, nil, true),
                    },
                }),
            },
        }),
    }
end

local function buildExamplesTab(kit, t, uiState, entry, renderedExample, activeExample)
    local exList = (entry and type(entry.examples) == "table") and entry.examples or {}
    if #exList == 0 or not activeExample then
        return { kit.MutedText("No dedicated examples declared for this component.") }
    end

    local activeExId = tostring(activeExample.id or "ex_1")
    local exButtons = {}
    for idx, ex in ipairs(exList) do
        local exId = tostring(ex.id or ("ex_" .. tostring(idx)))
        table.insert(exButtons, kit.Custom.Button({
            id = "ex_" .. exId,
            label = tostring(ex.title or exId),
            variant = exId == activeExId and "confirm" or "standard",
            selected = exId == activeExId,
            height = 26,
            action = "gallery_select_example_tab",
        }))
    end

    local activeLang = uiState.codeLang or "luau"
    local codeText = activeLang == "tsx" and (activeExample.codeTsx or "")
        or (activeLang == "jsx" and (activeExample.codeJsx or activeExample.codeTsx or "")
        or (activeExample.codeLuau or ""))
    if codeText == "" then
        codeText = "-- No snippet provided for " .. string.upper(activeLang)
    end

    local out = {
        kit.Row({ id = "gallery_example_picker", gap = 6, children = exButtons }),
    }
    if type(activeExample.description) == "string" and #activeExample.description > 0 then
        table.insert(out, kit.MutedText(activeExample.description, nil, true))
    end
    table.insert(out, kit.PreviewStage({
        id = "gallery_example_stage",
        tone = uiState.backdrop or "light",
        children = renderedExample and { renderedExample } or { kit.MutedText("Example preview unavailable.") },
    }))
    table.insert(out, kit.Panel({
        children = {
            kit.Row({
                gap = 8,
                children = {
                    buildBackdropCombo(kit, t, "ex", uiState),
                    kit.Custom.ComboBox({
                        id = "gallery_code_lang_select",
                        label = t("codeLangLabel"),
                        value = activeLang,
                        action = "gallery_code_lang",
                        width = 140,
                        height = 26,
                        options = {
                            { value = "luau", label = "Luau" },
                            { value = "tsx", label = "TSX" },
                            { value = "jsx", label = "JSX" },
                        },
                    }),
                    kit.Custom.ConfirmButton({
                        id = "gallery_copy_code_btn",
                        label = t("copyCodeLabel"),
                        copyText = codeText,
                        height = 26,
                        action = "gallery_copy_code",
                    }),
                },
            }),
            kit.CodeBlock(codeText, "mt-1"),
        },
    }))
    return out
end

local function buildAppBar(kit, t, uiState, selectedEntry, windowFrame)
    local toolbarItems = {
        kit.Custom.StandardButton({
            id = "gallery_toggle_drawer",
            label = uiState.drawerCollapsed and t("drawerShow") or t("drawerHide"),
            height = 26,
            action = "gallery_toggle_drawer",
        }),
        kit.Custom.Button({
            id = "gallery_mirror_toggle",
            label = t("mirrorLabel") .. (uiState.mirrorInGame and " [ON]" or ""),
            variant = uiState.mirrorInGame and "confirm" or "standard",
            selected = uiState.mirrorInGame == true,
            height = 26,
            action = "gallery_toggle_mirror",
        }),
        kit.Custom.StandardButton({
            id = "gallery_reset_btn",
            label = t("resetLabel"),
            height = 26,
            action = "gallery_reset_entry",
        }),
    }

    if selectedEntry and (selectedEntry.defaultWidth ~= nil or selectedEntry.defaultHeight ~= nil) then
        table.insert(toolbarItems, kit.Custom.StandardButton({
            id = "gallery_reset_size",
            label = t("resetSizeLabel"),
            height = 26,
            action = "gallery_reset_size",
        }))
    end

    if selectedEntry and selectedEntry.renderVanilla ~= nil then
        table.insert(toolbarItems, kit.Custom.Button({
            id = "gallery_toggle_compare",
            label = uiState.compareVanilla and t("compareOnLabel") or t("compareOffLabel"),
            variant = uiState.compareVanilla and "confirm" or "standard",
            selected = uiState.compareVanilla == true,
            height = 26,
            action = "gallery_toggle_compare",
        }))
    end

    table.insert(toolbarItems, kit.Custom.StandardButton({
        id = "gallery_btn_inspector_panel",
        label = t("inspectPanelLabel"),
        height = 26,
        action = "gallery_inspector_panel",
    }))
    table.insert(toolbarItems, kit.Custom.ConfirmButton({
        id = "gallery_btn_inspector_picker",
        label = t("pickElementLabel"),
        height = 26,
        action = "gallery_inspector_picker",
    }))

    local controls = windowFrame and kit.Custom.WindowControls({
        id = "gallery_window_controls",
        minimizable = true,
        maximizable = true,
        maximized = uiState.maximized == true,
        closable = true,
        minimizeAction = windowFrame.minimizeAction or "gallery_window_minimize",
        maximizeAction = windowFrame.maximizeAction or "gallery_window_maximize",
        closeAction = windowFrame.closeAction or "gallery_window_close",
        minimizeTooltip = t("windowMinimize"),
        maximizeTooltip = t("windowMaximize"),
        restoreTooltip = t("windowRestore"),
        closeTooltip = t("windowClose"),
    }) or nil

    return kit.Custom.AppBar({
        id = "gallery_app_bar",
        title = t("toolTitle"),
        dragTarget = (windowFrame and windowFrame.dragTarget) or "gallery_window_title",
        windowControls = controls,
        toolbar = toolbarItems,
    })
end

local function buildPreviewContent(kit, t, uiState, renderedPlayground, renderedVanilla)
    if uiState.compareVanilla and renderedVanilla ~= nil and renderedPlayground ~= nil then
        return {
            kit.Row({
                id = "gallery_compare_grid",
                gap = 20,
                style = { alignItems = "flex-start", justifyContent = "center", flexWrap = "wrap", width = "100%" },
                children = {
                    kit.Panel({
                        id = "gallery_compare_vanilla",
                        label = t("vanillaPreviewLabel"),
                        style = { flex = "1 1 280px", minWidth = "240px" },
                        children = { renderedVanilla },
                    }),
                    kit.Panel({
                        id = "gallery_compare_custom",
                        label = t("customPreviewLabel"),
                        style = { flex = "1 1 280px", minWidth = "240px" },
                        children = { renderedPlayground },
                    }),
                },
            }),
        }
    end
    if renderedPlayground then
        return { renderedPlayground }
    end
    return { kit.MutedText(t("emptyGalleryNotice")) }
end

exports.build = function(kit, i18n, uiState, entries, selectedEntry, entryState, renderedPlayground, activeExample, renderedExample, eventsLog, renderedVanilla, windowFrame)
    local t = function(k)
        if i18n and type(i18n.t) == "function" then
            return i18n.t(k)
        end
        return k
    end

    local drawerNodes = {
        kit.Input({
            id = "gallery_search_input",
            value = uiState.search or "",
            placeholder = t("searchPlaceholder"),
            action = "gallery_search",
        }),
        TreeModel.buildDrawerTree(kit, t, entries, uiState),
    }

    local contentNodes = {}

    if uiState.bannerMessage and #uiState.bannerMessage > 0 then
        table.insert(contentNodes, kit.Panel({
            tone = uiState.bannerTone or kit.Tones.Primary,
            closable = true,
            action = "gallery_dismiss_banner",
            text = uiState.bannerMessage,
            selectable = true,
        }))
    end

    if selectedEntry then
        local crumb = table.concat(TreeModel.resolvePath(selectedEntry), " / ") .. " / " .. selectedEntry.title
        local originTag = TreeModel.resolveOriginLabel(t, selectedEntry)
        local isVanilla = originTag == t("originVanilla")
        table.insert(contentNodes, kit.Panel({
            children = {
                kit.Row({
                    kit.Title(crumb),
                    kit.Badge(originTag, isVanilla and kit.Tones.Muted or kit.Tones.Primary),
                    selectedEntry.sourceRef ~= "" and kit.Badge(selectedEntry.sourceRef, kit.Tones.Muted) or nil,
                }),
                selectedEntry.summary ~= "" and kit.MutedText(selectedEntry.summary, nil, true) or nil,
            },
        }))
    else
        table.insert(contentNodes, kit.Panel({
            children = { kit.MutedText(t("emptyGalleryNotice")) },
        }))
    end

    local eventChildren = {}
    if type(eventsLog) == "table" and #eventsLog > 0 then
        for _, line in ipairs(eventsLog) do
            table.insert(eventChildren, kit.MutedText(line, nil, true))
        end
    else
        table.insert(eventChildren, kit.MutedText(t("eventsEmpty")))
    end

    local playgroundTabChildren = {
        kit.PreviewStage({
            id = "gallery_preview_stage",
            tone = uiState.backdrop or "light",
            children = buildPreviewContent(kit, t, uiState, renderedPlayground, renderedVanilla),
        }),
        kit.Panel({
            label = t("tabPlayground"),
            children = buildPlaygroundControls(kit, t, selectedEntry, entryState or {}, uiState),
        }),
        kit.Panel({
            label = t("eventsTitle"),
            children = eventChildren,
        }),
    }

    local exCount = (selectedEntry and type(selectedEntry.examples) == "table") and #selectedEntry.examples or 0
    local pageTabs = kit.Custom.Tabs({
        id = "gallery_page_tabs",
        variant = "palette",
        activeTab = uiState.activeTab or "playground",
        action = "gallery_page_tab",
        tabs = {
            kit.Tab({
                id = "playground",
                label = t("tabPlayground"),
                children = playgroundTabChildren,
            }),
            kit.Tab({
                id = "docs",
                label = t("tabDocs"),
                children = buildDocumentationTab(kit, t, uiState, selectedEntry),
            }),
            kit.Tab({
                id = "examples",
                label = t("tabExamples"),
                badge = exCount > 0 and tostring(exCount) or nil,
                children = buildExamplesTab(kit, t, uiState, selectedEntry, renderedExample, activeExample),
            }),
        },
    })

    table.insert(contentNodes, pageTabs)

    local splitView = kit.SplitView({
        id = "gallery_split_view",
        drawerWidth = 320,
        collapsed = uiState.drawerCollapsed == true,
        style = { flex = "1 1 auto", minHeight = "0", borderRadius = "0", border = "none" },
        drawer = drawerNodes,
        content = contentNodes,
    })

    return kit.Custom.LauncherShell({
        id = "gallery_launcher_shell",
        style = { width = "100%", height = "100%" },
        children = {
            buildAppBar(kit, t, uiState, selectedEntry, windowFrame),
            splitView,
        },
    })
end

return table.freeze(exports)
