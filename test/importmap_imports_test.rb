# frozen_string_literal: true

require "fileutils"
require "minitest/autorun"
require "tmpdir"
require "hxruby/importmap_imports"

class ImportmapImportsTest < Minitest::Test
  def test_rewrites_every_import_form
    {
      %(import {A} from "./A.js") => %(import {A} from "<./A.js>"),
      %(import * as A from '../b/A.js';) => %(import * as A from '<../b/A.js>';),
      %(import "./setup.js";) => %(import "<./setup.js>";),
      %(import{A}from"./A.js";import"./B.js") => %(import{A}from"<./A.js>";import"<./B.js>"),
      %(export {A, B as C} from "./A.js";) => %(export {A, B as C} from "<./A.js>";),
      %(export * from "./A.js") => %(export * from "<./A.js>"),
      %(import A /* why */ from // here\n  "./A.js") => %(import A /* why */ from // here\n  "<./A.js>"),
      %(import data from "./A.js" with {type: "json"}) => %(import data from "<./A.js>" with {type: "json"}),
      %(const m = await import("./A.js");) => %(const m = await import("<./A.js>");),
      %(import( /* lazy */ './A.js' , {}).then(f)) => %(import( /* lazy */ '<./A.js>' , {}).then(f)),
      "import(`./A.js`)" => "import(`<./A.js>`)",
      "`${await import(\"./A.js\")}`" => "`${await import(\"<./A.js>\")}`",
      %([...import("./A.js")]) => %([...import("<./A.js>")])
    }.each { |source, expected| assert_equal expected, mark(source) }
  end

  def test_keeps_text_that_only_looks_like_an_import
    [
      %(// import "./A.js"),
      %(/* export * from "./A.js"\n import("./A.js") */),
      %(const s = 'import "./A.js"';),
      %(const s = "import('./A.js')";),
      "const s = `import \"./A.js\" ${x} from \"./A.js\"`;",
      %(const r = /from "./A.js"/;),
      %(if (x) /import ".\\/A.js"/.test(y);),
      %(loader.import("./A.js")),
      %(call("./A.js")),
      %(import("./A.js" + version)),
      %(import A from "a/A.js"),
      %(import A from "./A.css"),
      %(import A from "https://x.test/A.js")
    ].each { |source| assert_equal source, mark(source) }
  end

  # Each text before the import can make a scanner lose its place.
  def test_finds_an_import_after_difficult_text
    [
      %q(const a = /["'`]/;),
      %q(if (a) /["'`]/.test(b);),
      %q(const a = b / c; const d = "/";),
      %q(const a = (b + c) / 2 / "'".length;),
      %q(const a = x++ / 2; const q = "'";),
      %q(function f() {} /["'`]/.test(b);),
      %q(const a = [1][0] / 2, c = "/";),
      %q(const o = {a: 1} / 2, c = "'/";),
      %q(const a = o.return / 2, c = "/";),
      "const a = `a ${ {b: `c ${d} '`} } \" \\` /*`;",
      %q(const a = "it's \\" // no comment";),
      %q(const url = "http://x.test";),
      "#!/usr/bin/env node's\n",
      %q(const a = /[/"]/g;)
    ].each { |before| assert_equal %(#{before}\nimport("<./A.js>")), mark(%(#{before}\nimport("./A.js"))), before }
  end

  def test_keeps_windows_line_ends_and_bytes_that_are_not_utf8
    assert_equal %(import "<./A.js>";\r\n// \r\nexport * from "<./B.js>"\r\n), mark(%(import "./A.js";\r\n// \r\nexport * from "./B.js"\r\n))
    assert_equal %(const a = "\xFFé";\nimport "<./é.js>";).b, mark(%(const a = "\xFFé";\nimport "./é.js";)).b
  end

  def test_rewrites_a_module_tree
    Dir.mktmpdir do |app|
      app = File.realpath(app)
      root = File.join(app, "app/javascript/railshx")
      FileUtils.mkdir_p(File.join(root, "client"))
      source = %(import {R} from "../genes/Register.js"\r\nimport "./Près.js"\r\nimport "../../outside.js"\r\n//# sourceMappingURL=Boot.js.map)
      File.binwrite(File.join(root, "client", "Boot.js"), source)
      File.binwrite(File.join(root, "client", "Boot.js.map"), %({"sources":["./A.js"]}))

      2.times { HXRuby::ImportmapImports.rewrite_tree(root, "railshx", app_root: app) }

      expected = %(import {R} from "railshx/genes/Register"\r\nimport "railshx/client/Près"\r\nimport "../../outside.js"\r\n//# sourceMappingURL=Boot.js.map)
      assert_equal expected.b, File.binread(File.join(root, "client", "Boot.js"))
      assert_equal %({"sources":["./A.js"]}), File.read(File.join(root, "client", "Boot.js.map"))
    end
  end

  private

  def mark(source)
    HXRuby::ImportmapImports.rewrite(source) { |specifier| "<#{specifier}>" }
  end
end
