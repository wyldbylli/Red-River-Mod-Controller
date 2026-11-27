$script:Profiles = @{
 AdvancedRadar=@(@{File='modules.txt'; Label='Radar'; Format='pairs'})
 IRRLooted=@(@{File='display.txt'; Label='Display'; Format='pairs'})
 IRRStanceHUD=@(@{File='settings.txt'; Label='HUD'; Format='pairs'})
 BodyPanel=@(
  @{File='Run/settings.txt'; Label='Saved settings'; Format='pairs'; Initial=('alwaysOn=0'+[Environment]::NewLine)}
  @{File='Scripts/main.lua'; Label='Layout and timing'; Format='table'; Anchor='(?m)^local CFG\s*=\s*(?=\{)'}
 )
 IRRBodyLocator=@(@{File='Scripts/main.lua'; Label='Tablet markers'; Format='table'; Anchor='(?m)^local CONFIG\s*=\s*(?=\{)'})
 RaidSkills=@(@{File='Scripts/main.lua'; Label='Default settings'; Format='table'; Anchor='(?m)^local CFG\s*=\s*(?=\{)'})
 UnsafeSafes=@(@{File='Scripts/main.lua'; Label='Safe and ambush settings'; Format='table'; Anchor='(?m)^local CFG\s*=\s*(?=\{)'})
 SafehouseOverhaul=@(@{File='Scripts/config.lua'; Label='Facilities and economy'; Format='table'; Anchor='(?m)^return\s*(?=\{)'})
 PostRaidDamageLog=@(@{File='Scripts/main.lua'; Label='Damage log'; Format='table'; Anchor='(?m)^local Config\s*=\s*(?=\{)'})
 MagCheckFireMode=@(@{File='Scripts/main.lua'; Label='Indicator'; Format='locals'; Keys=@('DEBUG','DELAY_MS')})
 Wounder=@(@{File='Scripts/main.lua'; Label='Decals'; Format='locals'; Keys=@('DECAL_DEPTH','DECAL_HALF','DECAL_LIFETIME','MAX_WAIT_TICKS','MAX_SCANNED','BLOOD_ON_ARMOR','LOAD_RETRY_SEC','PRELOAD_DELAY_MS')})
 KeepStartingKitOnDeath=@(@{File='Scripts/main.lua'; Label='Backup timing'; Format='locals'; Keys=@('CHECK_INTERVAL_MS','SNAPSHOT_STABLE_MS','MAX_ERROR_MESSAGES')})
 IRRPerformanceMonitor=@(@{File='Scripts/main.lua'; Label='Timing monitor'; Format='tuple'; Keys=@('PERIOD','WINDOW')})
 IRRPersonality=@(@{File='Scripts/main.lua'; Label='AI observation'; Format='tuple'; Keys=@('DISCOVERY','SAMPLE','BATCH','LIMIT')})
 IRRRaidAIProbe=@(@{File='Scripts/main.lua'; Label='Ctrl+Shift snapshot shortcut'; Format='binding'})
}
$script:Options = @{
 'IRRLooted/mode'=@{Name='Display mode (1 Check / X, 2 Thumbs, 3 Text)'; Choices=@('1','2','3')}
 'IRRLooted/polarity'=@{Name='Positive means (1 Unlooted, 2 Looted)'; Choices=@('1','2')}
 'IRRLooted/x'=@{Name='Horizontal offset'; Min=-300; Max=300}
 'IRRLooted/y'=@{Name='Vertical offset'; Min=-220; Max=220}
 'IRRLooted/size'=@{Name='Size'; Min=10; Max=42}
 'IRRStanceHUD/ORIENTATION_DEG'=@{Name='Rotation (degrees)'; Choices=@('0','90','180','270')}
 'BodyPanel/alwaysOn'=@{Name='Always show hit silhouette'; Kind='flag'}
 'RaidSkills/lang'=@{Name='Language'; Choices=@('auto','en','ko')}
 'RaidSkills/xpMul'=@{Name='XP multiplier'; Min=0; Kind='number'}
 'RaidSkills/levelUpVolume'=@{Name='Default level-up volume'; Min=0; Max=100}
 'IRRPerformanceMonitor/PERIOD'=@{Name='Sample interval (ms)'; Min=10}
 'IRRPerformanceMonitor/WINDOW'=@{Name='Report window (seconds)'; Min=1}
 'IRRPersonality/DISCOVERY'=@{Name='Discovery interval (ms)'; Min=100}
 'IRRPersonality/SAMPLE'=@{Name='Observation interval (ms)'; Min=100}
 'IRRPersonality/BATCH'=@{Name='Actors per sample'; Min=1}
 'IRRPersonality/LIMIT'=@{Name='Tracked actor limit'; Min=1}
}
$script:LuaToken=[regex]'(?s)\G(?:\s+|--\[\[.*?\]\]|--[^\r\n]*|(?<value>"(?:\\.|[^"\\])*"|''(?:\\.|[^''\\])*''|-?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?)|(?<word>[A-Za-z_]\w*(?:\.[A-Za-z_]\w*)*)|(?<punct>[{}=,;]))'

function New-Field([string]$Key,[string]$Raw,[int]$At,[string]$Format) {
 $value=$Raw; $quote=''
 if ($Raw -cmatch '^(true|false)$') { $kind='bool' }
 elseif ($Raw -match '^-?\d+$') { $kind='integer' }
 elseif ($Raw -match '^-?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?$') { $kind='number' }
 elseif ($Format -eq 'pairs') { $kind='text' }
 elseif ($Raw -cmatch '^Key\.[A-Z0-9_]+$') { $kind='key'; $value=$Raw.Substring(4) }
 elseif ($Raw -match '^("[^"\\]*"|''[^''\\]*'')$') {
  $kind='string'; $quote=$Raw.Substring(0,1); $value=$Raw.Substring(1,$Raw.Length-2)
 } else { return }
 [pscustomobject]@{Key=$Key;Name=$Key;Kind=$kind;Raw=$Raw;Value=$value;At=$At;Quote=$quote;Min=$null;Max=$null;Choices=$null}
}
function Read-LuaSettings([string]$Source,[string]$Anchor) {
 $match=[regex]::Matches($Source,$Anchor)
 if ($match.Count -ne 1) { throw 'The settings table could not be found uniquely in this version.' }
 $reader=@{At=$match[0].Index+$match[0].Length;Token=$null;Depth=0;Fields=[Collections.Generic.List[object]]::new()}
 function Advance {
  while ($reader.At -lt $Source.Length) {
   $m=$script:LuaToken.Match($Source,[int]$reader.At)
   if (!$m.Success) { throw "Unsupported Lua expression at character $($reader.At). This file was not edited." }
   $reader.At=$m.Index+$m.Length
   if ($m.Groups['value'].Success -or $m.Groups['word'].Success -or $m.Groups['punct'].Success) { $reader.Token=$m; return }
  }
  $reader.Token=$null
 }
 function Read-Table([string]$Prefix) {
  if ($reader.Depth -ge 20 -or $reader.Token.Value -ne '{') { throw 'Unsupported Lua table shape.' }
  $reader.Depth++; Advance
  $index=0
  while ($reader.Token -and $reader.Token.Value -ne '}') {
   $token=$reader.Token
   $named=$false
   if ($token.Groups['word'].Success) {
    Advance
    if ($reader.Token.Value -eq '=') { $named=$true; $key=$token.Value; Advance; $token=$reader.Token }
   }
   if (!$named) { $index++; $key="[$index]" }
   $path=if (!$Prefix) { $key } elseif ($key.StartsWith('[')) { $Prefix+$key } else { $Prefix+'.'+$key }
   if ($token.Value -eq '{') { Read-Table $path }
   else {
    $field=New-Field $path $token.Value $token.Index 'lua'
    if ($field) { $reader.Fields.Add($field) }
    if ($named -or !$token.Groups['word'].Success) { Advance }
   }
   if ($reader.Token.Value -in @(',',';')) { Advance }
   elseif ($reader.Token.Value -ne '}') { throw 'Expected a separator in the settings table.' }
  }
  if (!$reader.Token) { throw 'The settings table has no closing brace.' }
  $reader.Depth--
  if ($reader.Depth -gt 0) { Advance }
 }
 Advance
 Read-Table ''
 $reader.Fields.ToArray()
}
function Get-ModFields([string]$Mod,[hashtable]$Profile,[string]$Source) {
 $fields=@(switch ($Profile.Format) {
  'pairs' {
   $matches=[regex]::Matches($Source,'(?m)^[ \t]*(?<key>[A-Za-z_][A-Za-z0-9_.]*)[ \t]*=[ \t]*(?<v>[^\r\n]*?)[ \t]*\r?$')
   foreach ($group in ($matches | Group-Object {$_.Groups['key'].Value})) {
    if ($group.Count -eq 1) {
     $m=$group.Group[0]; New-Field $m.Groups['key'].Value $m.Groups['v'].Value $m.Groups['v'].Index 'pairs'
    }
   }
  }
  'table' { Read-LuaSettings $Source $Profile.Anchor }
  'locals' {
   foreach ($key in $Profile.Keys) {
    $matches=[regex]::Matches($Source,('(?m)^local[ \t]+'+[regex]::Escape($key)+'[ \t]*=[ \t]*(?<v>true|false|-?\d+(?:\.\d+)?)(?=[ \t]*(?:--|\r?$))'))
    if ($matches.Count -eq 1) { $v=$matches[0].Groups['v']; New-Field $key $v.Value $v.Index 'lua' }
   }
  }
  'tuple' {
   $keys=($Profile.Keys | ForEach-Object {[regex]::Escape($_)}) -join '[ \t]*,[ \t]*'
   $matches=[regex]::Matches($Source,('(?m)^local[ \t]+'+$keys+'[ \t]*=[ \t]*(?<v>\d+(?:[ \t]*,[ \t]*\d+)+)(?=[ \t]*(?:--|\r?$))'))
   if ($matches.Count -eq 1) {
    $v=$matches[0].Groups['v']; $numbers=[regex]::Matches($v.Value,'\d+')
    if ($numbers.Count -eq $Profile.Keys.Count) {
     for ($i=0;$i -lt $numbers.Count;$i++) { New-Field $Profile.Keys[$i] $numbers[$i].Value ($v.Index+$numbers[$i].Index) 'lua' }
    }
   }
  }
  'binding' {
   $matches=[regex]::Matches($Source,'RegisterKeyBind\((?<v>Key\.[A-Z0-9_]+),\{ModifierKey\.CONTROL,ModifierKey\.SHIFT\}')
   if ($matches.Count -eq 1) { $v=$matches[0].Groups['v']; New-Field 'Snapshot key' $v.Value $v.Index 'lua' }
  }
 })
 foreach ($field in $fields) {
  $meta=$script:Options["$Mod/$($field.Key)"]
  if ($Mod -eq 'AdvancedRadar') {
   $known=@($radarOptions | Where-Object Key -ceq $field.Key)
   if ($known.Count -eq 1) {
    $meta=$known[0]
    if ($meta.Kind -eq 'number') { $field.Kind=if ($meta.Decimal) {'number'} else {'integer'} }
   }
  }
  if ($meta) {
   foreach ($p in @('Name','Min','Max','Choices','Kind')) { if ($meta.ContainsKey($p) -and $meta[$p] -ne 'choice') { $field.$p=$meta[$p] } }
   if ($meta.Kind -eq 'number' -and !$meta.Decimal -and $Mod -eq 'AdvancedRadar') { $field.Kind='integer' }
  }
  if ($field.Kind -eq 'key') { $field.Choices=@([char]'A'..[char]'Z' | ForEach-Object {[string]$_})+@(1..12 | ForEach-Object {"F$_"})+@('HOME','END','PAGE_UP','PAGE_DOWN') }
  if ($field.Name -ceq $field.Key) {
   $field.Name=$field.Key -creplace '^radar\.','' -creplace '(?<=[a-z])(?=[A-Z])',' ' -replace '_',' ' -replace '\.',' / '
  }
  $field
 }
}
function Format-Field($Field,[string]$InputValue) {
 $value=$InputValue.Trim()
 if ($Field.Choices -and $value -cnotin $Field.Choices) { throw "Select a supported value for $($Field.Name)." }
 switch ($Field.Kind) {
  'bool' { if ($value -cnotin @('true','false')) { throw "Invalid toggle: $($Field.Name)." }; return $value }
  'flag' { if ($value -cnotin @('0','1')) { throw "Invalid toggle: $($Field.Name)." }; return $value }
  {$_ -in @('integer','number')} {
   $form=if ($_ -eq 'integer') { '^-?\d+$' } else { '^-?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?$' }
   $number=0.0
   if ($value -notmatch $form -or ![double]::TryParse($value,[Globalization.NumberStyles]::Float,[Globalization.CultureInfo]::InvariantCulture,[ref]$number) -or [double]::IsInfinity($number) -or
    ($null -ne $Field.Min -and $number -lt $Field.Min) -or ($null -ne $Field.Max -and $number -gt $Field.Max)) {
    throw "Enter a valid number for $($Field.Name)."
   }
   return $value
  }
  'key' { return 'Key.'+$value }
  'string' {
   if ($InputValue.Contains($Field.Quote) -or $InputValue -match '[\\\x00-\x1f]') { throw "Unsupported character in $($Field.Name)." }
   return $Field.Quote+$InputValue+$Field.Quote
  }
  default {
   if ($value -match '[\x00-\x1f]') { throw "Unsupported character in $($Field.Name)." }
   return $value
  }
 }
}
function Save-ModFields($Session,[object[]]$Changes) {
 $path=$Session.Path
 $exists=[IO.File]::Exists($path)
 if ($exists -ne $Session.Exists -or ($exists -and [IO.File]::ReadAllText($path) -cne $Session.Source)) { throw 'Settings changed on disk. Reload before saving.' }
 $updated=$Session.Source
 foreach ($change in ($Changes | Sort-Object {$_.Field.At} -Descending)) {
  $field=$change.Field
  $value=Format-Field $field $change.Value
  $updated=$updated.Remove($field.At,$field.Raw.Length).Insert($field.At,$value)
 }
 if ($updated -ceq $Session.Source) { return $false }
 $bom=$false
 if ($exists) {
  $bytes=[IO.File]::ReadAllBytes($path)
  $bom=$bytes.Length -ge 3 -and $bytes[0] -eq 239 -and $bytes[1] -eq 187 -and $bytes[2] -eq 191
 } else { [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($path)) | Out-Null }
 $temp=$path+'.'+[guid]::NewGuid().ToString('N')+'.tmp'
 try {
  [IO.File]::WriteAllText($temp,$updated,[Text.UTF8Encoding]::new($bom))
  if ($exists) { [IO.File]::Replace($temp,$path,$path+'.manager.bak') }
  else { [IO.File]::Move($temp,$path) }
 } finally { if ([IO.File]::Exists($temp)) { [IO.File]::Delete($temp) } }
 $true
}

function Get-EntrySignature([object[]]$Entries) {
    ($Entries | ForEach-Object { "$($_.Path)|$($_.Enabled)|$($_.Name)|$($_.Type)" } | Sort-Object) -join [Environment]::NewLine
}

function Test-SettingsChanged($Session) {
    if (!$Session) { return $false }
    $exists=[IO.File]::Exists($Session.Path)
    $exists -ne $Session.Exists -or ($exists -and [IO.File]::ReadAllText($Session.Path) -cne $Session.Source)
}
