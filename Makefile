APP := build/Build/Products/Release/CleanShare.app

.PHONY: test project mac ios install uninstall clean

test:
	swift test --package-path Packages/LinkCleaner

project:
	xcodegen generate

# Signed with the local Apple Development identity so the Paste permission sticks across rebuilds.
mac: project
	xcodebuild -project CleanShare.xcodeproj -scheme CleanShareMac -configuration Release \
	  -derivedDataPath build CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="Apple Development" \
	  PROVISIONING_PROFILE_SPECIFIER= -quiet build

ios: project
	xcodebuild -project CleanShare.xcodeproj -scheme CleanShare -configuration Debug \
	  -destination 'generic/platform=iOS Simulator' -derivedDataPath build CODE_SIGNING_ALLOWED=NO -quiet build

install: mac
	pkill -x CleanShare || true
	rm -rf ~/Applications/CleanShare.app && mkdir -p ~/Applications && cp -R $(APP) ~/Applications/
	open ~/Applications/CleanShare.app

uninstall:
	pkill -x CleanShare || true
	rm -rf ~/Applications/CleanShare.app

clean:
	rm -rf build CleanShare.xcodeproj
