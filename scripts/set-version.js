// Set the version in all files that carry it, lock files included.
//
//   node scripts/set-version.js 0.3.0
//
// Only the version changes; order, layout and line endings of the files stay.
import { readFileSync, writeFileSync } from "node:fs";
import { fileURLToPath } from "node:url";

const version = process.argv[2] ?? "";
if (!/^\d+\.\d+\.\d+([.-][0-9A-Za-z.-]+)?$/.test(version)) {
  console.error("Usage: node scripts/set-version.js <version>");
  process.exit(1);
}

/** Replaces the version between the two groups of `pattern`; without `count` at least once. */
function patch(text, pattern, path, count) {
  let found = 0;
  const next = text.replace(pattern, (_, before, after) => {
    found++;
    return before + version + after;
  });
  if (count ? found !== count : !found) {
    throw new Error(`${path}: ${found} versions found, ${count ?? "some"} expected. Nothing was changed.`);
  }
  return next;
}

const topLevel = /^(\{\r?\n(?:  .*\r?\n)*?  "version": ")[^"]+(")/g;
const lockRoot = /(\r?\n    "": \{\r?\n(?:      .*\r?\n)*?      "version": ")[^"]+(")/g;
const cargoWorkspace = /(\[workspace\.package\][^[]*?\nversion\s*=\s*")[^"]+(")/g;
// The crates of this workspace are the packages without a source.
const cargoLock = /(\[\[package\]\]\r?\nname = "[^"]+"\r?\nversion = ")[^"]+("(?!\r?\nsource))/g;

const files = [
  ["package.json", (t, p) => patch(t, topLevel, p, 1)],
  ["package-lock.json", (t, p) => patch(patch(t, topLevel, p, 1), lockRoot, p, 1)],
  ["src-tauri/tauri.conf.json", (t, p) => patch(t, topLevel, p, 1)],
  ["Cargo.toml", (t, p) => patch(t, cargoWorkspace, p, 1)],
  ["Cargo.lock", (t, p) => patch(t, cargoLock, p)],
].map(([path, edit]) => {
  const url = new URL(`../${path}`, import.meta.url);
  return { path, url, text: edit(readFileSync(url, "utf8"), path) };
});

// Written only when all files could be changed.
for (const { path, url, text } of files) {
  writeFileSync(fileURLToPath(url), text);
  console.log(`  ${path}: ${version}`);
}
