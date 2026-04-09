-- ============================================================================
-- Pickup.lua - 地面掉落物管理（手动拾取版）
-- 靠近显示信息，按 F 键拾取，不再自动拾取
-- ============================================================================

local Settings = require("config.Settings")
local ItemDatabase = require("inventory.ItemDatabase")
local C = Settings.Collision
local PK = Settings.Pickup

local Pickup = {}

---@type table<number, table>
local pickups_ = {}
local nextId_ = 1

-- 外部引用
---@type Scene
local scene_ = nil
---@type function
local getPlayerPos_ = nil
---@type function
local onPickup_ = nil          -- function(itemId) → boolean 拾取成功

-- 最近可交互的掉落物（每帧更新）
local nearestPickup_ = nil     -- { id, itemId, distance } or nil

--- 初始化
---@param scene Scene
---@param getPlayerPosFn function
---@param onPickupFn function
function Pickup.Init(scene, getPlayerPosFn, onPickupFn)
    scene_ = scene
    getPlayerPos_ = getPlayerPosFn
    onPickup_ = onPickupFn
    pickups_ = {}
    nextId_ = 1
    nearestPickup_ = nil
end

--- 在指定位置生成掉落物
---@param pos Vector3
---@param itemId string   物品 ID（对应 ItemDatabase）
function Pickup.Spawn(pos, itemId)
    if scene_ == nil then return end

    local node = scene_:CreateChild("Pickup_" .. itemId)
    node.position = Vector3(pos.x, pos.y + 0.5, pos.z)

    -- 用小球表示掉落物（金色）
    local model = node:CreateComponent("StaticModel")
    model:SetModel(cache:GetResource("Model", "Models/Sphere.mdl"))

    local mat = Material:new()
    mat:SetTechnique(0, cache:GetResource("Technique", "Techniques/PBR/PBRNoTexture.xml"))
    mat:SetShaderParameter("MatDiffColor", Variant(Color(1.0, 0.85, 0.2, 1.0)))
    mat:SetShaderParameter("Metallic", Variant(0.8))
    mat:SetShaderParameter("Roughness", Variant(0.3))
    model:SetMaterial(mat)

    node.scale = Vector3(0.4, 0.4, 0.4)
    model.castShadows = true

    -- 浮动物品名称标签
    local def = ItemDatabase.Get(itemId)
    local labelNode = node:CreateChild("Label")
    labelNode.position = Vector3(0, 2.0, 0)
    local text3d = labelNode:CreateComponent("Text3D")
    text3d:SetFont("Fonts/MiSans-Regular.ttf", 24)
    text3d:SetText(def and def.name or itemId)
    text3d:SetAlignment(HA_CENTER, VA_BOTTOM)
    text3d:SetFaceCameraMode(FC_ROTATE_XYZ)
    text3d:SetFixedScreenSize(true)
    text3d:SetTextEffect(TE_SHADOW)
    text3d:SetEffectColor(Color(0, 0, 0, 0.7))
    -- 按稀有度设置颜色
    if def then
        local rc = ItemDatabase.GetRarityColor(def.rarity)
        text3d:SetColor(Color(rc[1] / 255, rc[2] / 255, rc[3] / 255))
    else
        text3d:SetColor(Color(1.0, 0.85, 0.2))
    end

    local id = nextId_
    nextId_ = nextId_ + 1

    pickups_[id] = {
        id = id,
        node = node,
        itemId = itemId,
        baseY = pos.y + 0.5,
        lifetime = PK.Lifetime,
        spawnTime = time.elapsedTime,
    }
end

--- 从背包丢弃物品到世界（在玩家前方生成）
---@param playerPos Vector3   玩家位置
---@param playerDir Vector3   玩家朝向（水平方向）
---@param itemId string       物品 ID
function Pickup.SpawnFromInventory(playerPos, playerDir, itemId)
    -- 在玩家前方 2 米处生成
    local dropPos = playerPos + playerDir * 2.0
    dropPos.y = playerPos.y  -- 保持同一高度
    Pickup.Spawn(dropPos, itemId)
end

--- 每帧更新
---@param dt number
function Pickup.Update(dt)
    if getPlayerPos_ == nil then return end
    local playerPos = getPlayerPos_()

    local toRemove = {}
    nearestPickup_ = nil
    local nearestDist = PK.InteractRadius + 1

    for id, p in pairs(pickups_) do
        if p.node == nil then
            toRemove[#toRemove + 1] = id
        else
            -- 浮动动画
            local elapsed = time.elapsedTime - p.spawnTime
            p.node.position = Vector3(
                p.node.position.x,
                p.baseY + math.sin(elapsed * PK.BobSpeed) * PK.BobHeight,
                p.node.position.z
            )
            -- 旋转
            p.node:Rotate(Quaternion(PK.SpinSpeed * dt, Vector3.UP))

            -- 生命周期
            p.lifetime = p.lifetime - dt
            if p.lifetime <= 0 then
                p.node:Remove()
                toRemove[#toRemove + 1] = id
            else
                -- 距离检测（找最近的可交互物品）
                local dist = (playerPos - p.node.worldPosition):Length()
                if dist < PK.InteractRadius and dist < nearestDist then
                    nearestDist = dist
                    nearestPickup_ = {
                        id = id,
                        itemId = p.itemId,
                        distance = dist,
                    }
                end
            end
        end
    end

    for _, id in ipairs(toRemove) do
        pickups_[id] = nil
    end
end

--- 尝试拾取最近的物品（由外部在 F 键按下时调用）
---@return boolean picked  是否成功拾取
function Pickup.TryPickupNearest()
    if nearestPickup_ == nil then return false end

    local p = pickups_[nearestPickup_.id]
    if p == nil or p.node == nil then
        nearestPickup_ = nil
        return false
    end

    local picked = true
    if onPickup_ then
        picked = onPickup_(p.itemId)
    end

    if picked then
        p.node:Remove()
        pickups_[nearestPickup_.id] = nil
        nearestPickup_ = nil
        return true
    end

    return false
end

--- 获取最近可交互掉落物信息（用于 HUD 显示）
---@return table|nil  { itemId, distance } or nil
function Pickup.GetNearestPickupInfo()
    return nearestPickup_
end

--- 清除所有掉落物
function Pickup.Clear()
    for _, p in pairs(pickups_) do
        if p.node then
            p.node:Remove()
        end
    end
    pickups_ = {}
    nearestPickup_ = nil
end

return Pickup
