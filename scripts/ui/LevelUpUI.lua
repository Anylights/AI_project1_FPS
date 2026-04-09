-- ============================================================================
-- LevelUpUI.lua - 三选一升级界面（美化版，NanoVG）
-- 入场动画、分类图标、悬停光效、更大卡片
-- ============================================================================

local Settings = require("config.Settings")

local LevelUpUI = {}

---@type userdata NanoVG context
local vg_ = nil
local font_ = -1

local visible_ = false
local pendingLevels_ = 0
local choices_ = {}
local hoverIndex_ = 0

-- 动画
local showTime_ = 0       -- 显示后经过的时间
local ANIM_DURATION = 0.35 -- 入场动画时长

-- 回调
local onChoose_ = nil
local onShow_ = nil
local onHide_ = nil

-- ============================================================================
-- 升级卡池
-- ============================================================================

---@class LevelUpCard
---@field name string
---@field desc string
---@field category string
---@field icon string
---@field stat string
---@field bonus string
---@field value number
---@field extraStat string|nil
---@field extraValue number|nil

local CARD_POOL = {
    {
        name = "肌肉记忆", desc = "武器伤害 +15%", category = "weapon", icon = "💪",
        stat = "damage", bonus = "multiply", value = 0.15,
    },
    {
        name = "战术换弹", desc = "装填速度 +25%", category = "weapon", icon = "🔄",
        stat = "reloadTime", bonus = "multiply", value = -0.25,
    },
    {
        name = "快步推进", desc = "移速 +12%", category = "survival", icon = "👟",
        stat = "walkSpeed", bonus = "multiply", value = 0.12,
    },
    {
        name = "精准校正", desc = "暴击率 +10%", category = "weapon", icon = "🎯",
        stat = "critRate", bonus = "flat", value = 0.10,
    },
    {
        name = "临时护盾", desc = "获得 25 点护甲", category = "survival", icon = "🛡️",
        stat = "maxArmor", bonus = "flat", value = 25,
    },
    {
        name = "战地回收", desc = "最大生命 +15", category = "survival", icon = "❤",
        stat = "maxHealth", bonus = "flat", value = 15,
    },
    {
        name = "扩散装药", desc = "弹夹容量 +6", category = "weapon", icon = "🔋",
        stat = "magSize", bonus = "flat", value = 6,
    },
    {
        name = "紧急规避", desc = "冲刺速度 +15%", category = "survival", icon = "💨",
        stat = "sprintSpeed", bonus = "multiply", value = 0.15,
    },
    {
        name = "破甲弹头", desc = "暴击伤害 +30%", category = "weapon", icon = "⚡",
        stat = "critDamage", bonus = "flat", value = 0.30,
    },
    {
        name = "弱点猎手", desc = "弱点倍率 +20%", category = "weapon", icon = "🎯",
        stat = "weakpointMultiplier", bonus = "flat", value = 0.20,
    },
    {
        name = "铁壁防御", desc = "获得 40 点护甲", category = "survival", icon = "🏰",
        stat = "maxArmor", bonus = "flat", value = 40,
    },
    {
        name = "弹药过载", desc = "射速 +10%", category = "weapon", icon = "🔫",
        stat = "fireRate", bonus = "multiply", value = 0.10,
    },
    {
        name = "稳定射击", desc = "散布 -20%", category = "weapon", icon = "🔧",
        stat = "spread", bonus = "multiply", value = -0.20,
    },
    {
        name = "生命涌泉", desc = "最大生命 +25", category = "survival", icon = "💚",
        stat = "maxHealth", bonus = "flat", value = 25,
    },
    {
        name = "疾风步法", desc = "移速 +8%，冲刺 +8%", category = "survival", icon = "🌪️",
        stat = "walkSpeed", bonus = "multiply", value = 0.08,
        extraStat = "sprintSpeed", extraValue = 0.08,
    },
}

--- 从卡池随机抽取 n 张不重复的卡
---@param n number
---@return table[]
local function DrawCards(n)
    local pool = {}
    for i = 1, #CARD_POOL do
        pool[#pool + 1] = i
    end
    local result = {}
    for _ = 1, math.min(n, #pool) do
        local idx = math.random(1, #pool)
        result[#result + 1] = CARD_POOL[pool[idx]]
        table.remove(pool, idx)
    end
    return result
end

-- ============================================================================
-- 绘制
-- ============================================================================

--- 获取分类颜色
local function GetCategoryColor(cat)
    if cat == "weapon" then
        return 255, 190, 50
    elseif cat == "survival" then
        return 80, 210, 130
    else
        return 180, 180, 200
    end
end

--- 获取分类名称
local function GetCategoryName(cat)
    if cat == "weapon" then return "武器"
    elseif cat == "survival" then return "生存"
    else return "其他" end
end

--- 绘制单张卡片（增大，带入场动画）
---@param x number
---@param y number
---@param w number
---@param h number
---@param card table
---@param isHover boolean
---@param cardIndex number (1~3)
---@param animT number  (0~1, 动画进度)
local function DrawCard(x, y, w, h, card, isHover, cardIndex, animT)
    -- 入场动画：从下方滑入 + 淡入
    local delayPer = 0.08
    local cardT = math.max(0, animT - (cardIndex - 1) * delayPer) / (1.0 - (cardIndex - 1) * delayPer)
    cardT = math.min(1.0, cardT)

    -- easeOutBack
    local c1 = 1.70158
    local c3 = c1 + 1
    local eased = 1 + c3 * math.pow(cardT - 1, 3) + c1 * math.pow(cardT - 1, 2)

    local slideY = (1.0 - eased) * 60
    local alpha = math.floor(255 * math.min(1.0, cardT * 2.0))
    y = y + slideY

    if alpha <= 0 then return end

    local cr, cg, cb = GetCategoryColor(card.category)

    -- 悬停发光效果
    if isHover then
        -- 外发光
        nvgBeginPath(vg_)
        nvgRoundedRect(vg_, x - 4, y - 4, w + 8, h + 8, 16)
        local glow = nvgBoxGradient(vg_, x, y, w, h, 14, 16,
            nvgRGBA(cr, cg, cb, math.floor(alpha * 0.3)),
            nvgRGBA(cr, cg, cb, 0))
        nvgFillPaint(vg_, glow)
        nvgFill(vg_)
    end

    -- 卡片背景
    nvgBeginPath(vg_)
    nvgRoundedRect(vg_, x, y, w, h, 14)
    if isHover then
        nvgFillColor(vg_, nvgRGBA(55, 60, 80, alpha))
    else
        nvgFillColor(vg_, nvgRGBA(30, 33, 48, alpha))
    end
    nvgFill(vg_)

    -- 边框
    nvgBeginPath(vg_)
    nvgRoundedRect(vg_, x + 0.5, y + 0.5, w - 1, h - 1, 14)
    if isHover then
        nvgStrokeColor(vg_, nvgRGBA(cr, cg, cb, alpha))
        nvgStrokeWidth(vg_, 2.5)
    else
        nvgStrokeColor(vg_, nvgRGBA(80, 85, 110, math.floor(alpha * 0.7)))
        nvgStrokeWidth(vg_, 1)
    end
    nvgStroke(vg_)

    -- 顶部分类色条
    nvgBeginPath(vg_)
    nvgRoundedRect(vg_, x + 16, y + 12, w - 32, 3, 1.5)
    nvgFillColor(vg_, nvgRGBA(cr, cg, cb, math.floor(alpha * 0.85)))
    nvgFill(vg_)

    -- 分类标签（左上角）
    nvgFontFaceId(vg_, font_)
    nvgFontSize(vg_, 11)
    nvgTextAlign(vg_, NVG_ALIGN_LEFT + NVG_ALIGN_TOP)
    nvgFillColor(vg_, nvgRGBA(cr, cg, cb, math.floor(alpha * 0.7)))
    nvgText(vg_, x + 16, y + 20, GetCategoryName(card.category), nil)

    -- 图标（大号居中）
    nvgFontSize(vg_, 40)
    nvgTextAlign(vg_, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgFillColor(vg_, nvgRGBA(255, 255, 255, alpha))
    nvgText(vg_, x + w * 0.5, y + h * 0.33, card.icon or "?", nil)

    -- 卡片名称
    nvgFontSize(vg_, 20)
    nvgTextAlign(vg_, NVG_ALIGN_CENTER + NVG_ALIGN_TOP)
    nvgFillColor(vg_, nvgRGBA(255, 255, 255, alpha))
    nvgText(vg_, x + w * 0.5, y + h * 0.52, card.name, nil)

    -- 分割线
    nvgBeginPath(vg_)
    nvgMoveTo(vg_, x + 24, y + h * 0.65)
    nvgLineTo(vg_, x + w - 24, y + h * 0.65)
    nvgStrokeColor(vg_, nvgRGBA(80, 85, 110, math.floor(alpha * 0.4)))
    nvgStrokeWidth(vg_, 1)
    nvgStroke(vg_)

    -- 效果描述
    nvgFontSize(vg_, 15)
    nvgTextAlign(vg_, NVG_ALIGN_CENTER + NVG_ALIGN_TOP)
    nvgFillColor(vg_, nvgRGBA(cr, cg, cb, alpha))
    nvgText(vg_, x + w * 0.5, y + h * 0.70, card.desc, nil)

    -- 点击提示（悬停时）
    if isHover and cardT >= 0.8 then
        nvgFontSize(vg_, 12)
        nvgFillColor(vg_, nvgRGBA(255, 220, 100, math.floor(alpha * 0.8)))
        nvgTextAlign(vg_, NVG_ALIGN_CENTER + NVG_ALIGN_BOTTOM)
        nvgText(vg_, x + w * 0.5, y + h - 10, "[ 点击选择 ]", nil)
    end
end

--- NanoVG 渲染回调
---@param eventType string
---@param eventData VariantMap
function HandleLevelUpRender(eventType, eventData)
    if vg_ == nil or not visible_ then return end

    local g = GetGraphics()
    local w = g:GetWidth()
    local h = g:GetHeight()
    local dpr = g:GetDPR()

    nvgBeginFrame(vg_, w / dpr, h / dpr, dpr)

    local sw = w / dpr
    local sh = h / dpr

    -- 更新动画时间
    showTime_ = showTime_ + 0.016
    local animT = math.min(1.0, showTime_ / ANIM_DURATION)

    -- 半透明遮罩（淡入）
    local overlayAlpha = math.floor(170 * animT)
    nvgBeginPath(vg_)
    nvgRect(vg_, 0, 0, sw, sh)
    nvgFillColor(vg_, nvgRGBA(5, 5, 15, overlayAlpha))
    nvgFill(vg_)

    if font_ ~= -1 then
        nvgFontFaceId(vg_, font_)

        -- 标题（带发光）
        local titleY = sh * 0.15
        local titleAlpha = math.floor(255 * math.min(1.0, animT * 3.0))

        -- 标题发光
        nvgFontSize(vg_, 38)
        nvgTextAlign(vg_, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        nvgFillColor(vg_, nvgRGBA(255, 200, 40, math.floor(titleAlpha * 0.3)))
        nvgText(vg_, sw * 0.5, titleY, "升级!", nil)

        -- 标题主体
        nvgFontSize(vg_, 36)
        nvgFillColor(vg_, nvgRGBA(255, 220, 60, titleAlpha))
        nvgText(vg_, sw * 0.5, titleY, "升级!", nil)

        -- 副标题
        nvgFontSize(vg_, 15)
        nvgFillColor(vg_, nvgRGBA(200, 200, 220, math.floor(titleAlpha * 0.7)))
        nvgText(vg_, sw * 0.5, titleY + 28, "选择一项升级", nil)

        -- 待处理升级数
        if pendingLevels_ > 0 then
            nvgFontSize(vg_, 13)
            nvgFillColor(vg_, nvgRGBA(255, 180, 60, math.floor(titleAlpha * 0.6)))
            nvgText(vg_, sw * 0.5, titleY + 48,
                "还有 " .. tostring(pendingLevels_) .. " 次升级", nil)
        end
    end

    -- 3张卡片（更大尺寸）
    local cardW = 200
    local cardH = 220
    local gap = 32
    local totalW = cardW * 3 + gap * 2
    local startX = (sw - totalW) * 0.5
    local cardY = sh * 0.32

    -- 鼠标检测
    local mx = input:GetMousePosition().x / dpr
    local my = input:GetMousePosition().y / dpr
    hoverIndex_ = 0

    for i = 1, #choices_ do
        local cx = startX + (i - 1) * (cardW + gap)
        local isHover = mx >= cx and mx <= cx + cardW and my >= cardY and my <= cardY + cardH + 60
        if isHover then
            hoverIndex_ = i
        end
        DrawCard(cx, cardY, cardW, cardH, choices_[i], isHover, i, animT)
    end

    nvgEndFrame(vg_)
end

-- ============================================================================
-- 公开接口
-- ============================================================================

--- 初始化
---@param onChooseFn function
---@param onShowFn function|nil
---@param onHideFn function|nil
function LevelUpUI.Init(onChooseFn, onShowFn, onHideFn)
    vg_ = nvgCreate(1)
    if vg_ == nil then
        print("[LevelUpUI] ERROR: Failed to create NanoVG context")
        return
    end

    font_ = nvgCreateFont(vg_, "levelup", "Fonts/MiSans-Regular.ttf")
    onChoose_ = onChooseFn
    onShow_ = onShowFn
    onHide_ = onHideFn
    visible_ = false
    pendingLevels_ = 0

    SubscribeToEvent(vg_, "NanoVGRender", "HandleLevelUpRender")

    print("[LevelUpUI] Initialized (enhanced) with " .. #CARD_POOL .. " cards")
end

--- 触发升级
function LevelUpUI.TriggerLevelUp()
    pendingLevels_ = pendingLevels_ + 1
    if not visible_ then
        LevelUpUI.ShowNext()
    end
end

--- 显示下一个升级选择
function LevelUpUI.ShowNext()
    if pendingLevels_ <= 0 then
        LevelUpUI.Hide()
        return
    end

    pendingLevels_ = pendingLevels_ - 1
    choices_ = DrawCards(3)
    visible_ = true
    hoverIndex_ = 0
    showTime_ = 0  -- 重置动画

    input.mouseMode = MM_ABSOLUTE
    input.mouseVisible = true

    if onShow_ then onShow_() end
end

--- 隐藏升级界面
function LevelUpUI.Hide()
    visible_ = false
    choices_ = {}

    input.mouseMode = MM_RELATIVE
    input.mouseVisible = false

    if onHide_ then onHide_() end
end

--- 是否显示中
---@return boolean
function LevelUpUI.IsVisible()
    return visible_
end

--- 每帧更新
---@param dt number
function LevelUpUI.Update(dt)
    if not visible_ then return end

    -- 等动画基本完成后才允许点击
    if showTime_ < ANIM_DURATION * 0.6 then return end

    if input:GetMouseButtonPress(MOUSEB_LEFT) and hoverIndex_ >= 1 and hoverIndex_ <= #choices_ then
        local card = choices_[hoverIndex_]
        print("[LevelUpUI] Selected: " .. card.name)

        if onChoose_ then
            onChoose_(card)
        end

        if pendingLevels_ > 0 then
            LevelUpUI.ShowNext()
        else
            LevelUpUI.Hide()
        end
    end
end

--- 清理
function LevelUpUI.Shutdown()
    if vg_ then
        nvgDelete(vg_)
        vg_ = nil
    end
end

return LevelUpUI
