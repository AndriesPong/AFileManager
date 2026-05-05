# AFileManager

A native macOS application for browsing and transferring files between Android devices (via USB) and your Mac, using the **MTP (Media Transfer Protocol)**.

**No USB debugging required.** The device just needs to be in "File Transfer" mode when connected — the standard Android USB mode available on all devices without enabling developer options.

## Features

- **Device detection** — detects Android devices in MTP mode via IOKit USB notifications (attach/detach in real-time)
- **Multiple storages** — Internal Storage and SD Card shown as separate roots per device
- **File browsing** — list view (`NSOutlineView`) and column view (`NSBrowser`), toggled from the toolbar
- **Drag & drop (Android → Mac)** — drag files from the app onto Finder or any drop target
- **Drag & drop (Mac → Android)** — drag files from Finder into the app to push them to the device
- **Cross-device transfer** — drag files between two connected Android devices
- **Delete** — select files and press Delete; a permanent-deletion confirmation is required
- **Multiple devices** — all connected devices listed in the sidebar; each browsable independently

## Requirements

| Requirement | Value |
|---|---|
| macOS | 11.0 (Big Sur) or later |
| Architecture | arm64 (Apple Silicon) |
| CMake | ≥ 3.15, < 4.0 |
| Xcode | 13 or later (Swift 5, Clang) |
| Build tools | `autoreconf`, `automake`, `libtool` (via Homebrew: `brew install autoconf automake libtool`) |
| Android device | Any Android device — USB debugging **not** required; set USB mode to "File Transfer (MTP)" |

## Project Structure

```
AFileManager/
├── CMakeLists.txt              # Build system; builds libusb + libmtp at configure time
├── .gitignore
├── third_party/
│   ├── libmtp/                 # git submodule: github.com/libmtp/libmtp (LGPL-2.1)
│   └── libusb/                 # git submodule: github.com/libusb/libusb (LGPL-2.1)
├── resources/
│   └── Info.plist
├── src/
│   ├── main.swift              # NSApplication entry point
│   ├── Bridging/
│   │   └── MTPBridge.h         # C bridging header: #include <libmtp.h>
│   ├── App/
│   │   ├── AFileManagerApp.swift      # NSApplication subclass; disables window restoration
│   │   ├── AppDelegate.swift          # App lifecycle and menu bar
│   │   └── MainWindowController.swift # Main window, split view, toolbar wiring
│   ├── MTP/
│   │   ├── MTPDevice.swift            # Device model (bus/dev number, name, storages)
│   │   ├── MTPStorage.swift           # Storage model (storageId, description, capacity)
│   │   ├── MTPSession.swift           # Owns LIBMTP_mtpdevice_t*; serializes all libmtp calls
│   │   ├── MTPFileOperation.swift     # list, download, upload, delete — high-level async API
│   │   └── MTPDeviceMonitor.swift     # IOKit USB attach/detach → DeviceManager callbacks
│   ├── Models/
│   │   ├── AndroidFile.swift          # File/folder model identified by MTP objectId
│   │   └── DeviceManager.swift        # Connected device list; posts NSNotifications
│   ├── Views/
│   │   ├── SidebarViewController.swift      # Device + storage tree sidebar
│   │   ├── FileListViewController.swift     # NSOutlineView list mode with drag & drop
│   │   ├── FileColumnViewController.swift   # NSBrowser column mode
│   │   ├── FileBrowserContainerVC.swift     # Hosts list/column; handles mode toggle
│   │   ├── ToolbarDelegate.swift            # Toolbar: device name, view-mode toggle
│   │   └── ProgressSheet.swift             # Transfer progress sheet
│   └── Utilities/
│       ├── FileFormatter.swift    # File size and date formatting
│       └── DragDropHelper.swift   # NSFilePromiseProvider and cross-device pasteboard utils
└── tests/
    ├── CMakeLists.txt
    ├── MTPParsingTests/        # MTP metadata parsing, sort order, storage display name
    ├── FileFormatterTests/     # Size and date formatting
    ├── DeviceManagerTests/     # Device/file model equality, state, mutability
    └── FileOperationTests/     # Progress fractions, conflict resolution, path manipulation
```

## Building

### Prerequisites

Install build tools if not already present:

```sh
brew install autoconf automake libtool pkg-config
```

### 1. Clone with submodules

```sh
git clone --recurse-submodules <repo-url>
# or, if already cloned:
git submodule update --init --recursive
```

### 2. Configure and build

Run all commands from the repository root:

```sh
cmake -G Xcode -B build \
  -DCMAKE_OSX_ARCHITECTURES=arm64 \
  -DCMAKE_Swift_COMPILER=$(xcrun -f swiftc) \
  -DCMAKE_C_COMPILER=$(xcrun -f clang) \
  -DCMAKE_XCODE_ATTRIBUTE_CODE_SIGN_IDENTITY=- && \
cmake --build build --config Debug
```

During configure, CMake builds `libusb` and `libmtp` **out-of-source** inside `build/` and merges them into a single flat `.a` (required because macOS `ld` does not support the nested archives that libtool produces). Both libraries are rebuilt from scratch on every clean configure, so the result is always correct regardless of prior submodule state.

To do a clean rebuild at any time:

```sh
rm -rf build && cmake -G Xcode -B build \
  -DCMAKE_OSX_ARCHITECTURES=arm64 \
  -DCMAKE_Swift_COMPILER=$(xcrun -f swiftc) \
  -DCMAKE_C_COMPILER=$(xcrun -f clang) \
  -DCMAKE_XCODE_ATTRIBUTE_CODE_SIGN_IDENTITY=- && \
cmake --build build --config Debug
```

### 3. Build (Release)

```sh
cmake -G Xcode -B build \
  -DCMAKE_OSX_ARCHITECTURES=arm64 \
  -DCMAKE_Swift_COMPILER=$(xcrun -f swiftc) \
  -DCMAKE_C_COMPILER=$(xcrun -f clang) \
  -DCMAKE_XCODE_ATTRIBUTE_CODE_SIGN_IDENTITY=- && \
cmake --build build --config Release
```

The app bundle is at `build/Release/AFileManager.app`.

### 4. Run Tests

```sh
cd build && ctest -C Debug --verbose
```

Expected output:

```
MTPParsingTests    ....  Passed
FileFormatterTests ....  Passed
DeviceManagerTests ....  Passed
FileOperationTests ....  Passed

100% tests passed, 0 tests failed out of 4
```

### Open in Xcode (optional)

```sh
open build/AFileManager.xcodeproj
```

## Architecture Notes

- **MTP over ADB** — no USB debugging required; works on any Android device in File Transfer mode
- **libmtp** via C bridging header — standard open-source MTP implementation
- **libusb** as libmtp backend — USB communication layer, built as a merged static library
- **IOKit** for USB hotplug — device attach/detach without polling
- **All libmtp calls serialized** on a per-device `DispatchQueue` — libmtp is not thread-safe
- **AppKit only** — no SwiftUI; `NSBrowser` for column view has no SwiftUI equivalent on macOS 11
- **GCD** for async operations — `async/await` requires macOS 12+; GCD works on macOS 11
- **Unsandboxed** — required for direct USB access
