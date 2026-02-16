local config = {
    highlight_word = {
        enable = true,
        min_length = 1,
        max_length = 100,
        hl = {
            cursor = "Search",
            other = "Search",
            cursor_priority = 301,
            other_priority = 301,
        },
        disabled_buftypes = { "terminal" },
    },
    highlight_selected = {
        enable = true,
        hl = {
            selected = "VisualSelected",
            selected_priority = 302,
        },
        disabled_buftypes = { "terminal" },
    },
}

return config
