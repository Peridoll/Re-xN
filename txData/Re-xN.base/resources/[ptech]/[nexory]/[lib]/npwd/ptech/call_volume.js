/* Connect NPWD's existing settings screen to the pma-voice call level. */
window.ptechPhoneSettings = function ({ key, setSelf, onSet, getDefaults, isValid, applySettings, getCallVolume }) {
  function readSaved() {
    try {
      const encoded = localStorage.getItem(key);
      return encoded && isValid(encoded) ? JSON.parse(encoded) : null;
    } catch {
      return null;
    }
  }

  let latestCallVolume;
  let initialized = false;
  function receiveCallVolume({ data }) {
    if (data?.action !== 'ptech:callVolume' || typeof data.value !== 'number') return;
    latestCallVolume = data.value;
    if (!initialized) return;
    setSelf(settings => ({ ...settings, callVolume: data.value }));
    const saved = readSaved();
    if (saved && saved.callVolume !== data.value) {
      localStorage.setItem(key, JSON.stringify({ ...saved, callVolume: data.value }));
    }
  }

  window.addEventListener('message', receiveCallVolume);
  setSelf((async () => {
    const saved = readSaved();
    const settings = saved ?? await getDefaults();
    const current = await getCallVolume().catch(() => null);
    const authoritative = latestCallVolume ?? (current?.saved || !saved ? current?.value : undefined);
    // Import the legacy phone value once, when no shared preference exists yet.
    if (authoritative === undefined && saved) applySettings(saved).catch(() => {});
    else if (saved) applySettings({ ...saved, callVolume: undefined }).catch(() => {});
    initialized = true;
    return { ...settings, callVolume: authoritative ?? settings.callVolume };
  })());

  onSet((settings, previous, isReset) => {
    if (isReset) {
      localStorage.removeItem(key);
      return;
    }
    const changed = settings.callVolume !== previous?.callVolume;
    applySettings({ ...settings, callVolume: changed ? settings.callVolume : undefined }).catch(() => {});
    localStorage.setItem(key, JSON.stringify(settings));
  });

  return () => window.removeEventListener('message', receiveCallVolume);
};
