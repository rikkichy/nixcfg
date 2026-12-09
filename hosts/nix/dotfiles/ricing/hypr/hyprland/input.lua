local vars = require("variables")

hl.config({
    input = {
        kb_layout          = "us,ru",
        kb_options         = "grp:alt_shift_toggle",
        repeat_delay       = 250,
        repeat_rate        = 35,
        focus_on_close     = 1,

        accel_profile      = "flat",
        force_no_accel     = true,
        scroll_factor      = 2.0,

        touchpad           = {
            natural_scroll       = true,
            disable_while_typing = vars.touchpadDisableTyping,
            scroll_factor        = vars.touchpadScrollFactor,
        },
    },

    binds = {
        scroll_event_delay = 0,
        hide_special_on_workspace_change = true,
    },

    cursor = {
        hotspot_padding = 1,
        hide_on_touch   = false,
    },
})
