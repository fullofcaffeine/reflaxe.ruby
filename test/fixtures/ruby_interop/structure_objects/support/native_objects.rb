# frozen_string_literal: true

# Ruby objects that Ruby code passes to Haxe where Haxe names only a structure.
module NativeObjects
  StructUser = Struct.new(:name, :count, :inner)
  DataUser = Data.define(:name, :count, :inner)

  # Defines its members on each object, as OpenStruct does. Ruby 4.0 ships
  # OpenStruct only as a bundled gem, so this fixture does not load it.
  class OpenUser
    def initialize(**members)
      members.each_key do |name|
        define_singleton_method(name) { members[name] }
        define_singleton_method(:"#{name}=") { |value| members[name] = value }
      end
    end
  end

  # An ordinary Ruby class: a stored reader, an accessor that was never set, a
  # memoized reader, and a computed one. `destroy` and `save` record each run.
  class PlainUser
    attr_reader :name, :runs
    attr_accessor :count, :inner, :unset

    def initialize(name)
      @name = name
      @runs = 0
    end

    def label = "label of #{name}"

    def cached = @cached ||= "cached #{name}"

    def broken = missing_helper

    def destroy
      @runs += 1
      "destroyed"
    end

    alias save destroy
  end

  module_function

  def struct_user = StructUser.new("struct", 1, StructUser.new("inner struct", 2, nil))

  def open_user = OpenUser.new(name: "open", count: 1, inner: OpenUser.new(name: "inner open"))

  def data_user = DataUser.new(name: "data", count: 1, inner: DataUser.new(name: "inner data", count: 2, inner: nil))

  def plain_user
    PlainUser.new("plain").tap do |user|
      user.count = 1
      user.inner = PlainUser.new("inner plain")
    end
  end

  def symbol_hash = {name: "symbols", count: 1, inner: {name: "inner symbols"}}
end
