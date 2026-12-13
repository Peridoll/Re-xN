(() => {
  const send = window.pokitInventoryFetch;
  const resource = window.GetParentResourceName?.();
  if (!send || !resource) return;

  // Core sends logical slots. Several empty cells can share a slot, so
  // remember the actual cell before the drag backend updates the inventory.
  const boards = new Map();
  let drop;
  let playerLayoutSave = Promise.resolve();
  let session = 0;

  window.addEventListener("message", ({ data }) => {
    if (data?.action !== "init") return;
    session++;
    boards.clear();
    drop = null;
  });

  function boardId(inventory) {
    return encodeURIComponent(JSON.stringify([inventory.type, inventory.id]));
  }

  function getBoard(id) {
    const board = boards.get(id) || { positions: new Map() };
    boards.delete(id);
    boards.set(id, board);
    if (boards.size > 32) boards.delete(boards.keys().next().value);
    return board;
  }

  function centeredAnchor(destination, source, point, rect) {
    if (!destination || !source || !point || !rect?.width || !rect.height) return;
    const fraction = (coordinate, start, size) => Math.max(0, Math.min(1, (coordinate - start) / size));
    return {
      x: Math.round(destination.x + fraction(point.x, rect.left, rect.width) - source.width / 2),
      y: Math.round(destination.y + fraction(point.y, rect.top, rect.height) - source.height / 2),
    };
  }

  function rememberDrop(destination, name, anchor = destination) {
    if (!destination?.empty || !destination.slot) {
      drop = null;
      return;
    }
    const { board, slot } = destination;
    const { x, y } = anchor;
    drop = { board, slot, x, y, name, expires: performance.now() + 2000 };
  }

  function eachCell(item, x, y, visit) {
    if (item.mask?.length) return item.mask.every((cell) => visit(x + cell.x, y + cell.y));
    for (let dy = 0; dy < item.height; dy++) {
      for (let dx = 0; dx < item.width; dx++) {
        if (!visit(x + dx, y + dy)) return false;
      }
    }
    return true;
  }

  function cellIndex(columns, x, y) {
    return (y - 1) * columns + x - 1;
  }

  function fits(item, x, y, { columns, rows }, free) {
    if (x < 1 || y < 1 || x + item.width - 1 > columns || y + item.height - 1 > rows) return false;
    return eachCell(item, x, y, (cx, cy) => free.has(cellIndex(columns, cx, cy)));
  }

  function dropPosition(item, target, bounds, free) {
    const { columns, rows } = bounds;
    const x = Math.max(1, Math.min(target.x, columns - item.width + 1));
    const y = Math.max(1, Math.min(target.y, rows - item.height + 1));
    if (fits(item, x, y, bounds, free)) return { x, y };

    let nearest;
    let nearestDistance = Infinity;
    let nearestCell = Infinity;
    for (const cell of free) {
      const cx = cell % columns + 1;
      const cy = Math.floor(cell / columns) + 1;
      const distance = Math.abs(cx - x) + Math.abs(cy - y);
      if (distance > nearestDistance || (distance === nearestDistance && cell >= nearestCell)) continue;
      if (!fits(item, cx, cy, bounds, free)) continue;
      nearest = { x: cx, y: cy };
      nearestDistance = distance;
      nearestCell = cell;
    }
    return nearest;
  }

  function arrange({ placements, columns, rows }, positions, target) {
    const items = placements.filter((cell) => !cell.empty);
    const spaces = placements.filter((cell) => cell.empty);
    // The original layout defines the usable cells, including partial last rows.
    const bounds = { columns, rows };
    const free = new Set();
    for (const cell of placements) {
      eachCell(cell, cell.x, cell.y, (x, y) => free.add(cellIndex(columns, x, y)));
    }

    const placed = new Map();
    function place(item, x, y) {
      if (!fits(item, x, y, bounds, free)) return false;
      eachCell(item, x, y, (cx, cy) => free.delete(cellIndex(columns, cx, cy)));
      placed.set(item.slot, { ...item, x, y });
      return true;
    }

    // Preserve existing anchors first. A swap inherits the other slot's anchor.
    for (const item of items) {
      const saved = positions.get(item.slot);
      if (saved && item.slot !== target?.slot) place(item, saved.x, saved.y);
    }
    const moved = target && items.find((item) => item.slot === target.slot);
    if (moved) {
      const position = dropPosition(moved, target, bounds, free);
      if (position) place(moved, position.x, position.y);
    }
    for (const item of items) {
      if (placed.has(item.slot)) continue;
      for (let cell = 0; cell < columns * rows; cell++) {
        if (place(item, cell % columns + 1, Math.floor(cell / columns) + 1)) break;
      }
      // Fragmentation can prevent a fit. Core already supplied a complete valid layout.
      if (!placed.has(item.slot)) return placements;
    }

    const result = [...placed.values()];
    let space = 0;
    for (let cell = 0; cell < columns * rows; cell++) {
      if (free.has(cell)) {
        result.push({ ...spaces[space++], x: cell % columns + 1, y: Math.floor(cell / columns) + 1 });
      }
    }
    return result;
  }

  function entries(inventory) {
    return inventory.items.filter((item) => item?.name)
      .map(({ slot, name }) => ({ slot, name }));
  }

  function persist(inventory) {
    if (inventory.type !== "player") return;
    const id = boardId(inventory);
    const board = boards.get(id);
    if (!board?.owner || board.signature !== key(inventory)) return;
    const positions = entries(inventory).sort((a, b) => a.slot - b.slot)
      .map(({ slot, name }) => ({ slot, name, ...board.positions.get(slot) }));
    const snapshot = JSON.stringify({ owner: board.owner, positions });
    if (board.queuedSnapshot === snapshot) return;
    board.queuedSnapshot = snapshot;

    playerLayoutSave = playerLayoutSave.then(async () => {
      if (boards.get(id) !== board || board.queuedSnapshot !== snapshot) return;
      let saved = false;
      try {
        const response = await send(`https://${resource}/pockitGridSavePlayerLayout`, {
          method: "POST",
          headers: { "Content-Type": "application/json; charset=UTF-8" },
          body: snapshot,
        });
        saved = response.ok && await response.json() === true;
      } catch {
        // Keep the working layout if the save request fails.
      }
      if (!saved && board.queuedSnapshot === snapshot) board.queuedSnapshot = null;
    });
  }

  function key(inventory) {
    if (!inventory.slots || !Array.isArray(inventory.items) ||
      inventory.type === "shop" || inventory.type === "crafting") return;
    return JSON.stringify([session, inventory.id, inventory.type, inventory.slots, entries(inventory)]);
  }

  function clipMask({ mask, width, height }) {
    if (!mask?.length) return;
    const point = (x, y) => `${x * 100 / width}% ${y * 100 / height}%`;
    const origin = point(mask[0].x, mask[0].y);
    const points = [origin];
    for (const { x, y } of mask) {
      const start = point(x, y);
      points.push(start, point(x + 1, y), point(x + 1, y + 1), point(x, y + 1), start, origin);
    }
    return `polygon(evenodd, ${points.join(", ")})`;
  }

  function preview(destination, source, wholeStack, anchor = destination) {
    if (!destination?.empty || !source) return;
    const bounds = destination.geometry;
    let free = bounds.free;
    if (wholeStack && source.board === destination.board) {
      free = new Set(free);
      eachCell(source, source.x, source.y, (x, y) => free.add(cellIndex(bounds.columns, x, y)));
    }
    const position = dropPosition(source, anchor, bounds, free);
    if (!position) return;
    const column = "(var(--pokit-cell-w) + var(--pokit-gap))";
    const row = "(var(--pokit-cell-h) + var(--pokit-gap))";
    return {
      "--pokit-preview-left": `calc(${position.x - destination.x} * ${column} - 1px)`,
      "--pokit-preview-top": `calc(${position.y - destination.y} * ${row} - 1px)`,
      "--pokit-preview-width": `calc(${source.width} * ${column} - var(--pokit-gap))`,
      "--pokit-preview-height": `calc(${source.height} * ${row} - var(--pokit-gap))`,
      "--pokit-preview-mask": clipMask(source) ?? "none",
    };
  }

  async function layout(inventory) {
    const id = boardId(inventory);
    const board = getBoard(id);
    const request = Symbol();
    board.request = request;
    const signature = key(inventory);
    const items = entries(inventory);
    const restorePlayerLayout = inventory.type === "player" && !board.owner;
    const target = drop?.board === id && drop.expires >= performance.now() &&
      inventory.items.some((item) => item?.name === drop.name && item.slot === drop.slot) ? drop : null;
    try {
      const response = await send(`https://${resource}/pockitGridLayout`, {
        method: "POST",
        headers: { "Content-Type": "application/json; charset=UTF-8" },
        body: JSON.stringify({ slots: inventory.slots, items, restorePlayerLayout }),
      });
      if (!response.ok) return null;
      const result = await response.json();
      if (boards.get(id) !== board || board.request !== request || !Array.isArray(result?.placements)) return null;
      if (target && drop === target) drop = null;

      const stored = result.savedPlayerLayout;
      if (restorePlayerLayout && typeof stored?.owner === "string") {
        const names = new Map(items.map(({ slot, name }) => [slot, name]));
        const savedPositions = Array.isArray(stored.positions) ? stored.positions : [];
        for (const position of savedPositions) {
          if (!position || !names.has(position.slot) || names.get(position.slot) !== position.name ||
              !Number.isInteger(position.x) || !Number.isInteger(position.y)) continue;
          board.positions.set(position.slot, { x: position.x, y: position.y });
        }
        board.owner = stored.owner;
      }

      // Core can roll an optimistic move back after the server rejects it.
      const restore = !target && board.previous?.signature === signature;
      const saved = restore ? board.previous.positions : board.positions;
      const cells = arrange(result, saved, target);
      if (board.signature !== signature) {
        board.previous = { signature: board.signature, positions: board.positions };
        board.signature = signature;
      }
      board.positions = new Map(cells.filter((cell) => !cell.empty)
        .map(({ slot, x, y }) => [slot, { x, y }]));
      const geometry = { columns: result.columns, rows: result.rows, free: new Set() };
      for (const cell of cells) {
        if (cell.empty) geometry.free.add(cellIndex(geometry.columns, cell.x, cell.y));
      }
      return {
        columns: result.columns,
        rows: result.rows,
        placements: cells.map((cell) => ({
          ...cell,
          board: id,
          geometry,
          key: `${cell.x}-${cell.y}-${cell.slot ?? "space"}`,
          narrow: cell.width === 1,
          style: {
            gridColumn: `${cell.x} / span ${cell.width}`,
            gridRow: `${cell.y} / span ${cell.height}`,
            clipPath: clipMask(cell),
          },
        })),
      };
    } catch {
      return null;
    }
  }

  window.pokitGrid = { key, layout, persist, centeredAnchor, preview, rememberDrop };
  window.dispatchEvent(new MessageEvent("message", { data: { action: "pokitGrid:ready" } }));
})();
