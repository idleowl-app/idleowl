# What the macos-vm-e2e kit (script/e2e/kit/) needs of ZZZ, for script/e2e/run in the VM and
# script/vm/e2e on the Mac.
app_name=ZZZ
project=zzz # its folder in the VM, ~/zzz, and its files there (~/e2e-zzz.*)
# Apart from .build/ZZZ.app, and where the kit looks for an app an earlier run left running.
app_bundle=target/release/bundle.noindex/ZZZ.app
build_command="make build APP_DIR=$app_bundle"
log_prefix='[zzz]' # the app's debug log lines (DebugSupport.log), its input lines too
# Not copied into the VM: the builds (the app is copied in on its own).
sync_exclude=(/target /.build)
