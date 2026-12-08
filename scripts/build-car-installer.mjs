import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { chmodSync, readFileSync, writeFileSync } from 'node:fs';

const [decoder] = process.argv.slice(2);
assert(decoder, 'Usage: node scripts/build-car-installer.mjs path/to/linux-arm64/upx');
const upx = readFileSync(decoder);
const sha256 = contents => createHash('sha256').update(contents).digest('hex');
assert.equal(sha256(upx), 'd07ae3136e54eb25c5681e78a3bc206d7858570338dec8e741149f983663b7de');
assert.equal(upx.readUInt16LE(18), 183);

function readTemplate(name) {
  return readFileSync(new URL(name, import.meta.url), 'utf8').replaceAll('\r\n', '\n');
}

const prelude = readTemplate('./verify-run.sh.in').trimEnd();
const digestPlaceholder = `# SHA256: ${'0'.repeat(64)}\n`;
assert.equal(prelude.split('\n')[1] + '\n', digestPlaceholder);

function writeProgram(name, script) {
  assert(script.startsWith('#!/bin/sh\n'));
  const unsigned = `${prelude}\n\n${script.slice('#!/bin/sh\n'.length)}`;
  const contents = unsigned.replace(digestPlaceholder, `# SHA256: ${sha256(unsigned)}\n`);
  const file = new URL(`../${name}`, import.meta.url);
  writeFileSync(file, contents, { mode: 0o755 });
  chmodSync(file, 0o755);
  return `${sha256(contents)}  ${name}`;
}

const template = readTemplate('./install-fix.sh.in');
const payload = upx.toString('base64').match(/.{1,76}/g).join('\n');
assert.equal(template.split('@@UPX_PAYLOAD@@').length, 2);
const checksums = [
  writeProgram('install-fix.run', template.replace('@@UPX_PAYLOAD@@', payload)),
  writeProgram('restore-stock.run', readTemplate('./restore-stock.sh.in')),
];
writeFileSync(new URL('../SHA256SUMS', import.meta.url), `${checksums.join('\n')}\n`);
