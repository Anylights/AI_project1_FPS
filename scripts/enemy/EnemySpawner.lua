-- ============================================================================
-- EnemySpawner.lua - 波次刷怪管理器
-- ============================================================================

local Settings = require("config.Settings")
local EnemyAI = require("enemy.EnemyAI")
local EnemyDatabase = require("enemy.EnemyDatabase")
local Arena = require("world.Arena")
local S = Settings.Spawner

local EnemySpawner = {}

local waveNumber_ = 0
local waveTimer_ = 0
local killCount_ = 0
local waveActive_ = false

--- 初始化刷怪器
function EnemySpawner.Init()
    waveNumber_ = 0
    waveTimer_ = 2.0   -- 首波延迟 2 秒
    killCount_ = 0
    waveActive_ = false
    print("[Spawner] Initialized")
end

--- 每帧更新
---@param dt number
function EnemySpawner.Update(dt)
    -- 等待间隔
    if not waveActive_ then
        waveTimer_ = waveTimer_ - dt
        if waveTimer_ <= 0 then
            EnemySpawner.StartWave()
        end
        return
    end

    -- 检查当前波次是否清完
    local alive = EnemyAI.GetAliveCount()
    if alive <= 0 then
        waveActive_ = false
        waveTimer_ = S.WaveInterval
        print("[Spawner] Wave " .. waveNumber_ .. " cleared!")
    end
end

--- 按波次获取可用敌人池（渐进解锁）
---@param wave number
---@return string[]
local function GetAvailableTypes(wave)
    -- 基础类型始终可用
    local types = { "rusher", "gunner", "bomber" }
    if wave >= 2 then types[#types + 1] = "tank" end
    if wave >= 3 then types[#types + 1] = "hound" end
    if wave >= 4 then types[#types + 1] = "ice_gunner" end
    if wave >= 5 then types[#types + 1] = "shielder" end
    if wave >= 6 then types[#types + 1] = "engineer" end
    return types
end

--- 开始一波
function EnemySpawner.StartWave()
    waveNumber_ = waveNumber_ + 1
    waveActive_ = true

    local count = math.min(S.InitialWaveSize + (waveNumber_ - 1) * S.WaveGrowth, S.MaxEnemies)
    local availableTypes = GetAvailableTypes(waveNumber_)

    print("[Spawner] Starting wave " .. waveNumber_ .. " with " .. count .. " enemies (" .. #availableTypes .. " types)")

    for i = 1, count do
        local typeId = availableTypes[math.random(1, #availableTypes)]
        local pos = Arena.GetRandomSpawnPoint()
        -- 添加小随机偏移避免重叠
        pos = Vector3(
            pos.x + math.random() * 4 - 2,
            pos.y,
            pos.z + math.random() * 4 - 2
        )
        EnemyAI.Spawn(typeId, pos)
    end
end

--- 记录击杀
function EnemySpawner.AddKill()
    killCount_ = killCount_ + 1
end

--- 获取波次信息
---@return number wave, number kills
function EnemySpawner.GetWaveInfo()
    return waveNumber_, killCount_
end

--- 获取当前波次
---@return number
function EnemySpawner.GetWave()
    return waveNumber_
end

return EnemySpawner
