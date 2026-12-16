const fs = require('node:fs');
const path = require('node:path');

const ptech = path.resolve(__dirname, '../..');
const consumers = [
  [path.join(ptech, '[nexory]/ptech_nexory_keyconfig'), 'main/ui'],
  [path.join(ptech, '[nexory]/ptech_nexory_resource_manager'), 'web'],
  [path.join(ptech, '[nexory]/ptech_nexory_soundmixer'), 'web'],
  [path.join(ptech, '[pokit]/ptech_pokit_core'), 'lib/ox_inventory/web/build/assets'],
];
const files = ['ptech_theme.lua', 'ptech-theme.js', 'ptech-ui.css'];
const args = process.argv.slice(2);
const check = args[0] === '--check';
if (check) args.shift();
if (args.length !== 0 && args.length !== 2) {
  throw new Error('Usage: node sync-ui.cjs [--check] [resource-directory assets-relative-directory]');
}

const sources = files.map(file => fs.readFileSync(path.join(__dirname, 'ui', file)));
const targets = args.length === 2 ? [args] : consumers;
for (const [resource, assets] of targets) {
  const root = path.resolve(resource);
  const assetPath = path.join(root, assets);
  const destinations = files.map(file => path.join(file.endsWith('.lua') ? root : assetPath, file));
  for (const [index, destination] of destinations.entries()) {
    if (check) {
      if (!fs.existsSync(destination) || !fs.readFileSync(destination).equals(sources[index])) {
        console.error('Theme UI file is out of sync: ' + destination);
        process.exitCode = 1;
      }
    } else if (!fs.existsSync(destination) || !fs.readFileSync(destination).equals(sources[index])) {
      fs.writeFileSync(destination, sources[index]);
    }
  }
}
