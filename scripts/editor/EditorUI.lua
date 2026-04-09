-- ============================================================================
-- EditorUI.lua - 地图编辑器 UI 面板
-- 左侧工具栏 + 右侧属性面板 + 顶部菜单 + 底部状态栏
-- ============================================================================

local UI = require("urhox-libs/UI")
local MapSerializer = require("editor.MapSerializer")
local EditorHistory = require("editor.EditorHistory")

local EditorUI = {}

-- UI 控件引用
local root_ = nil
local uiInited_ = false

-- 子控件引用（用于动态更新）
local propPanel_ = nil       -- 右侧属性面板内容
local statusLabel_ = nil     -- 底部状态文字
local objListPanel_ = nil    -- 对象列表面板内容
local gridLabel_ = nil       -- 网格标签

-- EditorMain 引用
local editorMain_ = nil

-- 颜色常量
local BG_DARK = { 32, 32, 36, 230 }
local BG_PANEL = { 42, 42, 48, 240 }
local BG_ITEM = { 55, 55, 62, 200 }
local BG_ITEM_SEL = { 70, 130, 200, 200 }
local TEXT_COLOR = { 220, 220, 225, 255 }
local TEXT_DIM = { 150, 150, 158, 255 }

-- 对象类型中文名
local TYPE_NAMES = {
    cover = "掩体",
    pillar = "圆柱",
    lwall = "L型墙",
    ramp = "坡道",
    floor = "平台",
    wall = "墙壁",
}

-- ============================================================================
-- UI 初始化
-- ============================================================================

local function InitUISystem()
    if uiInited_ then return end
    uiInited_ = true
    UI.Init({
        fonts = {
            { family = "sans", weights = { normal = "Fonts/MiSans-Regular.ttf" } }
        },
        scale = UI.Scale.DEFAULT,
    })
end

-- ============================================================================
-- 构建顶部菜单栏
-- ============================================================================

local function BuildTopBar()
    return UI.Panel {
        width = "100%",
        height = 40,
        flexDirection = "row",
        alignItems = "center",
        backgroundColor = BG_DARK,
        paddingLeft = 12,
        paddingRight = 12,
        gap = 8,
        children = {
            UI.Label {
                text = "地图编辑器",
                fontSize = 16,
                fontColor = { 100, 200, 255, 255 },
                fontWeight = "bold",
            },

            -- 间隔
            UI.Panel { flexGrow = 1 },

            UI.Button {
                text = "新建",
                variant = "secondary",
                onClick = function()
                    editorMain_.NewMap()
                    RefreshAll()
                end,
            },
            UI.Button {
                text = "保存",
                variant = "primary",
                onClick = function()
                    editorMain_.SaveCurrentMap()
                    SetStatus("地图已保存")
                end,
            },
            UI.Button {
                text = "加载",
                variant = "secondary",
                onClick = function()
                    ShowLoadDialog()
                end,
            },
            UI.Button {
                text = "默认地图",
                variant = "secondary",
                onClick = function()
                    editorMain_.LoadDefaultMap()
                    RefreshAll()
                    SetStatus("已加载默认地图")
                end,
            },

            -- 间隔
            UI.Panel { width = 20 },

            UI.Button {
                text = "撤销",
                variant = "secondary",
                onClick = function()
                    local desc = EditorHistory.Undo()
                    if desc then
                        editorMain_.RebuildScene()
                        editorMain_.ClearSelection()
                        SetStatus("撤销: " .. desc)
                        RefreshAll()
                    end
                end,
            },
            UI.Button {
                text = "重做",
                variant = "secondary",
                onClick = function()
                    local desc = EditorHistory.Redo()
                    if desc then
                        editorMain_.RebuildScene()
                        editorMain_.ClearSelection()
                        SetStatus("重做: " .. desc)
                        RefreshAll()
                    end
                end,
            },

            -- 间隔
            UI.Panel { width = 20 },

            UI.Button {
                text = "退出编辑器",
                variant = "danger",
                onClick = function()
                    editorMain_.Exit()
                end,
            },
        },
    }
end

-- ============================================================================
-- 构建左侧工具栏
-- ============================================================================

local function BuildToolbar()
    local tools = {
        { type = nil, label = "选择", icon = ">" },
        { type = "cover", label = "掩体" },
        { type = "pillar", label = "圆柱" },
        { type = "lwall", label = "L型墙" },
        { type = "ramp", label = "坡道" },
        { type = "floor", label = "平台" },
        { type = "wall", label = "墙壁" },
    }

    local toolButtons = {}
    for _, t in ipairs(tools) do
        table.insert(toolButtons, UI.Button {
            text = t.label,
            variant = (editorMain_.GetPlaceTool() == t.type) and "primary" or "secondary",
            width = "100%",
            onClick = function()
                editorMain_.SetPlaceTool(t.type)
                RefreshAll()
                if t.type then
                    SetStatus("放置模式: " .. (TYPE_NAMES[t.type] or t.type))
                else
                    SetStatus("选择模式")
                end
            end,
        })
    end

    -- 网格吸附控制
    gridLabel_ = UI.Label {
        text = "网格: " .. editorMain_.GetGridSnap() .. "m",
        fontSize = 12,
        fontColor = TEXT_DIM,
        textAlign = "center",
    }

    local gridButtons = {
        UI.Label {
            text = "网格吸附 (G)",
            fontSize = 13,
            fontColor = TEXT_COLOR,
            textAlign = "center",
            marginTop = 12,
        },
        gridLabel_,
    }

    -- 合并所有子控件
    local children = {}
    for _, btn in ipairs(toolButtons) do
        table.insert(children, btn)
    end
    for _, w in ipairs(gridButtons) do
        table.insert(children, w)
    end

    return UI.Panel {
        width = 110,
        height = "100%",
        backgroundColor = BG_PANEL,
        padding = 8,
        gap = 6,
        flexDirection = "column",
        children = children,
    }
end

-- ============================================================================
-- 构建右侧属性面板
-- ============================================================================

local function BuildPropertyPanel()
    propPanel_ = UI.Panel {
        width = "100%",
        flexDirection = "column",
        gap = 6,
    }

    -- 对象列表
    objListPanel_ = UI.Panel {
        width = "100%",
        flexDirection = "column",
        gap = 2,
    }

    RefreshPropertyPanel()
    RefreshObjectList()

    return UI.Panel {
        width = 240,
        height = "100%",
        backgroundColor = BG_PANEL,
        flexDirection = "column",
        children = {
            UI.Label {
                text = "属性",
                fontSize = 14,
                fontColor = TEXT_COLOR,
                textAlign = "center",
                paddingTop = 8,
                paddingBottom = 4,
            },
            UI.Panel {
                width = "100%",
                height = 1,
                backgroundColor = { 80, 80, 88, 150 },
            },
            -- 属性内容
            UI.ScrollView {
                width = "100%",
                flexGrow = 1,
                flexBasis = 0,
                paddingLeft = 8,
                paddingRight = 8,
                paddingTop = 8,
                children = {
                    propPanel_,
                },
            },
            -- 分隔线
            UI.Panel {
                width = "100%",
                height = 1,
                backgroundColor = { 80, 80, 88, 150 },
            },
            UI.Label {
                text = "对象列表",
                fontSize = 14,
                fontColor = TEXT_COLOR,
                textAlign = "center",
                paddingTop = 4,
                paddingBottom = 4,
            },
            UI.Panel {
                width = "100%",
                height = 1,
                backgroundColor = { 80, 80, 88, 150 },
            },
            -- 对象列表
            UI.ScrollView {
                width = "100%",
                height = 200,
                flexBasis = 0,
                paddingLeft = 4,
                paddingRight = 4,
                paddingTop = 4,
                children = {
                    objListPanel_,
                },
            },
        },
    }
end

-- ============================================================================
-- 构建底部状态栏
-- ============================================================================

local function BuildStatusBar()
    statusLabel_ = UI.Label {
        text = "就绪 | M: 退出编辑器 | G: 网格吸附 | Del: 删除 | Ctrl+Z/Y: 撤销/重做",
        fontSize = 12,
        fontColor = TEXT_DIM,
    }

    return UI.Panel {
        width = "100%",
        height = 28,
        flexDirection = "row",
        alignItems = "center",
        backgroundColor = BG_DARK,
        paddingLeft = 12,
        children = {
            statusLabel_,
        },
    }
end

-- ============================================================================
-- 刷新属性面板
-- ============================================================================

function RefreshPropertyPanel()
    if not propPanel_ then return end
    propPanel_:ClearChildren()

    local obj = editorMain_.GetSelectedObject()
    if not obj then
        propPanel_:AddChild(UI.Label {
            text = "未选中对象",
            fontSize = 13,
            fontColor = TEXT_DIM,
        })
        return
    end

    -- 类型
    propPanel_:AddChild(UI.Label {
        text = "类型: " .. (TYPE_NAMES[obj.type] or obj.type),
        fontSize = 14,
        fontColor = { 100, 200, 255, 255 },
    })

    -- 位置
    propPanel_:AddChild(UI.Label {
        text = "位置",
        fontSize = 12,
        fontColor = TEXT_COLOR,
        marginTop = 8,
    })

    local posFields = { "x", "z" }
    for _, axis in ipairs(posFields) do
        local val = obj.pos and obj.pos[axis] or 0
        propPanel_:AddChild(UI.Panel {
            width = "100%",
            flexDirection = "row",
            alignItems = "center",
            gap = 4,
            children = {
                UI.Label {
                    text = string.upper(axis) .. ":",
                    fontSize = 12,
                    fontColor = TEXT_DIM,
                    width = 20,
                },
                UI.Slider {
                    value = val,
                    min = -25,
                    max = 25,
                    step = 0.5,
                    flexGrow = 1,
                    onChange = function(self, v)
                        local newPos = {
                            x = obj.pos.x,
                            y = obj.pos.y,
                            z = obj.pos.z
                        }
                        newPos[axis] = v
                        editorMain_.MoveSelected(Vector3(newPos.x, newPos.y, newPos.z))
                        RefreshAll()
                    end,
                },
            },
        })
    end

    -- Y 位置
    propPanel_:AddChild(UI.Panel {
        width = "100%",
        flexDirection = "row",
        alignItems = "center",
        gap = 4,
        children = {
            UI.Label {
                text = "Y:",
                fontSize = 12,
                fontColor = TEXT_DIM,
                width = 20,
            },
            UI.Slider {
                value = obj.pos and obj.pos.y or 0,
                min = 0,
                max = 10,
                step = 0.25,
                flexGrow = 1,
                onChange = function(self, v)
                    editorMain_.UpdateSelectedProperty("pos", {
                        x = obj.pos.x, y = v, z = obj.pos.z
                    })
                    RefreshAll()
                end,
            },
        },
    })

    -- 类型特定属性
    if obj.type == "cover" or obj.type == "wall" or obj.type == "floor" then
        propPanel_:AddChild(UI.Label {
            text = "尺寸",
            fontSize = 12,
            fontColor = TEXT_COLOR,
            marginTop = 8,
        })
        local sizeAxes = { { k = "x", label = "宽" }, { k = "y", label = "高" }, { k = "z", label = "深" } }
        for _, sa in ipairs(sizeAxes) do
            local sv = obj.size and obj.size[sa.k] or 1
            propPanel_:AddChild(UI.Panel {
                width = "100%",
                flexDirection = "row",
                alignItems = "center",
                gap = 4,
                children = {
                    UI.Label {
                        text = sa.label,
                        fontSize = 11,
                        fontColor = TEXT_DIM,
                        width = 20,
                    },
                    UI.Slider {
                        value = sv,
                        min = 0.3,
                        max = 15,
                        step = 0.1,
                        flexGrow = 1,
                        onChange = function(self, v)
                            local newSize = {
                                x = obj.size.x,
                                y = obj.size.y,
                                z = obj.size.z,
                            }
                            newSize[sa.k] = v
                            editorMain_.UpdateSelectedProperty("size", newSize)
                            RefreshAll()
                        end,
                    },
                },
            })
        end

    elseif obj.type == "pillar" then
        propPanel_:AddChild(UI.Label { text = "参数", fontSize = 12, fontColor = TEXT_COLOR, marginTop = 8 })
        propPanel_:AddChild(UI.Panel {
            width = "100%", flexDirection = "row", alignItems = "center", gap = 4,
            children = {
                UI.Label { text = "半径", fontSize = 11, fontColor = TEXT_DIM, width = 30 },
                UI.Slider { value = obj.radius or 0.6, min = 0.2, max = 3, step = 0.1, flexGrow = 1,
                    onChange = function(self, v) editorMain_.UpdateSelectedProperty("radius", v); RefreshAll() end },
            },
        })
        propPanel_:AddChild(UI.Panel {
            width = "100%", flexDirection = "row", alignItems = "center", gap = 4,
            children = {
                UI.Label { text = "高度", fontSize = 11, fontColor = TEXT_DIM, width = 30 },
                UI.Slider { value = obj.height or 3, min = 0.5, max = 8, step = 0.25, flexGrow = 1,
                    onChange = function(self, v) editorMain_.UpdateSelectedProperty("height", v); RefreshAll() end },
            },
        })

    elseif obj.type == "lwall" then
        propPanel_:AddChild(UI.Label { text = "参数", fontSize = 12, fontColor = TEXT_COLOR, marginTop = 8 })
        local lwProps = {
            { key = "armLen", label = "臂长", min = 1, max = 8 },
            { key = "wallH", label = "高度", min = 0.5, max = 5 },
            { key = "thickness", label = "厚度", min = 0.2, max = 2 },
            { key = "rotY", label = "旋转", min = 0, max = 360 },
        }
        for _, p in ipairs(lwProps) do
            propPanel_:AddChild(UI.Panel {
                width = "100%", flexDirection = "row", alignItems = "center", gap = 4,
                children = {
                    UI.Label { text = p.label, fontSize = 11, fontColor = TEXT_DIM, width = 30 },
                    UI.Slider { value = obj[p.key] or 0, min = p.min, max = p.max, step = (p.key == "rotY") and 15 or 0.1, flexGrow = 1,
                        onChange = function(self, v) editorMain_.UpdateSelectedProperty(p.key, v); RefreshAll() end },
                },
            })
        end

    elseif obj.type == "ramp" then
        propPanel_:AddChild(UI.Label { text = "参数", fontSize = 12, fontColor = TEXT_COLOR, marginTop = 8 })
        local rProps = {
            { key = "length", label = "长度", min = 1, max = 10 },
            { key = "width", label = "宽度", min = 1, max = 6 },
            { key = "height", label = "高度", min = 0.5, max = 5 },
            { key = "rotY", label = "旋转", min = 0, max = 360 },
        }
        for _, p in ipairs(rProps) do
            propPanel_:AddChild(UI.Panel {
                width = "100%", flexDirection = "row", alignItems = "center", gap = 4,
                children = {
                    UI.Label { text = p.label, fontSize = 11, fontColor = TEXT_DIM, width = 30 },
                    UI.Slider { value = obj[p.key] or 0, min = p.min, max = p.max, step = (p.key == "rotY") and 15 or 0.1, flexGrow = 1,
                        onChange = function(self, v) editorMain_.UpdateSelectedProperty(p.key, v); RefreshAll() end },
                },
            })
        end
    end
end

-- ============================================================================
-- 刷新对象列表
-- ============================================================================

function RefreshObjectList()
    if not objListPanel_ then return end
    objListPanel_:ClearChildren()

    local mapData = editorMain_.GetMapData()
    if not mapData or not mapData.objects then return end

    local selIdx = editorMain_.GetSelectedObjIndex()

    for i, obj in ipairs(mapData.objects) do
        local isSelected = (i == selIdx)
        local typeName = TYPE_NAMES[obj.type] or obj.type
        local label = string.format("#%d %s", i, typeName)

        objListPanel_:AddChild(UI.Button {
            text = label,
            variant = isSelected and "primary" or "secondary",
            width = "100%",
            height = 26,
            fontSize = 11,
            onClick = function()
                editorMain_.SelectByIndex(i)
                RefreshAll()
            end,
        })
    end

    -- 总数
    objListPanel_:AddChild(UI.Label {
        text = "共 " .. #mapData.objects .. " 个对象",
        fontSize = 11,
        fontColor = TEXT_DIM,
        textAlign = "center",
        marginTop = 4,
    })
end

-- ============================================================================
-- 刷新所有 UI
-- ============================================================================

function RefreshAll()
    RefreshPropertyPanel()
    RefreshObjectList()
    if gridLabel_ then
        gridLabel_.text = "网格: " .. editorMain_.GetGridSnap() .. "m"
    end
end

-- ============================================================================
-- 状态栏
-- ============================================================================

function SetStatus(msg)
    if statusLabel_ then
        statusLabel_.text = msg
    end
end

-- ============================================================================
-- 加载对话框（简单实现：列出所有地图文件）
-- ============================================================================

function ShowLoadDialog()
    local files = MapSerializer.ListMaps()
    if #files == 0 then
        SetStatus("没有已保存的地图")
        return
    end

    -- 创建一个临时面板叠加在中间
    local loadPanel
    local children = {
        UI.Label {
            text = "选择要加载的地图",
            fontSize = 16,
            fontColor = TEXT_COLOR,
            textAlign = "center",
        },
        UI.Panel { width = "100%", height = 1, backgroundColor = { 80, 80, 88, 150 }, marginTop = 8, marginBottom = 8 },
    }

    for _, fname in ipairs(files) do
        if fname ~= "" then
            table.insert(children, UI.Button {
                text = fname,
                variant = "secondary",
                width = "100%",
                onClick = function()
                    editorMain_.LoadMap(fname)
                    -- 移除加载面板
                    if loadPanel then
                        loadPanel:SetVisible(false)
                    end
                    RefreshAll()
                    SetStatus("已加载: " .. fname)
                end,
            })
        end
    end

    table.insert(children, UI.Panel { height = 8 })
    table.insert(children, UI.Button {
        text = "取消",
        variant = "danger",
        width = "100%",
        onClick = function()
            if loadPanel then
                loadPanel:SetVisible(false)
            end
        end,
    })

    loadPanel = UI.Panel {
        position = "fixed",
        top = "30%",
        left = "35%",
        width = 300,
        backgroundColor = { 40, 40, 48, 245 },
        borderRadius = 12,
        padding = 16,
        gap = 6,
        flexDirection = "column",
        children = children,
    }

    root_:AddChild(loadPanel)
end

-- ============================================================================
-- 显示/隐藏
-- ============================================================================

--- 显示编辑器 UI
---@param editorMainRef table  EditorMain 模块引用
function EditorUI.Show(editorMainRef)
    editorMain_ = editorMainRef
    InitUISystem()

    root_ = UI.Panel {
        width = "100%",
        height = "100%",
        flexDirection = "column",
        children = {
            -- 顶部菜单栏
            BuildTopBar(),
            -- 中间区域（工具栏 + 视口 + 属性面板）
            UI.Panel {
                width = "100%",
                flexGrow = 1,
                flexBasis = 0,
                flexDirection = "row",
                children = {
                    -- 左侧工具栏
                    BuildToolbar(),
                    -- 中间视口区域（透明，让 3D 场景显示）
                    UI.Panel {
                        flexGrow = 1,
                        flexBasis = 0,
                        pointerEvents = "none",
                    },
                    -- 右侧属性面板
                    BuildPropertyPanel(),
                },
            },
            -- 底部状态栏
            BuildStatusBar(),
        },
    }

    UI.SetRoot(root_)
end

--- 隐藏编辑器 UI
function EditorUI.Hide()
    if root_ then
        UI.Shutdown()
        root_ = nil
        uiInited_ = false
    end
    propPanel_ = nil
    statusLabel_ = nil
    objListPanel_ = nil
    gridLabel_ = nil
end

--- 是否鼠标在 UI 面板上方（手动区域检测）
--- UI.IsPointerOverUI() 因根面板覆盖全屏而始终返回 true，
--- 所以改为手动检测鼠标是否在四周 UI 面板的像素范围内。
---@return boolean
function EditorUI.IsPointerOverUI()
    local mx = input.mousePosition.x
    local my = input.mousePosition.y
    local w = graphics.width
    local h = graphics.height
    local dpr = graphics:GetDPR()

    -- 逻辑尺寸 → 物理像素（input.mousePosition 是物理像素坐标）
    local topPx    = 44 * dpr   -- 顶部菜单栏 40 + 余量
    local bottomPx = 32 * dpr   -- 底部状态栏 28 + 余量
    local leftPx   = 115 * dpr  -- 左侧工具栏 110 + 余量
    local rightPx  = 245 * dpr  -- 右侧属性面板 240 + 余量

    -- 鼠标在任一 UI 区域内 → over UI
    if my < topPx then return true end
    if my > (h - bottomPx) then return true end
    if mx < leftPx then return true end
    if mx > (w - rightPx) then return true end

    return false
end

---@param dt number
function EditorUI.Update(dt)
    -- 定期刷新网格标签
    if gridLabel_ and editorMain_ then
        local snap = editorMain_.GetGridSnap()
        local text = snap > 0 and ("网格: " .. snap .. "m") or "网格: 关"
        gridLabel_.text = text
    end
end

return EditorUI
