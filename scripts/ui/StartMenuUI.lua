-- ============================================================================
-- StartMenuUI.lua - 开始菜单界面
-- 标题 "铁火战线" + 背景图 + 开始游戏 / 退出游戏 按钮
-- ============================================================================

local StartMenuUI = {}

---@type userdata NanoVG context
local vg_ = nil
local font_ = -1

local visible_ = false
local animTime_ = 0

-- 背景图纹理
local bgImage_ = -1

-- 按钮状态
local hoverBtn_ = 0   -- 0=none, 1=start, 2=quit

-- 回调
local onStartGame_ = nil
local onQuitGame_ = nil

-- ============================================================================
-- 绘制
-- ============================================================================

--- 绘制标题按钮
---@param x number
---@param y number
---@param w number
---@param h number
---@param text string
---@param isHover boolean
---@param r1 number
---@param g1 number
---@param b1 number
---@param r2 number
---@param g2 number
---@param b2 number
local function DrawMenuButton(x, y, w, h, text, isHover, r1, g1, b1, r2, g2, b2)
    -- 悬停发光
    if isHover then
        nvgBeginPath(vg_)
        nvgRoundedRect(vg_, x - 4, y - 4, w + 8, h + 8, 14)
        local glow = nvgBoxGradient(vg_, x, y, w, h, 10, 12,
            nvgRGBA(r1, g1, b1, 60), nvgRGBA(r1, g1, b1, 0))
        nvgFillPaint(vg_, glow)
        nvgFill(vg_)
    end

    -- 渐变背景
    local grad = nvgLinearGradient(vg_, x, y, x + w, y + h,
        nvgRGBA(r1, g1, b1, isHover and 200 or 140),
        nvgRGBA(r2, g2, b2, isHover and 200 or 140))
    nvgBeginPath(vg_)
    nvgRoundedRect(vg_, x, y, w, h, 10)
    nvgFillPaint(vg_, grad)
    nvgFill(vg_)

    -- 边框
    nvgBeginPath(vg_)
    nvgRoundedRect(vg_, x + 0.5, y + 0.5, w - 1, h - 1, 10)
    nvgStrokeColor(vg_, nvgRGBA(r1, g1, b1, isHover and 255 or 120))
    nvgStrokeWidth(vg_, isHover and 2.0 or 1.0)
    nvgStroke(vg_)

    -- 文字
    nvgFontFaceId(vg_, font_)
    nvgFontSize(vg_, 22)
    nvgTextAlign(vg_, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgFillColor(vg_, nvgRGBA(255, 255, 255, isHover and 255 or 210))
    nvgText(vg_, x + w * 0.5, y + h * 0.5, text, nil)
end

--- NanoVG 渲染回调
function HandleStartMenuRender(eventType, eventData)
    if vg_ == nil or not visible_ then return end

    local g = GetGraphics()
    local w = g:GetWidth()
    local h = g:GetHeight()
    local dpr = g:GetDPR()

    nvgBeginFrame(vg_, w / dpr, h / dpr, dpr)

    local sw = w / dpr
    local sh = h / dpr

    animTime_ = animTime_ + 0.016

    -- 背景图（铺满屏幕）
    if bgImage_ ~= -1 then
        local imgPat = nvgImagePattern(vg_, 0, 0, sw, sh, 0, bgImage_, 1.0)
        nvgBeginPath(vg_)
        nvgRect(vg_, 0, 0, sw, sh)
        nvgFillPaint(vg_, imgPat)
        nvgFill(vg_)
    else
        -- 无背景图时用渐变
        local bgGrad = nvgLinearGradient(vg_, 0, 0, 0, sh,
            nvgRGBA(10, 15, 30, 255), nvgRGBA(30, 10, 15, 255))
        nvgBeginPath(vg_)
        nvgRect(vg_, 0, 0, sw, sh)
        nvgFillPaint(vg_, bgGrad)
        nvgFill(vg_)
    end

    -- 暗色叠加层（让文字更清晰）
    nvgBeginPath(vg_)
    nvgRect(vg_, 0, 0, sw, sh)
    nvgFillColor(vg_, nvgRGBA(0, 0, 0, 100))
    nvgFill(vg_)

    -- 底部渐变（让按钮区域更暗）
    local botGrad = nvgLinearGradient(vg_, 0, sh * 0.5, 0, sh,
        nvgRGBA(0, 0, 0, 0), nvgRGBA(0, 0, 0, 180))
    nvgBeginPath(vg_)
    nvgRect(vg_, 0, sh * 0.5, sw, sh * 0.5)
    nvgFillPaint(vg_, botGrad)
    nvgFill(vg_)

    nvgFontFaceId(vg_, font_)

    -- 标题 "铁火战线"（大号，带光效）
    local titleY = sh * 0.25

    -- 标题光晕
    local glowPulse = 0.7 + 0.3 * math.sin(animTime_ * 1.5)
    nvgFontSize(vg_, 64)
    nvgTextAlign(vg_, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgFillColor(vg_, nvgRGBA(255, 100, 30, math.floor(40 * glowPulse)))
    nvgText(vg_, sw * 0.5, titleY, "铁火战线", nil)

    -- 标题阴影
    nvgFontSize(vg_, 60)
    nvgFillColor(vg_, nvgRGBA(0, 0, 0, 180))
    nvgText(vg_, sw * 0.5 + 3, titleY + 3, "铁火战线", nil)

    -- 标题主体（渐变模拟：从亮红到金色）
    nvgFillColor(vg_, nvgRGBA(255, 180, 60, 255))
    nvgText(vg_, sw * 0.5, titleY, "铁火战线", nil)

    -- 副标题
    nvgFontSize(vg_, 18)
    nvgFillColor(vg_, nvgRGBA(200, 180, 160, math.floor(180 * glowPulse)))
    nvgText(vg_, sw * 0.5, titleY + 46, "FPS 肉鸽生存射击", nil)

    -- 装饰线
    nvgBeginPath(vg_)
    nvgMoveTo(vg_, sw * 0.3, titleY + 70)
    nvgLineTo(vg_, sw * 0.7, titleY + 70)
    nvgStrokeColor(vg_, nvgRGBA(255, 120, 40, 80))
    nvgStrokeWidth(vg_, 1)
    nvgStroke(vg_)

    -- 鼠标检测
    local mx = input:GetMousePosition().x / dpr
    local my = input:GetMousePosition().y / dpr
    hoverBtn_ = 0

    -- 按钮区域
    local btnW = 220
    local btnH = 52
    local btnGap = 20
    local btnStartY = sh * 0.62

    -- 开始游戏按钮
    local startX = (sw - btnW) * 0.5
    local startY = btnStartY
    local hoverStart = mx >= startX and mx <= startX + btnW
        and my >= startY and my <= startY + btnH
    if hoverStart then hoverBtn_ = 1 end
    DrawMenuButton(startX, startY, btnW, btnH, "开始游戏",
        hoverStart, 200, 80, 30, 180, 50, 20)

    -- 退出游戏按钮
    local quitX = (sw - btnW) * 0.5
    local quitY = btnStartY + btnH + btnGap
    local hoverQuit = mx >= quitX and mx <= quitX + btnW
        and my >= quitY and my <= quitY + btnH
    if hoverQuit then hoverBtn_ = 2 end
    DrawMenuButton(quitX, quitY, btnW, btnH, "退出游戏",
        hoverQuit, 60, 60, 80, 40, 40, 60)

    -- 底部版本信息
    nvgFontSize(vg_, 12)
    nvgTextAlign(vg_, NVG_ALIGN_CENTER + NVG_ALIGN_BOTTOM)
    nvgFillColor(vg_, nvgRGBA(120, 120, 140, 120))
    nvgText(vg_, sw * 0.5, sh - 12, "Project Loadout v1.0", nil)

    nvgEndFrame(vg_)
end

-- ============================================================================
-- 公开接口
-- ============================================================================

--- 初始化
---@param onStartFn function  开始游戏回调
---@param onQuitFn function  退出游戏回调
function StartMenuUI.Init(onStartFn, onQuitFn)
    vg_ = nvgCreate(1)
    if vg_ == nil then
        print("[StartMenuUI] ERROR: Failed to create NanoVG context")
        return
    end

    font_ = nvgCreateFont(vg_, "menu", "Fonts/MiSans-Regular.ttf")

    -- 加载背景图
    bgImage_ = nvgCreateImage(vg_, "image/title_bg_20260409055030.png", 0)
    if bgImage_ == -1 then
        print("[StartMenuUI] WARNING: Background image not found, using gradient fallback")
    end

    onStartGame_ = onStartFn
    onQuitGame_ = onQuitFn
    visible_ = false
    animTime_ = 0

    SubscribeToEvent(vg_, "NanoVGRender", "HandleStartMenuRender")
    print("[StartMenuUI] Initialized")
end

--- 显示菜单
function StartMenuUI.Show()
    visible_ = true
    animTime_ = 0
    hoverBtn_ = 0

    input.mouseMode = MM_ABSOLUTE
    input.mouseVisible = true
end

--- 隐藏菜单
function StartMenuUI.Hide()
    visible_ = false
end

--- 是否可见
---@return boolean
function StartMenuUI.IsVisible()
    return visible_
end

--- 每帧更新
---@param dt number
function StartMenuUI.Update(dt)
    if not visible_ then return end

    if input:GetMouseButtonPress(MOUSEB_LEFT) then
        if hoverBtn_ == 1 and onStartGame_ then
            onStartGame_()
        elseif hoverBtn_ == 2 and onQuitGame_ then
            onQuitGame_()
        end
    end
end

--- 清理
function StartMenuUI.Shutdown()
    if vg_ then
        if bgImage_ ~= -1 then
            nvgDeleteImage(vg_, bgImage_)
            bgImage_ = -1
        end
        nvgDelete(vg_)
        vg_ = nil
    end
end

return StartMenuUI
