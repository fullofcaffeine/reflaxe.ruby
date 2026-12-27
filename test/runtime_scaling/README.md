# Keep character loops and StringBuf appends linear

A Haxe program reads a string one character at a time, or builds one with many
small appends:

```haxe
for (i in 0...source.length) {
	out.addChar(source.charCodeAt(i));
}
```

Two defects made such loops cost the square of the input size:

- `charAt`, `charCodeAt` and `substr` walked the string from its start with
  `each_char` on every call. `examples/rubyhx_cli` needed 58 seconds for a
  20 KB input.
- `StringBuf` had no Ruby implementation, so each append compiled to
  `b = (b + x)`, and Ruby copied the whole buffer every time.

`EReg.split` and `EReg.map` had the same shape of defect with the `g` flag.

## What the check does

`npm run test:runtime-scaling` compiles `src_haxe/Main.hx` and runs
`scaling_check.rb`. For each workload it measures a size and ten times that
size, and compares the growth. It does not use an absolute time limit.

| Measure | Linear code | The defects | Limit |
| --- | --- | --- | --- |
| Ruby objects allocated (deterministic) | x10 | x100 for the character walks | x20 |
| CPU time, best of 5 runs | x10 to x14 | x70 to x100 | x40 |

The object count is exact and the same on every machine. It cannot see the
`b = (b + x)` defect, which allocates one object per append but copies more
bytes each time; the CPU-time ratio covers that.

## Text outside ASCII

The `for (i in 0...text.length)` loops of the fixture compile to
`text.each_char` (`RubyStringLoopLowering`), so they are linear for every text,
and the check limits the time of the `wide` cases too.

The `indexed` cases read by position in a loop of another shape, so each read
calls the runtime helper. For non-ASCII text the helper uses Ruby's
`String#[]`, not a walk in Ruby code. Ruby still counts characters from the
start of a UTF-8 string, in C, so the time of `charCodeAt wide indexed` grows
with the square of the size, with a constant about 100 times smaller than the
old walk. The check limits only its object count, and prints its time ratio
for information. `charCodeAt ascii indexed` keeps the time limit: the helper
reads ASCII text by byte.

`codes wide indexed` is the form that `docs/string-index-units.md` recommends for a
parser of long text: it reads the codes into an Array once. It keeps the time limit.

Text with characters outside the Basic Multilingual Plane (for example emoji)
takes the same paths: every position is a code point
(`docs/string-index-units.md`), so there is no UTF-16 walk and no per-String
cache.
