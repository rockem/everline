PROJECT := everline.xcodeproj
SCHEME := everline
DESTINATION := platform=macOS
DERIVED_DATA := build
VERSION ?= 0.0.0
BUILD ?= 1

.PHONY: test package buildserver architecture clean

test:
	xcodebuild test -project $(PROJECT) -scheme $(SCHEME) -destination '$(DESTINATION)'

# Unsigned (ad-hoc) Release build zipped for a GitHub Release: make package VERSION=0.0.1 BUILD=42
package:
	@echo '$(VERSION)' | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$$' || { echo 'VERSION must be MAJOR.MINOR.PATCH, got "$(VERSION)"'; exit 1; }
	rm -rf $(DERIVED_DATA) dist
	xcodebuild build -project $(PROJECT) -scheme $(SCHEME) -configuration Release \
		-destination '$(DESTINATION)' -derivedDataPath $(DERIVED_DATA) \
		MARKETING_VERSION=$(VERSION) CURRENT_PROJECT_VERSION=$(BUILD) \
		CODE_SIGN_IDENTITY=- CODE_SIGNING_REQUIRED=NO
	mkdir -p dist
	ditto -c -k --keepParent $(DERIVED_DATA)/Build/Products/Release/$(SCHEME).app dist/Everline-$(VERSION).zip

# Editor support: lets sourcekit-lsp (Neovim, VS Code) resolve the whole Xcode project. Needs xcode-build-server.
buildserver:
	xcode-build-server config -project $(PROJECT) -scheme $(SCHEME)

# The architecture model (types, members, dependencies) of the app as JSON, for the architecture page.
architecture:
	swift run --package-path tools/architecture-model architecture-model --root . --output docs/architecture/model.json everline

clean:
	rm -rf $(DERIVED_DATA) dist
