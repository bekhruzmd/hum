on run argv
  set volumeName to item 1 of argv
  set backgroundPath to item 2 of argv
  tell application "Finder"
    tell disk (volumeName)
      open
      set current view of container window to icon view
      set toolbar visible of container window to false
      set statusbar visible of container window to false
      set bounds of container window to {120, 120, 760, 560}
      set viewOptions to icon view options of container window
      set arrangement of viewOptions to not arranged
      set icon size of viewOptions to 112
      set background picture of viewOptions to (POSIX file backgroundPath) as alias
      set position of item "Hum.app" of container window to {150, 218}
      set position of item "Applications" of container window to {490, 218}
      close container window
    end tell
  end tell
end run
