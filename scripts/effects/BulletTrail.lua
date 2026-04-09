-- ============================================================================
-- BulletTrail.lua - 子弹轨迹特效系统
-- 从枪口到命中点的发光线条，颜色由配件标签决定
-- ============================================================================

local Settings = require("config.Settings")
local BT = Settings.BulletTrail
local TagSystem = require("inventory.TagSystem")

local BulletTrail = {}

---@type Scene
local scene_ = nil

-- 活跃轨迹列表
---@type table[] { node, timer, duration, material }
local trails_ = {}

-- 共享材质缓存（按颜色键缓存）
local matCache_ = {}

--- 获取当前子弹颜色（根据最高优先级标签）
---@return number r, number g, number b
local function GetTrailColor()
    local tagCounts = TagSystem.GetTagCounts()
    local bestTag = nil
    local bestPriority = -1

    for tag, count in pairs(tagCounts) do
        if count >= 2 and BT.TagColors[tag] then
            local prio = BT.TagPriority[tag] or 0
            if prio > bestPriority then
                bestPriority = prio
                bestTag = tag
            end
        end
    end

    if bestTag and BT.TagColors[bestTag] then
        local c = BT.TagColors[bestTag]
        return c[1], c[2], c[3]
    end

    return BT.DefaultColor[1], BT.DefaultColor[2], BT.DefaultColor[3]
end

--- 获取或创建指定颜色的发光材质
---@param r number
---@param g number
---@param b number
---@return Material
local function GetOrCreateMaterial(r, g, b)
    local key = string.format("%.1f_%.1f_%.1f", r, g, b)
    if matCache_[key] then
        return matCache_[key]
    end

    local mat = Material:new()
    mat:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRNoTextureAlpha.xml"))
    -- 使用高亮度发光色
    mat:SetShaderParameter("MatDiffColor", Variant(Color(r * 3.0, g * 3.0, b * 3.0, 0.8)))
    mat:SetShaderParameter("MatEmissiveColor", Variant(Color(r * 5.0, g * 5.0, b * 5.0)))
    mat:SetShaderParameter("Metallic", Variant(0.0))
    mat:SetShaderParameter("Roughness", Variant(1.0))

    matCache_[key] = mat
    return mat
end

--- 创建轨迹几何体（billboard quad 从 start 到 end）
---@param startPos Vector3
---@param endPos Vector3
---@param r number
---@param g number
---@param b number
---@param width number|nil  轨迹宽度（nil 使用默认 BT.Width）
---@param duration number|nil  轨迹持续时间（nil 使用默认 BT.Duration）
local function CreateTrailGeometry(startPos, endPos, r, g, b, width, duration)
    local trailWidth = width or BT.Width
    local trailDuration = duration or BT.Duration

    local node = scene_:CreateChild("BulletTrail")
    node.position = Vector3.ZERO

    local geom = node:CreateComponent("CustomGeometry")
    geom:BeginGeometry(0, TRIANGLE_LIST)

    -- 计算方向和垂直向量
    local dir = endPos - startPos
    local length = dir:Length()
    if length < 0.01 then
        node:Remove()
        return
    end

    local fwd = dir:Normalized()
    -- 使用视图无关的上方向来创建宽度
    local up = Vector3.UP
    local right = fwd:CrossProduct(up):Normalized()
    if right:Length() < 0.01 then
        right = fwd:CrossProduct(Vector3.RIGHT):Normalized()
    end

    local halfW = trailWidth * 0.5

    -- 四个顶点（两个三角形组成的四边形）
    local v0 = startPos + right * halfW
    local v1 = startPos - right * halfW
    local v2 = endPos + right * halfW
    local v3 = endPos - right * halfW

    local normal = right:CrossProduct(fwd):Normalized()

    -- 正面三角形 1
    geom:DefineVertex(v0)
    geom:DefineNormal(normal)
    geom:DefineTexCoord(Vector2(0, 0))

    geom:DefineVertex(v1)
    geom:DefineNormal(normal)
    geom:DefineTexCoord(Vector2(1, 0))

    geom:DefineVertex(v2)
    geom:DefineNormal(normal)
    geom:DefineTexCoord(Vector2(0, 1))

    -- 正面三角形 2
    geom:DefineVertex(v1)
    geom:DefineNormal(normal)
    geom:DefineTexCoord(Vector2(1, 0))

    geom:DefineVertex(v3)
    geom:DefineNormal(normal)
    geom:DefineTexCoord(Vector2(1, 1))

    geom:DefineVertex(v2)
    geom:DefineNormal(normal)
    geom:DefineTexCoord(Vector2(0, 1))

    -- 背面三角形（使线条双面可见）
    local backNormal = normal * -1.0

    geom:DefineVertex(v2)
    geom:DefineNormal(backNormal)
    geom:DefineTexCoord(Vector2(0, 1))

    geom:DefineVertex(v1)
    geom:DefineNormal(backNormal)
    geom:DefineTexCoord(Vector2(1, 0))

    geom:DefineVertex(v0)
    geom:DefineNormal(backNormal)
    geom:DefineTexCoord(Vector2(0, 0))

    geom:DefineVertex(v2)
    geom:DefineNormal(backNormal)
    geom:DefineTexCoord(Vector2(0, 1))

    geom:DefineVertex(v3)
    geom:DefineNormal(backNormal)
    geom:DefineTexCoord(Vector2(1, 1))

    geom:DefineVertex(v1)
    geom:DefineNormal(backNormal)
    geom:DefineTexCoord(Vector2(1, 0))

    geom:Commit()

    local mat = GetOrCreateMaterial(r, g, b)
    geom:SetMaterial(mat)

    trails_[#trails_ + 1] = {
        node = node,
        timer = trailDuration,
        duration = trailDuration,
        geom = geom,
        r = r, g = g, b = b,
    }
end

-- ============================================================================
-- 公开接口
-- ============================================================================

--- 初始化
---@param scene Scene
function BulletTrail.Init(scene)
    scene_ = scene
    trails_ = {}
    matCache_ = {}
    print("[BulletTrail] Initialized")
end

--- 生成一条玩家子弹轨迹
---@param startPos Vector3  枪口位置
---@param endPos Vector3  命中位置
function BulletTrail.Spawn(startPos, endPos)
    if scene_ == nil then return end

    local r, g, b = GetTrailColor()
    CreateTrailGeometry(startPos, endPos, r, g, b)
end

--- 生成一条敌人子弹轨迹（更宽、更持久、使用敌人颜色）
---@param startPos Vector3  敌人位置
---@param endPos Vector3  玩家位置
---@param color table  {r, g, b} 敌人颜色
function BulletTrail.SpawnEnemy(startPos, endPos, color)
    if scene_ == nil then return end

    local r = color[1] or 1.0
    local g = color[2] or 0.3
    local b = color[3] or 0.3
    CreateTrailGeometry(startPos, endPos, r, g, b, BT.EnemyWidth, BT.EnemyDuration)
end

--- 每帧更新（淡出 + 清理）
---@param dt number
function BulletTrail.Update(dt)
    local i = 1
    while i <= #trails_ do
        local trail = trails_[i]
        trail.timer = trail.timer - dt

        if trail.timer <= 0 then
            -- 移除
            if trail.node then
                trail.node:Remove()
            end
            table.remove(trails_, i)
        else
            -- 淡出：更新材质透明度
            local alpha = trail.timer / trail.duration
            local mat = trail.geom:GetMaterial()
            if mat then
                mat:SetShaderParameter("MatDiffColor",
                    Variant(Color(trail.r * 3.0, trail.g * 3.0, trail.b * 3.0, 0.8 * alpha)))
            end
            i = i + 1
        end
    end
end

--- 清理所有轨迹
function BulletTrail.Clear()
    for _, trail in ipairs(trails_) do
        if trail.node then
            trail.node:Remove()
        end
    end
    trails_ = {}
end

return BulletTrail
