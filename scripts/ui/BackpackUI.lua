-- ============================================================================
-- BackpackUI.lua - 背包 UI（纯 NanoVG 渲染 + 拖拽系统）
-- 6x6 网格，多格物品显示，拖拽移动/丢弃，悬停详情面板
-- ============================================================================

local Settings = require("config.Settings")
local ItemDatabase = require("inventory.ItemDatabase")

local BackpackUI = {}

-- 数据引用
---@type table GridInventory 实例
local inventory_ = nil

-- 布局常量
local CELL_SIZE = 56
local CELL_GAP = 3
local GRID_W = Settings.Backpack.GridWidth
local GRID_H = Settings.Backpack.GridHeight
local GRID_PIXEL_W = GRID_W * (CELL_SIZE + CELL_GAP) - CELL_GAP
local GRID_PIXEL_H = GRID_H * (CELL_SIZE + CELL_GAP) - CELL_GAP
local PANEL_PAD = 24
local TITLE_H = 40
local INFO_H = 30
local PANEL_W = GRID_PIXEL_W + PANEL_PAD * 2
local PANEL_H = TITLE_H + GRID_PIXEL_H + INFO_H + PANEL_PAD * 2

-- NanoVG 上下文
local vg_ = nil
local gridFont_ = -1

-- 显示状态
local visible_ = false

-- 悬停
local hoverItemId_ = nil
local hoverItemLevel_ = 0
local hoverMouseX_ = 0
local hoverMouseY_ = 0

-- 拖拽状态
local dragIndex_ = 0        -- 正在拖拽的物品索引（0 = 未拖拽）
local dragItemId_ = nil     -- 拖拽物品 ID
local dragStartX_ = 0       -- 拖拽起始鼠标位置
local dragStartY_ = 0
local dragOffsetX_ = 0      -- 鼠标与物品左上角偏移
local dragOffsetY_ = 0
local dragW_ = 0            -- 拖拽物品的网格宽高
local dragH_ = 0
local wasMouseDown_ = false -- 上一帧鼠标状态（用于检测释放）

-- 回调
local onDropOutside_ = nil  -- function(itemIndex) 拖出网格外丢弃

--- 初始化（创建 NanoVG 上下文和字体）
local function InitNVG()
    if vg_ then return end
    vg_ = nvgCreate(1)
    if vg_ then
        gridFont_ = nvgCreateFont(vg_, "grid", "Fonts/MiSans-Regular.ttf")
    end
end

--- 创建背包 UI
---@param inv table  GridInventory 实例
---@param onDropOutsideFn function|nil  拖出丢弃回调
function BackpackUI.Create(inv, onDropOutsideFn)
    inventory_ = inv
    onDropOutside_ = onDropOutsideFn

    InitNVG()

    if vg_ then
        SubscribeToEvent(vg_, "NanoVGRender", "HandleBackpackGridRender")
    end
end

--- 背包是否正在显示
---@return boolean
function BackpackUI.IsVisible()
    return visible_
end

--- 显示背包
function BackpackUI.Show()
    visible_ = true
end

--- 隐藏背包
function BackpackUI.Hide()
    visible_ = false
    hoverItemId_ = nil
    -- 取消拖拽
    dragIndex_ = 0
    dragItemId_ = nil
    wasMouseDown_ = false
end

--- 是否已创建
---@return boolean
function BackpackUI.IsCreated()
    return vg_ ~= nil
end

--- 清理
function BackpackUI.Shutdown()
    if vg_ then
        nvgDelete(vg_)
        vg_ = nil
    end
end

-- ============================================================================
-- NanoVG 绘制辅助
-- ============================================================================

--- 绘制等级星标
local function DrawLevelStars(x, y, level)
    if gridFont_ == -1 or level < 1 then return end
    nvgFontFaceId(vg_, gridFont_)
    nvgFontSize(vg_, 10)
    nvgTextAlign(vg_, NVG_ALIGN_LEFT + NVG_ALIGN_TOP)
    for i = 1, math.min(level, 5) do
        nvgFillColor(vg_, nvgRGBA(255, 220, 60, 240))
        nvgText(vg_, x + (i - 1) * 10 + 3, y + 3, "★", nil)
    end
end

--- 绘制标签徽章
local function DrawTagBadges(x, y, tags)
    if gridFont_ == -1 or tags == nil or #tags == 0 then return end
    nvgFontFaceId(vg_, gridFont_)
    nvgFontSize(vg_, 11)
    nvgTextAlign(vg_, NVG_ALIGN_RIGHT + NVG_ALIGN_TOP)
    for i = 1, math.min(#tags, 2) do
        local icon = ItemDatabase.TagIcons[tags[i]] or "?"
        nvgFillColor(vg_, nvgRGBA(255, 255, 255, 200))
        nvgText(vg_, x - 3, y + 3 + (i - 1) * 13, icon, nil)
    end
end

--- 绘制已放置的物品（通用函数，可指定偏移位置和透明度）
local function DrawItemAt(x, y, pw, ph, def, level, isHover, alpha)
    alpha = alpha or 255
    local rc = ItemDatabase.GetRarityColor(def.rarity)
    local aFactor = alpha / 255

    -- 物品背景
    nvgBeginPath(vg_)
    nvgRoundedRect(vg_, x, y, pw, ph, 6)
    if isHover then
        nvgFillColor(vg_, nvgRGBA(rc[1], rc[2], rc[3], math.floor(100 * aFactor)))
    else
        nvgFillColor(vg_, nvgRGBA(rc[1], rc[2], rc[3], math.floor(55 * aFactor)))
    end
    nvgFill(vg_)

    -- 顶部稀有度渐变条
    local topBar = nvgLinearGradient(vg_, x, y, x + pw, y,
        nvgRGBA(rc[1], rc[2], rc[3], math.floor((isHover and 220 or 160) * aFactor)),
        nvgRGBA(rc[1], rc[2], rc[3], 0))
    nvgBeginPath(vg_)
    nvgRect(vg_, x, y, pw, 3)
    nvgFillPaint(vg_, topBar)
    nvgFill(vg_)

    -- 边框
    nvgBeginPath(vg_)
    nvgRoundedRect(vg_, x + 0.5, y + 0.5, pw - 1, ph - 1, 6)
    nvgStrokeColor(vg_, nvgRGBA(rc[1], rc[2], rc[3], math.floor((isHover and 240 or 160) * aFactor)))
    nvgStrokeWidth(vg_, isHover and 2.0 or 1.0)
    nvgStroke(vg_)

    -- 等级星标
    DrawLevelStars(x, y, level)

    -- 标签徽章
    DrawTagBadges(x + pw, y, def.tags)

    -- Emoji 图标
    if gridFont_ ~= -1 then
        nvgFontFaceId(vg_, gridFont_)
        local iconSize = math.min(pw, ph) * 0.5
        nvgFontSize(vg_, iconSize)
        nvgTextAlign(vg_, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        nvgFillColor(vg_, nvgRGBA(255, 255, 255, math.floor(250 * aFactor)))
        nvgText(vg_, x + pw * 0.5, y + ph * 0.4, def.icon, nil)

        -- 物品名称
        nvgFontSize(vg_, 11)
        nvgTextAlign(vg_, NVG_ALIGN_CENTER + NVG_ALIGN_BOTTOM)
        nvgFillColor(vg_, nvgRGBA(230, 230, 240, math.floor(230 * aFactor)))
        nvgText(vg_, x + pw * 0.5, y + ph - 3, def.name, nil)
    end
end

--- 绘制已放置的物品（网格定位版）
local function DrawPlacedItem(gridX, gridY, placed, def, isHover)
    local x = gridX + (placed.col - 1) * (CELL_SIZE + CELL_GAP)
    local y = gridY + (placed.row - 1) * (CELL_SIZE + CELL_GAP)
    local pw = placed.w * (CELL_SIZE + CELL_GAP) - CELL_GAP
    local ph = placed.h * (CELL_SIZE + CELL_GAP) - CELL_GAP
    local level = placed.level or 1

    DrawItemAt(x, y, pw, ph, def, level, isHover, 255)
end

--- 效果名称中文映射
local STAT_LABELS = {
    damage = "伤害", fireRate = "射速", magSize = "弹夹",
    reloadTime = "换弹", spread = "散布",
    walkSpeed = "移速", sprintSpeed = "冲刺",
    maxHealth = "生命", maxArmor = "护甲",
    critRate = "暴击率", critDamage = "暴击伤害",
    weakpointMultiplier = "弱点倍率",
    burnChance = "燃烧概率", freezeChance = "冰冻概率",
    explosionChance = "爆炸概率",
    expBonus = "经验加成", pickupRange = "拾取范围",
}

--- 绘制悬停详情面板
local function DrawHoverTooltip(sw, sh)
    if hoverItemId_ == nil or gridFont_ == -1 then return end

    local def = ItemDatabase.Get(hoverItemId_)
    if def == nil then return end

    local level = hoverItemLevel_ or 1
    local rc = ItemDatabase.GetRarityColor(def.rarity)
    local rarityName = ItemDatabase.RarityNames[def.rarity] or "?"
    local catName = ItemDatabase.CategoryNames[def.category] or "?"

    local effects = ItemDatabase.GetEffectsAtLevel(def.id, level)
    local effectCount = 0
    for _ in pairs(effects) do effectCount = effectCount + 1 end

    local tipW = 220
    local tipH = 100 + effectCount * 18 + (def.tags and #def.tags > 0 and 24 or 0)
    local tipX = hoverMouseX_ + 18
    local tipY = hoverMouseY_ - 10

    if tipX + tipW > sw - 10 then tipX = hoverMouseX_ - tipW - 12 end
    if tipY + tipH > sh - 10 then tipY = sh - tipH - 10 end
    if tipY < 10 then tipY = 10 end

    -- 阴影
    local shadow = nvgBoxGradient(vg_, tipX, tipY + 2, tipW, tipH, 8, 12,
        nvgRGBA(0, 0, 0, 160), nvgRGBA(0, 0, 0, 0))
    nvgBeginPath(vg_)
    nvgRect(vg_, tipX - 10, tipY - 6, tipW + 20, tipH + 20)
    nvgFillPaint(vg_, shadow)
    nvgFill(vg_)

    -- 背景
    nvgBeginPath(vg_)
    nvgRoundedRect(vg_, tipX, tipY, tipW, tipH, 10)
    nvgFillColor(vg_, nvgRGBA(18, 20, 30, 245))
    nvgFill(vg_)

    -- 边框
    nvgBeginPath(vg_)
    nvgRoundedRect(vg_, tipX + 0.5, tipY + 0.5, tipW - 1, tipH - 1, 10)
    nvgStrokeColor(vg_, nvgRGBA(rc[1], rc[2], rc[3], 200))
    nvgStrokeWidth(vg_, 1.5)
    nvgStroke(vg_)

    nvgFontFaceId(vg_, gridFont_)

    -- 名称
    nvgFontSize(vg_, 17)
    nvgTextAlign(vg_, NVG_ALIGN_LEFT + NVG_ALIGN_TOP)
    nvgFillColor(vg_, nvgRGBA(rc[1], rc[2], rc[3], 255))
    nvgText(vg_, tipX + 14, tipY + 12, def.icon .. " " .. def.name, nil)

    -- 稀有度 + 类别
    nvgFontSize(vg_, 12)
    nvgFillColor(vg_, nvgRGBA(160, 165, 185, 200))
    nvgText(vg_, tipX + 14, tipY + 35, rarityName .. " · " .. catName, nil)

    -- 等级
    nvgFontSize(vg_, 12)
    nvgFillColor(vg_, nvgRGBA(255, 220, 60, 220))
    local starStr = ""
    for _ = 1, level do starStr = starStr .. "★" end
    nvgText(vg_, tipX + 14, tipY + 52, "等级 " .. level .. " " .. starStr, nil)

    -- 分隔线
    nvgBeginPath(vg_)
    nvgMoveTo(vg_, tipX + 14, tipY + 72)
    nvgLineTo(vg_, tipX + tipW - 14, tipY + 72)
    nvgStrokeColor(vg_, nvgRGBA(80, 85, 110, 100))
    nvgStrokeWidth(vg_, 1)
    nvgStroke(vg_)

    -- 效果
    local lineY = tipY + 80
    nvgFontSize(vg_, 13)
    for stat, val in pairs(effects) do
        local sign = val >= 0 and "+" or ""
        local valStr
        if math.abs(val) < 1 then
            valStr = sign .. string.format("%.0f%%", val * 100)
        else
            valStr = sign .. string.format("%.1f", val)
        end
        local label = STAT_LABELS[stat] or stat

        nvgFillColor(vg_, nvgRGBA(160, 210, 255, 230))
        nvgTextAlign(vg_, NVG_ALIGN_LEFT + NVG_ALIGN_TOP)
        nvgText(vg_, tipX + 14, lineY, label .. "  ", nil)
        local labelW = nvgTextBounds(vg_, 0, 0, label .. "  ", nil)
        if val >= 0 then
            nvgFillColor(vg_, nvgRGBA(80, 255, 140, 240))
        else
            nvgFillColor(vg_, nvgRGBA(255, 100, 80, 240))
        end
        nvgText(vg_, tipX + 14 + labelW, lineY, valStr, nil)
        lineY = lineY + 18
    end

    -- 标签
    if def.tags and #def.tags > 0 then
        local tagStr = ""
        for _, t in ipairs(def.tags) do
            local icon = ItemDatabase.TagIcons[t] or ""
            tagStr = tagStr .. icon .. t .. "  "
        end
        nvgFontSize(vg_, 12)
        nvgTextAlign(vg_, NVG_ALIGN_LEFT + NVG_ALIGN_BOTTOM)
        nvgFillColor(vg_, nvgRGBA(200, 180, 255, 200))
        nvgText(vg_, tipX + 14, tipY + tipH - 8, tagStr, nil)
    end
end

--- 计算网格区域左上角坐标
local function CalcGridOrigin(sw, sh)
    local panelX = (sw - PANEL_W) * 0.5
    local panelY = (sh - PANEL_H) * 0.5
    local gridX = panelX + PANEL_PAD
    local gridY = panelY + PANEL_PAD + TITLE_H
    return gridX, gridY, panelX, panelY
end

--- 鼠标位置转网格行列
local function MouseToGridCell(mx, my, gridX, gridY)
    local col = math.floor((mx - gridX) / (CELL_SIZE + CELL_GAP)) + 1
    local row = math.floor((my - gridY) / (CELL_SIZE + CELL_GAP)) + 1
    return row, col
end

--- 检查点是否在网格区域内
local function IsInGrid(mx, my, gridX, gridY)
    return mx >= gridX and mx <= gridX + GRID_PIXEL_W
       and my >= gridY and my <= gridY + GRID_PIXEL_H
end

-- ============================================================================
-- NanoVG 主渲染函数
-- ============================================================================

function HandleBackpackGridRender(eventType, eventData)
    if vg_ == nil or inventory_ == nil then return end
    if not visible_ then return end

    local g = GetGraphics()
    local w = g:GetWidth()
    local h = g:GetHeight()
    local dpr = g:GetDPR()

    nvgBeginFrame(vg_, w / dpr, h / dpr, dpr)

    local sw = w / dpr
    local sh = h / dpr

    -- 鼠标位置
    local mx = input:GetMousePosition().x / dpr
    local my = input:GetMousePosition().y / dpr
    hoverMouseX_ = mx
    hoverMouseY_ = my

    local mouseDown = input:GetMouseButtonDown(MOUSEB_LEFT)
    local mouseJustPressed = input:GetMouseButtonPress(MOUSEB_LEFT)
    local mouseJustReleased = (wasMouseDown_ and not mouseDown)

    local gridX, gridY, panelX, panelY = CalcGridOrigin(sw, sh)

    -- ==========================================
    -- 1. 全屏半透明遮罩
    -- ==========================================
    nvgBeginPath(vg_)
    nvgRect(vg_, 0, 0, sw, sh)
    nvgFillColor(vg_, nvgRGBA(0, 0, 0, 150))
    nvgFill(vg_)

    -- ==========================================
    -- 2. 居中面板背景
    -- ==========================================
    local panelShadow = nvgBoxGradient(vg_, panelX, panelY + 4, PANEL_W, PANEL_H, 14, 20,
        nvgRGBA(0, 0, 0, 140), nvgRGBA(0, 0, 0, 0))
    nvgBeginPath(vg_)
    nvgRect(vg_, panelX - 20, panelY - 10, PANEL_W + 40, PANEL_H + 30)
    nvgFillPaint(vg_, panelShadow)
    nvgFill(vg_)

    nvgBeginPath(vg_)
    nvgRoundedRect(vg_, panelX, panelY, PANEL_W, PANEL_H, 14)
    nvgFillColor(vg_, nvgRGBA(22, 25, 36, 248))
    nvgFill(vg_)

    nvgBeginPath(vg_)
    nvgRoundedRect(vg_, panelX + 0.5, panelY + 0.5, PANEL_W - 1, PANEL_H - 1, 14)
    nvgStrokeColor(vg_, nvgRGBA(60, 65, 90, 160))
    nvgStrokeWidth(vg_, 1)
    nvgStroke(vg_)

    -- ==========================================
    -- 3. 标题
    -- ==========================================
    if gridFont_ ~= -1 then
        nvgFontFaceId(vg_, gridFont_)
        nvgFontSize(vg_, 22)
        nvgTextAlign(vg_, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        nvgFillColor(vg_, nvgRGBA(255, 255, 255, 235))
        nvgText(vg_, panelX + PANEL_W * 0.5, panelY + PANEL_PAD + TITLE_H * 0.5 - 4, "🎒 背包", nil)

        local count = inventory_:GetItemCount()
        nvgFontSize(vg_, 13)
        nvgFillColor(vg_, nvgRGBA(160, 165, 185, 180))
        nvgText(vg_, panelX + PANEL_W * 0.5, panelY + PANEL_PAD + TITLE_H * 0.5 + 16,
            count .. " 件物品", nil)
    end

    -- ==========================================
    -- 4. 网格区域
    -- ==========================================
    nvgBeginPath(vg_)
    nvgRoundedRect(vg_, gridX - 4, gridY - 4, GRID_PIXEL_W + 8, GRID_PIXEL_H + 8, 8)
    nvgFillColor(vg_, nvgRGBA(12, 14, 20, 200))
    nvgFill(vg_)

    -- 悬停格子
    local hoverRow, hoverCol = MouseToGridCell(mx, my, gridX, gridY)
    local hoverIdx = 0
    if hoverCol >= 1 and hoverCol <= GRID_W and hoverRow >= 1 and hoverRow <= GRID_H then
        hoverIdx = inventory_:GetCellItem(hoverRow, hoverCol)
    end

    -- 绘制空格
    for r = 1, GRID_H do
        for c = 1, GRID_W do
            local cx = gridX + (c - 1) * (CELL_SIZE + CELL_GAP)
            local cy = gridY + (r - 1) * (CELL_SIZE + CELL_GAP)

            nvgBeginPath(vg_)
            nvgRoundedRect(vg_, cx, cy, CELL_SIZE, CELL_SIZE, 4)
            nvgFillColor(vg_, nvgRGBA(32, 36, 48, 255))
            nvgFill(vg_)

            nvgBeginPath(vg_)
            nvgRoundedRect(vg_, cx + 0.5, cy + 0.5, CELL_SIZE - 1, CELL_SIZE - 1, 4)
            nvgStrokeColor(vg_, nvgRGBA(50, 55, 72, 100))
            nvgStrokeWidth(vg_, 0.5)
            nvgStroke(vg_)
        end
    end

    -- ==========================================
    -- 5. 绘制已放置的物品（拖拽中的物品半透明显示原位）
    -- ==========================================
    hoverItemId_ = nil
    hoverItemLevel_ = 0
    local items = inventory_:GetAllItems()
    for _, placed in ipairs(items) do
        local def = ItemDatabase.Get(placed.itemId)
        if def then
            local isDragging = (placed.index == dragIndex_)
            if isDragging then
                -- 拖拽中：原位半透明虚影
                local x = gridX + (placed.col - 1) * (CELL_SIZE + CELL_GAP)
                local y = gridY + (placed.row - 1) * (CELL_SIZE + CELL_GAP)
                local pw = placed.w * (CELL_SIZE + CELL_GAP) - CELL_GAP
                local ph = placed.h * (CELL_SIZE + CELL_GAP) - CELL_GAP
                DrawItemAt(x, y, pw, ph, def, placed.level or 1, false, 80)
            else
                local isHover = (hoverIdx > 0 and placed.index == hoverIdx and dragIndex_ == 0)
                DrawPlacedItem(gridX, gridY, placed, def, isHover)
                if isHover then
                    hoverItemId_ = placed.itemId
                    hoverItemLevel_ = placed.level or 1
                end
            end
        end
    end

    -- ==========================================
    -- 6. 拖拽逻辑
    -- ==========================================

    -- 开始拖拽（鼠标按下在物品上）
    if mouseJustPressed and hoverIdx > 0 and dragIndex_ == 0 then
        local item = inventory_:GetItem(hoverIdx)
        if item then
            dragIndex_ = hoverIdx
            dragItemId_ = item.itemId
            dragW_ = item.w
            dragH_ = item.h
            -- 计算鼠标与物品左上角的偏移
            local itemX = gridX + (item.col - 1) * (CELL_SIZE + CELL_GAP)
            local itemY = gridY + (item.row - 1) * (CELL_SIZE + CELL_GAP)
            dragOffsetX_ = mx - itemX
            dragOffsetY_ = my - itemY
            dragStartX_ = mx
            dragStartY_ = my
        end
    end

    -- 拖拽中：绘制拖拽预览
    if dragIndex_ > 0 and dragItemId_ then
        local def = ItemDatabase.Get(dragItemId_)
        if def then
            local pw = dragW_ * (CELL_SIZE + CELL_GAP) - CELL_GAP
            local ph = dragH_ * (CELL_SIZE + CELL_GAP) - CELL_GAP
            local drawX = mx - dragOffsetX_
            local drawY = my - dragOffsetY_

            -- 网格吸附预览（如果鼠标在网格内）
            local inGrid = IsInGrid(mx, my, gridX, gridY)
            if inGrid then
                -- 计算吸附位置
                local snapCol = math.floor((drawX - gridX + (CELL_SIZE + CELL_GAP) * 0.5) / (CELL_SIZE + CELL_GAP)) + 1
                local snapRow = math.floor((drawY - gridY + (CELL_SIZE + CELL_GAP) * 0.5) / (CELL_SIZE + CELL_GAP)) + 1
                snapCol = math.max(1, math.min(snapCol, GRID_W - dragW_ + 1))
                snapRow = math.max(1, math.min(snapRow, GRID_H - dragH_ + 1))

                local canPlace = inventory_:CanPlace(snapRow, snapCol, dragW_, dragH_, dragIndex_)

                -- 绘制吸附预览框
                local previewX = gridX + (snapCol - 1) * (CELL_SIZE + CELL_GAP)
                local previewY = gridY + (snapRow - 1) * (CELL_SIZE + CELL_GAP)
                nvgBeginPath(vg_)
                nvgRoundedRect(vg_, previewX, previewY, pw, ph, 6)
                if canPlace then
                    nvgStrokeColor(vg_, nvgRGBA(80, 255, 120, 200))
                else
                    nvgStrokeColor(vg_, nvgRGBA(255, 80, 80, 200))
                end
                nvgStrokeWidth(vg_, 2)
                nvgStroke(vg_)
                -- 半透明填充
                nvgBeginPath(vg_)
                nvgRoundedRect(vg_, previewX, previewY, pw, ph, 6)
                if canPlace then
                    nvgFillColor(vg_, nvgRGBA(80, 255, 120, 30))
                else
                    nvgFillColor(vg_, nvgRGBA(255, 80, 80, 30))
                end
                nvgFill(vg_)
            end

            -- 绘制跟随鼠标的物品（略透明）
            local item = inventory_:GetItem(dragIndex_)
            local level = item and (item.level or 1) or 1
            DrawItemAt(drawX, drawY, pw, ph, def, level, true, 200)

            -- 不在网格内时显示丢弃提示
            if not inGrid and gridFont_ ~= -1 then
                nvgFontFaceId(vg_, gridFont_)
                nvgFontSize(vg_, 14)
                nvgTextAlign(vg_, NVG_ALIGN_CENTER + NVG_ALIGN_TOP)
                nvgFillColor(vg_, nvgRGBA(255, 100, 80, 220))
                nvgText(vg_, drawX + pw * 0.5, drawY + ph + 6, "松开丢弃", nil)
            end
        end
    end

    -- 释放鼠标：完成拖拽
    if mouseJustReleased and dragIndex_ > 0 then
        local inGrid = IsInGrid(mx, my, gridX, gridY)
        if inGrid then
            -- 计算目标网格位置
            local drawX = mx - dragOffsetX_
            local drawY = my - dragOffsetY_
            local snapCol = math.floor((drawX - gridX + (CELL_SIZE + CELL_GAP) * 0.5) / (CELL_SIZE + CELL_GAP)) + 1
            local snapRow = math.floor((drawY - gridY + (CELL_SIZE + CELL_GAP) * 0.5) / (CELL_SIZE + CELL_GAP)) + 1
            snapCol = math.max(1, math.min(snapCol, GRID_W - dragW_ + 1))
            snapRow = math.max(1, math.min(snapRow, GRID_H - dragH_ + 1))

            -- 尝试移动
            local moved = inventory_:MoveItem(dragIndex_, snapRow, snapCol)
            if not moved then
                print("[BackpackUI] Cannot place here, item stays")
            end
        else
            -- 拖出网格 → 丢弃
            if onDropOutside_ then
                onDropOutside_(dragIndex_)
            end
        end

        -- 重置拖拽状态
        dragIndex_ = 0
        dragItemId_ = nil
    end

    wasMouseDown_ = mouseDown

    -- ==========================================
    -- 7. 底部提示
    -- ==========================================
    if gridFont_ ~= -1 then
        nvgFontFaceId(vg_, gridFont_)
        nvgFontSize(vg_, 12)
        nvgTextAlign(vg_, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        nvgFillColor(vg_, nvgRGBA(120, 125, 145, 160))
        local infoY = gridY + GRID_PIXEL_H + INFO_H * 0.5 + 4
        nvgText(vg_, panelX + PANEL_W * 0.5, infoY, "拖拽移动  |  拖出丢弃  |  Tab 关闭", nil)
    end

    -- ==========================================
    -- 8. 悬停详情（最后绘制，不在拖拽时显示）
    -- ==========================================
    if dragIndex_ == 0 then
        DrawHoverTooltip(sw, sh)
    end

    nvgEndFrame(vg_)
end

return BackpackUI
