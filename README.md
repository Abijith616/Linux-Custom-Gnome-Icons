# Linux Custom Gnome Icons

A powerful bash script to easily replace application and folder icons on any Linux desktop environment.

## 🎨 Features

- **Multi-DE Support**: Works with GNOME, KDE, XFCE, Cinnamon, MATE, Budgie, LXQt
- **Interactive Interface**: Terminal-based UI with arrow key navigation
- **App & Folder Icons**: Change both application icons and global folder themes
- **Safe Operations**: Non-destructive, works in user directories only
- **Auto Cache Updates**: Refreshes icon caches for all supported desktop environments

## 📋 Requirements

- Linux desktop environment (GNOME, KDE, XFCE, etc.)
- `gtk-update-icon-cache` (usually included with GTK3)
- Bash shell

## 🚀 Usage

### Quick Start
```bash
chmod +x icon-changer1.sh
./icon-changer1.sh
```

### How it Works
1. **Scan**: Automatically discovers all installed applications
2. **Select**: Use arrow keys to navigate, Enter to select
3. **Choose Icon**: Provide path to your new icon (SVG/PNG recommended)
4. **Apply**: Script handles all the technical details automatically

### Supported Icon Formats
- **SVG** (recommended for scalability)
- **PNG** 
- **XPM**

## 📁 What It Changes

### Application Icons
- Copies new icon to `~/.local/share/icons/hicolor/scalable/apps/`
- Updates `.desktop` file in `~/.local/share/applications/`
- Refreshes desktop environment caches

### Folder Icons
- Installs icons for all folder types (documents, downloads, music, etc.)
- Places icons in `~/.local/share/icons/hicolor/scalable/places/`
- Applies globally across the system

## 🔧 Technical Details

### Desktop Environment Detection
- Automatically detects your current DE from `XDG_CURRENT_DESKTOP`
- Uses appropriate configuration methods for each environment:
  - GNOME/Budgie/Unity: `gsettings`
  - KDE: `kdeglobals` file
  - XFCE: `xfconf-query`
  - MATE/Cinnamon: `gsettings` with respective schemas

### Application Discovery
Scans multiple directories for `.desktop` files:
- `/usr/share/applications` (system apps)
- `/usr/local/share/applications` (local system apps)
- `~/.local/share/applications` (user apps)
- Snap and Flatpak application directories

### Security Features
- Path traversal protection
- Input sanitization
- Non-destructive operations (user-space only)
- Safe file editing using temp files

## 📝 License

MIT License - Feel free to use, modify, and distribute.

## 🤝 Contributing

Contributions welcome! Please feel free to submit issues and enhancement requests.

---

**Note**: Changes may require a desktop session restart or re-login to take full effect.
