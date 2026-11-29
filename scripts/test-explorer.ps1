<#
Tries Scrimp the way a person does: through Explorer's right-click menu and
Scrimp's own windows, on GitHub's Windows runner, and saves a screenshot of
every step. It replaces the checks people used to do by hand.

Run it in Windows PowerShell (not PowerShell 7, which lacks UI Automation),
as administrator, after the installer has installed Scrimp and
scripts/test-volumes.ps1 has made the test drives. It only ever works on
those test drives.

  powershell -File scripts\test-explorer.ps1 -Out explorer-shots

As administrator it prepares the test folders, including a file only
administrators can open. It then runs itself again as an ordinary user (a
scheduled task with limited rights, in the signed-in session, with the same
filtered token Explorer has), because that is how people use Scrimp: as an
administrator, Scrimp asks before every job and never offers Try Again as
Administrator. That second run drives Explorer and the dialogs through
Windows' UI Automation, the interface screen readers use, writes PASS or
FAIL for each check, and saves screenshots. Back as administrator, it
prints the results and fails if any check did.

Display scaling isn't covered: changing it needs a sign-out.
#>
param(
    [Parameter(Mandatory)] [string] $Out,
    # The test drives. A run as another user doesn't inherit environment
    # variables, so the administrator run passes them on.
    [string] $Drive = $env:SCRIMP_TEST_NTFS4K,
    [string] $Exfat = $env:SCRIMP_TEST_EXFAT,
    [string] $Refs = $env:SCRIMP_TEST_REFS,
    [switch] $AsUser
)

$ErrorActionPreference = 'Stop'
$Out = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Out)

$drive = $Drive
if (-not $drive) { throw 'SCRIMP_TEST_NTFS4K is not set: run scripts\test-volumes.ps1 first.' }
$root = Join-Path $drive 'explorer'
$scrimp = Join-Path $env:LOCALAPPDATA 'Programs\Scrimp\scrimp.exe'
$scrimpw = Join-Path $env:LOCALAPPDATA 'Programs\Scrimp\scrimpw.exe'

function Write-Text([string] $path, [int] $kb) {
    $line = "Row: Example.dat moved to D:\Archive on day 12.`r`n"
    $text = [Text.StringBuilder]::new()
    while ($text.Length -lt $kb * 1024) { [void] $text.Append($line) }
    [IO.File]::WriteAllText($path, $text.ToString())
}

# ---------------------------------------------------------------- as administrator
if (-not $AsUser) {
    if (-not (Test-Path $scrimp)) { throw "Scrimp isn't installed: no $scrimp" }
    if (Test-Path $root) { Remove-Item -Recurse -Force $root }
    New-Item -ItemType Directory -Force -Path $Out | Out-Null
    foreach ($folder in 'Docs', 'Many', 'Admin', 'Single') {
        New-Item -ItemType Directory -Force -Path (Join-Path $root $folder) | Out-Null
    }
    foreach ($name in 'notes.txt', 'readme.md', 'data.csv') { Write-Text (Join-Path $root "Docs\$name") 512 }
    foreach ($name in 'plain.txt', 'squeezed.txt') { Write-Text (Join-Path $root "Single\$name") 256 }
    # Enough files for a job to take a while, so Cancel and the queue can be seen.
    1..1200 | ForEach-Object { Write-Text (Join-Path $root ("Many\part-{0:d4}.txt" -f $_)) 96 }
    Write-Text (Join-Path $root 'Admin\locked.txt') 512
    # A file on each drive that can't compress, for the menu to leave alone.
    foreach ($other in @($Exfat, $Refs)) {
        if ($other) { Write-Text (Join-Path $other 'explorer-check.txt') 64 }
    }
    # Everyone may change the test folders, except the one file only
    # administrators can open.
    & icacls $root /grant '*S-1-1-0:(OI)(CI)F' /T /Q | Out-Null
    & icacls (Join-Path $root 'Admin\locked.txt') /inheritance:r /grant:r '*S-1-5-32-544:F' '*S-1-5-18:F' /Q | Out-Null
    & icacls $Out /grant '*S-1-1-0:(OI)(CI)F' /Q | Out-Null

    Write-Host '== What this machine is like'
    $uac = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System').EnableLUA
    Write-Host "UAC (EnableLUA): $uac"
    foreach ($key in 'HKCU:\Software\Classes\CLSID\{F67547C1-2D5F-491C-A3C3-DF559DC9612D}\InprocServer32',
                     'HKCU:\Software\Classes\*\shell\ScrimpCompress') {
        Write-Host "$key -> $((Get-ItemProperty $key -ErrorAction SilentlyContinue | Out-String).Trim())"
    }
    try {
        $object = [Activator]::CreateInstance([Type]::GetTypeFromCLSID([Guid]'F67547C1-2D5F-491C-A3C3-DF559DC9612D'))
        Write-Host "As administrator, the menu's COM object can be made: $($null -ne $object)"
    } catch { Write-Host "As administrator, the menu's COM object can't be made: $($_.Exception.Message)" }
    Get-Process explorer -ErrorAction SilentlyContinue | ForEach-Object { Write-Host "Explorer running: pid $($_.Id), session $($_.SessionId)" }
    foreach ($hive in 'HKLM', 'HKCU') {
        $policy = Get-ItemProperty "$($hive):\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer" -ErrorAction SilentlyContinue
        Write-Host "$hive EnforceShellExtensionSecurity: $($policy.EnforceShellExtensionSecurity)"
        $approved = Get-ItemProperty "$($hive):\SOFTWARE\Microsoft\Windows\CurrentVersion\Shell Extensions\Approved" -ErrorAction SilentlyContinue
        $count = if ($approved) { @($approved.PSObject.Properties | Where-Object { $_.Name -like '{*' }).Count } else { 0 }
        Write-Host "$hive approved shell extensions: $count; Scrimp's among them: $($null -ne $approved.'{F67547C1-2D5F-491C-A3C3-DF559DC9612D}')"
        $blocked = Get-ItemProperty "$($hive):\SOFTWARE\Microsoft\Windows\CurrentVersion\Shell Extensions\Blocked" -ErrorAction SilentlyContinue
        Write-Host "$hive blocked shell extensions: $(if ($blocked) { ($blocked.PSObject.Properties | Where-Object { $_.Name -like '{*' } | ForEach-Object { $_.Name }) -join ', ' })"
    }

    $results = Join-Path $Out 'results.txt'
    $done = Join-Path $Out 'done.txt'
    Remove-Item -Force -ErrorAction SilentlyContinue $results, $done
    $self = $MyInvocation.MyCommand.Path
    # No quotes: Windows PowerShell mangles quotes inside a native command's
    # argument. CI's paths have no spaces, and this checks they don't.
    foreach ($path in $self, $Out) { if ($path -match '\s') { throw "A path with a space can't be passed to runas: $path" } }
    $command = "powershell.exe -NoProfile -ExecutionPolicy Bypass -File $self -AsUser -Out $Out -Drive $drive -Exfat $Exfat -Refs $Refs"
    Write-Host "Running the checks as an ordinary user: $command"
    $consent = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System').ConsentPromptBehaviorAdmin
    Write-Host "UAC prompt for administrators (ConsentPromptBehaviorAdmin, 0 = no prompt): $consent"
    $arguments = $command.Substring('powershell.exe '.Length)
    $task = 'ScrimpExplorerChecks'
    Unregister-ScheduledTask -TaskName $task -Confirm:$false -ErrorAction SilentlyContinue
    $principal = New-ScheduledTaskPrincipal -UserId "$env:USERDOMAIN\$env:USERNAME" -LogonType Interactive -RunLevel Limited
    Register-ScheduledTask -TaskName $task -Principal $principal -Force `
        -Action (New-ScheduledTaskAction -Execute 'powershell.exe' -Argument $arguments) | Out-Null
    Start-ScheduledTask -TaskName $task
    $deadline = (Get-Date).AddMinutes(20)
    while (-not (Test-Path $done) -and (Get-Date) -lt $deadline) { Start-Sleep -Seconds 2 }

    if (Test-Path (Join-Path $Out 'log.txt')) { Get-Content (Join-Path $Out 'log.txt') }
    $workerTrace = Join-Path $Out 'worker-trace.txt'
    if (Test-Path $workerTrace) { Write-Host '== What the worker showed'; Get-Content -Encoding UTF8 $workerTrace | Select-Object -First 100 }
    else { Write-Host '== The worker wrote no trace' }
    $trace = Join-Path $Out 'shell-trace.txt'
    if (Test-Path $trace) { Write-Host '== What the menu DLL was asked, and answered'; Get-Content $trace | Select-Object -First 200 }
    foreach ($other in @($Exfat, $Refs)) {
        if ($other) { Remove-Item -Force -ErrorAction SilentlyContinue (Join-Path $other 'explorer-check.txt') }
    }
    Get-Process explorer -ErrorAction SilentlyContinue | ForEach-Object {
        $in = @($_.Modules | Where-Object { $_.ModuleName -eq 'scrimp_shell.dll' })
        Write-Host "Explorer (pid $($_.Id)) has scrimp_shell.dll loaded: $($in.Count -gt 0)"
    }
    Unregister-ScheduledTask -TaskName $task -Confirm:$false -ErrorAction SilentlyContinue
    if (-not (Test-Path $done)) { throw 'The checks never finished. See the screenshots for where they stopped.' }
    $lines = Get-Content $results
    $lines | ForEach-Object { Write-Host $_ }
    # The screenshots, as text in the log, for reviewers who can read the
    # log but not download the run's files.
    Write-Host '::group::Screenshots, base64'
    Get-ChildItem $Out -Filter *.png | Sort-Object Name | ForEach-Object {
        $text = [Convert]::ToBase64String([IO.File]::ReadAllBytes($_.FullName))
        for ($i = 0; $i -lt $text.Length; $i += 8000) {
            Write-Host "SHOT $($_.Name) $($text.Substring($i, [Math]::Min(8000, $text.Length - $i)))"
        }
    }
    Write-Host '::endgroup::'
    $failed = @($lines | Where-Object { $_ -like 'FAIL*' })
    $passed = @($lines | Where-Object { $_ -like 'PASS*' })
    $skipped = @($lines | Where-Object { $_ -like 'SKIP*' })
    Write-Host "$($passed.Count) passed, $($failed.Count) failed, $($skipped.Count) skipped. Screenshots: $Out"
    if ($failed.Count -gt 0 -or $passed.Count -eq 0) { exit 1 }
    exit 0
}

# ---------------------------------------------------------------- as an ordinary user
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes, System.Windows.Forms, System.Drawing
Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class Desk {
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern IntPtr SendMessage(IntPtr hwnd, uint msg, IntPtr wparam, IntPtr lparam);
    [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
    [DllImport("user32.dll")] public static extern void mouse_event(uint flags, uint x, uint y, uint data, UIntPtr extra);
    public static void RightClick(int x, int y) {
        SetCursorPos(x, y);
        mouse_event(0x0008, 0, 0, 0, UIntPtr.Zero);
        mouse_event(0x0010, 0, 0, 0, UIntPtr.Zero);
    }
}
'@


Add-Type @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;

// The right-click menu, built through the shell's IContextMenu exactly as
// Explorer builds it, so entries from IExplorerCommand handlers such as
// Scrimp's are included. (Shell.Application's FolderItem.Verbs leaves
// them out.)
public class ShellMenu {
    [ComImport, Guid("000214E6-0000-0000-C000-000000000046"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IShellFolder {
        void ParseDisplayName(IntPtr hwnd, IntPtr pbc, [MarshalAs(UnmanagedType.LPWStr)] string name, IntPtr eaten, out IntPtr pidl, IntPtr attributes);
        void EnumObjects(IntPtr hwnd, int flags, out IntPtr list);
        void BindToObject(IntPtr pidl, IntPtr pbc, ref Guid riid, out IntPtr ppv);
        void BindToStorage(IntPtr pidl, IntPtr pbc, ref Guid riid, out IntPtr ppv);
        [PreserveSig] int CompareIDs(IntPtr lparam, IntPtr a, IntPtr b);
        void CreateViewObject(IntPtr hwnd, ref Guid riid, out IntPtr ppv);
        void GetAttributesOf(uint count, [MarshalAs(UnmanagedType.LPArray)] IntPtr[] pidls, ref uint flags);
        void GetUIObjectOf(IntPtr hwnd, uint count, [MarshalAs(UnmanagedType.LPArray)] IntPtr[] pidls, ref Guid riid, IntPtr reserved, out IntPtr ppv);
    }

    [ComImport, Guid("000214E4-0000-0000-C000-000000000046"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IContextMenu {
        [PreserveSig] int QueryContextMenu(IntPtr hmenu, uint index, uint first, uint last, uint flags);
        [PreserveSig] int InvokeCommand(ref Invoke info);
        [PreserveSig] int GetCommandString(UIntPtr id, uint type, IntPtr reserved, StringBuilder name, uint length);
    }

    [ComImport, Guid("000214F4-0000-0000-C000-000000000046"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IContextMenu2 {
        [PreserveSig] int QueryContextMenu(IntPtr hmenu, uint index, uint first, uint last, uint flags);
        [PreserveSig] int InvokeCommand(IntPtr info);
        [PreserveSig] int GetCommandString(UIntPtr id, uint type, IntPtr reserved, StringBuilder name, uint length);
        [PreserveSig] int HandleMenuMsg(uint msg, IntPtr wparam, IntPtr lparam);
    }

    [StructLayout(LayoutKind.Sequential)]
    struct Invoke {
        public int cbSize; public int fMask; public IntPtr hwnd; public IntPtr lpVerb;
        public IntPtr lpParameters; public IntPtr lpDirectory; public int nShow; public int dwHotKey; public IntPtr hIcon;
    }

    [DllImport("shell32.dll", CharSet = CharSet.Unicode)] static extern int SHParseDisplayName(string name, IntPtr bc, out IntPtr pidl, uint want, out uint got);
    [DllImport("shell32.dll")] static extern int SHBindToParent(IntPtr pidl, ref Guid riid, out IntPtr folder, out IntPtr last);
    [DllImport("user32.dll")] static extern IntPtr CreatePopupMenu();
    [DllImport("user32.dll")] static extern bool DestroyMenu(IntPtr menu);
    [DllImport("user32.dll")] static extern int GetMenuItemCount(IntPtr menu);
    [DllImport("user32.dll")] static extern uint GetMenuItemID(IntPtr menu, int position);
    [DllImport("user32.dll")] static extern IntPtr GetSubMenu(IntPtr menu, int position);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetMenuString(IntPtr menu, uint item, StringBuilder text, int max, uint flags);
    [DllImport("user32.dll")] static extern bool GetKeyboardState(byte[] state);
    [DllImport("user32.dll")] static extern bool SetKeyboardState(byte[] state);

    const uint First = 1, Last = 0x7FFF;
    IContextMenu menu;
    IntPtr hmenu;
    public List<string> Names = new List<string>();
    Dictionary<string, uint> ids = new Dictionary<string, uint>();

    // Builds the menu for these paths, all in one folder. With `shift`, as
    // if Shift were held: Scrimp reads the key's state as Explorer's thread
    // sees it, so this thread's keyboard state says Shift is down.
    public ShellMenu(string[] paths, bool shift) {
        byte[] keys = new byte[256];
        GetKeyboardState(keys);
        byte before = keys[0x10];
        if (shift) { keys[0x10] = 0x80; SetKeyboardState(keys); }
        try {
            Guid folderId = typeof(IShellFolder).GUID, menuId = typeof(IContextMenu).GUID;
            IntPtr[] children = new IntPtr[paths.Length];
            IShellFolder folder = null;
            for (int i = 0; i < paths.Length; i++) {
                IntPtr pidl; uint got;
                int hr = SHParseDisplayName(paths[i], IntPtr.Zero, out pidl, 0, out got);
                if (hr != 0) throw new Exception("Couldn't find " + paths[i] + ": 0x" + hr.ToString("X8"));
                IntPtr parent, last;
                hr = SHBindToParent(pidl, ref folderId, out parent, out last);
                if (hr != 0) throw new Exception("Couldn't open the folder of " + paths[i] + ": 0x" + hr.ToString("X8"));
                if (folder == null) folder = (IShellFolder)Marshal.GetTypedObjectForIUnknown(parent, typeof(IShellFolder));
                children[i] = last;
            }
            IntPtr menuPtr;
            folder.GetUIObjectOf(IntPtr.Zero, (uint)paths.Length, children, ref menuId, IntPtr.Zero, out menuPtr);
            menu = (IContextMenu)Marshal.GetTypedObjectForIUnknown(menuPtr, typeof(IContextMenu));
            hmenu = CreatePopupMenu();
            // CMF_NORMAL, or with Shift CMF_EXTENDEDVERBS, as Explorer asks.
            int result = menu.QueryContextMenu(hmenu, 0, First, Last, shift ? 0x100u : 0u);
            if (result < 0) throw new Exception("The shell couldn't build the menu: 0x" + result.ToString("X8"));
            Read(hmenu, "");
        } finally {
            if (shift) { keys[0x10] = before; SetKeyboardState(keys); }
        }
    }

    void Read(IntPtr m, string prefix) {
        int count = GetMenuItemCount(m);
        for (int i = 0; i < count; i++) {
            StringBuilder text = new StringBuilder(256);
            GetMenuString(m, (uint)i, text, 256, 0x400);
            string name = prefix + text.ToString().Replace("&", "");
            IntPtr sub = GetSubMenu(m, i);
            if (name.Length > prefix.Length) {
                Names.Add(name);
                uint id = GetMenuItemID(m, i);
                if (sub == IntPtr.Zero && id != 0xFFFFFFFF && !ids.ContainsKey(name)) ids[name] = id;
            }
            if (sub != IntPtr.Zero) {
                // Windows fills a submenu in only when it opens, as a
                // person opening it would: WM_INITMENUPOPUP.
                IContextMenu2 menu2 = menu as IContextMenu2;
                if (menu2 != null) menu2.HandleMenuMsg(0x0117, sub, (IntPtr)i);
                Read(sub, name + " > ");
            }
        }
    }

    // Chooses an entry, as clicking it does.
    public void Choose(string name) {
        uint id;
        if (!ids.TryGetValue(name, out id)) throw new Exception("No '" + name + "' in: " + string.Join(", ", Names));
        Invoke info = new Invoke();
        info.cbSize = Marshal.SizeOf(typeof(Invoke));
        info.lpVerb = (IntPtr)(id - First);
        info.nShow = 1;
        int hr = menu.InvokeCommand(ref info);
        if (hr != 0) throw new Exception("Choosing '" + name + "' failed: 0x" + hr.ToString("X8"));
    }

    public void Close() { DestroyMenu(hmenu); }
}
'@

$UIA = [Windows.Automation.AutomationElement]
$Tree = [Windows.Automation.TreeScope]
$results = Join-Path $Out 'results.txt'
$log = Join-Path $Out 'log.txt'
$shotNumber = 0

function Log([string] $text) { Add-Content -Path $log -Value "$(Get-Date -Format HH:mm:ss) $text" }
function Pass([string] $name) { Add-Content -Path $results -Value "PASS $name"; Log "PASS $name" }
function Fail([string] $name, [string] $why) { Add-Content -Path $results -Value "FAIL $name - $why"; Log "FAIL $name - $why" }
function Check([string] $name, [bool] $ok, [string] $why) { if ($ok) { Pass $name } else { Fail $name $why } }
function Skip([string] $name, [string] $why) { Add-Content -Path $results -Value "SKIP $name - $why"; Log "SKIP $name - $why" }

function Shot([string] $name) {
    $script:shotNumber++
    $bounds = [Windows.Forms.SystemInformation]::VirtualScreen
    $bitmap = [Drawing.Bitmap]::new($bounds.Width, $bounds.Height)
    $graphics = [Drawing.Graphics]::FromImage($bitmap)
    $graphics.CopyFromScreen($bounds.Left, $bounds.Top, 0, 0, $bitmap.Size)
    $file = Join-Path $Out ('{0:d2}-{1}.png' -f $script:shotNumber, $name)
    $bitmap.Save($file, [Drawing.Imaging.ImageFormat]::Png)
    $graphics.Dispose(); $bitmap.Dispose()
    Log "screenshot $file"
}

# Windows' accessibility interface reads almost nothing of a task dialog,
# so Scrimp's worker says what it shows (SCRIMP_WORKER_LOG): a line per
# dialog with its headline, text and buttons, and per progress update.
$WorkerTrace = Join-Path $Out 'worker-trace.txt'
$script:traceRead = 0
$script:lastLine = ''

# What the dialog last found by Wait-Scrimp says, and its buttons.
function Words($window) { $script:lastLine }
function Buttons($window) {
    if ($script:lastLine -match 'buttons: (.*)$') { @($Matches[1] -split ', ' | Where-Object { $_ }) } else { @() }
}

# Waits while letting this thread's messages through: Windows carries out a
# menu choice by sending a message back to the thread that made the menu.
function Pause([int] $ms) {
    $until = (Get-Date).AddMilliseconds($ms)
    while ((Get-Date) -lt $until) { [Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 25 }
}

# Waits for Scrimp to show something containing $text, then returns its
# window. Lines are read in order, so each wait starts after the last.
function Wait-Scrimp([string] $text, [int] $seconds = 60) {
    $deadline = (Get-Date).AddSeconds($seconds)
    $title = [Windows.Automation.PropertyCondition]::new($UIA::NameProperty, 'Scrimp')
    while ((Get-Date) -lt $deadline) {
        $lines = if (Test-Path $WorkerTrace) { @(Get-Content -Encoding UTF8 $WorkerTrace) } else { @() }
        for ($i = $script:traceRead; $i -lt $lines.Count; $i++) {
            if ($lines[$i] -like "*$text*") {
                $script:traceRead = $i + 1
                $script:lastLine = $lines[$i]
                Log "Scrimp showed: $($lines[$i])"
                $window = $null
                $until = (Get-Date).AddSeconds(10)
                while (-not $window -and (Get-Date) -lt $until) {
                    $window = $UIA::RootElement.FindFirst($Tree::Children, $title)
                    if (-not $window) { Pause 200 }
                }
                return $window
            }
        }
        Pause 250
    }
    $null
}

function Wait-Gone($window, [int] $seconds = 60) {
    $deadline = (Get-Date).AddSeconds($seconds)
    while ((Get-Date) -lt $deadline) {
        try { [void] $window.Current.Name } catch { return $true }
        Pause 250
    }
    $false
}

# The numbers Scrimp gives its dialog buttons (scrimp-win's ui.rs): its own
# buttons count up from 100 in the order shown, then Windows' own Cancel (2)
# and Close (8).
$ButtonIds = @{ 'Continue' = 100; 'Cancel' = 2; 'Close' = 8 }

function Press($window, [string] $button, [int] $id = -1) {
    # A window found just as another closed can be the one closing: then
    # press whichever Scrimp window is showing now.
    $gone = $true
    try { [void] $window.Current.Name; $gone = $false } catch {}
    if ($gone) {
        $title = [Windows.Automation.PropertyCondition]::new($UIA::NameProperty, 'Scrimp')
        $window = $UIA::RootElement.FindFirst($Tree::Children, $title)
        Log "the window to press had closed, so pressing $button on the Scrimp window showing now"
        if (-not $window) { Log "no Scrimp window to press $button on"; return }
    }
    # Windows' own message first, by the button's number, which reliably
    # presses: UI Automation can accept an Invoke on a task dialog button
    # without pressing it.
    if ($id -lt 0 -and $ButtonIds.ContainsKey($button)) { $id = $ButtonIds[$button] }
    if ($id -ge 0) {
        [void] [Desk]::SendMessage([IntPtr] $window.Current.NativeWindowHandle, 0x0466, [IntPtr] $id, [IntPtr]::Zero)
        Log "pressed $button (TDM_CLICK_BUTTON $id)"
        return
    }
    # 1. UI Automation's usual view.
    $condition = [Windows.Automation.AndCondition]::new(
        [Windows.Automation.PropertyCondition]::new($UIA::ControlTypeProperty, [Windows.Automation.ControlType]::Button),
        [Windows.Automation.PropertyCondition]::new($UIA::NameProperty, $button))
    $deadline = (Get-Date).AddSeconds(3)
    while ((Get-Date) -lt $deadline) {
        $b = $window.FindFirst($Tree::Descendants, $condition)
        if ($b) { $b.GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern).Invoke(); Log "pressed $button"; return }
        Pause 200
    }
    # 2. The raw view, which shows elements the usual view leaves out.
    $walker = [Windows.Automation.TreeWalker]::RawViewWalker
    $stack = [Collections.Stack]::new(); $stack.Push($window)
    $tree = [Text.StringBuilder]::new()
    while ($stack.Count) {
        $e = $stack.Pop()
        try { [void] $tree.Append("[$($e.Current.ControlType.ProgrammaticName) '$($e.Current.Name)'] ") } catch {}
        if ($e.Current.Name -eq $button) {
            $pattern = $null
            if ($e.TryGetCurrentPattern([Windows.Automation.InvokePattern]::Pattern, [ref] $pattern)) {
                $pattern.Invoke(); Log "pressed $button (raw view)"; return
            }
        }
        $child = $walker.GetFirstChild($e)
        while ($child) { $stack.Push($child); $child = $walker.GetNextSibling($child) }
    }
    # 3. Windows' own task dialog message, by the button's number.
    if ($id -lt 0 -and $ButtonIds.ContainsKey($button)) { $id = $ButtonIds[$button] }
    if ($id -ge 0) {
        [void] [Desk]::SendMessage([IntPtr] $window.Current.NativeWindowHandle, 0x0466, [IntPtr] $id, [IntPtr]::Zero)
        Log "pressed $button (TDM_CLICK_BUTTON $id)"
        return
    }
    throw "No '$button' button. The dialog's elements: $($tree.ToString())"
}


function Is-Front($window) { [IntPtr] $window.Current.NativeWindowHandle -eq [Desk]::GetForegroundWindow() }

# The entries Explorer's menu offers for these paths, built exactly as a
# right-click builds them. Submenu entries read "Parent > Entry".
function Menu([string[]] $paths, [switch] $Shift) {
    $m = [ShellMenu]::new($paths, [bool] $Shift)
    $names = @($m.Names)
    $m.Close()
    $names
}
# Chooses an entry and, when this account runs as administrator, answers
# Scrimp's "running as administrator" question as a person would, after
# checking it lists exactly the path chosen.
function Go([string] $path, [string] $entry, [switch] $Shift) {
    Choose $path $entry -Shift:$Shift
    if (-not $script:administrator) { return }
    $confirm = Wait-Scrimp 'running as administrator' 30
    if (-not $confirm) { return }
    Check "administrator-confirm-lists-$((Split-Path $path -Leaf))" ((Words $confirm) -like "*$path*") (Words $confirm)
    Press $confirm 'Continue'
}

function Choose([string] $path, [string] $entry, [switch] $Shift) {
    $m = [ShellMenu]::new(@($path), [bool] $Shift)
    try { $m.Choose($entry); Pause 1000 } finally { $m.Close() }
    Log "chose $entry on $path"
}

function Step([string] $name, [scriptblock] $body) {
    Log "== $name"
    try { & $body } catch { Fail $name "$($_.Exception.Message)"; Shot "$name-failed" }
}

try {
    Log "Running as $([Security.Principal.WindowsIdentity]::GetCurrent().Name)"
    Log "Integrity: $((& whoami /groups | Select-String 'Mandatory Label') -join '; ')"
    # Every call Explorer's menu makes into Scrimp's DLL, with Scrimp's answers.
    $env:SCRIMP_SHELL_LOG = Join-Path $Out 'shell-trace.txt'
    # And everything the worker shows, which Wait-Scrimp reads.
    $env:SCRIMP_WORKER_LOG = $WorkerTrace
    Log "Worker trace: $env:SCRIMP_WORKER_LOG (this process: $PID)"
    try {
        $object = [Activator]::CreateInstance([Type]::GetTypeFromCLSID([Guid]'F67547C1-2D5F-491C-A3C3-DF559DC9612D'))
        Log "As an ordinary user, the menu's COM object can be made: $($null -ne $object)"
    } catch { Log "As an ordinary user, the menu's COM object can't be made: $($_.Exception.Message)" }

    # GitHub's runneradmin is Windows' built-in Administrator account (its
    # SID ends -500), which runs everything with full rights whatever is
    # asked. Then Scrimp asks before every job, and the first-use note and
    # Try Again as Administrator can't appear; those are skipped, and their
    # logic is covered by the worker's own tests.
    $principal = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
    $script:administrator = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    Log "Account SID: $([Security.Principal.WindowsIdentity]::GetCurrent().User.Value); running as administrator: $script:administrator"

    Step 'menu' {
        & $scrimp compress (Join-Path $root 'Single\squeezed.txt') | Out-Null
        $plain = Menu (Join-Path $root 'Single\plain.txt')
        $loaded = @([Diagnostics.Process]::GetCurrentProcess().Modules | Where-Object { $_.ModuleName -eq 'scrimp_shell.dll' })
        Log "After building a menu, scrimp_shell.dll is loaded in this process: $($loaded.Count -gt 0) $(($loaded | ForEach-Object { $_.FileName }) -join ', ')"
        Check 'menu-uncompressed-file' (($plain -contains 'Scrimp Compress') -and ($plain -notcontains 'Scrimp Decompress')) ($plain -join ', ')
        $squeezed = Menu (Join-Path $root 'Single\squeezed.txt')
        Check 'menu-compressed-file' (($squeezed -contains 'Scrimp Decompress') -and ($squeezed -notcontains 'Scrimp Compress')) ($squeezed -join ', ')
        $folder = Menu (Join-Path $root 'Docs')
        Check 'menu-folder' (($folder -contains 'Scrimp Compress') -and ($folder -contains 'Scrimp Decompress')) ($folder -join ', ')
        $driveMenu = Menu $drive
        Check 'menu-drive' (($driveMenu -contains 'Scrimp Compress') -and ($driveMenu -contains 'Scrimp Decompress')) ($driveMenu -join ', ')
        Check 'menu-no-savings-without-shift' ($folder -notcontains 'Scrimp Savings…') ($folder -join ', ')
        $shifted = Menu (Join-Path $root 'Docs') -Shift
        Check 'menu-shift-savings' ($shifted -contains 'Scrimp Savings…') ($shifted -join ', ')
        $choices = @($shifted | Where-Object { $_ -like 'Scrimp Compress > *' })
        Check 'menu-shift-choices' (($choices -join ', ') -eq 'Scrimp Compress > Automatic, Scrimp Compress > Faster to Open, Scrimp Compress > Smallest, Scrimp Compress > For Files That Change') ($shifted -join ', ')
        $many = @(Get-ChildItem (Join-Path $root 'Many') | Select-Object -First 20 | ForEach-Object { $_.FullName })
        $twenty = Menu $many
        Check 'menu-twenty-files' (($twenty -contains 'Scrimp Compress') -and ($twenty -contains 'Scrimp Decompress')) ($twenty -join ', ')
        foreach ($other in @($Exfat, $Refs)) {
            if (-not $other) { continue }
            $m = Menu (Join-Path $other 'explorer-check.txt')
            Check "menu-none-on-$($other.TrimEnd(':\'))" (-not ($m | Where-Object { $_ -like 'Scrimp*' })) ($m -join ', ')
        }
    }

    Step 'menu-in-explorer' {
        # The real menu, opened with a right-click in Explorer, for the eye.
        Start-Process explorer.exe (Join-Path $root 'Single')
        Start-Sleep -Seconds 4
        # Explorer hides known extensions, so the file shows as "plain".
        $name = [Windows.Automation.PropertyCondition]::new($UIA::NameProperty, 'plain')
        $item = $UIA::RootElement.FindFirst($Tree::Descendants, $name)
        if ($item) {
            $r = $item.Current.BoundingRectangle
            [Desk]::RightClick([int]($r.Left + $r.Width / 2), [int]($r.Top + $r.Height / 2))
            Start-Sleep -Seconds 2
            Shot 'menu-right-click'
            $more = $UIA::RootElement.FindFirst($Tree::Descendants,
                [Windows.Automation.PropertyCondition]::new($UIA::NameProperty, 'Show more options'))
            if ($more) {
                $more.GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern).Invoke()
                Start-Sleep -Seconds 2
                Shot 'menu-show-more-options'
            }
            $menuItem = $null
            $deadline = (Get-Date).AddSeconds(8)
            while (-not $menuItem -and (Get-Date) -lt $deadline) {
                $menuItem = $UIA::RootElement.FindFirst($Tree::Descendants,
                    [Windows.Automation.PropertyCondition]::new($UIA::NameProperty, 'Scrimp Compress'))
                if (-not $menuItem) { Pause 250 }
            }
            # The screenshots show the real menu; UI Automation can't always
            # read Explorer's popup, so this is recorded, not judged.
            Log "Explorer's own menu, read through UI Automation, has Scrimp Compress: $($null -ne $menuItem)"
            [Windows.Forms.SendKeys]::SendWait('{ESC}{ESC}')
        } else {
            Fail 'menu-in-explorer' "Explorer didn't show plain"
            Shot 'explorer'
        }
    }

    Step 'first-use-and-compress' {
        if ($script:administrator) {
            Skip 'first-use-note' 'only an ordinary user sees it, and this runner has none'
            Go (Join-Path $root 'Docs') 'Scrimp Compress'
        } else {
            Choose (Join-Path $root 'Docs') 'Scrimp Compress'
            $note = Wait-Scrimp 'exactly as they are'
            if (-not $note) { throw 'the first-use note never appeared' }
            Pause 500
            Shot 'first-use-note'
            Check 'first-use-in-front' (Is-Front $note) 'the first-use note opened behind another window'
            Press $note 'Continue'
        }
        $summary = Wait-Scrimp 'now takes up'
        if (-not $summary) { throw 'no summary after compressing' }
        Shot 'summary'
        Check 'summary-says-saved' ((Words $summary) -like '*Docs now takes up*') (Words $summary)
        Check 'summary-in-front' (Is-Front $summary) 'the summary opened behind another window'
        Check 'summary-has-save-report' ((Buttons $summary) -contains 'Save Report…') ((Buttons $summary) -join ', ')

        Press $summary 'Save Report…' 100
        $save = $null
        $deadline = (Get-Date).AddSeconds(30)
        while (-not $save -and (Get-Date) -lt $deadline) {
            $save = $UIA::RootElement.FindFirst($Tree::Children,
                [Windows.Automation.PropertyCondition]::new($UIA::NameProperty, "Save Scrimp's report"))
            Pause 250
        }
        if (-not $save) { throw "Windows' Save dialog never appeared" }
        Shot 'save-dialog'
        $report = Join-Path $root 'report.csv'
        # The file name box has the cursor when the dialog opens, as for a
        # person: replace what's offered, and press Enter.
        try { $save.SetFocus() } catch { Log "the Save dialog wouldn't take focus from here; it has it already" }
        Pause 500
        [Windows.Forms.SendKeys]::SendWait('^a')
        [Windows.Forms.SendKeys]::SendWait($report)
        Pause 300
        [Windows.Forms.SendKeys]::SendWait('{ENTER}')
        $again = Wait-Scrimp 'now takes up'
        Start-Sleep -Milliseconds 500
        $text = if (Test-Path $report) { [IO.File]::ReadAllText($report) } else { '' }
        Check 'report-saved' ($text -like '*notes.txt,Compressed,*') "report: $($text.Length) characters"
        Check 'summary-returns-without-save-report' ($again -and ((Buttons $again) -notcontains 'Save Report…')) ((Buttons $again) -join ', ')
        Shot 'summary-after-saving'
        Press $again 'Close'
        [void] (Wait-Gone $again)
        $state = & $scrimp inspect --json (Join-Path $root 'Docs\notes.txt') | ConvertFrom-Json
        Check 'file-compressed' ($state.state -eq 'lzx') "notes.txt is $($state.state)"
    }

    Step 'queue-and-cancel' {
        Go (Join-Path $root 'Many') 'Scrimp Compress'
        $progress = Wait-Scrimp 'Compressing Many'
        if (-not $progress) { throw 'no progress window' }
        Shot 'progress'
        Choose (Join-Path $root 'Single') 'Scrimp Compress'
        $queued = Wait-Scrimp '1 more job is waiting' 20
        Check 'queue-shown' ($null -ne $queued) 'the progress never said a job was waiting'
        Shot 'progress-with-queue'
        # The window found at "0 files done" can be the administrator prompt
        # still closing, so cancel on the one found showing the queue.
        Press $(if ($queued) { $queued } else { $progress }) 'Cancel'
        Start-Sleep -Milliseconds 300
        Shot 'stopping'
        $stopped = Wait-Scrimp 'Stopped'
        Check 'cancel-stops' ($null -ne $stopped) 'no summary saying it stopped'
        if ($stopped) {
            Shot 'stopped-summary'
            Press $stopped 'Close'
            [void] (Wait-Gone $stopped)
        }
        # The queued job runs next, asking first when this runs as administrator.
        if ($script:administrator) {
            $confirm = Wait-Scrimp 'running as administrator' 60
            if ($confirm) { Press $confirm 'Continue' }
        }
        $next = Wait-Scrimp 'Single now takes up'
        Check 'queued-job-runs' ($null -ne $next) 'the queued job never ran'
        if ($next) { Shot 'queued-job-summary'; Press $next 'Close'; [void] (Wait-Gone $next) }
    }

    Step 'savings' {
        Choose (Join-Path $root 'Docs') 'Scrimp Savings…' -Shift
        $savings = Wait-Scrimp 'Compression saves'
        Check 'savings' ($null -ne $savings) 'Scrimp Savings never showed its result'
        if ($savings) { Shot 'savings'; Press $savings 'Close'; [void] (Wait-Gone $savings) }
    }

    Step 'try-again-as-administrator' {
        if ($script:administrator) {
            Skip 'try-again-as-administrator' "an administrator is never refused, so the button can't appear on this runner"
            Go (Join-Path $root 'Admin') 'Scrimp Compress'
            $done = Wait-Scrimp 'Admin now takes up'
            Check 'administrator-compresses-the-locked-file' ($null -ne $done) 'no summary for the administrator-only file'
            if ($done) { Shot 'administrator-summary'; Press $done 'Close'; [void] (Wait-Gone $done) }
            return
        }
        Choose (Join-Path $root 'Admin') 'Scrimp Compress'
        $summary = Wait-Scrimp "didn't allow"
        if (-not $summary) { throw 'no summary saying Windows refused the file' }
        Shot 'refused-summary'
        Check 'try-again-offered' ((Buttons $summary) -contains 'Try Again as Administrator') ((Buttons $summary) -join ', ')
        Press $summary 'Try Again as Administrator' 101
        # Windows' administrator prompt would appear here on a PC; the runner
        # has none, so the elevated worker starts straight away.
        $confirm = Wait-Scrimp 'running as administrator'
        Check 'administrator-lists-paths' ($confirm -and ((Words $confirm) -like '*locked.txt*')) (Words $confirm)
        if ($confirm) {
            Shot 'administrator-confirm'
            Press $confirm 'Continue'
            $done = Wait-Scrimp 'now takes up'
            Check 'administrator-compresses' ($null -ne $done) 'no summary from the administrator worker'
            if ($done) {
                Shot 'administrator-summary'
                Check 'no-try-again-as-administrator' ((Buttons $done) -notcontains 'Try Again as Administrator') ((Buttons $done) -join ', ')
                Press $done 'Close'
                [void] (Wait-Gone $done)
            }
        }
    }

    Step 'dark-mode' {
        $personalize = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'
        New-Item -Force -Path $personalize -ErrorAction SilentlyContinue | Out-Null
        Set-ItemProperty -Path $personalize -Name AppsUseLightTheme -Value 0 -Type DWord
        Set-ItemProperty -Path $personalize -Name SystemUsesLightTheme -Value 0 -Type DWord
        Start-Sleep -Seconds 2
        Go (Join-Path $root 'Single') 'Scrimp Decompress'
        # Any decompress summary will do: this checks dark mode, not decompressing.
        $summary = Wait-Scrimp 'decompress'
        Check 'dark-mode-summary' ($null -ne $summary) 'no summary in dark mode'
        if ($summary) { Shot 'dark-mode-summary'; Press $summary 'Close'; [void] (Wait-Gone $summary) }
        Set-ItemProperty -Path $personalize -Name AppsUseLightTheme -Value 1 -Type DWord
        Set-ItemProperty -Path $personalize -Name SystemUsesLightTheme -Value 1 -Type DWord
    }
} catch {
    Fail 'checks' "$($_.Exception.Message)"
    Shot 'stopped-unexpectedly'
} finally {
    Set-Content -Path (Join-Path $Out 'done.txt') -Value 'done'
}
