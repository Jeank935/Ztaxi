param(
    [Parameter(Mandatory)]
    [ValidateSet('Codigo', 'Aprobar')]
    [string] $Accion
)

$ErrorActionPreference = 'Stop'
$consultaLocal = @{
    TimeoutSec = 10
    MaximumRedirection = 0
}
$auth = 'http://127.0.0.1:9099'
$restEmuladorAuth = "$auth/emulator/v1/projects/demo-ztaxi"
$telefono = '+593990000001'

if ($Accion -eq 'Codigo') {
    $resultado = Invoke-RestMethod "$restEmuladorAuth/verificationCodes" @consultaLocal
    $codigo = $resultado.verificationCodes |
        Where-Object phoneNumber -eq $telefono |
        Select-Object -Last 1
    if (!$codigo) {
        throw 'Pide un código desde la app con el número de prueba 0990000001.'
    }
    if ($codigo.code -cnotmatch '^\d{6}$') {
        throw 'El emulador no devolvió un código de seis dígitos.'
    }
    $codigo.code
    return
}

# Este token de administrador solo se envía a los emuladores locales.
$administradorEmulado = @{ Authorization = 'Bearer owner' }
$busqueda = @{ phoneNumber = @($telefono) } | ConvertTo-Json -Compress
$cuentasUri = "$auth/identitytoolkit.googleapis.com/v1/projects/demo-ztaxi/accounts:lookup"
$resultado = Invoke-RestMethod $cuentasUri @consultaLocal `
    -Method Post -Headers $administradorEmulado -ContentType 'application/json' -Body $busqueda
$cuentas = @($resultado.users | Where-Object phoneNumber -eq $telefono)
if ($cuentas.Count -ne 1 -or !$cuentas[0].localId) {
    throw 'Entra como taxista con el número de prueba y envía el registro.'
}

$identificador = [uri]::EscapeDataString($cuentas[0].localId)
$documentosUri = 'http://127.0.0.1:8085/v1/projects/demo-ztaxi/databases/(default)/documents'
$perfil = Invoke-RestMethod "$documentosUri/users/$identificador" @consultaLocal -Headers $administradorEmulado
if ($perfil.fields.driver_status.stringValue -ne 'pendiente') {
    throw 'El script requiere un registro que esté pendiente de aprobación.'
}

# Algunas versiones de PowerShell convierten fechas ISO a DateTime al leer JSON.
$versionPerfil = $perfil.updateTime
if ($versionPerfil -is [datetime]) {
    $versionPerfil = $versionPerfil.ToUniversalTime().ToString('o')
}
$actualizacion = @{
    writes = @(
        @{
            update = @{
                name = $perfil.name
                fields = @{ driver_status = @{ stringValue = 'aprobado' } }
            }
            updateMask = @{ fieldPaths = @('driver_status') }
            currentDocument = @{ updateTime = $versionPerfil }
        }
    )
} | ConvertTo-Json -Depth 8 -Compress
$confirmacion = Invoke-RestMethod "${documentosUri}:commit" @consultaLocal `
    -Method Post -Headers $administradorEmulado -ContentType 'application/json' -Body $actualizacion
if (!$confirmacion.writeResults[0].updateTime) {
    throw 'El emulador no confirmó la aprobación del registro.'
}

Write-Output 'Conductor de prueba aprobado en demo-ztaxi.'
