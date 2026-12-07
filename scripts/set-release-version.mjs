import { readFileSync, writeFileSync } from 'node:fs';

const version = process.argv[2];
if (!version || !/^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)(-[0-9A-Za-z-]+(\.[0-9A-Za-z-]+)*)?$/.test(version)) {
  throw new Error(`Expected a semantic version without the leading v, received: ${version ?? ''}`);
}

function updateJson(path, update) {
  const value = JSON.parse(readFileSync(path, 'utf8'));
  update(value);
  writeFileSync(path, `${JSON.stringify(value, null, 2)}\n`);
}

updateJson('apps/desktop/package.json', file => { file.version = version; });
updateJson('apps/desktop/package-lock.json', file => {
  file.version = version;
  file.packages[''].version = version;
});
updateJson('apps/desktop/src-tauri/tauri.conf.json', file => { file.version = version; });

const cargoPath = 'apps/desktop/src-tauri/Cargo.toml';
const cargo = readFileSync(cargoPath, 'utf8');
const updatedCargo = cargo.replace(/(^\[package\][\s\S]*?^version\s*=\s*)"[^"]+"/m, `$1"${version}"`);
if (updatedCargo === cargo) throw new Error(`Could not update package version in ${cargoPath}`);
writeFileSync(cargoPath, updatedCargo);
