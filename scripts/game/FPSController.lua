-- ============================================================================
-- FPSController.lua - 第一人称角色控制器
-- 基于 CharacterComponent + KinematicCharacterController
-- ============================================================================

local Settings = require("config.Settings")
local ScreenShake = require("effects.ScreenShake")
local P = Settings.Player
local C = Settings.Collision
local CAM = Settings.Camera

local FPSController = {}

---@type Node
local playerNode_ = nil
---@type Node
local cameraNode_ = nil
---@type Camera
local camera_ = nil
---@type CharacterComponent
local character_ = nil
---@type KinematicCharacterController
local kinematic_ = nil

-- 视角控制
local yaw_ = 0.0
local pitch_ = 0.0

-- 冲刺状态
local isSprinting_ = false

--- 创建 FPS 玩家
---@param scene Scene
---@return Node playerNode
function FPSController.Create(scene)
    -- 玩家根节点
    playerNode_ = scene:CreateChild("Player")
    playerNode_.position = P.StartPos

    -- 刚体（KinematicCharacterController 需要）
    local body = playerNode_:CreateComponent("RigidBody")
    body:SetCollisionLayerAndMask(C.LAYER_PLAYER, C.MASK_PLAYER)
    body:SetMass(1.0)
    body:SetLinearFactor(Vector3.ZERO)
    body:SetAngularFactor(Vector3.ZERO)
    body:SetCollisionEventMode(COLLISION_ALWAYS)

    -- 碰撞形状（胶囊体）
    local shape = playerNode_:CreateComponent("CollisionShape")
    shape:SetCapsule(P.CapsuleRadius * 2, P.CapsuleHeight, P.CapsuleOffset)

    -- 运动学角色控制器
    kinematic_ = playerNode_:CreateComponent("KinematicCharacterController")
    kinematic_:SetCollisionLayerAndMask(C.LAYER_KINEMATIC, C.MASK_KINEMATIC)
    kinematic_:SetJumpSpeed(P.JumpSpeed)

    -- CharacterComponent（物理移动）
    character_ = playerNode_:CreateComponent("CharacterComponent")
    character_:SetAirControlFactor(P.AirControlFactor)

    -- 相机节点（挂在玩家节点下，位于眼睛高度）
    cameraNode_ = playerNode_:CreateChild("Camera")
    cameraNode_.position = Vector3(0, P.EyeHeight, 0)

    camera_ = cameraNode_:CreateComponent("Camera")
    camera_.nearClip = CAM.NearClip
    camera_.farClip = CAM.FarClip
    camera_.fov = CAM.FOV

    -- 3D 音频监听器（必须挂在相机节点上）
    cameraNode_:CreateComponent("SoundListener")
    audio:SetListener(cameraNode_:GetComponent("SoundListener"))

    print("[FPSController] Created player at " .. tostring(P.StartPos))
    return playerNode_
end

--- 每帧重置 controls（防止残留标志导致角色卡住）
--- 无论背包是否打开都应调用
function FPSController.ResetControls()
    if character_ == nil then return end
    character_.controls:Reset()
end

--- 每帧更新（在 HandleUpdate 中调用）
---@param dt number
function FPSController.Update(dt)
    if character_ == nil then return end

    -- ----------------------------------------------------------------
    -- 每帧必须先重置所有 controls 标志位
    -- Controls 是位掩码，Set(flag, true) 只做 OR，不会自动归零
    -- 如果不 Reset，上一帧按下的方向键会永久残留
    -- ----------------------------------------------------------------
    character_.controls:Reset()

    -- ----------------------------------------------------------------
    -- 视角控制（鼠标）
    -- ----------------------------------------------------------------
    yaw_ = yaw_ + input.mouseMoveX * P.MouseSensitivity
    pitch_ = pitch_ + input.mouseMoveY * P.MouseSensitivity
    pitch_ = Clamp(pitch_, P.PitchMin, P.PitchMax)

    -- 应用旋转
    playerNode_.rotation = Quaternion(yaw_, Vector3.UP)
    cameraNode_.rotation = Quaternion(pitch_, Vector3.RIGHT)

    -- ----------------------------------------------------------------
    -- 移动控制（WASD + Shift 冲刺 + Space 跳跃）
    -- ----------------------------------------------------------------
    character_.controls.yaw = yaw_

    -- 移动方向
    if input:GetKeyDown(KEY_W) then
        character_.controls:Set(CTRL_FORWARD, true)
    end
    if input:GetKeyDown(KEY_S) then
        character_.controls:Set(CTRL_BACK, true)
    end
    if input:GetKeyDown(KEY_A) then
        character_.controls:Set(CTRL_LEFT, true)
    end
    if input:GetKeyDown(KEY_D) then
        character_.controls:Set(CTRL_RIGHT, true)
    end

    -- 跳跃
    if input:GetKeyPress(KEY_SPACE) then
        character_.controls:Set(CTRL_JUMP, true)
    end

    -- 冲刺
    isSprinting_ = input:GetKeyDown(KEY_SHIFT)
    if isSprinting_ then
        character_.controls:Set(CTRL_RUN, true)
    end
end

--- PostUpdate 后处理（在 HandlePostUpdate 中调用）
---@param dt number
function FPSController.PostUpdate(dt)
    -- 屏幕震动：在基础旋转之上叠加 shake 偏移
    local pitchOff, yawOff = ScreenShake.Update(dt)
    if pitchOff ~= 0 or yawOff ~= 0 then
        local baseYaw = yaw_ + yawOff
        local basePitch = pitch_ + pitchOff
        basePitch = Clamp(basePitch, P.PitchMin, P.PitchMax)
        playerNode_.rotation = Quaternion(baseYaw, Vector3.UP)
        cameraNode_.rotation = Quaternion(basePitch, Vector3.RIGHT)
    end
end

--- 获取相机组件
---@return Camera
function FPSController.GetCamera()
    return camera_
end

--- 获取相机节点
---@return Node
function FPSController.GetCameraNode()
    return cameraNode_
end

--- 获取玩家节点
---@return Node
function FPSController.GetPlayerNode()
    return playerNode_
end

--- 获取 CharacterComponent
---@return CharacterComponent
function FPSController.GetCharacter()
    return character_
end

--- 获取当前 yaw/pitch
---@return number yaw
---@return number pitch
function FPSController.GetAngles()
    return yaw_, pitch_
end

--- 获取当前移动速度
---@return number
function FPSController.GetMoveSpeed()
    if character_ then
        return character_:GetMoveSpeed()
    end
    return 0
end

--- 是否在地面上
---@return boolean
function FPSController.IsOnGround()
    if character_ then
        return character_:IsOnGround()
    end
    return false
end

--- 是否在冲刺
---@return boolean
function FPSController.IsSprinting()
    return isSprinting_
end

--- 获取玩家世界位置
---@return Vector3
function FPSController.GetPosition()
    if playerNode_ then
        return playerNode_.worldPosition
    end
    return Vector3.ZERO
end

--- 获取玩家朝向（水平方向，Y=0）
---@return Vector3
function FPSController.GetDirection()
    if playerNode_ then
        return playerNode_.worldDirection
    end
    return Vector3.FORWARD
end

return FPSController
