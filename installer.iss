[Setup]
AppName=Asia Prices
AppVersion=1.7.0
DefaultDirName={autopf}\AsiaPrices
DefaultGroupName=Asia Prices
OutputDir=Output
OutputBaseFilename=AsiaSetup
Compression=lzma
SolidCompression=yes

[Files]
Source: "build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion

[Icons]
Name: "{group}\Asia Prices"; Filename: "{app}\asia_prices.exe"
Name: "{autodesktop}\Asia Prices"; Filename: "{app}\asia_prices.exe"

[Run]
Filename: "{app}\asia_prices.exe"; Description: "Run Asia Prices"; Flags: nowait postinstall skipifsilent
