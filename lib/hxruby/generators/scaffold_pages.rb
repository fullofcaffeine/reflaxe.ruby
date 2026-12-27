# frozen_string_literal: true

require_relative "scaffold_resource"

module HXRuby
  module Generators
    # The controller with the seven actions of Rails and its views. The pages
    # show what `rails generate scaffold` shows.
    #
    # `hotwire` names the classes of `--hotwire`, or is nil.
    class ScaffoldPages
      def initialize(resource, hotwire: nil)
        @resource = resource
        @hotwire = hotwire
      end

      # Path to source of each page file.
      def sources
        controller = File.join(names.directory("src_haxe/controllers"), "#{names.controller}.hx")
        views = {
          "IndexView" => index_view,
          "ShowView" => show_view,
          "NewView" => new_view,
          "EditView" => edit_view,
          "FormView" => form_view,
          resource.record_view => record_view,
        }
        { controller => render_controller }.merge(views.transform_keys { |name| File.join(resource.views_dir, "#{name}.hx") })
      end

      # The body of `<for>` on the index page, which is also a `--hotwire` row.
      def row_lines
        [
          "<partial template=${#{resource.record_view}} locals=${{#{record}: #{record}}} />",
          "<p><link_to url=${#{resource.path(:show)}}>Show this #{resource.title}</link_to></p>",
        ]
      end

      private

      attr_reader :resource, :hotwire

      def names
        resource.names
      end

      def record
        resource.record
      end

      def model
        resource.model
      end

      def render_controller
        rows = resource.references
        imports = [
          resource.model_ref,
          *rows.map(&:ref),
          (ScaffoldResource::STATUS if resource.status == "Status"),
          "rails.macros.ControllerDsl.*",
          "routes.Routes",
          (hotwire.contract_ref if hotwire),
          *%w[EditView IndexView NewView ShowView].map { |view| "#{resource.views_package}.#{view}" },
        ]
        form = ->(value) { "{#{record}: #{value}#{rows.map { |row| ", #{row.rows}: #{row.rows}()" }.join}}" }
        includes = rows.map { |row| "(#{model}.a.#{row.name})" }
        all = includes.empty? ? "#{model}.all()" : "#{resource.query("includes")}#{includes.join(".includes")}"
        [
          "package #{names.package("controllers")};",
          "",
          *import_lines(imports),
          "",
          "@:railsController",
          "class #{names.controller} extends rails.action_controller.Base {",
          *action("index", "renderView(IndexView, {#{resource.records}: #{all}.toArray()});"),
          *action("show", "renderView(ShowView, {#{record}: find#{model}()});"),
          "\t@:native(\"new\")",
          *action("newAction", "renderView(NewView, #{form.call("#{model}.build({})")});"),
          *action("create", save_lines("#{model}.build(#{record}Params())", "save()", "created", "NewView", form.call(record))),
          *action("edit", "renderView(EditView, #{form.call("find#{model}()")});"),
          *action("update", save_lines("find#{model}()", "update(#{record}Params())", "updated", "EditView", form.call(record))),
          *action("destroy", [
            "find#{model}().destroyBang();",
            "redirectToLocation(#{resource.path(:index)}, {notice: #{notice("destroyed")}, status: #{resource.status}.seeOther});",
          ]),
          *method("find#{model}():#{model}", "return #{resource.query("find")}(params().route(\"id\"));"),
          *rows.flat_map { |row| method("#{row.rows}():Array<#{row.target}>", "return #{row.query};") },
          *method("#{record}Params()", "return permit(#{model}, [#{resource.fields.map(&:column).join(", ")}]);")[0...-1],
          "}",
          "",
        ].join("\n")
      end

      def save_lines(value, save, done, view, locals)
        status = ", status: #{resource.status}.seeOther" if done == "updated"
        [
          "var #{record} = #{value};",
          "if (#{record}.#{save}) {",
          ("\t#{hotwire.contract}.broadcastCreated(#{record});" if hotwire && done == "created"),
          "\tredirectToLocation(#{resource.path(:show)}, {notice: #{notice(done)}#{status}});",
          "} else {",
          "\trenderView(#{view}, #{locals}, {status: #{resource.status}.unprocessableEntity});",
          "}",
        ].compact
      end

      def notice(done)
        Common.haxe_string("#{resource.title.capitalize} was successfully #{done}.")
      end

      def action(name, body)
        method("#{name}()", body, access: "public ")
      end

      def method(signature, body, access: "")
        ["\t#{access}function #{signature} {", *Array(body).map { |line| "\t\t#{line}" }, "\t}", ""]
      end

      def index_view
        stream = hotwire ? ["<turbo_stream_from stream=${#{hotwire.contract}.streamName()} />"] : []
        rows = hotwire ? ["<partial template=${#{hotwire.contract}.rowTemplate()} locals=${#{hotwire.contract}.rowLocals(#{record})} />"] : row_lines
        id = hotwire ? "${#{hotwire.hooks}.targetId()}" : Common.haxe_string(names.collection)
        view(
          "IndexView", "index", "#{resource.records}:Array<#{model}>",
          [
            *notice_and_title(resource.titles.capitalize),
            *stream,
            "<div id=#{id}>",
            "\t<for ${#{record} in #{resource.records}}>",
            *rows.map { |line| "\t\t#{line}" },
            "\t</for>",
            "</div>",
            "<link_to url=${#{resource.path(:new)}}>New #{resource.title}</link_to>",
          ],
          imports: ["rails.action_view.FlashMessages", "routes.Routes", (hotwire.contract_ref if hotwire), (hotwire.hooks_ref if hotwire)],
          metadata: ("@:railsDomTargets(#{hotwire.hooks}.targetId())" if hotwire)
        )
      end

      def show_view
        view(
          "ShowView", "show", "#{record}:#{model}",
          [
            notice_line,
            "<partial template=${#{resource.record_view}} locals=${{#{record}: #{record}}} />",
            "<div>",
            "\t<link_to url=${#{resource.path(:edit)}}>Edit this #{resource.title}</link_to> |",
            "\t#{back_link}",
            "\t<button_to url=${#{resource.path(:show)}} method=\"delete\">Destroy this #{resource.title}</button_to>",
            "</div>",
          ],
          imports: ["rails.action_view.FlashMessages", "routes.Routes"]
        )
      end

      def new_view
        view("NewView", "new", form_params, [*title_lines("New #{resource.title}"), form_partial, "<p>#{back_link}</p>"], imports: ["routes.Routes", *reference_refs])
      end

      def edit_view
        view(
          "EditView", "edit", form_params,
          [
            *title_lines("Editing #{resource.title}"),
            form_partial,
            "<p>",
            "\t<link_to url=${#{resource.path(:show)}}>Show this #{resource.title}</link_to> |",
            "\t#{back_link}",
            "</p>",
          ],
          imports: ["routes.Routes", *reference_refs]
        )
      end

      def form_view
        url = "#{record}.persisted() ? #{resource.path(:show)} : #{resource.path(:index)}"
        view(
          "FormView", "_form", form_params,
          [
            "<form_with model=${#{record}} url=${#{url}}>",
            *resource.fields.flat_map { |field| field_lines(field) }.map { |line| "\t#{line}" },
            "\t<submit>Save #{resource.title}</submit>",
            "</form_with>",
          ],
          imports: ["routes.Routes", *reference_refs], comments: resource.json_input_comments
        )
      end

      def field_lines(field)
        [
          "<div>",
          "\t<field_label name=${#{field.ref}} style=\"display: block\">#{field.label}</field_label>",
          "\t#{field.input}",
          *field.error_refs.map { |ref| "\t<field_errors name=${#{ref}} style=\"color: red\" />" },
          "</div>",
        ]
      end

      def record_view
        view(
          resource.record_view, resource.record_template, "#{record}:#{model}",
          ["<div>", *resource.fields.map { |field| "\t<p><strong>#{field.label}:</strong> #{field.text}</p>" }, "</div>"]
        )
      end

      def form_params
        ["#{record}:#{model}", *resource.references.map { |row| "#{row.rows}:Array<#{row.target}>" }].join(", ")
      end

      def form_partial
        locals = [record, *resource.references.map(&:rows)].map { |name| "#{name}: #{name}" }.join(", ")
        "<partial template=${FormView} locals=${{#{locals}}} />"
      end

      def reference_refs
        resource.references.map(&:ref)
      end

      def notice_line
        "<p style=\"color: green\">${FlashMessages.notice()}</p>"
      end

      def back_link
        "<link_to url=${#{resource.path(:index)}}>Back to #{resource.titles}</link_to>"
      end

      def title_lines(title)
        ["<content_for name=\"title\">#{title}</content_for>", "<h1>#{title}</h1>"]
      end

      def notice_and_title(title)
        [notice_line, *title_lines(title)]
      end

      # One root element needs no fragment around it.
      def view(class_name, template, params, markup, imports: [], metadata: nil, comments: [])
        single = markup.first.match?(/\A<(div|form_with)\b/) && markup.last.match?(/\A<\/(div|form_with)>\z/)
        body = single ? markup : ["<>", *markup.map { |line| "\t#{line}" }, "</>"]
        [
          "package #{resource.views_package};",
          "",
          *import_lines([resource.model_ref, "rails.action_view.HtmlNode", *imports]),
          "",
          *comments,
          "@:railsTemplate(#{Common.haxe_string(resource.template(template))})",
          metadata,
          "class #{class_name} {",
          "\tpublic static function render(#{params}):HtmlNode {",
          "\t\treturn #{body.first}",
          *body[1..].map { |line| "\t\t#{line}" },
        ].compact.join("\n") + ";\n\t}\n}\n"
      end

      def import_lines(refs)
        refs.compact.uniq.sort.map { |ref| "import #{ref};" }
      end
    end
  end
end
