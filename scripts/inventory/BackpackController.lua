-- ============================================================================
-- BackpackController.lua - 背包控制器
-- Tab 键切换背包开关，管理鼠标模式和时间缩放
-- ============================================================================

local Settings = require("config.Settings")
local GridInventory = require("inventory.GridInventory")
local ItemDatabase = require("inventory.ItemDatabase")
local ItemEffects = require("inventory.ItemEffects")
local TagSystem = require("inventory.TagSystem")
local BackpackUI = require("ui.BackpackUI")

local BackpackController = {}

-- 状态
local isOpen_ = false
local inventory_ = nil

-- 外部引用
---@type Scene
local scene_ = nil
local onStatsChanged_ = nil  -- function(effects, synergyEffects)
local onDropToWorld_ = nil    -- function(itemId)  丢弃到世界的回调

--- 初始化
---@param scene Scene
---@param onStatsChangedFn function|nil  属性变化回调
---@param onDropToWorldFn function|nil   丢弃到世界回调 function(itemId)
function BackpackController.Init(scene, onStatsChangedFn, onDropToWorldFn)
    scene_ = scene
    onStatsChanged_ = onStatsChangedFn
    onDropToWorld_ = onDropToWorldFn

    -- 创建背包数据
    inventory_ = GridInventory.New()
    inventory_.onChange = function()
        -- 重新计算属性加成 + 流派联动
        local effects = ItemEffects.Calculate(inventory_)
        local synergyEffects = TagSystem.Update(inventory_)
        if onStatsChanged_ then
            onStatsChanged_(effects, synergyEffects)
        end
    end

    -- 创建 UI（拖出格子外 → 从背包移除并丢到世界中）
    BackpackUI.Create(inventory_, function(itemIndex)
        local removedId = inventory_:RemoveItem(itemIndex)
        if removedId then
            print("[Backpack] Dropped to world: " .. removedId)
            if onDropToWorld_ then
                onDropToWorld_(removedId)
            end
        end
    end)

    print("[Backpack] Initialized")
end

--- 每帧更新（检测 Tab 键）
---@param dt number
function BackpackController.Update(dt)
    if input:GetKeyPress(KEY_TAB) then
        BackpackController.Toggle()
    end
end

--- 切换背包开关
function BackpackController.Toggle()
    if isOpen_ then
        BackpackController.Close()
    else
        BackpackController.Open()
    end
end

--- 打开背包
function BackpackController.Open()
    if isOpen_ then return end
    isOpen_ = true

    -- 切换鼠标模式：释放光标
    input.mouseMode = MM_ABSOLUTE
    input.mouseVisible = true

    -- 减速时间
    if scene_ then
        scene_.timeScale = Settings.Backpack.SlowMotionScale
    end

    -- 显示 UI
    BackpackUI.Show()

    print("[Backpack] Opened")
end

--- 关闭背包
function BackpackController.Close()
    if not isOpen_ then return end
    isOpen_ = false

    -- 恢复 FPS 鼠标模式
    input.mouseMode = MM_RELATIVE

    -- 恢复时间
    if scene_ then
        scene_.timeScale = 1.0
    end

    -- 隐藏 UI
    BackpackUI.Hide()

    print("[Backpack] Closed")
end

--- 尝试添加物品到背包
---@param itemId string
---@return boolean success
function BackpackController.TryAddItem(itemId)
    if inventory_ == nil then return false end

    local index = inventory_:AutoPlace(itemId)
    if index then
        local def = ItemDatabase.Get(itemId)
        print("[Backpack] Added: " .. (def and def.name or itemId))
        return true
    else
        print("[Backpack] Full! Cannot add: " .. itemId)
        return false
    end
end

--- 背包是否打开
---@return boolean
function BackpackController.IsOpen()
    return isOpen_
end

--- 获取背包数据
---@return table GridInventory
function BackpackController.GetInventory()
    return inventory_
end

--- 获取当前属性加成
---@return table
function BackpackController.GetEffects()
    if inventory_ == nil then return {} end
    return ItemEffects.Calculate(inventory_)
end

--- 获取当前流派联动列表（用于 HUD 显示）
---@return table[]
function BackpackController.GetSynergyList()
    return TagSystem.GetActiveSynergyList()
end

--- 清理
function BackpackController.Shutdown()
    BackpackUI.Shutdown()
    if isOpen_ then
        BackpackController.Close()
    end
end

return BackpackController
