"use strict";

const APPROVED_PREFIX_RE = /^(?:INVARIANT|SECURITY|SAFETY):\s*\S+/;
const APPROVED_TODO_RE = /^TODO\(#[0-9A-Za-z_-]+\):\s*\S+/;
const ESLINT_DIRECTIVE_RE = /^eslint-disable(?:-next-line|-line)?\b/;
const REASON_RE = /-- reason:\s*\S+/;

function isApprovedComment(comment, allowJSDoc) {
  if (comment.type === "Shebang") {
    return true;
  }

  const rawValue = typeof comment.value === "string" ? comment.value : "";

  if (
    allowJSDoc &&
    comment.type === "Block" &&
    rawValue.startsWith("*") &&
    !rawValue.startsWith("**")
  ) {
    return true;
  }

  const trimmed = rawValue.trim();

  if (APPROVED_PREFIX_RE.test(trimmed)) {
    return true;
  }

  if (APPROVED_TODO_RE.test(trimmed)) {
    return true;
  }

  if (ESLINT_DIRECTIVE_RE.test(trimmed)) {
    return REASON_RE.test(trimmed);
  }

  return false;
}

module.exports = {
  meta: {
    type: "problem",
    docs: {
      description:
        "Ban explanatory and workaround comments; allow only INVARIANT, SECURITY, SAFETY, TODO(#id), reasoned eslint-disable directives, and optional JSDoc.",
    },
    schema: [
      {
        type: "object",
        properties: {
          allowJSDoc: { type: "boolean" },
        },
        additionalProperties: false,
      },
    ],
    messages: {
      slopComment:
        "Disallowed comment detected. Root cause: narrative and workaround comments drift out of sync with code, clutter diffs, and mask unclear naming or missing invariants. Fix: delete the comment and make the code self-evident via clear names and types; if the comment records a real constraint, prefix it with INVARIANT:, SECURITY:, SAFETY:, or TODO(#id): (or append '-- reason: <why>' to an unavoidable eslint-disable directive).",
    },
  },

  create(context) {
    const options = (context.options && context.options[0]) || {};
    const allowJSDoc = options.allowJSDoc !== false;
    const sourceCode =
      context.sourceCode ||
      (typeof context.getSourceCode === "function" ? context.getSourceCode() : null);

    return {
      Program() {
        if (!sourceCode || typeof sourceCode.getAllComments !== "function") {
          return;
        }
        const comments = sourceCode.getAllComments();
        for (const comment of comments) {
          if (!isApprovedComment(comment, allowJSDoc)) {
            context.report({
              loc: comment.loc,
              node: comment.loc ? undefined : comment,
              messageId: "slopComment",
            });
          }
        }
      },
    };
  },
};
