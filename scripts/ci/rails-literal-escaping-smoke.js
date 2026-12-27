#!/usr/bin/env node

// RailsHx literal-escaping contract smoke.
//
// A Haxe string literal must reach Ruby, ERB and HTML as inert text. The
// committed snapshots (test/snapshots/m1/rails_literal_escaping) show the
// escaped shapes. This smoke adds what a snapshot cannot show:
//   1. `ruby -c` accepts every generated Ruby file.
//   2. test/rails_literal_escaping/verify.rb renders the generated ERB (stdlib
//      ERB, and Erubi when installed) and evaluates the generated migration,
//      routes, model and test against recording stubs. Every string that Ruby
//      produces must equal the Haxe source text, every regex must keep the
//      Haxe pattern meaning, and no shell command may start.
//   3. Negative fixtures: a `@:railsTemplateAst` method with a statement before
//      its `return`, and a hand-built attribute or element with an unsafe name,
//      must fail to compile with the documented diagnostic.
//   4. Sinks that ERB escaping does not protect (script and style bodies,
//      javascript_tag content, on* handlers, URL attributes, link_to URLs,
//      unsanitized highlight) must reject a plain String expression, and the
//      allowed forms in views.AllowedSinkView must compile. verify.rb renders
//      that template to prove the SafeUrl.checked runtime allow-list.
//      The same holds for a `style` attribute (SafeCss), `srcdoc` (literal
//      only), `srcset` (SafeSrcset), script sources (`<script src>` and
//      javascript_include_tag: literal or TrustedScript), and the media and
//      feed helper sources (URL rule). verify.rb renders the SafeCss value
//      filter and the SafeSrcset URL encoding with hostile values.
//   5. Value expressions (views.TemplateExpressionView): a String `+` with an
//      Int, Bool, Float or null operand must render without a Ruby TypeError,
//      and `${H.javascriptTag(...)}` as a child must render the Rails helper.
//      A markup value or a call on a compile-time-only type inside a printed
//      expression must fail to compile.
//   6. Form scope (test/rails_literal_escaping/form_scope_src): a field tag
//      inside `<form_with scope=${Model.railsParamKey}>` must reject a field
//      or attachment ref of another model, because Rails would post it under
//      the wrong params root. The valid form (views.SameModelFormView) must
//      compile to the exact ERB below, so the check cannot change output.
//      A record-bound form (`<form_with model=${record} ...>`,
//      views.ModelBoundFormView) must emit `form_with model: record, ...`,
//      keep the same field rule, and reject a record of another model than
//      the typed scope.
//      These fixtures have their own models and are not part of the snapshot.
//   7. Model refs as text (same fixture root): a field or attachment ref such
//      as `Model.f.email` is a compile-time name with no Ruby value. As a
//      label (`<submit text=...>`, `<field_label text=...>`, `<link_to>`,
//      `<button_to>`), as element text or as a printed attribute value it
//      must fail to compile, because the template would print the Haxe path
//      as Ruby. String labels (views.StringLabelView) must compile to the
//      exact ERB below.
//   8. Model refs as values (same fixture root): outside a template, a ref
//      that is not passed to a typed API (`var column:String =
//      Model.f.email`, a ref as an ordinary argument, `Model.f` itself) must
//      fail to compile, because it would read a ref table that the Ruby model
//      does not have. Refs passed to `order`, `pluck` and `where`
//      (ModelRefApiMain) must compile to the exact Ruby below.
//   9. URL hosts (test/rails_literal_escaping/url_origin_src): the forms of
//      views.PinnedUrlView fix the host, compile without a message, and
//      resolve to that host for every hostile value, with the URL parser of
//      Node. Each form of views.OpenHostView gives one RHX2041 warning, does
//      reach another host, and fails with
//      `-D reflaxe_ruby_strict_url_origins`. A SafeUrl.checked value as a
//      stylesheet, base, or Turbo source (views.ContentSinkView) must
//      fail to compile. In a frame or an embedded document it is a warning
//      that the define makes an error.
//  10. Typed attribute names (`<div ${Hooks.flash}>`, haxe_ruby-5ef1.69): a
//      view with typed names must compile to the ERB of the view with the
//      names written out, and a refused name must give the message of the
//      written one. A name that is not a constant is RHX2044.

const { existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } = require("node:fs");
const { join, resolve } = require("node:path");
const { reflaxeCandidates, spawnSyncBounded: spawnSync } = require("./lib/haxe-compile");

const root = resolve(__dirname, "..", "..");
const fixtureDir = join(root, "test", "rails_literal_escaping");
const outputDir = join(root, "test", ".generated", "rails_literal_escaping");
const invalidOutputDir = join(root, "test", ".generated", "rails_literal_escaping_invalid_out");
const formScopeSourceDir = join(fixtureDir, "form_scope_src");
const formScopeOutputDir = join(root, "test", ".generated", "rails_literal_escaping_form_scope_out");
const urlOriginSourceDir = join(fixtureDir, "url_origin_src");
const urlOriginOutputDir = join(root, "test", ".generated", "rails_literal_escaping_url_origin_out");
const typedNameDir = join(root, "test", ".generated", "rails_literal_escaping_typed_names");
const modelRefApiOutputDir = join(root, "test", ".generated", "rails_literal_escaping_model_ref_api_out");

rmSync(outputDir, { force: true, recursive: true });
rmSync(invalidOutputDir, { force: true, recursive: true });
rmSync(formScopeOutputDir, { force: true, recursive: true });
rmSync(urlOriginOutputDir, { force: true, recursive: true });
rmSync(typedNameDir, { force: true, recursive: true });
rmSync(modelRefApiOutputDir, { force: true, recursive: true });

const reflaxeSrc = reflaxeCandidates.find((path) => existsSync(join(path, "reflaxe", "ReflectCompiler.hx")));
if (!reflaxeSrc) {
  fail("Unable to find vendored Reflaxe source for the literal-escaping smoke.");
}

compile(outputDir, { classPath: join(fixtureDir, "src_haxe"), main: "Main" });

// The generated test file (test/generated/models/hostile_literal_haxe_test.rb)
// is not run by Rails, by design: its assertion compares two different hostile
// strings and would fail. verify.rb loads it with recording stubs and compares
// the recorded description and arguments with the Haxe literals.
const rubyFiles = [
  "app/controllers/notes_controller.rb",
  "app/lib/railshx/generated/main.rb",
  "app/models/hostile_account.rb",
  "config/routes.rb",
  "db/migrate/20260201000000_create_hostile_notes.rb",
  "test/generated/models/hostile_literal_haxe_test.rb",
  "run.rb",
];
for (const file of [
  ...rubyFiles,
  "app/views/hostile/_literals.html.erb",
  "app/views/hostile/_hand_built.html.erb",
  "app/views/hostile/_allowed_sinks.html.erb",
  "app/views/hostile/_expressions.html.erb",
]) {
  if (!existsSync(join(outputDir, file))) {
    fail(`Expected literal-escaping output file missing: ${file}`);
  }
}
for (const file of rubyFiles) {
  const syntax = run("ruby", ["-c", join(outputDir, file)]);
  if (syntax.status !== 0) {
    process.stdout.write(syntax.stdout);
    process.stderr.write(syntax.stderr);
    fail(`Generated Ruby has a syntax error: ${file}`);
  }
}

const verify = run("ruby", [join(fixtureDir, "verify.rb"), outputDir, join(fixtureDir, "expected.json")]);
process.stdout.write(verify.stdout);
process.stderr.write(verify.stderr);
if (verify.status !== 0) {
  fail("Generated RailsHx output did not keep Haxe string literals inert.");
}

compile(formScopeOutputDir, { classPath: formScopeSourceDir, main: "FormScopeMain" });
const formScopeErbPath = join(formScopeOutputDir, "app", "views", "scope", "_same_model_form.html.erb");
if (!existsSync(formScopeErbPath)) {
  fail("Expected form-scope output file missing: app/views/scope/_same_model_form.html.erb");
}
const formScopeErb = readFileSync(formScopeErbPath, "utf8").replace(/\s*\n\s*/g, "\n").trim();
const expectedFormScopeErb = [
  "<%# Generated by RailsHx from @:railsTemplate views.SameModelFormView. Do not edit directly unless you intend to take RailsHx ownership. %>",
  "<section>",
  '<%= form_with url: "/scope_notes", scope: :scope_note, local: true, multipart: true do |form| %>',
  '<%= form.hidden_field :id, value: "1" %>',
  '<%= form.label :title, "Title" %>',
  "<%= form.text_field :title %>",
  "<%= form.search_field :title %>",
  "<%= form.email_field :title %>",
  "<%= form.password_field :title %>",
  "<%= form.text_area :body %>",
  "<%= form.check_box :pinned %>",
  '<%= form.select :title, [["Draft", "draft"]] %>',
  "<%= form.file_field :cover %>",
  '<div><% (form.object.respond_to?(:errors) ? form.object.errors[:title] : []).each do |message| %><p class="error"><%= message %></p><% end %></div>',
  "<%= form.text_field :untyped_extra %>",
  '<%= form_with url: "/scope_authors", scope: :scope_author, local: true do |form| %>',
  "<%= form.text_field :email %>",
  "<% end %>",
  '<%= form.submit "Save" %>',
  "<% end %>",
  '<%= form_with url: "/scope_authors", scope: :scope_author, local: true do |form| %>',
  "<%= form.text_field :email %>",
  "<%= form.text_area :body %>",
  "<% end %>",
  "</section>",
].join("\n");
if (formScopeErb !== expectedFormScopeErb) {
  process.stdout.write(`${formScopeErb}\n`);
  fail("A same-model form (and the untyped-scope forms next to it) did not compile to the expected ERB.");
}

// A record-bound form (`<form_with model=${record} ...>`) emits `model:` first
// and keeps the explicit url and scope.
const modelBoundErbPath = join(formScopeOutputDir, "app", "views", "scope", "_model_bound_form.html.erb");
if (!existsSync(modelBoundErbPath)) {
  fail("Expected form-scope output file missing: app/views/scope/_model_bound_form.html.erb");
}
const modelBoundErb = readFileSync(modelBoundErbPath, "utf8").replace(/\s*\n\s*/g, "\n").trim();
const expectedModelBoundErb = [
  "<%# Generated by RailsHx from @:railsTemplate views.ModelBoundFormView. Do not edit directly unless you intend to take RailsHx ownership. %>",
  '<%= form_with model: note, url: "/scope_notes", scope: :scope_note, local: true do |form| %>',
  "<%= form.text_field :title %>",
  '<% (form.object.respond_to?(:errors) ? form.object.errors[:title] : []).each do |message| %><p class="error"><%= message %></p><% end %>',
  "<% end %>",
].join("\n");
if (modelBoundErb !== expectedModelBoundErb) {
  process.stdout.write(`${modelBoundErb}\n`);
  fail("A record-bound form did not compile to the expected ERB.");
}

// Without `scope`, the form takes the param key of the model of its record.
const derivedScopeErbPath = join(formScopeOutputDir, "app", "views", "scope", "_derived_scope_form.html.erb");
if (!existsSync(derivedScopeErbPath)) {
  fail("Expected form-scope output file missing: app/views/scope/_derived_scope_form.html.erb");
}
const derivedScopeErb = readFileSync(derivedScopeErbPath, "utf8").replace(/\s*\n\s*/g, "\n").trim();
const expectedDerivedScopeErb = [
  "<%# Generated by RailsHx from @:railsTemplate views.DerivedScopeFormView. Do not edit directly unless you intend to take RailsHx ownership. %>",
  "<section>",
  '<%= form_with model: note, url: "/scope_notes", scope: :scope_note do |form| %>',
  "<%= form.text_field :title %>",
  "<% end %>",
  "<% authors.each do |author| %>",
  '<%= form_with model: author, url: "/scope_authors/#{author.id}", scope: :scope_author, namespace: "author_#{author.id}" do |form| %>',
  "<%= form.text_field :email %>",
  "<% end %>",
  "<% end %>",
  "</section>",
].join("\n");
if (derivedScopeErb !== expectedDerivedScopeErb) {
  process.stdout.write(`${derivedScopeErb}\n`);
  fail("A record-bound form without scope did not derive it from the model of its record.");
}

// A label is text: a literal, a String local and a String expression all reach
// Rails as Ruby values, and a field ref stays valid in `name=`.
const stringLabelErbPath = join(formScopeOutputDir, "app", "views", "scope", "_string_label.html.erb");
if (!existsSync(stringLabelErbPath)) {
  fail("Expected form-scope output file missing: app/views/scope/_string_label.html.erb");
}
const stringLabelErb = readFileSync(stringLabelErbPath, "utf8").replace(/\s*\n\s*/g, "\n").trim();
const expectedStringLabelErb = [
  "<%# Generated by RailsHx from @:railsTemplate views.StringLabelView. Do not edit directly unless you intend to take RailsHx ownership. %>",
  "<section>",
  '<%= link_to "Authors", "/scope_authors" %>',
  '<%= link_to save_label, "/scope_authors" %>',
  '<%= button_to "Archive", "/scope_authors" %>',
  '<%= form_with url: "/scope_authors", scope: :scope_author, local: true do |form| %>',
  '<%= form.label :email, "Email" %>',
  "<%= form.label :email, save_label %>",
  '<%= form.text_field :email, placeholder: "Email" %>',
  '<%= form.submit "Save" %>',
  "<%= form.submit save_label %>",
  '<%= form.submit "Save #{save_label}" %>',
  "<% end %>",
  "</section>",
].join("\n");
if (stringLabelErb !== expectedStringLabelErb) {
  process.stdout.write(`${stringLabelErb}\n`);
  fail("String labels did not compile to the expected ERB.");
}

// A ref that goes straight to a typed ActiveRecord API is lowered from its
// metadata, and the inline ref `Model.emailField` is a String constant.
compile(modelRefApiOutputDir, { classPath: formScopeSourceDir, main: "ModelRefApiMain" });
const modelRefApiRubyPath = join(modelRefApiOutputDir, "app", "lib", "railshx", "generated", "model_ref_api_main.rb");
if (!existsSync(modelRefApiRubyPath)) {
  fail("Expected model-ref output file missing: app/lib/railshx/generated/model_ref_api_main.rb");
}
const modelRefApiRuby = readFileSync(modelRefApiRubyPath, "utf8");
const expectedModelRefApiRuby = [
  "    ordered = ScopeAuthor.order(email: :asc).limit(2)",
  "    emails = ScopeAuthor.pluck(:email)",
  '    matching = ScopeAuthor.where(email: "ada@example.test")',
  '    column = "email"',
  "",
].join("\n");
if (!modelRefApiRuby.includes(expectedModelRefApiRuby)) {
  process.stdout.write(modelRefApiRuby);
  fail("Model refs passed to typed ActiveRecord APIs did not compile to the expected Ruby.");
}

checkUrlOrigins();

// A model ref used as a value in ordinary code, reported by value lowering.
const refValueDiagnostic = (main, kind, path, railsName) =>
  new RegExp(
    `${main}\\.hx:\\d+: .*The model ${kind} ref \`${path.replace(/\./g, "\\.")}\` cannot be used as a value: `
      + "the ref tables of a model exist at compile time only and are not in the generated Ruby model, "
      + "so the read would fail in Rails with NoMethodError\\. "
      + "Pass the ref directly to a typed API \\(where, order, pluck, joins, requirePermit, an HHX field tag\\), "
      + `or use the Rails name as a String: "${railsName}"\\.`,
  );

// A model ref in a label position: the diagnostic names the tag and the ref.
const refLabelDiagnostic = (view, sink, label) =>
  new RegExp(
    `${view}\\.hx:\\d+: .*Rails HHX ${sink} cannot be the model field ref "email": `
      + "a ref names a column, attachment or association for the compiler and has no Ruby value, "
      + "so the generated ERB would call a constant path that Rails does not have\\. "
      + `Pass the label as a String, for example text="${label}"\\.`,
  );
// A model ref in any other printed position, reported by the template printer.
const refPrintedDiagnostic = (view, kind, name) =>
  new RegExp(
    `${view}\\.hx:\\d+: .*Rails HHX cannot print the model ${kind} ref "${name}" inside a text or attribute expression: `
      + ".*Write the text as a String, .*or pass the ref to a tag attribute that takes one, such as <text_field name=",
  );

// The form-scope fixtures are separate from invalid_src because they need two
// models; each entry names its own class path.
const formScopeDiagnostic = (view, field, fieldModel) =>
  new RegExp(
    `${view}\\.hx:\\d+: .*Rails form field refs must belong to the same model as the typed <form_with> scope: `
      + `"${field}" is a models\\.${fieldModel} field ref, but the form is scoped to models\\.ScopeNote, `
      + "so Rails would post it as a models\\.ScopeNote attribute\\. "
      + `Use a ScopeNote field ref such as ScopeNote\\.f\\.<field>, or move this field into a form scoped to ${fieldModel}\\.railsParamKey\\.`,
  );

for (const negative of [
  {
    main: "InvalidFormScopeTextAreaMain",
    classPath: formScopeSourceDir,
    diagnostic: formScopeDiagnostic("CrossModelTextAreaView", "email", "ScopeAuthor"),
    what: "a <text_area> field ref of another model in a model-scoped <form_with>",
  },
  {
    main: "InvalidFormScopeNestedFieldMain",
    classPath: formScopeSourceDir,
    diagnostic: formScopeDiagnostic("CrossModelNestedFieldView", "email", "ScopeAuthor"),
    what: "a nested <field_errors> field ref of another model in a model-scoped <form_with>",
  },
  {
    main: "InvalidFormScopeAssociationMain",
    classPath: formScopeSourceDir,
    diagnostic: formScopeDiagnostic("CrossModelAssociationErrorsView", "editor", "ScopeAuthor"),
    what: "a <field_errors> association ref of another model in a model-scoped <form_with>",
  },
  {
    main: "InvalidFormScopeAttachmentMain",
    classPath: formScopeSourceDir,
    diagnostic: formScopeDiagnostic("CrossModelAttachmentView", "avatar", "ScopeAuthor"),
    what: "a <file_field> attachment ref of another model in a model-scoped <form_with>",
  },
  {
    main: "InvalidFormScopeFacadeMain",
    classPath: formScopeSourceDir,
    diagnostic: formScopeDiagnostic("CrossModelFacadeView", "email", "ScopeAuthor"),
    what: "an H.hiddenField field ref of another model in a model-scoped H.formWith",
  },
  {
    main: "InvalidFormModelBoundFieldMain",
    classPath: formScopeSourceDir,
    diagnostic: formScopeDiagnostic("CrossModelBoundFieldView", "email", "ScopeAuthor"),
    what: "a field ref of another model in a record-bound <form_with model=...>",
  },
  {
    main: "InvalidFormDerivedScopeFieldMain",
    classPath: formScopeSourceDir,
    diagnostic: formScopeDiagnostic("DerivedScopeCrossFieldView", "email", "ScopeAuthor"),
    what: "a field ref of another model in a record-bound <form_with> without scope",
  },
  {
    main: "InvalidFormUnknownModelMain",
    classPath: formScopeSourceDir,
    diagnostic: /UnknownModelFormView\.hx:\d+: .*\[RHX2043\] <form_with> cannot derive scope from its model: the record has the type \{ title : String \}, which is not a @:railsModel class\./,
    what: "a record-bound <form_with> without scope whose record is not a model",
  },
  {
    main: "InvalidFormModelScopeMismatchMain",
    classPath: formScopeSourceDir,
    diagnostic: /ModelScopeMismatchView\.hx:\d+: .*\[RHX2043\] <form_with> binds a models\.ScopeAuthor record, but its scope is the param key of models\.ScopeNote\./,
    what: "a <form_with model=...> record of another model than the typed scope",
  },
  {
    main: "InvalidRefLabelSubmitMain",
    classPath: formScopeSourceDir,
    diagnostic: refLabelDiagnostic("RefLabelSubmitView", "<submit> text", "Email"),
    what: "a field ref as the <submit> label",
  },
  {
    main: "InvalidRefLabelFieldLabelMain",
    classPath: formScopeSourceDir,
    diagnostic: refLabelDiagnostic("RefLabelFieldLabelView", "<field_label> text", "Email"),
    what: "a field ref as the <field_label> text",
  },
  {
    main: "InvalidRefLabelLinkToMain",
    classPath: formScopeSourceDir,
    diagnostic: refLabelDiagnostic("RefLabelLinkToView", "<link_to> text", "Email"),
    what: "a field ref as the <link_to> text",
  },
  {
    // An expression child is the label too.
    main: "InvalidRefLabelButtonToMain",
    classPath: formScopeSourceDir,
    diagnostic: refLabelDiagnostic("RefLabelButtonToView", "<button_to> text", "Email"),
    what: "a field ref as the <button_to> child label",
  },
  {
    main: "InvalidRefPrintedTextMain",
    classPath: formScopeSourceDir,
    diagnostic: refPrintedDiagnostic("RefPrintedTextView", "field", "email"),
    what: "a field ref as element text",
  },
  {
    main: "InvalidRefPrintedAttributeMain",
    classPath: formScopeSourceDir,
    diagnostic: refPrintedDiagnostic("RefPrintedAttributeView", "field", "email"),
    what: "a field ref as a printed attribute value",
  },
  {
    main: "InvalidRefPrintedAttachmentMain",
    classPath: formScopeSourceDir,
    diagnostic: refPrintedDiagnostic("RefPrintedAttachmentView", "attachment", "avatar"),
    what: "an attachment ref inside a printed String expression",
  },
  {
    main: "InvalidRefValueFieldMain",
    classPath: formScopeSourceDir,
    diagnostic: refValueDiagnostic("InvalidRefValueFieldMain", "field", "ScopeAuthor.f.email", "email"),
    what: "a field ref assigned to a String outside a template",
  },
  {
    main: "InvalidRefValueArgumentMain",
    classPath: formScopeSourceDir,
    diagnostic: refValueDiagnostic("InvalidRefValueArgumentMain", "field", "ScopeAuthor.fields.email", "email"),
    what: "a field ref passed to an ordinary function",
  },
  {
    main: "InvalidRefValueAttachmentMain",
    classPath: formScopeSourceDir,
    diagnostic: refValueDiagnostic("InvalidRefValueAttachmentMain", "attachment", "ScopeAuthor.attachments.avatar", "avatar"),
    what: "an attachment ref stored in a local",
  },
  {
    main: "InvalidRefValueTableMain",
    classPath: formScopeSourceDir,
    diagnostic: /InvalidRefValueTableMain\.hx:\d+: .*`ScopeAuthor\.f` cannot be used as a value: the ref tables of a model exist at compile time only.*Read one ref from it and pass that ref directly to a typed API/,
    what: "a whole ref table stored in a local",
  },
  {
    main: "InvalidDroppedStatementMain",
    diagnostic: /@:railsTemplateAst method body must be a single `return` of HHX markup/,
    what: "a statement before the @:railsTemplateAst return",
  },
  {
    // A block used as a child node keeps only its last expression.
    main: "InvalidDroppedNodeBlockStatementMain",
    diagnostic: /DroppedNodeBlockStatementView\.hx:\d+: .*@:railsTemplateAst method body must be a single `return` of HHX markup\. This statement would be dropped/,
    what: "a statement inside a block used as a template node",
  },
  {
    main: "InvalidDroppedIfBranchStatementMain",
    diagnostic: /DroppedIfBranchStatementView\.hx:\d+: .*@:railsTemplateAst method body must be a single `return` of HHX markup\. This statement would be dropped/,
    what: "a statement inside an HtmlNode.If branch",
  },
  {
    main: "InvalidDroppedForStatementMain",
    diagnostic: /DroppedForStatementView\.hx:\d+: .*@:railsTemplateAst method body must be a single `return` of HHX markup\. This statement would be dropped/,
    what: "a statement inside an HtmlNode.For render function",
  },
  {
    main: "InvalidDroppedHelperStatementMain",
    diagnostic: /View-local helper views\.DroppedHelperStatementView\.greeting body must be a single `return` expression\. This statement would be dropped from the generated ERB/,
    what: "a statement before the return of a view-local value helper",
  },
  {
    main: "InvalidDroppedMarkupHelperStatementMain",
    diagnostic: /View-local helper views\.DroppedMarkupHelperStatementView\.badge body must be a single `return` expression\. This statement would be dropped from the generated ERB/,
    what: "a statement before the return of a view-local markup helper",
  },
  {
    // A helper argument is printed text, not a Ruby local, so the ordinary
    // compiler cannot read it inside an object literal, function, or block.
    main: "InvalidHelperArgumentObjectMain",
    diagnostic: /HelperArgumentObjectView\.hx:\d+: .*This template expression reads the view-local helper argument "total" inside a function, object literal, or block\./,
    what: "a view-local helper argument read inside an object literal",
  },
  {
    main: "InvalidRecursiveHelperMain",
    diagnostic: /\[RHX2035\] View-local helper views\.RecursiveHelperView\.stars calls itself\./,
    what: "a recursive view-local helper that the template printer inlines",
  },
  {
    main: "InvalidNestedRecursiveHelperMain",
    diagnostic: /\[RHX2035\] View-local helper views\.NestedRecursiveHelperView\.dots calls itself\./,
    what: "a recursive view-local helper in a nested ternary",
  },
  {
    main: "InvalidAttributeNameMain",
    diagnostic: /HtmlAttr\.Static name must be a non-empty HTML name without whitespace/,
    what: "an unsafe hand-built attribute name",
  },
  {
    // `<` + a name that starts with `%` would open an ERB tag and run Ruby.
    main: "InvalidElementNameMain",
    diagnostic: /HtmlNode\.Element name must be a non-empty HTML name without whitespace, .* or `%`/,
    what: "a hand-built element name with `%`",
  },
  {
    main: "InvalidSinkScriptBodyMain",
    diagnostic: /Rails HHX <script> body accepts literal text only: .* wrong escaping for JavaScript\. .*data-\* attribute.*TrustedScript\.unchecked/,
    what: "an expression inside a <script> body",
  },
  {
    main: "InvalidSinkStyleBodyMain",
    diagnostic: /Rails HHX <style> body accepts literal text only: .* wrong escaping for CSS\. .*<stylesheet_link_tag>/,
    what: "an expression inside a <style> body",
  },
  {
    main: "InvalidSinkJavascriptTagContentMain",
    diagnostic: /Rails HHX <javascript_tag> content must be a string literal or a rails\.action_view\.TrustedScript: .*TrustedScript\.unchecked/,
    what: "a String expression as javascript_tag content",
  },
  {
    main: "InvalidSinkEventHandlerMain",
    diagnostic: /Rails HHX event-handler attribute "onclick" must be a string literal or a rails\.action_view\.TrustedScript: .*TrustedScript\.unchecked/,
    what: "a String expression in an on* handler",
  },
  {
    main: "InvalidSinkHrefExpressionMain",
    diagnostic: /Rails HHX URL attribute "href" cannot take an arbitrary String expression: .*route helper.*SafeUrl\.checked\(value\).*SafeUrl\.unchecked\(value\)/,
    what: "a String expression in href",
  },
  {
    // Case, leading space and an embedded tab do not hide the scheme.
    main: "InvalidSinkLiteralScriptUrlMain",
    diagnostic: /Rails HHX URL attribute "href" must not use the "javascript:" scheme/,
    what: "a literal javascript: URL",
  },
  {
    main: "InvalidSinkCharacterReferenceUrlMain",
    diagnostic: /Rails HHX URL attribute "href" must not use a character reference before the URL scheme or path/,
    what: "a character reference that spells a URL scheme",
  },
  {
    main: "InvalidSinkLinkToUrlMain",
    diagnostic: /Rails HHX <link_to> url cannot take an arbitrary String expression: .*SafeUrl\.checked\(value\)/,
    what: "a String expression as the link_to URL",
  },
  {
    main: "InvalidSinkHighlightUnsanitizedMain",
    diagnostic: /Rails HHX <highlight> sanitize may only be turned off for a string literal text/,
    what: "highlight with sanitize off and a String expression",
  },
  {
    // View-local markup helpers are lowered into the same ERB.
    main: "InvalidSinkHelperFormActionMain",
    diagnostic: /Rails HHX URL attribute "action" cannot take an arbitrary String expression/,
    what: "a String expression in a form action inside a view-local helper",
  },
  {
    // Printing a concatenation as one interpolated string keeps the URL rule.
    main: "InvalidSinkHrefConcatMain",
    diagnostic: /Rails HHX URL attribute "href" cannot take an arbitrary String expression/,
    what: "a concatenation that starts with user data in href",
  },
  {
    // `toLowerCase` renders in a view, and its result can still be `javascript:`.
    main: "InvalidSinkHrefMemberMain",
    diagnostic: /Rails HHX URL attribute "href" cannot take an arbitrary String expression/,
    what: "a String member call in href",
  },
  {
    // `"/" + "/evil.example"` is `//evil.example`, a URL to another host.
    main: "InvalidSinkHrefSlashPrefixMain",
    diagnostic: /Rails HHX URL attribute "href" joins the literal prefix "\/" directly to a String value, so the value could turn the URL into "\/\/host\/\.\.\.", a protocol-relative URL to another origin .*"\/todos\/" \+ value.*route helper.*SafeUrl\.checked\(\.\.\.\)/,
    what: "a lone slash prefix before a String value in href",
  },
  {
    main: "InvalidSinkHrefSlashInterpolationMain",
    diagnostic: /Rails HHX URL attribute "href" joins the literal prefix "\/" directly to a String value/,
    what: "a lone slash before an interpolated String value in href",
  },
  {
    main: "InvalidSinkHrefHostPrefixMain",
    diagnostic: /Rails HHX URL attribute "href" starts a host with a literal "\/\/" prefix and lets a value finish it, so the value could turn the URL into/,
    what: "a literal host prefix that a value finishes",
  },
  {
    main: "InvalidSinkImageTagSlashPrefixMain",
    diagnostic: /Rails HHX <image_tag> source joins the literal prefix "\/" directly to a String value/,
    what: "a lone slash prefix before a String value as the image_tag source",
  },
  {
    // `root_path` returns "/", so the value has the same hazard.
    main: "InvalidSinkRouteHelperJoinMain",
    diagnostic: /Rails HHX <link_to> url joins a String value to a URL that can be exactly "\/" \(for example root_path\) with no literal path segment between them, so the value could turn the URL into/,
    what: "a String value joined directly to a route helper",
  },
  {
    main: "InvalidSinkRouteHelperSlashJoinMain",
    diagnostic: /Rails HHX URL attribute "href" joins a String value to a URL that can be exactly "\/" \(for example root_path\) with no literal path segment between them/,
    what: "a String value joined to a route helper by a lone slash",
  },
  {
    main: "InvalidSinkStyleExpressionMain",
    diagnostic: /Rails HHX attribute "style" must be a string literal or a rails\.action_view\.SafeCss: .*CSS injection.*SafeCss\.declarations\(\{property: value\}\).*SafeCss\.unchecked/,
    what: "a String expression in a style attribute",
  },
  {
    main: "InvalidSinkSafeCssPropertyMain",
    diagnostic: /SafeCss\.declarations property "color: red; background" is not a CSS property name/,
    what: "a SafeCss.declarations property name that carries a declaration",
  },
  {
    main: "InvalidSinkSrcdocExpressionMain",
    diagnostic: /Rails HHX attribute "srcdoc" must be a string literal: the browser parses the value as an HTML document.*src=\.\.\. from a Rails route/,
    what: "a String expression in srcdoc",
  },
  {
    main: "InvalidSinkSrcsetExpressionMain",
    diagnostic: /Rails HHX attribute "srcset" must be a string literal or a rails\.action_view\.SafeSrcset: .*SafeSrcset\.candidates\(.*SafeSrcset\.unchecked/,
    what: "a String expression in srcset",
  },
  {
    main: "InvalidSinkSrcsetLiteralScriptUrlMain",
    diagnostic: /Rails HHX attribute "srcset" must not use the "javascript:" scheme in a candidate URL/,
    what: "a literal srcset candidate with a script scheme",
  },
  {
    // The builder takes a literal or a SafeUrl, so Haxe reports a type error.
    main: "InvalidSinkSafeSrcsetPlainUrlMain",
    diagnostic: /String should be rails\.action_view\.SafeUrl/,
    what: "a plain String URL in SafeSrcset.candidates",
  },
  {
    // A scheme allow-list does not make a user-chosen script source safe.
    main: "InvalidSinkScriptSrcCheckedUrlMain",
    diagnostic: /Rails HHX <script> attribute "src" must be a string literal or a rails\.action_view\.TrustedScript: .*SafeUrl\.checked cannot make a user-chosen script source safe.*TrustedScript\.unchecked/,
    what: "a SafeUrl.checked value as a <script> src",
  },
  {
    main: "InvalidSinkJavascriptIncludeSourceMain",
    diagnostic: /Rails HHX <javascript_include_tag> source must be a string literal or a rails\.action_view\.TrustedScript: .*literal asset path.*TrustedScript\.unchecked/,
    what: "a String expression as the javascript_include_tag source",
  },
  {
    main: "InvalidSinkImageTagSourceMain",
    diagnostic: /Rails HHX <image_tag> source cannot take an arbitrary String expression: .*SafeUrl\.checked\(value\)/,
    what: "a String expression as the image_tag source",
  },
  {
    main: "InvalidSinkAudioTagSourceMain",
    diagnostic: /Rails HHX <audio_tag> source cannot take an arbitrary String expression: .*SafeUrl\.checked\(value\)/,
    what: "a String expression as the audio_tag source",
  },
  {
    main: "InvalidSinkAutoDiscoveryUrlMain",
    diagnostic: /Rails HHX <auto_discovery_link_tag> url cannot take an arbitrary String expression: .*SafeUrl\.checked\(value\)/,
    what: "a String expression as the auto_discovery_link_tag URL",
  },
  {
    main: "InvalidExpressionMarkupValueMain",
    diagnostic: /Rails HHX cannot print HtmlNode\.JavascriptTag \(H\.javascriptTag\) inside a text or attribute expression: .*Write it as child markup/,
    what: "an H.* markup call inside an attribute expression",
  },
  {
    main: "InvalidExpressionNoEmitCallMain",
    diagnostic: /Rails HHX cannot print the call views\.CompileTimeLabels\.label inside a template expression: the type is compile-time-only \(@:rubyNoEmit\).*static view helper/,
    what: "a static call on a compile-time-only type inside a template expression",
  },
]) {
  const result = compile(invalidOutputDir, {
    classPath: negative.classPath ?? join(fixtureDir, "invalid_src"),
    main: negative.main,
    allowFailure: true,
  });
  if (result.status === 0) {
    fail(`Expected ${negative.what} to fail compilation.`);
  }
  if (!negative.diagnostic.test(result.stderr + result.stdout)) {
    process.stdout.write(result.stdout);
    process.stderr.write(result.stderr);
    fail(`Compilation of ${negative.what} failed for an unexpected reason.`);
  }
}

checkTypedAttributeNames();

console.log("[rails-literal-escaping] OK");

// Compiles one view that returns `markup` and gives its ERB or its message,
// without the position, which the two spellings do not share.
function compileMarkup(markup) {
  writeFileSync(join(typedNameDir, "src", "NameView.hx"), `import rails.action_view.HtmlNode;

@:railsTemplate("names/_view")
@:railsTemplateAst("render")
class NameView {
	static inline final own = "data-own";

	static function main() {}

	public static function render(locals:{value:String}):HtmlNode {
		return ${markup};
	}
}
`);
  const outputRoot = join(typedNameDir, "out");
  rmSync(outputRoot, { force: true, recursive: true });
  const result = compile(outputRoot, { classPath: join(typedNameDir, "src"), main: "NameView", allowFailure: true });
  if (result.status === 0) return { erb: readFileSync(join(outputRoot, "app", "views", "names", "_view.html.erb"), "utf8") };
  const lines = result.stderr.trim().split("\n");
  if (lines.length !== 1 || !/NameView\.hx:11: /.test(lines[0])) {
    fail(`Expected one message at the view for ${markup}, got:\n${result.stderr}`);
  }
  return { message: lines[0].replace(/^.*?NameView\.hx:11: characters \d+-\d+ : /, "") };
}

function checkTypedAttributeNames() {
  mkdirSync(join(typedNameDir, "src"), { recursive: true });
  writeFileSync(join(typedNameDir, "src", "Hooks.hx"), `class Hooks {
	public static inline final flash = "data-flash";
	public static inline var typed:HookName = "data-typed";
	public static final slow = "data-slow";
	public static final alias = slow;
	public static inline final click = "onclick";
	public static inline final href = "href";
	public static inline final style = "style";
	public static inline final url = "url";
	public static inline final other = "other";
	public static inline final spaced = "data x";
	public static inline final count = 3;
	public static var changing = "data-changing";
}

abstract HookName(String) from String to String {}

enum abstract HookToken(String) to String {
	var Scroll = "data-scroll";
}
`);
  const accepted = [
    [
      '<div ${Hooks.flash} ${Hooks.typed}="v" ${Hooks.alias}=${locals.value} ${Hooks.HookToken.Scroll} ${NameView.own}><link_to ${Hooks.url}="/x" ${Hooks.flash}>a</link_to></div>',
      '<div data-flash data-typed="v" data-slow=${locals.value} data-scroll data-own><link_to url="/x" data-flash>a</link_to></div>',
    ],
  ];
  // The rules of a literal name: script, URL and style sinks, and the
  // attributes that a helper tag knows.
  const refused = [
    ["<div ${Hooks.click}=${locals.value}></div>", "<div onclick=${locals.value}></div>", /event-handler attribute "onclick"/],
    ['<a ${Hooks.href}="javascript:x">a</a>', '<a href="javascript:x">a</a>', /must not use the "javascript:" scheme/],
    ["<a ${Hooks.href}=${locals.value}>a</a>", "<a href=${locals.value}>a</a>", /URL attribute "href" cannot take an arbitrary String/],
    ["<p ${Hooks.style}=${locals.value}></p>", "<p style=${locals.value}></p>", /attribute "style"/],
    ["<strip_tags html=${locals.value} ${Hooks.other} />", "<strip_tags html=${locals.value} other />", /does not accept attribute "other"/],
  ];
  for (const [typed, literal] of accepted) {
    const [left, right] = [compileMarkup(typed), compileMarkup(literal)];
    if (left.erb === undefined || left.erb !== right.erb) {
      fail(`A typed attribute name must give the ERB of the written name.\n${JSON.stringify(left)}\n${JSON.stringify(right)}`);
    }
  }
  for (const [typed, literal, pattern] of refused) {
    const [left, right] = [compileMarkup(typed), compileMarkup(literal)];
    if (left.message === undefined || left.message !== right.message || !pattern.test(left.message)) {
      fail(`A typed attribute name must get the rule of the written name.\n${JSON.stringify(left)}\n${JSON.stringify(right)}`);
    }
  }
  const notConstant = /^\[RHX2044\] The attribute name in \$\{\.\.\.\} must be a String constant of a class/;
  for (const [markup, pattern] of [
    ["<div ${locals.value}></div>", notConstant],
    ["<div ${own}></div>", notConstant],
    ["<div ${Hooks.changing}></div>", notConstant],
    ["<div ${Hooks.count}></div>", notConstant],
    ['<div ${"data-x"}></div>', notConstant],
    ["<div ${Hooks.spaced}></div>", /^\[RHX2044\] The attribute name in \$\{\.\.\.\} is "data x", which is not an attribute name/],
    ["<div ${Hooks.flsh}></div>", /^Class<Hooks> has no field flsh \(Suggestion: flash\)$/],
    ["<div ${Hooks.flash} data-flash></div>", /attribute "data-flash" is on this tag twice/],
  ]) {
    const { message } = compileMarkup(markup);
    if (message === undefined || !pattern.test(message)) fail(`${markup} gave ${JSON.stringify(message)}, expected ${pattern}.`);
  }
}

function checkUrlOrigins() {
  const pinned = compile(join(urlOriginOutputDir, "pinned"), {
    classPath: urlOriginSourceDir,
    main: "UrlOriginMain",
    defines: ["reflaxe_ruby_strict_url_origins"],
  });
  if (/Warning/.test(pinned.stdout + pinned.stderr)) {
    process.stderr.write(pinned.stderr);
    fail("A URL whose host the source fixes must compile without a warning.");
  }
  // Each value tries to change the host, or the scheme, of the URL around it.
  const hostile = [
    ".evil.example",
    "@evil.example",
    "/evil.example",
    "//evil.example",
    "\\\\evil.example",
    "\t//evil.example",
    ":80@evil.example",
    "../../../evil.example",
    "https://evil.example/x",
    "javascript:alert(1)",
    "evil.example/#",
  ];
  const lists = renderUrls("pinned", "_pinned", hostile);
  for (const [index, urls] of lists.entries()) {
    const checkedUrls = urls.filter((entry) => entry.expected !== null);
    if (checkedUrls.length !== 38) {
      fail(`Expected 38 rendered URLs in views.PinnedUrlView, got ${checkedUrls.length}.`);
    }
    for (const entry of checkedUrls) {
      const label = `${JSON.stringify(entry.url)} for the value ${JSON.stringify(hostile[index])}`;
      const free = entry.expected === "any" || entry.expected === "reviewed";
      const url = resolveUrl(entry.url);
      if (free ? url !== null && !/^(https?|mailto|tel):$/.test(url.protocol) : url === null || url.hostname !== entry.expected) {
        fail(`The URL ${label} must keep ${free ? "a safe scheme" : `the host ${entry.expected}`}, got ${url}.`);
      }
    }
  }

  const open = compile(join(urlOriginOutputDir, "open"), { classPath: urlOriginSourceDir, main: "OpenHostMain" });
  const viewLines = readFileSync(join(urlOriginSourceDir, "views", "OpenHostView.hx"), "utf8").split("\n");
  const expectedLines = viewLines.flatMap((line, index) => (/ id="/.test(line) ? [index + 1] : []));
  const warnedLines = [...open.stderr.matchAll(/OpenHostView\.hx:(\d+): .* Warning : \[RHX2041\] Rails HHX /g)].map((match) => Number(match[1]));
  if (expectedLines.length !== 20 || warnedLines.join() !== expectedLines.join()) {
    process.stderr.write(open.stderr);
    fail(`Each element of views.OpenHostView must have one RHX2041 warning, expected lines ${expectedLines}, got ${warnedLines}.`);
  }
  // Every warning is about a real change of the host.
  const reaches = {
    host: [".evil.example", "example.com.evil.example"],
    "host-interpolated": ["@evil.example", "evil.example"],
    "host-missing": ["//evil.example", "evil.example"],
    "host-slashes": ["evil.example/", "evil.example"],
    "host-port": ["80@evil.example", "evil.example"],
    "three-slashes": ["evil.example", "evil.example"],
    word: ["x:y", ""],
    "branch-host": [".evil.example", "h.evil.example"],
    "branch-number": [".evil.example", "3000.evil.example"],
    "root-number": ["x.evil.example", "3000-x.evil.example"],
    "host-image": ["@evil.example", "evil.example"],
    root: ["a", "notes"],
    "root-literal": ["a", "notes"],
    glob: ["/evil.example/x", "evil.example"],
    "glob-model": ["/evil.example/x", "evil.example"],
    rel: ["https://evil.example/x.css", "evil.example"],
    theme: ["https://evil.example/x.css", "evil.example"],
    refresh: ["https://evil.example/", "evil.example"],
    "refresh-whole": ["0;url=https://evil.example/", "evil.example"],
    "refresh-slash": ["/evil.example", "evil.example"],
  };
  for (const [id, [value, host]] of Object.entries(reaches)) {
    const [urls] = renderUrls("open", "_open_host", [value]);
    const entry = urls.find((candidate) => candidate.id === id);
    if (!entry || resolveUrl(entry.url)?.hostname !== host) {
      fail(`views.OpenHostView #${id} was expected to reach ${host} with ${JSON.stringify(value)}, got ${JSON.stringify(entry)}.`);
    }
  }
  const strict = compile(invalidOutputDir, {
    classPath: urlOriginSourceDir,
    main: "OpenHostMain",
    defines: ["reflaxe_ruby_strict_url_origins"],
    allowFailure: true,
  });
  if (strict.status === 0 || !/OpenHostView\.hx:\d+: characters \d+-\d+ : \[RHX2041\] Rails HHX /.test(strict.stderr)) {
    process.stderr.write(strict.stderr);
    fail("-D reflaxe_ruby_strict_url_origins must make RHX2041 an error.");
  }

  const selects = (attribute, content) =>
    new RegExp(`ContentSinkView\\.hx:\\d+: .*Rails HHX URL attribute "${attribute}" selects ${content}.*SafeUrl\\.unchecked\\(SafeUrl\\.checked\\(value\\)\\)`);
  const script = (attribute) => new RegExp(`Rails HHX <script> attribute "${attribute}" must be a string literal or a rails\\.action_view\\.TrustedScript`);
  const sinks = {
    stylesheet: selects("href", "a stylesheet of the page"),
    stylesheet_helper: selects("href", "a stylesheet of the page"),
    // The advice for a plain String must not name SafeUrl.checked here.
    iframe_string: /URL attribute "src" cannot take an arbitrary String expression: (?!.*SafeUrl\.checked).*SafeUrl\.unchecked\(value\)/,
    base: selects("href", "the host of every relative URL of the page"),
    turbo_frame: selects("src", "the HTML that Turbo puts into the page"),
    turbo_stream_source: selects("src", "the Turbo Stream actions"),
    svg_script: script("href"),
    script_helper: script("src"),
    after_branch: /URL attribute "href" cannot take an arbitrary String expression/,
    after_branch_slashes: /URL attribute "href" starts a host with a literal "\/\/" prefix/,
    after_branch_more_slashes: /URL attribute "href" starts a host with a literal "\/\/" prefix/,
    after_branch_script: /URL attribute "href" cannot take an arbitrary String expression/,
  };
  const frames = {
    iframe: ["src", "the page inside the frame"],
    iframe_branch: ["src", "the page inside the frame"],
    frame: ["src", "the page inside the frame"],
    object: ["data", "an embedded document"],
    embed: ["src", "an embedded document"],
  };
  for (const [sink, [attribute, content]] of Object.entries(frames)) {
    const text = `\\[RHX2041\\] Rails HHX URL attribute "${attribute}" can select ${content}: SafeUrl\\.checked\\(\\.\\.\\.\\) accepts every host.*SafeUrl\\.unchecked\\(SafeUrl\\.checked\\(value\\)\\)`;
    const options = { classPath: urlOriginSourceDir, main: "ContentSinkMain" };
    const warned = compile(join(urlOriginOutputDir, "frame"), { ...options, defines: [`content_sink=${sink}`] });
    if (!new RegExp(`Warning : ${text}`).test(warned.stderr)) {
      process.stderr.write(warned.stderr);
      fail(`A user-chosen URL in "${sink}" did not give the RHX2041 warning.`);
    }
    const refused = compile(invalidOutputDir, {
      ...options,
      defines: [`content_sink=${sink}`, "reflaxe_ruby_strict_url_origins"],
      allowFailure: true,
    });
    if (refused.status === 0 || !new RegExp(`characters \\d+-\\d+ : ${text}`).test(refused.stderr)) {
      process.stderr.write(refused.stderr);
      fail(`-D reflaxe_ruby_strict_url_origins must refuse a user-chosen URL in "${sink}".`);
    }
  }
  for (const [sink, diagnostic] of Object.entries(sinks)) {
    const result = compile(invalidOutputDir, {
      classPath: urlOriginSourceDir,
      main: "ContentSinkMain",
      defines: [`content_sink=${sink}`],
      allowFailure: true,
    });
    if (result.status === 0 || !diagnostic.test(result.stderr)) {
      process.stderr.write(result.stderr);
      fail(`A user-chosen URL at the content sink "${sink}" did not fail with the documented diagnostic.`);
    }
  }
}

/** The URLs of one view of `url_origin_src`, rendered once for each value. */
function renderUrls(output, view, values) {
  const template = join(urlOriginOutputDir, output, "app", "views", "origin", `${view}.html.erb`);
  const result = run("ruby", [join(fixtureDir, "render_url_origin.rb"), template, ...values]);
  if (result.status !== 0) {
    process.stderr.write(result.stderr);
    fail(`Rendering ${view} failed.`);
  }
  return JSON.parse(result.stdout);
}

/** A URL as the browser resolves it on a page of the app, or null when it is invalid. */
function resolveUrl(url) {
  return URL.canParse(url, "https://app.test/page") ? new URL(url, "https://app.test/page") : null;
}

function compile(targetDir, options) {
  const result = run("haxe", [
    "-D",
    `ruby_output=${targetDir}`,
    "-D",
    "reflaxe_runtime",
    "-D",
    "reflaxe_ruby_strict_examples",
    "-D",
    "reflaxe_ruby_rails",
    ...(options.defines ?? []).flatMap((define) => ["-D", define]),
    "-cp",
    join(root, "src"),
    "-cp",
    options.classPath,
    "-cp",
    reflaxeSrc,
    "--macro",
    "reflaxe.ruby.CompilerBootstrap.Start()",
    "--macro",
    "reflaxe.ruby.CompilerInit.Start()",
    "-main",
    options.main,
  ]);
  if (result.status !== 0 && !options.allowFailure) {
    process.stdout.write(result.stdout);
    process.stderr.write(result.stderr);
    process.exit(result.status ?? 1);
  }
  return result;
}

function run(command, args) {
  const result = spawnSync(command, args, { cwd: root, encoding: "utf8" });
  if (result.error) {
    fail(`${command} failed to start: ${result.error.message}`);
  }
  return result;
}

function fail(message) {
  console.error(`[rails-literal-escaping] ${message}`);
  process.exit(1);
}
