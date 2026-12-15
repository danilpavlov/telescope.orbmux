local telescope = require("telescope")

orb.command("Telescope", telescope.open, { desc = "Find Orbmux threads" })
-- Plug v1 takes a single literal character after <prefix>.
orb.keymap.set("<prefix> ", "<cmd>Telescope<cr>", { desc = "Space · Find Orbmux threads" })
