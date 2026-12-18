import assert from 'node:assert/strict'
import test from 'node:test'

import lock from '../package-lock.json' with { type: 'json' }

test('locked Vite includes the fix for GHSA-p4f5-76q4-ffq7', () => {
  const { version } = lock.packages['node_modules/vite']
  const [major, minor, patch] = version.split('.').map(Number)
  assert.ok(major > 8 || (major === 8 && (minor > 3 || (minor === 3 && patch >= 7))),
    `Expected Vite 8.3.7 or newer, got ${version}`)
})
