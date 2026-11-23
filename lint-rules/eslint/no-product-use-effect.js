"use strict";

const DEFAULT_ALLOWED_PATHS = ["/primitives/", "/hooks/primitives/"];

function normalizePath(filename) {
  return String(filename || "").replace(/\\/g, "/");
}

function isAllowedPath(filename, allowedPaths) {
  const normalized = normalizePath(filename);
  return allowedPaths.some((segment) => normalized.includes(segment));
}

function isUseEffectCall(node, effectAliases, reactNamespaces) {
  const { callee } = node;
  if (!callee) {
    return false;
  }
  if (callee.type === "Identifier" && effectAliases.has(callee.name)) {
    return true;
  }
  if (
    callee.type === "MemberExpression" &&
    callee.object &&
    callee.object.type === "Identifier" &&
    reactNamespaces.has(callee.object.name)
  ) {
    if (!callee.computed && callee.property && callee.property.type === "Identifier") {
      return callee.property.name === "useEffect";
    }
    if (callee.computed && callee.property && callee.property.type === "Literal") {
      return callee.property.value === "useEffect";
    }
  }
  return false;
}

module.exports = {
  meta: {
    type: "problem",
    docs: {
      description:
        "Disallow direct useEffect calls in product code outside approved primitive hooks.",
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
      bannedUseEffect:
        "Direct useEffect() is banned in product code. Root cause: ad-hoc effects in components create cascading renders, stale closures, race conditions, and hidden state synchronization bugs. Fix: derive values during render, handle side effects in event handlers, use your data-fetching/subscription library, or encapsulate external-system synchronization inside an approved primitive path ({{allowed}}).",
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

    const effectAliases = new Set(["useEffect"]);
    const reactNamespaces = new Set(["React"]);

    return {
      ImportDeclaration(node) {
        if (!node.source || node.source.value !== "react" || !Array.isArray(node.specifiers)) {
          return;
        }
        for (const spec of node.specifiers) {
          if (
            spec.type === "ImportSpecifier" &&
            spec.imported &&
            spec.imported.name === "useEffect" &&
            spec.local &&
            spec.local.name
          ) {
            effectAliases.add(spec.local.name);
          } else if (
            (spec.type === "ImportNamespaceSpecifier" || spec.type === "ImportDefaultSpecifier") &&
            spec.local &&
            spec.local.name
          ) {
            reactNamespaces.add(spec.local.name);
          }
        }
      },
      CallExpression(node) {
        if (isUseEffectCall(node, effectAliases, reactNamespaces)) {
          context.report({
            node,
            messageId: "bannedUseEffect",
            data: {
              allowed: allowedPaths.join(", "),
            },
          });
        }
      },
    };
  },
};
