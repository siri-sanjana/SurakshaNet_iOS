#!/bin/bash

# SurakshaNet iOS Project Setup Script
# This script helps configure the Xcode project for deployment

echo "🛡️ SurakshaNet iOS Project Setup"
echo "=================================="

# Check if Xcode is installed
if ! command -v xcodebuild &> /dev/null; then
    echo "❌ Xcode is not installed. Please install Xcode from the App Store."
    exit 1
fi

echo "✅ Xcode found"

# Create Info.plist if it doesn't exist
if [ ! -f "SurakshaNet/Info.plist" ]; then
    echo "Creating Info.plist..."
    cp Info.plist SurakshaNet/Info.plist
    echo "✅ Info.plist created"
fi

# Check for required Swift files
echo "Checking project structure..."
required_files=(
    "SurakshaNet/ContentView.swift"
    "SurakshaNet/SurakshaNetViewModel.swift"
    "SurakshaNet/FusionEngine.swift"
    "SurakshaNet/AlertSystem.swift"
    "SurakshaNet/Pipelines/AudioPipeline.swift"
    "SurakshaNet/Pipelines/MotionPipeline.swift"
    "SurakshaNet/Pipelines/LocationPipeline.swift"
)

missing_files=()
for file in "${required_files[@]}"; do
    if [ ! -f "$file" ]; then
        missing_files+=("$file")
    fi
done

if [ ${#missing_files[@]} -eq 0 ]; then
    echo "✅ All required files found"
else
    echo "❌ Missing files:"
    for file in "${missing_files[@]}"; do
        echo "  - $file"
    done
fi

# Create iOS Shortcuts template
echo ""
echo "📱 iOS Shortcuts Setup Instructions:"
echo "====================================="
echo "1. Open Shortcuts app on your iPhone"
echo "2. Create new shortcut named 'SurakshaNet SMS'"
echo "3. Add 'Send Message' action"
echo "4. Configure to accept phone number and message as inputs"
echo "5. Allow running without asking"
echo ""
echo "6. Create another shortcut named 'SurakshaNet Call'"
echo "7. Add 'Call' action"
echo "8. Configure to accept phone number as input"
echo "9. Allow running without asking"

# Build project to check for errors
echo ""
echo "🔨 Building project to check for errors..."
xcodebuild -project SurakshaNet.xcodeproj -scheme SurakshaNet -destination 'platform=iOS Simulator,name=iPhone 15' clean build

if [ $? -eq 0 ]; then
    echo "✅ Project builds successfully!"
    echo ""
    echo "🚀 Ready for deployment!"
    echo "Next steps:"
    echo "1. Open SurakshaNet.xcodeproj in Xcode"
    echo "2. Select your iPhone as target device"
    echo "3. Update signing certificate with your Apple ID"
    echo "4. Build and run on your device"
else
    echo "❌ Build failed. Please check the error messages above."
fi

echo ""
echo "📋 Quick Testing Checklist:"
echo "==========================="
echo "□ App installs on iPhone"
echo "□ All permissions granted"
echo "□ iOS Shortcuts configured"
echo "□ Emergency contacts added"
echo "□ Test scenario triggers alerts"
echo "□ SMS and calls work properly"