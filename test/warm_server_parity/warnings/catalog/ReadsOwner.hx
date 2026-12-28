package catalog;

/** An interface with its own build macro, as `DeviseResource` has. **/
@:autoBuild(catalog.ReadsOwnerMacro.build())
interface ReadsOwner {}
