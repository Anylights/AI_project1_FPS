-- ============================================================================
-- DamageOverlay.lua - 受伤反馈系统
-- 功能: 屏幕边缘红色渐晕 + 伤害方向指示箭头 + 触发屏幕震动
-- ============================================================================

local Settings = require("config.Settings")
local ScreenShake = require("effects.ScreenShake")
local DO = Settings.DamageOverlay

local DamageOverlay = {}

---@type userdata NanoVG context
local vg_ = nil

-- 渐晕状态
local vignetteTimer_ = 0        -- 剩余渐晕时间

-- 方向指示列表
---@type table[] { angle, timer }
local directionArrows_ = {}
local MAX_ARROWS = 5

-- 外部引用
local getPlayerYaw_ = nil       -- function() -> number (玩家水平朝向角度)

-- ============================================================================
-- 绘制
-- ============================================================================

--- 绘制红色渐晕（四边渐变）
---@param sw number 屏幕宽
---@param sh number 屏幕高
---@param intensity number 强度 0~1
local function DrawVignette(sw, sh, intensity)
    if intensity <= 0 then return end

    local alpha = math.floor(255 * DO.VignetteIntensity * intensity)

    -- 顶部渐变
    local topGrad = nvgLinearGradient(vg_, 0, 0, 0, sh * 0.25,
        nvgRGBA(180, 0, 0, alpha), nvgRGBA(180, 0, 0, 0))
    nvgBeginPath(vg_)
    nvgRect(vg_, 0, 0, sw, sh * 0.25)
    nvgFillPaint(vg_, topGrad)
    nvgFill(vg_)

    -- 底部渐变
    local botGrad = nvgLinearGradient(vg_, 0, sh, 0, sh * 0.75,
        nvgRGBA(180, 0, 0, alpha), nvgRGBA(180, 0, 0, 0))
    nvgBeginPath(vg_)
    nvgRect(vg_, 0, sh * 0.75, sw, sh * 0.25)
    nvgFillPaint(vg_, botGrad)
    nvgFill(vg_)

    -- 左侧渐变
    local leftGrad = nvgLinearGradient(vg_, 0, 0, sw * 0.2, 0,
        nvgRGBA(180, 0, 0, alpha), nvgRGBA(180, 0, 0, 0))
    nvgBeginPath(vg_)
    nvgRect(vg_, 0, 0, sw * 0.2, sh)
    nvgFillPaint(vg_, leftGrad)
    nvgFill(vg_)

    -- 右侧渐变
    local rightGrad = nvgLinearGradient(vg_, sw, 0, sw * 0.8, 0,
        nvgRGBA(180, 0, 0, alpha), nvgRGBA(180, 0, 0, 0))
    nvgBeginPath(vg_)
    nvgRect(vg_, sw * 0.8, 0, sw * 0.2, sh)
    nvgFillPaint(vg_, rightGrad)
    nvgFill(vg_)
end

--- 绘制方向指示箭头（血条上方区域）
---@param sw number
---@param sh number
local function DrawDirectionArrows(sw, sh)
    if #directionArrows_ == 0 then return end

    -- 指示器中心点（血条上方）
    local cx = 16 + Settings.HUD.HealthBarWidth * 0.5
    local cy = sh - 110

    for i = #directionArrows_, 1, -1 do
        local arrow = directionArrows_[i]
        local t = arrow.timer / DO.ArrowDuration
        local alpha = math.floor(220 * t)
        if alpha <= 0 then
            table.remove(directionArrows_, i)
        else
            local angle = arrow.angle
            local r = DO.ArrowRadius
            local sz = DO.ArrowSize

            -- 箭头位置
            local ax = cx + math.sin(angle) * r
            local ay = cy - math.cos(angle) * r

            -- 绘制三角形箭头
            nvgSave(vg_)
            nvgTranslate(vg_, ax, ay)
            nvgRotate(vg_, angle)

            nvgBeginPath(vg_)
            nvgMoveTo(vg_, 0, -sz * 0.5)
            nvgLineTo(vg_, -sz * 0.3, sz * 0.3)
            nvgLineTo(vg_, sz * 0.3, sz * 0.3)
            nvgClosePath(vg_)

            nvgFillColor(vg_, nvgRGBA(255, 40, 40, alpha))
            nvgFill(vg_)

            -- 箭头边框
            nvgStrokeColor(vg_, nvgRGBA(255, 120, 80, math.floor(alpha * 0.7)))
            nvgStrokeWidth(vg_, 1.5)
            nvgStroke(vg_)

            nvgRestore(vg_)
        end
    end
end

--- NanoVG 渲染回调
---@param eventType string
---@param eventData VariantMap
function HandleDamageOverlayRender(eventType, eventData)
    if vg_ == nil then return end

    local g = GetGraphics()
    local w = g:GetWidth()
    local h = g:GetHeight()
    local dpr = g:GetDPR()

    nvgBeginFrame(vg_, w / dpr, h / dpr, dpr)

    local sw = w / dpr
    local sh = h / dpr

    -- 渐晕效果
    if vignetteTimer_ > 0 then
        local intensity = math.min(vignetteTimer_ / (DO.VignetteDuration * 0.3), 1.0)
        DrawVignette(sw, sh, intensity)
    end

    -- 方向指示箭头
    DrawDirectionArrows(sw, sh)

    nvgEndFrame(vg_)
end

-- ============================================================================
-- 公开接口
-- ============================================================================

--- 初始化
---@param getPlayerYawFn function  返回玩家水平朝向（度）
function DamageOverlay.Init(getPlayerYawFn)
    vg_ = nvgCreate(1)
    if vg_ == nil then
        print("[DamageOverlay] ERROR: Failed to create NanoVG context")
        return
    end

    getPlayerYaw_ = getPlayerYawFn
    vignetteTimer_ = 0
    directionArrows_ = {}

    SubscribeToEvent(vg_, "NanoVGRender", "HandleDamageOverlayRender")
    print("[DamageOverlay] Initialized")
end

--- 触发受伤反馈
---@param damage number
---@param enemyWorldPos Vector3|nil  攻击来源的世界坐标
---@param playerPos Vector3|nil  玩家当前世界坐标
function DamageOverlay.OnDamage(damage, enemyWorldPos, playerPos)
    -- 触发红色渐晕
    vignetteTimer_ = DO.VignetteDuration

    -- 触发屏幕震动
    ScreenShake.AddTrauma(DO.DamageTrauma)

    -- 计算伤害方向指示
    if enemyWorldPos and playerPos and getPlayerYaw_ then
        local dx = enemyWorldPos.x - playerPos.x
        local dz = enemyWorldPos.z - playerPos.z
        -- 世界空间中敌人相对玩家的角度（弧度）
        local worldAngle = math.atan(dx, dz)
        -- 玩家朝向（转弧度）
        local playerYaw = math.rad(getPlayerYaw_())
        -- 相对角度（敌人在玩家视角中的方向）
        local relAngle = worldAngle - playerYaw

        -- 限制箭头数量
        while #directionArrows_ >= MAX_ARROWS do
            table.remove(directionArrows_, 1)
        end

        directionArrows_[#directionArrows_ + 1] = {
            angle = relAngle,
            timer = DO.ArrowDuration,
        }
    end
end

--- 每帧更新（衰减计时器）
---@param dt number
function DamageOverlay.Update(dt)
    -- 渐晕衰减
    if vignetteTimer_ > 0 then
        vignetteTimer_ = vignetteTimer_ - dt
    end

    -- 箭头衰减
    for i = #directionArrows_, 1, -1 do
        directionArrows_[i].timer = directionArrows_[i].timer - dt
        if directionArrows_[i].timer <= 0 then
            table.remove(directionArrows_, i)
        end
    end
end

--- 清理
function DamageOverlay.Shutdown()
    if vg_ then
        nvgDelete(vg_)
        vg_ = nil
    end
end

return DamageOverlay
