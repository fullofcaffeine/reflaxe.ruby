# Negative Compile Cases

Each case is a program with a mistake and the diagnostics that the compiler must
print for it. A snapshot cannot show this, because it holds the output of a correct
program.

```bash
npm run test:negative                              # all cases
npm run test:negative -- rails_models              # one area
npm run test:negative -- rails_models/enums        # one case
UPDATE_NEGATIVE=1 npm run test:negative -- rails_models/enums   # write expected.txt
```

## A Case

A case is the directory `<area>/<case>`. The runner
(`scripts/ci/negative-compile.js`) finds it. There is no list to change.

| File | Contents |
| --- | --- |
| `Main.hx` and other `.hx` files | The program. |
| `compile.hxml` | Optional. More compiler arguments, such as `-cp examples/todoapp_rails/src` or `-D <define>`. Paths start at the repository root. |
| `expected.txt` | Line 1 is `compile fails` or `compile passes`. The other lines are all diagnostics, in the order of the compiler. |

The path of a file in the case starts at the case, and its line and columns are
in the text. The path of another file starts at the repository root and has no line.

## Rules

- Name the case after the mistake, not after the message.
- Read `expected.txt` before you commit it. The compiler writes the text, so the
  update mode also accepts a wrong message. The message must name the mistake, and
  its position must be the mistake.
- Put many mistakes in one case only when Haxe reports all of them in one compile.
  Haxe does so for wrong expressions in one function and for wrong model classes. It
  stops at the first wrong migration, and it hides the errors of the Ruby generator
  when a program has type errors. Then each mistake needs its own case.
- A warning is a case that starts with `compile passes`. Its strict define is a second
  case. That case adds the first one with `-cp` in `compile.hxml`, so both compile the
  same source. A third case can show the correct program, which has no diagnostic.
- Write a comment when the reason for the diagnostic is not in its text.
