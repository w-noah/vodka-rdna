; VODKA per-user Windows installer (NSIS 3.x / MUI2)
; Built by scripts\build-release.ps1 with:
;   /DVERSION=x.y.z /DPAYLOAD=<staged-vodka-win64-dir> /DICON=<icon.ico> /DOUTFILE=<VODKA-Setup.exe>
;
; Installs into %LOCALAPPDATA%\VODKA (no admin / UAC required) so VODKA's
; built-in self-updater can update vodka-launcher.exe and vodka.exe in place.

Unicode True

!include "MUI2.nsh"
!include "FileFunc.nsh"

!ifndef VERSION
  !error "VERSION must be defined (/DVERSION=x.y.z)"
!endif
!ifndef PAYLOAD
  !error "PAYLOAD must be defined (/DPAYLOAD=path)"
!endif
!ifndef ICON
  !error "ICON must be defined (/DICON=path)"
!endif
!ifndef OUTFILE
  !error "OUTFILE must be defined (/DOUTFILE=path)"
!endif

!define APP_NAME "VODKA"
!define PUBLISHER "skuza-oss"
!define UNINSTALL_KEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\${APP_NAME}"
!define APP_KEY "Software\${APP_NAME}"

Name "${APP_NAME} ${VERSION}"
OutFile "${OUTFILE}"
InstallDir "$LOCALAPPDATA\${APP_NAME}"
InstallDirRegKey HKCU "${APP_KEY}" "InstallDir"
RequestExecutionLevel user
SetCompressor /SOLID lzma
ShowInstDetails show
ShowUnInstDetails show

; Modern UI configuration
!define MUI_ABORTWARNING
!define MUI_ICON "${ICON}"
!define MUI_UNICON "${ICON}"
!define MUI_WELCOMEPAGE_TITLE "Install ${APP_NAME} ${VERSION}"
!define MUI_WELCOMEPAGE_TEXT "This wizard installs ${APP_NAME} and its launcher into your user folder (no administrator rights needed).$\r$\n$\r$\nAfter installation, launch ${APP_NAME} from your Desktop or Start Menu shortcut to set up your files and start playing."
!define MUI_FINISHPAGE_RUN "$INSTDIR\vodka-launcher.exe"
!define MUI_FINISHPAGE_RUN_TEXT "Launch ${APP_NAME}"
!define MUI_FINISHPAGE_NOAUTOCLOSE

!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH

!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_UNPAGE_FINISH

!insertmacro MUI_LANGUAGE "English"

Section "Install" SecInstall
  SetOutPath "$INSTDIR"

  ; Copy only the release payload; never delete user-downloaded runtimes
  ; (dlss, fsr, streamline, D3D12, xess, mfg, mods, bindings.ini) on upgrade.
  File /r "${PAYLOAD}\*.*"

  ; Save install dir for future upgrades
  WriteRegStr HKCU "${APP_KEY}" "InstallDir" "$INSTDIR"

  ; Write uninstaller and HKCU Add/Remove Programs metadata
  WriteUninstaller "$INSTDIR\Uninstall.exe"

  ${GetSize} "$INSTDIR" "/S=0K" $0 $1 $2
  IntFmt $0 "0x%08X" $0

  WriteRegStr HKCU "${UNINSTALL_KEY}" "DisplayName" "${APP_NAME}"
  WriteRegStr HKCU "${UNINSTALL_KEY}" "DisplayVersion" "${VERSION}"
  WriteRegStr HKCU "${UNINSTALL_KEY}" "Publisher" "${PUBLISHER}"
  WriteRegStr HKCU "${UNINSTALL_KEY}" "DisplayIcon" "$INSTDIR\vodka-launcher.exe,0"
  WriteRegStr HKCU "${UNINSTALL_KEY}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKCU "${UNINSTALL_KEY}" "UninstallString" '"$INSTDIR\Uninstall.exe"'
  WriteRegStr HKCU "${UNINSTALL_KEY}" "QuietUninstallString" '"$INSTDIR\Uninstall.exe" /S'
  WriteRegDWORD HKCU "${UNINSTALL_KEY}" "NoModify" 1
  WriteRegDWORD HKCU "${UNINSTALL_KEY}" "NoRepair" 1
  WriteRegDWORD HKCU "${UNINSTALL_KEY}" "EstimatedSize" "$0"

  ; Start Menu and Desktop shortcuts (WorkingDirectory = $INSTDIR)
  CreateDirectory "$SMPROGRAMS\${APP_NAME}"
  CreateShortCut "$SMPROGRAMS\${APP_NAME}\${APP_NAME}.lnk" "$INSTDIR\vodka-launcher.exe" "" "$INSTDIR\vodka-launcher.exe" 0
  CreateShortCut "$SMPROGRAMS\${APP_NAME}\Uninstall ${APP_NAME}.lnk" "$INSTDIR\Uninstall.exe"
  CreateShortCut "$DESKTOP\${APP_NAME}.lnk" "$INSTDIR\vodka-launcher.exe" "" "$INSTDIR\vodka-launcher.exe" 0
SectionEnd

Section "Uninstall"
  ; Remove shortcuts
  Delete "$DESKTOP\${APP_NAME}.lnk"
  Delete "$SMPROGRAMS\${APP_NAME}\${APP_NAME}.lnk"
  Delete "$SMPROGRAMS\${APP_NAME}\Uninstall ${APP_NAME}.lnk"
  RMDir "$SMPROGRAMS\${APP_NAME}"

  ; Remove only files/folders installed by VODKA (preserve user files if any)
  !include "${UNINSTALL_FILES}"
  Delete "$INSTDIR\Uninstall.exe"
  RMDir "$INSTDIR\shader-replace"
  RMDir "$INSTDIR\scripts"
  RMDir "$INSTDIR\licenses"
  RMDir "$INSTDIR\vodka-rdna-fix"
  RMDir "$INSTDIR"

  ; Clean registry entries
  DeleteRegKey HKCU "${UNINSTALL_KEY}"
  DeleteRegKey HKCU "${APP_KEY}"
SectionEnd
