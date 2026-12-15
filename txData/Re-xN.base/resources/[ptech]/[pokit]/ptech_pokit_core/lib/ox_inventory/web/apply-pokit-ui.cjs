// SPDX-License-Identifier: GPL-3.0-or-later
// Apply the PoKit UI edits to the stock ox_inventory v2.48.1 web build.
// Usage: node apply-pokit-ui.cjs /path/to/stock/web/build /path/to/output

const fs = require('node:fs');
const path = require('node:path');

const [stockBuild, output] = process.argv.slice(2);
if (!stockBuild || !output) throw new Error('Pass the stock build directory and output directory.');

const quantityPicker = `pokitQuantity=(amount, setAmount, input)=>{
  const steps = [-1, 1, -10, 10, -100, 100];
  return z.jsxs("div", {
    className: "pokit-quantity",
    children: [
      z.jsxs("label", { className: "pokit-quantity-label", children: ["数量", input] }),
      z.jsx("div", {
        className: "pokit-quantity-steps",
        role: "group",
        "aria-label": "数量を増減",
        children: steps.map(step => z.jsx("button", {
          type: "button",
          className: "pokit-quantity-button",
          disabled: step < 0 ? amount <= 1 : amount >= Number.MAX_SAFE_INTEGER,
          "aria-label": step < 0 ? "数量を" + Math.abs(step) + "減らす" : "数量を" + step + "増やす",
          onClick: () => setAmount(Math.max(1, amount + step)),
          children: (step < 0 ? "−" : "+") + Math.abs(step),
        }, step)),
      }),
      z.jsx("button", {
        type: "button",
        className: "pokit-quantity-button pokit-quantity-all",
        "aria-pressed": amount === 0,
        title: "ドラッグ移動の数量を全量に設定",
        onClick: () => setAmount(0),
        children: "全量移動",
      }),
    ],
  });
},`;

const quantityInputStart = '(0,z.jsx)(`input`,{className:`inventory-control-input`,type:`text`,ref:o,value:i,';
const quantityInputEnd = '},min:0}),(0,z.jsx)(`button`,{className:`inventory-control-button`,ref:e=>{c(e)}';
const quantityPatches = [
  {
    before: 'Bm=()=>{let e=$l(q)',
    after: quantityPicker + 'Bm=()=>{let e=$l(q)',
  },
  {
    before: 'i=parseInt(Rm(e),10)||0;a(Lm(i)),t(Fl(i)),s.current=r};return',
    after: `i=Math.min(Number.MAX_SAFE_INTEGER,parseInt(Rm(e),10)||0);a(Lm(i)),t(Fl(i)),s.current=r};
  const setQuantity = count => {
    const value = String(Math.min(Number.MAX_SAFE_INTEGER, count));
    u(value, value.length);
  };
  return`,
  },
  {
    before: quantityInputStart,
    after: 'pokitQuantity(e,setQuantity,' + quantityInputStart + 'inputMode:"numeric",onFocus:event=>event.currentTarget.select(),',
  },
  {
    before: quantityInputEnd,
    after: quantityInputEnd.replace('},min:0}),', '}})),'),
  },
];

const quantityStyles = `
.pokit-quantity {
  display: grid;
  gap: 0.28rem;
  width: 100%;
  min-width: 0;
}

.pokit-quantity-label {
  display: grid;
  gap: 0.25rem;
  min-width: 0;
  color: var(--pokit-theme-text, #c1c2c5);
  font-size: 0.76rem;
  font-weight: 600;
}

.inventory-control .pokit-quantity .inventory-control-input {
  box-sizing: border-box;
  width: 100%;
  min-width: 0;
  padding: 0.42rem 0.2rem;
  font-size: 1rem;
  font-variant-numeric: tabular-nums;
}

.pokit-quantity-steps {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 0.2rem;
}

.pokit-quantity-button {
  min-width: 0;
  min-height: 1.7rem;
  padding: 0.15rem;
  border: 1px inset var(--pokit-theme-border, #0003);
  border-radius: 4px;
  color: var(--pokit-theme-text-strong, #fff);
  background: var(--pokit-theme-slot, #0c0c0c66);
  font: inherit;
  font-size: 0.73rem;
  font-weight: 600;
  font-variant-numeric: tabular-nums;
  cursor: pointer;
}

.pokit-quantity-button:disabled {
  opacity: 0.48;
  cursor: default;
}

.pokit-quantity-button:hover:not(:disabled) {
  background: var(--pokit-theme-control-hover, #0c0c0ccc);
}

.pokit-quantity-button:focus-visible {
  outline: 2px solid var(--pokit-theme-focus, #fff6);
  outline-offset: 1px;
}

.pokit-quantity-all[aria-pressed="true"] {
  border-color: var(--pokit-theme-focus, #fff6);
  background: var(--pokit-theme-menu, #22232c);
}

.pokit-quantity-all[aria-pressed="true"]:hover { background: var(--pokit-theme-menu-hover, #33343f); }
`;

const walletComponents = `
function pokitWalletBalances(items) {
  const wallet = {};
  for (const item of Object.values(items)) {
    if (item?.slot === -1) wallet[item.slot] = item;
  }
  return wallet;
}

function pokitWalletMove(dragged, slot) {
  const amount = Zl.getState().inventory.itemAmount;
  const count = amount > 0 ? Math.min(amount, dragged.pokitCount) : dragged.pokitCount;
  const fromType = dragged.inventory === "pokit_wallet" ? "player" : dragged.inventory;
  if (count > 0) void Sl("swapItems", {
    fromSlot: dragged.item.slot, toSlot: slot, fromType, toType: "player", count,
  }).catch(error => console.error(error));
}

function PokitWalletSlot({ slot, name, label, item }) {
  const count = item?.count ?? 0;
  const [{ isDragging }, drag] = ur(() => ({
    type: "SLOT",
    canDrag: count > 0,
    item: { inventory: "pokit_wallet", item: { slot, name }, pokitCount: count, image: "url(" + Ml(name) + ")" },
    collect: monitor => ({ isDragging: monitor.isDragging() }),
  }), [slot, name, count]);
  const [{ isTarget }, drop] = yr(() => ({
    accept: "SLOT",
    canDrop: dragged => dragged.item.name === name && dragged.item.slot > 0 &&
      !["shop", "crafting", "inspect", "newdrop"].includes(dragged.inventory),
    drop: dragged => pokitWalletMove(dragged, slot),
    collect: monitor => ({ isTarget: monitor.isOver() && monitor.canDrop() }),
  }), [slot, name]);
  return z.jsxs("div", {
    ref: node => { drag(drop(node)); },
    className: "pokit-wallet-slot" + (isTarget ? " pokit-wallet-target" : ""),
    style: { opacity: isDragging ? 0.55 : 1, cursor: count > 0 ? "grab" : undefined },
    title: "ドラッグで出し入れ。数量欄が0なら全量移動",
    children: [
      z.jsx("img", { src: Ml(name), alt: "", draggable: false }),
      z.jsxs("span", { className: "pokit-wallet-balance", children: [
        z.jsx("span", { children: label }),
        z.jsx("strong", { children: "$" + count.toLocaleString("en-US") }),
      ] }),
    ],
  });
}

function PokitWallet({ balances }) {
  return z.jsxs("div", {
    className: "pokit-wallet", role: "group", "aria-label": "財布",
    children: [
      z.jsx(PokitWalletSlot, { slot: -1, name: "money", label: "現金", item: balances?.[-1] }),
    ],
  });
}
`;

const walletStyles = `
.pokit-wallet {
  display: grid;
  margin-bottom: 0.55rem;
}
.pokit-wallet-slot {
  display: flex;
  align-items: center;
  gap: 0.4rem;
  min-width: 0;
  padding: 0.25rem 0.4rem;
  border: 1px inset var(--pokit-theme-border, #0003);
  border-radius: 2.5%;
  color: var(--pokit-theme-text-strong, #fff);
  background: var(--pokit-theme-slot, #0c0c0c66);
}
.pokit-wallet-slot img { width: clamp(1rem, 3vh, 1.8rem); height: auto; flex: none; }
.pokit-wallet-balance { display: grid; min-width: 0; gap: 0.1rem; }
.pokit-wallet-balance span { color: var(--pokit-theme-text, #c1c2c5); font-size: 0.68rem; }
.pokit-wallet-balance strong { font-size: 0.86rem; font-variant-numeric: tabular-nums; overflow-wrap: anywhere; }
.pokit-wallet-target {
  border-color: var(--pokit-theme-focus, #fff6);
  background: var(--pokit-theme-control-hover, #0c0c0ccc);
}
`;

const walletPatches = [
  {
    before: 'function Ah(e){',
    after: walletComponents + '\nfunction Ah(e){',
  },
  {
    before: 'e.leftInventory={...n,items:Array.from',
    after: 'e.leftInventory={...n,wallet:n.wallet??pokitWalletBalances(n.items),items:Array.from',
  },
  {
    before: 't.item.durability=kl(t.item.metadata,n),r.items[t.item.slot-1]=t.item',
    after: `if (t.item.slot === -1 || t.item.slot === -2) {
      if (r === e.leftInventory && t.item.slot === -1) {
        r.wallet ??= {};
        if (t.item.name) r.wallet[t.item.slot] = t.item;
        else delete r.wallet[t.item.slot];
      }
      return;
    }
    t.item.durability=kl(t.item.metadata,n),r.items[t.item.slot-1]=t.item`,
  },
  {
    before: 'drop:(t,monitor)=>{\n    const anchor = pokitAnchorAt',
    after: `drop:(t,monitor)=>{
    if (t.inventory === "pokit_wallet") {
      window.pokitGrid?.rememberDrop?.(pokitPlacement, t.item.name);
      return pokitWalletMove(t, e.slot);
    }
    const anchor = pokitAnchorAt`,
  },
  {
    before: 'canDrop:t=>(t.item.slot!==e.slot||t.inventory!==n)',
    after: 'canDrop:t=>t.inventory === "pokit_wallet" ? n === "player" && (!e.name || e.name === t.item.name) : (t.item.slot!==e.slot||t.inventory!==n)',
  },
  {
    before: '(0,z.jsxs)(`div`,{children:[(0,z.jsxs)(`div`,{className:`inventory-grid-header-wrapper`',
    after: '(0,z.jsxs)(`div`,{children:[e.type === "player" ? z.jsx(PokitWallet, { balances: e.wallet }) : null,(0,z.jsxs)(`div`,{className:`inventory-grid-header-wrapper`',
  },
];

const gridItemArt = `
function PokitGridItemName({ art, label }) {
  const glyphWidth = Array.from(label).reduce((total, glyph) => total + (glyph.codePointAt(0) > 255 ? 1 : 0.63), 0);
  return z.jsx("span", { className: "pokit-grid-item-face", "aria-hidden": true, style: {
    ...art.face,
    "--pokit-grid-name-angle": art.angle + "deg",
    "--pokit-grid-name-width": art.textWidth + "cqw",
    "--pokit-grid-name-size": (art.textWidth / Math.max(2, glyphWidth)) + "cqw",
  }, children: z.jsx("span", { className: "pokit-grid-item-name", children: label }) });
}

function PokitGridItemDurability({ art, durability }) {
  const ring = x.useRef(null);
  x.useLayoutEffect(() => {
    const canvas = ring.current;
    if (!canvas) return;
    const redraw = () => window.pokitGrid?.drawDurability?.(canvas, art.outline, durability);
    redraw();
    const observer = new ResizeObserver(redraw);
    observer.observe(canvas);
    return () => observer.disconnect();
  }, [art, durability]);

  return z.jsx("canvas", {
    ref: ring, className: "pokit-grid-item-durability", role: "img",
    "aria-label": "耐久値 " + Math.round(Math.max(0, Math.min(100, durability))) + "%",
  });
}
`;

const gridLayoutHooks = `
  const [pokitGrid, setPokitGrid] = x.useState(() => window.pokitGrid);
  const [pokitLayout, setPokitLayout] = x.useState(null);
  const [pokitLayoutRevision, setPokitLayoutRevision] = x.useState(0);
  eu("pockitGrid:groupPlaced", () => setPokitLayoutRevision(revision => revision + 1));
  eu("pockitGrid:settingsChanged", () => setPokitLayoutRevision(revision => revision + 1));
  eu("pockitGrid:layoutSaved", () => setPokitLayoutRevision(revision => revision + 1));
  const [pokitSearch, setPokitSearch] = x.useState(() => Boolean(window.pokitInventorySearchActive));
  eu("pockitStorageWindow:search", setPokitSearch);
  const itemAmount = $l(state => state.inventory.itemAmount);
  const shiftPressed = $l(state => state.inventory.shiftPressed);
  const moveOptions = x.useMemo(() => ({ itemAmount, shiftPressed }), [itemAmount, shiftPressed]);
  const layoutKey = pokitGrid?.key(e);
  const board = layoutKey && JSON.stringify([e.type, e.id, e.slots]);
  eu("pokitGrid:ready", () => setPokitGrid(window.pokitGrid));
  x.useEffect(() => {
    if (!layoutKey) return;
    let active = true;
    pokitGrid.layout(e).then((value) => {
      if (active) setPokitLayout({ board, key: layoutKey, value, items: e.items });
    });
    return () => { active = false; };
  }, [layoutKey, pokitGrid, pokitLayoutRevision]);
  const packed = board && pokitLayout?.board === board ? pokitLayout.value : null;
  // Keep positions and their corresponding items together while the new layout loads.
  const gridPending = packed && pokitLayout.key !== layoutKey;
  const gridItems = gridPending ? pokitLayout.items : e.items;
  x.useEffect(() => {
    if (!s && packed && !gridPending) pokitGrid.persist?.(e);
  }, [s, packed, gridPending, pokitGrid, layoutKey]);
  `;

const gridRender = `className: packed ? "inventory-grid-container pokit-grid-container" : "inventory-grid-container",
    ref: i,
    style: packed ? {
      "--pokit-grid-columns": packed.columns,
      gridTemplateColumns: "repeat(" + packed.columns + ", var(--pokit-cell-w))",
      gridTemplateRows: "repeat(" + packed.rows + ", var(--pokit-cell-h))",
      pointerEvents: gridPending ? "none" : undefined,
    } : undefined,
    children: packed ? packed.placements.map((cell) => {
      if (!cell.slot) return z.jsx("div", { className: "pokit-grid-space", style: cell.style, "aria-hidden": true }, cell.key);
      return z.jsx(kh, {
        item: gridItems[cell.slot - 1] || { slot: cell.slot },
        inventoryType: e.type,
        inventoryGroups: e.groups,
        inventoryId: e.id,
        pokitPlacement: cell,
        pokitMoveOptions: cell.empty ? moveOptions : undefined,
      }, cell.key);
    })`;

const patches = {
  "index.html": [
    {
      "before": "dy>\n    <div id=\"root\"></div>\n  </body>\n</html>\n",
      "after": "dy>\n    <div id=\"root\"></div>\n    <script src=\"./assets/pockit-modules.js\"></script>\n  </body>\n</html>\n"
    }
  ],
  "assets/index.css": [
    {
      before: '::-webkit-scrollbar{display:none}',
      after: '::-webkit-scrollbar{display:none}\n' + quantityStyles + walletStyles,
    },
  ],
  "assets/index.js": [
    ...quantityPatches,
    {
      before: 'if(t?.image)return`${gl}/${t.image}.png`}let n=t?e.name:e,r=hl[n];',
      after: 'if(t?.image)return`${gl}/${t.image}.png`;const clothingImage=window.pokitClothingImage?.(e);if(clothingImage)return clothingImage}let n=t?e.name:e,r=hl[n];',
    },
    {
      "before": "e.items.slice(0,(n+1)*jh).map",
      "after": "e.items.slice(0,pokitSearch ? e.items.length : (n+1)*jh).map"
    },
    {
      "before": "nventoryType:n,inventoryGroups:r},i)=>{let a=rr(),o=Ql(),s=(0,x.",
      "after": `nventoryType:n,inventoryGroups:r,pokitPlacement,pokitMoveOptions},i)=>{
  const pokitNode = x.useRef(null);
  const [pokitAnchor, setPokitAnchor] = x.useState(null);
  let a=rr(),o=Ql(),s=(0,x.`
    },
    {
      "before": "wh=(e,t)=>{let{inventory:n}=Zl.getState()",
      "after": `pokitMoveCount=(count,type,{shiftPressed,itemAmount})=>{
  if (shiftPressed && count > 1 && type !== "shop") return Math.floor(count / 2);
  return itemAmount === 0 || itemAmount > count ? count : itemAmount;
},pokitAnchorAt=(destination,source,monitor,node)=>{
  if (!destination?.empty || !source || !node) return;
  return window.pokitGrid?.centeredAnchor?.(destination, source, monitor.getClientOffset(), node.getBoundingClientRect());
},wh=(e,t)=>{let{inventory:n}=Zl.getState()`
    },
    {
      "before": "n.shiftPressed&&a.count>1&&r.type!==`shop`?Math.floor(a.count/2):n.itemAmount===0||n.itemAmount>a.count?a.count:n.itemAmount",
      "after": "pokitMoveCount(a.count,r.type,n)"
    },
    {
      "before": "let s=t?i.items[t.item.slot-1]:Dl(a,o,i.items);",
      "after": `if (!t && window.pokitGrid?.quickMove?.(r, i, a, pokitMoveCount(a.count,r.type,n),
    slot => o.stack && El(a, slot), async (slot, count, merge) => {
      const result = await Sl("swapItems", {
        fromSlot: a.slot, toSlot: slot, fromType: r.type, toType: i.type,
        fromId: r.id, toId: i.id, count, name: a.name, pokitQuick: true, merge,
      });
      if (typeof result?.weight === "number") Zl.dispatch(Vl(result.weight));
      return result?.moved;
    })) return;
  let s=t?i.items[t.item.slot-1]:Dl(a,o,i.items);`
    },
    {
      "before": "item:()=>Tl(e,n!==Ma.SHOP)?{inventory:n,",
      "after": "item:()=>Tl(e,n!==Ma.SHOP)?(window.pokitGrid?.beginDrag?.(),{inventory:n,"
    },
    {
      "before": "item:{name:e.name,slot:e.slot},image:e?.name&&`url(${Ml(e)||`none`}`}:null,canDrag:c}),[n,e]),[{isOver:d},f]=yr(()=>({accept:`SLOT`,collect:e=>({isOver:e.isOver()}),drop:t=>{switch(o(Gl()),t.inventory)",
      "after": `item:{name:e.name,slot:e.slot},pokitPlacement,pokitCount:e.count,image:e?.name&&\`url(\${Ml(e)||\`none\`}\`}):null,
  end:()=>window.pokitGrid?.endDrag?.(),canDrag:c}),[n,e,pokitPlacement]),[{isOver:d,pokitDrag},f]=yr(()=>({accept:\`SLOT\`,
  collect: monitor => {
    const isOver = monitor.isOver();
    const pokitDrag = pokitPlacement?.empty && isOver && monitor.canDrop() ? monitor.getItem() : null;
    return { isOver, pokitDrag };
  },
  drop:(t,monitor)=>{
    const anchor = pokitAnchorAt(pokitPlacement, t.pokitPlacement, monitor, pokitNode.current);
    const grid = window.pokitGrid;
    let placement = anchor;
    if (pokitPlacement?.empty && t.pokitPlacement && grid?.dropAnchor) {
      const inventory = Zl.getState().inventory;
      const whole = pokitMoveCount(t.pokitCount, t.inventory, inventory) === t.pokitCount;
      placement = grid.dropAnchor(pokitPlacement, t.pokitPlacement, whole, anchor);
      if (!placement) return;
    }
    grid?.rememberDrop?.(pokitPlacement, t.item.name, placement);
    switch(o(Gl()),t.inventory)`
    },
    {
      "before": "n!==Ma.SHOP&&n!==Ma.CRAFTING}),[n,e]);return eu(`refreshSlots`",
      "after": `n!==Ma.SHOP&&n!==Ma.CRAFTING}),[n,e,pokitPlacement]);
  // A pointer can cross the center of an even-sized footprint within one drop target.
  x.useLayoutEffect(() => {
    if (!pokitDrag?.pokitPlacement) return;
    const monitor = a.getMonitor();
    const updateAnchor = () => {
      const anchor = pokitAnchorAt(pokitPlacement, pokitDrag.pokitPlacement, monitor, pokitNode.current);
      if (!anchor) return;
      setPokitAnchor(previous => previous?.x === anchor.x && previous.y === anchor.y ? previous : anchor);
    };
    updateAnchor();
    return monitor.subscribeToOffsetChange(updateAnchor);
  }, [a, pokitPlacement, pokitDrag]);
  const pokitPreview = pokitDrag?.pokitPlacement && window.pokitGrid?.preview?.(
    pokitPlacement,
    pokitDrag.pokitPlacement,
    pokitMoveCount(pokitDrag.pokitCount, pokitDrag.inventory, pokitMoveOptions) === pokitDrag.pokitCount,
    pokitAnchor ?? undefined,
  );
  eu(\`refreshSlots\``
    },
    {
      "before": "),(0,z.jsx)(`div`,{ref:Wf([e=>{e&&u(f(e))},i]),onContextMenu:",
      "after": `);
  const slotEvents = {
    "data-pokit-slot": e.slot,
    "data-pokit-name": e.name,
    "data-pokit-item-image": e.name ? Ml(e) : undefined,
    "data-pokit-count": e.count,
    "data-pokit-label": e.metadata?.label || hl[e.name]?.label || e.label,
    "data-pokit-stack": e.stack,
    "data-pokit-board": pokitPlacement?.board,
    "data-pokit-x": pokitPlacement?.x,
    "data-pokit-y": pokitPlacement?.y,
    ref: Wf([node => {
      pokitNode.current = node;
      if (node) u(f(node));
    }, i]),
    onContextMenu:`
    },
    {
      "before": "onClick:t=>{o(Gl()),s.current&&clearTimeout(s.current),t.ctrlKey&&Tl(e)&&n!==`shop`&&n!==`crafting`?wh({item:e,inventory:n}):t.altKey&&Tl(e)",
      "after": `onClick:event=>{
      o(Gl());
      if (s.current) clearTimeout(s.current);
      if (event.ctrlKey && Tl(e) && n !== "shop" && n !== "crafting") {
        const { inventory } = Zl.getState();
        if (n === "player" && t === inventory.leftInventory.id &&
            window.pokitLibraryQuickRemove?.(e, pokitMoveCount(e.count, n, inventory))) return;
        wh({ item: e, inventory: n });
        return;
      }
      event.altKey&&Tl(e)`
    },
    {
      "before": "&n===`player`&&tu(e)},className:`inventory-slot`,style:{filter:!Cl(e,{type:n,groups:r})|",
      "after": `&n===\`player\`&&tu(e);
    },
  };
  const pokitArt = pokitPlacement && !pokitPlacement.empty && e.name && window.pokitGrid?.itemDecoration?.(pokitPlacement);
  const visualProps = {
    ...(!pokitPlacement ? slotEvents : null),
    className:pokitPlacement ? ["inventory-slot",pokitPlacement.empty ? "pokit-grid-empty" : "pokit-grid-item",pokitPlacement.narrow ? "pokit-grid-narrow" : "",pokitPreview ? "pokit-grid-preview" : ""].join(" ") : \`inventory-slot\`,
    "data-pockit-player-slot":n===\`player\`&&t===Zl.getState().inventory.leftInventory.id&&Tl(e)?e.slot:void 0,
    "data-pockit-equipped":n===\`player\`&&e.metadata?.pockitEquipment?\`true\`:void 0,
    style:{clipPath:pokitPlacement?.style.clipPath,...pokitPreview,filter:!Cl(e,{type:n,groups:r})|`
    },
    {
      "before": "backgroundImage:`url(${e?.name?Ml(e):`none`}`,border:d?`1px dashed rgba(255,255,255,0.4)`:``},children:Tl(e)",
      "after": `backgroundImage:pokitArt?undefined:\`url(\${e?.name?Ml(e):\`none\`}\`,border:d&&!pokitPreview?\`1px dashed rgba(255,255,255,0.4)\`:\`\`},
  };
  const itemContent = Tl(e)`
    },
    {
      "before": "n!==`shop`&&e?.durability!==void 0&&(0,z.jsx)(Wm,{percent:e.durability,durability:!0}),n===`shop`",
      "after": "!pokitArt&&n!==`shop`&&e?.durability!==void 0&&(0,z.jsx)(Wm,{percent:e.durability,durability:!0}),n===`shop`"
    },
    {
      "before": "e.price.toLocaleString(`en-us`)]})})})}),(0,z.jsx)(`div`,{className:`inventory-slot-label-box`",
      "after": "e.price.toLocaleString(`en-us`)]})})})}),!pokitArt&&(0,z.jsx)(`div`,{className:`inventory-slot-label-box`"
    },
    {
      "before": "hl[e.name]?.label||e.name})})]})]})})}));function Ah(",
      "after": `hl[e.name]?.label||e.name})})]})]});
  if (!pokitArt) {
    const visual = z.jsx("div", { ...visualProps, children: itemContent });
    return pokitPlacement ? z.jsx("div", {
      ...slotEvents, className: "pokit-grid-hitbox", style: pokitPlacement.style, children: visual,
    }) : visual;
  }
  const { clipPath, ...position } = pokitPlacement.style;
  const { filter, opacity, border, ...contentStyle } = visualProps.style;
  const { "data-pockit-equipped": equipped, ...contentProps } = visualProps;
  const image = slotEvents["data-pokit-item-image"];
  return z.jsxs("div", {
    ...slotEvents,
    className: "pokit-grid-hitbox pokit-grid-hitbox-with-image",
    "data-pockit-equipped": equipped,
    style: { ...position, filter, opacity },
    children: [
      z.jsx("div", {
        className: "inventory-slot pokit-grid-item pokit-grid-item-background",
        style: { clipPath, border },
        "aria-hidden": true,
        children: z.jsx(PokitGridItemName, { art: pokitArt, label: slotEvents["data-pokit-label"] || e.name }),
      }),
      image && z.jsx("img", { className: "pokit-grid-item-image", src: image, alt: "", draggable: false }),
      z.jsx("div", {
        className: "pokit-grid-interaction",
        style: { clipPath },
        children: z.jsxs("div", {
          ...contentProps,
          className: contentProps.className + " pokit-grid-item-content",
          style: contentStyle,
          children: [
            Number.isFinite(e.durability) && z.jsx(PokitGridItemDurability, { art: pokitArt, durability: e.durability }),
            itemContent,
          ],
        }),
      }),
    ],
  });
}));${gridItemArt}function Ah(`
    },
    {
      "before": "5}),s=$l(e=>e.inventory.isBusy);return(0,x.useEffect)(()=>{o&&o.",
      "after": `5}),s=$l(e=>e.inventory.isBusy);${gridLayoutHooks}return(0,x.useEffect)(()=>{o&&o.`
    },
    {
      "before": ")]}),(0,z.jsx)(`div`,{className:`inventory-grid-container`,ref:i,children:(0,z.jsx)(z.Fragment,{children:e",
      "after": ")]})" + ",(0,z.jsx)(`div`,{" + gridRender + " : (0,z.jsx)(z.Fragment,{children:e"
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

const destinationPatches = [
  {
    before: 'const pokitNode = x.useRef(null);',
    after: 'const pokitNode = x.useRef(null);\n  const pokitInventoryId = t;',
  },
  {
    before: '{inventory:n,item:{name:e.name,slot:e.slot},pokitPlacement,pokitCount:e.count',
    after: '{inventory:n,pokitInventoryId,item:{name:e.name,slot:e.slot},pokitPlacement,pokitCount:e.count',
  },
  {
    before: 'default:wh(t,{inventory:n,item:{slot:e.slot}})',
    after: 'default:wh(t,{inventory:n,pokitInventoryId,item:{slot:e.slot}})',
  },
  {
    before: 'a=r.items[e.item.slot-1],o=hl[a.name];if(o===void 0)',
    after: `a=r.items[e.item.slot-1];
  if (!a?.name || (e.pokitInventoryId !== undefined && e.pokitInventoryId !== r.id) ||
      (t?.pokitInventoryId !== undefined && t.pokitInventoryId !== i.id)) return;
  const o = hl[a.name];
  if(o===void 0)`,
  },
  {
    before: 'l={fromSlot:a,toSlot:s,fromType:r.type,toType:i.type,count:c};',
    after: 'l={fromSlot:a,toSlot:s,fromType:r.type,toType:i.type,fromId:r.id,toId:i.id,count:c};',
  },
  {
    before: 'fromSlot: dragged.item.slot, toSlot: slot, fromType, toType: "player", count,',
    after: 'fromSlot: dragged.item.slot, toSlot: slot, fromType, toType: "player", fromId: dragged.pokitInventoryId, count,',
  },
  {
    before: 'e.shiftPressed=!1,e.isBusy=!1},moveSlots:',
    after: 'e.shiftPressed=!1,e.isBusy=!1,t.payload.pokitWindowSwitch&&(e.history=void 0)},moveSlots:',
  },
  {
    before: 'e.rightInventory:e.leftInventory;if (t.item.slot === -1',
    after: 'e.rightInventory:e.leftInventory;if (r === e.rightInventory && t.inventory !== r.id) return;\n    if (t.item.slot === -1',
  },
];

const updated = Object.entries(patches).map(([file, entries]) => {
  let content = fs.readFileSync(path.join(stockBuild, file), 'utf8').replace(/\r\n/g, '\n');
  for (const { before, after } of file === 'assets/index.js' ? [...entries, ...walletPatches, ...destinationPatches] : entries) {
    if (content.split(before).length !== 2) {
      throw new Error(`Unexpected ox_inventory build in ${file} near ${before.slice(0, 90)}`);
    }
    content = content.replace(before, () => after);
  }
  return [file, content];
});

fs.mkdirSync(path.join(output, 'assets'), { recursive: true });
fs.copyFileSync(path.join(__dirname, 'build/assets/pockit-modules.js'), path.join(output, 'assets/pockit-modules.js'));
for (const [file, content] of updated) fs.writeFileSync(path.join(output, file), content);
