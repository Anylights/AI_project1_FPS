-- ============================================================================
-- GridInventory.lua - 6x6 多格背包数据模型
-- 支持多格物品放置、移除、旋转检查
-- ============================================================================

local Settings = require("config.Settings")
local ItemDatabase = require("inventory.ItemDatabase")

local GridInventory = {}
GridInventory.__index = GridInventory

local GRID_W = Settings.Backpack.GridWidth
local GRID_H = Settings.Backpack.GridHeight

--- 创建新背包实例
---@return table
function GridInventory.New()
    local self = setmetatable({}, GridInventory)

    -- 网格占位表: grid[row][col] = placedItemIndex 或 0
    self.grid = {}
    for r = 1, GRID_H do
        self.grid[r] = {}
        for c = 1, GRID_W do
            self.grid[r][c] = 0
        end
    end

    -- 已放置的物品列表
    ---@type table[]
    self.items = {}   -- { { itemId, row, col, w, h, rotated } }

    self.onChange = nil   -- 回调: function()

    return self
end

--- 检查能否在 (row, col) 放置尺寸为 (w, h) 的物品
---@param row number  起始行(1-based)
---@param col number  起始列(1-based)
---@param w number    宽度(格数)
---@param h number    高度(格数)
---@param ignoreIndex number|nil  忽略的物品索引（用于移动检测）
---@return boolean
function GridInventory:CanPlace(row, col, w, h, ignoreIndex)
    -- 边界检查
    if row < 1 or col < 1 then return false end
    if row + h - 1 > GRID_H then return false end
    if col + w - 1 > GRID_W then return false end

    -- 碰撞检查
    for r = row, row + h - 1 do
        for c = col, col + w - 1 do
            local occupied = self.grid[r][c]
            if occupied ~= 0 and occupied ~= ignoreIndex then
                return false
            end
        end
    end

    return true
end

--- 放置物品
---@param itemId string
---@param row number
---@param col number
---@param rotated boolean|nil  是否旋转90度(w/h互换)
---@return number|nil  放置后的索引，失败返回nil
function GridInventory:PlaceItem(itemId, row, col, rotated)
    local def = ItemDatabase.Get(itemId)
    if def == nil then return nil end

    local w = def.gridW
    local h = def.gridH
    if rotated then
        w, h = h, w
    end

    if not self:CanPlace(row, col, w, h) then
        return nil
    end

    -- 注册
    local index = #self.items + 1
    self.items[index] = {
        itemId = itemId,
        row = row,
        col = col,
        w = w,
        h = h,
        rotated = rotated or false,
        level = 1,  -- 配件等级 (1~5)
    }

    -- 填充网格
    for r = row, row + h - 1 do
        for c = col, col + w - 1 do
            self.grid[r][c] = index
        end
    end

    -- pcall 保护：即使回调出错，PlaceItem 仍返回正确的 index
    if self.onChange then
        local ok, err = pcall(self.onChange)
        if not ok then
            print("[GridInventory] WARNING: onChange error: " .. tostring(err))
        end
    end
    return index
end

--- 自动放置（找到第一个能放下的位置）
---@param itemId string
---@return number|nil  放置后的索引
function GridInventory:AutoPlace(itemId)
    local def = ItemDatabase.Get(itemId)
    if def == nil then return nil end

    -- 先尝试不旋转
    for r = 1, GRID_H do
        for c = 1, GRID_W do
            if self:CanPlace(r, c, def.gridW, def.gridH) then
                return self:PlaceItem(itemId, r, c, false)
            end
        end
    end

    -- 再尝试旋转（仅当 w ~= h 时有意义）
    if def.gridW ~= def.gridH then
        for r = 1, GRID_H do
            for c = 1, GRID_W do
                if self:CanPlace(r, c, def.gridH, def.gridW) then
                    return self:PlaceItem(itemId, r, c, true)
                end
            end
        end
    end

    return nil
end

--- 移除物品
---@param index number
---@return string|nil  被移除的 itemId
function GridInventory:RemoveItem(index)
    local item = self.items[index]
    if item == nil then return nil end

    -- 清除网格
    for r = item.row, item.row + item.h - 1 do
        for c = item.col, item.col + item.w - 1 do
            if self.grid[r] and self.grid[r][c] == index then
                self.grid[r][c] = 0
            end
        end
    end

    local itemId = item.itemId
    self.items[index] = nil

    -- pcall 保护：即使回调出错，RemoveItem 仍返回正确的 itemId
    if self.onChange then
        local ok, err = pcall(self.onChange)
        if not ok then
            print("[GridInventory] WARNING: onChange error in RemoveItem: " .. tostring(err))
        end
    end
    return itemId
end

--- 获取所有已放置物品
---@return table[]
function GridInventory:GetAllItems()
    local result = {}
    for idx, item in pairs(self.items) do
        result[#result + 1] = {
            index = idx,
            itemId = item.itemId,
            row = item.row,
            col = item.col,
            w = item.w,
            h = item.h,
            rotated = item.rotated,
            level = item.level or 1,
        }
    end
    return result
end

--- 获取格子上的物品索引
---@param row number
---@param col number
---@return number  0=空
function GridInventory:GetCellItem(row, col)
    if row < 1 or row > GRID_H or col < 1 or col > GRID_W then
        return 0
    end
    return self.grid[row][col]
end

--- 升级指定物品
---@param index number  物品索引
---@param maxLevel number|nil  最大等级（默认5）
---@return boolean success
function GridInventory:UpgradeItem(index, maxLevel)
    local item = self.items[index]
    if item == nil then return false end
    maxLevel = maxLevel or 5
    if (item.level or 1) >= maxLevel then return false end
    item.level = (item.level or 1) + 1
    -- pcall 保护
    if self.onChange then
        local ok, err = pcall(self.onChange)
        if not ok then
            print("[GridInventory] WARNING: onChange error in UpgradeItem: " .. tostring(err))
        end
    end
    return true
end

--- 获取物品等级
---@param index number
---@return number
function GridInventory:GetItemLevel(index)
    local item = self.items[index]
    if item == nil then return 0 end
    return item.level or 1
end

--- 获取物品数据
---@param index number
---@return table|nil
function GridInventory:GetItem(index)
    return self.items[index]
end

--- 移动物品到新位置
---@param index number    物品索引
---@param newRow number   新起始行
---@param newCol number   新起始列
---@return boolean success
function GridInventory:MoveItem(index, newRow, newCol)
    local item = self.items[index]
    if item == nil then return false end

    -- 检查新位置是否可放置（忽略自身）
    if not self:CanPlace(newRow, newCol, item.w, item.h, index) then
        return false
    end

    -- 清除旧网格占位
    for r = item.row, item.row + item.h - 1 do
        for c = item.col, item.col + item.w - 1 do
            if self.grid[r] and self.grid[r][c] == index then
                self.grid[r][c] = 0
            end
        end
    end

    -- 更新位置
    item.row = newRow
    item.col = newCol

    -- 填充新网格
    for r = newRow, newRow + item.h - 1 do
        for c = newCol, newCol + item.w - 1 do
            self.grid[r][c] = index
        end
    end

    -- 通知变更
    if self.onChange then
        local ok, err = pcall(self.onChange)
        if not ok then
            print("[GridInventory] WARNING: onChange error in MoveItem: " .. tostring(err))
        end
    end
    return true
end

--- 获取物品数量
---@return number
function GridInventory:GetItemCount()
    local count = 0
    for _ in pairs(self.items) do
        count = count + 1
    end
    return count
end

--- 背包是否已满（简易判断：无空格）
---@return boolean
function GridInventory:IsFull()
    for r = 1, GRID_H do
        for c = 1, GRID_W do
            if self.grid[r][c] == 0 then
                return false
            end
        end
    end
    return true
end

--- 清空背包
function GridInventory:Clear()
    for r = 1, GRID_H do
        for c = 1, GRID_W do
            self.grid[r][c] = 0
        end
    end
    self.items = {}
    -- pcall 保护
    if self.onChange then
        local ok, err = pcall(self.onChange)
        if not ok then
            print("[GridInventory] WARNING: onChange error in Clear: " .. tostring(err))
        end
    end
end

return GridInventory
