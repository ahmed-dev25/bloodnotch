; Bloodnotch - per-user Windows installer (NSIS 3, Unicode, no admin required)
;
; Built by scripts\package.ps1 from the repository root. The installer:
;   * copies bloodnotch.exe + chime.wav + docs + icon into %LOCALAPPDATA%\Programs\Bloodnotch
;   * writes an uninstaller and registers it under HKCU Uninstall
;   * adds Start Menu shortcuts (app + uninstall)
;   * optional sections: Desktop shortcut, "Start Bloodnotch when I sign in" (HKCU Run, on by default)
;   * asks a running Bloodnotch to close (WM_CLOSE) before installing / uninstalling
;
; The build is unsigned (no code signing): Windows SmartScreen may warn on first run.
; Settings in %LOCALAPPDATA%\Bloodnotch are kept on uninstall.

Unicode true
!include "MUI2.nsh"
!include "LogicLib.nsh"
!include "WinMessages.nsh"
!include "x64.nsh"

!ifndef APP_VERSION
  !define APP_VERSION "0.2.0"
!endif

!define APP_NAME "Bloodnotch"
!define APP_PUBLISHER "Bloodnotch contributors"
!define APP_EXE "bloodnotch.exe"
!define APP_ICON "bloodnotch.ico"
!define UNINST_KEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\${APP_NAME}"
!define RUN_KEY "Software\Microsoft\Windows\CurrentVersion\Run"

!define MUI_ICON "..\assets\bloodnotch.ico"
!define MUI_UNICON "..\assets\bloodnotch.ico"
!define MUI_ABORTWARNING
!define MUI_FINISHPAGE_RUN "$INSTDIR\${APP_EXE}"
!define MUI_FINISHPAGE_RUN_TEXT "Launch Bloodnotch"
!define MUI_WELCOMEPAGE_TITLE "${APP_NAME} ${APP_VERSION}"
!define MUI_WELCOMEPAGE_TEXT "Bloodnotch is a native macOS-style notch for Windows: a blood-themed overlay with falling blood, media controls, clock, system stats, timer, calendar and a file shelf.$\r$\n$\r$\nIt installs for your user account only (no administrator needed) into:$\r$\n$LOCALAPPDATA\Programs\Bloodnotch$\r$\n$\r$\nThis preview build is unsigned; Windows SmartScreen may warn the first time - choose 'More info' then 'Run anyway'."

Name "${APP_NAME} ${APP_VERSION}"
OutFile "..\dist\Bloodnotch-${APP_VERSION}-setup.exe"
InstallDir "$LOCALAPPDATA\Programs\Bloodnotch"
InstallDirRegKey HKCU "Software\${APP_NAME}" "InstallDir"
RequestExecutionLevel user
ShowInstDetails show
ShowUninstDetails show
SetCompressor /SOLID lzma

!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_COMPONENTS
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "English"

Function CloseRunning
  ; Ask the overlay to quit cleanly (WM_CLOSE -> EV_QUIT), then force-kill any stragglers.
  FindWindow $0 "" "Bloodnotch"
  ${If} $0 != 0
    DetailPrint "Closing running Bloodnotch..."
    SendMessage $0 ${WM_CLOSE} 0 0 /TIMEOUT=1500
    Sleep 500
  ${EndIf}
  nsExec::Exec '"$SYSDIR\taskkill.exe" /IM ${APP_EXE} /F'
  Pop $0
  Sleep 200
FunctionEnd

Function .onInit
  ; Refuse to run on 32-bit Windows.
  ${IfNot} ${RunningX64}
    MessageBox MB_OK|MB_ICONSTOP "${APP_NAME} requires 64-bit Windows 10 or 11."
    Abort
  ${EndIf}
FunctionEnd

Section "Bloodnotch (required)" SecMain
  SectionIn RO
  Call CloseRunning
  SetOutPath "$INSTDIR"
  File "..\dist\${APP_EXE}"
  File "..\dist\chime.wav"
  File "..\assets\${APP_ICON}"
  File "..\README.md"
  File "..\LICENSE"
  File "..\CHANGELOG.md"
  WriteUninstaller "$INSTDIR\uninstall.exe"

  WriteRegStr HKCU "Software\${APP_NAME}" "InstallDir" "$INSTDIR"
  WriteRegStr HKCU "Software\${APP_NAME}" "Version" "${APP_VERSION}"

  WriteRegStr HKCU "${UNINST_KEY}" "DisplayName" "${APP_NAME}"
  WriteRegStr HKCU "${UNINST_KEY}" "DisplayVersion" "${APP_VERSION}"
  WriteRegStr HKCU "${UNINST_KEY}" "Publisher" "${APP_PUBLISHER}"
  WriteRegStr HKCU "${UNINST_KEY}" "DisplayIcon" "$INSTDIR\${APP_ICON}"
  WriteRegStr HKCU "${UNINST_KEY}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKCU "${UNINST_KEY}" "UninstallString" '"$INSTDIR\uninstall.exe"'
  WriteRegDWORD HKCU "${UNINST_KEY}" "NoModify" 1
  WriteRegDWORD HKCU "${UNINST_KEY}" "NoRepair" 1

  CreateDirectory "$SMPROGRAMS\${APP_NAME}"
  CreateShortCut "$SMPROGRAMS\${APP_NAME}\${APP_NAME}.lnk" "$INSTDIR\${APP_EXE}" "" "$INSTDIR\${APP_ICON}" 0
  CreateShortCut "$SMPROGRAMS\${APP_NAME}\Uninstall ${APP_NAME}.lnk" "$INSTDIR\uninstall.exe"
SectionEnd

Section "Start Bloodnotch when I sign in" SecStartup
  WriteRegStr HKCU "${RUN_KEY}" "${APP_NAME}" '"$INSTDIR\${APP_EXE}"'
SectionEnd

Section /o "Desktop shortcut" SecDesktop
  CreateShortCut "$DESKTOP\${APP_NAME}.lnk" "$INSTDIR\${APP_EXE}" "" "$INSTDIR\${APP_ICON}" 0
SectionEnd

!insertmacro MUI_FUNCTION_DESCRIPTION_BEGIN
  !insertmacro MUI_DESCRIPTION_TEXT ${SecMain} "The Bloodnotch application, icon, documentation and uninstaller (required)."
  !insertmacro MUI_DESCRIPTION_TEXT ${SecStartup} "Launch Bloodnotch automatically when you sign in to Windows (recommended for a notch app)."
  !insertmacro MUI_DESCRIPTION_TEXT ${SecDesktop} "Add a Bloodnotch shortcut to your Desktop."
!insertmacro MUI_FUNCTION_DESCRIPTION_END

Section "Uninstall"
  Call un.CloseRunning
  Delete "$INSTDIR\${APP_EXE}"
  Delete "$INSTDIR\chime.wav"
  Delete "$INSTDIR\${APP_ICON}"
  Delete "$INSTDIR\README.md"
  Delete "$INSTDIR\LICENSE"
  Delete "$INSTDIR\CHANGELOG.md"
  Delete "$INSTDIR\uninstall.exe"
  RMDir "$INSTDIR"

  Delete "$SMPROGRAMS\${APP_NAME}\${APP_NAME}.lnk"
  Delete "$SMPROGRAMS\${APP_NAME}\Uninstall ${APP_NAME}.lnk"
  RMDir "$SMPROGRAMS\${APP_NAME}"
  Delete "$DESKTOP\${APP_NAME}.lnk"

  DeleteRegKey HKCU "${UNINST_KEY}"
  DeleteRegKey HKCU "Software\${APP_NAME}"
  DeleteRegValue HKCU "${RUN_KEY}" "${APP_NAME}"
  ; Settings in %LOCALAPPDATA%\Bloodnotch are intentionally kept.
SectionEnd

Function un.CloseRunning
  FindWindow $0 "" "Bloodnotch"
  ${If} $0 != 0
    DetailPrint "Closing running Bloodnotch..."
    SendMessage $0 ${WM_CLOSE} 0 0 /TIMEOUT=1500
    Sleep 500
  ${EndIf}
  nsExec::Exec '"$SYSDIR\taskkill.exe" /IM ${APP_EXE} /F'
  Pop $0
  Sleep 200
FunctionEnd
