-- ============================================================================
-- Health.lua - 生命值管理（玩家 & 敌人通用）
-- ============================================================================

local Settings = require("config.Settings")

---@class HealthData
---@field current number
---@field max number
---@field armor number
---@field maxArmor number
---@field alive boolean

local Health = {}
Health.__index = Health

--- 创建生命值实例
---@param maxHp number
---@param maxArmor number|nil
---@return HealthData
function Health.New(maxHp, maxArmor)
    local self = setmetatable({}, Health)
    self.max = maxHp or Settings.Player.MaxHealth
    self.current = self.max
    self.maxArmor = maxArmor or 0
    self.armor = self.maxArmor
    self.alive = true
    self.onDeath = nil      -- 回调：function()
    self.onDamage = nil     -- 回调：function(amount, newHp)
    return self
end

--- 受伤（护甲先承伤，剩余扣血）
---@param amount number
function Health:TakeDamage(amount)
    if not self.alive then return end
    if amount <= 0 then return end

    local remaining = amount

    -- 护甲先吸收伤害
    if self.armor > 0 then
        local absorbed = math.min(self.armor, remaining)
        self.armor = self.armor - absorbed
        remaining = remaining - absorbed
    end

    -- 剩余伤害扣血
    if remaining > 0 then
        self.current = math.max(0, self.current - remaining)
    end

    if self.onDamage then
        self.onDamage(amount, self.current)
    end

    if self.current <= 0 then
        self.alive = false
        if self.onDeath then
            self.onDeath()
        end
    end
end

--- 治疗
---@param amount number
function Health:Heal(amount)
    if not self.alive then return end
    self.current = math.min(self.max, self.current + amount)
end

--- 增加护甲
---@param amount number
function Health:AddArmor(amount)
    if not self.alive then return end
    self.armor = math.min(self.maxArmor, self.armor + amount)
end

--- 获取生命百分比 (0~1)
---@return number
function Health:GetPercent()
    return self.current / self.max
end

--- 获取护甲百分比 (0~1)，maxArmor 为 0 时返回 0
---@return number
function Health:GetArmorPercent()
    if self.maxArmor <= 0 then return 0 end
    return self.armor / self.maxArmor
end

--- 获取护甲值
---@return number current, number max
function Health:GetArmor()
    return self.armor, self.maxArmor
end

--- 是否存活
---@return boolean
function Health:IsAlive()
    return self.alive
end

--- 设置最大生命值（由 PlayerStats 调用）
---@param newMax number
function Health:SetMaxHealth(newMax)
    local oldMax = self.max
    self.max = newMax
    if oldMax > 0 then
        self.current = math.floor(self.current * newMax / oldMax)
    end
    self.current = math.min(self.current, self.max)
end

--- 设置最大护甲值（由 PlayerStats 调用）
---@param newMax number
function Health:SetMaxArmor(newMax)
    local oldMax = self.maxArmor
    self.maxArmor = math.max(0, newMax)
    -- 按比例调整当前护甲
    if oldMax > 0 then
        self.armor = math.floor(self.armor * self.maxArmor / oldMax)
    else
        self.armor = self.maxArmor  -- 从 0 增加时直接填满
    end
    self.armor = math.min(self.armor, self.maxArmor)
end

--- 重置
function Health:Reset()
    self.current = self.max
    self.armor = self.maxArmor
    self.alive = true
end

return Health
