import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { readFileSync, writeFileSync } from 'node:fs';

const [originalPath = 'MXNavi-3001.unpacked', repairedPath = 'MXNavi-3001-faw.unpacked', ...extra] = process.argv.slice(2);
assert.equal(extra.length, 0, '用法 node scripts/build-faw-popup-repair.mjs [原厂解包文件] [输出文件]');
const original = readFileSync(originalPath);
const sha256 = (bytes) => createHash('sha256').update(bytes).digest('hex');
assert.equal(sha256(original), 'c8131447c127b73fcb5dfd519cf8b23a2f5fd569d0c349ec3c2fad04a7fbabb6', '原厂解包文件的 SHA-256 与本教程适用版本不符');
assert.equal(original.subarray(0, 6).toString('hex'), '7f454c460201');
assert.equal(original.readUInt16LE(18), 183);

const handler = 0x789e70;
const check = handler + 0x13c;
const continuePopup = handler + 0x3c0;
const expected = [0x7100101f, 0x54001400, 0xb00005c4, 0x910fa084, 0x91030084];
assert.deepEqual(expected.map((_, index) => original.readUInt32LE(check + index * 4)), expected);

function equalBranch(from, to) {
  const delta = (to - from) / 4;
  assert(Number.isInteger(delta) && delta >= -0x40000 && delta < 0x40000);
  return (0x54000000 | ((delta & 0x7ffff) << 5)) >>> 0;
}

// AND W0, W0, #0xfffffffe; compare 4; continue the stock popup path.
// The rejected-source log remains intact by folding its two X4 additions.
assert.equal((check + 8) >>> 12, (check + 12) >>> 12);
assert.equal(equalBranch(check + 4, continuePopup), expected[1]);
const replacement = [
  0x121f7800,
  expected[0],
  equalBranch(check + 8, continuePopup),
  expected[2],
  (0x91000084 | ((1000 + 192) << 10)) >>> 0,
];
const repaired = Buffer.from(original);
for (const [index, instruction] of replacement.entries()) repaired.writeUInt32LE(instruction, check + index * 4);

assert.deepEqual(repaired.subarray(0, check), original.subarray(0, check));
assert.deepEqual(repaired.subarray(check + 20), original.subarray(check + 20));
const andInstruction = repaired.readUInt32LE(check);
const rotation = andInstruction >>> 16 & 31;
const ones = (andInstruction >>> 10 & 31) + 1;
const mask = ((2 ** ones - 1) >>> rotation | (2 ** ones - 1) << (32 - rotation)) >>> 0;
const compareValue = repaired.readUInt32LE(check + 4) >>> 10 & 0xfff;
assert.equal(mask, 0xfffffffe);
assert.equal(compareValue, 4);
for (const manufacturer of [...Array(12).keys(), 0xffffffff]) {
  assert.equal((manufacturer & mask) === compareValue, manufacturer === 4 || manufacturer === 5);
}
const redirectedBranch = repaired.readUInt32LE(check + 8);
assert.equal(check + 8 + (((redirectedBranch >>> 5 & 0x7ffff) << 13) >> 13) * 4, continuePopup);
const repairedHash = sha256(repaired);
assert.equal(repairedHash, '5ca5566dc3eb0231aa8c97970534ebcf515506fe6a0427ff4b43a7bf66b9ecfc');
writeFileSync(repairedPath, repaired, { flag: 'wx' });
console.log(JSON.stringify({ repairedPath, sha256: repairedHash, bytes: repaired.length, acceptedManufacturers: [4, 5] }));
