function parsePrice(raw) {
  if (typeof raw !== "string") {
    throw new TypeError("Price must be a string");
  }
  const cleaned = raw.trim().replace(/^\$/, "");
  const value = Number(cleaned);
  if (Number.isNaN(value) || value < 0) {
    throw new Error(`Invalid price: ${raw}`);
  }
  return value;
}

module.exports = { parsePrice };
