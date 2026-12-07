Unicode True
!include "MUI2.nsh"

!ifndef AppVersion
  !define AppVersion "1.6.5"
!endif

Name "Zıdlas IPTV ${AppVersion}"
OutFile "..\dist_installer\ZidlasIPTV-Windows-x64-Setup-${AppVersion}.exe"
InstallDir "$LOCALAPPDATA\Programs\ZidlasIPTV"
InstallDirRegKey HKCU "Software\ZidlasIPTV" "InstallDir"
RequestExecutionLevel user
SetCompressor /SOLID lzma

!define MUI_ABORTWARNING
!define MUI_FINISHPAGE_RUN "$INSTDIR\ZidlasIPTV.exe"
!define MUI_FINISHPAGE_RUN_TEXT "Zıdlas IPTV uygulamasını şimdi başlat"

!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH

!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES

!insertmacro MUI_LANGUAGE "Turkish"
!insertmacro MUI_LANGUAGE "English"

Section "Zıdlas IPTV (64-Bit)" SecMain
  SectionIn RO
  ; Çalışan eski sürümü kapat
  nsExec::ExecToLog 'taskkill /F /IM ZidlasIPTV.exe'
  nsExec::ExecToLog 'taskkill /F /IM open_iptv.exe'

  SetOutPath "$INSTDIR"
  File /r "..\build\windows\x64\runner\Release\*.*"

  WriteRegStr HKCU "Software\ZidlasIPTV" "InstallDir" "$INSTDIR"
  WriteUninstaller "$INSTDIR\Uninstall.exe"

  ; Program Ekle veya Kaldır kaydı
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\ZidlasIPTV" "DisplayName" "Zıdlas IPTV"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\ZidlasIPTV" "DisplayVersion" "${AppVersion}"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\ZidlasIPTV" "Publisher" "Zıdlas IPTV"
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\ZidlasIPTV" "UninstallString" '"$INSTDIR\Uninstall.exe"'
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\ZidlasIPTV" "DisplayIcon" "$INSTDIR\ZidlasIPTV.exe"
  WriteRegDWORD HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\ZidlasIPTV" "NoModify" 1
  WriteRegDWORD HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\ZidlasIPTV" "NoRepair" 1

  ; Başlat Menüsü ve Masaüstü kısayolları
  CreateDirectory "$SMPROGRAMS\Zıdlas IPTV"
  CreateShortCut "$SMPROGRAMS\Zıdlas IPTV\Zıdlas IPTV.lnk" "$INSTDIR\ZidlasIPTV.exe"
  CreateShortCut "$SMPROGRAMS\Zıdlas IPTV\Zıdlas IPTV Kaldır.lnk" "$INSTDIR\Uninstall.exe"
  CreateShortCut "$DESKTOP\Zıdlas IPTV.lnk" "$INSTDIR\ZidlasIPTV.exe"
SectionEnd

Section "Uninstall"
  nsExec::ExecToLog 'taskkill /F /IM ZidlasIPTV.exe'
  nsExec::ExecToLog 'taskkill /F /IM open_iptv.exe'
  Delete "$DESKTOP\Zıdlas IPTV.lnk"
  RMDir /r "$SMPROGRAMS\Zıdlas IPTV"
  RMDir /r "$INSTDIR"
  DeleteRegKey HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\ZidlasIPTV"
  DeleteRegKey HKCU "Software\ZidlasIPTV"
SectionEnd
