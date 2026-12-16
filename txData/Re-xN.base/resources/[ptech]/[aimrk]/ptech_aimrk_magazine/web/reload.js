(() => {
  const hud = document.createElement('div');
  hud.className = 'aimrk-reload';
  hud.hidden = true;
  hud.setAttribute('aria-hidden', 'true');
  hud.innerHTML = `
    <div class="aimrk-reload-stage">
      <img class="aimrk-reload-magazine" src="../images/at_clip_extended.png" alt="">
      <div class="aimrk-reload-round"></div>
    </div>
    <div class="aimrk-reload-count"></div>
    <div class="aimrk-reload-track"><div class="aimrk-reload-fill"></div></div>`;
  document.body.append(hud);

  const round = hud.querySelector('.aimrk-reload-round');
  const count = hud.querySelector('.aimrk-reload-count');
  const fill = hud.querySelector('.aimrk-reload-fill');
  let active;
  let frame;
  let timeout;

  function hide() {
    cancelAnimationFrame(frame);
    clearTimeout(timeout);
    active = null;
    hud.hidden = true;
  }

  function updateCount(rounds) {
    const label = `${rounds}/${active.capacity}`;
    if (count.textContent !== label) count.textContent = label;
    fill.style.transform = `scaleX(${rounds / active.capacity})`;
  }

  function finish(rounds) {
    cancelAnimationFrame(frame);
    clearTimeout(timeout);
    updateCount(rounds);
    round.style.opacity = '0';
    timeout = setTimeout(hide, 520);
  }

  function animate(now) {
    const steps = active.target - active.from;
    const progress = Math.min(1, Math.max(0, (now - active.started) / active.duration));
    const roundsInMotion = progress * steps;
    const completed = Math.floor(roundsInMotion);
    const phase = roundsInMotion - completed;
    updateCount(active.from + Math.min(completed, steps - (active.confirmed ? 0 : 1)));
    if (progress === 1) {
      if (active.confirmed) finish(active.target);
      else round.style.opacity = '0';
      return;
    }
    round.style.transform = `translate(-50%, ${-135 + phase * 195}%) rotate(${-16 + phase * 16}deg)`;
    round.style.opacity = String(Math.min(1, phase * 8, (1 - phase) * 5));
    frame = requestAnimationFrame(animate);
  }

  window.addEventListener('message', ({ data: message }) => {
    const data = message?.data;
    if (message?.action === 'aimrkMagazine:reloadStart') {
      if (!data || ![data.id, data.from, data.target, data.capacity, data.duration].every(Number.isInteger) ||
          data.from < 0 || data.target <= data.from || data.capacity < data.target || data.duration <= 0) return;
      hide();
      active = { ...data, started: performance.now() };
      hud.hidden = false;
      updateCount(active.from);
      round.style.opacity = '0';
      frame = requestAnimationFrame(animate);
      timeout = setTimeout(hide, active.duration + 3000);
    } else if (message?.action === 'aimrkMagazine:reloadEnd' && active && data?.id === active.id) {
      if (Number.isInteger(data.rounds) && data.rounds >= active.from && data.rounds <= active.capacity) {
        finish(data.rounds);
      } else {
        hide();
      }
    }
  });
})();
