-- ============================================================================
-- HitEffects.lua - 击中特效系统
-- 包含：枪口闪光、击中火花、击杀爆炸
-- ============================================================================

local HitEffects = {}

---@type Scene
local scene_ = nil

--- 初始化
---@param scene Scene
function HitEffects.Init(scene)
    scene_ = scene
    print("[HitEffects] Initialized")
end

--- 创建击中火花特效（在命中点生成粒子）
---@param position Vector3  击中位置
---@param normal Vector3    击中面法线
function HitEffects.SpawnHitSparks(position, normal)
    if scene_ == nil then return end

    local node = scene_:CreateChild("HitSparks")
    node.position = position

    -- 粒子发射器
    local emitter = node:CreateComponent("ParticleEmitter")
    local effect = ParticleEffect:new()

    -- 粒子参数
    effect:SetNumParticles(12)
    effect:SetMinEmissionRate(200)    -- 瞬间喷发
    effect:SetMaxEmissionRate(200)
    effect:SetMinTimeToLive(0.1)
    effect:SetMaxTimeToLive(0.3)
    effect:SetMinVelocity(3.0)
    effect:SetMaxVelocity(8.0)
    effect:SetMinDirection(Vector3(-1, -1, -1))
    effect:SetMaxDirection(Vector3(1, 1, 1))
    effect:SetConstantForce(Vector3(0, -15, 0))  -- 重力
    effect:SetActiveTime(0.05)        -- 只喷发一瞬

    -- 大小：从小到消失
    effect:SetMinParticleSize(Vector2(0.04, 0.04))
    effect:SetMaxParticleSize(Vector2(0.08, 0.08))
    effect:SetSizeMul(1.0)
    effect:SetSizeAdd(0.0)

    -- 颜色帧：亮黄 → 橙色 → 消失
    effect:SetNumColorFrames(3)
    effect:SetColorFrame(0, ColorFrame(Color(1.0, 0.9, 0.3, 1.0), 0.0))
    effect:SetColorFrame(1, ColorFrame(Color(1.0, 0.5, 0.1, 0.8), 0.15))
    effect:SetColorFrame(2, ColorFrame(Color(0.5, 0.2, 0.05, 0.0), 0.3))

    -- 材质
    local mat = Material:new()
    mat:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRNoTextureAlpha.xml"))
    mat:SetShaderParameter("MatEmissiveColor", Variant(Vector3(5.0, 3.0, 0.5)))
    effect:SetMaterial(mat)

    emitter:SetEffect(effect)
    emitter.emitting = true
    emitter:SetAutoRemoveMode(REMOVE_NODE)

    return node
end

--- 创建击杀爆炸特效
---@param position Vector3  击杀位置
---@param color table|nil   颜色 {r,g,b}，nil 则用默认红色
function HitEffects.SpawnDeathEffect(position, color)
    if scene_ == nil then return end

    local r = color and color[1] or 0.9
    local g = color and color[2] or 0.2
    local b = color and color[3] or 0.1

    local node = scene_:CreateChild("DeathEffect")
    node.position = position

    local emitter = node:CreateComponent("ParticleEmitter")
    local effect = ParticleEffect:new()

    effect:SetNumParticles(24)
    effect:SetMinEmissionRate(400)
    effect:SetMaxEmissionRate(400)
    effect:SetMinTimeToLive(0.3)
    effect:SetMaxTimeToLive(0.8)
    effect:SetMinVelocity(2.0)
    effect:SetMaxVelocity(6.0)
    effect:SetMinDirection(Vector3(-1, -0.5, -1))
    effect:SetMaxDirection(Vector3(1, 2, 1))
    effect:SetConstantForce(Vector3(0, -8, 0))
    effect:SetActiveTime(0.08)

    effect:SetMinParticleSize(Vector2(0.08, 0.08))
    effect:SetMaxParticleSize(Vector2(0.2, 0.2))

    -- 颜色帧：敌人颜色发光 → 暗淡 → 消失
    effect:SetNumColorFrames(3)
    effect:SetColorFrame(0, ColorFrame(Color(r, g, b, 1.0), 0.0))
    effect:SetColorFrame(1, ColorFrame(Color(r * 0.5, g * 0.5, b * 0.5, 0.6), 0.4))
    effect:SetColorFrame(2, ColorFrame(Color(r * 0.2, g * 0.2, b * 0.2, 0.0), 0.8))

    local mat = Material:new()
    mat:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRNoTextureAlpha.xml"))
    mat:SetShaderParameter("MatEmissiveColor", Variant(Vector3(r * 3, g * 3, b * 3)))
    effect:SetMaterial(mat)

    emitter:SetEffect(effect)
    emitter.emitting = true
    emitter:SetAutoRemoveMode(REMOVE_NODE)

    return node
end

--- 播放 2D 音效（非定位，直接挂在 scene 上）
---@param soundPath string   资源路径
---@param gain number|nil    音量(默认 0.5)
function HitEffects.PlaySound2D(soundPath, gain)
    if scene_ == nil then return end

    local sound = cache:GetResource("Sound", soundPath)
    if sound == nil then
        print("[HitEffects] Sound not found: " .. soundPath)
        return
    end

    local node = scene_:CreateChild("SFX")
    local src = node:CreateComponent("SoundSource")
    src:SetSoundType(SOUND_EFFECT)
    src:Play(sound)
    src.gain = gain or 0.5
    src.autoRemoveMode = REMOVE_NODE
end

--- 播放 3D 定位音效（在指定位置）
---@param position Vector3   世界位置
---@param soundPath string   资源路径
---@param gain number|nil    音量(默认 0.5)
function HitEffects.PlaySound3D(position, soundPath, gain)
    if scene_ == nil then return end

    local sound = cache:GetResource("Sound", soundPath)
    if sound == nil then
        print("[HitEffects] Sound not found: " .. soundPath)
        return
    end

    local node = scene_:CreateChild("SFX3D")
    node.position = position
    local src = node:CreateComponent("SoundSource3D")
    src:SetSoundType(SOUND_EFFECT)
    src:SetDistanceAttenuation(1.0, 50.0, 1.0)
    src:Play(sound)
    src.gain = gain or 0.5
    src.autoRemoveMode = REMOVE_NODE
end

return HitEffects
