#!/bin/bash

# OleksandrAi Android Build Script
# This script builds the APK and provides SHA256 for integrity checking

set -e

echo "🔨 Building OleksandrAi Android APK..."
echo ""

# Colors for output
GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Check if Flutter is installed
if ! command -v flutter &> /dev/null; then
    echo -e "${YELLOW}Flutter not found. Please install Flutter first.${NC}"
    exit 1
fi

echo -e "${BLUE}Flutter version:${NC}"
flutter --version
echo ""

# Get dependencies
echo -e "${BLUE}Installing dependencies...${NC}"
flutter pub get
echo ""

# Build APK
echo -e "${BLUE}Building APK in release mode...${NC}"
flutter build apk --release
echo ""

# Find the APK
APK_PATH=$(find build/app/outputs/flutter-apk -name "*.apk" | head -n 1)

if [ -z "$APK_PATH" ]; then
    echo -e "${YELLOW}APK build failed or not found${NC}"
    exit 1
fi

APK_NAME=$(basename "$APK_PATH")
APK_SIZE=$(du -h "$APK_PATH" | cut -f1)
SHA256=$(sha256sum "$APK_PATH" | cut -d' ' -f1)

# Create output directory
OUTPUT_DIR="build_output"
mkdir -p "$OUTPUT_DIR"

# Copy APK to output directory
cp "$APK_PATH" "$OUTPUT_DIR/"

# Generate build info
cat > "$OUTPUT_DIR/build_info.txt" << EOF
OleksandrAi Android APK Build Information
=============================================

APK Name: $APK_NAME
Size: $APK_SIZE
SHA256: $SHA256
Build Date: $(date -u +'%Y-%m-%d %H:%M:%S UTC')
Platform: Android
Mode: Release

File Location: $OUTPUT_DIR/$APK_NAME

SHA256 Verification:
sha256sum $APK_NAME
EOF

echo -e "${GREEN}✅ Build completed successfully!${NC}"
echo ""
echo "📦 Build Information:"
echo "   APK: $APK_NAME"
echo "   Size: $APK_SIZE"
echo "   SHA256: $SHA256"
echo "   Location: $OUTPUT_DIR/$APK_NAME"
echo ""
echo "📋 Build info saved to: $OUTPUT_DIR/build_info.txt"
echo ""
echo "🔍 To verify APK integrity:"
echo "   sha256sum $OUTPUT_DIR/$APK_NAME"
echo ""