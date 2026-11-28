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
administrators can open. It then runs itself again as an ordinary user
(runas /trustlevel), because that is how people use Scrimp: as an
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
    # An experiment: approve Scrimp's menu for this user, to see whether
    # that's what the runner wants.
    $approvedKey = 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Shell Extensions\Approved'
    New-Item -Force -Path $approvedKey -ErrorAction SilentlyContinue | Out-Null
    foreach ($id in '{F67547C1-2D5F-491C-A3C3-DF559DC9612D}', '{89815C1A-8E9B-4ABE-888C-BAF07D0DB257}', '{EC07CD5C-85C0-4589-8432-D26F85911CBF}') {
        Set-ItemProperty -Path $approvedKey -Name $id -Value 'Scrimp'
    }
    Write-Host 'Approved Scrimp for this user (experiment).'
    # Probes: a plain machine-wide entry that opens Notepad, and Scrimp's
    # handler registered machine-wide too, to tell per-user from
    # machine-wide registration. Removed at the end.
    $machineVerb = 'HKLM:\SOFTWARE\Classes\*\shell\ScrimpProbeMachine'
    New-Item -Force -Path "$machineVerb\command" | Out-Null
    Set-ItemProperty -Path $machineVerb -Name '(default)' -Value 'Scrimp probe machine'
    Set-ItemProperty -Path "$machineVerb\command" -Name '(default)' -Value 'notepad.exe "%1"'
    $dll = (Get-ItemProperty 'HKCU:\Software\Classes\CLSID\{F67547C1-2D5F-491C-A3C3-DF559DC9612D}\InprocServer32').'(default)'
    $machineClass = 'HKLM:\SOFTWARE\Classes\CLSID\{F67547C1-2D5F-491C-A3C3-DF559DC9612D}\InprocServer32'
    New-Item -Force -Path $machineClass | Out-Null
    Set-ItemProperty -Path $machineClass -Name '(default)' -Value $dll
    Set-ItemProperty -Path $machineClass -Name 'ThreadingModel' -Value 'Apartment'
    $machineHandler = 'HKLM:\SOFTWARE\Classes\*\shell\ScrimpMachineHandler'
    New-Item -Force -Path $machineHandler | Out-Null
    Set-ItemProperty -Path $machineHandler -Name 'ExplorerCommandHandler' -Value '{F67547C1-2D5F-491C-A3C3-DF559DC9612D}'
    Write-Host 'Added machine-wide probes.'

    $results = Join-Path $Out 'results.txt'
    $done = Join-Path $Out 'done.txt'
    Remove-Item -Force -ErrorAction SilentlyContinue $results, $done
    $self = $MyInvocation.MyCommand.Path
    # No quotes: Windows PowerShell mangles quotes inside a native command's
    # argument. CI's paths have no spaces, and this checks they don't.
    foreach ($path in $self, $Out) { if ($path -match '\s') { throw "A path with a space can't be passed to runas: $path" } }
    $command = "powershell.exe -NoProfile -ExecutionPolicy Bypass -File $self -AsUser -Out $Out -Drive $drive -Exfat $Exfat -Refs $Refs"
    Write-Host "Running the checks as an ordinary user: $command"
    & runas.exe /trustlevel:0x20000 $command
    $deadline = (Get-Date).AddMinutes(20)
    while (-not (Test-Path $done) -and (Get-Date) -lt $deadline) { Start-Sleep -Seconds 2 }

    if (Test-Path (Join-Path $Out 'log.txt')) { Get-Content (Join-Path $Out 'log.txt') }
    $trace = Join-Path $Out 'shell-trace.txt'
    if (Test-Path $trace) { Write-Host '== What the menu DLL was asked, and answered'; Get-Content $trace | Select-Object -First 200 }
    foreach ($other in @($Exfat, $Refs)) {
        if ($other) { Remove-Item -Force -ErrorAction SilentlyContinue (Join-Path $other 'explorer-check.txt') }
    }
    Remove-Item -Recurse -Force -ErrorAction SilentlyContinue $machineVerb, $machineHandler, 'HKLM:\SOFTWARE\Classes\CLSID\{F67547C1-2D5F-491C-A3C3-DF559DC9612D}'
    Get-Process explorer -ErrorAction SilentlyContinue | ForEach-Object {
        $in = @($_.Modules | Where-Object { $_.ModuleName -eq 'scrimp_shell.dll' })
        Write-Host "Explorer (pid $($_.Id)) has scrimp_shell.dll loaded: $($in.Count -gt 0)"
    }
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
    Write-Host "$($passed.Count) passed, $($failed.Count) failed. Screenshots: $Out"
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
            if (sub != IntPtr.Zero) Read(sub, name + " > ");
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

# Every bit of text and every button name in a window, as one string.
function Words($window) {
    try {
        ($window.FindAll($Tree::Descendants, [Windows.Automation.Condition]::TrueCondition) |
            ForEach-Object { $_.Current.Name } | Where-Object { $_ }) -join ' | '
    } catch { '' }
}

# Waits for a window titled Scrimp whose words contain $text.
function Wait-Scrimp([string] $text, [int] $seconds = 60) {
    $deadline = (Get-Date).AddSeconds($seconds)
    $title = [Windows.Automation.PropertyCondition]::new($UIA::NameProperty, 'Scrimp')
    while ((Get-Date) -lt $deadline) {
        foreach ($w in $UIA::RootElement.FindAll($Tree::Children, $title)) {
            if ((Words $w) -like "*$text*") { return $w }
        }
        Start-Sleep -Milliseconds 250
    }
    $null
}

function Wait-Gone($window, [int] $seconds = 60) {
    $deadline = (Get-Date).AddSeconds($seconds)
    while ((Get-Date) -lt $deadline) {
        try { [void] $window.Current.Name } catch { return $true }
        Start-Sleep -Milliseconds 250
    }
    $false
}

function Press($window, [string] $button) {
    $condition = [Windows.Automation.AndCondition]::new(
        [Windows.Automation.PropertyCondition]::new($UIA::ControlTypeProperty, [Windows.Automation.ControlType]::Button),
        [Windows.Automation.PropertyCondition]::new($UIA::NameProperty, $button))
    $b = $window.FindFirst($Tree::Descendants, $condition)
    if (-not $b) { throw "No '$button' button in: $(Words $window)" }
    $b.GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern).Invoke()
    Log "pressed $button"
}

function Buttons($window) {
    $condition = [Windows.Automation.PropertyCondition]::new($UIA::ControlTypeProperty, [Windows.Automation.ControlType]::Button)
    @($window.FindAll($Tree::Descendants, $condition) | ForEach-Object { $_.Current.Name })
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
function Choose([string] $path, [string] $entry, [switch] $Shift) {
    $m = [ShellMenu]::new(@($path), [bool] $Shift)
    try { $m.Choose($entry) } finally { $m.Close() }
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
    try {
        $object = [Activator]::CreateInstance([Type]::GetTypeFromCLSID([Guid]'F67547C1-2D5F-491C-A3C3-DF559DC9612D'))
        Log "As an ordinary user, the menu's COM object can be made: $($null -ne $object)"
    } catch { Log "As an ordinary user, the menu's COM object can't be made: $($_.Exception.Message)" }

    Step 'not-administrator' {
        $principal = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
        Check 'not-administrator' (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) 'the checks must run as an ordinary user'
    }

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

    Step 'registration-experiments' {
        # Which registry values make the shell take up Scrimp's entry on this
        # Windows. Each variant changes the file verb, tells the shell, builds
        # the menu again and records whether Scrimp Compress appears.
        Add-Type -Namespace Scrimp -Name Notify -MemberDefinition '[DllImport("shell32.dll")] public static extern void SHChangeNotify(int e, uint f, IntPtr a, IntPtr b);'
        $verb = 'HKCU:\Software\Classes\*\shell\ScrimpCompress'
        $file = Join-Path $root 'Single\plain.txt'
        $variants = [ordered]@{
            'as installed' = @{}
            'CommandStateSync' = @{ CommandStateSync = '' }
            'MUIVerb' = @{ MUIVerb = 'Scrimp Compress' }
            'default value' = @{ '(default)' = 'Scrimp Compress' }
            'MultiSelectModel Player' = @{ MultiSelectModel = 'Player' }
            'all of them' = @{ CommandStateSync = ''; MUIVerb = 'Scrimp Compress'; '(default)' = 'Scrimp Compress'; MultiSelectModel = 'Player' }
        }
        $userProbe = 'HKCU:\Software\Classes\*\shell\ScrimpProbeUser'
        New-Item -Force -Path "$userProbe\command" | Out-Null
        Set-ItemProperty -Path $userProbe -Name '(default)' -Value 'Scrimp probe user'
        Set-ItemProperty -Path "$userProbe\command" -Name '(default)' -Value 'notepad.exe "%1"'
        [Scrimp.Notify]::SHChangeNotify(0x08000000, 0, [IntPtr]::Zero, [IntPtr]::Zero)
        Start-Sleep -Milliseconds 500
        $probe = Menu $file
        Log "plain per-user entry shows: $($probe -contains 'Scrimp probe user'); plain machine-wide entry shows: $($probe -contains 'Scrimp probe machine'); entries named Scrimp: $(($probe | Where-Object { $_ -like 'Scrimp*' }) -join ', ')"
        Remove-Item -Recurse -Force $userProbe
        foreach ($name in $variants.Keys) {
            $values = $variants[$name]
            foreach ($value in $values.Keys) { Set-ItemProperty -Path $verb -Name $value -Value $values[$value] }
            [Scrimp.Notify]::SHChangeNotify(0x08000000, 0, [IntPtr]::Zero, [IntPtr]::Zero)
            Start-Sleep -Milliseconds 500
            $shown = (Menu $file) -contains 'Scrimp Compress'
            Log "registration with $name : Scrimp Compress shows: $shown"
            foreach ($value in $values.Keys) {
                if ($value -eq '(default)') { Set-ItemProperty -Path $verb -Name '(default)' -Value '' }
                else { Remove-ItemProperty -Path $verb -Name $value -ErrorAction SilentlyContinue }
            }
        }
        [Scrimp.Notify]::SHChangeNotify(0x08000000, 0, [IntPtr]::Zero, [IntPtr]::Zero)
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
            $menuItem = $UIA::RootElement.FindFirst($Tree::Descendants,
                [Windows.Automation.PropertyCondition]::new($UIA::NameProperty, 'Scrimp Compress'))
            Check 'menu-in-explorer' ($null -ne $menuItem) 'Scrimp Compress not in the menu Explorer opened'
            [Windows.Forms.SendKeys]::SendWait('{ESC}{ESC}')
        } else {
            Fail 'menu-in-explorer' "Explorer didn't show plain"
            Shot 'explorer'
        }
    }

    Step 'first-use-and-compress' {
        Choose (Join-Path $root 'Docs') 'Scrimp Compress'
        $note = Wait-Scrimp 'exactly as they are'
        if (-not $note) { throw 'the first-use note never appeared' }
        Start-Sleep -Milliseconds 500
        Shot 'first-use-note'
        Check 'first-use-in-front' (Is-Front $note) 'the first-use note opened behind another window'
        Press $note 'Continue'
        $summary = Wait-Scrimp 'now takes up'
        if (-not $summary) { throw 'no summary after compressing' }
        Shot 'summary'
        Check 'summary-says-saved' ((Words $summary) -like '*Docs now takes up*') (Words $summary)
        Check 'summary-in-front' (Is-Front $summary) 'the summary opened behind another window'
        Check 'summary-has-save-report' ((Buttons $summary) -contains 'Save Report…') ((Buttons $summary) -join ', ')

        Press $summary 'Save Report…'
        $save = $null
        $deadline = (Get-Date).AddSeconds(30)
        while (-not $save -and (Get-Date) -lt $deadline) {
            $save = $UIA::RootElement.FindFirst($Tree::Children,
                [Windows.Automation.PropertyCondition]::new($UIA::NameProperty, "Save Scrimp's report"))
            Start-Sleep -Milliseconds 250
        }
        if (-not $save) { throw "Windows' Save dialog never appeared" }
        Shot 'save-dialog'
        $report = Join-Path $root 'report.csv'
        $edit = $save.FindFirst($Tree::Descendants, [Windows.Automation.AndCondition]::new(
            [Windows.Automation.PropertyCondition]::new($UIA::ControlTypeProperty, [Windows.Automation.ControlType]::Edit),
            [Windows.Automation.PropertyCondition]::new($UIA::NameProperty, 'File name:')))
        $edit.GetCurrentPattern([Windows.Automation.ValuePattern]::Pattern).SetValue($report)
        Press $save 'Save'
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
        Choose (Join-Path $root 'Many') 'Scrimp Compress'
        $progress = Wait-Scrimp 'Compressing Many'
        if (-not $progress) { throw 'no progress window' }
        Shot 'progress'
        Choose (Join-Path $root 'Single') 'Scrimp Compress'
        $deadline = (Get-Date).AddSeconds(15)
        while ((Words $progress) -notlike '*1 more job is waiting*' -and (Get-Date) -lt $deadline) { Start-Sleep -Milliseconds 250 }
        Check 'queue-shown' ((Words $progress) -like '*1 more job is waiting*') (Words $progress)
        Shot 'progress-with-queue'
        Press $progress 'Cancel'
        Start-Sleep -Milliseconds 300
        Shot 'stopping'
        $stopped = Wait-Scrimp 'Stopped'
        Check 'cancel-stops' ($null -ne $stopped) 'no summary saying it stopped'
        if ($stopped) {
            Shot 'stopped-summary'
            Press $stopped 'Close'
            [void] (Wait-Gone $stopped)
        }
        # The queued job runs next.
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
        Choose (Join-Path $root 'Admin') 'Scrimp Compress'
        $summary = Wait-Scrimp "didn't allow"
        if (-not $summary) { throw 'no summary saying Windows refused the file' }
        Shot 'refused-summary'
        Check 'try-again-offered' ((Buttons $summary) -contains 'Try Again as Administrator') ((Buttons $summary) -join ', ')
        Press $summary 'Try Again as Administrator'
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
        Choose (Join-Path $root 'Single') 'Scrimp Decompress'
        $summary = Wait-Scrimp 'Decompressed'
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
