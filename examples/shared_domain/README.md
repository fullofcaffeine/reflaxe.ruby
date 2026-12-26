# Shared Ruby/JavaScript Domain Behavior

This example proves one deliberately bounded full-stack contract. The same
typed Haxe source normalizes and validates a todo draft, returns closed typed
errors, and serializes the result with deterministic field ordering. CI compiles
the same `domain/TodoDraftVectors.hx` vectors through small Ruby and JavaScript
entrypoints, executes both, and requires byte-identical JSONL matching
`expected.jsonl`.

Run the focused contract with:

```bash
npm run test:full-stack-shared-behavior
```

The gate compiles and runs the Ruby side under both profiles, `ruby_first` (the
default) and `portable`. Each must print the same seven lines as JavaScript.
The JavaScript side runs twice under Node: from Haxe's own JavaScript generator,
and from Genes, which writes the ES modules of RailsHx clients.

`TodoDraftError` is a closed enum. When you add a constructor, every `switch`
that does not handle it fails to compile, on both targets. Without the shared
type, the server and the browser can each forget the new error and still run.
Try it: delete the `case PriorityOutOfRange(...)` branch of `encodeError` in
`domain/TodoDraftContract.hx`. The compile fails with
`Unmatched patterns: PriorityOutOfRange`<!-- error: shared-encode-case -->.

The committed negative fixture
[`negative/UnhandledErrorKind.hx`](negative/UnhandledErrorKind.hx) makes the
same mistake in a message table that was written before `PriorityOutOfRange`
existed. `npm run test:full-stack-shared-behavior` compiles it through the
Ruby compiler and through the JavaScript target, and fails unless both
compiles fail with `Unmatched patterns: PriorityOutOfRange`<!-- error: shared-error-case --> at that file.

`domain/TodoDraftContract.hx` demonstrates the useful shared middle of a
full-stack application. Rails params, persistence, transactions, and localized
error presentation remain Ruby/Rails-owned. DOM events, browser storage, and
network requests remain JavaScript-owned.

The contract intentionally collapses only ASCII form whitespace and otherwise
preserves Unicode text. Its title limit counts UTF-16 code units on both
targets, so a non-BMP character such as an emoji counts as two units. Ruby
`String.length` counts code points and JavaScript counts UTF-16 code units, so
the contract counts the units explicitly (`utf16Length`) and does not read
`length`. The
writer is one-way and typed: it serializes the closed result model, while
parsing untrusted transport input remains a target-specific boundary.

The canonical Rails todoapp separately proves that a browser loads the Genes
modules through the importmap, and that Rails, Turbo, and Playwright work in
development and production. This example does not claim arbitrary
Ruby/JavaScript code is isomorphic or that framework code belongs in shared
modules.
