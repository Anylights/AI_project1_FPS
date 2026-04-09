-- ============================================================================
-- EditorActions.lua - 编辑器 3D 交互操作
-- 射线拾取、放置对象、拖拽移动
-- ============================================================================

local Arena = require("world.Arena")
local Settings = require("config.Settings")

local EditorActions = {}

---@type Scene
local scene_ = nil
---@type Camera
local camera_ = nil
---@type Node
local cameraNode_ = nil

-- 拖拽状态
local dragging_ = false
local dragStartWorld_ = nil   -- 拖拽起始世界坐标（Y=0 平面）
local dragObjIndex_ = nil     -- 被拖拽对象索引
local dragOrigPos_ = nil      -- 拖拽开始时对象原始 pos（用于 undo）

-- ============================================================================
-- 初始化
-- ============================================================================

---@param scene Scene
---@param camera Camera
---@param cameraNode Node
function EditorActions.Init(scene, camera, cameraNode)
    scene_ = scene
    camera_ = camera
    cameraNode_ = cameraNode
    dragging_ = false
    dragStartWorld_ = nil
    dragObjIndex_ = nil
    dragOrigPos_ = nil
end

-- ============================================================================
-- 射线拾取
-- ============================================================================

--- 从当前鼠标位置发射射线，返回命中的场景节点
---@param maxDist number|nil
---@return table|nil  { node, position, normal, distance }
local function RaycastMouse(maxDist)
    if not camera_ or not scene_ then return nil end

    -- mousePosition 返回像素坐标, GetScreenRay 需要 0-1 归一化坐标
    -- graphics.width/height 返回物理像素（与 mousePosition 同单位）
    local mx = input.mousePosition.x
    local my = input.mousePosition.y
    local nx = mx / graphics.width
    local ny = my / graphics.height

    local ray = camera_:GetScreenRay(nx, ny)
    local pw = scene_:GetComponent("PhysicsWorld")
    if not pw then return nil end

    local result = pw:RaycastSingle(ray, maxDist or 300.0)

    if result.body then
        return {
            node = result.body:GetNode(),
            position = result.position,
            normal = result.normal,
            distance = result.distance,
        }
    end
    return nil
end

--- 获取鼠标射线与 Y=yPlane 平面的交点
---@param yPlane number
---@return Vector3|nil
local function GetMouseWorldOnPlane(yPlane)
    if not camera_ then return nil end

    local mx = input.mousePosition.x
    local my = input.mousePosition.y
    local nx = mx / graphics.width
    local ny = my / graphics.height

    local ray = camera_:GetScreenRay(nx, ny)
    local orig = ray.origin
    local dir = ray.direction

    -- 平面交叉: orig.y + t * dir.y = yPlane
    if math.abs(dir.y) < 0.001 then return nil end
    local t = (yPlane - orig.y) / dir.y
    if t < 0 then return nil end

    return Vector3(orig.x + dir.x * t, yPlane, orig.z + dir.z * t)
end

-- ============================================================================
-- 从命中节点找到对应的 mapData 对象索引
-- ============================================================================

--- 通过节点 ID 找到 mapData 对象索引
---@param nodeId number
---@return number|nil
local function FindObjIndexByNodeId(nodeId)
    if not Arena.EditorNodes or not Arena.EditorNodes[nodeId] then return nil end
    local targetObj = Arena.EditorNodes[nodeId]
    local EditorMain = require("editor.EditorMain")
    local mapData = EditorMain.GetMapData()
    if not mapData then return nil end
    for i, obj in ipairs(mapData.objects) do
        if obj == targetObj then
            return i
        end
    end
    return nil
end

--- 查找命中节点对应的可编辑对象索引（处理 LWall 子节点）
---@param hitNode Node
---@return number|nil objIndex
---@return Node|nil  实际的编辑器节点（LWall 返回 parent）
local function FindEditableObj(hitNode)
    if not Arena.EditorNodes then return nil, nil end

    -- 先检查自身
    local nodeId = hitNode:GetID()
    if Arena.EditorNodes[nodeId] then
        local idx = FindObjIndexByNodeId(nodeId)
        if idx then return idx, hitNode end
    end

    -- 对于 LWall 的子节点（LArm1/LArm2），检查父节点
    local parent = hitNode:GetParent()
    if parent then
        local parentId = parent:GetID()
        if Arena.EditorNodes[parentId] then
            local idx = FindObjIndexByNodeId(parentId)
            if idx then return idx, parent end
        end
    end

    return nil, nil
end

-- ============================================================================
-- 拖拽时直接移动节点（不重建场景）
-- ============================================================================

--- 根据 mapData 中的对象索引，找到对应的场景节点
---@param objIdx number
---@return Node|nil
local function FindSceneNodeByObjIndex(objIdx)
    if not Arena.EditorNodes then return nil end
    local EditorMain = require("editor.EditorMain")
    local mapData = EditorMain.GetMapData()
    if not mapData then return nil end
    local targetObj = mapData.objects[objIdx]
    if not targetObj then return nil end

    for nodeId, obj in pairs(Arena.EditorNodes) do
        if obj == targetObj then
            return scene_:GetNode(nodeId)
        end
    end
    return nil
end

--- 计算节点位置：不同类型的对象，pos 到 node.position 的映射不同
---@param obj table  mapData 中的对象数据
---@param worldX number
---@param worldZ number
---@return Vector3
local function CalcNodePosition(obj, worldX, worldZ)
    if obj.type == "cover" or obj.type == "wall" then
        local halfY = (obj.size and obj.size.y or 1) * 0.5
        return Vector3(worldX, (obj.pos and obj.pos.y or 0) + halfY, worldZ)
    elseif obj.type == "pillar" then
        local h = obj.height or 3.0
        return Vector3(worldX, h * 0.5, worldZ)
    elseif obj.type == "lwall" then
        return Vector3(worldX, obj.pos and obj.pos.y or 0, worldZ)
    elseif obj.type == "ramp" then
        local height = obj.height or 2.0
        return Vector3(worldX, height * 0.5, worldZ)
    elseif obj.type == "floor" then
        return Vector3(worldX, obj.pos and obj.pos.y or 0, worldZ)
    end
    return Vector3(worldX, 0, worldZ)
end

-- ============================================================================
-- 主更新
-- ============================================================================

---@param dt number
---@param mapData table
---@param gridSnap number
---@param placeTool string|nil
function EditorActions.Update(dt, mapData, gridSnap, placeTool)
    if not scene_ or not camera_ then return end

    local EditorMain = require("editor.EditorMain")

    -- ============================
    -- 放置模式
    -- ============================
    if placeTool then
        if input:GetMouseButtonPress(MOUSEB_LEFT) then
            local hit = RaycastMouse(300.0)
            local placePos
            if hit then
                placePos = hit.position
            else
                placePos = GetMouseWorldOnPlane(0)
            end
            if placePos then
                EditorMain.PlaceObject(placeTool, Vector3(placePos.x, 0, placePos.z))
            end
        end
        return
    end

    -- ============================
    -- 选择/拖拽模式
    -- ============================

    -- 左键按下：选中/开始拖拽
    if input:GetMouseButtonPress(MOUSEB_LEFT) then
        dragging_ = false
        dragObjIndex_ = nil
        dragOrigPos_ = nil

        local hit = RaycastMouse(300.0)
        if hit then
            local objIdx, editNode = FindEditableObj(hit.node)

            if objIdx then
                EditorMain.SelectByIndex(objIdx)
                -- 准备拖拽
                dragging_ = true
                dragStartWorld_ = GetMouseWorldOnPlane(0)
                dragObjIndex_ = objIdx
                -- 记录原始位置（用于 undo）
                local obj = mapData.objects[objIdx]
                if obj and obj.pos then
                    dragOrigPos_ = { x = obj.pos.x, y = obj.pos.y, z = obj.pos.z }
                end
            else
                EditorMain.ClearSelection()
            end
        else
            EditorMain.ClearSelection()
        end
    end

    -- 拖拽中：直接移动节点（不重建场景）
    if dragging_ and input:GetMouseButtonDown(MOUSEB_LEFT) then
        if dragObjIndex_ and dragStartWorld_ then
            local curWorld = GetMouseWorldOnPlane(0)
            if curWorld then
                local delta = curWorld - dragStartWorld_
                if delta:Length() > 0.05 then
                    local obj = mapData.objects[dragObjIndex_]
                    if obj then
                        -- 计算新位置
                        local newX = dragOrigPos_.x + (curWorld.x - dragStartWorld_.x)
                        local newZ = dragOrigPos_.z + (curWorld.z - dragStartWorld_.z)

                        -- 网格吸附
                        if gridSnap > 0 then
                            newX = math.floor(newX / gridSnap + 0.5) * gridSnap
                            newZ = math.floor(newZ / gridSnap + 0.5) * gridSnap
                        end

                        -- 直接移动场景节点（不重建）
                        local node = FindSceneNodeByObjIndex(dragObjIndex_)
                        if node then
                            node.position = CalcNodePosition(obj, newX, newZ)
                        end

                        -- 更新 mapData 中的位置（但不记录 undo，松开时才记录）
                        obj.pos.x = newX
                        obj.pos.z = newZ
                    end
                end
            end
        end
    end

    -- 松开左键：结束拖拽，记录 undo
    if dragging_ and not input:GetMouseButtonDown(MOUSEB_LEFT) then
        if dragObjIndex_ and dragOrigPos_ then
            local obj = mapData.objects[dragObjIndex_]
            if obj then
                local finalX = obj.pos.x
                local finalZ = obj.pos.z
                -- 只有在位置真正改变时才记录 undo
                if math.abs(finalX - dragOrigPos_.x) > 0.01 or math.abs(finalZ - dragOrigPos_.z) > 0.01 then
                    local EditorHistory = require("editor.EditorHistory")
                    local idx = dragObjIndex_
                    local oldPos = { x = dragOrigPos_.x, y = dragOrigPos_.y, z = dragOrigPos_.z }
                    local newPos = { x = finalX, y = obj.pos.y, z = finalZ }

                    EditorHistory.Record({
                        desc = "Move " .. (obj.type or "object"),
                        redo = function()
                            mapData.objects[idx].pos = { x = newPos.x, y = newPos.y, z = newPos.z }
                        end,
                        undo = function()
                            mapData.objects[idx].pos = { x = oldPos.x, y = oldPos.y, z = oldPos.z }
                        end,
                    }, true)  -- skipExec=true: 不执行 redo，因为位置已经就位
                end
            end
        end
        dragging_ = false
        dragObjIndex_ = nil
        dragOrigPos_ = nil
    end
end

-- ============================================================================
-- 公开接口
-- ============================================================================

--- 获取鼠标射线命中信息
---@return table|nil
function EditorActions.GetMouseRaycast()
    return RaycastMouse(300.0)
end

--- 获取鼠标在 Y=0 平面的位置
---@return Vector3|nil
function EditorActions.GetMouseWorldPos()
    return GetMouseWorldOnPlane(0)
end

return EditorActions
