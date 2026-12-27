[Setup]
AppId=Asia Prices
AppName=حسابداری آسیا
AppVersion=1.9.2
DefaultDirName={autopf}\AsiaPrices
DefaultGroupName=حسابداری آسیا
OutputDir=Output
OutputBaseFilename=AsiaSetup
Compression=lzma
SolidCompression=yes

[Files]
Source: "build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion

[Icons]
Name: "{group}\حسابداری آسیا"; Filename: "{app}\asia_prices.exe"
Name: "{autodesktop}\حسابداری آسیا"; Filename: "{app}\asia_prices.exe"

[Run]
Filename: "{app}\asia_prices.exe"; Description: "اجرای حسابداری آسیا"; Flags: nowait postinstall skipifsilent
