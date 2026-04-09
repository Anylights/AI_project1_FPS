-- ============================================================================
-- main.lua - Project Loadout 入口文件
-- FPS PVE Roguelite 游戏
-- 状态机: STATE_MENU → STATE_PLAYING → STATE_DEAD → STATE_MENU/STATE_PLAYING
-- ============================================================================

-- 引擎工具库
require "LuaScripts/Utilities/Sample"

-- 游戏模块
local FPSController = require("game.FPSController")
local Weapon = require("game.Weapon")
local Health = require("game.Health")
local CombatStats = require("game.CombatStats")
local Experience = require("game.Experience")
local Pickup = require("game.Pickup")
local Arena = require("world.Arena")
local EnemyAI = require("enemy.EnemyAI")
local EnemySpawner = require("enemy.EnemySpawner")
local ItemDatabase = require("inventory.ItemDatabase")
local BackpackController = require("inventory.BackpackController")
local PlayerStats = require("game.PlayerStats")
local HUD = require("ui.HUD")
local LevelUpUI = require("ui.LevelUpUI")
local StartMenuUI = require("ui.StartMenuUI")
local GameOverUI = require("ui.GameOverUI")
local DamageOverlay = require("effects.DamageOverlay")
local BulletTrail = require("effects.BulletTrail")
local Settings = require("config.Settings")
local ScreenShake = require("effects.ScreenShake")
local HitEffects = require("effects.HitEffects")
local EditorMain = require("editor.EditorMain")

-- ============================================================================
-- 游戏状态
-- ============================================================================

local STATE_MENU    = 1
local STATE_PLAYING = 2
local STATE_DEAD    = 3
local STATE_EDITOR  = 4

local gameState_ = STATE_MENU

---@type Scene
local scene_ = nil

-- 玩家生命值
local playerHealth_ = nil

-- Settings 初始快照（重启时恢复被升级系统修改的数值）
local settingsSnapshot_ = nil

-- 编辑器修改后的地图数据（用于同步到游戏）
local editedMapData_ = nil

-- ============================================================================
-- 工具函数
-- ============================================================================

--- 深拷贝 table（用于 Settings 快照）
---@param orig table
---@return table
local function DeepCopy(orig)
    if type(orig) ~= "table" then return orig end
    local copy = {}
    for k, v in pairs(orig) do
        copy[k] = DeepCopy(v)
    end
    return copy
end

--- 从快照恢复 Settings（只恢复我们关心的子表）
local function RestoreSettings()
    if settingsSnapshot_ == nil then return end
    -- 恢复被升级系统可能修改的配置
    local keys = { "Player", "Weapon", "Combat" }
    for _, k in ipairs(keys) do
        if settingsSnapshot_[k] then
            for field, val in pairs(settingsSnapshot_[k]) do
                Settings[k][field] = val
            end
        end
    end
end

--- 保存 Settings 快照
local function SnapshotSettings()
    settingsSnapshot_ = {
        Player = DeepCopy(Settings.Player),
        Weapon = DeepCopy(Settings.Weapon),
        Combat = DeepCopy(Settings.Combat),
    }
end

-- ============================================================================
-- 生命周期
-- ============================================================================

function Start()
    -- 初始化引擎
    SampleStart()

    -- 保存初始 Settings 快照（升级系统会修改 Settings 数值）
    SnapshotSettings()

    -- 创建场景
    CreateScene()

    -- 创建玩家（场景中始终存在）
    FPSController.Create(scene_)

    -- 初始化玩家生命值（含护甲）
    playerHealth_ = Health.New(Settings.Player.MaxHealth, Settings.Player.MaxArmor)
    playerHealth_.onDeath = function()
        print("[Main] Player died!")
        OnPlayerDeath()
    end

    -- 初始化各系统（传入回调但不启动游戏逻辑）
    InitSystems()

    -- 设置视口
    local vp = Viewport:new(scene_, FPSController.GetCamera())
    renderer:SetViewport(0, vp)

    -- 初始化编辑器
    EditorMain.Init(scene_)

    -- 订阅事件
    SubscribeToEvent("Update", "HandleUpdate")
    SubscribeToEvent("PostUpdate", "HandlePostUpdate")

    -- 显示开始菜单
    StartMenuUI.Show()
    gameState_ = STATE_MENU

    print("=== Project Loadout Started ===")
end

function Stop()
    -- 如果编辑器打开，先退出
    if gameState_ == STATE_EDITOR then
        EditorMain.Exit()
    end
    LevelUpUI.Shutdown()
    Experience.Clear()
    BackpackController.Shutdown()
    HUD.Shutdown()
    DamageOverlay.Shutdown()
    GameOverUI.Shutdown()
    StartMenuUI.Shutdown()
    EnemyAI.Clear()
    Pickup.Clear()
    BulletTrail.Clear()
end

-- ============================================================================
-- 系统初始化（只调用一次，在 Start 中）
-- ============================================================================

function InitSystems()
    -- 初始化武器系统
    Weapon.Init(scene_, function()
        local cam = FPSController.GetCamera()
        return cam:GetScreenRay(0.5, 0.5)
    end, function()
        return FPSController.GetCameraNode()
    end)

    -- 初始化敌人 AI
    EnemyAI.Init(
        scene_,
        function() return FPSController.GetPosition() end,
        -- 敌人死亡回调
        function(enemyId, pos, enemyDef)
            EnemySpawner.AddKill()
            Experience.SpawnOrb(pos, Settings.Experience.OrbValueNormal)
            if math.random() < enemyDef.dropChance then
                local itemId = ItemDatabase.GetRandomId()
                Pickup.Spawn(pos, itemId)
            end
            HitEffects.SpawnDeathEffect(pos, enemyDef.color)
            HitEffects.PlaySound3D(pos, Settings.Audio.EnemyDeathSound, Settings.Audio.DeathGain)
            ScreenShake.AddTrauma(Settings.ScreenShake.KillTrauma)
        end,
        -- 玩家受伤回调（传递敌人位置 + 敌人定义）
        function(damage, enemyWorldPos, enemyDef)
            playerHealth_:TakeDamage(damage)
            -- 受伤反馈特效
            DamageOverlay.OnDamage(damage, enemyWorldPos, FPSController.GetPosition())
            -- 远程敌人生成子弹轨迹（让玩家看到谁在打自己）
            if enemyDef and enemyDef.attackRange
                and enemyDef.attackRange > Settings.BulletTrail.EnemyRangeThreshold then
                local playerPos = FPSController.GetPosition()
                local targetPos = Vector3(playerPos.x, playerPos.y + Settings.Player.EyeHeight * 0.5, playerPos.z)
                BulletTrail.SpawnEnemy(enemyWorldPos, targetPos, enemyDef.color)
            end
        end
    )

    -- 初始化掉落物系统
    Pickup.Init(
        scene_,
        function() return FPSController.GetPosition() end,
        function(itemId)
            local success = BackpackController.TryAddItem(itemId)
            if success then
                local def = ItemDatabase.Get(itemId)
                if def then
                    local rc = ItemDatabase.GetRarityColor(def.rarity)
                    HUD.AddPickupNotif(def.icon, def.name, rc)
                end
            end
            return success
        end
    )

    -- 初始化刷怪器
    EnemySpawner.Init()

    -- 初始化战斗计算
    CombatStats.Init()

    -- 初始化经验系统
    Experience.Init(
        scene_,
        function() return FPSController.GetPosition() end,
        function(newLevel)
            LevelUpUI.TriggerLevelUp()
        end
    )

    -- 初始化升级UI（三选一）
    LevelUpUI.Init(
        function(card)
            if card.bonus == "flat" then
                Settings.Player[card.stat] = (Settings.Player[card.stat] or 0) + card.value
                if card.stat == "maxArmor" or card.stat == "maxHealth" then
                    if card.stat == "maxArmor" then
                        playerHealth_:SetMaxArmor((playerHealth_.maxArmor or 0) + card.value)
                    elseif card.stat == "maxHealth" then
                        playerHealth_:SetMaxHealth(playerHealth_.max + card.value)
                    end
                end
                if card.stat == "critRate" or card.stat == "critDamage" or card.stat == "weakpointMultiplier" then
                    CombatStats.ApplyStats({ [card.stat] = (CombatStats.GetStat(card.stat) or 0) + card.value })
                end
            elseif card.bonus == "multiply" then
                local key = card.stat
                if Settings.Weapon[key] then
                    Settings.Weapon[key] = Settings.Weapon[key] * (1.0 + card.value)
                    Weapon.ApplyStats({ [key] = Settings.Weapon[key] })
                elseif Settings.Player[key] then
                    Settings.Player[key] = Settings.Player[key] * (1.0 + card.value)
                end
            end
            if card.extraStat and card.extraValue then
                if Settings.Player[card.extraStat] then
                    Settings.Player[card.extraStat] = Settings.Player[card.extraStat] * (1.0 + card.extraValue)
                end
            end
            print("[Main] Applied upgrade: " .. card.name)
        end,
        function() scene_.timeScale = 0.0 end,
        function() scene_.timeScale = 1.0 end
    )

    -- 初始化属性聚合器
    PlayerStats.Init(Weapon, playerHealth_, CombatStats)

    -- 记录上一次属性快照
    local lastStats_ = {}

    -- 初始化背包控制器
    BackpackController.Init(scene_, function(effects, synergyEffects)
        local merged = {}
        for k, v in pairs(effects) do merged[k] = v end
        if synergyEffects then
            for k, v in pairs(synergyEffects) do
                merged[k] = (merged[k] or 0) + v
            end
        end

        local statLabels = {
            damage = "伤害", fireRate = "射速", magSize = "弹匣容量",
            reloadTime = "装填", spread = "散布",
            walkSpeed = "移动速度", sprintSpeed = "冲刺速度",
            maxHealth = "最大生命", maxArmor = "最大护甲",
            critRate = "暴击率", critDamage = "暴击伤害",
        }
        for k, v in pairs(merged) do
            local old = lastStats_[k] or 0
            if math.abs(v - old) > 0.001 then
                local label = statLabels[k] or k
                HUD.AddStatChange(label, old, v)
            end
        end
        for k, old in pairs(lastStats_) do
            if merged[k] == nil and math.abs(old) > 0.001 then
                local label = statLabels[k] or k
                HUD.AddStatChange(label, old, 0)
            end
        end
        lastStats_ = merged
        PlayerStats.OnEffectsChanged(merged)
    end,
    function(itemId)
        local playerPos = FPSController.GetPosition()
        local playerDir = FPSController.GetDirection()
        Pickup.SpawnFromInventory(playerPos, playerDir, itemId)
    end)

    -- 初始化 HUD
    HUD.Init(
        function() return playerHealth_:GetPercent() end,
        function() return EnemySpawner.GetWaveInfo() end,
        function() return FPSController.GetCamera() end,
        function() return playerHealth_:GetArmorPercent(), playerHealth_.maxArmor end,
        function() return Experience.GetLevel(), Experience.GetPercent() end,
        function() return BackpackController.GetSynergyList() end,
        function() return Pickup.GetNearestPickupInfo() end
    )

    -- 初始化受伤反馈（传入获取玩家 yaw 的函数）
    DamageOverlay.Init(function()
        local yaw, _ = FPSController.GetAngles()
        return yaw
    end)

    -- 初始化子弹轨迹
    BulletTrail.Init(scene_)

    -- 初始化死亡画面
    GameOverUI.Init(
        function() RestartGame() end,
        function() BackToMenu() end
    )

    -- 初始化开始菜单
    StartMenuUI.Init(
        function() StartGame() end,
        function() engine:Exit() end
    )
end

-- ============================================================================
-- 场景创建
-- ============================================================================

function CreateScene()
    scene_ = Scene()
    scene_:CreateComponent("Octree")
    scene_:CreateComponent("PhysicsWorld")
    scene_:CreateComponent("DebugRenderer")

    local lgFile = cache:GetResource("XMLFile", "LightGroup/Daytime.xml")
    if lgFile then
        scene_:InstantiateXML(lgFile:GetRoot(), Vector3.ZERO, Quaternion.IDENTITY)
        print("[Main] LightGroup/Daytime loaded")
    else
        CreateFallbackLighting()
    end

    Arena.Create(scene_)
end

function CreateFallbackLighting()
    local zoneNode = scene_:CreateChild("Zone")
    local zone = zoneNode:CreateComponent("Zone")
    zone.boundingBox = BoundingBox(Vector3(-1000, -1000, -1000), Vector3(1000, 1000, 1000))
    zone.ambientColor = Color(0.4, 0.4, 0.45)
    zone.fogColor = Color(0.6, 0.7, 0.8)
    zone.fogStart = 80.0
    zone.fogEnd = 300.0

    local lightNode = scene_:CreateChild("DirectionalLight")
    lightNode.direction = Vector3(0.5, -1.0, 0.7)
    local light = lightNode:CreateComponent("Light")
    light.lightType = LIGHT_DIRECTIONAL
    light.color = Color(0.9, 0.85, 0.8)
    light.castShadows = true
    light.shadowBias = BiasParameters(0.00025, 0.5)
    light.shadowCascade = CascadeParameters(10.0, 50.0, 200.0, 0.0, 0.8)
end

-- ============================================================================
-- 游戏流程控制
-- ============================================================================

--- 从菜单开始游戏
function StartGame()
    StartMenuUI.Hide()

    -- 恢复初始 Settings（清除上一局升级残留）
    RestoreSettings()

    -- 重置玩家状态
    playerHealth_:SetMaxHealth(Settings.Player.MaxHealth)
    playerHealth_:SetMaxArmor(Settings.Player.MaxArmor)
    playerHealth_:Reset()

    -- 重置各系统
    EnemyAI.Clear()
    Pickup.Clear()
    Experience.Clear()
    Experience.Init(
        scene_,
        function() return FPSController.GetPosition() end,
        function(newLevel)
            LevelUpUI.TriggerLevelUp()
        end
    )
    EnemySpawner.Init()
    CombatStats.Init()
    ScreenShake.Reset()
    BulletTrail.Clear()

    -- 用编辑器修改后的地图重建竞技场（如果有编辑过的地图数据）
    if editedMapData_ then
        Arena.CreateFromMapData(scene_, editedMapData_)
    end

    -- 重置玩家位置
    local playerNode = FPSController.GetPlayerNode()
    if playerNode then
        playerNode.position = Settings.Player.StartPos
    end

    -- 切换状态
    gameState_ = STATE_PLAYING
    scene_.timeScale = 1.0

    -- FPS 鼠标模式
    SampleInitMouseMode(MM_RELATIVE)

    print("[Main] Game Started!")
end

--- 玩家死亡处理
function OnPlayerDeath()
    gameState_ = STATE_DEAD
    scene_.timeScale = 0.0

    -- 获取统计数据
    local wave, kills = EnemySpawner.GetWaveInfo()
    local level = Experience.GetLevel()

    -- 显示死亡画面
    GameOverUI.Show(wave, kills, level)
end

--- 重新开始游戏
function RestartGame()
    GameOverUI.Hide()
    StartGame()
    print("[Main] Game Restarted!")
end

--- 进入编辑器模式
function EnterEditor()
    -- 暂停游戏（如果在游戏中）
    if gameState_ == STATE_PLAYING then
        EnemyAI.Clear()
        Pickup.Clear()
        BulletTrail.Clear()
    end

    -- 隐藏所有游戏 UI
    HUD.Shutdown()
    DamageOverlay.Shutdown()
    StartMenuUI.Shutdown()

    -- 隐藏玩家
    local playerNode = FPSController.GetPlayerNode()
    if playerNode then
        playerNode.enabled = false
    end

    gameState_ = STATE_EDITOR
    scene_.timeScale = 1.0

    -- 进入编辑器
    local gameVP = Viewport:new(scene_, FPSController.GetCamera())
    EditorMain.Enter(gameVP, function()
        -- 退出编辑器的回调
        ExitEditor()
    end)

    print("[Main] Entered editor mode")
end

--- 退出编辑器，返回菜单
function ExitEditor()
    -- 获取编辑器的地图数据（保存以便游戏使用）
    editedMapData_ = EditorMain.GetMapData()

    -- 恢复玩家
    local playerNode = FPSController.GetPlayerNode()
    if playerNode then
        playerNode.enabled = true
    end

    -- 恢复游戏视口
    renderer:SetViewport(0, Viewport:new(scene_, FPSController.GetCamera()))

    -- 用编辑器修改后的地图数据重建场景（同步修改到游戏）
    if editedMapData_ then
        Arena.CreateFromMapData(scene_, editedMapData_)
    else
        Arena.Create(scene_)
    end

    -- 回到菜单
    gameState_ = STATE_MENU
    scene_.timeScale = 1.0

    -- 重新初始化游戏 UI（因为被 Shutdown 了）
    HUD.Init(
        function() return playerHealth_:GetPercent() end,
        function() return EnemySpawner.GetWaveInfo() end,
        function() return FPSController.GetCamera() end,
        function() return playerHealth_:GetArmorPercent(), playerHealth_.maxArmor end,
        function() return Experience.GetLevel(), Experience.GetPercent() end,
        function() return BackpackController.GetSynergyList() end,
        function() return Pickup.GetNearestPickupInfo() end
    )
    DamageOverlay.Init(function()
        local yaw, _ = FPSController.GetAngles()
        return yaw
    end)
    StartMenuUI.Init(
        function() StartGame() end,
        function() engine:Exit() end
    )
    StartMenuUI.Show()

    -- 恢复鼠标
    input.mouseMode = MM_ABSOLUTE
    input.mouseVisible = true

    print("[Main] Exited editor mode, back to menu")
end

--- 返回主菜单
function BackToMenu()
    GameOverUI.Hide()

    -- 清理游戏状态
    EnemyAI.Clear()
    Pickup.Clear()
    Experience.Clear()
    BulletTrail.Clear()
    ScreenShake.Reset()

    -- 恢复 Settings
    RestoreSettings()

    -- 显示菜单
    gameState_ = STATE_MENU
    scene_.timeScale = 1.0
    StartMenuUI.Show()

    print("[Main] Back to Menu")
end

-- ============================================================================
-- 事件处理
-- ============================================================================

---@param eventType string
---@param eventData UpdateEventData
function HandleUpdate(eventType, eventData)
    local dt = eventData["TimeStep"]:GetFloat()

    -- ============================
    -- STATE_MENU：只更新菜单
    -- ============================
    if gameState_ == STATE_MENU then
        -- M 键进入编辑器
        if input:GetKeyPress(KEY_M) then
            EnterEditor()
            return
        end
        StartMenuUI.Update(dt)
        return
    end

    -- ============================
    -- STATE_EDITOR：编辑器逻辑
    -- ============================
    if gameState_ == STATE_EDITOR then
        EditorMain.Update(dt)
        return
    end

    -- ============================
    -- STATE_DEAD：只更新死亡画面
    -- ============================
    if gameState_ == STATE_DEAD then
        GameOverUI.Update(dt)
        return
    end

    -- ============================
    -- STATE_PLAYING：正常游戏逻辑
    -- ============================

    -- 受伤反馈更新（始终更新以衰减特效）
    DamageOverlay.Update(dt)

    -- 子弹轨迹更新
    BulletTrail.Update(dt)

    -- 升级UI 更新
    LevelUpUI.Update(dt)

    -- 经验球更新
    Experience.Update(dt)

    -- 背包 Tab 键检测
    BackpackController.Update(dt)

    -- 升级UI或背包打开时：暂停游戏控制
    if LevelUpUI.IsVisible() or BackpackController.IsOpen() then
        FPSController.ResetControls()
        return
    end

    -- 玩家移动
    FPSController.Update(dt)

    -- 射击
    local hitResult = Weapon.Update(dt)
    if hitResult then
        local hitNode = hitResult.node
        local enemyId = EnemyAI.FindEnemyIdByNode(hitNode)

        -- 生成子弹轨迹（无论是否命中敌人）
        local camNode = FPSController.GetCameraNode()
        if camNode then
            local muzzlePos = camNode.worldPosition + camNode.worldDirection * 0.5
            BulletTrail.Spawn(muzzlePos, hitResult.position)
        end

        if enemyId then
            local enemy = EnemyAI.GetEnemy(enemyId)
            if enemy then
                local combat = CombatStats.ProcessHit(
                    hitResult.damage, hitResult.position,
                    enemy.node, enemy.def
                )
                local killed = EnemyAI.DamageEnemy(enemyId, combat.damage)
                HUD.AddDamageNumber(
                    hitResult.position, combat.damage,
                    combat.isCrit, combat.isWeakpoint, killed
                )
                HitEffects.SpawnHitSparks(hitResult.position, hitResult.normal)
                HitEffects.PlaySound3D(hitResult.position, Settings.Audio.HitImpactSound, Settings.Audio.HitGain)
                ScreenShake.AddTrauma(Settings.ScreenShake.HitTrauma)
            end
        end
    end

    -- 更新敌人 AI
    EnemyAI.Update(dt)

    -- 更新刷怪器
    EnemySpawner.Update(dt)

    -- 更新掉落物
    Pickup.Update(dt)

    -- F 键手动拾取
    if input:GetKeyPress(Settings.Pickup.PickupKey) then
        local pickedId = Pickup.TryPickupNearest()
        if pickedId then
            HitEffects.PlaySound2D(Settings.Audio.PickupSound, Settings.Audio.PickupGain)
        end
    end
end

---@param eventType string
---@param eventData PostUpdateEventData
function HandlePostUpdate(eventType, eventData)
    local dt = eventData["TimeStep"]:GetFloat()

    -- 只在 PLAYING 状态下更新相机
    if gameState_ == STATE_EDITOR or gameState_ ~= STATE_PLAYING then return end

    if LevelUpUI.IsVisible() or BackpackController.IsOpen() then
        return
    end

    FPSController.PostUpdate(dt)
end
