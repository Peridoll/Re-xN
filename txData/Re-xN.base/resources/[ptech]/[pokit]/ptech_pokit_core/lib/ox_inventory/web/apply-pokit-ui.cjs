// SPDX-License-Identifier: GPL-3.0-or-later
// Apply the PoKit UI edits to the stock ox_inventory v2.48.1 web build.
// Usage: node apply-pokit-ui.cjs /path/to/stock/web/build /path/to/output

const fs = require('node:fs');
const path = require('node:path');

const [stockBuild, output] = process.argv.slice(2);
if (!stockBuild || !output) throw new Error('Pass the stock build directory and output directory.');

const quantityPicker = `pokitQuantity=(amount, setAmount, input)=>{
  if (!window.pokitStorageUi?.window) return input;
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
        children: "ALL",
      }),
    ],
  });
},`;

const quantityInputStart = '(0,z.jsx)(`input`,{className:`inventory-control-input`,type:`text`,ref:o,value:i,';
const quantityInputEnd = '},min:0}),(0,z.jsx)(`button`,{className:`inventory-control-button`,ref:e=>{c(e)}';
const quantityPatches = [
  {
    before: 'Bm=()=>{let e=$l(q)',
    after: quantityPicker + 'Bm=()=>{\n  pokitUseAdminTrash();\n  pokitUseItemPreview();\n  let e=$l(q)',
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
    if (item?.slot === -1 || item?.slot === -2) wallet[item.slot] = item;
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

function pokitMoneyAmount(count) {
  return typeof count === "number" ? "$" + count.toLocaleString("en-US") : "—";
}

function PokitWalletContents({ name, label, count }) {
  return z.jsxs(z.Fragment, { children: [
    z.jsx("img", { src: Ml(name), alt: "", draggable: false }),
    z.jsxs("span", { className: "pokit-wallet-balance", children: [
      z.jsx("span", { children: label }),
      z.jsx("strong", { children: pokitMoneyAmount(count) }),
    ] }),
  ] });
}

function PokitWalletSlot({ slot, name, label, item, title }) {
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
    title,
    children: z.jsx(PokitWalletContents, { name, label, count }),
  });
}

function PokitWallet({ inventory }) {
  const balances = inventory.wallet;
  const cash = balances?.[-1];
  const dirtyMoney = balances?.[-2];
  const hasDirtyMoney = (dirtyMoney?.count ?? 0) > 0 ||
    inventory.items.some(item => item?.name === "black_money" && item.slot > 0 && item.count > 0);
  const [showDirty, setShowDirty] = x.useState(false);
  const dirtySide = hasDirtyMoney && showDirty;
  const [bankBalance, setBankBalance] = x.useState();
  const bankRevision = x.useRef(0);

  function refreshBankBalance() {
    const revision = ++bankRevision.current;
    void Sl("pockitStorageWindowBankBalance", {}).then(result => {
      if (bankRevision.current === revision) setBankBalance(result?.bank);
    }).catch(() => {});
  }

  x.useEffect(() => {
    refreshBankBalance();
    return () => { bankRevision.current++; };
  }, []);
  x.useEffect(() => {
    if (!hasDirtyMoney) setShowDirty(false);
  }, [hasDirtyMoney]);
  eu("setupInventory", data => {
    if (data?.leftInventory && !data.pokitWindowSwitch) refreshBankBalance();
  });
  eu("closeInventory", () => setShowDirty(false));
  eu("pockitStorageWindow:bankBalance", balance => {
    bankRevision.current++;
    setBankBalance(balance);
  });

  function flipWallet() {
    if (hasDirtyMoney && !document.body.classList.contains("inv-dragging")) setShowDirty(show => !show);
  }

  return z.jsxs("div", {
    className: "pokit-wallet",
    role: "group", "aria-label": "財布",
    children: [
      z.jsx("div", {
        className: "pokit-wallet-card",
        role: hasDirtyMoney ? "button" : undefined,
        tabIndex: hasDirtyMoney ? 0 : undefined,
        "aria-label": hasDirtyMoney ? (dirtySide
          ? "汚れた金 " + pokitMoneyAmount(dirtyMoney?.count ?? 0) + "。現金を表示"
          : "現金 " + pokitMoneyAmount(cash?.count ?? 0) + "。汚れた金ポーチを表示") : undefined,
        onClick: hasDirtyMoney ? flipWallet : undefined,
        onKeyDown: hasDirtyMoney ? event => {
          if ((event.key === "Enter" || event.key === " ") && !event.repeat) {
            event.preventDefault();
            flipWallet();
          }
        } : undefined,
        children: z.jsxs("div", { className: "pokit-wallet-plate", "data-dirty": dirtySide, children: [
          z.jsx("div", { className: "pokit-wallet-face", "aria-hidden": dirtySide, children:
            z.jsx(PokitWalletSlot, { slot: -1, name: "money", label: "現金", item: cash,
              title: hasDirtyMoney ? "クリックで汚れた金ポーチ。ドラッグで現金を出し入れ" : "ドラッグで現金を出し入れ" }),
          }),
          z.jsx("div", { className: "pokit-wallet-face pokit-wallet-back", "aria-hidden": !dirtySide, children:
            z.jsx(PokitWalletSlot, { slot: -2, name: "black_money", label: "汚れた金", item: dirtyMoney,
              title: "クリックで現金を表示。ドラッグで汚れた金を出し入れ" }),
          }),
        ] }),
      }),
      z.jsx("div", { className: "pokit-wallet-slot", title: "銀行残高 " + pokitMoneyAmount(bankBalance), children:
        z.jsx(PokitWalletContents, { name: "bank_card", label: "銀行", count: bankBalance }),
      }),
    ],
  });
}

function PokitWindowWeight({ weight, capacity }) {
  const clip = x.useId();
  if (!(capacity > 0)) return null;
  const ratio = Math.max(0, Math.min(1, weight / capacity));
  const height = ratio * 17;
  const outline = "M8 8a4 4 0 1 1 8 0h2a2 2 0 0 1 1.93 1.48l2.5 9A2 2 0 0 1 20.5 21h-17a2 2 0 0 1-1.93-2.52l2.5-9A2 2 0 0 1 6 8Zm4-4a1.5 1.5 0 1 0 0 3 1.5 1.5 0 0 0 0-3Z";
  const value = weight / 1000 + " / " + capacity / 1000 + " kg";
  return z.jsxs("span", { className: "pokit-window-weight", tabIndex: 0, role: "img", "aria-label": "重量 " + value, children: [
    z.jsxs("svg", { viewBox: "0 0 24 24", "aria-hidden": true, children: [
      z.jsx("defs", { children: z.jsx("clipPath", { id: clip, children: z.jsx("path", { d: outline, clipRule: "evenodd" }) }) }),
      z.jsx("path", { d: outline, fill: "#08090b", fillRule: "evenodd" }),
      z.jsx("rect", { width: 24, height, y: 21 - height, clipPath: "url(#" + clip + ")", fill: "hsl(" + Math.round(120 * (1 - ratio)) + " 68% 53%)" }),
      z.jsx("path", { d: outline, fill: "none", stroke: "#ffffff66", strokeWidth: 0.9 }),
    ] }),
    z.jsx("span", { className: "pokit-window-weight-value", "aria-hidden": true, children: value }),
  ] });
}

function PokitWindowInventoryFooter({ inventory }) {
  const label = inventory.label || (inventory.type === "player" ? "所持品" : inventory.type === "newdrop" || inventory.type === "drop" ? "地面" : "収納");
  return z.jsx("div", { className: "pokit-window-panel-footer", children:
    z.jsx("span", { className: "pokit-window-panel-name", title: label, children: label }),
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

const adminTrashHook = `
function pokitUseAdminTrash() {
  const [{ over }, connectTrash] = yr(() => ({
    accept: "SLOT",
    canDrop: dragged => dragged.inventory === "player" && dragged.item.slot > 0 &&
      window.pokitAdminTrash?.canDiscard() === true,
    drop: dragged => {
      const { inventory } = Zl.getState();
      const left = inventory.leftInventory;
      const item = left.items[dragged.item.slot - 1];
      if (dragged.pokitInventoryId !== left.id || !item || item.name !== dragged.item.name ||
          item.count !== dragged.pokitCount || item.metadata !== dragged.pokitMetadata) return;
      window.pokitAdminTrash?.discard(item, pokitMoveCount(item.count, left.type, inventory));
    },
    collect: monitor => ({ over: monitor.isOver() && monitor.canDrop() }),
  }), []);

  x.useEffect(() => {
    const attach = () => connectTrash(document.getElementById("pokit-window-admin-trash"));
    attach();
    window.addEventListener("pokitAdminTrashTargetChanged", attach);
    return () => {
      window.removeEventListener("pokitAdminTrashTargetChanged", attach);
      connectTrash(null);
    };
  }, [connectTrash]);

  x.useEffect(() => {
    document.getElementById("pokit-window-admin-trash")?.classList.toggle("pokit-window-admin-trash-target", over);
  }, [over]);
}
`;

const itemPreviewHook = `
function pokitUseItemPreview() {
  const target = () => document.getElementById("pokit-window-item-preview");
  const [{ over }, connect] = yr(() => ({
    accept: "SLOT",
    canDrop: dragged => dragged.inventory !== "pokit_equipment" && dragged.item.slot > 0 && typeof window.pokitShowItemPreview === "function",
    drop: dragged => {
      const { leftInventory, rightInventory } = Zl.getState().inventory;
      const source = [leftInventory, rightInventory].find(inventory =>
        inventory.id === dragged.pokitInventoryId && inventory.type === dragged.inventory);
      const item = source?.items[dragged.item.slot - 1];
      if (!item || item.name !== dragged.item.name || item.count !== dragged.pokitCount ||
          item.metadata !== dragged.pokitMetadata) return;
      const definition = hl[item.name];
      const image = Ml(item);
      const customImage = item.metadata?.imageurl || item.metadata?.image || window.pokitClothingImage?.(item);
      const customOriginal = item.metadata?.originalImageUrl;
      const originalImage = typeof customOriginal === "string" && customOriginal || (!customImage && definition?.originalImage) || image;
      const ownedItem = source === leftInventory && source.type === "player" ? { slot: item.slot, name: item.name } : undefined;
      window.pokitShowItemPreview?.({ image, originalImage, ownedItem, label: item.metadata?.label || definition?.label || item.label || item.name });
    },
    collect: monitor => ({ over: monitor.isOver() && monitor.canDrop() }),
  }), []);

  x.useEffect(() => {
    const attach = () => connect(target());
    attach();
    window.addEventListener("pokitItemPreviewTargetChanged", attach);
    return () => {
      window.removeEventListener("pokitItemPreviewTargetChanged", attach);
      connect(null);
    };
  }, [connect]);

  x.useEffect(() => {
    target()?.classList.toggle("pokit-item-preview-over", over);
  }, [over]);
}
`;

const walletPatches = [
  {
    before: 'function Ah(e){',
    after: walletComponents + adminTrashHook + itemPreviewHook + '\nfunction Ah(e){',
  },
  {
    before: 'e.leftInventory={...n,items:Array.from',
    after: 'e.leftInventory={...n,wallet:n.wallet??pokitWalletBalances(n.items),items:Array.from',
  },
  {
    before: 't.item.durability=kl(t.item.metadata,n),r.items[t.item.slot-1]=t.item',
    after: `if (t.item.slot === -1 || t.item.slot === -2) {
      if (r === e.leftInventory) {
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
    after: 'window.pokitStorageUi?.window ? z.jsxs("div", { className: "pokit-window-panel-anchor", children: [e.type === "player" && z.jsx(PokitWallet, { inventory: e }), z.jsx(PokitWindowWeight, { capacity: e.maxWeight, weight: t })] }) : (0,z.jsxs)(`div`,{children:[(0,z.jsxs)(`div`,{className:`inventory-grid-header-wrapper`',
  },
  {
    before: '})})]})})},Nh=()=>(0,z.jsx)(Mh',
    after: '})}), window.pokitStorageUi?.window && z.jsx(PokitWindowInventoryFooter, { inventory: e })]})})},Nh=()=>(0,z.jsx)(Mh',
  },
];

const gridItemArt = `
function PokitGridItemName({ art, label }) {
  const name = x.useRef(null);
  x.useLayoutEffect(() => {
    const element = name.current;
    if (!element) return;
    let mounted = true;
    const fit = () => window.pokitGrid?.fitItemName?.(element, art.angle);
    fit();
    const observer = new ResizeObserver(fit);
    observer.observe(element.parentElement);
    if (document.fonts?.status === "loading") {
      document.fonts.ready.then(() => { if (mounted) fit(); });
    }
    return () => {
      mounted = false;
      observer.disconnect();
    };
  }, [art.angle, label]);

  return z.jsx("span", { className: "pokit-grid-item-face", "aria-hidden": true, style: {
    ...art.face,
    "--pokit-grid-name-angle": art.angle + "deg",
  }, children: z.jsx("span", { ref: name, className: "pokit-grid-item-name", children: label }) });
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

const gridLayoutHook = `
function usePokitGridLayout(inventory, busy) {
  const [pokitGrid, setPokitGrid] = x.useState(() => window.pokitGrid);
  const [pokitLayout, setPokitLayout] = x.useState(null);
  const [pokitLayoutRevision, setPokitLayoutRevision] = x.useState(0);
  eu("pockitGrid:groupPlaced", () => setPokitLayoutRevision(revision => revision + 1));
  eu("pockitGrid:settingsChanged", () => setPokitLayoutRevision(revision => revision + 1));
  eu("pockitGrid:layoutSaved", () => setPokitLayoutRevision(revision => revision + 1));
  const layoutKey = inventory && pokitGrid?.key(inventory);
  const board = layoutKey && JSON.stringify([inventory.type, inventory.id, inventory.slots]);
  eu("pokitGrid:ready", () => setPokitGrid(window.pokitGrid));
  x.useEffect(() => {
    if (!layoutKey) return;
    let active = true;
    pokitGrid.layout(inventory).then(value => {
      if (active) setPokitLayout({ board, key: layoutKey, revision: pokitLayoutRevision, value, items: inventory.items });
    });
    return () => { active = false; };
  }, [layoutKey, pokitGrid, pokitLayoutRevision]);
  const packed = board && pokitLayout?.board === board ? pokitLayout.value : null;
  // Keep positions and their corresponding items together while the new layout loads.
  const gridPending = packed && (pokitLayout.key !== layoutKey || pokitLayout.revision !== pokitLayoutRevision);
  const gridItems = gridPending ? pokitLayout.items : inventory?.items;
  x.useEffect(() => {
    if (!busy && packed && !gridPending) pokitGrid.persist?.(inventory);
  }, [busy, packed, gridPending, pokitGrid, layoutKey]);
  return { packed, gridPending, gridItems, layoutKey };
}
`;

const playerGridHotkeys = `
  const left = $l(G);
  const busy = $l(state => state.inventory.isBusy);
  const gridOnly = window.pokitStorageUi?.grid && !window.pokitStorageUi.window;
  const playerLayout = usePokitGridLayout(gridOnly ? left : undefined, busy);
  const quickSlots = gridOnly ? (playerLayout.gridPending ? [] : playerLayout.packed?.quickSlots ?? []) : undefined;
  eu("pockitGrid:useQuickKey", number => {
    const { leftInventory, isBusy } = Zl.getState().inventory;
    if (!quickSlots || e || isBusy || playerLayout.layoutKey !== window.pokitGrid?.key(leftInventory)) return;
    const slot = quickSlots[number - 1];
    if (slot === undefined) return;
    const item = leftInventory.items[slot - 1];
    if (item?.name) Sl("pockitGridUseQuickKey", { slot, name: item.name });
  });
  `;

const gridLayoutHooks = `
  const localLayout = usePokitGridLayout(sharedLayout ? undefined : e, s);
  const { packed, gridPending, gridItems } = sharedLayout ?? localLayout;
  const [pokitSearch, setPokitSearch] = x.useState(() => Boolean(window.pokitInventorySearchActive));
  eu("pockitStorageWindow:search", setPokitSearch);
  const itemAmount = $l(state => state.inventory.itemAmount);
  const shiftPressed = $l(state => state.inventory.shiftPressed);
  const moveOptions = x.useMemo(() => ({ itemAmount, shiftPressed }), [itemAmount, shiftPressed]);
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
        pokitQuickKey: quickSlots && (cell.empty ? 0 : quickSlots.indexOf(cell.slot) + 1),
        pokitPlacement: cell,
        pokitMoveOptions: cell.empty ? moveOptions : undefined,
      }, cell.key);
    })`;

const patches = {
  "index.html": [
    {
      before: '    <script type="module" crossorigin src="./assets/index.js"></script>\n    <link rel="stylesheet" crossorigin href="./assets/index.css">',
      after: '    <script type="module" src="./assets/inventory-ui.js"></script>',
    },
    {
      before: '  </head>\n',
      after: [
        '    <link rel="stylesheet" href="./assets/ptech-theme.css">',
        '    <link rel="stylesheet" href="./assets/ptech-ui.css">',
        '    <script src="./assets/ptech-theme.js" defer></script>',
        '  </head>\n',
      ].join('\n'),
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
      "before": "e.items.slice(0,(n+1)*jh).map",
      "after": "e.items.slice(0,pokitSearch ? e.items.length : (n+1)*jh).map"
    },
    {
      "before": "nventoryType:n,inventoryGroups:r},i)=>{let a=rr(),o=Ql(),s=(0,x.",
      "after": `nventoryType:n,inventoryGroups:r,pokitPlacement,pokitMoveOptions,pokitQuickKey},i)=>{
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
  const slotNumber = pokitQuickKey ?? (n === "player" && e.slot <= 5 ? e.slot : 0);
  const itemContent = Tl(e)`
    },
    {
      "before": 'className:n===`player`&&e.slot<=5?`item-hotslot-header-wrapper`:`item-slot-header-wrapper`,children:[n===`player`&&e.slot<=5&&(0,z.jsx)(`div`,{className:`inventory-slot-number`,children:e.slot})',
      "after": 'className:slotNumber?`item-hotslot-header-wrapper`:`item-slot-header-wrapper`,children:[!!slotNumber&&(0,z.jsx)(`div`,{className:`inventory-slot-number`,children:slotNumber})'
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
}));${gridItemArt}${gridLayoutHook}function Ah(`
    },
    {
      "before": "Mh=({inventory:e})=>",
      "after": "Mh=({inventory:e,sharedLayout,quickSlots})=>"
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
      "after": "oups:e.groups,inventoryId:e.id,pokitQuickKey:quickSlots ? 0 : undefined},e.type + \"-\" + e.id + \"-\" + t.slot))})})]})})},Nh=()=>(0,z.jsx)(Mh"
    },
    {
      "before": "Ph=()=>(0,z.jsx)(Mh,{inventory:$l(G)})",
      "after": "Ph=({sharedLayout,quickSlots})=>(0,z.jsx)(Mh,{inventory:$l(G),sharedLayout,quickSlots})"
    },
    {
      "before": 'Pv=()=>{let[e,t]=(0,x.useState)(!1),n=Ql();return eu(`setInventoryVisible`',
      "after": 'Pv=()=>{let[e,t]=(0,x.useState)(!1),n=Ql();' + playerGridHotkeys + 'return eu(`setInventoryVisible`'
    },
    {
      "before": "(0,z.jsx)(Ph,{})",
      "after": "(0,z.jsx)(Ph,{sharedLayout:gridOnly ? playerLayout : undefined,quickSlots})"
    },
    {
      "before": "(0,z.jsx)(bh,{})",
      "after": "(0,z.jsx)(bh,{quickSlots})"
    },
    {
      "before": "bh=()=>{let[e,t]=(0,x.useState)(!1),n=$l(G).items.slice(0,5),[r,i]=(0,x.useState)();",
      "after": `bh=({quickSlots})=>{
  const [e,t] = x.useState(false);
  const { items } = $l(G);
  const n = quickSlots ? Array.from({ length: 5 }, (_, index) => items[quickSlots[index] - 1] ?? { slot: index + 1 }) : items.slice(0, 5);
  const [r,i] = x.useState();
  `
    },
    {
      "before": 'children:n.map(e=>(0,z.jsx)(`div`,{className:`hotbar-item-slot`',
      "after": 'children:n.map((e,index)=>(0,z.jsx)(`div`,{className:`hotbar-item-slot`'
    },
    {
      "before": 'className:`hotbar-slot-header-wrapper`,children:[(0,z.jsx)(`div`,{className:`inventory-slot-number`,children:e.slot})',
      "after": 'className:`hotbar-slot-header-wrapper`,children:[(0,z.jsx)(`div`,{className:`inventory-slot-number`,children:quickSlots ? index + 1 : e.slot})'
    },
    {
      "before": '`hotbar-${e.slot}`',
      "after": '`hotbar-${index}`'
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
    after: '{inventory:n,pokitInventoryId,item:{name:e.name,slot:e.slot},pokitPlacement,pokitCount:e.count,pokitMetadata:e.metadata',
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

function compatibleItemDisplay(content) {
  const buttons = 'buttons:[{...t,index:n}]}):e[r].buttons.push({...t,index:n})}else e.push({groupName:null,buttons:[{...t,index:n}]}';
  const image = 'if(t?.image)return`${gl}/${t.image}.png`}let n=t?e.name:e,r=hl[n];';
  const slotCount = 'children:e.count?e.count.toLocaleString(`en-us`)+`x`:``';
  const tooltipAmmo = 'e.metadata?.ammo!==void 0&&(0,z.jsxs)(`p`,{children:[ru.ui_ammo,`: `,e.metadata.ammo]})';
  const formattedAmmo = 'window.pokitWeaponAmmo?.(e,hl)';
  if (content.split(buttons).length !== 2) throw new Error('Unexpected ox_inventory item menu');
  if (content.split(image).length !== 2) throw new Error('Unexpected ox_inventory item image handler');
  if (content.split(slotCount).length !== 3 || content.split(tooltipAmmo).length !== 2) {
    throw new Error('Unexpected ox_inventory item ammunition display');
  }
  return content.replace(buttons, buttons.replaceAll('index:n', 'index:t.index??n')).replace(image,
    'if(t?.image)return`${gl}/${t.image}.png`;const clothingImage=window.pokitClothingImage?.(e);if(clothingImage)return clothingImage}let n=t?e.name:e,r=hl[n];')
    .replaceAll(slotCount, 'children:' + formattedAmmo + '??(' + slotCount.slice('children:'.length) + ')')
    .replace(tooltipAmmo, '(e.metadata?.ammo!==void 0||' + formattedAmmo + '!==void 0)&&(0,z.jsxs)(`p`,{children:[ru.ui_ammo,`: `,' + formattedAmmo + '??e.metadata?.ammo]})');
}

const updated = Object.entries(patches).map(([file, entries]) => {
  let content = fs.readFileSync(path.join(stockBuild, file), 'utf8').replace(/\r\n/g, '\n');
  for (const { before, after } of file === 'assets/index.js' ? [...entries, ...walletPatches, ...destinationPatches] : entries) {
    if (content.split(before).length !== 2) {
      throw new Error(`Unexpected ox_inventory build in ${file} near ${before.slice(0, 90)}`);
    }
    content = content.replace(before, () => after);
  }
  return [file, file === 'assets/index.js' ? compatibleItemDisplay(content) : content];
});

fs.mkdirSync(path.join(output, 'assets'), { recursive: true });
const stockIndex = fs.readFileSync(path.join(stockBuild, 'assets/index.js'), 'utf8');
const stockReady = 'Sl(`uiLoaded`,{}),eu(`closeInventory`';
if (stockIndex.split(stockReady).length !== 2) throw new Error('Unexpected ox_inventory startup handler');
const stockWithItemUpdates = stockIndex.replace(stockReady,
  'Sl(`uiLoaded`,{}),eu(`pockitInventory:addItemDefinitions`,e=>Object.assign(hl,e)),eu(`closeInventory`');
fs.writeFileSync(path.join(output, 'assets/index.stock.js'), compatibleItemDisplay(stockWithItemUpdates));
fs.copyFileSync(path.join(stockBuild, 'assets/index.css'), path.join(output, 'assets/index.stock.css'));
for (const asset of ['inventory-ui.js', 'pockit-modules.js', 'ptech-theme.css', 'ptech-ui.css', 'ptech-theme.js']) {
  const source = path.join(__dirname, 'build/assets', asset);
  const target = path.resolve(output, 'assets', asset);
  if (source !== target) fs.copyFileSync(source, target);
}
for (const [file, content] of updated) fs.writeFileSync(path.join(output, file), content);
