(() => {
  const send = window.pokitInventoryFetch;
  const resource = window.GetParentResourceName?.();
  if (!send || !resource) return;

  // Core sends logical slots. Several empty cells can share a slot, so
  // remember the actual cell before the drag backend updates the inventory.
  const boards = new Map();
  const groupDestinations = new Set(["player", "stash", "container", "trunk", "glovebox", "drop", "dumpster", "temp"]);
  const persistentTypes = new Set(["player", "stash", "container", "trunk", "glovebox"]);
  let drop;
  let dragActive = false;
  let settingsVersion = 0;
  let playerLayoutSave = Promise.resolve();
  let session = 0;
  let quickMoving = false;

  window.addEventListener("message", ({ data }) => {
    if (data?.action === "pockitGrid:settingsChanged") settingsVersion = data.data;
    if (data?.action === "pockitGrid:layoutSaved") {
      const stored = data.data;
      const board = stored && boards.get(boardId(stored));
      if (board && board.owner === stored.owner && stored.layout.revision > board.revision) board.remoteLayout = stored.layout;
    }
    if (data?.action === "init") {
      session++;
      boards.clear();
      drop = null;
      dragActive = false;
    }
  });

  function beginDrag() { dragActive = true; }
  function endDrag() { dragActive = false; }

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

  function quickSlotOrder(cells, geometry, layers) {
    const hits = new Map();
    for (const item of cells) {
      if (item.empty) continue;
      const layer = layers.get(item.slot) ?? 0;
      eachCell(item, item.x, item.y, (x, y) => {
        const index = cellIndex(geometry.columns, x, y);
        if (usableCell(geometry, x, y) && layer >= (hits.get(index)?.layer ?? 0)) {
          hits.set(index, { slot: item.slot, layer });
        }
        return true;
      });
    }
    const slots = [...hits.keys()].sort((a, b) => a - b).map(index => hits.get(index).slot);
    return [...new Set(slots)].slice(0, 5);
  }

  function groupBoard(id) {
    const board = boards.get(id)?.geometry;
    return board && groupDestinations.has(board.type) ? board : undefined;
  }

  function sortPlayer(id) {
    const board = boards.get(id);
    if (board?.geometry?.type !== "player" || !board.geometry.items.size || quickMoving || dragActive) return false;
    board.sortRequested = board.signature;
    window.dispatchEvent(new MessageEvent("message", { data: { action: "pockitGrid:groupPlaced", data: id } }));
    return true;
  }

  function quickMove(sourceInventory, destinationInventory, sourceItem, count, matches, transfer) {
    const board = boards.get(boardId(destinationInventory));
    const destination = board && groupBoard(board.geometry?.key);
    const source = groupBoard(boardId(sourceInventory))?.items.get(sourceItem.slot);
    if (!source || !destination || board.signature !== key(destinationInventory)) return false;
    if (quickMoving) return true;
    quickMoving = true;
    const started = session;
    const free = new Set(destination.free);
    const stacks = destinationInventory.items.filter(item => item?.name && matches(item));
    board.quickDrops ||= new Map();

    void (async () => {
      let remaining = count;
      for (const stack of stacks) {
        if (remaining === 0 || session !== started) return;
        const moved = await transfer(stack.slot, remaining, true);
        remaining -= moved || 0;
      }
      for (const slot of destination.emptySlots) {
        if (remaining === 0 || session !== started) break;
        const position = firstFit(source, destination, free);
        if (!position) break;
        const target = { ...position, slot, name: source.name, expires: performance.now() + 5000 };
        board.quickDrops.set(slot, target);
        const moved = await transfer(slot, remaining, false);
        if (!moved) {
          if (board.quickDrops.get(slot) === target) board.quickDrops.delete(slot);
          break;
        }
        eachCell(source, position.x, position.y, (x, y) => free.delete(cellIndex(destination.columns, x, y)));
        remaining -= moved;
      }
    })().catch(() => {}).finally(() => { quickMoving = false; });
    return true;
  }

  function startGroup(board, selected) {
    if (!selected.length) return;
    const cells = selected.map(({ slot, count }) => {
      const item = board.items.get(slot);
      return item && { ...item, count };
    });
    if (cells.some(cell => !cell || !Number.isInteger(cell.count) || cell.count < 1)) return;
    const left = Math.min(...cells.map(cell => cell.x));
    const top = Math.min(...cells.map(cell => cell.y));
    const width = Math.max(...cells.map(cell => cell.x + cell.width)) - left;
    const height = Math.max(...cells.map(cell => cell.y + cell.height)) - top;
    return { board: board.key, width, height, items: cells.map(cell => ({
      ...cell, dx: cell.x - left, dy: cell.y - top,
    })) };
  }

  function planGroup(group, destination, x, y) {
    const source = groupBoard(group.board);
    if (!source || !destination) return;
    const same = source.key === destination.key;
    const selected = new Set(group.items.map(item => item.slot));
    for (const item of group.items) {
      const current = source.items.get(item.slot);
      if (!current || current.name !== item.name || current.x !== item.x || current.y !== item.y ||
          current.width !== item.width || current.height !== item.height) return;
    }

    const free = new Set(destination.free);
    const positions = [];
    for (const item of destination.items.values()) {
      if (same && selected.has(item.slot)) {
        eachCell(item, item.x, item.y, (cx, cy) => {
          const index = cellIndex(destination.columns, cx, cy);
          if (usableCell(destination, cx, cy) && destination.coverage.get(index) === 1) free.add(index);
          return true;
        });
      } else {
        positions.push({ slot: item.slot, name: item.name, x: item.x, y: item.y, order: item.order });
      }
    }
    const slots = destination.emptySlots;
    if (!same && slots.length < group.items.length) return;

    const moves = [];
    for (const [index, item] of group.items.entries()) {
      const targetX = x + item.dx;
      const targetY = y + item.dy;
      if (!fits(item, targetX, targetY, destination, free)) return;
      eachCell(item, targetX, targetY, (cx, cy) => free.delete(cellIndex(destination.columns, cx, cy)));
      const slot = same ? item.slot : slots[index];
      positions.push({ slot, name: item.name, x: targetX, y: targetY });
      if (!same) moves.push({ fromSlot: item.slot, toSlot: slot, name: item.name, count: item.count });
    }
    return { same, from: source.id, to: destination.id, moves, positions };
  }

  function rememberGroup(boardId, positions) {
    const board = boards.get(boardId);
    if (!board) return;
    board.groupPositions = { positions, expires: performance.now() + 15000 };
    return board.groupPositions;
  }

  function forgetGroup(boardId, ticket) {
    const board = boards.get(boardId);
    if (board?.groupPositions === ticket) board.groupPositions = null;
  }

  function fits(item, x, y, { columns, rows }, free) {
    if (x < 1 || y < 1 || x + item.width - 1 > columns || y + item.height - 1 > rows) return false;
    return eachCell(item, x, y, (cx, cy) => free.has(cellIndex(columns, cx, cy)));
  }

  function usableCell({ columns, rows, valid }, x, y) {
    return x >= 1 && x <= columns && y >= 1 && y <= rows && valid.has(cellIndex(columns, x, y));
  }

  function firstFit(item, bounds, free) {
    const { columns, rows } = bounds;
    for (let cell = 0; cell < columns * rows; cell++) {
      const x = cell % columns + 1;
      const y = Math.floor(cell / columns) + 1;
      if (fits(item, x, y, bounds, free)) return { x, y };
    }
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

  function arrange(placements, slots, bounds, positions, targets, allowOverlap, entries, reserved) {
    const { columns, rows } = bounds;
    const items = placements.filter((cell) => !cell.empty);
    const usedSlots = new Set(entries.map(item => item.slot));
    const spaces = Array.from({ length: slots }, (_, index) => index + 1).filter(slot => !usedSlots.has(slot));
    const free = new Set(bounds.valid);

    const placed = new Map();
    const targetSlots = new Map(targets.map(target => [target.slot, target]));
    let order = Math.max(0, ...Array.from(positions.values(), position => position.order || 0));
    function place(item, x, y, previous, force = false) {
      if (!force && !fits(item, x, y, bounds, free)) return false;
      eachCell(item, x, y, (cx, cy) => {
        if (usableCell(bounds, cx, cy)) free.delete(cellIndex(columns, cx, cy));
        return true;
      });
      placed.set(item.slot, { ...item, x, y, order: previous?.order ?? ++order });
      return true;
    }

    // Preserve existing anchors first. A swap inherits the other slot's anchor.
    for (const item of items) {
      const saved = positions.get(item.slot);
      if (!saved || targetSlots.has(item.slot)) continue;
      const x = Math.max(1, Math.min(saved.x, columns - item.width + 1));
      const y = Math.max(1, Math.min(saved.y, rows - item.height + 1));
      place(item, x, y, saved, allowOverlap || saved.overlap === true);
    }
    for (const target of targets) {
      const moved = items.find(item => item.slot === target.slot);
      if (!moved) continue;
      const position = dropPosition(moved, target, bounds, free);
      if (position) place(moved, position.x, position.y);
    }
    for (const item of items) {
      if (placed.has(item.slot)) continue;
      const position = firstFit(item, bounds, free);
      if (position) place(item, position.x, position.y);
      if (!placed.has(item.slot)) {
        // Existing items may outgrow the board when settings change.
        if (!allowOverlap && !items.some(cell => cell.unplaced) && !Array.from(positions.values()).some(cell => cell.overlap)) {
          return placements;
        }
        place(item, item.x, item.y, undefined, true);
      }
    }

    const result = [...placed.values()];
    const available = Math.max(0, free.size - reserved);
    [...free].sort((a, b) => a - b).forEach((cell, index) => result.push({
      slot: index < available ? spaces[Math.floor(index * spaces.length / available)] : undefined,
      reserved: index >= available,
      x: cell % columns + 1, y: Math.floor(cell / columns) + 1, width: 1, height: 1, empty: true,
    }));
    return result;
  }

  function entries(inventory) {
    return inventory.items.filter((item) => item?.name)
      .map(({ slot, name, metadata }) => ({ slot, name, equipped: inventory.type === "player" && metadata?.pockitEquipment?.id }));
  }

  function persist(inventory) {
    if (!persistentTypes.has(inventory.type)) return;
    const id = boardId(inventory);
    const board = boards.get(id);
    if (!board?.owner || board.signature !== key(inventory)) return;
    const positions = entries(inventory).filter(({ slot }) => board.positions.has(slot)).sort((a, b) => a.slot - b.slot)
      .map(({ slot, name }) => ({ slot, name, ...board.positions.get(slot) }));
    const snapshot = JSON.stringify(positions);
    if (board.queuedSnapshot === snapshot) return;
    board.queuedSnapshot = snapshot;

    playerLayoutSave = playerLayoutSave.then(async () => {
      if (boards.get(id) !== board || board.queuedSnapshot !== snapshot) return;
      let saved = false;
      try {
        const response = await send(`https://${resource}/pockitGridSavePlayerLayout`, {
          method: "POST",
          headers: { "Content-Type": "application/json; charset=UTF-8" },
          body: JSON.stringify({ owner: board.owner, type: inventory.type, id: inventory.id, revision: board.revision, positions }),
        });
        const result = response.ok && await response.json();
        if (Number.isInteger(result?.revision)) {
          saved = true;
          board.revision = Math.max(board.revision, result.revision);
        } else if (result?.stale && result.layout && boards.get(id) === board) {
          board.remoteLayout = result.layout;
          window.dispatchEvent(new MessageEvent("message", { data: { action: "pockitGrid:groupPlaced" } }));
        }
      } catch {
        // Keep the working layout if the save request fails.
      }
      if (!saved && board.queuedSnapshot === snapshot) board.queuedSnapshot = null;
    });
  }

  function key(inventory) {
    if (!inventory.slots || !Array.isArray(inventory.items) ||
      inventory.type === "shop" || inventory.type === "crafting") return;
    return JSON.stringify([session, settingsVersion, inventory.id, inventory.type, inventory.slots, entries(inventory)]);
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

  const itemDecorations = new Map();

  function itemDecoration({ width, height, mask }) {
    const key = JSON.stringify([width, height, mask]);
    const cached = itemDecorations.get(key);
    if (cached) return cached;

    const occupied = new Set();
    const tile = (x, y) => `${x},${y}`;
    eachCell({ width, height, mask }, 0, 0, (x, y) => {
      occupied.add(tile(x, y));
      return true;
    });
    const has = (x, y) => occupied.has(tile(x, y));
    let face = { x: 0, y: 0, width: 1, height: 1, area: 0 };
    const edges = new Map();
    let first;
    const directions = [[1, 0], [0, 1], [-1, 0], [0, -1]];
    function addEdge(x, y, direction) {
      const point = tile(x, y);
      if (!edges.has(point)) edges.set(point, []);
      edges.get(point).push(direction);
      first ??= { x, y, direction };
    }

    for (let y = 0; y < height; y++) {
      for (let x = 0; x < width; x++) {
        if (!has(x, y)) continue;
        if (!has(x, y - 1)) addEdge(x, y, 0);
        if (!has(x + 1, y)) addEdge(x + 1, y, 1);
        if (!has(x, y + 1)) addEdge(x + 1, y + 1, 2);
        if (!has(x - 1, y)) addEdge(x, y + 1, 3);
        let rowWidth = width - x;
        for (let bottom = y; bottom < height && rowWidth > 0; bottom++) {
          let filled = 0;
          while (filled < rowWidth && has(x + filled, bottom)) filled++;
          rowWidth = filled;
          if (!rowWidth) break;
          const tall = bottom - y + 1;
          const rectangle = { x, y, width: rowWidth, height: tall, area: rowWidth * tall };
          if (rectangle.area > face.area || (rectangle.area === face.area && rowWidth > face.width)) {
            face = rectangle;
          }
        }
      }
    }

    const outline = [];
    if (first) {
      let { x, y, direction } = first;
      // Walk clockwise around the exterior. At shared corners, keep the item on the right.
      do {
        outline.push({ x, y, direction });
        const [dx, dy] = directions[direction];
        x += dx;
        y += dy;
        const outgoing = edges.get(tile(x, y));
        const turns = [(direction + 1) % 4, direction, (direction + 3) % 4];
        direction = turns.find(turn => outgoing?.includes(turn));
      } while (direction !== undefined && (x !== first.x || y !== first.y || direction !== first.direction) &&
        outline.length <= occupied.size * 4);
    }

    const corners = outline.filter((point, index) => point.direction !== outline[(index + outline.length - 1) % outline.length].direction);
    const angle = Math.atan2(face.height, face.width) * 0.72;
    const value = {
      face: {
        left: `${face.x / width * 100}%`, top: `${face.y / height * 100}%`,
        width: `${face.width / width * 100}%`, height: `${face.height / height * 100}%`,
      },
      angle: -angle * 180 / Math.PI,
      outline: corners.map((point, index) => {
        const previous = corners[(index + corners.length - 1) % corners.length];
        const [dx, dy] = directions[point.direction];
        const [previousX, previousY] = directions[previous.direction];
        return { x: point.x / width, y: point.y / height, insetX: -dy - previousY, insetY: dx + previousX };
      }),
    };
    if (itemDecorations.size >= 128) itemDecorations.delete(itemDecorations.keys().next().value);
    itemDecorations.set(key, value);
    return value;
  }

  function fitItemName(name, angle) {
    const face = name.parentElement;
    const width = face.clientWidth * 0.9;
    const height = face.clientHeight * 0.9;
    if (!width || !height) return;

    const font = getComputedStyle(name);
    const lineSpacing = parseFloat(font.lineHeight) / parseFloat(font.fontSize);
    const radians = angle * Math.PI / 180;
    const cosine = Math.abs(Math.cos(radians));
    const sine = Math.abs(Math.sin(radians));
    const heightLimit = Math.min(width / sine, height / cosine);
    let lower = 1;
    let upper = Math.floor(2 * heightLimit / lineSpacing);
    let fittedSize;
    let fittedWidth;

    // Search in half-pixel steps and let the browser handle line breaks.
    while (lower <= upper) {
      const step = Math.floor((lower + upper) / 2);
      const size = step / 2;
      const lineHeight = size * lineSpacing;
      name.style.fontSize = size + "px";
      let lineWidth;

      for (let lines = 1; lines * lineHeight < heightLimit;) {
        // These limits keep both sides of the rotated text box inside the face.
        const textHeight = lines * lineHeight;
        const textWidth = Math.min((width - sine * textHeight) / cosine, (height - cosine * textHeight) / sine);
        name.style.width = textWidth + "px";
        if (name.scrollWidth > Math.ceil(textWidth)) break;
        const actualLines = Math.round(name.offsetHeight / lineHeight);
        if (actualLines <= lines) {
          lineWidth = textWidth;
          break;
        }
        lines = actualLines;
      }

      if (lineWidth === undefined) {
        upper = step - 1;
      } else {
        lower = step + 1;
        fittedSize = size;
        fittedWidth = lineWidth;
      }
    }

    name.style.fontSize = fittedSize === undefined ? "" : fittedSize + "px";
    name.style.width = fittedWidth === undefined ? "" : fittedWidth + "px";
  }

  const durabilityColors = [[239, 110, 114], [239, 161, 95], [230, 213, 106], [182, 216, 114], [107, 198, 142]];

  function drawDurability(canvas, outline, durability) {
    const { width, height } = canvas.getBoundingClientRect();
    if (!(width > 0 && height > 0) || outline.length < 4) return;
    const context = canvas.getContext('2d');
    if (!context) return;
    const scale = Math.min(window.devicePixelRatio || 1, 2);
    canvas.width = Math.ceil(width * scale);
    canvas.height = Math.ceil(height * scale);
    context.setTransform(canvas.width / width, 0, 0, canvas.height / height, 0, 0);

    const inset = Math.min(4, Math.min(width, height) / 7);
    const path = outline.map(point => ({
      x: point.x * width + point.insetX * inset,
      y: point.y * height + point.insetY * inset,
    }));
    context.beginPath();
    context.moveTo(path[0].x, path[0].y);
    let perimeter = 0;
    for (let index = 0; index < path.length; index++) {
      const point = path[index];
      const next = path[(index + 1) % path.length];
      perimeter += Math.hypot(next.x - point.x, next.y - point.y);
      context.lineTo(next.x, next.y);
    }
    context.closePath();
    context.lineWidth = 1.25;
    context.lineJoin = 'round';
    context.lineCap = 'round';
    const fraction = Math.max(0, Math.min(1, durability / 100));
    const colorPosition = fraction * (durabilityColors.length - 1);
    const index = Math.floor(colorPosition);
    const from = durabilityColors[index];
    const to = durabilityColors[Math.min(index + 1, durabilityColors.length - 1)];
    const mix = colorPosition - index;
    const color = from.map((channel, component) => Math.round(channel + (to[component] - channel) * mix));
    context.strokeStyle = `rgb(${color.join(', ')})`;
    const lowDurability = Math.max(0, 1 - fraction / 0.1);
    context.globalAlpha = 0.2 + 0.32 * lowDurability;
    context.stroke();
    if (fraction === 0) return;
    if (fraction < 1) context.setLineDash([perimeter * fraction, perimeter]);
    context.globalAlpha = 0.8;
    context.stroke();
  }

  function dropAnchor(destination, source, wholeStack, anchor = destination) {
    if (!destination?.empty || !source) return;
    const bounds = destination.geometry;
    if (destination.reserved && !source.equipment) return;
    let free = bounds.free;
    if (source.equipment) {
      free = new Set([...free, ...bounds.reserved]);
    } else if (wholeStack && source.board === destination.board) {
      free = new Set(free);
      eachCell(source, source.x, source.y, (x, y) => {
        const index = cellIndex(bounds.columns, x, y);
        if (usableCell(bounds, x, y) && bounds.coverage.get(index) === 1) free.add(index);
        return true;
      });
    }
    return dropPosition(source, anchor, bounds, free);
  }

  function preview(destination, source, wholeStack, anchor = destination) {
    const position = dropAnchor(destination, source, wholeStack, anchor);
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
    const requestVersion = settingsVersion;
    const restorePlayerLayout = persistentTypes.has(inventory.type) && !board.owner;
    const target = drop?.board === id && drop.expires >= performance.now() &&
      items.some((item) => item.name === drop.name && item.slot === drop.slot && !item.equipped) ? drop : null;
    try {
      const response = await send(`https://${resource}/pockitGridLayout`, {
        method: "POST",
        headers: { "Content-Type": "application/json; charset=UTF-8" },
        body: JSON.stringify({ slots: inventory.slots, items, restorePlayerLayout, type: inventory.type, id: inventory.id }),
      });
      if (!response.ok) return null;
      const result = await response.json();
      if (boards.get(id) !== board || board.request !== request || !Array.isArray(result?.placements)) return null;
      if (target && drop === target) drop = null;

      const version = result.settingsVersion ?? requestVersion;
      const stored = board.remoteLayout ?? result.savedPlayerLayout;
      let restoringLegacyRotation = false;
      if (stored && (board.owner || typeof stored.owner === "string")) {
        const names = new Map(items.map(({ slot, name }) => [slot, name]));
        const savedPositions = Array.isArray(stored.positions) ? stored.positions : [];
        board.positions = new Map();
        for (const position of savedPositions) {
          if (!position || !names.has(position.slot) || names.get(position.slot) !== position.name ||
              !Number.isInteger(position.x) || !Number.isInteger(position.y)) continue;
          const { slot, x, y, order, overlap, rotation } = position;
          // A legacy position can overlap its neighbors when restored in the configured shape.
          if (Number.isInteger(rotation) && rotation !== 0) restoringLegacyRotation = true;
          board.positions.set(slot, { x, y, order, overlap });
        }
        board.owner = stored.owner ?? board.owner;
        board.revision = stored.revision ?? 0;
        board.settingsVersion = stored.settingsVersion ?? 0;
        board.queuedSnapshot = JSON.stringify(savedPositions);
        board.remoteLayout = null;
      }

      // Core can roll an optimistic move back after the server rejects it.
      const group = board.groupPositions;
      const entryNames = new Map(items.map(({ slot, name }) => [slot, name]));
      const targets = target ? [target] : [];
      for (const [slot, pending] of board.quickDrops ?? []) {
        if (pending.expires < performance.now()) board.quickDrops.delete(slot);
        else if (entryNames.get(slot) === pending.name) {
          targets.push(pending);
          board.quickDrops.delete(slot);
        }
      }
      const placedCount = result.placements.filter(cell => !cell.empty).length;
      const placingGroup = group?.expires >= performance.now() && group.positions.length === placedCount &&
        group.positions.every(({ slot, name }) => entryNames.get(slot) === name);
      const sortRequested = board.sortRequested === signature;
      board.sortRequested = undefined;
      const sort = sortRequested && !placingGroup && targets.length === 0 &&
        !result.placements.some(cell => cell.unplaced);
      if (sortRequested && !sort) {
        window.dispatchEvent(new MessageEvent("message", { data: { action: "pockitGrid:sortFailed" } }));
      }
      if (sort) {
        const area = cell => cell.mask?.length ?? cell.width * cell.height;
        result.placements.sort((left, right) => Number(Boolean(left.empty)) - Number(Boolean(right.empty)) ||
          area(right) - area(left) || (entryNames.get(left.slot) ?? "").localeCompare(entryNames.get(right.slot) ?? "") ||
          left.slot - right.slot);
      }
      const restore = !stored && targets.length === 0 && board.previous?.signature === signature;
      const saved = sort ? new Map() : placingGroup ? new Map(group.positions.map(position => [position.slot, position])) :
        restore ? board.previous.positions : board.positions;
      const changedSettings = board.settingsVersion !== undefined && board.settingsVersion !== version;
      // The server's default layout defines usable cells, including partial last rows.
      const geometry = { columns: result.columns, rows: result.rows, valid: new Set(), free: new Set(), reserved: new Set(), coverage: new Map() };
      for (const cell of result.placements) {
        if (!cell.unplaced) eachCell(cell, cell.x, cell.y, (x, y) => geometry.valid.add(cellIndex(geometry.columns, x, y)));
      }
      const cells = arrange(result.placements, inventory.slots, geometry, saved, placingGroup ? [] : targets,
        !sort && (changedSettings || restoringLegacyRotation), items, result.reserved ?? 0);
      board.settingsVersion = version;
      if (placingGroup || group?.expires < performance.now()) board.groupPositions = null;
      if (board.signature !== signature) {
        board.previous = { signature: board.signature, positions: board.positions };
        board.signature = signature;
      }
      for (const cell of cells) {
        if (cell.empty) {
          const spaces = cell.reserved ? geometry.reserved : geometry.free;
          spaces.add(cellIndex(geometry.columns, cell.x, cell.y));
        } else {
          eachCell(cell, cell.x, cell.y, (x, y) => {
            if (usableCell(geometry, x, y)) {
              const index = cellIndex(geometry.columns, x, y);
              geometry.coverage.set(index, (geometry.coverage.get(index) || 0) + 1);
            }
            return true;
          });
        }
      }
      const overlaps = new Map();
      board.positions = new Map(cells.filter(cell => !cell.empty).map(cell => {
        const overlap = !eachCell(cell, cell.x, cell.y, (x, y) =>
          usableCell(geometry, x, y) && geometry.coverage.get(cellIndex(geometry.columns, x, y)) === 1);
        const position = { x: cell.x, y: cell.y, order: cell.order ?? cell.slot, overlap };
        if (overlap) overlaps.set(cell.slot, position.order);
        return [cell.slot, position];
      }));
      const layers = [...overlaps].sort((a, b) => a[1] - b[1]);
      board.overlaps = new Map(layers.map(([slot], index) => [slot, index + 1]));
      board.geometry = {
        ...geometry, key: id, id: inventory.id, type: inventory.type,
        items: new Map(cells.filter(cell => !cell.empty).map(cell => [cell.slot, { ...cell, name: entryNames.get(cell.slot) }])),
        emptySlots: Array.from({ length: inventory.slots }, (_, index) => index + 1).filter(slot => !entryNames.has(slot)),
      };
      return {
        columns: result.columns,
        rows: result.rows,
        quickSlots: inventory.type === "player" && window.pokitStorageUi?.grid && !window.pokitStorageUi.window
          ? quickSlotOrder(cells, geometry, board.overlaps) : undefined,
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
            zIndex: board.overlaps.get(cell.slot),
          },
        })),
      };
    } catch {
      return null;
    }
  }

  window.pokitGrid = { key, layout, persist, centeredAnchor, dropAnchor, preview, rememberDrop, beginDrag, endDrag, quickMove,
    sortPlayer, groupBoard, startGroup, planGroup, rememberGroup, forgetGroup, eachCell, clipMask,
    itemDecoration, fitItemName, drawDurability };
  window.dispatchEvent(new MessageEvent("message", { data: { action: "pokitGrid:ready" } }));
})();
