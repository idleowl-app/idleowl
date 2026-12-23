.DEFAULT_GOAL := build

BUILD_DIR := .build
APP_DIR := $(BUILD_DIR)/Idleless.app
CONTENTS_DIR := $(APP_DIR)/Contents
ICONSET_DIR := $(BUILD_DIR)/AppIcon.iconset
TESTS := $(patsubst Tests/%.swift,test-%,$(wildcard Tests/*Tests.swift))
INSTALL_DIR ?= $(HOME)/Applications
# Must match AppLog.fileURL in Sources/Idleless/AppLog.swift.
LOG_FILE := $(HOME)/Library/Logs/Idleless/Idleless.log
SDK_PATH := $(shell xcrun --sdk macosx --show-sdk-path)
TARGET_ARCH := $(shell uname -m)
SWIFT_FLAGS := -sdk "$(SDK_PATH)" \
	-target "$(TARGET_ARCH)-apple-macosx26.0" \
	-swift-version 6 -default-isolation MainActor \
	-module-cache-path "$(BUILD_DIR)/ModuleCache"
FRAMEWORKS := -framework AppKit -framework ApplicationServices \
	-framework IOKit -framework ServiceManagement

# "-" is an ad-hoc signature, which changes with every build.
CODESIGN_IDENTITY ?= -

.PHONY: build test install $(TESTS)

# The hardened runtime (--options runtime) keeps other programs from loading code into Idleless,
# which would give them its Accessibility access.
build:
	@case "$(TARGET_ARCH)" in arm64|x86_64) ;; \
		*) echo "Unsupported architecture: $(TARGET_ARCH)" >&2; exit 1 ;; esac
	rm -rf "$(APP_DIR)"
	mkdir -p "$(CONTENTS_DIR)/MacOS" "$(CONTENTS_DIR)/Resources" "$(ICONSET_DIR)"
	cp Resources/Info.plist "$(CONTENTS_DIR)/Info.plist"
	cp Resources/StatusIcon-*.svg "$(CONTENTS_DIR)/Resources/"
	swiftc $(SWIFT_FLAGS) -framework AppKit \
		Tools/generate-app-icon.swift -o "$(BUILD_DIR)/generate-app-icon"
	"$(BUILD_DIR)/generate-app-icon" Resources/AppIcon.svg "$(ICONSET_DIR)"
	iconutil --convert icns --output "$(CONTENTS_DIR)/Resources/AppIcon.icns" "$(ICONSET_DIR)"
	swiftc $(SWIFT_FLAGS) -O -whole-module-optimization \
		$(FRAMEWORKS) \
		Sources/Idleless/*.swift -o "$(CONTENTS_DIR)/MacOS/Idleless"
	codesign --force --timestamp=none --options runtime --sign "$(CODESIGN_IDENTITY)" --identifier io.github.klevo.idleless "$(APP_DIR)"
	@echo "Built $(APP_DIR)"

# Each test is a program of its own, built with the app's sources in place of its main.swift. Its log
# goes to a folder in .build instead of the real one, and is shown if it fails. `make -j4 test` runs
# them side by side.
test: $(TESTS)

$(TESTS): test-%:
	rm -rf "$(BUILD_DIR)/tests/$*"
	mkdir -p "$(BUILD_DIR)/tests/$*"
	swiftc $(SWIFT_FLAGS) $(FRAMEWORKS) \
		$(filter-out %/main.swift,$(wildcard Sources/Idleless/*.swift)) Tests/$*.swift \
		-o "$(BUILD_DIR)/tests/$*/$*"
	@cd "$(BUILD_DIR)/tests/$*" && { IDLELESS_DEBUG=1 IDLELESS_STATE=. ./$* 2>log.txt \
		|| { cat log.txt >&2; exit 1; }; }

# Sign with the keychain's first code-signing certificate, if it has one, so that macOS sees each
# build as the same app and keeps its Accessibility access.
install: CODESIGN_IDENTITY = $(or $(shell security find-identity -p codesigning -v | awk '/"/ { print $$2; exit }'),-)
install: build
	mkdir -p "$(INSTALL_DIR)"
	rm -rf "$(INSTALL_DIR)/Idleless.app"
	ditto "$(APP_DIR)" "$(INSTALL_DIR)/Idleless.app"
	@echo "Installed $(INSTALL_DIR)/Idleless.app"
	@echo "Open it with: open '$(INSTALL_DIR)/Idleless.app'"
	@echo "Log file: $(LOG_FILE)"
	@echo "Follow it with: tail -f '$(LOG_FILE)'"
