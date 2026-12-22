// Operator trees for the grouping check of HHX template expressions
// (haxe_ruby-5ef1.58, scripts/ci/component-smoke.js).
//
// A context is an expression with one hole. Every tree is a chain of contexts
// around a leaf, so a chain of two puts each operator into each operand place
// of each other operator. The generator writes the same Haxe text into a view
// and into a class for the Haxe interpreter, and the check compares the values.
//
// Some operators have a Ruby result that differs from Haxe for reasons that are
// not grouping: `/`, `%`, `>>>` (haxe_ruby-5ef1.59), and shifts outside 32 bits.
// A tree with one of them is compared with `ruby`, the same tree in Ruby with
// parentheses around every operand. Give such an operator the interpreter as
// its oracle (`plain: true`) when its value in a view is fixed.

const BOOLS = ["a", "b", "c", "d"];
const INTS = ["i", "j", "k", "l"];

/**
 * The contexts. `x` and `y` are the sibling operands, which differ at each
 * depth. Without `all`, one or two operators stand for each precedence level.
 */
function contexts(all) {
  const out = [];
  const pick = (few, more) => (all ? few.concat(more) : few);
  const add = (hole, type, haxe, ruby, plain = true) => out.push({ hole, type, haxe, ruby, plain });
  const binary = (hole, type, op, { rubyOp = op, plain = true } = {}) => {
    const sibling = hole === "Bool" ? "x" : "m";
    add(hole, type, (h, v) => `${h} ${op} ${v[sibling]}`, (h, v) => `${h} ${rubyOp} ${v[sibling]}`, plain);
    add(hole, type, (h, v) => `${v[sibling]} ${op} ${h}`, (h, v) => `${v[sibling]} ${rubyOp} ${h}`, plain);
  };
  for (const op of pick(["&&", "||", "=="], ["!="])) binary("Bool", "Bool", op);
  for (const op of pick(["+", "-", "*", "&", "|"], ["^"])) binary("Int", "Int", op);
  for (const op of pick(["<<", "%"], [">>"])) binary("Int", "Int", op, { plain: false });
  if (all) binary("Int", "Int", ">>>", { rubyOp: ">>", plain: false });
  binary("Int", "Float", "/", { plain: false });
  for (const op of pick(["-", "/"], ["+", "*"])) binary("Float", "Float", op, { plain: false });
  for (const op of pick(["<", "=="], ["<=", ">", ">=", "!="])) binary("Int", "Bool", op);
  for (const op of ["<", "=="]) binary("Float", "Bool", op, { plain: false });
  add("Bool", "Bool", (h) => `!${h}`, (h) => `!${h}`);
  add("Int", "Int", (h) => `-${h}`, (h) => `-${h}`);
  add("Int", "Int", (h) => `~${h}`, (h) => `~${h}`);
  add("Float", "Float", (h) => `-${h}`, (h) => `-${h}`, false);

  // A conditional operator as an operand, and each of its three places.
  for (const [type, one, two] of [["Bool", "x", "y"], ["Int", "m", "n"]]) {
    add("Bool", type, (h, v) => `${h} ? ${v[one]} : ${v[two]}`, (h, v) => `${h} ? ${v[one]} : ${v[two]}`);
    add(type, type, (h, v) => `${v.x} ? ${h} : ${v[two]}`, (h, v) => `${v.x} ? ${h} : ${v[two]}`);
    add(type, type, (h, v) => `${v.x} ? ${v[two]} : ${h}`, (h, v) => `${v.x} ? ${v[two]} : ${h}`);
  }

  // Trees with no source parentheses: view-local helpers, Haxe inline functions, and abstract operators.
  add("Bool", "Bool", (h) => `hidden(${h})`, (h) => `!${h}`);
  add("Bool", "Bool", (h, v) => `both(${v.x}, ${h})`, (h, v) => `${v.x} && ${h}`);
  add("Int", "Int", (h, v) => `minus(${v.m}, ${h})`, (h, v) => `${v.m} - ${h}`);
  add("Bool", "Bool", (h) => `Ops.not(${h})`, (h) => `!${h}`);
  add("Bool", "Bool", (h, v) => `Ops.and(${h}, ${v.x})`, (h, v) => `${h} && ${v.x}`);
  add("Int", "Int", (h, v) => `Ops.sub(${v.m}, ${h})`, (h, v) => `${v.m} - ${h}`);
  add("Int", "Int", (h, v) => `Ops.scale(${h}, ${v.m})`, (h, v) => `${h} * ${v.m}`);
  add("Bool", "Bool", (h, v) => `(new Flag(${h}) * new Flag(${v.x})).on()`, (h, v) => `${h} && ${v.x}`);
  add("Bool", "Bool", (h) => `(!new Flag(${h})).on()`, (h) => `!${h}`);

  // Receivers, arguments, indexes, and text.
  for (const type of ["Bool", "Int"]) {
    add(type, "String", (h) => `Std.string(${h})`, (h) => `${h}.to_s`);
    add(type, "String", (h) => `"<" + ${h} + ">"`, (h) => `"<" + ${h}.to_s + ">"`);
  }
  add("Int", "Int", (h) => `locals.xs[${h} & 3]`, (h) => `xs[${h} & 3]`);
  add("Bool", "Int", (h) => `(${h} ? locals.xs : locals.ys).length`, (h) => `(${h} ? xs : ys).length`);
  add("Bool", "Int", (h) => `(${h} ? locals.xs : locals.ys)[1]`, (h) => `(${h} ? xs : ys)[1]`);
  add("Bool", "String", (h) => `(${h} ? locals.s : locals.t).toUpperCase()`, (h) => `(${h} ? s : t).upcase`);
  add("Bool", "Bool", (h) => `[${h}].contains(true)`, (h) => `[${h}].include?(true)`);
  add("String", "String", (h) => `${h} + locals.s`, (h) => `${h} + s`);
  add("String", "Int", (h) => `(${h} + locals.t).length`, (h) => `(${h} + t).length`);
  add("String", "Bool", (h) => `${h} == locals.s`, (h) => `${h} == s`);
  add("String", "String", (h) => `${h}.toUpperCase()`, (h) => `${h}.upcase`);
  return out;
}

const LEAVES = {
  Bool: { haxe: "locals.a", ruby: "a", plain: true },
  Int: { haxe: "locals.i", ruby: "i", plain: true },
  Float: { haxe: "locals.f", ruby: "f", plain: true },
  String: { haxe: "locals.s", ruby: "s", plain: true },
};

function siblings(depth, prefix) {
  const at = (names, offset) => prefix + names[1 + ((depth + offset) % 3)];
  return { x: at(BOOLS, 0), y: at(BOOLS, 1), m: at(INTS, 0), n: at(INTS, 1) };
}

function wrap(context, inner, depth) {
  return {
    haxe: context.haxe(inner.atom ? inner.haxe : `(${inner.haxe})`, siblings(depth, "locals.")),
    ruby: context.ruby(inner.atom ? inner.ruby : `(${inner.ruby})`, siblings(depth, "")),
    plain: context.plain && inner.plain,
  };
}

// A block of the ordinary compiler, such as an inlined body with a temporary,
// calls a view-local helper on the view class, which has no Ruby file. That is
// a NameError at render time and not a grouping fault, so no tree has it.
const HELPER = /\b(?:hidden|both|minus)\(/;
const INLINED = /\bOps\.|\bnew Flag\(/;

/** Every chain of `depth` contexts, as `{ haxe, ruby, plain }`. */
function chains(depth, { all = false } = {}) {
  const list = contexts(all);
  let level = Object.fromEntries(Object.entries(LEAVES).map(([type, leaf]) => [type, [{ ...leaf, atom: true }]]));
  for (let index = 0; index < depth; index += 1) {
    const next = { Bool: [], Int: [], Float: [], String: [] };
    for (const context of list) {
      for (const inner of level[context.hole]) next[context.type].push(wrap(context, inner, index));
    }
    level = next;
  }
  return Object.values(level).flat().filter(renders);
}

function renders(tree) {
  return !(HELPER.test(tree.haxe) && INLINED.test(tree.haxe));
}

/** `count` trees of up to `depth` levels in which both operands can be operators, from a fixed seed. */
function randomTrees(count, depth, seed) {
  let state = seed;
  const pick = (values) => {
    state = (Math.imul(state, 1103515245) + 12345) >>> 0;
    return values[(state >>> 8) % values.length];
  };
  const list = contexts(true);
  const byType = (type) => list.filter((context) => context.type === type);
  const tree = (type, left) => {
    if (left === 0 || pick([0, 1, 2, 3, 4]) === 0) {
      const name = type === "Bool" ? pick(BOOLS) : type === "Int" ? pick(INTS) : type === "Float" ? "f" : pick(["s", "t"]);
      return { haxe: `locals.${name}`, ruby: name, plain: true };
    }
    const context = pick(byType(type));
    const parts = [tree(context.hole, left - 1)];
    const operands = {};
    for (const [key, operandType] of [["x", "Bool"], ["y", "Bool"], ["m", "Int"], ["n", "Int"]]) operands[key] = tree(operandType, left - 1);
    const used = [];
    const names = (kind) => Object.fromEntries(Object.entries(operands).map(([key, value]) => [key, {
      toString() {
        used.push(value);
        return `(${value[kind]})`;
      },
    }]));
    const haxe = context.haxe(`(${parts[0].haxe})`, names("haxe"));
    const ruby = context.ruby(`(${parts[0].ruby})`, names("ruby"));
    return { haxe, ruby, plain: context.plain && parts.concat(used).every((part) => part.plain) };
  };
  return Array.from({ length: count }, () => tree(pick(["Bool", "Bool", "Int", "String"]), depth)).filter(renders);
}

/** The locals of each render: every Bool combination, with small Ints that tell operand orders apart. */
function environments() {
  return Array.from({ length: 16 }, (_, index) => ({
    a: (index & 1) !== 0,
    b: (index & 2) !== 0,
    c: (index & 4) !== 0,
    d: (index & 8) !== 0,
    i: 1 + ((index * 5) % 7),
    j: 1 + ((index * 3) % 5),
    k: 2 + (index % 3),
    l: 1 + ((index * 7) % 4),
    f: 2.5 + index,
    s: "sa",
    t: "t",
    xs: [3, 1, 2, 5],
    ys: [4, 6],
  }));
}

const VIEW_SIZE = 100;

/** The Haxe source files of the trees, by class name: views of `VIEW_SIZE` trees, and one `Oracle<n>` for each view. */
function sources(trees) {
  const files = [];
  for (let start = 0; start < trees.length; start += VIEW_SIZE) {
    const part = trees.slice(start, start + VIEW_SIZE);
    const index = start / VIEW_SIZE;
    const helpers = [
      "\tstatic function hidden(value:Bool):Bool return !value;",
      "\tstatic function both(first:Bool, second:Bool):Bool return first && second;",
      "\tstatic function minus(first:Int, second:Int):Int return first - second;",
    ];
    files.push({
      path: `views/Trees${index}.hx`,
      text: [
        "package views;",
        "import rails.action_view.HtmlNode;",
        "import support.Ops;",
        "import support.Ops.Flag;",
        "import support.TreeLocals;",
        `@:railsTemplate("grouping/_trees${index}") @:railsTemplateAst("render")`,
        `class Trees${index} {`,
        ...helpers,
        "\tpublic static function render(locals:TreeLocals):HtmlNode {",
        "\t\treturn <div>",
        ...part.map((tree) => `<p>\${${tree.haxe}}</p>`),
        "</div>;",
        "\t}",
        "}",
        "",
      ].join("\n"),
    });
    files.push({
      path: `oracle/Oracle${index}.hx`,
      text: [
        "package oracle;",
        "import support.Ops;",
        "import support.Ops.Flag;",
        "import support.TreeLocals;",
        `class Oracle${index} {`,
        ...helpers,
        "\tpublic static function values(locals:TreeLocals):Array<Null<String>> {",
        "\t\tvar out:Array<Null<String>> = [];",
        ...part.map((tree) => (tree.plain ? `\t\tout.push(Std.string(${tree.haxe}));` : "\t\tout.push(null);")),
        "\t\treturn out;",
        "\t}",
        "}",
        "",
      ].join("\n"),
    });
  }
  const count = files.length / 2;
  const literal = (value) => (Array.isArray(value) ? JSON.stringify(value) : typeof value === "string" ? JSON.stringify(value) : String(value));
  files.push({
    path: "OracleMain.hx",
    text: [
      "class OracleMain {",
      "\tstatic function main():Void {",
      "\t\tvar rows:Array<Array<Null<String>>> = [];",
      `\t\tfor (locals in [${environments().map((env) => `{${Object.entries(env).map(([key, value]) => `${key}: ${literal(value)}`).join(", ")}}`).join(",\n\t\t\t")}]) {`,
      "\t\t\tvar row:Array<Null<String>> = [];",
      ...Array.from({ length: count }, (_, index) => `\t\t\trow = row.concat(oracle.Oracle${index}.values(locals));`),
      "\t\t\trows.push(row);",
      "\t\t}",
      "\t\tSys.println(haxe.Json.stringify(rows));",
      "\t}",
      "}",
      "",
    ].join("\n"),
  });
  return files;
}

module.exports = { chains, environments, randomTrees, sources };
