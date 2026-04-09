-- ============================================================================
-- HUD.lua - NanoVG 绘制的游戏 HUD（美化版）
-- 准星 + 血条 + 护甲 + 弹药 + 波次 + 经验条 + 伤害数字 + 流派面板
-- ============================================================================

local Settings = require("config.Settings")
local H = Settings.HUD
local Weapon = require("game.Weapon")
local ItemDatabase = require("inventory.ItemDatabase")

local HUD = {}

---@type userdata NanoVG context
local vg_ = nil
local font_ = -1
local fontBold_ = -1

-- 外部数据获取函数（由 Init 设置）
local getHealthPercent_ = nil   -- function() -> number (0~1)
local getArmorInfo_ = nil       -- function() -> number armorPercent, number maxArmor
local getWaveInfo_ = nil        -- function() -> number wave, number killCount
local getCamera_ = nil          -- function() -> Camera
local getXPInfo_ = nil          -- function() -> number level, number percent
local getSynergyList_ = nil     -- function() -> table[] { tag, tier, label, count, icon }
local getNearestPickup_ = nil   -- function() -> table|nil { itemId, distance }

-- 浮动伤害数字列表
local damageNumbers_ = {}
local DMG_NUM_DURATION = 1.1
local DMG_NUM_RISE = 50

-- 拾取通知列表（屏幕中下方弹出）
local pickupNotifs_ = {}
local NOTIF_DURATION = 2.5
local NOTIF_MAX = 5

-- 属性变化提示列表（屏幕右中部）
local statChanges_ = {}
local STAT_CHANGE_DURATION = 2.0
local STAT_CHANGE_MAX = 6

-- 动画计时
local animTime_ = 0

-- ============================================================================
-- 工具函数
-- ============================================================================

--- 绘制带渐变的圆角矩形条
local function DrawGradientBar(x, y, w, h, r, r1, g1, b1, a1, r2, g2, b2, a2)
    local paint = nvgLinearGradient(vg_, x, y, x + w, y, nvgRGBA(r1, g1, b1, a1), nvgRGBA(r2, g2, b2, a2))
    nvgBeginPath(vg_)
    nvgRoundedRect(vg_, x, y, w, h, r)
    nvgFillPaint(vg_, paint)
    nvgFill(vg_)
end

--- 绘制条形背景 + 内光泽
local function DrawBarBg(x, y, w, h, r)
    -- 深色背景
    nvgBeginPath(vg_)
    nvgRoundedRect(vg_, x, y, w, h, r)
    nvgFillColor(vg_, nvgRGBA(10, 12, 18, 200))
    nvgFill(vg_)

    -- 边框
    nvgBeginPath(vg_)
    nvgRoundedRect(vg_, x + 0.5, y + 0.5, w - 1, h - 1, r)
    nvgStrokeColor(vg_, nvgRGBA(60, 65, 80, 150))
    nvgStrokeWidth(vg_, 1)
    nvgStroke(vg_)
end

-- ============================================================================
-- 绘制组件
-- ============================================================================

--- 准星（中心十字）
local function DrawCrosshair(sw, sh)
    local cx = sw * 0.5
    local cy = sh * 0.5
    local size = H.CrosshairSize
    local gap = H.CrosshairGap
    local thick = H.CrosshairThickness

    local hasHit = Weapon.HasRecentHit()

    -- 外描边（阴影）
    nvgStrokeColor(vg_, nvgRGBA(0, 0, 0, 120))
    nvgStrokeWidth(vg_, thick + 2)
    local lines = {
        { cx, cy - gap, cx, cy - gap - size },
        { cx, cy + gap, cx, cy + gap + size },
        { cx - gap, cy, cx - gap - size, cy },
        { cx + gap, cy, cx + gap + size, cy },
    }
    for _, l in ipairs(lines) do
        nvgBeginPath(vg_)
        nvgMoveTo(vg_, l[1], l[2])
        nvgLineTo(vg_, l[3], l[4])
        nvgStroke(vg_)
    end

    -- 准星主体
    if hasHit then
        nvgStrokeColor(vg_, nvgRGBA(255, 70, 70, 255))
    else
        nvgStrokeColor(vg_, nvgRGBA(255, 255, 255, 230))
    end
    nvgStrokeWidth(vg_, thick)
    for _, l in ipairs(lines) do
        nvgBeginPath(vg_)
        nvgMoveTo(vg_, l[1], l[2])
        nvgLineTo(vg_, l[3], l[4])
        nvgStroke(vg_)
    end

    -- 中心点
    nvgBeginPath(vg_)
    nvgCircle(vg_, cx, cy, 1.5)
    nvgFillColor(vg_, nvgRGBA(255, 255, 255, 200))
    nvgFill(vg_)
end

--- 击中标记（X 形闪烁）
local function DrawHitMarker(sw, sh)
    if not Weapon.HasRecentHit() then return end

    local cx = sw * 0.5
    local cy = sh * 0.5
    local s = 8

    nvgStrokeColor(vg_, nvgRGBA(255, 255, 255, 255))
    nvgStrokeWidth(vg_, 2)

    local marks = {
        { cx - s, cy - s, cx - 3, cy - 3 },
        { cx + s, cy - s, cx + 3, cy - 3 },
        { cx - s, cy + s, cx - 3, cy + 3 },
        { cx + s, cy + s, cx + 3, cy + 3 },
    }
    for _, m in ipairs(marks) do
        nvgBeginPath(vg_)
        nvgMoveTo(vg_, m[1], m[2])
        nvgLineTo(vg_, m[3], m[4])
        nvgStroke(vg_)
    end
end

--- 血条 + 护甲条（左下角，带渐变和图标）
local function DrawHealthBar(sw, sh)
    if getHealthPercent_ == nil then return end

    local hp = getHealthPercent_()
    local barW = H.HealthBarWidth
    local barH = H.HealthBarHeight
    local panelX = 16
    local panelY = sh - 70

    -- 护甲条（蓝色渐变，在血条上方）
    local armorBarH = 10
    local armorGap = 4
    if getArmorInfo_ then
        local armorPct, maxArmor = getArmorInfo_()
        if maxArmor > 0 then
            local ay = panelY - armorBarH - armorGap

            -- 护甲图标
            if font_ ~= -1 then
                nvgFontFaceId(vg_, font_)
                nvgFontSize(vg_, 14)
                nvgTextAlign(vg_, NVG_ALIGN_RIGHT + NVG_ALIGN_MIDDLE)
                nvgFillColor(vg_, nvgRGBA(80, 160, 255, 220))
                nvgText(vg_, panelX - 4, ay + armorBarH * 0.5, "🛡️", nil)
            end

            DrawBarBg(panelX, ay, barW, armorBarH, 4)

            -- 护甲条填充（渐变蓝）
            if armorPct > 0 then
                local fillW = (barW - 2) * math.min(armorPct, 1.0)
                DrawGradientBar(panelX + 1, ay + 1, fillW, armorBarH - 2, 3,
                    40, 100, 220, 230,  -- 深蓝
                    80, 180, 255, 230)  -- 亮蓝
            end

            -- 护甲数值
            if font_ ~= -1 then
                nvgFontFaceId(vg_, font_)
                nvgFontSize(vg_, 10)
                nvgTextAlign(vg_, NVG_ALIGN_LEFT + NVG_ALIGN_MIDDLE)
                nvgFillColor(vg_, nvgRGBA(140, 200, 255, 200))
                nvgText(vg_, panelX + barW + 6, ay + armorBarH * 0.5,
                    math.floor(armorPct * maxArmor) .. "/" .. maxArmor, nil)
            end
        end
    end

    -- 血条
    DrawBarBg(panelX, panelY, barW, barH, 5)

    -- 血条填充（颜色根据血量变化）
    local r1, g1, b1, r2, g2, b2
    if hp < 0.25 then
        r1, g1, b1 = 200, 30, 30
        r2, g2, b2 = 255, 80, 40
    elseif hp < 0.55 then
        r1, g1, b1 = 200, 140, 30
        r2, g2, b2 = 255, 200, 60
    else
        r1, g1, b1 = 40, 160, 60
        r2, g2, b2 = 80, 220, 100
    end

    local fillW = (barW - 2) * math.min(hp, 1.0)
    if fillW > 0 then
        DrawGradientBar(panelX + 1, panelY + 1, fillW, barH - 2, 4,
            r1, g1, b1, 230, r2, g2, b2, 230)

        -- 条顶高光
        nvgBeginPath(vg_)
        nvgRoundedRect(vg_, panelX + 2, panelY + 2, fillW - 2, (barH - 4) * 0.35, 3)
        nvgFillColor(vg_, nvgRGBA(255, 255, 255, 40))
        nvgFill(vg_)
    end

    -- 低血量闪烁警告边框
    if hp < 0.25 then
        local pulse = math.abs(math.sin(animTime_ * 4.0))
        nvgBeginPath(vg_)
        nvgRoundedRect(vg_, panelX - 1, panelY - 1, barW + 2, barH + 2, 6)
        nvgStrokeColor(vg_, nvgRGBA(255, 40, 40, math.floor(80 + pulse * 120)))
        nvgStrokeWidth(vg_, 1.5)
        nvgStroke(vg_)
    end

    -- 血量百分比文字
    if font_ ~= -1 then
        nvgFontFaceId(vg_, font_)
        nvgFontSize(vg_, 14)
        nvgTextAlign(vg_, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        nvgFillColor(vg_, nvgRGBA(255, 255, 255, 240))
        local hpText = string.format("%d%%", math.floor(hp * 100))
        nvgText(vg_, panelX + barW * 0.5, panelY + barH * 0.5, hpText, nil)
    end

    -- 心形图标
    if font_ ~= -1 then
        nvgFontSize(vg_, 16)
        nvgTextAlign(vg_, NVG_ALIGN_RIGHT + NVG_ALIGN_MIDDLE)
        nvgFillColor(vg_, nvgRGBA(255, 80, 80, 230))
        nvgText(vg_, panelX - 4, panelY + barH * 0.5, "❤", nil)
    end
end

--- 弹药显示（右下角，增强视觉）
local function DrawAmmoDisplay(sw, sh)
    if font_ == -1 then return end

    local cur, max = Weapon.GetAmmo()
    local isReloading = Weapon.IsReloading()

    local x = sw - 200
    local y = sh - 65

    -- 弹药面板背景
    nvgBeginPath(vg_)
    nvgRoundedRect(vg_, x - 10, y - 12, 190, 52, 8)
    nvgFillColor(vg_, nvgRGBA(10, 12, 18, 160))
    nvgFill(vg_)

    nvgFontFaceId(vg_, font_)

    if isReloading then
        local prog = Weapon.GetReloadProgress()

        -- 换弹文字
        nvgFontSize(vg_, 16)
        nvgTextAlign(vg_, NVG_ALIGN_LEFT + NVG_ALIGN_MIDDLE)
        nvgFillColor(vg_, nvgRGBA(255, 200, 80, 230))
        nvgText(vg_, x, y + 4, "换弹中...", nil)

        -- 进度条
        local barW = 155
        local barH = 6
        local barY = y + 20

        DrawBarBg(x, barY, barW, barH, 3)

        DrawGradientBar(x + 1, barY + 1, (barW - 2) * prog, barH - 2, 2,
            255, 180, 40, 230, 255, 220, 80, 230)
    else
        -- 弹药图标
        nvgFontSize(vg_, 18)
        nvgTextAlign(vg_, NVG_ALIGN_LEFT + NVG_ALIGN_MIDDLE)
        nvgFillColor(vg_, nvgRGBA(200, 200, 210, 180))
        nvgText(vg_, x, y + 10, "🔫", nil)

        -- 当前弹药（大数字）
        nvgFontSize(vg_, 36)
        nvgTextAlign(vg_, NVG_ALIGN_LEFT + NVG_ALIGN_BASELINE)

        if cur <= 6 then
            -- 低弹药：红色闪烁
            local pulse = math.abs(math.sin(animTime_ * 5.0))
            nvgFillColor(vg_, nvgRGBA(255, 60 + math.floor(pulse * 40), 60, 255))
        else
            nvgFillColor(vg_, nvgRGBA(255, 255, 255, 245))
        end
        nvgText(vg_, x + 24, y + 22, tostring(cur), nil)

        -- 分隔符 + 最大弹药
        nvgFontSize(vg_, 18)
        nvgFillColor(vg_, nvgRGBA(140, 145, 160, 200))
        local curWidth = nvgTextBounds(vg_, 0, 0, tostring(cur), nil)
        nvgText(vg_, x + 24 + curWidth + 4, y + 22, " / " .. tostring(max), nil)
    end
end

--- 波次信息（顶部中央，增强面板样式）
local function DrawWaveInfo(sw, sh)
    if font_ == -1 or getWaveInfo_ == nil then return end

    local wave, kills = getWaveInfo_()
    if wave == nil then return end

    local text = string.format("第 %d 波", wave)
    local subText = nil
    if kills then
        subText = string.format("击杀: %d", kills)
    end

    -- 面板背景
    local panelW = 200
    local panelH = subText and 42 or 28
    local panelX = (sw - panelW) * 0.5
    local panelY = 8

    nvgBeginPath(vg_)
    nvgRoundedRect(vg_, panelX, panelY, panelW, panelH, 6)
    nvgFillColor(vg_, nvgRGBA(10, 12, 18, 180))
    nvgFill(vg_)

    -- 底部边线装饰
    nvgBeginPath(vg_)
    nvgRoundedRect(vg_, panelX + 20, panelY + panelH - 2, panelW - 40, 2, 1)
    nvgFillColor(vg_, nvgRGBA(255, 200, 60, 120))
    nvgFill(vg_)

    -- Wave 文字
    nvgFontFaceId(vg_, font_)
    nvgFontSize(vg_, 18)
    nvgTextAlign(vg_, NVG_ALIGN_CENTER + NVG_ALIGN_TOP)
    nvgFillColor(vg_, nvgRGBA(255, 220, 80, 240))
    nvgText(vg_, sw * 0.5, panelY + 5, text, nil)

    -- Kills 文字
    if subText then
        nvgFontSize(vg_, 13)
        nvgFillColor(vg_, nvgRGBA(200, 200, 220, 190))
        nvgText(vg_, sw * 0.5, panelY + 25, subText, nil)
    end
end

--- 经验条 + 等级（波次面板下方）
local function DrawXPBar(sw, sh)
    if font_ == -1 or getXPInfo_ == nil then return end

    local level, pct = getXPInfo_()
    if level == nil then return end

    local barW = 180
    local barH = 8
    local x = (sw - barW) * 0.5
    local y = 56

    -- 等级标签
    nvgFontFaceId(vg_, font_)
    nvgFontSize(vg_, 13)
    nvgTextAlign(vg_, NVG_ALIGN_RIGHT + NVG_ALIGN_MIDDLE)
    nvgFillColor(vg_, nvgRGBA(80, 200, 255, 230))
    nvgText(vg_, x - 8, y + barH * 0.5, "⭐ Lv." .. tostring(level), nil)

    -- 经验条
    DrawBarBg(x, y, barW, barH, 4)

    -- 经验条填充（渐变青蓝）
    if pct > 0 then
        local fillW = (barW - 2) * math.min(pct, 1.0)
        DrawGradientBar(x + 1, y + 1, fillW, barH - 2, 3,
            30, 140, 220, 220,
            60, 220, 255, 220)
    end

    -- 百分比
    nvgFontSize(vg_, 10)
    nvgTextAlign(vg_, NVG_ALIGN_LEFT + NVG_ALIGN_MIDDLE)
    nvgFillColor(vg_, nvgRGBA(180, 210, 255, 190))
    nvgText(vg_, x + barW + 6, y + barH * 0.5, math.floor(pct * 100) .. "%", nil)
end

--- 流派联动面板（左侧中间）
local function DrawSynergyPanel(sw, sh)
    if font_ == -1 or getSynergyList_ == nil then return end

    local list = getSynergyList_()
    if #list == 0 then return end

    local panelX = 16
    local panelY = sh * 0.35
    local lineH = 22
    local maxShow = math.min(#list, 6)

    -- 面板背景
    local panelW = 160
    local panelH = maxShow * lineH + 12
    nvgBeginPath(vg_)
    nvgRoundedRect(vg_, panelX, panelY, panelW, panelH, 6)
    nvgFillColor(vg_, nvgRGBA(10, 12, 18, 160))
    nvgFill(vg_)

    -- 左侧色条
    nvgBeginPath(vg_)
    nvgRoundedRect(vg_, panelX, panelY, 3, panelH, 2)
    nvgFillColor(vg_, nvgRGBA(180, 120, 255, 180))
    nvgFill(vg_)

    nvgFontFaceId(vg_, font_)

    for i = 1, maxShow do
        local s = list[i]
        local ly = panelY + 6 + (i - 1) * lineH

        -- 阶级颜色
        local tr, tg, tb = 180, 180, 180
        if s.tier >= 6 then
            tr, tg, tb = 255, 180, 40    -- 金色
        elseif s.tier >= 4 then
            tr, tg, tb = 180, 100, 255   -- 紫色
        else
            tr, tg, tb = 80, 200, 120    -- 绿色
        end

        -- 图标
        nvgFontSize(vg_, 14)
        nvgTextAlign(vg_, NVG_ALIGN_LEFT + NVG_ALIGN_MIDDLE)
        nvgFillColor(vg_, nvgRGBA(255, 255, 255, 220))
        nvgText(vg_, panelX + 10, ly + lineH * 0.5, s.icon, nil)

        -- 标签名 + 计数
        nvgFontSize(vg_, 12)
        nvgFillColor(vg_, nvgRGBA(tr, tg, tb, 230))
        nvgText(vg_, panelX + 28, ly + lineH * 0.5,
            s.tag .. " (" .. s.count .. ")", nil)

        -- 效果简述
        nvgFontSize(vg_, 10)
        nvgFillColor(vg_, nvgRGBA(180, 185, 200, 170))
        nvgTextAlign(vg_, NVG_ALIGN_RIGHT + NVG_ALIGN_MIDDLE)
        nvgText(vg_, panelX + panelW - 8, ly + lineH * 0.5, s.label, nil)
    end
end

--- 浮动伤害数字（带缩放入场动画）
local function DrawDamageNumbers(sw, sh)
    if font_ == -1 then return end
    local cam = nil
    if getCamera_ then cam = getCamera_() end
    if cam == nil then return end

    local now = time.elapsedTime

    local i = 1
    while i <= #damageNumbers_ do
        local dn = damageNumbers_[i]
        local elapsed = now - dn.spawnTime

        if elapsed > DMG_NUM_DURATION then
            table.remove(damageNumbers_, i)
        else
            local screenPoint = cam:WorldToScreenPoint(dn.worldPos)
            local sx = screenPoint.x * sw + dn.offsetX
            local sy = screenPoint.y * sh - elapsed * DMG_NUM_RISE

            if screenPoint.x > 0.02 and screenPoint.x < 0.98
               and screenPoint.y > 0.02 and screenPoint.y < 0.98 then

                -- 淡出
                local fadeT = elapsed / DMG_NUM_DURATION
                local alpha = math.floor(255 * math.max(0, 1.0 - fadeT * fadeT))

                -- 入场缩放（前 0.15 秒弹出效果）
                local scale = 1.0
                if elapsed < 0.15 then
                    local t = elapsed / 0.15
                    scale = 0.5 + 0.7 * t - 0.2 * t * t  -- 先大后稳
                end

                -- 颜色和大小由类型决定
                local r, g, b = 255, 255, 255
                local fontSize = 18
                local text = tostring(dn.damage)

                if dn.isWeakpoint and dn.isCrit then
                    r, g, b = 255, 100, 30
                    fontSize = 30
                    text = text .. "!!"
                elseif dn.isWeakpoint then
                    r, g, b = 255, 60, 60
                    fontSize = 24
                    text = text .. "!"
                elseif dn.isCrit then
                    r, g, b = 255, 220, 50
                    fontSize = 26
                    text = text .. "!"
                end

                if dn.isKill then
                    fontSize = fontSize + 4
                end

                fontSize = fontSize * scale

                nvgFontFaceId(vg_, font_)
                nvgFontSize(vg_, fontSize)
                nvgTextAlign(vg_, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)

                -- 描边（加粗阴影）
                nvgFillColor(vg_, nvgRGBA(0, 0, 0, math.floor(alpha * 0.6)))
                nvgText(vg_, sx + 1, sy + 1, text, nil)
                nvgText(vg_, sx - 1, sy + 1, text, nil)

                -- 正文
                nvgFillColor(vg_, nvgRGBA(r, g, b, alpha))
                nvgText(vg_, sx, sy, text, nil)
            end

            i = i + 1
        end
    end
end

--- 拾取通知（屏幕中下方浮出）
local function DrawPickupNotifs(sw, sh)
    if font_ == -1 then return end

    local now = time.elapsedTime
    local baseY = sh * 0.72
    local i = 1

    while i <= #pickupNotifs_ do
        local n = pickupNotifs_[i]
        local elapsed = now - n.spawnTime
        if elapsed > NOTIF_DURATION then
            table.remove(pickupNotifs_, i)
        else
            -- 入场滑动 + 淡出
            local entryT = math.min(elapsed / 0.3, 1.0)
            local fadeT = math.max(0, (elapsed - NOTIF_DURATION + 0.5) / 0.5)
            local alpha = math.floor(255 * (1.0 - fadeT) * entryT)
            local offsetY = (1.0 - entryT) * 20

            local y = baseY - (i - 1) * 28 - offsetY

            nvgFontFaceId(vg_, font_)
            nvgFontSize(vg_, 16)
            nvgTextAlign(vg_, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)

            -- 背景条
            local textW = nvgTextBounds(vg_, 0, 0, n.text, nil)
            local bgW = textW + 24
            local bgH = 24
            nvgBeginPath(vg_)
            nvgRoundedRect(vg_, sw * 0.5 - bgW * 0.5, y - bgH * 0.5, bgW, bgH, 6)
            nvgFillColor(vg_, nvgRGBA(n.r, n.g, n.b, math.floor(alpha * 0.35)))
            nvgFill(vg_)

            -- 文字
            nvgFillColor(vg_, nvgRGBA(n.r, n.g, n.b, alpha))
            nvgText(vg_, sw * 0.5, y, n.text, nil)

            i = i + 1
        end
    end
end

--- 属性变化提示（屏幕右中部）
local function DrawStatChanges(sw, sh)
    if font_ == -1 then return end

    local now = time.elapsedTime
    local baseX = sw - 20
    local baseY = sh * 0.40
    local i = 1

    while i <= #statChanges_ do
        local s = statChanges_[i]
        local elapsed = now - s.spawnTime
        if elapsed > STAT_CHANGE_DURATION then
            table.remove(statChanges_, i)
        else
            local entryT = math.min(elapsed / 0.25, 1.0)
            local fadeT = math.max(0, (elapsed - STAT_CHANGE_DURATION + 0.4) / 0.4)
            local alpha = math.floor(230 * (1.0 - fadeT) * entryT)
            local offsetX = (1.0 - entryT) * 30

            local y = baseY + (i - 1) * 22
            local x = baseX + offsetX

            nvgFontFaceId(vg_, font_)
            nvgFontSize(vg_, 13)
            nvgTextAlign(vg_, NVG_ALIGN_RIGHT + NVG_ALIGN_MIDDLE)

            -- 正面=绿色，负面=红色
            if s.positive then
                nvgFillColor(vg_, nvgRGBA(80, 255, 120, alpha))
            else
                nvgFillColor(vg_, nvgRGBA(255, 80, 80, alpha))
            end
            nvgText(vg_, x, y, s.text, nil)

            i = i + 1
        end
    end
end

--- 拾取提示（屏幕下方中央，靠近掉落物时显示）
local function DrawPickupPrompt(sw, sh)
    if font_ == -1 or getNearestPickup_ == nil then return end

    local info = getNearestPickup_()
    if info == nil then return end

    local def = ItemDatabase.Get(info.itemId)
    if def == nil then return end

    local rc = ItemDatabase.GetRarityColor(def.rarity)
    local rarityName = ItemDatabase.RarityNames[def.rarity] or ""

    -- 面板位置（屏幕下方中央偏上）
    local panelW = 240
    local panelH = 70
    local panelX = (sw - panelW) * 0.5
    local panelY = sh * 0.62

    -- 面板背景
    nvgBeginPath(vg_)
    nvgRoundedRect(vg_, panelX, panelY, panelW, panelH, 10)
    nvgFillColor(vg_, nvgRGBA(12, 14, 22, 220))
    nvgFill(vg_)

    -- 稀有度边框
    nvgBeginPath(vg_)
    nvgRoundedRect(vg_, panelX + 0.5, panelY + 0.5, panelW - 1, panelH - 1, 10)
    nvgStrokeColor(vg_, nvgRGBA(rc[1], rc[2], rc[3], 180))
    nvgStrokeWidth(vg_, 1.5)
    nvgStroke(vg_)

    -- 顶部色条
    nvgBeginPath(vg_)
    nvgRoundedRect(vg_, panelX + 10, panelY, panelW - 20, 3, 1)
    nvgFillColor(vg_, nvgRGBA(rc[1], rc[2], rc[3], 200))
    nvgFill(vg_)

    nvgFontFaceId(vg_, font_)

    -- 图标 + 名称
    nvgFontSize(vg_, 18)
    nvgTextAlign(vg_, NVG_ALIGN_CENTER + NVG_ALIGN_TOP)
    nvgFillColor(vg_, nvgRGBA(rc[1], rc[2], rc[3], 255))
    nvgText(vg_, panelX + panelW * 0.5, panelY + 10, def.icon .. " " .. def.name, nil)

    -- 稀有度
    nvgFontSize(vg_, 12)
    nvgFillColor(vg_, nvgRGBA(180, 185, 200, 180))
    nvgText(vg_, panelX + panelW * 0.5, panelY + 32, rarityName, nil)

    -- 按键提示（闪烁效果）
    local pulse = math.abs(math.sin(animTime_ * 3.0))
    local promptAlpha = math.floor(160 + pulse * 95)
    nvgFontSize(vg_, 15)
    nvgFillColor(vg_, nvgRGBA(255, 220, 80, promptAlpha))
    nvgText(vg_, panelX + panelW * 0.5, panelY + 48, "按 F 拾取", nil)
end

-- ============================================================================
-- 渲染
-- ============================================================================

---@param eventType string
---@param eventData VariantMap
function HandleHUDRender(eventType, eventData)
    if vg_ == nil then return end

    local g = GetGraphics()
    local w = g:GetWidth()
    local h = g:GetHeight()
    local dpr = g:GetDPR()

    nvgBeginFrame(vg_, w / dpr, h / dpr, dpr)

    local sw = w / dpr
    local sh = h / dpr

    animTime_ = animTime_ + 0.016  -- ~60fps 估算

    DrawCrosshair(sw, sh)
    DrawHealthBar(sw, sh)
    DrawAmmoDisplay(sw, sh)
    DrawHitMarker(sw, sh)

    if getWaveInfo_ then
        DrawWaveInfo(sw, sh)
    end

    DrawXPBar(sw, sh)
    DrawSynergyPanel(sw, sh)
    DrawDamageNumbers(sw, sh)
    DrawPickupNotifs(sw, sh)
    DrawStatChanges(sw, sh)
    DrawPickupPrompt(sw, sh)

    nvgEndFrame(vg_)
end

-- ============================================================================
-- 公开接口
-- ============================================================================

--- 初始化 HUD
---@param getHealthPercentFn function
---@param getWaveInfoFn function|nil
---@param getCameraFn function|nil
---@param getArmorInfoFn function|nil
---@param getXPInfoFn function|nil
---@param getSynergyListFn function|nil  返回流派联动列表
---@param getNearestPickupFn function|nil  返回最近可拾取物品信息
function HUD.Init(getHealthPercentFn, getWaveInfoFn, getCameraFn, getArmorInfoFn, getXPInfoFn, getSynergyListFn, getNearestPickupFn)
    vg_ = nvgCreate(1)
    if vg_ == nil then
        print("[HUD] ERROR: Failed to create NanoVG context")
        return
    end

    font_ = nvgCreateFont(vg_, "hud", "Fonts/MiSans-Regular.ttf")
    if font_ == -1 then
        print("[HUD] WARNING: Font load failed")
    end

    getHealthPercent_ = getHealthPercentFn
    getArmorInfo_ = getArmorInfoFn
    getWaveInfo_ = getWaveInfoFn
    getCamera_ = getCameraFn
    getXPInfo_ = getXPInfoFn
    getSynergyList_ = getSynergyListFn
    getNearestPickup_ = getNearestPickupFn
    damageNumbers_ = {}
    animTime_ = 0

    SubscribeToEvent(vg_, "NanoVGRender", "HandleHUDRender")

    print("[HUD] Initialized (enhanced)")
end

--- 添加浮动伤害数字
---@param worldPos Vector3
---@param damage number
---@param isCrit boolean
---@param isWeakpoint boolean
---@param isKill boolean|nil
function HUD.AddDamageNumber(worldPos, damage, isCrit, isWeakpoint, isKill)
    damageNumbers_[#damageNumbers_ + 1] = {
        worldPos = Vector3(worldPos.x, worldPos.y + 0.3, worldPos.z),
        damage = damage,
        isCrit = isCrit,
        isWeakpoint = isWeakpoint,
        isKill = isKill or false,
        spawnTime = time.elapsedTime,
        offsetX = (math.random() - 0.5) * 24,
    }
end

--- 添加拾取通知（屏幕中下方弹出）
---@param icon string  物品图标 emoji
---@param name string  物品名称
---@param rarityColor table|nil  { r, g, b }
function HUD.AddPickupNotif(icon, name, rarityColor)
    local rc = rarityColor or { 255, 220, 80 }
    -- 移除最旧的通知（保持队列长度）
    while #pickupNotifs_ >= NOTIF_MAX do
        table.remove(pickupNotifs_, 1)
    end
    pickupNotifs_[#pickupNotifs_ + 1] = {
        text = icon .. " " .. name,
        r = rc[1], g = rc[2], b = rc[3],
        spawnTime = time.elapsedTime,
    }
end

--- 添加属性变化提示（屏幕右侧浮出）
---@param statName string  属性名
---@param oldVal number    旧值
---@param newVal number    新值
function HUD.AddStatChange(statName, oldVal, newVal)
    local diff = newVal - oldVal
    if math.abs(diff) < 0.001 then return end

    while #statChanges_ >= STAT_CHANGE_MAX do
        table.remove(statChanges_, 1)
    end

    local sign = diff > 0 and "+" or ""
    local valStr
    if math.abs(diff) < 1 then
        valStr = sign .. string.format("%.0f%%", diff * 100)
    else
        valStr = sign .. string.format("%.1f", diff)
    end

    statChanges_[#statChanges_ + 1] = {
        text = statName .. " " .. valStr,
        positive = diff > 0,
        spawnTime = time.elapsedTime,
    }
end

--- 清理
function HUD.Shutdown()
    if vg_ then
        nvgDelete(vg_)
        vg_ = nil
    end
end

return HUD
