# Isolate Windows Godot editor settings for each disposable QA project.
function Enter-AtelierQAProfile {
    $previous = @{ APPDATA = $env:APPDATA; LOCALAPPDATA = $env:LOCALAPPDATA }
    if ($env:OS -eq 'Windows_NT') {
        # user:// must remain outside res:// for external-file and relink tests.
        $path = Join-Path ([IO.Path]::GetTempPath()) ('Atelier-EditorProfile-'+[guid]::NewGuid().ToString('N'))
        $roaming = Join-Path $Path 'Roaming'
        $local = Join-Path $Path 'Local'
        New-Item -ItemType Directory -Force -Path $roaming, $local | Out-Null
        $env:APPDATA = $roaming
        $env:LOCALAPPDATA = $local
    }
    return $previous
}

function Restore-AtelierQAProfile([hashtable]$Previous) {
    if ($env:OS -eq 'Windows_NT') {
        $env:APPDATA = $Previous.APPDATA
        $env:LOCALAPPDATA = $Previous.LOCALAPPDATA
    }
}
