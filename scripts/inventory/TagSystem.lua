-- ============================================================================
-- TagSystem.lua - 标签流派联动系统
-- Step 2.2: 统计标签数量，触发2/4/6件阈值效果
-- ============================================================================

local ItemDatabase = require("inventory.ItemDatabase")
local ItemEffects = require("inventory.ItemEffects")

local TagSystem = {}

-- 流派联动效果定义
-- 每个标签在 2/4/6 件时触发不同效果
local SYNERGY_DEFS = {
    ["暴击"] = {
        [2] = { label = "暴击率 +10%",    effects = { critRate = 0.10 } },
        [4] = { label = "暴击伤害 +50%",  effects = { critDamage = 0.50 } },
        [6] = { label = "弱点伤害 +60%",  effects = { weakpointMultiplier = 0.60 } },
    },
    ["燃烧"] = {
        [2] = { label = "伤害 +4，射速 +30",  effects = { damage = 4, fireRate = 30 } },
        [4] = { label = "燃烧扩散",            effects = { damage = 3, burnSpread = 1 } },
        [6] = { label = "点燃爆炸",            effects = { burnExplode = 1 } },
    },
    ["冰冻"] = {
        [2] = { label = "伤害 +3，散布 -25%", effects = { damage = 3, spread = -0.008 } },
        [4] = { label = "冰冻持续 +1秒",       effects = { damage = 2, slowDurBonus = 1.0 } },
        [6] = { label = "冻结粉碎",             effects = { freezeShatter = 1 } },
    },
    ["爆炸"] = {
        [2] = { label = "伤害 +5",            effects = { damage = 5 } },
        [4] = { label = "爆炸伤害 +25%",      effects = { damage = 3, explosionDmgBonus = 0.25 } },
        [6] = { label = "连锁爆炸",            effects = { chainExplosion = 1 } },
    },
    ["散射"] = {
        [2] = { label = "射速 +50",           effects = { fireRate = 50 } },
        [4] = { label = "伤害 +25%",          effects = { damage = 3, closeDmgBonus = 0.20 } },
        [6] = { label = "弹幕风暴",            effects = { bulletStorm = 1 } },
    },
    ["防御"] = {
        [2] = { label = "护甲 +30",           effects = { maxArmor = 30 } },
        [4] = { label = "受伤减免 15%",        effects = { dmgReduction = 0.15 } },
        [6] = { label = "不屈意志",            effects = { lastStand = 1 } },
    },
    ["续航"] = {
        [2] = { label = "弹夹 +6，装填 -0.3", effects = { magSize = 6, reloadTime = -0.3 } },
        [4] = { label = "弹药回复",             effects = { ammoRegen = 1 } },
        [6] = { label = "不朽之躯",             effects = { immortal = 1 } },
    },
    ["机动"] = {
        [2] = { label = "移速 +15%",          effects = { walkSpeed = 0.9, sprintSpeed = 1.2 } },
        [4] = { label = "闪避几率 12%",        effects = { dodgeChance = 0.12 } },
        [6] = { label = "疾风之影",             effects = { phantom = 1 } },
    },
    ["资源"] = {
        [2] = { label = "经验 +20%",           effects = { xpMultiplier = 0.20 } },
        [4] = { label = "掉落率 +25%",         effects = { dropRateBonus = 0.25 } },
        [6] = { label = "财富之手",             effects = { fortune = 1 } },
    },
    ["爆发"] = {
        [2] = { label = "伤害 +5，射速 +40",  effects = { damage = 5, fireRate = 40 } },
        [4] = { label = "首发伤害 x1.5",       effects = { firstShotBonus = 0.50 } },
        [6] = { label = "处刑弹头",             effects = { executioner = 1 } },
    },
}

-- 当前激活的联动
local activeSynergies_ = {}     -- { tagName = { tier2=bool, tier4=bool, tier6=bool } }
local synergyEffects_ = {}      -- 合计效果 { stat = value }
local tagCounts_ = {}           -- 当前标签计数

--- 更新标签和联动效果
---@param gridInventory table  GridInventory 实例
---@return table synergyEffects  联动效果总和
---@return table activeSynergies  激活的联动列表
function TagSystem.Update(gridInventory)
    tagCounts_ = ItemEffects.CountTags(gridInventory)
    activeSynergies_ = {}
    synergyEffects_ = {}

    for tag, count in pairs(tagCounts_) do
        local def = SYNERGY_DEFS[tag]
        if def then
            local synergy = {}
            local thresholds = { 2, 4, 6 }
            for _, t in ipairs(thresholds) do
                if count >= t and def[t] then
                    synergy[t] = true
                    -- 累加效果
                    for stat, val in pairs(def[t].effects) do
                        synergyEffects_[stat] = (synergyEffects_[stat] or 0) + val
                    end
                end
            end
            if next(synergy) then
                activeSynergies_[tag] = synergy
            end
        end
    end

    return synergyEffects_, activeSynergies_
end

--- 获取当前标签计数
---@return table { tagName = count }
function TagSystem.GetTagCounts()
    return tagCounts_
end

--- 获取激活的联动列表（用于 HUD 显示）
---@return table[] { { tag, tier, label } }
function TagSystem.GetActiveSynergyList()
    local list = {}
    for tag, tiers in pairs(activeSynergies_) do
        local def = SYNERGY_DEFS[tag]
        if def then
            for _, t in ipairs({ 6, 4, 2 }) do
                if tiers[t] then
                    list[#list + 1] = {
                        tag = tag,
                        tier = t,
                        label = def[t].label,
                        count = tagCounts_[tag] or 0,
                        icon = ItemDatabase.TagIcons[tag] or "?",
                    }
                    break  -- 只显示最高阶
                end
            end
        end
    end
    -- 按 tier 降序
    table.sort(list, function(a, b) return a.tier > b.tier end)
    return list
end

--- 获取联动效果总和
---@return table { stat = value }
function TagSystem.GetSynergyEffects()
    return synergyEffects_
end

--- 获取指定标签的联动定义
---@param tag string
---@return table|nil
function TagSystem.GetSynergyDef(tag)
    return SYNERGY_DEFS[tag]
end

return TagSystem
