-- ============================================================================
-- EnemyDatabase.lua - 敌人类型定义
-- 8 种敌人：Rusher / Gunner / Bomber / Tank / IceGunner / Shielder / Engineer / Hound
-- ============================================================================

local EnemyDatabase = {}

--- 敌人类型定义
---@class EnemyDef
---@field id string
---@field name string
---@field model string         MDL 文件
---@field scale Vector3
---@field color table          {r,g,b}
---@field metallic number
---@field roughness number
---@field maxHealth number
---@field moveSpeed number     m/s
---@field damage number        伤害/次
---@field attackRange number   攻击范围(米)
---@field attackCooldown number 攻击冷却(秒)
---@field dropChance number    掉落概率(0~1)
---@field aiType string|nil    特殊AI类型标签 (nil=默认)
---@field frontArmor number|nil 正面减伤比例 (护盾兵)
---@field healRange number|nil  治疗范围 (工程师)
---@field healPerSec number|nil 每秒治疗量 (工程师)
---@field slowFactor number|nil 减速倍率 (冰枪兵)
---@field slowDuration number|nil 减速持续秒数 (冰枪兵)
---@field leapCooldown number|nil 跳跃冷却 (猎犬)
---@field leapRange table|nil   {min, max} 跳跃触发距离范围 (猎犬)

EnemyDatabase.Types = {
    -- ================================================
    -- Rusher（靶兵）：近战冲锋型（Box 模型，红色）
    -- ================================================
    rusher = {
        id = "rusher",
        name = "突击兵",
        model = "Models/Box.mdl",
        scale = Vector3(0.8, 1.6, 0.8),
        color = { 0.8, 0.2, 0.15 },
        metallic = 0.1,
        roughness = 0.7,
        maxHealth = 40,
        moveSpeed = 5.5,
        damage = 8,
        attackRange = 1.8,
        attackCooldown = 0.8,
        dropChance = 0.3,
    },

    -- ================================================
    -- Gunner（枪兵）：远程射击型（Cylinder 模型，蓝色）
    -- ================================================
    gunner = {
        id = "gunner",
        name = "枪兵",
        model = "Models/Cylinder.mdl",
        scale = Vector3(0.7, 1.8, 0.7),
        color = { 0.15, 0.3, 0.8 },
        metallic = 0.3,
        roughness = 0.5,
        maxHealth = 50,
        moveSpeed = 3.0,
        damage = 6,
        attackRange = 18.0,
        attackCooldown = 1.2,
        dropChance = 0.4,
    },

    -- ================================================
    -- Bomber（自爆球）：自爆型（Sphere 模型，绿色）
    -- ================================================
    bomber = {
        id = "bomber",
        name = "爆破兵",
        model = "Models/Sphere.mdl",
        scale = Vector3(1.0, 1.0, 1.0),
        color = { 0.2, 0.75, 0.15 },
        metallic = 0.0,
        roughness = 0.9,
        maxHealth = 35,
        moveSpeed = 7.0,
        damage = 20,
        attackRange = 2.5,
        attackCooldown = 0.0,   -- 自爆无冷却
        dropChance = 0.5,
    },

    -- ================================================
    -- Tank（胖工兵）：坦克型（Box 模型，大号黄棕色）
    -- 缓慢逼近，高血量
    -- ================================================
    tank = {
        id = "tank",
        name = "重装兵",
        model = "Models/Box.mdl",
        scale = Vector3(1.2, 1.8, 1.2),
        color = { 0.65, 0.5, 0.2 },
        metallic = 0.4,
        roughness = 0.6,
        maxHealth = 120,
        moveSpeed = 2.5,
        damage = 12,
        attackRange = 2.0,
        attackCooldown = 1.0,
        dropChance = 0.45,
    },

    -- ================================================
    -- IceGunner（冰枪兵）：远程 + 减速弹（Cone 模型，冰蓝色）
    -- ================================================
    ice_gunner = {
        id = "ice_gunner",
        name = "冰枪兵",
        model = "Models/Cone.mdl",
        scale = Vector3(0.8, 1.6, 0.8),
        color = { 0.3, 0.75, 0.95 },
        metallic = 0.5,
        roughness = 0.3,
        maxHealth = 60,
        moveSpeed = 3.0,
        damage = 5,
        attackRange = 16.0,
        attackCooldown = 1.5,
        dropChance = 0.4,
        aiType = "ice_gunner",
        slowFactor = 0.4,       -- 命中后玩家速度降为 40%
        slowDuration = 2.0,     -- 减速持续2秒
    },

    -- ================================================
    -- Shielder（护盾兵）：正面减伤（Pyramid 模型，银灰色）
    -- 正面受到的伤害降低 70%，侧面/背面正常
    -- ================================================
    shielder = {
        id = "shielder",
        name = "盾兵",
        model = "Models/Pyramid.mdl",
        scale = Vector3(1.0, 1.8, 1.0),
        color = { 0.7, 0.72, 0.75 },
        metallic = 0.7,
        roughness = 0.3,
        maxHealth = 90,
        moveSpeed = 3.5,
        damage = 7,
        attackRange = 2.0,
        attackCooldown = 1.2,
        dropChance = 0.4,
        aiType = "shielder",
        frontArmor = 0.7,      -- 正面减伤 70%
    },

    -- ================================================
    -- Engineer（工程师）：支援型（Torus 模型，紫色）
    -- 给范围内的友方敌人回血
    -- ================================================
    engineer = {
        id = "engineer",
        name = "工程师",
        model = "Models/Torus.mdl",
        scale = Vector3(1.0, 1.0, 1.0),
        color = { 0.6, 0.2, 0.75 },
        metallic = 0.3,
        roughness = 0.5,
        maxHealth = 70,
        moveSpeed = 3.0,
        damage = 5,
        attackRange = 15.0,    -- 远程，优先保持距离
        attackCooldown = 2.0,
        dropChance = 0.5,
        aiType = "engineer",
        healRange = 8.0,       -- 治疗范围 8m
        healPerSec = 10,       -- 每秒回血 10
    },

    -- ================================================
    -- Hound（跳跃猎犬）：机动型（Sphere 模型，橙色）
    -- 快速扑击，间歇跳跃冲锋
    -- ================================================
    hound = {
        id = "hound",
        name = "猎犬",
        model = "Models/Sphere.mdl",
        scale = Vector3(0.7, 0.7, 0.7),
        color = { 0.9, 0.5, 0.1 },
        metallic = 0.2,
        roughness = 0.6,
        maxHealth = 45,
        moveSpeed = 6.5,
        damage = 10,
        attackRange = 1.5,
        attackCooldown = 0.6,
        dropChance = 0.35,
        aiType = "hound",
        leapCooldown = 3.0,         -- 跳跃冷却 3 秒
        leapRange = { 5.0, 12.0 },  -- 距离 5~12m 时触发跳跃
    },
}

--- 获取敌人定义
---@param typeId string
---@return EnemyDef|nil
function EnemyDatabase.Get(typeId)
    return EnemyDatabase.Types[typeId]
end

--- 获取随机敌人类型 ID
---@return string
function EnemyDatabase.GetRandomType()
    local keys = {}
    for k, _ in pairs(EnemyDatabase.Types) do
        keys[#keys + 1] = k
    end
    return keys[math.random(1, #keys)]
end

return EnemyDatabase
