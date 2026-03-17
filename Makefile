.PHONY: build release clean test-backend backend-setup backend-start run bundle

# Build debug
build:
	swift build

# Build release
release:
	swift build -c release

# Clean build artifacts
clean:
	swift package clean
	rm -rf build

# Setup backend
backend-setup:
	cd Backend && ./startup.sh --backend-only

# Start backend
backend-start:
	cd Backend && ./startup.sh

# Run backend tests
test-backend:
	cd Backend && uv run pytest tests/ -v

# Run all
run: backend-start
	swift run JarvisOS

# Bundle for distribution
bundle: release
	@echo "Creating app bundle..."
	@mkdir -p build/JarvisOS.app/Contents/MacOS
	@mkdir -p build/JarvisOS.app/Contents/Resources/Backend
	@cp .build/release/JarvisOS build/JarvisOS.app/Contents/MacOS/
	@if [ -f Sources/JarvisOS/Resources/Info.plist ]; then \
		cp Sources/JarvisOS/Resources/Info.plist build/JarvisOS.app/Contents/; \
	fi
	@rsync -a --exclude '.venv' --exclude '__pycache__' --exclude '*.pyc' \
		Backend/ build/JarvisOS.app/Contents/Resources/Backend/
	@echo "✅ Bundle created at build/JarvisOS.app"
