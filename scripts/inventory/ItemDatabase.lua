-- ============================================================================
-- ItemDatabase.lua - 配件数据库（24种配件，含等级成长 + 标签）
-- Step 2.1: 等级系统 Lv1~Lv5
-- Step 2.2: 标签字段
-- Step 2.3: 从8→24件配件
-- ============================================================================

local ItemDatabase = {}

--- 稀有度颜色
ItemDatabase.RarityColors = {
    common    = { 180, 180, 180 },
    uncommon  = { 80, 200, 80 },
    rare      = { 60, 120, 255 },
    epic      = { 180, 60, 255 },
    legendary = { 255, 165, 0 },
}

--- 稀有度中文名
ItemDatabase.RarityNames = {
    common    = "普通",
    uncommon  = "优秀",
    rare      = "稀有",
    epic      = "史诗",
    legendary = "传奇",
}

--- 标签图标
ItemDatabase.TagIcons = {
    ["暴击"]  = "🎯",
    ["燃烧"]  = "🔥",
    ["冰冻"]  = "❄️",
    ["爆炸"]  = "💥",
    ["散射"]  = "🔱",
    ["投掷"]  = "🎳",
    ["爆发"]  = "⚡",
    ["防御"]  = "🛡️",
    ["续航"]  = "💚",
    ["机动"]  = "💨",
    ["资源"]  = "🧲",
}

--- 类别中文名
ItemDatabase.CategoryNames = {
    muzzle  = "枪口",
    mag     = "弹夹",
    scope   = "瞄具",
    ammo    = "弹药核心",
    mobility = "机动",
    defense = "防御",
    utility = "功能",
}

---@class ItemDef
---@field id string
---@field name string
---@field icon string           Emoji 图标
---@field category string       类别 (muzzle/mag/scope/ammo/mobility/defense/utility)
---@field gridW number          网格宽度（格数）
---@field gridH number          网格高度（格数）
---@field rarity string
---@field effects table          Lv1 属性效果 { stat = value }
---@field growth table|nil       每级成长 { stat = valuePerLevel }
---@field tags string[]|nil      标签列表（1~2个）
---@field description string

ItemDatabase.Items = {
    -- ================================================================
    -- 枪口类 (4件)
    -- ================================================================
    long_barrel = {
        id = "long_barrel",
        name = "长枪管",
        icon = "🔫",
        category = "muzzle",
        gridW = 1, gridH = 2,
        rarity = "common",
        effects = { damage = 6 },
        growth = { damage = 3 },
        tags = { "暴击" },
        description = "伤害 +50%",
    },
    recoil_comp = {
        id = "recoil_comp",
        name = "制退器",
        icon = "🔧",
        category = "muzzle",
        gridW = 1, gridH = 2,
        rarity = "common",
        effects = { spread = -0.012, fireRate = 30 },
        growth = { spread = -0.004, fireRate = 10 },
        tags = {},
        description = "散布 -35%，射速 +5%",
    },
    ap_muzzle = {
        id = "ap_muzzle",
        name = "穿甲枪口",
        icon = "🗡️",
        category = "muzzle",
        gridW = 2, gridH = 2,
        rarity = "rare",
        effects = { damage = 8, armorPen = 0.20 },
        growth = { damage = 4, armorPen = 0.05 },
        tags = { "爆发" },
        description = "伤害 +67%，穿甲 20%",
    },
    blast_nozzle = {
        id = "blast_nozzle",
        name = "爆裂喷口",
        icon = "💥",
        category = "muzzle",
        gridW = 2, gridH = 2,
        rarity = "epic",
        effects = { damage = 4, splashRadius = 1.2, splashDamage = 0.3 },
        growth = { damage = 2, splashRadius = 0.2, splashDamage = 0.05 },
        tags = { "爆炸" },
        description = "伤害 +33%，命中附带小爆炸",
    },

    -- ================================================================
    -- 弹夹类 (4件)
    -- ================================================================
    ext_mag = {
        id = "ext_mag",
        name = "扩容弹夹",
        icon = "🔋",
        category = "mag",
        gridW = 1, gridH = 2,
        rarity = "common",
        effects = { magSize = 14 },
        growth = { magSize = 6 },
        tags = {},
        description = "弹夹 +14",
    },
    fast_mag = {
        id = "fast_mag",
        name = "快装弹夹",
        icon = "📎",
        category = "mag",
        gridW = 1, gridH = 2,
        rarity = "uncommon",
        effects = { reloadTime = -0.5, fireRate = 25 },
        growth = { reloadTime = -0.15, fireRate = 10 },
        tags = { "续航" },
        description = "装填 -28%，射速 +4%",
    },
    burst_mod = {
        id = "burst_mod",
        name = "连发组件",
        icon = "⚙️",
        category = "mag",
        gridW = 2, gridH = 2,
        rarity = "rare",
        effects = { fireRate = 60, burstShot = 1 },
        growth = { fireRate = 20, burstDmgMul = 0.10 },
        tags = { "散射" },
        description = "射速 +10%，每次射击追加1发",
    },
    drum_mag = {
        id = "drum_mag",
        name = "鼓式弹仓",
        icon = "🥁",
        category = "mag",
        gridW = 2, gridH = 3,
        rarity = "epic",
        effects = { magSize = 36, damage = 2, walkSpeed = -0.3 },
        growth = { magSize = 10, damage = 1 },
        tags = { "防御" },
        description = "弹夹 +36，伤害 +17%，移速 -5%",
    },

    -- ================================================================
    -- 瞄具类 (3件)
    -- ================================================================
    red_dot = {
        id = "red_dot",
        name = "红点镜",
        icon = "🔴",
        category = "scope",
        gridW = 1, gridH = 2,
        rarity = "common",
        effects = { spread = -0.015, damage = 2 },
        growth = { spread = -0.004, damage = 1 },
        tags = { "暴击" },
        description = "散布 -43%，伤害 +17%",
    },
    weakspot_scope = {
        id = "weakspot_scope",
        name = "弱点瞄准镜",
        icon = "🎯",
        category = "scope",
        gridW = 2, gridH = 2,
        rarity = "rare",
        effects = { weakpointMultiplier = 0.50, critRate = 0.05 },
        growth = { weakpointMultiplier = 0.15, critRate = 0.02 },
        tags = { "暴击" },
        description = "弱点伤害 +50%，暴击率 +5%",
    },
    hunter_scope = {
        id = "hunter_scope",
        name = "猎手倍镜",
        icon = "🔭",
        category = "scope",
        gridW = 2, gridH = 3,
        rarity = "epic",
        effects = { critRate = 0.20, critDamage = 0.30, spread = -0.015 },
        growth = { critRate = 0.06, critDamage = 0.10 },
        tags = { "暴击" },
        description = "暴击率 +20%，暴击伤害 +30%",
    },

    -- ================================================================
    -- 弹药核心类 (6件)
    -- ================================================================
    fire_core = {
        id = "fire_core",
        name = "燃烧芯",
        icon = "🔥",
        category = "ammo",
        gridW = 2, gridH = 2,
        rarity = "rare",
        effects = { damage = 5, fireRate = 40, burnChance = 0.30, burnDPS = 5, burnDuration = 3.0 },
        growth = { damage = 2, fireRate = 15, burnChance = 0.10 },
        tags = { "燃烧" },
        description = "伤害 +42%，射速 +7%，30%附加燃烧",
    },
    frost_core = {
        id = "frost_core",
        name = "凝霜芯",
        icon = "❄️",
        category = "ammo",
        gridW = 2, gridH = 2,
        rarity = "rare",
        effects = { damage = 4, fireRate = 30, slowFactor = 0.15, slowDuration = 2.0 },
        growth = { damage = 2, fireRate = 10, slowFactor = 0.05 },
        tags = { "冰冻" },
        description = "伤害 +33%，射速 +5%，命中减速15%",
    },
    explosive_core = {
        id = "explosive_core",
        name = "高爆芯",
        icon = "💣",
        category = "ammo",
        gridW = 2, gridH = 2,
        rarity = "rare",
        effects = { damage = 6, explosiveEvery = 5, explosiveDamage = 15 },
        growth = { damage = 3, explosiveDamage = 3 },
        tags = { "爆炸" },
        description = "伤害 +50%，每5发触发爆炸",
    },
    scatter_conv = {
        id = "scatter_conv",
        name = "散射转换器",
        icon = "🔱",
        category = "ammo",
        gridW = 2, gridH = 3,
        rarity = "epic",
        effects = { damage = 5, fireRate = 50, scatterCount = 5, damagePerPellet = 0.35 },
        growth = { damage = 2, fireRate = 15, scatterCount = 1 },
        tags = { "散射" },
        description = "伤害 +42%，射速 +8%，子弹5发散射",
    },
    grenade_conv = {
        id = "grenade_conv",
        name = "榴弹转换器",
        icon = "🎳",
        category = "ammo",
        gridW = 2, gridH = 3,
        rarity = "epic",
        effects = { damage = 8, grenadeMode = 1, grenadeRadius = 2.0 },
        growth = { damage = 3, grenadeRadius = 0.25 },
        tags = { "投掷", "爆炸" },
        description = "伤害 +67%，子弹变为抛物线榴弹",
    },
    dual_core = {
        id = "dual_core",
        name = "冰火双芯",
        icon = "🌗",
        category = "ammo",
        gridW = 3, gridH = 3,
        rarity = "legendary",
        effects = { damage = 8, fireRate = 60, burnChance = 0.25, burnDPS = 4, burnDuration = 2.5, slowFactor = 0.12, slowDuration = 2.0 },
        growth = { damage = 4, fireRate = 20, burnChance = 0.05, slowFactor = 0.03 },
        tags = { "燃烧", "冰冻" },
        description = "伤害 +67%，射速 +10%，燃烧+冰冻同存",
    },

    -- ================================================================
    -- 机动类 (2件)
    -- ================================================================
    exoskeleton = {
        id = "exoskeleton",
        name = "轻量外骨骼",
        icon = "🦾",
        category = "mobility",
        gridW = 2, gridH = 2,
        rarity = "uncommon",
        effects = { walkSpeed = 1.5, sprintSpeed = 2.0 },
        growth = { walkSpeed = 0.5, sprintSpeed = 0.6 },
        tags = { "机动" },
        description = "移速 +25%，冲刺 +24%",
    },
    sprint_nozzle = {
        id = "sprint_nozzle",
        name = "冲刺喷嘴",
        icon = "🚀",
        category = "mobility",
        gridW = 2, gridH = 2,
        rarity = "rare",
        effects = { walkSpeed = 0.8, sprintSpeed = 1.5, sprintBoost = 0.30, sprintBoostDur = 1.0 },
        growth = { walkSpeed = 0.3, sprintSpeed = 0.5, sprintBoostDur = 0.3 },
        tags = { "机动" },
        description = "移速 +13%，冲刺 +18%，起步加速30%",
    },

    -- ================================================================
    -- 防御类 (2件)
    -- ================================================================
    ceramic_plate = {
        id = "ceramic_plate",
        name = "陶瓷护板",
        icon = "🛡️",
        category = "defense",
        gridW = 1, gridH = 2,
        rarity = "common",
        effects = { maxArmor = 35 },
        growth = { maxArmor = 15 },
        tags = { "防御" },
        description = "护甲 +35",
    },
    regen_gel = {
        id = "regen_gel",
        name = "再生凝胶",
        icon = "💚",
        category = "defense",
        gridW = 2, gridH = 2,
        rarity = "rare",
        effects = { maxHealth = 15, regenDelay = 8.0, regenPerSec = 3 },
        growth = { maxHealth = 5, regenPerSec = 1.5 },
        tags = { "续航" },
        description = "生命 +15，8秒未受伤回复 3HP/s",
    },

    -- ================================================================
    -- 功能类 (3件)
    -- ================================================================
    magnet_mod = {
        id = "magnet_mod",
        name = "磁吸模块",
        icon = "🧲",
        category = "utility",
        gridW = 1, gridH = 1,
        rarity = "uncommon",
        effects = { pickupRange = 3.0, walkSpeed = 0.3 },
        growth = { pickupRange = 1.0, walkSpeed = 0.1 },
        tags = { "资源" },
        description = "拾取范围 +3m，移速 +5%",
    },
    xp_analyzer = {
        id = "xp_analyzer",
        name = "经验解析器",
        icon = "📊",
        category = "utility",
        gridW = 1, gridH = 2,
        rarity = "uncommon",
        effects = { xpMultiplier = 0.25, damage = 2 },
        growth = { xpMultiplier = 0.08, damage = 1 },
        tags = { "资源" },
        description = "经验 +25%，伤害 +17%",
    },
    eng_board = {
        id = "eng_board",
        name = "工程主板",
        icon = "🖥️",
        category = "utility",
        gridW = 2, gridH = 2,
        rarity = "epic",
        effects = { upgradeBonus = 1, fireRate = 30, critRate = 0.03 },
        growth = { upgradeBonus = 1, fireRate = 10, critRate = 0.02 },
        tags = { "资源" },
        description = "升级范围 +1，射速 +5%，暴击 +3%",
    },
}

--- 获取物品定义
---@param itemId string
---@return ItemDef|nil
function ItemDatabase.Get(itemId)
    return ItemDatabase.Items[itemId]
end

--- 获取所有物品 ID 列表
---@return string[]
function ItemDatabase.GetAllIds()
    local ids = {}
    for k, _ in pairs(ItemDatabase.Items) do
        ids[#ids + 1] = k
    end
    return ids
end

--- 获取随机物品 ID（按稀有度权重）
---@return string
function ItemDatabase.GetRandomId()
    local rarityWeight = {
        common = 40,
        uncommon = 30,
        rare = 20,
        epic = 8,
        legendary = 2,
    }

    -- 构建加权列表
    local weighted = {}
    for id, def in pairs(ItemDatabase.Items) do
        local w = rarityWeight[def.rarity] or 10
        for _ = 1, w do
            weighted[#weighted + 1] = id
        end
    end

    return weighted[math.random(1, #weighted)]
end

--- 获取稀有度颜色
---@param rarity string
---@return table {r,g,b}
function ItemDatabase.GetRarityColor(rarity)
    return ItemDatabase.RarityColors[rarity] or ItemDatabase.RarityColors.common
end

--- 计算指定等级的最终效果
---@param itemId string
---@param level number  (1~5)
---@return table effects
function ItemDatabase.GetEffectsAtLevel(itemId, level)
    local def = ItemDatabase.Items[itemId]
    if def == nil then return {} end

    local result = {}
    -- 基础效果
    for stat, val in pairs(def.effects) do
        result[stat] = val
    end
    -- 叠加成长
    if def.growth and level > 1 then
        for stat, perLevel in pairs(def.growth) do
            result[stat] = (result[stat] or 0) + perLevel * (level - 1)
        end
    end

    return result
end

return ItemDatabase
