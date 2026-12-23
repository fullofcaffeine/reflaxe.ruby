package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Expr.Position;
import haxe.macro.Type.BaseType;
import reflaxe.output.DataAndFileInfo;
import reflaxe.output.StringOrBytes;
import reflaxe.ruby.compiler.RubyMetadataLiterals.fullTypeName;
import reflaxe.ruby.rails.RailsOutputOwnership;
import reflaxe.ruby.rails.RailsOutputOwnership.RailsPlannedOutput;

/** What is known of a file without a Haxe type: where to report it, and its kind and source in the manifest. **/
typedef RailsOutputDetail = {
	pos:Position,
	kind:Null<String>,
	source:Null<String>
}

/**
	The list of every file that this compile is about to write, with the exact
	text of each one.

	Reflaxe writes the files after the compiler has ended, so this module joins
	their parts in the way that `reflaxe.output.OutputManager` does. The
	ownership check and the manifest checksums depend on that text.
	`RubyCompiler.applyOutputBoundary` builds the plan before the first write.
**/
class RubyWritePlan {
	/**
		Returns the class files in `printed`, then the `extraFiles`. A class file
		at the path of an extra file stops the build, because one of the two
		would be lost.
	**/
	public static function of(printed:Array<DataAndFileInfo<StringOrBytes>>, extension:String, extraFiles:Map<String, Map<Int, String>>,
			details:Map<String, RailsOutputDetail>, fallbackPos:Position):Array<RailsPlannedOutput> {
		var planned:Array<RailsPlannedOutput> = [];

		// Mirror reflaxe.output.OutputManager.generateFilePerModule: outputs that
		// share a file name are joined with a blank line.
		var classPaths:Array<String> = [];
		var classParts = new Map<String, Array<String>>();
		var classTypes = new Map<String, BaseType>();
		for (info in printed) {
			var name = info.overrideFileName != null ? info.overrideFileName : reflaxe.helpers.BaseTypeHelper.moduleId(info.baseType);
			var path = (info.overrideDirectory != null ? info.overrideDirectory + "/" : "") + name + extension;
			var parts = classParts.get(path);
			if (parts == null) {
				parts = [];
				classParts.set(path, parts);
				classPaths.push(path);
				classTypes.set(path, info.baseType);
			}
			switch (info.data.data()) {
				case String(text):
					parts.push(text);
				case Bytes(_):
					Context.fatalError("RailsHx output ownership expects text output for " + path + ".", info.baseType.pos);
			}
		}
		for (path in classPaths) {
			planned.push({
				output: path,
				content: classParts.get(path).join("\n\n"),
				pos: classTypes.get(path).pos,
				kind: RailsOutputOwnership.kindForPath(path),
				source: RailsOutputOwnership.COMPILER_SOURCE
			});
		}

		// Mirror OutputManager.generateFiles for extra files: non-blank priority
		// chunks are joined with a blank line; a blank file is written empty.
		for (path in extraFiles.keys()) {
			var owner = classTypes.get(path);
			if (owner != null) {
				RubyOutputLayout.refuseGeneratedPath(path, fullTypeName(owner.pack, owner.name), owner.pos);
			}
			var chunks = extraFiles.get(path);
			var priorities = [
				for (priority in chunks.keys())
					if (StringTools.trim(chunks.get(priority)).length > 0) priority
			];
			priorities.sort((a, b) -> a - b);
			var detail = details.get(path);
			planned.push({
				output: path,
				content: [for (priority in priorities) chunks.get(priority)].join("\n\n"),
				pos: detail == null ? fallbackPos : detail.pos,
				kind: detail == null || detail.kind == null ? RailsOutputOwnership.kindForPath(path) : detail.kind,
				source: detail == null || detail.source == null ? RailsOutputOwnership.COMPILER_SOURCE : detail.source});
		}
		return planned;
	}
}
#end
