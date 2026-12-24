import AppKit

let application = DebugSupport.isEnabled
    ? InputLoggingApplication.shared
    : NSApplication.shared
let delegate = AppDelegate()
application.delegate = delegate
application.run()

