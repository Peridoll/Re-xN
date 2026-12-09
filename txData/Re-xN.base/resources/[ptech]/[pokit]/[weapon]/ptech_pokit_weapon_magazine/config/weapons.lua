return {
  weaponStorage = {
    -- One original inventory slot is 2 x 2 cells. Weight overrides use grams.
    defaults = { width = 2, height = 2, maxStack = 1 },
    throwables = { width = 1, height = 2, maxStack = 64 },

    -- Use '#' for occupied cells and '.' for gaps. The rows must match width and height.
    -- Weapons without a weight override use their existing weapon definition.
    weapons = {
      WEAPON_PISTOL = { width = 2, height = 2, weight = 1130, maxStack = 1 },
      WEAPON_CARBINERIFLE = {
        width = 5, height = 2, maxStack = 1,
        shape = { '#####', '.##..' },
      },
    },
  },
}
