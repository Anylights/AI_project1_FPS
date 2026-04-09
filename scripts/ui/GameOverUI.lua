-- ============================================================================
-- GameOverUI.lua - 死亡画面
-- 暗色遮罩 + "你失败了!" + 战斗统计 + 重开/返回主菜单按钮
-- ============================================================================

local Settings = require("config.Settings")
local GO = Settings.GameOver

local GameOverUI = {}

---@type userdata NanoVG context
local vg_ = nil
local font_ = -1

local visible_ = false
local fadeTimer_ = 0            -- 淡入计时

-- 统计数据
local stats_ = {
    wave = 0,
    kills = 0,
    level = 1,
}

-- 按钮状态
local hoverBtn_ = 0             -- 0=none, 1=restart, 2=menu

-- 回调
local onRestart_ = nil
local onBackToMenu_ = nil

-- ============================================================================
-- 绘制
-- ============================================================================

--- 绘制按钮
---@param x number
---@param y number
---@param w number
---@param h number
---@param text string
---@param isHover boolean
---@param r number
---@param g number
---@param b number
local function DrawButton(x, y, w, h, text, isHover, r, g, b)
    -- 背景
    nvgBeginPath(vg_)
    nvgRoundedRect(vg_, x, y, w, h, 8)
    if isHover then
        nvgFillColor(vg_, nvgRGBA(r, g, b, 220))
    else
        nvgFillColor(vg_, nvgRGBA(math.floor(r * 0.5), math.floor(g * 0.5), math.floor(b * 0.5), 180))
    end
    nvgFill(vg_)

    -- 边框
    nvgBeginPath(vg_)
    nvgRoundedRect(vg_, x + 0.5, y + 0.5, w - 1, h - 1, 8)
    nvgStrokeColor(vg_, nvgRGBA(r, g, b, isHover and 255 or 150))
    nvgStrokeWidth(vg_, isHover and 2.0 or 1.0)
    nvgStroke(vg_)

    -- 文字
    nvgFontFaceId(vg_, font_)
    nvgFontSize(vg_, 20)
    nvgTextAlign(vg_, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgFillColor(vg_, nvgRGBA(255, 255, 255, isHover and 255 or 200))
    nvgText(vg_, x + w * 0.5, y + h * 0.5, text, nil)
end

--- NanoVG 渲染回调
function HandleGameOverRender(eventType, eventData)
    if vg_ == nil or not visible_ then return end

    local g = GetGraphics()
    local w = g:GetWidth()
    local h = g:GetHeight()
    local dpr = g:GetDPR()

    nvgBeginFrame(vg_, w / dpr, h / dpr, dpr)

    local sw = w / dpr
    local sh = h / dpr

    -- 淡入进度
    local fadeProgress = math.min(fadeTimer_ / GO.FadeInDuration, 1.0)
    local overlayAlpha = math.floor(GO.OverlayAlpha * fadeProgress)

    -- 暗色遮罩
    nvgBeginPath(vg_)
    nvgRect(vg_, 0, 0, sw, sh)
    nvgFillColor(vg_, nvgRGBA(5, 5, 10, overlayAlpha))
    nvgFill(vg_)

    -- 只有淡入完成 60% 后才显示文字和按钮
    if fadeProgress < 0.4 then
        nvgEndFrame(vg_)
        return
    end

    local textAlpha = math.floor(255 * math.min((fadeProgress - 0.4) / 0.4, 1.0))

    nvgFontFaceId(vg_, font_)

    -- 标题 "你失败了!"
    nvgFontSize(vg_, GO.TitleFontSize)
    nvgTextAlign(vg_, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)

    -- 标题阴影
    nvgFillColor(vg_, nvgRGBA(100, 0, 0, math.floor(textAlpha * 0.4)))
    nvgText(vg_, sw * 0.5 + 2, sh * 0.28 + 2, "你失败了!", nil)

    -- 标题主体（红色）
    nvgFillColor(vg_, nvgRGBA(220, 40, 40, textAlpha))
    nvgText(vg_, sw * 0.5, sh * 0.28, "你失败了!", nil)

    -- 分割线
    nvgBeginPath(vg_)
    nvgMoveTo(vg_, sw * 0.35, sh * 0.36)
    nvgLineTo(vg_, sw * 0.65, sh * 0.36)
    nvgStrokeColor(vg_, nvgRGBA(120, 40, 40, math.floor(textAlpha * 0.5)))
    nvgStrokeWidth(vg_, 1)
    nvgStroke(vg_)

    -- 战斗统计面板
    local panelW = 280
    local panelH = 130
    local panelX = (sw - panelW) * 0.5
    local panelY = sh * 0.40

    nvgBeginPath(vg_)
    nvgRoundedRect(vg_, panelX, panelY, panelW, panelH, 10)
    nvgFillColor(vg_, nvgRGBA(15, 18, 28, math.floor(textAlpha * 0.7)))
    nvgFill(vg_)

    nvgBeginPath(vg_)
    nvgRoundedRect(vg_, panelX + 0.5, panelY + 0.5, panelW - 1, panelH - 1, 10)
    nvgStrokeColor(vg_, nvgRGBA(80, 40, 40, math.floor(textAlpha * 0.5)))
    nvgStrokeWidth(vg_, 1)
    nvgStroke(vg_)

    -- 统计标题
    nvgFontSize(vg_, 16)
    nvgTextAlign(vg_, NVG_ALIGN_CENTER + NVG_ALIGN_TOP)
    nvgFillColor(vg_, nvgRGBA(200, 180, 160, textAlpha))
    nvgText(vg_, sw * 0.5, panelY + 12, "- 战斗总结 -", nil)

    -- 统计项
    local statY = panelY + 40
    local statGap = 28

    nvgFontSize(vg_, GO.StatsFontSize)
    nvgTextAlign(vg_, NVG_ALIGN_LEFT + NVG_ALIGN_MIDDLE)

    local statItems = {
        { icon = "⚔", label = "抵达波次", value = tostring(stats_.wave) },
        { icon = "💀", label = "击杀敌人", value = tostring(stats_.kills) },
        { icon = "⭐", label = "达到等级", value = "Lv." .. tostring(stats_.level) },
    }

    for idx, item in ipairs(statItems) do
        local y = statY + (idx - 1) * statGap

        -- 图标
        nvgFillColor(vg_, nvgRGBA(255, 200, 80, textAlpha))
        nvgText(vg_, panelX + 20, y, item.icon, nil)

        -- 标签
        nvgFillColor(vg_, nvgRGBA(180, 180, 200, textAlpha))
        nvgText(vg_, panelX + 44, y, item.label, nil)

        -- 数值（右对齐）
        nvgTextAlign(vg_, NVG_ALIGN_RIGHT + NVG_ALIGN_MIDDLE)
        nvgFillColor(vg_, nvgRGBA(255, 255, 255, textAlpha))
        nvgText(vg_, panelX + panelW - 20, y, item.value, nil)
        nvgTextAlign(vg_, NVG_ALIGN_LEFT + NVG_ALIGN_MIDDLE)
    end

    -- 按钮（fadeProgress >= 0.8 时才显示）
    if fadeProgress >= 0.8 then
        local btnAlpha = math.floor(255 * math.min((fadeProgress - 0.8) / 0.2, 1.0))
        local btnW = GO.ButtonWidth
        local btnH = GO.ButtonHeight
        local btnGap = 20
        local btnStartY = sh * 0.72

        -- 鼠标检测
        local mx = input:GetMousePosition().x / dpr
        local my = input:GetMousePosition().y / dpr
        hoverBtn_ = 0

        -- 重新开始按钮
        local restartX = (sw - btnW) * 0.5
        local restartY = btnStartY
        local hoverRestart = mx >= restartX and mx <= restartX + btnW
            and my >= restartY and my <= restartY + btnH
        if hoverRestart then hoverBtn_ = 1 end

        DrawButton(restartX, restartY, btnW, btnH, "重新开始", hoverRestart, 200, 60, 40)

        -- 返回主菜单按钮
        local menuX = (sw - btnW) * 0.5
        local menuY = btnStartY + btnH + btnGap
        local hoverMenu = mx >= menuX and mx <= menuX + btnW
            and my >= menuY and my <= menuY + btnH
        if hoverMenu then hoverBtn_ = 2 end

        DrawButton(menuX, menuY, btnW, btnH, "返回主菜单", hoverMenu, 80, 80, 100)
    end

    nvgEndFrame(vg_)
end

-- ============================================================================
-- 公开接口
-- ============================================================================

--- 初始化
---@param onRestartFn function  重新开始回调
---@param onBackToMenuFn function  返回主菜单回调
function GameOverUI.Init(onRestartFn, onBackToMenuFn)
    vg_ = nvgCreate(1)
    if vg_ == nil then
        print("[GameOverUI] ERROR: Failed to create NanoVG context")
        return
    end

    font_ = nvgCreateFont(vg_, "gameover", "Fonts/MiSans-Regular.ttf")
    onRestart_ = onRestartFn
    onBackToMenu_ = onBackToMenuFn
    visible_ = false

    SubscribeToEvent(vg_, "NanoVGRender", "HandleGameOverRender")
    print("[GameOverUI] Initialized")
end

--- 显示死亡画面
---@param wave number
---@param kills number
---@param level number
function GameOverUI.Show(wave, kills, level)
    stats_.wave = wave or 0
    stats_.kills = kills or 0
    stats_.level = level or 1
    visible_ = true
    fadeTimer_ = 0
    hoverBtn_ = 0

    -- 切换为绝对鼠标模式
    input.mouseMode = MM_ABSOLUTE
    input.mouseVisible = true

    print("[GameOverUI] Shown - Wave:" .. stats_.wave .. " Kills:" .. stats_.kills .. " Level:" .. stats_.level)
end

--- 隐藏死亡画面
function GameOverUI.Hide()
    visible_ = false
end

--- 是否可见
---@return boolean
function GameOverUI.IsVisible()
    return visible_
end

--- 每帧更新（处理淡入 + 点击）
---@param dt number
function GameOverUI.Update(dt)
    if not visible_ then return end

    fadeTimer_ = fadeTimer_ + dt

    -- 按钮点击检测
    if fadeTimer_ / GO.FadeInDuration >= 0.8 then
        if input:GetMouseButtonPress(MOUSEB_LEFT) then
            if hoverBtn_ == 1 and onRestart_ then
                onRestart_()
            elseif hoverBtn_ == 2 and onBackToMenu_ then
                onBackToMenu_()
            end
        end
    end
end

--- 清理
function GameOverUI.Shutdown()
    if vg_ then
        nvgDelete(vg_)
        vg_ = nil
    end
end

return GameOverUI
