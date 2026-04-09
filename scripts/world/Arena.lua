-- ============================================================================
-- Arena.lua - 竞技场地形：地板 + 掩体 + 高台 + L型墙 + 半高墙
-- Step 1.6: 改善布局 — 更多掩体变化、高低差、优化刷怪点、补给箱位置
-- ============================================================================

local Settings = require("config.Settings")
local C = Settings.Collision

local Arena = {}

-- ============================================================================
-- 辅助函数
-- ============================================================================

-- PBR 纯色材质创建辅助
local function CreatePBRMaterial(r, g, b, metallic, roughness)
    local mat = Material:new()
    mat:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRNoTexture.xml"))
    mat:SetShaderParameter("MatDiffColor", Variant(Color(r, g, b, 1.0)))
    mat:SetShaderParameter("Metallic", Variant(metallic or 0.0))
    mat:SetShaderParameter("Roughness", Variant(roughness or 0.8))
    return mat
end

-- 创建静态碰撞体
local function CreateStaticBody(node, shapeType, shapeSize)
    local body = node:CreateComponent("RigidBody")
    body:SetCollisionLayerAndMask(C.LAYER_STATIC, C.MASK_STATIC)
    body.friction = 1.0

    local shape = node:CreateComponent("CollisionShape")
    if shapeType == "box" then
        shape:SetBox(shapeSize or Vector3.ONE)
    elseif shapeType == "cylinder" then
        shape:SetCylinder(shapeSize.x, shapeSize.y)
    end
end

-- 创建地板/平台
local function CreateFloor(scene, pos, size, mat)
    local node = scene:CreateChild("Floor")
    node.position = pos
    node.scale = size

    local model = node:CreateComponent("StaticModel")
    model:SetModel(cache:GetResource("Model", "Models/Box.mdl"))
    model:SetMaterial(mat)
    model.castShadows = true

    CreateStaticBody(node, "box")
end

-- 创建掩体（Box，自动抬高到地面）
local function CreateCover(scene, pos, size, mat)
    local node = scene:CreateChild("Cover")
    node.position = Vector3(pos.x, pos.y + size.y * 0.5, pos.z)
    node.scale = size

    local model = node:CreateComponent("StaticModel")
    model:SetModel(cache:GetResource("Model", "Models/Box.mdl"))
    model:SetMaterial(mat)
    model.castShadows = true

    CreateStaticBody(node, "box")
end

-- 创建圆柱掩体
local function CreatePillar(scene, pos, radius, height, mat)
    local node = scene:CreateChild("Pillar")
    node.position = Vector3(pos.x, height * 0.5, pos.z)
    node.scale = Vector3(radius * 2, height, radius * 2)

    local model = node:CreateComponent("StaticModel")
    model:SetModel(cache:GetResource("Model", "Models/Cylinder.mdl"))
    model:SetMaterial(mat)
    model.castShadows = true

    CreateStaticBody(node, "box")
end

-- 创建 L型墙（由两个 Box 组成）
local function CreateLWall(scene, pos, armLen, wallH, thickness, mat, rotY)
    local parent = scene:CreateChild("LWall")
    parent.position = pos
    if rotY and rotY ~= 0 then
        parent.rotation = Quaternion(rotY, Vector3.UP)
    end

    -- 水平臂
    local a1 = parent:CreateChild("LArm1")
    a1.position = Vector3(armLen * 0.5, wallH * 0.5, 0)
    a1.scale = Vector3(armLen, wallH, thickness)
    local m1 = a1:CreateComponent("StaticModel")
    m1:SetModel(cache:GetResource("Model", "Models/Box.mdl"))
    m1:SetMaterial(mat)
    m1.castShadows = true
    CreateStaticBody(a1, "box")

    -- 垂直臂
    local a2 = parent:CreateChild("LArm2")
    a2.position = Vector3(0, wallH * 0.5, armLen * 0.5)
    a2.scale = Vector3(thickness, wallH, armLen)
    local m2 = a2:CreateComponent("StaticModel")
    m2:SetModel(cache:GetResource("Model", "Models/Box.mdl"))
    m2:SetMaterial(mat)
    m2.castShadows = true
    CreateStaticBody(a2, "box")
end

-- 创建坡道（可走上的斜面，用旋转的 Box 近似）
local function CreateRamp(scene, pos, length, width, height, mat, rotY)
    local node = scene:CreateChild("Ramp")
    node.position = Vector3(pos.x, height * 0.5, pos.z)

    -- 计算倾斜角
    local pitch = -math.deg(math.atan(height, length))
    node.rotation = Quaternion(rotY or 0, Vector3.UP) * Quaternion(pitch, Vector3.RIGHT)
    local rampLen = math.sqrt(length * length + height * height)
    node.scale = Vector3(width, 0.15, rampLen)

    local model = node:CreateComponent("StaticModel")
    model:SetModel(cache:GetResource("Model", "Models/Box.mdl"))
    model:SetMaterial(mat)
    model.castShadows = true

    CreateStaticBody(node, "box")
end

-- ============================================================================
-- 竞技场创建
-- ============================================================================

--- 创建完整竞技场
---@param scene Scene
function Arena.Create(scene)
    -- 材质
    local floorMat  = CreatePBRMaterial(0.35, 0.38, 0.35, 0.0, 0.9)   -- 深灰绿地面
    local wallMat   = CreatePBRMaterial(0.55, 0.55, 0.50, 0.0, 0.85)   -- 浅灰墙壁
    local coverMat  = CreatePBRMaterial(0.25, 0.30, 0.35, 0.1, 0.7)    -- 深蓝灰掩体
    local pillarMat = CreatePBRMaterial(0.6, 0.55, 0.45, 0.2, 0.6)     -- 暖灰柱子
    local platMat   = CreatePBRMaterial(0.4, 0.35, 0.30, 0.1, 0.75)    -- 棕色平台
    local halfMat   = CreatePBRMaterial(0.30, 0.35, 0.28, 0.05, 0.8)   -- 半高墙（深绿灰）
    local lWallMat  = CreatePBRMaterial(0.35, 0.30, 0.38, 0.1, 0.7)    -- L型墙（紫灰）
    local rampMat   = CreatePBRMaterial(0.45, 0.40, 0.32, 0.05, 0.8)   -- 坡道

    -- ==========================================
    -- 主地板 (50m x 50m，扩大10m)
    -- ==========================================
    CreateFloor(scene, Vector3(0, -0.5, 0), Vector3(50, 1, 50), floorMat)

    -- ==========================================
    -- 边界墙 (4面, 3.5m高)
    -- ==========================================
    local wallH = 3.5
    local halfMap = 25.0
    CreateCover(scene, Vector3(0, 0, halfMap), Vector3(50, wallH, 0.5), wallMat)
    CreateCover(scene, Vector3(0, 0, -halfMap), Vector3(50, wallH, 0.5), wallMat)
    CreateCover(scene, Vector3(halfMap, 0, 0), Vector3(0.5, wallH, 50), wallMat)
    CreateCover(scene, Vector3(-halfMap, 0, 0), Vector3(0.5, wallH, 50), wallMat)

    -- ==========================================
    -- 中心掩体群
    -- ==========================================
    -- 中心十字掩体（稍微加大）
    CreateCover(scene, Vector3(0, 0, 0), Vector3(4, 1.3, 1), coverMat)
    CreateCover(scene, Vector3(0, 0, 0), Vector3(1, 1.3, 4), coverMat)

    -- ==========================================
    -- L型墙掩体（4个，对角分布）
    -- ==========================================
    CreateLWall(scene, Vector3(-8, 0, -8), 3.0, 2.0, 0.5, lWallMat, 0)
    CreateLWall(scene, Vector3(8, 0, 8), 3.0, 2.0, 0.5, lWallMat, 180)
    CreateLWall(scene, Vector3(8, 0, -8), 3.0, 2.0, 0.5, lWallMat, 270)
    CreateLWall(scene, Vector3(-8, 0, 8), 3.0, 2.0, 0.5, lWallMat, 90)

    -- ==========================================
    -- 半高墙（0.8m，可翻越/在后面蹲伏）
    -- ==========================================
    CreateCover(scene, Vector3(-5, 0, -13), Vector3(5, 0.8, 0.5), halfMat)
    CreateCover(scene, Vector3(5, 0, 13), Vector3(5, 0.8, 0.5), halfMat)
    CreateCover(scene, Vector3(-13, 0, 5), Vector3(0.5, 0.8, 5), halfMat)
    CreateCover(scene, Vector3(13, 0, -5), Vector3(0.5, 0.8, 5), halfMat)

    -- ==========================================
    -- 全高掩体（走廊区域）
    -- ==========================================
    -- 内圈走廊掩体
    CreateCover(scene, Vector3(-6, 0, 0), Vector3(1.5, 1.2, 3.5), coverMat)
    CreateCover(scene, Vector3(6, 0, 0), Vector3(1.5, 1.2, 3.5), coverMat)
    CreateCover(scene, Vector3(0, 0, -6), Vector3(3.5, 1.2, 1.5), coverMat)
    CreateCover(scene, Vector3(0, 0, 6), Vector3(3.5, 1.2, 1.5), coverMat)

    -- 外圈散布掩体
    CreateCover(scene, Vector3(-15, 0, -15), Vector3(2.5, 1.5, 2.5), coverMat)
    CreateCover(scene, Vector3(15, 0, -15), Vector3(2.5, 1.5, 2.5), coverMat)
    CreateCover(scene, Vector3(-15, 0, 15), Vector3(2.5, 1.5, 2.5), coverMat)
    CreateCover(scene, Vector3(15, 0, 15), Vector3(2.5, 1.5, 2.5), coverMat)

    -- 外圈长墙段（提供走廊式掩护）
    CreateCover(scene, Vector3(-18, 0, 0), Vector3(1, 2.0, 6), coverMat)
    CreateCover(scene, Vector3(18, 0, 0), Vector3(1, 2.0, 6), coverMat)

    -- ==========================================
    -- 圆柱（散布在场地中，提供部分掩护）
    -- ==========================================
    CreatePillar(scene, Vector3(-12, 0, 7), 0.6, 3.0, pillarMat)
    CreatePillar(scene, Vector3(12, 0, -7), 0.6, 3.0, pillarMat)
    CreatePillar(scene, Vector3(7, 0, 12), 0.6, 3.0, pillarMat)
    CreatePillar(scene, Vector3(-7, 0, -12), 0.6, 3.0, pillarMat)
    -- 中距离小柱
    CreatePillar(scene, Vector3(-3, 0, -10), 0.4, 2.5, pillarMat)
    CreatePillar(scene, Vector3(3, 0, 10), 0.4, 2.5, pillarMat)

    -- ==========================================
    -- 高台 (可以跳上去的平台 + 坡道)
    -- ==========================================
    -- 东侧高台（2m高）+ 坡道
    CreateFloor(scene, Vector3(18, 1.75, 0), Vector3(7, 0.5, 7), platMat)
    CreateRamp(scene, Vector3(14.5, 0, 0), 3.0, 2.5, 2.0, rampMat, 90)

    -- 西侧高台（2m高）+ 坡道
    CreateFloor(scene, Vector3(-18, 1.75, 0), Vector3(7, 0.5, 7), platMat)
    CreateRamp(scene, Vector3(-14.5, 0, 0), 3.0, 2.5, 2.0, rampMat, 270)

    -- 北侧中央高台（1.2m，较矮，可跳上）
    CreateFloor(scene, Vector3(0, 0.85, 17), Vector3(5, 0.5, 5), platMat)
    -- 北高台半高护栏
    CreateCover(scene, Vector3(0, 1.1, 19.2), Vector3(5, 0.6, 0.3), halfMat)

    -- 南侧角落平台（1.5m）+ 坡道
    CreateFloor(scene, Vector3(0, 1.25, -17), Vector3(6, 0.5, 5), platMat)
    CreateRamp(scene, Vector3(3.0, 0, -14.5), 2.5, 2.0, 1.5, rampMat, 0)

    -- ==========================================
    -- 刷怪点（全部在边缘区域，避免背后刷怪）
    -- 玩家出生在中心，刷怪点沿外围分布
    -- ==========================================
    Arena.SpawnPoints = {
        -- 四角（地面）
        Vector3(-21, 1, -21),
        Vector3(21, 1, -21),
        Vector3(-21, 1, 21),
        Vector3(21, 1, 21),
        -- 四边中点（地面）
        Vector3(0, 1, 23),
        Vector3(0, 1, -23),
        Vector3(23, 1, 0),
        Vector3(-23, 1, 0),
        -- 高台上方（东西两侧）
        Vector3(18, 3, 2),
        Vector3(-18, 3, -2),
        -- 外圈补充点（对角线方向）
        Vector3(-16, 1, -20),
        Vector3(16, 1, 20),
    }

    -- ==========================================
    -- 固定补给箱位置（标记点，由其他系统使用）
    -- 每个主要区域至少1个
    -- ==========================================
    Arena.SupplyPositions = {
        Vector3(-17, 2.0, 0),     -- 西高台上
        Vector3(17, 2.0, 0),      -- 东高台上
        Vector3(0, 0.5, 0),       -- 中心
        Vector3(-14, 0.5, -14),   -- 西南角掩体旁
        Vector3(14, 0.5, 14),     -- 东北角掩体旁
        Vector3(0, 1.35, -17),    -- 南高台上
    }

    print("[Arena] Created: 50x50m arena with L-walls, half-walls, ramps, and platforms")
end

--- 获取随机刷怪点
---@return Vector3
function Arena.GetRandomSpawnPoint()
    local idx = math.random(1, #Arena.SpawnPoints)
    return Arena.SpawnPoints[idx]
end

--- 获取补给箱位置列表
---@return Vector3[]
function Arena.GetSupplyPositions()
    return Arena.SupplyPositions
end

-- ============================================================================
-- 编辑器支持：暴露辅助函数 + 从地图数据创建/导出
-- ============================================================================

-- 暴露辅助函数给编辑器
Arena.CreatePBRMaterial = CreatePBRMaterial
Arena.CreateStaticBody = CreateStaticBody

--- 编辑器用：根据单个对象数据创建场景节点
---@param scene Scene
---@param obj table  对象数据
---@return Node|nil
function Arena.CreateObjectFromData(scene, obj)
    local mat = CreatePBRMaterial(
        obj.color and obj.color.r or 0.5,
        obj.color and obj.color.g or 0.5,
        obj.color and obj.color.b or 0.5,
        obj.metallic or 0.0,
        obj.roughness or 0.8
    )

    if obj.type == "cover" or obj.type == "wall" then
        local sz = Vector3(obj.size.x, obj.size.y, obj.size.z)
        local node = scene:CreateChild(obj.type == "wall" and "Wall" or "Cover")
        node.position = Vector3(obj.pos.x, obj.pos.y + sz.y * 0.5, obj.pos.z)
        node.scale = sz
        local model = node:CreateComponent("StaticModel")
        model:SetModel(cache:GetResource("Model", "Models/Box.mdl"))
        model:SetMaterial(mat)
        model.castShadows = true
        CreateStaticBody(node, "box")
        return node

    elseif obj.type == "pillar" then
        local node = scene:CreateChild("Pillar")
        local h = obj.height or 3.0
        local r = obj.radius or 0.6
        node.position = Vector3(obj.pos.x, h * 0.5, obj.pos.z)
        node.scale = Vector3(r * 2, h, r * 2)
        local model = node:CreateComponent("StaticModel")
        model:SetModel(cache:GetResource("Model", "Models/Cylinder.mdl"))
        model:SetMaterial(mat)
        model.castShadows = true
        CreateStaticBody(node, "box")
        return node

    elseif obj.type == "lwall" then
        local armLen = obj.armLen or 3.0
        local wallH = obj.wallH or 2.0
        local thickness = obj.thickness or 0.5
        local rotY = obj.rotY or 0

        local parent = scene:CreateChild("LWall")
        parent.position = Vector3(obj.pos.x, obj.pos.y, obj.pos.z)
        if rotY ~= 0 then
            parent.rotation = Quaternion(rotY, Vector3.UP)
        end
        local a1 = parent:CreateChild("LArm1")
        a1.position = Vector3(armLen * 0.5, wallH * 0.5, 0)
        a1.scale = Vector3(armLen, wallH, thickness)
        local m1 = a1:CreateComponent("StaticModel")
        m1:SetModel(cache:GetResource("Model", "Models/Box.mdl"))
        m1:SetMaterial(mat)
        m1.castShadows = true
        CreateStaticBody(a1, "box")
        local a2 = parent:CreateChild("LArm2")
        a2.position = Vector3(0, wallH * 0.5, armLen * 0.5)
        a2.scale = Vector3(thickness, wallH, armLen)
        local m2 = a2:CreateComponent("StaticModel")
        m2:SetModel(cache:GetResource("Model", "Models/Box.mdl"))
        m2:SetMaterial(mat)
        m2.castShadows = true
        CreateStaticBody(a2, "box")
        return parent

    elseif obj.type == "ramp" then
        local length = obj.length or 3.0
        local width = obj.width or 2.5
        local height = obj.height or 2.0
        local rotY = obj.rotY or 0

        local node = scene:CreateChild("Ramp")
        node.position = Vector3(obj.pos.x, height * 0.5, obj.pos.z)
        local pitch = -math.deg(math.atan(height, length))
        node.rotation = Quaternion(rotY, Vector3.UP) * Quaternion(pitch, Vector3.RIGHT)
        local rampLen = math.sqrt(length * length + height * height)
        node.scale = Vector3(width, 0.15, rampLen)
        local model = node:CreateComponent("StaticModel")
        model:SetModel(cache:GetResource("Model", "Models/Box.mdl"))
        model:SetMaterial(mat)
        model.castShadows = true
        CreateStaticBody(node, "box")
        return node

    elseif obj.type == "floor" then
        local sz = Vector3(obj.size.x, obj.size.y, obj.size.z)
        local node = scene:CreateChild("Floor")
        node.position = Vector3(obj.pos.x, obj.pos.y, obj.pos.z)
        node.scale = sz
        local model = node:CreateComponent("StaticModel")
        model:SetModel(cache:GetResource("Model", "Models/Box.mdl"))
        model:SetMaterial(mat)
        model.castShadows = true
        CreateStaticBody(node, "box")
        return node
    end

    return nil
end

--- 清除场景中所有竞技场对象（不清除灯光/Zone等）
---@param scene Scene
function Arena.ClearObjects(scene)
    local toRemove = {}
    for i = 0, scene:GetNumChildren(false) - 1 do
        local child = scene:GetChild(i)
        local name = child.name
        if name == "Floor" or name == "Cover" or name == "Wall"
            or name == "Pillar" or name == "LWall" or name == "Ramp" then
            table.insert(toRemove, child)
        end
    end
    for _, node in ipairs(toRemove) do
        node:Remove()
    end
end

--- 从地图数据创建竞技场（编辑器加载时使用）
---@param scene Scene
---@param mapData table
function Arena.CreateFromMapData(scene, mapData)
    -- 先清除旧对象
    Arena.ClearObjects(scene)

    -- 创建主地板
    local arenaSize = mapData.arenaSize or 50
    local floorMat = CreatePBRMaterial(0.35, 0.38, 0.35, 0.0, 0.9)
    CreateFloor(scene, Vector3(0, -0.5, 0), Vector3(arenaSize, 1, arenaSize), floorMat)

    -- 创建边界墙
    local wallH = 3.5
    local halfMap = arenaSize / 2.0
    local wallMat = CreatePBRMaterial(0.55, 0.55, 0.50, 0.0, 0.85)
    CreateCover(scene, Vector3(0, 0, halfMap), Vector3(arenaSize, wallH, 0.5), wallMat)
    CreateCover(scene, Vector3(0, 0, -halfMap), Vector3(arenaSize, wallH, 0.5), wallMat)
    CreateCover(scene, Vector3(halfMap, 0, 0), Vector3(0.5, wallH, arenaSize), wallMat)
    CreateCover(scene, Vector3(-halfMap, 0, 0), Vector3(0.5, wallH, arenaSize), wallMat)

    -- 记录编辑器节点映射表 { node = objData }
    Arena.EditorNodes = {}

    -- 创建用户对象
    for _, obj in ipairs(mapData.objects or {}) do
        local node = Arena.CreateObjectFromData(scene, obj)
        if node then
            Arena.EditorNodes[node:GetID()] = obj
        end
    end

    -- 刷怪点
    Arena.SpawnPoints = {}
    for _, sp in ipairs(mapData.spawnPoints or {}) do
        table.insert(Arena.SpawnPoints, Vector3(sp.x, sp.y, sp.z))
    end
    if #Arena.SpawnPoints == 0 then
        Arena.SpawnPoints = { Vector3(0, 1, 20), Vector3(0, 1, -20), Vector3(20, 1, 0), Vector3(-20, 1, 0) }
    end

    -- 补给位置
    Arena.SupplyPositions = {}
    for _, sp in ipairs(mapData.supplyPositions or {}) do
        table.insert(Arena.SupplyPositions, Vector3(sp.x, sp.y, sp.z))
    end
    if #Arena.SupplyPositions == 0 then
        Arena.SupplyPositions = { Vector3(0, 0.5, 0) }
    end

    print("[Arena] Created from map data: " .. (mapData.name or "untitled")
        .. " (" .. #(mapData.objects or {}) .. " objects)")
end

--- 导出当前默认竞技场为地图数据
---@return table  mapData
function Arena.ExportDefaultMapData()
    local MS = require("editor.MapSerializer")

    local mapData = MS.CreateEmpty("default_arena")
    mapData.arenaSize = 50

    -- 中心十字掩体
    table.insert(mapData.objects, { type="cover", pos={x=0,y=0,z=0}, size={x=4,y=1.3,z=1}, color={r=0.25,g=0.30,b=0.35}, metallic=0.1, roughness=0.7 })
    table.insert(mapData.objects, { type="cover", pos={x=0,y=0,z=0}, size={x=1,y=1.3,z=4}, color={r=0.25,g=0.30,b=0.35}, metallic=0.1, roughness=0.7 })

    -- L型墙
    table.insert(mapData.objects, { type="lwall", pos={x=-8,y=0,z=-8}, armLen=3.0, wallH=2.0, thickness=0.5, rotY=0, color={r=0.35,g=0.30,b=0.38}, metallic=0.1, roughness=0.7 })
    table.insert(mapData.objects, { type="lwall", pos={x=8,y=0,z=8}, armLen=3.0, wallH=2.0, thickness=0.5, rotY=180, color={r=0.35,g=0.30,b=0.38}, metallic=0.1, roughness=0.7 })
    table.insert(mapData.objects, { type="lwall", pos={x=8,y=0,z=-8}, armLen=3.0, wallH=2.0, thickness=0.5, rotY=270, color={r=0.35,g=0.30,b=0.38}, metallic=0.1, roughness=0.7 })
    table.insert(mapData.objects, { type="lwall", pos={x=-8,y=0,z=8}, armLen=3.0, wallH=2.0, thickness=0.5, rotY=90, color={r=0.35,g=0.30,b=0.38}, metallic=0.1, roughness=0.7 })

    -- 半高墙
    table.insert(mapData.objects, { type="cover", pos={x=-5,y=0,z=-13}, size={x=5,y=0.8,z=0.5}, color={r=0.30,g=0.35,b=0.28}, metallic=0.05, roughness=0.8 })
    table.insert(mapData.objects, { type="cover", pos={x=5,y=0,z=13}, size={x=5,y=0.8,z=0.5}, color={r=0.30,g=0.35,b=0.28}, metallic=0.05, roughness=0.8 })
    table.insert(mapData.objects, { type="cover", pos={x=-13,y=0,z=5}, size={x=0.5,y=0.8,z=5}, color={r=0.30,g=0.35,b=0.28}, metallic=0.05, roughness=0.8 })
    table.insert(mapData.objects, { type="cover", pos={x=13,y=0,z=-5}, size={x=0.5,y=0.8,z=5}, color={r=0.30,g=0.35,b=0.28}, metallic=0.05, roughness=0.8 })

    -- 内圈走廊掩体
    table.insert(mapData.objects, { type="cover", pos={x=-6,y=0,z=0}, size={x=1.5,y=1.2,z=3.5}, color={r=0.25,g=0.30,b=0.35}, metallic=0.1, roughness=0.7 })
    table.insert(mapData.objects, { type="cover", pos={x=6,y=0,z=0}, size={x=1.5,y=1.2,z=3.5}, color={r=0.25,g=0.30,b=0.35}, metallic=0.1, roughness=0.7 })
    table.insert(mapData.objects, { type="cover", pos={x=0,y=0,z=-6}, size={x=3.5,y=1.2,z=1.5}, color={r=0.25,g=0.30,b=0.35}, metallic=0.1, roughness=0.7 })
    table.insert(mapData.objects, { type="cover", pos={x=0,y=0,z=6}, size={x=3.5,y=1.2,z=1.5}, color={r=0.25,g=0.30,b=0.35}, metallic=0.1, roughness=0.7 })

    -- 外圈散布掩体
    table.insert(mapData.objects, { type="cover", pos={x=-15,y=0,z=-15}, size={x=2.5,y=1.5,z=2.5}, color={r=0.25,g=0.30,b=0.35}, metallic=0.1, roughness=0.7 })
    table.insert(mapData.objects, { type="cover", pos={x=15,y=0,z=-15}, size={x=2.5,y=1.5,z=2.5}, color={r=0.25,g=0.30,b=0.35}, metallic=0.1, roughness=0.7 })
    table.insert(mapData.objects, { type="cover", pos={x=-15,y=0,z=15}, size={x=2.5,y=1.5,z=2.5}, color={r=0.25,g=0.30,b=0.35}, metallic=0.1, roughness=0.7 })
    table.insert(mapData.objects, { type="cover", pos={x=15,y=0,z=15}, size={x=2.5,y=1.5,z=2.5}, color={r=0.25,g=0.30,b=0.35}, metallic=0.1, roughness=0.7 })

    -- 外圈长墙段
    table.insert(mapData.objects, { type="cover", pos={x=-18,y=0,z=0}, size={x=1,y=2.0,z=6}, color={r=0.25,g=0.30,b=0.35}, metallic=0.1, roughness=0.7 })
    table.insert(mapData.objects, { type="cover", pos={x=18,y=0,z=0}, size={x=1,y=2.0,z=6}, color={r=0.25,g=0.30,b=0.35}, metallic=0.1, roughness=0.7 })

    -- 圆柱
    table.insert(mapData.objects, { type="pillar", pos={x=-12,y=0,z=7}, radius=0.6, height=3.0, color={r=0.6,g=0.55,b=0.45}, metallic=0.2, roughness=0.6 })
    table.insert(mapData.objects, { type="pillar", pos={x=12,y=0,z=-7}, radius=0.6, height=3.0, color={r=0.6,g=0.55,b=0.45}, metallic=0.2, roughness=0.6 })
    table.insert(mapData.objects, { type="pillar", pos={x=7,y=0,z=12}, radius=0.6, height=3.0, color={r=0.6,g=0.55,b=0.45}, metallic=0.2, roughness=0.6 })
    table.insert(mapData.objects, { type="pillar", pos={x=-7,y=0,z=-12}, radius=0.6, height=3.0, color={r=0.6,g=0.55,b=0.45}, metallic=0.2, roughness=0.6 })
    table.insert(mapData.objects, { type="pillar", pos={x=-3,y=0,z=-10}, radius=0.4, height=2.5, color={r=0.6,g=0.55,b=0.45}, metallic=0.2, roughness=0.6 })
    table.insert(mapData.objects, { type="pillar", pos={x=3,y=0,z=10}, radius=0.4, height=2.5, color={r=0.6,g=0.55,b=0.45}, metallic=0.2, roughness=0.6 })

    -- 高台
    table.insert(mapData.objects, { type="floor", pos={x=18,y=1.75,z=0}, size={x=7,y=0.5,z=7}, color={r=0.4,g=0.35,b=0.30}, metallic=0.1, roughness=0.75 })
    table.insert(mapData.objects, { type="floor", pos={x=-18,y=1.75,z=0}, size={x=7,y=0.5,z=7}, color={r=0.4,g=0.35,b=0.30}, metallic=0.1, roughness=0.75 })
    table.insert(mapData.objects, { type="floor", pos={x=0,y=0.85,z=17}, size={x=5,y=0.5,z=5}, color={r=0.4,g=0.35,b=0.30}, metallic=0.1, roughness=0.75 })
    table.insert(mapData.objects, { type="floor", pos={x=0,y=1.25,z=-17}, size={x=6,y=0.5,z=5}, color={r=0.4,g=0.35,b=0.30}, metallic=0.1, roughness=0.75 })

    -- 坡道
    table.insert(mapData.objects, { type="ramp", pos={x=14.5,y=0,z=0}, length=3.0, width=2.5, height=2.0, rotY=90, color={r=0.45,g=0.40,b=0.32}, metallic=0.05, roughness=0.8 })
    table.insert(mapData.objects, { type="ramp", pos={x=-14.5,y=0,z=0}, length=3.0, width=2.5, height=2.0, rotY=270, color={r=0.45,g=0.40,b=0.32}, metallic=0.05, roughness=0.8 })
    table.insert(mapData.objects, { type="ramp", pos={x=3.0,y=0,z=-14.5}, length=2.5, width=2.0, height=1.5, rotY=0, color={r=0.45,g=0.40,b=0.32}, metallic=0.05, roughness=0.8 })

    -- 北高台护栏
    table.insert(mapData.objects, { type="cover", pos={x=0,y=1.1,z=19.2}, size={x=5,y=0.6,z=0.3}, color={r=0.30,g=0.35,b=0.28}, metallic=0.05, roughness=0.8 })

    -- 刷怪点
    mapData.spawnPoints = {
        {x=-21,y=1,z=-21}, {x=21,y=1,z=-21}, {x=-21,y=1,z=21}, {x=21,y=1,z=21},
        {x=0,y=1,z=23}, {x=0,y=1,z=-23}, {x=23,y=1,z=0}, {x=-23,y=1,z=0},
        {x=18,y=3,z=2}, {x=-18,y=3,z=-2}, {x=-16,y=1,z=-20}, {x=16,y=1,z=20},
    }

    -- 补给位置
    mapData.supplyPositions = {
        {x=-17,y=2.0,z=0}, {x=17,y=2.0,z=0}, {x=0,y=0.5,z=0},
        {x=-14,y=0.5,z=-14}, {x=14,y=0.5,z=14}, {x=0,y=1.35,z=-17},
    }

    return mapData
end

return Arena
