--[[ @summary Arbitrarily nestable Custom.TreeTable drawer builder for Simoder UI Gallery. ]]

local exports = {}

local function splitPath(entry)
    if type(entry.path) == "table" and #entry.path > 0 then
        local out = {}
        for _, seg in ipairs(entry.path) do
            local s = tostring(seg or "")
            if #s > 0 then
                table.insert(out, s)
            end
        end
        if #out > 0 then
            return out
        end
    end
    local out = { tostring(entry.ownerModName or "Mods") }
    local cat = tostring(entry.category or "General")
    for part in string.gmatch(cat, "[^/]+") do
        local trimmed = string.match(part, "^%s*(.-)%s*$")
        if trimmed and #trimmed > 0 then
            table.insert(out, trimmed)
        end
    end
    return out
end

exports.resolvePath = splitPath

local function entryMatchesSearch(entry, needle)
    if needle == "" then
        return true
    end
    local parts = {
        tostring(entry.title or ""),
        tostring(entry.fullId or ""),
        tostring(entry.summary or ""),
        tostring(entry.sourceRef or ""),
        tostring(entry.origin or ""),
        table.concat(splitPath(entry), " "),
    }
    if type(entry.examples) == "table" then
        for _, ex in ipairs(entry.examples) do
            table.insert(parts, tostring(ex.title or ""))
            table.insert(parts, tostring(ex.description or ""))
        end
    end
    local hay = string.lower(table.concat(parts, " "))
    return string.find(hay, needle, 1, true) ~= nil
end

local function newFolderNode(name, key)
    return {
        name = name,
        key = key,
        folderOrder = {},
        folders = {},
        items = {},
    }
end

local function countItemsRecursive(folder)
    local total = #folder.items
    for _, k in ipairs(folder.folderOrder) do
        total += countItemsRecursive(folder.folders[k])
    end
    return total
end

local function resolveOriginLabel(t, entry)
    local raw = string.match(tostring(entry and entry.origin or ""), "^%s*(.-)%s*$") or ""
    local orig = string.lower(raw)
    if orig == "custom" or orig == "simoder" then
        return t("originCustom")
    elseif orig == "vanilla" then
        return t("originVanilla")
    elseif raw ~= "" and orig ~= "mod" then
        return raw
    end
    local fallback = entry and (entry.ownerModName or entry.ownerModId) or nil
    if type(fallback) == "string" and #fallback > 0 then
        return fallback
    end
    return t("originMod")
end

exports.resolveOriginLabel = resolveOriginLabel

--[[ @summary Group entries into a nested folder hierarchy matching the search query. ]]
exports.groupAndFilter = function(entries, query)
    local needle = string.lower(string.match(tostring(query or ""), "^%s*(.-)%s*$") or "")
    local root = newFolderNode("__root__", "")
    for _, entry in ipairs(entries or {}) do
        if entryMatchesSearch(entry, needle) then
            local segs = splitPath(entry)
            local cur = root
            local prefix = ""
            for _, seg in ipairs(segs) do
                prefix = prefix == "" and seg or (prefix .. "/" .. seg)
                if not cur.folders[seg] then
                    cur.folders[seg] = newFolderNode(seg, prefix)
                    table.insert(cur.folderOrder, seg)
                end
                cur = cur.folders[seg]
            end
            table.insert(cur.items, entry)
        end
    end
    return root, #needle > 0
end

--[[ @summary Build a Custom.TreeTable navigation drawer with sticky headers and inline examples. ]]
exports.buildDrawerTree = function(kit, t, entries, uiState)
    local root, isSearching = exports.groupAndFilter(entries, uiState.search)

    local function renderFolder(folder)
        local children = {}
        for _, subName in ipairs(folder.folderOrder) do
            table.insert(children, renderFolder(folder.folders[subName]))
        end
        for _, entry in ipairs(folder.items) do
            local isCompSelected = (uiState.selectedId == entry.fullId)
            local exList = type(entry.examples) == "table" and entry.examples or {}
            local compExpanded = isSearching
                or (uiState.expandedComponents and uiState.expandedComponents[entry.fullId] == true)
                or (isCompSelected and uiState.activeTab == "examples")

            local subItems = {}
            for idx, ex in ipairs(exList) do
                local exId = tostring(ex.id or ("ex_" .. tostring(idx)))
                local isExActive = isCompSelected
                    and uiState.activeTab == "examples"
                    and tostring(uiState.selectedExampleId or "") == exId
                local exTitle = tostring(ex.title or exId)
                local exDesc = tostring(ex.description or "")
                table.insert(subItems, kit.Custom.TreeTableRow({
                    id = "navex_" .. entry.fullId .. "::" .. exId,
                    label = exTitle,
                    tooltip = #exDesc > 0 and (exTitle .. " — " .. exDesc) or exTitle,
                    active = isExActive,
                    action = "gallery_select_example_nav",
                    cells = { "EX" },
                }))
            end

            table.insert(children, kit.Custom.TreeTableRow({
                id = "nav_" .. entry.fullId,
                label = entry.title,
                tooltip = entry.summary ~= "" and (entry.title .. " — " .. entry.summary) or entry.title,
                active = isCompSelected and uiState.activeTab ~= "examples",
                expanded = compExpanded,
                action = "gallery_select_entry",
                expandAction = #subItems > 0 and "gallery_toggle_comp_examples" or nil,
                cells = { resolveOriginLabel(t, entry) },
                children = #subItems > 0 and subItems or {},
            }))
        end

        local isExpanded = isSearching or (uiState.expandedFolders[folder.key] ~= false)
        local folderCount = countItemsRecursive(folder)
        return kit.Custom.TreeTableRow({
            id = "folder_" .. folder.key,
            label = folder.name,
            tooltip = string.gsub(folder.key, "/", " / ") .. " (" .. tostring(folderCount) .. ")",
            badge = tostring(folderCount),
            expanded = isExpanded,
            selectable = false,
            action = "gallery_toggle_folder",
            expandAction = "gallery_toggle_folder",
            cells = { "" },
            children = children,
        })
    end

    local rows = {}
    for _, topName in ipairs(root.folderOrder) do
        table.insert(rows, renderFolder(root.folders[topName]))
    end

    return kit.Custom.TreeTable({
        id = "gallery_nav_treetable",
        columns = {
            { key = "component", label = t("colComponent"), width = "72%", align = "left" },
            { key = "origin", label = t("colOrigin"), width = "28%", align = "center" },
        },
        rows = rows,
        selectedId = uiState.selectedId and ("nav_" .. uiState.selectedId) or nil,
        showHeader = true,
        action = "gallery_select_entry",
        expandAction = "gallery_toggle_folder",
    })
end

return table.freeze(exports)
