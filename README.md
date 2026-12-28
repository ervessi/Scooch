# Scooch

A small macOS menu bar app that moves and resizes the front window with keyboard shortcuts. You can also draw your own window shapes and give them shortcuts.

It has no network code and no dependencies beyond macOS itself.

<img src="docs/menu.png" width="337" alt="The Scooch menu, showing a small picture of each window shape beside its name and shortcut">

## Requirements

- macOS 14 or later
- A Mac with Apple silicon (the build script doesn't make an Intel version)
- Apple's command line tools: `xcode-select --install`

## Install

1. Download or clone this repository, then run this in its folder:

   ```bash
   ./build.sh
   ```

2. Move `build/Scooch.app` to your Applications folder. Do this before turning on Open at Login, because each build replaces the copy in `build/`.
3. Open Scooch. When macOS asks, turn it on in **System Settings > Privacy & Security > Accessibility**. It needs this to move other apps' windows.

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

![The 15 built-in window shapes with their shortcuts](docs/shapes.png)

Letters and numbers refer to key positions on a US keyboard. On other layouts, the key you press may have a different label.

## Change the shortcuts

- **Draw a shape:** choose **Add My Own Shape…** from the menu.
- **Edit the file:** choose **Edit Shortcuts File…**, save your changes, then choose **Reload Shortcuts**. The file explains its own format.

<img src="docs/add-shape.png" width="600" alt="The Add My Own Shape window, with a shape drawn on the left two-thirds of the screen">

Your shortcuts are in `~/Library/Application Support/Scooch/layouts.txt`. The `layouts.txt` in this repository only supplies the defaults the first time the app runs.

## Update

Quit Scooch, build again and replace the copy in Applications. The app isn't signed with an Apple developer certificate, so macOS may treat a changed build as a new app. If windows stop moving, remove Scooch from the Accessibility list in System Settings and add it again.

## Uninstall

1. Turn off **Open at Login** in the menu, then quit Scooch.
2. Delete the app and the `~/Library/Application Support/Scooch` folder.
3. Remove Scooch from the Accessibility list in System Settings.

## Licence

[MIT](LICENSE)
