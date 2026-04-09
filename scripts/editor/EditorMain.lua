-- ============================================================================
-- EditorMain.lua - 地图编辑器主控
-- 职责：编辑器进入/退出、自由飞行相机、整合各子模块
-- ============================================================================

local Arena = require("world.Arena")
local MapSerializer = require("editor.MapSerializer")
local EditorHistory = require("editor.EditorHistory")
local Settings = require("config.Settings")

local EditorMain = {}

-- ============================================================================
-- 状态
-- ============================================================================

local active_ = false          -- 编辑器是否激活
local scene_ = nil             -- 场景引用
local cameraNode_ = nil        -- 编辑器专用相机节点
local camera_ = nil            -- Camera 组件
local viewport_ = nil          -- 编辑器视口

-- 自由飞行相机参数
local camYaw_ = 0
local camPitch_ = 45
local camSpeed_ = 15.0         -- 平移速度 m/s
local camFastMultiplier_ = 3.0 -- Shift加速倍率
local camSensitivity_ = 0.15   -- 鼠标灵敏度
local rightMouseDown_ = false  -- 右键按住时才旋转视角

-- 当前地图数据
local mapData_ = nil

-- 选中对象
local selectedNodeId_ = nil
local selectedObjIndex_ = nil  -- 在 mapData_.objects 中的索引

-- 当前放置工具
local placeTool_ = nil         -- nil=选择模式, "cover"/"pillar"/... = 放置模式

-- 网格吸附
local gridSnap_ = 1.0          -- 0 = 关闭

-- 编辑器子模块引用（延迟加载）
local EditorUI_ = nil
local EditorActions_ = nil
local EditorGizmo_ = nil

-- ============================================================================
-- 初始化
-- ============================================================================

--- 初始化编辑器（在 main.lua Start() 中调用一次）
---@param sceneRef Scene
function EditorMain.Init(sceneRef)
    scene_ = sceneRef

    -- 创建编辑器相机节点（常驻场景，仅编辑器模式激活）
    cameraNode_ = scene_:CreateChild("EditorCamera")
    cameraNode_.position = Vector3(0, 25, -25)
    camera_ = cameraNode_:CreateComponent("Camera")
    camera_.farClip = 500.0
    camera_.nearClip = 0.2
    camera_.fov = 60.0

    -- 初始不激活
    cameraNode_.enabled = false

    print("[EditorMain] Initialized")
end

--- 进入编辑器模式
---@param gameViewport Viewport  游戏视口（用于切换）
---@param onExitCallback function  退出编辑器时的回调
function EditorMain.Enter(gameViewport, onExitCallback)
    if active_ then return end
    active_ = true
    viewport_ = gameViewport

    -- 保存退出回调
    EditorMain.onExitCallback_ = onExitCallback

    -- 激活编辑器相机
    cameraNode_.enabled = true
    camYaw_ = 0
    camPitch_ = 45
    cameraNode_.position = Vector3(0, 30, -20)
    cameraNode_.rotation = Quaternion(camPitch_, camYaw_, 0)

    -- 切换视口到编辑器相机
    renderer:SetViewport(0, Viewport:new(scene_, camera_))

    -- 鼠标模式切换为绝对（显示光标）
    input.mouseMode = MM_ABSOLUTE
    input.mouseVisible = true

    -- 加载默认地图数据（从当前竞技场导出）
    if not mapData_ then
        mapData_ = Arena.ExportDefaultMapData()
    end

    -- 根据地图数据重建场景
    Arena.CreateFromMapData(scene_, mapData_)

    -- 清空历史
    EditorHistory.Clear()

    -- 清除选中
    selectedNodeId_ = nil
    selectedObjIndex_ = nil
    placeTool_ = nil

    -- 延迟加载子模块
    if not EditorUI_ then
        EditorUI_ = require("editor.EditorUI")
    end
    if not EditorActions_ then
        EditorActions_ = require("editor.EditorActions")
    end
    if not EditorGizmo_ then
        EditorGizmo_ = require("editor.EditorGizmo")
    end

    -- 初始化子模块
    EditorActions_.Init(scene_, camera_, cameraNode_)
    EditorGizmo_.Init(scene_)
    EditorUI_.Show(EditorMain)

    print("[EditorMain] Editor mode entered")
end

--- 退出编辑器模式
function EditorMain.Exit()
    if not active_ then return end
    active_ = false

    -- 隐藏编辑器 UI
    if EditorUI_ then
        EditorUI_.Hide()
    end

    -- 清除 gizmo
    if EditorGizmo_ then
        EditorGizmo_.Clear()
    end

    -- 禁用编辑器相机
    cameraNode_.enabled = false

    -- 还原鼠标
    input.mouseMode = MM_RELATIVE

    -- 恢复游戏视口
    if EditorMain.onExitCallback_ then
        EditorMain.onExitCallback_()
    end

    print("[EditorMain] Editor mode exited")
end

-- ============================================================================
-- 自由飞行相机
-- ============================================================================

local function UpdateFreeCamera(dt)
    -- 右键按住时旋转视角
    if input:GetMouseButtonDown(MOUSEB_RIGHT) then
        if not rightMouseDown_ then
            rightMouseDown_ = true
        end
        local dx = input.mouseMoveX
        local dy = input.mouseMoveY
        camYaw_ = camYaw_ + dx * camSensitivity_
        camPitch_ = camPitch_ + dy * camSensitivity_
        camPitch_ = math.max(-89, math.min(89, camPitch_))
    else
        rightMouseDown_ = false
    end

    cameraNode_.rotation = Quaternion(camPitch_, camYaw_, 0)

    -- WASD 平移
    local speed = camSpeed_
    if input:GetKeyDown(KEY_SHIFT) then
        speed = speed * camFastMultiplier_
    end

    local move = Vector3.ZERO
    if input:GetKeyDown(KEY_W) then move = move + Vector3.FORWARD end
    if input:GetKeyDown(KEY_S) then move = move + Vector3.BACK end
    if input:GetKeyDown(KEY_A) then move = move + Vector3.LEFT end
    if input:GetKeyDown(KEY_D) then move = move + Vector3.RIGHT end
    if input:GetKeyDown(KEY_E) then move = move + Vector3.UP end
    if input:GetKeyDown(KEY_Q) then move = move + Vector3.DOWN end

    if move:Length() > 0 then
        move = move:Normalized()
        cameraNode_:Translate(move * speed * dt)
    end

    -- 滚轮缩放速度
    local wheel = input.mouseMoveWheel
    if wheel ~= 0 then
        camSpeed_ = math.max(2.0, math.min(80.0, camSpeed_ + wheel * 2.0))
    end
end

-- ============================================================================
-- 更新循环
-- ============================================================================

---@param dt number
function EditorMain.Update(dt)
    if not active_ then return end

    -- 检查 UI 是否捕获了鼠标（如果是，不处理 3D 交互）
    local uiHover = false
    if EditorUI_ and EditorUI_.IsPointerOverUI then
        uiHover = EditorUI_.IsPointerOverUI()
    end

    -- 自由飞行相机更新
    UpdateFreeCamera(dt)

    -- 快捷键
    -- Ctrl+Z 撤销
    if input:GetKeyDown(KEY_CTRL) and input:GetKeyPress(KEY_Z) then
        if input:GetKeyDown(KEY_SHIFT) then
            local desc = EditorHistory.Redo()
            if desc then print("[Editor] Redo: " .. desc) end
        else
            local desc = EditorHistory.Undo()
            if desc then print("[Editor] Undo: " .. desc) end
        end
        -- 撤销/重做后从 mapData_ 重建场景
        EditorMain.RebuildScene()
        EditorMain.ClearSelection()
        return
    end

    -- Ctrl+S 保存
    if input:GetKeyDown(KEY_CTRL) and input:GetKeyPress(KEY_S) then
        EditorMain.SaveCurrentMap()
        return
    end

    -- Delete 删除选中
    if input:GetKeyPress(KEY_DELETE) and selectedObjIndex_ then
        EditorMain.DeleteSelected()
        return
    end

    -- Ctrl+D 复制选中
    if input:GetKeyDown(KEY_CTRL) and input:GetKeyPress(KEY_D) and selectedObjIndex_ then
        EditorMain.DuplicateSelected()
        return
    end

    -- G 切换网格吸附
    if input:GetKeyPress(KEY_G) then
        if gridSnap_ == 0 then
            gridSnap_ = 0.5
        elseif gridSnap_ == 0.5 then
            gridSnap_ = 1.0
        elseif gridSnap_ == 1.0 then
            gridSnap_ = 2.0
        else
            gridSnap_ = 0
        end
        print("[Editor] Grid snap: " .. gridSnap_)
    end

    -- 3D 交互（鼠标不在 UI 上时）
    if not uiHover then
        if EditorActions_ then
            EditorActions_.Update(dt, mapData_, gridSnap_, placeTool_)
        end
    end

    -- Gizmo 更新
    if EditorGizmo_ then
        EditorGizmo_.Update(dt, selectedNodeId_)
    end

    -- UI 更新
    if EditorUI_ then
        EditorUI_.Update(dt)
    end
end

-- ============================================================================
-- 对象操作（供 EditorActions 和 EditorUI 调用）
-- ============================================================================

--- 放置新对象
---@param objType string
---@param pos Vector3  世界坐标（地面位置）
function EditorMain.PlaceObject(objType, pos)
    if not mapData_ then return end

    local obj = MapSerializer.CreateObject(objType)
    if not obj then return end

    -- 网格吸附
    if gridSnap_ > 0 then
        pos = Vector3(
            math.floor(pos.x / gridSnap_ + 0.5) * gridSnap_,
            math.floor(pos.y / gridSnap_ + 0.5) * gridSnap_,
            math.floor(pos.z / gridSnap_ + 0.5) * gridSnap_
        )
    end

    obj.pos = { x = pos.x, y = pos.y, z = pos.z }

    -- 记录操作用于撤销
    local idx = #mapData_.objects + 1
    local objCopy = {}
    for k, v in pairs(obj) do
        if type(v) == "table" then
            objCopy[k] = {}
            for k2, v2 in pairs(v) do objCopy[k][k2] = v2 end
        else
            objCopy[k] = v
        end
    end

    EditorHistory.Record({
        desc = "Place " .. objType,
        redo = function()
            mapData_.objects[idx] = objCopy
        end,
        undo = function()
            table.remove(mapData_.objects, idx)
        end,
    }, false)

    -- 重建场景
    EditorMain.RebuildScene()
    EditorMain.ClearSelection()

    print("[Editor] Placed " .. objType .. " at " .. tostring(pos))
end

--- 删除选中对象
function EditorMain.DeleteSelected()
    if not selectedObjIndex_ or not mapData_ then return end
    local idx = selectedObjIndex_
    local removed = mapData_.objects[idx]
    if not removed then return end

    -- 深拷贝
    local removedCopy = {}
    for k, v in pairs(removed) do
        if type(v) == "table" then
            removedCopy[k] = {}
            for k2, v2 in pairs(v) do removedCopy[k][k2] = v2 end
        else
            removedCopy[k] = v
        end
    end

    EditorHistory.Record({
        desc = "Delete " .. (removed.type or "object"),
        redo = function()
            table.remove(mapData_.objects, idx)
        end,
        undo = function()
            table.insert(mapData_.objects, idx, removedCopy)
        end,
    }, false)

    EditorMain.RebuildScene()
    EditorMain.ClearSelection()
    print("[Editor] Deleted object #" .. idx)
end

--- 复制选中对象（偏移 2m）
function EditorMain.DuplicateSelected()
    if not selectedObjIndex_ or not mapData_ then return end
    local src = mapData_.objects[selectedObjIndex_]
    if not src then return end

    local obj = {}
    for k, v in pairs(src) do
        if type(v) == "table" then
            obj[k] = {}
            for k2, v2 in pairs(v) do obj[k][k2] = v2 end
        else
            obj[k] = v
        end
    end
    obj.pos = { x = (obj.pos.x or 0) + 2, y = obj.pos.y or 0, z = (obj.pos.z or 0) + 2 }

    local idx = #mapData_.objects + 1
    local objCopy = {}
    for k, v in pairs(obj) do
        if type(v) == "table" then
            objCopy[k] = {}
            for k2, v2 in pairs(v) do objCopy[k][k2] = v2 end
        else
            objCopy[k] = v
        end
    end

    EditorHistory.Record({
        desc = "Duplicate " .. (obj.type or "object"),
        redo = function()
            mapData_.objects[idx] = objCopy
        end,
        undo = function()
            table.remove(mapData_.objects, idx)
        end,
    }, false)

    EditorMain.RebuildScene()
    EditorMain.ClearSelection()
    print("[Editor] Duplicated object")
end

--- 移动选中对象到新位置（Slider / 快捷键调用时）
--- 会修改 mapData + 重建场景 + 记录 undo
---@param newPos Vector3
function EditorMain.MoveSelected(newPos)
    if not selectedObjIndex_ or not mapData_ then return end
    local obj = mapData_.objects[selectedObjIndex_]
    if not obj then return end

    -- 网格吸附
    if gridSnap_ > 0 then
        newPos = Vector3(
            math.floor(newPos.x / gridSnap_ + 0.5) * gridSnap_,
            math.floor(newPos.y / gridSnap_ + 0.5) * gridSnap_,
            math.floor(newPos.z / gridSnap_ + 0.5) * gridSnap_
        )
    end

    local oldPos = { x = obj.pos.x, y = obj.pos.y, z = obj.pos.z }
    local newP = { x = newPos.x, y = newPos.y, z = newPos.z }
    local idx = selectedObjIndex_

    EditorHistory.Record({
        desc = "Move " .. (obj.type or "object"),
        redo = function()
            mapData_.objects[idx].pos = { x = newP.x, y = newP.y, z = newP.z }
        end,
        undo = function()
            mapData_.objects[idx].pos = { x = oldPos.x, y = oldPos.y, z = oldPos.z }
        end,
    }, false)

    EditorMain.RebuildScene()
end

--- 更新选中对象的属性
---@param key string  属性名
---@param value any   新值
function EditorMain.UpdateSelectedProperty(key, value)
    if not selectedObjIndex_ or not mapData_ then return end
    local obj = mapData_.objects[selectedObjIndex_]
    if not obj then return end

    local oldValue = obj[key]
    local idx = selectedObjIndex_

    -- 深拷贝新旧值
    local function copyVal(v)
        if type(v) == "table" then
            local c = {}
            for k2, v2 in pairs(v) do c[k2] = v2 end
            return c
        end
        return v
    end

    local oldCopy = copyVal(oldValue)
    local newCopy = copyVal(value)

    EditorHistory.Record({
        desc = "Set " .. key,
        redo = function()
            mapData_.objects[idx][key] = copyVal(newCopy)
        end,
        undo = function()
            mapData_.objects[idx][key] = copyVal(oldCopy)
        end,
    }, false)

    EditorMain.RebuildScene()
end

-- ============================================================================
-- 场景重建
-- ============================================================================

--- 根据当前 mapData_ 重建场景（并保持选中状态）
function EditorMain.RebuildScene()
    if not mapData_ or not scene_ then return end
    Arena.CreateFromMapData(scene_, mapData_)
    -- 重建后重新查找选中对象的节点 ID
    if selectedObjIndex_ and Arena.EditorNodes then
        local targetObj = mapData_.objects[selectedObjIndex_]
        if targetObj then
            for nodeId, obj in pairs(Arena.EditorNodes) do
                if obj == targetObj then
                    selectedNodeId_ = nodeId
                    return
                end
            end
        end
        selectedNodeId_ = nil
    end
end

-- ============================================================================
-- 选择
-- ============================================================================

--- 选中指定对象（通过 mapData index）
---@param objIndex number
function EditorMain.SelectByIndex(objIndex)
    selectedObjIndex_ = objIndex
    -- 从 EditorNodes 找对应节点
    if Arena.EditorNodes then
        for nodeId, obj in pairs(Arena.EditorNodes) do
            -- 检查这个 obj 是否是 mapData_.objects[objIndex]
            if mapData_ and mapData_.objects[objIndex] == obj then
                selectedNodeId_ = nodeId
                return
            end
        end
    end
    selectedNodeId_ = nil
end

--- 根据场景节点 ID 选中
---@param nodeId number
function EditorMain.SelectByNodeId(nodeId)
    selectedNodeId_ = nodeId
    if Arena.EditorNodes and Arena.EditorNodes[nodeId] and mapData_ then
        local targetObj = Arena.EditorNodes[nodeId]
        for i, obj in ipairs(mapData_.objects) do
            if obj == targetObj then
                selectedObjIndex_ = i
                return
            end
        end
    end
    selectedObjIndex_ = nil
end

--- 清除选中
function EditorMain.ClearSelection()
    selectedNodeId_ = nil
    selectedObjIndex_ = nil
end

-- ============================================================================
-- 保存/加载
-- ============================================================================

--- 保存当前地图
---@param filename string|nil
function EditorMain.SaveCurrentMap(filename)
    if not mapData_ then return end
    local ok, msg = MapSerializer.Save(mapData_, filename)
    if ok then
        print("[Editor] Map saved: " .. msg)
    else
        print("[Editor] Save failed: " .. msg)
    end
end

--- 加载地图
---@param filename string
function EditorMain.LoadMap(filename)
    local data, msg = MapSerializer.Load(filename)
    if data then
        mapData_ = data
        EditorMain.RebuildScene()
        EditorHistory.Clear()
        EditorMain.ClearSelection()
        print("[Editor] Map loaded: " .. filename)
    else
        print("[Editor] Load failed: " .. msg)
    end
end

--- 新建空白地图
---@param name string|nil
function EditorMain.NewMap(name)
    mapData_ = MapSerializer.CreateEmpty(name)
    EditorMain.RebuildScene()
    EditorHistory.Clear()
    EditorMain.ClearSelection()
    print("[Editor] New map created: " .. (name or "untitled"))
end

--- 加载默认地图
function EditorMain.LoadDefaultMap()
    mapData_ = Arena.ExportDefaultMapData()
    EditorMain.RebuildScene()
    EditorHistory.Clear()
    EditorMain.ClearSelection()
    print("[Editor] Default map loaded")
end

-- ============================================================================
-- Getter
-- ============================================================================

function EditorMain.IsActive() return active_ end
function EditorMain.GetScene() return scene_ end
function EditorMain.GetCamera() return camera_ end
function EditorMain.GetCameraNode() return cameraNode_ end
function EditorMain.GetMapData() return mapData_ end
function EditorMain.GetSelectedNodeId() return selectedNodeId_ end
function EditorMain.GetSelectedObjIndex() return selectedObjIndex_ end
function EditorMain.GetPlaceTool() return placeTool_ end
function EditorMain.GetGridSnap() return gridSnap_ end

function EditorMain.SetPlaceTool(tool) placeTool_ = tool end
function EditorMain.SetGridSnap(snap) gridSnap_ = snap end

--- 获取选中对象数据
---@return table|nil
function EditorMain.GetSelectedObject()
    if selectedObjIndex_ and mapData_ and mapData_.objects[selectedObjIndex_] then
        return mapData_.objects[selectedObjIndex_]
    end
    return nil
end

return EditorMain
