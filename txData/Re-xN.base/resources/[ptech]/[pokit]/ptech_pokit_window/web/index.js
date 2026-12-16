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
  const searchToggle = document.createElement("button");
  searchToggle.type = "button";
  searchToggle.className = "pokit-window-search-toggle";
  searchToggle.title = "アイテム検索";
  searchToggle.setAttribute("aria-label", "アイテム検索");
  searchToggle.setAttribute("aria-expanded", "false");
  searchToggle.setAttribute("aria-controls", "pokit-window-search-fields");
  const searchFields = document.createElement("div");
  searchFields.className = "pokit-window-search-fields";
  searchFields.id = "pokit-window-search-fields";
  searchFields.inert = true;
  const search = document.createElement("input");
  search.type = "search";
  search.placeholder = "アイテム名・IDで検索";
  search.setAttribute("aria-label", "アイテムを検索");
  const jump = document.createElement("button");
  jump.type = "button";
  jump.textContent = "対象へ移動";
  jump.hidden = true;
  searchFields.append(search, jump);
  findBar.append(searchToggle, searchFields);

  const adminControl = document.createElement("div");
  adminControl.className = "pokit-window-admin-control";
  const admin = iconButton("管理者モード", "M12 22s7-3.4 7-9V5l-7-3-7 3v8c0 5.6 7 9 7 9Z M9 12l2 2 4-4");
  admin.className = "pokit-window-admin-toggle";
  admin.setAttribute("aria-pressed", "false");
  admin.setAttribute("aria-expanded", "false");
  admin.setAttribute("aria-controls", "pokit-window-admin-actions");
  const adminTray = document.createElement("div");
  adminTray.className = "pokit-window-admin-tray";
  const adminActions = document.createElement("div");
  adminActions.id = "pokit-window-admin-actions";
  adminActions.className = "pokit-window-admin-actions";
  adminActions.inert = true;

  function iconButton(label, drawing) {
    const button = document.createElement("button");
    button.type = "button";
    button.title = label;
    button.setAttribute("aria-label", label);
    button.append(drawIcon(drawing));
    return button;
  }

  function drawIcon(drawing) {
    const namespace = "http://www.w3.org/2000/svg";
    const icon = document.createElementNS(namespace, "svg");
    icon.classList.add("pokit-window-icon");
    icon.setAttribute("viewBox", "0 0 24 24");
    icon.setAttribute("aria-hidden", "true");
    const path = document.createElementNS(namespace, "path");
    path.setAttribute("d", drawing);
    icon.append(path);
    return icon;
  }

  const libraryButton = iconButton("アイテムライブラリ", "M8 7V5a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2 M5 7h14l2 4v8a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-8l2-4Z M3 12h18 M10 12v3h4v-3");
  libraryButton.setAttribute("aria-controls", "pokit-window-library");
  libraryButton.setAttribute("aria-pressed", "false");
  const regenerate = iconButton("リジェネ", "M20 10a8 8 0 0 0-13.6-4.6L4 8 M4 3v5h5 M4 14a8 8 0 0 0 13.6 4.6L20 16 M15 16h5v5 M9 12h6 M12 9v6");
  regenerate.setAttribute("aria-pressed", "false");
  const fullHeal = iconButton("フルヒール（体力と負傷を全回復）", "M12 21S3 15.5 3 9.5a4.5 4.5 0 0 1 9-1.2 4.5 4.5 0 0 1 9 1.2C21 15.5 12 21 12 21Z M9.5 13h5 M12 10.5v5");
  const trash = document.createElement("div");
  trash.title = "ごみ箱（所持品をドロップして削除）";
  trash.setAttribute("role", "img");
  trash.setAttribute("aria-label", trash.title);
  trash.append(drawIcon("M3 6h18 M9 6V3h6v3 M5 6l1 13a2 2 0 0 0 2 2h8a2 2 0 0 0 2-2l1-13 M10 10v7 M14 10v7"));
  trash.id = "pokit-window-admin-trash";
  trash.className = "pokit-window-admin-trash";
  adminActions.append(libraryButton, regenerate, fullHeal);
  adminTray.append(adminActions);
  adminControl.append(admin, adminTray);
  footer.append(adminControl);

  const library = document.createElement("section");
  library.id = "pokit-window-library";
  library.className = "pokit-window-library";
  library.setAttribute("aria-label", "アイテムライブラリ");
  const filters = document.createElement("nav");
  filters.className = "pokit-library-filters";
  filters.setAttribute("aria-label", "アイテムのカテゴリ");
  const categoryTooltip = document.createElement("span");
  categoryTooltip.className = "pokit-library-category-tip";
  categoryTooltip.setAttribute("aria-hidden", "true");
  categoryTooltip.hidden = true;
  const toolbar = document.createElement("header");
  toolbar.className = "pokit-library-toolbar";
  const resourcePicker = document.createElement("div");
  resourcePicker.className = "pokit-library-resource-picker";
  const resourceToggle = document.createElement("button");
  resourceToggle.type = "button";
  resourceToggle.className = "pokit-library-resource-toggle";
  resourceToggle.setAttribute("aria-controls", "pokit-library-resources");
  resourceToggle.setAttribute("aria-expanded", "false");
  const resourceLabel = document.createElement("span");
  resourceToggle.append(resourceLabel, drawIcon("m6 9 6 6 6-6"));
  const resourceMenu = document.createElement("div");
  resourceMenu.id = "pokit-library-resources";
  resourceMenu.className = "pokit-library-menu pokit-library-resource-menu";
  resourceMenu.hidden = true;
  resourcePicker.append(resourceToggle, resourceMenu);
  const resultCount = document.createElement("span");
  resultCount.className = "pokit-library-count";
  resultCount.setAttribute("role", "status");
  const quickRemoveHint = document.createElement("span");
  quickRemoveHint.className = "pokit-library-hint";
  quickRemoveHint.textContent = "所持品は Ctrl＋クリックで削除";
  const reload = iconButton("アイテム一覧を再読み込み", "M20 10a8 8 0 0 0-13.6-4.6L4 8 M4 3v5h5 M4 14a8 8 0 0 0 13.6 4.6L20 16 M15 16h5v5");
  reload.className = "pokit-library-reload";
  const star = "M12 2.5l3 6.1 6.7 1-4.9 4.7 1.2 6.7-6-3.2-6 3.2 1.2-6.7-4.9-4.7 6.7-1 3-6.1Z";
  const favoritesToggle = iconButton("お気に入り", star);
  favoritesToggle.className = "pokit-library-favorites";
  favoritesToggle.setAttribute("aria-pressed", "false");
  const itemList = document.createElement("ul");
  itemList.className = "pokit-library-items";
  itemList.setAttribute("aria-label", "アイテム一覧");
  const itemMenu = document.createElement("div");
  itemMenu.className = "pokit-library-menu pokit-library-item-menu";
  itemMenu.hidden = true;
  const favoriteAction = document.createElement("button");
  favoriteAction.type = "button";
  const descriptionAction = document.createElement("button");
  descriptionAction.type = "button";
  descriptionAction.textContent = "説明を編集";
  const itemSettings = document.createElement("button");
  itemSettings.type = "button";
  itemSettings.textContent = "アイテム設定";
  itemMenu.append(favoriteAction, descriptionAction, itemSettings);
  toolbar.append(resourcePicker, resultCount, reload, favoritesToggle);
  library.append(toolbar, filters, itemList, quickRemoveHint, categoryTooltip, itemMenu);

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

  const descriptionDialog = document.createElement("dialog");
  descriptionDialog.className = "pokit-library-rename pokit-library-description";
  descriptionDialog.setAttribute("aria-labelledby", "pokit-library-description-title");
  const descriptionTitle = document.createElement("h2");
  descriptionTitle.id = "pokit-library-description-title";
  const descriptionForm = document.createElement("form");
  const descriptionLabel = document.createElement("label");
  descriptionLabel.textContent = "アイテム説明";
  const descriptionInput = document.createElement("textarea");
  descriptionInput.rows = 6;
  descriptionInput.maxLength = 1000;
  descriptionLabel.append(descriptionInput);
  const descriptionNote = document.createElement("span");
  descriptionNote.setAttribute("role", "status");
  const descriptionRestore = document.createElement("button");
  descriptionRestore.type = "button";
  descriptionRestore.textContent = "元の説明に戻す";
  const descriptionCancel = document.createElement("button");
  descriptionCancel.type = "button";
  descriptionCancel.textContent = "キャンセル";
  const descriptionSave = document.createElement("button");
  descriptionSave.type = "submit";
  descriptionSave.textContent = "保存";
  descriptionForm.append(descriptionLabel, descriptionNote, descriptionRestore, descriptionCancel, descriptionSave);
  descriptionDialog.append(descriptionTitle, descriptionForm);

  const dragPreview = document.createElement("div");
  dragPreview.className = "pokit-library-drag";
  dragPreview.hidden = true;
  const dragIcon = document.createElement("img");
  dragIcon.alt = "";
  dragIcon.addEventListener("error", () => { dragIcon.hidden = true; });
  const dragLabel = document.createElement("span");
  dragPreview.append(dragIcon, dragLabel);

  const itemPreview = document.createElement("section");
  itemPreview.id = "pokit-window-item-preview";
  itemPreview.className = "pokit-window-item-preview";
  itemPreview.setAttribute("aria-label", "アイテムプレビュー");
  const previewTarget = document.createElement("span");
  previewTarget.className = "pokit-item-preview-target";
  previewTarget.setAttribute("aria-hidden", "true");
  const previewButton = document.createElement("button");
  previewButton.type = "button";
  previewButton.className = "pokit-item-preview-card";
  previewButton.hidden = true;
  previewButton.setAttribute("aria-expanded", "false");
  previewButton.setAttribute("aria-controls", "pokit-item-preview-actions");
  const previewImage = document.createElement("img");
  const previewLabel = document.createElement("span");
  const previewActions = document.createElement("div");
  previewActions.id = "pokit-item-preview-actions";
  previewActions.className = "pokit-item-preview-actions";
  previewActions.hidden = true;
  const enlarge = document.createElement("button");
  enlarge.type = "button";
  enlarge.textContent = "拡大する";
  const clearPreview = document.createElement("button");
  clearPreview.type = "button";
  clearPreview.textContent = "プレビューをクリア";
  previewActions.append(enlarge, clearPreview);
  previewButton.append(previewImage, previewLabel);
  itemPreview.append(previewTarget, previewButton, previewActions);

  const previewDialog = document.createElement("dialog");
  previewDialog.className = "pokit-item-preview-fullscreen";
  previewDialog.setAttribute("aria-labelledby", "pokit-item-preview-name");
  const previewViewport = document.createElement("div");
  previewViewport.className = "pokit-item-preview-viewport";
  const fullImage = document.createElement("img");
  const fullLabel = document.createElement("p");
  fullLabel.id = "pokit-item-preview-name";
  const closePreview = iconButton("拡大表示を閉じる", "M6 6l12 12 M18 6 6 18");
  closePreview.autofocus = true;
  previewViewport.append(fullImage);
  previewDialog.append(previewViewport, fullLabel, closePreview);
  for (const image of [previewImage, fullImage]) {
    image.alt = "";
    image.draggable = false;
  }
  previewImage.addEventListener("error", () => { previewImage.hidden = true; });
  fullImage.addEventListener("error", () => {
    const fallback = previewedItem?.image;
    if (fallback && fullImage.getAttribute("src") !== fallback) fullImage.src = fallback;
    else fullImage.hidden = true;
  });
  document.body.append(renameDialog, descriptionDialog, dragPreview, previewDialog);

  let catalog = null;
  let catalogLoading = false;
  let showingLibrary = false;
  let libraryDirty = true;
  let selectedResource = "ox_inventory";
  let selectedCategory = "";
  let showingFavorites = false;
  let itemMenuTarget;
  let editingDescription;
  const favoriteStorageKey = "pokit.window.library.favorites";
  const favorites = new Set();
  try {
    const saved = JSON.parse(window.localStorage.getItem(favoriteStorageKey));
    if (Array.isArray(saved)) for (const name of saved) if (typeof name === "string") favorites.add(name);
  } catch {
    // Keep favorites available for this session if storage is unavailable.
  }
  let libraryDrag;
  let dropMark;
  let renameTarget;
  let textFocusUpdate = Promise.resolve();
  let libraryMutationPending = false;
  let adminAllowed = false;
  let adminAccessLoading = false;
  let adminEnabled = false;
  let regenerating = false;
  let receivedRegenState = false;
  let terms = [];
  let matches = [];
  let nextMatch = 0;

  let state = false;
  let inventoryOpen = Boolean(root.querySelector(".inventory-wrapper"));
  let previewedItem;
  let sharingPreview = false;
  let showcaseRequest = Promise.resolve();
  const previewView = { scale: 1, x: 0, y: 0 };
  let previewPan;
  let overlayEscapePending = false;
  let rightLabel = "収納";
  let showingEquipment = false;
  let lastTab = 0;
  let reopeningInventory = false;
  let restoreKey;
  let revision = 0;
  let pending = false;
  let scheduled = false;

  function request(action, data = {}, signal) {
    return send("https://" + resource + "/" + action, {
      method: "POST",
      headers: { "Content-Type": "application/json; charset=UTF-8" },
      body: JSON.stringify(data),
      signal,
    }).then((response) => response.json());
  }

  async function select(key, restoring = false) {
    if (!inventoryOpen || pending || document.body.classList.contains("inv-dragging")) return;
    if (key === "library") {
      if (adminEnabled && catalog) {
        showingLibrary = true;
        showingEquipment = false;
        lastTab = key;
        status.hidden = true;
        update();
      }
      return;
    }
    showingLibrary = false;
    closeLibraryMenus();
    if (descriptionDialog.open) descriptionDialog.close();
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

  function setPreviewActions(open) {
    previewActions.hidden = !open;
    previewButton.setAttribute("aria-expanded", String(open));
    if (open) enlarge.focus({ preventScroll: true });
  }

  function showPreview(item) {
    if (!inventoryOpen || !itemPreview.parentNode) return;
    previewedItem = item;
    sharePreview(item.ownedItem);
    setPreviewActions(false);
    previewImage.hidden = !item.image;
    if (item.image) previewImage.src = item.image;
    else previewImage.removeAttribute("src");
    previewLabel.textContent = item.label;
    previewButton.hidden = false;
  }

  function sharePreview(ownedItem) {
    if (!ownedItem && !sharingPreview) return;
    sharingPreview = Boolean(ownedItem);
    showcaseRequest = showcaseRequest.then(() => request("pockitStorageWindowShowcase", ownedItem || {}, AbortSignal.timeout(2000))).catch(() => {});
  }

  function resetPreview() {
    if (previewDialog.open) previewDialog.close();
    previewedItem = undefined;
    sharePreview();
    previewImage.removeAttribute("src");
    fullImage.removeAttribute("src");
    previewButton.hidden = true;
    itemPreview.classList.remove("pokit-item-preview-over", "pokit-item-preview-library-over");
    setPreviewActions(false);
  }

  function positionPreviewImage() {
    const limitX = Math.max(0, (previewViewport.clientWidth + fullImage.offsetWidth * previewView.scale) / 2 - 24);
    const limitY = Math.max(0, (previewViewport.clientHeight + fullImage.offsetHeight * previewView.scale) / 2 - 24);
    previewView.x = Math.max(-limitX, Math.min(limitX, previewView.x));
    previewView.y = Math.max(-limitY, Math.min(limitY, previewView.y));
    fullImage.style.transform = `translate(${previewView.x}px, ${previewView.y}px) scale(${previewView.scale})`;
  }

  function endPreviewPan() {
    if (!previewPan) return;
    const { pointerId } = previewPan;
    previewPan = undefined;
    previewViewport.classList.remove("pokit-item-preview-panning");
    if (previewViewport.hasPointerCapture(pointerId)) previewViewport.releasePointerCapture(pointerId);
  }

  previewViewport.addEventListener("wheel", event => {
    if (fullImage.hidden || !fullImage.naturalWidth || event.deltaY === 0) return;
    event.preventDefault();
    const scale = Math.max(0.5, Math.min(4, previewView.scale * (event.deltaY < 0 ? 1.15 : 1 / 1.15)));
    if (scale === previewView.scale) return;
    const bounds = previewViewport.getBoundingClientRect();
    const anchorX = event.clientX - bounds.left - bounds.width / 2;
    const anchorY = event.clientY - bounds.top - bounds.height / 2;
    const ratio = scale / previewView.scale;
    previewView.x = anchorX - (anchorX - previewView.x) * ratio;
    previewView.y = anchorY - (anchorY - previewView.y) * ratio;
    previewView.scale = scale;
    positionPreviewImage();
  }, { passive: false });

  previewViewport.addEventListener("pointerdown", event => {
    if (event.button !== 0 || previewPan || fullImage.hidden || !fullImage.naturalWidth) return;
    previewPan = { pointerId: event.pointerId, x: event.clientX, y: event.clientY };
    previewViewport.setPointerCapture(event.pointerId);
    previewViewport.classList.add("pokit-item-preview-panning");
  });
  previewViewport.addEventListener("pointermove", event => {
    if (event.pointerId !== previewPan?.pointerId) return;
    if (!(event.buttons & 1)) return endPreviewPan();
    previewView.x += event.clientX - previewPan.x;
    previewView.y += event.clientY - previewPan.y;
    previewPan.x = event.clientX;
    previewPan.y = event.clientY;
    positionPreviewImage();
  });
  for (const type of ["pointerup", "pointercancel", "lostpointercapture"]) {
    previewViewport.addEventListener(type, event => {
      if (event.pointerId === previewPan?.pointerId) endPreviewPan();
    });
  }
  previewViewport.addEventListener("contextmenu", event => event.preventDefault());

  window.pokitShowItemPreview = showPreview;
  previewButton.addEventListener("click", () => setPreviewActions(previewActions.hidden));
  previewButton.addEventListener("contextmenu", event => {
    event.preventDefault();
    event.stopPropagation();
    setPreviewActions(true);
  });
  clearPreview.addEventListener("click", resetPreview);
  enlarge.addEventListener("click", () => {
    if (!previewedItem || previewDialog.open) return;
    setPreviewActions(false);
    Object.assign(previewView, { scale: 1, x: 0, y: 0 });
    fullImage.style.removeProperty("transform");
    fullLabel.textContent = previewedItem.label;
    const image = previewedItem.originalImage || previewedItem.image;
    fullImage.hidden = !image;
    if (image) fullImage.src = image;
    else fullImage.removeAttribute("src");
    previewDialog.showModal();
    reportTextFocus(true);
  });
  closePreview.addEventListener("click", () => previewDialog.close());
  previewDialog.addEventListener("click", event => {
    if (event.target === previewDialog) previewDialog.close();
  });
  previewDialog.addEventListener("close", () => {
    endPreviewPan();
    reportTextFocus(false);
    if (inventoryOpen && previewedItem) previewButton.focus({ preventScroll: true });
  });
  window.addEventListener("pointerdown", event => {
    if (!previewActions.hidden && !itemPreview.contains(event.target)) setPreviewActions(false);
    if (!resourceMenu.hidden && !resourcePicker.contains(event.target)) setResourceMenu(false);
    if (!itemMenu.hidden && !itemMenu.contains(event.target)) closeItemMenu();
  }, true);
  for (const type of ["keydown", "keyup"]) {
    window.addEventListener(type, event => {
      if (event.key !== "Escape" || (!overlayEscapePending && !previewDialog.open && !descriptionDialog.open && previewActions.hidden &&
          resourceMenu.hidden && itemMenu.hidden)) return;
      event.preventDefault();
      event.stopImmediatePropagation();
      overlayEscapePending = type === "keydown";
      if (previewDialog.open) previewDialog.close();
      else if (descriptionDialog.open) descriptionDialog.close();
      else if (!previewActions.hidden) {
        setPreviewActions(false);
        previewButton.focus({ preventScroll: true });
      } else if (!itemMenu.hidden) {
        itemMenuTarget?.row.focus({ preventScroll: true });
        closeItemMenu();
      } else if (!resourceMenu.hidden) {
        setResourceMenu(false);
        resourceToggle.focus({ preventScroll: true });
      }
    }, true);
  }
  window.addEventListener("blur", () => {
    overlayEscapePending = false;
    endPreviewPan();
  });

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
    if (!adminAllowed || catalogLoading) return;
    catalogLoading = true;
    reload.disabled = libraryButton.disabled = true;
    try {
      const result = await request("pockitStorageWindowCatalog", {}, AbortSignal.timeout(5000));
      if (!Array.isArray(result) || !adminAllowed) throw new Error("Inventory catalog unavailable");
      catalog = result;
      libraryDirty = true;
      scheduleUpdate();
    } catch {
      if (inventoryOpen && adminEnabled) showMessage("アイテム一覧を読み込めませんでした");
    } finally {
      catalogLoading = false;
      reload.disabled = libraryButton.disabled = false;
    }
  }

  function revokeAdminAccess() {
    adminAllowed = false;
    catalog = null;
    setAdminMode(false);
    scheduleUpdate();
  }

  async function refreshAdminAccess() {
    if (adminAccessLoading) return;
    adminAccessLoading = true;
    try {
      const allowed = await request("pockitStorageWindowAdminAccess", {}, AbortSignal.timeout(5000));
      if (allowed === true) {
        adminAllowed = true;
        scheduleUpdate();
        if (!catalog) void loadCatalog();
      } else if (allowed === false) {
        revokeAdminAccess();
      }
    } catch {
      // Retry authorization the next time the inventory opens.
    } finally {
      adminAccessLoading = false;
    }
  }

  function setResourceMenu(open) {
    resourceMenu.hidden = !open;
    resourceToggle.setAttribute("aria-expanded", String(open));
  }

  function closeItemMenu() {
    itemMenu.hidden = true;
    itemMenuTarget = undefined;
  }

  function closeLibraryMenus() {
    setResourceMenu(false);
    closeItemMenu();
    categoryTooltip.hidden = true;
  }

  resourceToggle.addEventListener("click", () => setResourceMenu(resourceMenu.hidden));
  favoritesToggle.addEventListener("click", () => {
    showingFavorites = !showingFavorites;
    libraryDirty = true;
    renderLibrary();
  });

  const categoryIcons = {
    all: "M4 4h6v6H4z M14 4h6v6h-6z M4 14h6v6H4z M14 14h6v6h-6z",
    weapons: "m4 20 6-6m4-4 6-6 M6 14l4 4m4-12 4 4 M4 4l16 16",
    ammo: "M9 19V8l3-5 3 5v11 M8 19h8v3H8z M10 10h4",
    food: "M4 3v6a3 3 0 0 0 6 0V3 M7 3v18 M19 3c-3 3-4 6-4 10h4v8 M19 3v10",
    medical: "M9 4h6v5h5v6h-5v5H9v-5H4V9h5z",
    apparel: "m9 4-6 4 3 5 2-1v8h8v-8l2 1 3-5-6-4a3 3 0 0 1-6 0Z",
    documents: "M6 3h8l4 4v14H6z M14 3v5h4 M9 12h6 M9 16h6",
    valuables: "M3 9l4-5h10l4 5-9 12z M3 9h18 M9 4l-2 5 5 12 5-12-2-5",
    materials: "m12 3 8 4v10l-8 4-8-4V7z M4 7l8 4 8-4 M12 11v10",
    electronics: "M8 4h8a2 2 0 0 1 2 2v12a2 2 0 0 1-2 2H8a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2Z M9 7h6 M11 17h2",
    vehicle: "M3 11h18v7H3z M5 11l2-5h10l2 5 M5 18v2 M19 18v2 M6 14h2 M16 14h2",
    evidence: "M7 4h10l3 5v11H4V9z M4 9h16 M9 14h6",
    cultivation: "M5 20 17 8 M8 17C3 10 10 4 20 4c0 9-6 16-12 13Z",
    tools: "m14 5 2 3 3 2 2-3a6 6 0 0 1-8 7l-7 7-3-3 7-7a6 6 0 0 1 7-8Z",
    other: "M4 5h7l9 9-6 6-10-9z M8 9h.01",
  };

  function categoryButton(category, item) {
    const label = item?.categoryLabel ?? "すべてのカテゴリ";
    const button = document.createElement("button");
    button.type = "button";
    button.setAttribute("aria-label", label);
    button.setAttribute("aria-pressed", String(selectedCategory === category));
    const key = category || "all";
    button.append(drawIcon(Object.hasOwn(categoryIcons, key) ? categoryIcons[key] : categoryIcons.other));
    button.addEventListener("click", () => {
      selectedCategory = category;
      libraryDirty = true;
      renderLibrary();
      filters.querySelector('[aria-pressed="true"]')?.focus({ preventScroll: true });
    });
    const showTooltip = () => {
      categoryTooltip.textContent = label;
      categoryTooltip.style.top = button.getBoundingClientRect().top - library.getBoundingClientRect().top + button.offsetHeight / 2 + "px";
      categoryTooltip.hidden = false;
    };
    const hideTooltip = () => { categoryTooltip.hidden = true; };
    button.addEventListener("pointerenter", showTooltip);
    button.addEventListener("focus", showTooltip);
    button.addEventListener("pointerleave", hideTooltip);
    button.addEventListener("blur", hideTooltip);
    if (item) {
      button.addEventListener("contextmenu", event => {
        if (!showingLibrary || !adminEnabled || renameDialog.open) return;
        event.preventDefault();
        hideTooltip();
        renameTarget = { group: item.group, category };
        renameInput.placeholder = item.categoryDefaultLabel;
        renameInput.value = label;
        renameDialog.showModal();
        renameInput.focus();
        renameInput.select();
      });
    }
    return button;
  }
  filters.addEventListener("scroll", () => { categoryTooltip.hidden = true; });

  function openItemMenu(item, row, event) {
    if (!showingLibrary || !adminEnabled || libraryDrag) return;
    event.preventDefault();
    itemMenuTarget = { item, row };
    favoriteAction.textContent = favorites.has(item.name) ? "お気に入りを解除" : "お気に入りに登録";
    itemSettings.hidden = !(window.pokitGrid && window.pokitOpenGridItemSettings);
    itemMenu.hidden = false;
    const bounds = library.getBoundingClientRect();
    const rowBounds = row.getBoundingClientRect();
    const x = event.clientX || rowBounds.left + 24;
    const y = event.clientY || rowBounds.bottom;
    itemMenu.style.left = Math.max(0, Math.min(x - bounds.left, bounds.width - itemMenu.offsetWidth)) + "px";
    itemMenu.style.top = Math.max(0, Math.min(y - bounds.top, bounds.height - itemMenu.offsetHeight)) + "px";
    favoriteAction.focus({ preventScroll: true });
  }

  favoriteAction.addEventListener("click", () => {
    if (!showingLibrary || !adminEnabled || !itemMenuTarget) return;
    const { item, row } = itemMenuTarget;
    const favorited = !favorites.has(item.name);
    if (favorited) favorites.add(item.name);
    else favorites.delete(item.name);
    try { window.localStorage.setItem(favoriteStorageKey, JSON.stringify([...favorites])); } catch { /* Session-only. */ }
    closeItemMenu();
    if (showingFavorites) {
      const scrollTop = itemList.scrollTop;
      libraryDirty = true;
      renderLibrary();
      itemList.scrollTop = scrollTop;
      favoritesToggle.focus({ preventScroll: true });
    } else {
      row.querySelector(".pokit-library-item-star").toggleAttribute("hidden", !favorited);
      row.focus({ preventScroll: true });
    }
  });

  descriptionAction.addEventListener("click", () => {
    if (!showingLibrary || !adminEnabled || !itemMenuTarget) return;
    const { item, row } = itemMenuTarget;
    closeItemMenu();
    editingDescription = { name: item.name, expected: item.descriptionOverride ?? false, row };
    descriptionTitle.textContent = item.label;
    descriptionInput.value = item.description ?? "";
    descriptionNote.textContent = "";
    descriptionSave.disabled = false;
    descriptionRestore.disabled = editingDescription.expected === false;
    descriptionDialog.showModal();
    reportTextFocus(true);
    descriptionInput.focus();
  });

  async function saveDescription(restore = false) {
    const target = editingDescription;
    if (!target || !descriptionDialog.open || descriptionSave.disabled || !adminEnabled) return;
    const description = descriptionInput.value;
    if (!restore && Array.from(description.trim()).length > 500) {
      descriptionNote.textContent = "説明は500文字まで入力できます";
      return;
    }

    descriptionSave.disabled = descriptionRestore.disabled = true;
    descriptionNote.textContent = "";
    try {
      const result = await request("pockitStorageWindowSaveItemDescription", {
        name: target.name, expected: target.expected, description, restore,
      }, AbortSignal.timeout(5000));
      if (result?.denied) {
        revokeAdminAccess();
        return;
      }
      if (result?.ok || result?.stale) {
        const item = catalog?.find(entry => entry.name === target.name);
        if (item) {
          item.description = result.description;
          item.descriptionOverride = result.descriptionOverride;
        }
      }
      if (editingDescription !== target || !descriptionDialog.open) return;
      if (result?.ok) descriptionDialog.close();
      else if (result?.stale) {
        target.expected = result.descriptionOverride;
        descriptionNote.textContent = "別の管理者が説明を更新しました。再度保存すると現在の入力で上書きします。";
      } else {
        descriptionNote.textContent = "説明を保存できませんでした";
      }
    } catch {
      if (editingDescription === target && descriptionDialog.open) descriptionNote.textContent = "説明を保存できませんでした";
    } finally {
      if (editingDescription === target) {
        descriptionSave.disabled = false;
        descriptionRestore.disabled = target.expected === false;
      }
    }
  }

  descriptionForm.addEventListener("submit", event => {
    event.preventDefault();
    void saveDescription();
  });
  descriptionRestore.addEventListener("click", () => saveDescription(true));
  descriptionCancel.addEventListener("click", () => descriptionDialog.close());
  descriptionDialog.addEventListener("close", () => {
    const target = editingDescription;
    editingDescription = undefined;
    reportTextFocus(false);
    if (showingLibrary) target?.row.focus({ preventScroll: true });
  });

  itemSettings.addEventListener("click", () => {
    if (!showingLibrary || !adminEnabled || !itemMenuTarget || !window.pokitOpenGridItemSettings) return;
    const { item } = itemMenuTarget;
    closeItemMenu();
    window.pokitOpenGridItemSettings(item).catch(() => showMessage("アイテム設定を読み込めませんでした"));
  });

  function itemRow(item) {
    const row = document.createElement("li");
    row.className = "pokit-library-item";
    row.tabIndex = 0;
    row.title = item.label + " / " + item.name;
    const thumbnail = document.createElement("span");
    thumbnail.className = "pokit-library-thumbnail";
    if (item.image) {
      const image = document.createElement("img");
      image.alt = "";
      image.loading = "lazy";
      image.draggable = false;
      image.addEventListener("error", () => image.remove());
      image.src = item.image;
      thumbnail.append(image);
    }
    const label = document.createElement("span");
    label.className = "pokit-library-item-name";
    label.textContent = item.label;
    const marker = drawIcon(star);
    marker.classList.add("pokit-library-item-star");
    marker.toggleAttribute("hidden", !favorites.has(item.name));
    row.append(thumbnail, label, marker);
    row.addEventListener("pointerdown", event => {
      if (event.button !== 0 || !showingLibrary || !adminEnabled || libraryMutationPending || libraryDrag) return;
      event.preventDefault();
      search.blur();
      libraryDrag = { item, pointer: event.pointerId, x: event.clientX, y: event.clientY, active: false };
    });
    row.addEventListener("contextmenu", event => openItemMenu(item, row, event));
    row.addEventListener("keydown", event => {
      if (event.key === "ContextMenu" || (event.shiftKey && event.key === "F10")) openItemMenu(item, row, event);
    });
    return row;
  }

  function renderLibrary() {
    if (!showingLibrary || !catalog || !libraryDirty) return;
    libraryDirty = false;
    closeLibraryMenus();
    const resources = new Map();
    for (const item of catalog) {
      const origin = item.resource || item.group;
      if (!resources.has(origin)) resources.set(origin, new Map());
      const categories = resources.get(origin);
      if (!categories.has(item.category)) categories.set(item.category, item);
    }
    const names = [...resources.keys()].sort((left, right) =>
      left === "ox_inventory" ? -1 : right === "ox_inventory" ? 1 : left.localeCompare(right, "ja"));
    if (selectedResource && !resources.has(selectedResource)) {
      selectedResource = terms.length ? "" : names[0] || "";
      selectedCategory = "";
    }
    const allResources = "すべてのリソース";
    resourceLabel.textContent = selectedResource || allResources;
    resourceMenu.replaceChildren(...["", ...names].map(origin => {
      const option = document.createElement("button");
      option.type = "button";
      option.textContent = origin || allResources;
      option.setAttribute("aria-pressed", String(origin === selectedResource && !showingFavorites));
      option.addEventListener("click", () => {
        selectedResource = origin;
        selectedCategory = "";
        showingFavorites = false;
        libraryDirty = true;
        renderLibrary();
        resourceToggle.focus({ preventScroll: true });
      });
      return option;
    }));
    const categories = resources.get(selectedResource);
    if (selectedCategory && !categories?.has(selectedCategory)) selectedCategory = "";
    const filterScroll = filters.dataset.resource === selectedResource ? filters.scrollTop : 0;
    filters.dataset.resource = selectedResource;
    filters.hidden = showingFavorites || !categories;
    filters.replaceChildren();
    if (!filters.hidden) {
      const entries = [...categories].sort(([, left], [, right]) => left.categoryLabel.localeCompare(right.categoryLabel, "ja"));
      filters.append(categoryButton(""), ...entries.map(([category, item]) => categoryButton(category, item)));
      filters.scrollTop = filterScroll;
    }
    favoritesToggle.setAttribute("aria-pressed", String(showingFavorites));
    const displayed = catalog.filter(item => {
      if (!matchesSearch(item.name, item.label)) return false;
      if (showingFavorites) return favorites.has(item.name);
      return (!selectedResource || (item.resource || item.group) === selectedResource) &&
        (!selectedCategory || item.category === selectedCategory);
    });
    displayed.sort((left, right) => left.label.localeCompare(right.label, "ja") || left.name.localeCompare(right.name));
    resultCount.textContent = displayed.length.toLocaleString("ja-JP") + "件";
    itemList.replaceChildren(...displayed.map(itemRow));
    if (!displayed.length) {
      const empty = document.createElement("li");
      empty.className = "pokit-library-empty";
      empty.textContent = showingFavorites && !terms.length ? "お気に入りに登録したアイテムはありません" : "該当するアイテムがありません";
      itemList.append(empty);
    }
    itemList.scrollTop = 0;
  }

  function grantTarget(x, y, item) {
    if (!inventoryOpen || !showingLibrary || !adminEnabled || libraryMutationPending) return;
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
    itemPreview.classList.remove("pokit-item-preview-library-over");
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
    if (failureMessage) status.hidden = true;
    try {
      const result = await request(action, data);
      if (result?.denied) revokeAdminAccess();
      if (!result?.ok && inventoryOpen && failureMessage) {
        if (result?.full) showMessage("所持品に空きがありません");
        else if (result?.inUse) showMessage("装備中・使用中のアイテムは削除できません");
        else showMessage(failureMessage);
      }
    } catch {
      if (inventoryOpen && failureMessage) showMessage(failureMessage);
    } finally {
      libraryMutationPending = false;
    }
  }

  window.pokitLibraryQuickRemove = (item, count) => {
    if (!inventoryOpen || !showingLibrary || !adminEnabled || !catalog) return false;
    if (canUseAdminTools()) removeItem(item, count);
    return true;
  };

  function canUseAdminTools() {
    return inventoryOpen && adminAllowed && adminEnabled && !pending && !libraryMutationPending && !libraryDrag;
  }

  function removeItem(item, count) {
    void mutateLibrary("pockitStorageWindowRemove", {
      slot: item.slot, name: item.name, stackCount: item.count, count, metadata: item.metadata ?? {},
    }, "アイテムを削除できませんでした");
  }

  window.pokitAdminTrash = {
    canDiscard: canUseAdminTools,
    discard(item, count) {
      if (canUseAdminTools()) removeItem(item, count);
    },
  };

  window.addEventListener("pointermove", event => {
    if (!libraryDrag || event.pointerId !== libraryDrag.pointer) return;
    if (!(event.buttons & 1) || !showingLibrary) return stopLibraryDrag();
    const item = libraryDrag.item;
    if (!libraryDrag.active) {
      if (Math.hypot(event.clientX - libraryDrag.x, event.clientY - libraryDrag.y) < 5) return;
      libraryDrag.active = true;
      dragIcon.hidden = !item.image;
      if (item.image) dragIcon.src = item.image;
      else dragIcon.removeAttribute("src");
      dragLabel.textContent = item.label;
      dragPreview.hidden = false;
    }
    dragPreview.style.left = event.clientX + 10 + "px";
    dragPreview.style.top = event.clientY + 10 + "px";
    const overPreview = itemPreview.contains(document.elementFromPoint(event.clientX, event.clientY));
    itemPreview.classList.toggle("pokit-item-preview-library-over", overPreview);
    const target = overPreview ? null : grantTarget(event.clientX, event.clientY, item);
    if (target !== dropMark) {
      dropMark?.classList.remove("pokit-library-drop");
      target?.classList.add("pokit-library-drop");
      dropMark = target;
    }
  }, true);

  window.addEventListener("pointerup", event => {
    if (!libraryDrag || event.pointerId !== libraryDrag.pointer || event.button !== 0) return;
    const { item, active } = libraryDrag;
    const overPreview = active && itemPreview.contains(document.elementFromPoint(event.clientX, event.clientY));
    const target = active && !overPreview && grantTarget(event.clientX, event.clientY, item);
    stopLibraryDrag();
    if (!overPreview && !target) return;
    event.preventDefault();
    event.stopPropagation();
    if (overPreview) showPreview({ image: item.image, originalImage: item.originalImage, label: item.label || item.name });
    else void grantItem(item, target);
  }, true);
  window.addEventListener("pointercancel", stopLibraryDrag);
  window.addEventListener("blur", stopLibraryDrag);

  function applySearchQuery(value) {
    const wasSearching = terms.length > 0;
    if (search.value !== value) search.value = value;
    terms = clean(value).trim().split(/\s+/).filter(Boolean);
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
  }
  searchToggle.addEventListener("click", () => {
    const expanded = searchFields.inert;
    findBar.classList.toggle("pokit-window-find-expanded", expanded);
    searchToggle.setAttribute("aria-expanded", String(expanded));
    if (expanded) {
      searchFields.inert = false;
      search.focus({ preventScroll: true });
    } else {
      search.blur();
      searchFields.inert = true;
      if (search.value) {
        applySearchQuery("");
      }
    }
  });
  search.addEventListener("input", () => applySearchQuery(search.value));
  search.addEventListener("keydown", event => {
    if (event.key === "Enter") {
      event.preventDefault();
      jumpToMatch();
    }
  });
  jump.addEventListener("click", jumpToMatch);
  reload.addEventListener("click", loadCatalog);
  function setAdminMode(enabled) {
    adminEnabled = enabled;
    adminControl.classList.toggle("pokit-window-admin-active", enabled);
    adminActions.inert = !enabled;
    admin.setAttribute("aria-pressed", String(enabled));
    admin.setAttribute("aria-expanded", String(enabled));
    if (!enabled && showingLibrary) {
      showingLibrary = false;
      closeLibraryMenus();
      if (descriptionDialog.open) descriptionDialog.close();
      lastTab = state?.active ?? 0;
    }
  }

  admin.addEventListener("click", () => {
    if (!inventoryOpen || !adminAllowed) return;
    setAdminMode(!adminEnabled);
    update();
  });
  libraryButton.addEventListener("click", async () => {
    if (!catalog) await loadCatalog();
    void select(showingLibrary ? state?.active ?? "inventory" : "library");
  });

  function setRegenActive(active) {
    regenerating = active;
    regenerate.setAttribute("aria-pressed", String(active));
    regenerate.title = active ? "リジェネを停止" : "リジェネを開始（体力・空腹・喉の渇き・ストレス）";
  }

  regenerate.addEventListener("click", () => {
    if (canUseAdminTools()) void mutateLibrary("pockitStorageWindowRecover", { action: "regen", enabled: !regenerating });
  });
  fullHeal.addEventListener("click", () => {
    if (canUseAdminTools()) void mutateLibrary("pockitStorageWindowRecover", { action: "heal" });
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
    const activeKey = showingLibrary ? null : equipment && showingEquipment ? "equipment" : state ? state.active : "inventory";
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
    const [, right] = wrapper.querySelectorAll(":scope > .inventory-grid-wrapper");
    const equipment = wrapper.querySelector(":scope > .pockit-equipment");
    right?.classList.toggle("pokit-window-inactive", showingLibrary || Boolean(equipment && showingEquipment));
    equipment?.classList.toggle("pokit-window-inactive", showingLibrary || !showingEquipment);
    if (inventoryOpen) {
      if (findBar.parentNode !== wrapper) wrapper.append(findBar);
      if (itemPreview.parentNode !== wrapper) {
        wrapper.append(itemPreview);
        window.dispatchEvent(new Event("pokitItemPreviewTargetChanged"));
      }
    } else {
      findBar.remove();
      if (itemPreview.parentNode) {
        itemPreview.remove();
        window.dispatchEvent(new Event("pokitItemPreviewTargetChanged"));
      }
    }
    if (inventoryOpen && adminAllowed) {
      if (footer.parentNode !== wrapper) wrapper.append(footer);
    } else {
      footer.remove();
    }
    if (inventoryOpen && adminAllowed && adminEnabled) {
      if (trash.parentNode !== wrapper) {
        trash.classList.remove("pokit-window-admin-trash-target");
        wrapper.append(trash);
        window.dispatchEvent(new Event("pokitAdminTrashTargetChanged"));
      }
    } else if (trash.parentNode) {
      trash.remove();
      window.dispatchEvent(new Event("pokitAdminTrashTargetChanged"));
    }
    libraryButton.setAttribute("aria-pressed", String(showingLibrary));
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
    if (canRestore && lastTab === "library" && catalog && adminEnabled) {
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

  window.addEventListener("pockitEquipment:pouchOpened", () => {
    if (showingEquipment) void select(state?.active ?? "inventory");
  });

  window.addEventListener("message", ({ data }) => {
    if (data?.action === "pockitStorageWindow:regenState") {
      receivedRegenState = true;
      setRegenActive(data.data === true);
    }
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
        void refreshAdminAccess();
        reopeningInventory = !inventoryOpen && (right?.type === "newdrop" || right?.type === "drop");
        restoreKey = undefined;
        revision++;
        showingEquipment = false;
        showingLibrary = false;
        closeLibraryMenus();
        if (descriptionDialog.open) descriptionDialog.close();
        resetPreview();
      }
      inventoryOpen = true;
      scheduleUpdate();
    }
    if (data?.action === "pockitStorageWindow:tabs") applyState(data.data);
    if (data?.action === "closeInventory" || (data?.action === "setInventoryVisible" && data.data === false)) {
      inventoryOpen = false;
      showingLibrary = false;
      closeLibraryMenus();
      resetPreview();
      stopLibraryDrag();
      if (renameDialog.open) renameDialog.close();
      if (descriptionDialog.open) descriptionDialog.close();
      rightLabel = "収納";
      applyState(false);
    }
  });
  new MutationObserver(scheduleUpdate).observe(root, { childList: true, subtree: true });

  const initialRevision = revision;
  request("pockitStorageWindowReady").then((data) => {
    if (initialRevision === revision) applyState(data);
  }).catch(() => {});
  request("pockitStorageWindowRegenState").then(active => {
    if (!receivedRegenState) setRegenActive(active === true);
  }).catch(() => {});
  void refreshAdminAccess();
  if (scriptUrl) {
    const entry = new URL(scriptUrl);
    for (const file of ["group.js", "grid-settings.js"]) {
      const extension = document.createElement("script");
      const url = new URL(file, entry);
      url.search = entry.search;
      extension.src = url.href;
      document.body.append(extension);
    }
  }

  update();
})();
