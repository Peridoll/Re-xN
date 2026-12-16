return {
  holdMs = 260,
  handOverrides = {
    WEAPON_COMPACTLAUNCHER = 1, WEAPON_DOUBLEACTION = 1, WEAPON_MICROSMG = 1, WEAPON_MINISMG = 1,
    WEAPON_RAYPISTOL = 1, WEAPON_SAWNOFFSHOTGUN = 1, WEAPON_STUNGUN = 1,
    WEAPON_BAT = 2, WEAPON_BATTLEAXE = 2, WEAPON_GOLFCLUB = 2, WEAPON_POOLCUE = 2,
    WEAPON_FIREEXTINGUISHER = 2,
  },
  slots = {
    { id = 'head', label = '頭' },
    { id = 'torso', label = '胴' },
    { id = 'legs', label = '脚' },
    { id = 'feet', label = '足' },
    { id = 'outfit', label = 'コーデ' },
    { id = 'leftHand', label = '左手', kind = 'hand', key = '1' },
    { id = 'rightHand', label = '右手', kind = 'hand', key = '2' },
    { id = 'ammoPouch', label = '弾薬ポーチ', kind = 'ammoPouch', row = 1, column = 4 },
  },
  pouchItems = { paperbag = true },
  ammoPouchRows = { pokit_magazine_pouch = 1 },
}
