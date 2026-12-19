'use strict';

const fs = require('node:fs');
const path = require('node:path');
const { inflateRawSync } = require('node:zlib');

// GTA V RSC7 Meta layouts. YMAP entity pointers reference Meta data blocks.
// Format reference: CodeWalker.Core/GameFiles/MetaTypes (Meta, CMapData, CEntityDef).
const mapData = 3545841574;
const entityDef = 3461354627;
const mloInstance = 164374718;
const maxFileBytes = 2 * 1024 * 1024;
const maxLocations = 256;

function coordinates(buffer, offset) {
  const x = buffer.readFloatLE(offset);
  const y = buffer.readFloatLE(offset + 4);
  const z = buffer.readFloatLE(offset + 8);
  return validPosition({ x, y, z }) ? { x, y, z } : null;
}

function validPosition(point) {
  return point && [point.x, point.y, point.z].every(value =>
    Number.isFinite(value) && Math.abs(value) <= 100000)
    && (point.x !== 0 || point.y !== 0 || point.z !== 0);
}

function readYmap(file) {
  if (file.length < 16 || file.toString('ascii', 0, 4) !== 'RSC7') return null;
  const data = inflateRawSync(file.subarray(16), { maxOutputLength: 8 * 1024 * 1024 });
  if (data.length < 0x70 || data.readUInt32LE(0x10) !== 0x50524430) return null;

  function systemOffset(offset, length) {
    const address = data.readUInt32LE(offset) - 0x50000000;
    if (data.readUInt32LE(offset + 4) !== 0 || address < 0 || address + length > data.length) {
      throw new Error('Invalid system pointer');
    }
    return address;
  }

  const count = data.readUInt16LE(0x4c);
  const table = systemOffset(0x30, count * 16);
  const blocks = Array.from({ length: count }, (_, index) => {
    const entry = table + index * 16;
    return { type: data.readUInt32LE(entry), length: data.readUInt32LE(entry + 4), pointer: entry + 8 };
  });
  const map = blocks[data.readUInt32LE(0x1c) - 1];
  if (map?.type !== mapData || map.length < 112) return null;
  const root = systemOffset(map.pointer, map.length);
  const entities = data.readUInt16LE(root + 104);
  const interiors = [];
  if (entities === 0) return { interiors };

  function readMetaPointer(offset, length) {
    // 12-bit one-based block index, followed by a 20-bit byte offset.
    const pointer = data.readUInt32LE(offset);
    const block = blocks[(pointer & 0xfff) - 1];
    const relative = pointer >>> 12;
    if (!block || relative + length > block.length) throw new Error('Invalid Meta pointer');
    return { type: block.type, offset: systemOffset(block.pointer, block.length) + relative };
  }

  const array = readMetaPointer(root + 96, entities * 8);
  const placements = [];
  for (let index = 0; index < entities; index++) {
    const pointer = array.offset + index * 8;
    if (data.readUInt32LE(pointer) === 0) continue;
    const entry = readMetaPointer(pointer, 1);
    if (entry.type !== mloInstance && entry.type !== entityDef) continue;
    const full = readMetaPointer(pointer, 88);
    const position = coordinates(data, full.offset + 32);
    if (!position) continue;
    if (entry.type === mloInstance) interiors.push(position);
    else if ([0, 5].includes(data.readUInt32LE(full.offset + 84))) placements.push(position);
  }

  // For edits to existing maps, use a real HD placement near the map's centre.
  const min = coordinates(data, root + 64);
  const max = coordinates(data, root + 80);
  if (interiors.length || !placements.length || !min || !max ||
    Math.hypot(max.x - min.x, max.y - min.y) > 250) return { interiors };
  const x = (min.x + max.x) / 2;
  const y = (min.y + max.y) / 2;
  const z = (min.z + max.z) / 2;
  const distance = point => Math.hypot(point.x - x, point.y - y, point.z - z);
  const nearby = placements.reduce((best, point) => distance(point) < distance(best) ? point : best);
  return { interiors, nearby };
}

function scanMapLocations(root) {
  const maps = [];
  const stream = path.join(root, 'stream');
  const pending = [stream];
  let scanned = 0;
  let incomplete = false;
  while (pending.length && scanned < 4096 && maps.length < 512) {
    const directory = pending.pop();
    let entries;
    try {
      entries = fs.readdirSync(directory, { withFileTypes: true });
    } catch (error) {
      if (error.code !== 'ENOENT' || directory !== stream) incomplete = true;
      continue;
    }
    for (const entry of entries) {
      if (++scanned > 4096 || maps.length >= 512) {
        incomplete = true;
        break;
      }
      const file = path.join(directory, entry.name);
      if (entry.isDirectory()) pending.push(file);
      else if (entry.isFile() && /\.ymap$/i.test(entry.name)) maps.push(file);
    }
  }
  if (pending.length) incomplete = true;

  const points = [];
  let unreadable = 0;
  let totalBytes = 0;
  for (const file of maps.sort()) {
    const label = path.relative(stream, file).replace(/\\/g, '/').replace(/\.ymap$/i, '');
    try {
      const size = fs.statSync(file).size;
      totalBytes += size;
      if (totalBytes > 16 * 1024 * 1024) {
        incomplete = true;
        break;
      }
      const result = size > 0 && size <= maxFileBytes && readYmap(fs.readFileSync(file));
      if (!result) {
        unreadable++;
        continue;
      }
      result.interiors.forEach((point, index) => points.push({
        ...point, label: result.interiors.length > 1 ? label + ' #' + (index + 1) : label, kind: 'interior'
      }));
      if (result.nearby) points.push({ ...result.nearby, label, kind: 'nearby' });
    } catch {
      unreadable++;
    }
  }
  const interiors = points.filter(point => point.kind === 'interior');
  const locations = [];
  for (const point of points) {
    // Exterior dressing for the same interior would repeat its location.
    if (point.kind === 'nearby' && interiors.some(other => Math.hypot(point.x - other.x, point.y - other.y) < 35)) continue;
    if (locations.length >= maxLocations) {
      incomplete = true;
      break;
    }
    const radius = point.kind === 'interior' ? 0.25 : 20;
    if (locations.some(other => Math.hypot(point.x - other.x, point.y - other.y, point.z - other.z) < radius)) continue;
    locations.push(point);
  }
  return { foundMap: maps.length > 0, locations, unreadable, incomplete };
}

if (typeof GetCurrentResourceName === 'function') {
  const cache = new Map();
  global.exports('ScanMapLocations', (name, refresh) => {
    if (!/^[\w.-]{1,128}$/.test(name)) return '{}';
    if (refresh === true) cache.delete(name);
    if (!cache.has(name)) {
      const root = GetResourcePath(name);
      if (!root) return '{}';
      cache.set(name, JSON.stringify(scanMapLocations(root)));
    }
    return cache.get(name);
  });
  global.exports('ClearMapLocations', () => cache.clear());
} else {
  module.exports = { scanMapLocations };
}
