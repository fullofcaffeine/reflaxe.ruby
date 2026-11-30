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

For text with non-ASCII characters of the Basic Multilingual Plane, the runtime
now uses Ruby's `String#[]` instead of a walk in Ruby code. Ruby still counts
characters from the start of a UTF-8 string, in C, so the time for these loops
still grows with the square of the size, with a constant about 100 times
smaller than before. The check therefore limits only the object count for the
`wide` cases, and prints their time ratio for information.

Text with characters outside the Basic Multilingual Plane (for example emoji)
still uses the previous walk for `charCodeAt` and `substr`, because there a
UTF-16 position is not a character position.
