-- Handles Finder file-open events using Rex's explicit local-session action.
use framework "Foundation"
use scripting additions

on open openedFiles
  repeat with openedFile in openedFiles
    set scriptPath to POSIX path of (contents of openedFile)
    try
      my runInRex(scriptPath)
    on error errorMessage
      display alert "Could not open the file in Rex" message (scriptPath & return & errorMessage)
    end try
  end repeat
end open

-- Keep Finder paths literal and use the file's own interpreter or executable format.
on runInRex(scriptPath)
  set escapedPath to quoted form of scriptPath
  do shell script "/bin/test -f " & escapedPath & " && /bin/test -x " & escapedPath & " || { echo 'This file must be executable.' >&2; exit 1; }"
  set filePath to current application's NSString's stringWithString:scriptPath
  set parentPath to (filePath's stringByDeletingLastPathComponent()) as text
  set fileName to (filePath's lastPathComponent()) as text
  tell application id "com.superlogical.rex"
    new session named fileName at parentPath running ("exec " & escapedPath)
    activate
  end tell
end runInRex
