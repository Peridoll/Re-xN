(() => {
  const root = document.getElementById("root");
  const resource = window.GetParentResourceName?.();
  const send = window.pokitInventoryFetch;
  if (!root || !resource || !send) return;

  const selectionBox = document.createElement("div");
  selectionBox.className = "pokit-group-selection";
  selectionBox.hidden = true;
  const ghost = document.createElement("div");
  ghost.className = "pokit-group-ghost";
  ghost.hidden = true;
  document.body.append(selectionBox, ghost);

  let selecting;
  let floating;
  let lastPoint;
  let marked = [];
  let moving = false;
  let suppressContext = false;

  function gridAt(node) {
    const grid = node?.closest(".pokit-grid-container");
    const id = grid?.querySelector("[data-pokit-board]")?.dataset.pokitBoard;
    if (!grid || grid.closest(".pokit-window-inactive") || getComputedStyle(grid).pointerEvents === "none") return;
    const board = id && window.pokitGrid?.groupBoard(id);
    if (!board) return;
    const rect = grid.getBoundingClientRect();
    const style = getComputedStyle(grid);
    const width = parseFloat(style.gridTemplateColumns);
    const height = parseFloat(style.gridTemplateRows);
    const stepX = width + (parseFloat(style.columnGap) || 0);
    const stepY = height + (parseFloat(style.rowGap) || 0);
    if (!(stepX > 0 && stepY > 0)) return;
    return {
      grid, board, rect, width, height, stepX, stepY,
      left: rect.left + grid.clientLeft - grid.scrollLeft,
      top: rect.top + grid.clientTop - grid.scrollTop,
    };
  }

  function clearMarks() {
    for (const node of marked) node.classList.remove("pokit-group-selected");
    marked = [];
  }

  function cancel() {
    selecting = undefined;
    floating = undefined;
    lastPoint = undefined;
    selectionBox.hidden = true;
    ghost.hidden = true;
    ghost.replaceChildren();
    clearMarks();
  }

  function position(element, x, y, width, height) {
    element.style.left = x + "px";
    element.style.top = y + "px";
    element.style.width = width + "px";
    element.style.height = height + "px";
  }

  function selectWithin(view, start, point) {
    const left = Math.max(view.rect.left, Math.min(start.x, point.x));
    const top = Math.max(view.rect.top, Math.min(start.y, point.y));
    const right = Math.min(view.rect.right, Math.max(start.x, point.x));
    const bottom = Math.min(view.rect.bottom, Math.max(start.y, point.y));
    selectionBox.hidden = false;
    position(selectionBox, left, top, Math.max(1, right - left), Math.max(1, bottom - top));

    const selected = [];
    clearMarks();
    for (const node of view.grid.querySelectorAll("[data-pokit-name][data-pokit-board]")) {
      const slot = Number(node.dataset.pokitSlot);
      const item = view.board.items.get(slot);
      if (!item) continue;
      const misses = window.pokitGrid.eachCell(item, item.x, item.y, (x, y) => {
        const cellLeft = view.left + (x - 1) * view.stepX;
        const cellTop = view.top + (y - 1) * view.stepY;
        return cellLeft >= right || cellLeft + view.width <= left ||
          cellTop >= bottom || cellTop + view.height <= top;
      });
      if (!misses) {
        node.classList.add("pokit-group-selected");
        marked.push(node);
        selected.push({
          slot, count: Number(node.dataset.pokitCount),
          image: node.dataset.pokitItemImage ? `url(${JSON.stringify(node.dataset.pokitItemImage)})` :
            node.querySelector(".inventory-slot")?.style.backgroundImage,
        });
      }
    }
    return selected;
  }

  function floatAt(point) {
    const view = gridAt(document.elementFromPoint(point.x, point.y));
    const sizing = view || floating.view;
    const group = floating.group;
    const x = view && 1 + Math.round((point.x - view.left) / view.stepX - group.width / 2);
    const y = view && 1 + Math.round((point.y - view.top) / view.stepY - group.height / 2);
    const plan = view && window.pokitGrid.planGroup(group, view.board, x, y);
    floating.target = plan && { plan, key: view.board.key };

    const width = (group.width - 1) * sizing.stepX + sizing.width;
    const height = (group.height - 1) * sizing.stepY + sizing.height;
    position(ghost, view ? view.left + (x - 1) * view.stepX : point.x - width / 2,
      view ? view.top + (y - 1) * view.stepY : point.y - height / 2, width, height);
    ghost.classList.toggle("pokit-group-valid", Boolean(plan));
    group.items.forEach((item, index) => {
      position(ghost.children[index], item.dx * sizing.stepX, item.dy * sizing.stepY,
        (item.width - 1) * sizing.stepX + sizing.width, (item.height - 1) * sizing.stepY + sizing.height);
    });
  }

  async function place(target) {
    const ticket = window.pokitGrid.rememberGroup(target.key, target.plan.positions);
    if (!ticket) return;
    if (target.plan.same) {
      window.dispatchEvent(new MessageEvent("message", {
        data: { action: "pockitGrid:groupPlaced", data: target.key },
      }));
      return;
    }

    moving = true;
    let success = false;
    try {
      const response = await send("https://" + resource + "/pockitStorageWindowMoveGroup", {
        method: "POST",
        headers: { "Content-Type": "application/json; charset=UTF-8" },
        body: JSON.stringify(target.plan),
      });
      success = response.ok && await response.json() === true;
    } catch {
      // Core has kept or refreshed the original slots.
    } finally {
      moving = false;
      if (!success) {
        window.pokitGrid.forgetGroup(target.key, ticket);
        window.dispatchEvent(new MessageEvent("message", { data: { action: "pockitStorageWindow:groupRejected" } }));
      }
    }
  }

  window.addEventListener("pointerdown", event => {
    if (moving && event.target.closest?.(".pokit-grid-container")) {
      event.preventDefault();
      event.stopImmediatePropagation();
      return;
    }
    if (event.button === 2) suppressContext = false;
    if (floating) {
      if (event.button === 2) {
        event.preventDefault();
        event.stopImmediatePropagation();
        suppressContext = true;
        cancel();
      } else if (event.button === 0) {
        event.preventDefault();
        event.stopImmediatePropagation();
      }
      return;
    }
    if (event.button !== 2 || moving || document.body.classList.contains("inv-dragging")) return;
    const view = gridAt(event.target);
    if (!view) return;
    selecting = { view, x: event.clientX, y: event.clientY, pointer: event.pointerId, startNode: event.target };
  }, true);

  window.addEventListener("pointermove", event => {
    const point = { x: event.clientX, y: event.clientY };
    if (floating) {
      lastPoint = point;
      floatAt(point);
    } else if (selecting && event.pointerId === selecting.pointer) {
      if (!(event.buttons & 2)) return cancel();
      if (!selecting.moved && Math.hypot(point.x - selecting.x, point.y - selecting.y) < 6) return;
      selecting.moved = true;
      suppressContext = true;
      event.preventDefault();
      const view = gridAt(selecting.startNode);
      if (!view || view.board.key !== selecting.view.board.key) return cancel();
      selectWithin(view, selecting, point);
    }
  }, true);

  window.addEventListener("pointerup", event => {
    if (!selecting || event.button !== 2 || event.pointerId !== selecting.pointer) return;
    const selection = selecting;
    selecting = undefined;
    selectionBox.hidden = true;
    if (!selection.moved) {
      if (selection.earlyContext && selection.startNode.isConnected) {
        selection.startNode.dispatchEvent(new MouseEvent("contextmenu", {
          bubbles: true, cancelable: true, button: 2, clientX: event.clientX, clientY: event.clientY,
        }));
        suppressContext = true;
      }
      return;
    }

    const view = gridAt(selection.startNode);
    if (!view || view.board.key !== selection.view.board.key) return cancel();
    const point = { x: event.clientX, y: event.clientY };
    const selected = selectWithin(view, selection, point);
    selectionBox.hidden = true;
    const group = window.pokitGrid.startGroup(view.board, selected);
    if (!group) return cancel();
    floating = { group, view };
    ghost.replaceChildren(...group.items.map((item, index) => {
      const cell = document.createElement("span");
      cell.className = "pokit-group-item";
      cell.style.backgroundImage = selected[index].image || "none";
      cell.style.clipPath = window.pokitGrid.clipMask(item) || "none";
      return cell;
    }));
    ghost.hidden = false;
    lastPoint = point;
    floatAt(point);
  }, true);

  window.addEventListener("contextmenu", event => {
    if (!selecting && !floating && !suppressContext) return;
    if (selecting && !selecting.moved) selecting.earlyContext = true;
    suppressContext = false;
    event.preventDefault();
    event.stopImmediatePropagation();
  }, true);

  window.addEventListener("click", event => {
    if (!floating || event.button !== 0) return;
    event.preventDefault();
    event.stopImmediatePropagation();
    floatAt({ x: event.clientX, y: event.clientY });
    const { target } = floating;
    if (!target) return;
    cancel();
    void place(target);
  }, true);

  window.addEventListener("scroll", () => { if (floating && lastPoint) floatAt(lastPoint); }, true);
  window.addEventListener("dragstart", event => {
    if (moving || floating || selecting?.moved) event.preventDefault();
  }, true);
  window.addEventListener("pointercancel", cancel);
  window.addEventListener("blur", cancel);
  window.addEventListener("message", ({ data }) => {
    if (data?.action === "closeInventory" || data?.action === "init" ||
        data?.action === "setupInventory" && data.data?.leftInventory ||
        data?.action === "setInventoryVisible" && data.data === false) cancel();
  });
})();
