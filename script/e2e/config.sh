# What the macos-vm-e2e kit (script/e2e/kit/) needs of Idleless, for script/e2e/run in the VM and
# script/vm/e2e on the Mac.
app_name=Idleless
project=idleless # its folder in the VM, ~/idleless, and its files there (~/e2e-idleless.*)
# Apart from .build/Idleless.app, and where the kit looks for an app an earlier run left running.
app_bundle=target/release/bundle.noindex/Idleless.app
build_command="make build APP_DIR=$app_bundle"
log_prefix='[idleless]' # the app's debug log lines (DebugSupport.log), its input lines too
# Not copied into the VM: the builds (the app is copied in on its own).
sync_exclude=(/target /.build)
