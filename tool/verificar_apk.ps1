<#
.SYNOPSIS
Verifica un APK release de scei_qr antes de distribuirlo.

.DESCRIPTION
Comprueba que el APK:
  1. Traiga la configuracion de Firebase (google_app_id y gcm_defaultSenderId).
  2. Contenga la URL de la API de produccion.
  3. Este firmado con un certificado valido.

La configuracion de Firebase se genera al compilar con
android/app/google-services.json. Sin ese archivo el APK funciona, pero no
recibe notificaciones push.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File tool/verificar_apk.ps1

.EXAMPLE
powershell -ExecutionPolicy Bypass -File tool/verificar_apk.ps1 -Apk build/app/outputs/flutter-apk/app-release.apk
#>
param(
    [string]$Apk = "build/app/outputs/flutter-apk/app-release.apk",
    [string]$ApiUrl = "scei-qr.duckdns.org"
)

$ErrorActionPreference = "Stop"

$repoRoot = Split-Path -Parent $PSScriptRoot
if (-not [System.IO.Path]::IsPathRooted($Apk)) {
    $Apk = Join-Path $repoRoot $Apk
}

$fallas = New-Object System.Collections.Generic.List[string]
$avisos = New-Object System.Collections.Generic.List[string]

function Write-Resultado {
    param([string]$Estado, [string]$Mensaje)
    $color = switch ($Estado) {
        "OK" { "Green" }
        "FALLA" { "Red" }
        "AVISO" { "Yellow" }
        default { "Gray" }
    }
    Write-Host ("[{0}] {1}" -f $Estado, $Mensaje) -ForegroundColor $color
}

function Test-Bytes {
    param([byte[]]$Datos, [byte[]]$Buscado)
    if ($null -eq $Datos -or $Buscado.Length -eq 0 -or $Datos.Length -lt $Buscado.Length) {
        return $false
    }
    $limite = $Datos.Length - $Buscado.Length
    for ($i = 0; $i -le $limite; $i++) {
        $igual = $true
        for ($j = 0; $j -lt $Buscado.Length; $j++) {
            if ($Datos[$i + $j] -ne $Buscado[$j]) {
                $igual = $false
                break
            }
        }
        if ($igual) { return $true }
    }
    return $false
}

function Test-Texto {
    param([byte[]]$Datos, [string]$Texto)
    if ($null -eq $Datos) { return $false }
    $utf8 = [System.Text.Encoding]::UTF8.GetBytes($Texto)
    $utf16 = [System.Text.Encoding]::Unicode.GetBytes($Texto)
    return (Test-Bytes $Datos $utf8) -or (Test-Bytes $Datos $utf16)
}

function Read-EntradaZip {
    param($Zip, [string]$Nombre)
    $entrada = $Zip.Entries | Where-Object { $_.FullName -eq $Nombre } | Select-Object -First 1
    if (-not $entrada) { return $null }
    $flujo = $entrada.Open()
    $memoria = New-Object System.IO.MemoryStream
    try {
        $flujo.CopyTo($memoria)
        return $memoria.ToArray()
    }
    finally {
        $flujo.Close()
        $memoria.Dispose()
    }
}

Write-Host "Verificando APK: $Apk"
if (-not (Test-Path -LiteralPath $Apk)) {
    Write-Resultado "FALLA" "No existe el APK. Compila con: flutter build apk --release --dart-define=AMBIENTE=prod"
    exit 1
}
$tamanoMb = (Get-Item -LiteralPath $Apk).Length / 1MB
Write-Resultado "OK" ("Tamano: {0:N1} MB" -f $tamanoMb)

Add-Type -AssemblyName System.IO.Compression.FileSystem
$rutaApk = (Resolve-Path -LiteralPath $Apk).Path
$zip = [System.IO.Compression.ZipFile]::OpenRead($rutaApk)
try {
    # 1. Configuracion de Firebase.
    $resources = Read-EntradaZip $zip "resources.arsc"
    if ($null -eq $resources) {
        $fallas.Add("No se encontro resources.arsc en el APK.")
        Write-Resultado "FALLA" "No se encontro resources.arsc en el APK."
    }
    else {
        foreach ($clave in @("google_app_id", "gcm_defaultSenderId")) {
            if (Test-Texto $resources $clave) {
                Write-Resultado "OK" "Configuracion de Firebase presente ($clave)."
            }
            else {
                $fallas.Add("Falta ${clave}: el APK se compilo sin android/app/google-services.json.")
                Write-Resultado "FALLA" "Falta ${clave}: compila con android/app/google-services.json."
            }
        }
    }

    # 2. URL de la API de produccion.
    $libapps = $zip.Entries | Where-Object { $_.FullName -like "lib/*/libapp.so" }
    if (-not $libapps) {
        $fallas.Add("No se encontro libapp.so: el APK no parece ser de Flutter.")
        Write-Resultado "FALLA" "No se encontro libapp.so en el APK."
    }
    else {
        $encontrada = $false
        foreach ($entrada in $libapps) {
            $flujo = $entrada.Open()
            $memoria = New-Object System.IO.MemoryStream
            try {
                $flujo.CopyTo($memoria)
                if (Test-Texto $memoria.ToArray() $ApiUrl) { $encontrada = $true }
            }
            finally {
                $flujo.Close()
                $memoria.Dispose()
            }
        }
        if ($encontrada) {
            Write-Resultado "OK" "URL de produccion presente: $ApiUrl"
        }
        else {
            $fallas.Add("No se encontro la URL de produccion ($ApiUrl) en libapp.so.")
            Write-Resultado "FALLA" "No se encontro la URL de produccion ($ApiUrl)."
        }
    }
}
finally {
    $zip.Dispose()
}

# 3. Firma del APK.
$localSdk = $null
if ($env:LOCALAPPDATA) {
    $localSdk = Join-Path $env:LOCALAPPDATA "Android\Sdk"
}
$raices = @($env:ANDROID_HOME, $env:ANDROID_SDK_ROOT, $localSdk) |
    Where-Object { $_ -and (Test-Path -LiteralPath $_) }

$apksigner = $null
foreach ($raiz in $raices) {
    $buildTools = Join-Path $raiz "build-tools"
    if (-not (Test-Path -LiteralPath $buildTools)) { continue }
    $candidato = Get-ChildItem -LiteralPath $buildTools -Recurse -Filter "apksigner.bat" -ErrorAction SilentlyContinue |
        Sort-Object FullName -Descending | Select-Object -First 1
    if ($candidato) {
        $apksigner = $candidato.FullName
        break
    }
}

if ($apksigner) {
    $salida = & $apksigner verify --print-certs $Apk 2>&1
    if ($LASTEXITCODE -eq 0) {
        $dn = $salida | Where-Object { $_ -match "certificate DN" } | Select-Object -First 1
        $dn = ($dn -replace "Signer #1 certificate DN:\s*", "").Trim()
        Write-Resultado "OK" ("Firma valida. {0}" -f $dn)
    }
    else {
        $fallas.Add("La firma del APK no es valida.")
        Write-Resultado "FALLA" "La firma del APK no es valida."
    }
}
else {
    $avisos.Add("No se encontro apksigner; no se pudo verificar la firma.")
    Write-Resultado "AVISO" "No se encontro apksigner; la firma no se verifico."
}

Write-Host ""
if ($fallas.Count -eq 0) {
    Write-Host "APK listo para distribuir." -ForegroundColor Green
    if ($avisos.Count -gt 0) {
        Write-Host ("Avisos: {0}" -f ($avisos -join " ")) -ForegroundColor Yellow
    }
    exit 0
}

Write-Host ("APK con problemas ({0}):" -f $fallas.Count) -ForegroundColor Red
$fallas | ForEach-Object { Write-Host (" - {0}" -f $_) -ForegroundColor Red }
exit 1
