# Developer entry points. build.sh does the real work; SwiftPM is only used for tests.
.PHONY: all build test install dmg icon clean

# Without full Xcode, SwiftPM can't find the swift-testing framework that ships with the Command Line Tools, and the
# Testing+Foundation cross-import overlay ships without its module there, so turn overlays off.
CLT_FRAMEWORKS := /Library/Developer/CommandLineTools/Library/Developer/Frameworks
ifneq (,$(findstring CommandLineTools,$(shell xcode-select -p 2>/dev/null)))
TEST_FLAGS := -Xswiftc -F -Xswiftc $(CLT_FRAMEWORKS) -Xlinker -F -Xlinker $(CLT_FRAMEWORKS) -Xlinker -rpath -Xlinker $(CLT_FRAMEWORKS) \
              -Xswiftc -Xfrontend -Xswiftc -disable-cross-import-overlays
endif

all: build

build:
	./build.sh

test:
	swift test $(TEST_FLAGS)

install:
	./build.sh --install

dmg: build
	Tools/make-dmg.sh

icon:
	Tools/make-icon.sh

clean:
	rm -rf build .build
