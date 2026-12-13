'use strict';

const fs = require('node:fs');
const path = require('node:path');

const rainCategories = ['weather_rain', 'weather_rain_heavy', 'weather_rain_props'];
const gains = new Map([[0, -10000], [25, -1204], [50, -602], [75, -250]]);
const REL_TYPE_DYNAMIX = 15;
const RECORD_PATCH = 0;
const RECORD_SCENE = 2;

function joaat(name) {
  let hash = 0;
  for (const letter of name.toLowerCase()) {
    hash = (hash + letter.charCodeAt(0)) >>> 0;
    hash = (hash + (hash << 10)) >>> 0;
    hash ^= hash >>> 6;
  }
  hash = (hash + (hash << 3)) >>> 0;
  hash ^= hash >>> 11;
  return (hash + (hash << 15)) >>> 0;
}

function rainPatch(gain) {
  // Dat15Patch header (33 bytes), then one 22-byte mixer entry per category.
  const data = new Uint8Array(33 + rainCategories.length * 22);
  const view = new DataView(data.buffer);
  view.setUint32(0, RECORD_PATCH, true);
  view.setInt16(8, 250, true);
  view.setInt16(10, 500, true);
  view.setUint8(32, rainCategories.length);
  rainCategories.forEach((category, index) => {
    const offset = 33 + index * 22;
    view.setUint32(offset, joaat(category), true);
    view.setInt16(offset + 4, gain, true);
  });
  return data;
}

function rainScene(patchName) {
  const data = new Uint8Array(21);
  const view = new DataView(data.buffer);
  view.setUint32(0, RECORD_SCENE, true);
  view.setUint8(12, 1);
  view.setUint32(13, joaat(patchName), true);
  return data;
}

function buildRainProbe() {
  const records = [];
  let dataSize = 4; // REL data block starts with a four-byte version field.
  for (const [percent, gain] of gains) {
    const scene = `ptech_soundmixer_rain_${percent}`;
    const patch = `${scene}_patch`;
    for (const [name, data] of [[patch, rainPatch(gain)], [scene, rainScene(patch)]]) {
      records.push({ hash: joaat(name), offset: dataSize, data });
      dataSize += data.length;
    }
  }

  // REL header, data, empty name table, hash index, empty hash and pack tables.
  const result = new Uint8Array(8 + dataSize + 12 + records.length * 12 + 8);
  const view = new DataView(result.buffer);
  view.setUint32(0, REL_TYPE_DYNAMIX, true);
  view.setUint32(4, dataSize, true);
  for (const { offset, data } of records) result.set(data, 8 + offset);

  let cursor = 8 + dataSize;
  view.setUint32(cursor, 4, true);
  view.setUint32(cursor + 8, records.length, true);
  cursor += 12;
  const indexOrder = hash => ((hash >>> 8) | (hash << 24)) >>> 0;
  records.sort((a, b) => indexOrder(a.hash) - indexOrder(b.hash));
  for (const { hash, offset, data } of records) {
    view.setUint32(cursor, hash, true);
    view.setUint32(cursor + 4, offset, true);
    view.setUint32(cursor + 8, data.length, true);
    cursor += 12;
  }
  return result;
}

if (require.main === module) {
  const output = path.join(__dirname, 'audioconfig', 'ptech_rain_probe.dat15.rel');
  fs.mkdirSync(path.dirname(output), { recursive: true });
  fs.writeFileSync(output, buildRainProbe());
  console.log(output);
}

module.exports = { buildRainProbe };
