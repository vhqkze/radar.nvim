local M = {}
local config = require("radar.config")
local temp = nil

---@class CursorWord
---@field text string
---@field lnum integer line number, 1-based
---@field byteidx integer byte index in the line, 1-based

---@class RadarSelected
---@field text string
---@field lnum integer line number, 1-based
---@field byteidx integer byte index in the line, 1-based

local ns_radar_word = vim.api.nvim_create_namespace("RadarWord")
local ns_radar_selected = vim.api.nvim_create_namespace("RadarSelected")

local function set_hl()
    vim.api.nvim_set_hl(0, "RadarCursorWord", { link = "Search" })
    vim.api.nvim_set_hl(0, "RadarCursorWordCr", { link = "Search" })
    vim.api.nvim_set_hl(0, "RadarVisualSelected", { link = "Visual" })
end

local function is_word_char(char)
    return vim.fn.match(char, "^\\k$") == 0
end

---@return CursorWord?
local function get_cursor_word(mode)
    local charpos = vim.fn.getcharpos(".")
    local line, char_idx = charpos[2], charpos[3]
    local line_content = vim.api.nvim_get_current_line()
    local ok, line_length = pcall(vim.fn.strcharlen, line_content)
    if not ok then
        return nil
    end
    local start = char_idx
    local finish = mode == "i" and char_idx - 1 or char_idx
    if mode ~= "i" and not is_word_char(vim.fn.slice(line_content, start - 1, finish)) then
        return nil
    end
    while start >= 1 and is_word_char(vim.fn.slice(line_content, start - 2, start - 1)) do
        start = start - 1
    end
    while finish <= line_length and is_word_char(vim.fn.slice(line_content, finish, finish + 1)) do
        finish = finish + 1
    end
    if start > finish then
        return nil
    end
    local word = vim.fn.slice(line_content, start - 1, finish)
    local col_start = vim.fn.byteidx(line_content, start - 1) + 1
    return { text = word, lnum = line, byteidx = col_start }
end

---@param buf number
---@param topline number
---@param botline number
---@param word CursorWord
local function highlight_word(buf, topline, botline, word)
    local pattern = "\\C\\V\\<" .. vim.fn.escape(word.text, "\\") .. "\\>"
    local matched = vim.fn.matchbufline(buf, pattern, topline, botline)
    if #matched < 0 then
        return
    end
    local length = word.text:len()
    for _, m in ipairs(matched) do
        if m.lnum == word.lnum and m.byteidx + 1 == word.byteidx then
            vim.hl.range(buf, ns_radar_word, "RadarCursorWordCr", { m.lnum - 1, m.byteidx }, { m.lnum - 1, m.byteidx + length }, { priority = 301 })
        else
            vim.hl.range(buf, ns_radar_word, "RadarCursorWord", { m.lnum - 1, m.byteidx }, { m.lnum - 1, m.byteidx + length }, { priority = 301 })
        end
    end
end

---@return RadarSelected?
local function get_selected(mode)
    if not mode:match("[vV\x16]") then
        return
    end
    local pos1, pos2 = vim.fn.getpos("v"), vim.fn.getpos(".")
    if pos1[2] ~= pos2[2] then
        return nil
    end
    local col1, col2 = math.min(pos1[3], pos2[3]), math.max(pos1[3], pos2[3])
    col1 = mode == "V" and 1 or col1
    local content = vim.api.nvim_get_current_line()
    if mode == "V" then
        return { text = content, lnum = pos1[2], byteidx = 1 }
    else
        -- 选中文本开始的字符索引，从1开始
        local c1 = vim.fn.charidx(content, col1 - 1) + 1
        -- 选中文本结束的字符索引，从1开始
        local c2 = vim.fn.charidx(content, col2 - 1) + 1
        local text = vim.fn.slice(content, c1 - 1, c2)
        return { text = text, lnum = pos1[2], byteidx = col1 }
    end
end

---@param buf number
---@param topline number
---@param botline number
---@param selected RadarSelected
local function highlight_selected(buf, topline, botline, selected)
    local pattern = "\\C\\V" .. vim.fn.escape(selected.text, "\\")
    local matched = vim.fn.matchbufline(buf, pattern, topline, botline)
    local length = selected.text:len()
    for _, m in ipairs(matched) do
        if m.lnum == selected.lnum and m.byteidx + 1 == selected.byteidx then
            -- 不需要处理高亮，因为已经有 visual 高亮
        else
            -- 高亮优先级需要大于word的高亮优先级
            vim.hl.range(
                buf,
                ns_radar_selected,
                "RadarVisualSelected",
                { m.lnum - 1, m.byteidx },
                { m.lnum - 1, m.byteidx + length },
                { priority = 302 }
            )
        end
    end
end

function M.setup(opts)
    local merged_config = vim.tbl_deep_extend("force", config, opts or {})
    for k, v in pairs(merged_config) do
        config[k] = v
    end

    set_hl()
    vim.api.nvim_create_autocmd("ColorScheme", { callback = set_hl })

    vim.keymap.set({ "n" }, "<leader>cl", function()
        vim.notify(vim.inspect(temp), vim.log.levels.INFO, { title = "radar" })
    end)

    if config.highlight_word.enable then
        vim.api.nvim_set_decoration_provider(ns_radar_word, {
            on_win = function(_, win, buf, _, _)
                if win ~= vim.api.nvim_get_current_win() then
                    temp = { win = win, cur = vim.api.nvim_get_current_win() }
                    return
                end
                local win_info = vim.fn.getwininfo(win)[1]
                local topline, botline = win_info.topline, win_info.botline
                local mode = vim.api.nvim_get_mode().mode
                local word = get_cursor_word(mode)
                if vim.list_contains(config.highlight_word.disabled_buftypes, vim.bo.buftype) then
                    return
                end
                vim.api.nvim_buf_clear_namespace(buf, ns_radar_word, 0, -1)
                if word and vim.fn.strcharlen(word.text) >= 1 then
                    temp = { win = win, buf = buf, topline = topline, botline = botline, word = word }
                    highlight_word(buf, topline, botline, word)
                end
            end,
        })
    end
    if config.highlight_selected.enable then
        vim.api.nvim_set_decoration_provider(ns_radar_selected, {
            on_win = function(_, win, buf, _, _)
                if win ~= vim.api.nvim_get_current_win() then
                    temp = { win = win, cur = vim.api.nvim_get_current_win() }
                    return
                end
                local win_info = vim.fn.getwininfo(win)[1]
                local topline, botline = win_info.topline, win_info.botline
                local mode = vim.api.nvim_get_mode().mode
                local selected = get_selected(mode)
                if vim.list_contains(config.highlight_selected.disabled_buftypes, vim.bo.buftype) then
                    return
                end
                vim.api.nvim_buf_clear_namespace(buf, ns_radar_selected, 0, -1)
                if selected and vim.trim(selected.text) ~= "" then
                    temp = { win = win, buf = buf, topline = topline, botline = botline, selected = selected }
                    highlight_selected(buf, topline, botline, selected)
                end
            end,
        })
    end
end

return M
