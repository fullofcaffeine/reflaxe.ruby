# Zeitwerk wiring for the RailsHx support directories.
# Haxe classes that are no Rails class, such as `Shared::TodoRules`, are in
# `generated`. The files in `runtime` are loaded with `require`.
Rails.autoloaders.main.ignore(Rails.root.join("app/lib/railshx/runtime"))
Rails.autoloaders.main.push_dir(Rails.root.join("app/lib/railshx/generated"))
