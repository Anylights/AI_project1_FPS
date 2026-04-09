-- ============================================================================
-- MapSerializer.lua - 地图 JSON 序列化/反序列化
-- 负责地图数据的保存、加载、格式定义
-- ============================================================================

local MapSerializer = {}

-- ============================================================================
-- 地图数据格式定义
-- ============================================================================
-- mapData = {
--     version = 1,
--     name = "my_map",
--     arenaSize = 50,
--     objects = {
--         { type="cover", pos={x,y,z}, size={x,y,z}, color={r,g,b}, metallic=0, roughness=0.8 },
--         { type="pillar", pos={x,y,z}, radius=0.6, height=3.0, color={r,g,b}, ... },
--         { type="lwall", pos={x,y,z}, armLen=3.0, wallH=2.0, thickness=0.5, rotY=0, color={r,g,b}, ... },
--         { type="ramp", pos={x,y,z}, length=3.0, width=2.5, height=2.0, rotY=90, color={r,g,b}, ... },
--         { type="floor", pos={x,y,z}, size={x,y,z}, color={r,g,b}, ... },
--         { type="wall", pos={x,y,z}, size={x,y,z}, color={r,g,b}, ... },
--     },
--     spawnPoints = { {x,y,z}, ... },
--     supplyPositions = { {x,y,z}, ... },
-- }
-- ============================================================================

local MAP_VERSION = 1
local MAP_DIR = "maps"

-- ============================================================================
-- Vector3 <-> table 转换
-- ============================================================================

--- Vector3 转 {x,y,z} 表
---@param v Vector3
---@return table
function MapSerializer.Vec3ToTable(v)
    return { x = v.x, y = v.y, z = v.z }
end

--- {x,y,z} 表转 Vector3
---@param t table
---@return Vector3
function MapSerializer.TableToVec3(t)
    return Vector3(t.x or 0, t.y or 0, t.z or 0)
end

--- Color 转 {r,g,b} 表
---@param c Color
---@return table
function MapSerializer.ColorToTable(c)
    return { r = c.r, g = c.g, b = c.b }
end

--- {r,g,b} 表转 Color
---@param t table
---@return Color
function MapSerializer.TableToColor(t)
    return Color(t.r or 0.5, t.g or 0.5, t.b or 0.5)
end

-- ============================================================================
-- 创建默认地图数据（从当前 Arena 导出）
-- ============================================================================

--- 创建空白地图数据
---@param name string|nil
---@return table
function MapSerializer.CreateEmpty(name)
    return {
        version = MAP_VERSION,
        name = name or "untitled",
        arenaSize = 50,
        objects = {},
        spawnPoints = {
            { x = -21, y = 1, z = -21 },
            { x = 21, y = 1, z = -21 },
            { x = -21, y = 1, z = 21 },
            { x = 21, y = 1, z = 21 },
            { x = 0, y = 1, z = 23 },
            { x = 0, y = 1, z = -23 },
            { x = 23, y = 1, z = 0 },
            { x = -23, y = 1, z = 0 },
        },
        supplyPositions = {
            { x = 0, y = 0.5, z = 0 },
        },
    }
end

-- ============================================================================
-- 对象模板（每种类型的默认参数）
-- ============================================================================

MapSerializer.ObjectTemplates = {
    cover = {
        type = "cover",
        pos = { x = 0, y = 0, z = 0 },
        size = { x = 2, y = 1.3, z = 1 },
        color = { r = 0.25, g = 0.30, b = 0.35 },
        metallic = 0.1,
        roughness = 0.7,
    },
    pillar = {
        type = "pillar",
        pos = { x = 0, y = 0, z = 0 },
        radius = 0.6,
        height = 3.0,
        color = { r = 0.6, g = 0.55, b = 0.45 },
        metallic = 0.2,
        roughness = 0.6,
    },
    lwall = {
        type = "lwall",
        pos = { x = 0, y = 0, z = 0 },
        armLen = 3.0,
        wallH = 2.0,
        thickness = 0.5,
        rotY = 0,
        color = { r = 0.35, g = 0.30, b = 0.38 },
        metallic = 0.1,
        roughness = 0.7,
    },
    ramp = {
        type = "ramp",
        pos = { x = 0, y = 0, z = 0 },
        length = 3.0,
        width = 2.5,
        height = 2.0,
        rotY = 0,
        color = { r = 0.45, g = 0.40, b = 0.32 },
        metallic = 0.05,
        roughness = 0.8,
    },
    floor = {
        type = "floor",
        pos = { x = 0, y = 0, z = 0 },
        size = { x = 5, y = 0.5, z = 5 },
        color = { r = 0.4, g = 0.35, b = 0.30 },
        metallic = 0.1,
        roughness = 0.75,
    },
    wall = {
        type = "wall",
        pos = { x = 0, y = 0, z = 0 },
        size = { x = 5, y = 3.5, z = 0.5 },
        color = { r = 0.55, g = 0.55, b = 0.50 },
        metallic = 0.0,
        roughness = 0.85,
    },
}

--- 创建新对象数据（从模板深拷贝）
---@param objType string
---@return table|nil
function MapSerializer.CreateObject(objType)
    local tmpl = MapSerializer.ObjectTemplates[objType]
    if not tmpl then return nil end
    -- 深拷贝
    local obj = {}
    for k, v in pairs(tmpl) do
        if type(v) == "table" then
            obj[k] = {}
            for k2, v2 in pairs(v) do
                obj[k][k2] = v2
            end
        else
            obj[k] = v
        end
    end
    return obj
end

-- ============================================================================
-- 文件 I/O
-- ============================================================================

--- 确保地图目录存在
function MapSerializer.EnsureDir()
    fileSystem:CreateDir(MAP_DIR)
end

--- 保存地图到 JSON 文件
---@param mapData table
---@param filename string|nil  不含路径，如 "my_map.json"
---@return boolean, string  成功与否, 消息
function MapSerializer.Save(mapData, filename)
    MapSerializer.EnsureDir()
    filename = filename or (mapData.name or "untitled") .. ".json"
    local path = MAP_DIR .. "/" .. filename

    mapData.version = MAP_VERSION

    local ok, jsonStr = pcall(cjson.encode, mapData)
    if not ok then
        return false, "JSON encode failed: " .. tostring(jsonStr)
    end

    local file = File(path, FILE_WRITE)
    if not file:IsOpen() then
        return false, "Cannot write file: " .. path
    end
    file:WriteString(jsonStr)
    file:Close()

    print("[MapSerializer] Saved: " .. path)
    return true, path
end

--- 从 JSON 文件加载地图
---@param filename string  不含路径，如 "my_map.json"
---@return table|nil, string  mapData 或 nil, 消息
function MapSerializer.Load(filename)
    local path = MAP_DIR .. "/" .. filename

    if not fileSystem:FileExists(path) then
        return nil, "File not found: " .. path
    end

    local file = File(path, FILE_READ)
    if not file:IsOpen() then
        return nil, "Cannot open file: " .. path
    end
    local str = file:ReadString()
    file:Close()

    local ok, data = pcall(cjson.decode, str)
    if not ok then
        return nil, "JSON decode failed: " .. tostring(data)
    end

    -- 版本兼容
    if not data.version then
        data.version = 1
    end

    print("[MapSerializer] Loaded: " .. path)
    return data, "OK"
end

--- 列出所有保存的地图
---@return string[]
function MapSerializer.ListMaps()
    MapSerializer.EnsureDir()
    local files = fileSystem:ScanDir(MAP_DIR .. "/", "*.json", SCAN_FILES, false)
    return files or {}
end

--- 删除地图文件
---@param filename string
---@return boolean
function MapSerializer.Delete(filename)
    local path = MAP_DIR .. "/" .. filename
    if fileSystem:FileExists(path) then
        -- 通过写空文件来"删除"（沙箱不支持 os.remove）
        local file = File(path, FILE_WRITE)
        if file:IsOpen() then
            file:WriteString("")
            file:Close()
            print("[MapSerializer] Deleted: " .. path)
            return true
        end
    end
    return false
end

return MapSerializer
