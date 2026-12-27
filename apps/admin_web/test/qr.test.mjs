import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import test from 'node:test';

import { qrMatrix } from '../assets/qr.js';

const text = (matrix) => matrix.map((row) => row.map((dark) => (dark ? '#' : '.')).join('')).join('\n');
const hash = (matrix) => createHash('sha256').update(text(matrix)).digest('hex').slice(0, 16);

// The encoder was checked by reading its codes back with an independent decoder
// (jsQR), for lengths of every version from 1 to 15. These hashes hold on to
// that result without a dependency.
const GOLDEN = {
  a: [21, '0b2a5ded825360b8'],
  'otpauth://totp/Cotton%20Admin:owner?secret=JBSWY3DPEHPK3PXPJBSWY3DPEHPK3PXP&issuer=Cotton%20Admin&algorithm=SHA1&digits=6&period=30': [49, 'b37f704542ff196e'],
  [`${'long€ '.repeat(50)}`]: [77, 'd583be03fb3d3ecf'],
};

for (const [input, [size, expected]] of Object.entries(GOLDEN)) {
  test(`encodes ${input.length} characters`, () => {
    const matrix = qrMatrix(input);
    assert.equal(matrix.length, size);
    assert.equal(hash(matrix), expected);
  });
}

test('refuses text that does not fit', () => {
  assert.throws(() => qrMatrix('x'.repeat(413)), RangeError);
});
