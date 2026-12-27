# frozen_string_literal: true

# Ruby objects that Ruby code passes to Haxe where Haxe names only a structure.
module NativeObjects
  StructUser = Struct.new(:name, :count, :inner, :unset)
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

  StructAccount = Struct.new(:user_id, :home_address)
  DataAccount = Data.define(:user_id, :home_address)
  Address = Struct.new(:zip_code)

  # Ruby code that keeps Haxe or JSON names beside its own.
  ExactAccount = Struct.new(:userId, :user_id, :home_address)

  # Snake-case accessors and actions, the way Ruby code names them.
  class PlainAccount
    attr_accessor :user_id, :home_address
    attr_reader :runs

    def initialize
      @user_id = 1
      @home_address = Address.new("1000")
      @runs = 0
    end

    def display_name = "account #{user_id}"

    def greet_with(word) = "#{word}-#{user_id}"

    def delete_all
      @runs += 1
      "deleted"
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

  # Ruby objects inside Ruby objects. `profile` is computed: Ruby declares no
  # writer for it, and `destroy` is an action. `log` shows each method that ran.
  Item = Struct.new(:name, :count, :user_id, :inner, :items) do
    def greet(word) = "#{word} #{name}"
  end

  class Tree < Item
    attr_reader :log

    def profile
      (@log ||= []) << "profile"
      inner
    end

    def destroy
      (@log ||= []) << "destroy"
      inner
    end
  end

  # A record that untyped code reads by value. `total` is computed and `destroy`
  # is an action: Ruby declares neither as data, and `log` shows each run.
  class Entry < Struct.new(:name, :count, :flag, :items, :inner, :handler, :empty)
    def log = @log ||= []

    def total
      log << "total"
      2
    end

    def destroy
      log << "destroy"
      true
    end
  end

  # Keeps arguments that Ruby code receives from Haxe.
  Kept = Struct.new(:first, :rest)

  # Callbacks in a Struct, the usual shape of options in Ruby code. `log` shows
  # the functions and the methods that ran.
  class Callbacks < Struct.new(:on_change, :on_done, :title, :log)
    def self.build
      log = []
      new(
        ->(value, extra) { (log << "change").size && "#{value.inspect} #{extra.inspect}" },
        -> { (log << "done").size && "finished" },
        "callbacks",
        log
      )
    end

    # A writer and an optional argument: the method itself takes the argument.
    def label(suffix = "none") = "label #{suffix}"

    def label=(value)
      log << value
    end

    def greet(word) = "#{word} #{title}"

    def reset = log << "reset"
  end

  DataCallbacks = Data.define(:on_change)

  module_function

  def callbacks = Callbacks.build

  def data_callbacks = DataCallbacks.new(on_change: ->(value) { value + 1 })

  def callback_log(callbacks) = callbacks.log.join(",")

  def entry
    inner = Entry.new("inner", 7, true, [3], nil, nil, nil)
    Entry.new("entry", 2, false, [1, 2], inner, ->(value) { value * 10 }, nil)
  end

  def entry_log(entry) = entry.log.join(",")

  def tree
    leaf = Item.new("leaf", 1, 1, nil, [1, 2])
    Tree.new("root", 1, 1, Item.new("branch", 1, 1, leaf, [1, 2]), [1, 2])
  end

  # What Ruby reads after Haxe wrote: name, count, user_id, and items of each level.
  def tree_state(tree)
    [tree, tree.inner, tree.inner.inner].map { |item| [item.name, item.count, item.user_id, item.items.inspect].join("/") }.join(" ") +
      " ran=#{tree.log.to_a.join(",")}"
  end

  def struct_user = StructUser.new("struct", 1, StructUser.new("inner struct", 2, nil))

  def open_user = OpenUser.new(name: "open", count: 1, inner: OpenUser.new(name: "inner open"), unset: nil)

  def data_user = DataUser.new(name: "data", count: 1, inner: DataUser.new(name: "inner data", count: 2, inner: nil))

  def plain_user
    PlainUser.new("plain").tap do |user|
      user.count = 1
      user.inner = PlainUser.new("inner plain")
    end
  end

  def struct_account = StructAccount.new(1, Address.new("1000"))

  def data_account = DataAccount.new(user_id: 1, home_address: Address.new("1000"))

  def open_account = OpenUser.new(user_id: 1, home_address: OpenUser.new(zip_code: "1000"))

  def plain_account = PlainAccount.new

  def exact_account = ExactAccount.new(1, "untouched", Address.new("1000"))

  # What Ruby reads after Haxe wrote. A stray variable is a value that was lost.
  def members(account)
    own = account.is_a?(Struct) ? account.to_a.first(account.size - 1) : [account.user_id]
    "ruby=#{own.join("/")} zip=#{account.home_address.zip_code} stray=#{account.instance_variables.grep(/[A-Z]/).size}"
  end

  def symbol_hash = {name: "symbols", count: 1, inner: {name: "inner symbols"}}
end
