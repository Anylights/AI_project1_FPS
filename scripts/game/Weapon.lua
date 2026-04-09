-- ============================================================================
-- Weapon.lua - 射击系统（射线检测）
-- ============================================================================

local Settings = require("config.Settings")
local W = Settings.Weapon
local C = Settings.Collision
local A = Settings.Audio
local ScreenShake = require("effects.ScreenShake")
local HitEffects = require("effects.HitEffects")

local Weapon = {}

-- 状态
local ammo_ = W.MagSize
local reloading_ = false
local reloadTimer_ = 0
local fireCooldown_ = 0
local fireInterval_ = 60.0 / W.FireRate  -- 秒/发

-- 外部引用（由 Init 设置）
---@type Scene
local scene_ = nil
---@type function
local getCameraRay_ = nil   -- 返回 camera:GetScreenRay(0.5, 0.5)
---@type function|nil
local getCameraNode_ = nil  -- 返回相机节点

-- 击中反馈
local lastHitPos_ = nil     -- 上次击中位置（用于 HUD 反馈）
local lastHitTime_ = 0
local HIT_FLASH_DURATION = 0.15

--- 初始化武器系统
---@param scene Scene
---@param getCameraRayFn function  返回 Ray（从屏幕中心发射）
---@param getCameraNodeFn function|nil  返回相机节点（用于枪口闪光）
function Weapon.Init(scene, getCameraRayFn, getCameraNodeFn)
    scene_ = scene
    getCameraRay_ = getCameraRayFn
    getCameraNode_ = getCameraNodeFn
    ammo_ = W.MagSize
    reloading_ = false
    reloadTimer_ = 0
    fireCooldown_ = 0
    HitEffects.Init(scene)
    print("[Weapon] Initialized: " .. W.MagSize .. " rounds, " .. W.FireRate .. " RPM")
end

--- 每帧更新
---@param dt number
---@return table|nil hitResult  射击命中结果 {node, position, normal, distance, damage}
function Weapon.Update(dt)
    local hitResult = nil

    -- 更新冷却
    if fireCooldown_ > 0 then
        fireCooldown_ = fireCooldown_ - dt
    end

    -- 更新换弹
    if reloading_ then
        reloadTimer_ = reloadTimer_ - dt
        if reloadTimer_ <= 0 then
            ammo_ = W.MagSize
            reloading_ = false
            print("[Weapon] Reload complete")
        end
        return nil
    end

    -- 射击（鼠标左键按住 = 自动射击）
    if input:GetMouseButtonDown(MOUSEB_LEFT) then
        hitResult = Weapon.TryFire()
    end

    -- 手动换弹
    if input:GetKeyPress(KEY_R) then
        Weapon.StartReload()
    end

    -- 更新击中闪烁计时
    if lastHitPos_ and (time.elapsedTime - lastHitTime_ > HIT_FLASH_DURATION) then
        lastHitPos_ = nil
    end

    return hitResult
end

--- 尝试开火
---@return table|nil hitResult
function Weapon.TryFire()
    if reloading_ then return nil end
    if fireCooldown_ > 0 then return nil end
    if ammo_ <= 0 then
        Weapon.StartReload()
        return nil
    end

    -- 消耗弹药 + 重置冷却
    ammo_ = ammo_ - 1
    fireCooldown_ = fireInterval_

    -- 枪声 + 开火震动
    HitEffects.PlaySound2D(A.GunfireSound, A.GunfireGain)
    ScreenShake.AddTrauma(Settings.ScreenShake.FireTrauma)

    -- 射线检测
    if getCameraRay_ == nil or scene_ == nil then return nil end

    local ray = getCameraRay_()

    -- 应用散布偏移：在射线方向上施加随机偏差
    if W.Spread > 0 and getCameraNode_ then
        local camNode = getCameraNode_()
        if camNode then
            local sx = (math.random() * 2.0 - 1.0) * W.Spread
            local sy = (math.random() * 2.0 - 1.0) * W.Spread
            local deviated = ray.direction
                + camNode.worldRight * sx
                + camNode.worldUp * sy
            ray = Ray(ray.origin, deviated:Normalized())
        end
    end

    local pw = scene_:GetComponent("PhysicsWorld")
    if pw == nil then return nil end

    local result = pw:RaycastSingle(ray, W.MaxRange, C.MASK_SHOOTABLE)

    if result.body ~= nil then
        local hitNode = result.body:GetNode()
        local damage = W.Damage

        -- 记录击中信息（用于 HUD 击中标记）
        lastHitPos_ = result.position
        lastHitTime_ = time.elapsedTime

        return {
            node = hitNode,
            body = result.body,
            position = result.position,
            normal = result.normal,
            distance = result.distance,
            damage = damage,
        }
    end

    -- 自动换弹
    if ammo_ <= 0 then
        Weapon.StartReload()
    end

    return nil
end

--- 开始换弹
function Weapon.StartReload()
    if reloading_ then return end
    if ammo_ >= W.MagSize then return end
    reloading_ = true
    reloadTimer_ = W.ReloadTime
    HitEffects.PlaySound2D(A.ReloadSound, A.ReloadGain)
    print("[Weapon] Reloading...")
end

--- 获取当前弹药
---@return number current, number max
function Weapon.GetAmmo()
    return ammo_, W.MagSize
end

--- 是否正在换弹
---@return boolean
function Weapon.IsReloading()
    return reloading_
end

--- 获取换弹进度 (0~1)
---@return number
function Weapon.GetReloadProgress()
    if not reloading_ then return 1.0 end
    return 1.0 - (reloadTimer_ / W.ReloadTime)
end

--- 是否刚击中目标（用于 HUD 击中标记）
---@return boolean
function Weapon.HasRecentHit()
    return lastHitPos_ ~= nil
end

--- 运行时刷新属性（由 PlayerStats 调用）
---@param stats table  { damage, fireRate, magSize, reloadTime, spread }
function Weapon.ApplyStats(stats)
    W.Damage = stats.damage
    W.FireRate = stats.fireRate
    W.MagSize = math.floor(stats.magSize)
    W.ReloadTime = math.max(0.3, stats.reloadTime)
    W.Spread = math.max(0, stats.spread)
    -- 重新计算射击间隔
    fireInterval_ = 60.0 / W.FireRate
end

return Weapon
