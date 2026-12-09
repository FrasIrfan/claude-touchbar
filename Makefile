APP = ClaudeTouchbar
BUNDLE = "build/Claude Touchbar.app"
BINARY = build/$(APP)
SIGN_ID ?= Claude Touchbar Signing
SOURCES = $(wildcard Sources/ClaudeTouchbar/*.swift)

.PHONY: all build bundle icon dmg pkg signing-cert install clean

all: bundle

# Plain swiftc keeps the build working even on minimal Command Line Tools
# installs (some are missing SwiftPM's manifest module). `swift build`
# works too if your toolchain is happy — see Package.swift.
build: $(SOURCES)
	mkdir -p build
	# Universal binary: Apple silicon and Intel (most Touch Bar MacBooks are Intel).
	swiftc -O -target arm64-apple-macos12.0 $(SOURCES) -o $(BINARY)-arm64
	swiftc -O -target x86_64-apple-macos12.0 $(SOURCES) -o $(BINARY)-x86_64
	lipo -create -output $(BINARY) $(BINARY)-arm64 $(BINARY)-x86_64

# Wrap the binary in a minimal .app bundle. macOS ties the Accessibility
# permission to the bundle, so this beats a bare binary.
bundle: build
	rm -rf $(BUNDLE)
	mkdir -p $(BUNDLE)/Contents/MacOS $(BUNDLE)/Contents/Resources
	cp packaging/Info.plist $(BUNDLE)/Contents/
	cp packaging/AppIcon.icns $(BUNDLE)/Contents/Resources/
	cp hooks/claude-touchbar-relay.sh hooks/claude-touchbar-statusline.sh $(BUNDLE)/Contents/Resources/
	cp $(BINARY) $(BUNDLE)/Contents/MacOS/
	# Stable identity so macOS keeps the Accessibility permission across rebuilds;
	# falls back to ad-hoc signing if the local certificate isn't there.
	@# Same certificate every build = macOS keeps the Accessibility permission.
	@if codesign --force --sign "$(SIGN_ID)" $(BUNDLE) 2>/dev/null; then \
		echo "Signed with \"$(SIGN_ID)\""; \
	else \
		codesign --force --sign - $(BUNDLE); \
		echo "Signed ad-hoc: macOS will forget the Accessibility permission after each rebuild."; \
		echo "Run 'make signing-cert' once to fix that."; \
	fi
	@echo "Built $(BUNDLE)"

# Regenerate packaging/AppIcon.icns from scripts/make-icon.swift.
icon:
	rm -rf build/AppIcon.iconset && mkdir -p build/AppIcon.iconset
	swift scripts/make-icon.swift build/icon-1024.png
	for s in 16 32 128 256 512; do \
		sips -z $$s $$s build/icon-1024.png --out build/AppIcon.iconset/icon_$${s}x$${s}.png >/dev/null; \
		sips -z $$((s*2)) $$((s*2)) build/icon-1024.png --out build/AppIcon.iconset/icon_$${s}x$${s}@2x.png >/dev/null; \
	done
	iconutil -c icns build/AppIcon.iconset -o packaging/AppIcon.icns

# Disk image for sharing: the app next to an Applications shortcut to drag onto.
DMG = build/Claude-Touchbar.dmg
VOL = Claude Touchbar
dmg: bundle
	rm -rf build/dmg build/rw.dmg $(DMG)
	mkdir -p build/dmg
	cp -R $(BUNDLE) build/dmg/
	ln -s /Applications build/dmg/Applications
	hdiutil create -quiet -volname "$(VOL)" -srcfolder build/dmg -format UDRW build/rw.dmg
	# Give the mounted disk the app's icon too.
	hdiutil attach -quiet -nobrowse build/rw.dmg -mountpoint build/mnt
	cp packaging/AppIcon.icns build/mnt/.VolumeIcon.icns
	SetFile -a C build/mnt
	hdiutil detach -quiet build/mnt
	hdiutil convert -quiet build/rw.dmg -format UDZO -o $(DMG)
	rm -rf build/dmg build/rw.dmg
	@echo "Built $(DMG)"

# Free, self-signed certificate that keeps Accessibility across rebuilds.
signing-cert:
	scripts/make-signing-cert.sh "$(SIGN_ID)"

# Installer package: puts the app in /Applications, then packaging/scripts/
# postinstall connects it to Claude Code for the logged-in user and opens it.
PKG = build/Claude-Touchbar.pkg
VERSION = $(shell /usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" packaging/Info.plist)
pkg: bundle
	rm -rf build/pkgroot build/component.plist build/component.pkg $(PKG)
	mkdir -p build/pkgroot/Applications
	cp -R $(BUNDLE) build/pkgroot/Applications/
	pkgbuild --analyze --root build/pkgroot build/component.plist
	# Always install to /Applications, even if another copy exists elsewhere.
	plutil -replace 0.BundleIsRelocatable -bool NO build/component.plist
	pkgbuild --quiet --root build/pkgroot --component-plist build/component.plist \
		--scripts packaging/scripts --identifier com.frasirfan.claudetouchbar.pkg \
		--version $(VERSION) --install-location / build/component.pkg
	productbuild --quiet --package build/component.pkg $(PKG)
	rm -rf build/pkgroot build/component.plist build/component.pkg
	@echo "Built $(PKG)"

install: bundle
	./install.sh

clean:
	rm -rf .build build
