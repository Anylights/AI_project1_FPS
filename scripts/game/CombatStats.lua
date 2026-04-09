-- ============================================================================
-- CombatStats.lua - 战斗计算（暴击、弱点、伤害结算）
-- ============================================================================

local Settings = require("config.Settings")

local CombatStats = {}

-- 当前战斗属性（可被配件/升级修改）
local stats_ = {
    critRate = 0.05,
    critDamage = 2.0,
    weakpointMultiplier = 1.8,
}

--- 初始化
function CombatStats.Init()
    local C = Settings.Combat
    stats_.critRate = C.CritRate
    stats_.critDamage = C.CritDamage
    stats_.weakpointMultiplier = C.WeakpointMultiplier
    print("[CombatStats] Initialized: crit=" .. (stats_.critRate * 100) .. "%, weakpoint=" .. stats_.weakpointMultiplier .. "x")
end

--- 处理一次命中，计算最终伤害
---@param baseDamage number       基础伤害
---@param hitPosition Vector3     射线命中世界坐标
---@param enemyNode Node          敌人节点
---@param enemyDef table          敌人定义（含 scale）
---@return table {damage:number, isCrit:boolean, isWeakpoint:boolean}
function CombatStats.ProcessHit(baseDamage, hitPosition, enemyNode, enemyDef)
    -- 弱点检测：命中点在敌人模型顶部 25%
    local nodePos = enemyNode.worldPosition
    local headThreshold = nodePos.y + enemyDef.scale.y * (0.5 - Settings.Combat.WeakpointHeadRatio)
    local isWeakpoint = hitPosition.y > headThreshold

    -- 暴击掷骰
    local isCrit = math.random() < stats_.critRate

    -- 计算最终伤害
    local finalDamage = baseDamage
    if isWeakpoint then
        finalDamage = finalDamage * stats_.weakpointMultiplier
    end
    if isCrit then
        finalDamage = finalDamage * stats_.critDamage
    end

    return {
        damage = math.floor(finalDamage),
        isCrit = isCrit,
        isWeakpoint = isWeakpoint,
    }
end

--- 更新战斗属性（由 PlayerStats 调用）
---@param newStats table  {critRate, critDamage, weakpointMultiplier}
function CombatStats.ApplyStats(newStats)
    if newStats.critRate then
        stats_.critRate = math.min(newStats.critRate, Settings.Combat.CritRateMax)
    end
    if newStats.critDamage then
        stats_.critDamage = newStats.critDamage
    end
    if newStats.weakpointMultiplier then
        stats_.weakpointMultiplier = newStats.weakpointMultiplier
    end
end

--- 获取当前属性（只读）
---@return table
function CombatStats.GetStats()
    return {
        critRate = stats_.critRate,
        critDamage = stats_.critDamage,
        weakpointMultiplier = stats_.weakpointMultiplier,
    }
end

--- 获取单个战斗属性值
---@param key string  属性名（critRate/critDamage/weakpointMultiplier）
---@return number|nil
function CombatStats.GetStat(key)
    return stats_[key]
end

return CombatStats
