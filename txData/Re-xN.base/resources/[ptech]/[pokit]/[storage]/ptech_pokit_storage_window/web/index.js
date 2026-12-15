(() => {
  const scriptUrl = document.currentScript?.src;
  const root = document.getElementById("root");
  const send = window.pokitInventoryFetch;
  const resource = window.GetParentResourceName?.();
  if (!root || !send || !resource) return;

  const buttons = new Map();
  let activeTabButton;
  const bar = document.createElement("nav");
  bar.className = "pokit-window-tabs";
  bar.setAttribute("aria-label", "右側のインベントリを切り替え");
  const status = document.createElement("span");
  status.className = "pokit-window-status";
  status.setAttribute("role", "status");
  status.hidden = true;

  const findBar = document.createElement("div");
  findBar.className = "pokit-window-find";
  const footer = document.createElement("div");
  footer.className = "pokit-window-footer";
  const search = document.createElement("input");
  search.type = "search";
  search.placeholder = "アイテム名・IDで検索";
  search.setAttribute("aria-label", "アイテムを検索");
  const jump = document.createElement("button");
  jump.type = "button";
  jump.textContent = "対象へ移動";
  jump.hidden = true;
  findBar.append(search, jump);
  footer.append(findBar);

  const sortButton = document.createElement("button");
  sortButton.type = "button";
  sortButton.className = "pokit-window-sort";
  sortButton.textContent = "ソート";
  sortButton.title = "所持品を整理する";

  const moveAllFromRight = document.createElement("button");
  moveAllFromRight.type = "button";
  moveAllFromRight.className = "pokit-window-move-all";
  moveAllFromRight.textContent = "← 全移動";
  moveAllFromRight.title = "右のアイテムを所持品へ移動する";
  moveAllFromRight.setAttribute("aria-label", "右から左へ全移動");
  const moveAllFromLeft = document.createElement("button");
  moveAllFromLeft.type = "button";
  moveAllFromLeft.className = "pokit-window-move-all";
  moveAllFromLeft.textContent = "全移動 →";
  moveAllFromLeft.title = "所持品を右の収納先へ移動する";
  moveAllFromLeft.setAttribute("aria-label", "左から右へ全移動");

  const adminControl = document.createElement("label");
  adminControl.className = "pokit-window-admin-control";
  const admin = document.createElement("input");
  admin.type = "checkbox";
  adminControl.append(admin, "Admin モード");

  const library = document.createElement("section");
  library.className = "pokit-window-library";
  library.setAttribute("aria-label", "アイテム Library");
  const filters = document.createElement("nav");
  filters.className = "pokit-library-filters";
  filters.setAttribute("aria-label", "リソースとカテゴリ");
  const browser = document.createElement("div");
  browser.className = "pokit-library-browser";
  const toolbar = document.createElement("div");
  toolbar.className = "pokit-library-toolbar";
  const quickRemoveHint = document.createElement("span");
  quickRemoveHint.textContent = "所持品を Ctrl＋クリックで削除";
  const reload = document.createElement("button");
  reload.type = "button";
  reload.textContent = "再読み込み";
  const cards = document.createElement("div");
  cards.className = "pokit-library-cards";
  toolbar.append(quickRemoveHint, reload);
  browser.append(toolbar, cards);
  library.append(filters, browser);

  const renameDialog = document.createElement("dialog");
  renameDialog.className = "pokit-library-rename";
  const renameForm = document.createElement("form");
  const renameLabel = document.createElement("label");
  renameLabel.textContent = "表示名";
  const renameInput = document.createElement("input");
  renameInput.type = "text";
  renameInput.maxLength = 40;
  renameLabel.append(renameInput);
  const renameSave = document.createElement("button");
  renameSave.type = "submit";
  renameSave.textContent = "保存";
  const renameCancel = document.createElement("button");
  renameCancel.type = "button";
  renameCancel.textContent = "キャンセル";
  const renameReset = document.createElement("button");
  renameReset.type = "button";
  renameReset.textContent = "既定名に戻す";
  renameForm.append(renameLabel, renameReset, renameCancel, renameSave);
  renameDialog.append(renameForm);

  const dragPreview = document.createElement("div");
  dragPreview.className = "pokit-library-drag";
  dragPreview.hidden = true;
  const dragIcon = document.createElement("img");
  dragIcon.alt = "";
  const dragLabel = document.createElement("span");
  dragPreview.append(dragIcon, dragLabel);
  document.body.append(renameDialog, dragPreview);

  let catalog = null;
  let catalogLoading = false;
  let showingLibrary = false;
  let libraryDirty = true;
  let selectedResource = "ox_inventory";
  let selectedCategory = "";
  let libraryDrag;
  let dropMark;
  let renameTarget;
  let textFocusUpdate = Promise.resolve();
  let libraryMutationPending = false;
  let terms = [];
  let matches = [];
  let nextMatch = 0;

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
    if (key === "library") {
      if (admin.checked && catalog) {
        showingLibrary = true;
        showingEquipment = false;
        lastTab = key;
        status.hidden = true;
        update();
      }
      return;
    }
    showingLibrary = false;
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

  function clean(text) {
    return String(text ?? "").normalize("NFKC").toLocaleLowerCase();
  }

  function matchesSearch(name, label) {
    const haystack = clean(name) + " " + clean(label);
    return terms.every(term => haystack.includes(term));
  }

  function updateSearch(wrapper) {
    const found = [];
    for (const slot of wrapper.querySelectorAll(".inventory-grid-container [data-pokit-name]")) {
      const visible = !slot.closest(".pokit-window-inactive");
      const matching = visible && terms.length > 0 && matchesSearch(slot.dataset.pokitName, slot.dataset.pokitLabel);
      slot.classList.toggle("pokit-search-match", matching);
      slot.classList.toggle("pokit-search-muted", visible && terms.length > 0 && !matching);
      if (matching) found.push(slot);
    }
    matches = found;
    jump.hidden = matches.length === 0;
  }

  function jumpToMatch() {
    if (!matches.length) return;
    matches[nextMatch++ % matches.length].scrollIntoView({ block: "nearest", inline: "nearest" });
  }

  function showMessage(message) {
    status.textContent = message;
    status.hidden = false;
  }

  function reportTextFocus(focused) {
    textFocusUpdate = textFocusUpdate.then(() => request("pockitStorageWindowTextFocus", { focused })).catch(() => {});
  }

  async function renameCategory(name) {
    if (!renameTarget || renameSave.disabled) return;
    const { group, category } = renameTarget;
    renameSave.disabled = true;
    try {
      const label = await request("pockitStorageWindowRenameCatalog", { group, category, name });
      if (typeof label !== "string") {
        showMessage("表示名を保存できませんでした");
        renameDialog.close();
        return;
      }
      for (const item of catalog || []) {
        if (item.group !== group) continue;
        if (!category) item.groupLabel = label;
        else if (item.category === category) item.categoryLabel = label;
      }
      renameDialog.close();
      libraryDirty = true;
      renderLibrary();
    } catch {
      showMessage("表示名を保存できませんでした");
      renameDialog.close();
    } finally {
      renameSave.disabled = false;
    }
  }

  renameForm.addEventListener("submit", event => {
    event.preventDefault();
    void renameCategory(renameInput.value);
  });
  renameReset.addEventListener("click", () => renameCategory(""));
  renameCancel.addEventListener("click", () => renameDialog.close());
  renameDialog.addEventListener("close", () => { renameTarget = undefined; });
  for (const input of [search, renameInput]) {
    input.addEventListener("focus", () => reportTextFocus(true));
    input.addEventListener("blur", () => reportTextFocus(false));
  }

  async function loadCatalog() {
    if (catalogLoading) return;
    catalogLoading = true;
    reload.disabled = true;
    try {
      const result = await request("pockitStorageWindowCatalog");
      catalog = Array.isArray(result) ? result : null;
      if (!catalog) {
        admin.checked = false;
        showingLibrary = false;
      }
      libraryDirty = true;
      scheduleUpdate();
    } catch {
      if (catalog) showMessage("アイテム一覧を再読み込みできませんでした");
    } finally {
      catalogLoading = false;
      reload.disabled = false;
    }
  }

  function filterButton(label, resource, category = "", defaultLabel = label) {
    const button = document.createElement("button");
    button.type = "button";
    button.textContent = label;
    button.setAttribute("aria-pressed", String(selectedResource === resource && selectedCategory === category));
    button.addEventListener("click", () => {
      selectedResource = resource;
      selectedCategory = category;
      libraryDirty = true;
      renderLibrary();
    });
    if (resource) {
      button.title = "右クリックで表示名を変更";
      button.addEventListener("contextmenu", event => {
        if (!showingLibrary || !admin.checked || renameDialog.open) return;
        event.preventDefault();
        renameTarget = { group: resource, category };
        renameInput.placeholder = defaultLabel;
        renameInput.value = label;
        renameDialog.showModal();
        renameInput.focus();
        renameInput.select();
      });
    }
    return button;
  }

  function itemCard(item) {
    const card = document.createElement("div");
    card.className = "pokit-library-card";
    card.title = item.label + " · " + item.name;
    const icon = document.createElement("img");
    icon.src = item.image;
    icon.alt = "";
    icon.loading = "lazy";
    icon.draggable = false;
    icon.addEventListener("error", () => { icon.hidden = true; });
    const label = document.createElement("span");
    label.textContent = item.label;
    card.append(icon, label);
    card.addEventListener("pointerdown", event => {
      if (event.button !== 0 || !showingLibrary || !admin.checked || libraryMutationPending || libraryDrag) return;
      event.preventDefault();
      search.blur();
      libraryDrag = { item, pointer: event.pointerId, x: event.clientX, y: event.clientY, active: false };
    });
    card.addEventListener("contextmenu", event => {
      if (!showingLibrary || !admin.checked || !window.pokitGrid || !window.pokitOpenGridItemSettings) return;
      event.preventDefault();
      window.pokitOpenGridItemSettings(item).catch(() => showMessage("アイテム設定を読み込めませんでした"));
    });
    return card;
  }

  function renderLibrary() {
    if (!showingLibrary || !catalog || !libraryDirty) return;
    libraryDirty = false;
    const groups = new Map();
    const results = catalog.filter(item => matchesSearch(item.name, item.label));
    for (const item of results) {
      if (!groups.has(item.group)) groups.set(item.group, {
        label: item.groupLabel, defaultLabel: item.groupDefaultLabel, categories: new Map(),
      });
      groups.get(item.group).categories.set(item.category, {
        label: item.categoryLabel, defaultLabel: item.categoryDefaultLabel,
      });
    }
    const resources = [...groups.keys()].sort((left, right) =>
      left === "ox_inventory" ? -1 : right === "ox_inventory" ? 1 :
        groups.get(left).label.localeCompare(groups.get(right).label, "ja"));
    if (selectedResource && !groups.has(selectedResource)) {
      selectedResource = terms.length ? "" : resources[0] || "";
      selectedCategory = "";
    }
    if (selectedCategory && !groups.get(selectedResource)?.categories.has(selectedCategory)) selectedCategory = "";
    const links = terms.length ? [filterButton("すべてのリソース", "")] : [];
    for (const resource of resources) {
      const group = groups.get(resource);
      links.push(filterButton(group.label, resource, "", group.defaultLabel));
      if (resource !== selectedResource) continue;
      const categories = document.createElement("div");
      categories.className = "pokit-library-categories";
      const categoriesByLabel = [...group.categories].sort(([, left], [, right]) => left.label.localeCompare(right.label, "ja"));
      for (const [category, names] of categoriesByLabel) {
        categories.append(filterButton(names.label, resource, category, names.defaultLabel));
      }
      links.push(categories);
    }
    filters.replaceChildren(...links);
    const displayed = results.filter(item => (!selectedResource || item.group === selectedResource) &&
      (!selectedCategory || item.category === selectedCategory));
    displayed.sort((left, right) => left.label.localeCompare(right.label, "ja") || left.name.localeCompare(right.name));
    cards.replaceChildren(...displayed.map(itemCard));
    if (!displayed.length) cards.textContent = "該当するアイテムがありません";
    cards.scrollTop = 0;
  }

  function grantTarget(x, y, item) {
    if (!inventoryOpen || !showingLibrary || !admin.checked || libraryMutationPending) return;
    const slot = document.elementFromPoint(x, y)?.closest("[data-pokit-slot]");
    if (!slot?.closest(".inventory-wrapper > .inventory-grid-wrapper:first-child")) return;
    if (slot.dataset.pokitName && (slot.dataset.pokitName !== item.name || slot.dataset.pokitStack === "false")) return;
    return slot;
  }

  function stopLibraryDrag() {
    libraryDrag = undefined;
    dragPreview.hidden = true;
    dropMark?.classList.remove("pokit-library-drop");
    dropMark = undefined;
  }

  async function grantItem(item, target) {
    const slot = Number(target.dataset.pokitSlot);
    const quantity = root.querySelector(".inventory-control-input")?.value;
    const amount = Number(quantity?.replace(/\D/g, "")) || 0;
    const count = amount === 0 ? 1 : amount;
    if (!target.dataset.pokitName && target.dataset.pokitBoard) {
      window.pokitGrid?.rememberDrop?.({
        empty: true, board: target.dataset.pokitBoard, slot,
        x: Number(target.dataset.pokitX), y: Number(target.dataset.pokitY),
      }, item.name);
    }
    await mutateLibrary("pockitStorageWindowGrant", { name: item.name, slot, count }, "アイテムを追加できませんでした");
  }

  async function mutateLibrary(action, data, failureMessage) {
    libraryMutationPending = true;
    status.hidden = true;
    try {
      const result = await request(action, data);
      if (result?.denied) {
        catalog = null;
        admin.checked = false;
        showingLibrary = false;
        lastTab = state?.active ?? 0;
        scheduleUpdate();
      }
      if (!result?.ok && inventoryOpen) {
        if (result?.full) showMessage("所持品に空きがありません");
        else if (result?.inUse) showMessage("装備中・使用中のアイテムは削除できません");
        else showMessage(failureMessage);
      }
    } catch {
      if (inventoryOpen) showMessage(failureMessage);
    } finally {
      libraryMutationPending = false;
    }
  }

  window.pokitLibraryQuickRemove = (item, count) => {
    if (!inventoryOpen || !showingLibrary || !admin.checked || !catalog) return false;
    if (!pending && !libraryMutationPending && !libraryDrag) {
      void mutateLibrary("pockitStorageWindowRemove", {
        slot: item.slot, name: item.name, stackCount: item.count, count, metadata: item.metadata ?? {},
      }, "アイテムを削除できませんでした");
    }
    return true;
  };

  window.addEventListener("pointermove", event => {
    if (!libraryDrag || event.pointerId !== libraryDrag.pointer) return;
    if (!(event.buttons & 1) || !showingLibrary) return stopLibraryDrag();
    const item = libraryDrag.item;
    if (!libraryDrag.active) {
      if (Math.hypot(event.clientX - libraryDrag.x, event.clientY - libraryDrag.y) < 5) return;
      libraryDrag.active = true;
      dragIcon.src = item.image;
      dragLabel.textContent = item.label;
      dragPreview.hidden = false;
    }
    dragPreview.style.left = event.clientX + 10 + "px";
    dragPreview.style.top = event.clientY + 10 + "px";
    const target = grantTarget(event.clientX, event.clientY, item);
    if (target !== dropMark) {
      dropMark?.classList.remove("pokit-library-drop");
      target?.classList.add("pokit-library-drop");
      dropMark = target;
    }
  }, true);

  window.addEventListener("pointerup", event => {
    if (!libraryDrag || event.pointerId !== libraryDrag.pointer || event.button !== 0) return;
    const { item, active } = libraryDrag;
    const target = active && grantTarget(event.clientX, event.clientY, item);
    stopLibraryDrag();
    if (!target) return;
    event.preventDefault();
    event.stopPropagation();
    void grantItem(item, target);
  }, true);
  window.addEventListener("pointercancel", stopLibraryDrag);
  window.addEventListener("blur", stopLibraryDrag);

  search.addEventListener("input", () => {
    const wasSearching = terms.length > 0;
    terms = clean(search.value).trim().split(/\s+/).filter(Boolean);
    if (wasSearching !== (terms.length > 0)) {
      window.pokitInventorySearchActive = terms.length > 0;
      window.dispatchEvent(new MessageEvent("message", {
        data: { action: "pockitStorageWindow:search", data: window.pokitInventorySearchActive },
      }));
    }
    if (!wasSearching || !terms.length) {
      selectedResource = terms.length ? "" : "ox_inventory";
      selectedCategory = "";
    }
    nextMatch = 0;
    libraryDirty = true;
    scheduleUpdate();
  });
  search.addEventListener("keydown", event => {
    if (event.key === "Enter") {
      event.preventDefault();
      jumpToMatch();
    }
  });
  jump.addEventListener("click", jumpToMatch);
  sortButton.addEventListener("click", () => {
    if (pending || !inventoryOpen || document.body.classList.contains("inv-dragging")) return;
    const panel = sortButton.closest(".inventory-grid-wrapper");
    const id = panel?.querySelector(".pokit-grid-container [data-pokit-board]")?.dataset.pokitBoard;
    if (!id || !window.pokitGrid?.sortPlayer(id)) return;
    status.hidden = true;
  });
  async function moveAll(direction) {
    if (pending || !inventoryOpen || !state || showingEquipment || showingLibrary ||
        document.body.classList.contains("inv-dragging")) return;
    if (direction === "toLeft" && !state.canTakeAll) return;
    const windowId = state.destination;
    pending = true;
    status.hidden = true;
    update();
    try {
      const result = await request("pockitStorageWindowMoveAll", { windowId, direction });
      if (!inventoryOpen) return;
      if (!result) showMessage("移動先を利用できません");
      else if (!result.moved && !result.remaining) showMessage("移動するアイテムがありません");
      else if (!result.moved) showMessage("移動できるアイテムがありません");
      else if (result.remaining) {
        const source = direction === "toLeft" ? "右側" : "所持品";
        showMessage(`一部を移動しました（${source}に ${result.remaining} スタック残っています）`);
      }
    } catch {
      if (inventoryOpen) showMessage("全移動の結果を確認できませんでした");
    } finally {
      pending = false;
      scheduleUpdate();
    }
  }
  moveAllFromRight.addEventListener("click", () => moveAll("toLeft"));
  moveAllFromLeft.addEventListener("click", () => moveAll("toRight"));
  reload.addEventListener("click", loadCatalog);
  admin.addEventListener("keydown", event => {
    if (event.key !== "Enter") return;
    event.preventDefault();
    if (!event.repeat) admin.click();
  });
  admin.addEventListener("change", () => {
    if (!admin.checked && showingLibrary) {
      showingLibrary = false;
      lastTab = state?.active ?? 0;
    }
    update();
  });

  function reserveJumpKey(event) {
    if (event.code !== "Space" || event.ctrlKey || !inventoryOpen || !state || renameDialog.open) return;
    // Space also reaches the game while NUI keeps input. Avoid activating a focused control at the same time.
    if (event.target?.closest?.(".inventory-wrapper :is(button, input[type=checkbox])")) event.preventDefault();
  }

  window.addEventListener("keydown", reserveJumpKey, true);
  window.addEventListener("keyup", reserveJumpKey, true);

  function renderTabs(wrapper, equipment) {
    if (!inventoryOpen) {
      bar.remove();
      status.remove();
      bar.replaceChildren();
      buttons.clear();
      activeTabButton = undefined;
      return;
    }

    const tabs = state ? [{ key: 0, label: "地面" }] : [{ key: "inventory", label: rightLabel }];
    if (equipment) tabs.push({ key: "equipment", label: "装備" });
    if (Array.isArray(state?.tabs)) tabs.push(...state.tabs);
    if (catalog && admin.checked) tabs.push({ key: "library", label: "Library" });
    const activeKey = showingLibrary ? "library" : equipment && showingEquipment ? "equipment" : state ? state.active : "inventory";
    const keys = new Set(tabs.map(({ key }) => key));
    let tabsChanged = bar.parentNode !== wrapper;
    for (const [key, button] of buttons) {
      if (keys.has(key)) continue;
      button.remove();
      buttons.delete(key);
      tabsChanged = true;
    }

    for (const [index, { key, label }] of tabs.entries()) {
      let button = buttons.get(key);
      if (!button) {
        button = document.createElement("button");
        button.type = "button";
        if (key === "library") button.className = "pokit-window-library-tab";
        button.addEventListener("click", () => select(key));
        buttons.set(key, button);
      }
      const following = bar.children[index];
      if (following !== button) {
        bar.insertBefore(button, following || null);
        tabsChanged = true;
      }
      const name = label || "収納";
      if (button.textContent !== name) {
        button.textContent = name;
        tabsChanged = true;
      }
      button.title = name;
      button.setAttribute("aria-pressed", String(key === activeKey));
      button.setAttribute("aria-disabled", String(pending));
    }

    if (bar.parentNode !== wrapper) wrapper.append(bar);
    if (status.parentNode !== wrapper) wrapper.append(status);

    const selected = buttons.get(activeKey);
    if (selected && (tabsChanged || activeTabButton !== selected)) {
      const top = selected.offsetTop;
      const bottom = top + selected.offsetHeight;
      if (top < bar.scrollTop) bar.scrollTop = top;
      else if (bottom > bar.scrollTop + bar.clientHeight) bar.scrollTop = bottom - bar.clientHeight;
    }
    activeTabButton = selected;
  }

  function update() {
    const wrapper = root.querySelector(".inventory-wrapper");
    if (!wrapper) return;
    wrapper.classList.toggle("pokit-window-switching", pending);
    const [left, right] = wrapper.querySelectorAll(":scope > .inventory-grid-wrapper");
    const leftHeader = left?.querySelector(".inventory-grid-header-wrapper");
    const rightHeader = right?.querySelector(".inventory-grid-header-wrapper");
    const equipment = wrapper.querySelector(":scope > .pockit-equipment");
    right?.classList.toggle("pokit-window-inactive", showingLibrary || Boolean(equipment && showingEquipment));
    equipment?.classList.toggle("pokit-window-inactive", showingLibrary || !showingEquipment);
    if (inventoryOpen) {
      if (footer.parentNode !== wrapper) wrapper.append(footer);
      if (catalog && adminControl.parentNode !== footer) footer.append(adminControl);
      if (leftHeader && window.pokitGrid && sortButton.parentNode !== leftHeader) leftHeader.append(sortButton);
    } else {
      footer.remove();
      sortButton.remove();
    }
    const leftTop = leftHeader?.parentElement;
    const rightTop = rightHeader?.parentElement;
    if (leftTop && rightTop && inventoryOpen && state && !showingEquipment && !showingLibrary) {
      if (moveAllFromLeft.parentNode !== leftTop) leftTop.append(moveAllFromLeft);
      if (moveAllFromRight.parentNode !== rightTop) rightTop.append(moveAllFromRight);
      moveAllFromRight.disabled = pending || !state.canTakeAll;
      moveAllFromLeft.disabled = pending;
    } else {
      moveAllFromLeft.remove();
      moveAllFromRight.remove();
    }
    if (!inventoryOpen || !catalog) adminControl.remove();
    if (inventoryOpen && showingLibrary && catalog) {
      if (library.parentNode !== wrapper) wrapper.append(library);
      renderLibrary();
    } else {
      library.remove();
    }
    updateSearch(wrapper);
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
    const destinationChanged = data?.destination !== state?.destination;
    const activeChanged = data?.active !== state?.active;
    revision++;
    const canRestore = reopeningInventory && data?.active === 0;
    reopeningInventory = false;
    restoreKey = undefined;
    if (data) inventoryOpen = true;
    if (!data || activeChanged) showingEquipment = false;
    state = data;
    if (canRestore && lastTab === "library" && catalog && admin.checked) {
      showingLibrary = true;
    } else if (canRestore && lastTab === "equipment") {
      showingEquipment = true;
    } else if (canRestore && Array.isArray(data.tabs) && data.tabs.some(({ key }) => key === lastTab)) {
      restoreKey = lastTab;
    } else if (data && !showingEquipment && !showingLibrary) {
      lastTab = data.active;
    }
    if (!data || activeChanged || destinationChanged) status.hidden = true;
    scheduleUpdate();
  }

  window.addEventListener("message", ({ data }) => {
    if (data?.action === "pockitGrid:sortFailed" && inventoryOpen) {
      showMessage("すべてのアイテムを収められる並びにできませんでした");
    }
    if (data?.action === "pockitStorageWindow:groupRejected" && inventoryOpen) {
      showMessage("選択したアイテムをまとめて置けませんでした");
    }
    if (data?.action === "setupInventory") {
      const right = data.data?.rightInventory;
      if (right) rightLabel = right.label || (right.type === "newdrop" ? "地面" : "収納");
      if (data.data?.leftInventory && !data.data.pokitWindowSwitch) {
        reopeningInventory = !inventoryOpen && (right?.type === "newdrop" || right?.type === "drop");
        restoreKey = undefined;
        revision++;
        showingEquipment = false;
        showingLibrary = false;
      }
      inventoryOpen = true;
      scheduleUpdate();
    }
    if (data?.action === "pockitStorageWindow:tabs") applyState(data.data);
    if (data?.action === "closeInventory" || (data?.action === "setInventoryVisible" && data.data === false)) {
      inventoryOpen = false;
      showingLibrary = false;
      stopLibraryDrag();
      if (renameDialog.open) renameDialog.close();
      rightLabel = "収納";
      applyState(false);
    }
  });
  new MutationObserver(scheduleUpdate).observe(root, { childList: true, subtree: true });

  const initialRevision = revision;
  request("pockitStorageWindowReady").then((data) => {
    if (initialRevision === revision) applyState(data);
  }).catch(() => {});
  void loadCatalog();
  if (scriptUrl) {
    for (const file of ["group.js", "grid-settings.js"]) {
      const extension = document.createElement("script");
      extension.src = new URL(file, scriptUrl).href;
      document.body.append(extension);
    }
  }

  update();
})();
