"use strict";

// The part of a page that `JsonApi` uses. `Headers` and `Response` are the ones of
// Node. Each request is printed, and the answers are fixed.
const answers = {
  "GET /projects.json?search=a%26b%20c": [200, '{"projects":[],"total":7,"counts":{}}'],
  "GET /projects/4": [404, '{"errors":["gone"]}'],
  "POST /orders": [201, '{"count":2}'],
  "POST /orders/many": [200, '{"skus":["K1","K2"]}'],
  "POST /orders/rename": [200, '{"name":"Ada"}'],
  "DELETE /projects/a%2Fb": [200, ""],
  "DELETE /projects/5": [204, null],
};

global.window = {
  console,
  document: { querySelector: (selector) => (selector === "meta[name=csrf-token]" ? { getAttribute: () => "the token" } : null) },
  fetch: async (path, { method, headers, body }) => {
    const names = [...headers].map(([name, value]) => `${name}: ${value}`).join(", ");
    console.log(`${method} ${path} [${names}]${body ? ` ${body}` : ""}`);
    const [status, text] = answers[`${method} ${path}`];
    return new Response(text, { status });
  },
};
