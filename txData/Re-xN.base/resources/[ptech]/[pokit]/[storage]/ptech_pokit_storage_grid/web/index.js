(() => {
  const send = window.pokitInventoryFetch;
  const resource = window.GetParentResourceName?.();
  if (!send || !resource) return;

  function entries(inventory) {
    return inventory.items.filter((item) => item?.name)
      .map(({ slot, name }) => ({ slot, name }));
  }

  function key(inventory) {
    if (!inventory.slots || !Array.isArray(inventory.items) ||
      inventory.type === "shop" || inventory.type === "crafting") return;
    return JSON.stringify([inventory.id, inventory.type, inventory.slots, entries(inventory)]);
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

  async function layout(inventory) {
    try {
      const response = await send(`https://${resource}/pockitGridLayout`, {
        method: "POST",
        headers: { "Content-Type": "application/json; charset=UTF-8" },
        body: JSON.stringify({ slots: inventory.slots, items: entries(inventory) }),
      });
      if (!response.ok) return null;
      const result = await response.json();
      if (!Array.isArray(result?.placements)) return null;
      return {
        columns: result.columns,
        rows: result.rows,
        placements: result.placements.map((cell) => ({
          slot: cell.slot,
          key: `${cell.x}-${cell.y}-${cell.slot ?? "space"}`,
          empty: cell.empty,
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

  window.pokitGrid = { key, layout };
  window.dispatchEvent(new MessageEvent("message", { data: { action: "pokitGrid:ready" } }));
})();
