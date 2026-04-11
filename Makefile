build:
	swift build -c release

debug:
	swift build

run: build
	.build/release/pet

run-debug: debug
	.build/debug/pet
