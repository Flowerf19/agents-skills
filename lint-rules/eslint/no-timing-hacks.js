"use strict";

const DEFAULT_ALLOWED_PATHS = ["/primitives/", "/timers/"];
const BANNED_TIMERS = new Set(["setTimeout", "setInterval", "requestAnimationFrame"]);
const GLOBAL_RECEIVERS = new Set(["window", "globalThis", "self"]);

function normalizePath(filename) {
  return String(filename || "").replace(/\\/g, "/");
}

function isAllowedPath(filename, allowedPaths) {
  const normalized = normalizePath(filename);
  return allowedPaths.some((segment) => normalized.includes(segment));
}

function getBannedTimerName(node) {
  const { callee } = node;
  if (!callee) {
    return null;
  }
  if (callee.type === "Identifier" && BANNED_TIMERS.has(callee.name)) {
    return callee.name;
  }
  if (
    callee.type === "MemberExpression" &&
    callee.object &&
    callee.object.type === "Identifier" &&
    GLOBAL_RECEIVERS.has(callee.object.name)
  ) {
    if (
      !callee.computed &&
      callee.property &&
      callee.property.type === "Identifier" &&
      BANNED_TIMERS.has(callee.property.name)
    ) {
      return `${callee.object.name}.${callee.property.name}`;
    }
    if (
      callee.computed &&
      callee.property &&
      callee.property.type === "Literal" &&
      typeof callee.property.value === "string" &&
      BANNED_TIMERS.has(callee.property.value)
    ) {
      return `${callee.object.name}.${callee.property.value}`;
    }
  }
  return null;
}

module.exports = {
  meta: {
    type: "problem",
    docs: {
      description:
        "Disallow raw setTimeout, setInterval, and requestAnimationFrame outside approved timer/primitive modules.",
    },
    schema: [
      {
        type: "object",
        properties: {
          allowedPaths: {
            type: "array",
            items: { type: "string" },
          },
        },
        additionalProperties: false,
      },
    ],
    messages: {
      bannedTimingHack:
        "Raw {{name}}() is banned in product code. Root cause: arbitrary delays and frame hacks mask race conditions, leak timers across unmounts/cancellations, and create flaky tests. Fix: await the real promise, DOM/state event, or AbortSignal instead; if scheduling is genuinely required, place it inside an approved module ({{allowed}}) with deterministic cleanup.",
    },
  },

  create(context) {
    const options = (context.options && context.options[0]) || {};
    const allowedPaths =
      Array.isArray(options.allowedPaths) && options.allowedPaths.length > 0
        ? options.allowedPaths
        : DEFAULT_ALLOWED_PATHS;
    const filename =
      typeof context.filename === "string"
        ? context.filename
        : typeof context.getFilename === "function"
          ? context.getFilename()
          : "";

    if (isAllowedPath(filename, allowedPaths)) {
      return {};
    }

    return {
      CallExpression(node) {
        const timerName = getBannedTimerName(node);
        if (timerName) {
          context.report({
            node,
            messageId: "bannedTimingHack",
            data: {
              name: timerName,
              allowed: allowedPaths.join(", "),
            },
          });
        }
      },
    };
  },
};
