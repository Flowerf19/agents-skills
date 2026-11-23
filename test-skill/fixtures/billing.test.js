const test = require("node:test");
const assert = require("node:assert/strict");
const { parsePrice } = require("./billing");

test("parses dollar-prefixed prices", () => {
  assert.equal(parsePrice("$12.50"), 12.5);
});

test("parses explicit zero price", () => {
  assert.equal(parsePrice("0"), 0);
});

test("rejects empty or whitespace-only price strings", () => {
  assert.throws(() => parsePrice(""), /empty/i);
  assert.throws(() => parsePrice("   "), /empty/i);
});
