APP := AI Switcher.app
CONTENTS := $(APP)/Contents
VERSION := $(shell /usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Packaging/Info.plist)
SIGN_IDENTITY ?= -
NOTARY_PROFILE ?=
DIST_DIR := dist
RELEASE_ZIP := $(DIST_DIR)/AI-Switcher-v$(VERSION)-universal.zip

.PHONY: app test release

define assemble_app
	plutil -lint Packaging/Info.plist
	rm -rf "$(CONTENTS)/Resources/Sponsor"
	mkdir -p "$(CONTENTS)/MacOS" "$(CONTENTS)/Resources/Sponsor"
	install -m 755 "$(1)" "$(CONTENTS)/MacOS/AISwitcher"
	cp Packaging/Info.plist "$(CONTENTS)/Info.plist"
	install -m 644 .build/checkouts/TOMLKit/LICENSE "$(CONTENTS)/Resources/TOMLKit-LICENSE"
	@find Packaging/Sponsor -maxdepth 1 -type f \( -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.webp' \) -exec cp {} "$(CONTENTS)/Resources/Sponsor/" \; 2>/dev/null || true
	swift Packaging/Icon.swift .build/AppIcon.iconset
	iconutil -c icns .build/AppIcon.iconset -o "$(CONTENTS)/Resources/AppIcon.icns"
endef

app:
	swift build -c release --product AISwitcher
	$(call assemble_app,.build/release/AISwitcher)
	codesign --force --sign "$(SIGN_IDENTITY)" --options runtime "$(APP)"
	codesign --verify --strict --verbose=2 "$(APP)"

release:
	@IDENTITY="$(SIGN_IDENTITY)"; \
	if [ "$$IDENTITY" = "-" ]; then \
		IDENTITY=$$(security find-identity -v -p codesigning | awk -F'"' '/Developer ID Application:/ {print $$2; exit}'); \
	fi; \
	if [ -z "$$IDENTITY" ]; then \
		echo "Error: 未找到 Developer ID Application 证书，请先安装或传入 SIGN_IDENTITY。" >&2; \
		exit 1; \
	fi; \
	echo "Using signing identity: $$IDENTITY"; \
	swift build -c release --arch arm64 --arch x86_64 --product AISwitcher && \
	BIN_DIR=$$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path) && \
	plutil -lint Packaging/Info.plist && \
	rm -rf "$(CONTENTS)/Resources/Sponsor" && \
	mkdir -p "$(CONTENTS)/MacOS" "$(CONTENTS)/Resources/Sponsor" "$(DIST_DIR)" && \
	install -m 755 "$$BIN_DIR/AISwitcher" "$(CONTENTS)/MacOS/AISwitcher" && \
	cp Packaging/Info.plist "$(CONTENTS)/Info.plist" && \
	install -m 644 .build/checkouts/TOMLKit/LICENSE "$(CONTENTS)/Resources/TOMLKit-LICENSE" && \
	(find Packaging/Sponsor -maxdepth 1 -type f \( -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.webp' \) -exec cp {} "$(CONTENTS)/Resources/Sponsor/" \; 2>/dev/null || true) && \
	swift Packaging/Icon.swift .build/AppIcon.iconset && \
	iconutil -c icns .build/AppIcon.iconset -o "$(CONTENTS)/Resources/AppIcon.icns" && \
	codesign --force --deep --timestamp --options runtime --sign "$$IDENTITY" "$(APP)" && \
	codesign --verify --deep --strict --verbose=2 "$(APP)" && \
	rm -f "$(RELEASE_ZIP)" && \
	ditto -c -k --keepParent "$(APP)" "$(RELEASE_ZIP)" && \
	if [ -n "$(NOTARY_PROFILE)" ]; then \
		echo "Submitting to Apple Notary service (profile: $(NOTARY_PROFILE))..."; \
		xcrun notarytool submit "$(RELEASE_ZIP)" --keychain-profile "$(NOTARY_PROFILE)" --wait && \
		xcrun stapler staple "$(APP)" && \
		xcrun stapler validate "$(APP)" && \
		rm -f "$(RELEASE_ZIP)" && \
		ditto -c -k --keepParent "$(APP)" "$(RELEASE_ZIP)" && \
		spctl --assess --type execute --verbose=2 "$(APP)"; \
	else \
		echo "Signed release archive ready (not notarized yet): $(RELEASE_ZIP)"; \
		echo "Run with NOTARY_PROFILE=<profile> to notarize and staple."; \
	fi

test:
	swift test
