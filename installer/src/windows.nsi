Unicode true
Name "Launchpad X for MPC"
OutFile "LaunchpadX-MPC-Setup.exe"
RequestExecutionLevel user
SilentInstall silent
Section
  InitPluginsDir
  SetOutPath "$PLUGINSDIR"
  File "install.cmd"
  File "payload.sh"
  ExecWait '"$SYSDIR\cmd.exe" /c ""$PLUGINSDIR\install.cmd""'
  SetOutPath "$TEMP"
SectionEnd
