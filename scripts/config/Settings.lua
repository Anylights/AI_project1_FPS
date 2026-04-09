-- ============================================================================
-- Settings.lua - Project Loadout 全局配置
-- ============================================================================

local Settings = {}

-- ----------------------------------------------------------------------------
-- 玩家配置
-- ----------------------------------------------------------------------------
Settings.Player = {
    StartPos = Vector3(0, 2, 0),
    EyeHeight = 1.6,             -- 眼睛高度（米）
    CapsuleRadius = 0.35,
    CapsuleHeight = 1.8,
    CapsuleOffset = Vector3(0, 0.9, 0),

    -- 移动
    WalkSpeed = 6.0,             -- m/s
    SprintSpeed = 8.5,           -- m/s
    JumpSpeed = 8.0,             -- m/s
    AirControlFactor = 0.6,

    -- 生命 & 护甲
    MaxHealth = 100,
    MaxArmor = 0,                -- 初始护甲为 0（由配件/升级提升）

    -- 视角
    MouseSensitivity = 0.1,
    PitchMin = -80.0,
    PitchMax = 80.0,
}

-- ----------------------------------------------------------------------------
-- 武器配置
-- ----------------------------------------------------------------------------
Settings.Weapon = {
    Damage = 12,
    FireRate = 600,              -- RPM (发/分钟)
    MagSize = 24,
    ReloadTime = 1.8,            -- 秒
    MaxRange = 100.0,            -- 射程（米）
    HeadshotMultiplier = 1.8,
    Spread = 0.035,              -- 基础散布（弧度）
}

-- ----------------------------------------------------------------------------
-- 相机配置
-- ----------------------------------------------------------------------------
Settings.Camera = {
    NearClip = 0.1,
    FarClip = 300.0,
    FOV = 75.0,
}

-- ----------------------------------------------------------------------------
-- 碰撞层定义
-- ----------------------------------------------------------------------------
Settings.Collision = {
    -- 层
    LAYER_STATIC     = 1,
    LAYER_PLAYER     = 2,
    LAYER_ENEMY      = 4,
    LAYER_PICKUP     = 8,
    LAYER_PROJECTILE = 16,

    -- 掩码
    MASK_STATIC      = 0xFF,
    MASK_PLAYER      = 1 + 4 + 8 + 16,   -- static + enemy + pickup + projectile
    MASK_ENEMY       = 1 + 2 + 4,         -- static + player + enemy
    MASK_PICKUP      = 2,                 -- only player
    MASK_PROJECTILE  = 1 + 2,             -- static + player
    MASK_SHOOTABLE   = 1 + 4,             -- static + enemy
}

-- KinematicCharacterController 碰撞层
Settings.Collision.LAYER_KINEMATIC = 1
Settings.Collision.MASK_KINEMATIC  = 1 + 4  -- static + enemy

-- ----------------------------------------------------------------------------
-- 背包配置
-- ----------------------------------------------------------------------------
Settings.Backpack = {
    GridWidth = 6,
    GridHeight = 6,
    SlowMotionScale = 0.15,       -- 打开背包时的时间缩放
}

-- ----------------------------------------------------------------------------
-- 敌人通用配置
-- ----------------------------------------------------------------------------
Settings.Enemy = {
    DetectionRange = 25.0,        -- 发现玩家距离
    DeathRemoveDelay = 2.0,       -- 死亡后移除延迟
    SpawnHeight = 1.0,            -- 刷新高度
}

-- ----------------------------------------------------------------------------
-- 刷怪配置
-- ----------------------------------------------------------------------------
Settings.Spawner = {
    InitialWaveSize = 3,
    WaveGrowth = 2,               -- 每波增加数量
    MaxEnemies = 15,              -- 场上最大敌人数
    WaveInterval = 8.0,           -- 波次间隔（秒）
    SpawnRadius = 20.0,           -- 刷新半径
}

-- ----------------------------------------------------------------------------
-- 战斗计算配置
-- ----------------------------------------------------------------------------
Settings.Combat = {
    CritRate = 0.05,              -- 基础暴击率 5%
    CritDamage = 2.0,             -- 暴击伤害 200%
    WeakpointMultiplier = 1.8,    -- 弱点倍率 1.8x
    CritRateMax = 0.75,           -- 暴击率上限 75%
    WeakpointHeadRatio = 0.25,    -- 头部比例（顶部 25% 判定弱点）
    HitFlashDuration = 0.08,      -- 受击闪白时长（秒）
}

-- ----------------------------------------------------------------------------
-- 经验与升级配置
-- ----------------------------------------------------------------------------
Settings.Experience = {
    BaseToLevel = 20,             -- 1级→2级所需经验
    GrowthFactor = 1.35,          -- 每级所需经验增长倍率
    OrbPickupRadius = 2.0,        -- 经验球拾取半径
    OrbMagnetRadius = 6.0,        -- 经验球磁吸范围
    OrbMagnetSpeed = 12.0,        -- 磁吸飞行速度(m/s)
    OrbLifetime = 20.0,           -- 经验球存在时间
    -- 敌人掉落经验值
    OrbValueNormal = 1,           -- 普通怪
    OrbValueElite = 10,           -- 精英怪
}

-- ----------------------------------------------------------------------------
-- HUD 配置
-- ----------------------------------------------------------------------------
Settings.HUD = {
    CrosshairSize = 12,
    CrosshairGap = 4,
    CrosshairThickness = 2,
    HealthBarWidth = 200,
    HealthBarHeight = 20,
}

-- ----------------------------------------------------------------------------
-- 屏幕震动配置
-- ----------------------------------------------------------------------------
Settings.ScreenShake = {
    FireTrauma = 0.08,            -- 每次开枪增加的 trauma
    HitTrauma = 0.25,             -- 击中敌人增加的 trauma
    KillTrauma = 0.35,            -- 击杀敌人增加的 trauma
    DecayRate = 2.5,              -- trauma 每秒衰减量
    MaxAngle = 3.0,               -- 最大震动角度（度）
    Frequency = 25.0,             -- 震动频率（Hz）
}

-- ----------------------------------------------------------------------------
-- 拾取配置
-- ----------------------------------------------------------------------------
Settings.Pickup = {
    InteractRadius = 3.0,         -- 显示拾取提示的距离
    PickupKey = KEY_F,            -- 拾取按键
    BobSpeed = 2.0,               -- 浮动速度
    BobHeight = 0.3,              -- 浮动高度
    SpinSpeed = 90.0,             -- 旋转速度（度/秒）
    Lifetime = 60.0,              -- 存在时间（秒）
}

-- ----------------------------------------------------------------------------
-- 受伤反馈配置
-- ----------------------------------------------------------------------------
Settings.DamageOverlay = {
    VignetteIntensity = 0.6,     -- 红色渐晕最大不透明度
    VignetteDuration = 0.5,      -- 渐晕持续时间（秒）
    DamageTrauma = 0.30,         -- 受伤额外屏幕震动
    ArrowDuration = 1.2,         -- 方向指示箭头持续时间
    ArrowSize = 24,              -- 箭头三角大小
    ArrowRadius = 60,            -- 箭头距屏幕中心距离
}

-- ----------------------------------------------------------------------------
-- 死亡画面配置
-- ----------------------------------------------------------------------------
Settings.GameOver = {
    FadeInDuration = 1.0,        -- 画面变暗过渡时长
    OverlayAlpha = 200,          -- 暗色遮罩最终透明度
    TitleFontSize = 48,          -- "你失败了!" 字号
    StatsFontSize = 18,          -- 统计信息字号
    ButtonWidth = 200,           -- 按钮宽度
    ButtonHeight = 48,           -- 按钮高度
}

-- ----------------------------------------------------------------------------
-- 子弹轨迹配置
-- ----------------------------------------------------------------------------
Settings.BulletTrail = {
    Duration = 0.12,             -- 玩家轨迹存在时间（秒）
    Width = 0.04,                -- 玩家轨迹宽度（米）
    -- 敌人子弹轨迹（更宽、更持久，让玩家看清来源）
    EnemyDuration = 0.35,        -- 敌人轨迹存在时间（秒）
    EnemyWidth = 0.06,           -- 敌人轨迹宽度（米）
    EnemyRangeThreshold = 5.0,   -- 攻击距离大于此值的敌人才生成轨迹
    -- 默认颜色（白色）
    DefaultColor = { 1.0, 1.0, 1.0 },
    -- 标签对应的轨迹颜色
    TagColors = {
        ["燃烧"] = { 1.0, 0.5, 0.1 },   -- 橙色
        ["冰冻"] = { 0.3, 0.7, 1.0 },   -- 蓝色
        ["爆发"] = { 1.0, 1.0, 0.2 },   -- 黄色
        ["爆炸"] = { 0.8, 0.3, 0.0 },   -- 深橙
    },
    -- 标签优先级（数值越高优先）
    TagPriority = {
        ["爆炸"] = 1,
        ["燃烧"] = 2,
        ["冰冻"] = 3,
        ["爆发"] = 4,
    },
}

-- ----------------------------------------------------------------------------
-- 音效配置
-- ----------------------------------------------------------------------------
Settings.Audio = {
    GunfireSound = "audio/sfx/gunfire.ogg",
    HitImpactSound = "audio/sfx/hit_impact.ogg",
    EnemyDeathSound = "audio/sfx/enemy_death.ogg",
    ReloadSound = "audio/sfx/reload.ogg",
    PickupSound = "audio/sfx/pickup_item.ogg",
    GunfireGain = 0.3,            -- 枪声音量
    HitGain = 0.5,                -- 击中音量
    DeathGain = 0.6,              -- 击杀音量
    ReloadGain = 0.5,             -- 换弹音量
    PickupGain = 0.6,             -- 拾取音量
}

return Settings
