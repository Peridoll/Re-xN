// SPDX-License-Identifier: GPL-3.0-or-later
// Apply the PoKit UI edits to the stock ox_inventory v2.48.1 web build.
// Usage: node apply-pokit-ui.cjs /path/to/stock/web/build /path/to/output

const fs = require('node:fs');
const path = require('node:path');

const [stockBuild, output] = process.argv.slice(2);
if (!stockBuild || !output) throw new Error('Pass the stock build directory and output directory.');

const patches = {
  "index.html": [
    {
      "before": "dy>\n    <div id=\"root\"></div>\n  </body>\n</html>\n",
      "after": "dy>\n    <div id=\"root\"></div>\n    <script src=\"./assets/pockit-modules.js\"></script>\n  </body>\n</html>\n"
    }
  ],
  "assets/index.js": [
    {
      "before": "nventoryType:n,inventoryGroups:r},i)=>{let a=rr(),o=Ql(),s=(0,x.",
      "after": "nventoryType:n,inventoryGroups:r,pokitPlacement},i)=>{let a=rr(),o=Ql(),s=(0,x."
    },
    {
      "before": "&n===`player`&&tu(e)},className:`inventory-slot`,style:{filter:!Cl(e,{type:n,groups:r})|",
      "after": "&n===`player`&&tu(e)},className:pokitPlacement ? [\"inventory-slot\",pokitPlacement.empty ? \"pokit-grid-empty\" : \"pokit-grid-item\",pokitPlacement.narrow ? \"pokit-grid-narrow\" : \"\"].join(\" \") : `inventory-slot`,\"data-pockit-player-slot\":n===`player`&&t===Zl.getState().inventory.leftInventory.id&&Tl(e)?e.slot:void 0,\"data-pockit-equipped\":n===`player`&&e.metadata?.pockitEquipment?`true`:void 0,style:{...pokitPlacement?.style,filter:!Cl(e,{type:n,groups:r})|"
    },
    {
      "before": "5}),s=$l(e=>e.inventory.isBusy);return(0,x.useEffect)(()=>{o&&o.",
      "after": "5}),s=$l(e=>e.inventory.isBusy);\n  const [pokitGrid, setPokitGrid] = x.useState(() => window.pokitGrid);\n  const [pokitLayout, setPokitLayout] = x.useState(null);\n  const layoutKey = pokitGrid?.key(e);\n  eu(\"pokitGrid:ready\", () => setPokitGrid(window.pokitGrid));\n  x.useEffect(() => {\n    if (!layoutKey) return;\n    let active = true;\n    pokitGrid.layout(e).then((value) => {\n      if (active) setPokitLayout({ key: layoutKey, value });\n    });\n    return () => { active = false; };\n  }, [layoutKey, pokitGrid]);\n  const packed = pokitLayout?.key === layoutKey ? pokitLayout?.value : null;\n  return(0,x.useEffect)(()=>{o&&o."
    },
    {
      "before": ")]}),(0,z.jsx)(`div`,{className:`inventory-grid-container`,ref:i,children:(0,z.jsx)(z.Fragment,{children:e",
      "after": ")]}),(0,z.jsx)(`div`,{className: packed ? \"inventory-grid-container pokit-grid-container\" : \"inventory-grid-container\",\n    ref: i,\n    style: packed ? {\n      gridTemplateColumns: \"repeat(\" + packed.columns + \", var(--pokit-cell-w))\",\n      gridTemplateRows: \"repeat(\" + packed.rows + \", var(--pokit-cell-h))\",\n    } : undefined,\n    children: packed ? packed.placements.map((cell) => {\n      if (!cell.slot) return z.jsx(\"div\", { className: \"pokit-grid-space\", style: cell.style, \"aria-hidden\": true }, cell.key);\n      return z.jsx(kh, {\n        item: e.items[cell.slot - 1] || { slot: cell.slot },\n        inventoryType: e.type,\n        inventoryGroups: e.groups,\n        inventoryId: e.id,\n        pokitPlacement: cell,\n      }, cell.key);\n    }) : (0,z.jsx)(z.Fragment,{children:e"
    },
    {
      "before": "oups:e.groups,inventoryId:e.id},`${e.type}-${e.id}-${t.slot}`))})})]})})},Nh=()=>(0,z.jsx)(Mh",
      "after": "oups:e.groups,inventoryId:e.id},e.type + \"-\" + e.id + \"-\" + t.slot))})})]})})},Nh=()=>(0,z.jsx)(Mh"
    },
    {
      "before": "l(i),e(Ll({leftInventory:r}))}),Sl(`uiLoaded`,{}),eu(`closeInventory`,()=>{t.dis",
      "after": "l(i),e(Ll({leftInventory:r}))}),window.pokitInventoryReady?.(),eu(`pockitInventory:addItemDefinitions`,e=>Object.assign(hl,e)),eu(`closeInventory`,()=>{t.dis"
    }
  ]
};

const updated = Object.entries(patches).map(([file, entries]) => {
  let content = fs.readFileSync(path.join(stockBuild, file), 'utf8').replace(/\r\n/g, '\n');
  for (const { before, after } of entries) {
    if (content.split(before).length !== 2) throw new Error(`Unexpected ox_inventory build: ${file}`);
    content = content.replace(before, () => after);
  }
  return [file, content];
});

fs.mkdirSync(path.join(output, 'assets'), { recursive: true });
fs.copyFileSync(path.join(stockBuild, 'assets/index.css'), path.join(output, 'assets/index.css'));
fs.copyFileSync(path.join(__dirname, 'build/assets/pockit-modules.js'), path.join(output, 'assets/pockit-modules.js'));
for (const [file, content] of updated) fs.writeFileSync(path.join(output, file), content);
