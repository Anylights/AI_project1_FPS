-- ============================================================================
-- EditorHistory.lua - 撤销/重做系统
-- 基于命令模式：每个操作记录 {undo(), redo(), desc}
-- ============================================================================

local EditorHistory = {}

local undoStack_ = {}
local redoStack_ = {}
local MAX_HISTORY = 50

--- 清空历史
function EditorHistory.Clear()
    undoStack_ = {}
    redoStack_ = {}
end

--- 记录一个操作（执行 redo 操作并压入 undo 栈）
---@param action table  { undo=function, redo=function, desc=string }
---@param skipExec boolean|nil  如果 true，不执行 redo（操作已执行）
function EditorHistory.Record(action, skipExec)
    if not skipExec then
        action.redo()
    end
    table.insert(undoStack_, action)
    if #undoStack_ > MAX_HISTORY then
        table.remove(undoStack_, 1)
    end
    -- 新操作清空 redo 栈
    redoStack_ = {}
end

--- 撤销
---@return string|nil  被撤销操作的描述
function EditorHistory.Undo()
    if #undoStack_ == 0 then return nil end
    local action = table.remove(undoStack_)
    action.undo()
    table.insert(redoStack_, action)
    return action.desc
end

--- 重做
---@return string|nil  被重做操作的描述
function EditorHistory.Redo()
    if #redoStack_ == 0 then return nil end
    local action = table.remove(redoStack_)
    action.redo()
    table.insert(undoStack_, action)
    return action.desc
end

--- 是否可撤销
---@return boolean
function EditorHistory.CanUndo()
    return #undoStack_ > 0
end

--- 是否可重做
---@return boolean
function EditorHistory.CanRedo()
    return #redoStack_ > 0
end

--- 获取栈信息（用于 UI 显示）
---@return number, number  undoCount, redoCount
function EditorHistory.GetCounts()
    return #undoStack_, #redoStack_
end

return EditorHistory
