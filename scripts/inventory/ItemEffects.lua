-- ============================================================================
-- ItemEffects.lua - 计算背包中所有物品的属性加成（含等级）
-- Step 2.1: 支持配件等级
-- Step 2.2: 统计标签
-- ============================================================================

local ItemDatabase = require("inventory.ItemDatabase")

local ItemEffects = {}

--- 计算背包中所有物品的总属性加成（含等级成长）
---@param gridInventory table  GridInventory 实例
---@return table  { statName = totalBonus }
function ItemEffects.Calculate(gridInventory)
    local totals = {}

    local items = gridInventory:GetAllItems()
    for _, placed in ipairs(items) do
        local level = placed.level or 1
        local effects = ItemDatabase.GetEffectsAtLevel(placed.itemId, level)
        for stat, value in pairs(effects) do
            totals[stat] = (totals[stat] or 0) + value
        end
    end

    return totals
end

--- 统计背包中所有标签数量
---@param gridInventory table  GridInventory 实例
---@return table  { tagName = count }
function ItemEffects.CountTags(gridInventory)
    local tags = {}

    local items = gridInventory:GetAllItems()
    for _, placed in ipairs(items) do
        local def = ItemDatabase.Get(placed.itemId)
        if def and def.tags then
            for _, tag in ipairs(def.tags) do
                tags[tag] = (tags[tag] or 0) + 1
            end
        end
    end

    return tags
end

--- 将效果应用到基础属性上
---@param baseStats table  { statName = baseValue }
---@param effects table    { statName = bonus }
---@return table           { statName = finalValue }
function ItemEffects.Apply(baseStats, effects)
    local result = {}
    for k, v in pairs(baseStats) do
        result[k] = v
    end
    for stat, bonus in pairs(effects) do
        result[stat] = (result[stat] or 0) + bonus
    end
    return result
end

return ItemEffects
