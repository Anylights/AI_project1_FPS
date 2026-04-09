-- ============================================================================
-- ScreenShake.lua - 基于 Trauma 的屏幕震动系统
-- trauma (0~1) 衰减，实际震动幅度 = trauma^2
-- ============================================================================

local Settings = require("config.Settings")
local SS = Settings.ScreenShake

local ScreenShake = {}

local trauma_ = 0.0
local elapsed_ = 0.0

--- 增加 trauma（叠加，上限 1.0）
---@param amount number
function ScreenShake.AddTrauma(amount)
    trauma_ = math.min(1.0, trauma_ + amount)
end

--- 每帧更新，返回震动偏移角度
---@param dt number
---@return number pitchOffset, number yawOffset
function ScreenShake.Update(dt)
    if trauma_ <= 0 then
        return 0, 0
    end

    elapsed_ = elapsed_ + dt

    -- trauma 衰减
    trauma_ = math.max(0, trauma_ - SS.DecayRate * dt)

    -- 震动强度 = trauma^2（非线性，大 trauma 才有明显震动）
    local shake = trauma_ * trauma_
    local angle = SS.MaxAngle * shake

    -- 使用正弦波产生平滑震动（不同频率避免重复感）
    local t = elapsed_ * SS.Frequency
    local pitchOffset = angle * math.sin(t * 1.0)
    local yawOffset = angle * math.sin(t * 1.3 + 0.7)

    return pitchOffset, yawOffset
end

--- 获取当前 trauma 值
---@return number
function ScreenShake.GetTrauma()
    return trauma_
end

--- 重置
function ScreenShake.Reset()
    trauma_ = 0.0
    elapsed_ = 0.0
end

return ScreenShake
