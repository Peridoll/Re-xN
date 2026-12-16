(() => {
  const send = window.pokitInventoryFetch;
  const resource = window.GetParentResourceName?.();
  if (!resource || !send) return;

  async function request(action, data = {}) {
    try {
      const response = await send(`https://${resource}/${action}`, {
        method: "POST",
        headers: { "Content-Type": "application/json; charset=UTF-8" },
        body: JSON.stringify(data),
      });
      return response.ok && await response.json() === true;
    } catch {
      return false;
    }
  }

  const root = document.getElementById("root");
  const equipment = document.createElement("section");
  equipment.className = "pockit-equipment";
  equipment.setAttribute("aria-label", "装備");
  const figure = document.createElement("img");
  figure.className = "pockit-equipment-figure";
  figure.alt = "プレイヤーのシルエット";
  figure.draggable = false;
  const moduleUrl = new URL(document.currentScript.src);
  const figureUrl = new URL("silhouettes.png", moduleUrl);
  figureUrl.search = moduleUrl.search;
  figure.src = figureUrl.href;
  const hands = document.createElement("div");
  hands.className = "pockit-equipment-hands";
  const handSlots = document.createElement("div");
  handSlots.className = "pockit-hand-slots";
  const akimboControl = document.createElement("div");
  akimboControl.className = "pockit-equipment-akimbo-control";
  const ammoRows = document.createElement("div");
  ammoRows.className = "pockit-equipment-ammo-rows";
  ammoRows.setAttribute("aria-label", "マガジンと弾薬");
  const quickKeys = document.createElement("div");
  quickKeys.className = "pockit-equipment-quick-keys";
  quickKeys.setAttribute("aria-label", "クイックキー設定");
  const images = `https://cfx-nui-${resource}/lib/ox_inventory/web/images/`;
  equipment.style.setProperty("--pockit-ammo-image", `url("${images}ammo-9.png")`);
  equipment.style.setProperty("--pockit-magazine-image", `url("${images}at_clip_extended.png")`);
  equipment.style.setProperty("--pockit-ammo-pouch-image", 'url("https://cfx-nui-ptech_aimrk_magazine/web/magazine-pouch-256.png")');
  const status = document.createElement("p");
  status.className = "pockit-equipment-status";
  status.setAttribute("role", "status");
  hands.append(handSlots, ammoRows, status);
  equipment.append(figure, hands, quickKeys);
  const keyMenu = document.createElement("div");
  keyMenu.className = "pockit-equipment-key-menu";
  keyMenu.hidden = true;
  document.body.append(keyMenu);

  const wheel = document.createElement("section");
  wheel.className = "pockit-pouch-wheel";
  wheel.setAttribute("aria-label", "ポーチのクイック選択");
  wheel.hidden = true;
  document.body.append(wheel);

  let wheelState;
  let figureReady = false;
  let inventoryOpen = Boolean(root.querySelector(".inventory-wrapper"));
  let updatingSlot = false;
  let slotTargets = [];
  let quickBindings = [];
  let lastSlots;
  let capturingKey;
  const equippedItems = new WeakMap();

  function text(tag, className, value) {
    const element = document.createElement(tag);
    element.className = className;
    element.textContent = value;
    return element;
  }

  function icon(item) {
    const image = document.createElement("img");
    image.className = "pockit-item-icon";
    image.alt = "";
    if (item.image && /^(?:nui|https?):\/\//i.test(item.image)) image.src = item.image;
    image.draggable = false;
    return image;
  }

  async function changeSlot(action, data) {
    if (updatingSlot || !inventoryOpen) return;
    status.textContent = "";
    updatingSlot = true;
    const changed = await request(action, data);
    updatingSlot = false;
    if (!changed && inventoryOpen) status.textContent = action === "pockitEquipmentBindHand"
      ? "このキーは登録できません" : "装備を変更できませんでした";
    return changed;
  }

  function closeKeyMenu() {
    keyMenu.hidden = true;
    capturingKey = undefined;
  }

  function closeEquipment() {
    closeKeyMenu();
    if (document.body.classList.contains("pokit-equipment-return-drag")) {
      document.body.classList.remove("pokit-equipment-return-drag");
      window.pokitGrid?.endDrag?.();
    }
    status.textContent = "";
  }

  function openKeyMenu(event, id, canDraw = false) {
    event.preventDefault();
    if (!inventoryOpen || updatingSlot) return;
    window.pokitCloseEquipmentItemMenu?.();
    capturingKey = undefined;
    const register = text("button", "", "キー登録");
    register.type = "button";
    register.addEventListener("click", () => {
      capturingKey = id;
      const prompt = text("span", "", "登録するキーを押してください（Backspaceで解除、Escで取消）");
      prompt.setAttribute("role", "status");
      keyMenu.replaceChildren(prompt);
    });
    const reset = text("button", "", id === "akimbo" ? "キー登録を解除" : "初期キーに戻す");
    reset.type = "button";
    reset.addEventListener("click", () => {
      closeKeyMenu();
      void changeSlot("pockitEquipmentBindHand", { id, key: false });
    });
    keyMenu.replaceChildren(register, reset);
    if (canDraw) {
      const draw = text("button", "", "二丁で構える");
      draw.type = "button";
      draw.addEventListener("click", () => {
        closeKeyMenu();
        void changeSlot("pockitEquipmentDrawAkimbo", {});
      });
      keyMenu.prepend(draw);
    }
    keyMenu.hidden = false;
    const anchor = event.currentTarget.getBoundingClientRect();
    keyMenu.style.left = Math.max(0, Math.min(event.clientX || anchor.left, window.innerWidth - keyMenu.offsetWidth)) + "px";
    keyMenu.style.top = Math.max(0, Math.min(event.clientY || anchor.bottom, window.innerHeight - keyMenu.offsetHeight)) + "px";
    register.focus();
  }

  window.addEventListener("pointerdown", event => {
    if (!keyMenu.contains(event.target)) closeKeyMenu();
  }, true);
  window.addEventListener("keydown", event => {
    if (keyMenu.hidden || (!capturingKey && event.code !== "Escape")) return;
    event.preventDefault();
    event.stopImmediatePropagation();
    if (event.code === "Escape") return closeKeyMenu();
    if (event.ctrlKey || event.altKey || event.metaKey || event.shiftKey || event.repeat) return;
    const match = event.code.match(/^(?:Key([A-Z])|Digit([0-9])|(F(?:[1-9]|1[0-2])))$/);
    if (!match && event.code !== "Backspace") return;
    const key = match ? match[1] || match[2] || match[3] : "";
    const id = capturingKey;
    closeKeyMenu();
    void changeSlot("pockitEquipmentBindHand", { id, key });
  }, true);

  function akimboButton(key, canDraw) {
    const button = document.createElement("button");
    button.type = "button";
    button.className = "pockit-equipment-akimbo";
    button.title = key ? `アキンボ (${key})` : "アキンボ";
    button.setAttribute("aria-label", button.title);
    const mark = document.createElementNS("http://www.w3.org/2000/svg", "svg");
    mark.setAttribute("viewBox", "0 0 24 24");
    mark.setAttribute("aria-hidden", "true");
    const shape = document.createElementNS("http://www.w3.org/2000/svg", "path");
    shape.setAttribute("d", "M3 3h8v7H8l-1 5H4l1-5H3zM13 3h8v7h-2l1 5h-3l-1-5h-3z");
    mark.append(shape);
    button.append(mark);
    if (key) button.append(text("span", "pockit-equipment-akimbo-key", key));
    button.addEventListener("click", event => openKeyMenu(event, "akimbo", canDraw));
    button.addEventListener("contextmenu", event => openKeyMenu(event, "akimbo", canDraw));
    return button;
  }

  function renderSlots(slots) {
    const signature = JSON.stringify(slots);
    if (signature === lastSlots) return;
    lastSlots = signature;
    const handCards = [];
    const ammoCards = [];
    const nextQuickBindings = [];
    let akimbo;
    for (const { id, label, kind, key, rightKey, item, combined, bindingId, slot, row, column, canDraw } of slots) {
      if (kind === "akimbo") {
        akimbo = { button: akimboButton(key, canDraw), key };
        continue;
      }
      if (kind === "quickKey") {
        document.body.style.setProperty(`--pockit-inventory-key-${slot}`, JSON.stringify(key ?? ""));
        nextQuickBindings.push({ id, slot, key });
        continue;
      }
      const card = document.createElement("div");
      card.className = "inventory-slot pockit-equipment-slot";
      card.dataset.equipmentSlot = id;
      card.dataset.equipmentKind = kind;
      card.setAttribute("aria-label", combined ? "両手" : label);
      if (combined) card.classList.add("pockit-equipment-two-handed");

      const heading = text("div", "pockit-equipment-heading", "");
      if (kind === "hand") {
        heading.append(text("span", "inventory-slot-number", key ?? "未設定"));
        if (combined) heading.append(text("span", "inventory-slot-number", rightKey ?? "未設定"));
      } else if (key) {
        heading.append(text("span", "inventory-slot-number", key));
      }
      if (row) {
        card.classList.add("pockit-equipment-compact");
        card.title = label;
        card.style.gridRow = row;
        card.style.gridColumn = column;
      }
      card.append(heading);

      if (item) {
        equippedItems.set(card, item);
        card.classList.add("pockit-equipment-occupied");
        card.title = item.label;
        card.append(icon(item));
        if (kind === "ammo") heading.append(text("span", "pockit-equipment-rounds", item.count));
        const address = { id, slot: item.slot, name: item.name };
        if (kind === "pouch" || kind === "ammoPouch") {
          card.title = `${item.label}（ダブルクリックで開く）`;
          card.addEventListener("dblclick", async () => {
            if (await changeSlot("pockitEquipmentOpenPouch", address) && inventoryOpen) {
              window.dispatchEvent(new Event("pockitEquipment:pouchOpened"));
            }
          });
        }
        if (kind === "magazine") {
          if (Number.isInteger(item.rounds)) {
            heading.append(text("span", "pockit-equipment-rounds", item.rounds));
          }
          card.addEventListener("contextmenu", (event) => {
            event.preventDefault();
            window.pokitOpenEquipmentItemMenu?.(address, event.clientX, event.clientY);
          });
          if (item.rounds === 0) {
            card.classList.add("pockit-equipment-spent");
            const refill = text("button", "pockit-equipment-refill", "↻");
            refill.type = "button";
            refill.title = "同じ弾薬を装填";
            refill.setAttribute("aria-label", refill.title);
            refill.addEventListener("click", () => changeSlot("pockitEquipmentRefill", address));
            card.append(refill);
          }
        }
      }
      if (kind === "hand") {
        if (item) {
          card.addEventListener("contextmenu", event => openKeyMenu(event, bindingId));
        } else {
          const hand = text("span", "pockit-equipment-hand-mark", "✋︎");
          hand.setAttribute("aria-hidden", "true");
          card.append(hand);
        }
      }
      const caption = text("div", "inventory-slot-label-box", "");
      caption.append(text("div", "inventory-slot-label-text", item?.label ?? label));
      card.append(caption);

      (row ? ammoCards : handCards).push(card);
    }
    handSlots.replaceChildren(...handCards);
    akimboControl.replaceChildren(...(akimbo ? [akimbo.button] : []));
    document.body.classList.toggle("pockit-equipment-akimbo-bound", Boolean(akimbo?.key));
    ammoRows.replaceChildren(...ammoCards, ...(akimbo ? [akimboControl] : []));
    quickBindings = nextQuickBindings;
    slotTargets = [...handCards, ...ammoCards];
    window.dispatchEvent(new Event("pockitEquipment:targets"));
  }

  window.pokitEquipment = {
    targets: () => slotTargets,
    quickInventory: () => ({ target: quickKeys, bindings: quickBindings }),
    openQuickKeyMenu(id, coords) {
      if (quickBindings.some(binding => binding.id === id)) {
        openKeyMenu({ currentTarget: quickKeys, clientX: coords?.x, clientY: coords?.y, preventDefault() {} }, id);
      }
    },
    visible: () => inventoryOpen && !updatingSlot && equipment.isConnected &&
      !equipment.classList.contains("pokit-window-inactive"),
    canDrop: (target, kind) => window.pokitEquipment.visible() && target.isConnected && target.dataset.equipmentKind === kind,
    item: target => equippedItems.get(target),
    hasAssignment: (id, slot) => slotTargets.some(target =>
      target.dataset.equipmentSlot === id && equippedItems.get(target)?.slot === slot),
    assign(target, item, fromId) {
      const previous = equippedItems.get(target);
      return changeSlot("pockitEquipmentSet", {
        id: target.dataset.equipmentSlot, slot: item.slot, name: item.name,
        move: fromId ? { fromId, targetSlot: previous?.slot ?? false, targetName: previous?.name } : undefined,
      });
    },
    remove: (id, item, toSlot) => changeSlot("pockitEquipmentSet", {
      id, slot: item.slot, name: item.name, toSlot, remove: true,
    }),
  };

  function mountEquipment() {
    const wrapper = inventoryOpen && root.querySelector(".inventory-wrapper");
    if (!wrapper || !figureReady) {
      equipment.remove();
    } else if (equipment.parentNode !== wrapper) {
      wrapper.append(equipment);
    }
  }

  function renderWheel() {
    if (!wheelState?.slots.length) return;
    const { slots: cells, selected, label } = wheelState;
    const center = document.createElement("div");
    center.className = "pockit-wheel-center";
    center.append(text("strong", "pockit-wheel-title", label));
    center.append(text("span", "pockit-wheel-item", cells[selected - 1]?.label || "空きスロット"));
    center.append(text("span", "pockit-wheel-hint", `${selected} / ${cells.length} · ホイール選択`));

    const parts = [center];
    const visible = Math.min(8, cells.length);
    const first = visible < cells.length ? selected - Math.floor(visible / 2) - 1 : 0;
    for (let index = 0; index < visible; index += 1) {
      const slot = ((first + index) % cells.length + cells.length) % cells.length + 1;
      const item = cells[slot - 1];
      const card = document.createElement("div");
      card.className = "pockit-wheel-slot";
      if (slot === selected) card.classList.add("pockit-wheel-selected");
      const angle = (index * Math.PI * 2) / visible;
      card.style.setProperty("--wheel-x", Math.sin(angle));
      card.style.setProperty("--wheel-y", -Math.cos(angle));
      card.append(text("span", "pockit-wheel-index", slot));
      if (item.label) {
        card.append(icon(item), text("span", "pockit-wheel-count", item.count));
        card.title = item.label;
      }
      parts.push(card);
    }
    wheel.replaceChildren(...parts);
    wheel.hidden = false;
  }

  window.addEventListener("message", ({ data: event }) => {
    switch (event?.action) {
      case "setupInventory":
      case "setInventoryVisible":
        inventoryOpen = event.action === "setupInventory" || event.data === true;
        if (inventoryOpen) {
          request("pockitEquipmentReady");
        } else {
          closeEquipment();
        }
        mountEquipment();
        break;
      case "closeInventory":
        inventoryOpen = false;
        closeEquipment();
        mountEquipment();
        break;
      case "pockitEquipment:figure":
        figure.dataset.body = event.data === "female" ? "female" : "male";
        figureReady = true;
        document.body.classList.add("pockit-equipment-enabled");
        mountEquipment();
        break;
      case "pockitEquipment:slots":
        renderSlots(Array.isArray(event.data) ? event.data : []);
        break;
      case "pockitEquipment:wheel":
        wheelState = event.data;
        renderWheel();
        break;
      case "pockitEquipment:select":
        if (!wheelState) break;
        wheelState.selected = event.data;
        renderWheel();
        break;
      case "pockitEquipment:closeWheel":
        wheelState = undefined;
        wheel.hidden = true;
        break;
    }
  });

  new MutationObserver(mountEquipment).observe(root, { childList: true, subtree: true });
  request("pockitEquipmentReady");
})();
