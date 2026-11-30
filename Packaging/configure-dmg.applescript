on run arguments
    set volumePath to item 1 of arguments
    set mountedFolder to (POSIX file volumePath) as alias
    set backgroundFile to (POSIX file (volumePath & "/.background/Install.png")) as alias

    tell application "Finder"
        open mountedFolder
        set installerWindow to front window
        set current view of installerWindow to icon view
        set toolbar visible of installerWindow to false
        set statusbar visible of installerWindow to false
        set bounds of installerWindow to {100, 100, 860, 700}

        set viewOptions to icon view options of installerWindow
        set arrangement of viewOptions to not arranged
        set icon size of viewOptions to 112
        set text size of viewOptions to 13
        set background picture of viewOptions to backgroundFile

        set position of item "Agent MD.app" of mountedFolder to {175, 270}
        set position of item "Applications" of mountedFolder to {565, 270}
        update mountedFolder without registering applications
        close installerWindow
    end tell
end run
