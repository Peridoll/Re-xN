'use strict';

const mixer = document.querySelector('#mixer');
const close = document.querySelector('#close');
const reset = document.querySelector('#reset');
const status = document.querySelector('#status');
const clickNote = document.querySelector('#click-note');
const channels = new Map(
  [...mixer.querySelectorAll('input[type=range]')].map(input => [input.id, input]),
);
const pending = new Map();
const baseStatus = '音量はこの端末に保存されます';
let sending = null;

async function request(action, data = {}) {
  const response = await fetch(`https://${GetParentResourceName()}/${action}`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(data),
  });
  if (!response.ok) throw new Error(action);
  return response.json();
}

function renderLevel(id, value) {
  const input = channels.get(id);
  if (!input || typeof value !== 'number') return;
  input.value = value;
  input.style.setProperty('--level', `${value}%`);
  input.parentElement.querySelector('output').value = `${value}%`;
}

function setVoiceAvailability(available) {
  for (const input of channels.values()) input.disabled = !available;
  reset.disabled = !available;
  if (!available) clickNote.hidden = true;
  status.textContent = available ? baseStatus : 'ボイス機能を利用できません';
}

async function sendLevels() {
  while (pending.size) {
    const [id, value] = pending.entries().next().value;
    pending.delete(id);
    const result = await request('setVoice', { id, value });
    if (!result.ok) throw new Error(id);
  }
}

function flushLevels() {
  if (sending) return sending;
  sending = sendLevels().catch(() => {
    pending.clear();
    status.textContent = '音量を反映できませんでした';
  }).finally(() => { sending = null; });
  return sending;
}

for (const [id, input] of channels) {
  input.addEventListener('input', () => {
    const value = input.valueAsNumber;
    renderLevel(id, value);
    pending.set(id, value);
    void flushLevels();
  });
}

async function closeMixer() {
  await flushLevels();
  await request('close');
}

function reportError() {
  status.textContent = 'ミキサーとの通信に失敗しました';
}

close.addEventListener('click', () => { closeMixer().catch(reportError); });
reset.addEventListener('click', async () => {
  try {
    await flushLevels();
    const result = await request('resetVoice');
    if (result.ok) status.textContent = baseStatus;
    else reportError();
  } catch {
    reportError();
  }
});
window.addEventListener('keydown', event => {
  if (!mixer.hidden && event.key === 'Escape') {
    event.preventDefault();
    closeMixer().catch(reportError);
  }
});

window.addEventListener('message', ({ data }) => {
  switch (data?.action) {
    case 'show':
    case 'state':
      setVoiceAvailability(data.voiceAvailable);
      clickNote.hidden = !data.voiceAvailable || data.micClicks;
      for (const [id, value] of Object.entries(data.values)) renderLevel(id, value);
      if (data.action === 'show') {
        mixer.hidden = false;
        close.focus();
      }
      break;
    case 'hide':
      mixer.hidden = true;
      pending.clear();
      break;
    case 'level':
      if (!pending.has(data.id)) renderLevel(data.id, data.value);
      break;
    case 'micClicks':
      clickNote.hidden = data.enabled;
      break;
    case 'voiceStopped':
      setVoiceAvailability(false);
      break;
  }
});

if (typeof GetParentResourceName === 'function') request('ready').catch(reportError);
