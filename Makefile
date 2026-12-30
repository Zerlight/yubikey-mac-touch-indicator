ifeq ($(shell xcode-select -p),/Library/Developer/CommandLineTools)
export DEVELOPER_DIR ?= /Applications/Xcode.app/Contents/Developer
endif

APP := YubiKey Touch Indicator.app
EXE := yubikey-mac-touch-indicator
BUNDLE := .build/$(APP)
INSTALLED := $(HOME)/Applications/$(APP)
FLAGS := -target $(shell uname -m)-apple-macos13.0 -module-cache-path .build/modules
SOURCES := $(wildcard Sources/*.swift)

.PHONY: build test install

build:
	mkdir -p "$(BUNDLE)/Contents/MacOS"
	xcrun swiftc $(FLAGS) -O -whole-module-optimization -module-name TouchIndicator $(SOURCES) -o "$(BUNDLE)/Contents/MacOS/$(EXE)"
	cp Info.plist "$(BUNDLE)/Contents/"
	ditto --norsrc Resources "$(BUNDLE)/Contents/Resources"
	cp LICENSE "$(BUNDLE)/Contents/Resources/"
	codesign --force --sign - "$(BUNDLE)"
	codesign --verify --strict "$(BUNDLE)"

test:
	mkdir -p .build
	plutil -lint Info.plist Resources/*.lproj/Localizable.strings
	xcrun swiftc $(FLAGS) $(filter-out Sources/IndicatorApp.swift,$(SOURCES)) Tests/*.swift -o .build/tests
	.build/tests

install: build
	mkdir -p "$(HOME)/Applications"
	ditto --norsrc "$(BUNDLE)" "$(INSTALLED)"
	codesign --verify --strict "$(INSTALLED)"
