.DEFAULT_GOAL := build

BUILD_DIR := .build
APP_DIR := $(BUILD_DIR)/Idleless.app
CONTENTS_DIR := $(APP_DIR)/Contents
ICONSET_DIR := $(BUILD_DIR)/AppIcon.iconset
INSTALL_DIR ?= $(HOME)/Applications
# Must match AppLog.fileURL in Sources/Idleless/AppLog.swift.
LOG_FILE := $(HOME)/Library/Logs/Idleless/Idleless.log
SDK_PATH := $(shell xcrun --sdk macosx --show-sdk-path)
TARGET_ARCH := $(shell uname -m)
SWIFT_FLAGS := -sdk "$(SDK_PATH)" \
	-target "$(TARGET_ARCH)-apple-macosx26.0" \
	-module-cache-path "$(BUILD_DIR)/ModuleCache"

.PHONY: build install

build:
	@case "$(TARGET_ARCH)" in arm64|x86_64) ;; \
		*) echo "Unsupported architecture: $(TARGET_ARCH)" >&2; exit 1 ;; esac
	mkdir -p "$(CONTENTS_DIR)/MacOS" "$(CONTENTS_DIR)/Resources" "$(ICONSET_DIR)"
	cp Resources/Info.plist "$(CONTENTS_DIR)/Info.plist"
	swiftc $(SWIFT_FLAGS) -framework AppKit \
		Tools/generate-app-icon.swift -o "$(BUILD_DIR)/generate-app-icon"
	"$(BUILD_DIR)/generate-app-icon" "$(ICONSET_DIR)"
	iconutil --convert icns --output "$(CONTENTS_DIR)/Resources/AppIcon.icns" "$(ICONSET_DIR)"
	swiftc $(SWIFT_FLAGS) -O -whole-module-optimization \
		-framework AppKit -framework ApplicationServices \
		-framework IOKit -framework ServiceManagement \
		Sources/Idleless/*.swift -o "$(CONTENTS_DIR)/MacOS/Idleless"
	codesign --force --sign - --identifier io.github.klevo.idleless "$(APP_DIR)"
	@echo "Built $(APP_DIR)"

install: build
	mkdir -p "$(INSTALL_DIR)"
	ditto "$(APP_DIR)" "$(INSTALL_DIR)/Idleless.app"
	@echo "Installed $(INSTALL_DIR)/Idleless.app"
	@echo "Open it with: open '$(INSTALL_DIR)/Idleless.app'"
	@echo "Log file: $(LOG_FILE)"
	@echo "Follow it with: tail -f '$(LOG_FILE)'"
