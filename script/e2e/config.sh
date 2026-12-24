# What the macos-vm-e2e kit (script/e2e/kit/) needs of Idleowl, for script/e2e/run in the VM and
# script/vm/e2e on the Mac.
app_name=Idleowl
project=idleowl # its folder in the VM, ~/idleowl, and its files there (~/e2e-idleowl.*)
# Apart from .build/Idleowl.app, and where the kit looks for an app an earlier run left running.
app_bundle=target/release/bundle.noindex/Idleowl.app
build_command="make build APP_DIR=$app_bundle"
log_prefix='[idleowl]' # the app's debug log lines (DebugSupport.log), its input lines too
# Not copied into the VM: the builds (the app is copied in on its own).
sync_exclude=(/target /.build)
