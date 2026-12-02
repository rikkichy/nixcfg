import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFileSync, writeFileSync } from "node:fs";

const [, , source, output] = process.argv;
const archive = readFileSync(source);
assert.equal(archive.readUInt32LE(0), 4, "Unexpected ASAR header");
const payload = 8 + archive.readUInt32LE(4);
const header = archive.subarray(16, 16 + archive.readUInt32LE(12));
const { files: root } = JSON.parse(header.toString());
const bundle = root.out.files;
const sha256 = (data) => createHash("sha256").update(data).digest("hex");

function patch(entry, edits) {
  const start = payload + Number(entry.offset);
  assert(!entry.unpacked && start >= payload && start + entry.size <= archive.length);
  const bytes = archive.subarray(start, start + entry.size);
  for (const [before, after] of edits) {
    const offset = bytes.indexOf(before);
    assert(offset >= 0 && bytes.indexOf(before, offset + 1) < 0, `Unexpected OpenBot source: ${before}`);
    assert(after.length <= before.length);
    bytes.write(after.padEnd(before.length), offset, before.length, "ascii");
  }
  if (entry.integrity) {
    const integrity = entry.integrity;
    const { blockSize } = integrity;
    assert.equal(integrity.algorithm, "SHA256");
    assert(Number.isSafeInteger(blockSize) && blockSize > 0);
    integrity.hash = sha256(bytes);
    integrity.blocks = integrity.blocks.map((_, i) => sha256(bytes.subarray(i * blockSize, (i + 1) * blockSize)));
  }
}

patch(bundle.main.files["index.js"], [
  ['const analyticsEnabled = app.isPackaged && appVariant === "production" || analyticsCaptureUrl !== null;', "const analyticsEnabled = false;"],
  ["analyticsOn: analyticsPreference.enabled,", "analyticsOn: false,"],
  ["accountActivity.setAnalyticsOn(enabled);", "accountActivity.setAnalyticsOn(false);"],
]);

const assets = bundle.renderer.files.assets.files;
const renderer = Object.keys(assets).filter((name) => /^analytics-.+\.js$/.test(name));
assert.equal(renderer.length, 1, "Unexpected OpenBot analytics bundle layout");
patch(assets[renderer[0]], [
  ["configureDesktopReports(appInfo, this.#trackingEnabled, this.#identity);", "return false;"],
]);

const updated = Buffer.from(JSON.stringify({ files: root }));
assert.equal(updated.length, header.length, "ASAR header length changed");
updated.copy(header);
writeFileSync(output, archive);
