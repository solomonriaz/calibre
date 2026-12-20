APP_NAME := Calibre
PROJECT := $(APP_NAME).xcodeproj
BUILD_DIR := build
DERIVED_DATA := $(BUILD_DIR)/DerivedData
APP_BUNDLE := $(DERIVED_DATA)/Build/Products/Release/$(APP_NAME).app
DMG_STAGING := $(BUILD_DIR)/dmg-staging
DMG_PATH := $(BUILD_DIR)/$(APP_NAME)-macOS.dmg

.PHONY: all test generate build verify dmg open clean

all: test build verify

test:
	swift test

generate:
	@command -v xcodegen >/dev/null 2>&1 || { echo "xcodegen not found. Install with: brew install xcodegen"; exit 1; }
	xcodegen generate

build: generate
	xcodebuild \
		-project "$(PROJECT)" \
		-scheme "$(APP_NAME)" \
		-configuration Release \
		-derivedDataPath "$(DERIVED_DATA)" \
		build

verify:
	codesign --verify --deep --strict "$(APP_BUNDLE)"
	lipo -info "$(APP_BUNDLE)/Contents/MacOS/$(APP_NAME)"

dmg: build verify
	rm -rf "$(DMG_STAGING)" "$(DMG_PATH)"
	mkdir -p "$(DMG_STAGING)"
	cp -R "$(APP_BUNDLE)" "$(DMG_STAGING)/"
	ln -s /Applications "$(DMG_STAGING)/Applications"
	hdiutil create \
		-volname "$(APP_NAME)" \
		-srcfolder "$(DMG_STAGING)" \
		-ov \
		-format UDZO \
		"$(DMG_PATH)"
	rm -rf "$(DMG_STAGING)"
	@echo "Created $(DMG_PATH)"

open: build
	open "$(APP_BUNDLE)"

clean:
	rm -rf "$(BUILD_DIR)" "$(PROJECT)" .build
