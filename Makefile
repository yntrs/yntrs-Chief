.PHONY: build test app run clean

build:
	swift build -c release

test:
	swift test

app:
	./scripts/build-app.sh release

run: app
	open dist/YntrsChief.app

clean:
	rm -rf .build dist
