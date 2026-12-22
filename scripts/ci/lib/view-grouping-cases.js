// Operator trees for the check of HHX template expressions: their grouping
// (haxe_ruby-5ef1.58) and their arithmetic (haxe_ruby-5ef1.59). See
// scripts/ci/component-smoke.js.
//
// A context is an expression with one hole. Every tree is a chain of contexts
// around a leaf, so a chain of two puts each operator into each operand place
// of each other operator. The generator writes the same Haxe text into a view
// and into a class for the Haxe interpreter, and the check compares the values.
//
// The generator also compiles the Haxe text as ordinary Ruby. A view must give
// the value of ordinary code, and ordinary code the value of the interpreter,
// apart from the two rules of docs/profiles.md, "Int Arithmetic": `%` is the
// floor modulo of Ruby in `ruby_first` (`plain: false`), and an Int result
// does not wrap at 32 bits.
//
// `ruby` is the same tree with the Ruby operators that a 1.x view printed, and
// parentheses around every operand. Where its text was right, a view must keep
// that text: `10 / 2` prints `5`, and a Float that was a Float prints `5.0`.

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
    // An Int on the left of a comparison would make Haxe type a conditional on the right as Int.
    const other = (v) => (hole === "Float" ? `(${v.m} : Float)` : v[sibling]);
    add(hole, type, (h, v) => `${h} ${op} ${other(v)}`, (h, v) => `${h} ${rubyOp} ${v[sibling]}`, plain);
    add(hole, type, (h, v) => `${other(v)} ${op} ${h}`, (h, v) => `${v[sibling]} ${rubyOp} ${h}`, plain);
  };
  for (const op of pick(["&&", "||", "=="], ["!="])) binary("Bool", "Bool", op);
  for (const op of pick(["+", "-", "*", "&", "|"], ["^"])) binary("Int", "Int", op);
  for (const op of ["<<", ">>", ">>>"]) binary("Int", "Int", op, { rubyOp: op === ">>>" ? ">>" : op });
  binary("Int", "Int", "%", { plain: false });
  binary("Int", "Float", "/");
  for (const op of pick(["-", "/"], ["+", "*"])) binary("Float", "Float", op);
  for (const op of pick(["<", "=="], ["<=", ">", ">=", "!="])) binary("Int", "Bool", op);
  for (const op of ["<", "=="]) binary("Float", "Bool", op);
  // The two comparisons that a dropped fraction cannot change keep the Ruby `/`.
  for (const op of [">=", "<"]) add("Int", "Bool", (h, v) => `(${h} / 2) ${op} ${v.m}`, (h, v) => `(${h} / 2) ${op} ${v.m}`);
  for (const op of ["<=", ">"]) add("Int", "Bool", (h, v) => `${v.m} ${op} (${h} / 2)`, (h, v) => `${v.m} ${op} (${h} / 2)`);
  // Int32 operators wrap their results.
  add("Int", "Int", (h, v) => `((${h} : haxe.Int32) + ${v.m} : Int)`, (h, v) => `${h} + ${v.m}`);
  add("Bool", "Bool", (h) => `!${h}`, (h) => `!${h}`);
  add("Int", "Int", (h) => `-${h}`, (h) => `-${h}`);
  add("Int", "Int", (h) => `~${h}`, (h) => `~${h}`);
  add("Float", "Float", (h) => `-${h}`, (h) => `-${h}`);
  // A Float result whose Ruby value can be an Integer, and results that are whole again.
  add("Int", "Float", (h, v) => `Math.max(${h}, ${v.m})`, (h, v) => `HxMath.max(${h}, ${v.m})`);
  add("Float", "Float", (h) => `Math.abs(${h})`, (h) => `${h}.abs`);
  add("Float", "Int", (h) => `Math.floor(${h})`, (h) => `${h}.floor`);
  add("Float", "Int", (h) => `Math.round(${h})`, (h) => `(${h} + 0.5).floor`);
  add("Float", "Int", (h) => `Std.int(${h})`, (h) => `${h}.to_i`);

  // A conditional operator as an operand, and each of its three places.
  for (const [type, one, two] of [["Bool", "x", "y"], ["Int", "m", "n"], ["Float", "f", "f"]]) {
    add("Bool", type, (h, v) => `${h} ? ${v[one]} : ${v[two]}`, (h, v) => `${h} ? ${v[one]} : ${v[two]}`);
    add(type, type, (h, v) => `${v.x} ? ${h} : ${v[two]}`, (h, v) => `${v.x} ? ${h} : ${v[two]}`);
    add(type, type, (h, v) => `${v.x} ? ${v[two]} : ${h}`, (h, v) => `${v.x} ? ${v[two]} : ${h}`);
  }

  // Trees with no source parentheses: view-local helpers, Haxe inline functions, and abstract operators.
  add("Bool", "Bool", (h) => `hidden(${h})`, (h) => `!${h}`);
  add("Bool", "Bool", (h, v) => `both(${v.x}, ${h})`, (h, v) => `${v.x} && ${h}`);
  add("Int", "Int", (h, v) => `minus(${v.m}, ${h})`, (h, v) => `${v.m} - ${h}`);
  add("Int", "Float", (h) => `half(${h})`, (h) => `${h} / 2`);
  add("Float", "Float", (h) => `half(${h})`, (h) => `${h} / 2`);
  add("Bool", "Bool", (h) => `Ops.not(${h})`, (h) => `!${h}`);
  add("Bool", "Bool", (h, v) => `Ops.and(${h}, ${v.x})`, (h, v) => `${h} && ${v.x}`);
  add("Int", "Int", (h, v) => `Ops.sub(${v.m}, ${h})`, (h, v) => `${v.m} - ${h}`);
  add("Int", "Int", (h, v) => `Ops.scale(${h}, ${v.m})`, (h, v) => `${h} * ${v.m}`);
  add("Bool", "Bool", (h, v) => `(new Flag(${h}) * new Flag(${v.x})).on()`, (h, v) => `${h} && ${v.x}`);
  add("Bool", "Bool", (h) => `(!new Flag(${h})).on()`, (h) => `!${h}`);
  // Blocks of the ordinary compiler (haxe_ruby-5ef1.61): an inlined body with a temporary, and a nested ternary.
  add("Int", "Int", (h) => `Ops.stepped(${h})`, (h) => `${h} * 2`);
  add("Int", "Int", (h, v) => `${v.x} ? (${v.y} ? ${h} : ${v.m}) : ${v.n}`, (h, v) => `${v.x} ? (${v.y} ? ${h} : ${v.m}) : ${v.n}`);
  add("Bool", "Bool", (h, v) => `${v.x} ? (${v.y} ? ${h} : false) : true`, (h, v) => `${v.x} ? (${v.y} ? ${h} : false) : true`);

  // Receivers, arguments, indexes, and text.
  for (const type of ["Bool", "Int", "Float"]) {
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
  return { x: at(BOOLS, 0), y: at(BOOLS, 1), m: at(INTS, 0), n: at(INTS, 1), f: `${prefix}f` };
}

function wrap(context, inner, depth) {
  return {
    haxe: context.haxe(inner.atom ? inner.haxe : `(${inner.haxe})`, siblings(depth, "locals.")),
    ruby: context.ruby(inner.atom ? inner.ruby : `(${inner.ruby})`, siblings(depth, "")),
    plain: context.plain && inner.plain,
  };
}

/** Every chain of `depth` contexts, as `{ haxe, ruby, plain }`. */
function chains(depth, { all = false } = {}) {
  const list = contexts(all);
  const printsFloat = (context, inner) => context.type === "String" && context.hole === "Float" || inner.float_text === true;
  let level = Object.fromEntries(Object.entries(LEAVES).map(([type, leaf]) => [type, [{ ...leaf, atom: true }]]));
  for (let index = 0; index < depth; index += 1) {
    const next = { Bool: [], Int: [], Float: [], String: [] };
    for (const context of list) {
      for (const inner of level[context.hole]) {
        next[context.type].push({ ...wrap(context, inner, index), float_text: printsFloat(context, inner) });
      }
    }
    level = next;
  }
  return Object.values(level).flat();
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
    for (const [key, operandType] of [["x", "Bool"], ["y", "Bool"], ["m", "Int"], ["n", "Int"], ["f", "Float"]]) operands[key] = tree(operandType, left - 1);
    const used = [];
    const names = (kind) => Object.fromEntries(Object.entries(operands).map(([key, value]) => [key, {
      toString() {
        used.push(value);
        return `(${value[kind]})`;
      },
    }]));
    const haxe = context.haxe(`(${parts[0].haxe})`, names("haxe"));
    const ruby = context.ruby(`(${parts[0].ruby})`, names("ruby"));
    const all = parts.concat(used);
    return {
      haxe,
      ruby,
      plain: context.plain && all.every((part) => part.plain),
      float_text: (context.type === "String" && context.hole === "Float") || all.some((part) => part.float_text === true),
    };
  };
  return Array.from({ length: count }, () => tree(pick(["Bool", "Bool", "Int", "String"]), depth));
}

/** The locals of each render: every Bool combination, with small Ints that tell operand orders apart, then negative and whole numbers. */
function environments() {
  const rows = Array.from({ length: 16 }, (_, index) => ({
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
  const numbers = [
    { i: -7, f: -2.5 },
    { i: 10, f: 4 },
    { i: 7, j: -2, k: -3, l: 2, f: 5 },
    { i: -8, j: 4, k: 2, l: 4, f: -6 },
  ];
  return rows.concat(numbers.map((values, index) => ({ ...rows[index * 5], ...values })));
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
      "\tstatic function half(value:Float):Float return value / 2;",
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
        ...part.map((tree) => (tree.plain
          ? `\t\tout.push(Std.string(${tree.haxe}));`
          : `\t\tout.push(try Std.string(${tree.haxe}) catch (_:haxe.Exception) "error");`)),
        "\t\treturn out;",
        "\t}",
        "}",
        "",
      ].join("\n"),
    });
  }
  const count = files.length / 2;
  const literal = (value, key) => key === "f" ? value.toFixed(1) : (Array.isArray(value) ? JSON.stringify(value) : typeof value === "string" ? JSON.stringify(value) : String(value));
  files.push({
    path: "OracleMain.hx",
    text: [
      "class OracleMain {",
      "\tstatic function main():Void {",
      "\t\tvar rows:Array<Array<Null<String>>> = [];",
      `\t\tfor (locals in [${environments().map((env) => `{${Object.entries(env).map(([key, value]) => `${key}: ${literal(value, key)}`).join(", ")}}`).join(",\n\t\t\t")}]) {`,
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
