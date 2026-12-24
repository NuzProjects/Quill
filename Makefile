NAME := Quill
SCHEME := Quill
PLATFORMS := iphoneos maccatalyst

TMP := $(TMPDIR)/$(NAME)
CERT_JSON_URL := https://quill.madebynuz.dev/pack.json
CERT_JSON_FALLBACK := https://backloop.dev/pack.json

.PHONY: all clean deps $(PLATFORMS)

all: $(PLATFORMS)

clean:
	rm -rf $(TMP)
	rm -rf packages
	rm -rf Payload

deps:
	./scripts/use-jit-idevice.sh

	rm -rf deps || true
	mkdir -p deps

	curl -fsSL --retry 5 --retry-all-errors --retry-delay 3 --connect-timeout 10 "$(CERT_JSON_URL)" -o cert.json || curl -fsSL --retry 3 --retry-all-errors "$(CERT_JSON_FALLBACK)" -o cert.json
	jq -r '.cert' cert.json > deps/server.crt
	jq -r '.key1, .key2' cert.json > deps/server.pem
	jq -r '.info.domains.commonName' cert.json > deps/commonName.txt


$(PLATFORMS): deps
	rm -rf _build

	@if [ "$@" = "iphoneos" ]; then \
		DEST="generic/platform=iOS"; \
	else \
		DEST="generic/platform=macOS,variant=Mac Catalyst"; \
	fi; \
	xcodebuild \
		-project Quill.xcodeproj \
		-scheme $(SCHEME) \
		-configuration Release \
		-destination "$$DEST" \
		-derivedDataPath $(TMP)/$@ \
		-skipPackagePluginValidation \
		CODE_SIGNING_ALLOWED=NO \
		ALWAYS_EMBED_SWIFT_STANDARD_LIBRARIES=NO

	mkdir -p _build/Payload
	cp -R _build/Applications/*.app _build/Payload/Quill.app
	chmod -R 0755 _build/Payload/Quill.app
	codesign --force --sign - --timestamp=none _build/Payload/Quill.app
	cp deps/* _build/Payload/Quill.app/ || true

	mkdir -p packages

	@if [ "$@" = "iphoneos" ]; then \
		ditto -c -k --sequesterRsrc --keepParent _build/Payload "packages/Quill.ipa"; \
	else \
		ditto -c -k --sequesterRsrc --keepParent _build/Payload/Quill.app "packages/Quill_Catalyst.zip"; \
	fi
