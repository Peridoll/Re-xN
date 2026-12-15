return {
  pokit_clothing = {
    label = '服',
    description = '使用するたびに着脱します。',
    weight = 0,
    stack = false,
    consume = 0,
    close = false,
    client = { export = 'ptech_pokit_core.UseClothing', image = 'armor.png' },
  },
  pokit_outfit = {
    label = 'コーデ',
    description = '使用するたびに一式を着脱します。/pokitunpack で服を取り出せます。',
    weight = 0,
    stack = false,
    consume = 0,
    close = false,
    equipmentSlot = 'outfit',
    client = { export = 'ptech_pokit_core.UseClothing', image = 'paperbag.png' },
  },
}
