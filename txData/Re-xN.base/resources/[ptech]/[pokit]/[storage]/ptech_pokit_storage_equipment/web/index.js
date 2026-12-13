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
  const list = document.createElement("div");
  list.className = "pockit-equipment-slots";
  const figure = document.createElement("div");
  figure.className = "pockit-equipment-figure";
  figure.setAttribute("aria-hidden", "true");
  const status = document.createElement("p");
  status.className = "pockit-equipment-status";
  status.setAttribute("role", "status");
  status.hidden = true;
  equipment.append(list, status);

  const wheel = document.createElement("section");
  wheel.className = "pockit-pouch-wheel";
  wheel.setAttribute("aria-label", "ポーチのクイック選択");
  wheel.hidden = true;
  document.body.append(wheel);

  let slots = [];
  let wheelState;
  let dragSlot;
  let inventoryOpen = Boolean(root.querySelector(".inventory-wrapper"));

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

  function renderEquipment() {
    const cells = [figure];

    for (const slot of slots) {
      const target = document.createElement("div");
      target.className = "pockit-equipment-slot";
      target.dataset.slot = slot.id;
      const label = text("div", "pockit-slot-label", slot.label);
      if (slot.key) label.append(text("kbd", "pockit-slot-key", slot.key));
      target.append(label);

      if (slot.item) {
        const isPouch = slot.kind === "pouch";
        const content = text(isPouch ? "button" : "span", "pockit-equipped-item", slot.item.label);
        content.title = slot.item.label;
        content.prepend(icon(slot.item));
        if (isPouch) {
          content.type = "button";
          content.setAttribute("aria-label", `${slot.item.label}を開く`);
          content.addEventListener("click", async () => {
            status.hidden = true;
            if (await request("pockitEquipmentOpenPouch", { id: slot.id }) || !inventoryOpen) return;
            status.textContent = "ポーチを開けませんでした";
            status.hidden = false;
          });
        }

        const remove = text("button", "pockit-equipment-remove", "外す");
        remove.type = "button";
        remove.setAttribute("aria-label", `${slot.label}の装備を外す`);
        remove.addEventListener("click", () => request("pockitEquipmentSet", { id: slot.id, remove: true }));
        target.append(content, remove);
      } else {
        target.append(text("span", "pockit-empty-slot", "ここにドロップ"));
      }

      target.addEventListener("dragover", (event) => {
        if (!dragSlot) return;
        event.preventDefault();
        event.dataTransfer.dropEffect = "move";
        target.classList.add("pockit-drop-target");
      });
      target.addEventListener("dragleave", () => target.classList.remove("pockit-drop-target"));
      target.addEventListener("drop", (event) => {
        if (!dragSlot) return;
        event.preventDefault();
        event.stopPropagation();
        request("pockitEquipmentSet", { id: slot.id, slot: dragSlot });
        clearDrag();
      });
      cells.push(target);
    }
    list.replaceChildren(...cells);
  }

  function mountEquipment() {
    const wrapper = inventoryOpen && root.querySelector(".inventory-wrapper");
    if (!wrapper || !slots.length) {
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

  function clearDrag() {
    dragSlot = undefined;
    for (const target of equipment.querySelectorAll(".pockit-drop-target")) {
      target.classList.remove("pockit-drop-target");
    }
  }

  document.addEventListener("dragstart", (event) => {
    const slot = event.target.closest?.("[data-pockit-player-slot]");
    dragSlot = slot ? Number(slot.dataset.pockitPlayerSlot) : undefined;
  }, true);
  document.addEventListener("dragend", clearDrag, true);

  window.addEventListener("message", ({ data: event }) => {
    switch (event?.action) {
      case "setupInventory":
      case "setInventoryVisible":
        inventoryOpen = event.action === "setupInventory" || event.data === true;
        if (inventoryOpen) request("pockitEquipmentReady");
        if (!inventoryOpen) clearDrag();
        mountEquipment();
        break;
      case "closeInventory":
        inventoryOpen = false;
        status.hidden = true;
        clearDrag();
        mountEquipment();
        break;
      case "pockitEquipment:update":
        slots = event.data;
        document.body.classList.add("pockit-equipment-enabled");
        renderEquipment();
        mountEquipment();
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
