import models.Profile;
import rails.active_storage.Attachable;
import rails.active_storage.Attachables;
import rails.active_storage.Blob;
import rails.active_storage.DirectUploadHeaders;
import ruby.File;
import views.ProfileUploadView;

// Rails example: ActiveStorage attachments.
//
// Mistake prevented: a misspelled attachment name, or an attachment used on a
// model that does not declare it.
// In plain Rails (general knowledge): `profile.avatr` raises `NoMethodError`
// when the line runs.
// Try it: change `Profile.attachments.avatar` to `Profile.attachments.avatr`
// -> ... has no field avatr (Suggestion: avatar)
// Negative fixtures: `scripts/ci/active-storage-smoke.js` (`invalidUnknown`,
// `invalidKind`, `invalidAttach`).
// Limit: the example is compiled and its output compared. It is not run, because
// it needs a Rails app with ActiveStorage.
//
// Demonstrates: typed attachment refs, signed-id/blob attachables, typed blob
// metadata/direct-upload helpers, and a typed HHX upload partial. IntelliSense
// should complete `Profile.attachments.*` and `Blob.signedId()`. Ruby output
// remains ordinary ActiveStorage receiver calls and ordinary Rails ERB for the
// upload form. The `ProfileUploadView` import compiles that partial; Rails
// renders the ERB, so runtime code does not call the view class.
class Main {
	static function main() {
		var profile = new Profile();
		var hasAvatar = Profile.attachments.avatar.attached(profile);
		Profile.attachments.avatar.attach(profile, "avatar.png");
		Profile.attachments.avatar.attach(profile, Attachable.io(File.open("avatar.png"), "avatar.png", {contentType: "image/png"}));
		Profile.attachments.avatar.purge(profile);
		var hasGallery = Profile.attachments.gallery.attached(profile);
		Profile.attachments.gallery.attach(profile, ["one.png", "two.png"]);
		Profile.attachments.gallery.attach(profile, Attachables.of([
			Attachable.io(File.open("one.png"), "one.png", {contentType: "image/png"}),
			Attachable.io(File.open("two.png"), "two.png", {contentType: "image/png"})
		]));
		Profile.attachments.gallery.purge(profile);
	}

	// Demonstrates: a blob from an earlier direct upload. Attach the blob, or the
	// signed id that the browser sent back.
	static function attachUploadedBlob(profile:Profile, uploadedBlob:Blob):Void {
		var uploadedSignedId = uploadedBlob.signedId();
		var uploadedFilename = uploadedBlob.filename().toString();
		var uploadedContentType = uploadedBlob.contentType();
		var directUploadUrl = uploadedBlob.serviceUrlForDirectUpload();
		var directUploadHeaders:DirectUploadHeaders = uploadedBlob.serviceHeadersForDirectUpload();
		Profile.attachments.avatar.attach(profile, uploadedSignedId);
		Profile.attachments.avatar.attach(profile, uploadedBlob);
	}
}
