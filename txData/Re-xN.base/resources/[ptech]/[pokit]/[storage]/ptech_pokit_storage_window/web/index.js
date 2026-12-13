(() => {
  const root = document.getElementById("root");
  const send = window.pokitInventoryFetch;
  const resource = window.GetParentResourceName?.();
  if (!root || !send || !resource) return;

  const buttons = new Map();
  const bar = document.createElement("nav");
  bar.className = "pokit-window-tabs";
  bar.setAttribute("aria-label", "右側のインベントリを切り替え");
  const status = document.createElement("span");
  status.className = "pokit-window-status";
  status.setAttribute("role", "status");
  status.hidden = true;

  let state = false;
  let inventoryOpen = Boolean(root.querySelector(".inventory-wrapper"));
  let rightLabel = "収納";
  let showingEquipment = false;
  let lastTab = 0;
  let reopeningInventory = false;
  let restoreKey;
  let revision = 0;
  let pending = false;
  let scheduled = false;

  function request(action, data = {}) {
    return send("https://" + resource + "/" + action, {
      method: "POST",
      headers: { "Content-Type": "application/json; charset=UTF-8" },
      body: JSON.stringify(data),
    }).then((response) => response.json());
  }

  async function select(key, restoring = false) {
    if (!inventoryOpen || pending || document.body.classList.contains("inv-dragging")) return;
    if (key === "equipment" || key === "inventory" || key === state?.active) {
      showingEquipment = key === "equipment";
      lastTab = key === "inventory" ? 0 : key;
      status.hidden = true;
      update();
      return;
    }
    if (!state) return;

    pending = true;
    status.hidden = true;
    const before = revision;
    update();
    try {
      if (await request("pockitStorageWindowSelect", { key }) === true) return;
    } catch {
      // The current tab stays selected until Core publishes the new inventory.
    } finally {
      pending = false;
      scheduleUpdate();
    }
    if (inventoryOpen && before === revision) {
      if (restoring) {
        lastTab = state.active;
      } else {
        status.textContent = "この収納は現在開けません";
        status.hidden = false;
      }
    }
  }

  function renderTabs(wrapper, equipment) {
    if (!inventoryOpen) {
      bar.remove();
      status.remove();
      bar.replaceChildren();
      buttons.clear();
      return;
    }

    const tabs = state ? [{ key: 0, label: "地面" }] : [{ key: "inventory", label: rightLabel }];
    if (equipment) tabs.push({ key: "equipment", label: "装備" });
    if (Array.isArray(state?.tabs)) tabs.push(...state.tabs);
    const activeKey = equipment && showingEquipment ? "equipment" : state ? state.active : "inventory";
    const keys = new Set(tabs.map(({ key }) => key));
    for (const [key, button] of buttons) {
      if (keys.has(key)) continue;
      button.remove();
      buttons.delete(key);
    }

    for (const [index, { key, label }] of tabs.entries()) {
      let button = buttons.get(key);
      if (!button) {
        button = document.createElement("button");
        button.type = "button";
        button.addEventListener("click", () => select(key));
        buttons.set(key, button);
      }
      const following = bar.children[index];
      if (following !== button) bar.insertBefore(button, following || null);
      const name = label || "収納";
      if (button.textContent !== name) button.textContent = name;
      button.title = name;
      button.setAttribute("aria-pressed", String(key === activeKey));
      button.setAttribute("aria-disabled", String(pending));
    }

    if (bar.parentNode !== wrapper) wrapper.append(bar);
    if (status.parentNode !== wrapper) wrapper.append(status);
  }

  function update() {
    const wrapper = root.querySelector(".inventory-wrapper");
    if (!wrapper) return;
    wrapper.classList.toggle("pokit-window-switching", pending);
    const [, right] = wrapper.querySelectorAll(":scope > .inventory-grid-wrapper");
    const equipment = wrapper.querySelector(":scope > .pockit-equipment");
    right?.classList.toggle("pokit-window-inactive", Boolean(equipment && showingEquipment));
    equipment?.classList.toggle("pokit-window-inactive", !showingEquipment);
    renderTabs(wrapper, equipment);
  }

  function scheduleUpdate() {
    if (scheduled) return;
    scheduled = true;
    requestAnimationFrame(() => {
      scheduled = false;
      update();
      if (restoreKey !== undefined && !pending) {
        const key = restoreKey;
        restoreKey = undefined;
        void select(key, true);
      }
    });
  }

  function applyState(data) {
    revision++;
    const canRestore = reopeningInventory && data?.active === 0;
    reopeningInventory = false;
    restoreKey = undefined;
    if (data) inventoryOpen = true;
    if (!data || data.active !== state?.active) showingEquipment = false;
    state = data;
    if (canRestore && lastTab === "equipment") {
      showingEquipment = true;
    } else if (canRestore && Array.isArray(data.tabs) && data.tabs.some(({ key }) => key === lastTab)) {
      restoreKey = lastTab;
    } else if (data && !showingEquipment) {
      lastTab = data.active;
    }
    status.hidden = true;
    scheduleUpdate();
  }

  window.addEventListener("message", ({ data }) => {
    if (data?.action === "setupInventory") {
      const right = data.data?.rightInventory;
      if (right) rightLabel = right.label || (right.type === "newdrop" ? "地面" : "収納");
      if (data.data?.leftInventory) {
        reopeningInventory = !inventoryOpen && right?.type === "newdrop";
        restoreKey = undefined;
        revision++;
        showingEquipment = false;
      }
      inventoryOpen = true;
      scheduleUpdate();
    }
    if (data?.action === "pockitStorageWindow:tabs") applyState(data.data);
    if (data?.action === "closeInventory" || (data?.action === "setInventoryVisible" && data.data === false)) {
      inventoryOpen = false;
      rightLabel = "収納";
      applyState(false);
    }
  });
  new MutationObserver(scheduleUpdate).observe(root, { childList: true, subtree: true });

  const initialRevision = revision;
  request("pockitStorageWindowReady").then((data) => {
    if (initialRevision === revision) applyState(data);
  }).catch(() => {});

  update();
})();
