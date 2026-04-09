-- ============================================================================
-- Experience.lua - 经验球 + 经验值 + 升级触发
-- 敌人死亡掉落经验球 → 玩家靠近磁吸拾取 → 经验满后触发升级
-- ============================================================================

local Settings = require("config.Settings")
local E = Settings.Experience

local Experience = {}

-- 状态
local level_ = 1
local currentXP_ = 0
local xpToNext_ = E.BaseToLevel

-- 经验球列表
---@type table<number, table>
local orbs_ = {}
local nextOrbId_ = 1

-- 外部引用
---@type Scene
local scene_ = nil
---@type function
local getPlayerPos_ = nil       -- function() -> Vector3
---@type function
local onLevelUp_ = nil          -- function(newLevel) 升级回调

-- 共享经验球材质
local orbMat_ = nil

--- 计算指定等级所需经验
---@param lv number
---@return number
local function CalcXPForLevel(lv)
    return math.floor(E.BaseToLevel * (E.GrowthFactor ^ (lv - 1)))
end

--- 初始化
---@param scene Scene
---@param getPlayerPosFn function
---@param onLevelUpFn function
function Experience.Init(scene, getPlayerPosFn, onLevelUpFn)
    scene_ = scene
    getPlayerPos_ = getPlayerPosFn
    onLevelUp_ = onLevelUpFn
    level_ = 1
    currentXP_ = 0
    xpToNext_ = CalcXPForLevel(1)
    orbs_ = {}
    nextOrbId_ = 1

    -- 创建共享经验球材质（青色发光）
    orbMat_ = Material:new()
    orbMat_:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRNoTexture.xml"))
    orbMat_:SetShaderParameter("MatDiffColor", Variant(Color(0.2, 0.9, 1.0, 1.0)))
    orbMat_:SetShaderParameter("Metallic", Variant(0.9))
    orbMat_:SetShaderParameter("Roughness", Variant(0.2))

    print("[Experience] Initialized, Level 1, need " .. xpToNext_ .. " XP")
end

--- 在指定位置生成经验球
---@param pos Vector3
---@param value number  经验值
function Experience.SpawnOrb(pos, value)
    if scene_ == nil then return end

    local node = scene_:CreateChild("XPOrb")
    -- 随机偏移避免重叠
    local ox = (math.random() - 0.5) * 1.5
    local oz = (math.random() - 0.5) * 1.5
    node.position = Vector3(pos.x + ox, pos.y + 0.4, pos.z + oz)
    node.scale = Vector3(0.2, 0.2, 0.2)

    local model = node:CreateComponent("StaticModel")
    model:SetModel(cache:GetResource("Model", "Models/Sphere.mdl"))
    model:SetMaterial(orbMat_)

    local id = nextOrbId_
    nextOrbId_ = nextOrbId_ + 1

    orbs_[id] = {
        id = id,
        node = node,
        value = value or E.OrbValueNormal,
        lifetime = E.OrbLifetime,
        baseY = pos.y + 0.4,
        spawnTime = time.elapsedTime,
        magnetized = false,
    }
end

--- 添加经验值（直接，不通过经验球）
---@param amount number
local function AddXP(amount)
    currentXP_ = currentXP_ + amount

    -- 检查升级（可能连续升多级）
    while currentXP_ >= xpToNext_ do
        currentXP_ = currentXP_ - xpToNext_
        level_ = level_ + 1
        xpToNext_ = CalcXPForLevel(level_)
        print("[Experience] Level Up! Now level " .. level_ .. ", next requires " .. xpToNext_ .. " XP")
        if onLevelUp_ then
            onLevelUp_(level_)
        end
    end
end

--- 每帧更新
---@param dt number
function Experience.Update(dt)
    if getPlayerPos_ == nil then return end
    local playerPos = getPlayerPos_()

    local toRemove = {}

    for id, orb in pairs(orbs_) do
        if orb.node == nil then
            toRemove[#toRemove + 1] = id
        else
            local orbPos = orb.node.worldPosition
            local toPlayer = playerPos - orbPos
            local dist = toPlayer:Length()

            -- 磁吸范围
            if dist < E.OrbMagnetRadius then
                orb.magnetized = true
            end

            if orb.magnetized then
                -- 飞向玩家
                local dir = toPlayer:Normalized()
                local speed = E.OrbMagnetSpeed
                local newPos = Vector3(
                    orbPos.x + dir.x * speed * dt,
                    orbPos.y + dir.y * speed * dt,
                    orbPos.z + dir.z * speed * dt
                )
                orb.node.position = newPos
            else
                -- 浮动动画
                local elapsed = time.elapsedTime - orb.spawnTime
                orb.node.position = Vector3(
                    orbPos.x,
                    orb.baseY + math.sin(elapsed * 4.0) * 0.1,
                    orbPos.z
                )
                -- 旋转
                orb.node:Rotate(Quaternion(120 * dt, Vector3.UP))
            end

            -- 拾取判定
            if dist < E.OrbPickupRadius then
                AddXP(orb.value)
                orb.node:Remove()
                toRemove[#toRemove + 1] = id
            else
                -- 生命周期（非磁吸状态才计时）
                if not orb.magnetized then
                    orb.lifetime = orb.lifetime - dt
                    if orb.lifetime <= 0 then
                        orb.node:Remove()
                        toRemove[#toRemove + 1] = id
                    end
                end
            end
        end
    end

    for _, id in ipairs(toRemove) do
        orbs_[id] = nil
    end
end

--- 获取当前等级
---@return number
function Experience.GetLevel()
    return level_
end

--- 获取经验百分比 (0~1)
---@return number
function Experience.GetPercent()
    if xpToNext_ <= 0 then return 1.0 end
    return currentXP_ / xpToNext_
end

--- 获取经验信息
---@return number level, number current, number needed
function Experience.GetInfo()
    return level_, currentXP_, xpToNext_
end

--- 清理
function Experience.Clear()
    for _, orb in pairs(orbs_) do
        if orb.node then
            orb.node:Remove()
        end
    end
    orbs_ = {}
end

return Experience
