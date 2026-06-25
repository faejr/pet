build:
	swift build -c release

debug:
	swift build

run: build
	.build/release/pet

run-debug: debug
	.build/debug/pet

# Regenerate the app icon from the first frame of the cat Lottie
icon: build
	./scripts/make-icon.sh

# Bundle into a double-clickable Pet.app
app:
	./scripts/package.sh release

# Build the app and install it into /Applications
install: app
	rm -rf /Applications/Pet.app
	cp -R .build/release/Pet.app /Applications/Pet.app
	open /Applications/Pet.app
