<#
.SYNOPSIS
    AutoType - types text into another window as simulated keystrokes.

.DESCRIPTION
    Use it where copy/paste does not work (for example an RDP session or a VM console).
    Paste the text into the window, set a start delay (default 3 s), click the Type
    button, then click into the target window before the countdown ends. The tool types
    the text like a keyboard, in the same way as KeePass auto-type.

    The Type button shows what is typed:
      Type all       - no text is highlighted; all the text is typed.
      Type selection - part of the text is highlighted; only that part is typed.

    Modes:
      Keyboard (scan codes) - sends real key presses with scan codes. Best for RDP and
                              VM consoles. The remote keyboard layout must match the
                              local keyboard layout.
      Unicode               - sends Unicode characters. Independent of the keyboard
                              layout, but some RDP and VM consoles ignore it.

    Typing speed (for slow connections):
      Preset                - Fast / Normal / Slow / Very slow / Custom.
      Delay between keys    - wait time after each character.
      Key hold time         - time between key-down and key-up.
      Pause after Enter     - extra wait time after each line break.
      Pause every N chars   - extra wait time after each group of N characters.

    Safety:
      - Typing stops if the focus moves to a different window.
      - Typing stops if you press Esc (if the target window does not capture Esc) or click Stop.
      - Typing does not start if this window has the focus when the countdown ends.
      - After a stop, Resume continues from the stop position.

.EXAMPLE
    powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -File .\AutoType.ps1

.NOTES
    Author: KC
    Date:   14 December 2026
#>

$AppAuthor = 'KC'
$AppDate   = '14 December 2026'

$aboutText = @"
AutoType

Made by $AppAuthor
Date: $AppDate

AutoType types text into another window as key presses, in the same way as KeePass auto-type. Use it where copy and paste do not work, for example in an RDP session or a VM console.

How to use:
1. Paste the text into the text box.
2. To type only part of the text, highlight that part.
3. Click 'Type all' or 'Type selection'.
4. Click into the target window before the countdown ends.

Typing stops if the focus moves to a different window, or if you click Stop or press Esc. Click Resume to continue from the stop position.

Modes:
- Keyboard (scan codes): sends real key presses. Use it for RDP and VM consoles. The remote keyboard layout must be the same as the local keyboard layout.
- Unicode: sends the characters directly. Use it if the keyboard layouts are different.

Slow connections: if characters are lost, select a slower preset, or increase the delays.
"@

Add-Type -AssemblyName System.Windows.Forms, System.Drawing

$csharp = @'
using System;
using System.Runtime.InteropServices;
using System.Threading;

public static class AutoTyper
{
    [StructLayout(LayoutKind.Sequential)]
    struct MOUSEINPUT { public int dx; public int dy; public uint mouseData; public uint dwFlags; public uint time; public IntPtr dwExtraInfo; }
    [StructLayout(LayoutKind.Sequential)]
    struct KEYBDINPUT { public ushort wVk; public ushort wScan; public uint dwFlags; public uint time; public IntPtr dwExtraInfo; }
    [StructLayout(LayoutKind.Sequential)]
    struct HARDWAREINPUT { public uint uMsg; public ushort wParamL; public ushort wParamH; }
    [StructLayout(LayoutKind.Explicit)]
    struct InputUnion
    {
        [FieldOffset(0)] public MOUSEINPUT mi;
        [FieldOffset(0)] public KEYBDINPUT ki;
        [FieldOffset(0)] public HARDWAREINPUT hi;
    }
    [StructLayout(LayoutKind.Sequential)]
    struct INPUT { public uint type; public InputUnion U; }

    const uint INPUT_KEYBOARD    = 1;
    const uint KEYEVENTF_KEYUP   = 0x0002;
    const uint KEYEVENTF_UNICODE = 0x0004;
    const uint MAPVK_VK_TO_VSC   = 0;

    const ushort VK_TAB     = 0x09;
    const ushort VK_RETURN  = 0x0D;
    const ushort VK_SHIFT   = 0x10;
    const ushort VK_CONTROL = 0x11;
    const ushort VK_MENU    = 0x12;
    const int    VK_CAPITAL = 0x14;
    const int    VK_ESCAPE  = 0x1B;

    [DllImport("user32.dll", SetLastError = true)]
    static extern uint SendInput(uint nInputs, INPUT[] pInputs, int cbSize);
    [DllImport("user32.dll")]
    static extern short VkKeyScanEx(char ch, IntPtr dwhkl);
    [DllImport("user32.dll")]
    static extern uint MapVirtualKeyEx(uint uCode, uint uMapType, IntPtr dwhkl);
    [DllImport("user32.dll")]
    static extern IntPtr GetKeyboardLayout(uint idThread);
    [DllImport("user32.dll")]
    static extern uint GetWindowThreadProcessId(IntPtr hWnd, IntPtr lpdwProcessId);
    [DllImport("user32.dll")]
    static extern short GetAsyncKeyState(int vKey);
    [DllImport("user32.dll")]
    static extern short GetKeyState(int nVirtKey);
    [DllImport("user32.dll")]
    public static extern IntPtr GetForegroundWindow();

    public static bool EscPressed()
    {
        return (GetAsyncKeyState(VK_ESCAPE) & 0x8000) != 0;
    }

    static IntPtr TargetLayout()
    {
        IntPtr fg = GetForegroundWindow();
        uint tid = fg == IntPtr.Zero ? 0 : GetWindowThreadProcessId(fg, IntPtr.Zero);
        return GetKeyboardLayout(tid);
    }

    static void Hold(int ms)
    {
        if (ms > 0) Thread.Sleep(ms);
    }

    static void Send(ushort vk, ushort scan, uint flags)
    {
        INPUT[] inputs = new INPUT[1];
        inputs[0].type = INPUT_KEYBOARD;
        inputs[0].U.ki.wVk = vk;
        inputs[0].U.ki.wScan = scan;
        inputs[0].U.ki.dwFlags = flags;
        SendInput(1, inputs, Marshal.SizeOf(typeof(INPUT)));
    }

    static void Key(ushort vk, bool up, IntPtr hkl)
    {
        ushort scan = (ushort)MapVirtualKeyEx(vk, MAPVK_VK_TO_VSC, hkl);
        Send(vk, scan, up ? KEYEVENTF_KEYUP : 0);
    }

    static void Tap(ushort vk, IntPtr hkl, int holdMs)
    {
        Key(vk, false, hkl);
        Hold(holdMs);
        Key(vk, true, hkl);
    }

    static void TypeUnicode(char c, int holdMs)
    {
        Send(0, c, KEYEVENTF_UNICODE);
        Hold(holdMs);
        Send(0, c, KEYEVENTF_UNICODE | KEYEVENTF_KEYUP);
    }

    // Types one character. "\n" is sent as Enter, "\t" as Tab, "\r" is ignored.
    // holdMs = time between key-down and key-up (helps on slow RDP links).
    public static void TypeChar(char c, bool unicodeMode, int holdMs)
    {
        if (c == '\r') return;
        IntPtr hkl = TargetLayout();
        if (c == '\n') { Tap(VK_RETURN, hkl, holdMs); return; }
        if (c == '\t') { Tap(VK_TAB, hkl, holdMs); return; }
        if (unicodeMode) { TypeUnicode(c, holdMs); return; }

        short res = VkKeyScanEx(c, hkl);
        int mods = (res >> 8) & 0xFF;
        // -1 = no key for this character on this layout; bits above 0x07 = special (Hankaku etc.)
        if (res == -1 || (mods & ~0x07) != 0) { TypeUnicode(c, holdMs); return; }

        ushort vk = (ushort)(res & 0xFF);
        // Caps Lock inverts letters, so invert Shift to get the correct case.
        if ((GetKeyState(VK_CAPITAL) & 1) != 0 && vk >= 0x41 && vk <= 0x5A) mods ^= 0x01;

        bool shift = (mods & 0x01) != 0;
        bool ctrl  = (mods & 0x02) != 0;
        bool alt   = (mods & 0x04) != 0;

        if (shift) Key(VK_SHIFT, false, hkl);
        if (ctrl)  Key(VK_CONTROL, false, hkl);
        if (alt)   Key(VK_MENU, false, hkl);
        if (shift || ctrl || alt) Hold(holdMs);

        Tap(vk, hkl, holdMs);

        if (alt)   Key(VK_MENU, true, hkl);
        if (ctrl)  Key(VK_CONTROL, true, hkl);
        if (shift) Key(VK_SHIFT, true, hkl);
    }
}
'@

# The class name includes a hash of the C# source. A changed script then never uses an
# old copy of the class that is still loaded in the same PowerShell session.
$sha = [System.Security.Cryptography.SHA256]::Create()
$hash = -join ($sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($csharp))[0..5] | ForEach-Object { $_.ToString('x2') })
$typeName = "AutoTyper_$hash"
$csharp = $csharp.Replace('public static class AutoTyper', "public static class $typeName")
if (-not ($typeName -as [type])) {
    Add-Type -TypeDefinition $csharp -Language CSharp
}
$AT = $typeName -as [type]

[System.Windows.Forms.Application]::EnableVisualStyles()

# ---------------------------------------------------------------- UI helpers
function New-Label([string]$text, [int]$x, [int]$y, $parent, [string]$anchor = 'Bottom, Left') {
    $l = New-Object System.Windows.Forms.Label
    $l.Text = $text
    $l.Location = New-Object System.Drawing.Point($x, $y)
    $l.AutoSize = $true
    $l.Anchor = $anchor
    $parent.Controls.Add($l)
    return $l
}

function New-Number([int]$min, [int]$max, [int]$value, [int]$x, [int]$y, $parent, [int]$width = 70) {
    $n = New-Object System.Windows.Forms.NumericUpDown
    $n.Minimum = $min
    $n.Maximum = $max
    $n.Value = $value
    $n.Location = New-Object System.Drawing.Point($x, $y)
    $n.Width = $width
    $n.Anchor = 'Bottom, Left'
    $parent.Controls.Add($n)
    return $n
}

function New-Button([string]$text, [int]$x, [int]$y, $parent) {
    $b = New-Object System.Windows.Forms.Button
    $b.Text = $text
    $b.Size = New-Object System.Drawing.Size(80, 28)
    $b.Location = New-Object System.Drawing.Point($x, $y)
    $b.Anchor = 'Bottom, Right'
    $parent.Controls.Add($b)
    return $b
}

# ---------------------------------------------------------------- UI
$form = New-Object System.Windows.Forms.Form
$form.Text = 'AutoType'
$form.Size = New-Object System.Drawing.Size(660, 600)
$form.MinimumSize = New-Object System.Drawing.Size(660, 520)
$form.StartPosition = 'CenterScreen'
$form.Font = New-Object System.Drawing.Font('Segoe UI', 9)

[void](New-Label 'Text to type (paste here). The tool types all the text, or only the highlighted text if you highlight part of it:' 12 10 $form 'Top, Left')

$txt = New-Object System.Windows.Forms.TextBox
$txt.Multiline = $true
$txt.AcceptsTab = $true
$txt.AcceptsReturn = $true
$txt.ScrollBars = 'Both'
$txt.WordWrap = $false
$txt.HideSelection = $false   # keep the highlight visible when a button has the focus
$txt.Font = New-Object System.Drawing.Font('Consolas', 10)
$txt.Location = New-Object System.Drawing.Point(12, 30)
$txt.Size = New-Object System.Drawing.Size(620, 250)
$txt.Anchor = 'Top, Bottom, Left, Right'
$form.Controls.Add($txt)

# --- Typing speed group
$grp = New-Object System.Windows.Forms.GroupBox
$grp.Text = 'Typing speed'
$grp.Location = New-Object System.Drawing.Point(12, 290)
$grp.Size = New-Object System.Drawing.Size(620, 155)
$grp.Anchor = 'Bottom, Left, Right'
$form.Controls.Add($grp)

[void](New-Label 'Preset:' 12 27 $grp)
$cmbPreset = New-Object System.Windows.Forms.ComboBox
$cmbPreset.DropDownStyle = 'DropDownList'
$cmbPreset.Location = New-Object System.Drawing.Point(170, 24)
$cmbPreset.Width = 220
$cmbPreset.Anchor = 'Bottom, Left'
$grp.Controls.Add($cmbPreset)

[void](New-Label 'Delay between keys (ms):' 12 59 $grp)
$trkDelay = New-Object System.Windows.Forms.TrackBar
$trkDelay.Minimum = 0
$trkDelay.Maximum = 500
$trkDelay.AutoSize = $false
$trkDelay.TickStyle = 'None'
$trkDelay.SmallChange = 5
$trkDelay.LargeChange = 25
$trkDelay.Location = New-Object System.Drawing.Point(165, 54)
$trkDelay.Size = New-Object System.Drawing.Size(305, 30)
$trkDelay.Anchor = 'Bottom, Left'
$grp.Controls.Add($trkDelay)
$numKeyDelay = New-Number 0 2000 15 480 56 $grp

[void](New-Label 'Key hold time (ms):' 12 91 $grp)
$numHold = New-Number 0 500 0 170 88 $grp
[void](New-Label 'Pause after Enter (ms):' 270 91 $grp)
$numEnter = New-Number 0 10000 0 420 88 $grp

[void](New-Label 'Pause every' 12 123 $grp)
$numChunk = New-Number 0 10000 0 170 120 $grp
[void](New-Label 'characters for' 250 123 $grp)
$numChunkMs = New-Number 0 30000 0 345 120 $grp
[void](New-Label 'ms  (0 = off)' 420 123 $grp)

# --- Start options
[void](New-Label 'Start delay (s):' 12 457 $form)
$numDelay = New-Number 0 120 3 110 454 $form 60

[void](New-Label 'Mode:' 190 457 $form)
$cmbMode = New-Object System.Windows.Forms.ComboBox
$cmbMode.DropDownStyle = 'DropDownList'
[void]$cmbMode.Items.Add('Keyboard (scan codes) - best for RDP / VM consoles')
[void]$cmbMode.Items.Add('Unicode - layout independent')
$cmbMode.SelectedIndex = 0
$cmbMode.Location = New-Object System.Drawing.Point(235, 454)
$cmbMode.Width = 320
$cmbMode.Anchor = 'Bottom, Left'
$form.Controls.Add($cmbMode)

$chkTop = New-Object System.Windows.Forms.CheckBox
$chkTop.Text = 'Always on top'
$chkTop.Location = New-Object System.Drawing.Point(12, 486)
$chkTop.AutoSize = $true
$chkTop.Anchor = 'Bottom, Left'
$chkTop.Add_CheckedChanged({ $form.TopMost = $chkTop.Checked })
$form.Controls.Add($chkTop)

$lblEstimate = New-Label '' 130 487 $form

$btnAbout = New-Object System.Windows.Forms.Button
$btnAbout.Text = 'About'
$btnAbout.Size = New-Object System.Drawing.Size(60, 24)
$btnAbout.Location = New-Object System.Drawing.Point(572, 482)
$btnAbout.Anchor = 'Bottom, Right'
$btnAbout.Add_Click({
    [void][System.Windows.Forms.MessageBox]::Show($form, $aboutText, 'About AutoType', 'OK', 'Information')
})
$form.Controls.Add($btnAbout)

# --- Buttons and status
$btnStart  = New-Button 'Type all' 262 515 $form
$btnStart.Width = 100
$btnResume = New-Button 'Resume' 372 515 $form
$btnStop   = New-Button 'Stop'   462 515 $form
$btnClear  = New-Button 'Clear'  552 515 $form
$btnResume.Enabled = $false
$btnStop.Enabled = $false

$lblStatus = New-Object System.Windows.Forms.Label
$lblStatus.Text = 'Paste text, click Type, then click into the target window.'
$lblStatus.Location = New-Object System.Drawing.Point(12, 512)
$lblStatus.Size = New-Object System.Drawing.Size(242, 40)
$lblStatus.Anchor = 'Bottom, Left, Right'
$form.Controls.Add($lblStatus)

# ---------------------------------------------------------------- Speed presets
# KeyDelay, Hold, Enter pause, Chunk size, Chunk pause (all ms except chunk size)
$presets = [ordered]@{
    'Fast'      = @(5,   0,  0,    0,  0)
    'Normal'    = @(15,  0,  0,    0,  0)
    'Slow'      = @(50,  10, 300,  0,  0)
    'Very slow' = @(120, 25, 1000, 50, 1000)
}
foreach ($name in $presets.Keys) { [void]$cmbPreset.Items.Add($name) }
[void]$cmbPreset.Items.Add('Custom')

$script:applyingPreset = $false

function Set-Preset([string]$name) {
    if (-not $presets.Contains($name)) { return }
    $p = $presets[$name]
    $script:applyingPreset = $true
    $numKeyDelay.Value = $p[0]
    $numHold.Value     = $p[1]
    $numEnter.Value    = $p[2]
    $numChunk.Value    = $p[3]
    $numChunkMs.Value  = $p[4]
    $trkDelay.Value    = [int][math]::Min($p[0], $trkDelay.Maximum)
    $script:applyingPreset = $false
    Update-Estimate
}

function Set-CustomPreset {
    if (-not $script:applyingPreset) { $cmbPreset.SelectedItem = 'Custom' }
    Update-Estimate
}

function Get-NormalizedText([string]$s) {
    return ($s -replace "`r`n", "`n" -replace "`r", "`n")
}

# Returns the text to type: the highlighted text if there is a selection, else all text.
function Get-TextToType {
    if ($txt.SelectionLength -gt 0) {
        return [pscustomobject]@{ Text = (Get-NormalizedText $txt.SelectedText); IsSelection = $true }
    }
    return [pscustomobject]@{ Text = (Get-NormalizedText $txt.Text); IsSelection = $false }
}

function Update-Estimate {
    $src = Get-TextToType
    $btnStart.Text = if ($src.IsSelection) { 'Type selection' } else { 'Type all' }
    $text = $src.Text
    $n = $text.Length
    if ($n -eq 0) { $lblEstimate.Text = ''; return }
    $lines = ([regex]::Matches($text, "`n")).Count
    $ms  = $n * ([double]$numKeyDelay.Value + [double]$numHold.Value)
    $ms += $lines * [double]$numEnter.Value
    if ($numChunk.Value -gt 0) { $ms += [math]::Floor($n / [double]$numChunk.Value) * [double]$numChunkMs.Value }
    $secs = [int][math]::Ceiling($ms / 1000)
    $prefix = if ($src.IsSelection) { 'Selection only: ' } else { 'All text: ' }
    $lblEstimate.Text = "{0}{1} characters, estimated time {2}:{3:00}" -f $prefix, $n, [math]::Floor($secs / 60), ($secs % 60)
}

# Slider and number box for the key delay stay in step.
$trkDelay.Add_ValueChanged({
    if ($numKeyDelay.Value -ne $trkDelay.Value -and -not ($numKeyDelay.Value -gt $trkDelay.Maximum -and $trkDelay.Value -eq $trkDelay.Maximum)) {
        $numKeyDelay.Value = $trkDelay.Value
    }
})
$numKeyDelay.Add_ValueChanged({
    $trkDelay.Value = [int][math]::Min($numKeyDelay.Value, $trkDelay.Maximum)
    Set-CustomPreset
})
foreach ($ctl in $numHold, $numEnter, $numChunk, $numChunkMs) { $ctl.Add_ValueChanged({ Set-CustomPreset }) }
$cmbPreset.Add_SelectedIndexChanged({ Set-Preset ([string]$cmbPreset.SelectedItem) })

# ---------------------------------------------------------------- Typing logic
$script:stopRequested = $false
$script:isTyping      = $false
$script:fixingBreaks  = $false
$script:resumeIndex   = 0
$script:runText       = ''

function Wait-Ms([int]$ms) {
    # Waits without freezing the window; returns early if Stop is requested.
    if ($ms -le 0) { return }
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    while ($sw.ElapsedMilliseconds -lt $ms) {
        $remain = $ms - $sw.ElapsedMilliseconds
        Start-Sleep -Milliseconds ([int][math]::Max(1, [math]::Min(25, $remain)))
        [System.Windows.Forms.Application]::DoEvents()
        if ($script:stopRequested) { return }
    }
}

function Set-ResumePoint([int]$index, [int]$total) {
    $script:resumeIndex = $index
    $btnResume.Enabled = ($index -gt 0 -and $index -lt $total)
}

function Invoke-AutoType([string]$text, [int]$startIndex = 0, [string]$what = 'text') {
    if ([string]::IsNullOrEmpty($text)) {
        $lblStatus.Text = 'Nothing to type. Paste some text first.'
        return
    }
    $script:runText = $text
    $total = $text.Length
    if ($startIndex -ge $total) { $startIndex = 0 }

    $script:stopRequested = $false
    $script:isTyping = $true
    $btnStart.Enabled  = $false
    $btnResume.Enabled = $false
    $btnClear.Enabled  = $false
    $btnStop.Enabled   = $true
    $grp.Enabled       = $false
    $txt.ReadOnly      = $true

    $i = $startIndex
    try {
        # Countdown
        $end = (Get-Date).AddSeconds([double]$numDelay.Value)
        $from = if ($startIndex -gt 0) { " (resume from character $($startIndex + 1))" } else { '' }
        while ((Get-Date) -lt $end) {
            if ($script:stopRequested) { $lblStatus.Text = 'Cancelled.'; return }
            $left = [math]::Ceiling(($end - (Get-Date)).TotalSeconds)
            $lblStatus.Text = "Click into the target window now. Typing $what ($total characters) starts in $left s$from..."
            [System.Windows.Forms.Application]::DoEvents()
            Start-Sleep -Milliseconds 50
        }
        if ($script:stopRequested) { $lblStatus.Text = 'Cancelled.'; return }

        $target = $AT::GetForegroundWindow()
        if ($target -eq $form.Handle) {
            $lblStatus.Text = 'Not started: AutoType still had the focus. Click into the target window during the countdown.'
            return
        }

        $unicode    = ($cmbMode.SelectedIndex -eq 1)
        $keyDelay   = [int]$numKeyDelay.Value
        $holdMs     = [int]$numHold.Value
        $enterPause = [int]$numEnter.Value
        $chunkSize  = [int]$numChunk.Value
        $chunkPause = [int]$numChunkMs.Value
        $typedNow   = 0

        for (; $i -lt $total; $i++) {
            [System.Windows.Forms.Application]::DoEvents()
            if ($script:stopRequested -or $AT::EscPressed()) {
                $lblStatus.Text = "Stopped after $i of $total characters. Click Resume to continue."
                return
            }
            if ($AT::GetForegroundWindow() -ne $target) {
                $lblStatus.Text = "Stopped after $i of $total characters: the focus moved to another window. Click Resume to continue."
                return
            }

            $c = $text[$i]
            $AT::TypeChar($c, $unicode, $holdMs)
            $typedNow++

            if (($i % 10) -eq 0) { $lblStatus.Text = "Typing... $($i + 1) / $total  (Esc or Stop to abort)" }

            Wait-Ms $keyDelay
            if ($c -eq "`n") { Wait-Ms $enterPause }
            if ($chunkSize -gt 0 -and ($typedNow % $chunkSize) -eq 0 -and ($i + 1) -lt $total) {
                $lblStatus.Text = "Pausing... $($i + 1) / $total"
                Wait-Ms $chunkPause
            }
        }
        $lblStatus.Text = "Done. Typed $total characters."
    }
    catch {
        $lblStatus.Text = "Error after $i of $total characters: $($_.Exception.Message)"
    }
    finally {
        $script:isTyping = $false
        Set-ResumePoint $i $total
        $btnStart.Enabled = $true
        $btnClear.Enabled = $true
        $btnStop.Enabled  = $false
        $grp.Enabled      = $true
        $txt.ReadOnly     = $false
    }
}

$btnStart.Add_Click({
    $src = Get-TextToType
    $what = if ($src.IsSelection) { 'selection' } else { 'text' }
    Invoke-AutoType $src.Text 0 $what
})
# Resume continues the text of the last run, even if the selection changed after the stop.
$btnResume.Add_Click({ Invoke-AutoType $script:runText $script:resumeIndex 'remaining text' })
$btnStop.Add_Click({ $script:stopRequested = $true })
$btnClear.Add_Click({ $txt.Clear(); $lblStatus.Text = 'Cleared.' })
$txt.Add_TextChanged({
    # The TextBox shows a line break only for CR LF. Text pasted from some editors
    # uses LF or CR only, and then shows on one line. Convert it to CR LF here,
    # and keep the caret and the selection at the same place in the text.
    if (-not $script:fixingBreaks -and [regex]::IsMatch($txt.Text, "\r(?!\n)|(?<!\r)\n")) {
        $script:fixingBreaks = $true
        try {
            $old = $txt.Text
            $selStart = $txt.SelectionStart
            $selLen = $txt.SelectionLength
            $fix = { param($s) [regex]::Replace($s, "\r\n|\r|\n", "`r`n") }
            $newStart = (& $fix $old.Substring(0, $selStart)).Length
            $newLen = (& $fix $old.Substring($selStart, $selLen)).Length
            $txt.Text = & $fix $old
            $txt.Select($newStart, $newLen)
        } finally {
            $script:fixingBreaks = $false
        }
    }
    if (-not $script:isTyping) { Set-ResumePoint 0 0 }
    Update-Estimate
})
# The TextBox has no SelectionChanged event, so update the estimate after mouse and key actions.
$txt.Add_MouseUp({ Update-Estimate })
$txt.Add_KeyUp({ Update-Estimate })
$form.Add_FormClosing({ $script:stopRequested = $true })

$cmbPreset.SelectedItem = 'Normal'

[void]$form.ShowDialog()
$form.Dispose()
<#
.SYNOPSIS
    AutoType - types text into another window as simulated keystrokes.

.DESCRIPTION
    Use it where copy/paste does not work (for example an RDP session or a VM console).
    Paste the text into the window, set a start delay (default 3 s), click the Type
    button, then click into the target window before the countdown ends. The tool types
    the text like a keyboard, in the same way as KeePass auto-type.

    The Type button shows what is typed:
      Type all       - no text is highlighted; all the text is typed.
      Type selection - part of the text is highlighted; only that part is typed.

    Modes:
      Keyboard (scan codes) - sends real key presses with scan codes. Best for RDP and
                              VM consoles. The remote keyboard layout must match the
                              local keyboard layout.
      Unicode               - sends Unicode characters. Independent of the keyboard
                              layout, but some RDP and VM consoles ignore it.

    Typing speed (for slow connections):
      Preset                - Fast / Normal / Slow / Very slow / Custom.
      Delay between keys    - wait time after each character.
      Key hold time         - time between key-down and key-up.
      Pause after Enter     - extra wait time after each line break.
      Pause every N chars   - extra wait time after each group of N characters.

    Safety:
      - Typing stops if the focus moves to a different window.
      - Typing stops if you press Esc (if the target window does not capture Esc) or click Stop.
      - Typing does not start if this window has the focus when the countdown ends.
      - After a stop, Resume continues from the stop position.

.EXAMPLE
    powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -File .\AutoType.ps1

.NOTES
    Author: KC
    Date:   1 December 2026
#>

$AppAuthor = 'KC'
$AppDate   = '1 December 2026'

$aboutText = @"
AutoType

Made by $AppAuthor
Date: $AppDate

AutoType types text into another window as key presses, in the same way as KeePass auto-type. Use it where copy and paste do not work, for example in an RDP session or a VM console.

How to use:
1. Paste the text into the text box.
2. To type only part of the text, highlight that part.
3. Click 'Type all' or 'Type selection'.
4. Click into the target window before the countdown ends.

Typing stops if the focus moves to a different window, or if you click Stop or press Esc. Click Resume to continue from the stop position.

Modes:
- Keyboard (scan codes): sends real key presses. Use it for RDP and VM consoles. The remote keyboard layout must be the same as the local keyboard layout.
- Unicode: sends the characters directly. Use it if the keyboard layouts are different.

Slow connections: if characters are lost, select a slower preset, or increase the delays.
"@

Add-Type -AssemblyName System.Windows.Forms, System.Drawing

$csharp = @'
using System;
using System.Runtime.InteropServices;
using System.Threading;

public static class AutoTyper
{
    [StructLayout(LayoutKind.Sequential)]
    struct MOUSEINPUT { public int dx; public int dy; public uint mouseData; public uint dwFlags; public uint time; public IntPtr dwExtraInfo; }
    [StructLayout(LayoutKind.Sequential)]
    struct KEYBDINPUT { public ushort wVk; public ushort wScan; public uint dwFlags; public uint time; public IntPtr dwExtraInfo; }
    [StructLayout(LayoutKind.Sequential)]
    struct HARDWAREINPUT { public uint uMsg; public ushort wParamL; public ushort wParamH; }
    [StructLayout(LayoutKind.Explicit)]
    struct InputUnion
    {
        [FieldOffset(0)] public MOUSEINPUT mi;
        [FieldOffset(0)] public KEYBDINPUT ki;
        [FieldOffset(0)] public HARDWAREINPUT hi;
    }
    [StructLayout(LayoutKind.Sequential)]
    struct INPUT { public uint type; public InputUnion U; }

    const uint INPUT_KEYBOARD    = 1;
    const uint KEYEVENTF_KEYUP   = 0x0002;
    const uint KEYEVENTF_UNICODE = 0x0004;
    const uint MAPVK_VK_TO_VSC   = 0;

    const ushort VK_TAB     = 0x09;
    const ushort VK_RETURN  = 0x0D;
    const ushort VK_SHIFT   = 0x10;
    const ushort VK_CONTROL = 0x11;
    const ushort VK_MENU    = 0x12;
    const int    VK_CAPITAL = 0x14;
    const int    VK_ESCAPE  = 0x1B;

    [DllImport("user32.dll", SetLastError = true)]
    static extern uint SendInput(uint nInputs, INPUT[] pInputs, int cbSize);
    [DllImport("user32.dll")]
    static extern short VkKeyScanEx(char ch, IntPtr dwhkl);
    [DllImport("user32.dll")]
    static extern uint MapVirtualKeyEx(uint uCode, uint uMapType, IntPtr dwhkl);
    [DllImport("user32.dll")]
    static extern IntPtr GetKeyboardLayout(uint idThread);
    [DllImport("user32.dll")]
    static extern uint GetWindowThreadProcessId(IntPtr hWnd, IntPtr lpdwProcessId);
    [DllImport("user32.dll")]
    static extern short GetAsyncKeyState(int vKey);
    [DllImport("user32.dll")]
    static extern short GetKeyState(int nVirtKey);
    [DllImport("user32.dll")]
    public static extern IntPtr GetForegroundWindow();

    public static bool EscPressed()
    {
        return (GetAsyncKeyState(VK_ESCAPE) & 0x8000) != 0;
    }

    static IntPtr TargetLayout()
    {
        IntPtr fg = GetForegroundWindow();
        uint tid = fg == IntPtr.Zero ? 0 : GetWindowThreadProcessId(fg, IntPtr.Zero);
        return GetKeyboardLayout(tid);
    }

    static void Hold(int ms)
    {
        if (ms > 0) Thread.Sleep(ms);
    }

    static void Send(ushort vk, ushort scan, uint flags)
    {
        INPUT[] inputs = new INPUT[1];
        inputs[0].type = INPUT_KEYBOARD;
        inputs[0].U.ki.wVk = vk;
        inputs[0].U.ki.wScan = scan;
        inputs[0].U.ki.dwFlags = flags;
        SendInput(1, inputs, Marshal.SizeOf(typeof(INPUT)));
    }

    static void Key(ushort vk, bool up, IntPtr hkl)
    {
        ushort scan = (ushort)MapVirtualKeyEx(vk, MAPVK_VK_TO_VSC, hkl);
        Send(vk, scan, up ? KEYEVENTF_KEYUP : 0);
    }

    static void Tap(ushort vk, IntPtr hkl, int holdMs)
    {
        Key(vk, false, hkl);
        Hold(holdMs);
        Key(vk, true, hkl);
    }

    static void TypeUnicode(char c, int holdMs)
    {
        Send(0, c, KEYEVENTF_UNICODE);
        Hold(holdMs);
        Send(0, c, KEYEVENTF_UNICODE | KEYEVENTF_KEYUP);
    }

    // Types one character. "\n" is sent as Enter, "\t" as Tab, "\r" is ignored.
    // holdMs = time between key-down and key-up (helps on slow RDP links).
    public static void TypeChar(char c, bool unicodeMode, int holdMs)
    {
        if (c == '\r') return;
        IntPtr hkl = TargetLayout();
        if (c == '\n') { Tap(VK_RETURN, hkl, holdMs); return; }
        if (c == '\t') { Tap(VK_TAB, hkl, holdMs); return; }
        if (unicodeMode) { TypeUnicode(c, holdMs); return; }

        short res = VkKeyScanEx(c, hkl);
        int mods = (res >> 8) & 0xFF;
        // -1 = no key for this character on this layout; bits above 0x07 = special (Hankaku etc.)
        if (res == -1 || (mods & ~0x07) != 0) { TypeUnicode(c, holdMs); return; }

        ushort vk = (ushort)(res & 0xFF);
        // Caps Lock inverts letters, so invert Shift to get the correct case.
        if ((GetKeyState(VK_CAPITAL) & 1) != 0 && vk >= 0x41 && vk <= 0x5A) mods ^= 0x01;

        bool shift = (mods & 0x01) != 0;
        bool ctrl  = (mods & 0x02) != 0;
        bool alt   = (mods & 0x04) != 0;

        if (shift) Key(VK_SHIFT, false, hkl);
        if (ctrl)  Key(VK_CONTROL, false, hkl);
        if (alt)   Key(VK_MENU, false, hkl);
        if (shift || ctrl || alt) Hold(holdMs);

        Tap(vk, hkl, holdMs);

        if (alt)   Key(VK_MENU, true, hkl);
        if (ctrl)  Key(VK_CONTROL, true, hkl);
        if (shift) Key(VK_SHIFT, true, hkl);
    }
}
'@

# The class name includes a hash of the C# source. A changed script then never uses an
# old copy of the class that is still loaded in the same PowerShell session.
$sha = [System.Security.Cryptography.SHA256]::Create()
$hash = -join ($sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($csharp))[0..5] | ForEach-Object { $_.ToString('x2') })
$typeName = "AutoTyper_$hash"
$csharp = $csharp.Replace('public static class AutoTyper', "public static class $typeName")
if (-not ($typeName -as [type])) {
    Add-Type -TypeDefinition $csharp -Language CSharp
}
$AT = $typeName -as [type]

[System.Windows.Forms.Application]::EnableVisualStyles()

# ---------------------------------------------------------------- UI helpers
function New-Label([string]$text, [int]$x, [int]$y, $parent, [string]$anchor = 'Bottom, Left') {
    $l = New-Object System.Windows.Forms.Label
    $l.Text = $text
    $l.Location = New-Object System.Drawing.Point($x, $y)
    $l.AutoSize = $true
    $l.Anchor = $anchor
    $parent.Controls.Add($l)
    return $l
}

function New-Number([int]$min, [int]$max, [int]$value, [int]$x, [int]$y, $parent, [int]$width = 70) {
    $n = New-Object System.Windows.Forms.NumericUpDown
    $n.Minimum = $min
    $n.Maximum = $max
    $n.Value = $value
    $n.Location = New-Object System.Drawing.Point($x, $y)
    $n.Width = $width
    $n.Anchor = 'Bottom, Left'
    $parent.Controls.Add($n)
    return $n
}

function New-Button([string]$text, [int]$x, [int]$y, $parent) {
    $b = New-Object System.Windows.Forms.Button
    $b.Text = $text
    $b.Size = New-Object System.Drawing.Size(80, 28)
    $b.Location = New-Object System.Drawing.Point($x, $y)
    $b.Anchor = 'Bottom, Right'
    $parent.Controls.Add($b)
    return $b
}

# ---------------------------------------------------------------- UI
$form = New-Object System.Windows.Forms.Form
$form.Text = 'AutoType'
$form.Size = New-Object System.Drawing.Size(660, 600)
$form.MinimumSize = New-Object System.Drawing.Size(660, 520)
$form.StartPosition = 'CenterScreen'
$form.Font = New-Object System.Drawing.Font('Segoe UI', 9)

[void](New-Label 'Text to type (paste here). The tool types all the text, or only the highlighted text if you highlight part of it:' 12 10 $form 'Top, Left')

$txt = New-Object System.Windows.Forms.TextBox
$txt.Multiline = $true
$txt.AcceptsTab = $true
$txt.AcceptsReturn = $true
$txt.ScrollBars = 'Both'
$txt.WordWrap = $false
$txt.HideSelection = $false   # keep the highlight visible when a button has the focus
$txt.Font = New-Object System.Drawing.Font('Consolas', 10)
$txt.Location = New-Object System.Drawing.Point(12, 30)
$txt.Size = New-Object System.Drawing.Size(620, 250)
$txt.Anchor = 'Top, Bottom, Left, Right'
$form.Controls.Add($txt)

# --- Typing speed group
$grp = New-Object System.Windows.Forms.GroupBox
$grp.Text = 'Typing speed'
$grp.Location = New-Object System.Drawing.Point(12, 290)
$grp.Size = New-Object System.Drawing.Size(620, 155)
$grp.Anchor = 'Bottom, Left, Right'
$form.Controls.Add($grp)

[void](New-Label 'Preset:' 12 27 $grp)
$cmbPreset = New-Object System.Windows.Forms.ComboBox
$cmbPreset.DropDownStyle = 'DropDownList'
$cmbPreset.Location = New-Object System.Drawing.Point(170, 24)
$cmbPreset.Width = 220
$cmbPreset.Anchor = 'Bottom, Left'
$grp.Controls.Add($cmbPreset)

[void](New-Label 'Delay between keys (ms):' 12 59 $grp)
$trkDelay = New-Object System.Windows.Forms.TrackBar
$trkDelay.Minimum = 0
$trkDelay.Maximum = 500
$trkDelay.AutoSize = $false
$trkDelay.TickStyle = 'None'
$trkDelay.SmallChange = 5
$trkDelay.LargeChange = 25
$trkDelay.Location = New-Object System.Drawing.Point(165, 54)
$trkDelay.Size = New-Object System.Drawing.Size(305, 30)
$trkDelay.Anchor = 'Bottom, Left'
$grp.Controls.Add($trkDelay)
$numKeyDelay = New-Number 0 2000 15 480 56 $grp

[void](New-Label 'Key hold time (ms):' 12 91 $grp)
$numHold = New-Number 0 500 0 170 88 $grp
[void](New-Label 'Pause after Enter (ms):' 270 91 $grp)
$numEnter = New-Number 0 10000 0 420 88 $grp

[void](New-Label 'Pause every' 12 123 $grp)
$numChunk = New-Number 0 10000 0 170 120 $grp
[void](New-Label 'characters for' 250 123 $grp)
$numChunkMs = New-Number 0 30000 0 345 120 $grp
[void](New-Label 'ms  (0 = off)' 420 123 $grp)

# --- Start options
[void](New-Label 'Start delay (s):' 12 457 $form)
$numDelay = New-Number 0 120 3 110 454 $form 60

[void](New-Label 'Mode:' 190 457 $form)
$cmbMode = New-Object System.Windows.Forms.ComboBox
$cmbMode.DropDownStyle = 'DropDownList'
[void]$cmbMode.Items.Add('Keyboard (scan codes) - best for RDP / VM consoles')
[void]$cmbMode.Items.Add('Unicode - layout independent')
$cmbMode.SelectedIndex = 0
$cmbMode.Location = New-Object System.Drawing.Point(235, 454)
$cmbMode.Width = 320
$cmbMode.Anchor = 'Bottom, Left'
$form.Controls.Add($cmbMode)

$chkTop = New-Object System.Windows.Forms.CheckBox
$chkTop.Text = 'Always on top'
$chkTop.Location = New-Object System.Drawing.Point(12, 486)
$chkTop.AutoSize = $true
$chkTop.Anchor = 'Bottom, Left'
$chkTop.Add_CheckedChanged({ $form.TopMost = $chkTop.Checked })
$form.Controls.Add($chkTop)

$lblEstimate = New-Label '' 130 487 $form

$btnAbout = New-Object System.Windows.Forms.Button
$btnAbout.Text = 'About'
$btnAbout.Size = New-Object System.Drawing.Size(60, 24)
$btnAbout.Location = New-Object System.Drawing.Point(572, 482)
$btnAbout.Anchor = 'Bottom, Right'
$btnAbout.Add_Click({
    [void][System.Windows.Forms.MessageBox]::Show($form, $aboutText, 'About AutoType', 'OK', 'Information')
})
$form.Controls.Add($btnAbout)

# --- Buttons and status
$btnStart  = New-Button 'Type all' 262 515 $form
$btnStart.Width = 100
$btnResume = New-Button 'Resume' 372 515 $form
$btnStop   = New-Button 'Stop'   462 515 $form
$btnClear  = New-Button 'Clear'  552 515 $form
$btnResume.Enabled = $false
$btnStop.Enabled = $false

$lblStatus = New-Object System.Windows.Forms.Label
$lblStatus.Text = 'Paste text, click Type, then click into the target window.'
$lblStatus.Location = New-Object System.Drawing.Point(12, 512)
$lblStatus.Size = New-Object System.Drawing.Size(242, 40)
$lblStatus.Anchor = 'Bottom, Left, Right'
$form.Controls.Add($lblStatus)

# ---------------------------------------------------------------- Speed presets
# KeyDelay, Hold, Enter pause, Chunk size, Chunk pause (all ms except chunk size)
$presets = [ordered]@{
    'Fast'      = @(5,   0,  0,    0,  0)
    'Normal'    = @(15,  0,  0,    0,  0)
    'Slow'      = @(50,  10, 300,  0,  0)
    'Very slow' = @(120, 25, 1000, 50, 1000)
}
foreach ($name in $presets.Keys) { [void]$cmbPreset.Items.Add($name) }
[void]$cmbPreset.Items.Add('Custom')

$script:applyingPreset = $false

function Set-Preset([string]$name) {
    if (-not $presets.Contains($name)) { return }
    $p = $presets[$name]
    $script:applyingPreset = $true
    $numKeyDelay.Value = $p[0]
    $numHold.Value     = $p[1]
    $numEnter.Value    = $p[2]
    $numChunk.Value    = $p[3]
    $numChunkMs.Value  = $p[4]
    $trkDelay.Value    = [int][math]::Min($p[0], $trkDelay.Maximum)
    $script:applyingPreset = $false
    Update-Estimate
}

function Set-CustomPreset {
    if (-not $script:applyingPreset) { $cmbPreset.SelectedItem = 'Custom' }
    Update-Estimate
}

function Get-NormalizedText([string]$s) {
    return ($s -replace "`r`n", "`n" -replace "`r", "`n")
}

# Returns the text to type: the highlighted text if there is a selection, else all text.
function Get-TextToType {
    if ($txt.SelectionLength -gt 0) {
        return [pscustomobject]@{ Text = (Get-NormalizedText $txt.SelectedText); IsSelection = $true }
    }
    return [pscustomobject]@{ Text = (Get-NormalizedText $txt.Text); IsSelection = $false }
}

function Update-Estimate {
    $src = Get-TextToType
    $btnStart.Text = if ($src.IsSelection) { 'Type selection' } else { 'Type all' }
    $text = $src.Text
    $n = $text.Length
    if ($n -eq 0) { $lblEstimate.Text = ''; return }
    $lines = ([regex]::Matches($text, "`n")).Count
    $ms  = $n * ([double]$numKeyDelay.Value + [double]$numHold.Value)
    $ms += $lines * [double]$numEnter.Value
    if ($numChunk.Value -gt 0) { $ms += [math]::Floor($n / [double]$numChunk.Value) * [double]$numChunkMs.Value }
    $secs = [int][math]::Ceiling($ms / 1000)
    $prefix = if ($src.IsSelection) { 'Selection only: ' } else { 'All text: ' }
    $lblEstimate.Text = "{0}{1} characters, estimated time {2}:{3:00}" -f $prefix, $n, [math]::Floor($secs / 60), ($secs % 60)
}

# Slider and number box for the key delay stay in step.
$trkDelay.Add_ValueChanged({
    if ($numKeyDelay.Value -ne $trkDelay.Value -and -not ($numKeyDelay.Value -gt $trkDelay.Maximum -and $trkDelay.Value -eq $trkDelay.Maximum)) {
        $numKeyDelay.Value = $trkDelay.Value
    }
})
$numKeyDelay.Add_ValueChanged({
    $trkDelay.Value = [int][math]::Min($numKeyDelay.Value, $trkDelay.Maximum)
    Set-CustomPreset
})
foreach ($ctl in $numHold, $numEnter, $numChunk, $numChunkMs) { $ctl.Add_ValueChanged({ Set-CustomPreset }) }
$cmbPreset.Add_SelectedIndexChanged({ Set-Preset ([string]$cmbPreset.SelectedItem) })

# ---------------------------------------------------------------- Typing logic
$script:stopRequested = $false
$script:isTyping      = $false
$script:resumeIndex   = 0
$script:runText       = ''

function Wait-Ms([int]$ms) {
    # Waits without freezing the window; returns early if Stop is requested.
    if ($ms -le 0) { return }
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    while ($sw.ElapsedMilliseconds -lt $ms) {
        $remain = $ms - $sw.ElapsedMilliseconds
        Start-Sleep -Milliseconds ([int][math]::Max(1, [math]::Min(25, $remain)))
        [System.Windows.Forms.Application]::DoEvents()
        if ($script:stopRequested) { return }
    }
}

function Set-ResumePoint([int]$index, [int]$total) {
    $script:resumeIndex = $index
    $btnResume.Enabled = ($index -gt 0 -and $index -lt $total)
}

function Invoke-AutoType([string]$text, [int]$startIndex = 0, [string]$what = 'text') {
    if ([string]::IsNullOrEmpty($text)) {
        $lblStatus.Text = 'Nothing to type. Paste some text first.'
        return
    }
    $script:runText = $text
    $total = $text.Length
    if ($startIndex -ge $total) { $startIndex = 0 }

    $script:stopRequested = $false
    $script:isTyping = $true
    $btnStart.Enabled  = $false
    $btnResume.Enabled = $false
    $btnClear.Enabled  = $false
    $btnStop.Enabled   = $true
    $grp.Enabled       = $false
    $txt.ReadOnly      = $true

    $i = $startIndex
    try {
        # Countdown
        $end = (Get-Date).AddSeconds([double]$numDelay.Value)
        $from = if ($startIndex -gt 0) { " (resume from character $($startIndex + 1))" } else { '' }
        while ((Get-Date) -lt $end) {
            if ($script:stopRequested) { $lblStatus.Text = 'Cancelled.'; return }
            $left = [math]::Ceiling(($end - (Get-Date)).TotalSeconds)
            $lblStatus.Text = "Click into the target window now. Typing $what ($total characters) starts in $left s$from..."
            [System.Windows.Forms.Application]::DoEvents()
            Start-Sleep -Milliseconds 50
        }
        if ($script:stopRequested) { $lblStatus.Text = 'Cancelled.'; return }

        $target = $AT::GetForegroundWindow()
        if ($target -eq $form.Handle) {
            $lblStatus.Text = 'Not started: AutoType still had the focus. Click into the target window during the countdown.'
            return
        }

        $unicode    = ($cmbMode.SelectedIndex -eq 1)
        $keyDelay   = [int]$numKeyDelay.Value
        $holdMs     = [int]$numHold.Value
        $enterPause = [int]$numEnter.Value
        $chunkSize  = [int]$numChunk.Value
        $chunkPause = [int]$numChunkMs.Value
        $typedNow   = 0

        for (; $i -lt $total; $i++) {
            [System.Windows.Forms.Application]::DoEvents()
            if ($script:stopRequested -or $AT::EscPressed()) {
                $lblStatus.Text = "Stopped after $i of $total characters. Click Resume to continue."
                return
            }
            if ($AT::GetForegroundWindow() -ne $target) {
                $lblStatus.Text = "Stopped after $i of $total characters: the focus moved to another window. Click Resume to continue."
                return
            }

            $c = $text[$i]
            $AT::TypeChar($c, $unicode, $holdMs)
            $typedNow++

            if (($i % 10) -eq 0) { $lblStatus.Text = "Typing... $($i + 1) / $total  (Esc or Stop to abort)" }

            Wait-Ms $keyDelay
            if ($c -eq "`n") { Wait-Ms $enterPause }
            if ($chunkSize -gt 0 -and ($typedNow % $chunkSize) -eq 0 -and ($i + 1) -lt $total) {
                $lblStatus.Text = "Pausing... $($i + 1) / $total"
                Wait-Ms $chunkPause
            }
        }
        $lblStatus.Text = "Done. Typed $total characters."
    }
    catch {
        $lblStatus.Text = "Error after $i of $total characters: $($_.Exception.Message)"
    }
    finally {
        $script:isTyping = $false
        Set-ResumePoint $i $total
        $btnStart.Enabled = $true
        $btnClear.Enabled = $true
        $btnStop.Enabled  = $false
        $grp.Enabled      = $true
        $txt.ReadOnly     = $false
    }
}

$btnStart.Add_Click({
    $src = Get-TextToType
    $what = if ($src.IsSelection) { 'selection' } else { 'text' }
    Invoke-AutoType $src.Text 0 $what
})
# Resume continues the text of the last run, even if the selection changed after the stop.
$btnResume.Add_Click({ Invoke-AutoType $script:runText $script:resumeIndex 'remaining text' })
$btnStop.Add_Click({ $script:stopRequested = $true })
$btnClear.Add_Click({ $txt.Clear(); $lblStatus.Text = 'Cleared.' })
$txt.Add_TextChanged({
    if (-not $script:isTyping) { Set-ResumePoint 0 0 }
    Update-Estimate
})
# The TextBox has no SelectionChanged event, so update the estimate after mouse and key actions.
$txt.Add_MouseUp({ Update-Estimate })
$txt.Add_KeyUp({ Update-Estimate })
$form.Add_FormClosing({ $script:stopRequested = $true })

$cmbPreset.SelectedItem = 'Normal'

[void]$form.ShowDialog()
$form.Dispose()
