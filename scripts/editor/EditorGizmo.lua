-- ============================================================================
-- EditorGizmo.lua - 选中高亮 + 网格线（DebugRenderer 实现）
-- ============================================================================

local EditorGizmo = {}

---@type Scene
local scene_ = nil
---@type DebugRenderer
local debugRenderer_ = nil

-- ============================================================================
-- 初始化
-- ============================================================================

---@param scene Scene
function EditorGizmo.Init(scene)
    scene_ = scene
    debugRenderer_ = scene:GetComponent("DebugRenderer")
end

--- 清除（退出编辑器时调用）
function EditorGizmo.Clear()
    -- DebugRenderer 自动清除每帧
end

-- ============================================================================
-- 更新（每帧绘制）
-- ============================================================================

---@param dt number
---@param selectedNodeId number|nil
function EditorGizmo.Update(dt, selectedNodeId)
    if not debugRenderer_ or not scene_ then return end

    -- 绘制网格线
    EditorGizmo.DrawGrid()

    -- 绘制刷怪点/补给点标记
    EditorGizmo.DrawMarkers()

    -- 绘制选中高亮
    if selectedNodeId then
        local node = scene_:GetNode(selectedNodeId)
        if node then
            EditorGizmo.DrawSelectionBox(node)
        end
    end
end

-- ============================================================================
-- 网格线
-- ============================================================================

function EditorGizmo.DrawGrid()
    local dr = debugRenderer_
    local gridSize = 50
    local step = 5
    local y = 0.01  -- 略高于地面避免 z-fighting
    local color = Color(0.4, 0.4, 0.4, 0.3)
    local halfGrid = gridSize / 2

    for x = -halfGrid, halfGrid, step do
        dr:AddLine(Vector3(x, y, -halfGrid), Vector3(x, y, halfGrid), color, false)
    end
    for z = -halfGrid, halfGrid, step do
        dr:AddLine(Vector3(-halfGrid, y, z), Vector3(halfGrid, y, z), color, false)
    end

    -- 坐标轴
    dr:AddLine(Vector3(-halfGrid, y, 0), Vector3(halfGrid, y, 0), Color(1, 0, 0, 0.5), false) -- X 红
    dr:AddLine(Vector3(0, y, -halfGrid), Vector3(0, y, halfGrid), Color(0, 0, 1, 0.5), false) -- Z 蓝
end

-- ============================================================================
-- 选中高亮（用线框包围盒）
-- ============================================================================

---@param node Node
function EditorGizmo.DrawSelectionBox(node)
    local dr = debugRenderer_
    local color = Color(1, 1, 0, 1)  -- 黄色

    -- 获取节点的世界包围盒
    local model = node:GetComponent("StaticModel")
    if model then
        local bb = model.worldBoundingBox
        dr:AddBoundingBox(bb, color, false)
        return
    end

    -- 对于 LWall 等父节点，绘制子节点
    local numChildren = node:GetNumChildren(false)
    if numChildren > 0 then
        for i = 0, numChildren - 1 do
            local child = node:GetChild(i)
            local childModel = child:GetComponent("StaticModel")
            if childModel then
                local bb = childModel.worldBoundingBox
                dr:AddBoundingBox(bb, color, false)
            end
        end
    else
        -- 最后手段：画一个小十字
        local pos = node.worldPosition
        local s = 0.5
        dr:AddLine(pos - Vector3(s, 0, 0), pos + Vector3(s, 0, 0), color, false)
        dr:AddLine(pos - Vector3(0, s, 0), pos + Vector3(0, s, 0), color, false)
        dr:AddLine(pos - Vector3(0, 0, s), pos + Vector3(0, 0, s), color, false)
    end
end

-- ============================================================================
-- 刷怪点/补给点标记
-- ============================================================================

function EditorGizmo.DrawMarkers()
    local dr = debugRenderer_
    local Arena = require("world.Arena")

    -- 刷怪点（红色菱形）
    if Arena.SpawnPoints then
        for _, sp in ipairs(Arena.SpawnPoints) do
            local s = 0.5
            dr:AddLine(sp - Vector3(s, 0, 0), sp + Vector3(s, 0, 0), Color(1, 0.2, 0.2, 0.8), false)
            dr:AddLine(sp - Vector3(0, 0, s), sp + Vector3(0, 0, s), Color(1, 0.2, 0.2, 0.8), false)
            dr:AddLine(sp - Vector3(0, s, 0), sp + Vector3(0, s, 0), Color(1, 0.2, 0.2, 0.8), false)
        end
    end

    -- 补给点（绿色菱形）
    if Arena.SupplyPositions then
        for _, sp in ipairs(Arena.SupplyPositions) do
            local s = 0.5
            dr:AddLine(sp - Vector3(s, 0, 0), sp + Vector3(s, 0, 0), Color(0.2, 1, 0.2, 0.8), false)
            dr:AddLine(sp - Vector3(0, 0, s), sp + Vector3(0, 0, s), Color(0.2, 1, 0.2, 0.8), false)
            dr:AddLine(sp - Vector3(0, s, 0), sp + Vector3(0, s, 0), Color(0.2, 1, 0.2, 0.8), false)
        end
    end
end

return EditorGizmo
