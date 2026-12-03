-- Klevix terminal settings. Change anything here; see https://wezterm.org/config/
local wezterm = require 'wezterm'
local config = wezterm.config_builder()

config.font = wezterm.font_with_fallback { 'JetBrains Mono', 'Noto Color Emoji' }
config.font_size = 11.5
config.window_background_opacity = 0.92
config.window_padding = { left = 12, right = 12, top = 10, bottom = 8 }
config.hide_tab_bar_if_only_one_tab = true
config.use_fancy_tab_bar = false
config.default_cursor_style = 'BlinkingBar'

config.colors = {
  foreground = '#F5F7FB',
  background = '#0B0F1A',
  cursor_bg = '#FF7A2F',
  cursor_border = '#FF7A2F',
  cursor_fg = '#0B0F1A',
  selection_bg = '#FF7A2F',
  selection_fg = '#0B0F1A',
  ansi = { '#151B2B', '#F2555A', '#3DD68C', '#F0B23E', '#5B8DEF', '#C77DFF', '#4FD1C5', '#C9CED8' },
  brights = { '#5B667C', '#FF7A85', '#6BE3A8', '#FFCB6B', '#82AAFF', '#D6A2FF', '#7FE5DA', '#F5F7FB' },
}

return config
