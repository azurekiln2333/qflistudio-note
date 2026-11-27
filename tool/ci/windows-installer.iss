#define AppVersion "1.0.0"
#ifndef BundleDir
#define BundleDir "build\\windows\\x64\\runner\\Release"
#endif
#ifndef OutputDir
#define OutputDir "dist\\windows"
#endif

[Setup]
AppId={{3E5CB0B1-4E33-4F77-8B8A-1C4E4B7D8A51}
AppName=QFLINote
AppVersion={#AppVersion}
AppPublisher=AzureKiln
DefaultDirName={autopf}\QFLINote
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir={#OutputDir}
OutputBaseFilename=QFLINote-windows-x64-candidate
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
Uninstallable=yes

[Files]
Source: "{#BundleDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autodesktop}\QFLINote"; Filename: "{app}\qfli_note.exe"
Name: "{autoprograms}\QFLINote"; Filename: "{app}\qfli_note.exe"
