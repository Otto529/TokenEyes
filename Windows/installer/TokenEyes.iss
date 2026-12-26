#define AppVer GetVersionNumbersString(Payload + "\TokenEyes.exe")
#define Version RemoveFileExt(AppVer)
[Setup]
AppId=TokenEyes-22E1893D
AppName=TokenEyes
AppVersion={#Version}
AppVerName=TokenEyes {#Version}
AppPublisher=TokenEyes
AppPublisherURL=https://github.com/Otto529/TokenEyes
AppSupportURL=https://github.com/Otto529/TokenEyes/issues
VersionInfoVersion={#AppVer}
VersionInfoDescription=TokenEyes 安装程序
DefaultDirName={localappdata}\Programs\TokenEyes
DefaultGroupName=TokenEyes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
SetupIconFile=..\TokenEyes.ico
UninstallDisplayIcon={app}\TokenEyes.exe
OutputDir=..\bin\Setup
OutputBaseFilename=TokenEyes-{#Version}-Windows-x64-Setup
WizardStyle=modern
DisableWelcomePage=no
DisableDirPage=no
DisableProgramGroupPage=yes
UsePreviousAppDir=yes
AllowUNCPath=no
AllowRootDirectory=no
Compression=lzma2/normal
SolidCompression=yes
RestartApplications=no
SetupMutex=Local\TokenEyes-22E1893D-Setup

[Tasks]
Name: "desktop"; Description: "创建桌面快捷方式"; Flags: unchecked

[Files]
Source: "{#Payload}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs

[Icons]
Name: "{userprograms}\TokenEyes"; Filename: "{app}\TokenEyes.exe"
Name: "{userdesktop}\TokenEyes"; Filename: "{app}\TokenEyes.exe"; Tasks: desktop

[Run]
Filename: "{app}\TokenEyes.exe"; Description: "启动 TokenEyes"; Flags: postinstall nowait skipifsilent

[LangOptions]
LanguageName=简体中文
LanguageID=$0804
DialogFontName=Microsoft YaHei UI
DialogFontSize=9
WelcomeFontName=Microsoft YaHei UI
WelcomeFontSize=15

[Messages]
SetupAppTitle=安装
SetupWindowTitle=%1 安装
NameAndVersion=%1 %2
UninstallAppTitle=卸载
UninstallAppFullTitle=卸载 %1
ConfirmTitle=确认
ErrorTitle=错误
InformationTitle=提示
ButtonBack=< 上一步(&B)
ButtonNext=下一步(&N) >
ButtonInstall=安装(&I)
ButtonOK=确定
ButtonCancel=取消
ButtonYes=是(&Y)
ButtonNo=否(&N)
ButtonFinish=完成(&F)
ButtonBrowse=浏览(&B)…
ButtonWizardBrowse=浏览(&R)…
ButtonNewFolder=新建文件夹
WelcomeLabel1=欢迎使用 TokenEyes 安装程序
WelcomeLabel2=此向导将帮助你安装 [name/ver]。%n%n已包含 .NET 桌面运行时和 Rust 统计核心，安装时无需联网。%n%n如已打开便携版，请先右击系统托盘中的 TokenEyes 图标，选择“退出”。
ClickNext=点击“下一步”继续。
ExitSetupTitle=退出安装
ExitSetupMessage=安装尚未完成。确定要退出吗？
WizardSelectDir=选择安装位置
SelectDirDesc=将 TokenEyes 安装到哪个文件夹？
SelectDirLabel3=安装程序将在下列文件夹中安装 TokenEyes。
SelectDirBrowseLabel=点击“浏览”更改安装路径，或点击“下一步”继续。
BrowseDialogTitle=选择文件夹
BrowseDialogLabel=选择一个文件夹，然后点击“确定”。
DiskSpaceGBLabel=至少需要 [gb] GB 可用磁盘空间。
DiskSpaceMBLabel=至少需要 [mb] MB 可用磁盘空间。
DirExistsTitle=文件夹已存在
DirExists=文件夹 %1 已存在。要继续吗？
InvalidDirName=文件夹名称无效。
InvalidDrive=所选驱动器不存在或无法访问。
InvalidPath=请输入包含盘符的完整安装路径。
WizardSelectTasks=选择附加任务
SelectTasksDesc=选择快捷方式
SelectTasksLabel2=安装程序将创建开始菜单入口。你也可以选择创建桌面快捷方式。
WizardReady=准备安装
ReadyLabel1=即将在当前用户的电脑上安装 [name]。
ReadyLabel2a=点击“安装”继续，或点击“上一步”修改设置。
ReadyLabel2b=点击“安装”继续。
ReadyMemoDir=安装位置
ReadyMemoTasks=附加任务
WizardPreparing=正在准备安装
PreparingDesc=正在检查安装环境。
WizardInstalling=正在安装
InstallingLabel=正在安装 [name]，请稍候。
StatusCreateDirs=正在创建文件夹…
StatusExtractFiles=正在解压程序文件…
StatusCreateIcons=正在创建快捷方式…
StatusCreateRegistryEntries=正在写入安装记录…
StatusSavingUninstall=正在保存卸载信息…
StatusRunProgram=正在完成安装…
StatusRollback=正在撤销更改…
FinishedHeadingLabel=TokenEyes 安装完成
FinishedLabel=你可以从开始菜单打开 TokenEyes。关闭主窗口后，程序会驻留系统托盘。
FinishedLabelNoIcons=已成功安装 [name]。
ClickFinish=点击“完成”退出安装程序。
ConfirmUninstall=确定卸载 %1 及其自带的运行时吗？%n%n个人偏好和 AI 工具的会话记录将保留。
WizardUninstalling=正在卸载
UninstallStatusLabel=正在从电脑中移除 %1，请稍候。
StatusUninstalling=正在卸载 %1…
UninstalledAll=已成功卸载 %1。
UninstalledMost=已卸载 %1，部分正在使用的文件未能移除。
SetupAlreadyRunning=安装程序已经在运行。

[Code]
const
  UninstallKey = 'Software\Microsoft\Windows\CurrentVersion\Uninstall\TokenEyes-22E1893D_is1';
  RunningMutex = 'Local\TokenEyes-22E1893D-Installed';
  CloseHint = '请先右击系统托盘中的 TokenEyes 图标并选择“退出”，再继续操作。';
var
  Maintenance: TInputOptionWizardPage;
  InstalledDir, Uninstaller: String;
  Existing, Removing: Boolean;

function DetectInstall: Boolean;
var
  Command: String;
begin
  Result := False;
  if not RegQueryStringValue(HKCU, UninstallKey, 'InstallLocation', InstalledDir) then exit;
  if not RegQueryStringValue(HKCU, UninstallKey, 'UninstallString', Command) then exit;
  InstalledDir := RemoveBackslashUnlessRoot(InstalledDir);
  Uninstaller := RemoveQuotes(Command);
  Result := (CompareText(ExtractFileDir(Uninstaller), InstalledDir) = 0) and
    (Pos('unins', Lowercase(ExtractFileName(Uninstaller))) = 1) and
    FileExists(Uninstaller) and FileExists(AddBackslash(InstalledDir) + 'TokenEyes.install');
end;

procedure InitializeWizard;
begin
  Existing := DetectInstall;
  Maintenance := CreateInputOptionPage(wpWelcome, '已安装 TokenEyes',
    '请选择要执行的操作', '安装位置：' + InstalledDir, True, False);
  Maintenance.Add('重新安装    在原位置更新或修复 TokenEyes');
  Maintenance.Add('卸载    移除程序和随附的运行时，保留个人偏好');
  Maintenance.SelectedValueIndex := 0;
  if Existing then begin
    WizardForm.DirEdit.Text := InstalledDir;
    Log('TokenEyes maintenance mode');
  end else Log('TokenEyes first installation');
end;

function ShouldSkipPage(PageID: Integer): Boolean;
begin
  Result := ((PageID = Maintenance.ID) and not Existing) or
    (Existing and ((PageID = wpWelcome) or (PageID = wpSelectDir)));
end;

procedure CancelButtonClick(CurPageID: Integer; var Cancel, Confirm: Boolean);
begin
  if Removing then begin
    Cancel := True;
    Confirm := False;
  end;
end;

function NextButtonClick(CurPageID: Integer): Boolean;
var
  Code: Integer;
begin
  Result := True;
  if (CurPageID = wpSelectDir) and not Existing and
    FileExists(AddBackslash(WizardDirValue) + 'TokenEyes.exe') then begin
    MsgBox('此文件夹中已有 TokenEyes。请选择新的安装目录，以保留原有文件。', mbError, MB_OK);
    Result := False;
  end;
  if (CurPageID <> Maintenance.ID) or not Existing then exit;
  if CheckForMutexes(RunningMutex) then begin
    MsgBox(CloseHint, mbInformation, MB_OK);
    Result := False;
    exit;
  end;
  if Maintenance.SelectedValueIndex = 1 then begin
    Result := False;
    if not Exec(Uninstaller, '', InstalledDir, SW_SHOW, ewNoWait, Code) then
      MsgBox('无法启动卸载程序。' + SysErrorMessage(Code), mbError, MB_OK)
    else begin
      Removing := True;
      WizardForm.Close;
    end;
  end;
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  Result := '';
  if CheckForMutexes(RunningMutex) then Result := CloseHint;
end;

function InitializeUninstall: Boolean;
begin
  Result := not CheckForMutexes(RunningMutex);
  if not Result then SuppressibleMsgBox(CloseHint, mbInformation, MB_OK, IDOK);
end;
