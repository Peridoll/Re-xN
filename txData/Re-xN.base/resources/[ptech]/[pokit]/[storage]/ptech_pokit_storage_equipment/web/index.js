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
  figure.src = new URL("silhouettes.png", document.currentScript.src).href;
  const hands = document.createElement("div");
  hands.className = "pockit-equipment-hands";
  const handSlots = document.createElement("div");
  handSlots.className = "pockit-hand-slots";
  const waist = document.createElement("div");
  waist.className = "pockit-equipment-waist";
  const status = document.createElement("p");
  status.className = "pockit-equipment-status";
  status.setAttribute("role", "status");
  hands.append(handSlots, status);
  equipment.append(figure, hands, waist);

  const wheel = document.createElement("section");
  wheel.className = "pockit-pouch-wheel";
  wheel.setAttribute("aria-label", "ポーチのクイック選択");
  wheel.hidden = true;
  document.body.append(wheel);

  let wheelState;
  let figureReady = false;
  let inventoryOpen = Boolean(root.querySelector(".inventory-wrapper"));
  let dragSlot;
  let updatingSlot = false;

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

  function clearEquipmentDrag() {
    dragSlot = undefined;
    equipment.querySelector(".pockit-equipment-drop")?.classList.remove("pockit-equipment-drop");
  }

  async function setSlot(data) {
    if (updatingSlot || !inventoryOpen) return;
    status.textContent = "";
    updatingSlot = true;
    const changed = await request("pockitEquipmentSet", data);
    updatingSlot = false;
    if (!changed && inventoryOpen) status.textContent = "装備を変更できませんでした";
  }

  function renderSlots(slots) {
    const handCards = [];
    const waistCards = [];
    for (const { id, label, kind, key, item } of slots) {
      const card = document.createElement("div");
      card.className = "pockit-equipment-slot";
      card.dataset.equipmentSlot = id;

      const heading = text("div", "pockit-equipment-heading", label);
      if (key) heading.append(text("kbd", "pockit-equipment-key", key));
      card.append(heading);

      if (item) {
        card.title = item.label;
        card.append(icon(item), text("span", "pockit-equipment-item", item.label));
        const remove = text("button", "pockit-equipment-remove", "×");
        remove.type = "button";
        remove.setAttribute("aria-label", `${label}から${item.label}を外す`);
        remove.title = "外す";
        remove.addEventListener("click", () => setSlot({ id, slot: item.slot, remove: true }));
        card.append(remove);
      } else {
        const hint = kind === "magazine" ? "ここにドロップ" : "武器をドロップ";
        card.append(text("span", "pockit-equipment-empty", hint));
      }

      (kind === "magazine" ? waistCards : handCards).push(card);
    }
    handSlots.replaceChildren(...handCards);
    waist.replaceChildren(...waistCards);
  }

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

  document.addEventListener("dragstart", (event) => {
    clearEquipmentDrag();
    const slot = Number(event.target.closest?.("[data-pockit-player-slot]")?.dataset.pockitPlayerSlot);
    if (Number.isInteger(slot) && slot > 0) dragSlot = slot;
  }, true);
  document.addEventListener("dragend", clearEquipmentDrag, true);
  document.addEventListener("drop", clearEquipmentDrag);

  equipment.addEventListener("dragover", (event) => {
    const target = event.target.closest("[data-equipment-slot]");
    if (!target || !dragSlot || updatingSlot) return;
    event.preventDefault();
    event.dataTransfer.dropEffect = "move";
    const highlighted = equipment.querySelector(".pockit-equipment-drop");
    if (highlighted !== target) highlighted?.classList.remove("pockit-equipment-drop");
    target.classList.add("pockit-equipment-drop");
  });

  equipment.addEventListener("dragleave", (event) => {
    const target = event.target.closest(".pockit-equipment-drop");
    if (target && !target.contains(event.relatedTarget)) target.classList.remove("pockit-equipment-drop");
  });

  equipment.addEventListener("drop", (event) => {
    const target = event.target.closest("[data-equipment-slot]");
    if (!target || !dragSlot || updatingSlot) return;
    event.preventDefault();
    event.stopPropagation();
    const slot = dragSlot;
    clearEquipmentDrag();
    setSlot({ id: target.dataset.equipmentSlot, slot });
  });

  window.addEventListener("message", ({ data: event }) => {
    switch (event?.action) {
      case "setupInventory":
      case "setInventoryVisible":
        inventoryOpen = event.action === "setupInventory" || event.data === true;
        if (inventoryOpen) {
          request("pockitEquipmentReady");
        } else {
          clearEquipmentDrag();
          status.textContent = "";
        }
        mountEquipment();
        break;
      case "closeInventory":
        inventoryOpen = false;
        clearEquipmentDrag();
        status.textContent = "";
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
