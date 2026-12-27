param([Parameter(Mandatory=$true)][string]$Path,
      [Parameter(Mandatory=$true)][string]$Output,
      [string]$Title = 'SPI Flash - captured evidence')
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
$sourcePath = (Resolve-Path -LiteralPath $Path).Path
$outputPath = [System.IO.Path]::GetFullPath($Output)
[System.IO.Directory]::CreateDirectory([System.IO.Path]::GetDirectoryName($outputPath)) | Out-Null
$form = New-Object System.Windows.Forms.Form
$form.Text = $Title
$form.Size = New-Object System.Drawing.Size(1120,800)
$form.StartPosition = 'CenterScreen'
$form.TopMost = $true
$box = New-Object System.Windows.Forms.TextBox
$box.Multiline = $true
$box.ReadOnly = $true
$box.ScrollBars = 'Both'
$box.Dock = 'Fill'
$box.WordWrap = $false
$box.Font = New-Object System.Drawing.Font('Consolas',13)
$box.BackColor = [System.Drawing.Color]::FromArgb(18,25,36)
$box.ForeColor = [System.Drawing.Color]::FromArgb(211,235,219)
$box.Text = "SAVED RAW EVIDENCE (not a simulated hardware result)`r`nSource: $sourcePath`r`n`r`n" + [System.IO.File]::ReadAllText($sourcePath)
$form.Controls.Add($box)
$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 1500
$timer.Add_Tick({
    $timer.Stop()
    $bitmap = New-Object System.Drawing.Bitmap($form.Width,$form.Height)
    $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
    $graphics.CopyFromScreen($form.Location,[System.Drawing.Point]::Empty,$form.Size)
    $bitmap.Save($outputPath,[System.Drawing.Imaging.ImageFormat]::Png)
    $graphics.Dispose(); $bitmap.Dispose()
    $form.Close()
})
$form.Add_Shown({$form.Activate(); $timer.Start()})
[void]$form.ShowDialog()
Write-Output "SCREENSHOT SAVED $outputPath"
