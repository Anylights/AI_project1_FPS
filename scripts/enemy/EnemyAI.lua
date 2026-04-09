-- ============================================================================
-- EnemyAI.lua - 敌人 AI（简易状态机）
-- 状态: IDLE → CHASE → ATTACK → DEAD
-- 支持8种敌人的特殊 AI 行为
-- ============================================================================

local Settings = require("config.Settings")
local EnemyDatabase = require("enemy.EnemyDatabase")
local Health = require("game.Health")
local C = Settings.Collision

local EnemyAI = {}

-- 状态常量
local STATE_IDLE   = 0
local STATE_CHASE  = 1
local STATE_ATTACK = 2
local STATE_DEAD   = 3

-- 活跃敌人列表
---@type table<number, table>
local enemies_ = {}
local nextId_ = 1

-- 共享材质
local flashMat_ = nil           -- 受击闪白材质

-- 玩家减速 debuff 状态
local playerSlow_ = {
    active = false,
    factor = 1.0,
    timer = 0,
    origWalk = 0,
    origSprint = 0,
}

-- 外部引用
---@type Scene
local scene_ = nil
---@type function
local getPlayerPos_ = nil       -- function() -> Vector3
---@type function
local onEnemyDeath_ = nil       -- function(enemyId, position, enemyDef)
---@type function
local onPlayerDamage_ = nil     -- function(damage, enemyWorldPos, enemyDef)

--- 初始化
---@param scene Scene
---@param getPlayerPosFn function
---@param onDeathFn function
---@param onPlayerDmgFn function
function EnemyAI.Init(scene, getPlayerPosFn, onDeathFn, onPlayerDmgFn)
    scene_ = scene
    getPlayerPos_ = getPlayerPosFn
    onEnemyDeath_ = onDeathFn
    onPlayerDamage_ = onPlayerDmgFn
    enemies_ = {}
    nextId_ = 1

    -- 创建共享的受击闪白材质（超亮白色）
    flashMat_ = Material:new()
    flashMat_:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRNoTexture.xml"))
    flashMat_:SetShaderParameter("MatDiffColor", Variant(Color(3.0, 3.0, 3.0, 1.0)))
    flashMat_:SetShaderParameter("Metallic", Variant(0.0))
    flashMat_:SetShaderParameter("Roughness", Variant(1.0))
end

--- PBR 纯色材质
local function CreateEnemyMaterial(def)
    local mat = Material:new()
    mat:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRNoTexture.xml"))
    mat:SetShaderParameter("MatDiffColor", Variant(Color(def.color[1], def.color[2], def.color[3], 1.0)))
    mat:SetShaderParameter("Metallic", Variant(def.metallic))
    mat:SetShaderParameter("Roughness", Variant(def.roughness))
    return mat
end

--- 生成单个敌人
---@param typeId string
---@param spawnPos Vector3
---@return number enemyId
function EnemyAI.Spawn(typeId, spawnPos)
    local def = EnemyDatabase.Get(typeId)
    if def == nil then
        print("[EnemyAI] Unknown type: " .. typeId)
        return -1
    end

    -- 创建节点
    local node = scene_:CreateChild("Enemy_" .. def.name)
    node.position = Vector3(spawnPos.x, spawnPos.y + def.scale.y * 0.5, spawnPos.z)
    node.scale = def.scale

    -- 模型
    local model = node:CreateComponent("StaticModel")
    model:SetModel(cache:GetResource("Model", def.model))
    local originalMat = CreateEnemyMaterial(def)
    model:SetMaterial(originalMat)
    model.castShadows = true

    -- 刚体（动态，受物理约束）
    local body = node:CreateComponent("RigidBody")
    body:SetCollisionLayerAndMask(C.LAYER_ENEMY, C.MASK_ENEMY)
    body:SetMass(2.0)
    body:SetLinearFactor(Vector3(1, 1, 1))
    body:SetAngularFactor(Vector3.ZERO)  -- 禁止旋转
    body.friction = 2.0
    body.useGravity = true

    -- 碰撞形状
    local shape = node:CreateComponent("CollisionShape")
    shape:SetBox(Vector3.ONE)

    -- 标记为敌人（用于射击命中判断）
    node:SetVar(StringHash("EnemyTag"), Variant(def.id))

    -- 浮动名字标签
    local labelNode = node:CreateChild("Label")
    labelNode.position = Vector3(0, 0.8, 0)  -- 模型上方（相对于缩放后的局部坐标）
    local text3d = labelNode:CreateComponent("Text3D")
    text3d:SetFont("Fonts/MiSans-Regular.ttf", 28)
    text3d:SetText(def.name)
    text3d:SetColor(Color(def.color[1], def.color[2], def.color[3]))
    text3d:SetAlignment(HA_CENTER, VA_BOTTOM)
    text3d:SetFaceCameraMode(FC_ROTATE_XYZ)
    text3d:SetFixedScreenSize(true)
    text3d:SetTextEffect(TE_SHADOW)
    text3d:SetEffectColor(Color(0, 0, 0, 0.7))

    -- 生命值
    local hp = Health.New(def.maxHealth)

    -- 注册
    local id = nextId_
    nextId_ = nextId_ + 1

    local enemy = {
        id = id,
        typeId = typeId,
        def = def,
        node = node,
        body = body,
        health = hp,
        state = STATE_CHASE,
        attackTimer = 0,
        deathTimer = 0,
        originalMat = originalMat,
        hitFlashTimer = 0,
        -- 特殊 AI 额外字段
        leapTimer = def.leapCooldown or 0,  -- 猎犬跳跃冷却
        healTimer = 0,                       -- 工程师治疗计时
    }

    -- 将 id 存到节点上方便查找
    node:SetVar(StringHash("EnemyId"), Variant(id))

    enemies_[id] = enemy
    return id
end

--- 更新受击闪白效果
---@param e table
---@param dt number
local function UpdateHitFlash(e, dt)
    if e.hitFlashTimer > 0 then
        e.hitFlashTimer = e.hitFlashTimer - dt
        if e.hitFlashTimer <= 0 then
            -- 恢复原始材质（仅存活敌人）
            if e.state ~= STATE_DEAD and e.originalMat and e.node then
                local model = e.node:GetComponent("StaticModel")
                if model then
                    model:SetMaterial(e.originalMat)
                end
            end
        end
    end
end

--- 每帧更新所有敌人
---@param dt number
function EnemyAI.Update(dt)
    if getPlayerPos_ == nil then return end
    local playerPos = getPlayerPos_()

    -- 更新玩家减速 debuff
    if playerSlow_.active then
        playerSlow_.timer = playerSlow_.timer - dt
        if playerSlow_.timer <= 0 then
            playerSlow_.active = false
            Settings.Player.WalkSpeed = playerSlow_.origWalk
            Settings.Player.SprintSpeed = playerSlow_.origSprint
        end
    end

    local toRemove = {}

    for id, e in pairs(enemies_) do
        -- 受击闪白（所有状态都更新）
        UpdateHitFlash(e, dt)

        if e.state == STATE_DEAD then
            -- 死亡倒计时
            e.deathTimer = e.deathTimer - dt
            if e.deathTimer <= 0 then
                toRemove[#toRemove + 1] = id
            end
        else
            UpdateEnemy(e, dt, playerPos)
        end
    end

    -- 移除已过期的死亡敌人
    for _, id in ipairs(toRemove) do
        local e = enemies_[id]
        if e and e.node then
            e.node:Remove()
        end
        enemies_[id] = nil
    end
end

--- 默认的追踪/攻击逻辑（rusher/gunner/tank 等通用）
---@param e table
---@param dt number
---@param playerPos Vector3
---@param dist number
---@param dir Vector3
local function DefaultChaseAttack(e, dt, playerPos, dist, dir)
    -- 攻击判断
    if dist <= e.def.attackRange then
        e.state = STATE_ATTACK
        e.attackTimer = e.attackTimer - dt

        if e.attackTimer <= 0 then
            if e.def.id == "bomber" then
                -- 自爆
                if onPlayerDamage_ then
                    onPlayerDamage_(e.def.damage, e.node.worldPosition, e.def)
                end
                KillEnemy(e)
            else
                -- 普通攻击
                if onPlayerDamage_ then
                    onPlayerDamage_(e.def.damage, e.node.worldPosition, e.def)
                end
                e.attackTimer = e.def.attackCooldown
            end
        end
    else
        -- 追踪
        e.state = STATE_CHASE
        local moveDir = Vector3(dir.x, 0, dir.z):Normalized()
        local speed = e.def.moveSpeed
        local vel = e.body:GetLinearVelocity()
        e.body:SetLinearVelocity(Vector3(moveDir.x * speed, vel.y, moveDir.z * speed))

        -- 面朝玩家
        local angle = math.deg(math.atan(moveDir.x, moveDir.z))
        e.node.rotation = Quaternion(angle, Vector3.UP)
    end
end

--- 冰枪兵 AI：远程 + 命中时施加减速
---@param e table
---@param dt number
---@param playerPos Vector3
---@param dist number
---@param dir Vector3
local function UpdateIceGunner(e, dt, playerPos, dist, dir)
    if dist <= e.def.attackRange then
        e.state = STATE_ATTACK
        e.attackTimer = e.attackTimer - dt

        if e.attackTimer <= 0 then
            if onPlayerDamage_ then
                onPlayerDamage_(e.def.damage, e.node.worldPosition, e.def)
            end
            -- 施加减速效果
            ApplyPlayerSlow(e.def.slowFactor or 0.4, e.def.slowDuration or 2.0)
            e.attackTimer = e.def.attackCooldown
        end

        -- 保持距离 (8~16m)：太近则后退
        if dist < 8.0 then
            local moveDir = Vector3(-dir.x, 0, -dir.z):Normalized()
            local vel = e.body:GetLinearVelocity()
            e.body:SetLinearVelocity(Vector3(moveDir.x * e.def.moveSpeed, vel.y, moveDir.z * e.def.moveSpeed))
        else
            e.body:SetLinearVelocity(Vector3(0, e.body:GetLinearVelocity().y, 0))
        end
    else
        -- 追踪靠近
        e.state = STATE_CHASE
        local moveDir = Vector3(dir.x, 0, dir.z):Normalized()
        local vel = e.body:GetLinearVelocity()
        e.body:SetLinearVelocity(Vector3(moveDir.x * e.def.moveSpeed, vel.y, moveDir.z * e.def.moveSpeed))
    end
    -- 始终面朝玩家
    local angle = math.deg(math.atan(dir.x, dir.z))
    e.node.rotation = Quaternion(angle, Vector3.UP)
end

--- 工程师 AI：跟随友军，范围治疗
---@param e table
---@param dt number
---@param playerPos Vector3
---@param dist number
---@param dir Vector3
local function UpdateEngineer(e, dt, playerPos, dist, dir)
    -- 治疗周围友军
    e.healTimer = e.healTimer + dt
    if e.healTimer >= 1.0 then
        local pos = e.node.worldPosition
        local healAmount = math.floor(e.def.healPerSec * e.healTimer)
        e.healTimer = 0

        for _, other in pairs(enemies_) do
            if other.id ~= e.id and other.state ~= STATE_DEAD then
                local otherPos = other.node.worldPosition
                local d = (otherPos - pos):Length()
                if d <= (e.def.healRange or 8.0) then
                    other.health:Heal(healAmount)
                end
            end
        end
    end

    -- 保持在玩家 10~15m 距离（远程站位）
    if dist < 10.0 then
        -- 后退
        local moveDir = Vector3(-dir.x, 0, -dir.z):Normalized()
        local vel = e.body:GetLinearVelocity()
        e.body:SetLinearVelocity(Vector3(moveDir.x * e.def.moveSpeed, vel.y, moveDir.z * e.def.moveSpeed))
        e.state = STATE_CHASE
    elseif dist > 18.0 then
        -- 太远则靠近
        local moveDir = Vector3(dir.x, 0, dir.z):Normalized()
        local vel = e.body:GetLinearVelocity()
        e.body:SetLinearVelocity(Vector3(moveDir.x * e.def.moveSpeed, vel.y, moveDir.z * e.def.moveSpeed))
        e.state = STATE_CHASE
    else
        -- 站定不动
        e.body:SetLinearVelocity(Vector3(0, e.body:GetLinearVelocity().y, 0))
        e.state = STATE_ATTACK

        -- 偶尔远程攻击玩家
        e.attackTimer = e.attackTimer - dt
        if e.attackTimer <= 0 then
            if onPlayerDamage_ then
                onPlayerDamage_(e.def.damage, e.node.worldPosition, e.def)
            end
            e.attackTimer = e.def.attackCooldown
        end
    end
    -- 面朝玩家
    local angle = math.deg(math.atan(dir.x, dir.z))
    e.node.rotation = Quaternion(angle, Vector3.UP)
end

--- 猎犬 AI：快速追击 + 跳跃冲锋
---@param e table
---@param dt number
---@param playerPos Vector3
---@param dist number
---@param dir Vector3
local function UpdateHound(e, dt, playerPos, dist, dir)
    e.leapTimer = e.leapTimer - dt

    local leapRange = e.def.leapRange or { 5.0, 12.0 }

    -- 跳跃冲锋判定：距离在 5~12m 且冷却结束
    if e.leapTimer <= 0 and dist >= leapRange[1] and dist <= leapRange[2] then
        -- 执行跳跃：给一个水平 + 垂直速度
        local moveDir = Vector3(dir.x, 0, dir.z):Normalized()
        local leapSpeed = 12.0
        local leapUpSpeed = 5.0
        e.body:SetLinearVelocity(Vector3(moveDir.x * leapSpeed, leapUpSpeed, moveDir.z * leapSpeed))
        e.leapTimer = e.def.leapCooldown or 3.0
        e.state = STATE_CHASE
    else
        -- 正常追击/攻击
        DefaultChaseAttack(e, dt, playerPos, dist, dir)
    end

    -- 面朝玩家
    local angle = math.deg(math.atan(dir.x, dir.z))
    e.node.rotation = Quaternion(angle, Vector3.UP)
end

--- 更新单个敌人 AI（分发到具体行为）
---@param e table
---@param dt number
---@param playerPos Vector3
local function UpdateEnemySingle(e, dt, playerPos)
    if e.node == nil then return end

    local pos = e.node.worldPosition
    local toPlayer = playerPos - pos
    local dist = toPlayer:Length()
    local dir = toPlayer:Normalized()

    -- 检测范围
    if dist > Settings.Enemy.DetectionRange then
        e.state = STATE_IDLE
        return
    end

    -- 按 aiType 分发
    local aiType = e.def.aiType
    if aiType == "ice_gunner" then
        UpdateIceGunner(e, dt, playerPos, dist, dir)
    elseif aiType == "engineer" then
        UpdateEngineer(e, dt, playerPos, dist, dir)
    elseif aiType == "hound" then
        UpdateHound(e, dt, playerPos, dist, dir)
    else
        -- rusher / gunner / bomber / tank / shielder 使用默认逻辑
        DefaultChaseAttack(e, dt, playerPos, dist, dir)
    end
end

-- 将局部函数赋值到上层作用域
UpdateEnemy = UpdateEnemySingle

--- 对玩家施加减速效果（冰枪兵）
---@param factor number   速度倍率 (0~1)
---@param duration number 持续秒数
function ApplyPlayerSlow(factor, duration)
    if not playerSlow_.active then
        playerSlow_.origWalk = Settings.Player.WalkSpeed
        playerSlow_.origSprint = Settings.Player.SprintSpeed
    end
    playerSlow_.active = true
    playerSlow_.factor = factor
    playerSlow_.timer = duration
    Settings.Player.WalkSpeed = playerSlow_.origWalk * factor
    Settings.Player.SprintSpeed = playerSlow_.origSprint * factor
end

--- 击杀敌人
---@param e table
local function KillEnemyImpl(e)
    e.state = STATE_DEAD
    e.deathTimer = Settings.Enemy.DeathRemoveDelay
    e.health.alive = false

    -- 变灰 + 缩小表示死亡
    local model = e.node:GetComponent("StaticModel")
    if model then
        local deadMat = Material:new()
        deadMat:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRNoTexture.xml"))
        deadMat:SetShaderParameter("MatDiffColor", Variant(Color(0.3, 0.3, 0.3, 1.0)))
        deadMat:SetShaderParameter("Metallic", Variant(0.0))
        deadMat:SetShaderParameter("Roughness", Variant(1.0))
        model:SetMaterial(deadMat)
    end

    -- 停止移动
    if e.body then
        e.body:SetLinearVelocity(Vector3.ZERO)
        e.body:SetMass(0)  -- 变成静态
    end

    -- 回调
    if onEnemyDeath_ then
        onEnemyDeath_(e.id, e.node.worldPosition, e.def)
    end
end

KillEnemy = KillEnemyImpl

--- 对指定敌人造成伤害（由 Weapon 射击命中调用）
---@param enemyId number
---@param damage number
---@return boolean killed 是否击杀
function EnemyAI.DamageEnemy(enemyId, damage)
    local e = enemies_[enemyId]
    if e == nil or e.state == STATE_DEAD then return false end

    -- 护盾兵正面减伤判定
    if e.def.aiType == "shielder" and e.def.frontArmor and getPlayerPos_ then
        local playerPos = getPlayerPos_()
        local enemyPos = e.node.worldPosition
        local toPlayer = (playerPos - enemyPos):Normalized()
        local enemyForward = e.node.rotation * Vector3.FORWARD
        local dot = enemyForward:DotProduct(toPlayer)
        -- dot > 0 表示玩家在敌人正前方（玩家从正面射击）
        if dot > 0.3 then
            damage = math.floor(damage * (1.0 - e.def.frontArmor))
        end
    end

    e.health:TakeDamage(damage)

    -- 受击闪白效果
    e.hitFlashTimer = Settings.Combat.HitFlashDuration
    if e.node and flashMat_ then
        local model = e.node:GetComponent("StaticModel")
        if model then
            model:SetMaterial(flashMat_)
        end
    end

    if not e.health:IsAlive() then
        KillEnemy(e)
        return true
    end

    return false
end

--- 获取敌人数据（用于 CombatStats 弱点检测）
---@param enemyId number
---@return table|nil  enemy struct {node, def, ...}
function EnemyAI.GetEnemy(enemyId)
    local e = enemies_[enemyId]
    if e and e.state ~= STATE_DEAD then
        return e
    end
    return nil
end

--- 通过节点查找敌人 ID
---@param node Node
---@return number|nil
function EnemyAI.FindEnemyIdByNode(node)
    local idVar = node:GetVar(StringHash("EnemyId"))
    if idVar and not idVar:IsEmpty() then
        return idVar:GetInt()
    end
    return nil
end

--- 获取活跃敌人数量
---@return number
function EnemyAI.GetAliveCount()
    local count = 0
    for _, e in pairs(enemies_) do
        if e.state ~= STATE_DEAD then
            count = count + 1
        end
    end
    return count
end

--- 清除所有敌人
function EnemyAI.Clear()
    for _, e in pairs(enemies_) do
        if e.node then
            e.node:Remove()
        end
    end
    enemies_ = {}
end

return EnemyAI
