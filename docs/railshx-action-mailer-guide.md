# RailsHx ActionMailer Guide

RailsHx mailers are Haxe-authored Rails mailers. The compiler emits ordinary
`ActionMailer::Base` subclasses and ordinary ERB templates under `app/views`;
HHX and macros are the typed authoring layer, not a replacement mail runtime.

## The Short Form

`mailViews` builds a mail from its view classes. `import
rails.macros.MailerDsl.*` brings it:

```haxe
@:railsMailer
@:railsMailerParams(UserMailerParams)
class UserMailer extends rails.action_mailer.Base {
	static final lifecycle = {
		defaults({from: "railshx@example.test"});
	};

	public function welcome():MessageDelivery {
		var user = param(p.user);
		return mailViews({to: user.email, subject: "Welcome"}, {html: WelcomeEmailHtmlView, text: WelcomeEmailTextView},
			{name: user.name, roleLabel: user.roleLabel()});
	}
}
```

- The second argument names the view of each part: `html`, `text`, or both.
- The third argument has the locals of both views. Each view gets the ones that
  it declares. Haxe evaluates each value once. Leave the argument out when the
  views have no locals.
- A missing local, or one that no view declares, is an error (`RHX2009`). Rails
  reports a missing local when a job renders the mail.
- The view of the `text` part has a path that ends with `.text.erb`. Another
  view is an error. Rails would raise `ActionView::MissingTemplate`.

The output is the same `mail(...) do |format|` block as the block of
`MailerMacro.mailMultipart`, which stays available. Use `MailerMacro` for a
`Template.existing(...)` reference to a Rails-owned ERB file, or for different
locals in each part.

## Mailer Classes

Annotate a Haxe class with `@:railsMailer` and extend
`rails.action_mailer.Base`:

```haxe
import rails.action_mailer.MailAddress;
import rails.action_mailer.AttachmentValue;
import rails.action_mailer.MailLayout;

@:railsMailer
class UserMailer extends rails.action_mailer.Base {
	public function welcome(email:String, name:String, message:String):Void {
		var locals:WelcomeEmailLocals = {
			name: name,
			message: message,
			productName: "RailsHx"
		};

		attachments().add("welcome.txt", message);
		attachments().inlineAttachments().add("welcome.csv",
			AttachmentValue.content("name,message\n" + name + "," + message, {
				mimeType: "text/csv"
			}));
		MailerMacro.mailMultipart(this, {
			to: email,
			from: "team@example.test",
			cc: ["ops@example.test"],
			replyTo: MailAddress.one("reply@example.test"),
			subject: "Welcome to typed RailsHx mail",
			layout: MailLayout.none()
		}, Template.of(WelcomeEmailHtmlView), locals,
			Template.of(WelcomeEmailTextView), locals);
	}
}
```

Generated Ruby stays Rails-shaped:

```ruby
class UserMailer < ActionMailer::Base
  def welcome(email, name, message)
    attachments["welcome.txt"] = message
    attachments.inline["welcome.csv"] = { content: "name,message\n#{name},#{message}",
      mime_type: "text/csv" }
    mail(to: email, from: "team@example.test", cc: ["ops@example.test"],
      reply_to: "reply@example.test", subject: "Welcome to typed RailsHx mail",
      layout: false) do |format|
      format.html { render(template: "mailers/user_mailer/welcome", locals: {...}) }
      format.text { render(template: "mailers/user_mailer/welcome", locals: {...}) }
    end
  end
end
```

A mail action cannot have the Ruby name `new` (`@:native("new")`). Rails
sends mail through a call on the mailer class, `UserMailer.welcome(...)`, which
ActionMailer turns into a call of the action. `UserMailer.new(...)` is the
Ruby method that creates the mailer, so it never reaches an action named
`new`. The compiler stops with
[`RHX2022`](diagnostic-codes.md); rename the action, and pass
`templateName: "new"` to `mail(...)` if the template must keep that name.

### Mail Actions And Private Methods

Every public instance method of a mailer is a mail action: ActionMailer's
class-level `method_missing` turns `UserMailer.name(...)` into a delivery of
any name in the mailer's `action_methods`. Declare helpers without `public`. The
compiler emits each private Haxe instance method below one Ruby `private`
line, so it is not an action, and `UserMailer.attach_welcome_files(...)` raises
`NoMethodError` instead of building a message from the helper:

```ruby
class UserMailer < ActionMailer::Base
  def welcome(email, name, message)
    self.attach_welcome_files(name, message)
    ...
  end
  private
  def attach_welcome_files(name, message)
    self.attachments()["welcome.txt"] = message
    ...
  end
end
```

The accessors of instance variables follow the same rule. The compiler
declares a private Haxe variable with `attr_accessor` below the `private`
line, so `TallyMailer.product_name = "x"` raises `NoMethodError`, and the mail
action still sets and reads `self.product_name`; templates still read
`@product_name`. Earlier releases declared the accessors public, and
ActionMailer listed `product_name` and `product_name=` as mail actions
(`haxe_ruby-fj0j.43`). A variable that you declare `public` with a public
writer stays public, and the compiler warns (`RHX2033`);
`-D reflaxe_ruby_strict_public_artifact_variables` makes the warning an
error.

A `@:railsMailerPreview` class follows the same rule: Rails lists each public
instance method as a preview (`ActionMailer::Preview.emails`), and a private
helper, which may take arguments, is not one. Earlier releases emitted every
method as public (`haxe_ruby-fj0j.41`). `npm run test:action-mailer` checks the
mailer's action list and the preview list in Rails.

## Lifecycle Callbacks And Defaults

ActionMailer's class macros `default`, `before_action`, `after_action`,
`around_action`, `before_deliver`, `after_deliver`, `around_deliver`, and
`rescue_from` have a typed form in the contextual lifecycle block that
controllers and jobs use (`haxe_ruby-5ef1.49`). Haxe class bodies cannot hold
naked calls, so the declarations go in `static final lifecycle = { ... }`,
with `import rails.macros.MailerDsl.*`:

```haxe
import rails.active_support.EventName;
import rails.active_support.Notifications;
import rails.macros.MailerDsl.*;

typedef MailActionPayload = {
	var action:String;
}

@:railsMailer
class UserMailer extends rails.action_mailer.Base {
	static final lifecycle = {
		defaults({from: "team@example.test", replyTo: "reply@example.test"});
		beforeAction(attachTerms);
		aroundAction(instrumentAction, {only: [welcomeFromParams]});
	};

	// public mail actions welcome(...) and welcomeFromParams() ...

	function attachTerms():Void {
		attachments().add("terms.txt", "Typed RailsHx mail terms.");
	}

	@:rubyBlockArg
	function instrumentAction(action:Void->Void):Void {
		var event:EventName<MailActionPayload> = EventName.named("mail_action.user_mailer");
		Notifications.instrument(event, {action: actionName()}, () -> action());
	}
}
```

The compiler erases the field into ordinary Rails class macros:

```ruby
class UserMailer < ActionMailer::Base
  default from: "team@example.test", reply_to: "reply@example.test"
  before_action :attach_terms
  around_action :instrument_action, only: [:welcome_from_params]
  ...
  private
  def attach_terms()
    self.attachments()["terms.txt"] = "Typed RailsHx mail terms."
  end
  def instrument_action(&action)
    ...
    ActiveSupport::Notifications.instrument(event, {action: self.action_name()}) { action.call() }
  end
end
```

`MailerDsl` checks each declaration at compile time:

- A callback names a private instance method of the mailer or of a Haxe
  superclass. A missing name, a method of another class
  (`beforeAction(Helpers.setup)`), a static method, a variable, or a public
  method is an error (`RHX2031`). ActionMailer makes every public instance
  method a mail action, so a public callback would also be one.
- `beforeAction` and `afterAction` methods take no arguments, because Rails
  calls them without any. An `aroundAction` method has `@:rubyBlockArg` and
  one `Void->Void` argument: Rails passes the mail action as the block, and
  calling the argument runs it. Without the block the action never runs.
- `{only: [...]}` and `{except: [...]}` name mail actions, which are the
  public instance methods of the mailer. A missing or private name is an
  error (`RHX2031`); Rails would never match it.
- `defaults({...})` takes the typed header options of
  `rails.action_mailer.MailDefaults`: `from`, `replyTo`, `to`, `cc`, `bcc`
  (each a `MailAddress`: a `String` or `Array<String>`), `subject`,
  `returnPath`, `charset`, `contentType`, `mimeVersion` (`String`), and
  `partsOrder` (`Array<String>`). Each Haxe key lowers to its Rails option in
  snake_case (`replyTo` to `reply_to`). An unknown key, a header that two
  `defaults` declarations set, or a value that is not known at compile time
  is an error (`RHX2032`); a value of the wrong type is an ordinary Haxe type
  error. A value is a literal, a `static inline final` constant, or a method
  (see [Defaults For Each Message](#defaults-for-each-message)). A header that
  `mail(...)` passes wins over the default.

`actionName()` returns Rails' `action_name`, the Ruby name of the mail action
that is running, so a callback can tell the actions apart.

Rails creates the mailer object for each message itself, so RailsHx emits no
constructor: constructor code, or an instance variable with an initial value,
is an error (`RHX2029`) that points at a `beforeAction` callback. A mailer
without a `lifecycle` field emits what it emitted before.

### Defaults For Each Message

Name a private method without arguments to compute a default. Rails calls it
for each message that does not pass the header:

```haxe
static final lifecycle = {
	defaults({from: accountAddress, replyTo: "support@example.test"});
};

function accountAddress():String {
	return param(p.account) + "@example.test";
}
```

```ruby
default from: -> { account_address() }, reply_to: "support@example.test"
```

The method returns the type of the header. A method that returns an `Int` for
`from` does not compile.

### Delivery Callbacks

`beforeDeliver`, `afterDeliver`, and `aroundDeliver` run around the delivery,
after the mail action has built the message. `message()` reads that message.
`Callbacks.abort()` in a `beforeDeliver` method is Rails' `throw :abort`: Rails
does not send the mail.

```haxe
import rails.active_support.Callbacks;

static final lifecycle = {
	beforeDeliver(stopBlocked);
	afterDeliver(recordDelivery);
	aroundDeliver(timeDelivery);
};

function stopBlocked():Void {
	var to = message().to();
	if (to != null && to.contains("blocked@example.test")) {
		Callbacks.abort();
	}
}

@:rubyBlockArg
function timeDelivery(delivery:Void->Void):Void {
	delivery();
}
```

The methods follow the rules of the action callbacks. There are no options.
Rails accepts `only:` and `except:` here, ignores them, and runs the callback
for each message. So RailsHx reports them (`RHX2031`). Test `actionName()` in
the method.

`deliverNow()` runs these callbacks also when a `rescueFrom` method handled an
exception of the mail action. There is no message then, so `message().to()` is
null.

### Exceptions

`rescueFrom` names a private method for an exception of a mail action or of a
delivery. The method takes no argument, or the exception:

```haxe
static final lifecycle = {
	rescueFrom(RecordNotFound, recordMissing);
	rescueFromNamed("Net::SMTPServerBusy", recordBusyServer);
};

function recordMissing(error:RecordNotFound):Void {
	trace(error.message());
}

function recordBusyServer():Void {}
```

```ruby
rescue_from ActiveRecord::RecordNotFound, with: :record_missing
rescue_from Net::SMTPServerBusy, with: :record_busy_server
```

Haxe checks that the argument type fits the exception. `rescueFromNamed` takes
the Ruby name of an exception class that has no Haxe extern. Ruby checks that
name when it loads the mailer.

Rails handled the exception, so the delivery job does not run again.

`rescueFrom(DeserializationError, ...)` is an error. Rails raises this exception
before it creates the mailer, so it cannot call a method of the mailer. Send
such a mail from a job with `discardOn(DeserializationError)`, as
`SendWelcomeEmailJob` of the todoapp does.

`npm run test:action-mailer` compiles a fixture for each rejected
declaration and, in the Rails runtime lane, checks that Rails applies the
defaults, runs the callbacks in order, keeps the around callback off the
action that `only` leaves out, and builds the message inside it. It also runs
the delivery callbacks, `rescueFrom`, and the computed defaults of
`test/fixtures/rails_mailer_lifecycle`. The `rails_mailer_lifecycle` snapshot
pins every header option. `npm run test:negative -- rails_mailers` has the
declarations of the delivery part that must not compile.

## Typed Templates

Mailer templates use the same Rails HHX path as ActionView:

```haxe
@:railsTemplate("mailers/user_mailer/welcome")
class WelcomeEmailHtmlView {
	public static function render(name:String, message:String, productName:String):HtmlNode {
		return <section>
			<p>Hello ${name},</p>
			<h1>${productName} mailers are typed.</h1>
			<p>${message}</p>
		</section>;
	}
}
```

`Template.of(ViewClass)` checks that the view class exists and is annotated with
`@:railsTemplate`, and [carries the locals type](railshx-typed-views.md#template-references-carry-the-locals-type)
that the view declares. `MailerMacro.mailHtml`,
`MailerMacro.mailText`, and `MailerMacro.mailMultipart` check the locals value
against `Template<TLocals>` before Ruby is emitted, then lower Haxe camelCase
locals such as `productName` to Rails locals such as `product_name`.

A local that the view does not declare is warning `RHX2009`, and an error with
`-D reflaxe_ruby_strict_undeclared_locals`. See
[Rendering Typed Templates](railshx-controller-guide.md#rendering-typed-templates).

A `render({template: "path", locals: {...}})` written by hand inside a mail
format block has no `Template<TLocals>` to check the locals against, so Rails
reports a missing local only when the mail renders. Earlier releases typed
`MailRenderOptions.locals` as `Dynamic`. Such code still compiles in major 1,
with a deprecation warning (`WDeprecated`) that names the `MailerMacro`
forms, and emits the same Ruby. Write `MailRenderLocals.unchecked({...})` to
keep the unchecked render on purpose, and compile with
`-D reflaxe_ruby_strict_mail_render_locals` to make the implicit form an
error. A scalar such as `locals: 3`, which Rails rejects at render time, is a
compile error. This is the mailer form of the controller rule for
`RenderLocals`.

## Typed Mail Options And Attachments

`MailOptions` keeps common Rails kwargs typed while still lowering to normal
ActionMailer keyword arguments:

- `to`, `from`, `cc`, `bcc`, and `replyTo` use `MailAddress`, which accepts a
  single `String` or `Array<String>`.
- `layout` uses `MailLayout`, with `MailLayout.none()` lowering to `layout:
  false`.
- arbitrary recipient/layout objects require `MailAddress.unchecked(...)` or
  `MailLayout.unchecked(...)` at a reviewed interop boundary.

Mailer attachments use typed Rails-shaped values:

- `attachments().add(name, "body")` emits Rails' standard
  `attachments["name"] = body`.
- `attachments().add(name, AttachmentValue.content(body, {mimeType:
  "text/csv"}))` emits Rails' attachment hash form with `content:` and
  `mime_type:`.
- `attachments().inlineAttachments().add(...)` emits Rails'
  `attachments.inline[...] = ...` API for inline attachments.
- unusual ActionMailer-owned shapes should use
  `attachments().addUnchecked(name, value)` or `AttachmentValue.unchecked(...)`
  at an explicit interop boundary.

## Runtime Strategy

`npm run test:action-mailer` is both the fast compiler/static lane and, when a
Rails bundle is available, a generated Rails runtime lane. The static pass
checks:

- `@:railsMailer` emits an `ActionMailer::Base` subclass.
- `mail(...)` object literals lower to Ruby keyword args.
- recipient/layout options reject object-shaped raw values unless an explicit
  unchecked wrapper is used.
- attachments lower to Rails' attachment proxy, support typed string/hash/inline
  forms, and reject arbitrary object-shaped values on the typed `add(...)` path.
- multipart format blocks render checked templates and locals.
- generated HTML and text ERB files exist.
- bad template locals fail during Haxe compilation.

The runtime pass materializes a tiny Rails app, requires the generated mailer,
and runs Rails tests against the real `ActionMailer::Base` behavior:

- `Mailers::UserMailer.welcome(...)` builds a multipart message.
- `to`, `from`, `cc`, `reply_to`, and `subject` are asserted through the Rails
  mail object.
- HTML and text bodies render the HHX-authored ERB templates with checked
  locals.
- `attachments().add(...)` and `attachments().inlineAttachments().add(...)`
  produce real ActionMailer attachments, including typed content-type metadata.
- `deliver_now` writes to the Rails test delivery collection.
- the typed `defaults(...)` headers apply, the `beforeAction` and
  `aroundAction` callbacks are in the Rails callback chain and run, and
  `only:` scopes the around callback to its action.

If the generated app bundle is unavailable, the local fast lane prints a staged
skip so compiler work stays lightweight. `REQUIRE_RAILS=1 npm run
test:rails-runtime` includes `test:action-mailer` and makes missing Rails
runtime dependencies fail instead of silently skipping.

## Parameterized Mailers And Previews

Rails parameterized mailers are supported through a typed Rails-shaped seam:
declare a typed params object, attach it with `@:railsMailerParams(...)`, and
read values inside the mailer through generated `p.<field>` tokens. The build
macro generates a checked `withParams(...)` facade for Rails' `.with(...)` class
API and typed `MailParam<T>` tokens for `params[:key]` reads, so Haxe call sites
get completion/type-checking while Ruby output stays ordinary ActionMailer.

```haxe
import rails.action_mailer.MessageDelivery;

typedef WelcomeMailerParams = {
	var email:String;
	var name:String;
	var message:String;
}

@:railsMailer
@:railsMailerParams(WelcomeMailerParams)
class UserMailer extends rails.action_mailer.Base {
	// The macro generates `withParams(...)` and `p.email` / `p.name` /
	// `p.message`. These Haxe fields emit no Ruby; they only type-check and
	// lower to Rails `.with(...)` and `params[:...]`.

	public function welcomeFromParams():MessageDelivery {
		var email = param(p.email);
		var name = param(p.name);
		var message = param(p.message);
		var locals:WelcomeEmailLocals = {
			name: name,
			message: message,
			productName: "RailsHx"
		};

		return MailerMacro.mailMultipart(this, {
			to: email,
			subject: "Welcome to typed RailsHx mail"
		}, Template.of(WelcomeEmailHtmlView), locals,
			Template.of(WelcomeEmailTextView), locals);
	}
}
```

The intended generated Ruby is ordinary Rails:

```ruby
class UserMailer < ActionMailer::Base
  def welcome_from_params
    email = params[:email]
    name = params[:name]
    message = params[:message]
    mail(to: email, subject: "Welcome to typed RailsHx mail") do |format|
      # Rails-native format render calls emitted by MailerMacro.
    end
  end
end
```

App code can call the Rails parameterized API without writing raw hashes:

```haxe
var queuedDelivery:rails.active_job.Base = UserMailer.withParams({
	email: user.email,
	name: user.name,
	message: "Typed params stay checked."
}).welcomeFromParams().deliverLater();
```

That call lowers to Rails' `UserMailer.with(email: ..., name: ..., message:
"...").welcome_from_params.deliver_later`, while Haxe checks that every
required param is present and has the expected type. `deliverLater()` returns a
typed `rails.active_job.Base` enqueue handle. Rails still owns the concrete
ActionMailer delivery job class, queue adapter, serialization, retries, and
execution.

Unchecked Rails parameterized-mailer escapes, if needed later, must be named
explicitly, for example `withUnchecked(...)`, and covered by the escape-hatch
audit. The canonical app-facing API is `@:railsMailerParams(...)`.

## ActiveJob Delivery Boundary

ActionMailer delivery through ActiveJob is intentionally Rails-native:

```haxe
var delivery:rails.active_job.Base = UserMailer.withParams({
	email: "reader@example.test",
	name: "Ada",
	message: "Queued through Rails ActiveJob."
}).welcomeFromParams().deliverLater();
```

RailsHx does not generate a parallel mail-delivery job runtime. The generated
Ruby is ordinary Rails:

```ruby
Mailers::UserMailer.with(
  email: "reader@example.test",
  name: "Ada",
  message: "Queued through Rails ActiveJob."
).welcome_from_params.deliver_later
```

Typed scheduling options such as `wait`, `waitUntil`, queue override, and
priority should be added as explicit typed follow-ups (`haxe_ruby-5ef1.6`)
rather than passed as raw hashes.

To scaffold this full shape in a Rails app, use the Rails-native generator:

```bash
bin/rails generate hxruby:mailer UserMailer welcome
bundle exec rake hxruby:compile
bin/rails test test/generated/mailers/user_mailer_haxe_test.rb
```

The generator writes Haxe-owned mailer source, typed HHX html/text templates, a
Haxe-authored preview, and a Haxe-authored Rails test. Rails still owns the
runtime: after compile, Rails discovers normal `ActionMailer::Base`,
`ActionMailer::Preview`, ERB templates, and Minitest artifacts.

`hxruby:mailer admin/notice` writes `mailers.admin.NoticeMailer`. Its views are in
`app/views/admin/notice_mailer/`, where Rails also finds them for a `mail` that
names no template. For the location of the other views, see
[Views where Rails looks for them](railshx-generator-workflows.md#views-where-rails-looks-for-them).

## Test A Mail

Rails builds a mail lazily. `UserMailer.withParams({...}).welcome()` returns an
object that has not run the mail action. The first read runs it and renders the
templates. So a test must read the mail; `notNil(mail)` passes even when a
template is missing. The generated test reads the subject, the recipients, and
both parts:

<!-- snippet: fragment -->
```haxe
var mail = UserMailer.withParams({email: "reader@example.test", name: "Reader", message: "Hi"}).welcome();

equal("Welcome from typed RailsHx", mail.subject());
equal(["reader@example.test"], mail.to());
includes(mail.htmlPart().body().decoded(), "<h1>Hello Reader</h1>");
includes(mail.textPart().body().decoded(), "Hello Reader");
```

`rails.action_mailer.MailMessage` declares the readers: `subject`, `to`,
`from`, `cc`, `bcc`, `replyTo`, `isMultipart`, `htmlPart`, `textPart`, and
`body`. `htmlPart()` and `textPart()` are `null` for a mail with one body.

A test of delivered mail reads `rails.test.MailDeliveries.all()`, the typed
`ActionMailer::Base.deliveries`. See `WelcomeMailHaxeTest` in
`examples/todoapp_rails` for a mail that a job sends when a user is created.

Preview classes can also be Haxe-authored and compiler-erased into normal
Rails preview artifacts:

```haxe
@:railsMailerPreview
class UserMailerPreview extends rails.action_mailer.Preview {
	public function welcome():rails.action_mailer.MessageDelivery {
		var user = User.previewFixture();
		return UserMailer.withParams({
			email: user.email,
			name: user.name,
			message: "Previewed through typed RailsHx params."
		}).welcomeFromParams();
	}
}
```

Rails finds the mailer of a preview by its name. When
`mailers.admin.NoticeMailer` exists, `previews.admin.NoticeMailerPreview` is
`Admin::NoticeMailerPreview`, with the page `/rails/mailers/admin/notice_mailer`.
Without such a mailer, the packages below `previews` have no effect on the name.

The compiler should emit `ActionMailer::Preview` subclasses under
`test/mailers/previews`, and the runtime lane loads the generated preview and
exercises the preview action in a tiny Rails app. Unsupported preview shapes,
dynamic parameter hashes, or Rails-owned preview files should remain explicit
adoption/interop boundaries until they have typed contracts.

## Current Production Boundary

The supported production path today is ordinary Rails mailer delivery from a
Haxe-authored `@:railsMailer`, typed mail kwargs, typed HHX HTML/text templates,
and typed string/hash/inline attachments through `attachments().add(...)`.

Parameterized mailers are supported for typed `.with(...)` call sites and typed
`params[:key]` reads inside Haxe-authored mailers. Haxe-authored preview classes
are supported as generated `ActionMailer::Preview` artifacts. The
`hxruby:mailer` generator can create the supported mailer/preview/test workflow.
`deliverLater()` is typed as the Rails ActiveJob enqueue seam. Unusual
attachment shapes and richer mailer/job options remain explicit interop or
follow-up surfaces (`haxe_ruby-5ef1.6`). Do not represent those as supported
just because the lower-level Rails API can be reached with unchecked interop.
