on run argv
set targetPose to item 1 of argv
tell application "System Events"
 repeat 8 times
  repeat with proc in (every application process whose name contains "Device")
   try
    set nodes to entire contents of front window of proc
    repeat with node in nodes
     try
      set nm to name of node as text
      set ds to description of node as text
      set hh to help of node as text
      if nm is targetPose or ds is targetPose or hh is targetPose then
       click node
       delay 2
       return "Selected " & targetPose
      end if
     end try
    end repeat
   end try
  end repeat
  delay 1
 end repeat
end tell
return "Pose control unavailable. Verify active panel dimensions and pixels."
end run
