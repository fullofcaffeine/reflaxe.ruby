# Licence Of Generated Code And The Runtime

The compiler is [GPL-3.0-only](LICENSE). That licence does not reach the
applications and libraries that you build with it:

- **Your code stays yours.** The project claims no rights in the Haxe, HHX, and
  Ruby that you write, or in what the compiler makes from it. Use any licence,
  also a commercial one, and you need not publish your source.
- **The parts that the project adds are MIT.** You can use, change, sell, and
  ship them in a closed-source product.

## What Is MIT

The MIT licence below covers:

- the runtime: every file under `runtime/hxruby/`, and each copy of it in
  compiled output;
- the project's code in compiler output, in any form: Ruby, ERB, JavaScript,
  migrations, RBS, source maps, and code that comes from `std/` or from text
  inside the compiler;
- files that the project's generators write into your project.

This is a permission in addition to the GPL. It applies to those parts as they
appear in the runtime and in output, although their source files are in a
GPL-3.0-only repository.

The runtime files carry a short notice at the top. Keep it when you ship them,
and you meet the notice condition for the runtime. For all other generated
code, the project asks for no notice.

## What Stays GPL-3.0-only

Everything else in this repository and in the release packages, except the
third-party parts: the compiler, the generators, the Rake tasks, and the
source files under `std/`. If you distribute a changed compiler, the GPL
applies to it. If you only run it to build your product, the GPL asks nothing
of your product.

## Third-Party Parts

Output can also hold code from the Haxe standard library and from Genes. Both
are MIT. [Third-Party Notices](THIRD_PARTY_NOTICES.md) has their texts.

## MIT License

```text
Copyright (c) 2026 fullofcaffeine and the reflaxe.ruby contributors

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```
