#define MyAppName "Guerreros Fit"
#define MyAppVersion "1.0.0"
#define MyAppPublisher "Guerreros Fit"
#define MyAppExeName "GuerrerosFit.exe"

[Setup]

AppId={{E8A42D5D-7F1A-4F40-9D6F-B51D3C6B4F12}

AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppPublisher={#MyAppPublisher}

DefaultDirName={localappdata}\Programs\Guerreros Fit

DefaultGroupName={#MyAppName}

DisableProgramGroupPage=yes

PrivilegesRequired=lowest

OutputDir=..\..\dist\installer

OutputBaseFilename=GuerrerosFit-Setup

SetupIconFile=..\..\frontend\public\favicon.ico

UninstallDisplayIcon={app}\{#MyAppExeName}

Compression=lzma2

SolidCompression=yes

WizardStyle=modern

ArchitecturesInstallIn64BitMode=x64


[Tasks]

Name: "desktopicon"; Description: "Crear un acceso directo en el escritorio"; GroupDescription: "Accesos directos:"; Flags: unchecked


[Files]

Source: "..\..\dist\GuerrerosFit\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "..\..\scripts\windows\Cerrar-GuerrerosFit.bat"; DestDir: "{app}"; Flags: ignoreversion

[Icons]

Name: "{autoprograms}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"

Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon

Name: "{autoprograms}\Cerrar Guerreros Fit"; Filename: "{app}\Cerrar-GuerrerosFit.bat"

[Run]

Filename: "{app}\{#MyAppExeName}"; Description: "Iniciar {#MyAppName}"; Flags: nowait postinstall skipifsilent