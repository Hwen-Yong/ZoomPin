#!/bin/bash
set -eu
cd "$(dirname "$0")"
mkdir -p .build
swiftc Sources/ZoomPin/{Drawing,Canvas,Settings,PinView,Palette,TextTool,StrokeTool,Windows,LiveZoom}.swift Tests/ZoomPinTests/main.swift -o .build/check
.build/check "$@"
