-- ============================================================================
-- PlayerStats.lua - 属性聚合器
-- 将基础属性 + 背包物品加成 → 最终生效属性
-- 并推送到 Weapon / FPSController / Health
-- ============================================================================

local Settings = require("config.Settings")
local ItemEffects = require("inventory.ItemEffects")

local PlayerStats = {}

-- 基础属性快照（从 Settings 拷贝，不会被修改）
local BASE = {
    -- Weapon
    damage      = Settings.Weapon.Damage,
    fireRate    = Settings.Weapon.FireRate,
    magSize     = Settings.Weapon.MagSize,
    reloadTime  = Settings.Weapon.ReloadTime,
    spread      = Settings.Weapon.Spread,
    -- Player
    walkSpeed   = Settings.Player.WalkSpeed,
    sprintSpeed = Settings.Player.SprintSpeed,
    -- Health
    maxHealth   = Settings.Player.MaxHealth,
    maxArmor    = Settings.Player.MaxArmor,
}

-- 外部模块引用
local Weapon_ = nil
local Health_ = nil
local CombatStats_ = nil

--- 初始化
---@param weapon table        Weapon 模块
---@param health table        Health 实例
---@param combatStats table|nil CombatStats 模块
function PlayerStats.Init(weapon, health, combatStats)
    Weapon_ = weapon
    Health_ = health
    CombatStats_ = combatStats
end

--- 当背包物品变化时调用
---@param effects table  { statName = bonus }
function PlayerStats.OnEffectsChanged(effects)
    local final = ItemEffects.Apply(BASE, effects)

    -- 推送到 Weapon
    if Weapon_ and Weapon_.ApplyStats then
        Weapon_.ApplyStats({
            damage     = final.damage or BASE.damage,
            fireRate   = final.fireRate or BASE.fireRate,
            magSize    = final.magSize or BASE.magSize,
            reloadTime = final.reloadTime or BASE.reloadTime,
            spread     = final.spread or BASE.spread,
        })
    end

    -- 推送到 Health（最大生命值变化）
    if Health_ and Health_.SetMaxHealth then
        local newMax = math.max(1, math.floor(final.maxHealth or BASE.maxHealth))
        Health_:SetMaxHealth(newMax)
    end

    -- 推送到 Health（最大护甲值变化）
    if Health_ and Health_.SetMaxArmor then
        local newMaxArmor = math.max(0, math.floor(final.maxArmor or BASE.maxArmor))
        Health_:SetMaxArmor(newMaxArmor)
    end

    -- 推送到 Settings（供 CharacterComponent 读取移动速度）
    Settings.Player.WalkSpeed = math.max(1.0, final.walkSpeed or BASE.walkSpeed)
    Settings.Player.SprintSpeed = math.max(2.0, final.sprintSpeed or BASE.sprintSpeed)

    -- 推送到 CombatStats（暴击/弱点属性）
    if CombatStats_ and CombatStats_.ApplyStats then
        CombatStats_.ApplyStats({
            critRate = final.critRate,
            critDamage = final.critDamage,
            weakpointMultiplier = final.weakpointMultiplier,
        })
    end

    -- 日志
    local parts = {}
    for k, v in pairs(effects) do
        if v ~= 0 then
            parts[#parts + 1] = k .. "=" .. string.format("%+.1f", v)
        end
    end
    if #parts > 0 then
        print("[PlayerStats] Bonuses: " .. table.concat(parts, ", "))
    end
end

return PlayerStats
