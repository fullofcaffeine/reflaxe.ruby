// The compile argument that gives Haxe all classes of an app without a main
// class. `without` names the packages that another build compiles.
function appSourcesArgs(sourceDir, without = []) {
  // Single quotes and no spaces, so that the Windows shell keeps one argument.
  const directory = sourceDir.replaceAll("\\", "/");
  return ["--macro", `reflaxe.ruby.AppSources.include('${directory}',[${without.map((name) => `'${name}'`).join(",")}])`];
}

// The server classes of the todoapp. `client`, `e2e_haxe` and `tools` have
// their own builds.
function todoappSourcesArgs(sourceDir) {
  return appSourcesArgs(sourceDir, ["client", "e2e_haxe", "tools"]);
}

module.exports = { appSourcesArgs, todoappSourcesArgs };
