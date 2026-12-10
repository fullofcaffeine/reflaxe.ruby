# ActionMailer Example

A Haxe-authored mailer with HHX templates, typed mail options and typed
mailer params.

## What It Shows

- `mailers/UserMailer.hx` emits a normal `ActionMailer::Base` subclass with
  `mail(to:, from:, subject:) do |format| ... end`.
- `views/WelcomeEmailHtmlView.hx` and `views/WelcomeEmailTextView.hx` are HHX
  templates. The compiler writes them as ERB.
- `@:railsMailerParams(WelcomeMailerParams)` generates a typed
  `UserMailer.withParams(...)` for Rails `UserMailer.with(...)`.
- `previews/UserMailerPreview.hx` is a mailer preview.

## The Mistake It Prevents

A mail template that reads a local the mailer did not pass.

In a plain Rails app, the template raises when the mail renders. With
`deliver_later`, that happens inside a background job.
(This is general Rails knowledge. This repository does not test it.)

Try it: in `UserMailer.welcome`, delete `productName: "RailsHx"` from `locals`.
The compile fails:

```text
Object requires field productName
```

## Run It

```bash
npm run test:action-mailer
```

The smoke test compiles the example, checks the generated Ruby, and compiles
the invalid fixtures in
`scripts/ci/action-mailer-smoke.js`. Each invalid fixture must fail.

To see the error yourself, make the edit above. Then use the compile command
in [`examples/README.md`](../README.md#compile-one-example) with
`-D reflaxe_ruby_rails`.

## Generated Output

The reviewed output is in `test/snapshots/m1/action_mailer`:

- `app/mailers/user_mailer.rb`
- `app/views/mailers/user_mailer/welcome.html.erb`
- `app/views/mailers/user_mailer/welcome.text.erb`
- `test/mailers/previews/user_mailer_preview.rb`

`npm run test:snapshots` compares a fresh compile with these files.

## Limits

- The call site still writes an ascription:
  `(Template.of(WelcomeEmailHtmlView) : Template<WelcomeEmailLocals>)`.
  Since `haxe_ruby-jlqg.64`, `Template.of` reads the view's `render(locals)`
  parameter type, so the ascription is redundant and a mismatched one is a
  compile error. Removing it is tracked in `haxe_ruby-5ef1.26`.
- `Main.hx` does not import the preview, because Rails loads a preview by
  path. `npm run test:examples-compile` and the snapshot test both add the
  `previews` package to the compile.
- This example does not deliver mail. The Rails runtime tests own that.
