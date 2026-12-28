# WindowKeys

A small macOS menu bar app that moves and resizes the front window with keyboard shortcuts. You can also draw your own window shapes and give them shortcuts.

It has no network code and no dependencies beyond macOS itself.

## Requirements

- macOS 14 or later
- A Mac with Apple silicon (the build script doesn't make an Intel version)
- Apple's command line tools: `xcode-select --install`

## Install

1. Download or clone this repository, then run this in its folder:

   ```bash
   ./build.sh
   ```

2. Move `build/WindowKeys.app` to your Applications folder. Do this before turning on Open at Login, because each build replaces the copy in `build/`.
3. Open WindowKeys. When macOS asks, turn it on in **System Settings > Privacy & Security > Accessibility**. It needs this to move other apps' windows.

If you use another window manager, quit it or change its shortcuts first. If both apps use the same keys, both may respond.

## Default shortcuts

Hold Control and Option (⌃⌥), then press:

| Key | Window |
| --- | --- |
| ← → ↑ ↓ | Left, right, top or bottom half |
| D, F, G | Left, middle or right third |
| E, T | Left or right two-thirds |
| S | Middle half |
| U, I, J, K | Top left, top right, bottom left or bottom right corner |
| Return | Fill the screen |
| C | Centre, same size |
| Delete | Back to where it was before you used a shape |

Letters and numbers refer to key positions on a US keyboard. On other layouts, the key you press may have a different label.

## Change the shortcuts

- **Draw a shape:** choose **Add My Own Shape…** from the menu.
- **Edit the file:** choose **Edit Shortcuts File…**, save your changes, then choose **Reload Shortcuts**. The file explains its own format.

Your shortcuts are in `~/Library/Application Support/WindowKeys/layouts.txt`. The `layouts.txt` in this repository only supplies the defaults the first time the app runs.

## Update

Quit WindowKeys, build again and replace the copy in Applications. The app isn't signed with an Apple developer certificate, so macOS may treat a changed build as a new app. If windows stop moving, remove WindowKeys from the Accessibility list in System Settings and add it again.

## Uninstall

1. Turn off **Open at Login** in the menu, then quit WindowKeys.
2. Delete the app and the `~/Library/Application Support/WindowKeys` folder.
3. Remove WindowKeys from the Accessibility list in System Settings.

## Licence

[MIT](LICENSE)
