// An app in the Dock with a badge, for the badges scenario (script/e2e/run):
//   osascript -l JavaScript script/e2e/badge.js <file>
// The badge is what the file says, read again five times a second; nothing for an empty file.
ObjC.import('AppKit')
function run([file]) {
  const app = $.NSApplication.sharedApplication
  app.setActivationPolicy($.NSApplicationActivationPolicyRegular)
  app.finishLaunching
  for (;;) {
    const text = $.NSString.stringWithContentsOfFileEncodingError(file, $.NSUTF8StringEncoding, null)
    app.dockTile.badgeLabel = text.isNil() ? '' : text.js.trim()
    $.NSRunLoop.currentRunLoop.runUntilDate($.NSDate.dateWithTimeIntervalSinceNow(0.2))
  }
}
