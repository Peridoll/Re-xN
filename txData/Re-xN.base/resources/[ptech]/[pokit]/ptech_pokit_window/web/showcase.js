const displays = new Map();

window.addEventListener("message", ({ data }) => {
  if (data?.action !== "showcases" || !Array.isArray(data.items)) return;
  const current = new Set();
  for (const item of data.items) {
    current.add(item.id);
    let display = displays.get(item.id);
    if (!display) {
      const element = document.createElement("div");
      element.className = "showcase";
      const image = document.createElement("img");
      image.alt = "";
      image.addEventListener("error", () => { image.hidden = true; });
      element.append(image);
      document.body.append(element);
      display = { element, image, source: "" };
      displays.set(item.id, display);
    }
    if (display.source !== item.image) {
      display.source = item.image;
      display.image.hidden = false;
      display.image.src = item.image;
    }
    display.element.style.left = `${item.x * 100}%`;
    display.element.style.top = `${item.y * 100}%`;
    display.element.style.setProperty("--showcase-size", `${item.size}px`);
  }

  for (const [id, display] of displays) {
    if (current.has(id)) continue;
    display.element.remove();
    displays.delete(id);
  }
});
