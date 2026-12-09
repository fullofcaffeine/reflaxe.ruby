# frozen_string_literal: true

require "json"

# A validator for the part of JSON Schema that
# `docs/hxruby-diagnostics.schema.json` uses: `type`, `const`, `enum`,
# `required`, `properties`, `additionalProperties: false`, `items`, `pattern`,
# `minimum`, `minLength` and a local `$ref`. The repository has no JSON Schema
# library, and the tests must run without one. A keyword outside this list
# raises, so that a schema edit cannot pass unchecked.
#
# As a command: `ruby test/support/json_schema_subset.rb SCHEMA < document`.
module JsonSchemaSubset
  KNOWN = %w[$schema $id $defs $ref title description type const enum required properties additionalProperties items pattern minimum minLength].freeze

  module_function

  # The problems of `value` under `schema`; empty when it is valid.
  def errors(schema, value, root: schema, path: "$")
    unknown = schema.keys - KNOWN
    raise ArgumentError, "unsupported schema keywords at #{path}: #{unknown.join(', ')}" unless unknown.empty?

    if schema.key?("$ref")
      target = schema["$ref"].delete_prefix("#/").split("/").reduce(root) { |node, key| node.fetch(key) }
      return errors(target, value, root: root, path: path)
    end

    found = []
    found << "#{path}: expected type #{schema['type']}" if schema.key?("type") && Array(schema["type"]).none? { |type| type?(type, value) }
    found << "#{path}: expected #{schema['const'].inspect}" if schema.key?("const") && value != schema["const"]
    found << "#{path}: expected one of #{schema['enum'].inspect}" if schema.key?("enum") && !schema["enum"].include?(value)
    if value.is_a?(String)
      found << "#{path}: does not match #{schema['pattern']}" if schema.key?("pattern") && !Regexp.new(schema["pattern"]).match?(value)
      found << "#{path}: shorter than #{schema['minLength']}" if schema.key?("minLength") && value.length < schema["minLength"]
    end
    found << "#{path}: below #{schema['minimum']}" if value.is_a?(Numeric) && schema.key?("minimum") && value < schema["minimum"]
    if value.is_a?(Hash)
      properties = schema.fetch("properties", {})
      schema.fetch("required", []).each { |key| found << "#{path}: missing #{key}" unless value.key?(key) }
      value.each do |key, child|
        if properties.key?(key)
          found.concat(errors(properties[key], child, root: root, path: "#{path}.#{key}"))
        elsif schema["additionalProperties"] == false
          found << "#{path}: unknown key #{key}"
        end
      end
    end
    if value.is_a?(Array) && schema.key?("items")
      value.each_with_index { |child, index| found.concat(errors(schema["items"], child, root: root, path: "#{path}[#{index}]")) }
    end
    found
  end

  def type?(type, value)
    case type
    when "object" then value.is_a?(Hash)
    when "array" then value.is_a?(Array)
    when "string" then value.is_a?(String)
    when "integer" then value.is_a?(Integer)
    when "boolean" then [true, false].include?(value)
    when "null" then value.nil?
    else raise ArgumentError, "unsupported schema type #{type}"
    end
  end
end

if $PROGRAM_NAME == __FILE__
  problems = JsonSchemaSubset.errors(JSON.parse(File.read(ARGV.fetch(0))), JSON.parse($stdin.read))
  problems.each { |problem| warn problem }
  exit(problems.empty? ? 0 : 1)
end
